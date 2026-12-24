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
    case kaoyan = "考研英语 80+"
    case ielts = "雅思冲刺 7.5+"
    case cet = "四六级 600+"
    case gaokao = "高考英语 135+"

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
        case isStarred, createdAt, nextReviewAt, stability, difficulty, reviewCount, occurrences
    }

    init(
        bookId: String,
        lemma: String,
        phonetic: String = "",
        briefDefinition: String,
        examNote: String = "",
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
        try c.encode(isStarred, forKey: .isStarred)
        try c.encode(createdAt, forKey: .createdAt)
        try c.encode(nextReviewAt, forKey: .nextReviewAt)
        try c.encode(stability, forKey: .stability)
        try c.encode(difficulty, forKey: .difficulty)
        try c.encode(reviewCount, forKey: .reviewCount)
        try c.encode(occurrences, forKey: .occurrences)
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
    var schemaVersion: Int = 3
    var activeWordBookId: String = "ky_core"
    var attempts: [AttemptRecord] = []
    var vocabWords: [VocabWord] = []
    var masteredGrammarTopicIds: Set<String> = []
    var bookmarkedGrammarTopicIds: Set<String> = []
    var dailyActivityCounts: [String: Int] = [:]
    var dailyWordGoal: Int = 30
    var appearance: AppearancePreference = .system
    var preferSerifPassageFont: Bool = true
    var targetGoal: StudyGoalTarget = .kaoyan

    enum CodingKeys: String, CodingKey {
        case schemaVersion, activeWordBookId, attempts, vocabWords
        case masteredGrammarTopicIds, bookmarkedGrammarTopicIds, dailyActivityCounts
        case dailyWordGoal, appearance, preferSerifPassageFont, targetGoal
    }

    init(
        schemaVersion: Int = 3,
        activeWordBookId: String = "ky_core",
        attempts: [AttemptRecord] = [],
        vocabWords: [VocabWord] = [],
        masteredGrammarTopicIds: Set<String> = [],
        bookmarkedGrammarTopicIds: Set<String> = [],
        dailyActivityCounts: [String: Int] = [:],
        dailyWordGoal: Int = 30,
        appearance: AppearancePreference = .system,
        preferSerifPassageFont: Bool = true,
        targetGoal: StudyGoalTarget = .kaoyan
    ) {
        self.schemaVersion = schemaVersion
        self.activeWordBookId = activeWordBookId
        self.attempts = attempts
        self.vocabWords = vocabWords
        self.masteredGrammarTopicIds = masteredGrammarTopicIds
        self.bookmarkedGrammarTopicIds = bookmarkedGrammarTopicIds
        self.dailyActivityCounts = dailyActivityCounts
        self.dailyWordGoal = dailyWordGoal
        self.appearance = appearance
        self.preferSerifPassageFont = preferSerifPassageFont
        self.targetGoal = targetGoal
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 2
        activeWordBookId = try c.decodeIfPresent(String.self, forKey: .activeWordBookId) ?? "ky_core"
        attempts = try c.decodeIfPresent([AttemptRecord].self, forKey: .attempts) ?? []
        vocabWords = try c.decodeIfPresent([VocabWord].self, forKey: .vocabWords) ?? []
        masteredGrammarTopicIds = try c.decodeIfPresent(Set<String>.self, forKey: .masteredGrammarTopicIds) ?? []
        bookmarkedGrammarTopicIds = try c.decodeIfPresent(Set<String>.self, forKey: .bookmarkedGrammarTopicIds) ?? []
        dailyActivityCounts = try c.decodeIfPresent([String: Int].self, forKey: .dailyActivityCounts) ?? [:]
        dailyWordGoal = try c.decodeIfPresent(Int.self, forKey: .dailyWordGoal) ?? 30
        appearance = try c.decodeIfPresent(AppearancePreference.self, forKey: .appearance) ?? .system
        preferSerifPassageFont = try c.decodeIfPresent(Bool.self, forKey: .preferSerifPassageFont) ?? true
        targetGoal = try c.decodeIfPresent(StudyGoalTarget.self, forKey: .targetGoal) ?? .kaoyan
    }
}

@MainActor
@Observable
final class EnglishDataStore {
    var activeWordBookId: String = "ky_core"
    var catalogBooks: [VocabBookMeta] = []
    var attempts: [AttemptRecord] = []
    var vocabWords: [VocabWord] = []
    var masteredGrammarTopicIds: Set<String> = []
    var bookmarkedGrammarTopicIds: Set<String> = []
    var dailyActivityCounts: [String: Int] = [:]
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

    var activeBook: VocabBookMeta {
        allBooksIncludingCollected.first(where: { $0.id == activeWordBookId })
            ?? catalogBooks.first
            ?? VocabBookMeta.collectedBook
    }

    func books(for stage: VocabStage) -> [VocabBookMeta] {
        allBooksIncludingCollected.filter { $0.stage == stage }
    }

    func setActiveBook(_ bookId: String) {
        activeWordBookId = bookId
        saveToDisk()
    }

    func words(inBook bookId: String, searchText: String = "") -> [VocabWord] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return vocabWords
            .filter { $0.bookId == bookId }
            .filter { word in
                guard !q.isEmpty else { return true }
                return word.lemma.contains(q)
                    || word.briefDefinition.lowercased().contains(q)
                    || word.examNote.lowercased().contains(q)
            }
            .sorted { lhs, rhs in
                if lhs.isMastered != rhs.isMastered {
                    return !lhs.isMastered
                }
                return lhs.nextReviewAt < rhs.nextReviewAt
            }
    }

    func studyQueue(forBook bookId: String) -> [VocabWord] {
        let now = Date()
        let bookWords = words(inBook: bookId)
        let due = bookWords.filter { $0.nextReviewAt <= now || $0.reviewCount == 0 }
        if !due.isEmpty {
            return Array(due.prefix(max(15, dailyWordGoal)))
        }
        return Array(bookWords.prefix(15))
    }

    func bookProgress(bookId: String) -> (total: Int, learned: Int, mastered: Int, due: Int) {
        let now = Date()
        let list = vocabWords.filter { $0.bookId == bookId }
        let learned = list.filter(\.isLearned).count
        let mastered = list.filter(\.isMastered).count
        let due = list.filter { $0.nextReviewAt <= now || $0.reviewCount == 0 }.count
        return (list.count, learned, mastered, due)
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
                vocabWords[idx].occurrences.append(occurrence)
            }
            bumpTodayActivity(by: 1)
            saveToDisk()
            return vocabWords[idx]
        } else {
            let created = VocabWord(
                bookId: collectedId,
                lemma: key,
                phonetic: entry.phonetic,
                briefDefinition: entry.definition,
                examNote: "源自真题精读点选收集",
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
        vocabWords[idx].applyReview(grade: grade)
        bumpTodayActivity(by: 1)
        saveToDisk()
    }

    func markWordMastered(id: String) {
        guard let idx = vocabWords.firstIndex(where: { $0.id == id }) else { return }
        vocabWords[idx].markInstantMastered()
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
        targetGoal: StudyGoalTarget? = nil
    ) {
        if let appearance { self.appearance = appearance }
        if let dailyGoal { self.dailyWordGoal = dailyGoal }
        if let preferSerif { self.preferSerifPassageFont = preferSerif }
        if let targetGoal { self.targetGoal = targetGoal }
        saveToDisk()
    }

    func resetLearningProgress() {
        attempts = []
        masteredGrammarTopicIds = []
        bookmarkedGrammarTopicIds = []
        dailyActivityCounts = [:]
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

        var existingMap = Dictionary(uniqueKeysWithValues: vocabWords.map { ($0.id, $0) })
        var changed = false

        for seed in payload.words {
            let wordId = "\(seed.bookId)_\(seed.lemma.lowercased())"
            if existingMap[wordId] == nil {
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
                    occurrences: [occ]
                )
                vocabWords.append(created)
                existingMap[wordId] = created
                changed = true
            }
        }
        if changed { saveToDisk() }
    }

    private func loadFromDisk() {
        guard let data = try? Data(contentsOf: storageURL) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let snapshot = try? decoder.decode(EnglishPersistedSnapshot.self, from: data) {
            self.activeWordBookId = snapshot.activeWordBookId
            self.attempts = snapshot.attempts.sorted { $0.completedAt > $1.completedAt }
            self.vocabWords = snapshot.vocabWords
            self.masteredGrammarTopicIds = snapshot.masteredGrammarTopicIds
            self.bookmarkedGrammarTopicIds = snapshot.bookmarkedGrammarTopicIds
            self.dailyActivityCounts = snapshot.dailyActivityCounts
            self.dailyWordGoal = snapshot.dailyWordGoal
            self.appearance = snapshot.appearance
            self.preferSerifPassageFont = snapshot.preferSerifPassageFont
            self.targetGoal = snapshot.targetGoal
        }
    }

    func saveToDisk() {
        let snapshot = EnglishPersistedSnapshot(
            schemaVersion: 3,
            activeWordBookId: activeWordBookId,
            attempts: attempts,
            vocabWords: vocabWords,
            masteredGrammarTopicIds: masteredGrammarTopicIds,
            bookmarkedGrammarTopicIds: bookmarkedGrammarTopicIds,
            dailyActivityCounts: dailyActivityCounts,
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
