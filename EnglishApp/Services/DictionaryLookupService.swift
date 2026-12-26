import Foundation
import NaturalLanguage
import SQLite3

struct MatchedPhraseHit: Equatable, Sendable {
    let phrase: String
    let phonetic: String
    let definition: String
}

struct WordLookupEntry: Equatable, Sendable {
    let surface: String
    let lemma: String
    let phonetic: String
    let definition: String
    let matchedPhrase: MatchedPhraseHit?

    init(
        surface: String,
        lemma: String,
        phonetic: String,
        definition: String,
        matchedPhrase: MatchedPhraseHit? = nil
    ) {
        self.surface = surface
        self.lemma = lemma
        self.phonetic = phonetic
        self.definition = definition
        self.matchedPhrase = matchedPhrase
    }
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

    private static let commonCollocationGlossary: [String: String] = [
        "take into account": "把……考虑在内；顾及",
        "stem from": "源于；由……造成",
        "give rise to": "引起；导致；催生",
        "account for": "占（比例）；解释说明",
        "in stark contrast to": "与……形成鲜明对比",
        "at the expense of": "以牺牲……为代价",
        "in line with": "与……一致；符合",
        "cast doubt on": "对……提出质疑",
        "call into question": "质疑；对……产生怀疑",
        "play a role in": "在……中发挥作用",
        "lay the foundation for": "为……奠定基础",
        "keep track of": "追踪；记录；掌握动态",
        "make up for": "弥补；补偿",
        "come up with": "提出；想出（计划/方案）",
        "put up with": "忍受；容忍",
        "look forward to": "期待；盼望",
        "result in": "导致；造成",
        "result from": "起因于；由……引起",
        "contribute to": "有助于；促成；投稿",
        "attribute to": "归因于",
        "resort to": "诉诸；求助于",
        "comply with": "遵守；依从",
        "cope with": "应对；妥善处理",
        "coincide with": "与……同时发生；相符",
        "on the verge of": "濒临；接近于",
        "in terms of": "就……而言；在……方面",
        "by means of": "借助于；依靠",
        "on behalf of": "代表；为了……的利益",
        "regardless of": "不管；不顾",
        "prior to": "在……之前"
    ]

    /// Detects 2–4 word syllabus phrases & high-frequency exam collocations spanning the tapped token inside `sentence`.
    static func detectSurroundingPhrase(token: String, inSentence sentence: String) -> MatchedPhraseHit? {
        let cleanedTarget = token.trimmingCharacters(in: .punctuationCharacters).lowercased()
        guard cleanedTarget.count >= 2 else { return nil }

        let rawTokens = sentence
            .replacingOccurrences(of: "\n", with: " ")
            .split(separator: " ")
            .map { $0.trimmingCharacters(in: .punctuationCharacters).lowercased() }
            .filter { !$0.isEmpty }
        guard rawTokens.count >= 2 else { return nil }

        let hitIndices = rawTokens.indices.filter { rawTokens[$0] == cleanedTarget }
        guard let centerIdx = hitIndices.first else { return nil }

        let summaries = SyllabusLexiconService.shared.summaries

        // Check 4-word, 3-word, then 2-word windows containing `centerIdx` (longest match wins!)
        for winLen in [4, 3, 2] {
            let minStart = max(0, centerIdx - winLen + 1)
            let maxStart = min(centerIdx, rawTokens.count - winLen)
            guard minStart <= maxStart else { continue }

            for start in minStart...maxStart {
                let slice = Array(rawTokens[start..<(start + winLen)])
                let exactCandidate = slice.joined(separator: " ")
                let headLemmas = candidateLemmas(word: slice[0], in: sentence)
                var variants: [String] = [exactCandidate]
                for hl in headLemmas where hl != slice[0] {
                    variants.append(([hl] + slice.dropFirst()).joined(separator: " "))
                }

                for cand in variants {
                    if let sylHit = summaries[cand] {
                        return MatchedPhraseHit(
                            phrase: cand,
                            phonetic: sylHit.phonetic,
                            definition: sylHit.briefDefinition
                        )
                    }
                    if let builtIn = commonCollocationGlossary[cand] {
                        return MatchedPhraseHit(
                            phrase: cand,
                            phonetic: "",
                            definition: builtIn
                        )
                    }
                }
            }
        }
        return nil
    }

    static func lookup(token: String, inSentence sentence: String) -> WordLookupEntry {
        let cleaned = token.trimmingCharacters(in: .punctuationCharacters)
        let candidates = candidateLemmas(word: cleaned, in: sentence)
        let phraseHit = detectSurroundingPhrase(token: cleaned, inSentence: sentence)

        for candidate in candidates {
            if let sylHit = SyllabusLexiconService.shared.summary(for: candidate) {
                return WordLookupEntry(
                    surface: cleaned,
                    lemma: candidate,
                    phonetic: sylHit.phonetic,
                    definition: sylHit.briefDefinition,
                    matchedPhrase: phraseHit
                )
            }
            if let sqliteHit = queryECDICT(word: candidate) {
                return WordLookupEntry(
                    surface: cleaned,
                    lemma: candidate,
                    phonetic: sqliteHit.phonetic,
                    definition: sqliteHit.definition,
                    matchedPhrase: phraseHit
                )
            }
            if let hit = builtInGlossary[candidate] {
                return WordLookupEntry(
                    surface: cleaned,
                    lemma: candidate,
                    phonetic: hit.phonetic,
                    definition: hit.definition,
                    matchedPhrase: phraseHit
                )
            }
        }

        let primary = candidates.first ?? cleaned.lowercased()
        let morphHint = analyzeMorphology(of: primary)
        return WordLookupEntry(
            surface: cleaned,
            lemma: primary,
            phonetic: "",
            definition: "词干：\(primary) · \(morphHint)",
            matchedPhrase: phraseHit
        )
    }

    // MARK: - Offline Morphological & Orthographic Enricher for Out-of-Syllabus Collected Words

    static func enrichLexicalProfile(for rawLemma: String) -> LexicalFallbackProfile {
        let w = rawLemma.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let full = SyllabusLexiconService.shared.fullEntry(forLemma: w) {
            return LexicalFallbackProfile(
                etymology: full.etymology,
                derivatives: full.derivatives,
                lookAlikes: full.lookAlikes,
                synonyms: full.synonyms,
                collocations: full.collocations
            )
        }

        let etym = analyzeMorphology(of: w)
        let summaries = SyllabusLexiconService.shared.summaries
        let allLemmas = SyllabusLexiconService.shared.sortedAllLemmas

        let stem = w.count >= 6 ? String(w.prefix(max(5, w.count - 3))) : w
        var seenDerivs = Set<String>()
        var derivs: [VocabRelatedItem] = []
        if stem.count >= 4 {
            for lemma in allLemmas where lemma != w && !lemma.contains(" ") && lemma.hasPrefix(stem) {
                if let sum = summaries[lemma], !seenDerivs.contains(lemma) {
                    seenDerivs.insert(lemma)
                    derivs.append(VocabRelatedItem(word: lemma, meaning: sum.briefDefinition))
                    if derivs.count >= 4 { break }
                }
            }
        }
        if derivs.isEmpty {
            derivs = synthesizeInflectionHints(for: w)
        }

        var seenLooks = Set<String>()
        var looks: [VocabRelatedItem] = []
        let firstChar = w.first
        for lemma in allLemmas where lemma != w && !lemma.contains(" ") && !seenDerivs.contains(lemma) {
            if abs(lemma.count - w.count) <= 1, (lemma.first == firstChar || lemma.suffix(3) == w.suffix(3)) {
                if editDistance(w, lemma) <= 2, let sum = summaries[lemma], !seenLooks.contains(lemma) {
                    seenLooks.insert(lemma)
                    looks.append(VocabRelatedItem(word: lemma, meaning: sum.briefDefinition))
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

        let irregularVerbs: [String: String] = [
            "took": "take", "taken": "take", "gave": "give", "given": "give",
            "came": "come", "went": "go", "gone": "go", "made": "make",
            "kept": "keep", "put": "put", "brought": "bring", "led": "lead",
            "laid": "lay", "cast": "cast", "set": "set", "held": "hold"
        ]
        let lower = word.lowercased()
        if let irr = irregularVerbs[lower] {
            appendUnique(irr)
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
            let dropped = String(lower.dropLast(2))
            if dropped.count >= 4, let last = dropped.last, dropped.dropLast().last == last {
                appendUnique(String(dropped.dropLast()))
            }
        }
        if lower.hasSuffix("ing") && lower.count > 5 {
            let stem = String(lower.dropLast(3))
            appendUnique(stem)
            appendUnique(stem + "e")
            if stem.count >= 4, let last = stem.last, stem.dropLast().last == last {
                appendUnique(String(stem.dropLast()))
            }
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
