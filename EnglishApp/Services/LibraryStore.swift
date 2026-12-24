import Foundation
import Observation

@MainActor
@Observable
final class LibraryStore {
    var documents: [ArticleDocument] = []
    var selectedFilter: SidebarSection = .all
    var selectedDocumentId: String?
    var showingImporter: Bool = false
    var importErrorMessage: String?
    var flashcardRevealed: Bool = false

    private var examSessions: [String: ExamSessionController] = [:]
    private var readerSessions: [String: ReaderSessionController] = [:]

    enum SidebarSection: String, CaseIterable, Identifiable {
        case all = "全部文库"
        case ielts = "雅思真题"
        case cet = "四六级真题"
        case kaoyan = "考研英语"
        case cgtn = "CGTN 外刊"
        case flashcards = "单词闪卡舱"
        case history = "刷题档案"

        var id: String { rawValue }

        var icon: String {
            switch self {
            case .all: return "tray.full"
            case .ielts: return "graduationcap"
            case .cet: return "doc.text"
            case .kaoyan: return "books.vertical"
            case .cgtn: return "newspaper"
            case .flashcards: return "rectangle.stack.fill"
            case .history: return "chart.bar.doc.horizontal"
            }
        }
    }

    init() {
        loadAllDocuments()
    }

    var filteredDocuments: [ArticleDocument] {
        switch selectedFilter {
        case .all, .flashcards, .history:
            return documents
        case .ielts:
            return documents.filter { $0.sourceType == .ielts }
        case .cet:
            return documents.filter { $0.sourceType == .cet }
        case .kaoyan:
            return documents.filter { $0.sourceType == .kaoyan }
        case .cgtn:
            return documents.filter { $0.sourceType == .cgtn }
        }
    }

    var activeDocument: ArticleDocument? {
        if let selectedDocumentId,
           let matched = filteredDocuments.first(where: { $0.id == selectedDocumentId }) {
            return matched
        }
        return filteredDocuments.first
    }

    func examSession(for document: ArticleDocument) -> ExamSessionController {
        if let existing = examSessions[document.id] {
            return existing
        }
        let created = ExamSessionController(document: document)
        examSessions[document.id] = created
        return created
    }

    func readerSession(for document: ArticleDocument) -> ReaderSessionController {
        if let existing = readerSessions[document.id] {
            return existing
        }
        let created = ReaderSessionController()
        readerSessions[document.id] = created
        return created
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
            if let data = try? Data(contentsOf: url),
               let doc = try? decoder.decode(ArticleDocument.self, from: data),
               !loaded.contains(where: { $0.id == doc.id }) {
                loaded.append(doc)
            }
        }
        documents = loaded.sorted { $0.id < $1.id }
        if selectedDocumentId == nil {
            selectedDocumentId = documents.first?.id
        }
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
        selectedDocumentId = doc.id
        return doc
    }
}
