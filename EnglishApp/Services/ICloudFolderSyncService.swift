import Foundation
import Observation

@MainActor
protocol ExamPackSyncReloadable: AnyObject {
    func loadAllDocuments()
    func syncValidSidebarYear()
}

enum ICloudSyncStatus: Equatable, Sendable {
    case disconnected
    case syncing
    case synced(Date)
    case error(String)
}

@MainActor
@Observable
final class ICloudFolderSyncService {
    nonisolated private static let bookmarkDefaultsKey = "English.iCloudSyncFolderBookmark.v1"
    nonisolated private static let lastSyncTimestampKey = "English.iCloudSyncLastTime.v1"
    nonisolated private static let syncFilename = "english_sync_v9.json"
    nonisolated private static let v8SyncFilename = "english_sync_v8.json"
    nonisolated private static let v7SyncFilename = "english_sync_v7.json"
    nonisolated private static let legacySyncFilename = "english_store_v2.json"
    nonisolated private static let packsSubfolderName = "UserPacks"
    nonisolated private static let strokesSubfolderName = "EnglishStrokes"
    nonisolated private static let exportsSubfolderName = "StudyExports"

    var status: ICloudSyncStatus = .disconnected
    var boundFolderDisplayPath: String?
    var showingFolderPicker: Bool = false
    var lastExportedMarkdownPath: String?

    private var boundFolderURL: URL?
    private var hasActiveSecurityScope: Bool = false
    private var lastObservedRemoteMTime: TimeInterval = 0
    private var lastForegroundProbeAt: Date = .distantPast
    private var isSyncInFlight: Bool = false

    init() {
        restoreSavedFolderBinding()
    }

    var isConnected: Bool {
        boundFolderURL != nil
    }

    var activeExportFolderURL: URL? {
        boundFolderURL
    }

    var statusSummaryText: String {
        switch status {
        case .disconnected:
            return "未绑定同步目录（点击下方选择或新建 iCloud 云盘文件夹）"
        case .syncing:
            return "后台异步合并 iCloud 云盘全量学习记录与涂鸦笔迹..."
        case .synced(let date):
            let fmt = DateFormatter()
            fmt.dateFormat = "MM-dd HH:mm:ss"
            return "已自动同步全量数据与笔迹 · 最近同步 \(fmt.string(from: date))"
        case .error(let msg):
            return "同步提示：\(msg)"
        }
    }

    // MARK: - Folder Binding

    func restoreSavedFolderBinding() {
        if let bookmarkData = UserDefaults.standard.data(forKey: Self.bookmarkDefaultsKey) {
            var isStale = false
            #if os(macOS)
            let opts: URL.BookmarkResolutionOptions = [.withSecurityScope]
            #else
            let opts: URL.BookmarkResolutionOptions = []
            #endif
            if let resolvedURL = try? URL(
                resolvingBookmarkData: bookmarkData,
                options: opts,
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            ) {
                activateBinding(to: resolvedURL, saveBookmark: isStale)
                return
            }
        }

        if let ubiq = FileManager.default.url(forUbiquityContainerIdentifier: nil)?
            .appendingPathComponent("Documents/English", isDirectory: true) {
            try? FileManager.default.createDirectory(at: ubiq, withIntermediateDirectories: true)
            activateBinding(to: ubiq, saveBookmark: false)
        }
    }

    @discardableResult
    func autoCreateDefaultICloudFolder(dataStore: EnglishDataStore, libraryStore: (any ExamPackSyncReloadable)? = nil) -> Bool {
        let fm = FileManager.default
        #if os(macOS)
        let cloudDocs = fm.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs", isDirectory: true)
        if fm.fileExists(atPath: cloudDocs.path) {
            let target = cloudDocs.appendingPathComponent("English", isDirectory: true)
            do {
                try fm.createDirectory(at: target, withIntermediateDirectories: true)
                activateBinding(to: target, saveBookmark: true)
                syncNow(dataStore: dataStore, libraryStore: libraryStore)
                return true
            } catch {
                status = .error("无法创建 iCloud 云盘目录：\(error.localizedDescription)")
                return false
            }
        }
        #endif

        if let ubiq = fm.url(forUbiquityContainerIdentifier: nil)?
            .appendingPathComponent("Documents/English", isDirectory: true) {
            do {
                try fm.createDirectory(at: ubiq, withIntermediateDirectories: true)
                activateBinding(to: ubiq, saveBookmark: false)
                syncNow(dataStore: dataStore, libraryStore: libraryStore)
                return true
            } catch {
                status = .error(error.localizedDescription)
            }
        }

        showingFolderPicker = true
        return false
    }

    func bindSelectedFolder(_ pickedURL: URL, dataStore: EnglishDataStore, libraryStore: (any ExamPackSyncReloadable)? = nil) {
        let scoped = pickedURL.startAccessingSecurityScopedResource()
        let lastName = pickedURL.lastPathComponent.lowercased()
        let finalFolderURL: URL
        if lastName == "com~apple~clouddocs" || lastName == "icloud drive" || lastName == "icloud 云盘" || lastName == "documents" {
            finalFolderURL = pickedURL.appendingPathComponent("English", isDirectory: true)
            try? FileManager.default.createDirectory(at: finalFolderURL, withIntermediateDirectories: true)
        } else {
            finalFolderURL = pickedURL
        }

        saveBookmark(for: pickedURL, targetSubfolderName: finalFolderURL == pickedURL ? nil : "English")
        if scoped {
            hasActiveSecurityScope = true
        }
        boundFolderURL = finalFolderURL
        boundFolderDisplayPath = Self.prettyFolderPath(finalFolderURL)
        syncNow(dataStore: dataStore, libraryStore: libraryStore)
    }

    func disconnectFolder() {
        if hasActiveSecurityScope, let url = boundFolderURL {
            url.stopAccessingSecurityScopedResource()
            hasActiveSecurityScope = false
        }
        boundFolderURL = nil
        boundFolderDisplayPath = nil
        UserDefaults.standard.removeObject(forKey: Self.bookmarkDefaultsKey)
        status = .disconnected
    }

    private func activateBinding(to url: URL, saveBookmark shouldSave: Bool) {
        if hasActiveSecurityScope, let prev = boundFolderURL {
            prev.stopAccessingSecurityScopedResource()
        }
        hasActiveSecurityScope = url.startAccessingSecurityScopedResource()
        var target = url
        let lower = url.lastPathComponent.lowercased()
        if lower == "com~apple~clouddocs" || lower == "icloud drive" || lower == "icloud 云盘" {
            target = url.appendingPathComponent("English", isDirectory: true)
        }
        try? FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        boundFolderURL = target
        boundFolderDisplayPath = Self.prettyFolderPath(target)
        if shouldSave {
            saveBookmark(for: url, targetSubfolderName: nil)
        }
        if let ts = UserDefaults.standard.object(forKey: Self.lastSyncTimestampKey) as? Double, ts > 0 {
            status = .synced(Date(timeIntervalSince1970: ts))
        } else {
            status = .synced(.now)
        }
    }

    private func saveBookmark(for url: URL, targetSubfolderName: String?) {
        #if os(macOS)
        let opts: URL.BookmarkCreationOptions = [.withSecurityScope]
        #else
        let opts: URL.BookmarkCreationOptions = [.minimalBookmark]
        #endif
        if let data = try? url.bookmarkData(options: opts, includingResourceValuesForKeys: nil, relativeTo: nil) {
            UserDefaults.standard.set(data, forKey: Self.bookmarkDefaultsKey)
        } else if let fallback = try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) {
            UserDefaults.standard.set(fallback, forKey: Self.bookmarkDefaultsKey)
        }
        _ = targetSubfolderName
    }

    private static func prettyFolderPath(_ url: URL) -> String {
        let path = url.path
        if let range = path.range(of: "com~apple~CloudDocs") {
            let suffix = path[range.upperBound...].trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            return suffix.isEmpty ? "iCloud 云盘" : "iCloud 云盘 / \(suffix)"
        }
        return "iCloud 云盘 / \(url.lastPathComponent)"
    }

    // MARK: - Foreground Incremental Auto-Pull (Non-Blocking Background Probe!)

    func checkAndPullIfRemoteNewer(dataStore: EnglishDataStore, libraryStore: (any ExamPackSyncReloadable)? = nil) {
        guard let folderURL = boundFolderURL, !isSyncInFlight else { return }
        let now = Date()
        guard now.timeIntervalSince(lastForegroundProbeAt) >= 2.5 else { return }
        lastForegroundProbeAt = now

        let prevMTime = lastObservedRemoteMTime
        Task.detached(priority: .utility) { [weak self] in
            let fm = FileManager.default
            let candidates = [Self.syncFilename, Self.v8SyncFilename, Self.v7SyncFilename]
                .map { folderURL.appendingPathComponent($0) }
            for u in candidates {
                try? fm.startDownloadingUbiquitousItem(at: u)
            }
            let existing = candidates.first { fm.fileExists(atPath: $0.path) }
            var shouldSync = (prevMTime == 0)
            if let existing,
               let attrs = try? fm.attributesOfItem(atPath: existing.path),
               let modDate = attrs[.modificationDate] as? Date {
                if modDate.timeIntervalSince1970 > prevMTime + 0.5 {
                    shouldSync = true
                }
            }
            if shouldSync {
                await MainActor.run {
                    self?.syncNow(dataStore: dataStore, libraryStore: libraryStore)
                }
            }
        }
    }

    // MARK: - Off-Main-Thread Coordinated Bidirectional Sync (Compact JSON + .stroke Ink + mtime Packs)

    func syncNow(dataStore: EnglishDataStore, libraryStore: (any ExamPackSyncReloadable)? = nil) {
        guard let folderURL = boundFolderURL, !isSyncInFlight else { return }
        isSyncInFlight = true
        status = .syncing
        let localStrokesDir = dataStore.activeStrokesDirectoryURL

        Task.detached(priority: .utility) { [weak self] in
            let fm = FileManager.default
            try? fm.createDirectory(at: folderURL, withIntermediateDirectories: true)

            let v9URL = folderURL.appendingPathComponent(Self.syncFilename)
            let v8URL = folderURL.appendingPathComponent(Self.v8SyncFilename)
            let v7URL = folderURL.appendingPathComponent(Self.v7SyncFilename)
            let legacyURL = folderURL.appendingPathComponent(Self.legacySyncFilename)

            for u in [v9URL, v8URL, v7URL] {
                try? fm.startDownloadingUbiquitousItem(at: u)
            }

            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            var remoteSnapshot: EnglishPersistedSnapshot?
            let coordinator = NSFileCoordinator(filePresenter: nil)
            var coordErr: NSError?

            if let readTarget = [v9URL, v8URL, v7URL, legacyURL].first(where: { fm.fileExists(atPath: $0.path) }) {
                coordinator.coordinate(readingItemAt: readTarget, options: [], error: &coordErr) { readURL in
                    if let data = try? Data(contentsOf: readURL) {
                        remoteSnapshot = try? decoder.decode(EnglishPersistedSnapshot.self, from: data)
                    }
                }
            }

            // Merge remote snapshot onto MainActor cleanly without blocking file I/O
            let mergedSnapshot: EnglishPersistedSnapshot = await MainActor.run {
                if let remoteSnapshot {
                    dataStore.mergeRemoteSnapshot(remoteSnapshot, applyLocallyWithoutCloudLoop: true)
                }
                return dataStore.currentPersistedSnapshot(includeStrokes: false)
            }

            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            var writeErrorMessage: String?
            var observedMTime = Date().timeIntervalSince1970

            if let encoded = try? encoder.encode(mergedSnapshot) {
                var wErr: NSError?
                coordinator.coordinate(writingItemAt: v9URL, options: .forReplacing, error: &wErr) { writeURL in
                    try? encoded.write(to: writeURL, options: .atomic)
                }
                if let wErr {
                    writeErrorMessage = wErr.localizedDescription
                } else if let attrs = try? fm.attributesOfItem(atPath: v9URL.path),
                          let modDate = attrs[.modificationDate] as? Date {
                    observedMTime = modDate.timeIntervalSince1970
                }
            }

            // Bidirectional mtime-aware sync for EnglishStrokes/*.stroke & UserPacks/*.json
            Self.syncDirectoryByMTime(
                localDir: localStrokesDir,
                cloudDir: folderURL.appendingPathComponent(Self.strokesSubfolderName, isDirectory: true),
                allowedExtensions: ["stroke"]
            )
            let importedPacks = Self.syncCustomExamPacksInBackground(in: folderURL)

            await MainActor.run { [weak self] in
                guard let self else { return }
                self.isSyncInFlight = false
                if let writeErrorMessage {
                    self.status = .error(writeErrorMessage)
                    return
                }
                if importedPacks {
                    libraryStore?.loadAllDocuments()
                    libraryStore?.syncValidSidebarYear()
                }
                let now = Date()
                self.lastObservedRemoteMTime = observedMTime
                UserDefaults.standard.set(now.timeIntervalSince1970, forKey: Self.lastSyncTimestampKey)
                self.status = .synced(now)
            }
        }
    }

    func pushLocalChangesIfConnected(dataStore: EnglishDataStore) {
        guard let folderURL = boundFolderURL else { return }
        let syncFileURL = folderURL.appendingPathComponent(Self.syncFilename)
        let snapshot = dataStore.currentPersistedSnapshot(includeStrokes: false)
        let localStrokesDir = dataStore.activeStrokesDirectoryURL

        Task.detached(priority: .utility) { [weak self] in
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            guard let data = try? encoder.encode(snapshot) else { return }

            let coordinator = NSFileCoordinator(filePresenter: nil)
            var err: NSError?
            coordinator.coordinate(writingItemAt: syncFileURL, options: .forReplacing, error: &err) { writeURL in
                try? data.write(to: writeURL, options: .atomic)
            }
            Self.syncDirectoryByMTime(
                localDir: localStrokesDir,
                cloudDir: folderURL.appendingPathComponent(Self.strokesSubfolderName, isDirectory: true),
                allowedExtensions: ["stroke"]
            )
            guard err == nil else { return }
            let now = Date()
            let mtime = ((try? FileManager.default.attributesOfItem(atPath: syncFileURL.path))?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? now.timeIntervalSince1970
            await MainActor.run { [weak self] in
                self?.lastObservedRemoteMTime = mtime
                UserDefaults.standard.set(now.timeIntervalSince1970, forKey: Self.lastSyncTimestampKey)
                self?.status = .synced(now)
            }
        }
    }

    // MARK: - 1-Tap Markdown Study Booklet Export

    @discardableResult
    func exportMarkdownBooklet(filename: String, content: String) -> (url: URL, displayPath: String)? {
        let fm = FileManager.default
        let baseDir: URL
        let displayPrefix: String

        if let folderURL = boundFolderURL {
            baseDir = folderURL.appendingPathComponent(Self.exportsSubfolderName, isDirectory: true)
            displayPrefix = "\(boundFolderDisplayPath ?? "iCloud 云盘") / \(Self.exportsSubfolderName)"
        } else {
            let docs = fm.urls(for: .documentDirectory, in: .userDomainMask).first ?? fm.temporaryDirectory
            baseDir = docs.appendingPathComponent(Self.exportsSubfolderName, isDirectory: true)
            displayPrefix = "本地文稿 / \(Self.exportsSubfolderName)"
        }

        try? fm.createDirectory(at: baseDir, withIntermediateDirectories: true)
        let targetURL = baseDir.appendingPathComponent(filename)
        guard let data = content.data(using: .utf8) else { return nil }

        let coordinator = NSFileCoordinator(filePresenter: nil)
        var writeErr: NSError?
        coordinator.coordinate(writingItemAt: targetURL, options: .forReplacing, error: &writeErr) { writeURL in
            try? data.write(to: writeURL, options: .atomic)
        }
        guard writeErr == nil else { return nil }
        let display = "\(displayPrefix) / \(filename)"
        lastExportedMarkdownPath = display
        return (targetURL, display)
    }

    // MARK: - Background mtime-Aware Directory Sync Helpers

    @discardableResult
    nonisolated private static func syncDirectoryByMTime(
        localDir: URL,
        cloudDir: URL,
        allowedExtensions: Set<String>
    ) -> Bool {
        let fm = FileManager.default
        try? fm.createDirectory(at: localDir, withIntermediateDirectories: true)
        try? fm.createDirectory(at: cloudDir, withIntermediateDirectories: true)

        func mtime(of url: URL) -> Date {
            (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
        }

        let localItems = (try? fm.contentsOfDirectory(at: localDir, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        for item in localItems where allowedExtensions.contains(item.pathExtension.lowercased()) {
            let dst = cloudDir.appendingPathComponent(item.lastPathComponent)
            if !fm.fileExists(atPath: dst.path) || mtime(of: item) > mtime(of: dst).addingTimeInterval(1.0) {
                try? fm.removeItem(at: dst)
                try? fm.copyItem(at: item, to: dst)
            }
        }

        var pulledNewerToLocal = false
        let cloudItems = (try? fm.contentsOfDirectory(at: cloudDir, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        for cItem in cloudItems {
            try? fm.startDownloadingUbiquitousItem(at: cItem)
            guard allowedExtensions.contains(cItem.pathExtension.lowercased()) else { continue }
            let dst = localDir.appendingPathComponent(cItem.lastPathComponent)
            if !fm.fileExists(atPath: dst.path) || mtime(of: cItem) > mtime(of: dst).addingTimeInterval(1.0) {
                try? fm.removeItem(at: dst)
                if (try? fm.copyItem(at: cItem, to: dst)) != nil {
                    pulledNewerToLocal = true
                }
            }
        }
        return pulledNewerToLocal
    }

    nonisolated private static func syncCustomExamPacksInBackground(in cloudFolder: URL) -> Bool {
        guard let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return false
        }
        let localPacksDir = appSupport.appendingPathComponent("EnglishPacks", isDirectory: true)
        let cloudPacksDir = cloudFolder.appendingPathComponent(Self.packsSubfolderName, isDirectory: true)
        let pulledJSON = syncDirectoryByMTime(
            localDir: localPacksDir,
            cloudDir: cloudPacksDir,
            allowedExtensions: ["json"]
        )
        _ = syncDirectoryByMTime(
            localDir: localPacksDir.appendingPathComponent("Figures", isDirectory: true),
            cloudDir: cloudPacksDir.appendingPathComponent("Figures", isDirectory: true),
            allowedExtensions: ["jpg", "jpeg", "png"]
        )
        return pulledJSON
    }
}
