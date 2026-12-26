import SwiftUI
import Observation
import AVFoundation
#if canImport(MediaPlayer)
import MediaPlayer
#endif
#if os(iOS)
import UIKit
typealias EnglishPlatformImage = UIImage
#elseif os(macOS)
import AppKit
typealias EnglishPlatformImage = NSImage
#endif

// MARK: - 1. Unified Multi-Directory Exam Resource Locator with In-Memory NSCache (v1.4.0)

enum ExamResourceLocator {
    nonisolated(unsafe) static var mountedExternalAudioFolderURL: URL?

    nonisolated(unsafe) private static let decodedImageCache: NSCache<NSString, EnglishPlatformImage> = {
        let cache = NSCache<NSString, EnglishPlatformImage>()
        cache.countLimit = 96
        return cache
    }()

    static var appSupportPacksDirectory: URL? {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        return base.appendingPathComponent("EnglishPacks", isDirectory: true)
    }

    static var documentsUserPacksDirectory: URL? {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?
            .appendingPathComponent("UserPacks", isDirectory: true)
    }

    private static var workspaceUserPacksRoots: [URL] {
        let fm = FileManager.default
        var roots: [URL] = []
        #if os(macOS)
        roots.append(URL(fileURLWithPath: "/Users/zuodehui/English/UserPacks", isDirectory: true))
        #endif
        roots.append(URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent("UserPacks", isDirectory: true))
        return roots
    }

    static func locateFigureURL(filename: String) -> URL? {
        guard !filename.isEmpty else { return nil }
        let fm = FileManager.default
        let ns = filename as NSString
        let base = ns.deletingPathExtension
        let ext = ns.pathExtension.isEmpty ? "jpg" : ns.pathExtension

        var candidates: [URL?] = [
            appSupportPacksDirectory?.appendingPathComponent("Figures/\(filename)"),
            documentsUserPacksDirectory?.appendingPathComponent("Figures/\(filename)")
        ]
        for root in workspaceUserPacksRoots {
            candidates.append(root.appendingPathComponent("Figures/\(filename)"))
        }
        candidates.append(contentsOf: [
            Bundle.main.url(forResource: base, withExtension: ext, subdirectory: "SampleBundles/ExamFigures"),
            Bundle.main.url(forResource: base, withExtension: ext, subdirectory: "ExamFigures"),
            Bundle.main.url(forResource: base, withExtension: ext, subdirectory: "SampleBundles"),
            Bundle.main.url(forResource: base, withExtension: ext),
            URL(fileURLWithPath: fm.currentDirectoryPath)
                .appendingPathComponent("EnglishApp/Resources/SampleBundles/ExamFigures/\(filename)")
        ])
        return candidates.compactMap { $0 }.first(where: { fm.fileExists(atPath: $0.path) })
    }

    static func swiftUIImage(filename: String) -> Image? {
        guard !filename.isEmpty else { return nil }
        let cacheKey = filename as NSString
        if let cached = decodedImageCache.object(forKey: cacheKey) {
            #if os(iOS)
            return Image(uiImage: cached)
            #else
            return Image(nsImage: cached)
            #endif
        }
        guard let url = locateFigureURL(filename: filename) else { return nil }
        #if os(iOS)
        if let uiImg = UIImage(contentsOfFile: url.path) {
            decodedImageCache.setObject(uiImg, forKey: cacheKey)
            return Image(uiImage: uiImg)
        }
        #else
        if let nsImg = NSImage(contentsOf: url) {
            decodedImageCache.setObject(nsImg, forKey: cacheKey)
            return Image(nsImage: nsImg)
        }
        #endif
        return nil
    }

    static func clearImageCache() {
        decodedImageCache.removeAllObjects()
    }

    static func locateAudioURL(filename: String) -> URL? {
        guard !filename.isEmpty else { return nil }
        let fm = FileManager.default
        let ns = filename as NSString
        let base = ns.deletingPathExtension
        let primaryExt = ns.pathExtension.isEmpty ? "mp3" : ns.pathExtension
        let tryExts = Array(NSOrderedSet(array: [primaryExt, "m4a", "mp3", "aac", "wav"])) as? [String] ?? [primaryExt]

        let appSupportAudio = appSupportPacksDirectory?.appendingPathComponent("Audio", isDirectory: true)
        let docsAudio = documentsUserPacksDirectory?.appendingPathComponent("Audio", isDirectory: true)

        for ext in tryExts {
            let fname = "\(base).\(ext)"
            var candidates: [URL?] = [
                mountedExternalAudioFolderURL?.appendingPathComponent(fname),
                mountedExternalAudioFolderURL?.appendingPathComponent("Audio/\(fname)"),
                appSupportAudio?.appendingPathComponent(fname),
                docsAudio?.appendingPathComponent(fname)
            ]
            for root in workspaceUserPacksRoots {
                candidates.append(root.appendingPathComponent("Audio/\(fname)"))
            }
            candidates.append(contentsOf: [
                Bundle.main.url(forResource: base, withExtension: ext, subdirectory: "SampleBundles/ExamAudio"),
                Bundle.main.url(forResource: base, withExtension: ext, subdirectory: "ExamAudio"),
                Bundle.main.url(forResource: base, withExtension: ext, subdirectory: "SampleBundles"),
                Bundle.main.url(forResource: base, withExtension: ext)
            ])
            if let hit = candidates.compactMap({ $0 }).first(where: { fm.fileExists(atPath: $0.path) }) {
                return hit
            }
        }

        var fuzzyRoots: [URL] = [mountedExternalAudioFolderURL, appSupportAudio, docsAudio].compactMap { $0 }
        for root in workspaceUserPacksRoots {
            fuzzyRoots.append(root.appendingPathComponent("Audio", isDirectory: true))
        }
        return CETAudioMatcherService.fuzzyMatchAudioURL(requestedFilename: filename, searchRoots: fuzzyRoots)
    }
}

// Compatibility forwarders
enum BundledExamFigureLoader {
    static func locateImageURL(filename: String) -> URL? { ExamResourceLocator.locateFigureURL(filename: filename) }
    static func swiftUIImage(filename: String) -> Image? { ExamResourceLocator.swiftUIImage(filename: filename) }
}

enum BundledExamAudioLoader {
    static var mountedExternalAudioFolderURL: URL? {
        get { ExamResourceLocator.mountedExternalAudioFolderURL }
        set { ExamResourceLocator.mountedExternalAudioFolderURL = newValue }
    }
    static func locateAudioURL(filename: String) -> URL? { ExamResourceLocator.locateAudioURL(filename: filename) }
}

// MARK: - 2. Isolated 1s Clock State (Zero 1Hz Re-Render Broadcast to Passage & Question Panes!)

@MainActor
@Observable
final class ExamClockState {
    var remainingSeconds: Int
    var elapsedSeconds: Int
    var timerActive: Bool = true
    private let recommendedMinutes: Int

    init(recommendedMinutes: Int, restoredElapsedSeconds: Int = 0) {
        self.recommendedMinutes = recommendedMinutes
        self.elapsedSeconds = restoredElapsedSeconds
        self.remainingSeconds = max(0, recommendedMinutes * 60 - restoredElapsedSeconds)
    }

    func tickOneSecond(isSubmitted: Bool) {
        guard !isSubmitted, timerActive else { return }
        elapsedSeconds += 1
        if remainingSeconds > 0 {
            remainingSeconds -= 1
        }
    }

    func reset() {
        remainingSeconds = recommendedMinutes * 60
        elapsedSeconds = 0
        timerActive = true
    }

    func liveWPM(wordCount: Int) -> Int? {
        guard elapsedSeconds >= 15, wordCount > 0 else { return nil }
        return min(480, Int((Double(wordCount) / (Double(elapsedSeconds) / 60.0)).rounded()))
    }
}

// MARK: - 3. Isolated Audio Scrubber Progress + O(1) Transition-Only Spoken Sentence Tracker

@MainActor
@Observable
final class ExamAudioScrubberState {
    var currentTime: Double = 0
    var duration: Double = 0
}

@MainActor
@Observable
final class ExamAudioPlayerController {
    private static let supportedRates: [Float] = [0.8, 1.0, 1.25, 1.5]

    var isAvailable: Bool = false
    var isPlaying: Bool = false
    var playbackRate: Float = 1.0
    var nowPlayingTitle: String = "English 真题听力"
    var nowPlayingSubtitle: String = ""

    /// Isolated scrubber state so 1Hz time ticks only redraw the slider/time text, NOT the 1,000-word passage!
    let scrubber = ExamAudioScrubberState()

    /// Cached spoken sentence ID — mutated ONLY when playback crosses into a different sentence!
    private(set) var cachedSpokenSentenceId: String? = nil

    var abLoopRange: (start: Double, end: Double)? = nil
    var abLoopSentenceId: String? = nil
    var didFinishTrackNaturally: Bool = false

    private var player: AVAudioPlayer?
    private var loadedFilename: String?
    private var remoteCommandsInstalled: Bool = false

    var currentTime: Double {
        get { scrubber.currentTime }
        set { scrubber.currentTime = newValue }
    }

    var duration: Double {
        get { scrubber.duration }
        set { scrubber.duration = newValue }
    }

    func prepareIfNeeded(filename: String, paperTitle: String? = nil, forceReload: Bool = false) {
        if let paperTitle, !paperTitle.isEmpty {
            self.nowPlayingTitle = paperTitle
        }
        guard forceReload || loadedFilename != filename || (!isAvailable && ExamResourceLocator.locateAudioURL(filename: filename) != nil) else {
            refreshProgress(in: nil)
            return
        }
        stop()
        loadedFilename = filename
        guard let url = ExamResourceLocator.locateAudioURL(filename: filename) else {
            isAvailable = false
            return
        }
        do {
            installRemoteCommandsIfNeeded()
            #if os(iOS)
            try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
            try? AVAudioSession.sharedInstance().setActive(true)
            #endif
            let av = try AVAudioPlayer(contentsOf: url)
            av.enableRate = true
            av.rate = playbackRate
            av.prepareToPlay()
            self.player = av
            self.scrubber.duration = max(0.1, av.duration)
            self.scrubber.currentTime = 0
            self.cachedSpokenSentenceId = nil
            self.isAvailable = true
        } catch {
            self.isAvailable = false
        }
    }

    func togglePlayPause(in document: ArticleDocument? = nil) {
        guard let player else { return }
        if player.isPlaying {
            player.pause()
            isPlaying = false
        } else {
            player.enableRate = true
            player.rate = playbackRate
            player.play()
            isPlaying = true
        }
        refreshProgress(in: document)
    }

    func skip(by deltaSeconds: Double, in document: ArticleDocument? = nil) {
        guard let player else { return }
        let next = max(0, min(player.duration, player.currentTime + deltaSeconds))
        player.currentTime = next
        scrubber.currentTime = next
        updateCachedSpokenSentence(in: document, atTime: next)
    }

    func seek(to target: Double, in document: ArticleDocument? = nil) {
        guard let player else { return }
        let clamped = max(0, min(player.duration, target))
        player.currentTime = clamped
        scrubber.currentTime = clamped
        updateCachedSpokenSentence(in: document, atTime: clamped)
    }

    func cycleRate() {
        let idx = Self.supportedRates.firstIndex(of: playbackRate) ?? 1
        let next = Self.supportedRates[(idx + 1) % Self.supportedRates.count]
        playbackRate = next
        if let player {
            player.enableRate = true
            player.rate = next
        }
    }

    func scaledRange(for sentence: ArticleSentence, theoreticalMax: Double) -> (start: Double, end: Double)? {
        guard let s0 = sentence.audioStart, let e0 = sentence.audioEnd, e0 > s0 else { return nil }
        let dur = scrubber.duration
        let scale = ArticleDocument.effectiveAudioTimestampScale(theoreticalMax: theoreticalMax, actualDuration: dur)
        let st = max(0, min(dur, s0 * scale))
        let en = max(st + 0.6, min(dur, e0 * scale))
        return (st, en)
    }

    func playSentence(_ sentence: ArticleSentence, theoreticalMax: Double, enableLoop: Bool) {
        guard let player, let rng = scaledRange(for: sentence, theoreticalMax: theoreticalMax) else { return }
        abLoopRange = enableLoop ? rng : nil
        abLoopSentenceId = enableLoop ? sentence.id : nil
        didFinishTrackNaturally = false
        player.currentTime = rng.start
        scrubber.currentTime = rng.start
        if cachedSpokenSentenceId != sentence.id {
            cachedSpokenSentenceId = sentence.id
        }
        player.enableRate = true
        player.rate = playbackRate
        player.play()
        isPlaying = true
    }

    func clearABLoop() {
        abLoopRange = nil
        abLoopSentenceId = nil
    }

    /// O(1) read for passage views — never loops over paragraphs during SwiftUI body evaluation!
    func activeSpokenSentenceId(in document: ArticleDocument? = nil) -> String? {
        if !isPlaying {
            return abLoopSentenceId
        }
        return cachedSpokenSentenceId ?? abLoopSentenceId
    }

    /// Computes active sentence at most ONCE per tick and mutates `@Observable` state ONLY on sentence transition.
    func updateCachedSpokenSentence(in document: ArticleDocument?, atTime time: Double) {
        guard let document, isAvailable, isPlaying else {
            let fallback = abLoopSentenceId
            if cachedSpokenSentenceId != fallback {
                cachedSpokenSentenceId = fallback
            }
            return
        }
        let theo = document.theoreticalAudioDuration
        guard theo > 10 else { return }
        var matchedId: String? = nil
        outer: for p in document.paragraphs {
            for s in p.sentences {
                if let rng = scaledRange(for: s, theoreticalMax: theo),
                   time >= rng.start && time <= rng.end + 0.35 {
                    matchedId = s.id
                    break outer
                }
            }
        }
        if matchedId != cachedSpokenSentenceId {
            cachedSpokenSentenceId = matchedId
            if let sid = matchedId,
               let sent = document.paragraphs.flatMap(\.sentences).first(where: { $0.id == sid }) {
                updateNowPlayingContext(
                    title: "\(document.displayYearOrBookLabel) · \(document.sectionName)",
                    spokenSentence: sent.text
                )
            }
        }
    }

    func refreshProgress(in document: ArticleDocument? = nil) {
        guard let player else { return }
        let prevPlaying = isPlaying
        var nowTime = player.currentTime
        scrubber.duration = max(0.1, player.duration)
        if let loop = abLoopRange, player.isPlaying, nowTime >= loop.end {
            player.currentTime = loop.start
            nowTime = loop.start
        }
        scrubber.currentTime = nowTime
        if prevPlaying && !player.isPlaying {
            isPlaying = false
            if cachedSpokenSentenceId != nil {
                cachedSpokenSentenceId = nil
            }
            if abLoopRange == nil && (nowTime <= 0.4 || nowTime >= max(1.0, scrubber.duration - 1.5)) {
                didFinishTrackNaturally = true
            }
        } else {
            updateCachedSpokenSentence(in: document, atTime: nowTime)
        }
        publishNowPlayingInfo()
    }

    func updateNowPlayingContext(title: String, spokenSentence: String?) {
        self.nowPlayingTitle = title
        if let spokenSentence, !spokenSentence.isEmpty {
            self.nowPlayingSubtitle = spokenSentence.replacingOccurrences(of: "\n", with: " ")
        }
        publishNowPlayingInfo()
    }

    private func installRemoteCommandsIfNeeded() {
        guard !remoteCommandsInstalled else { return }
        remoteCommandsInstalled = true
        #if canImport(MediaPlayer)
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.isEnabled = true
        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                if let self, !self.isPlaying { self.togglePlayPause() }
            }
            return .success
        }
        center.pauseCommand.isEnabled = true
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                if let self, self.isPlaying { self.togglePlayPause() }
            }
            return .success
        }
        center.togglePlayPauseCommand.isEnabled = true
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.togglePlayPause() }
            return .success
        }
        center.skipForwardCommand.isEnabled = true
        center.skipForwardCommand.preferredIntervals = [5]
        center.skipForwardCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.skip(by: 5) }
            return .success
        }
        center.skipBackwardCommand.isEnabled = true
        center.skipBackwardCommand.preferredIntervals = [5]
        center.skipBackwardCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.skip(by: -5) }
            return .success
        }
        center.changePlaybackPositionCommand.isEnabled = true
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            if let posEvent = event as? MPChangePlaybackPositionCommandEvent {
                let target = posEvent.positionTime
                Task { @MainActor in self?.seek(to: target) }
                return .success
            }
            return .commandFailed
        }
        #endif
    }

    private func publishNowPlayingInfo() {
        #if canImport(MediaPlayer)
        guard isAvailable else { return }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: nowPlayingTitle,
            MPMediaItemPropertyPlaybackDuration: scrubber.duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: scrubber.currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? Double(playbackRate) : 0.0
        ]
        if !nowPlayingSubtitle.isEmpty {
            info[MPMediaItemPropertyArtist] = String(nowPlayingSubtitle.prefix(110))
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        #endif
    }

    func stop() {
        player?.stop()
        isPlaying = false
        abLoopRange = nil
        abLoopSentenceId = nil
        cachedSpokenSentenceId = nil
        #if canImport(MediaPlayer)
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        #endif
    }
}
