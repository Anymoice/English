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

    init(
        id: UUID = UUID(),
        documentId: String,
        documentTitle: String,
        sourceRaw: String,
        completedAt: Date = .now,
        elapsedSeconds: Int,
        correctCount: Int,
        totalCount: Int,
        answers: [Int: String]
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

    /// Combines curated bilingual examples with any user-captured real exam occurrences (deduplicated)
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
                push(VocabExampleItem(en: occ.sentenceText, zh: occ.sentenceTranslation, source: "真题精读自收 · \(occ.sourceTitle)"))
            }
        }
        for ex in examples {
            push(ex)
        }
        for occ in occurrences {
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
        reviewCount += 1
        let multiplier: Double
        switch grade {
        case 1:
            stability = max(0.5, stability * 0.5)
            difficulty = min(10.0, difficulty + 0.8)
            multiplier = 0.02
        case 2:
            stability = max(1.0, stability * 1.25)
            difficulty = min(10.0, difficulty + 0.3)
            multiplier = 1.0
        case 3:
            stability = max(1.8, stability * 2.2)
            difficulty = max(1.0, difficulty - 0.15)
            multiplier = stability
        default:
            stability = max(3.5, stability * 3.2)
            difficulty = max(1.0, difficulty - 0.45)
            multiplier = stability * 1.35
        }
        nextReviewAt = now.addingTimeInterval(multiplier * 86_400)
    }

    mutating func markInstantMastered(now: Date = .now) {
        reviewCount = max(2, reviewCount + 1)
        stability = max(7.0, stability * 3.0)
        nextReviewAt = now.addingTimeInterval(14 * 86_400)
    }
}

struct EnglishPersistedSnapshot: Codable, Sendable {
    var schemaVersion: Int = 5
    var activeWordBookId: String = "ky_core"
    var smartWordOrderEnabled: Bool = true
    var attempts: [AttemptRecord] = []
    var vocabWords: [VocabWord] = []
    var masteredGrammarTopicIds: Set<String> = []
    var bookmarkedGrammarTopicIds: Set<String> = []
    var dailyActivityCounts: [String: Int] = [:]
    var dailyNewWordsCounts: [String: Int] = [:]
    var dailyReviewWordsCounts: [String: Int] = [:]
    var dailyWordGoal: Int = 30
    var appearance: AppearancePreference = .system
    var preferSerifPassageFont: Bool = true
    var targetGoal: StudyGoalTarget = .kaoyan

    enum CodingKeys: String, CodingKey {
        case schemaVersion, activeWordBookId, smartWordOrderEnabled, attempts, vocabWords
        case masteredGrammarTopicIds, bookmarkedGrammarTopicIds, dailyActivityCounts
        case dailyNewWordsCounts, dailyReviewWordsCounts
        case dailyWordGoal, appearance, preferSerifPassageFont, targetGoal
    }

    init(
        schemaVersion: Int = 5,
        activeWordBookId: String = "ky_core",
        smartWordOrderEnabled: Bool = true,
        attempts: [AttemptRecord] = [],
        vocabWords: [VocabWord] = [],
        masteredGrammarTopicIds: Set<String> = [],
        bookmarkedGrammarTopicIds: Set<String> = [],
        dailyActivityCounts: [String: Int] = [:],
        dailyNewWordsCounts: [String: Int] = [:],
        dailyReviewWordsCounts: [String: Int] = [:],
        dailyWordGoal: Int = 30,
        appearance: AppearancePreference = .system,
        preferSerifPassageFont: Bool = true,
        targetGoal: StudyGoalTarget = .kaoyan
    ) {
        self.schemaVersion = schemaVersion
        self.activeWordBookId = activeWordBookId
        self.smartWordOrderEnabled = smartWordOrderEnabled
        self.attempts = attempts
        self.vocabWords = vocabWords
        self.masteredGrammarTopicIds = masteredGrammarTopicIds
        self.bookmarkedGrammarTopicIds = bookmarkedGrammarTopicIds
        self.dailyActivityCounts = dailyActivityCounts
        self.dailyNewWordsCounts = dailyNewWordsCounts
        self.dailyReviewWordsCounts = dailyReviewWordsCounts
        self.dailyWordGoal = dailyWordGoal
        self.appearance = appearance
        self.preferSerifPassageFont = preferSerifPassageFont
        self.targetGoal = targetGoal
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 4
        activeWordBookId = try c.decodeIfPresent(String.self, forKey: .activeWordBookId) ?? "ky_core"
        smartWordOrderEnabled = try c.decodeIfPresent(Bool.self, forKey: .smartWordOrderEnabled) ?? true
        attempts = try c.decodeIfPresent([AttemptRecord].self, forKey: .attempts) ?? []
        vocabWords = try c.decodeIfPresent([VocabWord].self, forKey: .vocabWords) ?? []
        masteredGrammarTopicIds = try c.decodeIfPresent(Set<String>.self, forKey: .masteredGrammarTopicIds) ?? []
        bookmarkedGrammarTopicIds = try c.decodeIfPresent(Set<String>.self, forKey: .bookmarkedGrammarTopicIds) ?? []
        dailyActivityCounts = try c.decodeIfPresent([String: Int].self, forKey: .dailyActivityCounts) ?? [:]
        dailyNewWordsCounts = try c.decodeIfPresent([String: Int].self, forKey: .dailyNewWordsCounts) ?? [:]
        dailyReviewWordsCounts = try c.decodeIfPresent([String: Int].self, forKey: .dailyReviewWordsCounts) ?? [:]
        dailyWordGoal = try c.decodeIfPresent(Int.self, forKey: .dailyWordGoal) ?? 30
        appearance = try c.decodeIfPresent(AppearancePreference.self, forKey: .appearance) ?? .system
        preferSerifPassageFont = try c.decodeIfPresent(Bool.self, forKey: .preferSerifPassageFont) ?? true
        targetGoal = try c.decodeIfPresent(StudyGoalTarget.self, forKey: .targetGoal) ?? .kaoyan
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
    var activeWordBookId: String = "ky_core"
    var smartWordOrderEnabled: Bool = true
    var catalogBooks: [VocabBookMeta] = []
    var attempts: [AttemptRecord] = []
    var vocabWords: [VocabWord] = []
    var masteredGrammarTopicIds: Set<String> = []
    var bookmarkedGrammarTopicIds: Set<String> = []
    var dailyActivityCounts: [String: Int] = [:]
    var dailyNewWordsCounts: [String: Int] = [:]
    var dailyReviewWordsCounts: [String: Int] = [:]
    var dailyWordGoal: Int = 30
    var appearance: AppearancePreference = .system
    var preferSerifPassageFont: Bool = true
    var targetGoal: StudyGoalTarget = .kaoyan

    private let storageURL: URL

    init(customStorageURL: URL? = nil, seedFromBundle: Bool = true) {
        if let customStorageURL {
            self.storageURL = customStorageURL
        } else {
            let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            let folder = base.appendingPathComponent("English", isDirectory: true)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            self.storageURL = folder.appendingPathComponent("english_store_v2.json")
        }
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

    var allBooksIncludingCollected: [VocabBookMeta] {
        catalogBooks + [VocabBookMeta.collectedBook]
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

    func setActiveBook(_ bookId: String) {
        activeWordBookId = bookId
        saveToDisk()
    }

    func globalSearchWords(_ query: String) -> [VocabWord] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return [] }
        var seen = Set<String>()
        var hits: [VocabWord] = []
        // Prioritize exact lemma prefix matches first
        let sorted = vocabWords.sorted { lhs, rhs in
            let lExact = lhs.lemma == q
            let rExact = rhs.lemma == q
            if lExact != rExact { return lExact }
            let lPref = lhs.lemma.hasPrefix(q)
            let rPref = rhs.lemma.hasPrefix(q)
            if lPref != rPref { return lPref }
            return lhs.lemma < rhs.lemma
        }
        for w in sorted where w.matchesSearchQuery(q) {
            if !seen.contains(w.lemma) {
                seen.insert(w.lemma)
                hits.append(w)
            }
            if hits.count >= 30 { break }
        }
        return hits
    }

    var starredOrCollectedWords: [VocabWord] {
        vocabWords.filter { $0.isStarred || $0.bookId == VocabBookMeta.collectedBook.id }
    }

    func words(inBook bookId: String, searchText: String = "") -> [VocabWord] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let filtered = vocabWords
            .filter { $0.bookId == bookId }
            .filter { word in
                guard !q.isEmpty else { return true }
                return word.matchesSearchQuery(q)
            }
        if smartWordOrderEnabled {
            return filtered.sorted { lhs, rhs in
                if lhs.isMastered != rhs.isMastered { return !lhs.isMastered }
                if lhs.difficulty != rhs.difficulty { return lhs.difficulty > rhs.difficulty }
                return lhs.nextReviewAt < rhs.nextReviewAt
            }
        } else {
            return filtered.sorted { $0.lemma < $1.lemma }
        }
    }

    func studyQueue(forBook bookId: String) -> [VocabWord] {
        let now = Date()
        let bookWords = words(inBook: bookId)
        let dueReviews = bookWords.filter { $0.reviewCount > 0 && $0.nextReviewAt <= now }
        let unlearned = bookWords.filter { $0.reviewCount == 0 }
        let combined = dueReviews + Array(unlearned.prefix(dailyWordGoal))
        if !combined.isEmpty {
            return combined
        }
        return Array(bookWords.prefix(max(12, min(dailyWordGoal, bookWords.count))))
    }

    func detailedStats(forBook bookId: String) -> BookDetailedStats {
        let now = Date()
        let list = vocabWords.filter { $0.bookId == bookId }
        let unlearned = list.filter { $0.reviewCount == 0 }.count
        let mastered = list.filter(\.isMastered).count
        let learning = max(0, list.count - unlearned - mastered)
        let dueReview = list.filter { $0.reviewCount > 0 && $0.nextReviewAt <= now }.count
        return BookDetailedStats(
            total: list.count,
            unlearned: unlearned,
            learning: learning,
            mastered: mastered,
            dueReview: dueReview
        )
    }

    var todayNewLearnedCount: Int {
        dailyNewWordsCounts[Self.dayKey(for: .now)] ?? 0
    }

    var todayReviewedCount: Int {
        dailyReviewWordsCounts[Self.dayKey(for: .now)] ?? 0
    }

    func resetBookProgress(bookId: String) {
        for idx in vocabWords.indices where vocabWords[idx].bookId == bookId {
            vocabWords[idx].reviewCount = 0
            vocabWords[idx].stability = 1.0
            vocabWords[idx].difficulty = 5.0
            vocabWords[idx].nextReviewAt = .now
        }
        saveToDisk()
    }

    func clearAttempts(forDocumentIds ids: Set<String>) {
        attempts.removeAll { ids.contains($0.documentId) }
        saveToDisk()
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
        vocabWords.filter(\.isMastered).count
    }

    func recordAttempt(_ record: AttemptRecord) {
        attempts.insert(record, at: 0)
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

        if let idx = vocabWords.firstIndex(where: { $0.lemma == key && $0.bookId == collectedId }) {
            if !vocabWords[idx].occurrences.contains(where: {
                $0.sentenceId == sentence.id && $0.sourceTitle == sourceTitle
            }) {
                vocabWords[idx].occurrences.insert(occurrence, at: 0)
            }
            bumpTodayActivity(by: 1)
            saveToDisk()
            return vocabWords[idx]
        } else {
            // Pull 7-dimension enrichment from catalog if lemma exists in any official book, or generate morphological breakdown
            let template = vocabWords.first(where: { $0.lemma == key && $0.bookId != collectedId })
            let fallback = DictionaryLookupService.enrichLexicalProfile(for: key, catalogPool: vocabWords)

            let created = VocabWord(
                bookId: collectedId,
                lemma: key,
                phonetic: template?.phonetic.isEmpty == false ? (template?.phonetic ?? entry.phonetic) : entry.phonetic,
                briefDefinition: template?.briefDefinition ?? entry.definition,
                examNote: template?.examNote.isEmpty == false ? (template?.examNote ?? "源自真题精读点选收集") : "源自真题精读点选收集 · \(sourceTitle)",
                etymology: template?.etymology ?? fallback.etymology,
                derivatives: template?.derivatives ?? fallback.derivatives,
                lookAlikes: template?.lookAlikes ?? fallback.lookAlikes,
                synonyms: template?.synonyms ?? fallback.synonyms,
                collocations: template?.collocations ?? fallback.collocations,
                examples: template?.examples ?? [],
                occurrences: [occurrence]
            )
            vocabWords.append(created)
            bumpTodayActivity(by: 1)
            saveToDisk()
            return created
        }
    }

    func reviewWord(id: String, grade: Int) {
        guard let idx = vocabWords.firstIndex(where: { $0.id == id }) else { return }
        let wasNew = vocabWords[idx].reviewCount == 0
        vocabWords[idx].applyReview(grade: grade)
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
        guard let idx = vocabWords.firstIndex(where: { $0.id == id }) else { return }
        let wasNew = vocabWords[idx].reviewCount == 0
        vocabWords[idx].markInstantMastered()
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
        guard let idx = vocabWords.firstIndex(where: { $0.id == wordId }) else { return }
        vocabWords[idx].isStarred.toggle()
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
        targetGoal: StudyGoalTarget? = nil,
        smartOrder: Bool? = nil
    ) {
        if let appearance { self.appearance = appearance }
        if let dailyGoal { self.dailyWordGoal = dailyGoal }
        if let preferSerif { self.preferSerifPassageFont = preferSerif }
        if let targetGoal { self.targetGoal = targetGoal }
        if let smartOrder { self.smartWordOrderEnabled = smartOrder }
        saveToDisk()
    }

    func resetLearningProgress() {
        attempts = []
        masteredGrammarTopicIds = []
        bookmarkedGrammarTopicIds = []
        dailyActivityCounts = [:]
        dailyNewWordsCounts = [:]
        dailyReviewWordsCounts = [:]
        vocabWords.removeAll { $0.bookId == VocabBookMeta.collectedBook.id }
        for idx in vocabWords.indices {
            vocabWords[idx].reviewCount = 0
            vocabWords[idx].stability = 1.0
            vocabWords[idx].nextReviewAt = .now
        }
        saveToDisk()
    }

    private func bumpTodayActivity(by delta: Int) {
        let key = Self.dayKey(for: .now)
        dailyActivityCounts[key, default: 0] += delta
    }

    static func dayKey(for date: Date) -> String {
        let cal = Calendar.current
        let comps = cal.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", comps.year ?? 2026, comps.month ?? 1, comps.day ?? 1)
    }

    func loadBundledVocabCatalog() {
        let urls = [
            Bundle.main.url(forResource: "vocab_catalog", withExtension: "json", subdirectory: "SampleBundles"),
            Bundle.main.url(forResource: "vocab_catalog", withExtension: "json"),
        ].compactMap { $0 }

        guard let url = urls.first,
              let data = try? Data(contentsOf: url),
              let payload = try? JSONDecoder().decode(VocabCatalogPayload.self, from: data) else {
            return
        }

        self.catalogBooks = payload.books
        let bookTitles = Dictionary(uniqueKeysWithValues: payload.books.map { ($0.id, $0.title) })
        let validIds = Set(payload.books.map(\.id) + [VocabBookMeta.collectedBook.id])
        if !validIds.contains(activeWordBookId), let firstId = payload.books.first?.id {
            activeWordBookId = firstId
        }

        // Deduplicate any historical duplicate word IDs while preserving review counts
        var uniqueList: [VocabWord] = []
        var indexById: [String: Int] = [:]
        var changed = false
        for w in vocabWords {
            if let existingIdx = indexById[w.id] {
                if w.reviewCount > uniqueList[existingIdx].reviewCount {
                    uniqueList[existingIdx] = w
                }
                changed = true
            } else {
                indexById[w.id] = uniqueList.count
                uniqueList.append(w)
            }
        }
        vocabWords = uniqueList

        for seed in payload.words {
            let wordId = "\(seed.bookId)_\(seed.lemma.lowercased())"
            if let idx = indexById[wordId] {
                // Hydrate 7-dimension fields in place while preserving user's FSRS review history & stars!
                if vocabWords[idx].etymology != seed.etymology
                    || vocabWords[idx].derivatives != seed.derivatives
                    || vocabWords[idx].lookAlikes != seed.lookAlikes
                    || vocabWords[idx].synonyms != seed.synonyms
                    || vocabWords[idx].collocations != seed.collocations
                    || vocabWords[idx].examples != seed.examples
                    || vocabWords[idx].briefDefinition != seed.briefDefinition
                    || vocabWords[idx].phonetic != seed.phonetic
                    || vocabWords[idx].examNote != seed.examNote {
                    vocabWords[idx].phonetic = seed.phonetic
                    vocabWords[idx].briefDefinition = seed.briefDefinition
                    vocabWords[idx].examNote = seed.examNote
                    vocabWords[idx].etymology = seed.etymology
                    vocabWords[idx].derivatives = seed.derivatives
                    vocabWords[idx].lookAlikes = seed.lookAlikes
                    vocabWords[idx].synonyms = seed.synonyms
                    vocabWords[idx].collocations = seed.collocations
                    vocabWords[idx].examples = seed.examples
                    changed = true
                }
            } else {
                let occ = WordOccurrence(
                    surfaceForm: seed.lemma,
                    sourceTitle: bookTitles[seed.bookId] ?? "核心词书",
                    sentenceId: "seed_\(seed.bookId)_\(seed.lemma)",
                    sentenceText: seed.exampleEn,
                    sentenceTranslation: seed.exampleZh,
                    paraphraseNote: seed.examNote
                )
                let created = VocabWord(
                    bookId: seed.bookId,
                    lemma: seed.lemma,
                    phonetic: seed.phonetic,
                    briefDefinition: seed.briefDefinition,
                    examNote: seed.examNote,
                    etymology: seed.etymology,
                    derivatives: seed.derivatives,
                    lookAlikes: seed.lookAlikes,
                    synonyms: seed.synonyms,
                    collocations: seed.collocations,
                    examples: seed.examples,
                    occurrences: [occ]
                )
                indexById[wordId] = vocabWords.count
                vocabWords.append(created)
                changed = true
            }
        }

        // Also enrich any existing user-collected words in collected_exam_book that lack etymology
        let collectedId = VocabBookMeta.collectedBook.id
        let officialPool = vocabWords.filter { $0.bookId != collectedId }
        for idx in vocabWords.indices where vocabWords[idx].bookId == collectedId && vocabWords[idx].etymology.isEmpty {
            let key = vocabWords[idx].lemma
            if let tpl = officialPool.first(where: { $0.lemma == key }) {
                vocabWords[idx].etymology = tpl.etymology
                vocabWords[idx].derivatives = tpl.derivatives
                vocabWords[idx].lookAlikes = tpl.lookAlikes
                vocabWords[idx].synonyms = tpl.synonyms
                vocabWords[idx].collocations = tpl.collocations
                if vocabWords[idx].examples.isEmpty { vocabWords[idx].examples = tpl.examples }
            } else {
                let fb = DictionaryLookupService.enrichLexicalProfile(for: key, catalogPool: officialPool)
                vocabWords[idx].etymology = fb.etymology
                vocabWords[idx].derivatives = fb.derivatives
                vocabWords[idx].lookAlikes = fb.lookAlikes
            }
            changed = true
        }

        if changed { saveToDisk() }
    }

    private func loadFromDisk() {
        guard let data = try? Data(contentsOf: storageURL) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let snapshot = try? decoder.decode(EnglishPersistedSnapshot.self, from: data) {
            self.activeWordBookId = snapshot.activeWordBookId
            self.smartWordOrderEnabled = snapshot.smartWordOrderEnabled
            self.attempts = snapshot.attempts.sorted { $0.completedAt > $1.completedAt }
            self.vocabWords = snapshot.vocabWords
            self.masteredGrammarTopicIds = snapshot.masteredGrammarTopicIds
            self.bookmarkedGrammarTopicIds = snapshot.bookmarkedGrammarTopicIds
            self.dailyActivityCounts = snapshot.dailyActivityCounts
            self.dailyNewWordsCounts = snapshot.dailyNewWordsCounts
            self.dailyReviewWordsCounts = snapshot.dailyReviewWordsCounts
            self.dailyWordGoal = snapshot.dailyWordGoal
            self.appearance = snapshot.appearance
            self.preferSerifPassageFont = snapshot.preferSerifPassageFont
            self.targetGoal = snapshot.targetGoal
        }
    }

    func saveToDisk() {
        let snapshot = EnglishPersistedSnapshot(
            schemaVersion: 5,
            activeWordBookId: activeWordBookId,
            smartWordOrderEnabled: smartWordOrderEnabled,
            attempts: attempts,
            vocabWords: vocabWords,
            masteredGrammarTopicIds: masteredGrammarTopicIds,
            bookmarkedGrammarTopicIds: bookmarkedGrammarTopicIds,
            dailyActivityCounts: dailyActivityCounts,
            dailyNewWordsCounts: dailyNewWordsCounts,
            dailyReviewWordsCounts: dailyReviewWordsCounts,
            dailyWordGoal: dailyWordGoal,
            appearance: appearance,
            preferSerifPassageFont: preferSerifPassageFont,
            targetGoal: targetGoal
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(snapshot) {
            try? data.write(to: storageURL, options: .atomic)
        }
    }
}
