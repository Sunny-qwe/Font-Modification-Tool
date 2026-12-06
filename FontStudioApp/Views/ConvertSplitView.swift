import SwiftUI
import CoreGraphics

private enum ContainerToolMode: String, CaseIterable, Identifiable {
    case modeA = "合并 TTC"
    case modeC = "单封装"
    case modeE = "批量归类"
    case split = "TTC 拆分"
    case mix = "混搭融合"
    case rename = "改名署名"

    var id: String { rawValue }
    var icon: String {
        switch self {
        case .modeA: return "square.stack.3d.up"
        case .modeC: return "shippingbox"
        case .modeE: return "folder.badge.gearshape"
        case .split: return "scissors"
        case .mix: return "shuffle"
        case .rename: return "tag"
        }
    }
}

private struct LoadedConvFont: Identifiable {
    let id = UUID()
    let name: String
    let data: Data
    let meta: FontMetadataResult
}

private struct BatchTTCOutput: Identifiable {
    let id = UUID()
    let filename: String
    let family: String
    let count: Int
    let data: Data
}

struct ConvertSplitView: View {
    @EnvironmentObject var store: FontStudioStore
    @State private var mode: ContainerToolMode = .modeA

    // Convert state
    @State private var showConvPicker = false
    @State private var convFiles: [LoadedConvFont] = []
    @State private var isProcessing = false
    @State private var singleTTCResult: Data? = nil
    @State private var singleTTCInfo: String = ""
    @State private var batchResults: [BatchTTCOutput] = []

    // Split state
    @State private var showSplitPicker = false
    @State private var splitSourceFile: PickedFile? = nil
    @State private var splitMeta: FontMetadataResult? = nil
    @State private var selectedSplitIndices: Set<Int> = []
    @State private var extractedItems: [SplitFontItem] = []

    // Mix / Fusion state
    @State private var showMixMainPicker = false
    @State private var showMixAuxPicker = false
    @State private var mixMainFile: PickedFile? = nil
    @State private var mixMainMeta: FontMetadataResult? = nil
    @State private var mixAuxFile: PickedFile? = nil
    @State private var mixAuxMeta: FontMetadataResult? = nil
    @State private var mixOptions = MixFontsOptions()
    @State private var mixResult: MixFontsResult? = nil
    @State private var mixPreviewCGFont: CGFont? = nil

    // Rename state
    @State private var showRenamePicker = false
    @State private var renameSourceFile: PickedFile? = nil
    @State private var nameMeta = FontNameMetadata()
    @State private var renameResult: RenameFontResult? = nil

    @State private var errorMessage: String? = nil

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 16) {
                    // Scrollable Apple Mode Pill Selector (6 tools)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(ContainerToolMode.allCases) { m in
                                let active = (mode == m)
                                Button {
                                    Haptics.light()
                                    withAnimation(.spring(response: 0.28, dampingFraction: 0.72)) {
                                        mode = m
                                    }
                                } label: {
                                    HStack(spacing: 5) {
                                        Image(systemName: m.icon)
                                            .font(.caption.weight(.semibold))
                                        Text(m.rawValue)
                                            .font(.subheadline.weight(.semibold))
                                    }
                                    .foregroundColor(active ? .white : .primary)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                    .background(
                                        Group {
                                            if active {
                                                LinearGradient(colors: [.blue, .indigo], startPoint: .leading, endPoint: .trailing)
                                            } else {
                                                Color(UIColor.secondarySystemGroupedBackground)
                                            }
                                        }
                                    )
                                    .clipShape(Capsule())
                                    .shadow(color: active ? Color.blue.opacity(0.25) : Color.black.opacity(0.04), radius: 4, y: 2)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 2)
                    }

                    switch mode {
                    case .split:
                        splitSection
                    case .mix:
                        mixSection
                    case .rename:
                        renameSection
                    default:
                        convertSection
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 100)
            }
            .background(Color(UIColor.systemGroupedBackground))
            .navigationTitle("字体容器与工坊")
            .studioToolbar()
        }
        .navigationViewStyle(.stack)
        .sheet(isPresented: $showConvPicker) {
            DocumentPicker(allowMultiple: mode != .modeC) { files in loadConvertFiles(files) }
        }
        .sheet(isPresented: $showSplitPicker) {
            DocumentPicker(allowMultiple: false) { files in
                if let first = files.first { loadSplitFile(first) }
            }
        }
        .sheet(isPresented: $showMixMainPicker) {
            DocumentPicker(allowMultiple: false) { files in
                if let first = files.first { loadMixMain(first) }
            }
        }
        .sheet(isPresented: $showMixAuxPicker) {
            DocumentPicker(allowMultiple: false) { files in
                if let first = files.first { loadMixAux(first) }
            }
        }
        .sheet(isPresented: $showRenamePicker) {
            DocumentPicker(allowMultiple: false) { files in
                if let first = files.first { loadRenameFile(first) }
            }
        }
        .alert("处理提示", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("好的", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
        .onChange(of: store.routedSequence) { _ in
            if let routed = store.routedFile, routed.tab == 0 {
                if routed.file.name.lowercased().hasSuffix(".ttc") {
                    mode = .split
                    loadSplitFile(routed.file)
                } else {
                    mode = .rename
                    loadRenameFile(routed.file)
                }
            }
        }
    }

    // MARK: - Convert Section (Mode A / C / E)

    private var convertSection: some View {
        VStack(spacing: 14) {
            StudioCard {
                HStack {
                    Label(modeTitle, systemImage: "info.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(.accentColor)
                    Spacer()
                    StatusBadge(text: store.shareTables ? "表共享去重" : "独立表", color: .green)
                }
                Text(modeDescription)
                    .font(.footnote)
                    .foregroundColor(.secondary)
            }

            StudioCard {
                HStack {
                    Text("选取字体文件").font(.headline)
                    Spacer()
                    StatusBadge(text: "\(convFiles.count) 个文件", color: .blue)
                }

                FileSelectCard(
                    icon: "folder.badge.plus",
                    title: mode == .modeC ? "选取单个 .ttf 字体文件" : "从「文件」多选 .ttf 字体",
                    subtitle: "纯本地沙盒计算 · 自动校验表结构与 UPM",
                    accent: .accentColor
                ) { showConvPicker = true }

                if !convFiles.isEmpty {
                    VStack(spacing: 8) {
                        ForEach(convFiles) { item in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.meta.fonts.first?.fullName ?? item.name).font(.subheadline.weight(.semibold))
                                    Text("\(item.name) · 家族: \(item.meta.fonts.first?.family ?? "-") · UPM \(item.meta.fonts.first?.upm ?? 1000)")
                                        .font(.caption).foregroundColor(.secondary)
                                }
                                Spacer()
                                StatusBadge(text: formatByteSize(item.data.count), color: .green)
                            }
                            .padding(.vertical, 6)
                            Divider()
                        }
                    }

                    PrimaryActionButton(
                        title: modeActionTitle,
                        icon: mode == .modeE ? "shippingbox.fill" : "wand.and.stars",
                        isLoading: isProcessing
                    ) { runConvert() }
                }
            }

            if let ttcData = singleTTCResult, mode != .modeE {
                StudioCard {
                    HStack {
                        Label("合成校验通过", systemImage: "checkmark.seal.fill").font(.headline).foregroundColor(.green)
                        Spacer()
                        StatusBadge(text: formatByteSize(ttcData.count), color: .green)
                    }
                    Text(singleTTCInfo).font(.footnote).foregroundColor(.secondary)
                    PrimaryActionButton(title: "保存 TTC 到 iPhone「文件」", icon: "square.and.arrow.up", color: .green) {
                        _ = try? store.saveAndShare(data: ttcData, filename: "Collection_iOS.ttc")
                    }
                }
            }

            if !batchResults.isEmpty && mode == .modeE {
                StudioCard {
                    HStack {
                        Label("按家族归类完成", systemImage: "checkmark.seal.fill").font(.headline).foregroundColor(.green)
                        Spacer()
                        StatusBadge(text: "\(batchResults.count) 个家族 TTC", color: .green)
                    }
                    ForEach(batchResults) { item in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.filename).font(.subheadline.weight(.semibold))
                                Text("含 \(item.count) 款字重 · \(formatByteSize(item.data.count))").font(.caption).foregroundColor(.secondary)
                            }
                            Spacer()
                            Button("保存") {
                                _ = try? store.saveAndShare(data: item.data, filename: item.filename)
                            }
                            .buttonStyle(.borderedProminent).tint(.green).controlSize(.small)
                        }
                        Divider()
                    }
                    PrimaryActionButton(title: "一键打包全部归类 TTC 为 ZIP", icon: "archivebox.fill", color: .green, isLoading: isProcessing) {
                        downloadBatchZip()
                    }
                }
            }
        }
    }

    // MARK: - Split Section

    private var splitSection: some View {
        VStack(spacing: 14) {
            StudioCard {
                Label("TTC 拆分提取（模式 B 全量 / 模式 D 精选）", systemImage: "scissors")
                    .font(.subheadline.weight(.semibold)).foregroundColor(.orange)
                Text("无损解包复合 .ttc 合集，可自由勾选特定字重单独导出，或一键全量拆包打包为标准 CRC32 UTF-8 ZIP。")
                    .font(.footnote).foregroundColor(.secondary)
            }

            StudioCard {
                FileSelectCard(
                    icon: "tray.and.arrow.up.fill",
                    title: splitSourceFile?.name ?? "选取 .ttc 字体合集文件",
                    subtitle: "支持苹果 36 款 PingFang.ttc 或任意多字重合集",
                    accent: .orange
                ) { showSplitPicker = true }

                if let meta = splitMeta {
                    HStack {
                        Text("共识别 \(meta.fontCount) 款子字体").font(.subheadline.weight(.semibold))
                        Spacer()
                        Button(selectedSplitIndices.count == meta.fontCount ? "取消全选" : "全选") {
                            if selectedSplitIndices.count == meta.fontCount { selectedSplitIndices.removeAll() }
                            else { selectedSplitIndices = Set(meta.fonts.map { $0.index }) }
                        }
                        .font(.footnote.weight(.semibold))
                    }

                    VStack(spacing: 6) {
                        ForEach(meta.fonts) { sf in
                            Button {
                                Haptics.light()
                                if selectedSplitIndices.contains(sf.index) { selectedSplitIndices.remove(sf.index) }
                                else { selectedSplitIndices.insert(sf.index) }
                            } label: {
                                HStack {
                                    Image(systemName: selectedSplitIndices.contains(sf.index) ? "checkmark.circle.fill" : "circle")
                                        .foregroundColor(selectedSplitIndices.contains(sf.index) ? .accentColor : .secondary)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("#\(sf.index + 1) · \(sf.fullName)").font(.subheadline.weight(.medium)).foregroundColor(.primary)
                                        Text("\(sf.subfamily) · \(sf.glyphCount) 字形 · UPM \(sf.upm)").font(.caption).foregroundColor(.secondary)
                                    }
                                    Spacer()
                                }.padding(.vertical, 4)
                            }.buttonStyle(.plain)
                            Divider()
                        }
                    }

                    PrimaryActionButton(
                        title: selectedSplitIndices.isEmpty ? "全量拆包全部 \(meta.fontCount) 款字体" : "提取已勾选的 \(selectedSplitIndices.count) 款字体",
                        icon: "arrow.down.doc.fill", color: .orange, isLoading: isProcessing
                    ) { runSplit() }
                }
            }

            if !extractedItems.isEmpty {
                StudioCard {
                    Label("提取完成 (\(extractedItems.count) 款)", systemImage: "checkmark.seal.fill").font(.headline).foregroundColor(.green)
                    ForEach(extractedItems) { item in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.name).font(.subheadline.weight(.medium))
                                Text(formatByteSize(item.data.count)).font(.caption).foregroundColor(.secondary)
                            }
                            Spacer()
                            Button("保存") { _ = try? store.saveAndShare(data: item.data, filename: item.name) }
                                .buttonStyle(.borderedProminent).tint(.green).controlSize(.small)
                        }
                        Divider()
                    }
                    PrimaryActionButton(title: "一键打包全部为标准 ZIP", icon: "archivebox.fill", color: .green, isLoading: isProcessing) {
                        downloadSplitZip()
                    }
                }
            }
        }
    }

    // MARK: - Mix / Fusion Section (中英/数字混搭融合)

    private var mixSection: some View {
        VStack(spacing: 14) {
            StudioCard {
                HStack {
                    Label("中英 / 数字混搭融合工坊", systemImage: "shuffle")
                        .font(.subheadline.weight(.semibold)).foregroundColor(.purple)
                    Spacer()
                    StatusBadge(text: "自动 UPM 对齐", color: .purple)
                }
                Text("保留主字体的全部汉字，把辅助字体的英文字母、阿拉伯数字或标点无损移植替换进去（自动换算 UPM 1000 / 2048 比例），0.3 秒即可合成专属混搭神仙字体！")
                    .font(.footnote).foregroundColor(.secondary)
            }

            StudioCard {
                Text("1. 选取主中文字体 (A)").font(.headline)
                FileSelectCard(
                    icon: "character.textbox",
                    title: mixMainFile?.name ?? "选取主字体 (.ttf / .ttc，如苹方)",
                    subtitle: mixMainMeta.map { "\($0.fonts.first?.fullName ?? "") · UPM \($0.fonts.first?.upm ?? 1000)" } ?? "保留该字体的全部中文与基础结构",
                    accent: .blue
                ) { showMixMainPicker = true }

                Text("2. 选取辅助英数/符号字体 (B)").font(.headline).padding(.top, 4)
                FileSelectCard(
                    icon: "textformat.abc.dottedunderline",
                    title: mixAuxFile?.name ?? "选取辅助英文字体 (.ttf，如 SFUI / DIN)",
                    subtitle: mixAuxMeta.map { "\($0.fonts.first?.fullName ?? "") · UPM \($0.fonts.first?.upm ?? 1000)" } ?? "将此字体的英文字母 / 数字 / 标点移植进主字体",
                    accent: .purple
                ) { showMixAuxPicker = true }
            }

            if mixMainFile != nil && mixAuxFile != nil {
                StudioCard {
                    Text("3. 选择移植范围与对齐微调").font(.headline)
                    Toggle("移植英文字母 (A-Z / a-z)", isOn: $mixOptions.replaceLatin).font(.subheadline)
                    Toggle("移植阿拉伯数字 (0-9)", isOn: $mixOptions.replaceDigits).font(.subheadline)
                    Toggle("移植常用英文标点符号", isOn: $mixOptions.replacePunct).font(.subheadline)
                    Toggle("移植全角字母与全角数字", isOn: $mixOptions.replaceFullwidth).font(.subheadline)

                    Divider()

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("移植英数大小微调").font(.subheadline)
                            Spacer()
                            Text("\(Int(mixOptions.scalePct))%").font(.subheadline.weight(.bold).monospacedDigit()).foregroundColor(.purple)
                        }
                        Slider(value: $mixOptions.scalePct, in: 70...130, step: 1)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("移植基线上下对齐偏移").font(.subheadline)
                            Spacer()
                            Text("\(mixOptions.yOffset >= 0 ? "+" : "")\(mixOptions.yOffset) 单位").font(.subheadline.weight(.bold).monospacedDigit()).foregroundColor(.purple)
                        }
                        Slider(value: Binding(get: { Double(mixOptions.yOffset) }, set: { mixOptions.yOffset = Int($0) }), in: -150...150, step: 5)
                    }

                    PrimaryActionButton(title: "一键执行中英混搭融合", icon: "sparkles", color: .purple, isLoading: isProcessing) {
                        runMixFonts()
                    }
                }
            }

            if let res = mixResult {
                StudioCard {
                    HStack {
                        Label("混搭融合完成", systemImage: "checkmark.seal.fill").font(.headline).foregroundColor(.green)
                        Spacer()
                        StatusBadge(text: "移植 \(res.replacedCount) 字形 · \(String(format: "%.2fs", res.elapsed))", color: .green)
                    }
                    Text("中英混排 CoreText 实时效果：").font(.caption).foregroundColor(.secondary)
                    Text("永和九年，岁在癸丑。\nHello World 2026 · 14:58")
                        .font(FontStudioStore.swiftUIFont(from: mixPreviewCGFont, size: 22))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(Color(UIColor.tertiarySystemFill))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                    PrimaryActionButton(title: "保存混搭融合字体到 iPhone", icon: "square.and.arrow.up", color: .green) {
                        let ext = res.isTTC ? ".ttc" : ".ttf"
                        let base = ((mixMainFile?.name ?? "Font") as NSString).deletingPathExtension
                        _ = try? store.saveAndShare(data: res.data, filename: "\(base)_中英混搭\(ext)")
                    }
                }
            }
        }
    }

    // MARK: - Rename / Metadata Section (改名署名)

    private var renameSection: some View {
        VStack(spacing: 14) {
            StudioCard {
                Label("字体名称与署名修改（OpenType name 表）", systemImage: "tag.fill")
                    .font(.subheadline.weight(.semibold)).foregroundColor(.teal)
                Text("自定义修改字体的家族名、显示名、PostScript 名、版本号与个人版权署名（双平台中英文规范写入），解决软件重名冲突或打造个人专属署名版本。")
                    .font(.footnote).foregroundColor(.secondary)
            }

            StudioCard {
                FileSelectCard(
                    icon: "tag.circle.fill",
                    title: renameSourceFile?.name ?? "选取要改名的 .ttf / .ttc 字体",
                    subtitle: "导入后自动读取当前字体内部名称信息",
                    accent: .teal
                ) { showRenamePicker = true }

                if renameSourceFile != nil {
                    VStack(alignment: .leading, spacing: 10) {
                        nameField("字体家族名 (Family Name)", text: $nameMeta.family, placeholder: "如 MyCustomFont")
                        if !nameMeta.isTTC {
                            nameField("字重样式 (Subfamily)", text: $nameMeta.subfamily, placeholder: "如 Regular / Medium")
                            nameField("完整显示名 (Full Name)", text: $nameMeta.fullName, placeholder: "如 MyCustomFont Regular")
                        }
                        nameField("PostScript 英文唯一标识", text: $nameMeta.psName, placeholder: "仅英文字母数字横杠，如 MyFont-Regular")
                        nameField("版本号 (Version)", text: $nameMeta.version, placeholder: "Version 1.000")
                        nameField("个人署名 / 版权声明 (Copyright)", text: $nameMeta.copyright, placeholder: "如 Customized by ...")
                    }
                    .padding(.top, 4)

                    PrimaryActionButton(title: "写入新名称与署名", icon: "checkmark.circle.fill", color: .teal, isLoading: isProcessing) {
                        runRename()
                    }
                }
            }

            if let res = renameResult {
                StudioCard {
                    HStack {
                        Label("元数据重写完成", systemImage: "checkmark.seal.fill").font(.headline).foregroundColor(.green)
                        Spacer()
                        StatusBadge(text: String(format: "%.2fs", res.elapsed), color: .green)
                    }
                    Text("新家族名：\(res.family) · 校验和已全部重算完成")
                        .font(.footnote).foregroundColor(.secondary)
                    PrimaryActionButton(title: "保存改名后的字体到 iPhone", icon: "square.and.arrow.up", color: .green) {
                        let ext = res.isTTC ? ".ttc" : ".ttf"
                        let safe = store.sanitizeFilename("\(res.family)\(ext)")
                        _ = try? store.saveAndShare(data: res.data, filename: safe)
                    }
                }
            }
        }
    }

    private func nameField(_ label: String, text: Binding<String>, placeholder: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.caption.weight(.semibold)).foregroundColor(.secondary)
            TextField(placeholder, text: text)
                .textFieldStyle(.roundedBorder)
                .font(.subheadline)
        }
    }

    // MARK: - Actions

    private var modeTitle: String {
        switch mode {
        case .modeA: return "模式 A · 多 TTF 合并为 TTC"
        case .modeC: return "模式 C · 单 TTF 封装为 TTC"
        case .modeE: return "模式 E · 按字体家族智能归类打包"
        default: return ""
        }
    }

    private var modeDescription: String {
        switch mode {
        case .modeA: return "将多款独立 TTF 字重无损合并为单个标准 .ttc 合集，自动按完整校验和字节比对进行表共享去重。"
        case .modeC: return "将单个 .ttf 字体原样封装进 .ttc 容器头中，满足 iOS 16/17+ 特定替换环境的容器规范。"
        case .modeE: return "一次导入多款杂乱 TTF 字体，自动按字体家族名（Family）分组并各自生成独立 TTC，支持一键打包 ZIP。"
        default: return ""
        }
    }

    private var modeActionTitle: String {
        switch mode {
        case .modeA: return "一键合并并生成 TTC 合集"
        case .modeC: return "极速封装为单字体 TTC"
        case .modeE: return "按字体家族自动归类打包"
        default: return ""
        }
    }

    private func loadConvertFiles(_ files: [PickedFile]) {
        isProcessing = true
        Task {
            do {
                var loaded: [LoadedConvFont] = []
                for f in files {
                    let meta = try await JSEngineBridge.shared.parseMetadata(data: f.data, filename: f.name)
                    loaded.append(LoadedConvFont(name: f.name, data: f.data, meta: meta))
                }
                convFiles = loaded
                singleTTCResult = nil
                batchResults = []
                Haptics.success()
            } catch {
                errorMessage = error.localizedDescription
                Haptics.error()
            }
            isProcessing = false
        }
    }

    private func runConvert() {
        guard !convFiles.isEmpty else { return }
        isProcessing = true
        let share = store.shareTables
        Task {
            do {
                let t0 = CFAbsoluteTimeGetCurrent()
                if mode == .modeE {
                    var grouped: [String: [LoadedConvFont]] = [:]
                    for item in convFiles {
                        let fam = item.meta.fonts.first?.family.trimmingCharacters(in: .whitespacesAndNewlines)
                        let key = (fam?.isEmpty == false) ? fam! : "FontFamily"
                        grouped[key, default: []].append(item)
                    }
                    var outs: [BatchTTCOutput] = []
                    for (fam, items) in grouped.sorted(by: { $0.key < $1.key }) {
                        let ttc = try await JSEngineBridge.shared.mergeTTFsToTTC(buffers: items.map { $0.data }, shareTables: share)
                        let safe = store.sanitizeFilename("\(fam)_Collection.ttc")
                        outs.append(BatchTTCOutput(filename: safe, family: fam, count: items.count, data: ttc))
                    }
                    let elapsed = CFAbsoluteTimeGetCurrent() - t0
                    batchResults = outs
                    if let first = outs.first {
                        store.recordTask(mode: "模式 E · 批量按家族归类打包", summary: "归类生成 \(outs.count) 个家族 TTC", inputNames: convFiles.map { $0.name }, outputName: "\(outs.count) 个 TTC 合集", outputData: first.data, elapsed: elapsed)
                    }
                } else {
                    let target = (mode == .modeC) ? [convFiles[0].data] : convFiles.map { $0.data }
                    let ttc = try await JSEngineBridge.shared.mergeTTFsToTTC(buffers: target, shareTables: share)
                    let elapsed = CFAbsoluteTimeGetCurrent() - t0
                    singleTTCResult = ttc
                    singleTTCInfo = "成功打包 \(target.count) 款子字体 · 耗时 \(String(format: "%.2f", elapsed))s · \(share ? "共享表去重生效" : "独立表")"
                    store.recordTask(mode: mode == .modeC ? "模式 C · 单 TTF 封装 TTC" : "模式 A · 多 TTF 合并 TTC", summary: "合成 \(target.count) 款子字体 TTC", inputNames: convFiles.map { $0.name }, outputName: "Collection_iOS.ttc", outputData: ttc, elapsed: elapsed)
                }
                Haptics.success()
            } catch {
                errorMessage = error.localizedDescription
                Haptics.error()
            }
            isProcessing = false
        }
    }

    private func downloadBatchZip() {
        isProcessing = true
        Task {
            do {
                let zipData = try await JSEngineBridge.shared.buildZip(items: batchResults.map { ($0.filename, $0.data) })
                _ = try store.saveAndShare(data: zipData, filename: "Batch_Family_TTCs_iOS.zip")
            } catch { errorMessage = error.localizedDescription }
            isProcessing = false
        }
    }

    private func loadSplitFile(_ file: PickedFile) {
        isProcessing = true
        Task {
            do {
                let meta = try await JSEngineBridge.shared.parseMetadata(data: file.data, filename: file.name)
                if !meta.isTTC { throw EngineError.jsFailure("该文件不是标准 TTC 字体合集！") }
                splitSourceFile = file
                splitMeta = meta
                selectedSplitIndices = Set(meta.fonts.map { $0.index })
                extractedItems = []
                Haptics.success()
            } catch {
                errorMessage = error.localizedDescription
                Haptics.error()
            }
            isProcessing = false
        }
    }

    private func runSplit() {
        guard let src = splitSourceFile else { return }
        isProcessing = true
        let indices = selectedSplitIndices.isEmpty ? nil : selectedSplitIndices.sorted()
        Task {
            do {
                let t0 = CFAbsoluteTimeGetCurrent()
                let items = try await JSEngineBridge.shared.splitTTC(data: src.data, selectedIndices: indices)
                let elapsed = CFAbsoluteTimeGetCurrent() - t0
                extractedItems = items
                if let first = items.first {
                    store.recordTask(mode: "TTC 拆分提取", summary: "从 \(src.name) 提取 \(items.count) 款 TTF", inputNames: [src.name], outputName: "\(items.count) 款独立 TTF", outputData: first.data, elapsed: elapsed)
                }
                Haptics.success()
            } catch {
                errorMessage = error.localizedDescription
                Haptics.error()
            }
            isProcessing = false
        }
    }

    private func downloadSplitZip() {
        isProcessing = true
        Task {
            do {
                let zipData = try await JSEngineBridge.shared.buildZip(items: extractedItems.map { ($0.name, $0.data) })
                _ = try store.saveAndShare(data: zipData, filename: "Extracted_Fonts_iOS.zip")
            } catch { errorMessage = error.localizedDescription }
            isProcessing = false
        }
    }

    private func loadMixMain(_ file: PickedFile) {
        Task {
            do {
                mixMainMeta = try await JSEngineBridge.shared.parseMetadata(data: file.data, filename: file.name)
                mixMainFile = file
                mixResult = nil
                Haptics.success()
            } catch { errorMessage = error.localizedDescription }
        }
    }

    private func loadMixAux(_ file: PickedFile) {
        Task {
            do {
                mixAuxMeta = try await JSEngineBridge.shared.parseMetadata(data: file.data, filename: file.name)
                mixAuxFile = file
                mixResult = nil
                Haptics.success()
            } catch { errorMessage = error.localizedDescription }
        }
    }

    private func runMixFonts() {
        guard let mainF = mixMainFile, let auxF = mixAuxFile else { return }
        isProcessing = true
        Task {
            do {
                let res = try await JSEngineBridge.shared.mixFonts(mainData: mainF.data, auxData: auxF.data, options: mixOptions)
                let ttf = try await JSEngineBridge.shared.previewTTFData(from: res.data)
                mixPreviewCGFont = FontStudioStore.makeCGFont(fromTTFData: ttf)
                mixResult = res
                let ext = res.isTTC ? ".ttc" : ".ttf"
                let base = (mainF.name as NSString).deletingPathExtension
                store.recordTask(mode: "中英/数字混搭融合", summary: "从 \(auxF.name) 移植 \(res.replacedCount) 个字形至 \(mainF.name)", inputNames: [mainF.name, auxF.name], outputName: "\(base)_中英混搭\(ext)", outputData: res.data, elapsed: res.elapsed)
                Haptics.success()
            } catch {
                errorMessage = error.localizedDescription
                Haptics.error()
            }
            isProcessing = false
        }
    }

    private func loadRenameFile(_ file: PickedFile) {
        isProcessing = true
        Task {
            do {
                let names = try await JSEngineBridge.shared.getFontNames(data: file.data)
                renameSourceFile = file
                nameMeta = names
                renameResult = nil
                Haptics.success()
            } catch {
                errorMessage = error.localizedDescription
                Haptics.error()
            }
            isProcessing = false
        }
    }

    private func runRename() {
        guard let src = renameSourceFile else { return }
        isProcessing = true
        Task {
            do {
                let res = try await JSEngineBridge.shared.editFontMetadata(data: src.data, meta: nameMeta)
                renameResult = res
                let ext = res.isTTC ? ".ttc" : ".ttf"
                store.recordTask(mode: "字体元数据改名署名", summary: "改名为 \(res.family) (\(nameMeta.version))", inputNames: [src.name], outputName: "\(res.family)\(ext)", outputData: res.data, elapsed: res.elapsed)
                Haptics.success()
            } catch {
                errorMessage = error.localizedDescription
                Haptics.error()
            }
            isProcessing = false
        }
    }
}
