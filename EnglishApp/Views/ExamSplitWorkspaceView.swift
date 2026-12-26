import SwiftUI
import Observation
import Combine
import AVFoundation
#if canImport(MediaPlayer)
import MediaPlayer
#endif
#if canImport(Translation)
import Translation
#endif
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

enum ExamPracticeMode: String, CaseIterable, Identifiable {
    case instantStudy = "边做边析"
    case timedMock = "模考计时"

    var id: String { rawValue }
}

enum TranslationVisibility: String, CaseIterable, Identifiable {
    case tapToReveal = "按段点译"
    case visible = "每段译文"
    case hidden = "隐藏译文"

    var id: String { rawValue }

    var shortLabel: String {
        switch self {
        case .tapToReveal: return "译·点开"
        case .visible: return "译·全显"
        case .hidden: return "译·隐藏"
        }
    }

    var nextMode: TranslationVisibility {
        switch self {
        case .tapToReveal: return .visible
        case .visible: return .hidden
        case .hidden: return .tapToReveal
        }
    }
}

struct PassageFlowToken: Identifiable {
    let id: String
    let token: String
    let sentence: ArticleSentence
}

struct ZoomableFigureItem: Identifiable {
    let filename: String
    var id: String { filename }
}

@MainActor
@Observable
final class ExamSessionController {
    var practiceMode: ExamPracticeMode = .instantStudy
    var isSubmitted: Bool = false
    var translationMode: TranslationVisibility = .tapToReveal
    var useSerifTypography: Bool
    var showingTypographyPopover: Bool = false

    var preferSideBySideOnWideScreen: Bool = true
    var leftSplitRatio: CGFloat = 0.52
    var dragStartRatio: CGFloat?
    var mobileDockRatio: CGFloat = 0.50
    var mobileDragStartRatio: CGFloat?

    var userAnswers: [Int: String] = [:]
    var subjectiveDrafts: [Int: String] = [:]
    var revealedQuestionNumbers: Set<Int> = []
    var flaggedQuestions: Set<Int> = []
    var currentQuestionNumber: Int
    var activeEvidenceSentenceIds: Set<String> = []
    var scrollTargetParagraphId: String?
    var revealedParagraphIds: Set<String> = []

    var remainingSeconds: Int
    var elapsedSeconds: Int = 0
    var timerActive: Bool = true

    // Active word selection highlight + lookup popover + full 7-dim detail inspector + figure zoom
    var selectedWordTokenKey: String?
    var selectedWordEntry: WordLookupEntry?
    var selectedWordSentence: ArticleSentence?
    var selectedWordParagraphTranslation: String = ""
    var inspectingFullWordDetail: VocabWord?
    var zoomedFigure: ZoomableFigureItem?
    var savedWordToast: String?

    // Native Listening Audio & System On-Device Translation state
    var audioPlayer = ExamAudioPlayerController()
    var showListeningTranscriptBeforeSubmit: Bool = false
    var showingSystemTranslationSheet: Bool = false
    var systemTranslationText: String = ""

    // v1.1.0 Retake, Word-Bank POS, Margin Note, Speaking Recorder & Writing Critique state
    var cleanRetakeMode: Bool = false
    var wordBankPOSTags: [String: String] = [:]
    var marginNoteDraft: String = ""
    var speakingStudio = SpeakingRecorderController()
    var aiCritique = WritingAICritiqueController()

    // v1.2.0 Dictation Studio, Freehand Ink, Thought-Group Speed-Reading & Audio Mirror Fetch
    var dictationStudio = ListeningDictationController()
    var freehandInk = FreehandInkController()
    var showThoughtGroupChunks: Bool = false
    var isDownloadingMirrorAudio: Bool = false
    var mirrorAudioError: String?

    // v1.3.0 Answer Sheet Matrix, Dual-Mode Listening Sheet & Post-Submit Blind-Spot Harvest
    var showingAnswerSheetMatrix: Bool = false
    var blindSpotDismissed: Bool = false

    private let recommendedMinutes: Int

    init(document: ArticleDocument, useSerif: Bool = true, restoredDraft: InProgressExamDraft? = nil) {
        self.recommendedMinutes = document.recommendedMinutes
        let restoredElapsed = restoredDraft?.elapsedSeconds ?? 0
        self.elapsedSeconds = restoredElapsed
        self.remainingSeconds = max(0, document.recommendedMinutes * 60 - restoredElapsed)
        self.useSerifTypography = useSerif
        if let restoredDraft {
            self.userAnswers = restoredDraft.userAnswers
            self.subjectiveDrafts = restoredDraft.subjectiveDrafts
            self.flaggedQuestions = restoredDraft.flaggedQuestions
            self.wordBankPOSTags = restoredDraft.wordBankPOSTags
        }
        let firstQ = document.allQuestions.first?.number ?? 1
        self.currentQuestionNumber = firstQ
        if let audioFile = document.audioFilename, !audioFile.isEmpty {
            self.audioPlayer.prepareIfNeeded(filename: audioFile)
        }
        if document.sectionBadge == "完" || document.sectionBadge == "B" || document.sectionBadge == "译" {
            if let q = document.allQuestions.first {
                self.activeEvidenceSentenceIds = Set(q.evidenceSentenceIds)
            }
        }
    }

    func currentDraftSnapshot() -> InProgressExamDraft? {
        guard !isSubmitted else { return nil }
        if userAnswers.isEmpty && subjectiveDrafts.isEmpty && flaggedQuestions.isEmpty && wordBankPOSTags.isEmpty {
            return nil
        }
        return InProgressExamDraft(
            userAnswers: userAnswers,
            subjectiveDrafts: subjectiveDrafts,
            flaggedQuestions: flaggedQuestions,
            wordBankPOSTags: wordBankPOSTags,
            elapsedSeconds: elapsedSeconds,
            updatedAt: .now
        )
    }

    func resetSession(document: ArticleDocument) {
        userAnswers = [:]
        subjectiveDrafts = [:]
        revealedQuestionNumbers = []
        flaggedQuestions = []
        revealedParagraphIds = []
        isSubmitted = false
        remainingSeconds = recommendedMinutes * 60
        elapsedSeconds = 0
        timerActive = true
        let firstQ = document.allQuestions.first?.number ?? 1
        currentQuestionNumber = firstQ
        if document.sectionBadge == "完" || document.sectionBadge == "B" || document.sectionBadge == "译",
           let q = document.allQuestions.first {
            activeEvidenceSentenceIds = Set(q.evidenceSentenceIds)
            scrollTargetParagraphId = q.evidenceSentenceIds.first.flatMap { document.paragraphId(containingSentenceId: $0) }
        } else {
            activeEvidenceSentenceIds = []
            scrollTargetParagraphId = nil
        }
    }

    func isAnalysisVisible(for questionNumber: Int) -> Bool {
        if isSubmitted { return true }
        if revealedQuestionNumbers.contains(questionNumber) { return true }
        if practiceMode == .instantStudy {
            let ans = (userAnswers[questionNumber] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return !ans.isEmpty
        }
        return false
    }

    func toggleParagraphReveal(_ paragraphId: String) {
        if revealedParagraphIds.contains(paragraphId) {
            revealedParagraphIds.remove(paragraphId)
        } else {
            revealedParagraphIds.insert(paragraphId)
        }
    }

    func toggleQuestionAnalysis(_ question: QuestionItem, in document: ArticleDocument) {
        if revealedQuestionNumbers.contains(question.number) {
            revealedQuestionNumbers.remove(question.number)
        } else {
            revealedQuestionNumbers.insert(question.number)
            locateEvidence(for: question, in: document)
        }
    }

    func locateEvidence(for question: QuestionItem, in document: ArticleDocument) {
        activeEvidenceSentenceIds = Set(question.evidenceSentenceIds)
        scrollTargetParagraphId = nil
        let targetParaId = question.evidenceSentenceIds.first.flatMap { document.paragraphId(containingSentenceId: $0) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            self.scrollTargetParagraphId = targetParaId
        }
    }

    func selectQuestion(_ qNum: Int, in document: ArticleDocument, forceScroll: Bool = false) {
        currentQuestionNumber = qNum
        guard let q = document.allQuestions.first(where: { $0.number == qNum }) else { return }
        let autoAnchorSection = (document.sectionBadge == "完" || document.sectionBadge == "B" || document.sectionBadge == "译")
        if forceScroll || autoAnchorSection || isAnalysisVisible(for: qNum) {
            locateEvidence(for: q, in: document)
        }
    }

    func cycleWordBankPOS(forKey key: String) {
        let order = ["", "n.", "v.", "adj.", "adv."]
        let cur = wordBankPOSTags[key] ?? ""
        let idx = order.firstIndex(of: cur) ?? 0
        let next = order[(idx + 1) % order.count]
        if next.isEmpty {
            wordBankPOSTags.removeValue(forKey: key)
        } else {
            wordBankPOSTags[key] = next
        }
    }

    func clearWordSelection() {
        selectedWordEntry = nil
        selectedWordTokenKey = nil
    }
}

enum BundledExamFigureLoader {
    static func locateImageURL(filename: String) -> URL? {
        let fm = FileManager.default
        let ns = filename as NSString
        let base = ns.deletingPathExtension
        let ext = ns.pathExtension.isEmpty ? "jpg" : ns.pathExtension

        let appSupportFig = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("EnglishPacks/Figures/\(filename)")
        let docsFig = fm.urls(for: .documentDirectory, in: .userDomainMask).first?
            .appendingPathComponent("UserPacks/Figures/\(filename)")
        let candidates: [URL?] = [
            appSupportFig,
            docsFig,
            URL(fileURLWithPath: "/Users/zuodehui/English/UserPacks/Figures/\(filename)"),
            URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent("UserPacks/Figures/\(filename)"),
            Bundle.main.url(forResource: base, withExtension: ext, subdirectory: "SampleBundles/ExamFigures"),
            Bundle.main.url(forResource: base, withExtension: ext, subdirectory: "ExamFigures"),
            Bundle.main.url(forResource: base, withExtension: ext, subdirectory: "SampleBundles"),
            Bundle.main.url(forResource: base, withExtension: ext),
            URL(fileURLWithPath: fm.currentDirectoryPath)
                .appendingPathComponent("EnglishApp/Resources/SampleBundles/ExamFigures/\(filename)")
        ]
        return candidates.compactMap { $0 }.first(where: { fm.fileExists(atPath: $0.path) })
    }

    static func swiftUIImage(filename: String) -> Image? {
        guard let url = locateImageURL(filename: filename) else { return nil }
        #if os(iOS)
        if let uiImg = UIImage(contentsOfFile: url.path) {
            return Image(uiImage: uiImg)
        }
        #else
        if let nsImg = NSImage(contentsOf: url) {
            return Image(nsImage: nsImg)
        }
        #endif
        return nil
    }
}

enum BundledExamAudioLoader {
    nonisolated(unsafe) static var mountedExternalAudioFolderURL: URL?

    static func locateAudioURL(filename: String) -> URL? {
        let fm = FileManager.default
        let ns = filename as NSString
        let base = ns.deletingPathExtension
        let primaryExt = ns.pathExtension.isEmpty ? "mp3" : ns.pathExtension
        let tryExts = Array(NSOrderedSet(array: [primaryExt, "m4a", "mp3", "aac", "wav"])) as? [String] ?? [primaryExt]

        let appSupportDir = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("EnglishPacks/Audio", isDirectory: true)
        let docsDir = fm.urls(for: .documentDirectory, in: .userDomainMask).first?
            .appendingPathComponent("UserPacks/Audio", isDirectory: true)

        for ext in tryExts {
            let fname = "\(base).\(ext)"
            let candidates: [URL?] = [
                mountedExternalAudioFolderURL?.appendingPathComponent(fname),
                mountedExternalAudioFolderURL?.appendingPathComponent("Audio/\(fname)"),
                appSupportDir?.appendingPathComponent(fname),
                docsDir?.appendingPathComponent(fname),
                URL(fileURLWithPath: "/Users/zuodehui/English/UserPacks/Audio/\(fname)"),
                URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent("UserPacks/Audio/\(fname)"),
                Bundle.main.url(forResource: base, withExtension: ext, subdirectory: "SampleBundles/ExamAudio"),
                Bundle.main.url(forResource: base, withExtension: ext, subdirectory: "ExamAudio"),
                Bundle.main.url(forResource: base, withExtension: ext, subdirectory: "SampleBundles"),
                Bundle.main.url(forResource: base, withExtension: ext)
            ]
            if let hit = candidates.compactMap({ $0 }).first(where: { fm.fileExists(atPath: $0.path) }) {
                return hit
            }
        }

        // v1.2.0 Fuzzy Filename Matcher across mounted directory & local audio folders
        let fuzzyRoots = [
            mountedExternalAudioFolderURL,
            appSupportDir,
            docsDir,
            URL(fileURLWithPath: "/Users/zuodehui/English/UserPacks/Audio")
        ].compactMap { $0 }
        if let fuzzyHit = CETAudioMatcherService.fuzzyMatchAudioURL(requestedFilename: filename, searchRoots: fuzzyRoots) {
            return fuzzyHit
        }
        return nil
    }
}

@MainActor
@Observable
final class ExamAudioPlayerController {
    private static let supportedRates: [Float] = [0.8, 1.0, 1.25, 1.5]

    var isAvailable: Bool = false
    var isPlaying: Bool = false
    var currentTime: Double = 0
    var duration: Double = 0
    var playbackRate: Float = 1.0
    var nowPlayingTitle: String = "English 真题听力"
    var nowPlayingSubtitle: String = ""
    private var player: AVAudioPlayer?
    private var loadedFilename: String?
    private var remoteCommandsInstalled: Bool = false

    func prepareIfNeeded(filename: String, paperTitle: String? = nil, forceReload: Bool = false) {
        if let paperTitle, !paperTitle.isEmpty {
            self.nowPlayingTitle = paperTitle
        }
        guard forceReload || loadedFilename != filename || (!isAvailable && BundledExamAudioLoader.locateAudioURL(filename: filename) != nil) else {
            refreshProgress()
            return
        }
        stop()
        loadedFilename = filename
        guard let url = BundledExamAudioLoader.locateAudioURL(filename: filename) else {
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
            self.duration = max(0.1, av.duration)
            self.currentTime = 0
            self.isAvailable = true
        } catch {
            self.isAvailable = false
        }
    }

    func togglePlayPause() {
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
        refreshProgress()
    }

    func skip(by deltaSeconds: Double) {
        guard let player else { return }
        let next = max(0, min(player.duration, player.currentTime + deltaSeconds))
        player.currentTime = next
        currentTime = next
    }

    func seek(to target: Double) {
        guard let player else { return }
        let clamped = max(0, min(player.duration, target))
        player.currentTime = clamped
        currentTime = clamped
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

    var abLoopRange: (start: Double, end: Double)? = nil
    var abLoopSentenceId: String? = nil
    var didFinishTrackNaturally: Bool = false

    func scaledRange(for sentence: ArticleSentence, theoreticalMax: Double) -> (start: Double, end: Double)? {
        guard let s0 = sentence.audioStart, let e0 = sentence.audioEnd, e0 > s0 else { return nil }
        // v1.3.0 Fix: Real IELTS recordings end with a 30-70s silent answer-checking pause.
        // Only compress if synthetic timestamps exceed actual audio duration; otherwise play 1:1 acoustic clock!
        let scale = ArticleDocument.effectiveAudioTimestampScale(theoreticalMax: theoreticalMax, actualDuration: duration)
        let st = max(0, min(duration, s0 * scale))
        let en = max(st + 0.6, min(duration, e0 * scale))
        return (st, en)
    }

    func playSentence(_ sentence: ArticleSentence, theoreticalMax: Double, enableLoop: Bool) {
        guard let player, let rng = scaledRange(for: sentence, theoreticalMax: theoreticalMax) else { return }
        abLoopRange = enableLoop ? rng : nil
        abLoopSentenceId = enableLoop ? sentence.id : nil
        didFinishTrackNaturally = false
        player.currentTime = rng.start
        currentTime = rng.start
        player.enableRate = true
        player.rate = playbackRate
        player.play()
        isPlaying = true
    }

    func clearABLoop() {
        abLoopRange = nil
        abLoopSentenceId = nil
    }

    func activeSpokenSentenceId(in document: ArticleDocument) -> String? {
        guard isAvailable, isPlaying else { return abLoopSentenceId }
        let theo = document.theoreticalAudioDuration
        guard theo > 10 else { return nil }
        for p in document.paragraphs {
            for s in p.sentences {
                if let rng = scaledRange(for: s, theoreticalMax: theo),
                   currentTime >= rng.start && currentTime <= rng.end + 0.35 {
                    return s.id
                }
            }
        }
        return nil
    }

    func refreshProgress() {
        guard let player else { return }
        let prevPlaying = isPlaying
        currentTime = player.currentTime
        duration = max(0.1, player.duration)
        if let loop = abLoopRange, player.isPlaying, currentTime >= loop.end {
            player.currentTime = loop.start
            currentTime = loop.start
        }
        if prevPlaying && !player.isPlaying {
            isPlaying = false
            if abLoopRange == nil && (currentTime <= 0.4 || currentTime >= max(1.0, duration - 1.5)) {
                didFinishTrackNaturally = true
            }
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
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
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
        #if canImport(MediaPlayer)
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        #endif
    }
}

struct ExamSplitWorkspaceView: View {
    let document: ArticleDocument
    var session: ExamSessionController
    var onExit: () -> Void

    @Environment(LibraryStore.self) private var library
    @Environment(EnglishDataStore.self) private var dataStore
    @Environment(\.colorScheme) private var colorScheme

    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var orderedQuestions: [QuestionItem] {
        document.allQuestions
    }

    private var validQuestionNumbers: Set<Int> {
        Set(orderedQuestions.map(\.number))
    }

    private var questionsByNumber: [Int: QuestionItem] {
        Dictionary(uniqueKeysWithValues: orderedQuestions.map { ($0.number, $0) })
    }

    /// Maps sentenceId -> questionNumber (46..50) for Kaoyan English I Translation Part C underlined target sentences
    private var kaoyan1TranslationUnderlinedSentences: [String: Int] {
        guard document.sourceType == .kaoyan && document.sectionBadge == "译" else { return [:] }
        var map: [String: Int] = [:]
        for q in orderedQuestions {
            for sid in q.evidenceSentenceIds {
                map[sid] = q.number
            }
        }
        return map
    }

    /// Maps sentenceId -> sorted [QuestionNumber] for v1.3.0 reverse clickable [Q21] jump badges.
    private var evidenceQuestionsBySentenceId: [String: [Int]] {
        guard !session.cleanRetakeMode else { return [:] }
        var map: [String: [Int]] = [:]
        for q in orderedQuestions where session.isAnalysisVisible(for: q.number) || session.activeEvidenceSentenceIds.intersection(q.evidenceSentenceIds).isEmpty == false {
            for sid in q.evidenceSentenceIds {
                if !(map[sid]?.contains(q.number) ?? false) {
                    map[sid, default: []].append(q.number)
                }
            }
        }
        return map
    }

    var body: some View {
        @Bindable var bindableSession = session

        GeometryReader { geo in
            let canUseWideSplit = geo.size.width >= 700
            let isWideLayout = canUseWideSplit && session.preferSideBySideOnWideScreen

            VStack(spacing: 0) {
                topUnifiedBar(bindableSession: bindableSession, canToggleSplitAxis: canUseWideSplit)

                if let audioName = document.audioFilename, !audioName.isEmpty {
                    listeningAudioControlBar(audioFilename: audioName)
                    if session.dictationStudio.isExpanded {
                        listeningDictationStudioPanel
                    }
                }

                if isWideLayout {
                    let totalWidth = geo.size.width
                    let leftWidth = max(340, min(totalWidth - 360, totalWidth * session.leftSplitRatio))
                    HStack(spacing: 0) {
                        bilingualPassagePane
                            .frame(width: leftWidth)
                        horizontalSplitHandle(totalWidth: totalWidth)
                        unifiedPagedQuestionDock(bindableSession: bindableSession, isWide: true)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                } else {
                    let availableHeight = max(360, geo.size.height - 52)
                    let dockHeight = min(
                        availableHeight * 0.74,
                        max(availableHeight * 0.28, availableHeight * session.mobileDockRatio)
                    )

                    VStack(spacing: 0) {
                        bilingualPassagePane
                            .frame(maxWidth: .infinity, maxHeight: .infinity)

                        verticalMobileSplitHandle(availableHeight: availableHeight)

                        unifiedPagedQuestionDock(bindableSession: bindableSession, isWide: false)
                            .frame(height: dockHeight)
                    }
                }
            }
        }
        .background(EnglishPalette.canvas)
        .onAppear {
            let layoutKey = document.sectionLayoutKey
            let defaultWide: Double = (layoutKey == "writing") ? 0.46 : 0.52
            let defaultMobile: Double = (layoutKey == "writing") ? 0.56 : 0.50
            session.leftSplitRatio = CGFloat(dataStore.splitRatio(forKey: "wide_\(layoutKey)", defaultValue: defaultWide))
            session.mobileDockRatio = CGFloat(dataStore.splitRatio(forKey: "mobile_\(layoutKey)", defaultValue: defaultMobile))
            if let audioName = document.audioFilename, !audioName.isEmpty {
                session.audioPlayer.prepareIfNeeded(
                    filename: audioName,
                    paperTitle: "\(document.displayYearOrBookLabel) · \(document.sectionName)"
                )
            }
        }
        .onReceive(ticker) { _ in
            session.audioPlayer.refreshProgress()
            if session.audioPlayer.isPlaying,
               let sid = session.audioPlayer.activeSpokenSentenceId(in: document),
               let sent = document.paragraphs.flatMap(\.sentences).first(where: { $0.id == sid }) {
                session.audioPlayer.updateNowPlayingContext(
                    title: "\(document.displayYearOrBookLabel) · \(document.sectionName)",
                    spokenSentence: sent.text
                )
            }
            if document.sectionBadge == "口" {
                session.speakingStudio.tickEverySecond(for: "\(document.id)_q\(session.currentQuestionNumber)")
            }
            guard !session.isSubmitted, session.timerActive else { return }
            session.elapsedSeconds += 1
            if session.remainingSeconds > 0 {
                session.remainingSeconds -= 1
            }
        }
        .onChange(of: session.currentQuestionNumber) { _, newNum in
            session.selectQuestion(newNum, in: document)
        }
        .onDisappear {
            session.audioPlayer.stop()
            session.speakingStudio.stopAll()
            if !session.isSubmitted {
                dataStore.saveInProgressExam(documentId: document.id, draft: session.currentDraftSnapshot())
            }
        }
        .sheet(item: $bindableSession.inspectingFullWordDetail) { word in
            WordEntryDetailSheet(wordId: word.id, fallbackWord: word)
        }
        .sheet(item: $bindableSession.zoomedFigure) { item in
            ExamFigureZoomSheet(filename: item.filename, title: "\(String(document.year)) · \(document.sectionName)")
        }
        .sheet(item: Binding(
            get: { library.quickInspectingGrammarTopic },
            set: { library.quickInspectingGrammarTopic = $0 }
        )) { topic in
            NavigationStack {
                GrammarTopicDetailView(categoryTitle: "真题长难句语法速查", topic: topic)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("完成") { library.quickInspectingGrammarTopic = nil }
                        }
                    }
            }
        }
        .background {
            keyboardShortcutBridgeButtons
        }
        #if canImport(Translation)
        .translationPresentation(
            isPresented: $bindableSession.showingSystemTranslationSheet,
            text: session.systemTranslationText
        )
        #endif
        .overlay(alignment: .top) {
            if let toast = session.savedWordToast {
                Text(toast)
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(EnglishPalette.ink)
                    .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                    .clipShape(Capsule())
                    .padding(.top, 54)
            }
        }
    }

    // MARK: - 1. Compact Top Unified Control Bar (Fixed String(year) Formatting)
    private func topUnifiedBar(@Bindable bindableSession: ExamSessionController, canToggleSplitAxis: Bool) -> some View {
        HStack(spacing: 8) {
            Button {
                if !session.isSubmitted {
                    dataStore.saveInProgressExam(documentId: document.id, draft: session.currentDraftSnapshot())
                }
                onExit()
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 14, weight: .bold))
                    let prefixLabel = (document.id.hasPrefix("cam") && document.id.count >= 5)
                        ? "剑\(Int(document.id.dropFirst(3).prefix(2)) ?? document.year)"
                        : String(document.year)
                    Text("\(prefixLabel)·\(document.sectionName)")
                        .font(.system(size: 14, weight: .bold))
                        .lineLimit(1)
                }
                .foregroundStyle(EnglishPalette.ink)
            }
            .buttonStyle(.plain)

            Spacer(minLength: 4)

            if canToggleSplitAxis {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        session.preferSideBySideOnWideScreen.toggle()
                    }
                } label: {
                    Image(systemName: session.preferSideBySideOnWideScreen ? "rectangle.split.2x1.fill" : "rectangle.split.1x2.fill")
                        .font(.system(size: 12.5, weight: .semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5.5)
                        .background(EnglishPalette.subtleFill(for: colorScheme))
                        .foregroundStyle(EnglishPalette.ink)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }

            Button {
                session.showingTypographyPopover.toggle()
            } label: {
                HStack(spacing: 3) {
                    Text("Aa")
                        .font(dataStore.englishFontStyle.font(size: 13, weight: .bold))
                    Text(dataStore.englishFontStyle.shortTag)
                        .font(.system(size: 10.5, weight: .semibold))
                }
                .padding(.horizontal, 8.5)
                .padding(.vertical, 5.5)
                .background(EnglishPalette.subtleFill(for: colorScheme))
                .foregroundStyle(EnglishPalette.ink)
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .popover(isPresented: $bindableSession.showingTypographyPopover) {
                readerTypographyPopover
                    .presentationCompactAdaptation(.popover)
            }

            Button {
                withAnimation(.easeOut(duration: 0.16)) {
                    session.freehandInk.isDrawingEnabled.toggle()
                    if session.freehandInk.isDrawingEnabled {
                        session.cleanRetakeMode = false
                    }
                }
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: session.freehandInk.isDrawingEnabled ? "pencil.tip.crop.circle.fill" : "pencil.tip")
                        .font(.system(size: 11, weight: .bold))
                    Text(session.freehandInk.isDrawingEnabled ? "圈画·开" : "圈画")
                        .font(.system(size: 11, weight: .bold))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5.5)
                .background(session.freehandInk.isDrawingEnabled ? EnglishPalette.logoBrownSoft(for: colorScheme) : EnglishPalette.subtleFill(for: colorScheme))
                .foregroundStyle(session.freehandInk.isDrawingEnabled ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.ink)
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)

            Button {
                withAnimation(.easeOut(duration: 0.16)) {
                    session.cleanRetakeMode.toggle()
                    if session.cleanRetakeMode {
                        session.freehandInk.isDrawingEnabled = false
                        session.userAnswers.removeAll()
                        session.revealedQuestionNumbers.removeAll()
                        session.activeEvidenceSentenceIds.removeAll()
                        session.isSubmitted = false
                        session.translationMode = .hidden
                    }
                }
            } label: {
                Text(session.cleanRetakeMode ? "无痕·开" : "无痕")
                    .font(.system(size: 11, weight: .bold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5.5)
                    .background(session.cleanRetakeMode ? EnglishPalette.logoBrownSoft(for: colorScheme) : EnglishPalette.subtleFill(for: colorScheme))
                    .foregroundStyle(session.cleanRetakeMode ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.ink)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)

            Button {
                withAnimation(.easeOut(duration: 0.16)) {
                    session.translationMode = session.translationMode.nextMode
                }
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: "character.bubble")
                        .font(.system(size: 11, weight: .semibold))
                    Text(session.translationMode.shortLabel)
                        .font(.system(size: 11.5, weight: .bold))
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 5.5)
                .background(
                    session.translationMode == .visible
                        ? EnglishPalette.logoBrownSoft(for: colorScheme)
                        : EnglishPalette.subtleFill(for: colorScheme)
                )
                .foregroundStyle(
                    session.translationMode == .visible
                        ? EnglishPalette.logoBrown(for: colorScheme)
                        : EnglishPalette.ink
                )
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)

            Button {
                session.showingAnswerSheetMatrix.toggle()
            } label: {
                let answeredCnt = orderedQuestions.filter {
                    !(session.userAnswers[$0.number] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        || !(session.subjectiveDrafts[$0.number] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                }.count
                HStack(spacing: 3) {
                    Image(systemName: "square.grid.3x3.topleft.filled")
                        .font(.system(size: 10.5, weight: .bold))
                    Text("\(answeredCnt)/\(orderedQuestions.count)")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5.5)
                .background(EnglishPalette.subtleFill(for: colorScheme))
                .foregroundStyle(EnglishPalette.ink)
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .popover(isPresented: $bindableSession.showingAnswerSheetMatrix) {
                answerSheetMatrixPopover
                    .presentationCompactAdaptation(.popover)
            }

            if !session.isSubmitted {
                Menu {
                    ForEach(ExamPracticeMode.allCases) { mode in
                        Button {
                            session.practiceMode = mode
                        } label: {
                            HStack {
                                Text(mode.rawValue)
                                if session.practiceMode == mode {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                    Divider()
                    Button(session.timerActive ? "暂停计时" : "继续计时") {
                        session.timerActive.toggle()
                    }
                } label: {
                    HStack(spacing: 4) {
                        if session.practiceMode == .timedMock {
                            Image(systemName: session.timerActive ? "timer" : "pause.circle.fill")
                                .font(.system(size: 11, weight: .semibold))
                            Text(formatSeconds(session.remainingSeconds))
                                .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                        } else {
                            Image(systemName: session.timerActive ? "clock" : "pause.circle")
                                .font(.system(size: 10.5, weight: .semibold))
                            Text("\(formatSeconds(session.elapsedSeconds))/\(document.recommendedMinutes)m")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                            Image(systemName: "chevron.down")
                                .font(.system(size: 8.5, weight: .bold))
                        }
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5.5)
                    .background(EnglishPalette.subtleFill(for: colorScheme))
                    .foregroundStyle(EnglishPalette.ink)
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)

                Button {
                    submitExam()
                } label: {
                    Text("交卷")
                        .font(.system(size: 12, weight: .bold))
                        .padding(.horizontal, 11)
                        .padding(.vertical, 5.5)
                        .background(EnglishPalette.ink)
                        .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                        .clipShape(Capsule())
                }
                .buttonStyle(EnglishPressButtonStyle())
            } else {
                let score = gradedScore
                Text("\(score.correct)/\(score.total)")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(EnglishPalette.logoBrownSoft(for: colorScheme))
                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                    .clipShape(Capsule())

                if let nextDoc = library.nextSiblingSection(after: document) {
                    Button {
                        session.audioPlayer.stop()
                        library.activeExamDocument = nextDoc
                    } label: {
                        HStack(spacing: 3) {
                            Text("下一篇")
                            Image(systemName: "arrow.right")
                                .font(.system(size: 10, weight: .bold))
                        }
                        .font(.system(size: 11.5, weight: .bold))
                        .padding(.horizontal, 9.5)
                        .padding(.vertical, 5)
                        .background(EnglishPalette.ink)
                        .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    session.resetSession(document: document)
                } label: {
                    Text("重刷")
                        .font(.system(size: 12, weight: .semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .englishFlatCard(cornerRadius: 8)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(EnglishPalette.surface)
        .overlay(alignment: .bottom) { Divider() }
    }

    // MARK: - 1B. Native Scrubbed Speed-Control Listening Audio Bar
    @ViewBuilder
    private func listeningAudioControlBar(audioFilename: String) -> some View {
        let ap = session.audioPlayer
        let isListeningPaper = document.sectionBadge.hasPrefix("L") || document.questionTypeGroup.contains("听力")

        HStack(spacing: 8) {
            if ap.isAvailable {
                Button {
                    EnglishHaptics.lightImpact()
                    ap.togglePlayPause()
                } label: {
                    Image(systemName: ap.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 12, weight: .bold))
                        .frame(width: 28, height: 28)
                        .background(EnglishPalette.ink)
                        .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)

                Button {
                    ap.skip(by: -5)
                } label: {
                    Image(systemName: "gobackward.5")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(EnglishPalette.ink)
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)

                Button {
                    ap.skip(by: 5)
                } label: {
                    Image(systemName: "goforward.5")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(EnglishPalette.ink)
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)

                Slider(
                    value: Binding(
                        get: { min(ap.currentTime, max(0.1, ap.duration)) },
                        set: { ap.seek(to: $0) }
                    ),
                    in: 0...max(0.1, ap.duration)
                )
                .tint(EnglishPalette.logoBrown(for: colorScheme))

                Text("\(formatSeconds(Int(ap.currentTime)))/\(formatSeconds(Int(ap.duration)))")
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))

                if ap.abLoopRange != nil {
                    Button {
                        ap.clearABLoop()
                    } label: {
                        Text("AB循环·停")
                            .font(.system(size: 10.5, weight: .bold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 4)
                            .background(EnglishPalette.logoBrown(for: colorScheme))
                            .foregroundStyle(Color.white)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    EnglishHaptics.lightImpact()
                    ap.cycleRate()
                } label: {
                    Text(String(format: "%.2gx", ap.playbackRate))
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 7.5)
                        .padding(.vertical, 4)
                        .background(ap.playbackRate != 1.0 ? EnglishPalette.logoBrownSoft(for: colorScheme) : EnglishPalette.subtleFill(for: colorScheme))
                        .foregroundStyle(ap.playbackRate != 1.0 ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.ink)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            } else {
                Image(systemName: "waveform")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                Text(session.mirrorAudioError ?? "未检出音频 \(audioFilename)（支持外置目录自动模糊匹配）")
                    .font(.system(size: 11))
                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                    .lineLimit(1)
                Spacer()

                if !dataStore.cetAudioMirrorBaseURL.isEmpty {
                    Button {
                        session.isDownloadingMirrorAudio = true
                        session.mirrorAudioError = nil
                        Task {
                            do {
                                _ = try await CETAudioMatcherService.downloadAudioFromMirror(
                                    filename: audioFilename,
                                    mirrorBaseURL: dataStore.cetAudioMirrorBaseURL
                                )
                                session.isDownloadingMirrorAudio = false
                                session.audioPlayer.prepareIfNeeded(
                                    filename: audioFilename,
                                    paperTitle: "\(document.displayYearOrBookLabel) · \(document.sectionName)",
                                    forceReload: true
                                )
                            } catch {
                                session.isDownloadingMirrorAudio = false
                                session.mirrorAudioError = error.localizedDescription
                            }
                        }
                    } label: {
                        Text(session.isDownloadingMirrorAudio ? "拉取中..." : "拉取音频")
                            .font(.system(size: 10.5, weight: .bold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(EnglishPalette.ink)
                            .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(session.isDownloadingMirrorAudio)
                }
            }

            if isListeningPaper {
                Button {
                    withAnimation(.easeOut(duration: 0.16)) {
                        session.dictationStudio.isExpanded.toggle()
                    }
                } label: {
                    HStack(spacing: 2.5) {
                        Image(systemName: "keyboard")
                            .font(.system(size: 10, weight: .bold))
                        Text(session.dictationStudio.isExpanded ? "听写·开" : "精听听写")
                            .font(.system(size: 11, weight: .bold))
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(session.dictationStudio.isExpanded ? EnglishPalette.logoBrownSoft(for: colorScheme) : EnglishPalette.subtleFill(for: colorScheme))
                    .foregroundStyle(session.dictationStudio.isExpanded ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.ink)
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }

            if isListeningPaper && !session.isSubmitted {
                Button {
                    withAnimation(.easeOut(duration: 0.16)) {
                        session.showListeningTranscriptBeforeSubmit.toggle()
                    }
                } label: {
                    Text(session.showListeningTranscriptBeforeSubmit ? "原文·显" : "原文·隐")
                        .font(.system(size: 11, weight: .bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            session.showListeningTranscriptBeforeSubmit
                                ? EnglishPalette.logoBrownSoft(for: colorScheme)
                                : EnglishPalette.subtleFill(for: colorScheme)
                        )
                        .foregroundStyle(
                            session.showListeningTranscriptBeforeSubmit
                                ? EnglishPalette.logoBrown(for: colorScheme)
                                : EnglishPalette.ink
                        )
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6.5)
        .background(EnglishPalette.surface)
        .overlay(alignment: .bottom) { Divider() }
    }

    // MARK: - 1C. Item 5: Sentence-by-Sentence Listening Dictation Studio Panel
    @ViewBuilder
    private var listeningDictationStudioPanel: some View {
        let sentences = ListeningDictationController.practiceSentences(in: document)
        let ds = session.dictationStudio
        let safeIdx = min(max(0, ds.currentSentenceIndex), max(0, sentences.count - 1))
        let activeSent = sentences.indices.contains(safeIdx) ? sentences[safeIdx] : nil

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 7) {
                Text("精听逐句听写舱")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))

                if !sentences.isEmpty {
                    Button {
                        ds.selectSentence(index: safeIdx - 1, total: sentences.count)
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 10.5, weight: .bold))
                            .padding(5)
                            .background(EnglishPalette.subtleFill(for: colorScheme))
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(safeIdx == 0)

                    Text("第 \(safeIdx + 1) / \(sentences.count) 句")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(EnglishPalette.ink)

                    Button {
                        ds.selectSentence(index: safeIdx + 1, total: sentences.count)
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10.5, weight: .bold))
                            .padding(5)
                            .background(EnglishPalette.subtleFill(for: colorScheme))
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(safeIdx + 1 >= sentences.count)
                }

                if let activeSent {
                    Button {
                        if session.audioPlayer.isAvailable, activeSent.audioStart != nil {
                            session.audioPlayer.playSentence(activeSent, theoreticalMax: document.theoreticalAudioDuration, enableLoop: true)
                        } else {
                            SpeechService.shared.speak(activeSent.text, accent: dataStore.pronunciationAccent)
                        }
                    } label: {
                        Label(session.audioPlayer.isAvailable ? "循环本句原声" : "离线播报本句", systemImage: "repeat")
                            .font(.system(size: 10.5, weight: .bold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(EnglishPalette.ink)
                            .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }

                Spacer()

                Button {
                    ds.showFirstLetterHint.toggle()
                } label: {
                    Text(ds.showFirstLetterHint ? "首字母·显" : "首字母提示")
                        .font(.system(size: 10.5, weight: .semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(ds.showFirstLetterHint ? EnglishPalette.logoBrownSoft(for: colorScheme) : EnglishPalette.subtleFill(for: colorScheme))
                        .foregroundStyle(ds.showFirstLetterHint ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.ink)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }

            if let activeSent {
                if ds.showFirstLetterHint && !ds.isEvaluated {
                    Text(ListeningDictationController.maskedFirstLetterHint(for: activeSent.text))
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        .lineLimit(2)
                }

                HStack(spacing: 8) {
                    TextField(
                        "盲听输入本句英文，自动诊断连读弱读与单复数/时态词尾...",
                        text: Binding(
                            get: { ds.userInput },
                            set: { ds.userInput = $0 }
                        )
                    )
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 13))
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    #endif
                    .onSubmit {
                        ds.checkAgainst(sentence: activeSent)
                    }

                    Button {
                        ds.checkAgainst(sentence: activeSent)
                    } label: {
                        Text("核对")
                            .font(.system(size: 12, weight: .bold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6.5)
                            .background(EnglishPalette.logoBrown(for: colorScheme))
                            .foregroundStyle(Color.white)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }

                if ds.isEvaluated {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text("精准度 \(ds.accuracyPct)% · \(ds.diagnosticSummary)")
                                .font(.system(size: 11.5, weight: .bold))
                                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                            Spacer()
                        }
                        WordFlowLayout(horizontalSpacing: 4.5, verticalSpacing: 4.5) {
                            ForEach(ds.diffs) { d in
                                switch d.status {
                                case .matched:
                                    Text(d.token)
                                        .font(.system(size: 12.5, weight: .semibold))
                                        .foregroundStyle(EnglishPalette.ink)
                                case .grammarSlip:
                                    Text(d.typedNote.map { "\($0)→\(d.token)" } ?? "[弱读:\(d.token)]")
                                        .font(.system(size: 12, weight: .bold))
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1.5)
                                        .background(EnglishPalette.logoBrownSoft(for: colorScheme))
                                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                        .clipShape(RoundedRectangle(cornerRadius: 4))
                                case .missing:
                                    Text("[漏:\(d.token)]")
                                        .font(.system(size: 12, weight: .bold))
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1.5)
                                        .background(EnglishPalette.ink)
                                        .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                                        .clipShape(RoundedRectangle(cornerRadius: 4))
                                case .extra:
                                    Text(d.token)
                                        .font(.system(size: 12))
                                        .strikethrough(true)
                                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                }
                            }
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8.5)
        .background(EnglishPalette.surface)
        .overlay(alignment: .bottom) { Divider() }
    }

    // MARK: - 2. Continuous Paragraph Reader + Framed Letter Boxes + Authentic Exam Figures + Inline Word Marks
    private var bilingualPassagePane: some View {
        let collectedSet = dataStore.collectedOrStarredLemmas
        let wordCount = document.totalPassageWordCount
        let liveWPM = session.elapsedSeconds >= 15
            ? min(480, Int((Double(wordCount) / (Double(session.elapsedSeconds) / 60.0)).rounded()))
            : nil

        return ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 11) {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) {
                            Text(document.sessionLabel)
                                .font(.system(size: 11.5, weight: .bold))
                                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                            Text("·")
                                .font(.caption2)
                                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                            Text("\(wordCount) 词")
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                            if let liveWPM {
                                Text("· 配速 \(liveWPM) WPM")
                                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                            }
                            Spacer()
                            Button {
                                withAnimation(.easeOut(duration: 0.15)) {
                                    session.showThoughtGroupChunks.toggle()
                                }
                            } label: {
                                Text(session.showThoughtGroupChunks ? "意群 / ·开" : "意群 /")
                                    .font(.system(size: 10.5, weight: .bold))
                                    .padding(.horizontal, 7.5)
                                    .padding(.vertical, 2.5)
                                    .background(session.showThoughtGroupChunks ? EnglishPalette.logoBrownSoft(for: colorScheme) : EnglishPalette.subtleFill(for: colorScheme))
                                    .foregroundStyle(session.showThoughtGroupChunks ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.mutedInk(for: colorScheme))
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }

                        Text(document.title)
                            .font(dataStore.englishFontStyle.font(size: 17.5 + dataStore.englishFontSizeScale.delta, weight: .bold))
                            .foregroundStyle(EnglishPalette.ink)
                    }
                    .padding(.horizontal, 4)

                    if session.freehandInk.isDrawingEnabled && !session.cleanRetakeMode {
                        HStack(spacing: 6) {
                            Image(systemName: "pencil.tip.crop.circle")
                                .font(.system(size: 12.5, weight: .bold))
                                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                            ForEach(FreehandInkToolMode.allCases) { mode in
                                let active = session.freehandInk.toolMode == mode
                                Button {
                                    session.freehandInk.toolMode = mode
                                } label: {
                                    Text(mode.rawValue)
                                        .font(.system(size: 11, weight: active ? .bold : .medium))
                                        .padding(.horizontal, 8.5)
                                        .padding(.vertical, 4)
                                        .background(active ? EnglishPalette.ink : EnglishPalette.subtleFill(for: colorScheme))
                                        .foregroundStyle(active ? EnglishPalette.invertedInk(for: colorScheme) : EnglishPalette.ink)
                                        .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                            Spacer()
                            Button {
                                session.freehandInk.clearCachedStrokes(forDocumentPrefix: document.id)
                                dataStore.clearFreehandStrokes(forDocumentPrefix: document.id)
                                session.freehandInk.clearTriggerCounter += 1
                            } label: {
                                Text("清空笔迹")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                            }
                            .buttonStyle(.plain)

                            Button {
                                session.freehandInk.isDrawingEnabled = false
                            } label: {
                                Text("点词阅读")
                                    .font(.system(size: 11, weight: .bold))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(EnglishPalette.logoBrownSoft(for: colorScheme))
                                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .englishFlatCard(cornerRadius: 11, highlightBorder: true)
                    }

                    let isListeningPaper = document.sectionBadge.hasPrefix("L") || document.questionTypeGroup.contains("听力")
                    let showNoteOrOptionSheet = isListeningPaper && !session.isSubmitted && !session.showListeningTranscriptBeforeSubmit

                    if isListeningPaper {
                        HStack(spacing: 6) {
                            Button {
                                withAnimation(.easeOut(duration: 0.16)) {
                                    session.showListeningTranscriptBeforeSubmit = false
                                }
                            } label: {
                                Label(document.sourceType == .ielts ? "考卷笔记题单" : "全卷选项预读", systemImage: "list.clipboard")
                                    .font(.system(size: 11.5, weight: !session.showListeningTranscriptBeforeSubmit && !session.isSubmitted ? .bold : .medium))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5.5)
                                    .background(!session.showListeningTranscriptBeforeSubmit && !session.isSubmitted ? EnglishPalette.ink : EnglishPalette.subtleFill(for: colorScheme))
                                    .foregroundStyle(!session.showListeningTranscriptBeforeSubmit && !session.isSubmitted ? EnglishPalette.invertedInk(for: colorScheme) : EnglishPalette.ink)
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                            .disabled(session.isSubmitted)

                            Button {
                                withAnimation(.easeOut(duration: 0.16)) {
                                    session.showListeningTranscriptBeforeSubmit = true
                                }
                            } label: {
                                Label("双语录音精听原文", systemImage: "waveform.and.magnifyingglass")
                                    .font(.system(size: 11.5, weight: (session.showListeningTranscriptBeforeSubmit || session.isSubmitted) ? .bold : .medium))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5.5)
                                    .background((session.showListeningTranscriptBeforeSubmit || session.isSubmitted) ? EnglishPalette.ink : EnglishPalette.subtleFill(for: colorScheme))
                                    .foregroundStyle((session.showListeningTranscriptBeforeSubmit || session.isSubmitted) ? EnglishPalette.invertedInk(for: colorScheme) : EnglishPalette.ink)
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)

                            Spacer()
                        }
                    }

                    if showNoteOrOptionSheet {
                        listeningExamPaperLeftSheetView
                    } else {
                        VStack(alignment: .leading, spacing: 11) {
                            ForEach(document.paragraphs) { paragraph in
                                paragraphCardView(paragraph: paragraph, collectedSet: collectedSet)
                                    .id(paragraph.id)
                            }
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
            }
            .onChange(of: session.scrollTargetParagraphId) { _, targetId in
                guard let targetId else { return }
                withAnimation(.easeInOut(duration: 0.28)) {
                    proxy.scrollTo(targetId, anchor: .center)
                }
            }
        }
        .popover(isPresented: Binding(
            get: { session.selectedWordEntry != nil },
            set: { if !$0 { session.clearWordSelection() } }
        )) {
            if let entry = session.selectedWordEntry, let sentence = session.selectedWordSentence {
                wordLookupPopover(entry: entry, sentence: sentence)
                    .presentationCompactAdaptation(.popover)
            }
        }
    }

    @ViewBuilder
    private func paragraphCardView(paragraph: ArticleParagraph, collectedSet: Set<String>) -> some View {
        let isFramed = paragraph.isFramedBox == true

        VStack(alignment: .leading, spacing: 10) {
            if isFramed {
                // Authentic Exam-Paper Bordered Rectangular Letter / Email Frame Box
                framedLetterPromptBox(paragraph: paragraph, collectedSet: collectedSet)
            } else {
                if let label = paragraph.label, !label.isEmpty,
                   let headingMatch = listOfHeadingsTarget(forParagraphLabel: label) {
                    inlineParagraphHeadingPickerBar(label: label, targetQuestion: headingMatch.question, group: headingMatch.group)
                }
                HStack(alignment: .top, spacing: 8) {
                    if let label = paragraph.label, !label.isEmpty {
                        let matchedQs = matchedQuestionBadges(forParagraphLabel: label)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(label)
                                .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                            if !matchedQs.isEmpty {
                                Text(matchedQs)
                                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                    .padding(.horizontal, 4.5)
                                    .padding(.vertical, 1.5)
                                    .background(EnglishPalette.logoBrownSoft(for: colorScheme))
                                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                            }
                        }
                        .frame(minWidth: matchedQs.isEmpty ? 18 : 32, alignment: .leading)
                        .padding(.top, 3)
                    }

                    continuousParagraphFlowView(paragraph: paragraph, collectedSet: collectedSet)
                }
            }

            // Embedded Authentic Exam Cartoon / Chart / Table Figure (Writing Part B)
            if let figName = paragraph.imageFilename, !figName.isEmpty,
               let swiftImg = BundledExamFigureLoader.swiftUIImage(filename: figName) {
                Button {
                    session.zoomedFigure = ZoomableFigureItem(filename: figName)
                } label: {
                    VStack(spacing: 6) {
                        swiftImg
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: .infinity)
                            .frame(maxHeight: 310)
                            .padding(8)
                            .background(Color.white)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(EnglishPalette.border(for: colorScheme), lineWidth: 0.8)
                            )

                        HStack(spacing: 4) {
                            Image(systemName: "arrow.up.left.and.arrow.down.right")
                                .font(.system(size: 10, weight: .semibold))
                            Text("原卷真题插图 · 轻触高清放大")
                                .font(.system(size: 11, weight: .medium))
                        }
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                    }
                }
                .buttonStyle(.plain)
                .padding(.top, 2)
            }

            if !session.cleanRetakeMode {
                let notes = paragraph.sentences.compactMap { s -> (String, String)? in
                    let n = dataStore.sentenceMarginNote(documentId: document.id, sentenceId: s.id)
                    return n.isEmpty ? nil : (s.id, n)
                }
                if !notes.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(notes, id: \.0) { _, noteText in
                            HStack(alignment: .top, spacing: 5) {
                                Image(systemName: "pencil.line")
                                    .font(.system(size: 10.5, weight: .bold))
                                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                    .padding(.top, 1.5)
                                Text(noteText)
                                    .font(.system(size: 12))
                                    .foregroundStyle(EnglishPalette.ink.opacity(0.88))
                            }
                        }
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(EnglishPalette.subtleFill(for: colorScheme))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
            }

            if session.translationMode != .hidden && !paragraph.translation.isEmpty {
                ParagraphTranslationCard(
                    documentId: document.id,
                    sourceTitle: "\(document.sessionLabel) · \(document.sectionName)",
                    paragraph: paragraph,
                    requireTap: session.translationMode == .tapToReveal,
                    isRevealed: session.revealedParagraphIds.contains(paragraph.id),
                    onToggle: {
                        withAnimation(.easeOut(duration: 0.16)) {
                            session.toggleParagraphReveal(paragraph.id)
                        }
                    },
                    onSavedToast: { msg in
                        showToast(msg)
                    },
                    onRequestSystemTranslation: { englishText in
                        session.systemTranslationText = englishText
                        session.showingSystemTranslationSheet = true
                    }
                )
            }
        }
        .padding(12)
        .overlay {
            if !session.cleanRetakeMode {
                PassageFreehandInkOverlay(anchorKey: "\(document.id)|\(paragraph.id)", controller: session.freehandInk)
                    .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
            }
        }
        .englishFlatCard(cornerRadius: 13)
    }

    /// Renders an authentic Kaoyan Part A incoming letter/email inside a crisp rectangular exam-paper box
    private func framedLetterPromptBox(paragraph: ArticleParagraph, collectedSet: Set<String>) -> some View {
        let rawLines: [(sentence: ArticleSentence, lineText: String)] = paragraph.sentences.flatMap { sent in
            sent.text
                .components(separatedBy: "\n")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
                .map { (sent, $0) }
        }

        return VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(rawLines.enumerated()), id: \.offset) { lineIdx, pair in
                let tokens = pair.lineText.split(separator: " ").enumerated().map { tIdx, sub in
                    PassageFlowToken(
                        id: "\(paragraph.id)_box_\(lineIdx)_\(tIdx)",
                        token: String(sub),
                        sentence: pair.sentence
                    )
                }
                tokenFlowBlock(
                    tokens: tokens,
                    paragraphTranslation: paragraph.translation,
                    collectedSet: collectedSet
                )
                .padding(.leading, lineIdx > 0 ? 18 : 0)
            }

            if let signOff = paragraph.boxSignOff, !signOff.isEmpty {
                HStack {
                    Spacer()
                    Text(signOff)
                        .font(dataStore.englishFontStyle.font(size: 15.5 + dataStore.englishFontSizeScale.delta, weight: .regular))
                        .multilineTextAlignment(.trailing)
                        .lineSpacing(3)
                        .foregroundStyle(EnglishPalette.ink)
                }
                .padding(.top, 4)
            }
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(EnglishPalette.canvas.opacity(0.45))
        .overlay(
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .strokeBorder(EnglishPalette.ink.opacity(0.72), lineWidth: 1.15)
        )
    }

    /// Renders all sentences in a paragraph continuously inline (preserving authentic `\n` breaks, Part B ordering bar & outline indents)
    @ViewBuilder
    private func continuousParagraphFlowView(paragraph: ArticleParagraph, collectedSet: Set<String>) -> some View {
        let blocks = Self.buildContinuousFlowBlocks(for: paragraph, useThoughtGroups: session.showThoughtGroupChunks)
        let isOrderingStrip = paragraph.label == "序"
        let isStandaloneHeadline = (document.sectionBadge == "B")
            && (paragraph.label == nil || paragraph.label?.isEmpty == true)
            && paragraph.sentences.count == 1
            && !paragraph.sentences[0].text.hasSuffix(".")
            && !paragraph.sentences[0].text.contains("[4")
            && paragraph.sentences[0].text.count <= 90

        VStack(alignment: .leading, spacing: 7) {
            if isOrderingStrip {
                Text("段落排序作答链（轻触题号空位跳题，固定段已标出）")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
            }

            ForEach(Array(blocks.enumerated()), id: \.offset) { _, blockTokens in
                let firstTok = blockTokens.first?.token ?? ""
                let isIndentedOutline = firstTok.hasPrefix("1)") || firstTok.hasPrefix("2)") || firstTok.hasPrefix("3)")
                    || firstTok.hasPrefix("1）") || firstTok.hasPrefix("2）") || firstTok.hasPrefix("3）")
                    || firstTok == "-"

                tokenFlowBlock(
                    tokens: blockTokens,
                    paragraphTranslation: paragraph.translation,
                    collectedSet: collectedSet,
                    isHeadline: isStandaloneHeadline
                )
                .padding(.leading, isIndentedOutline ? 12 : 0)
            }
        }
    }

    private static func buildContinuousFlowBlocks(for paragraph: ArticleParagraph, useThoughtGroups: Bool = false) -> [[PassageFlowToken]] {
        var blocks: [[PassageFlowToken]] = [[]]
        var globalIdx = 0

        for sentence in paragraph.sentences {
            let dialogueSplit = sentence.speakerDialogueSplit
            if dialogueSplit != nil && !blocks[blocks.count - 1].isEmpty {
                blocks.append([])
            }
            let baseBody: String
            if let ds = dialogueSplit {
                blocks[blocks.count - 1].append(
                    PassageFlowToken(
                        id: "\(paragraph.id)_\(sentence.id)_spk_\(globalIdx)",
                        token: "@@SPEAKER:\(ds.speaker)@@",
                        sentence: sentence
                    )
                )
                globalIdx += 1
                baseBody = ds.utterance
            } else {
                baseBody = sentence.text
            }
            let sourceText = useThoughtGroups
                ? ArticleSentence(id: sentence.id, text: baseBody, audioStart: sentence.audioStart, audioEnd: sentence.audioEnd).thoughtGroupChunkedText
                : baseBody
            let lines = sourceText.components(separatedBy: "\n")
            for (lIdx, line) in lines.enumerated() {
                if lIdx > 0 && !blocks[blocks.count - 1].isEmpty {
                    blocks.append([])
                }
                for wordSub in line.split(separator: " ") {
                    let tok = String(wordSub)
                    blocks[blocks.count - 1].append(
                        PassageFlowToken(
                            id: "\(paragraph.id)_\(sentence.id)_\(globalIdx)",
                            token: tok,
                            sentence: sentence
                        )
                    )
                    globalIdx += 1
                }
            }
            blocks[blocks.count - 1].append(
                PassageFlowToken(
                    id: "\(paragraph.id)_\(sentence.id)_evend_\(globalIdx)",
                    token: "@@SENT_END@@",
                    sentence: sentence
                )
            )
            globalIdx += 1
        }
        return blocks.filter { !$0.isEmpty }
    }

    private func tokenFlowBlock(
        tokens: [PassageFlowToken],
        paragraphTranslation: String,
        collectedSet: Set<String>,
        isHeadline: Bool = false
    ) -> some View {
        let fontStyle = dataStore.englishFontStyle
        let sizeDelta = dataStore.englishFontSizeScale.delta
        let fontDesign: Font.Design = fontStyle.isSerifFamily ? .serif : .default
        let transUnderlineMap = kaoyan1TranslationUnderlinedSentences
        let reverseEvMap = evidenceQuestionsBySentenceId
        let activeParaphraseWords: Set<String> = session.isAnalysisVisible(for: session.currentQuestionNumber)
            ? ParaphraseHubService.activeParaphrasePassageWords(for: questionsByNumber[session.currentQuestionNumber])
            : []

        return WordFlowLayout(horizontalSpacing: 4.5, verticalSpacing: 5.5 + max(0, sizeDelta * 0.5)) {
            ForEach(tokens) { item in
                if item.token.hasPrefix("@@SPEAKER:") && item.token.hasSuffix("@@") {
                    let spk = String(item.token.dropFirst(10).dropLast(2))
                    Text(spk)
                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 6.5)
                        .padding(.vertical, 2)
                        .background(EnglishPalette.logoBrownSoft(for: colorScheme))
                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                        .clipShape(RoundedRectangle(cornerRadius: 4.5, style: .continuous))
                } else if item.token == "@@SENT_END@@" {
                    if let qNums = reverseEvMap[item.sentence.id], !qNums.isEmpty {
                        ForEach(qNums, id: \.self) { qn in
                            Button {
                                EnglishHaptics.lightImpact()
                                withAnimation(.easeOut(duration: 0.18)) {
                                    session.selectQuestion(qn, in: document, forceScroll: false)
                                }
                            } label: {
                                Text("Q\(qn)")
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .padding(.horizontal, 5.5)
                                    .padding(.vertical, 1.5)
                                    .background(session.currentQuestionNumber == qn ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.ink)
                                    .foregroundStyle(session.currentQuestionNumber == qn ? Color.white : EnglishPalette.invertedInk(for: colorScheme))
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                } else {
                    let rawTok = item.token
                    let token = rawTok.replacingOccurrences(of: "_{3,}", with: "", options: .regularExpression)
                    if token == "/" && session.showThoughtGroupChunks {
                        Text("/")
                            .font(.system(size: 13.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme).opacity(0.75))
                    } else if token.isEmpty || rawTok == "____" || rawTok == "_____" {
                        EmptyView()
                    } else if let parsedMarker = parseQuestionMarker(from: token) {
                        interactiveBlankOrTranslationMarker(
                            parsed: parsedMarker,
                            fontDesign: fontDesign
                        )
                    } else {
                        let isSelectedWord = session.selectedWordTokenKey == item.id
                        let isSpokenNow = session.audioPlayer.activeSpokenSentenceId(in: document) == item.sentence.id
                        let hlTone = session.cleanRetakeMode ? 0 : dataStore.sentenceHighlightTone(documentId: document.id, sentenceId: item.sentence.id)
                        let isEvidence = session.activeEvidenceSentenceIds.contains(item.sentence.id) || isSpokenNow
                        let inNotebook = !session.cleanRetakeMode && Self.matchesCollectedSet(token: token, collectedSet: collectedSet)
                        let transQNum = transUnderlineMap[item.sentence.id]
                        let isDirectionsHeader = token == "Directions:"

                        Button {
                            EnglishHaptics.lightImpact()
                            let result = DictionaryLookupService.lookup(token: token, inSentence: item.sentence.text)
                            session.selectedWordTokenKey = item.id
                            session.selectedWordSentence = item.sentence
                            session.selectedWordParagraphTranslation = paragraphTranslation
                            session.marginNoteDraft = dataStore.sentenceMarginNote(documentId: document.id, sentenceId: item.sentence.id)
                            session.selectedWordEntry = result
                        } label: {
                            Text(token)
                                .font(
                                    fontStyle.font(
                                        size: (isHeadline ? 17.5 : 16.0) + sizeDelta,
                                        weight: (isHeadline || isDirectionsHeader || isSelectedWord || isEvidence) ? .bold : .regular
                                    )
                                )
                                .foregroundStyle(
                                    isSelectedWord
                                        ? EnglishPalette.invertedInk(for: colorScheme)
                                        : EnglishPalette.ink
                                )
                                .padding(.horizontal, isSelectedWord ? 4.5 : (isEvidence ? 2 : 0))
                                .padding(.vertical, 1)
                                .background(
                                    RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                                        .fill(
                                            isSelectedWord
                                                ? EnglishPalette.ink
                                                : ((isEvidence || hlTone == 1)
                                                    ? EnglishPalette.logoBrownSoft(for: colorScheme)
                                                    : (hlTone == 2 ? EnglishPalette.subtleFill(for: colorScheme) : Color.clear))
                                        )
                                )
                                .overlay(alignment: .bottom) {
                                    let cleanedLow = token.trimmingCharacters(in: .punctuationCharacters).lowercased()
                                    let isParaphraseMatch = isEvidence && !activeParaphraseWords.isEmpty && activeParaphraseWords.contains(cleanedLow)
                                    if !isSelectedWord {
                                        if isParaphraseMatch {
                                            VStack(spacing: 1.1) {
                                                Rectangle()
                                                    .fill(EnglishPalette.logoBrown(for: colorScheme))
                                                    .frame(height: 1.2)
                                                Rectangle()
                                                    .fill(EnglishPalette.logoBrown(for: colorScheme))
                                                    .frame(height: 1.2)
                                            }
                                            .offset(y: 2.0)
                                        } else if inNotebook || hlTone == 3 {
                                            Rectangle()
                                                .fill(hlTone == 3 ? EnglishPalette.ink.opacity(0.65) : EnglishPalette.logoBrown(for: colorScheme))
                                                .frame(height: 1.9)
                                                .offset(y: 1.2)
                                        } else if transQNum != nil {
                                            // Authentic Kaoyan I Translation Part C solid underlined sentence
                                            Rectangle()
                                                .fill(EnglishPalette.ink.opacity(0.75))
                                                .frame(height: 1.25)
                                                .offset(y: 1.5)
                                        }
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func interactiveBlankOrTranslationMarker(
        parsed: (leading: String, number: Int, isParenStyle: Bool, trailing: String),
        fontDesign: Font.Design
    ) -> some View {
        let markerNum = parsed.number
        let isFocused = session.currentQuestionNumber == markerNum
        let isTranslationBadge = parsed.isParenStyle && document.sourceType == .kaoyan && document.sectionBadge == "译"

        HStack(spacing: 1) {
            if !parsed.leading.isEmpty {
                Text(parsed.leading)
                    .font(.system(size: 16, design: fontDesign))
                    .foregroundStyle(EnglishPalette.ink)
            }

            Button {
                EnglishHaptics.lightImpact()
                withAnimation(.easeOut(duration: 0.18)) {
                    session.selectQuestion(markerNum, in: document, forceScroll: false)
                }
            } label: {
                if isTranslationBadge {
                    Text("(\(markerNum))")
                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 5.5)
                        .padding(.vertical, 1.5)
                        .background(isFocused ? EnglishPalette.ink : EnglishPalette.subtleFill(for: colorScheme))
                        .foregroundStyle(isFocused ? EnglishPalette.invertedInk(for: colorScheme) : EnglishPalette.logoBrown(for: colorScheme))
                        .clipShape(RoundedRectangle(cornerRadius: 4.5, style: .continuous))
                } else {
                    let slotInfo = clozeOrPartBSlotPresentation(for: markerNum, isFocused: isFocused)
                    Text(slotInfo.label)
                        .font(.system(size: 13.5, weight: .bold, design: slotInfo.useSerif ? fontDesign : .monospaced))
                        .padding(.horizontal, 7.5)
                        .padding(.vertical, 2)
                        .background(slotInfo.bg)
                        .foregroundStyle(slotInfo.fg)
                        .clipShape(RoundedRectangle(cornerRadius: 5.5, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                                .strokeBorder(slotInfo.border, lineWidth: slotInfo.borderWidth)
                        )
                }
            }
            .buttonStyle(.plain)

            if !parsed.trailing.isEmpty {
                Text(parsed.trailing)
                    .font(.system(size: 16, design: fontDesign))
                    .foregroundStyle(EnglishPalette.ink)
            }
        }
    }

    private func clozeOrPartBSlotPresentation(
        for qNum: Int,
        isFocused: Bool
    ) -> (label: String, bg: Color, fg: Color, border: Color, borderWidth: CGFloat, useSerif: Bool) {
        let pickedKey = (session.userAnswers[qNum] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let showAnalysis = session.isAnalysisVisible(for: qNum)
        let qItem = questionsByNumber[qNum]
        let isPartB = document.sectionBadge == "B"

        func displayWord(forKey key: String) -> String {
            guard !key.isEmpty else { return "" }
            if isPartB { return "[\(key)]" }
            if let opts = qItem?.options,
               let hit = opts.first(where: { AnswerEvaluator.normalize($0.key) == AnswerEvaluator.normalize(key) }) {
                return hit.text.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            return key
        }

        let pickedDisplay = displayWord(forKey: pickedKey)
        let acceptedKey = qItem?.acceptedAnswers.first ?? ""
        let acceptedDisplay = displayWord(forKey: acceptedKey)

        if showAnalysis, let qItem {
            let isCorrect = !pickedKey.isEmpty && AnswerEvaluator.isCorrect(userAnswer: pickedKey, acceptedAnswers: qItem.acceptedAnswers)
            if isCorrect {
                return (
                    label: "\(qNum) · \(pickedDisplay) ✓",
                    bg: EnglishPalette.ink,
                    fg: EnglishPalette.invertedInk(for: colorScheme),
                    border: isFocused ? EnglishPalette.logoBrown(for: colorScheme) : Color.clear,
                    borderWidth: isFocused ? 1.5 : 0,
                    useSerif: !isPartB
                )
            } else {
                let wrongPart = pickedDisplay.isEmpty ? "未填" : pickedDisplay
                return (
                    label: "\(qNum) · \(wrongPart) → \(acceptedDisplay)",
                    bg: EnglishPalette.logoBrownSoft(for: colorScheme),
                    fg: EnglishPalette.logoBrown(for: colorScheme),
                    border: EnglishPalette.logoBrown(for: colorScheme),
                    borderWidth: isFocused ? 1.5 : 0.8,
                    useSerif: !isPartB
                )
            }
        }

        if !pickedDisplay.isEmpty {
            return (
                label: "\(qNum) · \(pickedDisplay)",
                bg: isFocused ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.ink,
                fg: isFocused ? Color.white : EnglishPalette.invertedInk(for: colorScheme),
                border: Color.clear,
                borderWidth: 0,
                useSerif: !isPartB
            )
        } else {
            let emptyLabel = isPartB ? "[ \(qNum) · 选段 ]" : "___ \(qNum) ___"
            return (
                label: emptyLabel,
                bg: isFocused ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.logoBrownSoft(for: colorScheme),
                fg: isFocused ? Color.white : EnglishPalette.logoBrown(for: colorScheme),
                border: EnglishPalette.logoBrown(for: colorScheme).opacity(0.45),
                borderWidth: 0.8,
                useSerif: false
            )
        }
    }

    private static func matchesCollectedSet(token: String, collectedSet: Set<String>) -> Bool {
        guard !collectedSet.isEmpty else { return false }
        let cleaned = token.trimmingCharacters(in: .punctuationCharacters).lowercased()
        guard cleaned.count >= 2 else { return false }
        if collectedSet.contains(cleaned) { return true }
        if cleaned.hasSuffix("ies") && cleaned.count > 4 {
            if collectedSet.contains(String(cleaned.dropLast(3)) + "y") { return true }
        }
        if cleaned.hasSuffix("s") && !cleaned.hasSuffix("ss") && cleaned.count > 3 {
            if collectedSet.contains(String(cleaned.dropLast(1))) { return true }
        }
        if cleaned.hasSuffix("es") && cleaned.count > 4 {
            if collectedSet.contains(String(cleaned.dropLast(2))) { return true }
        }
        if cleaned.hasSuffix("ed") && cleaned.count > 4 {
            if collectedSet.contains(String(cleaned.dropLast(2))) || collectedSet.contains(String(cleaned.dropLast(1))) {
                return true
            }
        }
        if cleaned.hasSuffix("ing") && cleaned.count > 5 {
            let stem = String(cleaned.dropLast(3))
            if collectedSet.contains(stem) || collectedSet.contains(stem + "e") {
                return true
            }
        }
        return false
    }

    private func parseQuestionMarker(from token: String) -> (leading: String, number: Int, isParenStyle: Bool, trailing: String)? {
        let leadSet = CharacterSet(charactersIn: "\"'“”‘’")
        let trailSet = CharacterSet(charactersIn: ".,;:!?%\"'“”‘’")

        var rest = Substring(token)
        var leading = ""
        while let first = rest.unicodeScalars.first, leadSet.contains(first) {
            leading.unicodeScalars.append(first)
            rest = rest.dropFirst()
        }
        var trailingScalars: [UnicodeScalar] = []
        while let last = rest.unicodeScalars.last, trailSet.contains(last) {
            trailingScalars.insert(last, at: 0)
            rest = rest.dropLast()
        }
        var trailing = ""
        for sc in trailingScalars { trailing.unicodeScalars.append(sc) }

        if rest.hasPrefix("[") && rest.hasSuffix("]") {
            let digits = rest.dropFirst().dropLast()
            if let num = Int(digits), validQuestionNumbers.contains(num) {
                return (leading, num, false, trailing)
            }
        }
        if rest.hasPrefix("(") && rest.hasSuffix(")") {
            let digits = rest.dropFirst().dropLast()
            if let num = Int(digits), validQuestionNumbers.contains(num) {
                return (leading, num, true, trailing)
            }
        }
        return nil
    }

    // MARK: - 3. Split Divider Handles
    private func verticalMobileSplitHandle(availableHeight: CGFloat) -> some View {
        HStack(spacing: 8) {
            HStack(spacing: 4) {
                splitPresetPill(title: "读文", targetRatio: 0.32)
                splitPresetPill(title: "同屏", targetRatio: 0.50)
                splitPresetPill(title: "看析", targetRatio: 0.68)
            }

            Spacer()

            Capsule()
                .fill(EnglishPalette.mutedInk(for: colorScheme).opacity(0.42))
                .frame(width: 36, height: 4.5)

            Spacer()

            Text("上下拖动调高")
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
        }
        .padding(.horizontal, 12)
        .frame(height: 28)
        .background(EnglishPalette.surface)
        .overlay(alignment: .top) { Divider() }
        .overlay(alignment: .bottom) { Divider() }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(coordinateSpace: .global)
                .onChanged { value in
                    let start = session.mobileDragStartRatio ?? session.mobileDockRatio
                    if session.mobileDragStartRatio == nil {
                        session.mobileDragStartRatio = session.mobileDockRatio
                    }
                    let delta = -value.translation.height / max(availableHeight, 1)
                    session.mobileDockRatio = min(0.74, max(0.28, start + delta))
                }
                .onEnded { _ in
                    session.mobileDragStartRatio = nil
                    dataStore.setSplitRatio(forKey: "mobile_\(document.sectionLayoutKey)", ratio: Double(session.mobileDockRatio))
                }
        )
    }

    private func splitPresetPill(title: String, targetRatio: CGFloat) -> some View {
        let isSelected = abs(session.mobileDockRatio - targetRatio) < 0.06
        return Button {
            withAnimation(.easeOut(duration: 0.18)) {
                session.mobileDockRatio = targetRatio
            }
            dataStore.setSplitRatio(forKey: "mobile_\(document.sectionLayoutKey)", ratio: Double(targetRatio))
        } label: {
            Text(title)
                .font(.system(size: 10.5, weight: isSelected ? .bold : .medium))
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(isSelected ? EnglishPalette.ink : EnglishPalette.subtleFill(for: colorScheme))
                .foregroundStyle(isSelected ? EnglishPalette.invertedInk(for: colorScheme) : EnglishPalette.mutedInk(for: colorScheme))
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func horizontalSplitHandle(totalWidth: CGFloat) -> some View {
        Rectangle()
            .fill(EnglishPalette.border(for: colorScheme))
            .frame(width: 8)
            .overlay {
                Capsule()
                    .fill(EnglishPalette.mutedInk(for: colorScheme).opacity(0.45))
                    .frame(width: 3, height: 36)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(coordinateSpace: .global)
                    .onChanged { value in
                        let start = session.dragStartRatio ?? session.leftSplitRatio
                        if session.dragStartRatio == nil { session.dragStartRatio = session.leftSplitRatio }
                        let proposed = start + (value.translation.width / max(totalWidth, 1))
                        session.leftSplitRatio = min(0.68, max(0.34, proposed))
                    }
                    .onEnded { _ in
                        session.dragStartRatio = nil
                        dataStore.setSplitRatio(forKey: "wide_\(document.sectionLayoutKey)", ratio: Double(session.leftSplitRatio))
                    }
            )
    }

    // MARK: - 4. Unified Lower / Right Single-Question Paging + Answering + Analysis Dock
    private func unifiedPagedQuestionDock(@Bindable bindableSession: ExamSessionController, isWide: Bool) -> some View {
        let questions = orderedQuestions
        let currentIdx = questions.firstIndex(where: { $0.number == session.currentQuestionNumber }) ?? 0
        let hasPrev = currentIdx > 0
        let hasNext = currentIdx + 1 < questions.count

        return VStack(spacing: 0) {
            HStack(spacing: 6) {
                Button {
                    guard hasPrev else { return }
                    withAnimation(.easeInOut(duration: 0.2)) {
                        session.selectQuestion(questions[currentIdx - 1].number, in: document)
                    }
                } label: {
                    HStack(spacing: 2) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 11, weight: .bold))
                        Text("上一题")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5.5)
                    .background(EnglishPalette.subtleFill(for: colorScheme))
                    .foregroundStyle(hasPrev ? EnglishPalette.ink : EnglishPalette.mutedInk(for: colorScheme).opacity(0.45))
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(!hasPrev)
                .keyboardShortcut(.leftArrow, modifiers: [.command])

                ScrollViewReader { stripProxy in
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 5) {
                            ForEach(questions) { q in
                                questionNumberPill(q)
                                    .id("pill_\(q.number)")
                            }
                        }
                        .padding(.horizontal, 2)
                    }
                    .onChange(of: session.currentQuestionNumber) { _, qNum in
                        withAnimation(.easeOut(duration: 0.2)) {
                            stripProxy.scrollTo("pill_\(qNum)", anchor: .center)
                        }
                    }
                }

                Button {
                    guard hasNext else { return }
                    withAnimation(.easeInOut(duration: 0.2)) {
                        session.selectQuestion(questions[currentIdx + 1].number, in: document)
                    }
                } label: {
                    HStack(spacing: 2) {
                        Text("下一题")
                            .font(.system(size: 12, weight: .semibold))
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .bold))
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5.5)
                    .background(EnglishPalette.subtleFill(for: colorScheme))
                    .foregroundStyle(hasNext ? EnglishPalette.ink : EnglishPalette.mutedInk(for: colorScheme).opacity(0.45))
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(!hasNext)
                .keyboardShortcut(.rightArrow, modifiers: [.command])
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(EnglishPalette.surface)
            .overlay(alignment: .bottom) { Divider() }

            #if os(iOS)
            TabView(selection: $bindableSession.currentQuestionNumber) {
                ForEach(questions) { question in
                    singleQuestionAndAnalysisPage(
                        question: question,
                        questionIndex: questions.firstIndex(where: { $0.number == question.number }) ?? 0,
                        totalQuestions: questions.count
                    )
                    .tag(question.number)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            #else
            if let activeQuestion = questions.first(where: { $0.number == session.currentQuestionNumber }) ?? questions.first {
                singleQuestionAndAnalysisPage(
                    question: activeQuestion,
                    questionIndex: currentIdx,
                    totalQuestions: questions.count
                )
            }
            #endif
        }
        .background(EnglishPalette.canvas)
    }

    private func questionNumberPill(_ q: QuestionItem) -> some View {
        let ans = session.userAnswers[q.number] ?? ""
        let answered = !ans.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let analysisShown = session.isAnalysisVisible(for: q.number)
        let correct = AnswerEvaluator.isCorrect(userAnswer: ans, acceptedAnswers: q.acceptedAnswers)
        let isCurrent = session.currentQuestionNumber == q.number

        let bg: Color = {
            if analysisShown && answered {
                return correct ? EnglishPalette.ink : EnglishPalette.logoBrownSoft(for: colorScheme)
            }
            return answered ? EnglishPalette.ink : EnglishPalette.subtleFill(for: colorScheme)
        }()

        let fg: Color = {
            if analysisShown && answered {
                return correct ? EnglishPalette.invertedInk(for: colorScheme) : EnglishPalette.logoBrown(for: colorScheme)
            }
            return answered ? EnglishPalette.invertedInk(for: colorScheme) : EnglishPalette.ink
        }()

        return Button {
            withAnimation(.easeInOut(duration: 0.18)) {
                session.selectQuestion(q.number, in: document)
            }
        } label: {
            HStack(spacing: 2) {
                Text("\(q.number)")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                if session.flaggedQuestions.contains(q.number) {
                    Circle()
                        .fill(EnglishPalette.logoBrown(for: colorScheme))
                        .frame(width: 4.5, height: 4.5)
                }
            }
            .frame(minWidth: 30, minHeight: 26)
            .padding(.horizontal, 4)
            .background(bg)
            .foregroundStyle(fg)
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(isCurrent ? EnglishPalette.logoBrown(for: colorScheme) : Color.clear, lineWidth: 1.6)
            )
        }
        .buttonStyle(.plain)
    }

    private func singleQuestionAndAnalysisPage(
        question: QuestionItem,
        questionIndex: Int,
        totalQuestions: Int
    ) -> some View {
        let group = document.group(forQuestionNumber: question.number)
        let groupType = group?.type ?? .singleChoice
        let sharedOptions = group?.sharedOptions
        let userAnswer = session.userAnswers[question.number] ?? ""
        let showAnalysis = session.isAnalysisVisible(for: question.number)
        let evidenceParaLabel = question.evidenceSentenceIds.first.flatMap { document.paragraphLabel(containingSentenceId: $0) }

        return ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 11) {
                    HStack(alignment: .center, spacing: 8) {
                        Text("第 \(question.number) 题")
                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3.5)
                            .background(EnglishPalette.ink)
                            .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                            .clipShape(Capsule())

                        Text("\(questionIndex + 1) / \(totalQuestions)")
                            .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))

                        if let pLabel = evidenceParaLabel, showAnalysis || document.sectionBadge == "完" || document.sectionBadge == "译" {
                            Text("第 \(pLabel) 段")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                        }

                        Spacer()

                        Button {
                            session.locateEvidence(for: question, in: document)
                        } label: {
                            HStack(spacing: 3) {
                                Image(systemName: "scope")
                                    .font(.system(size: 11, weight: .bold))
                                Text("定位原文")
                                    .font(.system(size: 11.5, weight: .semibold))
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(EnglishPalette.logoBrownSoft(for: colorScheme))
                            .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                            .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)

                        let isQBookmarked = session.flaggedQuestions.contains(question.number)
                            || dataStore.isQuestionBookmarked(documentId: document.id, questionNumber: question.number)
                        Button {
                            EnglishHaptics.lightImpact()
                            dataStore.toggleQuestionBookmark(documentId: document.id, questionNumber: question.number)
                            if dataStore.isQuestionBookmarked(documentId: document.id, questionNumber: question.number) {
                                session.flaggedQuestions.insert(question.number)
                            } else {
                                session.flaggedQuestions.remove(question.number)
                            }
                            dataStore.saveInProgressExam(documentId: document.id, draft: session.currentDraftSnapshot())
                        } label: {
                            Image(systemName: isQBookmarked ? "bookmark.fill" : "bookmark")
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(
                                    isQBookmarked
                                        ? EnglishPalette.logoBrown(for: colorScheme)
                                        : EnglishPalette.mutedInk(for: colorScheme)
                                )
                        }
                        .buttonStyle(.plain)
                    }

                    if let group {
                        questionGroupInstructionHeader(group: group)
                    }

                    Text(question.prompt)
                        .font(dataStore.englishFontStyle.font(size: 15.5 + dataStore.englishFontSizeScale.delta * 0.6, weight: .semibold))
                        .lineSpacing(3.5)
                        .foregroundStyle(EnglishPalette.ink)
                        .fixedSize(horizontal: false, vertical: true)

                    questionInputControls(
                        group: group,
                        groupType: groupType,
                        sharedOptions: sharedOptions,
                        question: question,
                        userAnswer: userAnswer,
                        showAnalysis: showAnalysis
                    )

                    if !session.isSubmitted {
                        HStack {
                            Button {
                                withAnimation(.easeOut(duration: 0.18)) {
                                    session.toggleQuestionAnalysis(question, in: document)
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: showAnalysis ? "chevron.up.circle.fill" : "lightbulb.fill")
                                        .font(.system(size: 12))
                                    Text(showAnalysis ? "收起本题解析" : "查看答案与精析")
                                        .font(.system(size: 12.5, weight: .bold))
                                }
                                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                            }
                            .buttonStyle(.plain)

                            Spacer()

                            Text("左右滑动或点上方按钮翻题")
                                .font(.system(size: 11))
                                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        }
                        .padding(.top, 2)
                    }
                }
                .padding(13)
                .englishFlatCard(cornerRadius: 14)

                if showAnalysis {
                    inPlaceAnalysisCard(
                        question: question,
                        groupType: groupType,
                        userAnswer: userAnswer,
                        questionIndex: questionIndex,
                        totalQuestions: totalQuestions
                    )
                }

                if session.isSubmitted && !session.blindSpotDismissed {
                    postSubmitBlindSpotHarvestCard
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
        }
    }

    @ViewBuilder
    private func questionGroupInstructionHeader(group: QuestionGroup) -> some View {
        let badges = group.highlightedRuleBadges
        let concise = group.conciseInstructionText
        let hasText = !group.title.isEmpty || !concise.isEmpty || !badges.isEmpty

        if hasText || (group.imageFilename != nil) {
            VStack(alignment: .leading, spacing: 7) {
                if hasText {
                    VStack(alignment: .leading, spacing: 4.5) {
                        HStack(spacing: 6) {
                            Text(group.title)
                                .font(.system(size: 11.5, weight: .bold))
                                .foregroundStyle(EnglishPalette.ink)
                                .lineLimit(1)
                            Spacer(minLength: 4)
                        }

                        if !badges.isEmpty {
                            HStack(spacing: 5) {
                                ForEach(badges, id: \.self) { badge in
                                    Text(badge)
                                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2.5)
                                        .background(EnglishPalette.logoBrownSoft(for: colorScheme))
                                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                                }
                            }
                        }

                        if !concise.isEmpty && group.type != .subjective {
                            Text(concise)
                                .font(.system(size: 11.5))
                                .lineSpacing(2)
                                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                .lineLimit(3)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7.5)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(EnglishPalette.subtleFill(for: colorScheme))
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                }

                if let figName = group.imageFilename, !figName.isEmpty,
                   let swiftImg = BundledExamFigureLoader.swiftUIImage(filename: figName) {
                    Button {
                        session.zoomedFigure = ZoomableFigureItem(filename: figName)
                    } label: {
                        VStack(spacing: 5) {
                            swiftImg
                                .resizable()
                                .scaledToFit()
                                .frame(maxWidth: .infinity)
                                .frame(maxHeight: 260)
                                .padding(6)
                                .background(Color.white)
                                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .strokeBorder(EnglishPalette.border(for: colorScheme), lineWidth: 0.7)
                                )

                            HStack(spacing: 4) {
                                Image(systemName: "arrow.up.left.and.arrow.down.right")
                                    .font(.system(size: 9.5, weight: .semibold))
                                Text("题组原卷图表 / 流程图 · 轻触放大核对空位")
                                    .font(.system(size: 10.5, weight: .medium))
                            }
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    @ViewBuilder
    private func questionInputControls(
        group: QuestionGroup?,
        groupType: QuestionGroupType,
        sharedOptions: [QuestionOption]?,
        question: QuestionItem,
        userAnswer: String,
        showAnalysis: Bool
    ) -> some View {
        if group?.isYesNoNotGiven == true {
            HStack(spacing: 8) {
                ForEach(["YES", "NO", "NOT GIVEN"], id: \.self) { item in
                    compactJudgmentPill(
                        label: item,
                        question: question,
                        userAnswer: userAnswer,
                        showAnalysis: showAnalysis
                    )
                }
            }
        } else {
            switch groupType {
            case .singleChoice, .multiSelect:
                let opts = question.options ?? sharedOptions ?? []
                VStack(alignment: .leading, spacing: 7) {
                    ForEach(opts) { opt in
                        let parts = opt.splitBilingualParts
                        objectiveOptionButton(
                            key: opt.key,
                            englishText: parts.english,
                            chineseText: (showAnalysis || session.translationMode == .visible) ? parts.chinese : nil,
                            question: question,
                            userAnswer: userAnswer,
                            showAnalysis: showAnalysis
                        )
                    }
                }

            case .matching:
                let opts = sharedOptions ?? question.options ?? []
                VStack(alignment: .leading, spacing: 9) {
                    if document.sectionBadge == "选" && opts.count >= 10 {
                        bankedClozeInteractiveMatrix(
                            options: opts,
                            question: question,
                            userAnswer: userAnswer,
                            showAnalysis: showAnalysis
                        )
                    } else if let group, group.isListOfHeadingsGroup {
                        eliminativeHeadingsOverviewBar(group: group, currentQuestion: question)
                    }
                    ForEach(opts) { opt in
                        let parts = opt.splitBilingualParts
                        objectiveOptionButton(
                            key: opt.key,
                            englishText: parts.english,
                            chineseText: (showAnalysis || session.translationMode == .visible) ? parts.chinese : nil,
                            question: question,
                            userAnswer: userAnswer,
                            showAnalysis: showAnalysis
                        )
                    }
                }

            case .tfng:
                HStack(spacing: 8) {
                    ForEach(["TRUE", "FALSE", "NOT GIVEN"], id: \.self) { item in
                        compactJudgmentPill(
                            label: item,
                            question: question,
                            userAnswer: userAnswer,
                            showAnalysis: showAnalysis
                        )
                    }
                }

        case .gapFill:
            VStack(alignment: .leading, spacing: 8) {
                if let group, group.isSummaryCompletionGroup {
                    inlineSummaryCompletionParagraphCard(group: group, currentQuestionNumber: question.number)
                }
                TextField(
                    "输入答案（免自动纠错）...",
                    text: Binding(
                        get: { session.userAnswers[question.number] ?? "" },
                        set: {
                            session.userAnswers[question.number] = $0
                            dataStore.saveInProgressExam(documentId: document.id, draft: session.currentDraftSnapshot())
                        }
                    )
                )
                .textFieldStyle(.roundedBorder)
                .autocorrectionDisabled()
                #if os(iOS)
                .textInputAutocapitalization(.never)
                #endif
                .disabled(session.isSubmitted)
            }

        case .subjective:
            let draftText = session.subjectiveDrafts[question.number] ?? ""
            let enWordCount = draftText
                .split { $0.isWhitespace || $0.isNewline }
                .filter { $0.contains(where: \.isASCII) }
                .count
            let isWritingSection = document.sectionName.contains("写作") || document.sectionName.contains("Writing") || document.id.contains("writing") || document.sectionBadge == "W1" || document.sectionBadge == "W2"
            let spellingIssues: [WritingSpellingIssue] = isWritingSection ? WritingOfflineSpellChecker.check(draft: draftText) : []

            VStack(alignment: .leading, spacing: 8) {
                if document.sectionBadge == "口" {
                    ieltsSpeakingStudioPanel(questionNumber: question.number)
                }

                TextField(
                    isWritingSection
                        ? "在此撰写英文作文草稿（实时统计词数与离线拼写核查，自动同步 iCloud）..."
                        : "在此输入你的中文/英文试译草稿（选填，自动同步 iCloud），点击下方自评展开标准译文...",
                    text: Binding(
                        get: { session.subjectiveDrafts[question.number] ?? "" },
                        set: {
                            session.subjectiveDrafts[question.number] = $0
                            dataStore.saveInProgressExam(documentId: document.id, draft: session.currentDraftSnapshot())
                        }
                    ),
                    axis: .vertical
                )
                .lineLimit(3...8)
                .font(.system(size: 13.5))
                .padding(10)
                .background(EnglishPalette.subtleFill(for: colorScheme))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .disabled(session.isSubmitted)

                if isWritingSection {
                    HStack(spacing: 8) {
                        Text("当前英文词数：\(enWordCount) 词")
                            .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(enWordCount > 0 ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.mutedInk(for: colorScheme))
                        Spacer()
                        Button {
                            let qNum = question.number
                            library.pendingWritingInsertCallback = { inserted in
                                let cur = (session.subjectiveDrafts[qNum] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                                session.subjectiveDrafts[qNum] = cur.isEmpty ? inserted : "\(cur)\n\(inserted)"
                                dataStore.saveInProgressExam(documentId: document.id, draft: session.currentDraftSnapshot())
                            }
                            library.showingWritingVault = true
                        } label: {
                            HStack(spacing: 3) {
                                Image(systemName: "text.append")
                                    .font(.system(size: 10, weight: .bold))
                                Text("高分句式夹 ›")
                                    .font(.system(size: 11, weight: .bold))
                            }
                            .padding(.horizontal, 8.5)
                            .padding(.vertical, 3.5)
                            .background(EnglishPalette.logoBrownSoft(for: colorScheme))
                            .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                            .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        Text(writingWordTargetHint)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 2)

                    if !spellingIssues.isEmpty {
                        VStack(alignment: .leading, spacing: 5) {
                            HStack(spacing: 5) {
                                Image(systemName: "textformat.abc.dottedunderline")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                Text("离线拼写检测（发现 \(spellingIssues.count) 处疑似拼写笔误，轻触建议词一键修正）")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                            }
                            WordFlowLayout(horizontalSpacing: 6, verticalSpacing: 5) {
                                ForEach(spellingIssues) { issue in
                                    HStack(spacing: 4) {
                                        Text(issue.word)
                                            .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                                            .strikethrough(true, color: EnglishPalette.logoBrown(for: colorScheme))
                                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                        if let topFix = issue.suggestions.first {
                                            Button {
                                                let cur = session.subjectiveDrafts[question.number] ?? ""
                                                session.subjectiveDrafts[question.number] = WritingOfflineSpellChecker.replacingWord(issue.word, with: topFix, in: cur)
                                                dataStore.saveInProgressExam(documentId: document.id, draft: session.currentDraftSnapshot())
                                            } label: {
                                                Text("→ \(topFix)")
                                                    .font(.system(size: 11.5, weight: .bold))
                                                    .foregroundStyle(EnglishPalette.ink)
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3.5)
                                    .background(EnglishPalette.surface)
                                    .clipShape(Capsule())
                                    .overlay(
                                        Capsule().strokeBorder(EnglishPalette.border(for: colorScheme), lineWidth: 0.5)
                                    )
                                }
                            }
                        }
                        .padding(8.5)
                        .background(EnglishPalette.subtleFill(for: colorScheme))
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    }
                }

                HStack(spacing: 8) {
                    subjectiveSelfEvalButton(
                        title: "准确掌握 · 看解析",
                        storedValue: "[mastered]",
                        isSelected: userAnswer == "[mastered]",
                        question: question
                    )
                    subjectiveSelfEvalButton(
                        title: "需重点复盘 · 看解析",
                        storedValue: "[review]",
                        isSelected: userAnswer == "[review]",
                        question: question
                    )
                }
            }
            }
        }
    }

    private func compactJudgmentPill(
        label: String,
        question: QuestionItem,
        userAnswer: String,
        showAnalysis: Bool
    ) -> some View {
        let isSelected = AnswerEvaluator.normalize(userAnswer) == AnswerEvaluator.normalize(label)
        let isAccepted = question.acceptedAnswers.contains { AnswerEvaluator.normalize($0) == AnswerEvaluator.normalize(label) }

        let bg: Color = {
            if showAnalysis {
                if isAccepted { return EnglishPalette.ink }
                if isSelected { return EnglishPalette.logoBrownSoft(for: colorScheme) }
            }
            return isSelected ? EnglishPalette.ink : EnglishPalette.subtleFill(for: colorScheme).opacity(0.82)
        }()

        let fg: Color = {
            if showAnalysis {
                if isAccepted { return EnglishPalette.invertedInk(for: colorScheme) }
                if isSelected { return EnglishPalette.logoBrown(for: colorScheme) }
            }
            return isSelected ? EnglishPalette.invertedInk(for: colorScheme) : EnglishPalette.ink
        }()

        return Button {
            guard !session.isSubmitted else { return }
            withAnimation(.easeOut(duration: 0.16)) {
                session.userAnswers[question.number] = label
                dataStore.saveInProgressExam(documentId: document.id, draft: session.currentDraftSnapshot())
                if session.practiceMode == .instantStudy {
                    session.locateEvidence(for: question, in: document)
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text(label)
                    .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
                if showAnalysis {
                    if isAccepted {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 12, weight: .bold))
                    } else if isSelected {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 12, weight: .bold))
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .padding(.horizontal, 6)
            .background(bg)
            .foregroundStyle(fg)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(
                        showAnalysis && isSelected && !isAccepted
                            ? EnglishPalette.logoBrown(for: colorScheme)
                            : EnglishPalette.border(for: colorScheme),
                        lineWidth: showAnalysis && isSelected && !isAccepted ? 1.0 : 0.5
                    )
            )
        }
        .buttonStyle(.plain)
    }

    private func objectiveOptionButton(
        key: String,
        englishText: String,
        chineseText: String?,
        question: QuestionItem,
        userAnswer: String,
        showAnalysis: Bool
    ) -> some View {
        let isSelected = AnswerEvaluator.normalize(userAnswer) == AnswerEvaluator.normalize(key)
        let isAccepted = question.acceptedAnswers.contains { AnswerEvaluator.normalize($0) == AnswerEvaluator.normalize(key) }

        let bg: Color = {
            if showAnalysis {
                if isAccepted { return EnglishPalette.ink }
                if isSelected { return EnglishPalette.logoBrownSoft(for: colorScheme) }
            }
            return isSelected ? EnglishPalette.ink : EnglishPalette.subtleFill(for: colorScheme).opacity(0.75)
        }()

        let fg: Color = {
            if showAnalysis {
                if isAccepted { return EnglishPalette.invertedInk(for: colorScheme) }
                if isSelected { return EnglishPalette.logoBrown(for: colorScheme) }
            }
            return isSelected ? EnglishPalette.invertedInk(for: colorScheme) : EnglishPalette.ink
        }()

        return Button {
            guard !session.isSubmitted else { return }
            withAnimation(.easeOut(duration: 0.16)) {
                session.userAnswers[question.number] = key
                dataStore.saveInProgressExam(documentId: document.id, draft: session.currentDraftSnapshot())
                if session.practiceMode == .instantStudy {
                    session.locateEvidence(for: question, in: document)
                }
            }
        } label: {
            HStack(alignment: .top, spacing: 9) {
                Text(key)
                    .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                    .frame(minWidth: 22, minHeight: 22)
                    .background(
                        Circle()
                            .fill(
                                (isSelected || (showAnalysis && isAccepted))
                                    ? Color.white.opacity(0.18)
                                    : EnglishPalette.surface
                            )
                    )

                VStack(alignment: .leading, spacing: 4) {
                    Text(englishText)
                        .font(dataStore.englishFontStyle.font(size: 14.5 + dataStore.englishFontSizeScale.delta * 0.5, weight: (isSelected || (showAnalysis && isAccepted)) ? .semibold : .regular))
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)

                    if let zh = chineseText, !zh.isEmpty {
                        Text(zh)
                            .font(.system(size: 12.5))
                            .opacity(0.86)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                Spacer(minLength: 4)

                if showAnalysis {
                    if isAccepted {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 14, weight: .bold))
                    } else if isSelected {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 14, weight: .bold))
                    }
                }
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 9.5)
            .background(bg)
            .foregroundStyle(fg)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(
                        showAnalysis && isSelected && !isAccepted
                            ? EnglishPalette.logoBrown(for: colorScheme)
                            : EnglishPalette.border(for: colorScheme),
                        lineWidth: showAnalysis && isSelected && !isAccepted ? 1.0 : 0.5
                    )
            )
        }
        .buttonStyle(.plain)
    }

    private func subjectiveSelfEvalButton(
        title: String,
        storedValue: String,
        isSelected: Bool,
        question: QuestionItem
    ) -> some View {
        Button {
            guard !session.isSubmitted else { return }
            withAnimation(.easeOut(duration: 0.16)) {
                session.userAnswers[question.number] = storedValue
                session.revealedQuestionNumbers.insert(question.number)
                if storedValue == "[review]" {
                    session.flaggedQuestions.insert(question.number)
                }
                dataStore.saveInProgressExam(documentId: document.id, draft: session.currentDraftSnapshot())
                session.locateEvidence(for: question, in: document)
            }
        } label: {
            Text(title)
                .font(.system(size: 12.5, weight: .bold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background(
                    isSelected
                        ? (storedValue == "[mastered]" ? EnglishPalette.ink : EnglishPalette.logoBrown(for: colorScheme))
                        : EnglishPalette.subtleFill(for: colorScheme)
                )
                .foregroundStyle(
                    isSelected
                        ? (storedValue == "[mastered]" ? EnglishPalette.invertedInk(for: colorScheme) : Color.white)
                        : EnglishPalette.ink
                )
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func inPlaceAnalysisCard(
        question: QuestionItem,
        groupType: QuestionGroupType,
        userAnswer: String,
        questionIndex: Int,
        totalQuestions: Int
    ) -> some View {
        let trimmedAns = userAnswer.trimmingCharacters(in: .whitespacesAndNewlines)
        let isCorrect = AnswerEvaluator.isCorrect(userAnswer: trimmedAns, acceptedAnswers: question.acceptedAnswers)
        let questions = orderedQuestions
        let hasNext = questionIndex + 1 < totalQuestions

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                if groupType == .subjective {
                    Label("参考答案与逐句精析", systemImage: "text.quote")
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                } else {
                    Label(
                        trimmedAns.isEmpty
                            ? "标准答案：\(question.acceptedAnswers.joined(separator: " / "))"
                            : (isCorrect
                                ? "回答正确 · 答案 \(question.acceptedAnswers.joined(separator: "/"))"
                                : "答错 · 标准答案 \(question.acceptedAnswers.joined(separator: "/"))（你选 \(trimmedAns)）"),
                        systemImage: isCorrect ? "checkmark.seal.fill" : "sparkles"
                    )
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundStyle(isCorrect ? EnglishPalette.ink : EnglishPalette.logoBrown(for: colorScheme))
                }

                Spacer()

                Button {
                    session.locateEvidence(for: question, in: document)
                } label: {
                    Text("高亮原文证据")
                        .font(.system(size: 11.5, weight: .semibold))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(EnglishPalette.subtleFill(for: colorScheme))
                        .foregroundStyle(EnglishPalette.ink)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }

            if !question.paraphrases.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(question.paraphrases, id: \.questionPhrase) { pair in
                        HStack(alignment: .top, spacing: 6) {
                            Text("同义替换")
                                .font(.system(size: 10.5, weight: .bold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(EnglishPalette.logoBrownSoft(for: colorScheme))
                                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                .clipShape(RoundedRectangle(cornerRadius: 4))
                            Text("\(pair.questionPhrase) ↔ \(pair.passagePhrase)")
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(EnglishPalette.ink)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }

            Divider()

            if groupType == .subjective && document.sectionBadge != "口" {
                writingAndTranslationCritiqueBlock(question: question)
            }

            Text(question.explanation)
                .font(.system(size: 14))
                .lineSpacing(4.5)
                .foregroundStyle(EnglishPalette.ink.opacity(0.9))
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)

            HStack(spacing: 10) {
                if hasNext {
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            session.selectQuestion(questions[questionIndex + 1].number, in: document)
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Text("继续下一题（第 \(questions[questionIndex + 1].number) 题）")
                            Image(systemName: "arrow.right")
                        }
                        .font(.system(size: 13, weight: .bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9.5)
                        .background(EnglishPalette.subtleFill(for: colorScheme))
                        .foregroundStyle(EnglishPalette.ink)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(EnglishPressButtonStyle())
                } else if !session.isSubmitted {
                    Button {
                        submitExam()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "checkmark.circle.fill")
                            Text("完成本篇并保存刷题记录")
                        }
                        .font(.system(size: 13, weight: .bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9.5)
                        .background(EnglishPalette.ink)
                        .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(EnglishPressButtonStyle())
                } else if let nextDoc = library.nextSiblingSection(after: document) {
                    Button {
                        session.audioPlayer.stop()
                        library.activeExamDocument = nextDoc
                    } label: {
                        HStack(spacing: 5) {
                            Text("连刷下一篇（\(nextDoc.sectionName)）")
                            Image(systemName: "arrow.right.circle.fill")
                        }
                        .font(.system(size: 13, weight: .bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9.5)
                        .background(EnglishPalette.ink)
                        .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(EnglishPressButtonStyle())
                }
            }
            .padding(.top, 4)
        }
        .padding(13)
        .englishFlatCard(cornerRadius: 14, highlightBorder: true)
    }

    // MARK: - Enriched Multi-Dimension Word Lookup Popover (Item 11)
    private func wordLookupPopover(entry: WordLookupEntry, sentence: ArticleSentence) -> some View {
        let fullSyl = SyllabusLexiconService.shared.fullEntry(forLemma: entry.lemma)
        let alreadyCollected = dataStore.isLemmaInNotebook(entry.lemma)

        return ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(entry.lemma)
                        .font(dataStore.englishFontStyle.font(size: 21, weight: .bold))
                        .foregroundStyle(EnglishPalette.ink)
                    if !entry.phonetic.isEmpty {
                        Text(entry.phonetic)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Button {
                        SpeechService.shared.speak(entry.lemma, accent: dataStore.pronunciationAccent)
                    } label: {
                        Image(systemName: "speaker.wave.2.fill")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(EnglishPalette.ink)
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    if let hydrated = dataStore.fullWordForLemma(entry.lemma) {
                        Button {
                            session.clearWordSelection()
                            session.inspectingFullWordDetail = hydrated
                        } label: {
                            Text("完整详解 ›")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                        }
                        .buttonStyle(.plain)
                    }
                }

                // Core Deduplicated Meaning
                Text(fullSyl?.briefDefinition ?? entry.definition)
                    .font(.system(size: 15, weight: .semibold))
                    .lineSpacing(2.5)
                    .foregroundStyle(EnglishPalette.ink)
                    .fixedSize(horizontal: false, vertical: true)

                if let phraseHit = entry.matchedPhrase {
                    let phraseSaved = dataStore.isLemmaInNotebook(phraseHit.phrase)
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) {
                            Text("语境短语")
                                .font(.system(size: 10, weight: .bold))
                                .padding(.horizontal, 5.5)
                                .padding(.vertical, 1.5)
                                .background(EnglishPalette.logoBrownSoft(for: colorScheme))
                                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                .clipShape(RoundedRectangle(cornerRadius: 4))
                            Text(phraseHit.phrase)
                                .font(dataStore.englishFontStyle.font(size: 14.5, weight: .bold))
                                .foregroundStyle(EnglishPalette.ink)
                            Spacer()
                            Button {
                                SpeechService.shared.speak(phraseHit.phrase, accent: dataStore.pronunciationAccent)
                            } label: {
                                Image(systemName: "speaker.wave.2")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                            }
                            .buttonStyle(.plain)
                            Button {
                                let phEntry = WordLookupEntry(
                                    surface: phraseHit.phrase,
                                    lemma: phraseHit.phrase,
                                    phonetic: phraseHit.phonetic,
                                    definition: phraseHit.definition
                                )
                                saveWord(entry: phEntry, sentence: sentence)
                            } label: {
                                Text(phraseSaved ? "已收短语" : "+ 收短语")
                                    .font(.system(size: 10.5, weight: .bold))
                                    .padding(.horizontal, 7.5)
                                    .padding(.vertical, 2.5)
                                    .background(phraseSaved ? EnglishPalette.subtleFill(for: colorScheme) : EnglishPalette.ink)
                                    .foregroundStyle(phraseSaved ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.invertedInk(for: colorScheme))
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                        Text(phraseHit.definition)
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(EnglishPalette.ink.opacity(0.9))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(9)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(EnglishPalette.subtleFill(for: colorScheme))
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                }

                if let note = fullSyl?.examNote, !note.isEmpty {
                    Text(note)
                        .font(.system(size: 11.5))
                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                        .fixedSize(horizontal: false, vertical: true)
                }

                // Rich Syllabus Multi-Dimension Breakdown right inside the Popover!
                if let full = fullSyl {
                    Divider()

                    VStack(alignment: .leading, spacing: 6) {
                        if !full.etymology.isEmpty {
                            popoverMiniRow(label: "词根", content: full.etymology)
                        }
                        if !full.derivatives.isEmpty {
                            let derivText = full.derivatives.prefix(3).map { "\($0.word) (\($0.meaning))" }.joined(separator: "；")
                            popoverMiniRow(label: "派生", content: derivText)
                        }
                        if !full.synonyms.isEmpty {
                            let synText = full.synonyms.prefix(3).map(\.word).joined(separator: " / ")
                            popoverMiniRow(label: "近义", content: synText)
                        }
                        if !full.collocations.isEmpty {
                            let colText = full.collocations.prefix(2).map { "\($0.word) \($0.meaning)" }.joined(separator: " · ")
                            popoverMiniRow(label: "搭配", content: colText)
                        }
                    }
                }

                Divider()

                let sentAlreadySaved = dataStore.isSentenceSaved(documentId: document.id, sentenceId: sentence.id)
                let curHighlight = dataStore.sentenceHighlightTone(documentId: document.id, sentenceId: sentence.id)
                let grammarHits = GrammarPatternDetector.detect(in: sentence.text)

                VStack(alignment: .leading, spacing: 7) {
                    Text(sentence.text.replacingOccurrences(of: "\n", with: " "))
                        .font(dataStore.englishFontStyle.font(size: 12.5, weight: .regular))
                        .foregroundStyle(.secondary)
                        .lineLimit(3)

                    // Sentence-Level Audio Point-Reading & AB Loop (when Listening audio is loaded)
                    if session.audioPlayer.isAvailable, sentence.audioStart != nil {
                        HStack(spacing: 6) {
                            Button {
                                session.audioPlayer.playSentence(sentence, theoreticalMax: document.theoreticalAudioDuration, enableLoop: false)
                            } label: {
                                Label("单句点读", systemImage: "play.fill")
                                    .font(.system(size: 11, weight: .bold))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(EnglishPalette.ink)
                                    .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)

                            let isLoopingThis = session.audioPlayer.abLoopSentenceId == sentence.id
                            Button {
                                if isLoopingThis {
                                    session.audioPlayer.clearABLoop()
                                } else {
                                    session.audioPlayer.playSentence(sentence, theoreticalMax: document.theoreticalAudioDuration, enableLoop: true)
                                }
                            } label: {
                                Label(isLoopingThis ? "停止AB循环" : "AB复读本句", systemImage: "repeat")
                                    .font(.system(size: 11, weight: .bold))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(isLoopingThis ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.logoBrownSoft(for: colorScheme))
                                    .foregroundStyle(isLoopingThis ? Color.white : EnglishPalette.logoBrown(for: colorScheme))
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    // 3-Tone Sentence Highlighter & Inline Margin Note
                    HStack(spacing: 5) {
                        ForEach([(1, "定位棕"), (2, "转折灰"), (3, "下划线"), (0, "清除")], id: \.0) { tone, lbl in
                            let active = (curHighlight == tone && tone > 0)
                            Button {
                                dataStore.setSentenceHighlightTone(documentId: document.id, sentenceId: sentence.id, tone: tone)
                            } label: {
                                Text(lbl)
                                    .font(.system(size: 10.5, weight: active ? .bold : .medium))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3.5)
                                    .background(active ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.subtleFill(for: colorScheme))
                                    .foregroundStyle(active ? Color.white : EnglishPalette.ink)
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    HStack(spacing: 6) {
                        TextField(
                            "添加本句随手批注...",
                            text: Binding(
                                get: { session.marginNoteDraft },
                                set: {
                                    session.marginNoteDraft = $0
                                    dataStore.setSentenceMarginNote(documentId: document.id, sentenceId: sentence.id, note: $0)
                                }
                            )
                        )
                        .textFieldStyle(.plain)
                        .font(.system(size: 11.5))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(EnglishPalette.subtleFill(for: colorScheme))
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    }

                    if !grammarHits.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 5) {
                                ForEach(grammarHits) { gh in
                                    Button {
                                        if let found = library.grammarTopic(forId: gh.topicId) {
                                            session.clearWordSelection()
                                            library.quickInspectingGrammarTopic = found.topic
                                        }
                                    } label: {
                                        Text("\(gh.code) \(gh.shortLabel) ›")
                                            .font(.system(size: 10.5, weight: .bold))
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 3)
                                            .background(EnglishPalette.logoBrownSoft(for: colorScheme))
                                            .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                            .clipShape(Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }

                    let popClauseKey = "pop_\(document.id)_\(sentence.id)"
                    HStack(spacing: 12) {
                        Button {
                            EnglishHaptics.lightImpact()
                            let added = dataStore.toggleSavedSentence(
                                documentId: document.id,
                                sourceTitle: "\(document.sessionLabel) · \(document.sectionName)",
                                sentenceId: sentence.id,
                                englishText: sentence.text,
                                chineseTranslation: session.selectedWordParagraphTranslation
                            )
                            showToast(added ? "已收入真题长难句本" : "已从长难句本移除")
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: sentAlreadySaved ? "quote.bubble.fill" : "quote.bubble")
                                    .font(.system(size: 11))
                                Text(sentAlreadySaved ? "已收长难句" : "收藏长难句")
                                    .font(.system(size: 11.5, weight: .semibold))
                            }
                            .foregroundStyle(sentAlreadySaved ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.mutedInk(for: colorScheme))
                        }
                        .buttonStyle(.plain)

                        if sentence.text.split(separator: " ").count >= 14 {
                            Button {
                                withAnimation(.easeOut(duration: 0.15)) {
                                    library.toggleClauseTree(sentenceKey: popClauseKey)
                                }
                            } label: {
                                HStack(spacing: 3) {
                                    Image(systemName: "point.3.connected.trianglepath.dotted")
                                        .font(.system(size: 10.5, weight: .bold))
                                    Text(library.expandedClauseSentenceIds.contains(popClauseKey) ? "收起拆解" : "主干拆解")
                                        .font(.system(size: 11.5, weight: .bold))
                                }
                                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    if library.expandedClauseSentenceIds.contains(popClauseKey) {
                        SentenceClauseTreeView(sentenceText: sentence.text)
                    }
                }

                HStack(spacing: 8) {
                    if alreadyCollected {
                        Button {
                            EnglishHaptics.lightImpact()
                            dataStore.removeWordFromNotebook(lemma: entry.lemma)
                            session.clearWordSelection()
                        } label: {
                            Label("移出生词本", systemImage: "bookmark.slash")
                                .font(.system(size: 13, weight: .semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                                .background(EnglishPalette.subtleFill(for: colorScheme))
                                .foregroundStyle(EnglishPalette.ink)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                        .buttonStyle(EnglishPressButtonStyle())

                        Button {
                            saveWord(entry: entry, sentence: sentence)
                        } label: {
                            Text("追加本句")
                                .font(.system(size: 13, weight: .bold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 9)
                                .background(EnglishPalette.logoBrownSoft(for: colorScheme))
                                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                        .buttonStyle(EnglishPressButtonStyle())
                    } else {
                        Button {
                            saveWord(entry: entry, sentence: sentence)
                        } label: {
                            Label("收入真题生词本", systemImage: "bookmark.fill")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9.5)
                                .background(EnglishPalette.ink)
                                .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                        .buttonStyle(EnglishPressButtonStyle())
                    }
                }
            }
            .padding(15)
        }
        .frame(width: 326)
        .frame(maxHeight: 390)
    }

    private func popoverMiniRow(label: String, content: String) -> some View {
        HStack(alignment: .top, spacing: 7) {
            Text(label)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                .frame(width: 26, alignment: .leading)
            Text(content)
                .font(.system(size: 12))
                .lineSpacing(2)
                .foregroundStyle(EnglishPalette.ink.opacity(0.9))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Submission & Scoring
    private var gradedScore: (correct: Int, total: Int) {
        let questions = orderedQuestions
        let correct = questions.filter {
            AnswerEvaluator.isCorrect(userAnswer: session.userAnswers[$0.number] ?? "", acceptedAnswers: $0.acceptedAnswers)
        }.count
        return (correct, questions.count)
    }

    private func submitExam() {
        session.timerActive = false
        session.isSubmitted = true
        session.translationMode = .visible
        let score = gradedScore
        let record = AttemptRecord(
            documentId: document.id,
            documentTitle: "\(String(document.year)) · \(document.sectionName) (\(document.title))",
            sourceRaw: document.sourceType.badgeTitle,
            elapsedSeconds: max(1, session.elapsedSeconds),
            correctCount: score.correct,
            totalCount: score.total,
            answers: session.userAnswers
        )
        dataStore.recordAttempt(record)

        if let currentQ = orderedQuestions.first(where: { $0.number == session.currentQuestionNumber }) {
            session.locateEvidence(for: currentQ, in: document)
        }
    }

    private func saveWord(entry: WordLookupEntry, sentence: ArticleSentence) {
        EnglishHaptics.successNotification()
        let saved = dataStore.captureWord(
            entry: entry,
            sourceTitle: "\(document.sessionLabel) · \(document.sectionName)",
            sentence: sentence,
            paragraphTranslation: session.selectedWordParagraphTranslation
        )
        session.clearWordSelection()

        withAnimation {
            session.savedWordToast = "已标记并收入生词本：\(saved.lemma)"
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
            withAnimation { session.savedWordToast = nil }
        }
    }

    private var writingWordTargetHint: String {
        if document.sourceType == .ielts { return document.sectionBadge == "W1" ? "不少于 150 词（建议 160–190 词）" : "不少于 250 词（建议 260–290 词）" }
        if document.sourceType == .cet4 { return "120–180 词" }
        if document.sourceType == .cet6 { return "150–200 词" }
        if document.sectionName.contains("Part A") { return "约 100 词（90–120 词佳）" }
        if document.sourceType == .kaoyan2 { return "约 150 词（150–180 词佳）" }
        return "160–200 词"
    }

    private func showToast(_ text: String) {
        withAnimation {
            session.savedWordToast = text
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
            withAnimation { session.savedWordToast = nil }
        }
    }

    private var readerTypographyPopover: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("英语字体与字号排版")
                        .font(.system(size: 14.5, weight: .bold))
                        .foregroundStyle(EnglishPalette.ink)
                    Spacer()
                    Text("\(dataStore.englishFontStyle.displayName) · \(dataStore.englishFontSizeScale.pointPreview)")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                }

                // 4-Step Font Size Scale Picker
                HStack(spacing: 6) {
                    ForEach(EnglishFontSizeScale.allCases) { scale in
                        let active = dataStore.englishFontSizeScale == scale
                        Button {
                            EnglishHaptics.lightImpact()
                            withAnimation(.easeOut(duration: 0.14)) {
                                dataStore.updatePreferences(fontSizeScale: scale)
                            }
                        } label: {
                            VStack(spacing: 1.5) {
                                Text(scale.label)
                                    .font(.system(size: 12.5, weight: active ? .bold : .medium))
                                Text(scale.pointPreview)
                                    .font(.system(size: 10, design: .monospaced))
                                    .opacity(0.75)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6.5)
                            .background(active ? EnglishPalette.ink : EnglishPalette.subtleFill(for: colorScheme))
                            .foregroundStyle(active ? EnglishPalette.invertedInk(for: colorScheme) : EnglishPalette.ink)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }

                Divider()

                // 8 Built-in English Typefaces List
                VStack(spacing: 6) {
                    ForEach(EnglishFontStyle.allCases) { style in
                        let selected = dataStore.englishFontStyle == style
                        Button {
                            EnglishHaptics.lightImpact()
                            withAnimation(.easeOut(duration: 0.14)) {
                                dataStore.updatePreferences(fontStyle: style)
                                session.useSerifTypography = style.isSerifFamily
                            }
                        } label: {
                            HStack(spacing: 10) {
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(style.displayName)
                                            .font(style.font(size: 15, weight: .bold))
                                        Text(style.shortTag)
                                            .font(.system(size: 10, weight: .bold))
                                            .padding(.horizontal, 5.5)
                                            .padding(.vertical, 1.5)
                                            .background(
                                                selected
                                                    ? Color.white.opacity(0.18)
                                                    : EnglishPalette.logoBrownSoft(for: colorScheme)
                                            )
                                            .foregroundStyle(
                                                selected
                                                    ? EnglishPalette.invertedInk(for: colorScheme)
                                                    : EnglishPalette.logoBrown(for: colorScheme)
                                            )
                                            .clipShape(Capsule())
                                    }
                                    Text(style.subtitle)
                                        .font(.system(size: 11))
                                        .opacity(0.78)
                                        .lineLimit(1)
                                }
                                Spacer()
                                if selected {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.system(size: 14, weight: .bold))
                                }
                            }
                            .padding(.horizontal, 11)
                            .padding(.vertical, 8.5)
                            .background(selected ? EnglishPalette.ink : EnglishPalette.subtleFill(for: colorScheme))
                            .foregroundStyle(selected ? EnglishPalette.invertedInk(for: colorScheme) : EnglishPalette.ink)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(14)
        }
        .frame(width: 336)
        .frame(maxHeight: 440)
    }


    // MARK: - v1.1.0 Helper Views (Banked Cloze Matrix, Matching Badges, Speaking Studio, Writing Critique & Keyboard Shortcuts)

    private func matchedQuestionBadges(forParagraphLabel label: String) -> String {
        let up = label.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard up.count <= 2, up.first?.isLetter == true else { return "" }
        var matchedNums: [Int] = []
        for g in document.questionGroups where g.type == .matching && document.sectionBadge != "选" {
            for q in g.questions {
                let picked = (session.userAnswers[q.number] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                if picked == up {
                    matchedNums.append(q.number)
                }
            }
        }
        guard !matchedNums.isEmpty else { return "" }
        return matchedNums.map { "Q\($0)" }.joined(separator: "·")
    }

    @ViewBuilder
    private func bankedClozeInteractiveMatrix(
        options: [QuestionOption],
        question: QuestionItem,
        userAnswer: String,
        showAnalysis: Bool
    ) -> some View {
        let usedMap: [String: Int] = {
            var m: [String: Int] = [:]
            for (qn, val) in session.userAnswers {
                let k = val.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                if !k.isEmpty { m[k] = qn }
            }
            return m
        }()

        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text("十五选十词库消去板（点词填入当前空 · 点右上角标词性）")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                Spacer()
            }

            LazyVGrid(
                columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)],
                spacing: 6
            ) {
                ForEach(options) { opt in
                    let wordOnly = opt.splitBilingualParts.english
                    let assignedQ = usedMap[opt.key.uppercased()]
                    let isCurrentPick = AnswerEvaluator.normalize(userAnswer) == AnswerEvaluator.normalize(opt.key)
                    let isUsedElsewhere = (assignedQ != nil && assignedQ != question.number)
                    let posTag = session.wordBankPOSTags[opt.key] ?? ""

                    HStack(spacing: 4) {
                        Button {
                            guard !session.isSubmitted else { return }
                            withAnimation(.easeOut(duration: 0.14)) {
                                session.userAnswers[question.number] = opt.key
                                dataStore.saveInProgressExam(documentId: document.id, draft: session.currentDraftSnapshot())
                            }
                        } label: {
                            HStack(spacing: 3) {
                                Text(opt.key)
                                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                    .foregroundStyle(isCurrentPick ? EnglishPalette.invertedInk(for: colorScheme) : EnglishPalette.logoBrown(for: colorScheme))
                                Text(wordOnly)
                                    .font(dataStore.englishFontStyle.font(size: 12.5, weight: isCurrentPick ? .bold : .regular))
                                    .strikethrough(isUsedElsewhere, color: EnglishPalette.logoBrown(for: colorScheme))
                                    .foregroundStyle(
                                        isCurrentPick
                                            ? EnglishPalette.invertedInk(for: colorScheme)
                                            : (isUsedElsewhere ? EnglishPalette.mutedInk(for: colorScheme).opacity(0.6) : EnglishPalette.ink)
                                    )
                                    .lineLimit(1)
                                if let aq = assignedQ {
                                    Text("Q\(aq)")
                                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                                        .foregroundStyle(isCurrentPick ? EnglishPalette.invertedInk(for: colorScheme) : EnglishPalette.logoBrown(for: colorScheme))
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .buttonStyle(.plain)

                        Button {
                            session.cycleWordBankPOS(forKey: opt.key)
                            dataStore.saveInProgressExam(documentId: document.id, draft: session.currentDraftSnapshot())
                        } label: {
                            Text(posTag.isEmpty ? "词性" : posTag)
                                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                .padding(.horizontal, 4.5)
                                .padding(.vertical, 2)
                                .background(posTag.isEmpty ? EnglishPalette.surface : EnglishPalette.logoBrownSoft(for: colorScheme))
                                .foregroundStyle(posTag.isEmpty ? EnglishPalette.mutedInk(for: colorScheme) : EnglishPalette.logoBrown(for: colorScheme))
                                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 6.5)
                    .padding(.vertical, 6)
                    .background(isCurrentPick ? EnglishPalette.ink : EnglishPalette.subtleFill(for: colorScheme))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
            }
        }
        .padding(10)
        .background(EnglishPalette.surface)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(EnglishPalette.border(for: colorScheme), lineWidth: 0.6)
        )
    }

    @ViewBuilder
    private func ieltsSpeakingStudioPanel(questionNumber: Int) -> some View {
        let key = "\(document.id)_q\(questionNumber)"
        let sp = session.speakingStudio

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "mic.circle.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                Text(questionNumber == 2 ? "Part 2 话题卡模考舱（1m 准备 + 2m 录音自测）" : "口语本地录音自测舱")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(EnglishPalette.ink)
                Spacer()
                switch sp.phase {
                case .idle:
                    Text("未录音")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                case .preparing(let rem):
                    Text("准备倒计时 \(formatSeconds(rem))")
                        .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                case .recording(let el):
                    Text("正在录音 \(formatSeconds(el)) / 02:00")
                        .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                case .recorded(let dur):
                    Text("已录 \(dur)s")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(EnglishPalette.ink)
                }
            }

            HStack(spacing: 8) {
                if questionNumber == 2 {
                    Button {
                        sp.syncKey(key)
                        sp.startOneMinutePrep()
                    } label: {
                        Label("1分钟准备", systemImage: "timer")
                            .font(.system(size: 11.5, weight: .semibold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(EnglishPalette.subtleFill(for: colorScheme))
                            .foregroundStyle(EnglishPalette.ink)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }

                if case .recording = sp.phase {
                    Button {
                        sp.finishRecording()
                    } label: {
                        Label("结束录音", systemImage: "stop.fill")
                            .font(.system(size: 11.5, weight: .bold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(EnglishPalette.logoBrown(for: colorScheme))
                            .foregroundStyle(Color.white)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                } else {
                    Button {
                        sp.syncKey(key)
                        sp.startRecording(for: key)
                    } label: {
                        Label("开始录音", systemImage: "mic.fill")
                            .font(.system(size: 11.5, weight: .bold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(EnglishPalette.ink)
                            .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }

                if case .recorded = sp.phase {
                    Button {
                        sp.togglePlayback(for: key)
                    } label: {
                        Label(sp.isPlayingBack ? "停止回放" : "回放录音", systemImage: sp.isPlayingBack ? "stop.circle" : "play.circle.fill")
                            .font(.system(size: 11.5, weight: .bold))
                            .padding(.horizontal, 11)
                            .padding(.vertical, 7)
                            .background(EnglishPalette.logoBrownSoft(for: colorScheme))
                            .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)

                    Button {
                        sp.runOfflineASRDiagnostics(for: key, accent: dataStore.pronunciationAccent)
                    } label: {
                        HStack(spacing: 4) {
                            if sp.isTranscribing {
                                ProgressView().controlSize(.mini)
                            } else {
                                Image(systemName: "waveform.badge.magnifyingglass")
                                    .font(.system(size: 11, weight: .bold))
                            }
                            Text(sp.isTranscribing ? "转写中..." : "离线语速诊断")
                                .font(.system(size: 11.5, weight: .bold))
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background(EnglishPalette.subtleFill(for: colorScheme))
                        .foregroundStyle(EnglishPalette.ink)
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(sp.isTranscribing)
                }
            }

            if let diag = sp.diagnostics {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        Text("\(diag.wpm) WPM")
                            .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(EnglishPalette.ink)
                            .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                            .clipShape(Capsule())
                        Text(diag.fluencyBadge)
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                            .lineLimit(1)
                    }
                    Text("\(diag.fillerSummary) · 词汇不重复率 \(diag.uniqueLexicalPct)%（共 \(diag.wordCount) 词）")
                        .font(.system(size: 11))
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                    if !diag.transcript.isEmpty {
                        Text("识别文本：\(diag.transcript)")
                            .font(dataStore.englishFontStyle.font(size: 12.5, weight: .regular))
                            .foregroundStyle(EnglishPalette.ink.opacity(0.88))
                            .lineLimit(4)
                            .textSelection(.enabled)
                    }
                }
                .padding(8.5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(EnglishPalette.subtleFill(for: colorScheme))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }

            if let msg = sp.statusToast {
                Text(msg)
                    .font(.system(size: 11))
                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
            }
        }
        .padding(10)
        .background(EnglishPalette.surface)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(EnglishPalette.border(for: colorScheme), lineWidth: 0.6)
        )
        .onAppear {
            sp.syncKey(key)
        }
    }

    @ViewBuilder
    private func writingAndTranslationCritiqueBlock(question: QuestionItem) -> some View {
        let draft = (session.subjectiveDrafts[question.number] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let eval = WritingKeyPhraseEvaluator.evaluate(draft: draft, explanation: question.explanation)
        let cacheKey = "\(document.id)_q\(question.number)"

        VStack(alignment: .leading, spacing: 9) {
            if !draft.isEmpty && eval.totalTracked > 0 {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("离线采分核心词组核验 · 命中 \(eval.hitPhrases.count)/\(eval.totalTracked) (\(eval.coveragePercentage)%)")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                        Spacer()
                    }
                    WordFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                        ForEach(eval.hitPhrases, id: \.self) { hp in
                            Text("✓ \(hp)")
                                .font(.system(size: 11, weight: .bold))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(EnglishPalette.ink)
                                .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                                .clipShape(Capsule())
                        }
                        ForEach(eval.missedPhrases.prefix(6), id: \.self) { mp in
                            Text("+ \(mp)")
                                .font(.system(size: 11, weight: .medium))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(EnglishPalette.subtleFill(for: colorScheme))
                                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                .clipShape(Capsule())
                        }
                    }
                }
                .padding(10)
                .background(EnglishPalette.subtleFill(for: colorScheme))
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            }

            HStack {
                Button {
                    let promptJoined = document.paragraphs.flatMap(\.sentences).map(\.text).joined(separator: "\n")
                    Task {
                        await session.aiCritique.requestCritique(
                            cacheKey: cacheKey,
                            examTitle: "\(document.sessionLabel) · \(document.sectionName)",
                            promptText: promptJoined,
                            userDraft: draft,
                            referenceText: question.explanation
                        )
                    }
                } label: {
                    HStack(spacing: 5) {
                        if session.aiCritique.isRequesting {
                            ProgressView().controlSize(.mini)
                        } else {
                            Image(systemName: "wand.and.stars")
                                .font(.system(size: 11.5, weight: .bold))
                        }
                        Text(session.aiCritique.isRequesting ? "正在执行四维阅卷精批..." : "AI 四维阅卷精批（本地 Ollama / 自定义 API）")
                            .font(.system(size: 11.5, weight: .bold))
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6.5)
                    .background(EnglishPalette.logoBrownSoft(for: colorScheme))
                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(session.aiCritique.isRequesting)

                Spacer()
            }

            if let err = session.aiCritique.errorMessage {
                Text(err)
                    .font(.system(size: 11.5))
                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
            }

            if let critique = session.aiCritique.critiqueByDocQuestion[cacheKey], !critique.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    Text("【AI 四维阅卷诊断与升格建议】")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                    Text(critique)
                        .font(.system(size: 13))
                        .lineSpacing(4)
                        .foregroundStyle(EnglishPalette.ink)
                        .textSelection(.enabled)
                }
                .padding(10)
                .background(EnglishPalette.subtleFill(for: colorScheme))
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            }

            let essayBlocks = ModelEssayStructureParser.parseBlocks(from: question.explanation)
            if !essayBlocks.isEmpty {
                VStack(alignment: .leading, spacing: 7) {
                    HStack(spacing: 5) {
                        Image(systemName: "list.bullet.indent")
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                        Text("高分范文四段式论证结构与衔接词拆解")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                    }
                    ForEach(essayBlocks) { blk in
                        VStack(alignment: .leading, spacing: 4.5) {
                            HStack(spacing: 6) {
                                Text(blk.stageBadge)
                                    .font(.system(size: 10.5, weight: .bold))
                                    .padding(.horizontal, 6.5)
                                    .padding(.vertical, 2)
                                    .background(EnglishPalette.ink)
                                    .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                                    .clipShape(RoundedRectangle(cornerRadius: 4.5, style: .continuous))
                                Text(blk.roleSummary)
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                    .lineLimit(1)
                                Spacer()
                                Button {
                                    SpeechService.shared.speak(blk.englishParagraph, accent: dataStore.pronunciationAccent)
                                } label: {
                                    Image(systemName: "speaker.wave.2")
                                        .font(.system(size: 11))
                                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                }
                                .buttonStyle(.plain)
                            }
                            Text(blk.englishParagraph)
                                .font(dataStore.englishFontStyle.font(size: 13.5, weight: .regular))
                                .lineSpacing(3.5)
                                .foregroundStyle(EnglishPalette.ink)
                                .textSelection(.enabled)
                            if !blk.connectors.isEmpty {
                                HStack(spacing: 5) {
                                    Text("逻辑衔接：")
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                    ForEach(blk.connectors, id: \.self) { conn in
                                        Text(conn)
                                            .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 1.5)
                                            .background(EnglishPalette.logoBrownSoft(for: colorScheme))
                                            .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                            .clipShape(Capsule())
                                    }
                                }
                            }
                        }
                        .padding(9)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(EnglishPalette.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 8.5, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                                .strokeBorder(EnglishPalette.border(for: colorScheme), lineWidth: 0.5)
                        )
                    }
                }
                .padding(10)
                .background(EnglishPalette.subtleFill(for: colorScheme))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
    }

    @ViewBuilder
    private var keyboardShortcutBridgeButtons: some View {
        let qs = orderedQuestions
        let curIdx = qs.firstIndex(where: { $0.number == session.currentQuestionNumber }) ?? 0
        let activeQ = qs.indices.contains(curIdx) ? qs[curIdx] : nil
        let activeGroup = activeQ.flatMap { document.group(forQuestionNumber: $0.number) }
        let isTypingQuestion = (activeGroup?.type == .gapFill || activeGroup?.type == .subjective)

        ZStack {
            // Cmd + T: Cycle bilingual translation mode
            Button("") {
                session.translationMode = session.translationMode.nextMode
            }
            .keyboardShortcut("t", modifiers: [.command])

            // Cmd + E: Reveal/Hide current question explanation
            Button("") {
                if let q = activeQ {
                    session.toggleQuestionAnalysis(q, in: document)
                }
            }
            .keyboardShortcut("e", modifiers: [.command])

            // Cmd + M: Toggle Clean Retake Mode
            Button("") {
                session.cleanRetakeMode.toggle()
            }
            .keyboardShortcut("m", modifiers: [.command])

            if !isTypingQuestion {
                // [ and ] for fast Prev / Next question navigation without holding Command
                Button("") {
                    if curIdx > 0 {
                        session.selectQuestion(qs[curIdx - 1].number, in: document)
                    }
                }
                .keyboardShortcut("[", modifiers: [])

                Button("") {
                    if curIdx + 1 < qs.count {
                        session.selectQuestion(qs[curIdx + 1].number, in: document)
                    }
                }
                .keyboardShortcut("]", modifiers: [])

                // Space toggles listening audio when available
                if session.audioPlayer.isAvailable {
                    Button("") {
                        session.audioPlayer.togglePlayPause()
                    }
                    .keyboardShortcut(.space, modifiers: [])
                }

                // 1/2/3/4 -> Select A/B/C/D; T/F/N -> Select TRUE(YES) / FALSE(NO) / NOT GIVEN
                if !session.isSubmitted, let q = activeQ {
                    ForEach(Array(["A", "B", "C", "D"].enumerated()), id: \.offset) { idx, letter in
                        Button("") {
                            let opts = q.options ?? activeGroup?.sharedOptions ?? []
                            if opts.contains(where: { $0.key.uppercased() == letter }) {
                                session.userAnswers[q.number] = letter
                                dataStore.saveInProgressExam(documentId: document.id, draft: session.currentDraftSnapshot())
                            }
                        }
                        .keyboardShortcut(KeyEquivalent(Character("\(idx + 1)")), modifiers: [])
                    }

                    Button("") {
                        if activeGroup?.isYesNoNotGiven == true {
                            session.userAnswers[q.number] = "YES"
                        } else if activeGroup?.type == .tfng {
                            session.userAnswers[q.number] = "TRUE"
                        }
                        dataStore.saveInProgressExam(documentId: document.id, draft: session.currentDraftSnapshot())
                    }
                    .keyboardShortcut("t", modifiers: [])

                    Button("") {
                        if activeGroup?.isYesNoNotGiven == true {
                            session.userAnswers[q.number] = "NO"
                        } else if activeGroup?.type == .tfng {
                            session.userAnswers[q.number] = "FALSE"
                        }
                        dataStore.saveInProgressExam(documentId: document.id, draft: session.currentDraftSnapshot())
                    }
                    .keyboardShortcut("f", modifiers: [])

                    Button("") {
                        if activeGroup?.isYesNoNotGiven == true || activeGroup?.type == .tfng {
                            session.userAnswers[q.number] = "NOT GIVEN"
                            dataStore.saveInProgressExam(documentId: document.id, draft: session.currentDraftSnapshot())
                        }
                    }
                    .keyboardShortcut("n", modifiers: [])
                }
            }
        }
        .frame(width: 0, height: 0)
        .opacity(0)
        .allowsHitTesting(false)
    }

    private func formatSeconds(_ total: Int) -> String {
        String(format: "%02d:%02d", total / 60, total % 60)
    }

    // MARK: - v1.3.0 Answer Sheet Matrix, Dual-Mode Listening Note/Option Sheet, Headings/Summary & Blind-Spot Harvester

    private var answerSheetMatrixPopover: some View {
        let qs = orderedQuestions
        let answeredCount = qs.filter {
            !(session.userAnswers[$0.number] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || !(session.subjectiveDrafts[$0.number] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }.count
        let flaggedCount = session.flaggedQuestions.count

        return VStack(alignment: .leading, spacing: 11) {
            HStack {
                Text("本篇答题卡总览")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(EnglishPalette.ink)
                Spacer()
                Text("已答 \(answeredCount)/\(qs.count) · 标记 \(flaggedCount)")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 5), spacing: 6) {
                ForEach(qs) { q in
                    let ans = (session.userAnswers[q.number] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    let hasDraft = !(session.subjectiveDrafts[q.number] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    let done = !ans.isEmpty || hasDraft
                    let isCur = session.currentQuestionNumber == q.number
                    let isFlagged = session.flaggedQuestions.contains(q.number)
                    let showAn = session.isAnalysisVisible(for: q.number)
                    let corr = showAn && done && AnswerEvaluator.isCorrect(userAnswer: ans, acceptedAnswers: q.acceptedAnswers)

                    Button {
                        session.showingAnswerSheetMatrix = false
                        withAnimation(.easeOut(duration: 0.16)) {
                            session.selectQuestion(q.number, in: document, forceScroll: true)
                        }
                    } label: {
                        VStack(spacing: 1.5) {
                            HStack(spacing: 2) {
                                Text("\(q.number)")
                                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                                if isFlagged {
                                    Circle()
                                        .fill(EnglishPalette.logoBrown(for: colorScheme))
                                        .frame(width: 4.5, height: 4.5)
                                }
                            }
                            Text(done ? String(ans.isEmpty ? "草稿" : ans.prefix(4)) : "未答")
                                .font(.system(size: 9.5, weight: .semibold))
                                .lineLimit(1)
                                .opacity(done ? 0.9 : 0.55)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(
                            showAn && done
                                ? (corr ? EnglishPalette.ink : EnglishPalette.logoBrownSoft(for: colorScheme))
                                : (done ? EnglishPalette.ink : EnglishPalette.subtleFill(for: colorScheme))
                        )
                        .foregroundStyle(
                            showAn && done
                                ? (corr ? EnglishPalette.invertedInk(for: colorScheme) : EnglishPalette.logoBrown(for: colorScheme))
                                : (done ? EnglishPalette.invertedInk(for: colorScheme) : EnglishPalette.ink)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(isCur ? EnglishPalette.logoBrown(for: colorScheme) : Color.clear, lineWidth: 1.6)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

            if !session.isSubmitted {
                Button {
                    session.showingAnswerSheetMatrix = false
                    submitExam()
                } label: {
                    Text("立即交卷并查看精析")
                        .font(.system(size: 12.5, weight: .bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8.5)
                        .background(EnglishPalette.ink)
                        .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                        .clipShape(Capsule())
                }
                .buttonStyle(EnglishPressButtonStyle())
            }
        }
        .padding(14)
        .frame(width: 318)
    }

    @ViewBuilder
    private var listeningExamPaperLeftSheetView: some View {
        VStack(alignment: .leading, spacing: 11) {
            ForEach(document.questionGroups) { grp in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        Text(grp.title)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(EnglishPalette.ink)
                        Spacer()
                        ForEach(grp.highlightedRuleBadges, id: \.self) { b in
                            Text(b)
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .padding(.horizontal, 6.5)
                                .padding(.vertical, 2)
                                .background(EnglishPalette.logoBrownSoft(for: colorScheme))
                                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                .clipShape(RoundedRectangle(cornerRadius: 4.5))
                        }
                    }

                    if !grp.conciseInstructionText.isEmpty {
                        Text(grp.conciseInstructionText)
                            .font(.system(size: 11.5))
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                    }

                    if let figName = grp.imageFilename, !figName.isEmpty,
                       let swiftImg = BundledExamFigureLoader.swiftUIImage(filename: figName) {
                        Button {
                            session.zoomedFigure = ZoomableFigureItem(filename: figName)
                        } label: {
                            swiftImg
                                .resizable()
                                .scaledToFit()
                                .frame(maxHeight: 240)
                                .padding(6)
                                .background(Color.white)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                        .buttonStyle(.plain)
                    }

                    if let noteLines = grp.noteSheetLines, !noteLines.isEmpty {
                        // Item 4: Authentic IELTS Listening Note & Form Completion Sheet
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(Array(noteLines.enumerated()), id: \.offset) { _, line in
                                noteSheetInteractiveLine(line: line)
                            }
                        }
                        .padding(11)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(EnglishPalette.subtleFill(for: colorScheme).opacity(0.65))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    } else {
                        // Item 5: CET-4/6 & IELTS Multiple-Choice Full-Section Option Preview Sheet
                        VStack(alignment: .leading, spacing: 9) {
                            if let shared = grp.sharedOptions, !shared.isEmpty {
                                VStack(alignment: .leading, spacing: 4) {
                                    ForEach(shared) { opt in
                                        Text("\(opt.key). \(opt.splitBilingualParts.english)")
                                            .font(dataStore.englishFontStyle.font(size: 13.5, weight: .medium))
                                            .foregroundStyle(EnglishPalette.ink)
                                    }
                                }
                                .padding(9)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(EnglishPalette.subtleFill(for: colorScheme))
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                            }

                            ForEach(grp.questions) { q in
                                let picked = (session.userAnswers[q.number] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                                let isFocused = session.currentQuestionNumber == q.number
                                VStack(alignment: .leading, spacing: 5) {
                                    Button {
                                        session.selectQuestion(q.number, in: document, forceScroll: false)
                                    } label: {
                                        HStack(alignment: .top, spacing: 6) {
                                            Text("Q\(q.number)")
                                                .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(isFocused ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.ink)
                                                .foregroundStyle(Color.white)
                                                .clipShape(RoundedRectangle(cornerRadius: 5))
                                            Text(q.prompt)
                                                .font(dataStore.englishFontStyle.font(size: 14, weight: .semibold))
                                                .foregroundStyle(EnglishPalette.ink)
                                                .multilineTextAlignment(.leading)
                                            Spacer()
                                        }
                                    }
                                    .buttonStyle(.plain)

                                    if let qOpts = q.options, !qOpts.isEmpty {
                                        VStack(alignment: .leading, spacing: 4) {
                                            ForEach(qOpts) { opt in
                                                let sel = AnswerEvaluator.normalize(picked) == AnswerEvaluator.normalize(opt.key)
                                                Button {
                                                    guard !session.isSubmitted else { return }
                                                    session.currentQuestionNumber = q.number
                                                    session.userAnswers[q.number] = opt.key
                                                    dataStore.saveInProgressExam(documentId: document.id, draft: session.currentDraftSnapshot())
                                                } label: {
                                                    HStack(alignment: .top, spacing: 6) {
                                                        Text(opt.key)
                                                            .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                                                            .frame(width: 18, alignment: .leading)
                                                        Text(opt.splitBilingualParts.english)
                                                            .font(dataStore.englishFontStyle.font(size: 13.5, weight: sel ? .bold : .regular))
                                                            .multilineTextAlignment(.leading)
                                                        Spacer()
                                                    }
                                                    .padding(.horizontal, 9)
                                                    .padding(.vertical, 6)
                                                    .background(sel ? EnglishPalette.ink : EnglishPalette.subtleFill(for: colorScheme).opacity(0.75))
                                                    .foregroundStyle(sel ? EnglishPalette.invertedInk(for: colorScheme) : EnglishPalette.ink)
                                                    .clipShape(RoundedRectangle(cornerRadius: 7.5, style: .continuous))
                                                }
                                                .buttonStyle(.plain)
                                            }
                                        }
                                        .padding(.leading, 6)
                                    }
                                }
                                .padding(8)
                                .background(isFocused ? EnglishPalette.logoBrownSoft(for: colorScheme).opacity(0.42) : Color.clear)
                                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                            }
                        }
                    }
                }
                .padding(13)
                .englishFlatCard(cornerRadius: 14)
            }
        }
    }

    @ViewBuilder
    private func noteSheetInteractiveLine(line: String) -> some View {
        let pattern = "\\[(\\d{1,2})\\]\\s*_{2,}"
        if let regex = try? NSRegularExpression(pattern: pattern),
           let m = regex.firstMatch(in: line, range: NSRange(location: 0, length: (line as NSString).length)),
           let qNum = Int((line as NSString).substring(with: m.range(at: 1))) {
            let ns = line as NSString
            let prefix = ns.substring(to: m.range.location)
            let suffix = ns.substring(from: m.range.location + m.range.length)
            let ans = (session.userAnswers[qNum] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let isFocused = session.currentQuestionNumber == qNum

            HStack(alignment: .center, spacing: 5) {
                if !prefix.trimmingCharacters(in: .whitespaces).isEmpty {
                    Text(prefix)
                        .font(dataStore.englishFontStyle.font(size: 14.5, weight: .regular))
                        .foregroundStyle(EnglishPalette.ink)
                }
                Button {
                    EnglishHaptics.lightImpact()
                    session.selectQuestion(qNum, in: document, forceScroll: false)
                } label: {
                    Text(ans.isEmpty ? "[ \(qNum) ] ________" : "[\(qNum)] \(ans)")
                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(isFocused ? EnglishPalette.logoBrown(for: colorScheme) : (ans.isEmpty ? EnglishPalette.surface : EnglishPalette.ink))
                        .foregroundStyle(isFocused ? Color.white : (ans.isEmpty ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.invertedInk(for: colorScheme)))
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .strokeBorder(EnglishPalette.logoBrown(for: colorScheme).opacity(0.45), lineWidth: ans.isEmpty ? 0.8 : 0)
                        )
                }
                .buttonStyle(.plain)
                if !suffix.trimmingCharacters(in: .whitespaces).isEmpty {
                    Text(suffix)
                        .font(dataStore.englishFontStyle.font(size: 14.5, weight: .regular))
                        .foregroundStyle(EnglishPalette.ink)
                }
                Spacer(minLength: 0)
            }
        } else {
            let isSectionTitle = !line.hasPrefix("•") && !line.hasPrefix("-") && line.count <= 48 && line == line.uppercased()
            Text(line)
                .font(dataStore.englishFontStyle.font(size: isSectionTitle ? 14.5 : 14.0, weight: isSectionTitle ? .bold : .medium))
                .foregroundStyle(isSectionTitle ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.ink)
                .padding(.top, isSectionTitle ? 3 : 0)
        }
    }

    private func listOfHeadingsTarget(forParagraphLabel label: String) -> (group: QuestionGroup, question: QuestionItem)? {
        let cleanLabel = label.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard cleanLabel.count == 1, cleanLabel.first?.isLetter == true else { return nil }
        for grp in document.questionGroups where grp.isListOfHeadingsGroup {
            for q in grp.questions {
                let pUp = q.prompt.uppercased()
                if pUp.range(of: "(?:PARAGRAPH|SECTION)\\s+\(cleanLabel)\\b", options: .regularExpression) != nil || pUp == cleanLabel {
                    return (grp, q)
                }
            }
        }
        return nil
    }

    @ViewBuilder
    private func inlineParagraphHeadingPickerBar(label: String, targetQuestion: QuestionItem, group: QuestionGroup) -> some View {
        let opts = group.sharedOptions ?? targetQuestion.options ?? []
        let picked = (session.userAnswers[targetQuestion.number] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let usedByOtherParagraphs: Set<String> = Set(
            group.questions
                .filter { $0.number != targetQuestion.number }
                .compactMap { (session.userAnswers[$0.number] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
                .filter { !$0.isEmpty }
        )
        let pickedHeadingText = opts.first(where: { $0.key.lowercased() == picked.lowercased() })?.splitBilingualParts.english ?? ""

        HStack(spacing: 6) {
            Menu {
                ForEach(opts) { opt in
                    let used = usedByOtherParagraphs.contains(opt.key.lowercased())
                    Button {
                        guard !session.isSubmitted else { return }
                        session.userAnswers[targetQuestion.number] = opt.key
                        session.currentQuestionNumber = targetQuestion.number
                        dataStore.saveInProgressExam(documentId: document.id, draft: session.currentDraftSnapshot())
                    } label: {
                        Text(used ? "[已用] \(opt.key). \(opt.splitBilingualParts.english)" : "\(opt.key). \(opt.splitBilingualParts.english)")
                    }
                }
                if !picked.isEmpty && !session.isSubmitted {
                    Divider()
                    Button("清除本段标题", role: .destructive) {
                        session.userAnswers.removeValue(forKey: targetQuestion.number)
                        dataStore.saveInProgressExam(documentId: document.id, draft: session.currentDraftSnapshot())
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "list.number")
                        .font(.system(size: 10.5, weight: .bold))
                    Text(picked.isEmpty ? "Q\(targetQuestion.number) 选择本段小标题 (Paragraph \(label))" : "Q\(targetQuestion.number) · [\(picked)] \(pickedHeadingText)")
                        .font(.system(size: 11.5, weight: .bold))
                        .lineLimit(1)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 9, weight: .bold))
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 4.5)
                .background(picked.isEmpty ? EnglishPalette.logoBrownSoft(for: colorScheme) : EnglishPalette.ink)
                .foregroundStyle(picked.isEmpty ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.invertedInk(for: colorScheme))
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            Spacer()
        }
    }

    @ViewBuilder
    private func eliminativeHeadingsOverviewBar(group: QuestionGroup, currentQuestion: QuestionItem) -> some View {
        let opts = group.sharedOptions ?? []
        let assignedMap: [String: Int] = {
            var m: [String: Int] = [:]
            for q in group.questions {
                let val = (session.userAnswers[q.number] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                if !val.isEmpty { m[val] = q.number }
            }
            return m
        }()

        VStack(alignment: .leading, spacing: 6) {
            Text("List of Headings 消去状态栏（已赋值的罗马数字自动划线消去）")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
            WordFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                ForEach(opts) { opt in
                    let assignedQ = assignedMap[opt.key.lowercased()]
                    let isCurrent = assignedQ == currentQuestion.number
                    let isUsedElsewhere = (assignedQ != nil && !isCurrent)
                    Button {
                        guard !session.isSubmitted else { return }
                        session.userAnswers[currentQuestion.number] = opt.key
                        dataStore.saveInProgressExam(documentId: document.id, draft: session.currentDraftSnapshot())
                    } label: {
                        HStack(spacing: 3) {
                            Text(opt.key)
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                            if let aq = assignedQ {
                                Text("→Q\(aq)")
                                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                            }
                        }
                        .strikethrough(isUsedElsewhere, color: EnglishPalette.logoBrown(for: colorScheme))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(isCurrent ? EnglishPalette.ink : EnglishPalette.subtleFill(for: colorScheme))
                        .foregroundStyle(isCurrent ? EnglishPalette.invertedInk(for: colorScheme) : (isUsedElsewhere ? EnglishPalette.mutedInk(for: colorScheme) : EnglishPalette.ink))
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(9)
        .background(EnglishPalette.surface)
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(EnglishPalette.border(for: colorScheme), lineWidth: 0.5)
        )
    }

    @ViewBuilder
    private func inlineSummaryCompletionParagraphCard(group: QuestionGroup, currentQuestionNumber: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Summary 摘要全文连贯填空视图（点选任意题号切换当前空位）")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
            VStack(alignment: .leading, spacing: 5) {
                ForEach(group.questions) { q in
                    let ans = (session.userAnswers[q.number] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    let active = q.number == currentQuestionNumber
                    Button {
                        session.selectQuestion(q.number, in: document, forceScroll: false)
                    } label: {
                        HStack(alignment: .top, spacing: 6) {
                            Text("[\(q.number)]")
                                .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                                .foregroundStyle(active ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.mutedInk(for: colorScheme))
                            Text(q.prompt.replacingOccurrences(of: "_{2,}", with: ans.isEmpty ? " [ ____ ] " : " [ \(ans) ] ", options: .regularExpression))
                                .font(dataStore.englishFontStyle.font(size: 13.5, weight: active ? .semibold : .regular))
                                .foregroundStyle(EnglishPalette.ink)
                                .multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
                        .background(active ? EnglishPalette.logoBrownSoft(for: colorScheme).opacity(0.55) : Color.clear)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(9)
        .background(EnglishPalette.subtleFill(for: colorScheme).opacity(0.7))
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
    }

    @ViewBuilder
    private var postSubmitBlindSpotHarvestCard: some View {
        let candidates = PostSubmitBlindSpotHarvester.extractCandidates(
            document: document,
            userAnswers: session.userAnswers,
            dataStore: dataStore,
            limit: 8
        )
        if !candidates.isEmpty {
            VStack(alignment: .leading, spacing: 9) {
                HStack {
                    Image(systemName: "sparkles.rectangle.stack.fill")
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                    Text("本篇错题盲区考纲词与同义替换（共 \(candidates.count) 词待收）")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(EnglishPalette.ink)
                    Spacer()
                    Button {
                        EnglishHaptics.successNotification()
                        for item in candidates {
                            let entry = WordLookupEntry(surface: item.surface, lemma: item.lemma, phonetic: item.phonetic, definition: item.definition)
                            _ = dataStore.captureWord(
                                entry: entry,
                                sourceTitle: "\(document.sessionLabel) · \(document.sectionName)",
                                sentence: item.sentence,
                                paragraphTranslation: item.paragraphTranslation
                            )
                        }
                        showToast("已一键收入 \(candidates.count) 个本篇盲区词至生词本")
                    } label: {
                        Text("一键全收")
                            .font(.system(size: 11, weight: .bold))
                            .padding(.horizontal, 9.5)
                            .padding(.vertical, 4.5)
                            .background(EnglishPalette.ink)
                            .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)

                    Button {
                        withAnimation(.easeOut(duration: 0.15)) {
                            session.blindSpotDismissed = true
                        }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                    }
                    .buttonStyle(.plain)
                }

                ForEach(candidates) { cand in
                    HStack(alignment: .center, spacing: 8) {
                        Text("Q\(cand.sourceQuestionNumber)")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 5.5)
                            .padding(.vertical, 2)
                            .background(EnglishPalette.logoBrownSoft(for: colorScheme))
                            .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                            .clipShape(RoundedRectangle(cornerRadius: 4))

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(cand.lemma)
                                    .font(dataStore.englishFontStyle.font(size: 14.5, weight: .bold))
                                    .foregroundStyle(EnglishPalette.ink)
                                if !cand.phonetic.isEmpty {
                                    Text(cand.phonetic)
                                        .font(.system(size: 11))
                                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                }
                                if let pp = cand.paraphrasePair {
                                    Text(pp)
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                        .lineLimit(1)
                                }
                            }
                            Text(cand.definition)
                                .font(.system(size: 12))
                                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                .lineLimit(1)
                        }

                        Spacer()

                        Button {
                            EnglishHaptics.lightImpact()
                            let entry = WordLookupEntry(surface: cand.surface, lemma: cand.lemma, phonetic: cand.phonetic, definition: cand.definition)
                            _ = dataStore.captureWord(
                                entry: entry,
                                sourceTitle: "\(document.sessionLabel) · \(document.sectionName)",
                                sentence: cand.sentence,
                                paragraphTranslation: cand.paragraphTranslation
                            )
                            showToast("已收入真题生词本：\(cand.lemma)")
                        } label: {
                            Text("+ 生词本")
                                .font(.system(size: 11, weight: .bold))
                                .padding(.horizontal, 8.5)
                                .padding(.vertical, 4)
                                .background(EnglishPalette.subtleFill(for: colorScheme))
                                .foregroundStyle(EnglishPalette.ink)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.vertical, 3)
                }
            }
            .padding(13)
            .englishFlatCard(cornerRadius: 14)
        }
    }
}

struct ExamFigureZoomSheet: View {
    let filename: String
    let title: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView([.horizontal, .vertical], showsIndicators: true) {
                if let img = BundledExamFigureLoader.swiftUIImage(filename: filename) {
                    img
                        .resizable()
                        .scaledToFit()
                        .frame(minWidth: 340, maxWidth: 960)
                        .padding(16)
                        .background(Color.white)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.white)
            .navigationTitle(title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }
}

struct ParagraphTranslationCard: View {
    let documentId: String
    let sourceTitle: String
    let paragraph: ArticleParagraph
    let requireTap: Bool
    let isRevealed: Bool
    let onToggle: () -> Void
    let onSavedToast: (String) -> Void
    var onRequestSystemTranslation: ((String) -> Void)? = nil

    @Environment(EnglishDataStore.self) private var dataStore
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let paragraphLabel = paragraph.label
        let translation = paragraph.translation

        if !requireTap || isRevealed {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text("段译")
                        .font(.system(size: 10, weight: .bold))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(EnglishPalette.logoBrownSoft(for: colorScheme))
                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                        .clipShape(RoundedRectangle(cornerRadius: 4))

                    if let label = paragraphLabel, !label.isEmpty {
                        Text("第 \(label) 段译文")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                    }

                    Spacer()

                    #if canImport(Translation)
                    if let onRequestSystemTranslation, !paragraph.sentences.isEmpty {
                        Button {
                            let joined = paragraph.sentences.map(\.text).joined(separator: " ")
                            onRequestSystemTranslation(joined)
                        } label: {
                            HStack(spacing: 2.5) {
                                Image(systemName: "globe")
                                    .font(.system(size: 10))
                                Text("系统精译")
                                    .font(.system(size: 11, weight: .medium))
                            }
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        }
                        .buttonStyle(.plain)
                    }
                    #endif

                    if !paragraph.sentences.isEmpty {
                        Menu {
                            ForEach(Array(paragraph.sentences.enumerated()), id: \.element.id) { idx, sent in
                                let isSaved = dataStore.isSentenceSaved(documentId: documentId, sentenceId: sent.id)
                                Button {
                                    let added = dataStore.toggleSavedSentence(
                                        documentId: documentId,
                                        sourceTitle: sourceTitle,
                                        sentenceId: sent.id,
                                        englishText: sent.text,
                                        chineseTranslation: translation
                                    )
                                    onSavedToast(added ? "已收入真题长难句本" : "已从长难句本移除")
                                } label: {
                                    Label(
                                        "第 \(idx + 1) 句：\(String(sent.text.replacingOccurrences(of: "\n", with: " ").prefix(34)))...",
                                        systemImage: isSaved ? "quote.bubble.fill" : "quote.bubble"
                                    )
                                }
                            }
                        } label: {
                            HStack(spacing: 3) {
                                Image(systemName: "quote.bubble")
                                    .font(.system(size: 10.5))
                                Text("收长难句")
                                    .font(.system(size: 11, weight: .semibold))
                            }
                            .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                        }
                        .buttonStyle(.plain)
                    }

                    if requireTap {
                        Button("收起", action: onToggle)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                            .buttonStyle(.plain)
                    }
                }

                let paraGrammar = GrammarPatternDetector.detect(in: paragraph.sentences.map(\.text).joined(separator: " "))
                if !paraGrammar.isEmpty {
                    ParagraphGrammarLinksStrip(points: paraGrammar)
                }

                let longestSent = paragraph.sentences.max(by: { $0.text.count < $1.text.count })
                let paraClauseKey = "para_clause_\(documentId)_\(paragraph.id)"

                Text(translation)
                    .font(.system(size: 13.5))
                    .lineSpacing(4)
                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                    .fixedSize(horizontal: false, vertical: true)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        if requireTap { onToggle() }
                    }

                if let longestSent, longestSent.text.split(separator: " ").count >= 20 {
                    ParagraphClauseToggleBlock(clauseKey: paraClauseKey, sentenceText: longestSent.text)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(EnglishPalette.subtleFill(for: colorScheme))
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        } else {
            Button(action: onToggle) {
                HStack(spacing: 6) {
                    Image(systemName: "character.bubble")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                    Text(
                        paragraphLabel.map { "点击查看第 \($0) 段中文译文" } ?? "点击查看本段中文译文"
                    )
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7.5)
                .background(EnglishPalette.subtleFill(for: colorScheme))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(.plain)
        }
    }
}

struct ParagraphGrammarLinksStrip: View {
    let points: [DetectedGrammarPoint]
    @Environment(LibraryStore.self) private var library
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 5) {
                ForEach(points) { pt in
                    Button {
                        if let hit = library.grammarTopic(forId: pt.topicId) {
                            library.quickInspectingGrammarTopic = hit.topic
                        }
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "text.book.closed")
                                .font(.system(size: 9))
                            Text("\(pt.code) \(pt.shortLabel) ›")
                                .font(.system(size: 10.5, weight: .bold))
                        }
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(EnglishPalette.surface)
                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

struct ParagraphClauseToggleBlock: View {
    let clauseKey: String
    let sentenceText: String
    @Environment(LibraryStore.self) private var library
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let expanded = library.expandedClauseSentenceIds.contains(clauseKey)
        VStack(alignment: .leading, spacing: 6) {
            Button {
                withAnimation(.easeOut(duration: 0.15)) {
                    library.toggleClauseTree(sentenceKey: clauseKey)
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "point.3.connected.trianglepath.dotted")
                        .font(.system(size: 10, weight: .bold))
                    Text(expanded ? "收起本段核心长难句拆解" : "可视化拆解本段核心长难句主干 ›")
                        .font(.system(size: 11, weight: .bold))
                }
                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
            }
            .buttonStyle(.plain)

            if expanded {
                SentenceClauseTreeView(sentenceText: sentenceText)
            }
        }
    }
}
