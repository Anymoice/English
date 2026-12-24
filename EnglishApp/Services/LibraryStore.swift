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

struct QuestionTypeSectionGroup: Identifiable {
    let groupTitle: String
    let papers: [ArticleDocument]
    var id: String { groupTitle }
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
    let groupSize: Int = 10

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

    init(book: VocabBookMeta, wordIds: [String]) {
        self.book = book
        self.wordIds = wordIds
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
                // "忘记": requeue in flashcard queue AND ensure it gets spelled in its group
                wordIds.append(cid)
            } else {
                completedCount += 1
                if !pendingGroupSpellingIds.contains(cid) {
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
        if pendingGroupSpellingIds.count >= groupSize || (reachedEndOfFlashcards && !pendingGroupSpellingIds.isEmpty) {
            // Transition smoothly into End-of-Group Spelling Phase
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

    // MARK: - Spelling Consolidation Mechanics

    private func resetSpellingCardState() {
        spellingInput = ""
        spellingHintLevel = 0
        spellingFeedback = .typing
    }

    static func normalizeSpelling(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "\u{2019}", with: "'")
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
            return "\(chars.count) 个字符"
        } else if spellingHintLevel == 1 {
            // Reveal first character (and spaces/slashes/hyphens)
            return chars.enumerated().map { idx, ch in
                if idx == 0 || !ch.isLetter { return String(ch) }
                return "_"
            }.joined(separator: " ")
        } else {
            // Reveal every even letter + last letter
            return chars.enumerated().map { idx, ch in
                if idx.isMultiple(of: 2) || idx == chars.count - 1 || !ch.isLetter {
                    return String(ch)
                }
                return "_"
            }.joined(separator: " ")
        }
    }

    /// Checks spelling; returns true if exact match so caller can trigger light success haptic & auto-advance
    func checkCurrentSpelling(expectedLemma: String) -> Bool {
        let typed = Self.normalizeSpelling(spellingInput)
        let expected = Self.normalizeSpelling(expectedLemma)
        guard !typed.isEmpty else { return false }

        if typed == expected {
            spellingFeedback = .correct(expectedLemma)
            spelledCount += 1
            return true
        } else {
            // Requeue once at end of current group if not already requeued at tail
            if let cid = currentWordId, spellingQueueIds.last != cid {
                spellingQueueIds.append(cid)
            }
            spellingFeedback = .wrong(expected: expectedLemma, typed: spellingInput.trimmingCharacters(in: .whitespacesAndNewlines))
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

    // Tab 2: Question Bank (2007–2025 Kaoyan I + 2010–2025 Kaoyan II + CET-4/6 + IELTS)
    var documents: [ArticleDocument] = []
    var selectedExamSubject: DocumentSourceType = .kaoyan
    var examBrowseDimension: ExamBrowseDimension = .byYear
    var activeSidebarYear: Int = 2025
    var activeExamDocument: ArticleDocument?
    var showingImporter: Bool = false
    var importErrorMessage: String?

    // Tab 3: 36-Chapter Grammar Directory + 180-Question Mock Drill System
    var grammarCategories: [GrammarCategory] = []
    var selectedGrammarPart: String = "全部"
    var grammarSearchText: String = ""
    var showBookmarkedGrammarOnly: Bool = false
    var activeGrammarDrillSession: GrammarDrillSessionController?

    // Tab 4: Profile
    var showingResetConfirmation: Bool = false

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
            wordIds: queueIds
        )
    }

    func toggleWordRowReveal(_ id: String) {
        if revealedListWordIds.contains(id) {
            revealedListWordIds.remove(id)
        } else {
            revealedListWordIds.insert(id)
        }
    }

    // MARK: - Question Bank Filtering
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

    var papersGroupedByQuestionType: [QuestionTypeSectionGroup] {
        let orderList = [
            "完型填空",
            "阅读理解",
            "Part B 新题型",
            "新题型与段落匹配",
            "翻译 Part C",
            "翻译 Section III",
            "长难句与翻译专项",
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
        // Prioritize unanswered or previously wrong questions first, shuffled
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

    // MARK: - Bundle & Multi-Paper Bank Loading
    private var userPacksDirectory: URL? {
        guard let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        let dir = appSupport.appendingPathComponent("EnglishPacks", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    func loadAllDocuments() {
        var loaded: [ArticleDocument] = []
        var seenIds: Set<String> = []
        let rootURLs = Bundle.main.urls(forResourcesWithExtension: "json", subdirectory: nil) ?? []
        let subURLs = Bundle.main.urls(forResourcesWithExtension: "json", subdirectory: "SampleBundles") ?? []
        var externalURLs: [URL] = []
        if let dir = userPacksDirectory,
           let items = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) {
            externalURLs = items.filter { $0.pathExtension.lowercased() == "json" }
        }

        let skipNames: Set<String> = ["vocab_catalog.json", "vocab_packs.json", "grammar_compendium.json"]
        let decoder = JSONDecoder()
        for url in (externalURLs + rootURLs + subURLs) {
            let fname = url.lastPathComponent
            if skipNames.contains(fname) { continue }
            guard let data = try? Data(contentsOf: url) else { continue }
            if let multiDocs = try? decoder.decode([ArticleDocument].self, from: data) {
                for doc in multiDocs where !seenIds.contains(doc.id) {
                    seenIds.insert(doc.id)
                    loaded.append(doc)
                }
            } else if let singleDoc = try? decoder.decode(ArticleDocument.self, from: data),
                      !seenIds.contains(singleDoc.id) {
                seenIds.insert(singleDoc.id)
                loaded.append(singleDoc)
            }
        }
        documents = loaded.sorted { lhs, rhs in
            if lhs.year != rhs.year { return lhs.year > rhs.year }
            return lhs.sectionOrder < rhs.sectionOrder
        }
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
