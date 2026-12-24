import Foundation

@main
struct VerifyCore {
    @MainActor
    static func main() throws {
        let fm = FileManager.default
        let bundleDir = URL(fileURLWithPath: fm.currentDirectoryPath)
            .appendingPathComponent("EnglishApp/Resources/SampleBundles")

        // 1. Verify 8 WordBooks & 125 Words across 4 Stages
        let vocabData = try Data(contentsOf: bundleDir.appendingPathComponent("vocab_catalog.json"))
        let catalog = try JSONDecoder().decode(VocabCatalogPayload.self, from: vocabData)
        assert(catalog.books.count == 8, "Expected 8 wordbooks, got \(catalog.books.count)")
        assert(catalog.words.count >= 120, "Expected >=120 seed words, got \(catalog.words.count)")
        for stage in [VocabStage.gaokao, .cet, .kaoyan, .toeflIelts] {
            let count = catalog.books.filter { $0.stage == stage }.count
            assert(count == 2, "Expected 2 wordbooks in stage \(stage.rawValue), got \(count)")
        }
        print("[PASS] Vocab catalog verified: \(catalog.books.count) WordBooks, \(catalog.words.count) words across 4 stages.")

        // 2. Verify 10 Grammar Modules & 30 Detailed Chapters
        let grammarData = try Data(contentsOf: bundleDir.appendingPathComponent("grammar_compendium.json"))
        let grammarCats = try JSONDecoder().decode([GrammarCategory].self, from: grammarData)
        let topicCount = grammarCats.reduce(0) { $0 + $1.topics.count }
        assert(grammarCats.count == 10 && topicCount == 30, "Expected 10 modules & 30 chapters, got \(grammarCats.count) / \(topicCount)")
        for cat in grammarCats {
            for t in cat.topics {
                assert(t.comparisonTable != nil, "Missing comparisonTable in \(t.id)")
                assert(!t.mistakes.isEmpty, "Missing mistake diagnostics in \(t.id)")
                assert(t.quiz != nil, "Missing quiz in \(t.id)")
            }
        }
        print("[PASS] Grammar encyclopedia verified: \(grammarCats.count) modules, \(topicCount) textbook-grade chapters.")

        // 3. Verify 12 Chronological Multi-Year Exam Papers (2025 -> 2023)
        let skip: Set<String> = ["vocab_catalog.json", "grammar_compendium.json"]
        let examFiles = try fm.contentsOfDirectory(at: bundleDir, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" && !skip.contains($0.lastPathComponent) }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        assert(examFiles.count == 12, "Expected 12 chronological exam papers, found \(examFiles.count)")
        var yearsFound = Set<Int>()
        for url in examFiles {
            let doc = try JSONDecoder().decode(ArticleDocument.self, from: Data(contentsOf: url))
            yearsFound.insert(doc.year)
            let sids = Set(doc.paragraphs.flatMap(\.sentences).map(\.id))
            for q in doc.allQuestions {
                for ev in q.evidenceSentenceIds {
                    assert(sids.contains(ev), "Broken evidenceSentenceId \(ev) in \(doc.id)")
                }
            }
        }
        assert(yearsFound == Set([2023, 2024, 2025]), "Expected years 2023..2025, got \(yearsFound)")
        print("[PASS] Multi-year exam bank verified: \(examFiles.count) papers across years \(yearsFound.sorted(by: >)).")

        // 4. Verify Lemmatization under English tagger
        let hit = DictionaryLookupService.lookup(token: "fissures", inSentence: "Tiny fissures open when seawater seeps in.")
        assert(hit.lemma == "fissure", "Expected lemma 'fissure', got \(hit.lemma)")
        print("[PASS] NLTagger English lemmatization verified.")

        print("ALL v0.3.0 CORE VERIFICATION CHECKS PASSED.")
    }
}
