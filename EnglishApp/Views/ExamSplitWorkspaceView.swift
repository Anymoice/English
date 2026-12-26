import SwiftUI
import Observation
import Combine
#if canImport(Translation)
import Translation
#endif
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

// MARK: - 1. Exam Session Controller (Isolated 1Hz Clock, Debounced Draft/Spellcheck & 5s Clean-Retake Undo)

@MainActor
@Observable
final class ExamSessionController {
    var practiceMode: ExamPracticeMode = .instantStudy
    var isSubmitted: Bool = false
    var translationMode: TranslationVisibility = .tapToReveal
    var useSerifTypography: Bool
    var showingTypographyPopover: Bool = false
    var showingToolboxPopover: Bool = false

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

    /// Isolated 1Hz clock — prevents 1-second timer ticks from invalidating the 1,000-word passage & question panes!
    let clock: ExamClockState

    // Active word & continuous multi-word phrase selection state
    var selectedWordTokenKey: String?
    var selectedWordEntry: WordLookupEntry?
    var selectedWordSentence: ArticleSentence?
    var selectedWordParagraphTranslation: String = ""
    var selectedSentenceId: String?
    var selectedSentenceWords: [String] = []
    var selectedAnchorWordIndex: Int = 0
    var selectedSpanStart: Int = 0
    var selectedSpanEnd: Int = 0
    var inspectingFullWordDetail: VocabWord?
    var zoomedFigure: ZoomableFigureItem?
    var savedWordToast: String?

    // Native Listening Audio & System On-Device Translation state
    var audioPlayer = ExamAudioPlayerController()
    var showListeningTranscriptBeforeSubmit: Bool = false
    var showingSystemTranslationSheet: Bool = false
    var systemTranslationText: String = ""

    // Retake Undo Protection, Word-Bank POS, Margin Note, Speaking Recorder & Writing Critique
    var cleanRetakeMode: Bool = false
    var cleanRetakeUndoSnapshot: CleanRetakeUndoSnapshot?
    var wordBankPOSTags: [String: String] = [:]
    var marginNoteDraft: String = ""
    var speakingStudio = SpeakingRecorderController()
    var aiCritique = WritingAICritiqueController()

    // Dictation Studio, Freehand Ink, Thought-Group Speed-Reading & Audio Mirror Fetch
    var dictationStudio = ListeningDictationController()
    var freehandInk = FreehandInkController()
    var showThoughtGroupChunks: Bool = false
    var isDownloadingMirrorAudio: Bool = false
    var mirrorAudioError: String?

    // Answer Sheet Matrix, Blind-Spot Harvester, In-Passage Search (⌘F), Subjective Rubric & 350ms Debounced Writing Spellcheck Cache
    var showingAnswerSheetMatrix: Bool = false
    var blindSpotDismissed: Bool = false
    var showingPassageSearch: Bool = false
    var passageSearchQuery: String = ""
    var passageSearchCurrentIndex: Int = 0
    var subjectiveRubricChecks: [Int: Set<String>] = [:]
    private var subjectiveRubricLatestRatio: [Int: Double] = [:]
    var debouncedSpellingIssuesByQ: [Int: [WritingSpellingIssue]] = [:]
    private var spellcheckTask: Task<Void, Never>?
    private var undoToastTask: Task<Void, Never>?

    var remainingSeconds: Int {
        get { clock.remainingSeconds }
        set { clock.remainingSeconds = newValue }
    }

    var elapsedSeconds: Int {
        get { clock.elapsedSeconds }
        set { clock.elapsedSeconds = newValue }
    }

    var timerActive: Bool {
        get { clock.timerActive }
        set { clock.timerActive = newValue }
    }

    static func isListeningDocument(_ document: ArticleDocument) -> Bool {
        (document.audioFilename?.isEmpty == false)
            || document.sectionBadge.hasPrefix("L")
            || document.sectionBadge == "听"
            || document.questionTypeGroup.contains("听力")
    }

    static func effectiveAudioFilename(for document: ArticleDocument) -> String {
        if let name = document.audioFilename, !name.isEmpty {
            return name
        }
        return "virtual_\(document.id).mp3"
    }

    init(document: ArticleDocument, useSerif: Bool = true, restoredDraft: InProgressExamDraft? = nil) {
        let restoredElapsed = restoredDraft?.elapsedSeconds ?? 0
        self.clock = ExamClockState(
            recommendedMinutes: document.recommendedMinutes,
            restoredElapsedSeconds: restoredElapsed
        )
        self.useSerifTypography = useSerif
        let firstQ = document.allQuestions.first?.number ?? 1
        self.currentQuestionNumber = firstQ
        if let restoredDraft {
            self.userAnswers = restoredDraft.userAnswers
            self.subjectiveDrafts = restoredDraft.subjectiveDrafts
            self.flaggedQuestions = restoredDraft.flaggedQuestions
            self.wordBankPOSTags = restoredDraft.wordBankPOSTags
            self.subjectiveRubricChecks = restoredDraft.subjectiveRubricChecks
            let isWritingSec = document.sectionName.contains("写作") || document.sectionName.contains("Writing") || document.id.contains("writing") || document.sectionBadge.hasPrefix("W") || document.sectionBadge == "作"
            for (qNum, checked) in restoredDraft.subjectiveRubricChecks where !checked.isEmpty {
                if let q = document.allQuestions.first(where: { $0.number == qNum }) {
                    let tot = max(1, WritingKeyPhraseEvaluator.extractRubricPoints(from: q.explanation, isWriting: isWritingSec).count)
                    self.subjectiveRubricLatestRatio[qNum] = min(1.0, max(0.0, Double(checked.count) / Double(tot)))
                }
            }
        }
        if Self.isListeningDocument(document) {
            self.audioPlayer.prepareIfNeeded(
                filename: Self.effectiveAudioFilename(for: document),
                paperTitle: "\(document.displayYearOrBookLabel) · \(document.sectionName)",
                document: document
            )
        }
        if document.sectionBadge == "完" || document.sectionBadge == "B" || document.sectionBadge == "译" {
            if let q = document.allQuestions.first {
                self.activeEvidenceSentenceIds = Set(q.evidenceSentenceIds)
            }
        }
    }

    func currentDraftSnapshot() -> InProgressExamDraft? {
        guard !isSubmitted else { return nil }
        if userAnswers.isEmpty && subjectiveDrafts.isEmpty && flaggedQuestions.isEmpty && wordBankPOSTags.isEmpty && subjectiveRubricChecks.isEmpty {
            return nil
        }
        return InProgressExamDraft(
            userAnswers: userAnswers,
            subjectiveDrafts: subjectiveDrafts,
            flaggedQuestions: flaggedQuestions,
            wordBankPOSTags: wordBankPOSTags,
            subjectiveRubricChecks: subjectiveRubricChecks,
            elapsedSeconds: clock.elapsedSeconds,
            updatedAt: .now
        )
    }

    func subjectiveRubricRatio(for questionNumber: Int) -> Double? {
        subjectiveRubricLatestRatio[questionNumber]
    }

    func toggleSubjectiveRubricPoint(
        _ pointId: String,
        totalPoints: Int,
        for questionNumber: Int,
        documentId: String,
        dataStore: EnglishDataStore?
    ) {
        var set = subjectiveRubricChecks[questionNumber] ?? []
        if set.contains(pointId) {
            set.remove(pointId)
        } else {
            set.insert(pointId)
        }
        if set.isEmpty {
            subjectiveRubricChecks.removeValue(forKey: questionNumber)
            subjectiveRubricLatestRatio.removeValue(forKey: questionNumber)
            dataStore?.setSubjectiveRubricRatio(documentId: documentId, questionNumber: questionNumber, ratio: nil)
        } else {
            subjectiveRubricChecks[questionNumber] = set
            let ratio = min(1.0, max(0.0, Double(set.count) / Double(max(1, totalPoints))))
            subjectiveRubricLatestRatio[questionNumber] = ratio
            dataStore?.setSubjectiveRubricRatio(documentId: documentId, questionNumber: questionNumber, ratio: ratio)
        }
        dataStore?.saveInProgressExam(documentId: documentId, draft: currentDraftSnapshot())
    }

    // MARK: - In-Passage Keyword Search (⌘F)

    func matchingParagraphIds(in document: ArticleDocument) -> [String] {
        let q = passageSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return [] }
        return document.paragraphs.compactMap { para in
            let enText = para.sentences.map(\.text).joined(separator: " ").lowercased()
            if enText.contains(q) { return para.id }
            if translationMode == .visible && para.translation.lowercased().contains(q) {
                return para.id
            }
            return nil
        }
    }

    func togglePassageSearch() {
        showingPassageSearch.toggle()
        if !showingPassageSearch {
            passageSearchQuery = ""
            passageSearchCurrentIndex = 0
        }
    }

    func updatePassageSearchQuery(_ query: String, in document: ArticleDocument) {
        passageSearchQuery = query
        passageSearchCurrentIndex = 0
        let hits = matchingParagraphIds(in: document)
        if let first = hits.first {
            scrollTargetParagraphId = nil
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) {
                self.scrollTargetParagraphId = first
            }
        }
    }

    func stepPassageSearch(delta: Int, in document: ArticleDocument) {
        let hits = matchingParagraphIds(in: document)
        guard !hits.isEmpty else { return }
        let next = (passageSearchCurrentIndex + delta + hits.count) % hits.count
        passageSearchCurrentIndex = next
        let target = hits[next]
        scrollTargetParagraphId = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) {
            self.scrollTargetParagraphId = target
        }
    }

    /// Unified answer mutation entry point — replaces 19 scattered saveInProgressExam blocks and auto-debounces disk I/O!
    func setAnswer(
        _ value: String,
        for questionNumber: Int,
        in document: ArticleDocument,
        dataStore: EnglishDataStore?,
        autoLocateInInstantMode: Bool = false
    ) {
        if value.isEmpty {
            userAnswers.removeValue(forKey: questionNumber)
        } else {
            userAnswers[questionNumber] = value
        }
        dataStore?.saveInProgressExam(documentId: document.id, draft: currentDraftSnapshot())
        if autoLocateInInstantMode,
           practiceMode == .instantStudy,
           let q = document.allQuestions.first(where: { $0.number == questionNumber }) {
            locateEvidence(for: q, in: document)
        }
    }

    /// Unified subjective draft mutation + 350ms debounced offline spellcheck (zero keystroke main-thread hitch!)
    func setSubjectiveDraft(
        _ text: String,
        for questionNumber: Int,
        isWritingSection: Bool,
        documentId: String,
        dataStore: EnglishDataStore?
    ) {
        subjectiveDrafts[questionNumber] = text
        dataStore?.saveInProgressExam(documentId: documentId, draft: currentDraftSnapshot())
        guard isWritingSection else { return }
        spellcheckTask?.cancel()
        let captured = text
        spellcheckTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard !Task.isCancelled, let self else { return }
            self.debouncedSpellingIssuesByQ[questionNumber] = WritingOfflineSpellChecker.check(draft: captured)
        }
    }

    func toggleCleanRetakeWithUndo() {
        if cleanRetakeMode {
            cleanRetakeMode = false
            cleanRetakeUndoSnapshot = nil
        } else {
            let hadWork = !userAnswers.isEmpty || !subjectiveDrafts.isEmpty
            if hadWork {
                cleanRetakeUndoSnapshot = CleanRetakeUndoSnapshot(
                    userAnswers: userAnswers,
                    subjectiveDrafts: subjectiveDrafts,
                    flaggedQuestions: flaggedQuestions,
                    revealedQuestionNumbers: revealedQuestionNumbers,
                    translationMode: translationMode
                )
            } else {
                cleanRetakeUndoSnapshot = nil
            }
            cleanRetakeMode = true
            freehandInk.isDrawingEnabled = false
            userAnswers.removeAll()
            revealedQuestionNumbers.removeAll()
            activeEvidenceSentenceIds.removeAll()
            isSubmitted = false
            translationMode = .hidden

            if hadWork {
                undoToastTask?.cancel()
                undoToastTask = Task { @MainActor [weak self] in
                    try? await Task.sleep(nanoseconds: 6_000_000_000)
                    guard !Task.isCancelled else { return }
                    self?.cleanRetakeUndoSnapshot = nil
                }
            }
        }
    }

    func undoCleanRetake() {
        guard let snap = cleanRetakeUndoSnapshot else { return }
        undoToastTask?.cancel()
        cleanRetakeMode = false
        userAnswers = snap.userAnswers
        subjectiveDrafts = snap.subjectiveDrafts
        flaggedQuestions = snap.flaggedQuestions
        revealedQuestionNumbers = snap.revealedQuestionNumbers
        translationMode = snap.translationMode
        cleanRetakeUndoSnapshot = nil
        showToast("已恢复清空前的全部作答与标记")
    }

    func resetSession(document: ArticleDocument) {
        userAnswers = [:]
        subjectiveDrafts = [:]
        subjectiveRubricChecks = [:]
        subjectiveRubricLatestRatio = [:]
        revealedQuestionNumbers = []
        flaggedQuestions = []
        revealedParagraphIds = []
        debouncedSpellingIssuesByQ = [:]
        blindSpotDismissed = false
        isSubmitted = false
        clock.reset()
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

    func isAnalysisVisible(for questionNumber: Int, lockBeforeSubmit: Bool = false) -> Bool {
        if isSubmitted { return true }
        if lockBeforeSubmit { return false }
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

    func selectQuestion(_ qNum: Int, in document: ArticleDocument, forceScroll: Bool = false, lockBeforeSubmit: Bool = false) {
        currentQuestionNumber = qNum
        guard let q = document.allQuestions.first(where: { $0.number == qNum }) else { return }
        let autoAnchorSection = (document.sectionBadge == "完" || document.sectionBadge == "B" || document.sectionBadge == "译")
        if (!lockBeforeSubmit || isSubmitted) && (forceScroll || autoAnchorSection || isAnalysisVisible(for: qNum, lockBeforeSubmit: lockBeforeSubmit)) {
            locateEvidence(for: q, in: document)
        } else if autoAnchorSection {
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

    // MARK: - Word & Continuous Multi-Word Phrase Selection

    var selectedSpanWordCount: Int {
        max(1, selectedSpanEnd - selectedSpanStart + 1)
    }

    var canExpandSelectionLeft: Bool {
        selectedSpanStart > 0 && selectedSpanWordCount < 6
    }

    var canExpandSelectionRight: Bool {
        selectedSpanEnd + 1 < selectedSentenceWords.count && selectedSpanWordCount < 6
    }

    func isTokenWithinActiveSelection(sentenceId: String, wordIndex: Int, fallbackKey: String) -> Bool {
        if let sid = selectedSentenceId, sid == sentenceId, !selectedSentenceWords.isEmpty {
            return wordIndex >= selectedSpanStart && wordIndex <= selectedSpanEnd
        }
        return selectedWordTokenKey == fallbackKey
    }

    func selectSentenceWordAt(
        paragraphId: String,
        sentence: ArticleSentence,
        wordIndex: Int,
        paragraphTranslation: String,
        documentId: String,
        dataStore: EnglishDataStore
    ) {
        let baseBody = sentence.speakerDialogueSplit?.utterance ?? sentence.text
        let words = baseBody
            .replacingOccurrences(of: "\n", with: " ")
            .split(separator: " ", omittingEmptySubsequences: true)
            .map(String.init)
        guard !words.isEmpty else { return }
        let safeIdx = min(max(0, wordIndex), words.count - 1)
        let tok = words[safeIdx]

        selectedWordTokenKey = "\(paragraphId)|\(sentence.id)|\(safeIdx)"
        selectedSentenceId = sentence.id
        selectedSentenceWords = words
        selectedAnchorWordIndex = safeIdx
        selectedSpanStart = safeIdx
        selectedSpanEnd = safeIdx
        selectedWordSentence = sentence
        selectedWordParagraphTranslation = paragraphTranslation
        marginNoteDraft = dataStore.sentenceMarginNote(documentId: documentId, sentenceId: sentence.id)
        selectedWordEntry = DictionaryLookupService.lookup(token: tok, inSentence: sentence.text)
    }

    func expandSelectedWordSpan(leftDelta: Int, rightDelta: Int) {
        guard !selectedSentenceWords.isEmpty, let sent = selectedWordSentence else { return }
        let newStart = max(0, selectedSpanStart + leftDelta)
        let newEnd = min(selectedSentenceWords.count - 1, selectedSpanEnd + rightDelta)
        guard newEnd >= newStart, (newEnd - newStart + 1) <= 6 else { return }
        selectedSpanStart = newStart
        selectedSpanEnd = newEnd
        refreshLookupForCurrentSpan(sentence: sent)
    }

    func resetWordSpanToAnchor() {
        guard !selectedSentenceWords.isEmpty, let sent = selectedWordSentence else { return }
        selectedSpanStart = selectedAnchorWordIndex
        selectedSpanEnd = selectedAnchorWordIndex
        refreshLookupForCurrentSpan(sentence: sent)
    }

    private func refreshLookupForCurrentSpan(sentence: ArticleSentence) {
        if selectedSpanStart == selectedSpanEnd {
            let single = selectedSentenceWords[selectedSpanStart]
            selectedWordEntry = DictionaryLookupService.lookup(token: single, inSentence: sentence.text)
            return
        }
        let slice = selectedSentenceWords[selectedSpanStart...selectedSpanEnd]
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: ".,;:!?\"'“”‘’()[]")) }
            .filter { !$0.isEmpty }
        let phraseSurface = slice.joined(separator: " ")
        let lowerPhrase = phraseSurface.lowercased()
        if let syl = SyllabusLexiconService.shared.fullEntry(forLemma: lowerPhrase) {
            selectedWordEntry = WordLookupEntry(
                surface: phraseSurface,
                lemma: lowerPhrase,
                phonetic: syl.phonetic,
                definition: syl.briefDefinition
            )
        } else if let anchorHit = DictionaryLookupService.lookup(
            token: selectedSentenceWords[selectedAnchorWordIndex],
            inSentence: sentence.text
        ).matchedPhrase, anchorHit.phrase.lowercased() == lowerPhrase {
            selectedWordEntry = WordLookupEntry(
                surface: phraseSurface,
                lemma: anchorHit.phrase,
                phonetic: anchorHit.phonetic,
                definition: anchorHit.definition
            )
        } else {
            selectedWordEntry = WordLookupEntry(
                surface: phraseSurface,
                lemma: lowerPhrase,
                phonetic: "",
                definition: "真题语境连续短语（可直接收入生词/短语本背诵）"
            )
        }
    }

    func clearWordSelection() {
        selectedWordEntry = nil
        selectedWordTokenKey = nil
        selectedSentenceId = nil
        selectedSentenceWords = []
    }

    func showToast(_ text: String) {
        withAnimation(EnglishMotion.micro) {
            savedWordToast = text
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            withAnimation(EnglishMotion.micro) {
                if self.savedWordToast == text {
                    self.savedWordToast = nil
                }
            }
        }
    }
}

// MARK: - 2. Isolated 1Hz Timer & Audio Scrubber Subviews (Zero 1Hz Re-Render Spillover!)

struct ExamCombinedTimerAndSheetPill: View {
    var session: ExamSessionController
    let clock: ExamClockState
    let recommendedMinutes: Int
    let answeredCount: Int
    let totalCount: Int

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: 0) {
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
                Button(clock.timerActive ? "暂停计时" : "继续计时") {
                    clock.timerActive.toggle()
                }
            } label: {
                HStack(spacing: 3.5) {
                    Image(systemName: clock.timerActive ? (session.practiceMode == .timedMock ? "timer" : "clock") : "pause.circle.fill")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(
                        session.practiceMode == .timedMock
                            ? formatMMSS(clock.remainingSeconds)
                            : formatMMSS(clock.elapsedSeconds)
                    )
                    .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                }
                .padding(.leading, 9)
                .padding(.trailing, 7)
                .padding(.vertical, 5.5)
            }
            .buttonStyle(.plain)

            Rectangle()
                .fill(EnglishPalette.border(for: colorScheme))
                .frame(width: 0.7, height: 14)

            Button {
                session.showingAnswerSheetMatrix.toggle()
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: "square.grid.3x3.topleft.filled")
                        .font(.system(size: 10, weight: .bold))
                    Text("\(answeredCount)/\(totalCount)")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                }
                .padding(.leading, 7)
                .padding(.trailing, 9)
                .padding(.vertical, 5.5)
            }
            .buttonStyle(.plain)
        }
        .background(EnglishPalette.subtleFill(for: colorScheme))
        .foregroundStyle(EnglishPalette.ink)
        .clipShape(Capsule())
    }

    private func formatMMSS(_ total: Int) -> String {
        String(format: "%02d:%02d", total / 60, total % 60)
    }
}

struct ExamAudioScrubberSliderView: View {
    let scrubber: ExamAudioScrubberState
    let onSeek: (Double) -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: 8) {
            Slider(
                value: Binding(
                    get: { min(scrubber.currentTime, max(0.1, scrubber.duration)) },
                    set: { onSeek($0) }
                ),
                in: 0...max(0.1, scrubber.duration)
            )
            .tint(EnglishPalette.logoBrown(for: colorScheme))

            Text("\(formatMMSS(Int(scrubber.currentTime)))/\(formatMMSS(Int(scrubber.duration)))")
                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
        }
    }

    private func formatMMSS(_ total: Int) -> String {
        String(format: "%02d:%02d", total / 60, total % 60)
    }
}

// MARK: - 3. Single-Paper Exam Split Workspace (4-Anchor Clean Header + Undo Retake Protection)

struct ExamSplitWorkspaceView: View {
    let document: ArticleDocument
    var session: ExamSessionController
    var onExit: () -> Void

    @Environment(LibraryStore.self) private var library
    @Environment(EnglishDataStore.self) private var dataStore
    @Environment(\.colorScheme) private var colorScheme

    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
    private var orderedQuestions: [QuestionItem] { document.allQuestions }

    var body: some View {
        @Bindable var bindableSession = session

        GeometryReader { geo in
            let canUseWideSplit = geo.size.width >= 700

            VStack(spacing: 0) {
                topFourAnchorBar(bindableSession: bindableSession, canToggleSplitAxis: canUseWideSplit)

                ExamWorkspaceSplitBodyView(
                    document: document,
                    session: session,
                    policy: .singlePractice,
                    onSubmitSinglePaper: { submitExam() }
                )
            }
        }
        .background(EnglishPalette.canvas)
        .onAppear {
            let layoutKey = document.sectionLayoutKey
            let defaultWide: Double = (layoutKey == "writing") ? 0.46 : 0.52
            let defaultMobile: Double = (layoutKey == "writing") ? 0.56 : 0.50
            session.leftSplitRatio = CGFloat(dataStore.splitRatio(forKey: "wide_\(layoutKey)", defaultValue: defaultWide))
            session.mobileDockRatio = CGFloat(dataStore.splitRatio(forKey: "mobile_\(layoutKey)", defaultValue: defaultMobile))
            if ExamSessionController.isListeningDocument(document) {
                session.audioPlayer.prepareIfNeeded(
                    filename: ExamSessionController.effectiveAudioFilename(for: document),
                    paperTitle: "\(document.displayYearOrBookLabel) · \(document.sectionName)",
                    document: document,
                    accent: dataStore.pronunciationAccent
                )
            }
        }
        .onReceive(ticker) { _ in
            session.audioPlayer.refreshProgress(in: document)
            if document.sectionBadge == "口" {
                session.speakingStudio.tickEverySecond(for: "\(document.id)_q\(session.currentQuestionNumber)")
            }
            session.clock.tickOneSecond(isSubmitted: session.isSubmitted)
        }
        .onDisappear {
            session.audioPlayer.stop()
            session.speakingStudio.stopAll()
            if !session.isSubmitted {
                dataStore.saveInProgressExam(documentId: document.id, draft: session.currentDraftSnapshot(), immediate: true)
            } else {
                dataStore.flushPendingSave(pushToCloud: true)
            }
        }
        .overlay(alignment: .bottom) {
            if session.cleanRetakeUndoSnapshot != nil {
                HStack(spacing: 10) {
                    Text("已开启无痕重刷并暂存原答案")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                    Button {
                        EnglishHaptics.lightImpact()
                        withAnimation(EnglishMotion.snappy) {
                            session.undoCleanRetake()
                        }
                    } label: {
                        Text("撤销恢复")
                            .font(.system(size: 12, weight: .bold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(EnglishPalette.logoBrown(for: colorScheme))
                            .foregroundStyle(Color.white)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(EnglishPalette.ink)
                .clipShape(Capsule())
                .padding(.bottom, 22)
            }
        }
    }

    // MARK: - Slimmed 4-Anchor Top Bar (Prevents Small-Screen Crowding & Accidental Answer Wipes!)
    private func topFourAnchorBar(@Bindable bindableSession: ExamSessionController, canToggleSplitAxis: Bool) -> some View {
        let answeredCnt = orderedQuestions.filter {
            !(session.userAnswers[$0.number] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || !(session.subjectiveDrafts[$0.number] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }.count

        return HStack(spacing: 8) {
            // Anchor 1: Back + Concise Paper Title
            Button {
                if !session.isSubmitted {
                    dataStore.saveInProgressExam(documentId: document.id, draft: session.currentDraftSnapshot(), immediate: true)
                }
                onExit()
            } label: {
                HStack(spacing: 3.5) {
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

            // Anchor 2: Combined Timer + Answer-Sheet Progress Pill (or Score Badge after submit)
            if !session.isSubmitted {
                ExamCombinedTimerAndSheetPill(
                    session: session,
                    clock: session.clock,
                    recommendedMinutes: document.recommendedMinutes,
                    answeredCount: answeredCnt,
                    totalCount: orderedQuestions.count
                )
                .popover(isPresented: $bindableSession.showingAnswerSheetMatrix) {
                    answerSheetMatrixPopover
                        .presentationCompactAdaptation(.popover)
                }
            } else {
                let score = gradedScore
                Button {
                    session.showingAnswerSheetMatrix.toggle()
                } label: {
                    Text("\(score.correct)/\(score.total)")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(EnglishPalette.logoBrownSoft(for: colorScheme))
                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .popover(isPresented: $bindableSession.showingAnswerSheetMatrix) {
                    answerSheetMatrixPopover
                        .presentationCompactAdaptation(.popover)
                }
            }

            // Anchor 3: Quick Translation Cycle + Consolidated Reader Toolbox (Aa / Ink / Slash / Clean-Retake)
            Button {
                withAnimation(EnglishMotion.micro) {
                    session.translationMode = session.translationMode.nextMode
                }
            } label: {
                Text(session.translationMode.shortLabel)
                    .font(.system(size: 11.5, weight: .bold))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5.5)
                    .background(session.translationMode == .visible ? EnglishPalette.logoBrownSoft(for: colorScheme) : EnglishPalette.subtleFill(for: colorScheme))
                    .foregroundStyle(session.translationMode == .visible ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.ink)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)

            let hasActiveTool = session.freehandInk.isDrawingEnabled || session.cleanRetakeMode || session.showThoughtGroupChunks || session.showingPassageSearch
            Button {
                session.showingToolboxPopover.toggle()
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: session.freehandInk.isDrawingEnabled ? "pencil.tip.crop.circle.fill" : "slider.horizontal.3")
                        .font(.system(size: 11.5, weight: .bold))
                    Text(session.freehandInk.isDrawingEnabled ? "圈画" : (session.cleanRetakeMode ? "无痕" : "工具"))
                        .font(.system(size: 11.5, weight: .semibold))
                }
                .padding(.horizontal, 8.5)
                .padding(.vertical, 5.5)
                .background(hasActiveTool ? EnglishPalette.logoBrownSoft(for: colorScheme) : EnglishPalette.subtleFill(for: colorScheme))
                .foregroundStyle(hasActiveTool ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.ink)
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .popover(isPresented: $bindableSession.showingToolboxPopover) {
                readerToolboxPopover(canToggleSplitAxis: canToggleSplitAxis)
                    .presentationCompactAdaptation(.popover)
            }

            // Anchor 4: Single Primary CTA (Submit / Next Sibling / Redo)
            if !session.isSubmitted {
                Button {
                    submitExam()
                } label: {
                    Text("交卷")
                        .font(.system(size: 12, weight: .bold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5.5)
                        .background(EnglishPalette.ink)
                        .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                        .clipShape(Capsule())
                }
                .buttonStyle(EnglishPressButtonStyle())
            } else {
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
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5.5)
                        .background(EnglishPalette.ink)
                        .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    withAnimation(EnglishMotion.snappy) {
                        session.resetSession(document: document)
                    }
                } label: {
                    Text("重刷")
                        .font(.system(size: 11.5, weight: .semibold))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5.5)
                        .englishInnerSurface(cornerRadius: EnglishRadius.lg)
                        .foregroundStyle(EnglishPalette.ink)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(EnglishPalette.surface)
        .overlay(alignment: .bottom) { Divider() }
    }

    private func readerToolboxPopover(canToggleSplitAxis: Bool) -> some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 12) {
                Text("精读辅助工具与排版")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(EnglishPalette.ink)

                // Quick Toggles Row (Search / Ink / Thought-Group / Split Axis / Protected Clean Retake)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 7), GridItem(.flexible(), spacing: 7)], spacing: 7) {
                    toolboxToggleButton(
                        icon: "magnifyingglass",
                        title: session.showingPassageSearch ? "页内查找 · 开" : "页内查找 (⌘F)",
                        isActive: session.showingPassageSearch
                    ) {
                        withAnimation(EnglishMotion.snappy) {
                            session.togglePassageSearch()
                        }
                        session.showingToolboxPopover = false
                    }

                    toolboxToggleButton(
                        icon: "pencil.tip",
                        title: session.freehandInk.isDrawingEnabled ? "手写圈画 · 开" : "手写圈画",
                        isActive: session.freehandInk.isDrawingEnabled
                    ) {
                        session.freehandInk.isDrawingEnabled.toggle()
                        if session.freehandInk.isDrawingEnabled {
                            session.cleanRetakeMode = false
                        }
                        session.showingToolboxPopover = false
                    }

                    toolboxToggleButton(
                        icon: "text.word.spacing",
                        title: session.showThoughtGroupChunks ? "意群切分 / · 开" : "意群切分 /",
                        isActive: session.showThoughtGroupChunks
                    ) {
                        session.showThoughtGroupChunks.toggle()
                    }

                    if canToggleSplitAxis {
                        toolboxToggleButton(
                            icon: session.preferSideBySideOnWideScreen ? "rectangle.split.2x1.fill" : "rectangle.split.1x2.fill",
                            title: session.preferSideBySideOnWideScreen ? "左右双栏" : "上下分屏",
                            isActive: false
                        ) {
                            withAnimation(EnglishMotion.snappy) {
                                session.preferSideBySideOnWideScreen.toggle()
                            }
                        }
                    }

                    toolboxToggleButton(
                        icon: "eraser.line.dashed",
                        title: session.cleanRetakeMode ? "退出无痕模式" : "无痕二刷（支持撤销）",
                        isActive: session.cleanRetakeMode
                    ) {
                        withAnimation(EnglishMotion.snappy) {
                            session.toggleCleanRetakeWithUndo()
                        }
                        session.showingToolboxPopover = false
                    }
                }

                Divider()

                // Typography Controls Inline
                HStack {
                    Text("字号与字体")
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundStyle(EnglishPalette.ink)
                    Spacer()
                    EnglishPlainMetaText(
                        text: "\(dataStore.englishFontStyle.displayName) · \(dataStore.englishFontSizeScale.pointPreview)",
                        highlight: true
                    )
                }

                HStack(spacing: 6) {
                    ForEach(EnglishFontSizeScale.allCases) { scale in
                        let active = dataStore.englishFontSizeScale == scale
                        Button {
                            EnglishHaptics.lightImpact()
                            withAnimation(EnglishMotion.micro) {
                                dataStore.updatePreferences(fontSizeScale: scale)
                            }
                        } label: {
                            VStack(spacing: 1) {
                                Text(scale.label)
                                    .font(.system(size: 12, weight: active ? .bold : .medium))
                                Text(scale.pointPreview)
                                    .font(.system(size: 9.5, design: .monospaced))
                                    .opacity(0.75)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                            .background(active ? EnglishPalette.ink : EnglishPalette.subtleFill(for: colorScheme))
                            .foregroundStyle(active ? EnglishPalette.invertedInk(for: colorScheme) : EnglishPalette.ink)
                            .clipShape(RoundedRectangle(cornerRadius: EnglishRadius.sm, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }

                VStack(spacing: 5) {
                    ForEach(EnglishFontStyle.allCases) { style in
                        let selected = dataStore.englishFontStyle == style
                        Button {
                            EnglishHaptics.lightImpact()
                            withAnimation(EnglishMotion.micro) {
                                dataStore.updatePreferences(fontStyle: style)
                                session.useSerifTypography = style.isSerifFamily
                            }
                        } label: {
                            HStack(spacing: 8) {
                                Text(style.displayName)
                                    .font(style.font(size: 14.5, weight: .bold))
                                EnglishPlainMetaText(text: style.shortTag, highlight: !selected)
                                Spacer()
                                if selected {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 11.5, weight: .bold))
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7.5)
                            .background(selected ? EnglishPalette.ink : EnglishPalette.subtleFill(for: colorScheme))
                            .foregroundStyle(selected ? EnglishPalette.invertedInk(for: colorScheme) : EnglishPalette.ink)
                            .clipShape(RoundedRectangle(cornerRadius: EnglishRadius.sm, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(14)
        }
        .frame(width: 336)
        .frame(maxHeight: 445)
    }

    private func toolboxToggleButton(icon: String, title: String, isActive: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 11.5, weight: .bold))
                Text(title)
                    .font(.system(size: 11.5, weight: isActive ? .bold : .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 8)
            .background(isActive ? EnglishPalette.logoBrownSoft(for: colorScheme) : EnglishPalette.subtleFill(for: colorScheme))
            .foregroundStyle(isActive ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.ink)
            .clipShape(RoundedRectangle(cornerRadius: EnglishRadius.sm, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var answerSheetMatrixPopover: some View {
        let qs = orderedQuestions
        let answeredCount = qs.filter {
            !(session.userAnswers[$0.number] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || !(session.subjectiveDrafts[$0.number] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }.count

        return VStack(alignment: .leading, spacing: 11) {
            HStack {
                Text("本篇答题卡")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(EnglishPalette.ink)
                Spacer()
                EnglishPlainMetaText(text: "已答 \(answeredCount)/\(qs.count) · 标记 \(session.flaggedQuestions.count)", highlight: true)
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 5), spacing: 6) {
                ForEach(qs) { q in
                    let ans = (session.userAnswers[q.number] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    let hasDraft = !(session.subjectiveDrafts[q.number] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    let done = !ans.isEmpty || hasDraft
                    let showAn = session.isAnalysisVisible(for: q.number)
                    let corr = showAn && done && AnswerEvaluator.isCorrect(userAnswer: ans, acceptedAnswers: q.acceptedAnswers)

                    ExamQuestionStatusPill(
                        number: q.number,
                        answerPreview: ans.isEmpty ? "草稿" : ans,
                        isAnswered: done,
                        isCurrent: session.currentQuestionNumber == q.number,
                        isFlagged: session.flaggedQuestions.contains(q.number),
                        showAnalysisResult: showAn,
                        isCorrect: corr,
                        compactGridCell: true
                    ) {
                        session.showingAnswerSheetMatrix = false
                        withAnimation(EnglishMotion.snappy) {
                            session.selectQuestion(q.number, in: document, forceScroll: true)
                        }
                    }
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

    private var gradedScore: (correct: Int, total: Int, weightedRatio: Double) {
        let questions = orderedQuestions
        guard !questions.isEmpty else { return (0, 0, 0) }
        var correct = 0
        var earnedUnits = 0.0
        for q in questions {
            let grpType = document.group(forQuestionNumber: q.number)?.type ?? .singleChoice
            if grpType == .subjective {
                let draft = (session.subjectiveDrafts[q.number] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if let rubricRatio = session.subjectiveRubricRatio(for: q.number) ?? dataStore.subjectiveRubricRatio(documentId: document.id, questionNumber: q.number) {
                    earnedUnits += rubricRatio
                    if rubricRatio >= 0.5 { correct += 1 }
                } else if !draft.isEmpty {
                    let eval = WritingKeyPhraseEvaluator.evaluate(draft: draft, explanation: q.explanation)
                    let autoRatio = eval.totalTracked > 0
                        ? min(0.95, max(0.55, 0.52 + 0.43 * (Double(eval.hitPhrases.count) / Double(eval.totalTracked))))
                        : 0.72
                    earnedUnits += autoRatio
                    correct += 1
                } else if AnswerEvaluator.isCorrect(userAnswer: session.userAnswers[q.number] ?? "", acceptedAnswers: q.acceptedAnswers) {
                    earnedUnits += 0.75
                    correct += 1
                }
            } else {
                if AnswerEvaluator.isCorrect(userAnswer: session.userAnswers[q.number] ?? "", acceptedAnswers: q.acceptedAnswers) {
                    earnedUnits += 1.0
                    correct += 1
                }
            }
        }
        let ratio = min(1.0, max(0.0, earnedUnits / Double(questions.count)))
        return (correct, questions.count, ratio)
    }

    private func submitExam() {
        session.clock.timerActive = false
        for grp in document.questionGroups where grp.type == .subjective {
            for q in grp.questions {
                if (session.userAnswers[q.number] ?? "").isEmpty,
                   !(session.subjectiveDrafts[q.number] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    session.userAnswers[q.number] = "[mastered]"
                }
            }
        }
        session.isSubmitted = true
        session.translationMode = .visible
        let score = gradedScore
        let wasStrictMock = (session.practiceMode == .timedMock && session.revealedQuestionNumbers.isEmpty)
        let record = AttemptRecord(
            documentId: document.id,
            documentTitle: "\(String(document.year)) · \(document.sectionName) (\(document.title))",
            sourceRaw: document.sourceType.badgeTitle,
            elapsedSeconds: max(1, session.clock.elapsedSeconds),
            correctCount: score.correct,
            totalCount: score.total,
            answers: session.userAnswers,
            practiceKind: wasStrictMock ? .strictTimedMock : .instantStudy,
            weightedScoreRatio: score.weightedRatio
        )
        dataStore.recordAttempt(record)

        if let currentQ = orderedQuestions.first(where: { $0.number == session.currentQuestionNumber }) {
            session.locateEvidence(for: currentQ, in: document)
        }
    }
}

// MARK: - 4. Shared Split Workspace Core (Reused by Single-Paper Practice AND Full-Mock Timed Exam!)

struct ExamWorkspaceSplitBodyView: View {
    let document: ArticleDocument
    var session: ExamSessionController
    let policy: ExamWorkspacePolicy
    var onSubmitSinglePaper: (() -> Void)? = nil
    var onAdvanceToNextMockSection: (() -> Void)? = nil

    @Environment(LibraryStore.self) private var library
    @Environment(EnglishDataStore.self) private var dataStore
    @Environment(\.colorScheme) private var colorScheme

    private var orderedQuestions: [QuestionItem] { document.allQuestions }
    private var studyAidsUnlocked: Bool { session.isSubmitted || !policy.lockStudyAidsBeforeSubmit }

    var body: some View {
        @Bindable var bindableSession = session

        GeometryReader { geo in
            let canUseWideSplit = geo.size.width >= 700
            let isWideLayout = canUseWideSplit && session.preferSideBySideOnWideScreen

            VStack(spacing: 0) {
                if ExamSessionController.isListeningDocument(document) {
                    listeningAudioControlBar(audioFilename: ExamSessionController.effectiveAudioFilename(for: document))
                    if studyAidsUnlocked && session.dictationStudio.isExpanded {
                        ListeningDictationStudioPanel(document: document, session: session)
                    }
                }

                if isWideLayout {
                    let totalWidth = geo.size.width
                    let leftWidth = max(340, min(totalWidth - 360, totalWidth * session.leftSplitRatio))
                    HStack(spacing: 0) {
                        ExamPassageReaderPane(document: document, session: session, policy: policy)
                            .frame(width: leftWidth)
                        horizontalSplitHandle(totalWidth: totalWidth)
                        unifiedPagedQuestionDock(bindableSession: bindableSession)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                } else {
                    let availableHeight = max(320, geo.size.height)
                    let dockHeight = min(
                        availableHeight * 0.74,
                        max(availableHeight * 0.30, availableHeight * session.mobileDockRatio)
                    )

                    VStack(spacing: 0) {
                        ExamPassageReaderPane(document: document, session: session, policy: policy)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)

                        verticalMobileSplitHandle(availableHeight: availableHeight)

                        unifiedPagedQuestionDock(bindableSession: bindableSession)
                            .frame(height: dockHeight)
                    }
                }
            }
        }
        .onChange(of: session.currentQuestionNumber) { _, newNum in
            session.selectQuestion(newNum, in: document, lockBeforeSubmit: policy.lockStudyAidsBeforeSubmit)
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
        #if os(iOS)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                let qs = orderedQuestions
                let curIdx = qs.firstIndex(where: { $0.number == session.currentQuestionNumber }) ?? 0
                Button("← 上一题") {
                    if curIdx > 0 {
                        session.selectQuestion(qs[curIdx - 1].number, in: document, lockBeforeSubmit: policy.lockStudyAidsBeforeSubmit)
                    }
                }
                .disabled(curIdx == 0)

                Button("下一题 →") {
                    if curIdx + 1 < qs.count {
                        session.selectQuestion(qs[curIdx + 1].number, in: document, lockBeforeSubmit: policy.lockStudyAidsBeforeSubmit)
                    }
                }
                .disabled(curIdx + 1 >= qs.count)

                Spacer()

                if studyAidsUnlocked, let q = qs.indices.contains(curIdx) ? qs[curIdx] : nil {
                    Button("定位原文") {
                        session.locateEvidence(for: q, in: document)
                    }
                }

                Button("收起") {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                }
                .fontWeight(.bold)
            }
        }
        #endif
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
                    .padding(.top, 10)
            }
        }
    }

    // MARK: - Listening Audio Control Bar (Isolated 1Hz Scrubber!)

    @ViewBuilder
    private func listeningAudioControlBar(audioFilename: String) -> some View {
        let ap = session.audioPlayer
        let isListeningPaper = document.sectionBadge.hasPrefix("L") || document.sectionBadge == "听" || document.questionTypeGroup.contains("听力")

        HStack(spacing: 8) {
            if ap.isAvailable {
                Button {
                    EnglishHaptics.lightImpact()
                    ap.togglePlayPause(in: document)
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
                    ap.skip(by: -5, in: document)
                } label: {
                    Image(systemName: "gobackward.5")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(EnglishPalette.ink)
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)

                Button {
                    ap.skip(by: 5, in: document)
                } label: {
                    Image(systemName: "goforward.5")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(EnglishPalette.ink)
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)

                ExamAudioScrubberSliderView(scrubber: ap.scrubber) { target in
                    ap.seek(to: target, in: document)
                }

                if ap.abLoopRange != nil {
                    Button {
                        ap.clearABLoop()
                    } label: {
                        Text("AB·停")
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

                if ap.isVirtualDialogueMode {
                    EnglishPlainMetaText(text: "离线多声线", highlight: true)
                }

                if policy.isFullMockAutoSequencing && !session.isSubmitted {
                    EnglishPlainMetaText(text: "播完自动切节", highlight: true)
                }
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

            if isListeningPaper && studyAidsUnlocked {
                Button {
                    withAnimation(EnglishMotion.snappy) {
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
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6.5)
        .background(EnglishPalette.surface)
        .overlay(alignment: .bottom) { Divider() }
    }

    // MARK: - Split Divider Handles

    private func verticalMobileSplitHandle(availableHeight: CGFloat) -> some View {
        HStack(spacing: 8) {
            HStack(spacing: 4) {
                splitPresetPill(title: "读文", targetRatio: 0.32)
                splitPresetPill(title: "同屏", targetRatio: 0.50)
                splitPresetPill(title: "做题", targetRatio: 0.68)
            }
            Spacer()
            Capsule()
                .fill(EnglishPalette.mutedInk(for: colorScheme).opacity(0.42))
                .frame(width: 34, height: 4)
            Spacer()
            EnglishPlainMetaText(text: "拖动调高")
        }
        .padding(.horizontal, 12)
        .frame(height: 28)
        .background(EnglishPalette.surface)
        .overlay(alignment: .top) { Divider() }
        .overlay(alignment: .bottom) { Divider() }
        .contentShape(Rectangle())
        .englishResizeCursor(horizontal: false)
        .onTapGesture(count: 2) {
            let resetVal: CGFloat = (document.sectionLayoutKey == "writing") ? 0.56 : 0.50
            withAnimation(EnglishMotion.snappy) {
                session.mobileDockRatio = resetVal
            }
            dataStore.setSplitRatio(forKey: "mobile_\(document.sectionLayoutKey)", ratio: Double(resetVal))
        }
        .gesture(
            DragGesture(coordinateSpace: .global)
                .onChanged { value in
                    let start = session.mobileDragStartRatio ?? session.mobileDockRatio
                    if session.mobileDragStartRatio == nil {
                        session.mobileDragStartRatio = session.mobileDockRatio
                    }
                    let delta = -value.translation.height / max(availableHeight, 1)
                    session.mobileDockRatio = min(0.74, max(0.30, start + delta))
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
            withAnimation(EnglishMotion.snappy) {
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
            .frame(width: 7)
            .overlay {
                Capsule()
                    .fill(EnglishPalette.mutedInk(for: colorScheme).opacity(0.42))
                    .frame(width: 3, height: 34)
            }
            .contentShape(Rectangle())
            .englishResizeCursor(horizontal: true)
            .onTapGesture(count: 2) {
                let resetVal: CGFloat = (document.sectionLayoutKey == "writing") ? 0.46 : 0.52
                withAnimation(EnglishMotion.snappy) {
                    session.leftSplitRatio = resetVal
                }
                dataStore.setSplitRatio(forKey: "wide_\(document.sectionLayoutKey)", ratio: Double(resetVal))
            }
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

    // MARK: - Unified Question Paging + Answering + Analysis Dock

    private func unifiedPagedQuestionDock(@Bindable bindableSession: ExamSessionController) -> some View {
        let questions = orderedQuestions
        let currentIdx = questions.firstIndex(where: { $0.number == session.currentQuestionNumber }) ?? 0
        let hasPrev = currentIdx > 0
        let hasNext = currentIdx + 1 < questions.count

        return VStack(spacing: 0) {
            HStack(spacing: 6) {
                Button {
                    guard hasPrev else { return }
                    withAnimation(EnglishMotion.snappy) {
                        session.selectQuestion(questions[currentIdx - 1].number, in: document, lockBeforeSubmit: policy.lockStudyAidsBeforeSubmit)
                    }
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 11.5, weight: .bold))
                        .frame(width: 28, height: 26)
                        .englishInnerSurface(cornerRadius: EnglishRadius.sm)
                        .foregroundStyle(hasPrev ? EnglishPalette.ink : EnglishPalette.mutedInk(for: colorScheme).opacity(0.38))
                }
                .buttonStyle(.plain)
                .disabled(!hasPrev)
                .keyboardShortcut(.leftArrow, modifiers: [.command])

                ScrollViewReader { stripProxy in
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 5) {
                            ForEach(questions) { q in
                                let ans = (session.userAnswers[q.number] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                                let hasDraft = !(session.subjectiveDrafts[q.number] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                let done = !ans.isEmpty || hasDraft
                                let showAn = session.isAnalysisVisible(for: q.number, lockBeforeSubmit: policy.lockStudyAidsBeforeSubmit)
                                let corr = showAn && done && AnswerEvaluator.isCorrect(userAnswer: ans, acceptedAnswers: q.acceptedAnswers)

                                ExamQuestionStatusPill(
                                    number: q.number,
                                    answerPreview: ans,
                                    isAnswered: done,
                                    isCurrent: session.currentQuestionNumber == q.number,
                                    isFlagged: session.flaggedQuestions.contains(q.number),
                                    showAnalysisResult: showAn,
                                    isCorrect: corr
                                ) {
                                    withAnimation(EnglishMotion.snappy) {
                                        session.selectQuestion(q.number, in: document, lockBeforeSubmit: policy.lockStudyAidsBeforeSubmit)
                                    }
                                }
                                .id("pill_\(q.number)")
                            }
                        }
                        .padding(.horizontal, 2)
                    }
                    .onChange(of: session.currentQuestionNumber) { _, qNum in
                        withAnimation(EnglishMotion.snappy) {
                            stripProxy.scrollTo("pill_\(qNum)", anchor: .center)
                        }
                    }
                }

                Button {
                    guard hasNext else { return }
                    withAnimation(EnglishMotion.snappy) {
                        session.selectQuestion(questions[currentIdx + 1].number, in: document, lockBeforeSubmit: policy.lockStudyAidsBeforeSubmit)
                    }
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11.5, weight: .bold))
                        .frame(width: 28, height: 26)
                        .englishInnerSurface(cornerRadius: EnglishRadius.sm)
                        .foregroundStyle(hasNext ? EnglishPalette.ink : EnglishPalette.mutedInk(for: colorScheme).opacity(0.38))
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

    private func singleQuestionAndAnalysisPage(
        question: QuestionItem,
        questionIndex: Int,
        totalQuestions: Int
    ) -> some View {
        let group = document.group(forQuestionNumber: question.number)
        let groupType = group?.type ?? .singleChoice
        let sharedOptions = group?.sharedOptions
        let userAnswer = session.userAnswers[question.number] ?? ""
        let showAnalysis = session.isAnalysisVisible(for: question.number, lockBeforeSubmit: policy.lockStudyAidsBeforeSubmit)
        let evidenceParaLabel = question.evidenceSentenceIds.first.flatMap { document.paragraphLabel(containingSentenceId: $0) }

        return ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 11) {
                    HStack(alignment: .center, spacing: 8) {
                        Text("Q\(question.number)")
                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(EnglishPalette.ink)
                            .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                            .clipShape(RoundedRectangle(cornerRadius: EnglishRadius.xs, style: .continuous))

                        EnglishPlainMetaText(text: "\(questionIndex + 1)/\(totalQuestions)")

                        if let pLabel = evidenceParaLabel, (showAnalysis || document.sectionBadge == "完" || document.sectionBadge == "译") {
                            EnglishPlainMetaText(text: "· 第 \(pLabel) 段", highlight: true)
                        }

                        Spacer()

                        if studyAidsUnlocked {
                            Button {
                                session.locateEvidence(for: question, in: document)
                            } label: {
                                HStack(spacing: 3) {
                                    Image(systemName: "scope")
                                        .font(.system(size: 11, weight: .bold))
                                    Text("定位")
                                        .font(.system(size: 11.5, weight: .semibold))
                                }
                                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                            }
                            .buttonStyle(.plain)
                        }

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
                            if policy.persistInProgressDrafts {
                                dataStore.saveInProgressExam(documentId: document.id, draft: session.currentDraftSnapshot())
                            }
                        } label: {
                            Image(systemName: isQBookmarked ? "bookmark.fill" : "bookmark")
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(isQBookmarked ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.mutedInk(for: colorScheme))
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
                            if !policy.lockStudyAidsBeforeSubmit {
                                Button {
                                    withAnimation(EnglishMotion.snappy) {
                                        session.toggleQuestionAnalysis(question, in: document)
                                    }
                                } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: showAnalysis ? "chevron.up.circle.fill" : "lightbulb.fill")
                                            .font(.system(size: 12))
                                        Text(showAnalysis ? "收起解析" : "查看答案与精析")
                                            .font(.system(size: 12.5, weight: .bold))
                                    }
                                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                }
                                .buttonStyle(.plain)
                            } else {
                                EnglishPlainMetaText(text: "全真模考计时中 · 交卷后解锁双语精析")
                            }

                            Spacer()

                            if let onAdvanceToNextMockSection, questionIndex + 1 == totalQuestions {
                                Button {
                                    onAdvanceToNextMockSection()
                                } label: {
                                    Text("进入下一节 ›")
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.top, 2)
                    }
                }
                .padding(13)
                .englishFlatCard(cornerRadius: EnglishRadius.md)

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
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(group.title)
                                .font(.system(size: 11.5, weight: .bold))
                                .foregroundStyle(EnglishPalette.ink)
                                .lineLimit(1)
                            Spacer(minLength: 4)
                            ForEach(badges, id: \.self) { badge in
                                EnglishPlainMetaText(text: badge, highlight: true)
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
                    .padding(.vertical, 7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .englishInnerSurface(cornerRadius: EnglishRadius.sm)
                }

                if let figName = group.imageFilename, !figName.isEmpty,
                   let swiftImg = ExamResourceLocator.swiftUIImage(filename: figName) {
                    Button {
                        session.zoomedFigure = ZoomableFigureItem(filename: figName)
                    } label: {
                        VStack(spacing: 4) {
                            swiftImg
                                .resizable()
                                .scaledToFit()
                                .frame(maxWidth: .infinity, maxHeight: 250)
                                .padding(6)
                                .background(Color.white)
                                .clipShape(RoundedRectangle(cornerRadius: EnglishRadius.sm, style: .continuous))
                            EnglishPlainMetaText(text: "题组原卷图表 · 轻触放大核对空位")
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Question Input Controls (Borderless Inner Hierarchy + Debounced Spellcheck)

    @ViewBuilder
    private func questionInputControls(
        group: QuestionGroup?,
        groupType: QuestionGroupType,
        sharedOptions: [QuestionOption]?,
        question: QuestionItem,
        userAnswer: String,
        showAnalysis: Bool
    ) -> some View {
        let persistStore = policy.persistInProgressDrafts ? dataStore : nil

        if group?.isYesNoNotGiven == true {
            HStack(spacing: 8) {
                ForEach(["YES", "NO", "NOT GIVEN"], id: \.self) { item in
                    compactJudgmentPill(label: item, question: question, userAnswer: userAnswer, showAnalysis: showAnalysis)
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
                            chineseText: (showAnalysis || (studyAidsUnlocked && session.translationMode == .visible)) ? parts.chinese : nil,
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
                        bankedClozeInteractiveMatrix(options: opts, question: question, userAnswer: userAnswer)
                    } else if let group, group.isListOfHeadingsGroup {
                        eliminativeHeadingsOverviewBar(group: group, currentQuestion: question)
                    }
                    ForEach(opts) { opt in
                        let parts = opt.splitBilingualParts
                        objectiveOptionButton(
                            key: opt.key,
                            englishText: parts.english,
                            chineseText: (showAnalysis || (studyAidsUnlocked && session.translationMode == .visible)) ? parts.chinese : nil,
                            question: question,
                            userAnswer: userAnswer,
                            showAnalysis: showAnalysis
                        )
                    }
                }

            case .tfng:
                HStack(spacing: 8) {
                    ForEach(["TRUE", "FALSE", "NOT GIVEN"], id: \.self) { item in
                        compactJudgmentPill(label: item, question: question, userAnswer: userAnswer, showAnalysis: showAnalysis)
                    }
                }

            case .gapFill:
                VStack(alignment: .leading, spacing: 8) {
                    if let group, group.isSummaryCompletionGroup {
                        inlineSummaryCompletionParagraphCard(group: group, currentQuestionNumber: question.number)
                    }
                    TextField(
                        "输入填空答案（支持键盘上方 ← 上一题 / 下一题 → 快切）...",
                        text: Binding(
                            get: { session.userAnswers[question.number] ?? "" },
                            set: { session.setAnswer($0, for: question.number, in: document, dataStore: persistStore) }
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
                let spellingIssues: [WritingSpellingIssue] = (isWritingSection && studyAidsUnlocked)
                    ? (session.debouncedSpellingIssuesByQ[question.number] ?? [])
                    : []

                VStack(alignment: .leading, spacing: 8) {
                    if document.sectionBadge == "口" {
                        IELTSSpeakingStudioPanel(
                            documentId: document.id,
                            questionNumber: question.number,
                            sp: session.speakingStudio
                        )
                    }

                    TextField(
                        isWritingSection
                            ? "在此撰写英文作文草稿（500ms 后台防抖保存 + 350ms 离线拼写校验）..."
                            : "在此输入你的试译草稿（自动防抖同步 iCloud）...",
                        text: Binding(
                            get: { session.subjectiveDrafts[question.number] ?? "" },
                            set: {
                                session.setSubjectiveDraft(
                                    $0,
                                    for: question.number,
                                    isWritingSection: isWritingSection,
                                    documentId: document.id,
                                    dataStore: persistStore
                                )
                            }
                        ),
                        axis: .vertical
                    )
                    .lineLimit(4...9)
                    .font(.system(size: 13.5))
                    .padding(10)
                    .englishInnerSurface(cornerRadius: EnglishRadius.sm)
                    .disabled(session.isSubmitted)

                    if isWritingSection {
                        HStack(spacing: 8) {
                            EnglishPlainMetaText(text: "词数 \(enWordCount)", highlight: enWordCount > 0)
                            EnglishPlainMetaText(text: "· \(writingWordTargetHint)")
                            Spacer()
                            if studyAidsUnlocked {
                                Button {
                                    let qNum = question.number
                                    library.pendingWritingInsertCallback = { inserted in
                                        let cur = (session.subjectiveDrafts[qNum] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                                        let next = cur.isEmpty ? inserted : "\(cur)\n\(inserted)"
                                        session.setSubjectiveDraft(next, for: qNum, isWritingSection: true, documentId: document.id, dataStore: persistStore)
                                    }
                                    library.showingWritingVault = true
                                } label: {
                                    Text("+ 高分句式夹 ›")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        if !spellingIssues.isEmpty {
                            VStack(alignment: .leading, spacing: 5) {
                                EnglishPlainMetaText(text: "离线拼写检测 · 发现 \(spellingIssues.count) 处笔误（点建议词修正）", highlight: true)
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
                                                    let fixed = WritingOfflineSpellChecker.replacingWord(issue.word, with: topFix, in: cur)
                                                    session.setSubjectiveDraft(fixed, for: question.number, isWritingSection: true, documentId: document.id, dataStore: persistStore)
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
                                    }
                                }
                            }
                            .padding(8.5)
                            .englishInnerSurface(cornerRadius: EnglishRadius.sm)
                        }
                    }

                    if !policy.lockStudyAidsBeforeSubmit {
                        HStack(spacing: 8) {
                            subjectiveSelfEvalButton(title: "准确掌握 · 看解析", storedValue: "[mastered]", isSelected: userAnswer == "[mastered]", question: question)
                            subjectiveSelfEvalButton(title: "需重点复盘 · 看解析", storedValue: "[review]", isSelected: userAnswer == "[review]", question: question)
                        }
                    }
                }
            }
        }
    }

    private func compactJudgmentPill(label: String, question: QuestionItem, userAnswer: String, showAnalysis: Bool) -> some View {
        let isSelected = AnswerEvaluator.normalize(userAnswer) == AnswerEvaluator.normalize(label)
        let isAccepted = question.acceptedAnswers.contains { AnswerEvaluator.normalize($0) == AnswerEvaluator.normalize(label) }
        let persistStore = policy.persistInProgressDrafts ? dataStore : nil

        let bg: Color = {
            if showAnalysis {
                if isAccepted { return EnglishPalette.ink }
                if isSelected { return EnglishPalette.logoBrownSoft(for: colorScheme) }
            }
            return isSelected ? EnglishPalette.ink : EnglishPalette.subtleFill(for: colorScheme)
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
            withAnimation(EnglishMotion.micro) {
                session.setAnswer(
                    label,
                    for: question.number,
                    in: document,
                    dataStore: persistStore,
                    autoLocateInInstantMode: !policy.lockStudyAidsBeforeSubmit
                )
            }
        } label: {
            HStack(spacing: 4) {
                Text(label)
                    .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
                if showAnalysis {
                    if isAccepted {
                        Image(systemName: "checkmark.circle.fill").font(.system(size: 12, weight: .bold))
                    } else if isSelected {
                        Image(systemName: "xmark.circle.fill").font(.system(size: 12, weight: .bold))
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .padding(.horizontal, 6)
            .background(bg)
            .foregroundStyle(fg)
            .clipShape(RoundedRectangle(cornerRadius: EnglishRadius.sm, style: .continuous))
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
        let persistStore = policy.persistInProgressDrafts ? dataStore : nil

        let bg: Color = {
            if showAnalysis {
                if isAccepted { return EnglishPalette.ink }
                if isSelected { return EnglishPalette.logoBrownSoft(for: colorScheme) }
            }
            return isSelected ? EnglishPalette.ink : EnglishPalette.subtleFill(for: colorScheme)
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
            withAnimation(EnglishMotion.micro) {
                session.setAnswer(
                    key,
                    for: question.number,
                    in: document,
                    dataStore: persistStore,
                    autoLocateInInstantMode: !policy.lockStudyAidsBeforeSubmit
                )
            }
        } label: {
            HStack(alignment: .top, spacing: 9) {
                Text(key)
                    .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                    .frame(minWidth: 20, alignment: .leading)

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
                        Image(systemName: "checkmark.circle.fill").font(.system(size: 14, weight: .bold))
                    } else if isSelected {
                        Image(systemName: "xmark.circle.fill").font(.system(size: 14, weight: .bold))
                    }
                }
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 9.5)
            .background(bg)
            .foregroundStyle(fg)
            .clipShape(RoundedRectangle(cornerRadius: EnglishRadius.sm, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func subjectiveSelfEvalButton(title: String, storedValue: String, isSelected: Bool, question: QuestionItem) -> some View {
        let persistStore = policy.persistInProgressDrafts ? dataStore : nil
        return Button {
            guard !session.isSubmitted else { return }
            withAnimation(EnglishMotion.micro) {
                session.revealedQuestionNumbers.insert(question.number)
                if storedValue == "[review]" {
                    session.flaggedQuestions.insert(question.number)
                }
                session.setAnswer(storedValue, for: question.number, in: document, dataStore: persistStore)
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
                .clipShape(RoundedRectangle(cornerRadius: EnglishRadius.sm, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Banked Cloze, List of Headings Eliminative Bar & Summary Gap-Fill (Borderless Inner Surfaces)

    @ViewBuilder
    private func bankedClozeInteractiveMatrix(options: [QuestionOption], question: QuestionItem, userAnswer: String) -> some View {
        let persistStore = policy.persistInProgressDrafts ? dataStore : nil
        let usedMap: [String: Int] = {
            var m: [String: Int] = [:]
            for (qn, val) in session.userAnswers {
                let k = val.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                if !k.isEmpty { m[k] = qn }
            }
            return m
        }()

        VStack(alignment: .leading, spacing: 7) {
            EnglishPlainMetaText(text: "十五选十词库消去板（点词填入 · 点右侧标词性）", highlight: true)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                ForEach(options) { opt in
                    let wordOnly = opt.splitBilingualParts.english
                    let assignedQ = usedMap[opt.key.uppercased()]
                    let isCurrentPick = AnswerEvaluator.normalize(userAnswer) == AnswerEvaluator.normalize(opt.key)
                    let isUsedElsewhere = (assignedQ != nil && assignedQ != question.number)
                    let posTag = session.wordBankPOSTags[opt.key] ?? ""

                    HStack(spacing: 4) {
                        Button {
                            guard !session.isSubmitted else { return }
                            withAnimation(EnglishMotion.micro) {
                                session.setAnswer(opt.key, for: question.number, in: document, dataStore: persistStore)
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
                            persistStore?.saveInProgressExam(documentId: document.id, draft: session.currentDraftSnapshot())
                        } label: {
                            Text(posTag.isEmpty ? "词性" : posTag)
                                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                .padding(.horizontal, 4.5)
                                .padding(.vertical, 2)
                                .background(posTag.isEmpty ? Color.clear : EnglishPalette.logoBrownSoft(for: colorScheme))
                                .foregroundStyle(posTag.isEmpty ? EnglishPalette.mutedInk(for: colorScheme) : EnglishPalette.logoBrown(for: colorScheme))
                                .clipShape(RoundedRectangle(cornerRadius: EnglishRadius.xs, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 6.5)
                    .padding(.vertical, 6)
                    .background(isCurrentPick ? EnglishPalette.ink : EnglishPalette.surface)
                    .clipShape(RoundedRectangle(cornerRadius: EnglishRadius.sm, style: .continuous))
                }
            }
        }
        .padding(10)
        .englishInnerSurface(cornerRadius: EnglishRadius.sm)
    }

    @ViewBuilder
    private func eliminativeHeadingsOverviewBar(group: QuestionGroup, currentQuestion: QuestionItem) -> some View {
        let opts = group.sharedOptions ?? []
        let persistStore = policy.persistInProgressDrafts ? dataStore : nil
        let assignedMap: [String: Int] = {
            var m: [String: Int] = [:]
            for q in group.questions {
                let val = (session.userAnswers[q.number] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                if !val.isEmpty { m[val] = q.number }
            }
            return m
        }()

        VStack(alignment: .leading, spacing: 6) {
            EnglishPlainMetaText(text: "List of Headings 消去栏（已用编号自动划线）", highlight: true)
            WordFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                ForEach(opts) { opt in
                    let assignedQ = assignedMap[opt.key.lowercased()]
                    let isCurrent = assignedQ == currentQuestion.number
                    let isUsedElsewhere = (assignedQ != nil && !isCurrent)
                    Button {
                        guard !session.isSubmitted else { return }
                        session.setAnswer(opt.key, for: currentQuestion.number, in: document, dataStore: persistStore)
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
                        .background(isCurrent ? EnglishPalette.ink : EnglishPalette.surface)
                        .foregroundStyle(isCurrent ? EnglishPalette.invertedInk(for: colorScheme) : (isUsedElsewhere ? EnglishPalette.mutedInk(for: colorScheme) : EnglishPalette.ink))
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(9)
        .englishInnerSurface(cornerRadius: EnglishRadius.sm)
    }

    @ViewBuilder
    private func inlineSummaryCompletionParagraphCard(group: QuestionGroup, currentQuestionNumber: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            EnglishPlainMetaText(text: "Summary 摘要连贯视图（点选任意题号切换当前空位）", highlight: true)
            VStack(alignment: .leading, spacing: 4) {
                ForEach(group.questions) { q in
                    let ans = (session.userAnswers[q.number] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    let active = q.number == currentQuestionNumber
                    Button {
                        session.selectQuestion(q.number, in: document, forceScroll: false, lockBeforeSubmit: policy.lockStudyAidsBeforeSubmit)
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
                        .background(
                            RoundedRectangle(cornerRadius: EnglishRadius.xs, style: .continuous)
                                .fill(active ? EnglishPalette.logoBrownSoft(for: colorScheme).opacity(0.6) : Color.clear)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(9)
        .englishInnerSurface(cornerRadius: EnglishRadius.sm)
    }

    // MARK: - In-Place Analysis Card & Post-Submit Blind-Spot Word Harvester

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
                    Text("高亮证据句")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                }
                .buttonStyle(.plain)
            }

            if !question.paraphrases.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(question.paraphrases, id: \.questionPhrase) { pair in
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            EnglishPlainMetaText(text: "同义替换", highlight: true)
                            Text("\(pair.questionPhrase) ↔ \(pair.passagePhrase)")
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(EnglishPalette.ink)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .englishEditorialLeftRule(useAccent: true, fillBackground: true)
            }

            Divider()

            if groupType == .subjective && document.sectionBadge != "口" {
                WritingCritiqueAndStructureView(document: document, question: question, session: session)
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
                        withAnimation(EnglishMotion.snappy) {
                            session.selectQuestion(questions[questionIndex + 1].number, in: document, lockBeforeSubmit: policy.lockStudyAidsBeforeSubmit)
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Text("下一题（Q\(questions[questionIndex + 1].number)）")
                            Image(systemName: "arrow.right")
                        }
                        .font(.system(size: 13, weight: .bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9.5)
                        .englishInnerSurface(cornerRadius: EnglishRadius.sm)
                        .foregroundStyle(EnglishPalette.ink)
                    }
                    .buttonStyle(EnglishPressButtonStyle())
                } else if !session.isSubmitted, let onSubmitSinglePaper {
                    Button {
                        onSubmitSinglePaper()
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
                        .clipShape(RoundedRectangle(cornerRadius: EnglishRadius.sm, style: .continuous))
                    }
                    .buttonStyle(EnglishPressButtonStyle())
                } else if let onAdvanceToNextMockSection {
                    Button {
                        onAdvanceToNextMockSection()
                    } label: {
                        HStack(spacing: 5) {
                            Text("查看下一节复盘")
                            Image(systemName: "arrow.right.circle.fill")
                        }
                        .font(.system(size: 13, weight: .bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9.5)
                        .background(EnglishPalette.ink)
                        .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                        .clipShape(RoundedRectangle(cornerRadius: EnglishRadius.sm, style: .continuous))
                    }
                    .buttonStyle(EnglishPressButtonStyle())
                } else if !policy.isFullMockAutoSequencing, let nextDoc = library.nextSiblingSection(after: document) {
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
                        .clipShape(RoundedRectangle(cornerRadius: EnglishRadius.sm, style: .continuous))
                    }
                    .buttonStyle(EnglishPressButtonStyle())
                }
            }
            .padding(.top, 4)
        }
        .padding(13)
        .englishFlatCard(cornerRadius: EnglishRadius.md, highlightBorder: true)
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
                    Text("本篇错题盲区考纲词（\(candidates.count) 词待收）")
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
                        session.showToast("已一键收入 \(candidates.count) 个盲区词至生词本")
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
                        withAnimation(EnglishMotion.micro) {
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
                        EnglishPlainMetaText(text: "Q\(cand.sourceQuestionNumber)", highlight: true)
                            .frame(width: 28, alignment: .leading)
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
                            session.showToast("已收入生词本：\(cand.lemma)")
                        } label: {
                            Text("+ 生词本")
                                .font(.system(size: 11, weight: .bold))
                                .padding(.horizontal, 8.5)
                                .padding(.vertical, 4)
                                .englishInnerSurface(cornerRadius: EnglishRadius.lg)
                                .foregroundStyle(EnglishPalette.ink)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.vertical, 2.5)
                }
            }
            .padding(13)
            .englishFlatCard(cornerRadius: EnglishRadius.md)
        }
    }

    // MARK: - Keyboard Shortcuts (iPad / Mac)

    @ViewBuilder
    private var keyboardShortcutBridgeButtons: some View {
        let qs = orderedQuestions
        let curIdx = qs.firstIndex(where: { $0.number == session.currentQuestionNumber }) ?? 0
        let activeQ = qs.indices.contains(curIdx) ? qs[curIdx] : nil
        let activeGroup = activeQ.flatMap { document.group(forQuestionNumber: $0.number) }
        let isTypingQuestion = (activeGroup?.type == .gapFill || activeGroup?.type == .subjective)
        let persistStore = policy.persistInProgressDrafts ? dataStore : nil

        ZStack {
            if studyAidsUnlocked {
                Button("") {
                    withAnimation(EnglishMotion.snappy) {
                        session.togglePassageSearch()
                    }
                }
                .keyboardShortcut("f", modifiers: [.command])

                Button("") {
                    session.translationMode = session.translationMode.nextMode
                }
                .keyboardShortcut("t", modifiers: [.command])

                Button("") {
                    if let q = activeQ {
                        session.toggleQuestionAnalysis(q, in: document)
                    }
                }
                .keyboardShortcut("e", modifiers: [.command])

                Button("") {
                    session.toggleCleanRetakeWithUndo()
                }
                .keyboardShortcut("m", modifiers: [.command])
            }

            if !isTypingQuestion {
                Button("") {
                    if curIdx > 0 {
                        session.selectQuestion(qs[curIdx - 1].number, in: document, lockBeforeSubmit: policy.lockStudyAidsBeforeSubmit)
                    }
                }
                .keyboardShortcut("[", modifiers: [])

                Button("") {
                    if curIdx + 1 < qs.count {
                        session.selectQuestion(qs[curIdx + 1].number, in: document, lockBeforeSubmit: policy.lockStudyAidsBeforeSubmit)
                    }
                }
                .keyboardShortcut("]", modifiers: [])

                if session.audioPlayer.isAvailable {
                    Button("") {
                        session.audioPlayer.togglePlayPause(in: document)
                    }
                    .keyboardShortcut(.space, modifiers: [])
                }

                if !session.isSubmitted, let q = activeQ {
                    ForEach(Array(["A", "B", "C", "D"].enumerated()), id: \.offset) { idx, letter in
                        Button("") {
                            let opts = q.options ?? activeGroup?.sharedOptions ?? []
                            if opts.contains(where: { $0.key.uppercased() == letter }) {
                                session.setAnswer(letter, for: q.number, in: document, dataStore: persistStore)
                            }
                        }
                        .keyboardShortcut(KeyEquivalent(Character("\(idx + 1)")), modifiers: [])
                    }

                    Button("") {
                        if activeGroup?.isYesNoNotGiven == true {
                            session.setAnswer("YES", for: q.number, in: document, dataStore: persistStore)
                        } else if activeGroup?.type == .tfng {
                            session.setAnswer("TRUE", for: q.number, in: document, dataStore: persistStore)
                        }
                    }
                    .keyboardShortcut("t", modifiers: [])

                    Button("") {
                        if activeGroup?.isYesNoNotGiven == true {
                            session.setAnswer("NO", for: q.number, in: document, dataStore: persistStore)
                        } else if activeGroup?.type == .tfng {
                            session.setAnswer("FALSE", for: q.number, in: document, dataStore: persistStore)
                        }
                    }
                    .keyboardShortcut("f", modifiers: [])

                    Button("") {
                        if activeGroup?.isYesNoNotGiven == true || activeGroup?.type == .tfng {
                            session.setAnswer("NOT GIVEN", for: q.number, in: document, dataStore: persistStore)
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

    private var writingWordTargetHint: String {
        if document.sourceType == .ielts { return document.sectionBadge == "W1" ? "建议 160–190 词" : "建议 260–290 词" }
        if document.sourceType == .cet4 { return "120–180 词" }
        if document.sourceType == .cet6 { return "150–200 词" }
        if document.sectionName.contains("Part A") { return "90–120 词" }
        if document.sourceType == .kaoyan2 { return "150–180 词" }
        return "160–200 词"
    }
}
