import SwiftUI
#if os(macOS)
import AppKit
#endif

@main
struct EnglishMainApp: App {
    private let libraryStore: LibraryStore
    private let dataStore: EnglishDataStore
    private let updateChecker: GitHubUpdateChecker
    private let cloudSync: ICloudFolderSyncService

    @Environment(\.scenePhase) private var scenePhase

    init() {
        let lib = LibraryStore()
        let ds = EnglishDataStore()
        let uc = GitHubUpdateChecker()
        let sync = ICloudFolderSyncService()
        ds.cloudSyncService = sync
        if sync.isConnected {
            sync.syncNow(dataStore: ds, libraryStore: lib)
        }
        self.libraryStore = lib
        self.dataStore = ds
        self.updateChecker = uc
        self.cloudSync = sync
    }

    var body: some Scene {
        WindowGroup {
            MainTabRootView()
                .environment(libraryStore)
                .environment(dataStore)
                .environment(updateChecker)
                .environment(cloudSync)
                .preferredColorScheme(dataStore.preferredScheme)
                .onChange(of: scenePhase) { _, newPhase in
                    if newPhase == .active, cloudSync.isConnected {
                        cloudSync.checkAndPullIfRemoteNewer(dataStore: dataStore, libraryStore: libraryStore)
                    }
                }
                #if os(macOS)
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                    if cloudSync.isConnected {
                        cloudSync.checkAndPullIfRemoteNewer(dataStore: dataStore, libraryStore: libraryStore)
                    }
                }
                #endif
        }
    }
}
