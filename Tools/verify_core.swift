import Foundation

@main
struct VerifyCore {
    @MainActor
    static func main() throws {
        let fm = FileManager.default
        let bundleDir = URL(fileURLWithPath: fm.currentDirectoryPath)
            .appendingPathComponent("EnglishApp/Resources/SampleBundles")
        let figDir = bundleDir.appendingPathComponent("ExamFigures")

        // 1. Verify Full Official Syllabus SQLite Database & Deduplicated POS Definitions
        let dbURL = bundleDir.appendingPathComponent("syllabus_lexicon.sqlite")
        assert(fm.fileExists(atPath: dbURL.path), "Missing syllabus_lexicon.sqlite")

        let lexicon = SyllabusLexiconService(customDatabaseURL: dbURL)
        let wordBooks = lexicon.books.filter { $0.kind == .word }
        let phraseBooks = lexicon.books.filter { $0.kind == .phrase }
        assert(wordBooks.count == 8 && phraseBooks.count == 4, "Expected 8 word + 4 phrase books")
        assert(lexicon.summaries.count == 12_142, "Expected 12,142 unique headwords/phrases, got \(lexicon.summaries.count)")
        assert(lexicon.totalBookWordCount == 37_389, "Expected 37,389 syllabus entries, got \(lexicon.totalBookWordCount)")

        if let spec = lexicon.summary(for: "speculate") {
            let vCount = spec.briefDefinition.components(separatedBy: "v.").count - 1
            assert(vCount <= 1, "Expected deduplicated POS 'v.' in speculate, got: \(spec.briefDefinition)")
        }
        print("[PASS] Official Syllabus SQLite verified: 12 books, \(lexicon.totalBookWordCount) entries, \(lexicon.summaries.count) unique 7-dim headwords (POS definitions deduplicated).")

        // 2. Verify 12 Grammar Modules, 36 Deepened Chapters & 180 Graded Mock Drill Questions
        let grammarData = try Data(contentsOf: bundleDir.appendingPathComponent("grammar_compendium.json"))
        let grammarCats = try JSONDecoder().decode([GrammarCategory].self, from: grammarData)
        let topicCount = grammarCats.reduce(0) { $0 + $1.topics.count }
        let totalQuizzes = grammarCats.reduce(0) { acc, cat in
            acc + cat.topics.reduce(0) { $0 + $1.allQuizzes.count }
        }
        assert(grammarCats.count == 12 && topicCount == 36, "Expected 12 modules & 36 chapters")
        assert(totalQuizzes == 180, "Expected 180 graded grammar mock drills (36 * 5), got \(totalQuizzes)")
        for cat in grammarCats {
            for t in cat.topics {
                assert(!(t.deepDive ?? "").isEmpty, "Missing deepDive in \(t.id)")
                assert(!(t.longSentenceStrategy ?? "").isEmpty, "Missing longSentenceStrategy in \(t.id)")
                assert(t.comparisonTable != nil, "Missing comparisonTable in \(t.id)")
                assert(!t.mistakes.isEmpty, "Missing mistakes in \(t.id)")
                assert(t.allQuizzes.count == 5, "Expected 5 quizzes in \(t.id), got \(t.allQuizzes.count)")
            }
        }
        print("[PASS] Grammar Masterclass & Mock Drill Bank verified: \(grammarCats.count) modules, \(topicCount) chapters, \(totalQuizzes) graded mock questions.")

        // 3. Verify 330 Exam Papers, Zero Leaked ReferenceAnswer Tags, Framed Letter Boxes & 35 Authentic Exam Figures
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
        assert(allDocs.count == 330, "Expected 330 total exam papers, got \(allDocs.count)")

        var framedCount = 0
        var figureLinkedCount = 0
        for doc in allDocs {
            assert(!doc.paragraphs.isEmpty, "Empty paragraphs in \(doc.id)")
            let fullText = doc.paragraphs.flatMap(\.sentences).map(\.text).joined(separator: " ")
            assert(!fullText.contains("ReferenceAnswer") && !fullText.contains("【参考范文"), "Leaked ReferenceAnswer in \(doc.id)")

            for para in doc.paragraphs {
                assert(!para.translation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty translation in \(doc.id) \(para.id)")
                if para.isFramedBox == true {
                    framedCount += 1
                }
                if let fig = para.imageFilename, !fig.isEmpty {
                    let figPath = figDir.appendingPathComponent(fig).path
                    assert(fm.fileExists(atPath: figPath), "Missing bundled exam figure \(fig) for \(doc.id)")
                    figureLinkedCount += 1
                }
            }

            let sids = Set(doc.paragraphs.flatMap(\.sentences).map(\.id))
            for q in doc.allQuestions {
                assert(!q.explanation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty explanation in \(doc.id) Q\(q.number)")
                for ev in q.evidenceSentenceIds {
                    assert(sids.contains(ev), "Broken evidenceSentenceId \(ev) in \(doc.id) Q\(q.number)")
                }
            }
        }
        assert(framedCount >= 2, "Expected framed incoming letter boxes in Kaoyan Part A, got \(framedCount)")
        assert(figureLinkedCount == 35, "Expected 35 embedded Kaoyan I & II Writing Part B figures, got \(figureLinkedCount)")
        print("[PASS] 330 Exam Papers verified: 0 prompt leaks, \(framedCount) framed letter boxes, \(figureLinkedCount) authentic Writing figures verified on disk.")

        // 4. Verify Schema v7 iCloud Folder Bidirectional Non-Destructive Merge
        let tmpA = fm.temporaryDirectory.appendingPathComponent("verify_v7_a_\(UUID().uuidString).json")
        let tmpCloudDir = fm.temporaryDirectory.appendingPathComponent("verify_icloud_dir_\(UUID().uuidString)", isDirectory: true)
        defer {
            try? fm.removeItem(at: tmpA)
            try? fm.removeItem(at: tmpCloudDir)
        }
        let storeA = EnglishDataStore(customStorageURL: tmpA, seedFromBundle: false)
        storeA.catalogBooks = lexicon.books
        storeA.markWordMastered(id: "ky_core_simultaneous")
        storeA.recordGrammarQuizSelection(quizId: "g01_1_q1", optionIndex: 2)

        var remoteSnap = EnglishPersistedSnapshot()
        remoteSnap.wordProgress["cet6_academic_spontaneous"] = WordProgressRecord(isStarred: true, reviewCount: 3)
        remoteSnap.grammarQuizRecords["g10_1_q2"] = 1
        storeA.mergeRemoteSnapshot(remoteSnap, applyLocallyWithoutCloudLoop: true)
        assert(storeA.wordProgress["ky_core_simultaneous"]?.isMastered == true, "Lost local mastered word during merge")
        assert(storeA.wordProgress["cet6_academic_spontaneous"]?.isStarred == true, "Failed to merge remote starred word")
        assert(storeA.grammarQuizRecords.count == 2, "Failed to merge grammar quiz records")
        assert(storeA.isLemmaInNotebook("spontaneous") == true, "Expected spontaneous in notebook lookup set")

        let hit = DictionaryLookupService.lookup(token: "speculating", inSentence: "A cynic might be speculating about the motives.")
        assert(hit.lemma == "speculate", "Expected lemma speculate, got \(hit.lemma)")
        assert(GitHubUpdateChecker.isRemoteNewer(remoteTag: "v1.0.0", localVersion: "0.9.0") == true)
        print("[PASS] Schema v7 iCloud folder snapshot merge, notebook passage detector & lookup verified.")

        print("ALL v0.9.0 CORE VERIFICATION CHECKS PASSED.")
    }
}
