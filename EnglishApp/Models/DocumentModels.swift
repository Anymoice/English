import Foundation

enum DocumentSourceType: String, Codable, CaseIterable, Identifiable, Sendable {
    case cet4 = "CET-4"
    case cet6 = "CET-6"
    case cetLegacy = "CET-4/6"
    case kaoyan = "考研英语"
    case ielts = "IELTS"

    var id: String { rawValue }

    var badgeTitle: String {
        switch self {
        case .cet4: return "四级 CET-4"
        case .cet6: return "六级 CET-6"
        case .cetLegacy: return "四六级"
        case .kaoyan: return "考研真题"
        case .ielts: return "雅思 IELTS"
        }
    }

    var shortLabel: String {
        switch self {
        case .cet4: return "四级"
        case .cet6: return "六级"
        case .cetLegacy: return "四六级"
        case .kaoyan: return "考研"
        case .ielts: return "雅思"
        }
    }
}

struct ArticleDocument: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let sourceType: DocumentSourceType
    let year: Int
    let sessionLabel: String
    let paperTypeTag: String
    let collectionTitle: String
    let title: String
    let subtitle: String?
    let recommendedMinutes: Int
    let audioFilename: String?
    let paragraphs: [ArticleParagraph]
    let questionGroups: [QuestionGroup]

    enum CodingKeys: String, CodingKey {
        case id, sourceType, year, sessionLabel, paperTypeTag, collectionTitle
        case title, subtitle, recommendedMinutes, audioFilename, paragraphs, questionGroups
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        sourceType = try c.decode(DocumentSourceType.self, forKey: .sourceType)
        collectionTitle = try c.decode(String.self, forKey: .collectionTitle)
        title = try c.decode(String.self, forKey: .title)
        subtitle = try c.decodeIfPresent(String.self, forKey: .subtitle)
        recommendedMinutes = try c.decodeIfPresent(Int.self, forKey: .recommendedMinutes) ?? 15
        audioFilename = try c.decodeIfPresent(String.self, forKey: .audioFilename)
        paragraphs = try c.decode([ArticleParagraph].self, forKey: .paragraphs)
        questionGroups = try c.decode([QuestionGroup].self, forKey: .questionGroups)
        year = try c.decodeIfPresent(Int.self, forKey: .year) ?? 2024
        sessionLabel = try c.decodeIfPresent(String.self, forKey: .sessionLabel) ?? collectionTitle
        paperTypeTag = try c.decodeIfPresent(String.self, forKey: .paperTypeTag) ?? "真题精练"
    }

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

// MARK: - Rich Grammar Encyclopedia Models (10 Modules x 30 Chapters)

struct GrammarComparisonTable: Codable, Hashable, Sendable {
    let headers: [String]
    let rows: [[String]]
}

struct GrammarMistakePair: Codable, Hashable, Sendable {
    let wrong: String
    let right: String
    let reason: String
}

struct GrammarExample: Codable, Hashable, Sendable {
    let en: String
    let zh: String
    let structureNote: String?
}

struct GrammarQuizItem: Codable, Hashable, Sendable {
    let question: String
    let options: [String]
    let answerIndex: Int
    let explanation: String
}

struct GrammarCategory: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let order: Int
    let part: String
    let title: String
    let icon: String
    let summary: String
    let topics: [GrammarTopic]
}

struct GrammarTopic: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let code: String
    let title: String
    let levelTag: String
    let coreLogic: String
    let formula: String
    let comparisonTable: GrammarComparisonTable?
    let details: [String]
    let mistakes: [GrammarMistakePair]
    let examples: [GrammarExample]
    let examTip: String
    let quiz: GrammarQuizItem?
}

// MARK: - 3-Step Vocabulary Stage -> WordBook -> Study Models

enum VocabStage: String, Codable, CaseIterable, Identifiable, Sendable {
    case gaokao = "高考阶段"
    case cet = "四六级阶段"
    case kaoyan = "考研阶段"
    case toeflIelts = "托福雅思"
    case collected = "真题生词本"

    var id: String { rawValue }

    var shortTitle: String {
        switch self {
        case .gaokao: return "高考"
        case .cet: return "四六级"
        case .kaoyan: return "考研"
        case .toeflIelts: return "托福雅思"
        case .collected: return "生词本"
        }
    }

    var stageSubtitle: String {
        switch self {
        case .gaokao: return "考纲 3500 核心词与读后续写书面高分表达"
        case .cet: return "四级高频骨干词与六级深度阅读翻译进阶词汇"
        case .kaoyan: return "英一/英二外刊同源论证词与高频熟词僻义专项"
        case .toeflIelts: return "剑雅阅读听力同义替换链与托福学术学科核心词"
        case .collected: return "刷真题复盘时随手点选沉淀的一词多源考场例句"
        }
    }

    var coverCode: String {
        switch self {
        case .gaokao: return "GK"
        case .cet: return "CET"
        case .kaoyan: return "KY"
        case .toeflIelts: return "INTL"
        case .collected: return "NOTE"
        }
    }
}

struct VocabBookMeta: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let stage: VocabStage
    let title: String
    let subtitle: String
    let tag: String
    let level: String

    static let collectedBook = VocabBookMeta(
        id: "collected_exam_book",
        stage: .collected,
        title: "真题精读自收生词本",
        subtitle: "在题库精读复盘中点选任意单词即可连同真题原句自动归档至此",
        tag: "考场原句",
        level: "动态积累"
    )
}

struct SeedCatalogWord: Codable, Hashable, Sendable {
    let bookId: String
    let lemma: String
    let phonetic: String
    let briefDefinition: String
    let examNote: String
    let exampleEn: String
    let exampleZh: String
}

struct VocabCatalogPayload: Codable, Sendable {
    let books: [VocabBookMeta]
    let words: [SeedCatalogWord]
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
