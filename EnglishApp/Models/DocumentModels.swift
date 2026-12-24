import Foundation

enum DocumentSourceType: String, Codable, CaseIterable, Identifiable, Sendable {
    case ielts = "IELTS"
    case cet = "CET-4/6"
    case kaoyan = "考研英语"
    case cgtn = "CGTN 外刊"

    var id: String { rawValue }

    var badgeTitle: String {
        switch self {
        case .ielts: return "雅思真题"
        case .cet: return "四六级"
        case .kaoyan: return "考研真题"
        case .cgtn: return "CGTN 精读"
        }
    }

    var systemIcon: String {
        switch self {
        case .ielts: return "graduationcap"
        case .cet: return "doc.text"
        case .kaoyan: return "books.vertical"
        case .cgtn: return "newspaper"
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

    var isExamPaper: Bool {
        !questionGroups.isEmpty
    }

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
