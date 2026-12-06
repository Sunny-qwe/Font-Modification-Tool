import Foundation
import CoreGraphics
import CoreText
import SwiftUI

struct ConversionTaskRecord: Identifiable, Codable {
    let id: String
    let timestamp: String
    let mode: String
    let summary: String
    let inputNames: [String]
    let outputName: String
    let outputBytes: Int
    let sha256: String
    let elapsedSec: String
    let status: String
}

struct ExportedFileItem: Identifiable {
    let id = UUID()
    let name: String
    let url: URL
    let size: Int
    let modified: String
}

struct ShareableURL: Identifiable {
    let id = UUID()
    let url: URL
}

@MainActor
final class FontStudioStore: ObservableObject {
    @Published var shareTables: Bool = true
    @Published var history: [ConversionTaskRecord] = []
    @Published var exportedFiles: [ExportedFileItem] = []
    @Published var activeShareItem: ShareableURL? = nil
    @Published var showReportsSheet: Bool = false
    @Published var showSettingsSheet: Bool = false
    @Published var incomingExternalFile: PickedFile? = nil
    @Published var routedFile: (tab: Int, file: PickedFile)? = nil
    @Published var routedSequence: Int = 0

    private let historyKey = "fontstudio_native_history_v3"

    init() {
        loadHistory()
        refreshExports()
    }

    var exportsDirectoryURL: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent("Exports", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    func sanitizeFilename(_ raw: String) -> String {
        let base = (raw as NSString).lastPathComponent
        let cleaned = base
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "\\", with: "_")
            .replacingOccurrences(of: ":", with: "_")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? "FontStudio_Export.ttf" : cleaned
    }

    @discardableResult
    func handleIncomingURL(_ url: URL) {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url), !data.isEmpty else { return }
        Haptics.success()
        incomingExternalFile = PickedFile(name: url.lastPathComponent, data: data)
    }

    func routeIncomingFile(toTab tab: Int) {
        guard let file = incomingExternalFile else { return }
        incomingExternalFile = nil
        routedFile = (tab: tab, file: file)
        routedSequence += 1
    }

    func saveAndShare(data: Data, filename: String) throws -> URL {
        let safe = sanitizeFilename(filename)
        let targetURL = exportsDirectoryURL.appendingPathComponent(safe)
        try data.write(to: targetURL, options: .atomic)
        refreshExports()
        Haptics.success()
        activeShareItem = ShareableURL(url: targetURL)
        return targetURL
    }

    func shareExisting(_ item: ExportedFileItem) {
        Haptics.light()
        activeShareItem = ShareableURL(url: item.url)
    }

    func deleteExport(_ item: ExportedFileItem) {
        try? FileManager.default.removeItem(at: item.url)
        refreshExports()
        Haptics.light()
    }

    func refreshExports() {
        let dir = exportsDirectoryURL
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        )) ?? []

        let fmt = DateFormatter()
        fmt.dateFormat = "yyyy-MM-dd HH:mm"

        let sorted = urls.sorted { a, b in
            let d1 = (try? a.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let d2 = (try? b.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return d1 > d2
        }

        exportedFiles = sorted.map { url in
            let vals = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
            return ExportedFileItem(
                name: url.lastPathComponent,
                url: url,
                size: vals?.fileSize ?? 0,
                modified: fmt.string(from: vals?.contentModificationDate ?? Date())
            )
        }
    }

    func recordTask(
        mode: String,
        summary: String,
        inputNames: [String],
        outputName: String,
        outputData: Data,
        elapsed: Double
    ) {
        Task {
            let hash = (try? await JSEngineBridge.shared.sha256(data: outputData)) ?? ""
            let now = Date()
            let idFmt = DateFormatter()
            idFmt.dateFormat = "'TASK_'yyyyMMdd_HHmmss"
            let tsFmt = DateFormatter()
            tsFmt.dateFormat = "yyyy-MM-dd HH:mm:ss"

            let rec = ConversionTaskRecord(
                id: idFmt.string(from: now),
                timestamp: tsFmt.string(from: now),
                mode: mode,
                summary: summary,
                inputNames: inputNames,
                outputName: outputName,
                outputBytes: outputData.count,
                sha256: hash,
                elapsedSec: String(format: "%.2f", elapsed),
                status: "PASSED"
            )
            history.insert(rec, at: 0)
            if history.count > 60 { history = Array(history.prefix(60)) }
            saveHistory()
        }
    }

    func clearHistory() {
        history.removeAll()
        saveHistory()
        Haptics.light()
    }

    private func loadHistory() {
        guard let data = UserDefaults.standard.data(forKey: historyKey),
              let decoded = try? JSONDecoder().decode([ConversionTaskRecord].self, from: data) else { return }
        history = decoded
    }

    private func saveHistory() {
        if let data = try? JSONEncoder().encode(history) {
            UserDefaults.standard.set(data, forKey: historyKey)
        }
    }

    func exportReportJSON() {
        struct ReportWrapper: Codable {
            let software: String
            let version: String
            let exported_at: String
            let total_tasks: Int
            let tasks: [ConversionTaskRecord]
        }
        let iso = ISO8601DateFormatter().string(from: Date())
        let payload = ReportWrapper(
            software: "Font Studio Native iOS",
            version: "3.2.0",
            exported_at: iso,
            total_tasks: history.count,
            tasks: history
        )
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(payload) {
            _ = try? saveAndShare(data: data, filename: "FontStudio_Report_\(Int(Date().timeIntervalSince1970)).json")
        }
    }

    func exportReportTXT() {
        var lines: [String] = []
        lines.append(String(repeating: "=", count: 72))
        lines.append("          FONT STUDIO v3.2.0 NATIVE iOS 字体处理技术报告")
        lines.append(String(repeating: "=", count: 72))
        lines.append("生成时间: \(DateFormatter.localizedString(from: Date(), dateStyle: .medium, timeStyle: .medium))")
        lines.append("任务总数: \(history.count)")
        lines.append(String(repeating: "-", count: 72))
        for (idx, h) in history.enumerated() {
            lines.append("\n[\(idx + 1)] \(h.mode) (\(h.status))")
            lines.append("    任务编号 : \(h.id)")
            lines.append("    完成时间 : \(h.timestamp) | 耗时: \(h.elapsedSec)s")
            lines.append("    核心摘要 : \(h.summary)")
            lines.append("    输入文件 : \(h.inputNames.joined(separator: ", "))")
            lines.append("    输出文件 : \(h.outputName) (\(String(format: "%.1f", Double(h.outputBytes) / 1024.0)) KB)")
            if !h.sha256.isEmpty {
                lines.append("    SHA-256  : \(h.sha256)")
            }
        }
        lines.append("\n" + String(repeating: "=", count: 72))
        lines.append("                  报告生成完毕 · FONT STUDIO")
        lines.append(String(repeating: "=", count: 72))
        if let data = lines.joined(separator: "\n").data(using: .utf8) {
            _ = try? saveAndShare(data: data, filename: "FontStudio_Report_\(Int(Date().timeIntervalSince1970)).txt")
        }
    }

    // Native CoreText CGFont creation (unlimited reloads, zero global registry conflict)
    nonisolated static func makeCGFont(fromTTFData data: Data) -> CGFont? {
        guard let provider = CGDataProvider(data: data as CFData) else { return nil }
        return CGFont(provider)
    }

    static func swiftUIFont(from cgFont: CGFont?, size: CGFloat) -> Font {
        guard let cg = cgFont else { return .system(size: size, weight: .regular) }
        let ctFont = CTFontCreateWithGraphicsFont(cg, size, nil, nil)
        return Font(ctFont)
    }
}
