import Foundation

@main
struct VerifyCore {
    @MainActor
    static func main() throws {
        let fm = FileManager.default
        let bundleDir = URL(fileURLWithPath: fm.currentDirectoryPath)
            .appendingPathComponent("EnglishApp/Resources/SampleBundles")

        // 1. Verify 12 Books (8 WordBooks + 4 PhraseBooks) & 424 Rich 7-Dimension Entries
        let vocabData = try Data(contentsOf: bundleDir.appendingPathComponent("vocab_catalog.json"))
        let catalog = try JSONDecoder().decode(VocabCatalogPayload.self, from: vocabData)
        let wordBooks = catalog.books.filter { $0.kind == .word }
        let phraseBooks = catalog.books.filter { $0.kind == .phrase }
        assert(wordBooks.count == 8 && phraseBooks.count == 4, "Expected 8 word + 4 phrase books")
        assert(catalog.words.count == 424, "Expected 424 rich 7-dimension words+phrases, got \(catalog.words.count)")

        var seenWordKeys = Set<String>()
        for entry in catalog.words {
            let key = "\(entry.bookId)_\(entry.lemma.lowercased())"
            assert(!seenWordKeys.contains(key), "Duplicate catalog word key: \(key)")
            seenWordKeys.insert(key)
            assert(!entry.briefDefinition.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Missing briefDefinition in \(key)")
            assert(!entry.etymology.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Missing etymology in \(key)")
            assert(!entry.derivatives.isEmpty, "Missing derivatives in \(key)")
            assert(!entry.lookAlikes.isEmpty, "Missing lookAlikes in \(key)")
            assert(!entry.synonyms.isEmpty, "Missing synonyms in \(key)")
            assert(!entry.collocations.isEmpty, "Missing collocations in \(key)")
            assert(entry.examples.count >= 2, "Expected >=2 bilingual examples in \(key)")
        }
        print("[PASS] 7-Dimension Vocab & Phrase Desk verified: \(wordBooks.count) WordBooks + \(phraseBooks.count) PhraseBooks (\(catalog.words.count) entries, 100% with meaning, etymology, derivatives, look-alikes, synonyms, collocations & >=2 bilingual examples).")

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

        // 4. Verify Offline Catalog Lookup, Morphological Enricher & SemVer Comparator
        let hit = DictionaryLookupService.lookup(token: "scrutinizing", inSentence: "Regulators are scrutinizing small mergers.")
        assert(hit.lemma == "scrutinize", "Expected lemma scrutinize, got \(hit.lemma)")
        assert(GitHubUpdateChecker.isRemoteNewer(remoteTag: "v0.8.0", localVersion: "0.7.0") == true)
        assert(GitHubUpdateChecker.isRemoteNewer(remoteTag: "v0.7.0", localVersion: "0.7.0") == false)
        assert(AnswerEvaluator.isCorrect(userAnswer: "[mastered]", acceptedAnswers: ["已对照参考译文"]) == true)
        print("[PASS] Offline dictionary lookup, morphological enricher & GitHub SemVer comparator verified.")

        print("ALL v0.7.0 CORE VERIFICATION CHECKS PASSED.")
    }
}
