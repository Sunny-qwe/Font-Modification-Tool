import SwiftUI

private enum ContainerToolMode: String, CaseIterable, Identifiable {
    case modeA = "合并 TTC"
    case modeC = "单封装"
    case modeE = "批量归类"
    case split = "TTC 拆分"
    var id: String { rawValue }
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

    @State private var errorMessage: String? = nil

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 16) {
                    Picker("容器模式", selection: $mode) {
                        ForEach(ContainerToolMode.allCases) { m in
                            Text(m.rawValue).tag(m)
                        }
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: mode) { _ in Haptics.light() }

                    if mode == .split {
                        splitSection
                    } else {
                        convertSection
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 100)
            }
            .background(Color(UIColor.systemGroupedBackground))
            .navigationTitle("字体容器工作台")
            .studioToolbar()
        }
        .navigationViewStyle(.stack)
        .sheet(isPresented: $showConvPicker) {
            DocumentPicker(allowMultiple: mode != .modeC) { files in
                loadConvertFiles(files)
            }
        }
        .sheet(isPresented: $showSplitPicker) {
            DocumentPicker(allowMultiple: false) { files in
                if let first = files.first {
                    loadSplitFile(first)
                }
            }
        }
        .alert("处理提示", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("好的", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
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
                    Text("选取字体文件")
                        .font(.headline)
                    Spacer()
                    StatusBadge(text: "\(convFiles.count) 个文件", color: .blue)
                }

                FileSelectCard(
                    icon: "folder.badge.plus",
                    title: mode == .modeC ? "选取单个 .ttf 字体文件" : "从「文件」多选 .ttf 字体",
                    subtitle: "纯本地沙盒计算 · 自动校验表结构与 UPM",
                    accent: .accentColor
                ) {
                    showConvPicker = true
                }

                if !convFiles.isEmpty {
                    VStack(spacing: 8) {
                        ForEach(convFiles) { item in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.meta.fonts.first?.fullName ?? item.name)
                                        .font(.subheadline.weight(.semibold))
                                    Text("\(item.name) · 家族: \(item.meta.fonts.first?.family ?? "-") · UPM \(item.meta.fonts.first?.upm ?? 1000)")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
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
                    ) {
                        runConvert()
                    }
                }
            }

            if let ttcData = singleTTCResult, mode != .modeE {
                StudioCard {
                    HStack {
                        Label("合成校验通过", systemImage: "checkmark.seal.fill")
                            .font(.headline)
                            .foregroundColor(.green)
                        Spacer()
                        StatusBadge(text: formatByteSize(ttcData.count), color: .green)
                    }
                    Text(singleTTCInfo)
                        .font(.footnote)
                        .foregroundColor(.secondary)
                    PrimaryActionButton(title: "保存 TTC 到 iPhone「文件」", icon: "square.and.arrow.up", color: .green) {
                        _ = try? store.saveAndShare(data: ttcData, filename: "Collection_iOS.ttc")
                    }
                }
            }

            if !batchResults.isEmpty && mode == .modeE {
                StudioCard {
                    HStack {
                        Label("按家族归类完成", systemImage: "checkmark.seal.fill")
                            .font(.headline)
                            .foregroundColor(.green)
                        Spacer()
                        StatusBadge(text: "\(batchResults.count) 个家族 TTC", color: .green)
                    }
                    ForEach(batchResults) { item in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.filename)
                                    .font(.subheadline.weight(.semibold))
                                Text("含 \(item.count) 款字重 · \(formatByteSize(item.data.count))")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            Spacer()
                            Button("保存") {
                                _ = try? store.saveAndShare(data: item.data, filename: item.filename)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.green)
                            .controlSize(.small)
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

    // MARK: - Split Section (Mode B / D)

    private var splitSection: some View {
        VStack(spacing: 14) {
            StudioCard {
                Label("TTC 拆分提取（模式 B 全量 / 模式 D 精选）", systemImage: "scissors")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.orange)
                Text("无损解包复合 .ttc 合集，可自由勾选特定字重单独导出，或一键全量拆包打包为标准 CRC32 UTF-8 ZIP。")
                    .font(.footnote)
                    .foregroundColor(.secondary)
            }

            StudioCard {
                FileSelectCard(
                    icon: "tray.and.arrow.up.fill",
                    title: splitSourceFile?.name ?? "选取 .ttc 字体合集文件",
                    subtitle: "支持苹果 36 款 PingFang.ttc 或任意多字重合集",
                    accent: .orange
                ) {
                    showSplitPicker = true
                }

                if let meta = splitMeta {
                    HStack {
                        Text("共识别 \(meta.fontCount) 款子字体")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        Button(selectedSplitIndices.count == meta.fontCount ? "取消全选" : "全选") {
                            if selectedSplitIndices.count == meta.fontCount {
                                selectedSplitIndices.removeAll()
                            } else {
                                selectedSplitIndices = Set(meta.fonts.map { $0.index })
                            }
                        }
                        .font(.footnote.weight(.semibold))
                    }

                    VStack(spacing: 6) {
                        ForEach(meta.fonts) { sf in
                            Button {
                                Haptics.light()
                                if selectedSplitIndices.contains(sf.index) {
                                    selectedSplitIndices.remove(sf.index)
                                } else {
                                    selectedSplitIndices.insert(sf.index)
                                }
                            } label: {
                                HStack {
                                    Image(systemName: selectedSplitIndices.contains(sf.index) ? "checkmark.circle.fill" : "circle")
                                        .foregroundColor(selectedSplitIndices.contains(sf.index) ? .accentColor : .secondary)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("#\(sf.index + 1) · \(sf.fullName)")
                                            .font(.subheadline.weight(.medium))
                                            .foregroundColor(.primary)
                                        Text("\(sf.subfamily) · \(sf.glyphCount) 字形 · UPM \(sf.upm)")
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                    }
                                    Spacer()
                                }
                                .padding(.vertical, 4)
                            }
                            .buttonStyle(.plain)
                            Divider()
                        }
                    }

                    PrimaryActionButton(
                        title: selectedSplitIndices.isEmpty ? "全量拆包全部 \(meta.fontCount) 款字体" : "提取已勾选的 \(selectedSplitIndices.count) 款字体",
                        icon: "arrow.down.doc.fill",
                        color: .orange,
                        isLoading: isProcessing
                    ) {
                        runSplit()
                    }
                }
            }

            if !extractedItems.isEmpty {
                StudioCard {
                    HStack {
                        Label("提取完成 (\(extractedItems.count) 款)", systemImage: "checkmark.seal.fill")
                            .font(.headline)
                            .foregroundColor(.green)
                        Spacer()
                    }
                    ForEach(extractedItems) { item in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.name)
                                    .font(.subheadline.weight(.medium))
                                Text(formatByteSize(item.data.count))
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            Spacer()
                            Button("保存") {
                                _ = try? store.saveAndShare(data: item.data, filename: item.name)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.green)
                            .controlSize(.small)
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

    // MARK: - Helpers & Actions

    private var modeTitle: String {
        switch mode {
        case .modeA: return "模式 A · 多 TTF 合并为 TTC"
        case .modeC: return "模式 C · 单 TTF 封装为 TTC"
        case .modeE: return "模式 E · 按字体家族智能归类打包"
        case .split: return "TTC 拆分提取"
        }
    }

    private var modeDescription: String {
        switch mode {
        case .modeA: return "将多款独立 TTF 字重无损合并为单个标准 .ttc 合集，自动按完整校验和字节比对进行表共享去重。"
        case .modeC: return "将单个 .ttf 字体原样封装进 .ttc 容器头中，满足 iOS 16/17+ 特定替换环境的容器规范。"
        case .modeE: return "一次导入多款杂乱 TTF 字体，自动按字体家族名（Family）分组并各自生成独立 TTC，支持一键打包 ZIP。"
        case .split: return ""
        }
    }

    private var modeActionTitle: String {
        switch mode {
        case .modeA: return "一键合并并生成 TTC 合集"
        case .modeC: return "极速封装为单字体 TTC"
        case .modeE: return "按字体家族自动归类打包"
        case .split: return ""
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
                        store.recordTask(
                            mode: "模式 E · 批量按家族归类打包",
                            summary: "将 \(convFiles.count) 款字体自动归类为 \(outs.count) 个家族 TTC",
                            inputNames: convFiles.map { $0.name },
                            outputName: "\(outs.count) 个 TTC 合集",
                            outputData: first.data,
                            elapsed: elapsed
                        )
                    }
                } else {
                    let target = (mode == .modeC) ? [convFiles[0].data] : convFiles.map { $0.data }
                    let ttc = try await JSEngineBridge.shared.mergeTTFsToTTC(buffers: target, shareTables: share)
                    let elapsed = CFAbsoluteTimeGetCurrent() - t0
                    singleTTCResult = ttc
                    singleTTCInfo = "成功打包 \(target.count) 款子字体 · 耗时 \(String(format: "%.2f", elapsed))s · \(share ? "共享表去重生效" : "独立表")"
                    store.recordTask(
                        mode: mode == .modeC ? "模式 C · 单 TTF 封装 TTC" : "模式 A · 多 TTF 合并 TTC",
                        summary: "合成 \(target.count) 款子字体 TTC",
                        inputNames: convFiles.map { $0.name },
                        outputName: "Collection_iOS.ttc",
                        outputData: ttc,
                        elapsed: elapsed
                    )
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
            } catch {
                errorMessage = error.localizedDescription
            }
            isProcessing = false
        }
    }

    private func loadSplitFile(_ file: PickedFile) {
        isProcessing = true
        Task {
            do {
                let meta = try await JSEngineBridge.shared.parseMetadata(data: file.data, filename: file.name)
                if !meta.isTTC {
                    throw EngineError.jsFailure("该文件不是标准 TTC 字体合集！")
                }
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
                    store.recordTask(
                        mode: "TTC 拆分提取",
                        summary: "从 \(src.name) 成功提取 \(items.count) 款独立 TTF",
                        inputNames: [src.name],
                        outputName: "\(items.count) 款独立 TTF",
                        outputData: first.data,
                        elapsed: elapsed
                    )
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
            } catch {
                errorMessage = error.localizedDescription
            }
            isProcessing = false
        }
    }
}
