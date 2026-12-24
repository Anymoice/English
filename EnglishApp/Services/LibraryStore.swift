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

enum VocabDeskTopTab: String, CaseIterable, Identifiable {
    case wordBooks = "单词书"
    case phrases = "短语"

    var id: String { rawValue }
}

enum VocabDeskShelfScope: String, CaseIterable, Identifiable {
    case official = "阶段词书库"
    case custom = "自定义生词本"

    var id: String { rawValue }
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

@MainActor
@Observable
final class VocabStudySessionController: Identifiable {
    let id = UUID()
    let book: VocabBookMeta
    var wordIds: [String]
    var currentIndex: Int = 0
    var isRevealed: Bool = false
    var showContextHintOnFront: Bool = true
    var completedCount: Int = 0

    init(book: VocabBookMeta, wordIds: [String]) {
        self.book = book
        self.wordIds = wordIds
    }

    var isFinished: Bool {
        currentIndex >= wordIds.count
    }

    var currentWordId: String? {
        guard currentIndex < wordIds.count else { return nil }
        return wordIds[currentIndex]
    }

    var canGoBack: Bool {
        currentIndex > 0 && !isFinished
    }

    var progressFraction: Double {
        guard !wordIds.isEmpty else { return 1.0 }
        return min(1.0, Double(currentIndex) / Double(wordIds.count))
    }

    func advance(requeueCurrent: Bool = false) {
        if requeueCurrent, let cid = currentWordId {
            wordIds.append(cid)
        } else {
            completedCount += 1
        }
        isRevealed = false
        currentIndex += 1
    }

    func goBack() {
        guard currentIndex > 0 else { return }
        currentIndex -= 1
        if completedCount > 0 {
            completedCount -= 1
        }
        isRevealed = true
    }
}

@MainActor
@Observable
final class LibraryStore {
    private static let subjectDefaultsKey = "English.selectedExamSubject.v1"

    var selectedTab: MainTabItem = .vocab

    // Tab 1: Home + Desk + Full Official Syllabus Word List + 7-Dimension Inspector
    var homeQuickLookupText: String = ""
    var showingVocabDesk: Bool = false
    var deskTopTab: VocabDeskTopTab = .wordBooks
    var deskShelfScope: VocabDeskShelfScope = .official
    var selectedVocabStage: VocabStage = .kaoyan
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

    // Tab 3: Clean Grammar Directory + 36 Masterclass Chapters
    var grammarCategories: [GrammarCategory] = []
    var selectedGrammarPart: String = "全部"
    var grammarSearchText: String = ""
    var showBookmarkedGrammarOnly: Bool = false
    var grammarQuizSelections: [String: Int] = [:]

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

    func hasInProgressAnswers(for documentId: String) -> Bool {
        guard let session = examSessions[documentId] else { return false }
        return !session.isSubmitted && !session.userAnswers.isEmpty
    }

    func resetSessions(forDocumentIds ids: Set<String>) {
        for id in ids {
            examSessions.removeValue(forKey: id)
        }
    }

    func examSession(for document: ArticleDocument, defaultSerif: Bool) -> ExamSessionController {
        if let existing = examSessions[document.id] {
            return existing
        }
        let created = ExamSessionController(document: document, useSerif: defaultSerif)
        examSessions[document.id] = created
        return created
    }

    // MARK: - Grammar Encyclopedia Filtering
    var allGrammarParts: [String] {
        ["全部", "词法篇", "句法核心篇", "特殊句式与实战"]
    }

    var allGrammarTopicsCount: Int {
        grammarCategories.reduce(0) { $0 + $1.topics.count }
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
