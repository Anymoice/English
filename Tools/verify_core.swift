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

        // 3. Verify Bundled Exam Papers & v1.2.0 Pack Manifest (48 Packs = 2,007 Sections)
        let manifestData = try Data(contentsOf: bundleDir.appendingPathComponent("pack_manifest.json"))
        let manifest = try JSONDecoder().decode(PackManifestFile.self, from: manifestData)
        assert(manifest.version == "1.2.0" && manifest.packs.count == 48, "Expected v1.2.0 manifest with 48 packs, got \(manifest.packs.count)")
        let manifestDocTotal = manifest.packs.reduce(0) { $0 + $1.documentCount }
        assert(manifestDocTotal == 2_007, "Expected 2,007 manifest documents, got \(manifestDocTotal)")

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
        assert(allDocs.count == 426, "Expected 426 bundled exam papers, got \(allDocs.count)")

        var clozeVerified = 0
        var writingMultiLineVerified = 0
        var e1TranslationUnderlinedCount = 0
        var framedCount = 0
        var figureLinkedCount = 0

        let punctTrim = CharacterSet(charactersIn: ".,;:!?%\"'“”‘’()")
        for doc in allDocs {
            assert(!doc.paragraphs.isEmpty, "Empty paragraphs in \(doc.id)")
            assert(doc.totalPassageWordCount >= 1, "Invalid word count in \(doc.id)")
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
        assert(clozeVerified == 46 && writingMultiLineVerified == 85 && e1TranslationUnderlinedCount == 145 && framedCount >= 2 && figureLinkedCount == 46)
        print("[PASS] 426 Bundled Exam Papers & 48-Pack (2,007-Section) v1.2.0 Manifest verified.")

        // 4. Verify Schema v10 Bidirectional Merge, Writing Templates, Paraphrase Stars & Ink Persistence
        let tmpA = fm.temporaryDirectory.appendingPathComponent("verify_v10_a_\(UUID().uuidString).json")
        defer { try? fm.removeItem(at: tmpA) }
        let storeA = EnglishDataStore(customStorageURL: tmpA, seedFromBundle: false)
        storeA.catalogBooks = lexicon.books
        storeA.markWordMastered(id: "ky_core_simultaneous")
        storeA.toggleSavedSentence(
            documentId: "kaoyan_2025_text1",
            sourceTitle: "2025年考研英语（一） · 阅读 Text 1",
            sentenceId: "ky2025_t1_p1_s1",
            englishText: "Although digital technology has transformed classrooms, teaching Shakespeare in schools remains a vital tradition, which fosters critical empathy.",
            chineseTranslation: "尽管数字技术重塑了课堂，在学校教授莎士比亚戏剧仍是一项培养批判性共情的重要传统。"
        )
        storeA.toggleSavedWritingTemplate("wt_open_01")
        storeA.toggleStarredParaphrase("core_p01")
        storeA.setFreehandStrokeData(forDocument: "kaoyan_2025_text1", data: Data([0x01, 0x02, 0x03]))

        var remoteSnap = EnglishPersistedSnapshot()
        remoteSnap.savedWritingTemplateIds = ["wt_sol_01"]
        remoteSnap.starredParaphraseIds = ["core_p02"]
        remoteSnap.dismissedWrongQuestionKeys = ["kaoyan_2020_cloze#2"]
        storeA.mergeRemoteSnapshot(remoteSnap, applyLocallyWithoutCloudLoop: true)

        assert(storeA.currentPersistedSnapshot().schemaVersion == 10, "Expected Schema v10")
        assert(storeA.savedWritingTemplateIds.count == 2 && storeA.starredParaphraseIds.count == 2)
        assert(storeA.freehandStrokeData(forDocument: "kaoyan_2025_text1")?.count == 3)
        print("[PASS] Schema v10 iCloud merge, Writing Template Vault, Paraphrase Stars & Freehand Ink persistence verified.")

        // 5. Verify v1.2.0 SQLite FTS5 Engine, Clause Decomposer, Listening Dictation Diff, Speaking ASR Metrics, Fuzzy Audio Matcher & Vector A4 PDF Export
        let tmpFTS = fm.temporaryDirectory.appendingPathComponent("verify_fts5_\(UUID().uuidString).sqlite")
        defer { try? fm.removeItem(at: tmpFTS) }
        let fts = CorpusFTSIndexService(customDatabaseURL: tmpFTS)
        let sampleSlice = Array(allDocs.prefix(30))
        fts.indexDocumentsSynchronously(sampleSlice)
        let searchRes = fts.search(query: "research", documents: sampleSlice, scope: .all)
        assert(searchRes.usedFTS5 && !searchRes.hits.isEmpty, "Expected SQLite FTS5 search hits")

        let clauses = SentenceClauseDecomposer.decompose("Although digital technology has transformed classrooms, teaching Shakespeare in schools remains a vital tradition, which fosters critical empathy.")
        assert(clauses.count >= 2 && clauses.contains(where: { $0.role == .mainCore }), "Expected main trunk + subordinate clauses")

        let dictEval = ListeningDictationController.evaluate(
            expectedText: "The researchers discovered the ancient settlements.",
            typedText: "researcher discover ancient settlements"
        )
        assert(dictEval.diffs.contains(where: { $0.status == .grammarSlip }) && dictEval.accuracyPct > 0, "Expected dictation grammar slip detection")

        let spDiag = SpeakingASRDiagnostics.evaluate(
            transcript: "Well, um, I genuinely believe that sustainable urban transport plays a crucial role, you know, in reducing carbon emissions across metropolitan cities.",
            durationSeconds: 10
        )
        assert(spDiag.wpm > 80 && spDiag.fillerSummary.contains("um"), "Expected Speaking WPM & filler diagnostics")

        assert(CETAudioMatcherService.canonicalSignature(from: "2024年12月英语六级第2套听力.mp3") == "cet6_2024_12_s2")
        assert(CETAudioMatcherService.canonicalSignature(from: "T3S2.mp3", parentFolderHint: "/Audio/剑桥雅思20/T3") == "cam20_t3_l2")
        assert(SpotlightAndShortcutsBridge.parse(url: URL(string: "english://doc/cam21_t1_p1")!) == .openDocument(id: "cam21_t1_p1"))

        let tmpPDFDir = fm.temporaryDirectory.appendingPathComponent("verify_pdfs_\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: tmpPDFDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tmpPDFDir) }

        let pdf1 = try PrintablePDFExportService.exportVocabDictationPDF(
            words: [VocabWord(bookId: "ky_core", lemma: "resilience", phonetic: "/rɪˈzɪliəns/", briefDefinition: "n. 韧性；恢复力")],
            targetGoalTitle: "雅思冲刺 7.5+",
            cloudFolderURL: tmpPDFDir
        )
        let pdf3 = try PrintablePDFExportService.exportSentencesAndParaphrasesPDF(
            sentences: storeA.savedSentences,
            paraphrases: ParaphraseHubService.curatedCoreEntries,
            templates: WritingTemplateVaultService.templates,
            targetGoalTitle: "雅思冲刺 7.5+",
            cloudFolderURL: tmpPDFDir
        )
        let pdf1Bytes = try Data(contentsOf: pdf1)
        let pdf3Bytes = try Data(contentsOf: pdf3)
        assert(pdf1Bytes.count > 1_000 && String(decoding: pdf1Bytes.prefix(5), as: UTF8.self) == "%PDF-", "Invalid Vocab A4 PDF header")
        assert(pdf3Bytes.count > 1_500 && String(decoding: pdf3Bytes.prefix(5), as: UTF8.self) == "%PDF-", "Invalid Handout A4 PDF header")
        print("[PASS] SQLite FTS5, Clause Decomposer, Dictation Diff, Speaking WPM Diagnostics, Fuzzy Audio Matcher & Vector A4 PDF Export verified.")

        print("ALL v1.2.0 CORE VERIFICATION CHECKS PASSED.")
    }
}
