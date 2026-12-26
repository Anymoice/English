import SwiftUI
#if os(macOS)
import AppKit
#endif
#if canImport(CoreSpotlight)
import CoreSpotlight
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
        _ = NSUbiquitousKeyValueStore.default.synchronize()
        WidgetAndKVSSyncBridge.pullFromKVSIfNeeded(into: ds)
        WidgetAndKVSSyncBridge.publishFromDataStore(ds)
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
                .onAppear {
                    if let pending = SpotlightAndShortcutsBridge.consumePendingDeepLink() {
                        libraryStore.handleDeepLinkCommand(pending, dataStore: dataStore)
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                        SpotlightAndShortcutsBridge.indexContentForSystemSpotlight(
                            documents: libraryStore.documents,
                            savedSentences: dataStore.savedSentences,
                            collectedWords: dataStore.collectedWords
                        )
                    }
                }
                .onOpenURL { url in
                    if let cmd = SpotlightAndShortcutsBridge.parse(url: url) {
                        libraryStore.handleDeepLinkCommand(cmd, dataStore: dataStore)
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: SpotlightAndShortcutsBridge.deepLinkNotification)) { _ in
                    if let pending = SpotlightAndShortcutsBridge.consumePendingDeepLink() {
                        libraryStore.handleDeepLinkCommand(pending, dataStore: dataStore)
                    }
                }
                #if canImport(CoreSpotlight)
                .onContinueUserActivity(CSSearchableItemActionType) { activity in
                    if let idStr = activity.userInfo?[CSSearchableItemActivityIdentifier] as? String,
                       let url = URL(string: idStr),
                       let cmd = SpotlightAndShortcutsBridge.parse(url: url) {
                        libraryStore.handleDeepLinkCommand(cmd, dataStore: dataStore)
                    }
                }
                #endif
                .onChange(of: scenePhase) { _, newPhase in
                    if newPhase == .active {
                        WidgetAndKVSSyncBridge.pullFromKVSIfNeeded(into: dataStore)
                        if cloudSync.isConnected {
                            cloudSync.checkAndPullIfRemoteNewer(dataStore: dataStore, libraryStore: libraryStore)
                        }
                        if let pending = SpotlightAndShortcutsBridge.consumePendingDeepLink() {
                            libraryStore.handleDeepLinkCommand(pending, dataStore: dataStore)
                        }
                    } else {
                        dataStore.flushPendingSave(pushToCloud: true)
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: NSUbiquitousKeyValueStore.didChangeExternallyNotification)) { _ in
                    WidgetAndKVSSyncBridge.pullFromKVSIfNeeded(into: dataStore)
                }
                #if os(macOS)
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                    if cloudSync.isConnected {
                        cloudSync.checkAndPullIfRemoteNewer(dataStore: dataStore, libraryStore: libraryStore)
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.willResignActiveNotification)) { _ in
                    dataStore.flushPendingSave(pushToCloud: true)
                }
                #endif
        }
    }
}
