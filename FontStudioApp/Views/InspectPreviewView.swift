import SwiftUI
import CoreGraphics
import UIKit

private enum InspectTabMode: String, CaseIterable, Identifiable {
    case inspect = "深度质量体检"
    case preview = "实时排版改色"
    var id: String { rawValue }
}

private enum PreviewColorMode: String, CaseIterable, Identifiable {
    case defaultColor = "默认"
    case uniform = "统一"
    case rainbow = "彩虹"
    case digits = "数字高光"
    var id: String { rawValue }
}

struct InspectPreviewView: View {
    @EnvironmentObject var store: FontStudioStore
    @State private var tabMode: InspectTabMode = .inspect

    // Inspect state
    @State private var showInspectPicker = false
    @State private var inspectResult: DeepInspectResult? = nil
    @State private var inspectFileName: String = ""
    @State private var inspectFileSize: Int = 0
    @State private var copiedHash = false

    // Preview state
    @State private var showPreviewPicker = false
    @State private var previewFontName: String = ""
    @State private var previewCGFont: CGFont? = nil
    @State private var fontSize: Double = 26
    @State private var customText: String = "天地玄黄，宇宙洪荒。日月盈昃，辰宿列张。落霞与孤鹜齐飞，秋水共长天一色。\nHello World 0123456789"
    @State private var colorMode: PreviewColorMode = .defaultColor
    @State private var uniformColor: Color = .blue

    @State private var isProcessing = false
    @State private var errorMessage: String? = nil

    private let rainbowColors: [Color] = [.red, .orange, .yellow, .green, .teal, .blue, .indigo, .purple, .pink]

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 16) {
                    Picker("子功能", selection: $tabMode) {
                        ForEach(InspectTabMode.allCases) { m in
                            Text(m.rawValue).tag(m)
                        }
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: tabMode) { _ in Haptics.light() }

                    if tabMode == .inspect {
                        inspectSection
                    } else {
                        previewSection
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 100)
            }
            .background(Color(UIColor.systemGroupedBackground))
            .navigationTitle("体检与实时预览")
            .studioToolbar()
        }
        .navigationViewStyle(.stack)
        .sheet(isPresented: $showInspectPicker) {
            DocumentPicker(allowMultiple: false) { files in
                if let f = files.first { runInspect(f) }
            }
        }
        .sheet(isPresented: $showPreviewPicker) {
            DocumentPicker(allowMultiple: false) { files in
                if let f = files.first { loadPreviewFont(f) }
            }
        }
        .alert("检测提示", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("好的", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    // MARK: - Deep Quality Inspection

    private var inspectSection: some View {
        VStack(spacing: 14) {
            StudioCard {
                FileSelectCard(
                    icon: "checkmark.shield.fill",
                    title: inspectFileName.isEmpty ? "选取任意字体执行深度体检" : inspectFileName,
                    subtitle: "扫描 SHA-256 指纹、8 项核心表、可变轴 fvar、Hinting、彩色表与复合字形",
                    accent: .teal
                ) {
                    showInspectPicker = true
                }
                if isProcessing {
                    HStack {
                        ProgressView()
                        Text("正在执行全表深度扫描与 SHA-256 运算...")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
            }

            if let res = inspectResult {
                StudioCard {
                    HStack {
                        Label("文件指纹与摘要", systemImage: "doc.badge.gearshape")
                            .font(.headline)
                        Spacer()
                        StatusBadge(text: res.isTTC ? "TTC (\(res.subfontCount) 款)" : "单字体", color: .blue)
                    }
                    infoRow("文件名", inspectFileName)
                    infoRow("文件大小", formatByteSize(inspectFileSize))

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("SHA-256 哈希值").font(.caption).foregroundColor(.secondary)
                            Spacer()
                            Button(copiedHash ? "已复制 ✓" : "复制") {
                                UIPasteboard.general.string = res.sha256
                                copiedHash = true
                                Haptics.light()
                                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copiedHash = false }
                            }
                            .font(.caption.weight(.semibold))
                        }
                        Text(res.sha256)
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundColor(.secondary)
                            .textSelection(.enabled)
                    }
                    .padding(10)
                    .background(Color(UIColor.tertiarySystemFill))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }

                ForEach(res.meta.fonts) { sf in
                    let rep = res.subReports.first(where: { $0.index == sf.index })
                    let status = rep?.status ?? "PASSED"
                    let statusColor: Color = status == "PASSED" ? .green : (status == "WARNING" ? .orange : .red)

                    StudioCard {
                        HStack {
                            Text("#\(sf.index + 1) · \(sf.fullName)")
                                .font(.subheadline.weight(.bold))
                            Spacer()
                            StatusBadge(text: status, color: statusColor)
                        }
                        infoRow("字体家族 / 样式", "\(sf.family) · \(sf.subfamily)")
                        infoRow("基准 UPM / 字形数", "UPM \(sf.upm) · \(sf.glyphCount) 字形")
                        infoRow("轮廓格式 / 数据表", "\(rep?.outlineFormat ?? sf.outlineFormat) (\(rep?.tableCount ?? sf.tableCount) 表)")
                        infoRow("复合字形数量", "\(rep?.compositeCount ?? 0) 个")
                        HStack(spacing: 6) {
                            if rep?.isVariable == true { StatusBadge(text: "可变字体 fvar", color: .purple) }
                            if rep?.hasHinting == true {
                                StatusBadge(text: "含 Hinting 指令", color: .orange)
                            } else {
                                StatusBadge(text: "Hinting 已净化", color: .green)
                            }
                            if rep?.hasColor == true { StatusBadge(text: "含彩色表", color: .pink) }
                        }
                        if let missing = rep?.missingTables, !missing.isEmpty {
                            Text("缺失关键表：\(missing.joined(separator: ", "))")
                                .font(.caption)
                                .foregroundColor(.red)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Live CoreText Color Preview

    private var previewSection: some View {
        VStack(spacing: 14) {
            StudioCard {
                FileSelectCard(
                    icon: "eye.fill",
                    title: previewFontName.isEmpty ? "选取字体进行真机 CoreText 预览" : previewFontName,
                    subtitle: "免安装直接调用苹果 CoreText 光栅化内核实时渲染",
                    accent: .blue
                ) {
                    showPreviewPicker = true
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("预览字号大小").font(.subheadline)
                        Spacer()
                        Text("\(Int(fontSize)) pt").font(.subheadline.weight(.bold).monospacedDigit()).foregroundColor(.accentColor)
                    }
                    Slider(value: $fontSize, in: 12...64, step: 1)
                }

                Picker("改色模式", selection: $colorMode) {
                    ForEach(PreviewColorMode.allCases) { m in
                        Text(m.rawValue).tag(m)
                    }
                }
                .pickerStyle(.segmented)

                if colorMode == .uniform || colorMode == .digits {
                    ColorPicker(colorMode == .uniform ? "选择统一文字颜色" : "选择数字/符号高亮色", selection: $uniformColor)
                        .font(.subheadline)
                }

                TextEditor(text: $customText)
                    .frame(height: 82)
                    .padding(6)
                    .background(Color(UIColor.tertiarySystemFill))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            StudioCard {
                HStack {
                    Text("CoreText 实时排版视窗")
                        .font(.headline)
                    Spacer()
                    StatusBadge(text: previewCGFont == nil ? "系统默认字体" : "已加载自定义字体", color: previewCGFont == nil ? .secondary : .green)
                }

                coloredPreviewText
                    .font(FontStudioStore.swiftUIFont(from: previewCGFont, size: CGFloat(fontSize)))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .background(Color(UIColor.tertiarySystemFill))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
    }

    private var coloredPreviewText: Text {
        switch colorMode {
        case .defaultColor:
            return Text(customText).foregroundColor(.primary)
        case .uniform:
            return Text(customText).foregroundColor(uniformColor)
        case .rainbow:
            var combined = Text("")
            for (idx, ch) in customText.enumerated() {
                let c = rainbowColors[idx % rainbowColors.count]
                combined = combined + Text(String(ch)).foregroundColor(c)
            }
            return combined
        case .digits:
            var combined = Text("")
            for ch in customText {
                let isHighlight = ch.isNumber || ".,:;!?+-/*@#%&()[]{}。，：；！？".contains(ch)
                combined = combined + Text(String(ch)).foregroundColor(isHighlight ? uniformColor : .primary)
            }
            return combined
        }
    }

    private func infoRow(_ k: String, _ v: String) -> some View {
        HStack {
            Text(k).font(.footnote).foregroundColor(.secondary)
            Spacer()
            Text(v).font(.footnote.weight(.semibold))
        }
    }

    private func runInspect(_ file: PickedFile) {
        isProcessing = true
        inspectFileName = file.name
        inspectFileSize = file.data.count
        Task {
            do {
                let res = try await JSEngineBridge.shared.deepInspect(data: file.data, filename: file.name)
                inspectResult = res
                if let ttf = try? await JSEngineBridge.shared.previewTTFData(from: file.data) {
                    previewCGFont = FontStudioStore.makeCGFont(fromTTFData: ttf)
                    previewFontName = file.name
                }
                Haptics.success()
            } catch {
                errorMessage = error.localizedDescription
                Haptics.error()
            }
            isProcessing = false
        }
    }

    private func loadPreviewFont(_ file: PickedFile) {
        isProcessing = true
        Task {
            do {
                let ttf = try await JSEngineBridge.shared.previewTTFData(from: file.data)
                previewCGFont = FontStudioStore.makeCGFont(fromTTFData: ttf)
                previewFontName = file.name
                Haptics.success()
            } catch {
                errorMessage = error.localizedDescription
                Haptics.error()
            }
            isProcessing = false
        }
    }
}
