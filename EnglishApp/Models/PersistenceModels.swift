import SwiftUI
import Observation

enum AppearancePreference: String, Codable, CaseIterable, Identifiable, Sendable {
    case system = "跟随系统"
    case light = "浅色暖白"
    case dark = "深色暗夜"

    var id: String { rawValue }
}

enum StudyGoalTarget: String, Codable, CaseIterable, Identifiable, Sendable {
    case ielts = "雅思冲刺 7.5+"
    case kaoyan = "考研英语 80+"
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
    var lemma: String
    var phonetic: String
    var briefDefinition: String
    var category: VocabDeckCategory
    var examNote: String
    var isStarred: Bool
    var createdAt: Date
    var nextReviewAt: Date
    var stability: Double
    var difficulty: Double
    var reviewCount: Int
    var occurrences: [WordOccurrence]

    var id: String { "\(category.rawValue)_\(lemma)" }

    init(
        lemma: String,
        phonetic: String = "",
        briefDefinition: String,
        category: VocabDeckCategory = .collected,
        examNote: String = "",
        isStarred: Bool = false,
        createdAt: Date = .now,
        nextReviewAt: Date = .now,
        stability: Double = 1.0,
        difficulty: Double = 5.0,
        reviewCount: Int = 0,
        occurrences: [WordOccurrence] = []
    ) {
        self.lemma = lemma.lowercased()
        self.phonetic = phonetic
        self.briefDefinition = briefDefinition
        self.category = category
        self.examNote = examNote
        self.isStarred = isStarred
        self.createdAt = createdAt
        self.nextReviewAt = nextReviewAt
        self.stability = stability
        self.difficulty = difficulty
        self.reviewCount = reviewCount
        self.occurrences = occurrences
    }

    var isMastered: Bool {
        reviewCount >= 2 && stability >= 3.0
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
            stability = max(3.2, stability * 3.1)
            difficulty = max(1.0, difficulty - 0.4)
            multiplier = stability * 1.3
        }
        nextReviewAt = now.addingTimeInterval(multiplier * 86_400)
    }
}

struct EnglishPersistedSnapshot: Codable, Sendable {
    var schemaVersion: Int = 2
    var attempts: [AttemptRecord] = []
    var vocabWords: [VocabWord] = []
    var masteredGrammarTopicIds: Set<String> = []
    var bookmarkedGrammarTopicIds: Set<String> = []
    var dailyActivityCounts: [String: Int] = [:]
    var dailyWordGoal: Int = 30
    var appearance: AppearancePreference = .system
    var preferSerifPassageFont: Bool = true
    var targetGoal: StudyGoalTarget = .ielts
}

@MainActor
@Observable
final class EnglishDataStore {
    var attempts: [AttemptRecord] = []
    var vocabWords: [VocabWord] = []
    var masteredGrammarTopicIds: Set<String> = []
    var bookmarkedGrammarTopicIds: Set<String> = []
    var dailyActivityCounts: [String: Int] = [:]
    var dailyWordGoal: Int = 30
    var appearance: AppearancePreference = .system
    var preferSerifPassageFont: Bool = true
    var targetGoal: StudyGoalTarget = .ielts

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
            mergeBundledSeedVocabularyIfNeeded()
        }
    }

    var preferredScheme: ColorScheme? {
        switch appearance {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    func words(in category: VocabDeckCategory, searchText: String = "") -> [VocabWord] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return vocabWords
            .filter { $0.category == category }
            .filter { word in
                guard !q.isEmpty else { return true }
                return word.lemma.contains(q) || word.briefDefinition.lowercased().contains(q)
            }
            .sorted { $0.nextReviewAt < $1.nextReviewAt }
    }

    func dueWords(in category: VocabDeckCategory) -> [VocabWord] {
        let now = Date()
        return words(in: category).filter { $0.nextReviewAt <= now }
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
        let occurrence = WordOccurrence(
            surfaceForm: entry.surface,
            sourceTitle: sourceTitle,
            sentenceId: sentence.id,
            sentenceText: sentence.text,
            sentenceTranslation: paragraphTranslation,
            audioStart: sentence.audioStart,
            audioEnd: sentence.audioEnd
        )

        if let idx = vocabWords.firstIndex(where: { $0.lemma == key && $0.category == .collected }) {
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
                lemma: key,
                phonetic: entry.phonetic,
                briefDefinition: entry.definition,
                category: .collected,
                examNote: "源自真题精读点词收集",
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
        vocabWords.removeAll { $0.category == .collected }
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

    func mergeBundledSeedVocabularyIfNeeded() {
        let urls = [
            Bundle.main.url(forResource: "vocab_packs", withExtension: "json", subdirectory: "SampleBundles"),
            Bundle.main.url(forResource: "vocab_packs", withExtension: "json"),
        ].compactMap { $0 }

        guard let url = urls.first,
              let data = try? Data(contentsOf: url),
              let seeds = try? JSONDecoder().decode([SeedVocabItem].self, from: data) else {
            return
        }

        var changed = false
        for item in seeds {
            let targetId = "\(item.category.rawValue)_\(item.lemma.lowercased())"
            if !vocabWords.contains(where: { $0.id == targetId }) {
                let occ = WordOccurrence(
                    surfaceForm: item.lemma,
                    sourceTitle: item.category.title,
                    sentenceId: "seed_\(item.lemma)",
                    sentenceText: item.exampleEn,
                    sentenceTranslation: item.exampleZh,
                    paraphraseNote: item.examNote
                )
                let word = VocabWord(
                    lemma: item.lemma,
                    phonetic: item.phonetic,
                    briefDefinition: item.briefDefinition,
                    category: item.category,
                    examNote: item.examNote,
                    occurrences: [occ]
                )
                vocabWords.append(word)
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
            schemaVersion: 2,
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
