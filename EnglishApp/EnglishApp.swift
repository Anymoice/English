import SwiftUI

@main
struct EnglishApp: App {
    private let libraryStore = LibraryStore()
    private let dataStore = EnglishDataStore()

    var body: some Scene {
        WindowGroup("English") {
            MainTabRootView()
                .environment(libraryStore)
                .environment(dataStore)
                .preferredColorScheme(dataStore.preferredScheme)
        }
        #if os(macOS)
        .defaultSize(width: 1320, height: 860)
        #endif
    }
}
