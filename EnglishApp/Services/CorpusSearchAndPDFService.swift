import Foundation
import SwiftUI
import NaturalLanguage
import SQLite3
import CoreGraphics
import CoreText
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif
#if canImport(CoreSpotlight)
import CoreSpotlight
#endif
#if canImport(AppIntents)
import AppIntents
#endif

private let SQLITE_TRANSIENT_V120 = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

// MARK: - 1. Item 15 & Item 9: Local SQLite FTS5 Full-Text Corpus Index & Global Spotlight Models

enum CorpusSpotlightScope: String, CaseIterable, Identifiable, Sendable {
    case all = "全部"
    case sentences = "真题原句"
    case questions = "题目设问"
    case paraphrases = "同义替换"
    case vocabulary = "考纲词库"

    var id: String { rawValue }
}

struct CorpusSpotlightHit: Identifiable, Hashable, Sendable {
    enum HitKind: String, Sendable {
        case sentence = "原句"
        case question = "题目"
        case paraphrase = "同义替换"
    }

    let id: String
    let docId: String
    let paragraphId: String?
    let sentenceId: String?
    let questionNumber: Int?
    let kind: HitKind
    let subjectBadge: String
    let paperBadge: String
    let primaryText: String
    let secondaryText: String
}

final class CorpusFTSIndexService: @unchecked Sendable {
    static let shared = CorpusFTSIndexService()

    private let queue = DispatchQueue(label: "com.anymoice.english.fts5.v150", qos: .utility)
    private let lock = NSLock()
    private let dbURL: URL
    private var indexedDocCount: Int = 0
    private var storedFingerprint: String = ""
    private var isIndexing: Bool = false

    init(customDatabaseURL: URL? = nil) {
        if let customDatabaseURL {
            self.dbURL = customDatabaseURL
        } else {
            let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            let folder = base.appendingPathComponent("English", isDirectory: true)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            self.dbURL = folder.appendingPathComponent("corpus_fts_v150.sqlite")
        }
        let meta = Self.readStoredMeta(at: dbURL)
        self.indexedDocCount = meta.docCount
        self.storedFingerprint = meta.fingerprint
    }

    var readyDocumentCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return indexedDocCount
    }

    var activeManifestFingerprint: String {
        lock.lock()
        defer { lock.unlock() }
        return storedFingerprint
    }

    private static func readStoredMeta(at url: URL) -> (docCount: Int, fingerprint: String) {
        guard FileManager.default.fileExists(atPath: url.path) else { return (0, "") }
        var db: OpaquePointer?
        guard sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK, let db else {
            if let db { sqlite3_close(db) }
            return (0, "")
        }
        defer { sqlite3_close(db) }
        var stmt: OpaquePointer?
        let sql = "SELECT key, val FROM index_meta;"
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return (0, "") }
        defer { sqlite3_finalize(stmt) }
        var count = 0
        var fp = ""
        while sqlite3_step(stmt) == SQLITE_ROW {
            let k = sqlite3_column_text(stmt, 0).map { String(cString: $0) } ?? ""
            let v = sqlite3_column_text(stmt, 1).map { String(cString: $0) } ?? ""
            if k == "doc_count" { count = Int(v) ?? 0 }
            else if k == "manifest_fingerprint" { fp = v }
        }
        return (count, fp)
    }

    /// Synchronously builds FTS5 index (used in CLI verification tests).
    func indexDocumentsSynchronously(_ documents: [ArticleDocument], fingerprint: String = "cli_sync") {
        guard !documents.isEmpty else { return }
        buildIndexOnCurrentThread(documents: documents, packURLs: nil, fingerprint: fingerprint)
    }

    /// Synchronously stream-indexes pack JSON URLs (used in CLI verification tests).
    func indexPackURLsSynchronously(packURLs: [URL], fingerprint: String = "cli_url_sync") {
        guard !packURLs.isEmpty else { return }
        buildIndexOnCurrentThread(documents: nil, packURLs: packURLs, fingerprint: fingerprint)
    }

    /// Streams all pack JSON URLs one-by-one into persistent FTS5 without hydrating all 5 subjects into RAM,
    /// skipping rebuild completely (`0ms`) when `manifest_fingerprint` already matches!
    func indexPackURLsInBackgroundIfNeeded(packURLs: [URL], fingerprint: String) {
        guard !packURLs.isEmpty, !fingerprint.isEmpty else { return }
        lock.lock()
        if isIndexing || (storedFingerprint == fingerprint && indexedDocCount > 0) {
            lock.unlock()
            return
        }
        isIndexing = true
        lock.unlock()

        let urlsCopy = packURLs
        queue.async { [weak self] in
            guard let self else { return }
            self.buildIndexOnCurrentThread(documents: nil, packURLs: urlsCopy, fingerprint: fingerprint)
            self.lock.lock()
            self.isIndexing = false
            self.lock.unlock()
        }
    }

    func indexDocumentsInBackgroundIfNeeded(_ documents: [ArticleDocument], fingerprint: String = "") {
        guard !documents.isEmpty else { return }
        lock.lock()
        if isIndexing
            || (!fingerprint.isEmpty && storedFingerprint == fingerprint && indexedDocCount > 0)
            || (fingerprint.isEmpty && indexedDocCount >= documents.count) {
            lock.unlock()
            return
        }
        isIndexing = true
        lock.unlock()

        let snapshot = documents
        queue.async { [weak self] in
            guard let self else { return }
            self.buildIndexOnCurrentThread(documents: snapshot, packURLs: nil, fingerprint: fingerprint)
            self.lock.lock()
            self.isIndexing = false
            self.lock.unlock()
        }
    }

    private func buildIndexOnCurrentThread(
        documents: [ArticleDocument]?,
        packURLs: [URL]?,
        fingerprint: String
    ) {
        var db: OpaquePointer?
        guard sqlite3_open(dbURL.path, &db) == SQLITE_OK, let db else {
            if let db { sqlite3_close(db) }
            return
        }
        defer { sqlite3_close(db) }

        sqlite3_exec(db, "PRAGMA journal_mode=WAL; PRAGMA synchronous=NORMAL;", nil, nil, nil)
        let schemaSQL = """
        CREATE TABLE IF NOT EXISTS index_meta (key TEXT PRIMARY KEY, val TEXT);
        DROP TABLE IF EXISTS corpus_fts;
        CREATE VIRTUAL TABLE corpus_fts USING fts5(
            doc_id UNINDEXED,
            para_id UNINDEXED,
            sent_id UNINDEXED,
            q_num UNINDEXED,
            kind UNINDEXED,
            subject_raw UNINDEXED,
            badge UNINDEXED,
            content,
            translation,
            tokenize = 'unicode61'
        );
        """
        guard sqlite3_exec(db, schemaSQL, nil, nil, nil) == SQLITE_OK else { return }

        sqlite3_exec(db, "BEGIN TRANSACTION;", nil, nil, nil)
        let insertSQL = "INSERT INTO corpus_fts (doc_id, para_id, sent_id, q_num, kind, subject_raw, badge, content, translation) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?);"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, insertSQL, -1, &stmt, nil) == SQLITE_OK, let stmt else {
            sqlite3_exec(db, "ROLLBACK;", nil, nil, nil)
            return
        }

        func insertRow(
            docId: String,
            paraId: String,
            sentId: String,
            qNum: Int,
            kind: String,
            subjRaw: String,
            badge: String,
            content: String,
            trans: String
        ) {
            sqlite3_reset(stmt)
            sqlite3_clear_bindings(stmt)
            sqlite3_bind_text(stmt, 1, docId, -1, SQLITE_TRANSIENT_V120)
            sqlite3_bind_text(stmt, 2, paraId, -1, SQLITE_TRANSIENT_V120)
            sqlite3_bind_text(stmt, 3, sentId, -1, SQLITE_TRANSIENT_V120)
            sqlite3_bind_int(stmt, 4, Int32(qNum))
            sqlite3_bind_text(stmt, 5, kind, -1, SQLITE_TRANSIENT_V120)
            sqlite3_bind_text(stmt, 6, subjRaw, -1, SQLITE_TRANSIENT_V120)
            sqlite3_bind_text(stmt, 7, badge, -1, SQLITE_TRANSIENT_V120)
            sqlite3_bind_text(stmt, 8, content, -1, SQLITE_TRANSIENT_V120)
            sqlite3_bind_text(stmt, 9, trans, -1, SQLITE_TRANSIENT_V120)
            _ = sqlite3_step(stmt)
        }

        func indexSingleDocument(_ doc: ArticleDocument) {
            let badge = "\(doc.displayYearOrBookLabel) \(doc.sourceType.badgeTitle) · \(doc.sectionName)"
            let subjRaw = doc.sourceType.rawValue
            for para in doc.paragraphs {
                for sent in para.sentences {
                    let clean = sent.text.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !clean.isEmpty else { continue }
                    insertRow(
                        docId: doc.id,
                        paraId: para.id,
                        sentId: sent.id,
                        qNum: 0,
                        kind: "sentence",
                        subjRaw: subjRaw,
                        badge: badge,
                        content: clean,
                        trans: para.translation
                    )
                }
            }
            for grp in doc.questionGroups {
                for q in grp.questions {
                    let optStr = (q.options ?? []).map { "\($0.key). \($0.splitBilingualParts.english)" }.joined(separator: " ")
                    let qText = "Q\(q.number) \(q.prompt) \(optStr)".replacingOccurrences(of: "\n", with: " ")
                    insertRow(
                        docId: doc.id,
                        paraId: "",
                        sentId: q.evidenceSentenceIds.first ?? "",
                        qNum: q.number,
                        kind: "question",
                        subjRaw: subjRaw,
                        badge: "\(badge) · Q\(q.number)",
                        content: qText,
                        trans: String(q.explanation.prefix(220))
                    )
                    for pair in q.paraphrases {
                        insertRow(
                            docId: doc.id,
                            paraId: "",
                            sentId: q.evidenceSentenceIds.first ?? "",
                            qNum: q.number,
                            kind: "paraphrase",
                            subjRaw: subjRaw,
                            badge: "\(badge) · Q\(q.number)",
                            content: "\(pair.questionPhrase) ↔ \(pair.passagePhrase)",
                            trans: String(q.explanation.prefix(160))
                        )
                    }
                }
            }
        }

        var totalIndexedDocs = 0
        var seenDocIds = Set<String>()

        if let documents {
            for doc in documents where !seenDocIds.contains(doc.id) {
                seenDocIds.insert(doc.id)
                indexSingleDocument(doc)
                totalIndexedDocs += 1
            }
        } else if let packURLs {
            let decoder = JSONDecoder()
            for url in packURLs {
                autoreleasepool {
                    guard let data = try? Data(contentsOf: url) else { return }
                    if let arr = try? decoder.decode([ArticleDocument].self, from: data) {
                        for d in arr where !seenDocIds.contains(d.id) {
                            seenDocIds.insert(d.id)
                            indexSingleDocument(d)
                            totalIndexedDocs += 1
                        }
                    } else if let single = try? decoder.decode(ArticleDocument.self, from: data),
                              !seenDocIds.contains(single.id) {
                        seenDocIds.insert(single.id)
                        indexSingleDocument(single)
                        totalIndexedDocs += 1
                    }
                }
            }
        }

        sqlite3_finalize(stmt)

        let safeFP = fingerprint.replacingOccurrences(of: "'", with: "")
        let metaSQL = """
        INSERT OR REPLACE INTO index_meta (key, val) VALUES ('doc_count', '\(totalIndexedDocs)');
        INSERT OR REPLACE INTO index_meta (key, val) VALUES ('manifest_fingerprint', '\(safeFP)');
        """
        sqlite3_exec(db, metaSQL, nil, nil, nil)
        sqlite3_exec(db, "COMMIT;", nil, nil, nil)

        lock.lock()
        indexedDocCount = totalIndexedDocs
        storedFingerprint = fingerprint
        lock.unlock()
    }

    /// Sub-2ms SQLite FTS5 inflection-aware concordance query — never forces 5-subject RAM hydration!
    func searchLemmaConcordance(lemma rawLemma: String, limit: Int = 8) -> [CorpusSpotlightHit]? {
        guard readyDocumentCount > 0, FileManager.default.fileExists(atPath: dbURL.path) else {
            return nil
        }
        let base = rawLemma
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "\"", with: "")
        guard base.count >= 2, base.allSatisfy({ $0.isASCII }) else {
            return nil
        }

        var db: OpaquePointer?
        guard sqlite3_open_v2(dbURL.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK, let db else {
            if let db { sqlite3_close(db) }
            return nil
        }
        defer { sqlite3_close(db) }

        let ftsExpr: String
        if base.contains(" ") {
            ftsExpr = "\"\(base)\""
        } else {
            var forms: [String] = [
                "\"\(base)\"", "\"\(base)s\"", "\"\(base)es\"",
                "\"\(base)ed\"", "\"\(base)ing\"", "\"\(base)er\"", "\"\(base)ers\""
            ]
            if base.hasSuffix("e") && base.count > 3 {
                let st = String(base.dropLast())
                forms.append("\"\(st)ed\"")
                forms.append("\"\(st)ing\"")
                forms.append("\"\(base)d\"")
                forms.append("\"\(base)r\"")
                forms.append("\"\(base)rs\"")
            } else if base.hasSuffix("y") && base.count > 3 {
                let st = String(base.dropLast())
                forms.append("\"\(st)ies\"")
                forms.append("\"\(st)ied\"")
            }
            ftsExpr = forms.joined(separator: " OR ")
        }

        let fetchLimit = min(160, limit * 5)
        let sql = "SELECT doc_id, para_id, sent_id, kind, subject_raw, badge, content, translation FROM corpus_fts WHERE corpus_fts MATCH ? LIMIT ?;"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return nil }
        defer { sqlite3_finalize(stmt) }
        sqlite3_bind_text(stmt, 1, ftsExpr, -1, SQLITE_TRANSIENT_V120)
        sqlite3_bind_int(stmt, 2, Int32(fetchLimit))

        var hits: [CorpusSpotlightHit] = []
        var idx = 0
        let stemCheck = String(base.prefix(max(2, base.count - 1)))
        while sqlite3_step(stmt) == SQLITE_ROW {
            let kindStr = sqlite3_column_text(stmt, 3).map { String(cString: $0) } ?? ""
            guard kindStr == "sentence" else { continue }
            let content = sqlite3_column_text(stmt, 6).map { String(cString: $0) } ?? ""
            guard content.lowercased().contains(stemCheck) else { continue }
            let docId = sqlite3_column_text(stmt, 0).map { String(cString: $0) } ?? ""
            let paraId = sqlite3_column_text(stmt, 1).map { String(cString: $0) } ?? ""
            let sentId = sqlite3_column_text(stmt, 2).map { String(cString: $0) } ?? ""
            let subjRaw = sqlite3_column_text(stmt, 4).map { String(cString: $0) } ?? ""
            let badge = sqlite3_column_text(stmt, 5).map { String(cString: $0) } ?? ""
            let trans = sqlite3_column_text(stmt, 7).map { String(cString: $0) } ?? ""
            idx += 1
            hits.append(
                CorpusSpotlightHit(
                    id: "\(docId)|fts_conc|\(sentId)|\(idx)",
                    docId: docId,
                    paragraphId: paraId.isEmpty ? nil : paraId,
                    sentenceId: sentId.isEmpty ? nil : sentId,
                    questionNumber: nil,
                    kind: .sentence,
                    subjectBadge: subjRaw,
                    paperBadge: badge,
                    primaryText: content,
                    secondaryText: trans
                )
            )
            if hits.count >= limit { break }
        }
        return hits
    }

    func search(
        query rawQuery: String,
        documents: [ArticleDocument],
        scope: CorpusSpotlightScope = .all,
        subjectFilter: DocumentSourceType? = nil,
        limit: Int = 36
    ) -> (hits: [CorpusSpotlightHit], usedFTS5: Bool, elapsedMs: Double) {
        let started = CFAbsoluteTimeGetCurrent()
        let trimmed = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else { return ([], false, 0) }

        if readyDocumentCount > 0, FileManager.default.fileExists(atPath: dbURL.path) {
            let ftsHits = querySQLiteFTS(
                query: trimmed,
                scope: scope,
                subjectFilter: subjectFilter,
                limit: limit
            )
            if !ftsHits.isEmpty || readyDocumentCount >= documents.count {
                let ms = (CFAbsoluteTimeGetCurrent() - started) * 1000.0
                return (ftsHits, true, ms)
            }
        }

        // Fallback immediate in-memory scan if background FTS5 build is still running
        let fallbackHits = fallbackInMemorySearch(
            query: trimmed,
            documents: documents,
            scope: scope,
            subjectFilter: subjectFilter,
            limit: limit
        )
        let ms = (CFAbsoluteTimeGetCurrent() - started) * 1000.0
        return (fallbackHits, false, ms)
    }

    private func querySQLiteFTS(
        query: String,
        scope: CorpusSpotlightScope,
        subjectFilter: DocumentSourceType?,
        limit: Int
    ) -> [CorpusSpotlightHit] {
        var db: OpaquePointer?
        guard sqlite3_open_v2(dbURL.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK, let db else {
            if let db { sqlite3_close(db) }
            return []
        }
        defer { sqlite3_close(db) }

        let asciiTokens = query
            .lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { $0.count >= 2 }
        let hasNonASCII = query.unicodeScalars.contains { !$0.isASCII }

        var stmt: OpaquePointer?
        let fetchLimit = min(200, limit * 4)

        if !asciiTokens.isEmpty && !hasNonASCII {
            let ftsExpr = asciiTokens.map { "\"\($0)\"*" }.joined(separator: " AND ")
            let sql = "SELECT doc_id, para_id, sent_id, q_num, kind, subject_raw, badge, content, translation FROM corpus_fts WHERE corpus_fts MATCH ? LIMIT ?;"
            guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return [] }
            sqlite3_bind_text(stmt, 1, ftsExpr, -1, SQLITE_TRANSIENT_V120)
            sqlite3_bind_int(stmt, 2, Int32(fetchLimit))
        } else {
            let likePat = "%\(query)%"
            let sql = "SELECT doc_id, para_id, sent_id, q_num, kind, subject_raw, badge, content, translation FROM corpus_fts WHERE content LIKE ? OR translation LIKE ? LIMIT ?;"
            guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return [] }
            sqlite3_bind_text(stmt, 1, likePat, -1, SQLITE_TRANSIENT_V120)
            sqlite3_bind_text(stmt, 2, likePat, -1, SQLITE_TRANSIENT_V120)
            sqlite3_bind_int(stmt, 3, Int32(fetchLimit))
        }
        guard let activeStmt = stmt else { return [] }
        defer { sqlite3_finalize(activeStmt) }

        var hits: [CorpusSpotlightHit] = []
        var idx = 0
        while sqlite3_step(activeStmt) == SQLITE_ROW {
            let docId = sqlite3_column_text(activeStmt, 0).map { String(cString: $0) } ?? ""
            let paraId = sqlite3_column_text(activeStmt, 1).map { String(cString: $0) } ?? ""
            let sentId = sqlite3_column_text(activeStmt, 2).map { String(cString: $0) } ?? ""
            let qNum = Int(sqlite3_column_int(activeStmt, 3))
            let kindStr = sqlite3_column_text(activeStmt, 4).map { String(cString: $0) } ?? "sentence"
            let subjRaw = sqlite3_column_text(activeStmt, 5).map { String(cString: $0) } ?? ""
            let badge = sqlite3_column_text(activeStmt, 6).map { String(cString: $0) } ?? ""
            let content = sqlite3_column_text(activeStmt, 7).map { String(cString: $0) } ?? ""
            let trans = sqlite3_column_text(activeStmt, 8).map { String(cString: $0) } ?? ""

            if let sf = subjectFilter, subjRaw != sf.rawValue { continue }
            let hitKind: CorpusSpotlightHit.HitKind
            switch kindStr {
            case "question":
                if scope != .all && scope != .questions { continue }
                hitKind = .question
            case "paraphrase":
                if scope != .all && scope != .paraphrases { continue }
                hitKind = .paraphrase
            default:
                if scope != .all && scope != .sentences { continue }
                hitKind = .sentence
            }

            idx += 1
            hits.append(
                CorpusSpotlightHit(
                    id: "\(docId)|\(kindStr)|\(qNum)|\(sentId)|\(idx)",
                    docId: docId,
                    paragraphId: paraId.isEmpty ? nil : paraId,
                    sentenceId: sentId.isEmpty ? nil : sentId,
                    questionNumber: qNum > 0 ? qNum : nil,
                    kind: hitKind,
                    subjectBadge: subjRaw,
                    paperBadge: badge,
                    primaryText: content,
                    secondaryText: trans
                )
            )
            if hits.count >= limit { break }
        }
        return hits
    }

    private func fallbackInMemorySearch(
        query: String,
        documents: [ArticleDocument],
        scope: CorpusSpotlightScope,
        subjectFilter: DocumentSourceType?,
        limit: Int
    ) -> [CorpusSpotlightHit] {
        let low = query.lowercased()
        var hits: [CorpusSpotlightHit] = []
        for doc in documents {
            if let sf = subjectFilter, doc.sourceType != sf { continue }
            let badge = "\(doc.displayYearOrBookLabel) \(doc.sourceType.badgeTitle) · \(doc.sectionName)"
            if scope == .all || scope == .sentences {
                for para in doc.paragraphs {
                    for sent in para.sentences {
                        if sent.text.lowercased().contains(low) || para.translation.lowercased().contains(low) {
                            hits.append(
                                CorpusSpotlightHit(
                                    id: "\(doc.id)|s|\(sent.id)",
                                    docId: doc.id,
                                    paragraphId: para.id,
                                    sentenceId: sent.id,
                                    questionNumber: nil,
                                    kind: .sentence,
                                    subjectBadge: doc.sourceType.rawValue,
                                    paperBadge: badge,
                                    primaryText: sent.text.replacingOccurrences(of: "\n", with: " "),
                                    secondaryText: para.translation
                                )
                            )
                            if hits.count >= limit { return hits }
                        }
                    }
                }
            }
            if scope == .all || scope == .questions || scope == .paraphrases {
                for grp in doc.questionGroups {
                    for q in grp.questions {
                        if (scope == .all || scope == .questions) && q.prompt.lowercased().contains(low) {
                            hits.append(
                                CorpusSpotlightHit(
                                    id: "\(doc.id)|q|\(q.number)",
                                    docId: doc.id,
                                    paragraphId: nil,
                                    sentenceId: q.evidenceSentenceIds.first,
                                    questionNumber: q.number,
                                    kind: .question,
                                    subjectBadge: doc.sourceType.rawValue,
                                    paperBadge: "\(badge) · Q\(q.number)",
                                    primaryText: "Q\(q.number). \(q.prompt)",
                                    secondaryText: String(q.explanation.prefix(160))
                                )
                            )
                            if hits.count >= limit { return hits }
                        }
                        if scope == .all || scope == .paraphrases {
                            for (pIdx, pair) in q.paraphrases.enumerated() {
                                if pair.questionPhrase.lowercased().contains(low) || pair.passagePhrase.lowercased().contains(low) {
                                    hits.append(
                                        CorpusSpotlightHit(
                                            id: "\(doc.id)|p|\(q.number)_\(pIdx)",
                                            docId: doc.id,
                                            paragraphId: nil,
                                            sentenceId: q.evidenceSentenceIds.first,
                                            questionNumber: q.number,
                                            kind: .paraphrase,
                                            subjectBadge: doc.sourceType.rawValue,
                                            paperBadge: "\(badge) · Q\(q.number)",
                                            primaryText: "\(pair.questionPhrase) ↔ \(pair.passagePhrase)",
                                            secondaryText: String(q.explanation.prefix(140))
                                        )
                                    )
                                    if hits.count >= limit { return hits }
                                }
                            }
                        }
                    }
                }
            }
        }
        return hits
    }
}

// MARK: - 2. Item 4: Cross-Corpus Paraphrase Hub ("真题同义替换总库") & Dual-Highlight Evidence Connector

struct CorpusParaphraseEntry: Identifiable, Hashable, Sendable {
    let id: String
    let questionPhrase: String
    let passagePhrase: String
    let chineseNuance: String
    let sourceBadge: String
    let subjectType: DocumentSourceType?
    let documentId: String?
    let questionNumber: Int?
}

enum ParaphraseHubService {
    private static let stopWords: Set<String> = [
        "the", "and", "that", "this", "with", "from", "have", "been", "were", "they",
        "their", "what", "when", "where", "which", "into", "more", "than", "some", "such",
        "only", "also", "very", "most", "many", "much", "over", "under", "about", "after"
    ]

    static let curatedCoreEntries: [CorpusParaphraseEntry] = [
        CorpusParaphraseEntry(id: "core_p01", questionPhrase: "curb / mitigate / alleviate", passagePhrase: "stem the tide of / cushion the impact of", chineseNuance: "遏制；缓解负面冲击（剑雅阅读与考研 Text 3 高频）", sourceBadge: "剑雅 & 考研核心同义组", subjectType: .ielts, documentId: nil, questionNumber: nil),
        CorpusParaphraseEntry(id: "core_p02", questionPhrase: "jeopardize / undermine / impair", passagePhrase: "take a heavy toll on / pose a threat to", chineseNuance: "危及；削弱；造成严重损害", sourceBadge: "剑雅 & 考研核心同义组", subjectType: .kaoyan, documentId: nil, questionNumber: nil),
        CorpusParaphraseEntry(id: "core_p03", questionPhrase: "unprecedented / novel", passagePhrase: "never seen before / break new ground", chineseNuance: "前所未有的；开创性的", sourceBadge: "剑雅阅读 TRUE/FALSE 必考", subjectType: .ielts, documentId: nil, questionNumber: nil),
        CorpusParaphraseEntry(id: "core_p04", questionPhrase: "skeptical / dubious / unconvinced", passagePhrase: "cast doubt on / call into question", chineseNuance: "持怀疑态度；对……提出质疑（态度题核心）", sourceBadge: "考研阅读作者态度高频", subjectType: .kaoyan, documentId: nil, questionNumber: nil),
        CorpusParaphraseEntry(id: "core_p05", questionPhrase: "indispensable / vital / crucial", passagePhrase: "play a pivotal role in / cannot do without", chineseNuance: "不可或缺的；至关重要的", sourceBadge: "四六级 & 剑雅高频替换", subjectType: .cet6, documentId: nil, questionNumber: nil),
        CorpusParaphraseEntry(id: "core_p06", questionPhrase: "dwindle / shrink / diminish", passagePhrase: "on the wane / experience a sharp decline", chineseNuance: "逐渐减少；萎缩；衰退", sourceBadge: "剑雅图表与学术阅读高频", subjectType: .ielts, documentId: nil, questionNumber: nil),
        CorpusParaphraseEntry(id: "core_p07", questionPhrase: "foster / cultivate / nurture", passagePhrase: "lay a solid foundation for / spur the growth of", chineseNuance: "培育；促进；激发增长", sourceBadge: "四六级仔细阅读高频", subjectType: .cet6, documentId: nil, questionNumber: nil),
        CorpusParaphraseEntry(id: "core_p08", questionPhrase: "obsolete / outdated / archaic", passagePhrase: "lag behind the times / phased out", chineseNuance: "过时的；被淘汰的", sourceBadge: "剑雅科技史阅读高频", subjectType: .ielts, documentId: nil, questionNumber: nil),
        CorpusParaphraseEntry(id: "core_p09", questionPhrase: "attribute A to B", passagePhrase: "A stems from B / B accounts for A", chineseNuance: "把 A 归因于 B（因果倒置陷阱常客）", sourceBadge: "考研 & 剑雅因果定位核心", subjectType: .kaoyan, documentId: nil, questionNumber: nil),
        CorpusParaphraseEntry(id: "core_p10", questionPhrase: "resemble / mirror / echo", passagePhrase: "bear a striking similarity to / in line with", chineseNuance: "与……高度相似；呼应", sourceBadge: "剑雅配对题高频替换", subjectType: .ielts, documentId: nil, questionNumber: nil),
        CorpusParaphraseEntry(id: "core_p11", questionPhrase: "hamper / hinder / impede", passagePhrase: "stand in the way of / act as a bottleneck", chineseNuance: "阻碍；成为……的瓶颈", sourceBadge: "四六级 & 考研高频替换", subjectType: .cet4, documentId: nil, questionNumber: nil),
        CorpusParaphraseEntry(id: "core_p12", questionPhrase: "scrutinize / examine closely", passagePhrase: "put under the microscope / probe into", chineseNuance: "审视；深入调查核查", sourceBadge: "考研经管法学外刊高频", subjectType: .kaoyan, documentId: nil, questionNumber: nil),
        CorpusParaphraseEntry(id: "core_p13", questionPhrase: "proliferate / surge / soar", passagePhrase: "mushroom across / witness an explosive rise", chineseNuance: "激增；迅速蔓延扩散", sourceBadge: "剑雅 & 六级阅读高频", subjectType: .cet6, documentId: nil, questionNumber: nil),
        CorpusParaphraseEntry(id: "core_p14", questionPhrase: "vulnerable / susceptible to", passagePhrase: "at the mercy of / easily affected by", chineseNuance: "易受……侵害的；脆弱的", sourceBadge: "剑雅生态医学篇高频", subjectType: .ielts, documentId: nil, questionNumber: nil),
        CorpusParaphraseEntry(id: "core_p15", questionPhrase: "mandatory / compulsory", passagePhrase: "required by law / obliged to comply", chineseNuance: "强制性的；法定义务的（听力填空与判断高频）", sourceBadge: "剑雅听力 Part 2/3 必考", subjectType: .ielts, documentId: nil, questionNumber: nil),
        CorpusParaphraseEntry(id: "core_p16", questionPhrase: "consensus / unanimous agreement", passagePhrase: "broadly see eye to eye / shared understanding", chineseNuance: "共识；一致认同", sourceBadge: "考研 & 六级观点配对高频", subjectType: .kaoyan2, documentId: nil, questionNumber: nil)
    ]

    static func aggregateEntries(from documents: [ArticleDocument], limit: Int = 320) -> [CorpusParaphraseEntry] {
        var list: [CorpusParaphraseEntry] = curatedCoreEntries
        var seen = Set(list.map { "\($0.questionPhrase.lowercased())|\($0.passagePhrase.lowercased())" })

        for doc in documents {
            let badge = "\(doc.displayYearOrBookLabel) \(doc.sourceType.badgeTitle) · \(doc.sectionName)"
            for grp in doc.questionGroups {
                for q in grp.questions {
                    for (idx, pair) in q.paraphrases.enumerated() {
                        let qClean = pair.questionPhrase.trimmingCharacters(in: .whitespacesAndNewlines)
                        let pClean = pair.passagePhrase.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard qClean.count >= 3, pClean.count >= 3 else { continue }
                        let key = "\(qClean.lowercased())|\(pClean.lowercased())"
                        guard !seen.contains(key) else { continue }
                        seen.insert(key)
                        let shortExp = q.explanation
                            .replacingOccurrences(of: "\n", with: " ")
                            .trimmingCharacters(in: .whitespacesAndNewlines)
                        list.append(
                            CorpusParaphraseEntry(
                                id: "\(doc.id)_q\(q.number)_p\(idx)",
                                questionPhrase: qClean,
                                passagePhrase: pClean,
                                chineseNuance: String(shortExp.prefix(96)),
                                sourceBadge: "\(badge) · Q\(q.number)",
                                subjectType: doc.sourceType,
                                documentId: doc.id,
                                questionNumber: q.number
                            )
                        )
                        if list.count >= limit { return list }
                    }
                }
            }
        }
        return list
    }

    /// Returns lowercase content stems from active question's `passagePhrase` so the reader can underline exact paraphrase evidence words!
    static func activeParaphrasePassageWords(for question: QuestionItem?) -> Set<String> {
        guard let question, !question.paraphrases.isEmpty else { return [] }
        var set = Set<String>()
        for pair in question.paraphrases {
            let words = pair.passagePhrase
                .lowercased()
                .components(separatedBy: CharacterSet.letters.inverted)
                .filter { $0.count >= 4 && !stopWords.contains($0) }
            for w in words {
                set.insert(w)
            }
        }
        return set
    }
}

// MARK: - 3. Item 7: Visual Long-Sentence Clause Hierarchy Decomposer ("长难句主干与修饰层可视化拆解")

enum ClauseRoleKind: String, Sendable {
    case mainCore = "主干核心"
    case relativeClause = "定语从句"
    case adverbialClause = "状语从句"
    case nounClause = "名词/同位从句"
    case participlePhrase = "分词/非谓语"
    case parenthetical = "插入/破折解释"
}

struct ClauseSegment: Identifiable, Hashable, Sendable {
    let id: String
    let role: ClauseRoleKind
    let text: String
    let indentLevel: Int
    let tip: String
}

enum SentenceClauseDecomposer {
    static func decompose(_ rawSentence: String) -> [ClauseSegment] {
        let cleaned = rawSentence
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return [] }

        // 1. Extract parenthetical em-dash blocks first (`— ... —`) and split around clause connectors
        let splitPattern = "(?i)(?=—[^—]{6,140}—)|(?=,\\s*(?:which|who|whom|whose|where|when|while|whereas|although|though|albeit|meaning|suggesting|indicating|making|allowing|leading|resulting|compared|based|given|accompanied)\\b)|(?=\\b(?:in|on|at|by|through|for|with|from|of|to)\\s+which\\b)|(?=\\bthe\\s+(?:fact|idea|notion|claim|view|belief|argument|assumption|evidence)\\s+that\\b)|(?<=^|\\b)(?=(?:Although|Though|While|Whereas|Because|Since|Unless|If|Once|Even\\s+though|Provided\\s+that)\\s+[A-Za-z])"

        var chunks: [String] = []
        if let regex = try? NSRegularExpression(pattern: splitPattern) {
            let ns = cleaned as NSString
            let matches = regex.matches(in: cleaned, range: NSRange(location: 0, length: ns.length))
            var lastIdx = 0
            for m in matches {
                let loc = m.range.location
                if loc > lastIdx {
                    let piece = ns.substring(with: NSRange(location: lastIdx, length: loc - lastIdx))
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    if !piece.isEmpty { chunks.append(piece) }
                    lastIdx = loc
                }
            }
            if lastIdx < ns.length {
                let tail = ns.substring(from: lastIdx).trimmingCharacters(in: .whitespacesAndNewlines)
                if !tail.isEmpty { chunks.append(tail) }
            }
        } else {
            chunks = [cleaned]
        }

        // Further split leading adverbial clause at its comma so the main trunk stands out clearly
        var refined: [String] = []
        for chunk in chunks {
            if chunk.range(of: "^(?i)(?:although|though|while|whereas|because|since|if|unless|once|even\\s+though)\\b", options: .regularExpression) != nil,
               let commaIdx = chunk.firstIndex(of: ",") {
                let nextIdx = chunk.index(after: commaIdx)
                let head = String(chunk[..<nextIdx]).trimmingCharacters(in: .whitespaces)
                let rest = String(chunk[nextIdx...]).trimmingCharacters(in: .whitespaces)
                if head.split(separator: " ").count >= 3 && rest.split(separator: " ").count >= 4 {
                    refined.append(head)
                    refined.append(rest)
                    continue
                }
            }
            refined.append(chunk)
        }

        if refined.isEmpty { refined = [cleaned] }

        var segments: [ClauseSegment] = []
        var hasAssignedMain = false

        for (idx, piece) in refined.enumerated() {
            let trimmed = piece.trimmingCharacters(in: CharacterSet(charactersIn: " "))
            guard !trimmed.isEmpty else { continue }
            let lower = trimmed.lowercased()
            let hasVerb = containsLexicalVerb(in: trimmed)

            let role: ClauseRoleKind
            let indent: Int
            let tip: String

            if trimmed.hasPrefix("—") || trimmed.hasPrefix("--") {
                role = .parenthetical
                indent = 1
                tip = "破折号补充说明/同位解释，初读找主干时可先跳读"
            } else if lower.range(of: "^,?\\s*(?:(?:in|on|at|by|through|for|with|from|of|to)\\s+)?(?:which|who|whom|whose|where|when)\\b", options: .regularExpression) != nil {
                role = .relativeClause
                indent = 1
                tip = "定语从句：回指并修饰紧邻的先行名词概念"
            } else if lower.range(of: "^the\\s+(?:fact|idea|notion|claim|view|belief|argument|assumption|evidence)\\s+that\\b", options: .regularExpression) != nil {
                role = .nounClause
                indent = 1
                tip = "同位语从句：具体展开说明抽象名词的核心内容"
            } else if lower.range(of: "^,?\\s*(?:although|though|while|whereas|because|since|if|unless|once|albeit|even\\s+though|provided\\s+that)\\b", options: .regularExpression) != nil {
                role = .adverbialClause
                indent = 1
                tip = "状语从句：交代让步、对比、原因或条件逻辑前提"
            } else if lower.range(of: "^,\\s*(?:[a-z]+ing|compared|based|given|accompanied)\\b", options: .regularExpression) != nil {
                role = .participlePhrase
                indent = 1
                tip = "非谓语分词结构：表示伴随结果、主动补充或背景条件"
            } else if !hasAssignedMain && hasVerb {
                role = .mainCore
                indent = 0
                tip = "全句主干（主谓宾/主系表核心立意所在）"
                hasAssignedMain = true
            } else {
                role = hasAssignedMain ? .nounClause : .mainCore
                indent = hasAssignedMain ? 1 : 0
                tip = hasAssignedMain ? "后置宾语从句或并列推进分句" : "句子核心主干"
                hasAssignedMain = true
            }

            segments.append(
                ClauseSegment(
                    id: "seg_\(idx)",
                    role: role,
                    text: trimmed,
                    indentLevel: indent,
                    tip: tip
                )
            )
        }
        return segments
    }

    private static func containsLexicalVerb(in text: String) -> Bool {
        let tagger = NLTagger(tagSchemes: [.lexicalClass])
        tagger.string = text
        var foundVerb = false
        tagger.enumerateTags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .lexicalClass, options: [.omitWhitespace, .omitPunctuation]) { tag, _ in
            if tag == .verb {
                foundVerb = true
                return false
            }
            return true
        }
        return foundVerb
    }
}

// MARK: - 4. Item 8: High-Scoring Writing Sentence Imitation & Template Vault ("范文句式仿写与万能语料夹")

enum WritingTemplateCategory: String, CaseIterable, Identifiable, Sendable {
    case all = "全部"
    case opening = "图表与漫画开篇"
    case trend = "数据与趋势对比"
    case concession = "让步与辩证转折"
    case causality = "深层归因分析"
    case solution = "对策与结尾升华"

    var id: String { rawValue }
}

struct WritingSentenceTemplate: Identifiable, Hashable, Sendable {
    let id: String
    let category: WritingTemplateCategory
    let examScope: String
    let title: String
    let chinesePrompt: String
    let englishSkeleton: String
    let modelExample: String
    let targetKeywords: [String]
}

enum WritingTemplateVaultService {
    static let templates: [WritingSentenceTemplate] = [
        WritingSentenceTemplate(
            id: "wt_open_01",
            category: .opening,
            examScope: "考研英一图画 · 首段破题",
            title: "漫画象征寓意定格句",
            chinesePrompt: "如图所示，一幅耐人寻味且极具象征意义的画面映入眼帘：年轻人在多元选择面前驻足深思。",
            englishSkeleton: "As is vividly depicted in the cartoon, a thought-provoking and symbolic scene catches our eye: [画面主体动作].",
            modelExample: "As is vividly depicted in the cartoon, a thought-provoking and symbolic scene catches our eye: a graduate pauses reflectively before two diverging career paths.",
            targetKeywords: ["vividly depicted", "thought-provoking", "catches our eye"]
        ),
        WritingSentenceTemplate(
            id: "wt_open_02",
            category: .opening,
            examScope: "雅思 Task 1 / 考研英二图表",
            title: "动态图表总体态势总括句",
            chinesePrompt: "该折线图清晰勾勒了过去二十年间可再生能源消费占比显著上升而传统煤炭稳步回落的总体趋势。",
            englishSkeleton: "The line graph clearly illustrates an overarching trend in which [指标 A] witnessed a pronounced surge, whereas [指标 B] experienced a steady decline over the two-decade period.",
            modelExample: "The line graph clearly illustrates an overarching trend in which renewable energy consumption witnessed a pronounced surge, whereas coal reliance experienced a steady decline over the two-decade period.",
            targetKeywords: ["overarching trend", "pronounced surge", "whereas", "steady decline"]
        ),
        WritingSentenceTemplate(
            id: "wt_open_03",
            category: .opening,
            examScope: "雅思 Task 2 / 四六级议论文",
            title: "时代背景引入争议焦点句",
            chinesePrompt: "随着生成式人工智能融入高等教育，其究竟是赋能独立思考还是削弱学术严谨性引发了广泛争论。",
            englishSkeleton: "With [社会变革] increasingly integrated into [领域], heated debate has arisen over whether it empowers [积极面] or erodes [消极面].",
            modelExample: "With generative artificial intelligence increasingly integrated into higher education, heated debate has arisen over whether it empowers independent inquiry or erodes academic rigor.",
            targetKeywords: ["increasingly integrated", "heated debate", "whether", "empowers", "erodes"]
        ),
        WritingSentenceTemplate(
            id: "wt_trend_01",
            category: .trend,
            examScope: "雅思 Task 1 / 考研英二",
            title: "倍数反超与份额占比定语结构",
            chinesePrompt: "到 2025 年，移动端阅读时长已飙升至日均 98 分钟，几乎是纸质阅读时长（34 分钟）的三倍。",
            englishSkeleton: "By [年份], [指标 A] had soared to [数值 A], nearly triple the figure recorded for [指标 B] ([数值 B]).",
            modelExample: "By 2025, daily mobile reading time had soared to 98 minutes, nearly triple the figure recorded for printed books (34 minutes).",
            targetKeywords: ["had soared to", "triple the figure", "recorded for"]
        ),
        WritingSentenceTemplate(
            id: "wt_trend_02",
            category: .trend,
            examScope: "雅思 Task 1 静态饼图/表格",
            title: "首位主导与末位微弱对比句",
            chinesePrompt: "住房开支占据了家庭预算的最大份额（38%），相比之下文化娱乐仅占微不足道的 6%。",
            englishSkeleton: "[最大项] accounted for the lion's share of [总体] at [比例 A], in stark contrast to [最小项], which represented a mere [比例 B].",
            modelExample: "Housing expenditure accounted for the lion's share of household budgets at 38%, in stark contrast to recreation, which represented a mere 6%.",
            targetKeywords: ["accounted for", "lion's share", "in stark contrast", "represented a mere"]
        ),
        WritingSentenceTemplate(
            id: "wt_conc_01",
            category: .concession,
            examScope: "雅思 Task 2 / 考研大作文 · 二段思辨",
            title: "诚然让步 + 核心反驳升格句",
            chinesePrompt: "诚然短期便利极具吸引力，但若忽视长期生态代价，无异于竭泽而渔。",
            englishSkeleton: "Granted that [短期优势] holds undeniable appeal, overlooking [长期代价] would amount to sacrificing sustainable prosperity for fleeting gains.",
            modelExample: "Granted that short-term convenience holds undeniable appeal, overlooking long-term ecological costs would amount to sacrificing sustainable prosperity for fleeting gains.",
            targetKeywords: ["granted that", "undeniable appeal", "overlooking", "amount to"]
        ),
        WritingSentenceTemplate(
            id: "wt_conc_02",
            category: .concession,
            examScope: "四六级 / 雅思 Task 2",
            title: "并非全盘否定而是重在平衡句",
            chinesePrompt: "关键不在于彻底摒弃数字工具，而在于划定审慎的边界以防止注意力碎片化。",
            englishSkeleton: "The crux of the issue lies not in abandoning [事物] altogether, but in establishing prudent boundaries to prevent [负面后果].",
            modelExample: "The crux of the issue lies not in abandoning digital tools altogether, but in establishing prudent boundaries to prevent cognitive fragmentation.",
            targetKeywords: ["crux of the issue", "lies not in", "but in", "prudent boundaries"]
        ),
        WritingSentenceTemplate(
            id: "wt_cause_01",
            category: .causality,
            examScope: "考研英一/英二 · 原因剖析段",
            title: "多维合力驱动归因句",
            chinesePrompt: "这一现象的兴起绝非偶然，而是政策扶持、消费观念升级与数字基础设施成熟共同作用的结果。",
            englishSkeleton: "Far from being accidental, the rise of this phenomenon stems from the combined force of [因素 A], [因素 B], and [因素 C].",
            modelExample: "Far from being accidental, the rise of this phenomenon stems from the combined force of supportive policies, evolving consumer mindsets, and mature digital infrastructure.",
            targetKeywords: ["far from being", "stems from", "combined force"]
        ),
        WritingSentenceTemplate(
            id: "wt_cause_02",
            category: .causality,
            examScope: "雅思 Task 2 社会类高频",
            title: "连锁反应与深层诱因句",
            chinesePrompt: "高强度的职场竞争加上高昂的育儿成本，在很大程度上解释了为何众多都市青年推迟婚育。",
            englishSkeleton: "Intense workplace competition, coupled with [叠加因素], largely accounts for why [群体行为结果].",
            modelExample: "Intense workplace competition, coupled with escalating childcare expenses, largely accounts for why many urban young adults postpone parenthood.",
            targetKeywords: ["coupled with", "largely accounts for"]
        ),
        WritingSentenceTemplate(
            id: "wt_sol_01",
            category: .solution,
            examScope: "考研 / 四六级 / 雅思 · 结尾对策",
            title: "唯有协同施策方能破局（倒装升华句）",
            chinesePrompt: "唯有将制度监管与公众自律有机结合，我们才能真正将技术红利转化为持久的社会福祉。",
            englishSkeleton: "Only by combining [硬性举措] with [软性意识] can we genuinely translate [潜能/红利] into enduring social well-being.",
            modelExample: "Only by combining institutional oversight with public self-discipline can we genuinely translate technological dividends into enduring social well-being.",
            targetKeywords: ["only by combining", "can we", "translate", "enduring"]
        ),
        WritingSentenceTemplate(
            id: "wt_sol_02",
            category: .solution,
            examScope: "考研 Part A 建议信 / 公务信函",
            title: "礼貌得体建议与致谢收束句",
            chinesePrompt: "倘若您能审慎考量上述改进建议，我将不胜感激，并期待早日收到您的回复。",
            englishSkeleton: "I would deeply appreciate it if you could take these constructive proposals into due consideration, and I look forward to your favorable reply at your earliest convenience.",
            modelExample: "I would deeply appreciate it if you could take these constructive proposals into due consideration, and I look forward to your favorable reply at your earliest convenience.",
            targetKeywords: ["appreciate it if", "into due consideration", "earliest convenience"]
        ),
        WritingSentenceTemplate(
            id: "wt_sol_03",
            category: .solution,
            examScope: "四六级传统文化与青年担当",
            title: "守正创新文化传承收尾句",
            chinesePrompt: "归根结底，青年一代既应扎根优秀传统文化沃土，又应以开放视野在创新中赋予其时代生命力。",
            englishSkeleton: "Ultimately, the younger generation is expected to stay rooted in traditional cultural heritage while breathing fresh vitality into it through creative innovation.",
            modelExample: "Ultimately, the younger generation is expected to stay rooted in traditional cultural heritage while breathing fresh vitality into it through creative innovation.",
            targetKeywords: ["stay rooted in", "breathing fresh vitality", "creative innovation"]
        )
    ]

    static func evaluateImitation(userText: String, template: WritingSentenceTemplate) -> (matched: [String], missed: [String], scorePercentage: Int) {
        let low = userText.lowercased()
        var matched: [String] = []
        var missed: [String] = []
        for kw in template.targetKeywords {
            if low.contains(kw.lowercased()) {
                matched.append(kw)
            } else {
                missed.append(kw)
            }
        }
        let total = max(1, template.targetKeywords.count)
        let pct = Int((Double(matched.count) / Double(total) * 100.0).rounded())
        return (matched, missed, pct)
    }
}

// MARK: - 5. Item 11: Cross-Platform CoreGraphics + CoreText Vector A4 Printable PDF Exporter

enum PrintablePDFKind: String, CaseIterable, Identifiable, Sendable {
    case vocabDictation = "生词默写自测单"
    case cleanWrongPaper = "无痕错题重刷卷"
    case sentenceParaphraseHandout = "长难句与同义替换讲义"

    var id: String { rawValue }
}

enum PrintablePDFExportService {
    private static let a4Width: CGFloat = 595.28
    private static let a4Height: CGFloat = 841.89
    private static let marginX: CGFloat = 44.0
    private static let marginTop: CGFloat = 52.0
    private static let marginBottom: CGFloat = 46.0

    #if os(iOS)
    private typealias PlatformFont = UIFont
    private typealias PlatformColor = UIColor
    #else
    private typealias PlatformFont = NSFont
    private typealias PlatformColor = NSColor
    #endif

    private static func makeFont(size: CGFloat, bold: Bool) -> PlatformFont {
        #if os(iOS)
        return UIFont.systemFont(ofSize: size, weight: bold ? .bold : .regular)
        #else
        return NSFont.systemFont(ofSize: size, weight: bold ? .bold : .regular)
        #endif
    }

    private static func makeColor(r: CGFloat, g: CGFloat, b: CGFloat) -> PlatformColor {
        #if os(iOS)
        return UIColor(red: r, green: g, blue: b, alpha: 1.0)
        #else
        return NSColor(calibratedRed: r, green: g, blue: b, alpha: 1.0)
        #endif
    }

    private struct PDFBlock {
        let attributed: NSAttributedString
        let spacingAfter: CGFloat
        let forcePageBreakBefore: Bool
    }

    private static func attr(
        _ text: String,
        size: CGFloat,
        bold: Bool = false,
        color: PlatformColor,
        lineSpacing: CGFloat = 3.5
    ) -> NSAttributedString {
        let pStyle = NSMutableParagraphStyle()
        pStyle.lineSpacing = lineSpacing
        pStyle.lineBreakMode = .byWordWrapping
        return NSAttributedString(
            string: text,
            attributes: [
                .font: makeFont(size: size, bold: bold),
                .foregroundColor: color,
                .paragraphStyle: pStyle
            ]
        )
    }

    private static func renderA4PDF(
        title: String,
        subtitle: String,
        blocks: [PDFBlock],
        outputURL: URL
    ) throws {
        var mediaBox = CGRect(x: 0, y: 0, width: a4Width, height: a4Height)
        guard let ctx = CGContext(outputURL as CFURL, mediaBox: &mediaBox, nil) else {
            throw NSError(domain: "PrintablePDFExportService", code: -1, userInfo: [NSLocalizedDescriptionKey: "无法创建 PDF 绘图上下文"])
        }

        let inkColor = makeColor(r: 0.09, g: 0.09, b: 0.10)
        let mutedColor = makeColor(r: 0.42, g: 0.42, b: 0.45)
        let brownColor = makeColor(r: 0.659, g: 0.365, b: 0.259)
        let contentWidth = a4Width - marginX * 2

        var pageNumber = 0
        var cursorY: CGFloat = 0 // Distance from bottom in CoreGraphics coordinates

        func beginNewPage(isFirstPage: Bool) {
            if pageNumber > 0 {
                ctx.endPDFPage()
            }
            pageNumber += 1
            ctx.beginPDFPage(nil)
            ctx.textMatrix = .identity

            // Top running header & terracotta hairline
            let headerStr = attr("English v\(AppVersion.current) · \(title)", size: 9.0, bold: true, color: mutedColor, lineSpacing: 1)
            drawAttributedBlock(headerStr, in: ctx, x: marginX, topY: a4Height - 26, width: contentWidth - 70, maxHeight: 16)

            let pageBadge = attr("Page \(pageNumber)", size: 9.0, bold: false, color: mutedColor, lineSpacing: 1)
            drawAttributedBlock(pageBadge, in: ctx, x: a4Width - marginX - 54, topY: a4Height - 26, width: 54, maxHeight: 16)

            ctx.saveGState()
            ctx.setStrokeColor(red: 0.659, green: 0.365, blue: 0.259, alpha: 0.65)
            ctx.setLineWidth(0.7)
            ctx.move(to: CGPoint(x: marginX, y: a4Height - 42))
            ctx.addLine(to: CGPoint(x: a4Width - marginX, y: a4Height - 42))
            ctx.strokePath()
            ctx.restoreGState()

            cursorY = a4Height - marginTop - 4

            if isFirstPage {
                let titleAttr = attr(title, size: 17.5, bold: true, color: inkColor, lineSpacing: 3)
                let tH = measureHeight(of: titleAttr, width: contentWidth)
                drawAttributedBlock(titleAttr, in: ctx, x: marginX, topY: cursorY, width: contentWidth, maxHeight: tH + 6)
                cursorY -= (tH + 5)

                let subAttr = attr(subtitle, size: 10.0, bold: false, color: brownColor, lineSpacing: 2.5)
                let sH = measureHeight(of: subAttr, width: contentWidth)
                drawAttributedBlock(subAttr, in: ctx, x: marginX, topY: cursorY, width: contentWidth, maxHeight: sH + 4)
                cursorY -= (sH + 14)
            }
        }

        beginNewPage(isFirstPage: true)

        for block in blocks {
            if block.forcePageBreakBefore && cursorY < a4Height - marginTop - 40 {
                beginNewPage(isFirstPage: false)
            }
            let blockHeight = measureHeight(of: block.attributed, width: contentWidth)
            if cursorY - blockHeight < marginBottom {
                beginNewPage(isFirstPage: false)
            }
            drawAttributedBlock(
                block.attributed,
                in: ctx,
                x: marginX,
                topY: cursorY,
                width: contentWidth,
                maxHeight: min(blockHeight + 8, cursorY - marginBottom + 8)
            )
            cursorY -= (blockHeight + block.spacingAfter)
        }

        if pageNumber > 0 {
            ctx.endPDFPage()
        }
        ctx.closePDF()
    }

    private static func measureHeight(of attributed: NSAttributedString, width: CGFloat) -> CGFloat {
        let setter = CTFramesetterCreateWithAttributedString(attributed as CFAttributedString)
        let suggested = CTFramesetterSuggestFrameSizeWithConstraints(
            setter,
            CFRangeMake(0, attributed.length),
            nil,
            CGSize(width: width, height: 10_000),
            nil
        )
        return ceil(suggested.height) + 2
    }

    private static func drawAttributedBlock(
        _ attributed: NSAttributedString,
        in ctx: CGContext,
        x: CGFloat,
        topY: CGFloat,
        width: CGFloat,
        maxHeight: CGFloat
    ) {
        let rect = CGRect(x: x, y: topY - maxHeight, width: width, height: maxHeight)
        let path = CGPath(rect: rect, transform: nil)
        let setter = CTFramesetterCreateWithAttributedString(attributed as CFAttributedString)
        let frame = CTFramesetterCreateFrame(setter, CFRangeMake(0, attributed.length), path, nil)
        ctx.saveGState()
        CTFrameDraw(frame, ctx)
        ctx.restoreGState()
    }

    private static func defaultExportFolder(cloudFolderURL: URL?) -> URL {
        if let cloudFolderURL {
            return cloudFolderURL
        }
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let folder = docs.appendingPathComponent("EnglishExports", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    /// 1) Vocab Dictation A4 Worksheet (Blank dictation lines + End-of-PDF Answer Key)
    static func exportVocabDictationPDF(
        words: [VocabWord],
        targetGoalTitle: String,
        cloudFolderURL: URL?
    ) throws -> URL {
        let day = EnglishDataStore.dayKey(for: .now)
        let dir = defaultExportFolder(cloudFolderURL: cloudFolderURL)
        let outURL = dir.appendingPathComponent("English_生词默写自测单_\(day).pdf")

        let ink = makeColor(r: 0.09, g: 0.09, b: 0.10)
        let muted = makeColor(r: 0.40, g: 0.40, b: 0.43)
        let brown = makeColor(r: 0.659, g: 0.365, b: 0.259)

        let activeWords = Array(words.prefix(120))
        var blocks: [PDFBlock] = []

        if activeWords.isEmpty {
            blocks.append(PDFBlock(attributed: attr("当前生词本暂无词条。在真题阅读中点选生词或收藏考纲词汇后即可生成定制 A4 默写单。", size: 11.5, color: muted), spacingAfter: 10, forcePageBreakBefore: false))
        } else {
            blocks.append(PDFBlock(attributed: attr("一、看释义与音标默写英文原词（共 \(activeWords.count) 词）", size: 12.5, bold: true, color: ink), spacingAfter: 9, forcePageBreakBefore: false))
            for (idx, w) in activeWords.enumerated() {
                let ph = w.phonetic.isEmpty ? "" : "  \(w.phonetic)"
                let lineText = String(format: "%02d.  ________________________    %@%@", idx + 1, w.briefDefinition, ph)
                blocks.append(PDFBlock(attributed: attr(lineText, size: 10.8, color: ink, lineSpacing: 3), spacingAfter: 6.5, forcePageBreakBefore: false))
            }

            blocks.append(PDFBlock(attributed: attr("二、标准答案与真题语境核对表（Answer Key）", size: 12.5, bold: true, color: brown), spacingAfter: 9, forcePageBreakBefore: true))
            for (idx, w) in activeWords.enumerated() {
                let ex = w.occurrences.first?.sentenceText.replacingOccurrences(of: "\n", with: " ") ?? w.examples.first?.en ?? ""
                let combined = NSMutableAttributedString()
                combined.append(attr(String(format: "%02d. %@  ", idx + 1, w.lemma), size: 11, bold: true, color: ink))
                combined.append(attr(w.briefDefinition, size: 10.2, color: muted))
                if !ex.isEmpty {
                    combined.append(attr("\n     例：\(String(ex.prefix(135)))", size: 9.5, color: muted))
                }
                blocks.append(PDFBlock(attributed: combined, spacingAfter: 6, forcePageBreakBefore: false))
            }
        }

        try renderA4PDF(
            title: "真题核心生词默写自测单",
            subtitle: "备考目标：\(targetGoalTitle) · 生成日期：\(day) · 纸张规格：A4 矢量打印版（附答案页）",
            blocks: blocks,
            outputURL: outURL
        )
        return outURL
    }

    /// 2) Clean Wrong-Questions Retake Exam Paper PDF (Unmarked questions + Separate Answer & Analysis Appendix)
    static func exportCleanWrongQuestionsPDF(
        items: [AggregatedExamQuestionItem],
        targetGoalTitle: String,
        cloudFolderURL: URL?
    ) throws -> URL {
        let day = EnglishDataStore.dayKey(for: .now)
        let dir = defaultExportFolder(cloudFolderURL: cloudFolderURL)
        let outURL = dir.appendingPathComponent("English_无痕错题重刷卷_\(day).pdf")

        let ink = makeColor(r: 0.09, g: 0.09, b: 0.10)
        let muted = makeColor(r: 0.40, g: 0.40, b: 0.43)
        let brown = makeColor(r: 0.659, g: 0.365, b: 0.259)

        let selected = Array(items.prefix(60))
        var blocks: [PDFBlock] = []

        if selected.isEmpty {
            blocks.append(PDFBlock(attributed: attr("当前错题本暂无待攻克错题。交卷产生错题后即可一键排版导出纯净二刷卷。", size: 11.5, color: muted), spacingAfter: 10, forcePageBreakBefore: false))
        } else {
            blocks.append(PDFBlock(attributed: attr("第一部分 · 纯净闭卷重刷题卡（共 \(selected.count) 题，已彻底抹除历史误选痕迹）", size: 12.5, bold: true, color: ink), spacingAfter: 10, forcePageBreakBefore: false))

            for (idx, item) in selected.enumerated() {
                let comp = NSMutableAttributedString()
                let tag = "[\(item.document.displayYearOrBookLabel) \(item.document.sourceType.badgeTitle) · \(item.document.sectionName) 原卷 Q\(item.question.number)]"
                comp.append(attr("\(idx + 1). \(tag)\n", size: 9.8, bold: true, color: brown))
                comp.append(attr(item.question.prompt.replacingOccurrences(of: "\n", with: " "), size: 11.0, bold: true, color: ink))

                let opts = item.question.options ?? item.group.sharedOptions ?? []
                if !opts.isEmpty {
                    for opt in opts.prefix(8) {
                        comp.append(attr("\n    [\(opt.key)]  \(opt.splitBilingualParts.english)", size: 10.2, color: ink))
                    }
                } else {
                    comp.append(attr("\n    作答区：________________________________________________", size: 10.2, color: muted))
                }
                blocks.append(PDFBlock(attributed: comp, spacingAfter: 11, forcePageBreakBefore: false))
            }

            blocks.append(PDFBlock(attributed: attr("第二部分 · 标准答案、历史误选对照与命题精析", size: 12.5, bold: true, color: brown), spacingAfter: 10, forcePageBreakBefore: true))
            for (idx, item) in selected.enumerated() {
                let comp = NSMutableAttributedString()
                let ans = item.question.acceptedAnswers.joined(separator: " / ")
                comp.append(attr("\(idx + 1). 标准答案：\(ans)  （上次误选：\(item.lastUserAnswer)）\n", size: 10.6, bold: true, color: ink))
                let exp = item.question.explanation.replacingOccurrences(of: "\n", with: " ")
                comp.append(attr(String(exp.prefix(340)), size: 9.8, color: muted))
                blocks.append(PDFBlock(attributed: comp, spacingAfter: 8.5, forcePageBreakBefore: false))
            }
        }

        try renderA4PDF(
            title: "真题错题纯净闭卷重刷卷",
            subtitle: "备考目标：\(targetGoalTitle) · 生成日期：\(day) · 前卷无痕重做 + 后附详解对照",
            blocks: blocks,
            outputURL: outURL
        )
        return outURL
    }

    /// 3) Saved Long-Sentences (with Clause Hierarchy), Paraphrase Pairs & Writing Skeletons Handout PDF
    static func exportSentencesAndParaphrasesPDF(
        sentences: [SavedExamSentence],
        paraphrases: [CorpusParaphraseEntry],
        templates: [WritingSentenceTemplate],
        targetGoalTitle: String,
        cloudFolderURL: URL?
    ) throws -> URL {
        let day = EnglishDataStore.dayKey(for: .now)
        let dir = defaultExportFolder(cloudFolderURL: cloudFolderURL)
        let outURL = dir.appendingPathComponent("English_长难句与同义替换讲义_\(day).pdf")

        let ink = makeColor(r: 0.09, g: 0.09, b: 0.10)
        let muted = makeColor(r: 0.40, g: 0.40, b: 0.43)
        let brown = makeColor(r: 0.659, g: 0.365, b: 0.259)

        var blocks: [PDFBlock] = []

        blocks.append(PDFBlock(attributed: attr("一、真题长难句主干拆解讲义（\(sentences.count) 句）", size: 12.5, bold: true, color: ink), spacingAfter: 9, forcePageBreakBefore: false))
        if sentences.isEmpty {
            blocks.append(PDFBlock(attributed: attr("暂未收藏长难句，以下已自动附带高频真题同义替换与高分写作句式精华。", size: 10.2, color: muted), spacingAfter: 8, forcePageBreakBefore: false))
        } else {
            for (idx, s) in sentences.prefix(40).enumerated() {
                let comp = NSMutableAttributedString()
                comp.append(attr("\(idx + 1). [\(s.sourceTitle)]\n", size: 9.8, bold: true, color: brown))
                comp.append(attr("\(s.englishText)\n", size: 11.0, bold: true, color: ink))
                for seg in SentenceClauseDecomposer.decompose(s.englishText) {
                    let prefix = seg.indentLevel > 0 ? "    └ [\(seg.role.rawValue)] " : "  ● [\(seg.role.rawValue)] "
                    comp.append(attr("\(prefix)\(seg.text)\n", size: 9.6, color: seg.indentLevel == 0 ? ink : muted))
                }
                if !s.chineseTranslation.isEmpty {
                    comp.append(attr("  译文：\(s.chineseTranslation)", size: 9.8, color: muted))
                }
                if !s.note.isEmpty {
                    comp.append(attr("\n  笔记：\(s.note)", size: 9.8, bold: true, color: brown))
                }
                blocks.append(PDFBlock(attributed: comp, spacingAfter: 10, forcePageBreakBefore: false))
            }
        }

        blocks.append(PDFBlock(attributed: attr("二、真题高频同义替换必背清单", size: 12.5, bold: true, color: ink), spacingAfter: 8, forcePageBreakBefore: !sentences.isEmpty))
        for (idx, p) in paraphrases.prefix(30).enumerated() {
            let comp = NSMutableAttributedString()
            comp.append(attr(String(format: "%02d. %@  ↔  %@\n", idx + 1, p.questionPhrase, p.passagePhrase), size: 10.5, bold: true, color: ink))
            comp.append(attr("     \(p.chineseNuance)  (\(p.sourceBadge))", size: 9.4, color: muted))
            blocks.append(PDFBlock(attributed: comp, spacingAfter: 6, forcePageBreakBefore: false))
        }

        blocks.append(PDFBlock(attributed: attr("三、高分写作核心句式骨架", size: 12.5, bold: true, color: ink), spacingAfter: 8, forcePageBreakBefore: false))
        for (idx, t) in templates.prefix(10).enumerated() {
            let comp = NSMutableAttributedString()
            comp.append(attr("\(idx + 1). 【\(t.title)】(\(t.examScope))\n", size: 10.2, bold: true, color: brown))
            comp.append(attr("   句式：\(t.englishSkeleton)\n", size: 10.2, bold: true, color: ink))
            comp.append(attr("   范例：\(t.modelExample)", size: 9.6, color: muted))
            blocks.append(PDFBlock(attributed: comp, spacingAfter: 8, forcePageBreakBefore: false))
        }

        try renderA4PDF(
            title: "真题长难句拆解、同义替换与高分写作讲义",
            subtitle: "备考目标：\(targetGoalTitle) · 生成日期：\(day) · A4 考前冲刺讲义",
            blocks: blocks,
            outputURL: outURL
        )
        return outURL
    }
}

// MARK: - 6. Item 14: Apple System CoreSpotlight Indexing, Zero-Macro AppIntents & english:// DeepLink Router

enum EnglishDeepLinkCommand: Equatable, Sendable {
    case openDocument(id: String)
    case openGlobalSearch(query: String)
    case openWrongQuestionsDrill
    case openTodayVocabStudy
    case openParaphraseHub
    case openWritingVault
}

enum SpotlightAndShortcutsBridge {
    static let deepLinkNotification = Notification.Name("com.anymoice.english.deepLinkCommand")
    static let pendingURLDefaultsKey = "English.pendingDeepLinkURL.v120"

    static func parse(url: URL) -> EnglishDeepLinkCommand? {
        guard url.scheme?.lowercased() == "english" else { return nil }
        let host = (url.host ?? "").lowercased()
        let pathComp = url.pathComponents.filter { $0 != "/" }

        switch host {
        case "doc", "paper":
            if let docId = pathComp.first, !docId.isEmpty {
                return .openDocument(id: docId)
            }
        case "search":
            let comps = URLComponents(url: url, resolvingAgainstBaseURL: false)
            let q = comps?.queryItems?.first(where: { $0.name == "q" })?.value ?? ""
            return .openGlobalSearch(query: q)
        case "wrong":
            return .openWrongQuestionsDrill
        case "vocab", "today":
            return .openTodayVocabStudy
        case "paraphrase":
            return .openParaphraseHub
        case "writing":
            return .openWritingVault
        default:
            break
        }
        return nil
    }

    static func enqueueDeepLinkURLString(_ urlString: String) {
        UserDefaults.standard.set(urlString, forKey: pendingURLDefaultsKey)
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: deepLinkNotification, object: urlString)
        }
    }

    static func consumePendingDeepLink() -> EnglishDeepLinkCommand? {
        guard let str = UserDefaults.standard.string(forKey: pendingURLDefaultsKey),
              !str.isEmpty else { return nil }
        UserDefaults.standard.removeObject(forKey: pendingURLDefaultsKey)
        guard let url = URL(string: str) else { return nil }
        return parse(url: url)
    }

    static func indexContentForSystemSpotlight(
        documents: [ArticleDocument],
        savedSentences: [SavedExamSentence],
        collectedWords: [VocabWord]
    ) {
        #if canImport(CoreSpotlight)
        guard CSSearchableIndex.isIndexingAvailable() else { return }
        let docsSlice = Array(documents.prefix(400))
        let sentSlice = Array(savedSentences.prefix(100))
        let wordSlice = Array(collectedWords.prefix(150))

        Task.detached(priority: .utility) {
            var items: [CSSearchableItem] = []
            items.reserveCapacity(docsSlice.count + sentSlice.count + wordSlice.count)

            for doc in docsSlice {
                let attr = CSSearchableItemAttributeSet(contentType: .text)
                attr.title = "\(doc.displayYearOrBookLabel) \(doc.sourceType.badgeTitle) · \(doc.sectionName)"
                attr.contentDescription = "\(doc.title) · 共 \(doc.allQuestions.count) 题 · 建议 \(doc.recommendedMinutes) 分钟"
                attr.keywords = [doc.sourceType.badgeTitle, doc.displayYearOrBookLabel, doc.sectionName, doc.questionTypeGroup, "English真题"]
                items.append(
                    CSSearchableItem(
                        uniqueIdentifier: "english://doc/\(doc.id)",
                        domainIdentifier: "com.anymoice.english.papers",
                        attributeSet: attr
                    )
                )
            }

            for sent in sentSlice {
                let attr = CSSearchableItemAttributeSet(contentType: .text)
                attr.title = "长难句 · \(sent.sourceTitle)"
                attr.contentDescription = "\(sent.englishText) \(sent.chineseTranslation)"
                items.append(
                    CSSearchableItem(
                        uniqueIdentifier: "english://doc/\(sent.documentId)",
                        domainIdentifier: "com.anymoice.english.sentences",
                        attributeSet: attr
                    )
                )
            }

            for w in wordSlice {
                let attr = CSSearchableItemAttributeSet(contentType: .text)
                attr.title = "\(w.lemma) · 真题生词"
                attr.contentDescription = w.briefDefinition
                items.append(
                    CSSearchableItem(
                        uniqueIdentifier: "english://search?q=\(w.lemma)",
                        domainIdentifier: "com.anymoice.english.vocab",
                        attributeSet: attr
                    )
                )
            }

            try? await CSSearchableIndex.default().indexSearchableItems(items)
        }
        #endif
    }
}

#if canImport(AppIntents)
struct OpenTodayVocabStudyIntent: AppIntent {
    static let title: LocalizedStringResource = "开始今日真题背词"
    static let description = IntentDescription("打开 English 并立即启动今日 FSRS 间隔重复真题原句背词队列。")
    static let openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult {
        SpotlightAndShortcutsBridge.enqueueDeepLinkURLString("english://today")
        return .result()
    }
}

struct OpenWrongQuestionsDrillIntent: AppIntent {
    static let title: LocalizedStringResource = "抽查真题错题本"
    static let description = IntentDescription("打开 English 并随机抽取 15 道历史真题错题进行无痕二刷。")
    static let openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult {
        SpotlightAndShortcutsBridge.enqueueDeepLinkURLString("english://wrong")
        return .result()
    }
}

struct OpenGlobalCorpusSearchIntent: AppIntent {
    static let title: LocalizedStringResource = "检索全库真题语料"
    static let description = IntentDescription("打开 English 全库 2,007 篇真题与同义替换 FTS5 毫秒级检索舱。")
    static let openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult {
        SpotlightAndShortcutsBridge.enqueueDeepLinkURLString("english://search")
        return .result()
    }
}

struct EnglishAppShortcutsProvider: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: OpenTodayVocabStudyIntent(),
            phrases: [
                "用 \(.applicationName) 开始今日背词",
                "打开 \(.applicationName) 真题背单词"
            ],
            shortTitle: "今日真题背词",
            systemImageName: "character.book.closed"
        )
        AppShortcut(
            intent: OpenWrongQuestionsDrillIntent(),
            phrases: [
                "用 \(.applicationName) 刷真题错题",
                "打开 \(.applicationName) 错题速刷"
            ],
            shortTitle: "错题随机重练",
            systemImageName: "bolt.fill"
        )
        AppShortcut(
            intent: OpenGlobalCorpusSearchIntent(),
            phrases: [
                "在 \(.applicationName) 检索真题语料",
                "用 \(.applicationName) 搜索真题"
            ],
            shortTitle: "检索真题语料",
            systemImageName: "magnifyingglass"
        )
    }
}
#endif
