import SwiftUI
import UIKit
import WebKit

struct WebViewContainer: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> FontStudioWebViewController {
        FontStudioWebViewController()
    }

    func updateUIViewController(_ uiViewController: FontStudioWebViewController, context: Context) {}
}

private final class WeakScriptMessageHandler: NSObject, WKScriptMessageHandler {
    weak var delegate: WKScriptMessageHandler?

    init(delegate: WKScriptMessageHandler) {
        self.delegate = delegate
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        delegate?.userContentController(userContentController, didReceive: message)
    }
}

final class FontStudioWebViewController: UIViewController, WKScriptMessageHandler, WKUIDelegate, WKNavigationDelegate {
    private var webView: WKWebView!
    private var activeStreams: [String: (url: URL, handle: FileHandle)] = [:]

    private let bridgeHandlers = [
        "fsStreamStart",
        "fsStreamChunk",
        "fsStreamFinish",
        "fsListExports",
        "fsShareExport",
        "fsDeleteExport"
    ]

    private var exportsDirectoryURL: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let exports = docs.appendingPathComponent("Exports", isDirectory: true)
        if !FileManager.default.fileExists(atPath: exports.path) {
            try? FileManager.default.createDirectory(at: exports, withIntermediateDirectories: true)
        }
        return exports
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemGroupedBackground

        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.preferences.setValue(true, forKey: "allowFileAccessFromFileURLs")

        let contentController = WKUserContentController()
        let weakHandler = WeakScriptMessageHandler(delegate: self)
        for name in bridgeHandlers {
            contentController.add(weakHandler, name: name)
        }

        let initScriptSource = """
        window.FONTSTUDIO_IOS_APP = true;
        window.FONTSTUDIO_APP_VERSION = "2.3.0";
        """
        let userScript = WKUserScript(source: initScriptSource, injectionTime: .atDocumentStart, forMainFrameOnly: true)
        contentController.addUserScript(userScript)
        config.userContentController = contentController

        let wv = WKWebView(frame: .zero, configuration: config)
        wv.translatesAutoresizingMaskIntoConstraints = false
        wv.uiDelegate = self
        wv.navigationDelegate = self
        wv.isOpaque = false
        wv.backgroundColor = .clear
        wv.scrollView.backgroundColor = .clear
        wv.scrollView.contentInsetAdjustmentBehavior = .never
        wv.scrollView.bounces = true

        view.addSubview(wv)
        NSLayoutConstraint.activate([
            wv.topAnchor.constraint(equalTo: view.topAnchor),
            wv.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            wv.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            wv.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])
        self.webView = wv

        loadBundledWebApp()
    }

    deinit {
        for (_, stream) in activeStreams {
            try? stream.handle.close()
        }
        activeStreams.removeAll()
        if let controller = webView?.configuration.userContentController {
            for name in bridgeHandlers {
                controller.removeScriptMessageHandler(forName: name)
            }
        }
    }

    private func loadBundledWebApp() {
        if let indexURL = Bundle.main.url(forResource: "index", withExtension: "html", subdirectory: "WebResources") {
            let dirURL = indexURL.deletingLastPathComponent()
            webView.loadFileURL(indexURL, allowingReadAccessTo: dirURL)
        } else {
            let fallbackHTML = """
            <!DOCTYPE html><html lang="zh-CN"><meta charset="utf-8">
            <body style="font-family:-apple-system;padding:48px 24px;text-align:center;">
            <h2>Font Studio 资源加载失败</h2>
            <p>未找到 WebResources/index.html，请重新构建 IPA。</p>
            </body></html>
            """
            webView.loadHTMLString(fallbackHTML, baseURL: nil)
        }
    }

    // MARK: - WKScriptMessageHandler

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any] else { return }

        switch message.name {
        case "fsStreamStart":
            handleStreamStart(body)
        case "fsStreamChunk":
            handleStreamChunk(body)
        case "fsStreamFinish":
            handleStreamFinish(body)
        case "fsListExports":
            sendExportsListToJS()
        case "fsShareExport":
            if let filename = body["filename"] as? String {
                let safeName = sanitizeFilename(filename)
                let fileURL = exportsDirectoryURL.appendingPathComponent(safeName)
                if FileManager.default.fileExists(atPath: fileURL.path) {
                    presentShareSheet(for: fileURL)
                }
            }
        case "fsDeleteExport":
            if let filename = body["filename"] as? String {
                let safeName = sanitizeFilename(filename)
                let fileURL = exportsDirectoryURL.appendingPathComponent(safeName)
                try? FileManager.default.removeItem(at: fileURL)
                sendExportsListToJS()
            }
        default:
            break
        }
    }

    private func sanitizeFilename(_ raw: String) -> String {
        let base = (raw as NSString).lastPathComponent
        let cleaned = base
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "\\", with: "_")
            .replacingOccurrences(of: ":", with: "_")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? "FontStudio_Export.ttf" : cleaned
    }

    private func handleStreamStart(_ body: [String: Any]) {
        guard let id = body["id"] as? String,
              let rawName = body["filename"] as? String else { return }

        let safeName = sanitizeFilename(rawName)
        let targetURL = exportsDirectoryURL.appendingPathComponent(safeName)

        if let existing = activeStreams.removeValue(forKey: id) {
            try? existing.handle.close()
        }

        if FileManager.default.fileExists(atPath: targetURL.path) {
            try? FileManager.default.removeItem(at: targetURL)
        }

        FileManager.default.createFile(atPath: targetURL.path, contents: nil, attributes: nil)
        do {
            let handle = try FileHandle(forWritingTo: targetURL)
            activeStreams[id] = (url: targetURL, handle: handle)
        } catch {
            notifySaveResult(id: id, ok: false, filename: safeName, message: error.localizedDescription)
        }
    }

    private func handleStreamChunk(_ body: [String: Any]) {
        guard let id = body["id"] as? String,
              let base64 = body["data"] as? String,
              let stream = activeStreams[id],
              let chunkData = Data(base64Encoded: base64) else { return }

        do {
            try stream.handle.write(contentsOf: chunkData)
        } catch {
            try? stream.handle.close()
            activeStreams.removeValue(forKey: id)
            notifySaveResult(id: id, ok: false, filename: stream.url.lastPathComponent, message: error.localizedDescription)
        }
    }

    private func handleStreamFinish(_ body: [String: Any]) {
        guard let id = body["id"] as? String,
              let stream = activeStreams.removeValue(forKey: id) else { return }

        do {
            try stream.handle.close()
            let filename = stream.url.lastPathComponent
            notifySaveResult(id: id, ok: true, filename: filename, message: "已保存至「文件」→ 我的 iPhone → Font Studio → Exports")
            sendExportsListToJS()
            presentShareSheet(for: stream.url)
        } catch {
            notifySaveResult(id: id, ok: false, filename: stream.url.lastPathComponent, message: error.localizedDescription)
        }
    }

    private func notifySaveResult(id: String, ok: Bool, filename: String, message: String) {
        let payload: [String: Any] = [
            "id": id,
            "ok": ok,
            "filename": filename,
            "message": message
        ]
        guard let jsonData = try? JSONSerialization.data(withJSONObject: payload),
              let jsonString = String(data: jsonData, encoding: .utf8) else { return }

        DispatchQueue.main.async { [weak self] in
            self?.webView?.evaluateJavaScript("window.__fsNativeSaveResult && window.__fsNativeSaveResult(\(jsonString));", completionHandler: nil)
        }
    }

    private func sendExportsListToJS() {
        let dir = exportsDirectoryURL
        let fm = FileManager.default
        let urls = (try? fm.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        )) ?? []

        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm"

        let sorted = urls.sorted { a, b in
            let d1 = (try? a.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let d2 = (try? b.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return d1 > d2
        }

        let items: [[String: Any]] = sorted.map { url in
            let vals = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
            let size = vals?.fileSize ?? 0
            let modDate = vals?.contentModificationDate ?? Date()
            return [
                "name": url.lastPathComponent,
                "size": size,
                "modified": formatter.string(from: modDate)
            ]
        }

        guard let jsonData = try? JSONSerialization.data(withJSONObject: items),
              let jsonString = String(data: jsonData, encoding: .utf8) else { return }

        DispatchQueue.main.async { [weak self] in
            self?.webView?.evaluateJavaScript("window.__fsOnExportsList && window.__fsOnExportsList(\(jsonString));", completionHandler: nil)
        }
    }

    private func presentShareSheet(for fileURL: URL) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            let activityVC = UIActivityViewController(activityItems: [fileURL], applicationActivities: nil)
            if let popover = activityVC.popoverPresentationController {
                popover.sourceView = self.view
                popover.sourceRect = CGRect(x: self.view.bounds.midX, y: self.view.bounds.midY, width: 1, height: 1)
                popover.permittedArrowDirections = []
            }
            if self.presentedViewController != nil {
                self.dismiss(animated: false) {
                    self.present(activityVC, animated: true)
                }
            } else {
                self.present(activityVC, animated: true)
            }
        }
    }

    // MARK: - WKUIDelegate

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        let alert = UIAlertController(title: "Font Studio", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "好的", style: .default) { _ in completionHandler() })
        present(alert, animated: true)
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        let alert = UIAlertController(title: "Font Studio", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "取消", style: .cancel) { _ in completionHandler(false) })
        alert.addAction(UIAlertAction(title: "确定", style: .default) { _ in completionHandler(true) })
        present(alert, animated: true)
    }
}
