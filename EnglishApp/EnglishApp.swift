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
                    WidgetAndKVSSyncBridge.pullFromKVSIfNeeded(into: dataStore)
                    if cloudSync.isConnected {
                        cloudSync.checkAndPullIfRemoteNewer(dataStore: dataStore, libraryStore: libraryStore)
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.willResignActiveNotification)) { _ in
                    dataStore.flushPendingSave(pushToCloud: true)
                }
                #endif
        }
        #if os(macOS)
        .commands {
            CommandMenu("备考导航") {
                Button("全库真题与词库检索...") {
                    libraryStore.showingGlobalSpotlight = true
                }
                .keyboardShortcut("k", modifiers: [.command])

                Button("真题同义替换总库...") {
                    libraryStore.showingParaphraseHub = true
                }
                .keyboardShortcut("p", modifiers: [.command, .shift])

                Button("高分句式仿写夹...") {
                    libraryStore.pendingWritingInsertCallback = nil
                    libraryStore.showingWritingVault = true
                }
                .keyboardShortcut("w", modifiers: [.command, .shift])

                Divider()

                Button("单词模块") {
                    libraryStore.selectedTab = .vocab
                }
                .keyboardShortcut("1", modifiers: [.command])

                Button("题库模块") {
                    libraryStore.selectedTab = .questionBank
                }
                .keyboardShortcut("2", modifiers: [.command])

                Button("语法模块") {
                    libraryStore.selectedTab = .grammar
                }
                .keyboardShortcut("3", modifiers: [.command])

                Button("我的与同步") {
                    libraryStore.selectedTab = .profile
                }
                .keyboardShortcut("4", modifiers: [.command])

                Divider()

                Button("键盘快捷键速查...") {
                    libraryStore.showingShortcutCheatSheet.toggle()
                }
                .keyboardShortcut("/", modifiers: [.command])
            }
        }
        #endif
    }
}
