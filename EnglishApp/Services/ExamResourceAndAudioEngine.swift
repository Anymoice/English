import SwiftUI
import Observation
import AVFoundation
import CoreMedia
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

// MARK: - 1. Unified Multi-Directory Exam Resource Locator with In-Memory NSCache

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
        roots.append(URL(fileURLWithPath: "/Users/zuodehui/English/LocalIELTS", isDirectory: true))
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
                candidates.append(root.appendingPathComponent(fname))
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

// MARK: - 2. v1.5.0 Offline Energy-Envelope VAD Sentence Timestamp Aligner (for External CET/IELTS MP3s)

struct VADSentenceTimeRange: Codable, Hashable, Sendable {
    let start: Double
    let end: Double
}

final class OfflineAudioVADAligner: @unchecked Sendable {
    static let shared = OfflineAudioVADAligner()

    private let lock = NSLock()
    private let cacheURL: URL
    private var alignmentsByDocId: [String: [String: VADSentenceTimeRange]] = [:]
    private var inFlightDocIds: Set<String> = []

    init(customCacheURL: URL? = nil) {
        if let customCacheURL {
            self.cacheURL = customCacheURL
        } else {
            let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            let dir = base.appendingPathComponent("English", isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            self.cacheURL = dir.appendingPathComponent("vad_alignments_v150.json")
        }
        if let data = try? Data(contentsOf: cacheURL),
           let decoded = try? JSONDecoder().decode([String: [String: VADSentenceTimeRange]].self, from: data) {
            self.alignmentsByDocId = decoded
        }
    }

    func cachedRange(documentId: String, sentenceId: String) -> VADSentenceTimeRange? {
        lock.lock()
        defer { lock.unlock() }
        return alignmentsByDocId[documentId]?[sentenceId]
    }

    func hasAlignedRanges(forDocumentId documentId: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return !(alignmentsByDocId[documentId]?.isEmpty ?? true)
    }

    /// Pure deterministic energy-envelope VAD mapper: detects active speech onset/offset & pause valleys,
    /// mapping each transcript sentence proportionally onto real acoustic speech frames!
    static func mapSentencesToEnergyEnvelope(
        frameRMS: [Float],
        frameDuration: Double,
        totalDuration: Double,
        sentences: [ArticleSentence]
    ) -> [String: VADSentenceTimeRange] {
        let validSentences = sentences.filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        guard !validSentences.isEmpty, totalDuration > 1.0 else { return [:] }

        // Determine speech onset & offset above adaptive noise floor
        var speechStart: Double = 0.0
        var speechEnd: Double = totalDuration
        var activeFrameIndices: [Int] = []

        if !frameRMS.isEmpty {
            let sorted = frameRMS.sorted()
            let noiseFloor = sorted[min(sorted.count - 1, sorted.count / 5)]
            let peak = sorted[min(sorted.count - 1, Int(Double(sorted.count) * 0.92))]
            let threshold = max(0.004, noiseFloor + (peak - noiseFloor) * 0.14)

            for (idx, rms) in frameRMS.enumerated() where rms >= threshold {
                activeFrameIndices.append(idx)
            }
            if let firstActive = activeFrameIndices.first, let lastActive = activeFrameIndices.last {
                speechStart = max(0.0, Double(firstActive) * frameDuration - 0.15)
                speechEnd = min(totalDuration, Double(lastActive + 1) * frameDuration + 0.25)
                if speechEnd <= speechStart + 1.0 {
                    speechStart = 0.0
                    speechEnd = totalDuration
                }
            }
        }

        // Weight each sentence by spoken syllable/word density + natural inter-sentence pause
        let weights: [Double] = validSentences.map { sent in
            let body = sent.speakerDialogueSplit?.utterance ?? sent.text
            let words = max(1, body.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).count)
            return Double(words) + 1.1
        }
        let totalWeight = max(1.0, weights.reduce(0, +))

        var mapped: [String: VADSentenceTimeRange] = [:]
        if activeFrameIndices.count >= validSentences.count * 2 {
            // Map sentence cumulative weights onto cumulative active-speech frames so long silences (e.g. CET question pauses!) are automatically skipped!
            var cursorFramePos = 0
            var cumulativeWeight = 0.0
            let totalActive = activeFrameIndices.count
            for (idx, sent) in validSentences.enumerated() {
                let startFrameIdx = activeFrameIndices[min(totalActive - 1, cursorFramePos)]
                cumulativeWeight += weights[idx]
                let targetActivePos = min(totalActive, max(cursorFramePos + 1, Int((cumulativeWeight / totalWeight * Double(totalActive)).rounded())))
                let endFrameIdx = activeFrameIndices[min(totalActive - 1, max(0, targetActivePos - 1))]
                let st = max(0.0, Double(startFrameIdx) * frameDuration - 0.08)
                let en = min(totalDuration, max(st + 0.85, Double(endFrameIdx + 1) * frameDuration + 0.18))
                mapped[sent.id] = VADSentenceTimeRange(start: st, end: en)
                cursorFramePos = min(totalActive - 1, targetActivePos)
            }
        } else {
            let span = max(1.0, speechEnd - speechStart)
            var cursor = speechStart
            for (idx, sent) in validSentences.enumerated() {
                let dur = span * (weights[idx] / totalWeight)
                let en = min(speechEnd, cursor + max(0.8, dur))
                mapped[sent.id] = VADSentenceTimeRange(start: cursor, end: en)
                cursor = en
            }
        }
        return mapped
    }

    func alignInBackgroundIfNeeded(audioURL: URL, document: ArticleDocument, fallbackDuration: Double) {
        let allSentences = document.paragraphs.flatMap(\.sentences)
        guard !allSentences.isEmpty else { return }
        let alreadyHasNativeTimestamps = allSentences.contains { ($0.audioEnd ?? 0) > 0.5 }
        if alreadyHasNativeTimestamps { return }

        lock.lock()
        if alignmentsByDocId[document.id] != nil || inFlightDocIds.contains(document.id) {
            lock.unlock()
            return
        }
        inFlightDocIds.insert(document.id)
        lock.unlock()

        let docId = document.id
        let cacheTarget = cacheURL
        Task.detached(priority: .utility) { [weak self] in
            let (rmsFrames, frameDur, dur) = Self.extractAudioEnergyFrames(url: audioURL, fallbackDuration: fallbackDuration)
            let mapped = Self.mapSentencesToEnergyEnvelope(
                frameRMS: rmsFrames,
                frameDuration: frameDur,
                totalDuration: dur,
                sentences: allSentences
            )
            guard let self else { return }
            self.finishAlignment(docId: docId, mapped: mapped, cacheTarget: cacheTarget)
        }
    }

    private func finishAlignment(docId: String, mapped: [String: VADSentenceTimeRange], cacheTarget: URL) {
        lock.lock()
        inFlightDocIds.remove(docId)
        if !mapped.isEmpty {
            alignmentsByDocId[docId] = mapped
            if let encoded = try? JSONEncoder().encode(alignmentsByDocId) {
                try? encoded.write(to: cacheTarget, options: .atomic)
            }
        }
        lock.unlock()
    }

    private static func extractAudioEnergyFrames(url: URL, fallbackDuration: Double) -> ([Float], Double, Double) {
        let asset = AVURLAsset(url: url)
        let frameDur = 0.10 // 100ms acoustic window
        guard let track = asset.tracks(withMediaType: .audio).first,
              let reader = try? AVAssetReader(asset: asset) else {
            return ([], frameDur, max(1.0, fallbackDuration))
        }
        let sampleRate: Double = 8_000
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatLinearPCM),
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false
        ]
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: settings)
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { return ([], frameDur, max(1.0, fallbackDuration)) }
        reader.add(output)
        guard reader.startReading() else { return ([], frameDur, max(1.0, fallbackDuration)) }

        let samplesPerFrame = Int(sampleRate * frameDur)
        var frameRMS: [Float] = []
        frameRMS.reserveCapacity(4_000)
        var sumSq: Double = 0
        var countInFrame: Int = 0

        while reader.status == .reading, let sb = output.copyNextSampleBuffer() {
            if let block = CMSampleBufferGetDataBuffer(sb) {
                let len = CMBlockBufferGetDataLength(block)
                var data = Data(count: len)
                data.withUnsafeMutableBytes { rawBuf in
                    if let base = rawBuf.baseAddress {
                        _ = CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: len, destination: base)
                        let int16Ptr = base.assumingMemoryBound(to: Int16.self)
                        let sampleCount = len / 2
                        for i in 0..<sampleCount {
                            let norm = Double(int16Ptr[i]) / 32768.0
                            sumSq += norm * norm
                            countInFrame += 1
                            if countInFrame >= samplesPerFrame {
                                frameRMS.append(Float(sqrt(sumSq / Double(countInFrame))))
                                sumSq = 0
                                countInFrame = 0
                            }
                        }
                    }
                }
            }
        }
        if countInFrame > 0 {
            frameRMS.append(Float(sqrt(sumSq / Double(countInFrame))))
        }
        let computedDur = Double(frameRMS.count) * frameDur
        return (frameRMS, frameDur, max(fallbackDuration, computedDur))
    }
}

// MARK: - 3. Isolated 1s Clock State (Zero 1Hz Re-Render Broadcast to Passage & Question Panes!)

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

// MARK: - 4. Virtual Dialogue Segment & Multi-Voice Offline TTS Delegate Bridge

struct VirtualDialogueSegment: Sendable {
    let index: Int
    let sentenceId: String
    let speakerTag: String?
    let spokenText: String
    let role: DialogueSpeakerRole
    let startTime: Double
    let endTime: Double
}

private final class VirtualDialogueSynthDelegate: NSObject, AVSpeechSynthesizerDelegate {
    var onProgressCharFraction: ((Double) -> Void)?
    var onUtteranceFinished: (() -> Void)?

    func speechSynthesizer(
        _ synthesizer: AVSpeechSynthesizer,
        willSpeakRangeOfSpeechString characterRange: NSRange,
        utterance: AVSpeechUtterance
    ) {
        let total = max(1, (utterance.speechString as NSString).length)
        let frac = min(1.0, Double(characterRange.location + characterRange.length) / Double(total))
        onProgressCharFraction?(frac)
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        onUtteranceFinished?()
    }
}

// MARK: - 5. Isolated Audio Scrubber Progress + Real MP3 / Virtual Multi-Voice Dialogue Unified Controller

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
    /// True when driving an MP3-less CET-4/6 or IELTS paper via the multi-voice offline dialogue engine!
    var isVirtualDialogueMode: Bool = false
    var isPlaying: Bool = false
    var playbackRate: Float = 1.0
    var accent: PronunciationAccent = .uk
    var nowPlayingTitle: String = "English 真题听力"
    var nowPlayingSubtitle: String = ""

    let scrubber = ExamAudioScrubberState()
    private(set) var cachedSpokenSentenceId: String? = nil

    var abLoopRange: (start: Double, end: Double)? = nil
    var abLoopSentenceId: String? = nil
    var didFinishTrackNaturally: Bool = false

    private var player: AVAudioPlayer?
    private var loadedFilename: String?
    private var loadedDocumentId: String?
    private var remoteCommandsInstalled: Bool = false

    // Virtual Multi-Voice Dialogue Timeline State
    private let virtualSynth = AVSpeechSynthesizer()
    private let synthDelegate = VirtualDialogueSynthDelegate()
    private var virtualSegments: [VirtualDialogueSegment] = []
    private var virtualRangeBySentenceId: [String: (start: Double, end: Double)] = [:]
    private var currentVirtualIndex: Int = 0
    private var isStoppingProgrammatically: Bool = false

    var currentTime: Double {
        get { scrubber.currentTime }
        set { scrubber.currentTime = newValue }
    }

    var duration: Double {
        get { scrubber.duration }
        set { scrubber.duration = newValue }
    }

    init() {
        virtualSynth.delegate = synthDelegate
        synthDelegate.onProgressCharFraction = { [weak self] frac in
            Task { @MainActor in
                guard let self, self.isVirtualDialogueMode, self.isPlaying,
                      self.virtualSegments.indices.contains(self.currentVirtualIndex) else { return }
                let seg = self.virtualSegments[self.currentVirtualIndex]
                self.scrubber.currentTime = seg.startTime + (seg.endTime - seg.startTime) * frac
            }
        }
        synthDelegate.onUtteranceFinished = { [weak self] in
            Task { @MainActor in
                guard let self, self.isVirtualDialogueMode, self.isPlaying, !self.isStoppingProgrammatically else { return }
                self.handleVirtualUtteranceCompleted()
            }
        }
    }

    static func buildVirtualDialogueSegments(for document: ArticleDocument) -> [VirtualDialogueSegment] {
        var segs: [VirtualDialogueSegment] = []
        var cursor: Double = 0.0
        var idx = 0

        for para in document.paragraphs {
            for sent in para.sentences {
                let split = sent.speakerDialogueSplit
                let rawBody = split?.utterance ?? sent.text
                let cleaned = SpeechService.cleanSpokenText(rawBody)
                guard !cleaned.isEmpty else { continue }
                let wordCount = max(1, cleaned.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).count)
                let dur = max(1.6, Double(wordCount) / 2.42 + 0.50)
                let role = DialogueSpeakerRole.classify(speakerTag: split?.speaker, rawText: sent.text)
                segs.append(
                    VirtualDialogueSegment(
                        index: idx,
                        sentenceId: sent.id,
                        speakerTag: split?.speaker,
                        spokenText: cleaned,
                        role: role,
                        startTime: cursor,
                        endTime: cursor + dur
                    )
                )
                cursor += dur
                idx += 1
            }
        }
        return segs
    }

    func prepareIfNeeded(
        filename: String,
        paperTitle: String? = nil,
        document: ArticleDocument? = nil,
        accent: PronunciationAccent = .uk,
        forceReload: Bool = false
    ) {
        self.accent = accent
        if let paperTitle, !paperTitle.isEmpty {
            self.nowPlayingTitle = paperTitle
        }
        let realURL = ExamResourceLocator.locateAudioURL(filename: filename)
        let shouldUpgradeToReal = isVirtualDialogueMode && realURL != nil
        if !forceReload && !shouldUpgradeToReal && loadedFilename == filename && isAvailable {
            if let document, let realURL {
                OfflineAudioVADAligner.shared.alignInBackgroundIfNeeded(
                    audioURL: realURL,
                    document: document,
                    fallbackDuration: scrubber.duration
                )
            }
            refreshProgress(in: document)
            return
        }

        stop()
        loadedFilename = filename
        loadedDocumentId = document?.id

        if let url = realURL {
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
                self.isVirtualDialogueMode = false
                self.virtualSegments = []
                self.virtualRangeBySentenceId = [:]
                self.scrubber.duration = max(0.1, av.duration)
                self.scrubber.currentTime = 0
                self.cachedSpokenSentenceId = nil
                self.isAvailable = true
                if let document {
                    OfflineAudioVADAligner.shared.alignInBackgroundIfNeeded(
                        audioURL: url,
                        document: document,
                        fallbackDuration: av.duration
                    )
                }
                return
            } catch {
                // Fall through to virtual dialogue synthesizer if file failed to decode
            }
        }

        // Seamless Multi-Voice Virtual Dialogue Audio Fallback for MP3-less CET-4/6 & IELTS papers!
        if let document {
            let segs = Self.buildVirtualDialogueSegments(for: document)
            if !segs.isEmpty {
                self.player = nil
                self.isVirtualDialogueMode = true
                self.virtualSegments = segs
                var map: [String: (Double, Double)] = [:]
                for s in segs { map[s.sentenceId] = (s.startTime, s.endTime) }
                self.virtualRangeBySentenceId = map
                self.currentVirtualIndex = 0
                self.scrubber.duration = max(1.0, segs.last?.endTime ?? 1.0)
                self.scrubber.currentTime = 0
                self.cachedSpokenSentenceId = nil
                self.isAvailable = true
                return
            }
        }

        self.isVirtualDialogueMode = false
        self.isAvailable = false
    }

    func togglePlayPause(in document: ArticleDocument? = nil) {
        if isVirtualDialogueMode {
            if isPlaying {
                stopVirtualSynthOnly()
                isPlaying = false
            } else {
                if currentVirtualIndex >= virtualSegments.count {
                    currentVirtualIndex = 0
                    scrubber.currentTime = 0
                }
                isPlaying = true
                speakCurrentVirtualSegment()
            }
            return
        }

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
        seek(to: scrubber.currentTime + deltaSeconds, in: document)
    }

    func seek(to target: Double, in document: ArticleDocument? = nil) {
        let clamped = max(0, min(scrubber.duration, target))
        if isVirtualDialogueMode {
            scrubber.currentTime = clamped
            if let hitIdx = virtualSegments.firstIndex(where: { clamped >= $0.startTime && clamped < $0.endTime }) {
                currentVirtualIndex = hitIdx
            } else if clamped >= scrubber.duration - 0.1 {
                currentVirtualIndex = max(0, virtualSegments.count - 1)
            }
            let newSid = virtualSegments.indices.contains(currentVirtualIndex) ? virtualSegments[currentVirtualIndex].sentenceId : nil
            if cachedSpokenSentenceId != newSid { cachedSpokenSentenceId = newSid }
            if isPlaying {
                speakCurrentVirtualSegment()
            }
            return
        }

        guard let player else { return }
        player.currentTime = clamped
        scrubber.currentTime = clamped
        updateCachedSpokenSentence(in: document, atTime: clamped)
    }

    func cycleRate() {
        let idx = Self.supportedRates.firstIndex(of: playbackRate) ?? 1
        let next = Self.supportedRates[(idx + 1) % Self.supportedRates.count]
        playbackRate = next
        if isVirtualDialogueMode {
            if isPlaying {
                speakCurrentVirtualSegment()
            }
            return
        }
        if let player {
            player.enableRate = true
            player.rate = next
        }
    }

    func hasPlayableTimestamp(for sentence: ArticleSentence, in document: ArticleDocument) -> Bool {
        if sentence.audioStart != nil && sentence.audioEnd != nil { return true }
        if isVirtualDialogueMode && virtualRangeBySentenceId[sentence.id] != nil { return true }
        if OfflineAudioVADAligner.shared.cachedRange(documentId: document.id, sentenceId: sentence.id) != nil { return true }
        return false
    }

    func scaledRange(for sentence: ArticleSentence, theoreticalMax: Double, documentId: String? = nil) -> (start: Double, end: Double)? {
        if isVirtualDialogueMode, let vr = virtualRangeBySentenceId[sentence.id] {
            return vr
        }
        if let s0 = sentence.audioStart, let e0 = sentence.audioEnd, e0 > s0 {
            let dur = scrubber.duration
            let scale = ArticleDocument.effectiveAudioTimestampScale(theoreticalMax: theoreticalMax, actualDuration: dur)
            let st = max(0, min(dur, s0 * scale))
            let en = max(st + 0.6, min(dur, e0 * scale))
            return (st, en)
        }
        if let docId = documentId ?? loadedDocumentId,
           let vad = OfflineAudioVADAligner.shared.cachedRange(documentId: docId, sentenceId: sentence.id) {
            return (vad.start, vad.end)
        }
        return nil
    }

    func playSentence(_ sentence: ArticleSentence, theoreticalMax: Double, enableLoop: Bool, documentId: String? = nil) {
        if isVirtualDialogueMode {
            guard let segIdx = virtualSegments.firstIndex(where: { $0.sentenceId == sentence.id }) else { return }
            let seg = virtualSegments[segIdx]
            abLoopRange = enableLoop ? (seg.startTime, seg.endTime) : nil
            abLoopSentenceId = enableLoop ? sentence.id : nil
            didFinishTrackNaturally = false
            currentVirtualIndex = segIdx
            scrubber.currentTime = seg.startTime
            if cachedSpokenSentenceId != sentence.id { cachedSpokenSentenceId = sentence.id }
            isPlaying = true
            speakCurrentVirtualSegment()
            return
        }

        guard let player, let rng = scaledRange(for: sentence, theoreticalMax: theoreticalMax, documentId: documentId) else { return }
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

    private func stopVirtualSynthOnly() {
        isStoppingProgrammatically = true
        if virtualSynth.isSpeaking {
            virtualSynth.stopSpeaking(at: .immediate)
        }
        isStoppingProgrammatically = false
    }

    private func speakCurrentVirtualSegment() {
        guard virtualSegments.indices.contains(currentVirtualIndex) else {
            isPlaying = false
            return
        }
        stopVirtualSynthOnly()
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        #endif

        let seg = virtualSegments[currentVirtualIndex]
        if cachedSpokenSentenceId != seg.sentenceId {
            cachedSpokenSentenceId = seg.sentenceId
        }
        scrubber.currentTime = seg.startTime

        let profile = SpeechService.voiceProfile(for: seg.role, accent: accent)
        let utt = AVSpeechUtterance(string: seg.spokenText)
        utt.voice = profile.voice
        let scaledRate = min(0.64, max(0.34, profile.baseRate * playbackRate))
        utt.rate = scaledRate
        utt.pitchMultiplier = profile.pitch
        utt.postUtteranceDelay = 0.22
        updateNowPlayingContext(title: nowPlayingTitle, spokenSentence: seg.spokenText)
        virtualSynth.speak(utt)
    }

    private func handleVirtualUtteranceCompleted() {
        guard isPlaying, isVirtualDialogueMode else { return }
        if let loopId = abLoopSentenceId,
           let loopIdx = virtualSegments.firstIndex(where: { $0.sentenceId == loopId }) {
            currentVirtualIndex = loopIdx
            speakCurrentVirtualSegment()
            return
        }
        if currentVirtualIndex + 1 < virtualSegments.count {
            currentVirtualIndex += 1
            speakCurrentVirtualSegment()
        } else {
            isPlaying = false
            scrubber.currentTime = scrubber.duration
            cachedSpokenSentenceId = nil
            didFinishTrackNaturally = true
        }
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
        if isVirtualDialogueMode {
            if !isPlaying {
                if cachedSpokenSentenceId != abLoopSentenceId {
                    cachedSpokenSentenceId = abLoopSentenceId
                }
            }
            return
        }
        guard let document, isAvailable, isPlaying else {
            let fallback = abLoopSentenceId
            if cachedSpokenSentenceId != fallback {
                cachedSpokenSentenceId = fallback
            }
            return
        }
        let theo = document.theoreticalAudioDuration
        let hasVAD = OfflineAudioVADAligner.shared.hasAlignedRanges(forDocumentId: document.id)
        guard theo > 10 || hasVAD else { return }
        var matchedId: String? = nil
        outer: for p in document.paragraphs {
            for s in p.sentences {
                if let rng = scaledRange(for: s, theoreticalMax: theo, documentId: document.id),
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
        if isVirtualDialogueMode {
            publishNowPlayingInfo()
            return
        }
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
        stopVirtualSynthOnly()
        isPlaying = false
        abLoopRange = nil
        abLoopSentenceId = nil
        cachedSpokenSentenceId = nil
        #if canImport(MediaPlayer)
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        #endif
    }
}
