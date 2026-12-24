import Foundation

@main
struct VerifyCore {
    @MainActor
    static func main() throws {
        let fm = FileManager.default
        let bundleDir = URL(fileURLWithPath: fm.currentDirectoryPath)
            .appendingPathComponent("EnglishApp/Resources/SampleBundles")

        // 1. Verify Full Official Syllabus SQLite Database (12 Books, 37,389 Entries, 12,142 Unique 7-Dimension Headwords & Phrases)
        let dbURL = bundleDir.appendingPathComponent("syllabus_lexicon.sqlite")
        assert(fm.fileExists(atPath: dbURL.path), "Missing syllabus_lexicon.sqlite at \(dbURL.path)")

        let lexicon = SyllabusLexiconService(customDatabaseURL: dbURL)
        let wordBooks = lexicon.books.filter { $0.kind == .word }
        let phraseBooks = lexicon.books.filter { $0.kind == .phrase }
        assert(wordBooks.count == 8 && phraseBooks.count == 4, "Expected 8 word + 4 phrase books, got \(wordBooks.count) + \(phraseBooks.count)")
        assert(lexicon.summaries.count == 12_142, "Expected 12,142 unique 7-dimension headwords/phrases, got \(lexicon.summaries.count)")
        assert(lexicon.totalBookWordCount == 37_389, "Expected 37,389 total official syllabus entries, got \(lexicon.totalBookWordCount)")

        let expectedCounts: [String: Int] = [
            "gk_core": 3637,
            "gk_writing": 1212,
            "cet4_core": 4754,
            "cet6_academic": 6014,
            "ky_core": 6296,
            "ky_polysemy": 1367,
            "ielts_synonym": 6474,
            "toefl_academic": 6175,
            "phrase_gk": 320,
            "phrase_cet": 360,
            "phrase_ky": 420,
            "phrase_ielts": 360
        ]
        for (bookId, exp) in expectedCounts {
            let actual = lexicon.lemmas(inBook: bookId).count
            assert(actual == exp, "Expected \(exp) entries in \(bookId), got \(actual)")
        }

        // Verify 7-dimension hydration across representative headwords & phrases in every stage
        let sampleChecks = [
            ("gk_core", "acknowledge"),
            ("cet4_core", "allocate"),
            ("cet6_academic", "simultaneous"),
            ("ky_core", "scrutiny"),
            ("ky_core", "substantiate"),
            ("ky_polysemy", "address"),
            ("ielts_synonym", "mitigate"),
            ("toefl_academic", "photosynthesis"),
            ("phrase_gk", "take advantage of"),
            ("phrase_ky", "be subject to")
        ]
        for (bid, lem) in sampleChecks {
            guard let full = lexicon.hydrateVocabWord(bookId: bid, lemma: lem, progress: nil) else {
                fatalError("Failed to hydrate \(bid)_\(lem)")
            }
            assert(!full.briefDefinition.isEmpty, "Empty briefDefinition for \(lem)")
            assert(!full.etymology.isEmpty, "Empty etymology for \(lem)")
            assert(!full.derivatives.isEmpty, "Empty derivatives for \(lem)")
            assert(!full.lookAlikes.isEmpty, "Empty lookAlikes for \(lem)")
            assert(!full.synonyms.isEmpty, "Empty synonyms for \(lem)")
            assert(!full.collocations.isEmpty, "Empty collocations for \(lem)")
            assert(!full.examples.isEmpty, "Empty examples for \(lem)")
        }

        // Verify Schema v6 Delta Progress Persistence & wordId parsing with underscores
        let tmpStoreURL = fm.temporaryDirectory.appendingPathComponent("verify_english_v6_\(UUID().uuidString).json")
        defer { try? fm.removeItem(at: tmpStoreURL) }
        let store = EnglishDataStore(customStorageURL: tmpStoreURL, seedFromBundle: false)
        store.catalogBooks = lexicon.books
        let parsed = store.parseWordId("ky_core_simultaneous")
        assert(parsed?.bookId == "ky_core" && parsed?.lemma == "simultaneous", "Failed parseWordId for ky_core_simultaneous")
        let parsedPhrase = store.parseWordId("phrase_ky_be subject to")
        assert(parsedPhrase?.bookId == "phrase_ky" && parsedPhrase?.lemma == "be subject to", "Failed parseWordId for phrase_ky_be subject to")
        store.markWordMastered(id: "ky_core_simultaneous")
        store.toggleStar(wordId: "cet6_academic_spontaneous")
        assert(fm.fileExists(atPath: tmpStoreURL.path), "Expected delta progress JSON saved")
        let savedBytes = (try? Data(contentsOf: tmpStoreURL).count) ?? 0
        assert(savedBytes > 0 && savedBytes < 10_000, "Expected tiny delta JSON (<10KB), got \(savedBytes) bytes")

        print("[PASS] Official Full-Scale Syllabus SQLite verified: 12 books, \(lexicon.totalBookWordCount) syllabus entries, \(lexicon.summaries.count) unique 7-dimension headwords/phrases (delta persistence \(savedBytes) B).")

        // 2. Verify 12 Grammar Modules & 36 Masterclass Chapters
        let grammarData = try Data(contentsOf: bundleDir.appendingPathComponent("grammar_compendium.json"))
        let grammarCats = try JSONDecoder().decode([GrammarCategory].self, from: grammarData)
        let topicCount = grammarCats.reduce(0) { $0 + $1.topics.count }
        assert(grammarCats.count == 12 && topicCount == 36, "Expected 12 modules & 36 chapters, got \(grammarCats.count) / \(topicCount)")
        for cat in grammarCats {
            for t in cat.topics {
                assert(!(t.deepDive ?? "").isEmpty, "Missing deepDive in \(t.id)")
                assert(t.comparisonTable != nil, "Missing comparisonTable in \(t.id)")
                assert(!t.mistakes.isEmpty, "Missing mistakes in \(t.id)")
                assert(t.quiz != nil, "Missing quiz in \(t.id)")
            }
        }
        print("[PASS] Grammar Masterclass Encyclopedia verified: \(grammarCats.count) modules, \(topicCount) chapters.")

        // 3. Verify 2007–2025 Kaoyan I (171 sections / 988 Qs) + 2010–2025 Kaoyan II (144 sections / 768 Qs) + 15 CET-4/6 & IELTS = 330 Papers
        let skip: Set<String> = ["vocab_catalog.json", "grammar_compendium.json"]
        let examFiles = try fm.contentsOfDirectory(at: bundleDir, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" && !skip.contains($0.lastPathComponent) }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }

        let decoder = JSONDecoder()
        var allDocs: [ArticleDocument] = []
        for url in examFiles {
            let data = try Data(contentsOf: url)
            if let multi = try? decoder.decode([ArticleDocument].self, from: data) {
                allDocs.append(contentsOf: multi)
            } else {
                let single = try decoder.decode(ArticleDocument.self, from: data)
                allDocs.append(single)
            }
        }

        let kaoyan1Docs = allDocs.filter { $0.sourceType == .kaoyan }
        let kaoyan1Years = Set(kaoyan1Docs.map(\.year))
        let kaoyan1QuestionCount = kaoyan1Docs.reduce(0) { $0 + $1.allQuestions.count }
        assert(kaoyan1Years == Set(2007...2025), "Expected all 19 Kaoyan I years 2007..2025, got \(kaoyan1Years.sorted())")
        assert(kaoyan1Docs.count == 171, "Expected 171 Kaoyan I sections (19*9), got \(kaoyan1Docs.count)")
        assert(kaoyan1QuestionCount == 988, "Expected 988 Kaoyan I questions (19*52), got \(kaoyan1QuestionCount)")

        let kaoyan2Docs = allDocs.filter { $0.sourceType == .kaoyan2 }
        let kaoyan2Years = Set(kaoyan2Docs.map(\.year))
        let kaoyan2QuestionCount = kaoyan2Docs.reduce(0) { $0 + $1.allQuestions.count }
        assert(kaoyan2Years == Set(2010...2025), "Expected all 16 Kaoyan II years 2010..2025, got \(kaoyan2Years.sorted())")
        assert(kaoyan2Docs.count == 144, "Expected 144 Kaoyan II sections (16*9), got \(kaoyan2Docs.count)")
        assert(kaoyan2QuestionCount == 768, "Expected 768 Kaoyan II questions (16*48), got \(kaoyan2QuestionCount)")

        assert(allDocs.count == 330, "Expected 330 total exam papers (171 Kaoyan I + 144 Kaoyan II + 15 CET/IELTS), got \(allDocs.count)")

        for doc in allDocs {
            assert(!doc.sectionBadge.isEmpty && !doc.sectionName.isEmpty, "Missing section badge/name in \(doc.id)")
            assert(!doc.paragraphs.isEmpty, "Empty paragraphs in \(doc.id)")
            for para in doc.paragraphs {
                assert(!para.translation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty translation in \(doc.id) \(para.id)")
            }
            let sids = Set(doc.paragraphs.flatMap(\.sentences).map(\.id))
            for q in doc.allQuestions {
                assert(!q.explanation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty explanation in \(doc.id) Q\(q.number)")
                for ev in q.evidenceSentenceIds {
                    assert(sids.contains(ev), "Broken evidenceSentenceId \(ev) in \(doc.id) Q\(q.number)")
                }
            }
        }
        print("[PASS] Authentic Kaoyan I (\(kaoyan1Docs.count) sections, \(kaoyan1QuestionCount) Qs) + Kaoyan II (\(kaoyan2Docs.count) sections, \(kaoyan2QuestionCount) Qs) verified (\(allDocs.count) total papers).")

        // 4. Verify Offline Syllabus Lookup, Morphological Enricher & SemVer Comparator
        let hit = DictionaryLookupService.lookup(token: "scrutinizing", inSentence: "Regulators are scrutinizing small mergers.")
        assert(hit.lemma == "scrutinize", "Expected lemma scrutinize, got \(hit.lemma)")
        assert(!hit.phonetic.isEmpty, "Expected IPA phonetic from syllabus lexicon for scrutinize")
        assert(GitHubUpdateChecker.isRemoteNewer(remoteTag: "v0.9.0", localVersion: "0.8.0") == true)
        assert(GitHubUpdateChecker.isRemoteNewer(remoteTag: "v0.8.0", localVersion: "0.8.0") == false)
        assert(AnswerEvaluator.isCorrect(userAnswer: "[mastered]", acceptedAnswers: ["已对照参考译文"]) == true)
        print("[PASS] Offline 12,142-headword syllabus lookup, morphological enricher & GitHub SemVer comparator verified.")

        print("ALL v0.8.0 CORE VERIFICATION CHECKS PASSED.")
    }
}
