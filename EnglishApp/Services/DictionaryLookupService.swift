import Foundation
import NaturalLanguage
import SQLite3

struct WordLookupEntry: Equatable, Sendable {
    let surface: String
    let lemma: String
    let phonetic: String
    let definition: String
}

struct LexicalFallbackProfile: Sendable {
    let etymology: String
    let derivatives: [VocabRelatedItem]
    let lookAlikes: [VocabRelatedItem]
    let synonyms: [VocabRelatedItem]
    let collocations: [VocabRelatedItem]
}

enum DictionaryLookupService {
    private static let builtInGlossary: [String: (phonetic: String, definition: String)] = [
        "pitchblende": ("/ˈpɪtʃblend/", "n. 沥青铀矿"),
        "radioactivity": ("/ˌreɪdiəʊækˈtɪvəti/", "n. 放射性，辐射现象"),
        "vandalism": ("/ˈvændəlɪzəm/", "n. 故意破坏公物行为"),
        "verbatim": ("/vɜːˈbeɪtɪm/", "adv./adj. 逐字逐句地"),
        "fissure": ("/ˈfɪʃə(r)/", "n. 裂隙，微裂纹"),
        "recrystallize": ("/ˌriːˈkrɪstəlaɪz/", "v. 再结晶")
    ]

    /// Lazily loaded index of all 424 bundled catalog entries + all their derivatives (~1,400+ word forms)
    private static let bundledCatalogIndex: [String: (phonetic: String, definition: String)] = {
        let urls = [
            Bundle.main.url(forResource: "vocab_catalog", withExtension: "json", subdirectory: "SampleBundles"),
            Bundle.main.url(forResource: "vocab_catalog", withExtension: "json"),
        ].compactMap { $0 }

        guard let url = urls.first,
              let data = try? Data(contentsOf: url),
              let payload = try? JSONDecoder().decode(VocabCatalogPayload.self, from: data) else {
            return [:]
        }

        var map: [String: (phonetic: String, definition: String)] = [:]
        for w in payload.words {
            let key = w.lemma.lowercased()
            if map[key] == nil {
                map[key] = (w.phonetic, w.briefDefinition)
            }
            for d in w.derivatives {
                let dKey = d.word.components(separatedBy: ",").first?
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .lowercased() ?? ""
                if !dKey.isEmpty && !dKey.contains(" ") && map[dKey] == nil {
                    map[dKey] = ("", "\(d.meaning)（\(w.lemma) 的派生词）")
                }
            }
        }
        return map
    }()

    static func lookup(token: String, inSentence sentence: String) -> WordLookupEntry {
        let cleaned = token.trimmingCharacters(in: .punctuationCharacters)
        let candidates = candidateLemmas(word: cleaned, in: sentence)

        for candidate in candidates {
            if let catHit = bundledCatalogIndex[candidate] {
                return WordLookupEntry(
                    surface: cleaned,
                    lemma: candidate,
                    phonetic: catHit.phonetic,
                    definition: catHit.definition
                )
            }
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
        let morphHint = analyzeMorphology(of: primary)
        return WordLookupEntry(
            surface: cleaned,
            lemma: primary,
            phonetic: "",
            definition: "词干：\(primary) · \(morphHint)"
        )
    }

    // MARK: - Offline Morphological & Orthographic Enricher for Arbitrary Collected Words

    static func enrichLexicalProfile(for rawLemma: String, catalogPool: [VocabWord]) -> LexicalFallbackProfile {
        let w = rawLemma.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let etym = analyzeMorphology(of: w)

        // 1. Find same-stem derivatives from the catalog pool
        let stem = w.count >= 6 ? String(w.prefix(max(5, w.count - 3))) : w
        var seenDerivs = Set<String>()
        var derivs: [VocabRelatedItem] = []
        if stem.count >= 4 {
            for item in catalogPool where item.lemma != w && !item.lemma.contains(" ") {
                if item.lemma.hasPrefix(stem) && !seenDerivs.contains(item.lemma) {
                    seenDerivs.insert(item.lemma)
                    derivs.append(VocabRelatedItem(word: item.lemma, meaning: item.briefDefinition))
                    if derivs.count >= 3 { break }
                }
            }
        }
        if derivs.isEmpty {
            derivs = synthesizeInflectionHints(for: w)
        }

        // 2. Find orthographically similar look-alikes (edit distance 1..2 or shared prefix+length)
        var seenLooks = Set<String>()
        var looks: [VocabRelatedItem] = []
        for item in catalogPool where item.lemma != w && !item.lemma.contains(" ") && !seenDerivs.contains(item.lemma) {
            if abs(item.lemma.count - w.count) <= 2 && editDistance(w, item.lemma) <= 2 {
                if !seenLooks.contains(item.lemma) {
                    seenLooks.insert(item.lemma)
                    looks.append(VocabRelatedItem(word: item.lemma, meaning: item.briefDefinition))
                    if looks.count >= 3 { break }
                }
            }
        }

        return LexicalFallbackProfile(
            etymology: etym,
            derivatives: derivs,
            lookAlikes: looks,
            synonyms: [],
            collocations: []
        )
    }

    private static func analyzeMorphology(of word: String) -> String {
        let prefixes: [(String, String)] = [
            ("counter", "counter-（相反，对抗）"), ("inter", "inter-（在……之间，相互）"),
            ("trans", "trans-（跨越，转变）"), ("super", "super-（在……之上，超越）"),
            ("under", "under-（在……之下，不足）"), ("over", "over-（过度，在……之上）"),
            ("anti", "anti-（反对，抗）"), ("auto", "auto-（自己，自动）"),
            ("pre", "pre-（预先，在前）"), ("pro", "pro-（向前，赞成）"),
            ("sub", "sub-（在下，次级）"), ("dis", "dis-（否定，分开）"),
            ("mis", "mis-（错误，不当）"), ("con", "con-（共同，加强）"),
            ("com", "com-（共同，完全）"), ("non", "non-（非，不）"),
            ("out", "out-（胜过，向外）"), ("re", "re-（重新，向回）"),
            ("un", "un-（否定，相反动作）"), ("in", "in-（向内 / 否定）"),
            ("im", "im-（向内 / 否定）"), ("ex", "ex-（向外，前任）"),
            ("de", "de-（向下，去除）")
        ]
        let roots: [(String, String)] = [
            ("spect", "spect（看，视察）"), ("struct", "struct（建造，结构）"),
            ("scrib", "scrib（书写）"), ("script", "script（写，记录）"),
            ("tract", "tract（拉，牵引）"), ("press", "press（挤压）"),
            ("port", "port（搬运，港口）"), ("dict", "dict（说话，断言）"),
            ("duc", "duc/duct（引导）"), ("form", "form（形状，形成）"),
            ("mit", "mit/miss（送，派出）"), ("pos", "pos/pon（放置）"),
            ("tend", "tend/tens（延伸，趋向）"), ("vert", "vert/vers（旋转，转向）"),
            ("ceiv", "ceiv/cept（拿取，领会）"), ("cept", "cept（拿取，接受）"),
            ("fer", "fer（带来，承载）"), ("sist", "sist（站立，坚持）"),
            ("stat", "stat/stitut（站立，建立）"), ("vis", "vis/vid（看见）"),
            ("voc", "voc/vok（声音，呼唤）"), ("log", "log（言辞，学科）"),
            ("graph", "graph（书写，图表）"), ("chron", "chron（时间）"),
            ("bio", "bio（生命）"), ("val", "val（价值，力量）"),
            ("fin", "fin（界限，终结）"), ("serv", "serv（守护，保持）"),
            ("sign", "sign（标记）"), ("solv", "solv（解开）"),
            ("spir", "spir（呼吸，精神）"), ("tain", "tain（握住，保持）"),
            ("ven", "ven/vent（到来）"), ("leg", "leg（法律 / 选择）")
        ]
        let suffixes: [(String, String)] = [
            ("tion", "-tion（行为/状态名词后缀）"), ("sion", "-sion（抽象名词后缀）"),
            ("ment", "-ment（结果/行为名词后缀）"), ("ness", "-ness（性质状态名词后缀）"),
            ("ity", "-ity（抽象性质名词后缀）"), ("ance", "-ance（状态名词后缀）"),
            ("ence", "-ence（状态名词后缀）"), ("able", "-able（可……的，形容词后缀）"),
            ("ible", "-ible（能……的，形容词后缀）"), ("ious", "-ious（具有……特征的）"),
            ("ous", "-ous（充满……的，形容词后缀）"), ("ive", "-ive（有……倾向的，形容词后缀）"),
            ("ize", "-ize（使……化，动词后缀）"), ("ify", "-ify（使成为……，动词后缀）"),
            ("ate", "-ate（使动动词 / 形容词后缀）"), ("ful", "-ful（充满……的）"),
            ("less", "-less（无……的）"), ("ly", "-ly（副词 / 形容词后缀）")
        ]

        var parts: [String] = []
        if let p = prefixes.first(where: { word.hasPrefix($0.0) && word.count > $0.0.count + 2 }) {
            parts.append("前缀 \(p.1)")
        }
        if let r = roots.first(where: { word.contains($0.0) }) {
            parts.append("核心词根 \(r.1)")
        }
        if let s = suffixes.first(where: { word.hasSuffix($0.0) && word.count > $0.0.count + 2 }) {
            parts.append("后缀 \(s.1)")
        }
        if parts.isEmpty {
            return "基础核心词干 `\(word)`，建议结合真题原句语境整体记忆词性用法"
        }
        return parts.joined(separator: " + ")
    }

    private static func synthesizeInflectionHints(for word: String) -> [VocabRelatedItem] {
        guard !word.contains(" ") && word.count >= 4 else { return [] }
        if word.hasSuffix("tion") {
            let base = String(word.dropLast(3)) + "e"
            return [VocabRelatedItem(word: base, meaning: "同源动词词干参考"), VocabRelatedItem(word: word + "al", meaning: "形容词拓展参考")]
        } else if word.hasSuffix("ly") && word.count > 5 {
            let adj = String(word.dropLast(2))
            return [VocabRelatedItem(word: adj, meaning: "对应形容词词干")]
        }
        return []
    }

    private static func editDistance(_ a: String, _ b: String) -> Int {
        let s = Array(a), t = Array(b)
        let m = s.count, n = t.count
        if m == 0 { return n }
        if n == 0 { return m }
        var prev = Array(0...n)
        var curr = Array(repeating: 0, count: n + 1)
        for i in 1...m {
            curr[0] = i
            for j in 1...n {
                let cost = s[i - 1] == t[j - 1] ? 0 : 1
                curr[j] = min(prev[j] + 1, curr[j - 1] + 1, prev[j - 1] + cost)
            }
            prev = curr
        }
        return prev[n]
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
