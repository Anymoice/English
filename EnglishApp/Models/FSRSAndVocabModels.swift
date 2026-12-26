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
    case tem = "专四专八 优秀"
    case cet = "四六级 600+"
    case gaokao = "高考英语 135+"

    var id: String { rawValue }

    init(from decoder: Decoder) throws {
        let raw = (try? decoder.singleValueContainer().decode(String.self)) ?? "考研英语一 80+"
        switch raw {
        case "考研英语 80+", "考研英语一 80+": self = .kaoyan
        case "考研英语二 80+": self = .kaoyan2
        case "雅思冲刺 7.5+": self = .ielts
        case "专四专八 优秀", "专四专八": self = .tem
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
    var subjectiveRubricChecks: [Int: Set<String>]
    var elapsedSeconds: Int
    var updatedAt: Date

    init(
        userAnswers: [Int: String] = [:],
        subjectiveDrafts: [Int: String] = [:],
        flaggedQuestions: Set<Int> = [],
        wordBankPOSTags: [String: String] = [:],
        subjectiveRubricChecks: [Int: Set<String>] = [:],
        elapsedSeconds: Int = 0,
        updatedAt: Date = .now
    ) {
        self.userAnswers = userAnswers
        self.subjectiveDrafts = subjectiveDrafts
        self.flaggedQuestions = flaggedQuestions
        self.wordBankPOSTags = wordBankPOSTags
        self.subjectiveRubricChecks = subjectiveRubricChecks
        self.elapsedSeconds = elapsedSeconds
        self.updatedAt = updatedAt
    }

    enum CodingKeys: String, CodingKey {
        case userAnswers, subjectiveDrafts, flaggedQuestions, wordBankPOSTags, subjectiveRubricChecks, elapsedSeconds, updatedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        userAnswers = try c.decodeIfPresent([Int: String].self, forKey: .userAnswers) ?? [:]
        subjectiveDrafts = try c.decodeIfPresent([Int: String].self, forKey: .subjectiveDrafts) ?? [:]
        flaggedQuestions = try c.decodeIfPresent(Set<Int>.self, forKey: .flaggedQuestions) ?? []
        wordBankPOSTags = try c.decodeIfPresent([String: String].self, forKey: .wordBankPOSTags) ?? [:]
        subjectiveRubricChecks = try c.decodeIfPresent([Int: Set<String>].self, forKey: .subjectiveRubricChecks) ?? [:]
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

/// Captures exact pre-review FSRS & daily counter state so `上一词` / `⌘Z` truly rolls back data!
struct VocabReviewUndoSnapshot: Sendable {
    let wordId: String
    let isCollectedWord: Bool
    let previousProgress: WordProgressRecord?
    let previousCollectedWord: VocabWord?
    let dayKey: String
    let previousNewCount: Int?
    let previousReviewCount: Int?
    let previousActivityCount: Int?
    let cardIndexBeforeAdvance: Int
    let completedCountBeforeAdvance: Int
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
    var weightedScoreRatio: Double?

    enum CodingKeys: String, CodingKey {
        case id, documentId, documentTitle, sourceRaw, completedAt, elapsedSeconds, correctCount, totalCount, answers, practiceKind, weightedScoreRatio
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
        practiceKind: ExamPracticeKind = .instantStudy,
        weightedScoreRatio: Double? = nil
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
        self.weightedScoreRatio = weightedScoreRatio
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
        weightedScoreRatio = try c.decodeIfPresent(Double.self, forKey: .weightedScoreRatio)
    }

    var effectiveAccuracyRatio: Double {
        if let w = weightedScoreRatio, w >= 0.0, w <= 1.0 {
            return w
        }
        return Double(correctCount) / Double(max(1, totalCount))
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

/// Lightweight KB-sized Hot State Snapshot (`english_hot_drafts_v13.json`) — written on typing/draft/note/highlight
/// mutations so high-frequency edits never rewrite the multi-MB cold FSRS & exam-attempt archive!
struct EnglishHotDraftSnapshot: Codable, Sendable {
    var schemaVersion: Int = 13
    var updatedAt: Date = .now
    var activeWordBookId: String
    var inProgressExams: [String: InProgressExamDraft]
    var sentenceHighlights: [String: Int]
    var sentenceMarginNotes: [String: String]
    var splitRatioBySectionKind: [String: Double]
    var subjectiveRubricRatios: [String: Double]
}

struct EnglishPersistedSnapshot: Codable, Sendable {
    var schemaVersion: Int = 13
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
    var subjectiveRubricRatios: [String: Double] = [:]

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
        case splitRatioBySectionKind, subjectiveRubricRatios
    }

    init(
        schemaVersion: Int = 13,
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
        splitRatioBySectionKind: [String: Double] = [:],
        subjectiveRubricRatios: [String: Double] = [:]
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
        self.subjectiveRubricRatios = subjectiveRubricRatios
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
        subjectiveRubricRatios = try c.decodeIfPresent([String: Double].self, forKey: .subjectiveRubricRatios) ?? [:]
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(13, forKey: .schemaVersion)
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
        try c.encode(subjectiveRubricRatios, forKey: .subjectiveRubricRatios)
    }
}
