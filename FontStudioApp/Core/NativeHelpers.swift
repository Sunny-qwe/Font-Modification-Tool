import SwiftUI
import UIKit
import PhotosUI
import UniformTypeIdentifiers

// MARK: - Haptic Feedback

enum Haptics {
    static func light() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
    static func medium() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }
    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
    static func error() {
        UINotificationFeedbackGenerator().notificationOccurred(.error)
    }
}

// MARK: - Native Files Document Picker

struct PickedFile: Identifiable {
    let id = UUID()
    let name: String
    let data: Data
}

struct DocumentPicker: UIViewControllerRepresentable {
    let allowMultiple: Bool
    let onPick: ([PickedFile]) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onPick: onPick) }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.item], asCopy: true)
        picker.allowsMultipleSelection = allowMultiple
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onPick: ([PickedFile]) -> Void
        init(onPick: @escaping ([PickedFile]) -> Void) { self.onPick = onPick }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            var results: [PickedFile] = []
            for url in urls {
                let accessed = url.startAccessingSecurityScopedResource()
                defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                if let data = try? Data(contentsOf: url) {
                    results.append(PickedFile(name: url.lastPathComponent, data: data))
                }
            }
            if !results.isEmpty {
                DispatchQueue.main.async { self.onPick(results) }
            }
        }
    }
}

// MARK: - Native Photos Picker (iOS 14+ PHPicker, zero permission prompt)

struct PhotoPicker: UIViewControllerRepresentable {
    let onSelect: (UIImage) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onSelect: onSelect) }

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var config = PHPickerConfiguration()
        config.filter = .images
        config.selectionLimit = 1
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: PHPickerViewController, context: Context) {}

    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let onSelect: (UIImage) -> Void
        init(onSelect: @escaping (UIImage) -> Void) { self.onSelect = onSelect }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            picker.dismiss(animated: true)
            guard let provider = results.first?.itemProvider,
                  provider.canLoadObject(ofClass: UIImage.self) else { return }
            provider.loadObject(ofClass: UIImage.self) { obj, _ in
                if let img = obj as? UIImage {
                    DispatchQueue.main.async { self.onSelect(img) }
                }
            }
        }
    }
}

// MARK: - Native Share Sheet

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let vc = UIActivityViewController(activityItems: items, applicationActivities: nil)
        return vc
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

// MARK: - CoreGraphics Binary Mask Processor for Image-to-Glyph

struct ImageMaskOutput {
    let maskData: Data
    let width: Int
    let height: Int
    let previewImage: UIImage?
}

enum ImageMaskProcessor {
    static func process(image: UIImage, threshold: Int, invert: Bool, maxDimension: Int = 160) -> ImageMaskOutput? {
        guard let cg = image.cgImage else { return nil }
        let srcW = cg.width
        let srcH = cg.height
        let ratio = min(1.0, Double(maxDimension) / Double(max(1, max(srcW, srcH))))
        let w = max(16, Int(round(Double(srcW) * ratio)))
        let h = max(16, Int(round(Double(srcH) * ratio)))

        var rgba = [UInt8](repeating: 0, count: w * h * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: &rgba,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: w * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        ctx.interpolationQuality = .high
        ctx.clear(CGRect(x: 0, y: 0, width: w, height: h))
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))

        let totalPx = w * h
        var transparentCount = 0
        for i in 0..<totalPx {
            if rgba[i * 4 + 3] < 240 { transparentCount += 1 }
        }
        let useAlpha = Double(transparentCount) / Double(max(1, totalPx)) > 0.05

        var mask = Data(count: totalPx)
        var prevRGBA = [UInt8](repeating: 255, count: w * h * 4)

        mask.withUnsafeMutableBytes { rawBuf in
            guard let maskPtr = rawBuf.bindMemory(to: UInt8.self).baseAddress else { return }
            for i in 0..<totalPx {
                let r = Int(rgba[i * 4])
                let g = Int(rgba[i * 4 + 1])
                let b = Int(rgba[i * 4 + 2])
                let a = Int(rgba[i * 4 + 3])
                var fg: UInt8
                if useAlpha {
                    fg = a > threshold ? 1 : 0
                } else {
                    let gray = Int(0.299 * Double(r) + 0.587 * Double(g) + 0.114 * Double(b))
                    fg = gray < threshold ? 1 : 0
                }
                if invert { fg = 1 - fg }
                maskPtr[i] = fg

                let c: UInt8 = fg == 1 ? 18 : 255
                prevRGBA[i * 4] = c
                prevRGBA[i * 4 + 1] = c
                prevRGBA[i * 4 + 2] = c
                prevRGBA[i * 4 + 3] = 255
            }
        }

        var previewUIImage: UIImage? = nil
        if let prevCtx = CGContext(
            data: &prevRGBA,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: w * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ), let outCG = prevCtx.makeImage() {
            previewUIImage = UIImage(cgImage: outCG)
        }

        return ImageMaskOutput(maskData: mask, width: w, height: h, previewImage: previewUIImage)
    }
}

// MARK: - Reusable Apple Native UI Components

struct StudioCard<Content: View>: View {
    let content: Content
    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(UIColor.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: Color.black.opacity(0.04), radius: 8, x: 0, y: 2)
    }
}

struct FileSelectCard: View {
    let icon: String
    let title: String
    let subtitle: String
    let accent: Color
    let action: () -> Void

    var body: some View {
        Button(action: {
            Haptics.light()
            action()
        }) {
            VStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 30, weight: .medium))
                    .foregroundColor(accent)
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.primary)
                Text(subtitle)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 22)
            .padding(.horizontal, 12)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(accent.opacity(0.06))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(accent.opacity(0.35), style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                    )
            )
        }
        .buttonStyle(.plain)
    }
}

struct PrimaryActionButton: View {
    let title: String
    let icon: String
    var color: Color = .accentColor
    var isLoading: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: {
            Haptics.medium()
            action()
        }) {
            HStack(spacing: 8) {
                if isLoading {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: .white))
                } else {
                    Image(systemName: icon)
                        .font(.system(size: 16, weight: .semibold))
                }
                Text(isLoading ? "本地高速处理中..." : title)
                    .font(.system(size: 16, weight: .semibold))
            }
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(
                LinearGradient(
                    colors: [color, color.opacity(0.85)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .shadow(color: color.opacity(0.28), radius: 6, x: 0, y: 3)
        }
        .disabled(isLoading)
        .buttonStyle(.plain)
    }
}

struct StatusBadge: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text)
            .font(.caption2.weight(.bold))
            .foregroundColor(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(color.opacity(0.14))
            .clipShape(Capsule())
    }
}

struct BundleImageViewerSheet: View {
    let imageName: String
    let title: String
    @Environment(\.dismiss) private var dismiss

    private var loadedImage: UIImage? {
        if let url = Bundle.main.url(forResource: imageName, withExtension: "png", subdirectory: "PreviewImages")
            ?? Bundle.main.url(forResource: imageName, withExtension: "png"),
           let data = try? Data(contentsOf: url) {
            return UIImage(data: data)
        }
        return nil
    }

    var body: some View {
        NavigationView {
            ZStack {
                Color.black.ignoresSafeArea()
                if let img = loadedImage {
                    ScrollView([.horizontal, .vertical]) {
                        Image(uiImage: img)
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: UIScreen.main.bounds.width)
                            .padding()
                    }
                } else {
                    Text("未找到预览图").foregroundColor(.white)
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") { dismiss() }
                        .foregroundColor(.white)
                }
            }
        }
    }
}

func formatByteSize(_ bytes: Int) -> String {
    if bytes >= 1024 * 1024 {
        return String(format: "%.2f MB", Double(bytes) / 1024.0 / 1024.0)
    } else {
        return String(format: "%.1f KB", Double(bytes) / 1024.0)
    }
}

struct OriginalFontMetricsGrid: View {
    let meta: FontMetadataResult

    var body: some View {
        if let f0 = meta.fonts.first {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(f0.fullName)
                            .font(.subheadline.weight(.bold))
                            .lineLimit(1)
                        Text("原字体原生参数 · \(meta.isTTC ? "TTC 共 \(meta.fontCount) 款" : "单字体 TTF/OTF")")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    StatusBadge(text: f0.outlineFormat, color: .blue)
                }

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                    metricPill("原生字重", "\(f0.weightClass) · \(f0.weightLabel)")
                    metricPill("基准 UPM / 字形", "\(f0.upm) · \(f0.glyphCount) 字形")
                    metricPill("上下基线 (hhea)", "上 \(f0.ascender) / 下 \(f0.descender)")
                    metricPill("平均字宽 / 行高", "\(f0.avgCharWidth > 0 ? "\(f0.avgCharWidth)" : "—") / \(f0.ascender - f0.descender + f0.lineGap)")
                }
            }
            .padding(10)
            .background(Color(UIColor.tertiarySystemFill).opacity(0.75))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .padding(.top, 4)
        }
    }

    private func metricPill(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption2)
                .foregroundColor(.secondary)
            Text(value)
                .font(.caption.weight(.semibold).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(Color(UIColor.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}
