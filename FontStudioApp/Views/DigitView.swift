import SwiftUI
import CoreGraphics

struct DigitView: View {
    @EnvironmentObject var store: FontStudioStore
    @State private var showPicker = false
    @State private var sourceFile: PickedFile? = nil
    @State private var sourceMeta: FontMetadataResult? = nil

    @State private var digitPct: Double = 100
    @State private var weightDelta: Double = 0
    @State private var spacingDelta: Double = 0
    @State private var digitRoundness: Double = 0

    @State private var isProcessing = false
    @State private var result: DigitResult? = nil
    @State private var previewCGFont: CGFont? = nil
    @State private var errorMessage: String? = nil

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 16) {
                    // iOS Lock Screen Hero Card
                    VStack(spacing: 8) {
                        HStack {
                            Label("iOS 锁屏时钟数字工坊", systemImage: "clock.badge.checkmark")
                                .font(.caption.weight(.bold))
                                .foregroundColor(.yellow)
                            Spacer()
                            Text("True Dilation 法向量膨胀")
                                .font(.caption2.weight(.semibold))
                                .foregroundColor(.white.opacity(0.8))
                        }
                        Text("14:58")
                            .font(previewCGFont != nil
                                  ? FontStudioStore.swiftUIFont(from: previewCGFont, size: 68)
                                  : .system(size: 68, weight: .bold, design: .rounded))
                            .foregroundColor(.white)
                            .padding(.vertical, 4)
                        Text("0 1 2 3 4 5 6 7 8 9  ·  138-0013-8000")
                            .font(previewCGFont != nil
                                  ? FontStudioStore.swiftUIFont(from: previewCGFont, size: 17)
                                  : .system(size: 16, weight: .medium, design: .rounded))
                            .foregroundColor(.white.opacity(0.85))
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity)
                    .background(
                        LinearGradient(
                            colors: [Color(red: 0.06, green: 0.11, blue: 0.28), Color(red: 0.12, green: 0.25, blue: 0.55)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .shadow(color: Color.blue.opacity(0.25), radius: 10, x: 0, y: 4)

                    // File picker
                    StudioCard {
                        Text("选取待微调数字的字体")
                            .font(.headline)
                        FileSelectCard(
                            icon: "textformat.123",
                            title: sourceFile?.name ?? "选取 SFUI.ttf 或任意字体",
                            subtitle: "自动捕获 0~9、全角数字及 120+ 表盘等宽变体 (.tnum)",
                            accent: .indigo
                        ) {
                            showPicker = true
                        }

                        if let meta = sourceMeta {
                            OriginalFontMetricsGrid(meta: meta)
                        }
                    }

                    // Presets + Sliders
                    if sourceFile != nil {
                        StudioCard {
                            HStack {
                                Text("一键专业预设")
                                    .font(.headline)
                                Spacer()
                                Button("重置原样") {
                                    Haptics.light()
                                    digitPct = 100
                                    weightDelta = 0
                                    spacingDelta = 0
                                    digitRoundness = 0
                                }
                                .font(.caption.weight(.semibold))
                            }

                            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                                presetBtn("🍎 锁屏时钟推荐", sub: "90% · 粗+35 · 距+20", pct: 90, w: 35, sp: 20, r: 0, tint: .blue)
                                presetBtn("🫧 软萌圆体时钟", sub: "90% · 粗+30 · 圆85%", pct: 90, w: 30, sp: 15, r: 85, tint: .pink)
                                presetBtn("✨ 纤细精致风", sub: "88% · 粗-15 · 距-10", pct: 88, w: -15, sp: -10, r: 15, tint: .purple)
                                presetBtn("💪 醒目大粗圆", sub: "100% · 粗+55 · 圆60%", pct: 100, w: 55, sp: 25, r: 60, tint: .orange)
                            }

                            Divider().padding(.vertical, 4)

                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text("1. 数字缩放比例")
                                        .font(.subheadline)
                                    Spacer()
                                    Text("\(Int(digitPct))%")
                                        .font(.subheadline.weight(.bold).monospacedDigit())
                                        .foregroundColor(.accentColor)
                                }
                                Slider(value: $digitPct, in: 60...140, step: 1)
                            }

                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text("2. 法向量笔画粗细 (True Dilation)")
                                        .font(.subheadline)
                                    Spacer()
                                    Text("\(weightDelta >= 0 ? "+" : "")\(Int(weightDelta))")
                                        .font(.subheadline.weight(.bold).monospacedDigit())
                                        .foregroundColor(.accentColor)
                                }
                                Slider(value: $weightDelta, in: -60...120, step: 5)
                            }

                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text("3. 水平间距增量")
                                        .font(.subheadline)
                                    Spacer()
                                    Text("\(spacingDelta >= 0 ? "+" : "")\(Int(spacingDelta)) 单位")
                                        .font(.subheadline.weight(.bold).monospacedDigit())
                                        .foregroundColor(.accentColor)
                                }
                                Slider(value: $spacingDelta, in: -100...100, step: 5)
                            }

                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text("4. 数字圆润程度（圆体时钟）")
                                        .font(.subheadline)
                                    Spacer()
                                    Text("\(Int(digitRoundness))%")
                                        .font(.subheadline.weight(.bold).monospacedDigit())
                                        .foregroundColor(.pink)
                                }
                                Slider(value: $digitRoundness, in: 0...100, step: 5)
                                    .tint(.pink)
                            }

                            PrimaryActionButton(
                                title: "执行数字真·法向量物理微调",
                                icon: "slider.horizontal.3",
                                color: .indigo,
                                isLoading: isProcessing
                            ) {
                                runDigitModify()
                            }
                        }
                    }

                    if let res = result {
                        StudioCard {
                            HStack {
                                Label("已微调 \(res.digitCount) 款数字字形", systemImage: "checkmark.seal.fill")
                                    .font(.headline)
                                    .foregroundColor(.green)
                                Spacer()
                                StatusBadge(text: String(format: "%.2fs", res.elapsed), color: .green)
                            }
                            Text("上方锁屏时钟已切换为实时 CoreText 渲染效果 · 实测宽 \(String(format: "%.4f", res.avgWRatio))x / 高 \(String(format: "%.4f", res.avgHRatio))x")
                                .font(.footnote)
                                .foregroundColor(.secondary)

                            PrimaryActionButton(title: "保存微调后的数字字体到 iPhone", icon: "square.and.arrow.up", color: .green) {
                                saveDigitFont(res)
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 100)
            }
            .background(Color(UIColor.systemGroupedBackground))
            .navigationTitle("数字深度微调")
            .studioToolbar()
        }
        .navigationViewStyle(.stack)
        .sheet(isPresented: $showPicker) {
            DocumentPicker(allowMultiple: false) { files in
                if let f = files.first { loadFont(f) }
            }
        }
        .alert("微调提示", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("好的", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
        .onChange(of: store.routedSequence) { _ in
            if let routed = store.routedFile, routed.tab == 2 {
                loadFont(routed.file)
            }
        }
    }

    private func presetBtn(_ title: String, sub: String, pct: Double, w: Double, sp: Double, r: Double, tint: Color) -> some View {
        Button {
            Haptics.light()
            digitPct = pct
            weightDelta = w
            spacingDelta = sp
            digitRoundness = r
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.caption.weight(.bold)).foregroundColor(tint)
                Text(sub).font(.caption2).foregroundColor(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background(tint.opacity(0.1))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func loadFont(_ file: PickedFile) {
        isProcessing = true
        Task {
            do {
                let meta = try await JSEngineBridge.shared.parseMetadata(data: file.data, filename: file.name)
                let ttf = try await JSEngineBridge.shared.previewTTFData(from: file.data)
                sourceFile = file
                sourceMeta = meta
                previewCGFont = FontStudioStore.makeCGFont(fromTTFData: ttf)
                digitPct = 100
                weightDelta = 0
                spacingDelta = 0
                digitRoundness = 0
                result = nil
                Haptics.success()
            } catch {
                errorMessage = error.localizedDescription
                Haptics.error()
            }
            isProcessing = false
        }
    }

    private func runDigitModify() {
        guard let src = sourceFile else { return }
        isProcessing = true
        let factor = digitPct / 100.0
        let w = weightDelta
        let sp = Int(spacingDelta)
        let r = digitRoundness
        Task {
            do {
                let res = try await JSEngineBridge.shared.modifyDigits(data: src.data, sizeFactor: factor, weightDelta: w, spacingDelta: sp, roundness: r)
                let ttf = try await JSEngineBridge.shared.previewTTFData(from: res.data)
                previewCGFont = FontStudioStore.makeCGFont(fromTTFData: ttf)
                result = res

                let ext = res.isTTC ? ".ttc" : ".ttf"
                let base = (src.name as NSString).deletingPathExtension
                let outName = "\(base)_数字微调_\(Int(digitPct))%_w\(w >= 0 ? "+" : "")\(Int(w))_sp\(sp >= 0 ? "+" : "")\(sp)\(ext)"
                store.recordTask(
                    mode: "数字深度微调 (法向量加粗)",
                    summary: "微调 \(res.digitCount) 款数字 | 字号 \(Int(digitPct))% | 粗细 \(w >= 0 ? "+" : "")\(Int(w)) | 间距 \(sp >= 0 ? "+" : "")\(sp)",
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

    private func saveDigitFont(_ res: DigitResult) {
        let ext = res.isTTC ? ".ttc" : ".ttf"
        let base = ((sourceFile?.name ?? "Font") as NSString).deletingPathExtension
        let w = Int(weightDelta)
        let sp = Int(spacingDelta)
        let outName = "\(base)_数字微调_\(Int(digitPct))%_w\(w >= 0 ? "+" : "")\(w)_sp\(sp >= 0 ? "+" : "")\(sp)\(ext)"
        _ = try? store.saveAndShare(data: res.data, filename: outName)
    }
}
