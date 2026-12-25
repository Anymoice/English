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

struct ExamCorpusHit: Identifiable, Hashable {
    let id: String
    let document: ArticleDocument
    let paragraphId: String
    let paragraphLabel: String?
    let sentence: ArticleSentence
    let translation: String

    var sourceBadge: String {
        "\(String(document.year)) \(document.sourceType.badgeTitle) · \(document.sectionName)"
    }
}

struct AggregatedExamQuestionItem: Identifiable {
    let key: String
    let document: ArticleDocument
    let group: QuestionGroup
    let question: QuestionItem
    let lastUserAnswer: String
    let isBookmarked: Bool

    var id: String { key }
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
    var completedCount: Int = 0
    var spelledCount: Int = 0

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
        phase == .memorizing && currentIndex > 0
    }

    var progressFraction: Double {
        if phase == .spelling {
            guard !spellingQueueIds.isEmpty else { return 1.0 }
            return min(1.0, Double(spellingIndex) / Double(spellingQueueIds.count))
        }
        guard !wordIds.isEmpty else { return 1.0 }
        return min(1.0, Double(currentIndex) / Double(wordIds.count))
    }

    func recordGradeAndAdvance(grade: Int) {
        if let cid = currentWordId {
            if grade == 1 {
                wordIds.append(cid)
            } else {
                completedCount += 1
                if groupSize > 0 && !pendingGroupSpellingIds.contains(cid) {
                    pendingGroupSpellingIds.append(cid)
                }
            }
        }
        isRevealed = false
        currentIndex += 1
        checkTransitionAfterMemorizingStep()
    }

    func skipMasteredAndAdvance() {
        completedCount += 1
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

    func goBack() {
        guard phase == .memorizing, currentIndex > 0 else { return }
        currentIndex -= 1
        if completedCount > 0 {
            completedCount -= 1
        }
        if let cid = currentWordId {
            pendingGroupSpellingIds.removeAll { $0 == cid }
        }
        isRevealed = true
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

    // Tab 3: 36-Chapter Grammar Directory + 180-Question Mock Drill System
    var grammarCategories: [GrammarCategory] = []
    var selectedGrammarPart: String = "全部"
    var grammarSearchText: String = ""
    var showBookmarkedGrammarOnly: Bool = false
    var activeGrammarDrillSession: GrammarDrillSessionController?

    // Tab 4: Profile
    var showingResetConfirmation: Bool = false
    var exportedBookletToastMessage: String?

    private var examSessions: [String: ExamSessionController] = [:]

    init() {
        if let savedRaw = UserDefaults.standard.string(forKey: Self.subjectDefaultsKey),
           let savedSubject = DocumentSourceType(rawValue: savedRaw),
           DocumentSourceType.selectableSubjects.contains(savedSubject) {
            selectedExamSubject = savedSubject
        }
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

    // MARK: - Full-Corpus Real Exam Concordance Search ("这个词在哪年真题考过")

    func examCorpusHits(forLemma rawQuery: String, limit: Int = 8) -> [ExamCorpusHit] {
        let base = rawQuery
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        guard base.count >= 2 else { return [] }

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
                                document: doc,
                                paragraphId: para.id,
                                paragraphLabel: para.label,
                                sentence: sent,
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

    func openExamAtCorpusHit(_ hit: ExamCorpusHit, dataStore: EnglishDataStore) {
        inspectingWordDetail = nil
        activeExamNotebookSheet = nil
        selectedTab = .questionBank
        let session = examSession(for: hit.document, defaultSerif: dataStore.preferSerifPassageFont, dataStore: dataStore)
        session.activeEvidenceSentenceIds = [hit.sentence.id]
        session.scrollTargetParagraphId = nil
        activeExamDocument = hit.document
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
            session.scrollTargetParagraphId = hit.paragraphId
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
        guard let doc = documents.first(where: { $0.id == saved.documentId }) else { return }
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
        documents.filter { doc in
            guard doc.isExamPaper else { return false }
            if subject == .cet4 {
                return doc.sourceType == .cet4 || doc.sourceType == .cetLegacy
            }
            return doc.sourceType == subject
        }.count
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
                let ratio = Double(best.correctCount) / Double(max(1, best.totalCount))
                earned += secMax * ratio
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
                    let ratio = Double(best.correctCount) / Double(max(1, best.totalCount))
                    earned += w * ratio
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

        guard document.sourceType == .ielts,
              let tNum = Self.ieltsTestNumber(for: document) else {
            return nil
        }
        let prefix = String(document.sectionBadge.prefix(1))
        guard prefix == "P" || prefix == "L" || prefix == "W" else { return nil }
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
        let fm = FileManager.default
        guard let targetDir = userPacksDirectory else { return }
        let targetFiguresDir = targetDir.appendingPathComponent("Figures", isDirectory: true)
        let targetAudioDir = targetDir.appendingPathComponent("Audio", isDirectory: true)
        try? fm.createDirectory(at: targetFiguresDir, withIntermediateDirectories: true)
        try? fm.createDirectory(at: targetAudioDir, withIntermediateDirectories: true)

        var candidateDirs: [URL] = []
        if let docs = fm.urls(for: .documentDirectory, in: .userDomainMask).first {
            candidateDirs.append(docs.appendingPathComponent("UserPacks", isDirectory: true))
        }
        #if os(macOS)
        candidateDirs.append(URL(fileURLWithPath: "/Users/zuodehui/English/UserPacks", isDirectory: true))
        candidateDirs.append(URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent("UserPacks", isDirectory: true))
        #endif

        for srcDir in candidateDirs where fm.fileExists(atPath: srcDir.path) {
            if let items = try? fm.contentsOfDirectory(at: srcDir, includingPropertiesForKeys: [.contentModificationDateKey]) {
                for item in items where item.pathExtension.lowercased() == "json" {
                    let dst = targetDir.appendingPathComponent(item.lastPathComponent)
                    let srcMTime = (try? item.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                    let dstMTime = (try? dst.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                    if !fm.fileExists(atPath: dst.path) || srcMTime > dstMTime {
                        try? fm.removeItem(at: dst)
                        try? fm.copyItem(at: item, to: dst)
                    }
                }
            }
            let srcFigDir = srcDir.appendingPathComponent("Figures", isDirectory: true)
            if fm.fileExists(atPath: srcFigDir.path),
               let figs = try? fm.contentsOfDirectory(at: srcFigDir, includingPropertiesForKeys: [.contentModificationDateKey]) {
                for fig in figs {
                    let ext = fig.pathExtension.lowercased()
                    guard ext == "jpg" || ext == "jpeg" || ext == "png" else { continue }
                    let dst = targetFiguresDir.appendingPathComponent(fig.lastPathComponent)
                    let srcMTime = (try? fig.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                    let dstMTime = (try? dst.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                    if !fm.fileExists(atPath: dst.path) || srcMTime > dstMTime {
                        try? fm.removeItem(at: dst)
                        try? fm.copyItem(at: fig, to: dst)
                    }
                }
            }
            let srcAudDir = srcDir.appendingPathComponent("Audio", isDirectory: true)
            if fm.fileExists(atPath: srcAudDir.path),
               let auds = try? fm.contentsOfDirectory(at: srcAudDir, includingPropertiesForKeys: [.contentModificationDateKey]) {
                for aud in auds {
                    let ext = aud.pathExtension.lowercased()
                    guard ext == "mp3" || ext == "m4a" || ext == "wav" || ext == "aac" else { continue }
                    let dst = targetAudioDir.appendingPathComponent(aud.lastPathComponent)
                    let srcMTime = (try? aud.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                    let dstMTime = (try? dst.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                    if !fm.fileExists(atPath: dst.path) || srcMTime > dstMTime {
                        try? fm.removeItem(at: dst)
                        try? fm.copyItem(at: aud, to: dst)
                    }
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

    func loadAllDocuments() {
        seedFromWorkspaceUserPacksIfPresent()

        var externalLoaded: [ArticleDocument] = []
        var bundledLoaded: [ArticleDocument] = []
        var seenIds: Set<String> = []
        let rootURLs = Bundle.main.urls(forResourcesWithExtension: "json", subdirectory: nil) ?? []
        let subURLs = Bundle.main.urls(forResourcesWithExtension: "json", subdirectory: "SampleBundles") ?? []
        var externalURLs: [URL] = []
        if let dir = userPacksDirectory,
           let items = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) {
            externalURLs = items.filter { $0.pathExtension.lowercased() == "json" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
        }

        let skipNames: Set<String> = ["vocab_catalog.json", "vocab_packs.json", "grammar_compendium.json"]
        let decoder = JSONDecoder()

        for url in externalURLs {
            let fname = url.lastPathComponent
            if skipNames.contains(fname) { continue }
            guard let data = try? Data(contentsOf: url) else { continue }
            if let multiDocs = try? decoder.decode([ArticleDocument].self, from: data) {
                for doc in multiDocs where !seenIds.contains(doc.id) {
                    seenIds.insert(doc.id)
                    externalLoaded.append(doc)
                }
            } else if let singleDoc = try? decoder.decode(ArticleDocument.self, from: data),
                      !seenIds.contains(singleDoc.id) {
                seenIds.insert(singleDoc.id)
                externalLoaded.append(singleDoc)
            }
        }

        let hasExternalIELTS = externalLoaded.contains { $0.sourceType == .ielts }
        let hasExternalCET4 = externalLoaded.contains { $0.sourceType == .cet4 }
        let hasExternalCET6 = externalLoaded.contains { $0.sourceType == .cet6 }

        func shouldSkipBundledDemo(_ doc: ArticleDocument) -> Bool {
            if hasExternalIELTS && doc.sourceType == .ielts { return true }
            if hasExternalCET4 && (doc.sourceType == .cet4 || doc.sourceType == .cetLegacy) { return true }
            if hasExternalCET6 && doc.sourceType == .cet6 { return true }
            return false
        }

        for url in (rootURLs + subURLs) {
            let fname = url.lastPathComponent
            if skipNames.contains(fname) { continue }
            guard let data = try? Data(contentsOf: url) else { continue }
            if let multiDocs = try? decoder.decode([ArticleDocument].self, from: data) {
                for doc in multiDocs where !seenIds.contains(doc.id) {
                    if shouldSkipBundledDemo(doc) { continue }
                    seenIds.insert(doc.id)
                    bundledLoaded.append(doc)
                }
            } else if let singleDoc = try? decoder.decode(ArticleDocument.self, from: data),
                      !seenIds.contains(singleDoc.id) {
                if shouldSkipBundledDemo(singleDoc) { continue }
                seenIds.insert(singleDoc.id)
                bundledLoaded.append(singleDoc)
            }
        }

        documents = (externalLoaded + bundledLoaded).sorted { lhs, rhs in
            if lhs.year != rhs.year { return lhs.year > rhs.year }
            return lhs.sectionOrder < rhs.sectionOrder
        }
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
