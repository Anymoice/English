import Foundation

enum DocumentSourceType: String, Codable, CaseIterable, Identifiable, Sendable {
    case kaoyan = "考研英语"
    case kaoyan2 = "考研英语二"
    case cet4 = "CET-4"
    case cet6 = "CET-6"
    case ielts = "IELTS"
    case cetLegacy = "CET-4/6"

    var id: String { rawValue }

    static var selectableSubjects: [DocumentSourceType] {
        [.kaoyan, .kaoyan2, .cet4, .cet6, .ielts]
    }

    var dropdownTitle: String {
        switch self {
        case .kaoyan: return "考研英语（一）"
        case .kaoyan2: return "考研英语（二）"
        case .cet4: return "大学英语四级"
        case .cet6: return "大学英语六级"
        case .ielts: return "雅思学术真题"
        case .cetLegacy: return "四六级真题"
        }
    }

    var badgeTitle: String {
        switch self {
        case .cet4: return "四级 CET-4"
        case .cet6: return "六级 CET-6"
        case .cetLegacy: return "四六级"
        case .kaoyan: return "考研英语一"
        case .kaoyan2: return "考研英语二"
        case .ielts: return "雅思 IELTS"
        }
    }
}

struct ArticleDocument: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let sourceType: DocumentSourceType
    let year: Int
    let sessionLabel: String
    let sectionBadge: String
    let sectionName: String
    let sectionOrder: Int
    let questionTypeGroup: String
    let paperTypeTag: String
    let collectionTitle: String
    let title: String
    let subtitle: String?
    let recommendedMinutes: Int
    let audioFilename: String?
    let paragraphs: [ArticleParagraph]
    let questionGroups: [QuestionGroup]

    enum CodingKeys: String, CodingKey {
        case id, sourceType, year, sessionLabel, sectionBadge, sectionName, sectionOrder, questionTypeGroup
        case paperTypeTag, collectionTitle, title, subtitle, recommendedMinutes, audioFilename, paragraphs, questionGroups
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
        sectionBadge = try c.decodeIfPresent(String.self, forKey: .sectionBadge) ?? "T1"
        sectionName = try c.decodeIfPresent(String.self, forKey: .sectionName) ?? paperTypeTag
        sectionOrder = try c.decodeIfPresent(Int.self, forKey: .sectionOrder) ?? 1
        questionTypeGroup = try c.decodeIfPresent(String.self, forKey: .questionTypeGroup) ?? "阅读理解"
    }

    var isExamPaper: Bool { !questionGroups.isEmpty }

    var allQuestions: [QuestionItem] {
        questionGroups.flatMap(\.questions).sorted { $0.number < $1.number }
    }

    func group(forQuestionNumber number: Int) -> QuestionGroup? {
        questionGroups.first { grp in
            grp.questions.contains { $0.number == number }
        }
    }

    func paragraphLabel(containingSentenceId sentenceId: String) -> String? {
        for para in paragraphs {
            if para.sentences.contains(where: { $0.id == sentenceId }) {
                return para.label
            }
        }
        return nil
    }

    func paragraphId(containingSentenceId sentenceId: String) -> String? {
        for para in paragraphs {
            if para.sentences.contains(where: { $0.id == sentenceId }) {
                return para.id
            }
        }
        return nil
    }
}

struct ArticleParagraph: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let label: String?
    let translation: String
    let sentences: [ArticleSentence]
    let isFramedBox: Bool?
    let boxSignOff: String?
    let imageFilename: String?

    init(
        id: String,
        label: String? = nil,
        translation: String,
        sentences: [ArticleSentence],
        isFramedBox: Bool? = nil,
        boxSignOff: String? = nil,
        imageFilename: String? = nil
    ) {
        self.id = id
        self.label = label
        self.translation = translation
        self.sentences = sentences
        self.isFramedBox = isFramedBox
        self.boxSignOff = boxSignOff
        self.imageFilename = imageFilename
    }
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
    case subjective = "subjective"
}

struct QuestionGroup: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let type: QuestionGroupType
    let title: String
    let instruction: String
    let imageFilename: String?
    let sharedOptions: [QuestionOption]?
    let noteSheetLines: [String]?
    let questions: [QuestionItem]

    enum CodingKeys: String, CodingKey {
        case id, type, title, instruction, imageFilename, sharedOptions, noteSheetLines, questions
    }

    init(
        id: String,
        type: QuestionGroupType,
        title: String,
        instruction: String,
        imageFilename: String? = nil,
        sharedOptions: [QuestionOption]? = nil,
        noteSheetLines: [String]? = nil,
        questions: [QuestionItem]
    ) {
        self.id = id
        self.type = type
        self.title = title
        self.instruction = instruction
        self.imageFilename = imageFilename
        self.sharedOptions = sharedOptions
        self.noteSheetLines = noteSheetLines
        self.questions = questions
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        type = try c.decode(QuestionGroupType.self, forKey: .type)
        title = try c.decode(String.self, forKey: .title)
        instruction = try c.decode(String.self, forKey: .instruction)
        imageFilename = try c.decodeIfPresent(String.self, forKey: .imageFilename)
        sharedOptions = try c.decodeIfPresent([QuestionOption].self, forKey: .sharedOptions)
        noteSheetLines = try c.decodeIfPresent([String].self, forKey: .noteSheetLines)
        questions = try c.decode([QuestionItem].self, forKey: .questions)
    }

    var isListOfHeadingsGroup: Bool {
        guard type == .matching else { return false }
        let combined = "\(title) \(instruction)".lowercased()
        if combined.contains("heading") { return true }
        let keys = (sharedOptions ?? []).map { $0.key.lowercased() }
        return keys.contains("i") && keys.contains("ii") && keys.contains("iii")
    }

    var isSummaryCompletionGroup: Bool {
        guard type == .gapFill else { return false }
        let combined = "\(title) \(instruction)".lowercased()
        return combined.contains("summary") || combined.contains("摘要")
    }

    var isYesNoNotGiven: Bool {
        if title.uppercased().contains("YES / NO / NOT GIVEN") || title.uppercased().contains("YES/NO/NOT GIVEN") {
            return true
        }
        let keys = (sharedOptions ?? questions.first?.options ?? []).map { $0.key.uppercased().trimmingCharacters(in: .whitespaces) }
        return keys == ["YES", "NO", "NOT GIVEN"]
    }

    var highlightedRuleBadges: [String] {
        let up = instruction.uppercased()
        var badges: [String] = []
        let wordRules = [
            "ONE WORD AND/OR A NUMBER",
            "ONE WORD ONLY",
            "NO MORE THAN TWO WORDS AND/OR A NUMBER",
            "NO MORE THAN TWO WORDS",
            "NO MORE THAN THREE WORDS AND/OR A NUMBER",
            "NO MORE THAN THREE WORDS",
            "CHOOSE TWO LETTERS",
            "CHOOSE THREE LETTERS"
        ]
        for rule in wordRules {
            if up.contains(rule) {
                badges.append(rule)
                break
            }
        }
        if up.contains("MORE THAN ONCE") {
            badges.append("NB 字母可重复选")
        }
        return badges
    }

    var conciseInstructionText: String {
        var s = instruction
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        s = s.replacingOccurrences(
            of: "(?i)^Questions?\\s+\\d{1,2}(?:\\s*[\\-–—toand&]+\\s*\\d{1,2})?\\s*",
            with: "",
            options: .regularExpression
        )
        s = s.replacingOccurrences(
            of: "(?i)Write\\s+(?:your\\s+answers?|the\\s+correct\\s+(?:letter|number)[,\\sA-Za-z0-9\\-–—]*?)\\s+in\\s+boxes?\\s+\\d{1,2}[^.]*\\.?",
            with: "",
            options: .regularExpression
        )
        s = s.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return s
    }
}

struct QuestionOption: Codable, Identifiable, Hashable, Sendable {
    let key: String
    let text: String
    var id: String { key }

    var splitBilingualParts: (english: String, chinese: String?) {
        let components = text.components(separatedBy: "\n【译文】")
        if components.count >= 2 {
            return (
                components[0].trimmingCharacters(in: .whitespacesAndNewlines),
                components.dropFirst().joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
            )
        }
        return (text.trimmingCharacters(in: .whitespacesAndNewlines), nil)
    }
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

// MARK: - Rich 36-Chapter Grammar Encyclopedia & 180-Question Mock Drill Models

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
    let id: String?
    let difficultyTag: String?
    let question: String
    let options: [String]
    let answerIndex: Int
    let explanation: String

    func resolvedId(topicId: String, index: Int) -> String {
        if let id, !id.isEmpty { return id }
        return "\(topicId)_q\(index + 1)"
    }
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
    let deepDive: String?
    let longSentenceStrategy: String?
    let formula: String
    let comparisonTable: GrammarComparisonTable?
    let details: [String]
    let mistakes: [GrammarMistakePair]
    let examples: [GrammarExample]
    let examTip: String
    let quiz: GrammarQuizItem?
    let quizzes: [GrammarQuizItem]?

    var allQuizzes: [GrammarQuizItem] {
        if let quizzes, !quizzes.isEmpty {
            return quizzes
        }
        if let quiz {
            return [quiz]
        }
        return []
    }
}

// MARK: - 7-Dimension WordBook & PhraseBook Desk Models

enum VocabBookKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case word = "word"
    case phrase = "phrase"

    var id: String { rawValue }
}

enum VocabStage: String, Codable, CaseIterable, Identifiable, Sendable {
    case gaokao = "高考阶段"
    case cet = "四六级阶段"
    case tem = "专四专八"
    case kaoyan = "考研阶段"
    case toeflIelts = "托福雅思"
    case collected = "真题生词本"

    var id: String { rawValue }

    static var standardStages: [VocabStage] {
        [.gaokao, .cet, .tem, .kaoyan, .toeflIelts]
    }

    var shortTitle: String {
        switch self {
        case .gaokao: return "高考"
        case .cet: return "四六级"
        case .tem: return "专四专八"
        case .kaoyan: return "考研"
        case .toeflIelts: return "托福雅思"
        case .collected: return "生词本"
        }
    }

    var coverCode: String {
        switch self {
        case .gaokao: return "GK"
        case .cet: return "CET"
        case .tem: return "TEM"
        case .kaoyan: return "KY"
        case .toeflIelts: return "INTL"
        case .collected: return "NOTE"
        }
    }
}

enum VocabDeskFilterTab: String, CaseIterable, Identifiable, Sendable {
    case gaokao = "高考"
    case cet = "四六级"
    case tem = "专四专八"
    case kaoyan = "考研"
    case toeflIelts = "托福雅思"
    case phrases = "短语"
    case collected = "生词本"

    var id: String { rawValue }

    static func matching(book: VocabBookMeta) -> VocabDeskFilterTab {
        if book.id == VocabBookMeta.collectedBook.id { return .collected }
        if book.kind == .phrase { return .phrases }
        switch book.stage {
        case .gaokao: return .gaokao
        case .cet: return .cet
        case .tem: return .tem
        case .kaoyan: return .kaoyan
        case .toeflIelts: return .toeflIelts
        case .collected: return .collected
        }
    }
}

struct VocabBookMeta: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let stage: VocabStage
    let kind: VocabBookKind
    let title: String
    let subtitle: String
    let tag: String
    let level: String
    let pairedPhraseBookId: String?

    enum CodingKeys: String, CodingKey {
        case id, stage, kind, title, subtitle, tag, level, pairedPhraseBookId
    }

    init(
        id: String,
        stage: VocabStage,
        kind: VocabBookKind = .word,
        title: String,
        subtitle: String,
        tag: String,
        level: String,
        pairedPhraseBookId: String? = nil
    ) {
        self.id = id
        self.stage = stage
        self.kind = kind
        self.title = title
        self.subtitle = subtitle
        self.tag = tag
        self.level = level
        self.pairedPhraseBookId = pairedPhraseBookId
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        stage = try c.decode(VocabStage.self, forKey: .stage)
        kind = try c.decodeIfPresent(VocabBookKind.self, forKey: .kind) ?? .word
        title = try c.decode(String.self, forKey: .title)
        subtitle = try c.decode(String.self, forKey: .subtitle)
        tag = try c.decode(String.self, forKey: .tag)
        level = try c.decode(String.self, forKey: .level)
        pairedPhraseBookId = try c.decodeIfPresent(String.self, forKey: .pairedPhraseBookId)
    }

    static let collectedBook = VocabBookMeta(
        id: "collected_exam_book",
        stage: .collected,
        kind: .word,
        title: "真题精读自收生词本",
        subtitle: "刷真题时轻触任意单词或点亮书签即可连同原句归档至此",
        tag: "真题原句",
        level: "自定义积累"
    )
}

struct VocabRelatedItem: Codable, Hashable, Identifiable, Sendable {
    let word: String
    let meaning: String

    var id: String { "\(word)|\(meaning)" }
}

struct VocabExampleItem: Codable, Hashable, Identifiable, Sendable {
    let en: String
    let zh: String
    let source: String?

    var id: String { en }

    init(en: String, zh: String, source: String? = nil) {
        self.en = en
        self.zh = zh
        self.source = source
    }
}

struct SeedCatalogWord: Codable, Hashable, Sendable {
    let bookId: String
    let lemma: String
    let phonetic: String
    let briefDefinition: String
    let examNote: String
    let etymology: String
    let derivatives: [VocabRelatedItem]
    let lookAlikes: [VocabRelatedItem]
    let synonyms: [VocabRelatedItem]
    let collocations: [VocabRelatedItem]
    let examples: [VocabExampleItem]
    let exampleEn: String
    let exampleZh: String

    enum CodingKeys: String, CodingKey {
        case bookId, lemma, phonetic, briefDefinition, examNote
        case etymology, derivatives, lookAlikes, synonyms, collocations, examples
        case exampleEn, exampleZh
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        bookId = try c.decode(String.self, forKey: .bookId)
        lemma = try c.decode(String.self, forKey: .lemma)
        phonetic = try c.decodeIfPresent(String.self, forKey: .phonetic) ?? ""
        briefDefinition = try c.decode(String.self, forKey: .briefDefinition)
        examNote = try c.decodeIfPresent(String.self, forKey: .examNote) ?? ""
        etymology = try c.decodeIfPresent(String.self, forKey: .etymology) ?? ""
        derivatives = try c.decodeIfPresent([VocabRelatedItem].self, forKey: .derivatives) ?? []
        lookAlikes = try c.decodeIfPresent([VocabRelatedItem].self, forKey: .lookAlikes) ?? []
        synonyms = try c.decodeIfPresent([VocabRelatedItem].self, forKey: .synonyms) ?? []
        collocations = try c.decodeIfPresent([VocabRelatedItem].self, forKey: .collocations) ?? []
        let decodedExamples = try c.decodeIfPresent([VocabExampleItem].self, forKey: .examples) ?? []
        let legacyEn = try c.decodeIfPresent(String.self, forKey: .exampleEn) ?? decodedExamples.first?.en ?? ""
        let legacyZh = try c.decodeIfPresent(String.self, forKey: .exampleZh) ?? decodedExamples.first?.zh ?? ""
        exampleEn = legacyEn
        exampleZh = legacyZh
        if decodedExamples.isEmpty && !legacyEn.isEmpty {
            examples = [VocabExampleItem(en: legacyEn, zh: legacyZh, source: nil)]
        } else {
            examples = decodedExamples
        }
    }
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

    static func expandedAcceptedSet(_ acceptedAnswers: [String]) -> Set<String> {
        var result: Set<String> = []
        for raw in acceptedAnswers {
            let parts = raw.contains(" / ") ? raw.components(separatedBy: " / ") : [raw]
            for item in parts {
                let base = normalize(item)
                if !base.isEmpty {
                    result.insert(base)
                }
                if item.contains("(") && item.contains(")") {
                    let withoutParen = normalize(
                        item.replacingOccurrences(of: "\\([^)]*\\)", with: " ", options: .regularExpression)
                    )
                    if !withoutParen.isEmpty {
                        result.insert(withoutParen)
                    }
                    let withParen = normalize(
                        item.replacingOccurrences(of: "(", with: " ").replacingOccurrences(of: ")", with: " ")
                    )
                    if !withParen.isEmpty {
                        result.insert(withParen)
                    }
                }
            }
        }
        return result
    }

    static func isCorrect(userAnswer: String, acceptedAnswers: [String]) -> Bool {
        let candidate = normalize(userAnswer)
        guard !candidate.isEmpty else { return false }
        if candidate.hasPrefix("[mastered]") { return true }
        if candidate.hasPrefix("[review]") { return false }
        return expandedAcceptedSet(acceptedAnswers).contains(candidate)
    }
}

struct PackManifestEntry: Codable, Hashable, Sendable {
    let filename: String
    let sourceType: DocumentSourceType
    let years: [Int]
    let documentCount: Int
    let questionCount: Int
}

struct PackManifestFile: Codable, Sendable {
    let version: String
    let generatedAt: String
    let packs: [PackManifestEntry]
}

struct AggregatedExamQuestionItem: Identifiable, Sendable {
    let key: String
    let document: ArticleDocument
    let group: QuestionGroup
    let question: QuestionItem
    let lastUserAnswer: String
    let isBookmarked: Bool

    var id: String { key }
}

extension ArticleDocument {
    var theoreticalAudioDuration: Double {
        var maxEnd: Double = 0
        for p in paragraphs {
            for s in p.sentences {
                if let e = s.audioEnd, e > maxEnd {
                    maxEnd = e
                }
            }
        }
        return maxEnd
    }

    /// Displays "剑4".."剑21" for Cambridge IELTS papers and standard 4-digit year for Kaoyan / CET papers.
    var displayYearOrBookLabel: String {
        if id.hasPrefix("cam"), id.count >= 5, let bookNum = Int(id.dropFirst(3).prefix(2)) {
            return "剑\(bookNum)"
        }
        return String(year)
    }

    /// Exact ASCII English word count across all paragraphs in this passage (used by v1.2.0 Speed-Reading WPM Trainer).
    var totalPassageWordCount: Int {
        var total = 0
        for p in paragraphs {
            for s in p.sentences {
                total += s.text.split { $0.isWhitespace || $0.isNewline }
                    .filter { tok in tok.contains(where: { $0.isASCII && $0.isLetter }) }
                    .count
            }
        }
        return max(1, total)
    }

    /// Layout category key used by v1.3.0 per-section-kind split ratio memory ("listening", "writing", "cloze", "reading").
    var sectionLayoutKey: String {
        let qtg = questionTypeGroup
        if audioFilename != nil || qtg.contains("听力") { return "listening" }
        if qtg.contains("写作") || qtg.contains("翻译") || qtg.contains("口语") { return "writing" }
        if qtg.contains("完形") || qtg.contains("选词") { return "cloze" }
        return "reading"
    }

    /// Computes the 1:1 acoustic clock scale (never stretches across trailing 30-70s silent IELTS answer-checking pauses).
    static func effectiveAudioTimestampScale(theoreticalMax: Double, actualDuration: Double) -> Double {
        (theoreticalMax > actualDuration + 2.0 && actualDuration > 10.0) ? (actualDuration / theoreticalMax) : 1.0
    }
}

extension ArticleSentence {
    /// Inserts non-intrusive `/` thought-group pause markers at natural clause, relative, and prepositional phrase boundaries.
    var thoughtGroupChunkedText: String {
        let raw = text
        guard raw.count >= 35 else { return raw }
        var out = raw
        out = out.replacingOccurrences(of: ",\\s+", with: ", / ", options: .regularExpression)
        out = out.replacingOccurrences(of: ";\\s+", with: "; / ", options: .regularExpression)
        let clauseBoundaries = "(?i)(?<=[a-z0-9\"”’)])\\s+(?=(?:which|that|who|whom|whose|where|although|though|whereas|while|because|unless|whether|provided\\s+that|so\\s+that|in\\s+order\\s+to|rather\\s+than|as\\s+well\\s+as)\\b)"
        out = out.replacingOccurrences(of: clauseBoundaries, with: " / ", options: .regularExpression)
        return out
    }

    /// Splits dialogue speaker tags (e.g. "W: ...", "M: ...", "WOMAN: Good morning...", or "Tutor: Right, let's...") for speaker-turn UI pills & multi-voice TTS.
    var speakerDialogueSplit: (speaker: String, utterance: String)? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let pattern = "^(?:[A-Z][A-Z0-9 &'()./\\-]{0,24}|(?:Woman|Man|Tutor|Student|Advisor|Interviewer|Presenter|Lecturer|Speaker|Receptionist|Officer|Manager|Agent|Customer|Caller|Host|Guide|Assistant|Doctor|Nurse|Professor)(?:\\s+\\d+)?):\\s+"
        guard let range = trimmed.range(of: pattern, options: .regularExpression) else {
            return nil
        }
        let prefix = trimmed[range]
        let speaker = prefix
            .replacingOccurrences(of: ":", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let rest = String(trimmed[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !speaker.isEmpty, !rest.isEmpty else { return nil }
        return (speaker, rest)
    }
}
