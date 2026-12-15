import SwiftUI
import CoreGraphics
import UIKit

private enum InspectTabMode: String, CaseIterable, Identifiable {
    case inspect = "深度体检"
    case preview = "实景预览"
    case missing = "缺字检测"
    var id: String { rawValue }
}

private enum PreviewSceneMode: String, CaseIterable, Identifiable {
    case lockScreen = "锁屏双字"
    case wechat = "微信聊天"
    case iosSettings = "系统设置"
    case smallText = "小字测试"
    case colorFree = "自由改色"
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

    // Preview state (dual-font support: main Chinese + optional SFUI clock font!)
    @State private var showPreviewPicker = false
    @State private var showClockFontPicker = false
    @State private var previewFontName: String = ""
    @State private var previewCGFont: CGFont? = nil
    @State private var clockFontName: String = ""
    @State private var clockCGFont: CGFont? = nil
    @State private var sceneMode: PreviewSceneMode = .lockScreen

    @State private var fontSize: Double = 24
    @State private var customText: String = "天地玄黄，宇宙洪荒。日月盈昃，辰宿列张。落霞与孤鹜齐飞，秋水共长天一色。\nHello World 0123456789"
    @State private var colorMode: PreviewColorMode = .defaultColor
    @State private var uniformColor: Color = .blue

    // Missing glyph checker state
    @State private var showMissingPicker = false
    @State private var missingSourceFile: PickedFile? = nil
    @State private var checkText: String = MissingPresets.commonHanzi
    @State private var missingResult: MissingCharsResult? = nil
    @State private var copiedMissing = false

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

                    switch tabMode {
                    case .inspect:
                        inspectSection
                    case .preview:
                        previewSection
                    case .missing:
                        missingSection
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 100)
            }
            .background(Color(UIColor.systemGroupedBackground))
            .navigationTitle("体检与实景预览")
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
        .sheet(isPresented: $showClockFontPicker) {
            DocumentPicker(allowMultiple: false) { files in
                if let f = files.first { loadClockFont(f) }
            }
        }
        .sheet(isPresented: $showMissingPicker) {
            DocumentPicker(allowMultiple: false) { files in
                if let f = files.first {
                    missingSourceFile = f
                    runMissingCheck()
                }
            }
        }
        .alert("检测提示", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("好的", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
        .onChange(of: store.routedSequence) { _ in
            if let routed = store.routedFile, routed.tab == 4 {
                missingSourceFile = routed.file
                runInspect(routed.file)
            }
        }
    }

    // MARK: - 1. Deep Quality Inspection

    private var inspectSection: some View {
        VStack(spacing: 14) {
            StudioCard {
                FileSelectCard(
                    icon: "checkmark.shield.fill",
                    title: inspectFileName.isEmpty ? "选取任意字体执行深度体检" : inspectFileName,
                    subtitle: "扫描 SHA-256 指纹、8 项核心表、可变轴 fvar、Hinting、彩色表与复合字形",
                    accent: .teal
                ) { showInspectPicker = true }

                if isProcessing {
                    HStack {
                        ProgressView()
                        Text("正在执行全表深度扫描与 SHA-256 运算...").font(.caption).foregroundColor(.secondary)
                    }
                }
            }

            if let res = inspectResult {
                StudioCard {
                    HStack {
                        Label("文件指纹与摘要", systemImage: "doc.badge.gearshape").font(.headline)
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
                            }.font(.caption.weight(.semibold))
                        }
                        Text(res.sha256).font(.system(size: 10.5, design: .monospaced)).foregroundColor(.secondary).textSelection(.enabled)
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
                            Text("#\(sf.index + 1) · \(sf.fullName)").font(.subheadline.weight(.bold))
                            Spacer()
                            StatusBadge(text: status, color: statusColor)
                        }
                        infoRow("字体家族 / 样式", "\(sf.family) · \(sf.subfamily)")
                        infoRow("原生字重 (OS/2)", "\(sf.weightClass) · \(sf.weightLabel)")
                        infoRow("基准 UPM / 字形数", "UPM \(sf.upm) · \(sf.glyphCount) 字形")
                        infoRow("上下基线 / 平均字宽", "上 \(sf.ascender) / 下 \(sf.descender) · 宽 \(sf.avgCharWidth > 0 ? "\(sf.avgCharWidth)" : "—")")
                        infoRow("轮廓格式 / 数据表", "\(rep?.outlineFormat ?? sf.outlineFormat) (\(rep?.tableCount ?? sf.tableCount) 表)")
                        infoRow("复合字形数量", "\(rep?.compositeCount ?? 0) 个")
                        HStack(spacing: 6) {
                            if rep?.isVariable == true { StatusBadge(text: "可变字体 fvar", color: .purple) }
                            if rep?.hasHinting == true { StatusBadge(text: "含 Hinting 指令", color: .orange) }
                            else { StatusBadge(text: "Hinting 已净化", color: .green) }
                            if rep?.hasColor == true { StatusBadge(text: "含彩色表", color: .pink) }
                        }
                        if let missing = rep?.missingTables, !missing.isEmpty {
                            Text("缺失关键表：\(missing.joined(separator: ", "))").font(.caption).foregroundColor(.red)
                        }
                    }
                }
            }
        }
    }

    // MARK: - 2. iOS Real-World Scene Sandbox Preview (Dual Font Support!)

    private var previewSection: some View {
        VStack(spacing: 14) {
            StudioCard {
                HStack(spacing: 10) {
                    Button {
                        Haptics.light()
                        showPreviewPicker = true
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: "character.book.closed.fill").font(.title3).foregroundColor(.blue)
                            Text(previewFontName.isEmpty ? "载入主字体" : previewFontName)
                                .font(.caption.weight(.semibold)).lineLimit(1).foregroundColor(.primary)
                            Text("中文 / 全局字体").font(.caption2).foregroundColor(.secondary)
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 12).padding(.horizontal, 8)
                        .background(Color.blue.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }.buttonStyle(.plain)

                    Button {
                        Haptics.light()
                        showClockFontPicker = true
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: "clock.fill").font(.title3).foregroundColor(.indigo)
                            Text(clockFontName.isEmpty ? "副字体 (可选)" : clockFontName)
                                .font(.caption.weight(.semibold)).lineLimit(1).foregroundColor(.primary)
                            Text("锁屏时钟 SFUI").font(.caption2).foregroundColor(.secondary)
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 12).padding(.horizontal, 8)
                        .background(Color.indigo.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }.buttonStyle(.plain)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(PreviewSceneMode.allCases) { s in
                            let active = (sceneMode == s)
                            Button {
                                Haptics.light()
                                withAnimation(.spring(response: 0.25)) { sceneMode = s }
                            } label: {
                                Text(s.rawValue)
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(active ? .white : .primary)
                                    .padding(.horizontal, 12).padding(.vertical, 7)
                                    .background(active ? Color.accentColor : Color(UIColor.tertiarySystemFill))
                                    .clipShape(Capsule())
                            }.buttonStyle(.plain)
                        }
                    }
                }
            }

            switch sceneMode {
            case .lockScreen:
                lockScreenPreviewCard
            case .wechat:
                wechatPreviewCard
            case .iosSettings:
                iosSettingsPreviewCard
            case .smallText:
                smallTextStressCard
            case .colorFree:
                freeColorPreviewCard
            }
        }
    }

    private var lockScreenPreviewCard: some View {
        let mainFont = previewCGFont
        let clkFont = clockCGFont ?? previewCGFont
        return VStack(spacing: 14) {
            VStack(spacing: 4) {
                Text("12月6日 星期日 · 丙午年十月廿八")
                    .font(FontStudioStore.swiftUIFont(from: mainFont, size: 17))
                    .foregroundColor(.white.opacity(0.9))
                Text("14:58")
                    .font(FontStudioStore.swiftUIFont(from: clkFont, size: 82))
                    .foregroundColor(.white)
                    .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
            }
            .padding(.top, 14)

            VStack(spacing: 10) {
                lockNotificationRow(app: "微信", time: "现在", title: "设计师小陈", body: "这套 90% 苹方配 SFUI 加粗时钟也太精致了吧！基线完全居中 👏", font: mainFont)
                lockNotificationRow(app: "日历", time: "15分钟前", title: "字体替换效果核验", body: "中英混排 Hello 2026 与锁屏数字比例协调无遮挡", font: mainFont)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .background(
            LinearGradient(
                colors: [Color(red: 0.08, green: 0.16, blue: 0.38), Color(red: 0.16, green: 0.34, blue: 0.68), Color(red: 0.10, green: 0.20, blue: 0.44)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: Color.blue.opacity(0.22), radius: 12, y: 5)
    }

    private func lockNotificationRow(app: String, time: String, title: String, body: String, font: CGFont?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(app).font(FontStudioStore.swiftUIFont(from: font, size: 12)).foregroundColor(.white.opacity(0.75))
                Spacer()
                Text(time).font(FontStudioStore.swiftUIFont(from: font, size: 11)).foregroundColor(.white.opacity(0.65))
            }
            Text(title).font(FontStudioStore.swiftUIFont(from: font, size: 15)).foregroundColor(.white)
            Text(body).font(FontStudioStore.swiftUIFont(from: font, size: 13.5)).foregroundColor(.white.opacity(0.92))
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.16))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var wechatPreviewCard: some View {
        let f = previewCGFont
        return StudioCard {
            HStack {
                Text("微信聊天气泡实景仿真").font(.headline)
                Spacer()
                StatusBadge(text: "16pt 标准字号", color: .green)
            }
            VStack(spacing: 12) {
                Text("14:58")
                    .font(FontStudioStore.swiftUIFont(from: f, size: 11.5))
                    .foregroundColor(.secondary)

                HStack(alignment: .top, spacing: 8) {
                    Circle().fill(Color.blue.opacity(0.2)).frame(width: 34, height: 34)
                        .overlay(Image(systemName: "person.fill").font(.caption).foregroundColor(.blue))
                    Text("新换的字体怎么样？看看中英文混排 iPhone 17 Pro 和数字 0123456789 会不会太挤或偏高？")
                        .font(FontStudioStore.swiftUIFont(from: f, size: 16))
                        .padding(10)
                        .background(Color(UIColor.systemBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    Spacer(minLength: 24)
                }

                HStack(alignment: .top, spacing: 8) {
                    Spacer(minLength: 24)
                    Text("非常舒服！字号刚刚好，行距和气泡垂直居中非常自然，一点也不糊 ✨")
                        .font(FontStudioStore.swiftUIFont(from: f, size: 16))
                        .foregroundColor(.black)
                        .padding(10)
                        .background(Color(red: 0.58, green: 0.92, blue: 0.42))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    Circle().fill(Color.green.opacity(0.25)).frame(width: 34, height: 34)
                        .overlay(Image(systemName: "face.smiling").font(.caption).foregroundColor(.green))
                }
            }
            .padding(12)
            .background(Color(UIColor.systemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }

    private var iosSettingsPreviewCard: some View {
        let f = previewCGFont
        return StudioCard {
            Text("iPhone 系统「设置」列表仿真").font(.headline)
            VStack(spacing: 0) {
                settingsMockRow(icon: "wifi", color: .blue, title: "无线局域网", value: "FontStudio_5G", font: f)
                Divider().padding(.leading, 44)
                settingsMockRow(icon: "bell.badge.fill", color: .red, title: "通知与状态栏", value: "已开启", font: f)
                Divider().padding(.leading, 44)
                settingsMockRow(icon: "textformat.size", color: .indigo, title: "显示与亮度", value: "90% 黄金字号", font: f)
                Divider().padding(.leading, 44)
                settingsMockRow(icon: "battery.100", color: .green, title: "电池健康度", value: "100%", font: f)
            }
            .padding(.horizontal, 8)
            .background(Color(UIColor.tertiarySystemFill))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    private func settingsMockRow(icon: String, color: Color, title: String, value: String, font: CGFont?) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.caption.weight(.bold))
                .foregroundColor(.white)
                .frame(width: 26, height: 26)
                .background(color)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            Text(title).font(FontStudioStore.swiftUIFont(from: font, size: 16))
            Spacer()
            Text(value).font(FontStudioStore.swiftUIFont(from: font, size: 14.5)).foregroundColor(.secondary)
            Image(systemName: "chevron.right").font(.caption2).foregroundColor(.secondary)
        }
        .padding(.vertical, 10)
    }

    private var smallTextStressCard: some View {
        let f = previewCGFont
        let sample = "繁简密排防粘连测试：饕餮鬱鬱蔥蔥，落霞与孤鹜齐飞，秋水共长天一色。0123456789 ABCDEFG"
        return StudioCard {
            Text("小字号笔画清晰度 / 防粘连压力测试").font(.headline)
            ForEach([10, 11, 12, 14, 16], id: \.self) { pt in
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(pt) pt").font(.caption2.weight(.bold)).foregroundColor(.accentColor)
                    Text(sample).font(FontStudioStore.swiftUIFont(from: f, size: CGFloat(pt)))
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(UIColor.tertiarySystemFill))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
        }
    }

    private var freeColorPreviewCard: some View {
        StudioCard {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("预览字号大小").font(.subheadline)
                    Spacer()
                    Text("\(Int(fontSize)) pt").font(.subheadline.weight(.bold).monospacedDigit()).foregroundColor(.accentColor)
                }
                Slider(value: $fontSize, in: 12...64, step: 1)
            }

            Picker("改色模式", selection: $colorMode) {
                ForEach(PreviewColorMode.allCases) { m in Text(m.rawValue).tag(m) }
            }.pickerStyle(.segmented)

            if colorMode == .uniform || colorMode == .digits {
                ColorPicker(colorMode == .uniform ? "选择统一文字颜色" : "选择数字/符号高亮色", selection: $uniformColor).font(.subheadline)
            }

            TextEditor(text: $customText)
                .frame(height: 76).padding(6)
                .background(Color(UIColor.tertiarySystemFill))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            coloredPreviewText
                .font(FontStudioStore.swiftUIFont(from: previewCGFont, size: CGFloat(fontSize)))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .background(Color(UIColor.tertiarySystemFill))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    // MARK: - 3. Missing Glyph Checker (缺字检测 · 杜绝豆腐块)

    private var missingSection: some View {
        VStack(spacing: 14) {
            StudioCard {
                Label("常用字缺字检测（提前排查 □□□ 豆腐块）", systemImage: "text.magnifyingglass")
                    .font(.subheadline.weight(.semibold)).foregroundColor(.orange)
                FileSelectCard(
                    icon: "doc.text.magnifyingglass",
                    title: missingSourceFile?.name ?? "选取字体扫描缺字情况",
                    subtitle: "纯本地扫描 cmap 映射表，毫秒级检测覆盖率",
                    accent: .orange
                ) { showMissingPicker = true }

                HStack(spacing: 6) {
                    presetTextChip("常用汉字 300字", text: MissingPresets.commonHanzi)
                    presetTextChip("全套标点符号", text: MissingPresets.allPunctuation)
                    presetTextChip("生僻 / 热词字", text: MissingPresets.rareAndTrending)
                }

                TextEditor(text: $checkText)
                    .frame(height: 84).padding(6)
                    .background(Color(UIColor.tertiarySystemFill))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                if missingSourceFile != nil {
                    PrimaryActionButton(title: "开始扫描缺字与覆盖率", icon: "magnifyingglass", color: .orange, isLoading: isProcessing) {
                        runMissingCheck()
                    }
                }
            }

            if let res = missingResult {
                StudioCard {
                    HStack {
                        Label("字符覆盖率报告", systemImage: res.missingCount == 0 ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                            .font(.headline)
                            .foregroundColor(res.missingCount == 0 ? .green : .orange)
                        Spacer()
                        StatusBadge(
                            text: String(format: "%.1f%%", res.coveragePct),
                            color: res.missingCount == 0 ? .green : (res.coveragePct > 90 ? .orange : .red)
                        )
                    }

                    ProgressView(value: res.coveragePct, total: 100.0)
                        .tint(res.missingCount == 0 ? .green : .orange)

                    HStack {
                        infoRow("检测不重复字符", "\(res.totalUnique) 个")
                        Spacer()
                        Text("已覆盖 \(res.presentCount) · 缺失 \(res.missingCount)")
                            .font(.caption.weight(.bold))
                            .foregroundColor(res.missingCount == 0 ? .green : .red)
                    }

                    if res.missingChars.isEmpty {
                        Text("🎉 太棒了！当前检测文案中全部字符均有对应字形，不会出现「口口口」豆腐块。")
                            .font(.footnote).foregroundColor(.green)
                    } else {
                        HStack {
                            Text("缺失字形明细（共 \(res.missingCount) 个）：").font(.caption.weight(.semibold)).foregroundColor(.secondary)
                            Spacer()
                            Button(copiedMissing ? "已复制 ✓" : "复制缺字") {
                                UIPasteboard.general.string = res.missingChars.map { $0.char }.joined()
                                copiedMissing = true
                                Haptics.light()
                                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copiedMissing = false }
                            }.font(.caption.weight(.semibold))
                        }
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 72))], spacing: 6) {
                            ForEach(res.missingChars.prefix(80)) { item in
                                VStack(spacing: 2) {
                                    Text(item.char).font(.headline).foregroundColor(.red)
                                    Text(item.codeHex).font(.system(size: 9, design: .monospaced)).foregroundColor(.secondary)
                                }
                                .frame(maxWidth: .infinity).padding(.vertical, 6)
                                .background(Color.red.opacity(0.08))
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                        }
                    }
                }
            }
        }
    }

    private func presetTextChip(_ title: String, text: String) -> some View {
        Button {
            Haptics.light()
            checkText = text
            if missingSourceFile != nil { runMissingCheck() }
        } label: {
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundColor(.orange)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 7)
                .background(Color.orange.opacity(0.12))
                .clipShape(Capsule())
        }.buttonStyle(.plain)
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
                combined = combined + Text(String(ch)).foregroundColor(rainbowColors[idx % rainbowColors.count])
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

    // MARK: - Actions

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
            } catch { errorMessage = error.localizedDescription }
            isProcessing = false
        }
    }

    private func loadClockFont(_ file: PickedFile) {
        isProcessing = true
        Task {
            do {
                let ttf = try await JSEngineBridge.shared.previewTTFData(from: file.data)
                clockCGFont = FontStudioStore.makeCGFont(fromTTFData: ttf)
                clockFontName = file.name
                Haptics.success()
            } catch { errorMessage = error.localizedDescription }
            isProcessing = false
        }
    }

    private func runMissingCheck() {
        guard let src = missingSourceFile else { return }
        isProcessing = true
        let txt = checkText
        Task {
            do {
                missingResult = try await JSEngineBridge.shared.checkMissingChars(data: src.data, text: txt)
                Haptics.success()
            } catch {
                errorMessage = error.localizedDescription
                Haptics.error()
            }
            isProcessing = false
        }
    }
}

private enum MissingPresets {
    static let commonHanzi = "的一是不了人我在有他这为之大来以个中上们到说国和地也子时道出而要于就下得可你年生自会那后能对着事其里所去行过家十用发天如然作方成者多日都三小军二无同么经法当起与好看学进种将还分此心前面又定见只主没公从知情意手气明高长正力文声水火风雷电雪雨花草树木山川湖海天地玄黄宇宙洪荒日月盈昃辰宿列张永和九年岁在癸丑微信苹果手机字体设置通知锁屏时间星期设置电池网络蓝牙亮度壁纸桌面图标快捷方式相册文件下载分享保存成功失败确认取消编辑删除复制粘贴搜索刷新返回完成"
    static let allPunctuation = "，。！？、；：“”‘’（）《》【】—…·￥~`!@#$%^&*()_+-=[]{}|;:'\",.<>?/0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz★☆♥♡♪♫✓✕➔→←↑↓°℃‰±×÷"
    static let rareAndTrending = "龘淼犇焱垚骉猋麤囧彧虓饕餮鬱蔥尷尬檸檬薔薇鞦韆囉嗦囉唆囉嗦啰嗦嗯呐哒咩哇塞绝绝子栓Q炫酷飒爽鎏金琥珀琉璃翡翠珊瑚玛瑙"
}
