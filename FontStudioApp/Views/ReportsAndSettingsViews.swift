import SwiftUI

struct ReportsSheetView: View {
    @EnvironmentObject var store: FontStudioStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationView {
            List {
                Section {
                    HStack(spacing: 10) {
                        Button {
                            dismiss()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                                store.exportReportTXT()
                            }
                        } label: {
                            Label {
                                Text("导出 TXT 报告")
                            } icon: {
                                DocumentTextIcon()
                            }
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(store.history.isEmpty)

                        Button {
                            dismiss()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                                store.exportReportJSON()
                            }
                        } label: {
                            Label("导出 JSON", systemImage: "curlybraces")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.green)
                        .disabled(store.history.isEmpty)
                    }
                    .padding(.vertical, 4)
                } header: {
                    Text("工程交付报告导出")
                }

                Section {
                    if store.history.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "clock.badge.questionmark")
                                .font(.largeTitle)
                                .foregroundColor(.secondary)
                            Text("暂无转换历史记录")
                                .font(.subheadline.weight(.medium))
                                .foregroundColor(.secondary)
                            Text("执行任意合并、拆分、缩放、数字微调或单字修符后将自动记录在此。")
                                .font(.caption)
                                .foregroundColor(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 24)
                    } else {
                        ForEach(store.history) { item in
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(item.mode)
                                        .font(.subheadline.weight(.bold))
                                    Spacer()
                                    StatusBadge(text: item.status, color: .green)
                                }
                                Text("\(item.id) · \(item.timestamp) · 耗时 \(item.elapsedSec)s")
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                                Text(item.summary)
                                    .font(.footnote)
                                Text("输出：\(item.outputName) (\(formatByteSize(item.outputBytes)))")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                if !item.sha256.isEmpty {
                                    Text("SHA-256: \(String(item.sha256.prefix(24)))...")
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundColor(.secondary)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                } header: {
                    HStack {
                        Text("历史任务清单 (\(store.history.count))")
                        Spacer()
                        if !store.history.isEmpty {
                            Button("清空", role: .destructive) {
                                store.clearHistory()
                            }
                            .font(.caption.weight(.semibold))
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("转换历史与报告")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }
}

struct SettingsSheetView: View {
    @EnvironmentObject var store: FontStudioStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationView {
            List {
                Section("字体引擎偏好") {
                    Toggle("启用 TTC 表数据共享去重 (shareTables)", isOn: $store.shareTables)
                    HStack {
                        Text("界面架构")
                        Spacer()
                        Text("100% 原生 SwiftUI + CoreText")
                            .foregroundColor(.secondary)
                    }
                    HStack {
                        Text("核心计算引擎")
                        Spacer()
                        Text("TrueTypeEngine v3.2.0")
                            .foregroundColor(.secondary)
                    }
                    HStack {
                        Text("离线沙盒模式")
                        Spacer()
                        Text("已开启 (0 流量)")
                            .foregroundColor(.green)
                            .fontWeight(.semibold)
                    }
                }

                Section {
                    if store.exportedFiles.isEmpty {
                        Text("暂无已导出的字体文件")
                            .font(.footnote)
                            .foregroundColor(.secondary)
                    } else {
                        ForEach(store.exportedFiles) { item in
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(item.name)
                                        .font(.subheadline.weight(.medium))
                                        .lineLimit(2)
                                    Text("\(formatByteSize(item.size)) · \(item.modified)")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                                Spacer()
                                Button {
                                    dismiss()
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                                        store.shareExisting(item)
                                    }
                                } label: {
                                    Image(systemName: "square.and.arrow.up")
                                        .font(.subheadline.weight(.semibold))
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) {
                                    store.deleteExport(item)
                                } label: {
                                    Label("删除", systemImage: "trash")
                                }
                            }
                        }
                    }
                } header: {
                    HStack {
                        Text("已导出文件管理 (\(store.exportedFiles.count))")
                        Spacer()
                        Button("刷新") { store.refreshExports() }
                            .font(.caption.weight(.semibold))
                    }
                } footer: {
                    Text("所有导出文件均自动同步保存在 iPhone「文件」App → 我的 iPhone → Font Studio → Exports 目录，左滑可清理不需要的文件。")
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("设置与导出管理")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
            .onAppear {
                store.refreshExports()
            }
        }
    }
}

/// 手绘的文档图标：不用 SF Symbol，因为 doc/note 系列符号在该设备上不渲染。
/// 用形状画一个带横线的文档，颜色显式设为白色——不依赖按钮前景色继承（实测继承会解析成 accent 蓝色，和蓝色按钮背景重叠）。
private struct DocumentTextIcon: View {
    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 2)
                .stroke(lineWidth: 1.7)
                .frame(width: 13, height: 17)
            VStack(alignment: .leading, spacing: 2.6) {
                RoundedRectangle(cornerRadius: 0.8)
                    .fill()
                    .frame(width: 7.5, height: 1.5)
                RoundedRectangle(cornerRadius: 0.8)
                    .fill()
                    .frame(width: 7.5, height: 1.5)
                RoundedRectangle(cornerRadius: 0.8)
                    .fill()
                    .frame(width: 5, height: 1.5)
            }
            .padding(.top, 4.5)
            .padding(.leading, 2.75)
        }
        .foregroundStyle(.white)
        .frame(width: 13, height: 17)
    }
}
