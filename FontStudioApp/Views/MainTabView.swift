import SwiftUI

private struct FloatingTabDescriptor: Identifiable {
    let id: Int
    let title: String
    let icon: String
    let activeIcon: String
}

/// Tactile press-down spring squish button style (works on iOS 15+)
struct SpringPressButtonStyle: ButtonStyle {
    var pressedScale: CGFloat = 0.86

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? pressedScale : 1.0)
            .animation(.spring(response: 0.24, dampingFraction: 0.48), value: configuration.isPressed)
    }
}

struct MainTabView: View {
    @EnvironmentObject var store: FontStudioStore
    @Environment(\.colorScheme) private var colorScheme
    @State private var selectedTab: Int = 0
    @State private var tabScales: [Int: CGFloat] = [:]
    @State private var tabOffsets: [Int: CGFloat] = [:]
    @Namespace private var tabNamespace

    private let tabs: [FloatingTabDescriptor] = [
        FloatingTabDescriptor(id: 0, title: "容器", icon: "arrow.triangle.2.circlepath", activeIcon: "arrow.triangle.2.circlepath"),
        FloatingTabDescriptor(id: 1, title: "缩放", icon: "textformat.size", activeIcon: "textformat.size"),
        FloatingTabDescriptor(id: 2, title: "数字", icon: "number.circle", activeIcon: "number.circle.fill"),
        FloatingTabDescriptor(id: 3, title: "修符", icon: "pencil.and.outline", activeIcon: "pencil.and.outline"),
        FloatingTabDescriptor(id: 4, title: "体检", icon: "checkmark.shield", activeIcon: "checkmark.shield.fill")
    ]

    var body: some View {
        ZStack(alignment: .bottom) {
            ZStack {
                ConvertSplitView()
                    .opacity(selectedTab == 0 ? 1 : 0)
                    .allowsHitTesting(selectedTab == 0)
                    .zIndex(selectedTab == 0 ? 1 : 0)

                ScaleView()
                    .opacity(selectedTab == 1 ? 1 : 0)
                    .allowsHitTesting(selectedTab == 1)
                    .zIndex(selectedTab == 1 ? 1 : 0)

                DigitView()
                    .opacity(selectedTab == 2 ? 1 : 0)
                    .allowsHitTesting(selectedTab == 2)
                    .zIndex(selectedTab == 2 ? 1 : 0)

                GlyphStudioView()
                    .opacity(selectedTab == 3 ? 1 : 0)
                    .allowsHitTesting(selectedTab == 3)
                    .zIndex(selectedTab == 3 ? 1 : 0)

                InspectPreviewView()
                    .opacity(selectedTab == 4 ? 1 : 0)
                    .allowsHitTesting(selectedTab == 4)
                    .zIndex(selectedTab == 4 ? 1 : 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            floatingCapsuleTabBar
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .sheet(item: $store.activeShareItem) { item in
            ShareSheet(items: [item.url])
        }
        .sheet(isPresented: $store.showReportsSheet) {
            ReportsSheetView()
                .environmentObject(store)
        }
        .sheet(isPresented: $store.showSettingsSheet) {
            SettingsSheetView()
                .environmentObject(store)
        }
        .confirmationDialog(
            "已接收外部字体「\(store.incomingExternalFile?.name ?? "")」",
            isPresented: Binding(
                get: { store.incomingExternalFile != nil },
                set: { if !$0 { store.incomingExternalFile = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("🔤 轮廓物理缩放 / 加粗 / 基线") { store.routeIncomingFile(toTab: 1) }
            Button("🔢 数字深度微调 (锁屏时钟)") { store.routeIncomingFile(toTab: 2) }
            Button("✏️ 单字深度修符 / 图片转字形") { store.routeIncomingFile(toTab: 3) }
            Button("🔍 深度体检 / 实景预览 / 缺字检测") { store.routeIncomingFile(toTab: 4) }
            Button("🔄 容器合并 / 拆分 / 混搭 / 改名") { store.routeIncomingFile(toTab: 0) }
            Button("取消", role: .cancel) { store.incomingExternalFile = nil }
        } message: {
            Text("请选择要将该字体直接载入的功能模块")
        }
        .onChange(of: store.routedSequence) { _ in
            if let routed = store.routedFile {
                withAnimation(.spring(response: 0.36, dampingFraction: 0.66)) {
                    selectedTab = routed.tab
                }
            }
        }
    }

    private func triggerTabBounce(for id: Int) {
        Haptics.light()
        // 1. Instant tactile squish
        withAnimation(.spring(response: 0.14, dampingFraction: 0.65)) {
            tabScales[id] = 0.78
            tabOffsets[id] = 1.5
        }
        // 2. Elastic spring overshoot pop & lift
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
            withAnimation(.interpolatingSpring(stiffness: 380, damping: 13)) {
                tabScales[id] = 1.26
                tabOffsets[id] = -4.0
            }
        }
        // 3. Rebound settle with soft elastic bounce
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.21) {
            withAnimation(.interpolatingSpring(stiffness: 280, damping: 12)) {
                tabScales[id] = 1.0
                tabOffsets[id] = 0.0
            }
        }
    }

    private var floatingCapsuleTabBar: some View {
        HStack(spacing: 0) {
            ForEach(tabs) { tab in
                let isSelected = (selectedTab == tab.id)
                let iconScale = tabScales[tab.id] ?? 1.0
                let iconYOffset = tabOffsets[tab.id] ?? 0.0

                Button {
                    triggerTabBounce(for: tab.id)
                    if selectedTab != tab.id {
                        withAnimation(.spring(response: 0.36, dampingFraction: 0.66, blendDuration: 0.08)) {
                            selectedTab = tab.id
                        }
                    }
                } label: {
                    VStack(spacing: 2.5) {
                        Image(systemName: isSelected ? tab.activeIcon : tab.icon)
                            .font(.system(size: 18, weight: isSelected ? .semibold : .medium))
                            .frame(height: 21)
                            .scaleEffect(iconScale)
                            .offset(y: iconYOffset)
                        Text(tab.title)
                            .font(.system(size: 10.5, weight: isSelected ? .bold : .semibold))
                            .lineLimit(1)
                    }
                    .foregroundColor(isSelected ? .accentColor : Color.primary.opacity(0.68))
                    .frame(minWidth: isSelected ? 88 : 56, maxWidth: .infinity)
                    .padding(.vertical, 6.5)
                    .background(
                        ZStack {
                            if isSelected {
                                Capsule(style: .continuous)
                                    .fill(colorScheme == .dark ? Color.white.opacity(0.14) : Color(UIColor.systemGray5).opacity(0.78))
                                    .matchedGeometryEffect(id: "floatingActiveTabPill", in: tabNamespace)
                            }
                        }
                    )
                    .contentShape(Capsule())
                }
                .buttonStyle(SpringPressButtonStyle(pressedScale: 0.92))
            }
        }
        .padding(4.5)
        .background(
            Capsule(style: .continuous)
                .fill(colorScheme == .dark ? Color(UIColor.secondarySystemGroupedBackground).opacity(0.92) : Color.white.opacity(0.95))
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.06), lineWidth: 0.6)
                )
                .shadow(color: Color.black.opacity(0.09), radius: 16, x: 0, y: 5)
        )
        .padding(.horizontal, 12)
        .padding(.bottom, 6)
    }
}

struct UnifiedToolbarPill: View {
    @Environment(\.colorScheme) private var colorScheme
    let onReports: () -> Void
    let onSettings: () -> Void

    @State private var reportsScale: CGFloat = 1.0
    @State private var reportsAngle: Double = 0.0
    @State private var settingsScale: CGFloat = 1.0
    @State private var settingsAngle: Double = 0.0

    private func triggerReportsBounce() {
        Haptics.light()
        withAnimation(.spring(response: 0.14, dampingFraction: 0.6)) {
            reportsScale = 0.76
            reportsAngle = -35
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
            withAnimation(.interpolatingSpring(stiffness: 360, damping: 12)) {
                reportsScale = 1.26
                reportsAngle = 10
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
            onReports()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
            withAnimation(.interpolatingSpring(stiffness: 260, damping: 12)) {
                reportsScale = 1.0
                reportsAngle = 0
            }
        }
    }

    private func triggerSettingsBounce() {
        Haptics.light()
        withAnimation(.spring(response: 0.14, dampingFraction: 0.6)) {
            settingsScale = 0.76
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
            withAnimation(.interpolatingSpring(stiffness: 340, damping: 12)) {
                settingsScale = 1.26
                settingsAngle += 60
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
            onSettings()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
            withAnimation(.interpolatingSpring(stiffness: 260, damping: 12)) {
                settingsScale = 1.0
            }
        }
    }

    var body: some View {
        HStack(spacing: 18) {
            Button {
                triggerReportsBounce()
            } label: {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.system(size: 16, weight: .regular))
                    .foregroundColor(Color.primary.opacity(0.78))
                    .scaleEffect(reportsScale)
                    .rotationEffect(.degrees(reportsAngle))
                    .frame(width: 28, height: 34)
                    .contentShape(Rectangle())
            }
            .buttonStyle(SpringPressButtonStyle(pressedScale: 0.85))

            Button {
                triggerSettingsBounce()
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 16, weight: .regular))
                    .foregroundColor(Color.primary.opacity(0.78))
                    .scaleEffect(settingsScale)
                    .rotationEffect(.degrees(settingsAngle))
                    .frame(width: 28, height: 34)
                    .contentShape(Rectangle())
            }
            .buttonStyle(SpringPressButtonStyle(pressedScale: 0.85))
        }
        .padding(.horizontal, 14)
        .frame(height: 38)
        .background(
            Capsule(style: .continuous)
                .fill(colorScheme == .dark ? Color(UIColor.secondarySystemGroupedBackground) : Color.white)
                .shadow(color: Color.black.opacity(0.045), radius: 5, x: 0, y: 1.5)
        )
        .fixedSize()
    }
}

struct StudioToolbarModifier: ViewModifier {
    @EnvironmentObject var store: FontStudioStore

    func body(content: Content) -> some View {
        content.toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                UnifiedToolbarPill(
                    onReports: {
                        store.showReportsSheet = true
                    },
                    onSettings: {
                        store.refreshExports()
                        store.showSettingsSheet = true
                    }
                )
            }
        }
    }
}

extension View {
    func studioToolbar() -> some View {
        modifier(StudioToolbarModifier())
    }
}
