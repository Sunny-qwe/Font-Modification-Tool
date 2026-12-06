import SwiftUI

struct MainTabView: View {
    @EnvironmentObject var store: FontStudioStore
    @State private var selectedTab: Int = 0

    var body: some View {
        TabView(selection: $selectedTab) {
            ConvertSplitView()
                .tabItem {
                    Label("容器", systemImage: "arrow.triangle.2.circlepath")
                }
                .tag(0)

            ScaleView()
                .tabItem {
                    Label("缩放", systemImage: "textformat.size")
                }
                .tag(1)

            DigitView()
                .tabItem {
                    Label("数字", systemImage: "number.circle")
                }
                .tag(2)

            GlyphStudioView()
                .tabItem {
                    Label("修符", systemImage: "pencil.and.outline")
                }
                .tag(3)

            InspectPreviewView()
                .tabItem {
                    Label("体检", systemImage: "checkmark.shield")
                }
                .tag(4)
        }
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
}

struct StudioToolbarModifier: ViewModifier {
    @EnvironmentObject var store: FontStudioStore

    func body(content: Content) -> some View {
        content.toolbar {
            ToolbarItemGroup(placement: .navigationBarTrailing) {
                Button {
                    Haptics.light()
                    store.showReportsSheet = true
                } label: {
                    Image(systemName: "clock.arrow.circlepath")
                }

                Button {
                    Haptics.light()
                    store.refreshExports()
                    store.showSettingsSheet = true
                } label: {
                    Image(systemName: "gearshape")
                }
            }
        }
    }
}

extension View {
    func studioToolbar() -> some View {
        modifier(StudioToolbarModifier())
    }
}
