import SwiftUI

private struct FloatingTabDescriptor: Identifiable {
    let id: Int
    let title: String
    let icon: String
    let activeIcon: String
}

struct MainTabView: View {
    @EnvironmentObject var store: FontStudioStore
    @State private var selectedTab: Int = 0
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
            // Keep all 5 tabs alive in memory so user input & files persist across tab switches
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
    }

    private var floatingCapsuleTabBar: some View {
        HStack(spacing: 2) {
            ForEach(tabs) { tab in
                let isSelected = (selectedTab == tab.id)
                Button {
                    if selectedTab != tab.id {
                        Haptics.light()
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
                            selectedTab = tab.id
                        }
                    }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: isSelected ? tab.activeIcon : tab.icon)
                            .font(.system(size: 19, weight: isSelected ? .semibold : .medium))
                            .frame(height: 22)
                        Text(tab.title)
                            .font(.system(size: 10.5, weight: isSelected ? .bold : .semibold))
                    }
                    .foregroundColor(isSelected ? .accentColor : Color.primary.opacity(0.68))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(
                        ZStack {
                            if isSelected {
                                Capsule(style: .continuous)
                                    .fill(Color.primary.opacity(0.065))
                                    .matchedGeometryEffect(id: "floatingActiveTabPill", in: tabNamespace)
                            }
                        }
                    )
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(5)
        .background(
            Capsule(style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay(
                    Capsule(style: .continuous)
                        .fill(Color(UIColor.secondarySystemGroupedBackground).opacity(0.75))
                )
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.07), lineWidth: 0.6)
                )
                .shadow(color: Color.black.opacity(0.10), radius: 18, x: 0, y: 6)
        )
        .padding(.horizontal, 16)
        .padding(.bottom, 6)
    }
}

struct UnifiedToolbarPill: View {
    @Environment(\.colorScheme) private var colorScheme
    let onReports: () -> Void
    let onSettings: () -> Void

    var body: some View {
        HStack(spacing: 18) {
            Button {
                Haptics.light()
                onReports()
            } label: {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.system(size: 16, weight: .regular))
                    .foregroundColor(Color.primary.opacity(0.78))
                    .frame(width: 28, height: 34)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                Haptics.light()
                onSettings()
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 16, weight: .regular))
                    .foregroundColor(Color.primary.opacity(0.78))
                    .frame(width: 28, height: 34)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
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
