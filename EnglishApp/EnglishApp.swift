import SwiftUI

@main
struct EnglishApp: App {
    private let libraryStore = LibraryStore()
    private let dataStore = EnglishDataStore()

    var body: some Scene {
        WindowGroup("English") {
            WorkspaceRootView()
                .environment(libraryStore)
                .environment(dataStore)
        }
        #if os(macOS)
        .defaultSize(width: 1340, height: 860)
        #endif
    }
}
