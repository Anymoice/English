import SwiftUI
import Observation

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
    var subjectiveRubricRatios: [String: Double] = [:]
    var analyticsAttemptScope: AnalyticsAttemptScope = .allAttempts

    weak var cloudSyncService: ICloudFolderSyncService?

    private let storageURL: URL
    private let hotDraftsURL: URL
    private let strokesDirectoryURL: URL
    private let lexicon = SyllabusLexiconService.shared
    private var pendingSaveTask: Task<Void, Never>?
    private var pendingHotSaveTask: Task<Void, Never>?
    private var hasUnflushedColdChanges: Bool = false
    private var hasUnflushedHotChanges: Bool = false
    private var pendingCloudPush: Bool = false

    var activeStrokesDirectoryURL: URL { strokesDirectoryURL }

    init(customStorageURL: URL? = nil, seedFromBundle: Bool = true) {
        if let customStorageURL {
            self.storageURL = customStorageURL
            let baseName = customStorageURL.deletingPathExtension().lastPathComponent
            self.hotDraftsURL = customStorageURL.deletingLastPathComponent()
                .appendingPathComponent(baseName + "_hot_v13.json")
            self.strokesDirectoryURL = customStorageURL.deletingLastPathComponent()
                .appendingPathComponent("EnglishStrokes_" + baseName, isDirectory: true)
        } else {
            let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            let folder = base.appendingPathComponent("English", isDirectory: true)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            self.storageURL = folder.appendingPathComponent("english_store_v2.json")
            self.hotDraftsURL = folder.appendingPathComponent("english_hot_drafts_v13.json")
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
        case .tem: return wordBooks(for: .tem)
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

    /// Generates 3 plausible distractor definitions from the active book (or global lexicon) for 4-Choice Quick-Quiz mode!
    func distractorDefinitions(for word: VocabWord, count: Int = 3) -> [String] {
        let poolLemmas = lexicon.lemmas(inBook: word.bookId).isEmpty
            ? lexicon.sortedAllLemmas
            : lexicon.lemmas(inBook: word.bookId)
        guard poolLemmas.count >= 4 else {
            return ["n. 结构性框架；体制机制", "v. 审慎权衡；系统评估", "adj. 至关重要的；核心的"]
        }
        let targetPOSPrefix = String(word.briefDefinition.prefix(3))
        var samePOS: [String] = []
        var fallback: [String] = []
        // Deterministic pseudo-random stride seeded by lemma hash so options don't flicker on re-render
        let seed = abs(word.lemma.unicodeScalars.reduce(17) { $0 &* 31 &+ Int($1.value) })
        let total = poolLemmas.count
        let step = max(7, (seed % 97) + 11)

        var visited = 0
        var idx = seed % total
        while visited < min(total, 140) && samePOS.count < count {
            let candLemma = poolLemmas[idx]
            if candLemma != word.lemma, let sum = lexicon.summaries[candLemma] {
                let def = sum.briefDefinition
                if def != word.briefDefinition {
                    if def.hasPrefix(targetPOSPrefix) {
                        if !samePOS.contains(def) { samePOS.append(def) }
                    } else if fallback.count < count && !fallback.contains(def) {
                        fallback.append(def)
                    }
                }
            }
            idx = (idx + step) % total
            visited += 1
        }
        let combined = samePOS + fallback.filter { !samePOS.contains($0) }
        return Array(combined.prefix(count))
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
        case .all: return true
        case .unlearned: return item.reviewCount == 0
        case .learning: return item.reviewCount > 0 && !item.isMastered
        case .mastered: return item.isMastered
        case .starred: return isCollectedBook || item.isStarred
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
        if let draft, (!draft.userAnswers.isEmpty || !draft.subjectiveDrafts.isEmpty || !draft.flaggedQuestions.isEmpty || !draft.wordBankPOSTags.isEmpty || !draft.subjectiveRubricChecks.isEmpty) {
            inProgressExams[documentId] = draft
        } else {
            inProgressExams.removeValue(forKey: documentId)
        }
        if immediate {
            saveHotDraftsImmediately()
            scheduleDebouncedSave()
        } else {
            scheduleHotDraftSave()
        }
    }

    // MARK: - v1.5.0 Subjective Rubric Self-Check Ratio (Proportional Mock & Paper Grading!)

    func subjectiveRubricRatio(documentId: String, questionNumber: Int) -> Double? {
        subjectiveRubricRatios["\(documentId)#\(questionNumber)"]
    }

    func setSubjectiveRubricRatio(documentId: String, questionNumber: Int, ratio: Double?) {
        let key = "\(documentId)#\(questionNumber)"
        if let ratio {
            subjectiveRubricRatios[key] = min(1.0, max(0.0, ratio))
        } else {
            subjectiveRubricRatios.removeValue(forKey: key)
        }
        scheduleHotDraftSave()
    }

    func bestAttempt(forDocument documentId: String) -> AttemptRecord? {
        attempts
            .filter { $0.documentId == documentId }
            .max { lhs, rhs in
                lhs.effectiveAccuracyRatio < rhs.effectiveAccuracyRatio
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

    // MARK: - v1.5.0 True FSRS Undo Snapshot Capture & Rollback

    func captureWordUndoSnapshot(
        forId id: String,
        cardIndex: Int,
        completedCount: Int
    ) -> VocabReviewUndoSnapshot {
        let todayKey = Self.dayKey(for: .now)
        if let cw = collectedWords.first(where: { $0.id == id }) {
            return VocabReviewUndoSnapshot(
                wordId: id,
                isCollectedWord: true,
                previousProgress: nil,
                previousCollectedWord: cw,
                dayKey: todayKey,
                previousNewCount: dailyNewWordsCounts[todayKey],
                previousReviewCount: dailyReviewWordsCounts[todayKey],
                previousActivityCount: dailyActivityCounts[todayKey],
                cardIndexBeforeAdvance: cardIndex,
                completedCountBeforeAdvance: completedCount
            )
        } else {
            return VocabReviewUndoSnapshot(
                wordId: id,
                isCollectedWord: false,
                previousProgress: wordProgress[id],
                previousCollectedWord: nil,
                dayKey: todayKey,
                previousNewCount: dailyNewWordsCounts[todayKey],
                previousReviewCount: dailyReviewWordsCounts[todayKey],
                previousActivityCount: dailyActivityCounts[todayKey],
                cardIndexBeforeAdvance: cardIndex,
                completedCountBeforeAdvance: completedCount
            )
        }
    }

    func restoreWordUndoSnapshot(_ snap: VocabReviewUndoSnapshot) {
        if snap.isCollectedWord {
            if let prevCW = snap.previousCollectedWord,
               let idx = collectedWords.firstIndex(where: { $0.id == snap.wordId }) {
                collectedWords[idx] = prevCW
            }
        } else {
            if let prevRec = snap.previousProgress {
                wordProgress[snap.wordId] = prevRec
            } else {
                wordProgress.removeValue(forKey: snap.wordId)
            }
        }
        if let pn = snap.previousNewCount {
            dailyNewWordsCounts[snap.dayKey] = pn
        } else {
            dailyNewWordsCounts.removeValue(forKey: snap.dayKey)
        }
        if let pr = snap.previousReviewCount {
            dailyReviewWordsCounts[snap.dayKey] = pr
        } else {
            dailyReviewWordsCounts.removeValue(forKey: snap.dayKey)
        }
        if let pa = snap.previousActivityCount {
            dailyActivityCounts[snap.dayKey] = pa
        } else {
            dailyActivityCounts.removeValue(forKey: snap.dayKey)
        }
        scheduleDebouncedSave()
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
        scheduleDebouncedSave()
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
        scheduleDebouncedSave()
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
        scheduleDebouncedSave()
    }

    func recordGrammarQuizSelection(quizId: String, optionIndex: Int) {
        let wasFirstAnswer = grammarQuizRecords[quizId] == nil
        grammarQuizRecords[quizId] = optionIndex
        if wasFirstAnswer {
            bumpTodayActivity(by: 1)
        }
        scheduleDebouncedSave()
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
        scheduleDebouncedSave()
    }

    func toggleGrammarBookmarked(_ topicId: String) {
        if bookmarkedGrammarTopicIds.contains(topicId) {
            bookmarkedGrammarTopicIds.remove(topicId)
        } else {
            bookmarkedGrammarTopicIds.insert(topicId)
        }
        scheduleDebouncedSave()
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

    // MARK: - Saved Sentences, Question Bookmarks & Highlighter / Margin Notes (Hot-Path Storage!)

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
        scheduleDebouncedSave()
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
        scheduleHotDraftSave()
    }

    func cycleSentenceHighlightTone(documentId: String, sentenceId: String) -> Int {
        let cur = sentenceHighlightTone(documentId: documentId, sentenceId: sentenceId)
        let next = (cur == 0) ? 1 : 0
        setSentenceHighlightTone(documentId: documentId, sentenceId: sentenceId, tone: next)
        return next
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
        scheduleHotDraftSave()
    }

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

    func toggleSavedWritingTemplate(_ templateId: String) {
        if savedWritingTemplateIds.contains(templateId) {
            savedWritingTemplateIds.remove(templateId)
        } else {
            savedWritingTemplateIds.insert(templateId)
            bumpTodayActivity(by: 1)
        }
        scheduleDebouncedSave()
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
        scheduleDebouncedSave()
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
        scheduleHotDraftSave()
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
            if offset == 0 { label = "今日" }
            else if offset == 1 { label = "明日" }
            else {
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
        scheduleDebouncedSave()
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
        subjectiveRubricRatios = [:]
        preferencesUpdatedAt = .now
        try? FileManager.default.removeItem(at: hotDraftsURL)
        saveToDisk()
    }

    // MARK: - Non-Destructive Bidirectional iCloud Snapshot Merge

    func mergeRemoteSnapshot(_ remote: EnglishPersistedSnapshot, applyLocallyWithoutCloudLoop: Bool = false) {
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

        var attemptsById = Dictionary(uniqueKeysWithValues: attempts.map { ($0.id, $0) })
        for rAtt in remote.attempts {
            if attemptsById[rAtt.id] == nil {
                attemptsById[rAtt.id] = rAtt
            }
        }
        attempts = Array(attemptsById.values).sorted { $0.completedAt > $1.completedAt }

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

        masteredGrammarTopicIds.formUnion(remote.masteredGrammarTopicIds)
        bookmarkedGrammarTopicIds.formUnion(remote.bookmarkedGrammarTopicIds)
        for (qid, ans) in remote.grammarQuizRecords where grammarQuizRecords[qid] == nil {
            grammarQuizRecords[qid] = ans
        }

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
        for (k, v) in remote.subjectiveRubricRatios where subjectiveRubricRatios[k] == nil {
            subjectiveRubricRatios[k] = v
        }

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

    // MARK: - Schema v13 Hot/Cold Storage Architecture

    func currentHotDraftSnapshot() -> EnglishHotDraftSnapshot {
        EnglishHotDraftSnapshot(
            schemaVersion: 13,
            updatedAt: .now,
            activeWordBookId: activeWordBookId,
            inProgressExams: inProgressExams,
            sentenceHighlights: sentenceHighlights,
            sentenceMarginNotes: sentenceMarginNotes,
            splitRatioBySectionKind: splitRatioBySectionKind,
            subjectiveRubricRatios: subjectiveRubricRatios
        )
    }

    func currentPersistedSnapshot(includeStrokes: Bool = true) -> EnglishPersistedSnapshot {
        EnglishPersistedSnapshot(
            schemaVersion: 13,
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
            splitRatioBySectionKind: splitRatioBySectionKind,
            subjectiveRubricRatios: subjectiveRubricRatios
        )
    }

    private func loadFromDisk() {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        if let data = try? Data(contentsOf: storageURL),
           let snapshot = try? decoder.decode(EnglishPersistedSnapshot.self, from: data) {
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
            self.subjectiveRubricRatios = snapshot.subjectiveRubricRatios
        }

        // Overlay fresher KB-sized Hot-Drafts file (`english_hot_drafts_v13.json`) if present!
        if let hotData = try? Data(contentsOf: hotDraftsURL),
           let hot = try? decoder.decode(EnglishHotDraftSnapshot.self, from: hotData) {
            let completedIds = Set(self.attempts.map(\.documentId))
            for (docId, hDraft) in hot.inProgressExams where !completedIds.contains(docId) {
                if let existing = self.inProgressExams[docId] {
                    if hDraft.updatedAt >= existing.updatedAt {
                        self.inProgressExams[docId] = hDraft
                    }
                } else {
                    self.inProgressExams[docId] = hDraft
                }
            }
            self.sentenceHighlights.merge(hot.sentenceHighlights) { _, new in new }
            self.sentenceMarginNotes.merge(hot.sentenceMarginNotes) { _, new in new }
            self.splitRatioBySectionKind.merge(hot.splitRatioBySectionKind) { _, new in new }
            self.subjectiveRubricRatios.merge(hot.subjectiveRubricRatios) { _, new in new }
        }
    }

    /// Ultra-fast KB-level hot write (typing drafts, sentence highlights, margin notes, split ratios).
    func scheduleHotDraftSave(delayNanoseconds: UInt64 = 320_000_000) {
        hasUnflushedHotChanges = true
        hasUnflushedColdChanges = true
        pendingHotSaveTask?.cancel()
        pendingHotSaveTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: delayNanoseconds)
            guard !Task.isCancelled, let self else { return }
            self.saveHotDraftsImmediately(asyncOnUtility: true)
        }
    }

    private func saveHotDraftsImmediately(asyncOnUtility: Bool = false) {
        pendingHotSaveTask?.cancel()
        pendingHotSaveTask = nil
        hasUnflushedHotChanges = false
        let hotSnap = currentHotDraftSnapshot()
        let targetURL = hotDraftsURL
        if asyncOnUtility {
            Task.detached(priority: .utility) {
                let encoder = JSONEncoder()
                encoder.dateEncodingStrategy = .iso8601
                if let data = try? encoder.encode(hotSnap) {
                    try? data.write(to: targetURL, options: .atomic)
                }
            }
        } else {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            if let data = try? encoder.encode(hotSnap) {
                try? data.write(to: targetURL, options: .atomic)
            }
        }
    }

    /// Coalesces FSRS reviews & cold archive mutations onto a background encoder after 500ms idle.
    func scheduleDebouncedSave(delayNanoseconds: UInt64 = 500_000_000, pushToCloud: Bool = false) {
        hasUnflushedColdChanges = true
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
        let hotURL = hotDraftsURL
        let hotSnap = currentHotDraftSnapshot()
        let shouldPush = pendingCloudPush
        hasUnflushedColdChanges = false
        hasUnflushedHotChanges = false
        pendingCloudPush = false
        pendingSaveTask = nil
        pendingHotSaveTask?.cancel()
        pendingHotSaveTask = nil
        WidgetAndKVSSyncBridge.publishFromDataStore(self)
        if shouldPush {
            cloudSyncService?.pushLocalChangesIfConnected(dataStore: self)
        }
        Task.detached(priority: .utility) {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            if let hData = try? encoder.encode(hotSnap) {
                try? hData.write(to: hotURL, options: .atomic)
            }
            if let data = try? encoder.encode(snapshot) {
                try? data.write(to: targetURL, options: .atomic)
            }
        }
    }

    func flushPendingSave(pushToCloud: Bool = false) {
        let needed = hasUnflushedColdChanges || hasUnflushedHotChanges || pendingSaveTask != nil || pendingHotSaveTask != nil
        let shouldPush = pushToCloud || pendingCloudPush
        pendingSaveTask?.cancel()
        pendingSaveTask = nil
        pendingHotSaveTask?.cancel()
        pendingHotSaveTask = nil
        if needed || pushToCloud {
            hasUnflushedColdChanges = false
            hasUnflushedHotChanges = false
            pendingCloudPush = false
            saveToDisk(pushToCloud: shouldPush)
        }
    }

    func saveToDisk(pushToCloud: Bool = true) {
        pendingSaveTask?.cancel()
        pendingSaveTask = nil
        pendingHotSaveTask?.cancel()
        pendingHotSaveTask = nil
        hasUnflushedColdChanges = false
        hasUnflushedHotChanges = false
        pendingCloudPush = false

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let hotSnap = currentHotDraftSnapshot()
        if let hData = try? encoder.encode(hotSnap) {
            try? hData.write(to: hotDraftsURL, options: .atomic)
        }
        let snapshot = currentPersistedSnapshot(includeStrokes: false)
        if let data = try? encoder.encode(snapshot) {
            try? data.write(to: storageURL, options: .atomic)
        }
        WidgetAndKVSSyncBridge.publishFromDataStore(self)
        if pushToCloud {
            cloudSyncService?.pushLocalChangesIfConnected(dataStore: self)
        }
    }
}
