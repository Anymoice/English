import Foundation
import Observation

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
    var deckName: String
    var createdAt: Date
    var nextReviewAt: Date
    var stability: Double
    var difficulty: Double
    var reviewCount: Int
    var occurrences: [WordOccurrence]

    var id: String { lemma }

    init(
        lemma: String,
        phonetic: String = "",
        briefDefinition: String,
        deckName: String = "真题与外刊核心词",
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
        self.deckName = deckName
        self.createdAt = createdAt
        self.nextReviewAt = nextReviewAt
        self.stability = stability
        self.difficulty = difficulty
        self.reviewCount = reviewCount
        self.occurrences = occurrences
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
            stability = max(1.5, stability * 2.2)
            difficulty = max(1.0, difficulty - 0.15)
            multiplier = stability
        default:
            stability = max(2.5, stability * 3.1)
            difficulty = max(1.0, difficulty - 0.4)
            multiplier = stability * 1.3
        }
        nextReviewAt = now.addingTimeInterval(multiplier * 86_400)
    }
}

struct EnglishPersistedSnapshot: Codable, Sendable {
    var schemaVersion: Int = 1
    var attempts: [AttemptRecord] = []
    var vocabWords: [VocabWord] = []
    var decks: [String] = ["真题与外刊核心词", "雅思同义替换词", "考研熟词僻义"]
}

@MainActor
@Observable
final class EnglishDataStore {
    var attempts: [AttemptRecord] = []
    var vocabWords: [VocabWord] = []
    var decks: [String] = ["真题与外刊核心词", "雅思同义替换词", "考研熟词僻义"]

    private let storageURL: URL

    init(customStorageURL: URL? = nil) {
        if let customStorageURL {
            self.storageURL = customStorageURL
        } else {
            let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            let folder = base.appendingPathComponent("English", isDirectory: true)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            self.storageURL = folder.appendingPathComponent("english_store_v1.json")
        }
        loadFromDisk()
    }

    var dueVocabWords: [VocabWord] {
        let now = Date()
        return vocabWords
            .filter { $0.nextReviewAt <= now }
            .sorted { $0.nextReviewAt < $1.nextReviewAt }
    }

    var sortedVocabWords: [VocabWord] {
        vocabWords.sorted { $0.nextReviewAt < $1.nextReviewAt }
    }

    func recordAttempt(_ record: AttemptRecord) {
        attempts.insert(record, at: 0)
        saveToDisk()
    }

    @discardableResult
    func captureWord(
        entry: WordLookupEntry,
        sourceTitle: String,
        sentence: ArticleSentence,
        paragraphTranslation: String,
        deckName: String = "真题与外刊核心词"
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

        if let idx = vocabWords.firstIndex(where: { $0.lemma == key }) {
            if !vocabWords[idx].occurrences.contains(where: {
                $0.sentenceId == sentence.id && $0.sourceTitle == sourceTitle
            }) {
                vocabWords[idx].occurrences.append(occurrence)
            }
            saveToDisk()
            return vocabWords[idx]
        } else {
            let created = VocabWord(
                lemma: key,
                phonetic: entry.phonetic,
                briefDefinition: entry.definition,
                deckName: deckName,
                occurrences: [occurrence]
            )
            vocabWords.append(created)
            saveToDisk()
            return created
        }
    }

    func reviewWord(lemma: String, grade: Int) {
        guard let idx = vocabWords.firstIndex(where: { $0.lemma == lemma.lowercased() }) else { return }
        vocabWords[idx].applyReview(grade: grade)
        saveToDisk()
    }

    private func loadFromDisk() {
        guard let data = try? Data(contentsOf: storageURL) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let snapshot = try? decoder.decode(EnglishPersistedSnapshot.self, from: data) {
            self.attempts = snapshot.attempts.sorted { $0.completedAt > $1.completedAt }
            self.vocabWords = snapshot.vocabWords
            self.decks = snapshot.decks
        }
    }

    func saveToDisk() {
        let snapshot = EnglishPersistedSnapshot(
            schemaVersion: 1,
            attempts: attempts,
            vocabWords: vocabWords,
            decks: decks
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(snapshot) {
            try? data.write(to: storageURL, options: .atomic)
        }
    }
}
