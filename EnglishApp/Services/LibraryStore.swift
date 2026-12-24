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

enum QuestionBankExamFilter: String, CaseIterable, Identifiable {
    case all = "全部"
    case cet4 = "四级"
    case cet6 = "六级"
    case kaoyan = "考研"
    case ielts = "雅思"

    var id: String { rawValue }
}

struct YearExamSection: Identifiable {
    let year: Int
    let papers: [ArticleDocument]
    var id: Int { year }
}

@MainActor
@Observable
final class VocabStudySessionController: Identifiable {
    let id = UUID()
    let book: VocabBookMeta
    var wordIds: [String]
    var currentIndex: Int = 0
    var isRevealed: Bool = false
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
}

@MainActor
@Observable
final class LibraryStore {
    var selectedTab: MainTabItem = .vocab

    // Tab 1: 3-Step Stage -> WordBook -> Study Session state
    var selectedVocabStage: VocabStage = .kaoyan
    var inspectingBook: VocabBookMeta?
    var activeStudySession: VocabStudySessionController?
    var bookDetailSearchText: String = ""
    var maskDefinitionsInBookList: Bool = false
    var revealedListWordIds: Set<String> = []

    // Tab 2: Multi-Year Chronological Question Bank state
    var documents: [ArticleDocument] = []
    var bankExamFilter: QuestionBankExamFilter = .all
    var selectedExamYear: Int = 0 // 0 = All Years
    var activeExamDocument: ArticleDocument?
    var showingImporter: Bool = false
    var importErrorMessage: String?

    // Tab 3: 10-Module x 30-Chapter Grammar Encyclopedia state
    var grammarCategories: [GrammarCategory] = []
    var selectedGrammarPart: String = "全部"
    var selectedGrammarCategoryId: String = "all"
    var grammarSearchText: String = ""
    var showBookmarkedGrammarOnly: Bool = false
    var grammarQuizSelections: [String: Int] = [:]

    // Tab 4: Profile state
    var showingResetConfirmation: Bool = false

    private var examSessions: [String: ExamSessionController] = [:]

    init() {
        loadAllDocuments()
        loadGrammarCompendium()
    }

    // MARK: - Vocab Session Launch
    func startVocabStudySession(for book: VocabBookMeta, dataStore: EnglishDataStore) {
        dataStore.setActiveBook(book.id)
        let queue = dataStore.studyQueue(forBook: book.id)
        activeStudySession = VocabStudySessionController(
            book: book,
            wordIds: queue.map(\.id)
        )
    }

    func toggleWordRowReveal(_ id: String) {
        if revealedListWordIds.contains(id) {
            revealedListWordIds.remove(id)
        } else {
            revealedListWordIds.insert(id)
        }
    }

    // MARK: - Chronological Exam Filtering & Year Grouping
    var examFilteredByCategory: [ArticleDocument] {
        let exams = documents.filter(\.isExamPaper)
        switch bankExamFilter {
        case .all:
            return exams
        case .cet4:
            return exams.filter { $0.sourceType == .cet4 || $0.sourceType == .cetLegacy }
        case .cet6:
            return exams.filter { $0.sourceType == .cet6 }
        case .kaoyan:
            return exams.filter { $0.sourceType == .kaoyan }
        case .ielts:
            return exams.filter { $0.sourceType == .ielts }
        }
    }

    var availableYearsForCurrentFilter: [Int] {
        Array(Set(examFilteredByCategory.map(\.year))).sorted(by: >)
    }

    var yearGroupedExamSections: [YearExamSection] {
        let base = examFilteredByCategory.filter { doc in
            selectedExamYear == 0 || doc.year == selectedExamYear
        }
        let grouped = Dictionary(grouping: base, by: \.year)
        return grouped.keys.sorted(by: >).map { yr in
            let papers = (grouped[yr] ?? []).sorted { lhs, rhs in
                if lhs.sourceType.rawValue != rhs.sourceType.rawValue {
                    return lhs.sourceType.rawValue < rhs.sourceType.rawValue
                }
                return lhs.sessionLabel < rhs.sessionLabel
            }
            return YearExamSection(year: yr, papers: papers)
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

    var categoriesInSelectedPart: [GrammarCategory] {
        guard selectedGrammarPart != "全部" else { return grammarCategories }
        return grammarCategories.filter { $0.part == selectedGrammarPart }
    }

    func filteredGrammarCategories(bookmarkedIds: Set<String>) -> [GrammarCategory] {
        let query = grammarSearchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return categoriesInSelectedPart.compactMap { cat in
            if selectedGrammarCategoryId != "all" && cat.id != selectedGrammarCategoryId {
                return nil
            }
            let matchingTopics = cat.topics.filter { topic in
                if showBookmarkedGrammarOnly && !bookmarkedIds.contains(topic.id) {
                    return false
                }
                guard !query.isEmpty else { return true }
                return topic.title.lowercased().contains(query)
                    || topic.code.lowercased().contains(query)
                    || topic.coreLogic.lowercased().contains(query)
                    || topic.formula.lowercased().contains(query)
                    || topic.examTip.lowercased().contains(query)
                    || topic.details.contains(where: { $0.lowercased().contains(query) })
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

    // MARK: - Bundle & External Pack Loading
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
            if let data = try? Data(contentsOf: url),
               let doc = try? decoder.decode(ArticleDocument.self, from: data),
               !loaded.contains(where: { $0.id == doc.id }) {
                loaded.append(doc)
            }
        }
        documents = loaded.sorted { lhs, rhs in
            if lhs.year != rhs.year { return lhs.year > rhs.year }
            return lhs.id < rhs.id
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
        let doc = try JSONDecoder().decode(ArticleDocument.self, from: data)
        if let dir = userPacksDirectory {
            let destination = dir.appendingPathComponent("\(doc.id).json")
            try data.write(to: destination, options: .atomic)
        }
        loadAllDocuments()
        return doc
    }
}
