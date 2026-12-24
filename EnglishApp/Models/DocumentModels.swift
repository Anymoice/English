import Foundation

enum DocumentSourceType: String, Codable, CaseIterable, Identifiable, Sendable {
    case cet = "CET-4/6"
    case kaoyan = "考研英语"
    case ielts = "IELTS"
    case cgtn = "CGTN 外刊"

    var id: String { rawValue }

    var badgeTitle: String {
        switch self {
        case .cet: return "四六级"
        case .kaoyan: return "考研真题"
        case .ielts: return "雅思真题"
        case .cgtn: return "外刊拓展"
        }
    }

    var systemIcon: String {
        switch self {
        case .cet: return "doc.text.fill"
        case .kaoyan: return "books.vertical.fill"
        case .ielts: return "graduationcap.fill"
        case .cgtn: return "newspaper.fill"
        }
    }
}

struct ArticleDocument: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let sourceType: DocumentSourceType
    let collectionTitle: String
    let title: String
    let subtitle: String?
    let recommendedMinutes: Int
    let audioFilename: String?
    let paragraphs: [ArticleParagraph]
    let questionGroups: [QuestionGroup]

    var isExamPaper: Bool { !questionGroups.isEmpty }

    var allQuestions: [QuestionItem] {
        questionGroups.flatMap(\.questions).sorted { $0.number < $1.number }
    }
}

struct ArticleParagraph: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let label: String?
    let translation: String
    let sentences: [ArticleSentence]
}

struct ArticleSentence: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let text: String
    let audioStart: Double?
    let audioEnd: Double?
}

enum QuestionGroupType: String, Codable, Hashable, Sendable {
    case tfng = "tfng"
    case singleChoice = "single_choice"
    case gapFill = "gap_fill"
    case matching = "matching"
    case multiSelect = "multi_select"
}

struct QuestionGroup: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let type: QuestionGroupType
    let title: String
    let instruction: String
    let sharedOptions: [QuestionOption]?
    let questions: [QuestionItem]
}

struct QuestionOption: Codable, Identifiable, Hashable, Sendable {
    let key: String
    let text: String
    var id: String { key }
}

struct ParaphrasePair: Codable, Hashable, Sendable {
    let questionPhrase: String
    let passagePhrase: String
}

struct QuestionItem: Codable, Identifiable, Hashable, Sendable {
    let number: Int
    let prompt: String
    let options: [QuestionOption]?
    let acceptedAnswers: [String]
    let evidenceSentenceIds: [String]
    let paraphrases: [ParaphrasePair]
    let explanation: String

    var id: Int { number }
}

struct GrammarCategory: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let order: Int
    let title: String
    let icon: String
    let summary: String
    let topics: [GrammarTopic]
}

struct GrammarExample: Codable, Hashable, Sendable {
    let en: String
    let zh: String
}

struct GrammarTopic: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let code: String
    let title: String
    let coreLogic: String
    let formula: String
    let details: [String]
    let examples: [GrammarExample]
    let examTip: String
}

enum VocabDeckCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case gaokao = "gaokao"
    case cetKaoyan = "cet_kaoyan"
    case toeflIelts = "toefl_ielts"
    case collected = "collected"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .gaokao: return "高考词汇"
        case .cetKaoyan: return "四六级 · 考研"
        case .toeflIelts: return "托福 · 雅思"
        case .collected: return "真题生词本"
        }
    }

    var subtitle: String {
        switch self {
        case .gaokao: return "高考考纲 3500 高频核心词与书面表达搭配"
        case .cetKaoyan: return "四六级与考研 5500 熟词僻义、学术动词与长难句词"
        case .toeflIelts: return "托福与雅思学术场景高频词及考场同义替换库"
        case .collected: return "刷题复盘中随手点选收集的一词多源真实考场例句"
        }
    }

    var icon: String {
        switch self {
        case .gaokao: return "sparkles.rectangle.stack"
        case .cetKaoyan: return "books.vertical.fill"
        case .toeflIelts: return "globe.americas.fill"
        case .collected: return "bookmark.square.fill"
        }
    }
}

struct SeedVocabItem: Codable, Hashable, Sendable {
    let lemma: String
    let phonetic: String
    let briefDefinition: String
    let category: VocabDeckCategory
    let examNote: String
    let exampleEn: String
    let exampleZh: String
}

enum AnswerEvaluator {
    static func normalize(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "\u{2019}", with: "'")
            .replacingOccurrences(of: "-", with: " ")
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    static func isCorrect(userAnswer: String, acceptedAnswers: [String]) -> Bool {
        let candidate = normalize(userAnswer)
        guard !candidate.isEmpty else { return false }
        return acceptedAnswers.contains { normalize($0) == candidate }
    }
}
