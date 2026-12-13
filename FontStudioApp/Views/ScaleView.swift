import SwiftUI
import CoreGraphics

private struct PreviewSheetTarget: Identifiable {
    let id = UUID()
    let imageName: String
    let title: String
}

struct ScaleView: View {
    @EnvironmentObject var store: FontStudioStore
    @State private var showPicker = false
    @State private var sourceFile: PickedFile? = nil
    @State private var sourceMeta: FontMetadataResult? = nil
    @State private var scalePct: Double = 90
    @State private var extraSpacing: Double = 0
    @State private var globalWeight: Double = 0
    @State private var globalRoundness: Double = 0
    @State private var globalYOffset: Double = 0
    @State private var isProcessing = false
    @State private var result: ScaleResult? = nil
    @State private var origCGFont: CGFont? = nil
    @State private var scaledCGFont: CGFont? = nil
    @State private var previewImage: PreviewSheetTarget? = nil
    @State private var errorMessage: String? = nil

    private let presets: [Int] = [70, 75, 80, 85, 90, 95, 100]

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 16) {
                    // Quick reference presets & 3 HD preview images
                    StudioCard {
                        HStack {
                            Label("iOS 17~26 推荐字号参考", systemImage: "sparkles")
                                .font(.headline)
                            Spacer()
                            StatusBadge(text: "真·物理轮廓", color: .green)
                        }
                        Text("点选档位可一键套用缩放比例，保持 UPM 恒定不变，杜绝基线错位。")
                            .font(.footnote)
                            .foregroundColor(.secondary)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(presets, id: \.self) { pct in
                                    let active = Int(scalePct) == pct
                                    Button {
                                        Haptics.light()
                                        withAnimation(.spring(response: 0.25)) {
                                            scalePct = Double(pct)
                                        }
                                    } label: {
                                        Text(pct == 90 ? "★ 90% 推荐" : "\(pct)%")
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundColor(active ? .white : .primary)
                                            .padding(.horizontal, 14)
                                            .padding(.vertical, 8)
                                            .background(
                                                Group {
                                                    if active {
                                                        LinearGradient(colors: [.blue, .indigo], startPoint: .leading, endPoint: .trailing)
                                                    } else {
                                                        Color(UIColor.tertiarySystemFill)
                                                    }
                                                }
                                            )
                                            .clipShape(Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.vertical, 2)
                        }

                        HStack(spacing: 8) {
                            previewThumbBtn("全景对比图", icon: "photo", color: .blue, file: "01_全字号全景排版对比总览图")
                            previewThumbBtn("锁屏时钟图", icon: "clock", color: .orange, file: "02_iOS锁屏大时钟各字号真实渲染效果图")
                            previewThumbBtn("微信气泡图", icon: "bubble.left.and.bubble.right", color: .green, file: "03_系统菜单与微信聊天排版实景效果图")
                        }
                    }

                    // File picker
                    StudioCard {
                        Text("选取待缩放字体")
                            .font(.headline)

                        FileSelectCard(
                            icon: "doc.text.fill",
                            title: sourceFile?.name ?? "选取 .ttf 或 .ttc 字体文件",
                            subtitle: "支持 36 款苹方 TTC 合集 · 0.8s 秒级共享表重建",
                            accent: .blue
                        ) {
                            showPicker = true
                        }

                        if let meta = sourceMeta, let f0 = meta.fonts.first {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(f0.fullName).font(.subheadline.weight(.semibold))
                                    Text("\(meta.isTTC ? "\(meta.fontCount) 款子字体" : "单字体") · \(f0.glyphCount) 字形 · UPM \(f0.upm)")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                                Spacer()
                                StatusBadge(text: f0.outlineFormat, color: .blue)
                            }
                            .padding(.top, 4)
                        }
                    }

                    // Sliders
                    if sourceFile != nil {
                        StudioCard {
                            HStack {
                                Text("字号 · 粗细 · 圆润 · 基线")
                                    .font(.headline)
                                Spacer()
                                Button("重置") {
                                    Haptics.light()
                                    scalePct = 100
                                    globalWeight = 0
                                    globalRoundness = 0
                                    extraSpacing = 0
                                    globalYOffset = 0
                                }
                                .font(.caption.weight(.semibold))
                            }

                            // Style quick presets (Weight + Roundness + Size)
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    stylePresetPill("🫧 软萌圆体", pct: 95, w: 8, round: 75, color: .pink)
                                    stylePresetPill("🧁 极圆胖嘟嘟", pct: 95, w: 18, round: 100, color: .purple)
                                    stylePresetPill("💪 饱满加粗", pct: 100, w: 22, round: 15, color: .orange)
                                    stylePresetPill("✨ 纤细秀气", pct: 95, w: -14, round: 10, color: .teal)
                                    stylePresetPill("⭐ 90%原味", pct: 90, w: 0, round: 0, color: .blue)
                                }
                                .padding(.vertical, 2)
                            }

                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Label("1. 字形缩放比例", systemImage: "arrow.up.left.and.arrow.down.right")
                                        .font(.subheadline.weight(.medium))
                                    Spacer()
                                    Text("\(Int(scalePct))%")
                                        .font(.subheadline.weight(.bold).monospacedDigit())
                                        .foregroundColor(.accentColor)
                                }
                                Slider(value: $scalePct, in: 50...150, step: 1)
                            }

                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Label("2. 字体粗细调节（变细 / 加粗）", systemImage: "bold")
                                        .font(.subheadline.weight(.medium))
                                    Spacer()
                                    Text(weightLabelText)
                                        .font(.subheadline.weight(.bold).monospacedDigit())
                                        .foregroundColor(.orange)
                                }
                                Slider(value: $globalWeight, in: -50...80, step: 2)
                                    .tint(.orange)
                            }

                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Label("3. 字体圆润程度（尖角变圆体）", systemImage: "circle.dashed")
                                        .font(.subheadline.weight(.medium))
                                    Spacer()
                                    Text("\(Int(globalRoundness))%")
                                        .font(.subheadline.weight(.bold).monospacedDigit())
                                        .foregroundColor(.pink)
                                }
                                Slider(value: $globalRoundness, in: 0...100, step: 5)
                                    .tint(.pink)
                            }

                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text("4. 额外字间距增量")
                                        .font(.subheadline)
                                    Spacer()
                                    Text("\(extraSpacing >= 0 ? "+" : "")\(Int(extraSpacing)) 单位")
                                        .font(.subheadline.weight(.bold).monospacedDigit())
                                        .foregroundColor(.accentColor)
                                }
                                Slider(value: $extraSpacing, in: -100...200, step: 5)
                            }

                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text("5. 全局基线上下微调 (Y 偏移)")
                                        .font(.subheadline)
                                    Spacer()
                                    Text("\(globalYOffset >= 0 ? "+" : "")\(Int(globalYOffset)) 单位")
                                        .font(.subheadline.weight(.bold).monospacedDigit())
                                        .foregroundColor(.accentColor)
                                }
                                Slider(value: $globalYOffset, in: -200...200, step: 10)
                            }

                            PrimaryActionButton(
                                title: "执行轮廓处理（缩放 / 粗细 / 圆润）",
                                icon: "wand.and.stars",
                                isLoading: isProcessing
                            ) {
                                runScale()
                            }
                        }
                    }

                    // Result & Native CoreText Before/After Preview
                    if let res = result {
                        StudioCard {
                            HStack {
                                Label("物理轮廓缩放校验通过", systemImage: "checkmark.seal.fill")
                                    .font(.headline)
                                    .foregroundColor(.green)
                                Spacer()
                                StatusBadge(text: String(format: "%.2fs", res.elapsed), color: .green)
                            }

                            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                                metricBox("实测字宽比", String(format: "%.4fx", res.avgWRatio))
                                metricBox("实测字高比", String(format: "%.4fx", res.avgHRatio))
                                metricBox("缩放字形数", "\(res.numGlyphs)")
                                metricBox("输出体积", formatByteSize(res.data.count))
                            }

                            VStack(alignment: .leading, spacing: 10) {
                                Text("CoreText 真机原生渲染对比")
                                    .font(.subheadline.weight(.semibold))

                                VStack(alignment: .leading, spacing: 6) {
                                    Text("缩放前（100% 原版）")
                                        .font(.caption2)
                                        .foregroundColor(.secondary)
                                    Text("永和九年，岁在癸丑。Hello 0123456789")
                                        .font(FontStudioStore.swiftUIFont(from: origCGFont, size: 20))
                                        .lineLimit(2)
                                }
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color(UIColor.tertiarySystemFill))
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                                VStack(alignment: .leading, spacing: 6) {
                                    Text("缩放后（\(Int(scalePct))% 真轮廓）")
                                        .font(.caption2)
                                        .foregroundColor(.green)
                                    Text("永和九年，岁在癸丑。Hello 0123456789")
                                        .font(FontStudioStore.swiftUIFont(from: scaledCGFont, size: 20))
                                        .lineLimit(2)
                                }
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color.green.opacity(0.08))
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            }

                            PrimaryActionButton(
                                title: "保存 \(Int(scalePct))% 缩放字体到 iPhone",
                                icon: "square.and.arrow.up",
                                color: .green
                            ) {
                                saveScaledFont(res)
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 100)
            }
            .background(Color(UIColor.systemGroupedBackground))
            .navigationTitle("字号 · 粗细 · 圆润")
            .studioToolbar()
        }
        .navigationViewStyle(.stack)
        .sheet(isPresented: $showPicker) {
            DocumentPicker(allowMultiple: false) { files in
                if let f = files.first { loadFont(f) }
            }
        }
        .sheet(item: $previewImage) { item in
            BundleImageViewerSheet(imageName: item.imageName, title: item.title)
        }
        .alert("缩放提示", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("好的", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
        .onChange(of: store.routedSequence) { _ in
            if let routed = store.routedFile, routed.tab == 1 {
                loadFont(routed.file)
            }
        }
    }

    private var weightLabelText: String {
        let w = Int(globalWeight)
        if w == 0 { return "原粗细 (0)" }
        return w > 0 ? "加粗 +\(w)" : "变细 \(w)"
    }

    private func stylePresetPill(_ title: String, pct: Double, w: Double, round: Double, color: Color) -> some View {
        Button {
            Haptics.light()
            withAnimation(.spring(response: 0.25)) {
                scalePct = pct
                globalWeight = w
                globalRoundness = round
            }
        } label: {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundColor(color)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(color.opacity(0.12))
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func previewThumbBtn(_ label: String, icon: String, color: Color, file: String) -> some View {
        Button {
            Haptics.light()
            previewImage = PreviewSheetTarget(imageName: file, title: label)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: icon).font(.caption)
                Text(label).font(.caption.weight(.semibold))
            }
            .foregroundColor(color)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(color.opacity(0.12))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func metricBox(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption2).foregroundColor(.secondary)
            Text(value).font(.subheadline.weight(.bold).monospacedDigit())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Color(UIColor.tertiarySystemFill))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func loadFont(_ file: PickedFile) {
        isProcessing = true
        Task {
            do {
                let meta = try await JSEngineBridge.shared.parseMetadata(data: file.data, filename: file.name)
                let ttfPreview = try await JSEngineBridge.shared.previewTTFData(from: file.data)
                sourceFile = file
                sourceMeta = meta
                origCGFont = FontStudioStore.makeCGFont(fromTTFData: ttfPreview)
                result = nil
                scaledCGFont = nil
                Haptics.success()
            } catch {
                errorMessage = error.localizedDescription
                Haptics.error()
            }
            isProcessing = false
        }
    }

    private func runScale() {
        guard let src = sourceFile else { return }
        isProcessing = true
        let factor = scalePct / 100.0
        let sp = Int(extraSpacing)
        let w = globalWeight
        let r = globalRoundness
        let yOff = Int(globalYOffset)
        Task {
            do {
                let res = try await JSEngineBridge.shared.scaleFont(data: src.data, factor: factor, extraSpacing: sp, weightDelta: w, yOffset: yOff, roundness: r)
                let previewTTF = try await JSEngineBridge.shared.previewTTFData(from: res.data)
                scaledCGFont = FontStudioStore.makeCGFont(fromTTFData: previewTTF)
                result = res

                let ext = res.isTTC ? ".ttc" : ".ttf"
                let base = (src.name as NSString).deletingPathExtension
                let suffix = (w != 0 ? "_粗\(Int(w))" : "") + (r > 0 ? "_圆\(Int(r))%" : "") + (yOff != 0 ? "_基线\(yOff)" : "")
                let outName = "\(base)_\(Int(scalePct))%字号\(suffix)\(ext)"
                store.recordTask(
                    mode: "字号缩放 / 粗细 / 圆润化",
                    summary: "比例 \(Int(scalePct))% · 粗细 \(Int(w)) · 圆润 \(Int(r))% · 基线 \(yOff) | 实测宽 \(String(format: "%.4f", res.avgWRatio))x",
                    inputNames: [src.name],
                    outputName: outName,
                    outputData: res.data,
                    elapsed: res.elapsed
                )
                Haptics.success()
            } catch {
                errorMessage = error.localizedDescription
                Haptics.error()
            }
            isProcessing = false
        }
    }

    private func saveScaledFont(_ res: ScaleResult) {
        let ext = res.isTTC ? ".ttc" : ".ttf"
        let base = ((sourceFile?.name ?? "Font") as NSString).deletingPathExtension
        let w = Int(globalWeight)
        let r = Int(globalRoundness)
        let yOff = Int(globalYOffset)
        let suffix = (w != 0 ? "_粗\(w)" : "") + (r > 0 ? "_圆\(r)%" : "") + (yOff != 0 ? "_基线\(yOff)" : "")
        let outName = "\(base)_\(Int(scalePct))%字号\(suffix)\(ext)"
        _ = try? store.saveAndShare(data: res.data, filename: outName)
    }
}
