import Foundation

@main
struct VerifyCore {
    @MainActor
    static func main() throws {
        let fm = FileManager.default
        let bundleDir = URL(fileURLWithPath: fm.currentDirectoryPath)
            .appendingPathComponent("EnglishApp/Resources/SampleBundles")
        let files = try fm.contentsOfDirectory(at: bundleDir, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }

        assert(files.count == 4, "Expected 4 starter JSON bundles, found \(files.count)")

        let decoder = JSONDecoder()
        for url in files {
            let data = try Data(contentsOf: url)
            let doc = try decoder.decode(ArticleDocument.self, from: data)
            let sentenceIds = Set(doc.paragraphs.flatMap(\.sentences).map(\.id))
            for q in doc.allQuestions {
                assert(!q.acceptedAnswers.isEmpty, "Question \(q.number) in \(doc.id) has empty acceptedAnswers")
                for ev in q.evidenceSentenceIds {
                    assert(sentenceIds.contains(ev), "Broken evidenceSentenceId \(ev) in \(doc.id) Q\(q.number)")
                }
            }
            print("[PASS] Bundle verified: \(doc.id) (\(doc.sourceType.rawValue), \(doc.allQuestions.count) questions)")
        }

        // Verify AnswerEvaluator normalization
        assert(AnswerEvaluator.isCorrect(userAnswer: "  SOIL ", acceptedAnswers: ["soil"]))
        assert(AnswerEvaluator.isCorrect(userAnswer: "closed-loop", acceptedAnswers: ["closed loop"]))
        assert(!AnswerEvaluator.isCorrect(userAnswer: "", acceptedAnswers: ["soil"]))
        print("[PASS] AnswerEvaluator normalization checks passed")

        // Verify NLTagger lemmatization + glossary lookup
        let entry = DictionaryLookupService.lookup(
            token: "pesticides,",
            inSentence: "The crops require zero chemical pesticides."
        )
        assert(entry.lemma == "pesticide", "Expected lemma 'pesticide', got '\(entry.lemma)'")
        assert(entry.definition.contains("杀虫剂"), "Expected built-in glossary hit for 'pesticide'")
        print("[PASS] NLTagger lemmatization & lookup passed (\(entry.surface) -> \(entry.lemma))")

        // Verify EnglishDataStore multi-source occurrence aggregation & FSRS scheduling
        let tempStoreURL = fm.temporaryDirectory.appendingPathComponent("english_test_\(UUID().uuidString).json")
        defer { try? fm.removeItem(at: tempStoreURL) }
        let store = EnglishDataStore(customStorageURL: tempStoreURL)
        let s1 = ArticleSentence(id: "p2_s2", text: "Zero chemical pesticides.", audioStart: nil, audioEnd: nil)
        let s2 = ArticleSentence(id: "c1_s1", text: "Pesticide use dropped sharply.", audioStart: nil, audioEnd: nil)
        _ = store.captureWord(entry: entry, sourceTitle: "IELTS P1", sentence: s1, paragraphTranslation: "无需化学农药。")
        let aggregated = store.captureWord(entry: entry, sourceTitle: "CGTN News", sentence: s2, paragraphTranslation: "农药使用量大幅下降。")
        assert(aggregated.occurrences.count == 2, "Expected 2 occurrences aggregated under single lemma")
        store.reviewWord(lemma: "pesticide", grade: 3)

        let reloaded = EnglishDataStore(customStorageURL: tempStoreURL)
        assert(reloaded.vocabWords.first?.occurrences.count == 2, "Persisted JSON reload mismatch")
        assert(reloaded.vocabWords.first?.reviewCount == 1, "Expected reviewCount == 1 after grading")
        print("[PASS] EnglishDataStore multi-context persistence & FSRS review passed")

        print("ALL CORE VERIFICATION CHECKS PASSED.")
    }
}
