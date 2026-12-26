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
    private static let bookmarkDefaultsKey = "English.iCloudSyncFolderBookmark.v1"
    private static let lastSyncTimestampKey = "English.iCloudSyncLastTime.v1"
    private static let syncFilename = "english_sync_v8.json"
    private static let v7SyncFilename = "english_sync_v7.json"
    private static let legacySyncFilename = "english_store_v2.json"
    private static let packsSubfolderName = "UserPacks"
    private static let exportsSubfolderName = "StudyExports"

    var status: ICloudSyncStatus = .disconnected
    var boundFolderDisplayPath: String?
    var showingFolderPicker: Bool = false
    var lastExportedMarkdownPath: String?

    private var boundFolderURL: URL?
    private var hasActiveSecurityScope: Bool = false
    private var lastObservedRemoteMTime: TimeInterval = 0
    private var lastForegroundProbeAt: Date = .distantPast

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
            return "正在与 iCloud 云盘文件夹双向合并全量学习数据..."
        case .synced(let date):
            let fmt = DateFormatter()
            fmt.dateFormat = "MM-dd HH:mm:ss"
            return "已自动同步全量数据 · 最近同步 \(fmt.string(from: date))"
        case .error(let msg):
            return "同步提示：\(msg)"
        }
    }

    // MARK: - Folder Binding (User-Selected iCloud Drive Folder OR Auto-Created macOS / Ubiquity Folder)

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

    // MARK: - Foreground Incremental Auto-Pull (Zero-Click Cross-Device Resume)

    func checkAndPullIfRemoteNewer(dataStore: EnglishDataStore, libraryStore: (any ExamPackSyncReloadable)? = nil) {
        guard let folderURL = boundFolderURL else { return }
        let now = Date()
        guard now.timeIntervalSince(lastForegroundProbeAt) >= 2.5 else { return }
        lastForegroundProbeAt = now

        let fm = FileManager.default
        let v8URL = folderURL.appendingPathComponent(Self.syncFilename)
        let v7URL = folderURL.appendingPathComponent(Self.v7SyncFilename)
        try? fm.startDownloadingUbiquitousItem(at: v8URL)
        try? fm.startDownloadingUbiquitousItem(at: v7URL)

        let candidate = fm.fileExists(atPath: v8URL.path) ? v8URL : (fm.fileExists(atPath: v7URL.path) ? v7URL : nil)
        if let candidate,
           let attrs = try? fm.attributesOfItem(atPath: candidate.path),
           let modDate = attrs[.modificationDate] as? Date {
            let mtime = modDate.timeIntervalSince1970
            if mtime > lastObservedRemoteMTime + 0.5 || lastObservedRemoteMTime == 0 {
                syncNow(dataStore: dataStore, libraryStore: libraryStore)
            }
        } else if lastObservedRemoteMTime == 0 {
            syncNow(dataStore: dataStore, libraryStore: libraryStore)
        }
    }

    // MARK: - Bidirectional Coordinated Full-Data Sync (Snapshot v8 + UserPacks)

    func syncNow(dataStore: EnglishDataStore, libraryStore: (any ExamPackSyncReloadable)? = nil) {
        guard let folderURL = boundFolderURL else { return }
        status = .syncing

        let fm = FileManager.default
        try? fm.createDirectory(at: folderURL, withIntermediateDirectories: true)

        let syncFileURL = folderURL.appendingPathComponent(Self.syncFilename)
        let v7FileURL = folderURL.appendingPathComponent(Self.v7SyncFilename)
        let legacyFileURL = folderURL.appendingPathComponent(Self.legacySyncFilename)

        try? fm.startDownloadingUbiquitousItem(at: syncFileURL)
        try? fm.startDownloadingUbiquitousItem(at: v7FileURL)

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        var remoteSnapshot: EnglishPersistedSnapshot?
        var coordinatorError: NSError?
        let coordinator = NSFileCoordinator(filePresenter: nil)

        let candidateReadURL: URL? = [syncFileURL, v7FileURL, legacyFileURL].first { fm.fileExists(atPath: $0.path) }
        if let readTarget = candidateReadURL {
            coordinator.coordinate(readingItemAt: readTarget, options: [], error: &coordinatorError) { readURL in
                if let data = try? Data(contentsOf: readURL) {
                    remoteSnapshot = try? decoder.decode(EnglishPersistedSnapshot.self, from: data)
                }
            }
        }

        if let remoteSnapshot {
            dataStore.mergeRemoteSnapshot(remoteSnapshot, applyLocallyWithoutCloudLoop: true)
        }

        let mergedSnapshot = dataStore.currentPersistedSnapshot()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601

        if let encodedData = try? encoder.encode(mergedSnapshot) {
            var writeErr: NSError?
            coordinator.coordinate(writingItemAt: syncFileURL, options: .forReplacing, error: &writeErr) { writeURL in
                try? encodedData.write(to: writeURL, options: .atomic)
            }
            if let writeErr {
                status = .error(writeErr.localizedDescription)
                return
            }
            if let attrs = try? fm.attributesOfItem(atPath: syncFileURL.path),
               let modDate = attrs[.modificationDate] as? Date {
                lastObservedRemoteMTime = modDate.timeIntervalSince1970
            } else {
                lastObservedRemoteMTime = Date().timeIntervalSince1970
            }
        }

        syncCustomExamPacks(in: folderURL, libraryStore: libraryStore)

        let now = Date()
        UserDefaults.standard.set(now.timeIntervalSince1970, forKey: Self.lastSyncTimestampKey)
        status = .synced(now)
    }

    func pushLocalChangesIfConnected(dataStore: EnglishDataStore) {
        guard let folderURL = boundFolderURL else { return }
        let syncFileURL = folderURL.appendingPathComponent(Self.syncFilename)
        let snapshot = dataStore.currentPersistedSnapshot()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(snapshot) else { return }

        let coordinator = NSFileCoordinator(filePresenter: nil)
        var err: NSError?
        coordinator.coordinate(writingItemAt: syncFileURL, options: .forReplacing, error: &err) { writeURL in
            try? data.write(to: writeURL, options: .atomic)
        }
        if err == nil {
            let now = Date()
            if let attrs = try? FileManager.default.attributesOfItem(atPath: syncFileURL.path),
               let modDate = attrs[.modificationDate] as? Date {
                lastObservedRemoteMTime = modDate.timeIntervalSince1970
            } else {
                lastObservedRemoteMTime = now.timeIntervalSince1970
            }
            UserDefaults.standard.set(now.timeIntervalSince1970, forKey: Self.lastSyncTimestampKey)
            status = .synced(now)
        }
    }

    // MARK: - 1-Tap Markdown Study Booklet Export to iCloud Drive / Documents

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

    private func syncCustomExamPacks(in cloudFolder: URL, libraryStore: (any ExamPackSyncReloadable)?) {
        let fm = FileManager.default
        guard let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return }
        let localPacksDir = appSupport.appendingPathComponent("EnglishPacks", isDirectory: true)
        let cloudPacksDir = cloudFolder.appendingPathComponent(Self.packsSubfolderName, isDirectory: true)
        let localFiguresDir = localPacksDir.appendingPathComponent("Figures", isDirectory: true)
        let cloudFiguresDir = cloudPacksDir.appendingPathComponent("Figures", isDirectory: true)
        try? fm.createDirectory(at: localPacksDir, withIntermediateDirectories: true)
        try? fm.createDirectory(at: cloudPacksDir, withIntermediateDirectories: true)
        try? fm.createDirectory(at: localFiguresDir, withIntermediateDirectories: true)
        try? fm.createDirectory(at: cloudFiguresDir, withIntermediateDirectories: true)

        let localFiles = (try? fm.contentsOfDirectory(at: localPacksDir, includingPropertiesForKeys: nil))?
            .filter { $0.pathExtension.lowercased() == "json" } ?? []
        for lf in localFiles {
            let dst = cloudPacksDir.appendingPathComponent(lf.lastPathComponent)
            if !fm.fileExists(atPath: dst.path) {
                try? fm.copyItem(at: lf, to: dst)
            }
        }

        let localFigs = (try? fm.contentsOfDirectory(at: localFiguresDir, includingPropertiesForKeys: nil))?
            .filter { ["jpg", "jpeg", "png"].contains($0.pathExtension.lowercased()) } ?? []
        for fig in localFigs {
            let dst = cloudFiguresDir.appendingPathComponent(fig.lastPathComponent)
            if !fm.fileExists(atPath: dst.path) {
                try? fm.copyItem(at: fig, to: dst)
            }
        }

        var importedNewFromCloud = false
        let cloudFiles = (try? fm.contentsOfDirectory(at: cloudPacksDir, includingPropertiesForKeys: nil)) ?? []
        for cf in cloudFiles {
            try? fm.startDownloadingUbiquitousItem(at: cf)
            guard cf.pathExtension.lowercased() == "json" else { continue }
            let dst = localPacksDir.appendingPathComponent(cf.lastPathComponent)
            if !fm.fileExists(atPath: dst.path) {
                if (try? fm.copyItem(at: cf, to: dst)) != nil {
                    importedNewFromCloud = true
                }
            }
        }

        let cloudFigs = (try? fm.contentsOfDirectory(at: cloudFiguresDir, includingPropertiesForKeys: nil)) ?? []
        for cfig in cloudFigs {
            try? fm.startDownloadingUbiquitousItem(at: cfig)
            guard ["jpg", "jpeg", "png"].contains(cfig.pathExtension.lowercased()) else { continue }
            let dst = localFiguresDir.appendingPathComponent(cfig.lastPathComponent)
            if !fm.fileExists(atPath: dst.path) {
                try? fm.copyItem(at: cfig, to: dst)
            }
        }

        if importedNewFromCloud {
            libraryStore?.loadAllDocuments()
            libraryStore?.syncValidSidebarYear()
        }
    }
}
