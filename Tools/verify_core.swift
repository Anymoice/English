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

        // 3. Verify 2007–2025 Full 19-Year Kaoyan English I Bank (171 sections, 988 questions) + 15 CET-4/6 & IELTS Papers = 186 Papers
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

        let kaoyanDocs = allDocs.filter { $0.sourceType == .kaoyan }
        let kaoyanYears = Set(kaoyanDocs.map(\.year))
        let kaoyanQuestionCount = kaoyanDocs.reduce(0) { $0 + $1.allQuestions.count }
        assert(kaoyanYears == Set(2007...2025), "Expected all 19 years 2007..2025, got \(kaoyanYears.sorted())")
        assert(kaoyanDocs.count == 171, "Expected 171 authentic Kaoyan sections (19*9), got \(kaoyanDocs.count)")
        assert(kaoyanQuestionCount == 988, "Expected 988 authentic Kaoyan questions (19*52), got \(kaoyanQuestionCount)")
        assert(allDocs.count == 186, "Expected 186 total exam papers (171 Kaoyan + 15 CET/IELTS), got \(allDocs.count)")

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
        print("[PASS] Authentic 2007–2025 Kaoyan English I Bank verified: \(kaoyanDocs.count) sections, \(kaoyanQuestionCount) questions across 19 years (\(allDocs.count) total papers).")

        // 4. Verify GitHub Semantic Version Comparator & Subjective Evaluator
        assert(GitHubUpdateChecker.isRemoteNewer(remoteTag: "v0.6.0", localVersion: "0.5.0") == true)
        assert(GitHubUpdateChecker.isRemoteNewer(remoteTag: "v0.5.0", localVersion: "0.5.0") == false)
        assert(AnswerEvaluator.isCorrect(userAnswer: "[mastered]", acceptedAnswers: ["已对照参考译文"]) == true)
        assert(AnswerEvaluator.isCorrect(userAnswer: "[review]", acceptedAnswers: ["已对照参考译文"]) == false)
        print("[PASS] GitHub SemVer update comparator & subjective self-evaluator verified.")

        print("ALL v0.5.0 CORE VERIFICATION CHECKS PASSED.")
    }
}
