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
        "aeroponically": ("/ˌeərəˈpɒnɪkli/", "adv. 采用气雾栽培法地（无需土壤与大水漫灌）"),
        "abandoned": ("/əˈbændənd/", "adj. 废弃的，闲置的（雅思常替换 derelict / disused）"),
        "exhibition": ("/ˌeksɪˈbɪʃn/", "n. 展览，博览会；展示"),
        "suspended": ("/səˈspendɪd/", "adj. 悬空的；暂停的（源自 suspend v. 悬挂，暂缓）"),
        "circulation": ("/ˌsɜːkjəˈleɪʃn/", "n. 循环，流通；发行量"),
        "pesticide": ("/ˈpestɪsaɪd/", "n. 杀虫剂，农药（真题常替换 chemical spray）"),
        "conventional": ("/kənˈvenʃənl/", "adj. 传统的，常规的（真题高频替换 traditional / orthodox）"),
        "cultivation": ("/ˌkʌltɪˈveɪʃn/", "n. 耕作，栽培；培养"),
        "staple": ("/ˈsteɪpl/", "adj. 主食的，主要的；n. 主粮，支柱产品"),
        "yield": ("/jiːld/", "v. 产出，带来；屈服；n. 产量，收益（常替换 output / return）"),
        "modest": ("/ˈmɒdɪst/", "adj. 有限的，适度的；谦虚的（真题常考熟词僻义：数额不大）"),
        "uneconomical": ("/ˌʌniːkəˈnɒmɪkl/", "adj. 不经济的，不划算的"),
        "fragile": ("/ˈfrædʒaɪl/", "adj. 易碎的，脆弱的（常替换 delicate / vulnerable）"),
        "perishable": ("/ˈperɪʃəbl/", "adj. 易腐烂的，易变质的"),
        "logistics": ("/ləˈdʒɪstɪks/", "n. 物流，后勤组织"),
        "radioactivity": ("/ˌreɪdiəʊækˈtɪvəti/", "n. 放射性，辐射现象"),
        "phenomenon": ("/fəˈnɒmɪnən/", "n. 现象；杰出事物（复数 phenomena）"),
        "pitchblende": ("/ˈpɪtʃblend/", "n. 沥青铀矿"),
        "isolate": ("/ˈaɪsəleɪt/", "v. 分离，提纯；使孤立（常替换 extract / separate）"),
        "unprecedented": ("/ʌnˈpresɪdentɪd/", "adj. 前所未有的，空前的"),
        "hypothesis": ("/haɪˈpɒθəsɪs/", "n. 假说，假设（考研与雅思学术高频词）"),
        "empirical": ("/ɪmˈpɪrɪkl/", "adj. 实证的，经验主义的"),
        "paradigm": ("/ˈpærədaɪm/", "n. 范式，典范"),
        "autonomous": ("/ɔːˈtɒnəməs/", "adj. 自主的，自治的"),
        "bottleneck": ("/ˈbɒtlnek/", "n. 瓶颈，制约因素"),
        "scrutiny": ("/ˈskruːtəni/", "n. 仔细审查，监督（常替换 close examination）"),
        "footprint": ("/ˈfʊtprɪnt/", "n. 足迹；碳足迹；影响范围"),
        "sustainable": ("/səˈsteɪnəbl/", "adj. 可持续的，长期稳健的"),
        "resilience": ("/rɪˈzɪliəns/", "n. 韧性，抗冲击恢复力"),
        "corridor": ("/ˈkɒrɪdɔː(r)/", "n. 走廊，通道；经济交通走廊"),
        "infrastructure": ("/ˈɪnfrəstrʌktʃə(r)/", "n. 基础设施，公共工程"),
        "turnaround": ("/ˈtɜːnəraʊnd/", "n. 周转时间；好转，扭亏为盈")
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

        let primaryLemma = candidates.first ?? cleaned.lowercased()
        return WordLookupEntry(
            surface: cleaned,
            lemma: primaryLemma,
            phonetic: "",
            definition: "词形还原词根：\(primaryLemma)（将 ecdict.sqlite 放入 ~/Documents 或应用支持目录即可检索 77 万离线词条）"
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

        // Morphological fallbacks for plural/inflected academic words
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
        let docURL = fm.urls(for: .documentDirectory, in: .userDomainMask).first?
            .appendingPathComponent("ecdict.sqlite")
        let supportURL = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("ecdict.sqlite")
        let bundleURL = Bundle.main.url(forResource: "ecdict", withExtension: "sqlite")
        guard let dbURL = [docURL, supportURL, bundleURL].compactMap({ $0 }).first(where: { fm.fileExists(atPath: $0.path) }) else {
            return nil
        }

        var db: OpaquePointer?
        guard sqlite3_open_v2(dbURL.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else {
            return nil
        }
        defer { sqlite3_close(db) }

        let sql = "SELECT phonetic, translation FROM stardict WHERE word = ? COLLATE NOCASE LIMIT 1;"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return nil }
        defer { sqlite3_finalize(stmt) }

        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        _ = word.withCString { cStr in
            sqlite3_bind_text(stmt, 1, cStr, -1, transient)
        }
        if sqlite3_step(stmt) == SQLITE_ROW {
            let phonetic = sqlite3_column_text(stmt, 0).map { String(cString: $0) } ?? ""
            let translation = sqlite3_column_text(stmt, 1).map { String(cString: $0) } ?? ""
            if !translation.isEmpty {
                return (
                    phonetic.isEmpty ? "" : "/\(phonetic)/",
                    translation.replacingOccurrences(of: "\\n", with: "；")
                )
            }
        }
        return nil
    }
}
