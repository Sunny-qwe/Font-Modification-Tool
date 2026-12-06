import SwiftUI

@main
struct FontStudioApp: App {
    @StateObject private var store = FontStudioStore()

    var body: some Scene {
        WindowGroup {
            MainTabView()
                .environmentObject(store)
        }
    }
}
