import Foundation

@main
struct VerifyCore {
    @MainActor
    static func main() throws {
        let fm = FileManager.default
        let bundleDir = URL(fileURLWithPath: fm.currentDirectoryPath)
            .appendingPathComponent("EnglishApp/Resources/SampleBundles")

        let vocabData = try Data(contentsOf: bundleDir.appendingPathComponent("vocab_packs.json"))
        let seeds = try JSONDecoder().decode([SeedVocabItem].self, from: vocabData)
        assert(seeds.count == 30, "Expected 30 seed vocab items, got \(seeds.count)")
        for cat in [VocabDeckCategory.gaokao, .cetKaoyan, .toeflIelts] {
            let count = seeds.filter { $0.category == cat }.count
            assert(count == 10, "Expected 10 words in \(cat.rawValue)")
        }
        print("[PASS] Vocabulary packs verified (30 exam words: Gaokao / CET-Kaoyan / TOEFL-IELTS)")

        let grammarData = try Data(contentsOf: bundleDir.appendingPathComponent("grammar_compendium.json"))
        let grammarCats = try JSONDecoder().decode([GrammarCategory].self, from: grammarData)
        let topicCount = grammarCats.reduce(0) { $0 + $1.topics.count }
        assert(grammarCats.count == 6 && topicCount == 18, "Expected 6 categories and 18 topics")
        print("[PASS] Grammar compendium verified (6 categories, 18 detailed topics)")

        let examFiles = try fm.contentsOfDirectory(at: bundleDir, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" && !$0.lastPathComponent.contains("vocab_") && !$0.lastPathComponent.contains("grammar_") }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        assert(examFiles.count == 5, "Expected 5 exam JSON papers, found \(examFiles.count)")
        for url in examFiles {
            let doc = try JSONDecoder().decode(ArticleDocument.self, from: Data(contentsOf: url))
            let sids = Set(doc.paragraphs.flatMap(\.sentences).map(\.id))
            for q in doc.allQuestions {
                for ev in q.evidenceSentenceIds {
                    assert(sids.contains(ev), "Broken evidenceSentenceId \(ev) in \(doc.id)")
                }
            }
            print("[PASS] Exam paper verified: \(doc.id) [\(doc.sourceType.rawValue)]")
        }

        print("ALL v0.2.0 CORE VERIFICATION CHECKS PASSED.")
    }
}
