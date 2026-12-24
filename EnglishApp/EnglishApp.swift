import SwiftUI

@main
struct EnglishMainApp: App {
    private let libraryStore = LibraryStore()
    private let dataStore = EnglishDataStore()
    private let updateChecker = GitHubUpdateChecker()

    var body: some Scene {
        WindowGroup {
            MainTabRootView()
                .environment(libraryStore)
                .environment(dataStore)
                .environment(updateChecker)
                .preferredColorScheme(dataStore.preferredScheme)
        }
    }
}
