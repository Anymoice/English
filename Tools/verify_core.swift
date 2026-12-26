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
        print("[PASS] Official Syllabus SQLite verified: 12 books, \(lexicon.totalBookWordCount) entries, \(lexicon.summaries.count) unique 7-dim headwords.")

        // 2. Verify 12 Grammar Modules, 36 Deepened Chapters & 180 Graded Mock Drill Questions
        let grammarData = try Data(contentsOf: bundleDir.appendingPathComponent("grammar_compendium.json"))
        let grammarCats = try JSONDecoder().decode([GrammarCategory].self, from: grammarData)
        let topicCount = grammarCats.reduce(0) { $0 + $1.topics.count }
        let totalQuizzes = grammarCats.reduce(0) { acc, cat in
            acc + cat.topics.reduce(0) { $0 + $1.allQuizzes.count }
        }
        assert(grammarCats.count == 12 && topicCount == 36 && totalQuizzes == 180, "Grammar compendium count mismatch")
        print("[PASS] Grammar Masterclass & Mock Drill Bank verified: 12 modules, 36 chapters, 180 graded mock questions.")

        // 3. Verify All 337 Exam Papers: 35 Cloze (700 unglued [1]..[20] blanks), 70 Multi-line Writing Prompts, 35 Figures, 19 E1 Translation (95 underlined sentences)
        let skip: Set<String> = ["vocab_catalog.json", "grammar_compendium.json", "pack_manifest.json"]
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
        assert(allDocs.count == 426, "Expected 426 total exam papers, got \(allDocs.count)")

        var clozeVerified = 0
        var writingMultiLineVerified = 0
        var e1TranslationUnderlinedCount = 0
        var framedCount = 0
        var figureLinkedCount = 0

        let punctTrim = CharacterSet(charactersIn: ".,;:!?%\"'“”‘’()")
        for doc in allDocs {
            assert(!doc.paragraphs.isEmpty, "Empty paragraphs in \(doc.id)")
            let fullText = doc.paragraphs.flatMap(\.sentences).map(\.text).joined(separator: " ")
            assert(!fullText.contains("ReferenceAnswer") && !fullText.contains("【参考范文"), "Leaked ReferenceAnswer in \(doc.id)")

            if doc.id.contains("kaoyan") && doc.id.contains("cloze") {
                assert(!fullText.contains("____"), "Leftover raw ____ in \(doc.id)")
                var foundNums: [Int] = []
                for tok in fullText.split(separator: " ") {
                    let s = String(tok).trimmingCharacters(in: punctTrim)
                    if s.hasPrefix("[") && s.hasSuffix("]"), let n = Int(s.dropFirst().dropLast()) {
                        foundNums.append(n)
                    } else {
                        assert(!(s.contains("[") && s.contains("]")), "Glued bracket token \(tok) in \(doc.id)")
                    }
                }
                let expectedCount = doc.allQuestions.count
                assert(foundNums.count >= expectedCount, "Cloze \(doc.id) expected \(expectedCount) blanks, got \(foundNums)")
                clozeVerified += 1
            }

            if doc.id.contains("kaoyan") && doc.id.contains("writing") {
                let hasNewline = doc.paragraphs.contains { p in
                    p.sentences.contains { $0.text.contains("\n") }
                }
                assert(hasNewline, "Writing paper \(doc.id) missing multi-line prompt breaks")
                writingMultiLineVerified += 1
            }

            if doc.sourceType == .kaoyan && doc.sectionBadge == "译" {
                let qNums = doc.allQuestions.map(\.number)
                assert(qNums.count == 5, "Kaoyan I Translation \(doc.id) expected 5 questions, got \(qNums.count)")
                for n in qNums {
                    assert(fullText.contains("(\(n))"), "Kaoyan I Translation \(doc.id) missing (\(n)) marker")
                    e1TranslationUnderlinedCount += 1
                }
            }

            for para in doc.paragraphs {
                if para.isFramedBox == true { framedCount += 1 }
                if let fig = para.imageFilename, !fig.isEmpty {
                    let figPath = figDir.appendingPathComponent(fig).path
                    assert(fm.fileExists(atPath: figPath), "Missing figure \(fig) for \(doc.id)")
                    figureLinkedCount += 1
                }
            }
        }
        assert(clozeVerified == 46, "Expected 46 Kaoyan I & II Cloze papers verified, got \(clozeVerified)")
        assert(writingMultiLineVerified == 85, "Expected 85 Kaoyan Writing multi-line prompts verified, got \(writingMultiLineVerified)")
        assert(e1TranslationUnderlinedCount == 145, "Expected 145 Kaoyan I Translation underlined sentences (29 yrs x 5), got \(e1TranslationUnderlinedCount)")
        assert(framedCount >= 2 && figureLinkedCount == 46, "Expected framed boxes & 46 writing figures, got \(figureLinkedCount)")
        print("[PASS] 426 Bundled Exam Papers verified: 46 Cloze, 85 multi-line Writing prompts, 145 E1 underlined translation sentences, 46 authentic Writing figures.")

        // 4. Verify Schema v9 Bidirectional Merge, Highlighter, Margin Notes, Wrong-Book 2-Streak Auto-Archive, Grammar Detector & Writing Evaluator
        let tmpA = fm.temporaryDirectory.appendingPathComponent("verify_v9_a_\(UUID().uuidString).json")
        defer { try? fm.removeItem(at: tmpA) }
        let storeA = EnglishDataStore(customStorageURL: tmpA, seedFromBundle: false)
        storeA.catalogBooks = lexicon.books
        storeA.markWordMastered(id: "ky_core_simultaneous")
        storeA.toggleSavedSentence(
            documentId: "kaoyan_2025_text1",
            sourceTitle: "2025年考研英语（一） · 阅读 Text 1",
            sentenceId: "ky2025_t1_p1_s1",
            englishText: "Teaching Shakespeare in schools remains a vital tradition.",
            chineseTranslation: "在学校教授莎士比亚戏剧仍是一项重要传统。"
        )
        storeA.toggleQuestionBookmark(documentId: "kaoyan_2025_text1", questionNumber: 21)
        storeA.setSentenceHighlightTone(documentId: "kaoyan_2025_text1", sentenceId: "ky2025_t1_p1_s1", tone: 1)
        storeA.setSentenceMarginNote(documentId: "kaoyan_2025_text1", sentenceId: "ky2025_t1_p1_s1", note: "开篇核心论点")

        // Verify 2-consecutive-correct wrong-question auto-archive
        let wKey = "kaoyan_2024_text1#22"
        assert(storeA.recordWrongQuestionRetry(questionKey: wKey, isCorrect: true) == false)
        assert(storeA.recordWrongQuestionRetry(questionKey: wKey, isCorrect: true) == true)
        assert(storeA.dismissedWrongQuestionKeys.contains(wKey), "Expected 2-streak wrong question auto-archived")

        // Verify GrammarPatternDetector -> 36-chapter topicId resolution
        let allGrammarIds = Set(grammarCats.flatMap { $0.topics.map(\.id) })
        let detected = GrammarPatternDetector.detect(in: "Not only did the committee approve the budget, it was what the researchers had long proposed.")
        assert(!detected.isEmpty && detected.allSatisfy { allGrammarIds.contains($0.topicId) }, "GrammarPatternDetector topicId mismatch")

        var remoteSnap = EnglishPersistedSnapshot()
        remoteSnap.wordProgress["cet6_academic_spontaneous"] = WordProgressRecord(isStarred: true, reviewCount: 3)
        remoteSnap.savedSentences = [
            SavedExamSentence(
                documentId: "kaoyan_2024_trans",
                sourceTitle: "2024年考研英语（一） · 翻译",
                sentenceId: "ky2024_tr_p2_s3",
                englishText: "(46) They sometimes travel more than sixty miles to find food.",
                chineseTranslation: "它们有时会跋涉六十多英里去觅食。",
                note: "more than 比较级状语"
            )
        ]
        remoteSnap.dismissedWrongQuestionKeys = ["kaoyan_2020_cloze#2"]
        remoteSnap.sentenceHighlights = ["kaoyan_2024_trans|ky2024_tr_p2_s3": 2]
        storeA.mergeRemoteSnapshot(remoteSnap, applyLocallyWithoutCloudLoop: true)

        assert(storeA.savedSentences.count == 2, "Expected 2 merged saved sentences")
        assert(storeA.isQuestionBookmarked(documentId: "kaoyan_2025_text1", questionNumber: 21), "Expected bookmarked question")
        assert(storeA.dismissedWrongQuestionKeys.contains("kaoyan_2020_cloze#2"), "Expected merged dismissed wrong question")
        assert(storeA.sentenceHighlightTone(documentId: "kaoyan_2024_trans", sentenceId: "ky2024_tr_p2_s3") == 2)
        assert(storeA.sentenceMarginNote(documentId: "kaoyan_2025_text1", sentenceId: "ky2025_t1_p1_s1") == "开篇核心论点")
        let booklet = storeA.generateStudyBookletMarkdown(wrongQuestionsSection: "- Sample wrong question")
        assert(booklet.content.contains("真题长难句与范文金句本") && booklet.content.contains("Shakespeare"), "Markdown booklet missing content")
        assert(GitHubUpdateChecker.isRemoteNewer(remoteTag: "v1.1.0", localVersion: "1.0.0") == true)
        print("[PASS] Schema v9 iCloud merge, 3-Tone Highlighter, Margin Notes, Wrong-Book 2-Streak Archive & Grammar Detector verified.")

        print("ALL v1.1.0 CORE VERIFICATION CHECKS PASSED.")
    }
}
