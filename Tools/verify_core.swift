import Foundation

@main
struct VerifyCore {
    @MainActor
    static func main() throws {
        let fm = FileManager.default
        let bundleDir = URL(fileURLWithPath: fm.currentDirectoryPath)
            .appendingPathComponent("EnglishApp/Resources/SampleBundles")

        // 1. Verify 12 Books (8 WordBooks + 4 PhraseBooks) & 176 Items
        let vocabData = try Data(contentsOf: bundleDir.appendingPathComponent("vocab_catalog.json"))
        let catalog = try JSONDecoder().decode(VocabCatalogPayload.self, from: vocabData)
        let wordBooks = catalog.books.filter { $0.kind == .word }
        let phraseBooks = catalog.books.filter { $0.kind == .phrase }
        assert(wordBooks.count == 8 && phraseBooks.count == 4, "Expected 8 word + 4 phrase books")
        assert(catalog.words.count == 176, "Expected 176 words+phrases, got \(catalog.words.count)")
        print("[PASS] Vocab & Phrase Desk verified: \(wordBooks.count) WordBooks + \(phraseBooks.count) PhraseBooks (\(catalog.words.count) entries).")

        // 2. Verify 12 Grammar Modules & 36 Masterclass Chapters (all with deepDive, table, mistakes, quiz)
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

        // 3. Verify 24 Multi-Year Section Exam Papers (2025 -> 2022)
        let skip: Set<String> = ["vocab_catalog.json", "grammar_compendium.json"]
        let examFiles = try fm.contentsOfDirectory(at: bundleDir, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" && !skip.contains($0.lastPathComponent) }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        assert(examFiles.count == 24, "Expected 24 multi-year section papers, found \(examFiles.count)")
        var yearsFound = Set<Int>()
        for url in examFiles {
            let doc = try JSONDecoder().decode(ArticleDocument.self, from: Data(contentsOf: url))
            yearsFound.insert(doc.year)
            assert(!doc.sectionBadge.isEmpty && !doc.sectionName.isEmpty, "Missing section badge/name in \(doc.id)")
            let sids = Set(doc.paragraphs.flatMap(\.sentences).map(\.id))
            for q in doc.allQuestions {
                for ev in q.evidenceSentenceIds {
                    assert(sids.contains(ev), "Broken evidenceSentenceId \(ev) in \(doc.id)")
                }
            }
        }
        assert(yearsFound == Set([2022, 2023, 2024, 2025]), "Expected years 2022..2025, got \(yearsFound)")
        print("[PASS] Split-Sidebar Multi-Year Exam Bank verified: \(examFiles.count) section papers across \(yearsFound.sorted(by: >)).")

        // 4. Verify GitHub Semantic Version Comparator
        assert(GitHubUpdateChecker.isRemoteNewer(remoteTag: "v0.5.0", localVersion: "0.4.0") == true)
        assert(GitHubUpdateChecker.isRemoteNewer(remoteTag: "v0.4.0", localVersion: "0.4.0") == false)
        assert(GitHubUpdateChecker.isRemoteNewer(remoteTag: "v0.3.0", localVersion: "0.4.0") == false)
        print("[PASS] GitHub SemVer update comparator verified.")

        print("ALL v0.4.0 CORE VERIFICATION CHECKS PASSED.")
    }
}
