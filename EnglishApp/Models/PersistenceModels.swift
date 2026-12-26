import SwiftUI
import Observation

enum AppearancePreference: String, Codable, CaseIterable, Identifiable, Sendable {
    case system = "跟随系统"
    case light = "纯白浅色"
    case dark = "纯粹深色"

    var id: String { rawValue }

    init(from decoder: Decoder) throws {
        let raw = (try? decoder.singleValueContainer().decode(String.self)) ?? "跟随系统"
        switch raw {
        case "纯白浅色", "浅色暖白": self = .light
        case "纯粹深色", "深色暗夜": self = .dark
        default: self = .system
        }
    }
}

enum StudyGoalTarget: String, Codable, CaseIterable, Identifiable, Sendable {
    case kaoyan = "考研英语一 80+"
    case kaoyan2 = "考研英语二 80+"
    case ielts = "雅思冲刺 7.5+"
    case cet = "四六级 600+"
    case gaokao = "高考英语 135+"

    var id: String { rawValue }

    init(from decoder: Decoder) throws {
        let raw = (try? decoder.singleValueContainer().decode(String.self)) ?? "考研英语一 80+"
        switch raw {
        case "考研英语 80+", "考研英语一 80+": self = .kaoyan
        case "考研英语二 80+": self = .kaoyan2
        case "雅思冲刺 7.5+": self = .ielts
        case "四六级 600+": self = .cet
        case "高考英语 135+": self = .gaokao
        default: self = .kaoyan
        }
    }
}

enum WordBookListFilter: String, CaseIterable, Identifiable, Sendable {
    case all = "全部"
    case unlearned = "未学"
    case learning = "学习中"
    case mastered = "已牢记"
    case starred = "已收藏"

    var id: String { rawValue }
}

struct InProgressExamDraft: Codable, Hashable, Sendable {
    var userAnswers: [Int: String]
    var subjectiveDrafts: [Int: String]
    var flaggedQuestions: Set<Int>
    var wordBankPOSTags: [String: String]
    var elapsedSeconds: Int
    var updatedAt: Date

    init(
        userAnswers: [Int: String] = [:],
        subjectiveDrafts: [Int: String] = [:],
        flaggedQuestions: Set<Int> = [],
        wordBankPOSTags: [String: String] = [:],
        elapsedSeconds: Int = 0,
        updatedAt: Date = .now
    ) {
        self.userAnswers = userAnswers
        self.subjectiveDrafts = subjectiveDrafts
        self.flaggedQuestions = flaggedQuestions
        self.wordBankPOSTags = wordBankPOSTags
        self.elapsedSeconds = elapsedSeconds
        self.updatedAt = updatedAt
    }

    enum CodingKeys: String, CodingKey {
        case userAnswers, subjectiveDrafts, flaggedQuestions, wordBankPOSTags, elapsedSeconds, updatedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        userAnswers = try c.decodeIfPresent([Int: String].self, forKey: .userAnswers) ?? [:]
        subjectiveDrafts = try c.decodeIfPresent([Int: String].self, forKey: .subjectiveDrafts) ?? [:]
        flaggedQuestions = try c.decodeIfPresent(Set<Int>.self, forKey: .flaggedQuestions) ?? []
        wordBankPOSTags = try c.decodeIfPresent([String: String].self, forKey: .wordBankPOSTags) ?? [:]
        elapsedSeconds = try c.decodeIfPresent(Int.self, forKey: .elapsedSeconds) ?? 0
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? .now
    }
}

struct WordProgressRecord: Codable, Hashable, Sendable {
    var isStarred: Bool
    var createdAt: Date
    var nextReviewAt: Date
    var stability: Double
    var difficulty: Double
    var reviewCount: Int
    var updatedAt: Date

    init(
        isStarred: Bool = false,
        createdAt: Date = .now,
        nextReviewAt: Date = .now,
        stability: Double = 1.0,
        difficulty: Double = 5.0,
        reviewCount: Int = 0,
        updatedAt: Date = .now
    ) {
        self.isStarred = isStarred
        self.createdAt = createdAt
        self.nextReviewAt = nextReviewAt
        self.stability = stability
        self.difficulty = difficulty
        self.reviewCount = reviewCount
        self.updatedAt = updatedAt
    }

    enum CodingKeys: String, CodingKey {
        case isStarred, createdAt, nextReviewAt, stability, difficulty, reviewCount, updatedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        isStarred = try c.decodeIfPresent(Bool.self, forKey: .isStarred) ?? false
        let created = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? .now
        createdAt = created
        nextReviewAt = try c.decodeIfPresent(Date.self, forKey: .nextReviewAt) ?? .now
        stability = try c.decodeIfPresent(Double.self, forKey: .stability) ?? 1.0
        difficulty = try c.decodeIfPresent(Double.self, forKey: .difficulty) ?? 5.0
        reviewCount = try c.decodeIfPresent(Int.self, forKey: .reviewCount) ?? 0
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? created
    }

    var isMastered: Bool {
        reviewCount >= 2 && stability >= 3.0
    }

    var isLearned: Bool {
        reviewCount >= 1
    }

    var isDefaultUntouched: Bool {
        !isStarred && reviewCount == 0
    }

    /// Calibrated FSRS-5 4-Grade interval projection (1=忘记, 2=困难, 3=良好, 4=简单).
    func fsrsNextState(forGrade grade: Int) -> (stability: Double, difficulty: Double, intervalDays: Double) {
        let isFirstReview = (reviewCount == 0)
        let dFactor = max(0.58, 1.32 - (difficulty - 5.0) * 0.075)
        switch grade {
        case 1: // 忘记 (Again ~15m)
            let nextS = isFirstReview ? 0.42 : max(0.45, stability * 0.38)
            let nextD = min(10.0, difficulty + 0.85)
            return (nextS, nextD, 15.0 / 1440.0)
        case 2: // 困难 (Hard)
            let nextS = isFirstReview ? 1.15 : max(1.0, stability * 1.24 * dFactor)
            let nextD = min(10.0, difficulty + 0.32)
            let days = isFirstReview ? 0.5 : max(1.0, nextS * 0.85)
            return (nextS, nextD, days)
        case 3: // 良好 (Good)
            let nextS = isFirstReview ? 2.6 : max(2.4, stability * 2.35 * dFactor)
            let nextD = max(1.0, difficulty - 0.20)
            return (nextS, nextD, nextS)
        default: // 简单 (Easy)
            let nextS = isFirstReview ? 5.4 : max(4.2, stability * 3.15 * dFactor)
            let nextD = max(1.0, difficulty - 0.45)
            let days = isFirstReview ? 5.5 : nextS * 1.32
            return (nextS, nextD, days)
        }
    }

    func predictedIntervalLabel(forGrade grade: Int) -> String {
        let days = fsrsNextState(forGrade: grade).intervalDays
        if days < (1.5 / 24.0) {
            return "\(max(5, Int((days * 1440.0).rounded())))分钟"
        } else if days < 1.0 {
            return "\(max(1, Int((days * 24.0).rounded())))小时"
        } else if days < 30.0 {
            return "\(max(1, Int(days.rounded())))天"
        } else {
            return String(format: "%.1f月", days / 30.0)
        }
    }

    mutating func applyReview(grade: Int, now: Date = .now) {
        let next = fsrsNextState(forGrade: grade)
        reviewCount += 1
        updatedAt = now
        stability = next.stability
        difficulty = next.difficulty
        nextReviewAt = now.addingTimeInterval(next.intervalDays * 86_400)
    }

    mutating func markInstantMastered(now: Date = .now) {
        reviewCount = max(2, reviewCount + 1)
        stability = max(7.0, stability * 3.0)
        nextReviewAt = now.addingTimeInterval(14 * 86_400)
        updatedAt = now
    }
}

struct WordListRowItem: Identifiable, Hashable, Sendable {
    let id: String
    let bookId: String
    let rank: Int
    let lemma: String
    let phonetic: String
    let briefDefinition: String
    let etymology: String
    let examNote: String
    let corpusFreq: Int
    let isStarred: Bool
    let reviewCount: Int
    let stability: Double

    var isMastered: Bool {
        reviewCount >= 2 && stability >= 3.0
    }

    var statusLabel: String? {
        if isMastered { return "已牢记" }
        if reviewCount > 0 { return "已背 \(reviewCount) 次" }
        return nil
    }
}


struct SavedExamSentence: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var documentId: String
    var sourceTitle: String
    var sentenceId: String
    var englishText: String
    var chineseTranslation: String
    var note: String
    var savedAt: Date

    init(
        documentId: String,
        sourceTitle: String,
        sentenceId: String,
        englishText: String,
        chineseTranslation: String,
        note: String = "",
        savedAt: Date = .now
    ) {
        self.id = "\(documentId)|\(sentenceId)"
        self.documentId = documentId
        self.sourceTitle = sourceTitle
        self.sentenceId = sentenceId
        self.englishText = englishText
        self.chineseTranslation = chineseTranslation
        self.note = note
        self.savedAt = savedAt
    }
}

enum ExamPracticeKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case strictTimedMock = "strict_mock"
    case instantStudy = "instant_study"

    var id: String { rawValue }

    var displayLabel: String {
        switch self {
        case .strictTimedMock: return "严格模考"
        case .instantStudy: return "边做边析"
        }
    }
}

enum AnalyticsAttemptScope: String, Codable, CaseIterable, Identifiable, Sendable {
    case strictOnly = "仅看模考"
    case allAttempts = "全部练习"

    var id: String { rawValue }
}

struct AttemptRecord: Codable, Identifiable, Hashable, Sendable {
    var id: UUID
    var documentId: String
    var documentTitle: String
    var sourceRaw: String
    var completedAt: Date
    var elapsedSeconds: Int
    var correctCount: Int
    var totalCount: Int
    var answers: [Int: String]
    var practiceKind: ExamPracticeKind

    enum CodingKeys: String, CodingKey {
        case id, documentId, documentTitle, sourceRaw, completedAt, elapsedSeconds, correctCount, totalCount, answers, practiceKind
    }

    init(
        id: UUID = UUID(),
        documentId: String,
        documentTitle: String,
        sourceRaw: String,
        completedAt: Date = .now,
        elapsedSeconds: Int,
        correctCount: Int,
        totalCount: Int,
        answers: [Int: String],
        practiceKind: ExamPracticeKind = .instantStudy
    ) {
        self.id = id
        self.documentId = documentId
        self.documentTitle = documentTitle
        self.sourceRaw = sourceRaw
        self.completedAt = completedAt
        self.elapsedSeconds = elapsedSeconds
        self.correctCount = correctCount
        self.totalCount = totalCount
        self.answers = answers
        self.practiceKind = practiceKind
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        documentId = try c.decode(String.self, forKey: .documentId)
        let title = try c.decodeIfPresent(String.self, forKey: .documentTitle) ?? documentId
        documentTitle = title
        sourceRaw = try c.decodeIfPresent(String.self, forKey: .sourceRaw) ?? ""
        completedAt = try c.decodeIfPresent(Date.self, forKey: .completedAt) ?? .now
        elapsedSeconds = try c.decodeIfPresent(Int.self, forKey: .elapsedSeconds) ?? 1
        correctCount = try c.decodeIfPresent(Int.self, forKey: .correctCount) ?? 0
        totalCount = try c.decodeIfPresent(Int.self, forKey: .totalCount) ?? 0
        answers = try c.decodeIfPresent([Int: String].self, forKey: .answers) ?? [:]
        if let kind = try c.decodeIfPresent(ExamPracticeKind.self, forKey: .practiceKind) {
            practiceKind = kind
        } else {
            practiceKind = title.contains("模考") ? .strictTimedMock : .instantStudy
        }
    }
}

struct WordOccurrence: Codable, Identifiable, Hashable, Sendable {
    var id: UUID
    var surfaceForm: String
    var sourceTitle: String
    var sentenceId: String
    var sentenceText: String
    var sentenceTranslation: String
    var paraphraseNote: String?
    var audioStart: Double?
    var audioEnd: Double?
    var capturedAt: Date

    init(
        id: UUID = UUID(),
        surfaceForm: String,
        sourceTitle: String,
        sentenceId: String,
        sentenceText: String,
        sentenceTranslation: String,
        paraphraseNote: String? = nil,
        audioStart: Double? = nil,
        audioEnd: Double? = nil,
        capturedAt: Date = .now
    ) {
        self.id = id
        self.surfaceForm = surfaceForm
        self.sourceTitle = sourceTitle
        self.sentenceId = sentenceId
        self.sentenceText = sentenceText
        self.sentenceTranslation = sentenceTranslation
        self.paraphraseNote = paraphraseNote
        self.audioStart = audioStart
        self.audioEnd = audioEnd
        self.capturedAt = capturedAt
    }
}

struct VocabWord: Codable, Identifiable, Hashable, Sendable {
    var bookId: String
    var lemma: String
    var phonetic: String
    var briefDefinition: String
    var examNote: String
    var etymology: String
    var derivatives: [VocabRelatedItem]
    var lookAlikes: [VocabRelatedItem]
    var synonyms: [VocabRelatedItem]
    var collocations: [VocabRelatedItem]
    var examples: [VocabExampleItem]
    var isStarred: Bool
    var createdAt: Date
    var nextReviewAt: Date
    var stability: Double
    var difficulty: Double
    var reviewCount: Int
    var occurrences: [WordOccurrence]

    var id: String { "\(bookId)_\(lemma)" }

    enum CodingKeys: String, CodingKey {
        case bookId, category, lemma, phonetic, briefDefinition, examNote
        case etymology, derivatives, lookAlikes, synonyms, collocations, examples
        case isStarred, createdAt, nextReviewAt, stability, difficulty, reviewCount, occurrences
    }

    init(
        bookId: String,
        lemma: String,
        phonetic: String = "",
        briefDefinition: String,
        examNote: String = "",
        etymology: String = "",
        derivatives: [VocabRelatedItem] = [],
        lookAlikes: [VocabRelatedItem] = [],
        synonyms: [VocabRelatedItem] = [],
        collocations: [VocabRelatedItem] = [],
        examples: [VocabExampleItem] = [],
        isStarred: Bool = false,
        createdAt: Date = .now,
        nextReviewAt: Date = .now,
        stability: Double = 1.0,
        difficulty: Double = 5.0,
        reviewCount: Int = 0,
        occurrences: [WordOccurrence] = []
    ) {
        self.bookId = bookId
        self.lemma = lemma.lowercased()
        self.phonetic = phonetic
        self.briefDefinition = briefDefinition
        self.examNote = examNote
        self.etymology = etymology
        self.derivatives = derivatives
        self.lookAlikes = lookAlikes
        self.synonyms = synonyms
        self.collocations = collocations
        self.examples = examples
        self.isStarred = isStarred
        self.createdAt = createdAt
        self.nextReviewAt = nextReviewAt
        self.stability = stability
        self.difficulty = difficulty
        self.reviewCount = reviewCount
        self.occurrences = occurrences
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if let bid = try c.decodeIfPresent(String.self, forKey: .bookId) {
            self.bookId = bid
        } else {
            let legacyCat = (try? c.decodeIfPresent(String.self, forKey: .category)) ?? "collected"
            switch legacyCat {
            case "gaokao": self.bookId = "gk_core"
            case "cet_kaoyan": self.bookId = "ky_core"
            case "toefl_ielts": self.bookId = "ielts_synonym"
            default: self.bookId = VocabBookMeta.collectedBook.id
            }
        }
        self.lemma = try c.decode(String.self, forKey: .lemma).lowercased()
        self.phonetic = try c.decodeIfPresent(String.self, forKey: .phonetic) ?? ""
        self.briefDefinition = try c.decode(String.self, forKey: .briefDefinition)
        self.examNote = try c.decodeIfPresent(String.self, forKey: .examNote) ?? ""
        self.etymology = try c.decodeIfPresent(String.self, forKey: .etymology) ?? ""
        self.derivatives = try c.decodeIfPresent([VocabRelatedItem].self, forKey: .derivatives) ?? []
        self.lookAlikes = try c.decodeIfPresent([VocabRelatedItem].self, forKey: .lookAlikes) ?? []
        self.synonyms = try c.decodeIfPresent([VocabRelatedItem].self, forKey: .synonyms) ?? []
        self.collocations = try c.decodeIfPresent([VocabRelatedItem].self, forKey: .collocations) ?? []
        self.examples = try c.decodeIfPresent([VocabExampleItem].self, forKey: .examples) ?? []
        self.isStarred = try c.decodeIfPresent(Bool.self, forKey: .isStarred) ?? false
        self.createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? .now
        self.nextReviewAt = try c.decodeIfPresent(Date.self, forKey: .nextReviewAt) ?? .now
        self.stability = try c.decodeIfPresent(Double.self, forKey: .stability) ?? 1.0
        self.difficulty = try c.decodeIfPresent(Double.self, forKey: .difficulty) ?? 5.0
        self.reviewCount = try c.decodeIfPresent(Int.self, forKey: .reviewCount) ?? 0
        self.occurrences = try c.decodeIfPresent([WordOccurrence].self, forKey: .occurrences) ?? []
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(bookId, forKey: .bookId)
        try c.encode(lemma, forKey: .lemma)
        try c.encode(phonetic, forKey: .phonetic)
        try c.encode(briefDefinition, forKey: .briefDefinition)
        try c.encode(examNote, forKey: .examNote)
        try c.encode(etymology, forKey: .etymology)
        try c.encode(derivatives, forKey: .derivatives)
        try c.encode(lookAlikes, forKey: .lookAlikes)
        try c.encode(synonyms, forKey: .synonyms)
        try c.encode(collocations, forKey: .collocations)
        try c.encode(examples, forKey: .examples)
        try c.encode(isStarred, forKey: .isStarred)
        try c.encode(createdAt, forKey: .createdAt)
        try c.encode(nextReviewAt, forKey: .nextReviewAt)
        try c.encode(stability, forKey: .stability)
        try c.encode(difficulty, forKey: .difficulty)
        try c.encode(reviewCount, forKey: .reviewCount)
        try c.encode(occurrences, forKey: .occurrences)
    }

    var allDisplayExamples: [VocabExampleItem] {
        var result: [VocabExampleItem] = []
        var seen = Set<String>()

        func push(_ item: VocabExampleItem) {
            let key = item.en.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !key.isEmpty && !seen.contains(key) else { return }
            seen.insert(key)
            result.append(item)
        }

        if bookId == VocabBookMeta.collectedBook.id {
            for occ in occurrences where !occ.sentenceId.hasPrefix("seed_") {
                push(VocabExampleItem(en: occ.sentenceText, zh: occ.sentenceTranslation, source: "真题自收 · \(occ.sourceTitle)"))
            }
        }
        for ex in examples {
            push(ex)
        }
        for occ in occurrences where !occ.sentenceId.hasPrefix("seed_") {
            push(VocabExampleItem(en: occ.sentenceText, zh: occ.sentenceTranslation, source: occ.sourceTitle))
        }
        return result
    }

    var primaryFrontExample: VocabExampleItem? {
        allDisplayExamples.first
    }

    func matchesSearchQuery(_ lowerQuery: String) -> Bool {
        if lemma.contains(lowerQuery)
            || briefDefinition.lowercased().contains(lowerQuery)
            || examNote.lowercased().contains(lowerQuery)
            || etymology.lowercased().contains(lowerQuery) {
            return true
        }
        if derivatives.contains(where: { $0.word.lowercased().contains(lowerQuery) || $0.meaning.lowercased().contains(lowerQuery) }) {
            return true
        }
        if synonyms.contains(where: { $0.word.lowercased().contains(lowerQuery) || $0.meaning.lowercased().contains(lowerQuery) }) {
            return true
        }
        if lookAlikes.contains(where: { $0.word.lowercased().contains(lowerQuery) }) {
            return true
        }
        if collocations.contains(where: { $0.word.lowercased().contains(lowerQuery) || $0.meaning.lowercased().contains(lowerQuery) }) {
            return true
        }
        return false
    }

    var isMastered: Bool {
        reviewCount >= 2 && stability >= 3.0
    }

    var isLearned: Bool {
        reviewCount >= 1
    }

    mutating func applyReview(grade: Int, now: Date = .now) {
        var rec = WordProgressRecord(
            isStarred: isStarred,
            createdAt: createdAt,
            nextReviewAt: nextReviewAt,
            stability: stability,
            difficulty: difficulty,
            reviewCount: reviewCount
        )
        rec.applyReview(grade: grade, now: now)
        reviewCount = rec.reviewCount
        stability = rec.stability
        difficulty = rec.difficulty
        nextReviewAt = rec.nextReviewAt
    }

    func predictedIntervalLabel(forGrade grade: Int) -> String {
        WordProgressRecord(
            isStarred: isStarred,
            createdAt: createdAt,
            nextReviewAt: nextReviewAt,
            stability: stability,
            difficulty: difficulty,
            reviewCount: reviewCount
        ).predictedIntervalLabel(forGrade: grade)
    }

    mutating func markInstantMastered(now: Date = .now) {
        var rec = WordProgressRecord(
            isStarred: isStarred,
            createdAt: createdAt,
            nextReviewAt: nextReviewAt,
            stability: stability,
            difficulty: difficulty,
            reviewCount: reviewCount
        )
        rec.markInstantMastered(now: now)
        reviewCount = rec.reviewCount
        stability = rec.stability
        nextReviewAt = rec.nextReviewAt
    }
}

struct ReviewForecastDayPoint: Identifiable, Hashable, Sendable {
    let id: String
    let dayLabel: String
    let dueCount: Int
    let isToday: Bool
}

struct EnglishPersistedSnapshot: Codable, Sendable {
    var schemaVersion: Int = 12
    var preferencesUpdatedAt: Date = .now
    var activeWordBookId: String = "ky_core"
    var smartWordOrderEnabled: Bool = true
    var attempts: [AttemptRecord] = []
    var inProgressExams: [String: InProgressExamDraft] = [:]
    var wordProgress: [String: WordProgressRecord] = [:]
    var collectedWords: [VocabWord] = []
    var masteredGrammarTopicIds: Set<String> = []
    var bookmarkedGrammarTopicIds: Set<String> = []
    var grammarQuizRecords: [String: Int] = [:]
    var dailyActivityCounts: [String: Int] = [:]
    var dailyNewWordsCounts: [String: Int] = [:]
    var dailyReviewWordsCounts: [String: Int] = [:]
    var dailyWordGoal: Int = 30
    var appearance: AppearancePreference = .system
    var preferSerifPassageFont: Bool = true
    var englishFontStyle: EnglishFontStyle = .newYork
    var englishFontSizeScale: EnglishFontSizeScale = .standard
    var targetGoal: StudyGoalTarget = .kaoyan
    var pronunciationAccent: PronunciationAccent = .uk
    var autoSpeakInSpelling: Bool = true
    var spellingGroupSize: Int = 10
    var savedSentences: [SavedExamSentence] = []
    var bookmarkedQuestionKeys: Set<String> = []
    var dismissedWrongQuestionKeys: Set<String> = []
    var sentenceHighlights: [String: Int] = [:]
    var sentenceMarginNotes: [String: String] = [:]
    var wrongQuestionStreaks: [String: Int] = [:]
    var examCountdownDate: Date? = nil
    var savedWritingTemplateIds: Set<String> = []
    var customWritingImitations: [String: String] = [:]
    var passageFreehandStrokes: [String: Data] = [:]
    var cetAudioMirrorBaseURL: String = ""
    var starredParaphraseIds: Set<String> = []
    var splitRatioBySectionKind: [String: Double] = [:]

    enum CodingKeys: String, CodingKey {
        case schemaVersion, preferencesUpdatedAt, activeWordBookId, smartWordOrderEnabled
        case attempts, inProgressExams, wordProgress, collectedWords, vocabWords
        case masteredGrammarTopicIds, bookmarkedGrammarTopicIds, grammarQuizRecords
        case dailyActivityCounts, dailyNewWordsCounts, dailyReviewWordsCounts
        case dailyWordGoal, appearance, preferSerifPassageFont, englishFontStyle, englishFontSizeScale, targetGoal
        case pronunciationAccent, autoSpeakInSpelling, spellingGroupSize
        case savedSentences, bookmarkedQuestionKeys, dismissedWrongQuestionKeys
        case sentenceHighlights, sentenceMarginNotes, wrongQuestionStreaks, examCountdownDate
        case savedWritingTemplateIds, customWritingImitations, passageFreehandStrokes, cetAudioMirrorBaseURL, starredParaphraseIds
        case splitRatioBySectionKind
    }

    init(
        schemaVersion: Int = 12,
        preferencesUpdatedAt: Date = .now,
        activeWordBookId: String = "ky_core",
        smartWordOrderEnabled: Bool = true,
        attempts: [AttemptRecord] = [],
        inProgressExams: [String: InProgressExamDraft] = [:],
        wordProgress: [String: WordProgressRecord] = [:],
        collectedWords: [VocabWord] = [],
        masteredGrammarTopicIds: Set<String> = [],
        bookmarkedGrammarTopicIds: Set<String> = [],
        grammarQuizRecords: [String: Int] = [:],
        dailyActivityCounts: [String: Int] = [:],
        dailyNewWordsCounts: [String: Int] = [:],
        dailyReviewWordsCounts: [String: Int] = [:],
        dailyWordGoal: Int = 30,
        appearance: AppearancePreference = .system,
        preferSerifPassageFont: Bool = true,
        englishFontStyle: EnglishFontStyle = .newYork,
        englishFontSizeScale: EnglishFontSizeScale = .standard,
        targetGoal: StudyGoalTarget = .kaoyan,
        pronunciationAccent: PronunciationAccent = .uk,
        autoSpeakInSpelling: Bool = true,
        spellingGroupSize: Int = 10,
        savedSentences: [SavedExamSentence] = [],
        bookmarkedQuestionKeys: Set<String> = [],
        dismissedWrongQuestionKeys: Set<String> = [],
        sentenceHighlights: [String: Int] = [:],
        sentenceMarginNotes: [String: String] = [:],
        wrongQuestionStreaks: [String: Int] = [:],
        examCountdownDate: Date? = nil,
        savedWritingTemplateIds: Set<String> = [],
        customWritingImitations: [String: String] = [:],
        passageFreehandStrokes: [String: Data] = [:],
        cetAudioMirrorBaseURL: String = "",
        starredParaphraseIds: Set<String> = [],
        splitRatioBySectionKind: [String: Double] = [:]
    ) {
        self.schemaVersion = schemaVersion
        self.preferencesUpdatedAt = preferencesUpdatedAt
        self.activeWordBookId = activeWordBookId
        self.smartWordOrderEnabled = smartWordOrderEnabled
        self.attempts = attempts
        self.inProgressExams = inProgressExams
        self.wordProgress = wordProgress
        self.collectedWords = collectedWords
        self.masteredGrammarTopicIds = masteredGrammarTopicIds
        self.bookmarkedGrammarTopicIds = bookmarkedGrammarTopicIds
        self.grammarQuizRecords = grammarQuizRecords
        self.dailyActivityCounts = dailyActivityCounts
        self.dailyNewWordsCounts = dailyNewWordsCounts
        self.dailyReviewWordsCounts = dailyReviewWordsCounts
        self.dailyWordGoal = dailyWordGoal
        self.appearance = appearance
        self.preferSerifPassageFont = preferSerifPassageFont
        self.englishFontStyle = englishFontStyle
        self.englishFontSizeScale = englishFontSizeScale
        self.targetGoal = targetGoal
        self.pronunciationAccent = pronunciationAccent
        self.autoSpeakInSpelling = autoSpeakInSpelling
        self.spellingGroupSize = spellingGroupSize
        self.savedSentences = savedSentences
        self.bookmarkedQuestionKeys = bookmarkedQuestionKeys
        self.dismissedWrongQuestionKeys = dismissedWrongQuestionKeys
        self.sentenceHighlights = sentenceHighlights
        self.sentenceMarginNotes = sentenceMarginNotes
        self.wrongQuestionStreaks = wrongQuestionStreaks
        self.examCountdownDate = examCountdownDate
        self.savedWritingTemplateIds = savedWritingTemplateIds
        self.customWritingImitations = customWritingImitations
        self.passageFreehandStrokes = passageFreehandStrokes
        self.cetAudioMirrorBaseURL = cetAudioMirrorBaseURL
        self.starredParaphraseIds = starredParaphraseIds
        self.splitRatioBySectionKind = splitRatioBySectionKind
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 6
        preferencesUpdatedAt = try c.decodeIfPresent(Date.self, forKey: .preferencesUpdatedAt) ?? Date(timeIntervalSince1970: 0)
        activeWordBookId = try c.decodeIfPresent(String.self, forKey: .activeWordBookId) ?? "ky_core"
        smartWordOrderEnabled = try c.decodeIfPresent(Bool.self, forKey: .smartWordOrderEnabled) ?? true
        attempts = try c.decodeIfPresent([AttemptRecord].self, forKey: .attempts) ?? []
        inProgressExams = try c.decodeIfPresent([String: InProgressExamDraft].self, forKey: .inProgressExams) ?? [:]

        var decodedProgress = try c.decodeIfPresent([String: WordProgressRecord].self, forKey: .wordProgress) ?? [:]
        var decodedCollected = try c.decodeIfPresent([VocabWord].self, forKey: .collectedWords) ?? []

        if let legacyWords = try c.decodeIfPresent([VocabWord].self, forKey: .vocabWords), !legacyWords.isEmpty {
            let collectedId = VocabBookMeta.collectedBook.id
            var collectedByLemma = Dictionary(uniqueKeysWithValues: decodedCollected.map { ($0.lemma, $0) })
            for lw in legacyWords {
                if lw.bookId == collectedId {
                    if let existing = collectedByLemma[lw.lemma] {
                        if lw.reviewCount > existing.reviewCount || lw.occurrences.count > existing.occurrences.count {
                            collectedByLemma[lw.lemma] = lw
                        }
                    } else {
                        collectedByLemma[lw.lemma] = lw
                    }
                } else if lw.reviewCount > 0 || lw.isStarred {
                    let rec = WordProgressRecord(
                        isStarred: lw.isStarred,
                        createdAt: lw.createdAt,
                        nextReviewAt: lw.nextReviewAt,
                        stability: lw.stability,
                        difficulty: lw.difficulty,
                        reviewCount: lw.reviewCount
                    )
                    if let old = decodedProgress[lw.id] {
                        if rec.reviewCount > old.reviewCount || (rec.isStarred && !old.isStarred) {
                            decodedProgress[lw.id] = rec
                        }
                    } else {
                        decodedProgress[lw.id] = rec
                    }
                }
            }
            decodedCollected = Array(collectedByLemma.values).sorted { $0.createdAt > $1.createdAt }
        }

        wordProgress = decodedProgress
        collectedWords = decodedCollected
        masteredGrammarTopicIds = try c.decodeIfPresent(Set<String>.self, forKey: .masteredGrammarTopicIds) ?? []
        bookmarkedGrammarTopicIds = try c.decodeIfPresent(Set<String>.self, forKey: .bookmarkedGrammarTopicIds) ?? []
        grammarQuizRecords = try c.decodeIfPresent([String: Int].self, forKey: .grammarQuizRecords) ?? [:]
        dailyActivityCounts = try c.decodeIfPresent([String: Int].self, forKey: .dailyActivityCounts) ?? [:]
        dailyNewWordsCounts = try c.decodeIfPresent([String: Int].self, forKey: .dailyNewWordsCounts) ?? [:]
        dailyReviewWordsCounts = try c.decodeIfPresent([String: Int].self, forKey: .dailyReviewWordsCounts) ?? [:]
        dailyWordGoal = try c.decodeIfPresent(Int.self, forKey: .dailyWordGoal) ?? 30
        appearance = try c.decodeIfPresent(AppearancePreference.self, forKey: .appearance) ?? .system
        let legacySerif = try c.decodeIfPresent(Bool.self, forKey: .preferSerifPassageFont) ?? true
        preferSerifPassageFont = legacySerif
        englishFontStyle = try c.decodeIfPresent(EnglishFontStyle.self, forKey: .englishFontStyle) ?? (legacySerif ? .newYork : .sfPro)
        englishFontSizeScale = try c.decodeIfPresent(EnglishFontSizeScale.self, forKey: .englishFontSizeScale) ?? .standard
        targetGoal = try c.decodeIfPresent(StudyGoalTarget.self, forKey: .targetGoal) ?? .kaoyan
        pronunciationAccent = try c.decodeIfPresent(PronunciationAccent.self, forKey: .pronunciationAccent) ?? .uk
        autoSpeakInSpelling = try c.decodeIfPresent(Bool.self, forKey: .autoSpeakInSpelling) ?? true
        spellingGroupSize = try c.decodeIfPresent(Int.self, forKey: .spellingGroupSize) ?? 10
        savedSentences = try c.decodeIfPresent([SavedExamSentence].self, forKey: .savedSentences) ?? []
        bookmarkedQuestionKeys = try c.decodeIfPresent(Set<String>.self, forKey: .bookmarkedQuestionKeys) ?? []
        dismissedWrongQuestionKeys = try c.decodeIfPresent(Set<String>.self, forKey: .dismissedWrongQuestionKeys) ?? []
        sentenceHighlights = try c.decodeIfPresent([String: Int].self, forKey: .sentenceHighlights) ?? [:]
        sentenceMarginNotes = try c.decodeIfPresent([String: String].self, forKey: .sentenceMarginNotes) ?? [:]
        wrongQuestionStreaks = try c.decodeIfPresent([String: Int].self, forKey: .wrongQuestionStreaks) ?? [:]
        examCountdownDate = try c.decodeIfPresent(Date.self, forKey: .examCountdownDate)
        savedWritingTemplateIds = try c.decodeIfPresent(Set<String>.self, forKey: .savedWritingTemplateIds) ?? []
        customWritingImitations = try c.decodeIfPresent([String: String].self, forKey: .customWritingImitations) ?? [:]
        passageFreehandStrokes = try c.decodeIfPresent([String: Data].self, forKey: .passageFreehandStrokes) ?? [:]
        cetAudioMirrorBaseURL = try c.decodeIfPresent(String.self, forKey: .cetAudioMirrorBaseURL) ?? ""
        starredParaphraseIds = try c.decodeIfPresent(Set<String>.self, forKey: .starredParaphraseIds) ?? []
        splitRatioBySectionKind = try c.decodeIfPresent([String: Double].self, forKey: .splitRatioBySectionKind) ?? [:]
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(12, forKey: .schemaVersion)
        try c.encode(preferencesUpdatedAt, forKey: .preferencesUpdatedAt)
        try c.encode(activeWordBookId, forKey: .activeWordBookId)
        try c.encode(smartWordOrderEnabled, forKey: .smartWordOrderEnabled)
        try c.encode(attempts, forKey: .attempts)
        try c.encode(inProgressExams, forKey: .inProgressExams)
        try c.encode(wordProgress, forKey: .wordProgress)
        try c.encode(collectedWords, forKey: .collectedWords)
        try c.encode(masteredGrammarTopicIds, forKey: .masteredGrammarTopicIds)
        try c.encode(bookmarkedGrammarTopicIds, forKey: .bookmarkedGrammarTopicIds)
        try c.encode(grammarQuizRecords, forKey: .grammarQuizRecords)
        try c.encode(dailyActivityCounts, forKey: .dailyActivityCounts)
        try c.encode(dailyNewWordsCounts, forKey: .dailyNewWordsCounts)
        try c.encode(dailyReviewWordsCounts, forKey: .dailyReviewWordsCounts)
        try c.encode(dailyWordGoal, forKey: .dailyWordGoal)
        try c.encode(appearance, forKey: .appearance)
        try c.encode(preferSerifPassageFont, forKey: .preferSerifPassageFont)
        try c.encode(englishFontStyle, forKey: .englishFontStyle)
        try c.encode(englishFontSizeScale, forKey: .englishFontSizeScale)
        try c.encode(targetGoal, forKey: .targetGoal)
        try c.encode(pronunciationAccent, forKey: .pronunciationAccent)
        try c.encode(autoSpeakInSpelling, forKey: .autoSpeakInSpelling)
        try c.encode(spellingGroupSize, forKey: .spellingGroupSize)
        try c.encode(savedSentences, forKey: .savedSentences)
        try c.encode(bookmarkedQuestionKeys, forKey: .bookmarkedQuestionKeys)
        try c.encode(dismissedWrongQuestionKeys, forKey: .dismissedWrongQuestionKeys)
        try c.encode(sentenceHighlights, forKey: .sentenceHighlights)
        try c.encode(sentenceMarginNotes, forKey: .sentenceMarginNotes)
        try c.encode(wrongQuestionStreaks, forKey: .wrongQuestionStreaks)
        try c.encodeIfPresent(examCountdownDate, forKey: .examCountdownDate)
        try c.encode(savedWritingTemplateIds, forKey: .savedWritingTemplateIds)
        try c.encode(customWritingImitations, forKey: .customWritingImitations)
        try c.encode(passageFreehandStrokes, forKey: .passageFreehandStrokes)
        try c.encode(cetAudioMirrorBaseURL, forKey: .cetAudioMirrorBaseURL)
        try c.encode(starredParaphraseIds, forKey: .starredParaphraseIds)
        try c.encode(splitRatioBySectionKind, forKey: .splitRatioBySectionKind)
    }
}

struct BookDetailedStats: Sendable {
    let total: Int
    let unlearned: Int
    let learning: Int
    let mastered: Int
    let dueReview: Int

    var learnedTotal: Int { learning + mastered }
    var learnedPercentageText: String {
        guard total > 0 else { return "0.0%" }
        let pct = Double(learnedTotal) / Double(total) * 100.0
        return String(format: "%.1f%%", pct)
    }
    var learnedRatio: Double {
        guard total > 0 else { return 0 }
        return min(1.0, Double(learnedTotal) / Double(total))
    }
}

@MainActor
@Observable
final class EnglishDataStore {
    var preferencesUpdatedAt: Date = .now
    var activeWordBookId: String = "ky_core"
    var smartWordOrderEnabled: Bool = true
    var catalogBooks: [VocabBookMeta] = []
    var attempts: [AttemptRecord] = []
    var inProgressExams: [String: InProgressExamDraft] = [:]
    var wordProgress: [String: WordProgressRecord] = [:]
    var collectedWords: [VocabWord] = []
    var masteredGrammarTopicIds: Set<String> = []
    var bookmarkedGrammarTopicIds: Set<String> = []
    var grammarQuizRecords: [String: Int] = [:]
    var dailyActivityCounts: [String: Int] = [:]
    var dailyNewWordsCounts: [String: Int] = [:]
    var dailyReviewWordsCounts: [String: Int] = [:]
    var dailyWordGoal: Int = 30
    var appearance: AppearancePreference = .system
    var preferSerifPassageFont: Bool = true
    var englishFontStyle: EnglishFontStyle = .newYork
    var englishFontSizeScale: EnglishFontSizeScale = .standard
    var targetGoal: StudyGoalTarget = .kaoyan
    var pronunciationAccent: PronunciationAccent = .uk
    var autoSpeakInSpelling: Bool = true
    var spellingGroupSize: Int = 10
    var savedSentences: [SavedExamSentence] = []
    var bookmarkedQuestionKeys: Set<String> = []
    var dismissedWrongQuestionKeys: Set<String> = []
    var sentenceHighlights: [String: Int] = [:]
    var sentenceMarginNotes: [String: String] = [:]
    var wrongQuestionStreaks: [String: Int] = [:]
    var examCountdownDate: Date? = nil
    var savedWritingTemplateIds: Set<String> = []
    var customWritingImitations: [String: String] = [:]
    var passageFreehandStrokes: [String: Data] = [:]
    var cetAudioMirrorBaseURL: String = ""
    var starredParaphraseIds: Set<String> = []
    var splitRatioBySectionKind: [String: Double] = [:]
    var analyticsAttemptScope: AnalyticsAttemptScope = .allAttempts

    /// Attached iCloud Drive Folder Sync Service (pushes automatically on study mutations)
    weak var cloudSyncService: ICloudFolderSyncService?

    private let storageURL: URL
    private let strokesDirectoryURL: URL
    private let lexicon = SyllabusLexiconService.shared
    private var pendingSaveTask: Task<Void, Never>?
    private var hasUnflushedLocalChanges: Bool = false
    private var pendingCloudPush: Bool = false

    init(customStorageURL: URL? = nil, seedFromBundle: Bool = true) {
        if let customStorageURL {
            self.storageURL = customStorageURL
            self.strokesDirectoryURL = customStorageURL.deletingLastPathComponent()
                .appendingPathComponent("EnglishStrokes_" + customStorageURL.deletingPathExtension().lastPathComponent, isDirectory: true)
        } else {
            let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            let folder = base.appendingPathComponent("English", isDirectory: true)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            self.storageURL = folder.appendingPathComponent("english_store_v2.json")
            self.strokesDirectoryURL = folder.appendingPathComponent("EnglishStrokes", isDirectory: true)
        }
        try? FileManager.default.createDirectory(at: self.strokesDirectoryURL, withIntermediateDirectories: true)
        loadFromDisk()
        if seedFromBundle {
            loadBundledVocabCatalog()
        }
    }

    var preferredScheme: ColorScheme? {
        switch appearance {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    var totalSyllabusEntriesCount: Int {
        lexicon.totalBookWordCount
    }

    var uniqueSyllabusHeadwordsCount: Int {
        lexicon.summaries.count
    }

    var allBooksIncludingCollected: [VocabBookMeta] {
        catalogBooks + [VocabBookMeta.collectedBook]
    }

    private var sortedKnownBookIdsDesc: [String] {
        allBooksIncludingCollected.map(\.id).sorted { $0.count > $1.count }
    }

    func parseWordId(_ wordId: String) -> (bookId: String, lemma: String)? {
        for bid in sortedKnownBookIdsDesc {
            let prefix = bid + "_"
            if wordId.hasPrefix(prefix) {
                let lemma = String(wordId.dropFirst(prefix.count)).lowercased()
                if !lemma.isEmpty {
                    return (bid, lemma)
                }
            }
        }
        return nil
    }

    /// Fast lookup set of all collected or starred headwords/surface forms for passage inline marking
    var collectedOrStarredLemmas: Set<String> {
        var set = Set<String>()
        for cw in collectedWords {
            set.insert(cw.lemma.lowercased())
            for occ in cw.occurrences {
                let surf = occ.surfaceForm.trimmingCharacters(in: .punctuationCharacters).lowercased()
                if !surf.isEmpty { set.insert(surf) }
            }
        }
        for (wid, rec) in wordProgress where rec.isStarred {
            if let (_, lemma) = parseWordId(wid) {
                set.insert(lemma)
            }
        }
        return set
    }

    func isLemmaInNotebook(_ rawLemma: String) -> Bool {
        let key = rawLemma.trimmingCharacters(in: .punctuationCharacters).lowercased()
        if collectedWords.contains(where: { $0.lemma == key }) { return true }
        for (wid, rec) in wordProgress where rec.isStarred {
            if wid.hasSuffix("_" + key), let (_, lem) = parseWordId(wid), lem == key {
                return true
            }
        }
        return false
    }

    func removeWordFromNotebook(lemma rawLemma: String) {
        let key = rawLemma.trimmingCharacters(in: .punctuationCharacters).lowercased()
        collectedWords.removeAll { $0.lemma == key }
        for wid in Array(wordProgress.keys) where wid.hasSuffix("_" + key) {
            if let (_, lem) = parseWordId(wid), lem == key, var rec = wordProgress[wid], rec.isStarred {
                rec.isStarred = false
                rec.updatedAt = .now
                if rec.isDefaultUntouched {
                    wordProgress.removeValue(forKey: wid)
                } else {
                    wordProgress[wid] = rec
                }
            }
        }
        saveToDisk()
    }

    var wordBooksOnly: [VocabBookMeta] {
        catalogBooks.filter { $0.kind == .word }
    }

    var phraseBooksOnly: [VocabBookMeta] {
        catalogBooks.filter { $0.kind == .phrase }
    }

    var activeBook: VocabBookMeta {
        allBooksIncludingCollected.first(where: { $0.id == activeWordBookId })
            ?? wordBooksOnly.first
            ?? VocabBookMeta.collectedBook
    }

    var pairedPhraseBookForActiveBook: VocabBookMeta? {
        if let pid = activeBook.pairedPhraseBookId {
            return phraseBooksOnly.first(where: { $0.id == pid })
        }
        return phraseBooksOnly.first(where: { $0.stage == activeBook.stage }) ?? phraseBooksOnly.first
    }

    func wordBooks(for stage: VocabStage) -> [VocabBookMeta] {
        if stage == .collected { return [VocabBookMeta.collectedBook] }
        return wordBooksOnly.filter { $0.stage == stage }
    }

    func books(forDeskTab tab: VocabDeskFilterTab) -> [VocabBookMeta] {
        switch tab {
        case .gaokao: return wordBooks(for: .gaokao)
        case .cet: return wordBooks(for: .cet)
        case .kaoyan: return wordBooks(for: .kaoyan)
        case .toeflIelts: return wordBooks(for: .toeflIelts)
        case .phrases: return phraseBooksOnly
        case .collected: return [VocabBookMeta.collectedBook]
        }
    }

    func setActiveBook(_ bookId: String) {
        activeWordBookId = bookId
        preferencesUpdatedAt = .now
        saveToDisk()
    }

    var hasStarredOrCollectedWords: Bool {
        !collectedWords.isEmpty || wordProgress.values.contains(where: \.isStarred)
    }

    func fullWord(forId wordId: String) -> VocabWord? {
        if let cWord = collectedWords.first(where: { $0.id == wordId }) {
            if cWord.etymology.isEmpty || cWord.derivatives.isEmpty,
               let full = lexicon.fullEntry(forLemma: cWord.lemma) {
                var enriched = cWord
                if enriched.phonetic.isEmpty { enriched.phonetic = full.phonetic }
                if enriched.etymology.isEmpty { enriched.etymology = full.etymology }
                if enriched.derivatives.isEmpty { enriched.derivatives = full.derivatives }
                if enriched.lookAlikes.isEmpty { enriched.lookAlikes = full.lookAlikes }
                if enriched.synonyms.isEmpty { enriched.synonyms = full.synonyms }
                if enriched.collocations.isEmpty { enriched.collocations = full.collocations }
                if enriched.examples.isEmpty { enriched.examples = full.examples }
                return enriched
            }
            return cWord
        }

        guard let (bookId, lemma) = parseWordId(wordId) else { return nil }
        let extraOccs = collectedWords.first(where: { $0.lemma == lemma })?.occurrences ?? []
        return lexicon.hydrateVocabWord(
            bookId: bookId,
            lemma: lemma,
            progress: wordProgress[wordId],
            extraOccurrences: extraOccs
        )
    }

    func fullWordForLemma(_ rawLemma: String) -> VocabWord? {
        let key = rawLemma.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let cw = collectedWords.first(where: { $0.lemma == key }) {
            return fullWord(forId: cw.id)
        }
        let bid = preferredBookId(forLemma: key)
        return fullWord(forId: "\(bid)_\(key)")
    }

    func sampleWord(inBook bookId: String) -> VocabWord? {
        if bookId == VocabBookMeta.collectedBook.id {
            return collectedWords.first
        }
        guard let firstLemma = lexicon.lemmas(inBook: bookId).first else { return nil }
        return fullWord(forId: "\(bookId)_\(firstLemma)")
    }

    private func preferredBookId(forLemma lemma: String) -> String {
        if lexicon.contains(bookId: activeWordBookId, lemma: lemma) {
            return activeWordBookId
        }
        if let firstBook = catalogBooks.first(where: { lexicon.contains(bookId: $0.id, lemma: lemma) }) {
            return firstBook.id
        }
        return "ky_core"
    }

    func globalSearchWords(_ query: String) -> [VocabWord] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return [] }

        var seen = Set<String>()
        var hits: [VocabWord] = []

        for cw in collectedWords where cw.matchesSearchQuery(q) {
            seen.insert(cw.lemma)
            hits.append(cw)
            if hits.count >= 30 { return hits }
        }

        let matchedLemmas = lexicon.searchLemmas(query: q, inBook: nil, limit: 30)
        for lemma in matchedLemmas where !seen.contains(lemma) {
            let bid = preferredBookId(forLemma: lemma)
            if let hydrated = fullWord(forId: "\(bid)_\(lemma)") {
                seen.insert(lemma)
                hits.append(hydrated)
            }
            if hits.count >= 30 { break }
        }
        return hits
    }

    func rowItems(
        inBook bookId: String,
        searchText: String = "",
        filter: WordBookListFilter = .all
    ) -> [WordListRowItem] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        if bookId == VocabBookMeta.collectedBook.id {
            var rows: [WordListRowItem] = []
            var seenLemmas = Set<String>()

            for (idx, cw) in collectedWords.enumerated() {
                seenLemmas.insert(cw.lemma)
                let item = WordListRowItem(
                    id: cw.id,
                    bookId: cw.bookId,
                    rank: idx + 1,
                    lemma: cw.lemma,
                    phonetic: cw.phonetic,
                    briefDefinition: cw.briefDefinition,
                    etymology: cw.etymology,
                    examNote: cw.examNote,
                    corpusFreq: cw.occurrences.count,
                    isStarred: cw.isStarred,
                    reviewCount: cw.reviewCount,
                    stability: cw.stability
                )
                if matchesRowFilter(item, filter: filter, isCollectedBook: true)
                    && (q.isEmpty || cw.matchesSearchQuery(q)) {
                    rows.append(item)
                }
            }

            let starredKeys = wordProgress.compactMap { $0.value.isStarred ? $0.key : nil }.sorted()
            for wordId in starredKeys {
                guard let (bid, lemma) = parseWordId(wordId),
                      !seenLemmas.contains(lemma),
                      let sum = lexicon.summary(for: lemma) else { continue }
                seenLemmas.insert(lemma)
                let rec = wordProgress[wordId] ?? WordProgressRecord(isStarred: true)
                let item = WordListRowItem(
                    id: wordId,
                    bookId: bid,
                    rank: rows.count + 1,
                    lemma: lemma,
                    phonetic: sum.phonetic,
                    briefDefinition: sum.briefDefinition,
                    etymology: sum.etymology,
                    examNote: sum.examNote,
                    corpusFreq: sum.corpusFreq,
                    isStarred: rec.isStarred,
                    reviewCount: rec.reviewCount,
                    stability: rec.stability
                )
                if matchesRowFilter(item, filter: filter, isCollectedBook: true)
                    && (q.isEmpty
                        || lemma.contains(q)
                        || sum.briefDefinition.lowercased().contains(q)
                        || sum.etymology.lowercased().contains(q)) {
                    rows.append(item)
                }
            }
            return rows
        }

        let orderedLemmas: [String]
        if !q.isEmpty {
            orderedLemmas = lexicon.searchLemmas(query: q, inBook: bookId, limit: 300)
        } else if smartWordOrderEnabled {
            orderedLemmas = lexicon.lemmas(inBook: bookId)
        } else {
            orderedLemmas = lexicon.lemmas(inBook: bookId).sorted()
        }

        var rows: [WordListRowItem] = []
        rows.reserveCapacity(min(orderedLemmas.count, 512))
        let prefix = bookId + "_"

        for (idx, lemma) in orderedLemmas.enumerated() {
            guard let sum = lexicon.summaries[lemma] else { continue }
            let wordId = prefix + lemma
            let rec = wordProgress[wordId]
            let item = WordListRowItem(
                id: wordId,
                bookId: bookId,
                rank: idx + 1,
                lemma: lemma,
                phonetic: sum.phonetic,
                briefDefinition: sum.briefDefinition,
                etymology: sum.etymology,
                examNote: sum.examNote,
                corpusFreq: sum.corpusFreq,
                isStarred: rec?.isStarred ?? false,
                reviewCount: rec?.reviewCount ?? 0,
                stability: rec?.stability ?? 1.0
            )
            if matchesRowFilter(item, filter: filter, isCollectedBook: false) {
                rows.append(item)
            }
        }
        return rows
    }

    private func matchesRowFilter(_ item: WordListRowItem, filter: WordBookListFilter, isCollectedBook: Bool) -> Bool {
        switch filter {
        case .all:
            return true
        case .unlearned:
            return item.reviewCount == 0
        case .learning:
            return item.reviewCount > 0 && !item.isMastered
        case .mastered:
            return item.isMastered
        case .starred:
            return isCollectedBook || item.isStarred
        }
    }

    func studyQueueIds(forBook bookId: String) -> [String] {
        let now = Date()

        if bookId == VocabBookMeta.collectedBook.id {
            let rows = rowItems(inBook: bookId)
            var due: [String] = []
            var unlearned: [String] = []
            for row in rows {
                if row.reviewCount == 0 {
                    unlearned.append(row.id)
                } else {
                    let nextAt = collectedWords.first(where: { $0.id == row.id })?.nextReviewAt
                        ?? wordProgress[row.id]?.nextReviewAt
                        ?? now
                    if nextAt <= now {
                        due.append(row.id)
                    }
                }
            }
            let combined = due + Array(unlearned.prefix(dailyWordGoal))
            if !combined.isEmpty { return combined }
            return Array(rows.map(\.id).prefix(max(10, min(dailyWordGoal, rows.count))))
        }

        let orderedLemmas = smartWordOrderEnabled
            ? lexicon.lemmas(inBook: bookId)
            : lexicon.lemmas(inBook: bookId).sorted()

        let prefix = bookId + "_"
        var duePairs: [(id: String, difficulty: Double, nextAt: Date)] = []
        var unlearnedIds: [String] = []

        for lemma in orderedLemmas {
            let wid = prefix + lemma
            if let rec = wordProgress[wid], rec.reviewCount > 0 {
                if rec.nextReviewAt <= now {
                    duePairs.append((wid, rec.difficulty, rec.nextReviewAt))
                }
            } else if unlearnedIds.count < dailyWordGoal {
                unlearnedIds.append(wid)
            }
        }

        if smartWordOrderEnabled {
            duePairs.sort { lhs, rhs in
                if lhs.difficulty != rhs.difficulty { return lhs.difficulty > rhs.difficulty }
                return lhs.nextAt < rhs.nextAt
            }
        }

        let combined = duePairs.map(\.id) + unlearnedIds
        if !combined.isEmpty {
            return combined
        }
        return Array(orderedLemmas.prefix(max(10, min(dailyWordGoal, orderedLemmas.count))).map { prefix + $0 })
    }

    func detailedStats(forBook bookId: String) -> BookDetailedStats {
        let now = Date()

        if bookId == VocabBookMeta.collectedBook.id {
            let rows = rowItems(inBook: bookId)
            var unlearned = 0
            var mastered = 0
            var due = 0
            for row in rows {
                if row.reviewCount == 0 {
                    unlearned += 1
                } else {
                    if row.isMastered { mastered += 1 }
                    let nextAt = collectedWords.first(where: { $0.id == row.id })?.nextReviewAt
                        ?? wordProgress[row.id]?.nextReviewAt
                        ?? now
                    if nextAt <= now { due += 1 }
                }
            }
            let learning = max(0, rows.count - unlearned - mastered)
            return BookDetailedStats(
                total: rows.count,
                unlearned: unlearned,
                learning: learning,
                mastered: mastered,
                dueReview: due
            )
        }

        let total = lexicon.lemmas(inBook: bookId).count
        guard total > 0 else {
            return BookDetailedStats(total: 0, unlearned: 0, learning: 0, mastered: 0, dueReview: 0)
        }

        let prefix = bookId + "_"
        var learned = 0
        var mastered = 0
        var due = 0

        for (wid, rec) in wordProgress where rec.reviewCount > 0 && wid.hasPrefix(prefix) {
            let lemma = String(wid.dropFirst(prefix.count))
            guard lexicon.contains(bookId: bookId, lemma: lemma) else { continue }
            learned += 1
            if rec.isMastered { mastered += 1 }
            if rec.nextReviewAt <= now { due += 1 }
        }

        let unlearned = max(0, total - learned)
        let learning = max(0, learned - mastered)
        return BookDetailedStats(
            total: total,
            unlearned: unlearned,
            learning: learning,
            mastered: mastered,
            dueReview: due
        )
    }

    var todayNewLearnedCount: Int {
        dailyNewWordsCounts[Self.dayKey(for: .now)] ?? 0
    }

    var todayReviewedCount: Int {
        dailyReviewWordsCounts[Self.dayKey(for: .now)] ?? 0
    }

    func resetBookProgress(bookId: String) {
        if bookId == VocabBookMeta.collectedBook.id {
            for idx in collectedWords.indices {
                collectedWords[idx].reviewCount = 0
                collectedWords[idx].stability = 1.0
                collectedWords[idx].difficulty = 5.0
                collectedWords[idx].nextReviewAt = .now
            }
        } else {
            let prefix = bookId + "_"
            for key in Array(wordProgress.keys) where key.hasPrefix(prefix) {
                if var rec = wordProgress[key] {
                    if rec.isStarred {
                        rec.reviewCount = 0
                        rec.stability = 1.0
                        rec.difficulty = 5.0
                        rec.nextReviewAt = .now
                        rec.updatedAt = .now
                        wordProgress[key] = rec
                    } else {
                        wordProgress.removeValue(forKey: key)
                    }
                }
            }
        }
        saveToDisk()
    }

    func clearAttempts(forDocumentIds ids: Set<String>) {
        attempts.removeAll { ids.contains($0.documentId) }
        for id in ids {
            inProgressExams.removeValue(forKey: id)
        }
        saveToDisk()
    }

    func saveInProgressExam(documentId: String, draft: InProgressExamDraft?, immediate: Bool = false) {
        if let draft, (!draft.userAnswers.isEmpty || !draft.subjectiveDrafts.isEmpty || !draft.flaggedQuestions.isEmpty || !draft.wordBankPOSTags.isEmpty) {
            inProgressExams[documentId] = draft
        } else {
            inProgressExams.removeValue(forKey: documentId)
        }
        if immediate {
            saveToDisk()
        } else {
            scheduleDebouncedSave()
        }
    }

    func bestAttempt(forDocument documentId: String) -> AttemptRecord? {
        attempts
            .filter { $0.documentId == documentId }
            .max { lhs, rhs in
                let lRatio = Double(lhs.correctCount) / Double(max(lhs.totalCount, 1))
                let rRatio = Double(rhs.correctCount) / Double(max(rhs.totalCount, 1))
                return lRatio < rRatio
            }
    }

    func isDocumentCompleted(_ documentId: String) -> Bool {
        attempts.contains { $0.documentId == documentId }
    }

    var todayActivityCount: Int {
        dailyActivityCounts[Self.dayKey(for: .now)] ?? 0
    }

    var activeStudyDaysCount: Int {
        dailyActivityCounts.values.filter { $0 > 0 }.count
    }

    var masteredWordsCount: Int {
        let officialMastered = wordProgress.values.filter(\.isMastered).count
        let collectedMastered = collectedWords.filter(\.isMastered).count
        return officialMastered + collectedMastered
    }

    func recordAttempt(_ record: AttemptRecord) {
        attempts.insert(record, at: 0)
        inProgressExams.removeValue(forKey: record.documentId)
        bumpTodayActivity(by: max(1, record.totalCount))
        saveToDisk()
    }

    @discardableResult
    func captureWord(
        entry: WordLookupEntry,
        sourceTitle: String,
        sentence: ArticleSentence,
        paragraphTranslation: String
    ) -> VocabWord {
        let key = entry.lemma.lowercased()
        let collectedId = VocabBookMeta.collectedBook.id
        let occurrence = WordOccurrence(
            surfaceForm: entry.surface,
            sourceTitle: sourceTitle,
            sentenceId: sentence.id,
            sentenceText: sentence.text,
            sentenceTranslation: paragraphTranslation,
            audioStart: sentence.audioStart,
            audioEnd: sentence.audioEnd
        )

        if let idx = collectedWords.firstIndex(where: { $0.lemma == key }) {
            if !collectedWords[idx].occurrences.contains(where: {
                $0.sentenceId == sentence.id && $0.sourceTitle == sourceTitle
            }) {
                collectedWords[idx].occurrences.insert(occurrence, at: 0)
            }
            bumpTodayActivity(by: 1)
            saveToDisk()
            return collectedWords[idx]
        } else {
            let fullSyl = lexicon.fullEntry(forLemma: key)
            let fallback = DictionaryLookupService.enrichLexicalProfile(for: key)

            let created = VocabWord(
                bookId: collectedId,
                lemma: key,
                phonetic: fullSyl?.phonetic.isEmpty == false ? (fullSyl?.phonetic ?? entry.phonetic) : entry.phonetic,
                briefDefinition: fullSyl?.briefDefinition ?? entry.definition,
                examNote: fullSyl?.examNote.isEmpty == false
                    ? "\(fullSyl?.examNote ?? "") · 精读自收：\(sourceTitle)"
                    : "源自真题精读点选收集 · \(sourceTitle)",
                etymology: fullSyl?.etymology ?? fallback.etymology,
                derivatives: fullSyl?.derivatives ?? fallback.derivatives,
                lookAlikes: fullSyl?.lookAlikes ?? fallback.lookAlikes,
                synonyms: fullSyl?.synonyms ?? fallback.synonyms,
                collocations: fullSyl?.collocations ?? fallback.collocations,
                examples: fullSyl?.examples ?? [],
                occurrences: [occurrence]
            )
            collectedWords.insert(created, at: 0)
            bumpTodayActivity(by: 1)
            saveToDisk()
            return created
        }
    }

    func reviewWord(id: String, grade: Int) {
        let wasNew: Bool
        if let idx = collectedWords.firstIndex(where: { $0.id == id }) {
            wasNew = collectedWords[idx].reviewCount == 0
            collectedWords[idx].applyReview(grade: grade)
        } else {
            var rec = wordProgress[id] ?? WordProgressRecord()
            wasNew = rec.reviewCount == 0
            rec.applyReview(grade: grade)
            wordProgress[id] = rec
        }

        let todayKey = Self.dayKey(for: .now)
        if wasNew {
            dailyNewWordsCounts[todayKey, default: 0] += 1
        } else {
            dailyReviewWordsCounts[todayKey, default: 0] += 1
        }
        bumpTodayActivity(by: 1)
        saveToDisk()
    }

    func markWordMastered(id: String) {
        let wasNew: Bool
        if let idx = collectedWords.firstIndex(where: { $0.id == id }) {
            wasNew = collectedWords[idx].reviewCount == 0
            collectedWords[idx].markInstantMastered()
        } else {
            var rec = wordProgress[id] ?? WordProgressRecord()
            wasNew = rec.reviewCount == 0
            rec.markInstantMastered()
            wordProgress[id] = rec
        }

        let todayKey = Self.dayKey(for: .now)
        if wasNew {
            dailyNewWordsCounts[todayKey, default: 0] += 1
        } else {
            dailyReviewWordsCounts[todayKey, default: 0] += 1
        }
        bumpTodayActivity(by: 1)
        saveToDisk()
    }

    func toggleStar(wordId: String) {
        if let idx = collectedWords.firstIndex(where: { $0.id == wordId }) {
            collectedWords[idx].isStarred.toggle()
        } else {
            var rec = wordProgress[wordId] ?? WordProgressRecord()
            rec.isStarred.toggle()
            rec.updatedAt = .now
            if rec.isDefaultUntouched {
                wordProgress.removeValue(forKey: wordId)
            } else {
                wordProgress[wordId] = rec
            }
        }
        saveToDisk()
    }

    func recordGrammarQuizSelection(quizId: String, optionIndex: Int) {
        let wasFirstAnswer = grammarQuizRecords[quizId] == nil
        grammarQuizRecords[quizId] = optionIndex
        if wasFirstAnswer {
            bumpTodayActivity(by: 1)
        }
        saveToDisk()
    }

    func clearGrammarQuizSelections(quizIds: [String]) {
        for qid in quizIds {
            grammarQuizRecords.removeValue(forKey: qid)
        }
        saveToDisk()
    }

    func toggleGrammarMastered(_ topicId: String) {
        if masteredGrammarTopicIds.contains(topicId) {
            masteredGrammarTopicIds.remove(topicId)
        } else {
            masteredGrammarTopicIds.insert(topicId)
            bumpTodayActivity(by: 1)
        }
        saveToDisk()
    }

    func toggleGrammarBookmarked(_ topicId: String) {
        if bookmarkedGrammarTopicIds.contains(topicId) {
            bookmarkedGrammarTopicIds.remove(topicId)
        } else {
            bookmarkedGrammarTopicIds.insert(topicId)
        }
        saveToDisk()
    }

    func updatePreferences(
        appearance: AppearancePreference? = nil,
        dailyGoal: Int? = nil,
        preferSerif: Bool? = nil,
        fontStyle: EnglishFontStyle? = nil,
        fontSizeScale: EnglishFontSizeScale? = nil,
        targetGoal: StudyGoalTarget? = nil,
        smartOrder: Bool? = nil,
        accent: PronunciationAccent? = nil,
        autoSpeakSpelling: Bool? = nil,
        spellingBatchSize: Int? = nil
    ) {
        if let appearance { self.appearance = appearance }
        if let dailyGoal { self.dailyWordGoal = dailyGoal }
        if let preferSerif {
            self.preferSerifPassageFont = preferSerif
            if fontStyle == nil {
                self.englishFontStyle = preferSerif ? .newYork : .sfPro
            }
        }
        if let fontStyle {
            self.englishFontStyle = fontStyle
            self.preferSerifPassageFont = fontStyle.isSerifFamily
        }
        if let fontSizeScale {
            self.englishFontSizeScale = fontSizeScale
        }
        if let targetGoal { self.targetGoal = targetGoal }
        if let smartOrder { self.smartWordOrderEnabled = smartOrder }
        if let accent { self.pronunciationAccent = accent }
        if let autoSpeakSpelling { self.autoSpeakInSpelling = autoSpeakSpelling }
        if let spellingBatchSize { self.spellingGroupSize = spellingBatchSize }
        preferencesUpdatedAt = .now
        saveToDisk()
    }

    // MARK: - Saved Exam Long Sentences Notebook ("真题长难句本") & Question Bookmarks / Wrong-Book Controls

    static func questionKey(documentId: String, questionNumber: Int) -> String {
        "\(documentId)#\(questionNumber)"
    }

    func isQuestionBookmarked(documentId: String, questionNumber: Int) -> Bool {
        bookmarkedQuestionKeys.contains(Self.questionKey(documentId: documentId, questionNumber: questionNumber))
    }

    func toggleQuestionBookmark(documentId: String, questionNumber: Int) {
        let key = Self.questionKey(documentId: documentId, questionNumber: questionNumber)
        if bookmarkedQuestionKeys.contains(key) {
            bookmarkedQuestionKeys.remove(key)
        } else {
            bookmarkedQuestionKeys.insert(key)
        }
        saveToDisk()
    }

    func dismissWrongQuestion(documentId: String, questionNumber: Int) {
        let key = Self.questionKey(documentId: documentId, questionNumber: questionNumber)
        dismissedWrongQuestionKeys.insert(key)
        saveToDisk()
    }

    func restoreAllDismissedWrongQuestions() {
        dismissedWrongQuestionKeys.removeAll()
        wrongQuestionStreaks.removeAll()
        saveToDisk()
    }
    // MARK: - v1.1.0 Highlighter, Margin Notes, Wrong-Book Streak & Exam Countdown Helpers

    func sentenceHighlightTone(documentId: String, sentenceId: String) -> Int {
        sentenceHighlights["\(documentId)|\(sentenceId)"] ?? 0
    }

    func setSentenceHighlightTone(documentId: String, sentenceId: String, tone: Int) {
        let key = "\(documentId)|\(sentenceId)"
        if tone <= 0 {
            sentenceHighlights.removeValue(forKey: key)
        } else {
            sentenceHighlights[key] = tone
        }
        saveToDisk()
    }

    func sentenceMarginNote(documentId: String, sentenceId: String) -> String {
        sentenceMarginNotes["\(documentId)|\(sentenceId)"] ?? ""
    }

    func setSentenceMarginNote(documentId: String, sentenceId: String, note: String) {
        let key = "\(documentId)|\(sentenceId)"
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            sentenceMarginNotes.removeValue(forKey: key)
        } else {
            sentenceMarginNotes[key] = trimmed
        }
        scheduleDebouncedSave()
    }

    /// Records a retry answer in Wrong-Questions Drill; 2 consecutive correct retries automatically archive the question!
    @discardableResult
    func recordWrongQuestionRetry(questionKey: String, isCorrect: Bool) -> Bool {
        if isCorrect {
            let next = (wrongQuestionStreaks[questionKey] ?? 0) + 1
            wrongQuestionStreaks[questionKey] = next
            bumpTodayActivity(by: 1)
            if next >= 2 {
                dismissedWrongQuestionKeys.insert(questionKey)
                saveToDisk()
                return true
            }
            saveToDisk()
            return false
        } else {
            wrongQuestionStreaks[questionKey] = 0
            saveToDisk()
            return false
        }
    }

    func setExamCountdownDate(_ date: Date?) {
        examCountdownDate = date
        preferencesUpdatedAt = .now
        saveToDisk()
    }

    // MARK: - v1.2.0 Writing Templates, Paraphrase Stars, Freehand Ink & CET Audio Mirror

    func toggleSavedWritingTemplate(_ templateId: String) {
        if savedWritingTemplateIds.contains(templateId) {
            savedWritingTemplateIds.remove(templateId)
        } else {
            savedWritingTemplateIds.insert(templateId)
            bumpTodayActivity(by: 1)
        }
        saveToDisk()
    }

    func saveCustomWritingImitation(templateId: String, text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            customWritingImitations.removeValue(forKey: templateId)
        } else {
            customWritingImitations[templateId] = trimmed
            bumpTodayActivity(by: 1)
        }
        scheduleDebouncedSave()
    }

    func toggleStarredParaphrase(_ entryId: String) {
        if starredParaphraseIds.contains(entryId) {
            starredParaphraseIds.remove(entryId)
        } else {
            starredParaphraseIds.insert(entryId)
            bumpTodayActivity(by: 1)
        }
        saveToDisk()
    }

    private func strokeFileURL(forKey key: String) -> URL {
        let safe = Data(key.utf8).base64EncodedString()
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "=", with: "")
        return strokesDirectoryURL.appendingPathComponent(safe + ".stroke")
    }

    func freehandStrokeData(forDocument documentId: String) -> Data? {
        if let mem = passageFreehandStrokes[documentId] {
            return mem
        }
        let url = strokeFileURL(forKey: documentId)
        if let disk = try? Data(contentsOf: url), !disk.isEmpty {
            passageFreehandStrokes[documentId] = disk
            return disk
        }
        return nil
    }

    func setFreehandStrokeData(forDocument documentId: String, data: Data?) {
        let url = strokeFileURL(forKey: documentId)
        if let data, !data.isEmpty {
            passageFreehandStrokes[documentId] = data
            try? data.write(to: url, options: .atomic)
        } else {
            passageFreehandStrokes.removeValue(forKey: documentId)
            try? FileManager.default.removeItem(at: url)
        }
    }

    func clearFreehandStrokes(forDocumentPrefix documentId: String) {
        let prefix = documentId + "|"
        for k in Array(passageFreehandStrokes.keys) where k == documentId || k.hasPrefix(prefix) {
            passageFreehandStrokes.removeValue(forKey: k)
            try? FileManager.default.removeItem(at: strokeFileURL(forKey: k))
        }
        if let files = try? FileManager.default.contentsOfDirectory(at: strokesDirectoryURL, includingPropertiesForKeys: nil) {
            for f in files where f.pathExtension == "stroke" {
                let b64 = f.deletingPathExtension().lastPathComponent
                    .replacingOccurrences(of: "_", with: "/")
                    .replacingOccurrences(of: "-", with: "+")
                let padded = b64 + String(repeating: "=", count: (4 - b64.count % 4) % 4)
                if let d = Data(base64Encoded: padded),
                   let decodedKey = String(data: d, encoding: .utf8),
                   (decodedKey == documentId || decodedKey.hasPrefix(prefix)) {
                    try? FileManager.default.removeItem(at: f)
                }
            }
        }
    }

    func splitRatio(forKey key: String, defaultValue: Double) -> Double {
        if let saved = splitRatioBySectionKind[key], saved >= 0.24, saved <= 0.78 {
            return saved
        }
        return defaultValue
    }

    func setSplitRatio(forKey key: String, ratio: Double) {
        let clamped = min(0.76, max(0.26, ratio))
        splitRatioBySectionKind[key] = clamped
        preferencesUpdatedAt = .now
        saveToDisk()
    }

    func upcoming7DayReviewForecast(forBook bookId: String, now: Date = .now) -> [ReviewForecastDayPoint] {
        let cal = Calendar.current
        let startToday = cal.startOfDay(for: now)
        var reviewDates: [Date] = []

        if bookId == VocabBookMeta.collectedBook.id {
            for cw in collectedWords where cw.reviewCount > 0 {
                reviewDates.append(cw.nextReviewAt)
            }
            for (_, rec) in wordProgress where rec.isStarred && rec.reviewCount > 0 {
                reviewDates.append(rec.nextReviewAt)
            }
        } else {
            let prefix = bookId + "_"
            for (wid, rec) in wordProgress where rec.reviewCount > 0 && wid.hasPrefix(prefix) {
                reviewDates.append(rec.nextReviewAt)
            }
        }

        let weekdaySymbols = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"]
        return (0..<7).map { offset in
            let dayStart = cal.date(byAdding: .day, value: offset, to: startToday) ?? startToday
            let dayEnd = cal.date(byAdding: .day, value: 1, to: dayStart) ?? dayStart.addingTimeInterval(86_400)
            let count: Int
            if offset == 0 {
                count = reviewDates.filter { $0 < dayEnd }.count
            } else {
                count = reviewDates.filter { $0 >= dayStart && $0 < dayEnd }.count
            }
            let label: String
            if offset == 0 {
                label = "今日"
            } else if offset == 1 {
                label = "明日"
            } else {
                let wd = cal.component(.weekday, from: dayStart)
                label = weekdaySymbols[max(0, min(6, wd - 1))]
            }
            return ReviewForecastDayPoint(
                id: Self.dayKey(for: dayStart),
                dayLabel: label,
                dueCount: count,
                isToday: offset == 0
            )
        }
    }

    func setCETAudioMirrorBaseURL(_ urlString: String) {
        cetAudioMirrorBaseURL = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        preferencesUpdatedAt = .now
        saveToDisk()
    }


    func isSentenceSaved(documentId: String, sentenceId: String) -> Bool {
        let sid = "\(documentId)|\(sentenceId)"
        return savedSentences.contains { $0.id == sid }
    }

    @discardableResult
    func toggleSavedSentence(
        documentId: String,
        sourceTitle: String,
        sentenceId: String,
        englishText: String,
        chineseTranslation: String
    ) -> Bool {
        let sid = "\(documentId)|\(sentenceId)"
        if let idx = savedSentences.firstIndex(where: { $0.id == sid }) {
            savedSentences.remove(at: idx)
            saveToDisk()
            return false
        } else {
            let cleanEn = englishText.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
            let entry = SavedExamSentence(
                documentId: documentId,
                sourceTitle: sourceTitle,
                sentenceId: sentenceId,
                englishText: cleanEn,
                chineseTranslation: chineseTranslation
            )
            savedSentences.insert(entry, at: 0)
            bumpTodayActivity(by: 1)
            saveToDisk()
            return true
        }
    }

    func updateSavedSentenceNote(id: String, note: String) {
        guard let idx = savedSentences.firstIndex(where: { $0.id == id }) else { return }
        savedSentences[idx].note = note
        saveToDisk()
    }

    func removeSavedSentence(id: String) {
        savedSentences.removeAll { $0.id == id }
        saveToDisk()
    }

    func generateStudyBookletMarkdown(wrongQuestionsSection: String) -> (filename: String, content: String) {
        let day = Self.dayKey(for: .now)
        let filename = "English_备考精华复习册_\(day).md"
        var lines: [String] = []
        lines.append("# English 个人备考精华复习册（\(day)）")
        lines.append("")
        lines.append("- **当前目标**：\(targetGoal.rawValue) · **在学词书**：\(activeBook.title)")
        lines.append("- **累计打卡**：\(activeStudyDaysCount) 天 · **已牢记词条**：\(masteredWordsCount) · **自收生词**：\(collectedWords.count) · **收藏长难句**：\(savedSentences.count)")
        lines.append("")

        lines.append("## 一、真题精读生词本（\(collectedWords.count) 词）")
        lines.append("")
        if collectedWords.isEmpty {
            lines.append("暂无自收真题生词。")
            lines.append("")
        } else {
            for (idx, w) in collectedWords.enumerated() {
                let ph = w.phonetic.isEmpty ? "" : " `\(w.phonetic)`"
                lines.append("### \(idx + 1). \(w.lemma)\(ph)")
                lines.append("- **核心释义**：\(w.briefDefinition)")
                if !w.etymology.isEmpty {
                    lines.append("- **词根拆解**：\(w.etymology)")
                }
                for occ in w.occurrences.prefix(2) {
                    lines.append("- **真题原句（\(occ.sourceTitle)）**：\(occ.sentenceText)")
                    if !occ.sentenceTranslation.isEmpty {
                        lines.append("  - 译文：\(occ.sentenceTranslation)")
                    }
                }
                lines.append("")
            }
        }

        lines.append("## 二、真题长难句与范文金句本（\(savedSentences.count) 句）")
        lines.append("")
        if savedSentences.isEmpty {
            lines.append("暂无收藏长难句。")
            lines.append("")
        } else {
            for (idx, s) in savedSentences.enumerated() {
                lines.append("### \(idx + 1). [\(s.sourceTitle)]")
                lines.append("- **原句**：\(s.englishText)")
                if !s.chineseTranslation.isEmpty {
                    lines.append("- **参考译文**：\(s.chineseTranslation)")
                }
                if !s.note.isEmpty {
                    lines.append("- **拆解笔记**：\(s.note)")
                }
                lines.append("")
            }
        }

        lines.append("## 三、真题错题与重点收藏题复盘")
        lines.append("")
        lines.append(wrongQuestionsSection.isEmpty ? "暂无历史错题记录。" : wrongQuestionsSection)
        lines.append("")
        return (filename, lines.joined(separator: "\n"))
    }

    func resetLearningProgress() {
        attempts = []
        inProgressExams = [:]
        masteredGrammarTopicIds = []
        bookmarkedGrammarTopicIds = []
        grammarQuizRecords = [:]
        dailyActivityCounts = [:]
        dailyNewWordsCounts = [:]
        dailyReviewWordsCounts = [:]
        wordProgress = [:]
        collectedWords = []
        savedSentences = []
        bookmarkedQuestionKeys = []
        dismissedWrongQuestionKeys = []
        sentenceHighlights = [:]
        sentenceMarginNotes = [:]
        wrongQuestionStreaks = [:]
        savedWritingTemplateIds = []
        customWritingImitations = [:]
        passageFreehandStrokes = [:]
        starredParaphraseIds = []
        preferencesUpdatedAt = .now
        saveToDisk()
    }

    // MARK: - Non-Destructive Bidirectional iCloud Snapshot Merge

    func mergeRemoteSnapshot(_ remote: EnglishPersistedSnapshot, applyLocallyWithoutCloudLoop: Bool = false) {
        // 1. Preferences: adopt newer preferencesUpdatedAt
        if remote.preferencesUpdatedAt > self.preferencesUpdatedAt {
            self.preferencesUpdatedAt = remote.preferencesUpdatedAt
            self.activeWordBookId = remote.activeWordBookId
            self.smartWordOrderEnabled = remote.smartWordOrderEnabled
            self.dailyWordGoal = remote.dailyWordGoal
            self.appearance = remote.appearance
            self.preferSerifPassageFont = remote.preferSerifPassageFont
            self.englishFontStyle = remote.englishFontStyle
            self.englishFontSizeScale = remote.englishFontSizeScale
            self.targetGoal = remote.targetGoal
            self.pronunciationAccent = remote.pronunciationAccent
            self.autoSpeakInSpelling = remote.autoSpeakInSpelling
            self.spellingGroupSize = remote.spellingGroupSize
        }

        // 2. Word Progress: take fresher/higher review record + union star
        for (wid, rRec) in remote.wordProgress {
            if let lRec = wordProgress[wid] {
                if rRec.updatedAt > lRec.updatedAt || rRec.reviewCount > lRec.reviewCount {
                    var merged = rRec
                    merged.isStarred = rRec.isStarred || lRec.isStarred
                    wordProgress[wid] = merged
                } else if rRec.isStarred && !lRec.isStarred {
                    var merged = lRec
                    merged.isStarred = true
                    wordProgress[wid] = merged
                }
            } else {
                wordProgress[wid] = rRec
            }
        }

        // 3. Collected Words: merge by lemma, combining occurrences & taking higher review history
        var collectedByLemma = Dictionary(uniqueKeysWithValues: collectedWords.map { ($0.lemma, $0) })
        for rWord in remote.collectedWords {
            if var existing = collectedByLemma[rWord.lemma] {
                var seenOccKeys = Set(existing.occurrences.map { "\($0.sourceTitle)|\($0.sentenceId)" })
                for occ in rWord.occurrences {
                    let k = "\(occ.sourceTitle)|\(occ.sentenceId)"
                    if !seenOccKeys.contains(k) {
                        seenOccKeys.insert(k)
                        existing.occurrences.append(occ)
                    }
                }
                if rWord.reviewCount > existing.reviewCount {
                    existing.reviewCount = rWord.reviewCount
                    existing.stability = rWord.stability
                    existing.difficulty = rWord.difficulty
                    existing.nextReviewAt = rWord.nextReviewAt
                }
                existing.isStarred = existing.isStarred || rWord.isStarred
                collectedByLemma[rWord.lemma] = existing
            } else {
                collectedByLemma[rWord.lemma] = rWord
            }
        }
        collectedWords = Array(collectedByLemma.values).sorted { $0.createdAt > $1.createdAt }

        // 4. Exam Attempts: union by UUID, sorted newest first
        var attemptsById = Dictionary(uniqueKeysWithValues: attempts.map { ($0.id, $0) })
        for rAtt in remote.attempts {
            if attemptsById[rAtt.id] == nil {
                attemptsById[rAtt.id] = rAtt
            }
        }
        attempts = Array(attemptsById.values).sorted { $0.completedAt > $1.completedAt }

        // 5. In-Progress Exam Drafts: take newer draft unless already completed
        let completedDocIds = Set(attempts.map(\.documentId))
        for (docId, rDraft) in remote.inProgressExams where !completedDocIds.contains(docId) {
            if let lDraft = inProgressExams[docId] {
                if rDraft.updatedAt > lDraft.updatedAt {
                    inProgressExams[docId] = rDraft
                }
            } else {
                inProgressExams[docId] = rDraft
            }
        }

        // 6. Grammar Mastery, Bookmarks & 180-Drill Answers
        masteredGrammarTopicIds.formUnion(remote.masteredGrammarTopicIds)
        bookmarkedGrammarTopicIds.formUnion(remote.bookmarkedGrammarTopicIds)
        for (qid, ans) in remote.grammarQuizRecords where grammarQuizRecords[qid] == nil {
            grammarQuizRecords[qid] = ans
        }

        // 7. Saved Long Sentences, Question Bookmarks & Dismissed Wrong Questions
        var sentencesById = Dictionary(uniqueKeysWithValues: savedSentences.map { ($0.id, $0) })
        for rSent in remote.savedSentences {
            if var existing = sentencesById[rSent.id] {
                if existing.note.isEmpty && !rSent.note.isEmpty {
                    existing.note = rSent.note
                    sentencesById[rSent.id] = existing
                }
            } else {
                sentencesById[rSent.id] = rSent
            }
        }
        savedSentences = Array(sentencesById.values).sorted { $0.savedAt > $1.savedAt }
        bookmarkedQuestionKeys.formUnion(remote.bookmarkedQuestionKeys)
        dismissedWrongQuestionKeys.formUnion(remote.dismissedWrongQuestionKeys)
        for (k, v) in remote.sentenceHighlights where sentenceHighlights[k] == nil {
            sentenceHighlights[k] = v
        }
        for (k, v) in remote.sentenceMarginNotes where (sentenceMarginNotes[k] ?? "").isEmpty {
            sentenceMarginNotes[k] = v
        }
        for (k, v) in remote.wrongQuestionStreaks {
            wrongQuestionStreaks[k] = max(wrongQuestionStreaks[k] ?? 0, v)
        }
        if examCountdownDate == nil, let rDate = remote.examCountdownDate {
            examCountdownDate = rDate
        }
        savedWritingTemplateIds.formUnion(remote.savedWritingTemplateIds)
        starredParaphraseIds.formUnion(remote.starredParaphraseIds)
        for (k, v) in remote.customWritingImitations where (customWritingImitations[k] ?? "").isEmpty {
            customWritingImitations[k] = v
        }
        for (k, v) in remote.passageFreehandStrokes where passageFreehandStrokes[k] == nil {
            passageFreehandStrokes[k] = v
        }
        if cetAudioMirrorBaseURL.isEmpty && !remote.cetAudioMirrorBaseURL.isEmpty {
            cetAudioMirrorBaseURL = remote.cetAudioMirrorBaseURL
        }

        for (k, v) in remote.splitRatioBySectionKind where splitRatioBySectionKind[k] == nil {
            splitRatioBySectionKind[k] = v
        }

        // 8. Daily Check-in & Heatmap Counts: take max per day
        for (day, val) in remote.dailyActivityCounts {
            dailyActivityCounts[day] = max(dailyActivityCounts[day] ?? 0, val)
        }
        for (day, val) in remote.dailyNewWordsCounts {
            dailyNewWordsCounts[day] = max(dailyNewWordsCounts[day] ?? 0, val)
        }
        for (day, val) in remote.dailyReviewWordsCounts {
            dailyReviewWordsCounts[day] = max(dailyReviewWordsCounts[day] ?? 0, val)
        }

        saveToDisk(pushToCloud: !applyLocallyWithoutCloudLoop)
    }

    private func bumpTodayActivity(by delta: Int) {
        let key = Self.dayKey(for: .now)
        dailyActivityCounts[key, default: 0] += delta
    }

    nonisolated static func dayKey(for date: Date) -> String {
        let cal = Calendar.current
        let comps = cal.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", comps.year ?? 2026, comps.month ?? 1, comps.day ?? 1)
    }

    func loadBundledVocabCatalog() {
        if !lexicon.books.isEmpty {
            self.catalogBooks = lexicon.books
        } else {
            let urls = [
                Bundle.main.url(forResource: "vocab_catalog", withExtension: "json", subdirectory: "SampleBundles"),
                Bundle.main.url(forResource: "vocab_catalog", withExtension: "json"),
            ].compactMap { $0 }
            if let url = urls.first,
               let data = try? Data(contentsOf: url),
               let payload = try? JSONDecoder().decode(VocabCatalogPayload.self, from: data) {
                self.catalogBooks = payload.books
            }
        }

        let validIds = Set(catalogBooks.map(\.id) + [VocabBookMeta.collectedBook.id])
        if !validIds.contains(activeWordBookId), let firstId = catalogBooks.first?.id {
            activeWordBookId = firstId
        }
    }

    func currentPersistedSnapshot(includeStrokes: Bool = true) -> EnglishPersistedSnapshot {
        EnglishPersistedSnapshot(
            schemaVersion: 12,
            preferencesUpdatedAt: preferencesUpdatedAt,
            activeWordBookId: activeWordBookId,
            smartWordOrderEnabled: smartWordOrderEnabled,
            attempts: attempts,
            inProgressExams: inProgressExams,
            wordProgress: wordProgress,
            collectedWords: collectedWords,
            masteredGrammarTopicIds: masteredGrammarTopicIds,
            bookmarkedGrammarTopicIds: bookmarkedGrammarTopicIds,
            grammarQuizRecords: grammarQuizRecords,
            dailyActivityCounts: dailyActivityCounts,
            dailyNewWordsCounts: dailyNewWordsCounts,
            dailyReviewWordsCounts: dailyReviewWordsCounts,
            dailyWordGoal: dailyWordGoal,
            appearance: appearance,
            preferSerifPassageFont: preferSerifPassageFont,
            englishFontStyle: englishFontStyle,
            englishFontSizeScale: englishFontSizeScale,
            targetGoal: targetGoal,
            pronunciationAccent: pronunciationAccent,
            autoSpeakInSpelling: autoSpeakInSpelling,
            spellingGroupSize: spellingGroupSize,
            savedSentences: savedSentences,
            bookmarkedQuestionKeys: bookmarkedQuestionKeys,
            dismissedWrongQuestionKeys: dismissedWrongQuestionKeys,
            sentenceHighlights: sentenceHighlights,
            sentenceMarginNotes: sentenceMarginNotes,
            wrongQuestionStreaks: wrongQuestionStreaks,
            examCountdownDate: examCountdownDate,
            savedWritingTemplateIds: savedWritingTemplateIds,
            customWritingImitations: customWritingImitations,
            passageFreehandStrokes: includeStrokes ? passageFreehandStrokes : [:],
            cetAudioMirrorBaseURL: cetAudioMirrorBaseURL,
            starredParaphraseIds: starredParaphraseIds,
            splitRatioBySectionKind: splitRatioBySectionKind
        )
    }

    private func loadFromDisk() {
        guard let data = try? Data(contentsOf: storageURL) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let snapshot = try? decoder.decode(EnglishPersistedSnapshot.self, from: data) {
            self.preferencesUpdatedAt = snapshot.preferencesUpdatedAt
            self.activeWordBookId = snapshot.activeWordBookId
            self.smartWordOrderEnabled = snapshot.smartWordOrderEnabled
            self.attempts = snapshot.attempts.sorted { $0.completedAt > $1.completedAt }
            self.inProgressExams = snapshot.inProgressExams
            self.wordProgress = snapshot.wordProgress
            self.collectedWords = snapshot.collectedWords
            self.masteredGrammarTopicIds = snapshot.masteredGrammarTopicIds
            self.bookmarkedGrammarTopicIds = snapshot.bookmarkedGrammarTopicIds
            self.grammarQuizRecords = snapshot.grammarQuizRecords
            self.dailyActivityCounts = snapshot.dailyActivityCounts
            self.dailyNewWordsCounts = snapshot.dailyNewWordsCounts
            self.dailyReviewWordsCounts = snapshot.dailyReviewWordsCounts
            self.dailyWordGoal = snapshot.dailyWordGoal
            self.appearance = snapshot.appearance
            self.preferSerifPassageFont = snapshot.preferSerifPassageFont
            self.englishFontStyle = snapshot.englishFontStyle
            self.englishFontSizeScale = snapshot.englishFontSizeScale
            self.targetGoal = snapshot.targetGoal
            self.pronunciationAccent = snapshot.pronunciationAccent
            self.autoSpeakInSpelling = snapshot.autoSpeakInSpelling
            self.spellingGroupSize = snapshot.spellingGroupSize
            self.savedSentences = snapshot.savedSentences
            self.bookmarkedQuestionKeys = snapshot.bookmarkedQuestionKeys
            self.dismissedWrongQuestionKeys = snapshot.dismissedWrongQuestionKeys
            self.sentenceHighlights = snapshot.sentenceHighlights
            self.sentenceMarginNotes = snapshot.sentenceMarginNotes
            self.wrongQuestionStreaks = snapshot.wrongQuestionStreaks
            self.examCountdownDate = snapshot.examCountdownDate
            self.savedWritingTemplateIds = snapshot.savedWritingTemplateIds
            self.customWritingImitations = snapshot.customWritingImitations
            self.passageFreehandStrokes = snapshot.passageFreehandStrokes
            for (k, blob) in snapshot.passageFreehandStrokes where !blob.isEmpty {
                let fURL = strokeFileURL(forKey: k)
                if !FileManager.default.fileExists(atPath: fURL.path) {
                    try? blob.write(to: fURL, options: .atomic)
                }
            }
            self.cetAudioMirrorBaseURL = snapshot.cetAudioMirrorBaseURL
            self.starredParaphraseIds = snapshot.starredParaphraseIds
            self.splitRatioBySectionKind = snapshot.splitRatioBySectionKind
        }
    }

    /// Coalesces rapid typing / draft mutations onto a background encoder after 500ms idle.
    func scheduleDebouncedSave(delayNanoseconds: UInt64 = 500_000_000, pushToCloud: Bool = false) {
        hasUnflushedLocalChanges = true
        if pushToCloud { pendingCloudPush = true }
        pendingSaveTask?.cancel()
        pendingSaveTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: delayNanoseconds)
            guard !Task.isCancelled, let self else { return }
            self.performAsyncBackgroundWrite()
        }
    }

    private func performAsyncBackgroundWrite() {
        let snapshot = currentPersistedSnapshot(includeStrokes: false)
        let targetURL = storageURL
        let shouldPush = pendingCloudPush
        hasUnflushedLocalChanges = false
        pendingCloudPush = false
        pendingSaveTask = nil
        WidgetAndKVSSyncBridge.publishFromDataStore(self)
        if shouldPush {
            cloudSyncService?.pushLocalChangesIfConnected(dataStore: self)
        }
        Task.detached(priority: .utility) {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            if let data = try? encoder.encode(snapshot) {
                try? data.write(to: targetURL, options: .atomic)
            }
        }
    }

    func flushPendingSave(pushToCloud: Bool = false) {
        let needed = hasUnflushedLocalChanges || pendingSaveTask != nil
        let shouldPush = pushToCloud || pendingCloudPush
        pendingSaveTask?.cancel()
        pendingSaveTask = nil
        if needed || pushToCloud {
            hasUnflushedLocalChanges = false
            pendingCloudPush = false
            saveToDisk(pushToCloud: shouldPush)
        }
    }

    func saveToDisk(pushToCloud: Bool = true) {
        pendingSaveTask?.cancel()
        pendingSaveTask = nil
        hasUnflushedLocalChanges = false
        pendingCloudPush = false
        let snapshot = currentPersistedSnapshot(includeStrokes: false)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(snapshot) {
            try? data.write(to: storageURL, options: .atomic)
        }
        WidgetAndKVSSyncBridge.publishFromDataStore(self)
        if pushToCloud {
            cloudSyncService?.pushLocalChangesIfConnected(dataStore: self)
        }
    }
}
