import Foundation
import Observation

enum MainTabItem: Int, CaseIterable, Identifiable {
    case vocab = 0
    case questionBank = 1
    case grammar = 2
    case profile = 3

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .vocab: return "单词"
        case .questionBank: return "题库"
        case .grammar: return "语法"
        case .profile: return "我的"
        }
    }

    var icon: String {
        switch self {
        case .vocab: return "character.book.closed"
        case .questionBank: return "doc.text.magnifyingglass"
        case .grammar: return "text.book.closed"
        case .profile: return "person.crop.circle"
        }
    }
}

enum ExamBrowseDimension: String, CaseIterable, Identifiable {
    case byYear = "按年份"
    case byQuestionType = "按题型"

    var id: String { rawValue }
}

enum ExamNotebookSheetKind: String, CaseIterable, Identifiable {
    case wrongQuestions = "真题错题本"
    case bookmarkedQuestions = "重点收藏题"
    case savedSentences = "真题长难句本"

    var id: String { rawValue }
}

struct QuestionTypeSectionGroup: Identifiable {
    let groupTitle: String
    let papers: [ArticleDocument]
    var id: String { groupTitle }
}

struct ExamCorpusHit: Identifiable, Hashable, Sendable {
    let id: String
    let docId: String
    let sourceBadge: String
    let paragraphId: String
    let sentenceId: String
    let sentenceText: String
    let translation: String
}

struct YearScaledScoreSummary {
    let earnedPoints: Double
    let attemptedMaxPoints: Double
    let fullPaperPoints: Double
    let completedSections: Int
    let totalSections: Int
}

struct IELTSTestBandSummary: Identifiable {
    let testNumber: Int
    let readingCompleted: Int
    let readingTotalSections: Int
    let readingCorrect: Int
    let readingAttemptedQuestions: Int
    let readingBand: Double?
    let listeningCompleted: Int
    let listeningTotalSections: Int
    let listeningCorrect: Int
    let listeningAttemptedQuestions: Int
    let listeningBand: Double?
    let firstReadingDoc: ArticleDocument?
    let firstListeningDoc: ArticleDocument?

    var id: Int { testNumber }

    var hasAnyAttempt: Bool {
        readingCompleted > 0 || listeningCompleted > 0
    }
}

struct CETSetScoreSummary: Identifiable {
    let setKey: String
    let month: Int
    let setNumber: Int
    let displayTitle: String
    let earned710: Double
    let attemptedMax710: Double
    let fullMax710: Double
    let projected710: Double?
    let completedSections: Int
    let totalSections: Int
    let docs: [ArticleDocument]

    var id: String { setKey }
}

enum VocabFrontHintMode: String, CaseIterable, Identifiable {
    case cloze = "原句挖空"
    case example = "原句高亮"
    case blind = "纯词盲背"

    var id: String { rawValue }

    var nextMode: VocabFrontHintMode {
        switch self {
        case .cloze: return .example
        case .example: return .blind
        case .blind: return .cloze
        }
    }
}

struct QuestionTypeWeaknessStat: Identifiable, Sendable {
    let id: String
    let subjectTitle: String
    let typeTitle: String
    let attemptedCount: Int
    let correctCount: Int
    let activeWrongCount: Int

    var accuracyPercentage: Int {
        guard attemptedCount > 0 else { return 0 }
        return Int((Double(correctCount) / Double(attemptedCount) * 100.0).rounded())
    }
}

@MainActor
@Observable
final class WrongQuestionDrillController: Identifiable {
    let id = UUID()
    let title: String
    var items: [AggregatedExamQuestionItem]
    var currentIndex: Int = 0
    var selections: [String: String] = [:]
    var revealedKeys: Set<String> = []
    var archivedInThisSession: Set<String> = []

    init(title: String, items: [AggregatedExamQuestionItem]) {
        self.title = title
        self.items = items
    }

    var isFinished: Bool {
        currentIndex >= items.count
    }

    var currentItem: AggregatedExamQuestionItem? {
        guard currentIndex < items.count else { return nil }
        return items[currentIndex]
    }

    var correctCount: Int {
        items.filter { item in
            guard let ans = selections[item.key] else { return false }
            return AnswerEvaluator.isCorrect(userAnswer: ans, acceptedAnswers: item.question.acceptedAnswers)
        }.count
    }
}

struct MockSectionBreakdownRow: Identifiable, Sendable {
    let id: String
    let sectionBadge: String
    let sectionName: String
    let correct: Int
    let total: Int
    let elapsedSeconds: Int
    let earnedScaled: Double
    let maxScaled: Double
}

@MainActor
@Observable
final class MockExamSessionController: Identifiable {
    let id = UUID()
    let title: String
    let subtitle: String
    let docs: [ArticleDocument]
    let totalMinutes: Int

    var activeDocIndex: Int = 0
    var elapsedByDoc: [String: Int] = [:]
    var isSubmitted: Bool = false
    var showingReportSheet: Bool = false
    var showingAnswerSheetMatrix: Bool = false

    /// Isolated 1Hz countdown clock — prevents 1s timer ticks from re-rendering the passage & question panes!
    let clock: ExamClockState

    /// Shared per-section ExamSessionController pool so Full-Mock reuses the exact single-paper workspace core!
    private var sectionSessions: [String: ExamSessionController] = [:]

    init(title: String, subtitle: String, docs: [ArticleDocument], totalMinutes: Int) {
        self.title = title
        self.subtitle = subtitle
        self.docs = docs
        self.totalMinutes = totalMinutes
        self.clock = ExamClockState(recommendedMinutes: totalMinutes)
    }

    var activeDocument: ArticleDocument {
        docs[min(max(0, activeDocIndex), docs.count - 1)]
    }

    func sectionSession(for doc: ArticleDocument, useSerif: Bool = true) -> ExamSessionController {
        if let existing = sectionSessions[doc.id] {
            return existing
        }
        let created = ExamSessionController(document: doc, useSerif: useSerif)
        created.practiceMode = .timedMock
        created.translationMode = isSubmitted ? .visible : .hidden
        created.isSubmitted = isSubmitted
        sectionSessions[doc.id] = created
        return created
    }

    func answeredCount(for doc: ArticleDocument) -> Int {
        guard let sess = sectionSessions[doc.id] else { return 0 }
        return doc.allQuestions.filter {
            !(sess.userAnswers[$0.number] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || !(sess.subjectiveDrafts[$0.number] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }.count
    }

    var totalQuestionCount: Int {
        docs.reduce(0) { $0 + $1.allQuestions.count }
    }

    var answeredQuestionCount: Int {
        docs.reduce(0) { $0 + answeredCount(for: $1) }
    }

    func stopAllAudio() {
        for s in sectionSessions.values {
            s.audioPlayer.stop()
            s.speakingStudio.stopAll()
        }
    }

    func switchSection(to newIndex: Int, autoPlayIfListening: Bool, useSerif: Bool = true) {
        let clamped = min(max(0, newIndex), max(0, docs.count - 1))
        if clamped != activeDocIndex {
            sectionSessions[activeDocument.id]?.audioPlayer.stop()
            activeDocIndex = clamped
        }
        prepareAudioForActiveSection(autoPlayIfListening: autoPlayIfListening, useSerif: useSerif)
    }

    func prepareAudioForActiveSection(autoPlayIfListening: Bool = false, useSerif: Bool = true) {
        let doc = activeDocument
        let sess = sectionSession(for: doc, useSerif: useSerif)
        let isListening = (doc.audioFilename?.isEmpty == false) || doc.sectionBadge.hasPrefix("L") || doc.sectionBadge == "听" || doc.questionTypeGroup.contains("听力")
        if isListening {
            let fname = (doc.audioFilename?.isEmpty == false) ? (doc.audioFilename ?? "") : "virtual_\(doc.id).mp3"
            sess.audioPlayer.prepareIfNeeded(
                filename: fname,
                paperTitle: "\(doc.displayYearOrBookLabel) · \(doc.sectionName)",
                document: doc
            )
            sess.audioPlayer.didFinishTrackNaturally = false
            if autoPlayIfListening && sess.audioPlayer.isAvailable && !sess.audioPlayer.isPlaying && !isSubmitted {
                sess.audioPlayer.togglePlayPause(in: doc)
            }
        } else {
            sess.audioPlayer.stop()
        }
    }

    func tickOneSecond(useSerif: Bool = true) {
        let doc = activeDocument
        let sess = sectionSession(for: doc, useSerif: useSerif)
        sess.audioPlayer.refreshProgress(in: doc)
        if !isSubmitted && sess.audioPlayer.didFinishTrackNaturally {
            sess.audioPlayer.didFinishTrackNaturally = false
            if activeDocIndex + 1 < docs.count {
                switchSection(to: activeDocIndex + 1, autoPlayIfListening: docs[activeDocIndex + 1].audioFilename != nil, useSerif: useSerif)
            }
        }
        guard !isSubmitted, clock.timerActive else { return }
        clock.tickOneSecond(isSubmitted: false)
        elapsedByDoc[doc.id, default: 0] += 1
    }

    func effectiveSectionRatio(for d: ArticleDocument, session sess: ExamSessionController?, dataStore: EnglishDataStore? = nil) -> (correct: Int, ratio: Double) {
        let qs = d.allQuestions
        guard !qs.isEmpty else { return (0, 0) }
        let secAns = sess?.userAnswers ?? [:]
        let secDrafts = sess?.subjectiveDrafts ?? [:]
        var earnedUnits = 0.0
        var corrCount = 0

        for q in qs {
            let grpType = d.group(forQuestionNumber: q.number)?.type ?? .singleChoice
            if grpType == .subjective {
                let draft = (secDrafts[q.number] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if let rubricRatio = sess?.subjectiveRubricRatio(for: q.number) ?? dataStore?.subjectiveRubricRatio(documentId: d.id, questionNumber: q.number) {
                    earnedUnits += rubricRatio
                    if rubricRatio >= 0.5 { corrCount += 1 }
                } else if !draft.isEmpty {
                    let eval = WritingKeyPhraseEvaluator.evaluate(draft: draft, explanation: q.explanation)
                    let autoRatio = eval.totalTracked > 0
                        ? min(0.95, max(0.55, 0.52 + 0.43 * (Double(eval.hitPhrases.count) / Double(eval.totalTracked))))
                        : 0.72
                    earnedUnits += autoRatio
                    corrCount += 1
                } else if AnswerEvaluator.isCorrect(userAnswer: secAns[q.number] ?? "", acceptedAnswers: q.acceptedAnswers) {
                    earnedUnits += 0.75
                    corrCount += 1
                }
            } else {
                if AnswerEvaluator.isCorrect(userAnswer: secAns[q.number] ?? "", acceptedAnswers: q.acceptedAnswers) {
                    earnedUnits += 1.0
                    corrCount += 1
                }
            }
        }
        return (corrCount, min(1.0, max(0.0, earnedUnits / Double(qs.count))))
    }

    func submitAll(dataStore: EnglishDataStore, library: LibraryStore) {
        guard !isSubmitted else { return }
        stopAllAudio()
        clock.timerActive = false
        isSubmitted = true
        for d in docs {
            let sess = sectionSession(for: d, useSerif: dataStore.preferSerifPassageFont)
            var secAnswers = sess.userAnswers
            let secDrafts = sess.subjectiveDrafts
            for g in d.questionGroups where g.type == .subjective {
                for q in g.questions {
                    if (secAnswers[q.number] ?? "").isEmpty,
                       !(secDrafts[q.number] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        secAnswers[q.number] = "[mastered]"
                    }
                }
            }
            sess.userAnswers = secAnswers
            sess.isSubmitted = true
            sess.translationMode = .visible
            if let curQ = d.allQuestions.first(where: { $0.number == sess.currentQuestionNumber }) {
                sess.locateEvidence(for: curQ, in: d)
            }

            let qs = d.allQuestions
            let eval = effectiveSectionRatio(for: d, session: sess, dataStore: dataStore)
            let rec = AttemptRecord(
                documentId: d.id,
                documentTitle: "\(String(d.year)) · \(d.sectionName) (全真模考)",
                sourceRaw: d.sourceType.badgeTitle,
                elapsedSeconds: max(1, elapsedByDoc[d.id] ?? 1),
                correctCount: eval.correct,
                totalCount: qs.count,
                answers: secAnswers,
                practiceKind: .strictTimedMock,
                weightedScoreRatio: eval.ratio
            )
            dataStore.recordAttempt(rec)
        }
        showingReportSheet = true
    }

    func sectionBreakdowns(library: LibraryStore) -> [MockSectionBreakdownRow] {
        docs.map { d in
            let qs = d.allQuestions
            let eval = effectiveSectionRatio(for: d, session: sectionSessions[d.id])
            let maxPts: Double
            if d.sourceType == .cet4 || d.sourceType == .cet6 {
                maxPts = LibraryStore.cetSectionMaxPoints710(for: d)
            } else if d.sourceType == .kaoyan || d.sourceType == .kaoyan2 {
                maxPts = library.sectionMaxPoints(for: d)
            } else {
                maxPts = Double(qs.count)
            }
            return MockSectionBreakdownRow(
                id: d.id,
                sectionBadge: d.sectionBadge,
                sectionName: d.sectionName,
                correct: eval.correct,
                total: qs.count,
                elapsedSeconds: elapsedByDoc[d.id] ?? 0,
                earnedScaled: maxPts * eval.ratio,
                maxScaled: maxPts
            )
        }
    }

    func headlineScoreSummary(library: LibraryStore) -> (headline: String, badge: String) {
        let rows = sectionBreakdowns(library: library)
        guard let first = docs.first else { return ("0 / 0", "已完成") }
        if first.sourceType == .cet4 || first.sourceType == .cet6 {
            let earned = rows.reduce(0.0) { $0 + $1.earnedScaled }
            let maxS = max(1.0, rows.reduce(0.0) { $0 + $1.maxScaled })
            let scaled710 = min(710.0, (earned / maxS) * 710.0)
            let tag = scaled710 >= 550 ? "优秀" : (scaled710 >= 425 ? "过级 (≥425)" : "待冲刺 (<425)")
            return (String(format: "%.0f / 710 分", scaled710), tag)
        } else if first.sourceType == .ielts {
            let lRows = rows.filter { $0.sectionBadge.hasPrefix("L") }
            let rRows = rows.filter { $0.sectionBadge.hasPrefix("P") }
            if !lRows.isEmpty && !rRows.isEmpty {
                let lCorr = lRows.reduce(0) { $0 + $1.correct }
                let lTot = max(1, lRows.reduce(0) { $0 + $1.total })
                let rCorr = rRows.reduce(0) { $0 + $1.correct }
                let rTot = max(1, rRows.reduce(0) { $0 + $1.total })
                let lBand = LibraryStore.ieltsListeningBand(rawOutOf40: Int((Double(lCorr) / Double(lTot) * 40.0).rounded()))
                let rBand = LibraryStore.ieltsAcademicReadingBand(rawOutOf40: Int((Double(rCorr) / Double(rTot) * 40.0).rounded()))
                let avg = ((lBand + rBand) / 2.0 * 2.0).rounded() / 2.0
                return (String(format: "Band %.1f", avg), String(format: "听 %.1f · 读 %.1f", lBand, rBand))
            }
            let corr = rows.reduce(0) { $0 + $1.correct }
            let tot = max(1, rows.reduce(0) { $0 + $1.total })
            let raw40 = Int((Double(corr) / Double(tot) * 40.0).rounded())
            let isListen = first.sectionBadge.hasPrefix("L")
            let band = isListen ? LibraryStore.ieltsListeningBand(rawOutOf40: raw40) : LibraryStore.ieltsAcademicReadingBand(rawOutOf40: raw40)
            return (String(format: "Band %.1f", band), "答对 \(corr)/\(tot) 题")
        } else {
            let earned = rows.reduce(0.0) { $0 + $1.earnedScaled }
            let maxS = rows.reduce(0.0) { $0 + $1.maxScaled }
            return (String(format: "%.1f / %.0f 分", earned, maxS), first.sourceType.badgeTitle)
        }
    }
}


enum VocabStudyInteractionMode: String, CaseIterable, Identifiable, Sendable {
    case flashcard = "闪卡精背"
    case fourChoice = "四选一速刷"

    var id: String { rawValue }
}

enum VocabSessionPhase: Equatable {
    case memorizing
    case spelling
    case finished
}

enum VocabSpellingFeedback: Equatable {
    case typing
    case correct(String)
    case wrong(expected: String, typed: String)
}

/// Shared inline word-tap & continuous phrase-expansion lookup state for Vocab pages (mirrors Exam reader's WordLookupPopoverView!).
@MainActor
@Observable
final class VocabWordTapLookupController {
    var activeContextId: String = ""
    var selectedWordEntry: WordLookupEntry?
    var selectedContextSentenceEn: String = ""
    var selectedContextSentenceZh: String = ""
    var selectedContextSource: String = "考纲词书语境"
    var selectedWords: [String] = []
    var anchorWordIndex: Int = 0
    var spanStart: Int = 0
    var spanEnd: Int = 0
    var inspectingFullWord: VocabWord?
    var toastMessage: String?

    var isPresented: Bool {
        selectedWordEntry != nil
    }

    var selectedSpanWordCount: Int {
        max(1, spanEnd - spanStart + 1)
    }

    var canExpandLeft: Bool {
        spanStart > 0 && selectedSpanWordCount < 6
    }

    var canExpandRight: Bool {
        spanEnd + 1 < selectedWords.count && selectedSpanWordCount < 6
    }

    func isWordSelected(contextId: String, wordIndex: Int) -> Bool {
        guard isPresented, activeContextId == contextId, !selectedWords.isEmpty else { return false }
        return wordIndex >= spanStart && wordIndex <= spanEnd
    }

    func tapWord(
        contextId: String,
        sentenceEn: String,
        sentenceZh: String = "",
        sourceTitle: String = "词书例句精读",
        wordIndex: Int
    ) {
        let words = sentenceEn
            .replacingOccurrences(of: "\n", with: " ")
            .split(separator: " ", omittingEmptySubsequences: true)
            .map(String.init)
        guard !words.isEmpty else { return }
        let safeIdx = min(max(0, wordIndex), words.count - 1)
        let tok = words[safeIdx]
        let cleanAlpha = tok.trimmingCharacters(in: CharacterSet.letters.inverted)
        guard cleanAlpha.count >= 1 else { return }

        activeContextId = contextId
        selectedWords = words
        anchorWordIndex = safeIdx
        spanStart = safeIdx
        spanEnd = safeIdx
        selectedContextSentenceEn = sentenceEn
        selectedContextSentenceZh = sentenceZh
        selectedContextSource = sourceTitle
        selectedWordEntry = DictionaryLookupService.lookup(token: tok, inSentence: sentenceEn)
    }

    func tapDirectExpression(
        contextId: String,
        expression: String,
        contextZh: String = "",
        sourceTitle: String = "词书关联词"
    ) {
        let cleaned = expression
            .replacingOccurrences(of: "...", with: " ")
            .replacingOccurrences(of: "sb.", with: " ")
            .replacingOccurrences(of: "sth.", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let words = cleaned.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
        guard !words.isEmpty else { return }
        activeContextId = contextId
        selectedWords = words
        anchorWordIndex = 0
        spanStart = 0
        spanEnd = words.count - 1
        selectedContextSentenceEn = expression
        selectedContextSentenceZh = contextZh
        selectedContextSource = sourceTitle
        refreshEntryForCurrentSpan()
    }

    func expandSpan(leftDelta: Int, rightDelta: Int) {
        guard !selectedWords.isEmpty else { return }
        let nextStart = max(0, spanStart + leftDelta)
        let nextEnd = min(selectedWords.count - 1, spanEnd + rightDelta)
        guard nextEnd >= nextStart, (nextEnd - nextStart + 1) <= 6 else { return }
        spanStart = nextStart
        spanEnd = nextEnd
        refreshEntryForCurrentSpan()
    }

    func resetSpanToAnchor() {
        guard !selectedWords.isEmpty else { return }
        spanStart = anchorWordIndex
        spanEnd = anchorWordIndex
        refreshEntryForCurrentSpan()
    }

    private func refreshEntryForCurrentSpan() {
        guard !selectedWords.isEmpty else { return }
        if spanStart == spanEnd {
            let single = selectedWords[spanStart]
            selectedWordEntry = DictionaryLookupService.lookup(token: single, inSentence: selectedContextSentenceEn)
            return
        }
        let slice = selectedWords[spanStart...spanEnd]
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: ".,;:!?\"'“”‘’()[]")) }
            .filter { !$0.isEmpty }
        let surface = slice.joined(separator: " ")
        let low = surface.lowercased()
        if let syl = SyllabusLexiconService.shared.fullEntry(forLemma: low) {
            selectedWordEntry = WordLookupEntry(surface: surface, lemma: low, phonetic: syl.phonetic, definition: syl.briefDefinition)
        } else if let anchorHit = DictionaryLookupService.lookup(
            token: selectedWords[min(anchorWordIndex, selectedWords.count - 1)],
            inSentence: selectedContextSentenceEn
        ).matchedPhrase, anchorHit.phrase.lowercased() == low {
            selectedWordEntry = WordLookupEntry(surface: surface, lemma: anchorHit.phrase, phonetic: anchorHit.phonetic, definition: anchorHit.definition)
        } else {
            selectedWordEntry = WordLookupEntry(surface: surface, lemma: low, phonetic: "", definition: "语境连续词伙（可直接收藏入生词/短语本）")
        }
    }

    func clear() {
        selectedWordEntry = nil
        activeContextId = ""
        selectedWords = []
    }

    func showToast(_ msg: String) {
        toastMessage = msg
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.9) { [weak self] in
            if self?.toastMessage == msg {
                self?.toastMessage = nil
            }
        }
    }
}

@MainActor
@Observable
final class VocabStudySessionController: Identifiable {
    let id = UUID()
    let book: VocabBookMeta
    let groupSize: Int

    var wordIds: [String]
    var currentIndex: Int = 0
    var isRevealed: Bool = false
    var showContextHintOnFront: Bool = true
    var frontHintMode: VocabFrontHintMode = .example
    var interactionMode: VocabStudyInteractionMode = .flashcard
    var selectedChoiceDefinition: String? = nil
    var completedCount: Int = 0
    var spelledCount: Int = 0

    // True FSRS Rollback Stack (restores exact FSRS & daily counts on `上一词` / `⌘Z`!)
    private var undoStack: [VocabReviewUndoSnapshot] = []
    private var appendedForgotWordFlags: [Bool] = []

    // Animated "标熟" icon micro-state
    var isMasterAnimating: Bool = false
    var masterBounceCount: Int = 0

    // End-of-Group Spelling Consolidation State ("背完一组再拼写")
    var phase: VocabSessionPhase = .memorizing
    var groupNumber: Int = 1
    private var pendingGroupSpellingIds: [String] = []
    var spellingQueueIds: [String] = []
    var spellingIndex: Int = 0
    var spellingInput: String = ""
    var spellingHintLevel: Int = 0
    var spellingFeedback: VocabSpellingFeedback = .typing
    var lastAutoSpokenSpellingKey: String = ""

    init(book: VocabBookMeta, wordIds: [String], groupSize: Int = 10) {
        self.book = book
        self.wordIds = wordIds
        self.groupSize = groupSize
        self.frontHintMode = (book.id == VocabBookMeta.collectedBook.id) ? .cloze : .example
        if wordIds.isEmpty {
            self.phase = .finished
        }
    }

    var isFinished: Bool {
        phase == .finished
    }

    var currentWordId: String? {
        switch phase {
        case .memorizing:
            guard currentIndex < wordIds.count else { return nil }
            return wordIds[currentIndex]
        case .spelling:
            guard spellingIndex < spellingQueueIds.count else { return nil }
            return spellingQueueIds[spellingIndex]
        case .finished:
            return nil
        }
    }

    var canGoBack: Bool {
        phase == .memorizing && !undoStack.isEmpty
    }

    var progressFraction: Double {
        if phase == .spelling {
            guard !spellingQueueIds.isEmpty else { return 1.0 }
            return min(1.0, Double(spellingIndex) / Double(spellingQueueIds.count))
        }
        guard !wordIds.isEmpty else { return 1.0 }
        return min(1.0, Double(currentIndex) / Double(wordIds.count))
    }

    func pushUndoSnapshot(_ snapshot: VocabReviewUndoSnapshot, appendedForgotTail: Bool) {
        undoStack.append(snapshot)
        appendedForgotWordFlags.append(appendedForgotTail)
    }

    func recordGradeAndAdvance(grade: Int, dataStore: EnglishDataStore? = nil) {
        if let cid = currentWordId {
            if let dataStore {
                let snap = dataStore.captureWordUndoSnapshot(
                    forId: cid,
                    cardIndex: currentIndex,
                    completedCount: completedCount
                )
                dataStore.reviewWord(id: cid, grade: grade)
                pushUndoSnapshot(snap, appendedForgotTail: grade == 1)
            }
            if grade == 1 {
                wordIds.append(cid)
            } else {
                completedCount += 1
                if groupSize > 0 && !pendingGroupSpellingIds.contains(cid) {
                    pendingGroupSpellingIds.append(cid)
                }
            }
        }
        selectedChoiceDefinition = nil
        isRevealed = false
        currentIndex += 1
        checkTransitionAfterMemorizingStep()
    }

    func skipMasteredAndAdvance(wordId: String? = nil, dataStore: EnglishDataStore? = nil) {
        if let wid = wordId ?? currentWordId, let dataStore {
            let snap = dataStore.captureWordUndoSnapshot(
                forId: wid,
                cardIndex: currentIndex,
                completedCount: completedCount
            )
            dataStore.markWordMastered(id: wid)
            pushUndoSnapshot(snap, appendedForgotTail: false)
        }
        completedCount += 1
        selectedChoiceDefinition = nil
        isRevealed = false
        currentIndex += 1
        checkTransitionAfterMemorizingStep()
    }

    private func checkTransitionAfterMemorizingStep() {
        let reachedEndOfFlashcards = currentIndex >= wordIds.count
        if groupSize > 0 && (pendingGroupSpellingIds.count >= groupSize || (reachedEndOfFlashcards && !pendingGroupSpellingIds.isEmpty)) {
            spellingQueueIds = pendingGroupSpellingIds
            pendingGroupSpellingIds = []
            spellingIndex = 0
            resetSpellingCardState()
            phase = .spelling
        } else if reachedEndOfFlashcards {
            phase = .finished
        }
    }

    /// Rolls back both card cursor AND persisted FSRS review state + daily study counters!
    func undoLastReview(dataStore: EnglishDataStore?) {
        guard phase == .memorizing, let snap = undoStack.popLast() else { return }
        let didAppendTail = appendedForgotWordFlags.popLast() ?? false
        if didAppendTail, wordIds.last == snap.wordId, wordIds.count > snap.cardIndexBeforeAdvance + 1 {
            wordIds.removeLast()
        }
        dataStore?.restoreWordUndoSnapshot(snap)
        currentIndex = snap.cardIndexBeforeAdvance
        completedCount = snap.completedCountBeforeAdvance
        pendingGroupSpellingIds.removeAll { $0 == snap.wordId }
        selectedChoiceDefinition = nil
        isRevealed = false
    }

    // MARK: - Spelling Consolidation Mechanics (Phrase & Hyphen Tolerant)

    private func resetSpellingCardState() {
        spellingInput = ""
        spellingHintLevel = 0
        spellingFeedback = .typing
    }

    static func normalizeSpelling(_ text: String) -> String {
        let cleaned = text
            .lowercased()
            .replacingOccurrences(of: "\u{2019}", with: "'")
            .replacingOccurrences(of: "\u{2018}", with: "'")
            .replacingOccurrences(of: "-", with: " ")
            .replacingOccurrences(of: "—", with: " ")
            .replacingOccurrences(of: "…", with: " ")
            .replacingOccurrences(of: "...", with: " ")
        return cleaned
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    func revealMoreSpellingHint() {
        spellingHintLevel = min(2, spellingHintLevel + 1)
    }

    func maskedHintPattern(for lemma: String) -> String {
        let chars = Array(lemma)
        guard !chars.isEmpty else { return "" }
        if spellingHintLevel == 0 {
            let wordParts = lemma.split(separator: " ")
            if wordParts.count > 1 {
                return "\(wordParts.count) 词短语（共 \(chars.count) 字符）"
            }
            return "\(chars.count) 个字母"
        } else if spellingHintLevel == 1 {
            return chars.enumerated().map { idx, ch in
                if idx == 0 || !ch.isLetter || (idx > 0 && chars[idx - 1] == " ") {
                    return String(ch)
                }
                return "_"
            }.joined(separator: " ")
        } else {
            return chars.enumerated().map { idx, ch in
                if idx.isMultiple(of: 2) || idx == chars.count - 1 || !ch.isLetter {
                    return String(ch)
                }
                return "_"
            }.joined(separator: " ")
        }
    }

    func checkCurrentSpelling(expectedLemma: String) -> Bool {
        let typed = Self.normalizeSpelling(spellingInput)
        let expected = Self.normalizeSpelling(expectedLemma)
        let simplifiedExpected = Self.normalizeSpelling(
            expectedLemma.replacingOccurrences(of: "\\([^)]*\\)", with: " ", options: .regularExpression)
        )
        guard !typed.isEmpty else { return false }

        if typed == expected || (!simplifiedExpected.isEmpty && typed == simplifiedExpected) {
            spellingFeedback = .correct(expectedLemma)
            spelledCount += 1
            return true
        } else {
            if let cid = currentWordId, spellingQueueIds.last != cid {
                spellingQueueIds.append(cid)
            }
            spellingFeedback = .wrong(
                expected: expectedLemma,
                typed: spellingInput.trimmingCharacters(in: .whitespacesAndNewlines)
            )
            return false
        }
    }

    func retryAfterWrongSpelling() {
        spellingInput = ""
        spellingFeedback = .typing
    }

    func advanceSpellingCard() {
        spellingIndex += 1
        if spellingIndex >= spellingQueueIds.count {
            finishCurrentSpellingGroup()
        } else {
            resetSpellingCardState()
        }
    }

    func skipCurrentGroupSpelling() {
        finishCurrentSpellingGroup()
    }

    private func finishCurrentSpellingGroup() {
        spellingQueueIds = []
        spellingIndex = 0
        resetSpellingCardState()
        if currentIndex >= wordIds.count {
            phase = .finished
        } else {
            groupNumber += 1
            phase = .memorizing
        }
    }
}

// MARK: - Interactive Multi-Question Grammar Mock Drill Session Controller

struct GrammarDrillEntry: Identifiable, Hashable, Sendable {
    let quizId: String
    let topicId: String
    let topicCode: String
    let topicTitle: String
    let quiz: GrammarQuizItem

    var id: String { quizId }
}

@MainActor
@Observable
final class GrammarDrillSessionController: Identifiable {
    let id = UUID()
    let sessionTitle: String
    let entries: [GrammarDrillEntry]
    var currentIndex: Int = 0
    var sessionSelections: [String: Int] = [:]

    init(sessionTitle: String, entries: [GrammarDrillEntry]) {
        self.sessionTitle = sessionTitle
        self.entries = entries
    }

    var isFinished: Bool {
        currentIndex >= entries.count
    }

    var currentEntry: GrammarDrillEntry? {
        guard currentIndex < entries.count else { return nil }
        return entries[currentIndex]
    }

    var answeredCount: Int {
        sessionSelections.count
    }

    var correctCount: Int {
        entries.filter { entry in
            guard let sel = sessionSelections[entry.quizId] else { return false }
            return sel == entry.quiz.answerIndex
        }.count
    }
}

@MainActor
@Observable
final class LibraryStore: ExamPackSyncReloadable {
    private static let subjectDefaultsKey = "English.selectedExamSubject.v1"

    var selectedTab: MainTabItem = .vocab

    // Tab 1: Home + Minimalist 3-Section Desk + Full Syllabus List + 7-Dim Sheet
    var homeQuickLookupText: String = ""
    var showingVocabDesk: Bool = false
    var deskFilterTab: VocabDeskFilterTab = .kaoyan
    var showingMasteryDistribution: Bool = false
    var showingResetBookAlert: Bool = false

    var inspectingBook: VocabBookMeta?
    var inspectingWordDetail: VocabWord?
    var activeStudySession: VocabStudySessionController?
    var bookDetailSearchText: String = ""
    var bookDetailFilter: WordBookListFilter = .all
    var bookListDisplayLimit: Int = 120
    var maskDefinitionsInBookList: Bool = false
    var revealedListWordIds: Set<String> = []

    // Tab 2: Question Bank + Wrong-Questions / Bookmarked-Questions / Saved-Sentences Notebooks
    var documents: [ArticleDocument] = []
    var selectedExamSubject: DocumentSourceType = .kaoyan
    var examBrowseDimension: ExamBrowseDimension = .byYear
    var activeSidebarYear: Int = 2025
    var activeExamDocument: ArticleDocument?
    var showingImporter: Bool = false
    var importErrorMessage: String?

    var activeExamNotebookSheet: ExamNotebookSheetKind?
    var notebookPracticeSelections: [String: String] = [:]
    var notebookPracticeRevealedKeys: Set<String> = []
    var editingNoteSentenceId: String?
    var editingNoteDraftText: String = ""
    var activeMockExamSession: MockExamSessionController?
    var activeWrongQuestionDrill: WrongQuestionDrillController?
    var quickInspectingGrammarTopic: GrammarTopic?

    // Lazy Pack Manifest & External Mounted Audio Directory (v1.1.0)
    static let externalAudioBookmarkKey = "English.externalAudioFolderBookmark.v1"
    var manifestEntries: [PackManifestEntry] = []
    var isHydratingBackgroundPacks: Bool = false
    var showingExternalAudioFolderPicker: Bool = false
    var externalAudioFolderDisplayPath: String?

    // Tab 3: 36-Chapter Grammar Directory + 180-Question Mock Drill System
    var grammarCategories: [GrammarCategory] = []
    var selectedGrammarPart: String = "全部"
    var grammarSearchText: String = ""
    var showBookmarkedGrammarOnly: Bool = false
    var activeGrammarDrillSession: GrammarDrillSessionController?

    // Tab 4: Profile
    var showingResetConfirmation: Bool = false
    var exportedBookletToastMessage: String?

    // v1.2.0 Global Spotlight (⌘K), Paraphrase Hub, Writing Imitation Vault & Today Plan
    var showingGlobalSpotlight: Bool = false
    var showingParaphraseHub: Bool = false
    var showingWritingVault: Bool = false
    var showingShortcutCheatSheet: Bool = false
    var todayPlanCollapsed: Bool = false
    var expandedClauseSentenceIds: Set<String> = []
    var spotlightController = CorpusSpotlightController()
    var paraphraseController = ParaphraseHubController()
    var writingVaultController = WritingVaultController()
    var vocabLookup = VocabWordTapLookupController()
    var pendingWritingInsertCallback: ((String) -> Void)?

    private var examSessions: [String: ExamSessionController] = [:]
    private var deferredPackURLs: [URL] = []
    private var hydratedSubjects: Set<DocumentSourceType> = []
    private var activeManifestFingerprint: String = ""

    init() {
        if let savedRaw = UserDefaults.standard.string(forKey: Self.subjectDefaultsKey),
           let savedSubject = DocumentSourceType(rawValue: savedRaw),
           DocumentSourceType.selectableSubjects.contains(savedSubject) {
            selectedExamSubject = savedSubject
        }
        restoreExternalAudioFolderIfSaved()
        loadAllDocuments()
        loadGrammarCompendium()
        syncValidSidebarYear()
    }

    // MARK: - Vocab Actions
    func openVocabDesk(activeBook: VocabBookMeta) {
        deskFilterTab = VocabDeskFilterTab.matching(book: activeBook)
        showingVocabDesk = true
    }

    func openBookDetail(_ book: VocabBookMeta, masked: Bool = false) {
        bookDetailSearchText = ""
        bookDetailFilter = .all
        bookListDisplayLimit = 120
        maskDefinitionsInBookList = masked
        revealedListWordIds.removeAll()
        inspectingBook = book
    }

    func selectBookDetailFilter(_ filter: WordBookListFilter) {
        bookDetailFilter = filter
        bookListDisplayLimit = 120
    }

    func loadMoreBookWords(step: Int = 200) {
        bookListDisplayLimit += step
    }

    func showAllBookWords(total: Int) {
        bookListDisplayLimit = max(120, total)
    }

    func startVocabStudySession(for book: VocabBookMeta, dataStore: EnglishDataStore) {
        dataStore.setActiveBook(book.id)
        let queueIds = dataStore.studyQueueIds(forBook: book.id)
        activeStudySession = VocabStudySessionController(
            book: book,
            wordIds: queueIds,
            groupSize: dataStore.spellingGroupSize
        )
    }

    func toggleWordRowReveal(_ id: String) {
        if revealedListWordIds.contains(id) {
            revealedListWordIds.remove(id)
        } else {
            revealedListWordIds.insert(id)
        }
    }

    // MARK: - Sub-2ms FTS5-Backed Real Exam Concordance Search (Zero Forced 5-Subject RAM Hydration!)

    func examCorpusHits(forLemma rawQuery: String, limit: Int = 8) -> [ExamCorpusHit] {
        let base = rawQuery
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        guard base.count >= 2 else { return [] }

        // Fast path: query persistent SQLite FTS5 directly (< 2ms, zero cross-subject JSON hydration!)
        if let ftsHits = CorpusFTSIndexService.shared.searchLemmaConcordance(lemma: base, limit: limit), !ftsHits.isEmpty {
            return ftsHits.map { h in
                ExamCorpusHit(
                    id: h.id,
                    docId: h.docId,
                    sourceBadge: h.paperBadge,
                    paragraphId: h.paragraphId ?? "",
                    sentenceId: h.sentenceId ?? "",
                    sentenceText: h.primaryText,
                    translation: h.secondaryText
                )
            }
        }

        // Fallback: scan currently hydrated documents without forcing multi-hundred-MB full hydration if FTS5 is already complete
        if CorpusFTSIndexService.shared.readyDocumentCount == 0 {
            ensureAllSubjectsHydratedIfNeeded()
        }
        let isPhrase = base.contains(" ")
        var candidateForms: Set<String> = [base]
        if !isPhrase {
            candidateForms.insert(base + "s")
            candidateForms.insert(base + "es")
            candidateForms.insert(base + "ed")
            candidateForms.insert(base + "d")
            candidateForms.insert(base + "ing")
            if base.hasSuffix("e") && base.count > 3 {
                let stem = String(base.dropLast())
                candidateForms.insert(stem + "ing")
                candidateForms.insert(stem + "ed")
            }
            if base.hasSuffix("y") && base.count > 3 {
                let stem = String(base.dropLast())
                candidateForms.insert(stem + "ies")
                candidateForms.insert(stem + "ied")
            }
        }

        var results: [ExamCorpusHit] = []
        for doc in documents {
            let badge = "\(doc.displayYearOrBookLabel) \(doc.sourceType.badgeTitle) · \(doc.sectionName)"
            for para in doc.paragraphs {
                for sent in para.sentences {
                    let lowerText = sent.text.lowercased()
                    guard lowerText.contains(isPhrase ? base : String(base.prefix(max(2, base.count - 1)))) else {
                        continue
                    }
                    let matched: Bool
                    if isPhrase {
                        matched = lowerText.contains(base)
                    } else {
                        let words = lowerText.split { !$0.isLetter }
                        matched = words.contains { candidateForms.contains(String($0)) }
                    }
                    if matched {
                        results.append(
                            ExamCorpusHit(
                                id: "\(doc.id)|\(sent.id)",
                                docId: doc.id,
                                sourceBadge: badge,
                                paragraphId: para.id,
                                sentenceId: sent.id,
                                sentenceText: sent.text,
                                translation: para.translation
                            )
                        )
                        if results.count >= limit {
                            return results
                        }
                    }
                }
            }
        }
        return results
    }

    /// Resolves a document by ID, hydrating ONLY its matching subject if not yet in memory.
    func resolveDocumentOnDemand(id docId: String) -> ArticleDocument? {
        if let loaded = documents.first(where: { $0.id == docId }) {
            return loaded
        }
        let low = docId.lowercased()
        if low.hasPrefix("cam") || low.hasPrefix("ielts") {
            ensureSubjectHydrated(.ielts)
        } else if low.hasPrefix("cet4") {
            ensureSubjectHydrated(.cet4)
        } else if low.hasPrefix("cet6") {
            ensureSubjectHydrated(.cet6)
        } else if low.hasPrefix("kaoyan2") {
            ensureSubjectHydrated(.kaoyan2)
        } else if low.hasPrefix("kaoyan") {
            ensureSubjectHydrated(.kaoyan)
        } else {
            ensureAllSubjectsHydratedIfNeeded()
        }
        return documents.first(where: { $0.id == docId })
    }

    func openExamAtCorpusHit(_ hit: ExamCorpusHit, dataStore: EnglishDataStore) {
        guard let doc = resolveDocumentOnDemand(id: hit.docId) else { return }
        inspectingWordDetail = nil
        vocabLookup.inspectingFullWord = nil
        vocabLookup.clear()
        activeStudySession = nil
        activeExamNotebookSheet = nil
        selectedTab = .questionBank
        let session = examSession(for: doc, defaultSerif: dataStore.preferSerifPassageFont, dataStore: dataStore)
        if !hit.sentenceId.isEmpty {
            session.activeEvidenceSentenceIds = [hit.sentenceId]
        }
        let targetPid = hit.paragraphId.isEmpty ? doc.paragraphId(containingSentenceId: hit.sentenceId) : hit.paragraphId
        session.scrollTargetParagraphId = nil
        activeExamDocument = doc
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
            session.scrollTargetParagraphId = targetPid
        }
    }

    func openExamAtQuestion(document: ArticleDocument, questionNumber: Int, dataStore: EnglishDataStore) {
        activeExamNotebookSheet = nil
        selectedTab = .questionBank
        let session = examSession(for: document, defaultSerif: dataStore.preferSerifPassageFont, dataStore: dataStore)
        session.selectQuestion(questionNumber, in: document, forceScroll: true)
        activeExamDocument = document
    }

    func openExamAtSavedSentence(_ saved: SavedExamSentence, dataStore: EnglishDataStore) {
        guard let doc = resolveDocumentOnDemand(id: saved.documentId) else { return }
        activeExamNotebookSheet = nil
        selectedTab = .questionBank
        let session = examSession(for: doc, defaultSerif: dataStore.preferSerifPassageFont, dataStore: dataStore)
        session.activeEvidenceSentenceIds = [saved.sentenceId]
        let pid = doc.paragraphId(containingSentenceId: saved.sentenceId)
        activeExamDocument = doc
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
            session.scrollTargetParagraphId = pid
        }
    }

    // MARK: - Question Bank Filtering & Subject Counts

    func paperCount(for subject: DocumentSourceType) -> Int {
        let loadedCount = documents.filter { doc in
            guard doc.isExamPaper else { return false }
            if subject == .cet4 {
                return doc.sourceType == .cet4 || doc.sourceType == .cetLegacy
            }
            return doc.sourceType == subject
        }.count
        if loadedCount > 0 { return loadedCount }
        let manifestSum = manifestEntries
            .filter { $0.sourceType == subject }
            .reduce(0) { $0 + $1.documentCount }
        return manifestSum
    }

    var papersForSelectedSubject: [ArticleDocument] {
        documents.filter { doc in
            guard doc.isExamPaper else { return false }
            if selectedExamSubject == .cet4 {
                return doc.sourceType == .cet4 || doc.sourceType == .cetLegacy
            }
            return doc.sourceType == selectedExamSubject
        }
    }

    var sortedYearsForSelectedSubject: [Int] {
        Array(Set(papersForSelectedSubject.map(\.year))).sorted(by: >)
    }

    func syncValidSidebarYear() {
        let years = sortedYearsForSelectedSubject
        if !years.contains(activeSidebarYear), let first = years.first {
            activeSidebarYear = first
        }
    }

    func selectExamSubject(_ subject: DocumentSourceType) {
        selectedExamSubject = subject
        UserDefaults.standard.set(subject.rawValue, forKey: Self.subjectDefaultsKey)
        ensureSubjectHydrated(subject)
        syncValidSidebarYear()
    }

    var papersInActiveSidebarYear: [ArticleDocument] {
        papersForSelectedSubject
            .filter { $0.year == activeSidebarYear }
            .sorted { lhs, rhs in
                if lhs.sectionOrder != rhs.sectionOrder { return lhs.sectionOrder < rhs.sectionOrder }
                return lhs.id < rhs.id
            }
    }

    func papers(inYear year: Int) -> [ArticleDocument] {
        papersForSelectedSubject.filter { $0.year == year }
    }

    // MARK: - Full-Year Kaoyan 100-Point Scaled Score Calculator

    func sectionMaxPoints(for doc: ArticleDocument) -> Double {
        let badge = doc.sectionBadge
        let name = doc.sectionName
        if doc.sourceType == .kaoyan {
            if badge == "完" { return 10.0 }
            if badge.hasPrefix("T") { return 10.0 }
            if badge == "B" { return 10.0 }
            if badge == "译" { return 10.0 }
            if name.contains("Part A") { return 10.0 }
            if name.contains("Part B") { return 20.0 }
        } else if doc.sourceType == .kaoyan2 {
            if badge == "完" { return 10.0 }
            if badge.hasPrefix("T") { return 10.0 }
            if badge == "B" { return 10.0 }
            if badge == "译" { return 15.0 }
            if name.contains("Part A") { return 10.0 }
            if name.contains("Part B") { return 15.0 }
        }
        return Double(max(1, doc.allQuestions.count)) * 2.0
    }

    func scaledYearScore(year: Int, dataStore: EnglishDataStore) -> YearScaledScoreSummary? {
        let yearPapers = papers(inYear: year)
        guard !yearPapers.isEmpty else { return nil }
        let fullPoints = yearPapers.reduce(0.0) { $0 + sectionMaxPoints(for: $1) }
        var earned = 0.0
        var attemptedMax = 0.0
        var completed = 0

        for doc in yearPapers {
            if let best = dataStore.bestAttempt(forDocument: doc.id) {
                let secMax = sectionMaxPoints(for: doc)
                earned += secMax * best.effectiveAccuracyRatio
                attemptedMax += secMax
                completed += 1
            }
        }
        guard completed > 0 else { return nil }
        return YearScaledScoreSummary(
            earnedPoints: earned,
            attemptedMaxPoints: attemptedMax,
            fullPaperPoints: fullPoints,
            completedSections: completed,
            totalSections: yearPapers.count
        )
    }

    // MARK: - Official CET-4 / CET-6 710-Point Score Conversion & Set Grouping

    static func cetSectionMaxPoints710(for doc: ArticleDocument) -> Double {
        let badge = doc.sectionBadge
        if badge == "听" { return 248.5 }
        if badge == "选" || badge == "完" { return 35.5 }
        if badge == "配" { return 71.0 }
        if badge.hasPrefix("读") { return 71.0 }
        if badge == "作" { return 106.5 }
        if badge == "译" { return 106.5 }
        return 71.0
    }

    static func cetSetIdentity(for doc: ArticleDocument) -> (key: String, month: Int, setNumber: Int, title: String) {
        // Match IDs like cet4_2025_06_s1_... or cet6_2024_12_s3_...
        let parts = doc.id.split(separator: "_").map(String.init)
        if parts.count >= 4,
           let mo = Int(parts[2]),
           parts[3].hasPrefix("s"),
           let sn = Int(parts[3].dropFirst()) {
            let label = doc.sessionLabel.contains("组合卷")
                ? "\(mo)月 · 组合卷"
                : "\(mo)月 · 第 \(sn) 套"
            return ("\(parts[0])_\(parts[1])_\(parts[2])_\(parts[3])", mo, sn, label)
        }
        // Fallback from sessionLabel ("2025年6月四级 · 第1套")
        var mo = 6
        if doc.sessionLabel.contains("12月") { mo = 12 }
        else if doc.sessionLabel.contains("9月") { mo = 9 }
        else if doc.sessionLabel.contains("7月") { mo = 7 }
        else if doc.sessionLabel.contains("3月") { mo = 3 }
        var sn = 1
        if doc.sessionLabel.contains("2套") { sn = 2 }
        else if doc.sessionLabel.contains("3套") { sn = 3 }
        return ("\(doc.sourceType.rawValue)_\(doc.year)_\(mo)_s\(sn)", mo, sn, "\(mo)月 · 第 \(sn) 套")
    }

    func cetSetScoreSummaries(year: Int, dataStore: EnglishDataStore) -> [CETSetScoreSummary] {
        let yearPapers = papers(inYear: year)
        guard !yearPapers.isEmpty else { return [] }

        var buckets: [String: (month: Int, setNum: Int, title: String, docs: [ArticleDocument])] = [:]
        for doc in yearPapers {
            let info = Self.cetSetIdentity(for: doc)
            if var cur = buckets[info.key] {
                cur.docs.append(doc)
                buckets[info.key] = cur
            } else {
                buckets[info.key] = (info.month, info.setNumber, info.title, [doc])
            }
        }

        let sortedKeys = buckets.keys.sorted { a, b in
            let ia = buckets[a]!
            let ib = buckets[b]!
            if ia.month != ib.month { return ia.month > ib.month }
            return ia.setNum < ib.setNum
        }

        return sortedKeys.compactMap { key in
            guard let item = buckets[key] else { return nil }
            let orderedDocs = item.docs.sorted {
                if $0.sectionOrder != $1.sectionOrder { return $0.sectionOrder < $1.sectionOrder }
                return $0.id < $1.id
            }
            let fullMax = orderedDocs.reduce(0.0) { $0 + Self.cetSectionMaxPoints710(for: $1) }
            var earned = 0.0
            var attMax = 0.0
            var comp = 0
            for d in orderedDocs {
                if let best = dataStore.bestAttempt(forDocument: d.id) {
                    let w = Self.cetSectionMaxPoints710(for: d)
                    earned += w * best.effectiveAccuracyRatio
                    attMax += w
                    comp += 1
                }
            }
            let proj: Double? = (comp > 0 && attMax > 0)
                ? min(710.0, (earned / attMax) * 710.0)
                : nil

            return CETSetScoreSummary(
                setKey: key,
                month: item.month,
                setNumber: item.setNum,
                displayTitle: item.title,
                earned710: earned,
                attemptedMax710: attMax,
                fullMax710: fullMax,
                projected710: proj,
                completedSections: comp,
                totalSections: orderedDocs.count,
                docs: orderedDocs
            )
        }
    }

    // MARK: - Official Cambridge IELTS 40-Question 9-Band Score Conversion & Full-Test Flow

    static func ieltsAcademicReadingBand(rawOutOf40 score: Int) -> Double {
        switch score {
        case 39...100: return 9.0
        case 37...38:  return 8.5
        case 35...36:  return 8.0
        case 33...34:  return 7.5
        case 30...32:  return 7.0
        case 27...29:  return 6.5
        case 23...26:  return 6.0
        case 19...22:  return 5.5
        case 15...18:  return 5.0
        case 13...14:  return 4.5
        case 10...12:  return 4.0
        case 8...9:    return 3.5
        case 6...7:    return 3.0
        default:       return 2.5
        }
    }

    static func ieltsListeningBand(rawOutOf40 score: Int) -> Double {
        switch score {
        case 39...100: return 9.0
        case 37...38:  return 8.5
        case 35...36:  return 8.0
        case 32...34:  return 7.5
        case 30...31:  return 7.0
        case 26...29:  return 6.5
        case 23...25:  return 6.0
        case 18...22:  return 5.5
        case 16...17:  return 5.0
        case 13...15:  return 4.5
        case 10...12:  return 4.0
        case 8...9:    return 3.5
        default:       return 3.0
        }
    }

    static func ieltsTestNumber(for doc: ArticleDocument) -> Int? {
        if let range = doc.id.range(of: "_t\\d", options: .regularExpression) {
            let sub = doc.id[range].dropFirst(2)
            return Int(sub)
        }
        if let range = doc.sectionName.range(of: "Test\\s*\\d", options: .regularExpression) {
            let digits = doc.sectionName[range].filter(\.isNumber)
            return Int(digits)
        }
        return nil
    }

    func ieltsTestBandSummaries(year: Int, dataStore: EnglishDataStore) -> [IELTSTestBandSummary] {
        let yearPapers = papers(inYear: year).filter { $0.sourceType == .ielts }
        guard !yearPapers.isEmpty else { return [] }
        let grouped = Dictionary(grouping: yearPapers) { Self.ieltsTestNumber(for: $0) ?? 1 }

        return grouped.keys.sorted().map { tNum in
            let docs = (grouped[tNum] ?? []).sorted { $0.sectionOrder < $1.sectionOrder }
            let rDocs = docs.filter { $0.sectionBadge.hasPrefix("P") }
            let lDocs = docs.filter { $0.sectionBadge.hasPrefix("L") }

            var rComp = 0, rCorr = 0, rAttQ = 0
            for d in rDocs {
                if let best = dataStore.bestAttempt(forDocument: d.id) {
                    rComp += 1
                    rCorr += best.correctCount
                    rAttQ += max(1, best.totalCount)
                }
            }
            let rBand: Double? = rComp > 0
                ? Self.ieltsAcademicReadingBand(rawOutOf40: Int((Double(rCorr) / Double(max(1, rAttQ)) * 40.0).rounded()))
                : nil

            var lComp = 0, lCorr = 0, lAttQ = 0
            for d in lDocs {
                if let best = dataStore.bestAttempt(forDocument: d.id) {
                    lComp += 1
                    lCorr += best.correctCount
                    lAttQ += max(1, best.totalCount)
                }
            }
            let lBand: Double? = lComp > 0
                ? Self.ieltsListeningBand(rawOutOf40: Int((Double(lCorr) / Double(max(1, lAttQ)) * 40.0).rounded()))
                : nil

            return IELTSTestBandSummary(
                testNumber: tNum,
                readingCompleted: rComp,
                readingTotalSections: rDocs.count,
                readingCorrect: rCorr,
                readingAttemptedQuestions: rAttQ,
                readingBand: rBand,
                listeningCompleted: lComp,
                listeningTotalSections: lDocs.count,
                listeningCorrect: lCorr,
                listeningAttemptedQuestions: lAttQ,
                listeningBand: lBand,
                firstReadingDoc: rDocs.first,
                firstListeningDoc: lDocs.first
            )
        }
    }

    func nextSiblingSection(after document: ArticleDocument) -> ArticleDocument? {
        if document.sourceType == .cet4 || document.sourceType == .cet6 {
            let setKey = Self.cetSetIdentity(for: document).key
            let siblings = documents
                .filter {
                    $0.sourceType == document.sourceType
                        && $0.year == document.year
                        && Self.cetSetIdentity(for: $0).key == setKey
                }
                .sorted { $0.sectionOrder < $1.sectionOrder }
            guard let idx = siblings.firstIndex(where: { $0.id == document.id }),
                  idx + 1 < siblings.count else {
                return nil
            }
            return siblings[idx + 1]
        }

        if document.sourceType == .kaoyan || document.sourceType == .kaoyan2 {
            let siblings = documents
                .filter { $0.sourceType == document.sourceType && $0.year == document.year }
                .sorted { $0.sectionOrder < $1.sectionOrder }
            guard let idx = siblings.firstIndex(where: { $0.id == document.id }),
                  idx + 1 < siblings.count else {
                return nil
            }
            return siblings[idx + 1]
        }

        guard document.sourceType == .ielts,
              let tNum = Self.ieltsTestNumber(for: document) else {
            return nil
        }
        let prefix = String(document.sectionBadge.prefix(1))
        guard prefix == "P" || prefix == "L" || prefix == "W" || prefix == "口" else { return nil }
        let siblings = documents
            .filter {
                $0.sourceType == .ielts
                    && $0.year == document.year
                    && Self.ieltsTestNumber(for: $0) == tNum
                    && $0.sectionBadge.hasPrefix(prefix)
            }
            .sorted { $0.sectionOrder < $1.sectionOrder }
        guard let idx = siblings.firstIndex(where: { $0.id == document.id }),
              idx + 1 < siblings.count else {
            return nil
        }
        return siblings[idx + 1]
    }

    // MARK: - Wrong Questions Book & Bookmarked Questions Aggregators

    func wrongQuestionItems(dataStore: EnglishDataStore) -> [AggregatedExamQuestionItem] {
        var latestByDoc: [String: AttemptRecord] = [:]
        for att in dataStore.attempts {
            if latestByDoc[att.documentId] == nil {
                latestByDoc[att.documentId] = att
            }
        }
        var items: [AggregatedExamQuestionItem] = []
        for doc in documents {
            guard let att = latestByDoc[doc.id] else { continue }
            for grp in doc.questionGroups {
                for q in grp.questions {
                    let key = EnglishDataStore.questionKey(documentId: doc.id, questionNumber: q.number)
                    if dataStore.dismissedWrongQuestionKeys.contains(key) { continue }
                    let userAns = (att.answers[q.number] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !userAns.isEmpty else { continue }
                    if !AnswerEvaluator.isCorrect(userAnswer: userAns, acceptedAnswers: q.acceptedAnswers) {
                        items.append(
                            AggregatedExamQuestionItem(
                                key: key,
                                document: doc,
                                group: grp,
                                question: q,
                                lastUserAnswer: userAns,
                                isBookmarked: dataStore.bookmarkedQuestionKeys.contains(key)
                            )
                        )
                    }
                }
            }
        }
        return items
    }

    func bookmarkedQuestionItems(dataStore: EnglishDataStore) -> [AggregatedExamQuestionItem] {
        var combinedKeys = dataStore.bookmarkedQuestionKeys
        for (docId, draft) in dataStore.inProgressExams {
            for qNum in draft.flaggedQuestions {
                combinedKeys.insert(EnglishDataStore.questionKey(documentId: docId, questionNumber: qNum))
            }
        }
        guard !combinedKeys.isEmpty else { return [] }

        var items: [AggregatedExamQuestionItem] = []
        for doc in documents {
            let latestAtt = dataStore.attempts.first { $0.documentId == doc.id }
            for grp in doc.questionGroups {
                for q in grp.questions {
                    let key = EnglishDataStore.questionKey(documentId: doc.id, questionNumber: q.number)
                    if combinedKeys.contains(key) {
                        let lastAns = latestAtt?.answers[q.number] ?? ""
                        items.append(
                            AggregatedExamQuestionItem(
                                key: key,
                                document: doc,
                                group: grp,
                                question: q,
                                lastUserAnswer: lastAns,
                                isBookmarked: true
                            )
                        )
                    }
                }
            }
        }
        return items
    }

    func wrongAndBookmarkedMarkdownSummary(dataStore: EnglishDataStore) -> String {
        let wrongs = wrongQuestionItems(dataStore: dataStore)
        let marks = bookmarkedQuestionItems(dataStore: dataStore)
        var lines: [String] = []
        if !wrongs.isEmpty {
            lines.append("### 历史错题（\(wrongs.count) 题）")
            lines.append("")
            for (i, item) in wrongs.enumerated() {
                lines.append("\(i + 1). **[\(String(item.document.year)) \(item.document.sourceType.badgeTitle) · \(item.document.sectionName) Q\(item.question.number)]** \(item.question.prompt)")
                lines.append("   - 上次误选：`\(item.lastUserAnswer)` · **正确答案**：`\(item.question.acceptedAnswers.joined(separator: "/"))`")
                lines.append("   - 精析：\(item.question.explanation.replacingOccurrences(of: "\n", with: " "))")
            }
            lines.append("")
        }
        if !marks.isEmpty {
            lines.append("### 重点收藏题（\(marks.count) 题）")
            lines.append("")
            for (i, item) in marks.enumerated() {
                lines.append("\(i + 1). **[\(String(item.document.year)) \(item.document.sourceType.badgeTitle) · \(item.document.sectionName) Q\(item.question.number)]** \(item.question.prompt)")
                lines.append("   - **标准答案**：`\(item.question.acceptedAnswers.joined(separator: "/"))`")
            }
        }
        return lines.joined(separator: "\n")
    }

    var papersGroupedByQuestionType: [QuestionTypeSectionGroup] {
        let orderList = [
            "听力理解",
            "完型填空",
            "阅读理解",
            "Part B 新题型",
            "新题型与段落匹配",
            "翻译 Part C",
            "翻译 Section III",
            "长难句与翻译专项",
            "写作 Task 1 / 2",
            "口语 Part 1–3",
            "写作 Part A / B",
            "判断与摘要填空"
        ]
        let grouped = Dictionary(grouping: papersForSelectedSubject, by: \.questionTypeGroup)
        let sortedKeys = grouped.keys.sorted { a, b in
            let ia = orderList.firstIndex(of: a) ?? 99
            let ib = orderList.firstIndex(of: b) ?? 99
            return ia != ib ? ia < ib : a < b
        }
        return sortedKeys.map { key in
            let items = (grouped[key] ?? []).sorted { lhs, rhs in
                if lhs.year != rhs.year { return lhs.year > rhs.year }
                return lhs.sectionOrder < rhs.sectionOrder
            }
            return QuestionTypeSectionGroup(groupTitle: key, papers: items)
        }
    }

    func hasInProgressAnswers(for documentId: String, dataStore: EnglishDataStore? = nil) -> Bool {
        if let session = examSessions[documentId] {
            return !session.isSubmitted && (!session.userAnswers.isEmpty || !session.subjectiveDrafts.isEmpty)
        }
        if let draft = dataStore?.inProgressExams[documentId] {
            return !draft.userAnswers.isEmpty || !draft.subjectiveDrafts.isEmpty
        }
        return false
    }

    func resetSessions(forDocumentIds ids: Set<String>) {
        for id in ids {
            examSessions.removeValue(forKey: id)
        }
    }

    func examSession(for document: ArticleDocument, defaultSerif: Bool, dataStore: EnglishDataStore? = nil) -> ExamSessionController {
        if let existing = examSessions[document.id] {
            return existing
        }
        let created = ExamSessionController(
            document: document,
            useSerif: defaultSerif,
            restoredDraft: dataStore?.inProgressExams[document.id]
        )
        examSessions[document.id] = created
        return created
    }

    // MARK: - Grammar Encyclopedia & 180-Question Mock Drill System
    var allGrammarParts: [String] {
        ["全部", "词法篇", "句法核心篇", "特殊句式与实战"]
    }

    var allGrammarTopicsCount: Int {
        grammarCategories.reduce(0) { $0 + $1.topics.count }
    }

    var allGrammarDrillEntries: [GrammarDrillEntry] {
        var list: [GrammarDrillEntry] = []
        for cat in grammarCategories {
            for topic in cat.topics {
                for (idx, q) in topic.allQuizzes.enumerated() {
                    list.append(
                        GrammarDrillEntry(
                            quizId: q.resolvedId(topicId: topic.id, index: idx),
                            topicId: topic.id,
                            topicCode: topic.code,
                            topicTitle: topic.title,
                            quiz: q
                        )
                    )
                }
            }
        }
        return list
    }

    func grammarDrillStats(records: [String: Int]) -> (answered: Int, correct: Int, wrongEntries: [GrammarDrillEntry], total: Int) {
        let all = allGrammarDrillEntries
        var answered = 0
        var correct = 0
        var wrong: [GrammarDrillEntry] = []
        for entry in all {
            if let chosen = records[entry.quizId] {
                answered += 1
                if chosen == entry.quiz.answerIndex {
                    correct += 1
                } else {
                    wrong.append(entry)
                }
            }
        }
        return (answered, correct, wrong, all.count)
    }

    func startRandomGrammarMockSession(count: Int = 15, records: [String: Int]) {
        let scopedCats = selectedGrammarPart == "全部"
            ? grammarCategories
            : grammarCategories.filter { $0.part == selectedGrammarPart }
        var pool: [GrammarDrillEntry] = []
        for cat in scopedCats {
            for topic in cat.topics {
                for (idx, q) in topic.allQuizzes.enumerated() {
                    pool.append(
                        GrammarDrillEntry(
                            quizId: q.resolvedId(topicId: topic.id, index: idx),
                            topicId: topic.id,
                            topicCode: topic.code,
                            topicTitle: topic.title,
                            quiz: q
                        )
                    )
                }
            }
        }
        let unanswered = pool.filter { records[$0.quizId] == nil }.shuffled()
        let answered = pool.filter { records[$0.quizId] != nil }.shuffled()
        let picked = Array((unanswered + answered).prefix(count))
        guard !picked.isEmpty else { return }
        let titlePrefix = selectedGrammarPart == "全部" ? "全库语法" : (selectedGrammarPart == "特殊句式与实战" ? "从句与长难句" : selectedGrammarPart)
        activeGrammarDrillSession = GrammarDrillSessionController(
            sessionTitle: "\(titlePrefix) · \(picked.count) 题模拟特训",
            entries: picked
        )
    }

    func startWrongGrammarReviewSession(records: [String: Int]) {
        let wrong = grammarDrillStats(records: records).wrongEntries
        guard !wrong.isEmpty else { return }
        activeGrammarDrillSession = GrammarDrillSessionController(
            sessionTitle: "语法错题专项复盘（\(wrong.count) 题）",
            entries: wrong
        )
    }

    func filteredGrammarCategories(bookmarkedIds: Set<String>) -> [GrammarCategory] {
        let query = grammarSearchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let baseCats = selectedGrammarPart == "全部"
            ? grammarCategories
            : grammarCategories.filter { $0.part == selectedGrammarPart }

        return baseCats.compactMap { cat in
            let matchingTopics = cat.topics.filter { topic in
                if showBookmarkedGrammarOnly && !bookmarkedIds.contains(topic.id) {
                    return false
                }
                guard !query.isEmpty else { return true }
                return topic.title.lowercased().contains(query)
                    || topic.code.lowercased().contains(query)
                    || topic.coreLogic.lowercased().contains(query)
                    || (topic.deepDive?.lowercased().contains(query) ?? false)
                    || (topic.longSentenceStrategy?.lowercased().contains(query) ?? false)
                    || topic.formula.lowercased().contains(query)
                    || topic.examTip.lowercased().contains(query)
            }
            guard !matchingTopics.isEmpty else { return nil }
            return GrammarCategory(
                id: cat.id,
                order: cat.order,
                part: cat.part,
                title: cat.title,
                icon: cat.icon,
                summary: cat.summary,
                topics: matchingTopics
            )
        }
    }

    // MARK: - Bundle & Multi-Paper Bank Loading (with Private UserPacks, Figures & Audio Sync)
    private var userPacksDirectory: URL? {
        guard let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        let dir = appSupport.appendingPathComponent("EnglishPacks", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private func seedFromWorkspaceUserPacksIfPresent() {
        // v1.4.0 Fast-Launch Optimization: Figures & Audio are resolved directly in-place by ExamResourceLocator.
        // Only sync lightweight JSON pack files from Documents/UserPacks (or workspace UserPacks if not already bundled).
        let fm = FileManager.default
        guard let targetDir = userPacksDirectory else { return }
        let bundledNames = Set((Bundle.main.urls(forResourcesWithExtension: "json", subdirectory: "SampleBundles") ?? []).map(\.lastPathComponent))

        var candidateDirs: [URL] = []
        if let docs = fm.urls(for: .documentDirectory, in: .userDomainMask).first {
            candidateDirs.append(docs.appendingPathComponent("UserPacks", isDirectory: true))
        }
        #if os(macOS)
        candidateDirs.append(URL(fileURLWithPath: "/Users/zuodehui/English/UserPacks", isDirectory: true))
        #endif

        for srcDir in candidateDirs where fm.fileExists(atPath: srcDir.path) {
            guard let items = try? fm.contentsOfDirectory(at: srcDir, includingPropertiesForKeys: [.contentModificationDateKey]) else { continue }
            for item in items where item.pathExtension.lowercased() == "json" && item.lastPathComponent != "pack_manifest.json" {
                if bundledNames.contains(item.lastPathComponent) && srcDir.path.hasPrefix("/Users/") {
                    continue
                }
                let dst = targetDir.appendingPathComponent(item.lastPathComponent)
                let srcMTime = (try? item.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                let dstMTime = (try? dst.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                if !fm.fileExists(atPath: dst.path) || srcMTime > dstMTime {
                    try? fm.removeItem(at: dst)
                    try? fm.copyItem(at: item, to: dst)
                }
            }
        }
    }

    func ieltsBookNumber(forYear year: Int) -> Int? {
        if let sample = papers(inYear: year).first,
           sample.id.hasPrefix("cam"),
           sample.id.count >= 5,
           let b = Int(sample.id.dropFirst(3).prefix(2)) {
            return b
        }
        return nil
    }

    func sidebarLabel(forYear year: Int) -> String {
        if selectedExamSubject == .ielts, let b = ieltsBookNumber(forYear: year) {
            return "剑\(b)"
        }
        return String(year)
    }

    func sidebarHeaderTitle(forYear year: Int) -> String {
        if selectedExamSubject == .ielts, let b = ieltsBookNumber(forYear: year) {
            return "剑桥雅思 \(b)"
        }
        return "\(String(year)) 年"
    }


    // MARK: - v1.1.0 Full-Mock Exam Mode, Wrong-Question Weakness Radar & Grammar Topic Lookup

    func startFullMockExam(title: String, subtitle: String, docs: [ArticleDocument], totalMinutes: Int) {
        let ordered = docs.sorted {
            if $0.sectionOrder != $1.sectionOrder { return $0.sectionOrder < $1.sectionOrder }
            return $0.id < $1.id
        }
        guard !ordered.isEmpty else { return }
        activeMockExamSession = MockExamSessionController(
            title: title,
            subtitle: subtitle,
            docs: ordered,
            totalMinutes: totalMinutes
        )
    }

    func wrongQuestionTypeStats(dataStore: EnglishDataStore, scope: AnalyticsAttemptScope = .allAttempts) -> [QuestionTypeWeaknessStat] {
        ensureAllSubjectsHydratedIfNeeded()
        let sourceAttempts = (scope == .strictOnly)
            ? dataStore.attempts.filter { $0.practiceKind == .strictTimedMock }
            : dataStore.attempts
        var latestByDoc: [String: AttemptRecord] = [:]
        for att in sourceAttempts where latestByDoc[att.documentId] == nil {
            latestByDoc[att.documentId] = att
        }
        struct Bucket {
            var subj: String
            var qType: String
            var attempted: Int = 0
            var correct: Int = 0
            var activeWrong: Int = 0
        }
        var map: [String: Bucket] = [:]
        for doc in documents {
            guard let att = latestByDoc[doc.id] else { continue }
            for grp in doc.questionGroups where grp.type != .subjective {
                let typeLabel: String = {
                    if grp.isYesNoNotGiven { return "YES/NO/NG 判断" }
                    switch grp.type {
                    case .tfng: return "TRUE/FALSE/NG 判断"
                    case .gapFill: return "填空题 (Gap-Fill)"
                    case .matching: return doc.sectionBadge == "选" ? "十五选十词库" : "段落/信息匹配"
                    case .singleChoice, .multiSelect:
                        if doc.sectionBadge == "完" { return "完形填空" }
                        if doc.sectionBadge == "听" || doc.sectionBadge.hasPrefix("L") { return "听力选择" }
                        return "阅读理解单选"
                    case .subjective: return "写译主观题"
                    }
                }()
                let bKey = "\(doc.sourceType.badgeTitle)|\(typeLabel)"
                var bucket = map[bKey] ?? Bucket(subj: doc.sourceType.badgeTitle, qType: typeLabel)
                for q in grp.questions {
                    let ans = (att.answers[q.number] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !ans.isEmpty else { continue }
                    bucket.attempted += 1
                    let ok = AnswerEvaluator.isCorrect(userAnswer: ans, acceptedAnswers: q.acceptedAnswers)
                    if ok {
                        bucket.correct += 1
                    } else {
                        let qKey = EnglishDataStore.questionKey(documentId: doc.id, questionNumber: q.number)
                        if !dataStore.dismissedWrongQuestionKeys.contains(qKey) {
                            bucket.activeWrong += 1
                        }
                    }
                }
                if bucket.attempted > 0 {
                    map[bKey] = bucket
                }
            }
        }
        return map.map { k, b in
            QuestionTypeWeaknessStat(
                id: k,
                subjectTitle: b.subj,
                typeTitle: b.qType,
                attemptedCount: b.attempted,
                correctCount: b.correct,
                activeWrongCount: b.activeWrong
            )
        }
        .sorted { lhs, rhs in
            if lhs.activeWrongCount != rhs.activeWrongCount { return lhs.activeWrongCount > rhs.activeWrongCount }
            return lhs.accuracyPercentage < rhs.accuracyPercentage
        }
    }

    func startRandomWrongQuestionsDrill(count: Int = 15, dataStore: EnglishDataStore) {
        let pool = wrongQuestionItems(dataStore: dataStore).filter { $0.group.type != .subjective }
        guard !pool.isEmpty else { return }
        let picked = Array(pool.shuffled().prefix(count))
        activeExamNotebookSheet = nil
        activeWrongQuestionDrill = WrongQuestionDrillController(
            title: "高频错题随机 \(picked.count) 题重练",
            items: picked
        )
    }

    func grammarTopic(forId topicId: String) -> (categoryTitle: String, topic: GrammarTopic)? {
        for cat in grammarCategories {
            if let hit = cat.topics.first(where: { $0.id == topicId }) {
                return (cat.title, hit)
            }
        }
        return nil
    }

    // MARK: - External Audio Folder Security-Scoped Mount (Zero-Bloat Lite IPA Mode)

    func restoreExternalAudioFolderIfSaved() {
        guard let bm = UserDefaults.standard.data(forKey: Self.externalAudioBookmarkKey) else { return }
        var stale = false
        #if os(macOS)
        let opts: URL.BookmarkResolutionOptions = [.withSecurityScope]
        #else
        let opts: URL.BookmarkResolutionOptions = []
        #endif
        if let url = try? URL(resolvingBookmarkData: bm, options: opts, relativeTo: nil, bookmarkDataIsStale: &stale) {
            _ = url.startAccessingSecurityScopedResource()
            BundledExamAudioLoader.mountedExternalAudioFolderURL = url
            externalAudioFolderDisplayPath = url.lastPathComponent
        }
    }

    func bindExternalAudioFolder(_ url: URL) {
        _ = url.startAccessingSecurityScopedResource()
        #if os(macOS)
        let opts: URL.BookmarkCreationOptions = [.withSecurityScope]
        #else
        let opts: URL.BookmarkCreationOptions = [.minimalBookmark]
        #endif
        if let data = try? url.bookmarkData(options: opts, includingResourceValuesForKeys: nil, relativeTo: nil) {
            UserDefaults.standard.set(data, forKey: Self.externalAudioBookmarkKey)
        } else if let fallback = try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) {
            UserDefaults.standard.set(fallback, forKey: Self.externalAudioBookmarkKey)
        }
        BundledExamAudioLoader.mountedExternalAudioFolderURL = url
        externalAudioFolderDisplayPath = url.lastPathComponent
        CETAudioMatcherService.invalidateCache()
    }

    func clearExternalAudioFolder() {
        BundledExamAudioLoader.mountedExternalAudioFolderURL?.stopAccessingSecurityScopedResource()
        BundledExamAudioLoader.mountedExternalAudioFolderURL = nil
        externalAudioFolderDisplayPath = nil
        UserDefaults.standard.removeObject(forKey: Self.externalAudioBookmarkKey)
        CETAudioMatcherService.invalidateCache()
    }

    func toggleClauseTree(sentenceKey: String) {
        if expandedClauseSentenceIds.contains(sentenceKey) {
            expandedClauseSentenceIds.remove(sentenceKey)
        } else {
            expandedClauseSentenceIds.insert(sentenceKey)
        }
    }

    func nextRecommendedPaper(dataStore: EnglishDataStore) -> ArticleDocument? {
        let targetSubject: DocumentSourceType = {
            switch dataStore.targetGoal {
            case .kaoyan: return .kaoyan
            case .kaoyan2: return .kaoyan2
            case .ielts, .tem: return .ielts
            case .cet, .gaokao: return (selectedExamSubject == .cet4 || selectedExamSubject == .cet6) ? selectedExamSubject : .cet6
            }
        }()
        let subjectPapers = documents.filter { $0.sourceType == targetSubject && $0.isExamPaper }
        if let unread = subjectPapers.first(where: { !dataStore.isDocumentCompleted($0.id) }) {
            return unread
        }
        return papersForSelectedSubject.first(where: { !dataStore.isDocumentCompleted($0.id) }) ?? papersForSelectedSubject.first
    }

    func openSpotlightHit(_ hit: CorpusSpotlightHit, dataStore: EnglishDataStore) {
        guard let doc = resolveDocumentOnDemand(id: hit.docId) else { return }
        selectedTab = .questionBank
        let session = examSession(for: doc, defaultSerif: dataStore.preferSerifPassageFont, dataStore: dataStore)
        if let qNum = hit.questionNumber {
            session.selectQuestion(qNum, in: doc, forceScroll: true)
        } else if let sid = hit.sentenceId, !sid.isEmpty {
            session.activeEvidenceSentenceIds = [sid]
            let pid = hit.paragraphId ?? doc.paragraphId(containingSentenceId: sid)
            session.scrollTargetParagraphId = nil
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
                session.scrollTargetParagraphId = pid
            }
        }
        activeExamDocument = doc
    }

    func handleDeepLinkCommand(_ cmd: EnglishDeepLinkCommand, dataStore: EnglishDataStore) {
        switch cmd {
        case .openDocument(let docId):
            if let doc = resolveDocumentOnDemand(id: docId) {
                selectedTab = .questionBank
                activeExamDocument = doc
            }
        case .openGlobalSearch(let query):
            if !query.isEmpty { spotlightController.queryText = query }
            showingGlobalSpotlight = true
        case .openWrongQuestionsDrill:
            selectedTab = .questionBank
            let pool = wrongQuestionItems(dataStore: dataStore)
            if !pool.isEmpty {
                startRandomWrongQuestionsDrill(count: 15, dataStore: dataStore)
            } else {
                activeExamNotebookSheet = .wrongQuestions
            }
        case .openTodayVocabStudy:
            selectedTab = .vocab
            startVocabStudySession(for: dataStore.activeBook, dataStore: dataStore)
        case .openParaphraseHub:
            showingParaphraseHub = true
        case .openWritingVault:
            pendingWritingInsertCallback = nil
            showingWritingVault = true
        }
    }

    private static func matchesFilenameSubject(_ filename: String, subject: DocumentSourceType) -> Bool {
        let low = filename.lowercased()
        switch subject {
        case .ielts:
            return low.hasPrefix("cambridge_ielts") || low.hasPrefix("ielts_") || low.contains("supplement")
        case .cet4, .cetLegacy:
            return low.hasPrefix("cet4_") || low.contains("supplement")
        case .cet6:
            return low.hasPrefix("cet6_") || low.contains("supplement")
        case .kaoyan:
            return low.hasPrefix("kaoyan_")
        case .kaoyan2:
            return low.hasPrefix("kaoyan2_")
        }
    }

    func loadAllDocuments() {
        seedFromWorkspaceUserPacksIfPresent()

        let skipNames: Set<String> = ["vocab_catalog.json", "vocab_packs.json", "grammar_compendium.json", "pack_manifest.json"]
        let rootURLs = Bundle.main.urls(forResourcesWithExtension: "json", subdirectory: nil) ?? []
        let subURLs = Bundle.main.urls(forResourcesWithExtension: "json", subdirectory: "SampleBundles") ?? []
        let allBundledURLs = rootURLs + subURLs

        // 0. Load lightweight pack_manifest.json (< 160 KB) for instant counts & persistent FTS5 fingerprint
        if let mURL = allBundledURLs.first(where: { $0.lastPathComponent == "pack_manifest.json" }),
           let mData = try? Data(contentsOf: mURL),
           let manifest = try? JSONDecoder().decode(PackManifestFile.self, from: mData) {
            self.manifestEntries = manifest.packs
            let docSum = manifest.packs.reduce(0) { $0 + $1.documentCount }
            self.activeManifestFingerprint = "\(manifest.version)|\(manifest.packs.count)|\(docSum)"
        }

        var externalURLs: [URL] = []
        if let dir = userPacksDirectory,
           let items = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) {
            externalURLs = items
                .filter { $0.pathExtension.lowercased() == "json" && !skipNames.contains($0.lastPathComponent) }
                .sorted { $0.lastPathComponent < $1.lastPathComponent }
        }
        let bundledExamURLs = allBundledURLs.filter { !skipNames.contains($0.lastPathComponent) }

        let hasExtIELTS = externalURLs.contains { $0.lastPathComponent.lowercased().hasPrefix("cambridge_ielts") }
            || bundledExamURLs.contains { $0.lastPathComponent.lowercased().hasPrefix("cambridge_ielts") }
        let hasExtCET4 = externalURLs.contains { $0.lastPathComponent.lowercased().range(of: "^cet4_20[12]\\d\\.json$", options: .regularExpression) != nil }
            || bundledExamURLs.contains { $0.lastPathComponent.lowercased().range(of: "^cet4_20[12]\\d\\.json$", options: .regularExpression) != nil }
        let hasExtCET6 = externalURLs.contains { $0.lastPathComponent.lowercased().range(of: "^cet6_20[12]\\d\\.json$", options: .regularExpression) != nil }
            || bundledExamURLs.contains { $0.lastPathComponent.lowercased().range(of: "^cet6_20[12]\\d\\.json$", options: .regularExpression) != nil }

        func isDemoFile(_ url: URL) -> Bool {
            let fn = url.lastPathComponent.lowercased()
            if fn == "cet_ielts_v100_supplement_bank.json" && (hasExtIELTS || hasExtCET4 || hasExtCET6) { return true }
            if hasExtIELTS && fn.hasPrefix("ielts_202") { return true }
            if hasExtCET4 && fn.hasPrefix("cet4_202") && fn.contains("_p") { return true }
            if hasExtCET6 && fn.hasPrefix("cet6_202") && (fn.contains("_p") || fn.contains("_match")) { return true }
            return false
        }

        let cleanExternal = externalURLs.filter { !isDemoFile($0) }
        let cleanBundled = bundledExamURLs.filter { !isDemoFile($0) }
        let activeSubj = selectedExamSubject

        // v1.4.0 True On-Demand Subject Hydration: decode ONLY the active subject at cold launch (~70% lower startup RAM!),
        // keeping other subjects' JSON pack URLs on disk until the user switches subjects or triggers cross-corpus search.
        let decoder = JSONDecoder()
        var immediateDocs: [ArticleDocument] = []
        var seenIds: Set<String> = []
        var remainingURLs: [URL] = []

        for url in (cleanExternal + cleanBundled) {
            if Self.matchesFilenameSubject(url.lastPathComponent, subject: activeSubj) {
                guard let data = try? Data(contentsOf: url) else { continue }
                if let arr = try? decoder.decode([ArticleDocument].self, from: data) {
                    for d in arr where !seenIds.contains(d.id) {
                        seenIds.insert(d.id)
                        immediateDocs.append(d)
                    }
                } else if let single = try? decoder.decode(ArticleDocument.self, from: data), !seenIds.contains(single.id) {
                    seenIds.insert(single.id)
                    immediateDocs.append(single)
                }
            } else {
                remainingURLs.append(url)
            }
        }

        self.hydratedSubjects = [activeSubj]
        self.deferredPackURLs = remainingURLs
        self.documents = immediateDocs.sorted { lhs, rhs in
            if lhs.year != rhs.year { return lhs.year > rhs.year }
            return lhs.sectionOrder < rhs.sectionOrder
        }

        // Stream-index all pack JSONs into persistent SQLite FTS5 once per manifest version without keeping deferred subjects in RAM!
        let allCleanPackURLs = cleanExternal + cleanBundled
        let fp = activeManifestFingerprint.isEmpty ? "packs_\(allCleanPackURLs.count)" : activeManifestFingerprint
        CorpusFTSIndexService.shared.indexPackURLsInBackgroundIfNeeded(packURLs: allCleanPackURLs, fingerprint: fp)
    }

    /// Decodes a single subject's deferred packs on demand when the user selects that subject.
    func ensureSubjectHydrated(_ subject: DocumentSourceType) {
        guard !hydratedSubjects.contains(subject), !deferredPackURLs.isEmpty else { return }
        let decoder = JSONDecoder()
        var existingIds = Set(documents.map(\.id))
        var newlyLoaded: [ArticleDocument] = []
        var stillDeferred: [URL] = []

        for url in deferredPackURLs {
            if Self.matchesFilenameSubject(url.lastPathComponent, subject: subject) {
                if let data = try? Data(contentsOf: url) {
                    if let arr = try? decoder.decode([ArticleDocument].self, from: data) {
                        for d in arr where !existingIds.contains(d.id) {
                            existingIds.insert(d.id)
                            newlyLoaded.append(d)
                        }
                    } else if let single = try? decoder.decode(ArticleDocument.self, from: data), !existingIds.contains(single.id) {
                        existingIds.insert(single.id)
                        newlyLoaded.append(single)
                    }
                }
            } else {
                stillDeferred.append(url)
            }
        }

        hydratedSubjects.insert(subject)
        deferredPackURLs = stillDeferred
        if !newlyLoaded.isEmpty {
            documents = (documents + newlyLoaded).sorted { lhs, rhs in
                if lhs.year != rhs.year { return lhs.year > rhs.year }
                return lhs.sectionOrder < rhs.sectionOrder
            }
        }
    }

    /// Hydrates any remaining subjects on demand for cross-corpus search, wrong-question notebooks, or Spotlight.
    func ensureAllSubjectsHydratedIfNeeded() {
        guard !deferredPackURLs.isEmpty else { return }
        let decoder = JSONDecoder()
        var existingIds = Set(documents.map(\.id))
        var newlyLoaded: [ArticleDocument] = []
        for url in deferredPackURLs {
            guard let data = try? Data(contentsOf: url) else { continue }
            if let arr = try? decoder.decode([ArticleDocument].self, from: data) {
                for d in arr where !existingIds.contains(d.id) {
                    existingIds.insert(d.id)
                    newlyLoaded.append(d)
                }
            } else if let single = try? decoder.decode(ArticleDocument.self, from: data), !existingIds.contains(single.id) {
                existingIds.insert(single.id)
                newlyLoaded.append(single)
            }
        }
        deferredPackURLs = []
        hydratedSubjects = Set(DocumentSourceType.selectableSubjects)
        if !newlyLoaded.isEmpty {
            documents = (documents + newlyLoaded).sorted { lhs, rhs in
                if lhs.year != rhs.year { return lhs.year > rhs.year }
                return lhs.sectionOrder < rhs.sectionOrder
            }
        }
        CorpusFTSIndexService.shared.indexDocumentsInBackgroundIfNeeded(documents, fingerprint: activeManifestFingerprint)
    }

    @discardableResult
    func importDocuments(from urls: [URL]) throws -> Int {
        var count = 0
        let audioExts: Set<String> = ["mp3", "m4a", "wav", "aac"]
        for u in urls {
            if audioExts.contains(u.pathExtension.lowercased()) {
                let accessed = u.startAccessingSecurityScopedResource()
                defer { if accessed { u.stopAccessingSecurityScopedResource() } }
                if let dir = userPacksDirectory {
                    let audioDir = dir.appendingPathComponent("Audio", isDirectory: true)
                    try? FileManager.default.createDirectory(at: audioDir, withIntermediateDirectories: true)
                    let dst = audioDir.appendingPathComponent(u.lastPathComponent)
                    try? FileManager.default.removeItem(at: dst)
                    try FileManager.default.copyItem(at: u, to: dst)
                    count += 1
                }
            } else {
                _ = try importDocument(from: u)
                count += 1
            }
        }
        return count
    }

    func loadGrammarCompendium() {
        let urls = [
            Bundle.main.url(forResource: "grammar_compendium", withExtension: "json", subdirectory: "SampleBundles"),
            Bundle.main.url(forResource: "grammar_compendium", withExtension: "json"),
        ].compactMap { $0 }

        guard let url = urls.first,
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([GrammarCategory].self, from: data) else {
            return
        }
        grammarCategories = decoded.sorted { $0.order < $1.order }
    }

    func importDocument(from securityScopedURL: URL) throws -> ArticleDocument {
        let accessed = securityScopedURL.startAccessingSecurityScopedResource()
        defer {
            if accessed { securityScopedURL.stopAccessingSecurityScopedResource() }
        }
        let data = try Data(contentsOf: securityScopedURL)
        let decoder = JSONDecoder()
        if let multiDocs = try? decoder.decode([ArticleDocument].self, from: data),
           let first = multiDocs.first {
            if let dir = userPacksDirectory {
                let packName = securityScopedURL.deletingPathExtension().lastPathComponent
                let destination = dir.appendingPathComponent("\(packName).json")
                try data.write(to: destination, options: .atomic)
            }
            loadAllDocuments()
            syncValidSidebarYear()
            return first
        }
        let doc = try decoder.decode(ArticleDocument.self, from: data)
        if let dir = userPacksDirectory {
            let destination = dir.appendingPathComponent("\(doc.id).json")
            try data.write(to: destination, options: .atomic)
        }
        loadAllDocuments()
        syncValidSidebarYear()
        return doc
    }
}
