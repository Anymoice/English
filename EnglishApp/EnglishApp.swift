import SwiftUI

@main
struct EnglishMainApp: App {
    private let libraryStore = LibraryStore()
    private let dataStore = EnglishDataStore()

    var body: some Scene {
        WindowGroup {
            MainTabRootView()
                .environment(libraryStore)
                .environment(dataStore)
                .preferredColorScheme(dataStore.preferredScheme)
        }
    }
}
