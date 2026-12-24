import Foundation
import SQLite3

struct LexiconSummary: Sendable {
    let lemma: String
    let phonetic: String
    let briefDefinition: String
    let examNote: String
    let etymology: String
    let corpusFreq: Int
}

struct LexiconFullEntry: Sendable {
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
    let corpusFreq: Int
}

final class SyllabusLexiconService: @unchecked Sendable {
    static let shared = SyllabusLexiconService()

    let books: [VocabBookMeta]
    let summaries: [String: LexiconSummary]
    let bookLemmas: [String: [String]]
    let bookLemmaSets: [String: Set<String>]
    let sortedAllLemmas: [String]
    let totalBookWordCount: Int

    private var db: OpaquePointer?
    private let lock = NSLock()
    private var fullEntryCache: [String: LexiconFullEntry] = [:]
    private let jsonDecoder = JSONDecoder()

    init(customDatabaseURL: URL? = nil) {
        let resolvedURL = customDatabaseURL ?? Self.locateDatabaseURL()
        var openedDB: OpaquePointer?
        if let url = resolvedURL,
           sqlite3_open_v2(url.path, &openedDB, SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK {
            self.db = openedDB
        } else {
            self.db = nil
        }

        var loadedBooks: [VocabBookMeta] = []
        var loadedSummaries: [String: LexiconSummary] = [:]
        var loadedBookLemmas: [String: [String]] = [:]
        var totalMappings = 0

        if let db = self.db {
            // 1. Load 12 official syllabus wordbooks & phrasebooks
            let booksSQL = """
            SELECT id, stage, kind, title, subtitle, tag, level, paired_phrase_book_id
            FROM books
            ORDER BY sort_order ASC;
            """
            var bStmt: OpaquePointer?
            if sqlite3_prepare_v2(db, booksSQL, -1, &bStmt, nil) == SQLITE_OK {
                while sqlite3_step(bStmt) == SQLITE_ROW {
                    let id = Self.columnString(bStmt, 0)
                    let stageRaw = Self.columnString(bStmt, 1)
                    let kindRaw = Self.columnString(bStmt, 2)
                    let title = Self.columnString(bStmt, 3)
                    let subtitle = Self.columnString(bStmt, 4)
                    let tag = Self.columnString(bStmt, 5)
                    let level = Self.columnString(bStmt, 6)
                    let pairedRaw = Self.columnString(bStmt, 7)

                    let stage = VocabStage(rawValue: stageRaw) ?? .kaoyan
                    let kind = VocabBookKind(rawValue: kindRaw) ?? .word
                    loadedBooks.append(
                        VocabBookMeta(
                            id: id,
                            stage: stage,
                            kind: kind,
                            title: title,
                            subtitle: subtitle,
                            tag: tag,
                            level: level,
                            pairedPhraseBookId: pairedRaw.isEmpty ? nil : pairedRaw
                        )
                    )
                }
                sqlite3_finalize(bStmt)
            }

            // 2. Load lightweight summary index for all 12,142 headwords & phrases
            loadedSummaries.reserveCapacity(12_500)
            let sumSQL = """
            SELECT lemma, phonetic, brief_def, exam_note, etymology, corpus_freq
            FROM lexicon;
            """
            var sStmt: OpaquePointer?
            if sqlite3_prepare_v2(db, sumSQL, -1, &sStmt, nil) == SQLITE_OK {
                while sqlite3_step(sStmt) == SQLITE_ROW {
                    let lemma = Self.columnString(sStmt, 0).lowercased()
                    let phonetic = Self.columnString(sStmt, 1)
                    let briefDef = Self.columnString(sStmt, 2)
                    let examNote = Self.columnString(sStmt, 3)
                    let etymology = Self.columnString(sStmt, 4)
                    let freq = Int(sqlite3_column_int(sStmt, 5))
                    loadedSummaries[lemma] = LexiconSummary(
                        lemma: lemma,
                        phonetic: phonetic,
                        briefDefinition: briefDef,
                        examNote: examNote,
                        etymology: etymology,
                        corpusFreq: freq
                    )
                }
                sqlite3_finalize(sStmt)
            }

            // 3. Load ordered book -> lemma mappings (37,389 official syllabus entries)
            let bwSQL = "SELECT book_id, lemma FROM book_words ORDER BY book_id ASC, rank ASC;"
            var bwStmt: OpaquePointer?
            if sqlite3_prepare_v2(db, bwSQL, -1, &bwStmt, nil) == SQLITE_OK {
                while sqlite3_step(bwStmt) == SQLITE_ROW {
                    let bookId = Self.columnString(bwStmt, 0)
                    let lemma = Self.columnString(bwStmt, 1).lowercased()
                    loadedBookLemmas[bookId, default: []].append(lemma)
                    totalMappings += 1
                }
                sqlite3_finalize(bwStmt)
            }
        }

        self.books = loadedBooks
        self.summaries = loadedSummaries
        self.bookLemmas = loadedBookLemmas
        self.bookLemmaSets = loadedBookLemmas.mapValues { Set($0) }
        self.sortedAllLemmas = loadedSummaries.keys.sorted()
        self.totalBookWordCount = totalMappings
    }

    deinit {
        if let db {
            sqlite3_close(db)
        }
    }

    private static func locateDatabaseURL() -> URL? {
        let fm = FileManager.default
        let candidates: [URL?] = [
            Bundle.main.url(forResource: "syllabus_lexicon", withExtension: "sqlite", subdirectory: "SampleBundles"),
            Bundle.main.url(forResource: "syllabus_lexicon", withExtension: "sqlite"),
            URL(fileURLWithPath: fm.currentDirectoryPath)
                .appendingPathComponent("EnglishApp/Resources/SampleBundles/syllabus_lexicon.sqlite")
        ]
        return candidates.compactMap { $0 }.first(where: { fm.fileExists(atPath: $0.path) })
    }

    private static func columnString(_ stmt: OpaquePointer?, _ index: Int32) -> String {
        guard let cStr = sqlite3_column_text(stmt, index) else { return "" }
        return String(cString: cStr)
    }

    func lemmas(inBook bookId: String) -> [String] {
        bookLemmas[bookId] ?? []
    }

    func contains(bookId: String, lemma: String) -> Bool {
        bookLemmaSets[bookId]?.contains(lemma.lowercased()) ?? false
    }

    func summary(for rawLemma: String) -> LexiconSummary? {
        summaries[rawLemma.lowercased()]
    }

    func fullEntry(forLemma rawLemma: String) -> LexiconFullEntry? {
        let key = rawLemma.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !key.isEmpty else { return nil }

        lock.lock()
        if let cached = fullEntryCache[key] {
            lock.unlock()
            return cached
        }
        guard let db else {
            lock.unlock()
            return nil
        }

        let sql = """
        SELECT phonetic, brief_def, exam_note, etymology,
               derivatives_json, look_alikes_json, synonyms_json, collocations_json, examples_json, corpus_freq
        FROM lexicon
        WHERE lemma = ?
        LIMIT 1;
        """
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else {
            lock.unlock()
            return nil
        }

        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        _ = key.withCString { cStr in sqlite3_bind_text(stmt, 1, cStr, -1, transient) }

        var result: LexiconFullEntry?
        if sqlite3_step(stmt) == SQLITE_ROW {
            let phonetic = Self.columnString(stmt, 0)
            let briefDef = Self.columnString(stmt, 1)
            let examNote = Self.columnString(stmt, 2)
            let etymology = Self.columnString(stmt, 3)
            let derivJSON = Self.columnString(stmt, 4)
            let lookJSON = Self.columnString(stmt, 5)
            let synJSON = Self.columnString(stmt, 6)
            let colJSON = Self.columnString(stmt, 7)
            let exJSON = Self.columnString(stmt, 8)
            let freq = Int(sqlite3_column_int(stmt, 9))

            let derivs = (try? jsonDecoder.decode([VocabRelatedItem].self, from: Data(derivJSON.utf8))) ?? []
            let looks = (try? jsonDecoder.decode([VocabRelatedItem].self, from: Data(lookJSON.utf8))) ?? []
            let syns = (try? jsonDecoder.decode([VocabRelatedItem].self, from: Data(synJSON.utf8))) ?? []
            let cols = (try? jsonDecoder.decode([VocabRelatedItem].self, from: Data(colJSON.utf8))) ?? []
            let exs = (try? jsonDecoder.decode([VocabExampleItem].self, from: Data(exJSON.utf8))) ?? []

            let entry = LexiconFullEntry(
                lemma: key,
                phonetic: phonetic,
                briefDefinition: briefDef,
                examNote: examNote,
                etymology: etymology,
                derivatives: derivs,
                lookAlikes: looks,
                synonyms: syns,
                collocations: cols,
                examples: exs,
                corpusFreq: freq
            )
            if fullEntryCache.count >= 1024 {
                fullEntryCache.removeAll(keepingCapacity: true)
            }
            fullEntryCache[key] = entry
            result = entry
        }
        sqlite3_finalize(stmt)
        lock.unlock()
        return result
    }

    func hydrateVocabWord(
        bookId: String,
        lemma: String,
        progress: WordProgressRecord?,
        extraOccurrences: [WordOccurrence] = []
    ) -> VocabWord? {
        guard let full = fullEntry(forLemma: lemma) else { return nil }
        let rec = progress ?? WordProgressRecord()
        return VocabWord(
            bookId: bookId,
            lemma: full.lemma,
            phonetic: full.phonetic,
            briefDefinition: full.briefDefinition,
            examNote: full.examNote,
            etymology: full.etymology,
            derivatives: full.derivatives,
            lookAlikes: full.lookAlikes,
            synonyms: full.synonyms,
            collocations: full.collocations,
            examples: full.examples,
            isStarred: rec.isStarred,
            createdAt: rec.createdAt,
            nextReviewAt: rec.nextReviewAt,
            stability: rec.stability,
            difficulty: rec.difficulty,
            reviewCount: rec.reviewCount,
            occurrences: extraOccurrences
        )
    }

    /// Global search across all 12,142 syllabus headwords/phrases (fast summary scan + 7-dimension SQLite fallback)
    func searchLemmas(query rawQuery: String, inBook bookId: String? = nil, limit: Int = 40) -> [String] {
        let q = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return [] }

        let candidateList: [String]
        if let bookId {
            candidateList = bookLemmas[bookId] ?? []
        } else {
            candidateList = sortedAllLemmas
        }

        var exactHits: [String] = []
        var prefixHits: [String] = []
        var bodyHits: [String] = []
        var seen = Set<String>()

        for lemma in candidateList {
            if lemma == q {
                exactHits.append(lemma)
                seen.insert(lemma)
            } else if lemma.hasPrefix(q) {
                if prefixHits.count < limit {
                    prefixHits.append(lemma)
                    seen.insert(lemma)
                }
            } else if let sum = summaries[lemma],
                      lemma.contains(q)
                        || sum.briefDefinition.lowercased().contains(q)
                        || sum.etymology.lowercased().contains(q)
                        || sum.examNote.lowercased().contains(q) {
                if bodyHits.count < limit {
                    bodyHits.append(lemma)
                    seen.insert(lemma)
                }
            }
        }

        var combined = exactHits + prefixHits + bodyHits
        if combined.count < limit && q.count >= 2 {
            let remaining = limit - combined.count
            let deepMatches = querySevenDimensionJSON(substring: q, bookId: bookId, limit: remaining * 2)
            for m in deepMatches where !seen.contains(m) {
                seen.insert(m)
                combined.append(m)
                if combined.count >= limit { break }
            }
        }

        return Array(combined.prefix(limit))
    }

    private func querySevenDimensionJSON(substring: String, bookId: String?, limit: Int) -> [String] {
        lock.lock()
        defer { lock.unlock() }
        guard let db else { return [] }

        let pattern = "%\(substring)%"
        let sql: String
        if bookId != nil {
            sql = """
            SELECT l.lemma
            FROM book_words bw
            JOIN lexicon l ON bw.lemma = l.lemma
            WHERE bw.book_id = ?
              AND (l.derivatives_json LIKE ? OR l.synonyms_json LIKE ? OR l.look_alikes_json LIKE ? OR l.collocations_json LIKE ?)
            ORDER BY bw.rank ASC
            LIMIT ?;
            """
        } else {
            sql = """
            SELECT lemma
            FROM lexicon
            WHERE derivatives_json LIKE ? OR synonyms_json LIKE ? OR look_alikes_json LIKE ? OR collocations_json LIKE ?
            ORDER BY corpus_freq DESC
            LIMIT ?;
            """
        }

        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(stmt) }

        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        var idx: Int32 = 1
        if let bookId {
            _ = bookId.withCString { sqlite3_bind_text(stmt, idx, $0, -1, transient) }
            idx += 1
        }
        for _ in 0..<4 {
            _ = pattern.withCString { sqlite3_bind_text(stmt, idx, $0, -1, transient) }
            idx += 1
        }
        sqlite3_bind_int(stmt, idx, Int32(limit))

        var out: [String] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            let lemma = Self.columnString(stmt, 0).lowercased()
            if !lemma.isEmpty {
                out.append(lemma)
            }
        }
        return out
    }
}
