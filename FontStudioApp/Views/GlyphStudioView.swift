import SwiftUI
import CoreGraphics

private enum GlyphStudioMode: String, CaseIterable, Identifiable {
    case transform = "参数微调"
    case image = "图片转字形"
    case clone = "轮廓克隆"
    var id: String { rawValue }
}

struct GlyphStudioView: View {
    @EnvironmentObject var store: FontStudioStore
    @State private var mode: GlyphStudioMode = .transform

    @State private var showFontPicker = false
    @State private var showPhotoPicker = false
    @State private var sourceFile: PickedFile? = nil
    @State private var sourceMeta: FontMetadataResult? = nil

    // Mode A: Single Glyph Transform
    @State private var targetChar: String = "永"
    @State private var locatedInfo: GlyphInspectInfo? = nil
    @State private var params = GlyphTransformParams()

    // Mode B: Image-to-Glyph
    @State private var imgTargetChar: String = "★"
    @State private var pickedImage: UIImage? = nil
    @State private var maskOutput: ImageMaskOutput? = nil
    @State private var imgThreshold: Double = 128
    @State private var imgSimplifyEps: Double = 1.2
    @State private var imgInvert: Bool = false

    // Mode C: Clone
    @State private var cloneSrcChar: String = "8"
    @State private var cloneDstChar: String = "0"

    @State private var isProcessing = false
    @State private var result: GlyphModResult? = nil
    @State private var previewCGFont: CGFont? = nil
    @State private var errorMessage: String? = nil

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 16) {
                    Picker("修符模式", selection: $mode) {
                        ForEach(GlyphStudioMode.allCases) { m in
                            Text(m.rawValue).tag(m)
                        }
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: mode) { _ in Haptics.light() }

                    StudioCard {
                        Text("1. 选取待修符字体")
                            .font(.headline)
                        FileSelectCard(
                            icon: "pencil.and.outline",
                            title: sourceFile?.name ?? "选取 .ttf 或 .ttc 字体文件",
                            subtitle: "支持单字体与 36 款苹方 TTC 合集",
                            accent: .purple
                        ) {
                            showFontPicker = true
                        }
                        if let meta = sourceMeta, let f0 = meta.fonts.first {
                            Text("已就绪：\(f0.fullName) · \(meta.isTTC ? "\(meta.fontCount) 款子字体" : "单字体") · UPM \(f0.upm)")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }

                    if sourceFile != nil {
                        switch mode {
                        case .transform:
                            transformPanel
                        case .image:
                            imageToGlyphPanel
                        case .clone:
                            clonePanel
                        }
                    }

                    if let res = result {
                        StudioCard {
                            HStack {
                                Label("字形修改校验通过", systemImage: "checkmark.seal.fill")
                                    .font(.headline)
                                    .foregroundColor(.green)
                                Spacer()
                                StatusBadge(text: String(format: "%.2fs", res.elapsed), color: .green)
                            }
                            Text(res.description)
                                .font(.footnote)
                                .foregroundColor(.secondary)

                            Text(res.sampleText)
                                .font(FontStudioStore.swiftUIFont(from: previewCGFont, size: 46))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 18)
                                .background(Color(UIColor.tertiarySystemFill))
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                            PrimaryActionButton(title: "保存修改后的字体到 iPhone", icon: "square.and.arrow.up", color: .green) {
                                saveResult(res)
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 100)
            }
            .background(Color(UIColor.systemGroupedBackground))
            .navigationTitle("单字深度修符")
            .studioToolbar()
        }
        .navigationViewStyle(.stack)
        .sheet(isPresented: $showFontPicker) {
            DocumentPicker(allowMultiple: false) { files in
                if let f = files.first { loadFont(f) }
            }
        }
        .sheet(isPresented: $showPhotoPicker) {
            PhotoPicker { image in
                pickedImage = image
                rebuildMask()
            }
        }
        .alert("修符提示", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("好的", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
        .onChange(of: store.routedSequence) { _ in
            if let routed = store.routedFile, routed.tab == 3 {
                loadFont(routed.file)
            }
        }
    }

    // MARK: - Subpanels

    private var transformPanel: some View {
        StudioCard {
            Text("2. 定位单字并调节几何参数")
                .font(.headline)

            HStack(spacing: 10) {
                TextField("输入单字或 U+6C38", text: $targetChar)
                    .textFieldStyle(.roundedBorder)
                    .font(.title3.weight(.semibold))
                Button("定位") {
                    locateGlyph()
                }
                .buttonStyle(.borderedProminent)
            }

            if let info = locatedInfo {
                if info.found {
                    HStack {
                        Image(systemName: "checkmark.circle.fill").foregroundColor(.green)
                        Text("「\(info.char)」GID #\(info.gid) · \(info.isComposite ? "复合字形(自动展开)" : "\(info.contours) 轮廓") · 进宽 \(info.aw)")
                            .font(.caption)
                    }
                } else {
                    Text("字体中未找到字符「\(info.char)」").font(.caption).foregroundColor(.red)
                }
            }

            sliderRow("独立缩放比例", "\(Int(params.scalePct))%", value: $params.scalePct, range: 30...250, step: 1)
            sliderRow("法向量粗细 (Bold)", "\(params.boldDelta >= 0 ? "+" : "")\(Int(params.boldDelta))", value: $params.boldDelta, range: -80...120, step: 5)
            sliderRow("单字圆润程度 (尖角变圆)", "\(Int(params.roundness))%", value: $params.roundness, range: 0...100, step: 5)

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("水平 X / 垂直 Y 偏移").font(.subheadline)
                    Spacer()
                    Text("X:\(params.xOffset) / Y:\(params.yOffset)").font(.caption.weight(.bold).monospacedDigit()).foregroundColor(.accentColor)
                }
                HStack {
                    Slider(value: Binding(get: { Double(params.xOffset) }, set: { params.xOffset = Int($0) }), in: -400...400, step: 10)
                    Slider(value: Binding(get: { Double(params.yOffset) }, set: { params.yOffset = Int($0) }), in: -400...400, step: 10)
                }
            }

            sliderRow("斜体倾斜角度", "\(Int(params.slantDeg))°", value: $params.slantDeg, range: -30...30, step: 1)
            sliderRow("进宽增量", "\(params.spacingDelta >= 0 ? "+" : "")\(params.spacingDelta)", value: Binding(get: { Double(params.spacingDelta) }, set: { params.spacingDelta = Int($0) }), range: -300...400, step: 10)

            HStack {
                Toggle("水平翻转", isOn: $params.flipH)
                Spacer(minLength: 16)
                Toggle("垂直翻转", isOn: $params.flipV)
            }
            .font(.subheadline)

            PrimaryActionButton(title: "执行单字物理轮廓变换", icon: "wand.and.rays", color: .purple, isLoading: isProcessing) {
                runSingleTransform()
            }
        }
    }

    private var imageToGlyphPanel: some View {
        StudioCard {
            HStack {
                Text("2. 图片矢量化写入字形")
                    .font(.headline)
                Spacer()
                StatusBadge(text: "CoreGraphics + RDP", color: .purple)
            }
            Text("从相册选择透明 PNG、手写签名或黑白图标，实时提取闭合矢量轮廓写入目标字符。")
                .font(.footnote)
                .foregroundColor(.secondary)

            HStack {
                Text("目标替换字符：").font(.subheadline)
                TextField("如 ★ / ♥ / A", text: $imgTargetChar)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 110)
            }

            FileSelectCard(
                icon: "photo.on.rectangle.angled",
                title: pickedImage == nil ? "从 iPhone 相册选取图片" : "重新选取相册图片",
                subtitle: "自动识别 Alpha 透明通道与灰度轮廓",
                accent: .pink
            ) {
                showPhotoPicker = true
            }

            if let prev = maskOutput?.previewImage {
                VStack(spacing: 6) {
                    Text("实时二值化矢量掩码预览（黑色区域转为字形笔画）")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Image(uiImage: prev)
                        .resizable()
                        .interpolation(.none)
                        .scaledToFit()
                        .frame(width: 150, height: 150)
                        .background(Color.white)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color.secondary.opacity(0.3)))
                }
                .frame(maxWidth: .infinity)
            }

            sliderRow("二值化阈值", "\(Int(imgThreshold))", value: $imgThreshold, range: 20...240, step: 1)
                .onChange(of: imgThreshold) { _ in rebuildMask() }

            sliderRow("RDP 平滑精度", String(format: "%.1f", imgSimplifyEps), value: $imgSimplifyEps, range: 0.5...4.0, step: 0.1)

            Toggle("反相黑白（黑底白图开启）", isOn: $imgInvert)
                .font(.subheadline)
                .onChange(of: imgInvert) { _ in rebuildMask() }

            PrimaryActionButton(title: "矢量化图片并写入目标字形", icon: "sparkles", color: .pink, isLoading: isProcessing) {
                runImageToGlyph()
            }
        }
    }

    private var clonePanel: some View {
        StudioCard {
            Text("2. 字符轮廓无损克隆替换")
                .font(.headline)
            Text("将「源字符」的完整 TrueType 轮廓与进宽无损复制，覆盖替换掉「目标字符」。")
                .font(.footnote)
                .foregroundColor(.secondary)

            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("源字符（复制谁）").font(.caption).foregroundColor(.secondary)
                    TextField("8", text: $cloneSrcChar)
                        .textFieldStyle(.roundedBorder)
                        .font(.title2.weight(.bold))
                        .multilineTextAlignment(.center)
                }
                Image(systemName: "arrow.right.circle.fill")
                    .font(.title2)
                    .foregroundColor(.accentColor)
                    .padding(.top, 16)
                VStack(alignment: .leading, spacing: 4) {
                    Text("目标字符（覆盖谁）").font(.caption).foregroundColor(.secondary)
                    TextField("0", text: $cloneDstChar)
                        .textFieldStyle(.roundedBorder)
                        .font(.title2.weight(.bold))
                        .multilineTextAlignment(.center)
                }
            }

            PrimaryActionButton(title: "一键克隆替换字形轮廓", icon: "doc.on.doc.fill", color: .purple, isLoading: isProcessing) {
                runClone()
            }
        }
    }

    private func sliderRow(_ title: String, _ valText: String, value: Binding<Double>, range: ClosedRange<Double>, step: Double) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(.subheadline)
                Spacer()
                Text(valText).font(.subheadline.weight(.bold).monospacedDigit()).foregroundColor(.accentColor)
            }
            Slider(value: value, in: range, step: step)
        }
    }

    // MARK: - Actions

    private func loadFont(_ file: PickedFile) {
        isProcessing = true
        Task {
            do {
                let meta = try await JSEngineBridge.shared.parseMetadata(data: file.data, filename: file.name)
                sourceFile = file
                sourceMeta = meta
                locatedInfo = nil
                result = nil
                Haptics.success()
            } catch {
                errorMessage = error.localizedDescription
            }
            isProcessing = false
        }
    }

    private func locateGlyph() {
        guard let src = sourceFile else { return }
        Task {
            do {
                locatedInfo = try await JSEngineBridge.shared.inspectGlyph(data: src.data, charInput: targetChar)
                Haptics.light()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func rebuildMask() {
        guard let img = pickedImage else { return }
        maskOutput = ImageMaskProcessor.process(image: img, threshold: Int(imgThreshold), invert: imgInvert)
    }

    private func runSingleTransform() {
        guard let src = sourceFile else { return }
        isProcessing = true
        Task {
            do {
                let res = try await JSEngineBridge.shared.transformSingleGlyph(data: src.data, charInput: targetChar, params: params)
                let ttf = try await JSEngineBridge.shared.previewTTFData(from: res.data)
                previewCGFont = FontStudioStore.makeCGFont(fromTTFData: ttf)
                result = res
                recordMod(src: src, res: res, modeName: "单字深度几何微调")
                Haptics.success()
            } catch {
                errorMessage = error.localizedDescription
                Haptics.error()
            }
            isProcessing = false
        }
    }

    private func runImageToGlyph() {
        guard let src = sourceFile else { return }
        guard let mask = maskOutput else {
            errorMessage = "请先从相册选取一张图片！"
            return
        }
        isProcessing = true
        Task {
            do {
                let res = try await JSEngineBridge.shared.applyImageMask(
                    data: src.data,
                    charInput: imgTargetChar,
                    mask: mask.maskData,
                    width: mask.width,
                    height: mask.height,
                    paddingPct: 0.08,
                    simplifyEps: imgSimplifyEps
                )
                let ttf = try await JSEngineBridge.shared.previewTTFData(from: res.data)
                previewCGFont = FontStudioStore.makeCGFont(fromTTFData: ttf)
                result = res
                recordMod(src: src, res: res, modeName: "图片转矢量字形 (Image-to-Glyph)")
                Haptics.success()
            } catch {
                errorMessage = error.localizedDescription
                Haptics.error()
            }
            isProcessing = false
        }
    }

    private func runClone() {
        guard let src = sourceFile else { return }
        isProcessing = true
        Task {
            do {
                let res = try await JSEngineBridge.shared.cloneGlyph(data: src.data, srcChar: cloneSrcChar, dstChar: cloneDstChar)
                let ttf = try await JSEngineBridge.shared.previewTTFData(from: res.data)
                previewCGFont = FontStudioStore.makeCGFont(fromTTFData: ttf)
                result = res
                recordMod(src: src, res: res, modeName: "单字轮廓克隆替换")
                Haptics.success()
            } catch {
                errorMessage = error.localizedDescription
                Haptics.error()
            }
            isProcessing = false
        }
    }

    private func recordMod(src: PickedFile, res: GlyphModResult, modeName: String) {
        let ext = res.isTTC ? ".ttc" : ".ttf"
        let base = (src.name as NSString).deletingPathExtension
        store.recordTask(
            mode: modeName,
            summary: res.description,
            inputNames: [src.name],
            outputName: "\(base)_\(res.fileTag)\(ext)",
            outputData: res.data,
            elapsed: res.elapsed
        )
    }

    private func saveResult(_ res: GlyphModResult) {
        let ext = res.isTTC ? ".ttc" : ".ttf"
        let base = ((sourceFile?.name ?? "Font") as NSString).deletingPathExtension
        _ = try? store.saveAndShare(data: res.data, filename: "\(base)_\(res.fileTag)\(ext)")
    }
}
