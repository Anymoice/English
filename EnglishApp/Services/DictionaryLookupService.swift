import Foundation
import NaturalLanguage
import SQLite3

struct WordLookupEntry: Equatable, Sendable {
    let surface: String
    let lemma: String
    let phonetic: String
    let definition: String
}

enum DictionaryLookupService {
    private static let builtInGlossary: [String: (phonetic: String, definition: String)] = [
        "aeroponic": ("/ˌeərəˈpɒnɪk/", "adj. 气雾栽培的；悬空无土培育的"),
        "aeroponically": ("/ˌeərəˈpɒnɪkli/", "adv. 采用气雾栽培法地"),
        "abandoned": ("/əˈbændənd/", "adj. 废弃的，闲置的（常替换 derelict / disused）"),
        "conventional": ("/kənˈvenʃənl/", "adj. 传统的，常规的（替换 traditional / orthodox）"),
        "cultivation": ("/ˌkʌltɪˈveɪʃn/", "n. 耕作，栽培；培养"),
        "yield": ("/jiːld/", "v. 产出，屈服；n. 产量，收益"),
        "modest": ("/ˈmɒdɪst/", "adj. 【熟词僻义】数量不大的，有限的；谦虚的"),
        "perishable": ("/ˈperɪʃəbl/", "adj. 易腐烂变质的"),
        "radioactivity": ("/ˌreɪdiəʊækˈtɪvəti/", "n. 放射性，辐射现象"),
        "pitchblende": ("/ˈpɪtʃblend/", "n. 沥青铀矿"),
        "isolate": ("/ˈaɪsəleɪt/", "v. 分离，提纯；使孤立"),
        "unprecedented": ("/ʌnˈpresɪdentɪd/", "adj. 前所未有的，空前的"),
        "hypothesis": ("/haɪˈpɒθəsɪs/", "n. 假说，假设"),
        "empirical": ("/ɪmˈpɪrɪkl/", "adj. 实证的，以实验为依据的"),
        "paradigm": ("/ˈpærədaɪm/", "n. 范式，典范"),
        "scrutiny": ("/ˈskruːtəni/", "n. 仔细审查，严格监督"),
        "undermine": ("/ˌʌndəˈmaɪn/", "v. 逐渐削弱，暗中损害"),
        "permeable": ("/ˈpɜːmiəbl/", "adj. 可渗透的，透水的"),
        "vandalism": ("/ˈvændəlɪzəm/", "n. 故意破坏公物行为"),
        "prohibitively": ("/prəˈhɪbətɪvli/", "adv. （成本）高得令人望而却步地"),
        "verbatim": ("/vɜːˈbeɪtɪm/", "adv./adj. 逐字逐句地"),
        "fissure": ("/ˈfɪʃə(r)/", "n. 裂隙，微裂纹"),
        "recrystallize": ("/ˌriːˈkrɪstəlaɪz/", "v. 再结晶"),
        "mitigate": ("/ˈmɪtɪɡeɪt/", "v. 缓解，减轻（替换 alleviate）"),
        "resilience": ("/rɪˈzɪliəns/", "n. 韧性，恢复力")
    ]

    static func lookup(token: String, inSentence sentence: String) -> WordLookupEntry {
        let cleaned = token.trimmingCharacters(in: .punctuationCharacters)
        let candidates = candidateLemmas(word: cleaned, in: sentence)

        for candidate in candidates {
            if let sqliteHit = queryECDICT(word: candidate) {
                return WordLookupEntry(
                    surface: cleaned,
                    lemma: candidate,
                    phonetic: sqliteHit.phonetic,
                    definition: sqliteHit.definition
                )
            }
            if let hit = builtInGlossary[candidate] {
                return WordLookupEntry(
                    surface: cleaned,
                    lemma: candidate,
                    phonetic: hit.phonetic,
                    definition: hit.definition
                )
            }
        }

        let primary = candidates.first ?? cleaned.lowercased()
        return WordLookupEntry(
            surface: cleaned,
            lemma: primary,
            phonetic: "",
            definition: "词根：\(primary)（放入 ecdict.sqlite 即可解锁 77 万离线词条）"
        )
    }

    private static func candidateLemmas(word: String, in sentence: String) -> [String] {
        var results: [String] = []
        func appendUnique(_ value: String) {
            let v = value.lowercased()
            if !v.isEmpty && !results.contains(v) {
                results.append(v)
            }
        }

        let tagger = NLTagger(tagSchemes: [.lemma])
        tagger.string = sentence
        tagger.setLanguage(.english, range: sentence.startIndex..<sentence.endIndex)
        if let range = sentence.range(of: word, options: .caseInsensitive) {
            let (tag, _) = tagger.tag(at: range.lowerBound, unit: .word, scheme: .lemma)
            if let lemma = tag?.rawValue {
                appendUnique(lemma)
            }
        }

        let lower = word.lowercased()
        appendUnique(lower)
        if lower.hasSuffix("ies") && lower.count > 4 {
            appendUnique(String(lower.dropLast(3)) + "y")
        }
        if lower.hasSuffix("ses") || lower.hasSuffix("xes") || lower.hasSuffix("ches") || lower.hasSuffix("shes") {
            appendUnique(String(lower.dropLast(2)))
        }
        if lower.hasSuffix("s") && !lower.hasSuffix("ss") && !lower.hasSuffix("ics") && lower.count > 3 {
            appendUnique(String(lower.dropLast(1)))
        }
        if lower.hasSuffix("ed") && lower.count > 4 {
            appendUnique(String(lower.dropLast(2)))
            appendUnique(String(lower.dropLast(1)))
        }
        if lower.hasSuffix("ing") && lower.count > 5 {
            let stem = String(lower.dropLast(3))
            appendUnique(stem)
            appendUnique(stem + "e")
        }
        return results
    }

    private static func queryECDICT(word: String) -> (phonetic: String, definition: String)? {
        let fm = FileManager.default
        let docURL = fm.urls(for: .documentDirectory, in: .userDomainMask).first?.appendingPathComponent("ecdict.sqlite")
        let supportURL = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?.appendingPathComponent("ecdict.sqlite")
        let bundleURL = Bundle.main.url(forResource: "ecdict", withExtension: "sqlite")
        guard let dbURL = [docURL, supportURL, bundleURL].compactMap({ $0 }).first(where: { fm.fileExists(atPath: $0.path) }) else {
            return nil
        }

        var db: OpaquePointer?
        guard sqlite3_open_v2(dbURL.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else { return nil }
        defer { sqlite3_close(db) }

        let sql = "SELECT phonetic, translation FROM stardict WHERE word = ? COLLATE NOCASE LIMIT 1;"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return nil }
        defer { sqlite3_finalize(stmt) }

        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        _ = word.withCString { cStr in sqlite3_bind_text(stmt, 1, cStr, -1, transient) }
        if sqlite3_step(stmt) == SQLITE_ROW {
            let phonetic = sqlite3_column_text(stmt, 0).map { String(cString: $0) } ?? ""
            let translation = sqlite3_column_text(stmt, 1).map { String(cString: $0) } ?? ""
            if !translation.isEmpty {
                return (phonetic.isEmpty ? "" : "/\(phonetic)/", translation.replacingOccurrences(of: "\\n", with: "；"))
            }
        }
        return nil
    }
}
