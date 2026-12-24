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
        case .vocab: return "character.book.closed.fill"
        case .questionBank: return "doc.text.magnifyingglass"
        case .grammar: return "text.book.closed.fill"
        case .profile: return "person.crop.circle.fill"
        }
    }
}

enum VocabStudyMode: String, CaseIterable, Identifiable {
    case flashcard = "闪卡背诵"
    case list = "词表速刷"

    var id: String { rawValue }
}

enum QuestionBankFilter: String, CaseIterable, Identifiable {
    case all = "全部真题"
    case cet = "四六级"
    case kaoyan = "考研"
    case ielts = "雅思"

    var id: String { rawValue }
}

@MainActor
@Observable
final class LibraryStore {
    var selectedTab: MainTabItem = .vocab

    var selectedVocabCategory: VocabDeckCategory = .toeflIelts
    var vocabStudyMode: VocabStudyMode = .flashcard
    var vocabSearchText: String = ""
    var flashcardRevealed: Bool = false
    var maskDefinitionsInList: Bool = false
    var revealedListWordIds: Set<String> = []

    var documents: [ArticleDocument] = []
    var bankFilter: QuestionBankFilter = .all
    var activeExamDocument: ArticleDocument?
    var showingImporter: Bool = false
    var importErrorMessage: String?

    var grammarCategories: [GrammarCategory] = []
    var selectedGrammarCategoryId: String = "all"
    var grammarSearchText: String = ""
    var showBookmarkedGrammarOnly: Bool = false

    var showingResetConfirmation: Bool = false

    private var examSessions: [String: ExamSessionController] = [:]

    init() {
        loadAllDocuments()
        loadGrammarCompendium()
    }

    var examBankDocuments: [ArticleDocument] {
        let exams = documents.filter(\.isExamPaper)
        switch bankFilter {
        case .all:
            return exams
        case .cet:
            return exams.filter { $0.sourceType == .cet }
        case .kaoyan:
            return exams.filter { $0.sourceType == .kaoyan }
        case .ielts:
            return exams.filter { $0.sourceType == .ielts }
        }
    }

    var allGrammarTopicsCount: Int {
        grammarCategories.reduce(0) { $0 + $1.topics.count }
    }

    func filteredGrammarCategories(bookmarkedIds: Set<String>) -> [GrammarCategory] {
        let query = grammarSearchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return grammarCategories.compactMap { cat in
            if selectedGrammarCategoryId != "all" && cat.id != selectedGrammarCategoryId {
                return nil
            }
            let matchingTopics = cat.topics.filter { topic in
                if showBookmarkedGrammarOnly && !bookmarkedIds.contains(topic.id) {
                    return false
                }
                guard !query.isEmpty else { return true }
                return topic.title.lowercased().contains(query)
                    || topic.coreLogic.lowercased().contains(query)
                    || topic.formula.lowercased().contains(query)
                    || topic.examTip.lowercased().contains(query)
                    || topic.details.contains(where: { $0.lowercased().contains(query) })
            }
            guard !matchingTopics.isEmpty else { return nil }
            return GrammarCategory(
                id: cat.id,
                order: cat.order,
                title: cat.title,
                icon: cat.icon,
                summary: cat.summary,
                topics: matchingTopics
            )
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

    func toggleWordRowReveal(_ id: String) {
        if revealedListWordIds.contains(id) {
            revealedListWordIds.remove(id)
        } else {
            revealedListWordIds.insert(id)
        }
    }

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

        let decoder = JSONDecoder()
        for url in (externalURLs + rootURLs + subURLs) {
            let fname = url.lastPathComponent
            if fname == "vocab_packs.json" || fname == "grammar_compendium.json" {
                continue
            }
            if let data = try? Data(contentsOf: url),
               let doc = try? decoder.decode(ArticleDocument.self, from: data),
               !loaded.contains(where: { $0.id == doc.id }) {
                loaded.append(doc)
            }
        }
        documents = loaded.sorted { $0.id < $1.id }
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
