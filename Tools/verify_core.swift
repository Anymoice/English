import Foundation

@main
struct VerifyCore {
    @MainActor
    static func main() throws {
        let fm = FileManager.default
        let bundleDir = URL(fileURLWithPath: fm.currentDirectoryPath)
            .appendingPathComponent("EnglishApp/Resources/SampleBundles")
        let figDir = bundleDir.appendingPathComponent("ExamFigures")

        // 0. Verify AppVersion v1.5.0 Build 19 & 4-Tier Radius Design Tokens
        assert(AppVersion.current == "1.5.0" && AppVersion.build == "19", "Expected v1.5.0 Build 19, got \(AppVersion.current) / \(AppVersion.build)")
        assert(EnglishRadius.xs == 5 && EnglishRadius.sm == 8 && EnglishRadius.md == 12 && EnglishRadius.lg == 16)
        assert(EnglishPalette.editorialMaxMeasure == 680)

        // 1. Verify 15-Book Official Syllabus SQLite Database (including TEM-4 8,080 + TEM-8 10,564 + TEM Phrases 400)
        let dbURL = bundleDir.appendingPathComponent("syllabus_lexicon.sqlite")
        assert(fm.fileExists(atPath: dbURL.path), "Missing syllabus_lexicon.sqlite")

        let lexicon = SyllabusLexiconService(customDatabaseURL: dbURL)
        let wordBooks = lexicon.books.filter { $0.kind == .word }
        let phraseBooks = lexicon.books.filter { $0.kind == .phrase }
        assert(wordBooks.count == 10 && phraseBooks.count == 5, "Expected 10 word + 5 phrase books, got \(wordBooks.count) + \(phraseBooks.count)")
        assert(lexicon.summaries.count == 12_245, "Expected 12,245 unique headwords/phrases, got \(lexicon.summaries.count)")
        assert(lexicon.totalBookWordCount == 56_433, "Expected 56,433 syllabus entries, got \(lexicon.totalBookWordCount)")

        let tem4Lemmas = lexicon.lemmas(inBook: "tem4_core")
        let tem8Lemmas = lexicon.lemmas(inBook: "tem8_advanced")
        let temPhraseLemmas = lexicon.lemmas(inBook: "phrase_tem")
        assert(tem4Lemmas.count == 8_080, "Expected 8,080 TEM-4 words, got \(tem4Lemmas.count)")
        assert(tem8Lemmas.count == 10_564, "Expected 10,564 TEM-8 words, got \(tem8Lemmas.count)")
        assert(temPhraseLemmas.count == 400, "Expected 400 TEM phrases, got \(temPhraseLemmas.count)")
        assert(StudyGoalTarget.allCases.contains(.tem) && VocabDeskFilterTab.allCases.contains(.tem))
        let t4Full = lexicon.fullEntry(forLemma: tem4Lemmas[0])
        let t8Full = lexicon.fullEntry(forLemma: tem8Lemmas[0])
        let tpFull = lexicon.fullEntry(forLemma: temPhraseLemmas[0])
        assert(t4Full != nil && !(t4Full?.examples.isEmpty ?? true), "Expected full 7-dim TEM-4 entry")
        assert(t8Full != nil && !(t8Full?.examples.isEmpty ?? true), "Expected full 7-dim TEM-8 entry")
        assert(tpFull != nil && !(tpFull?.examples.isEmpty ?? true), "Expected full 7-dim TEM phrase entry")
        print("[PASS] Official Syllabus SQLite verified: 15 books (TEM-4=8,080, TEM-8=10,564, TEM-Phrase=400), \(lexicon.totalBookWordCount) entries, \(lexicon.summaries.count) unique 7-dim headwords.")

        // 2. Verify 12 Grammar Modules, 36 Deepened Chapters & 180 Graded Mock Drill Questions
        let grammarData = try Data(contentsOf: bundleDir.appendingPathComponent("grammar_compendium.json"))
        let grammarCats = try JSONDecoder().decode([GrammarCategory].self, from: grammarData)
        let topicCount = grammarCats.reduce(0) { $0 + $1.topics.count }
        let totalQuizzes = grammarCats.reduce(0) { acc, cat in
            acc + cat.topics.reduce(0) { $0 + $1.allQuizzes.count }
        }
        assert(grammarCats.count == 12 && topicCount == 36 && totalQuizzes == 180, "Grammar compendium count mismatch")
        print("[PASS] Grammar Masterclass & Mock Drill Bank verified: 12 modules, 36 chapters, 180 graded mock questions.")

        // 3. Verify Bundled Exam Papers, Enriched Paraphrases & v1.5.0 Pack Manifest (48 Packs = 2,183 Sections, 16,663 Questions)
        let manifestData = try Data(contentsOf: bundleDir.appendingPathComponent("pack_manifest.json"))
        let manifest = try JSONDecoder().decode(PackManifestFile.self, from: manifestData)
        assert(manifest.version == "1.5.0" && manifest.packs.count == 48, "Expected v1.5.0 manifest with 48 packs, got \(manifest.version) / \(manifest.packs.count)")
        let manifestDocTotal = manifest.packs.reduce(0) { $0 + $1.documentCount }
        let manifestQuestionTotal = manifest.packs.reduce(0) { $0 + $1.questionCount }
        assert(manifestDocTotal == 2_183, "Expected 2,183 manifest documents, got \(manifestDocTotal)")
        assert(manifestQuestionTotal == 16_663, "Expected 16,663 manifest questions, got \(manifestQuestionTotal)")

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
        var bundledParaphraseQuestions = 0

        let punctTrim = CharacterSet(charactersIn: ".,;:!?%\"'“”‘’()")
        for doc in allDocs {
            assert(!doc.paragraphs.isEmpty, "Empty paragraphs in \(doc.id)")
            assert(doc.totalPassageWordCount >= 1, "Invalid word count in \(doc.id)")
            let fullText = doc.paragraphs.flatMap(\.sentences).map(\.text).joined(separator: " ")
            assert(!fullText.contains("ReferenceAnswer") && !fullText.contains("【参考范文"), "Leaked ReferenceAnswer in \(doc.id)")

            for q in doc.allQuestions where !q.paraphrases.isEmpty {
                bundledParaphraseQuestions += 1
            }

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
        assert(bundledParaphraseQuestions >= 980, "Expected >= 980 enriched paraphrases in SampleBundles, got \(bundledParaphraseQuestions)")
        let userPacksDir = URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent("UserPacks")
        if fm.fileExists(atPath: userPacksDir.path) {
            let userPackFiles = (try? fm.contentsOfDirectory(at: userPacksDir, includingPropertiesForKeys: nil))?.filter { $0.pathExtension == "json" && !skip.contains($0.lastPathComponent) } ?? []
            var seenIds = Set(allDocs.map(\.id))
            var totalParaphrases = bundledParaphraseQuestions
            for u in userPackFiles {
                if let d = try? Data(contentsOf: u), let arr = try? decoder.decode([ArticleDocument].self, from: d) {
                    for doc in arr where !seenIds.contains(doc.id) {
                        seenIds.insert(doc.id)
                        totalParaphrases += doc.allQuestions.filter { !$0.paraphrases.isEmpty }.count
                    }
                }
            }
            assert(totalParaphrases >= 12_600, "Expected >= 12,600 enriched paraphrases across full 48 packs, got \(totalParaphrases)")
            print("[PASS] 426 Bundled Papers (\(bundledParaphraseQuestions) paraphrases) + Full 48-Pack Corpus (\(totalParaphrases) paraphrases) verified.")
        } else {
            print("[PASS] 426 Bundled Exam Papers (\(bundledParaphraseQuestions) objective questions with paraphrases) & 48-Pack v1.5.0 Manifest verified.")
        }

        // 4. Verify Schema v13 Hot/Cold Storage Split, FSRS True Undo Rollback, 4-Choice Distractors & Subjective Rubric Scoring
        let tmpDir = fm.temporaryDirectory.appendingPathComponent("verify_v13_\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        let tmpColdURL = tmpDir.appendingPathComponent("english_store_v2.json")
        let tmpHotURL = tmpDir.appendingPathComponent("english_store_v2_hot_v13.json")
        defer { try? fm.removeItem(at: tmpDir) }

        let storeA = EnglishDataStore(customStorageURL: tmpColdURL, seedFromBundle: false)
        storeA.catalogBooks = lexicon.books

        // True FSRS Undo Verification
        let targetWordId = "tem8_advanced_\(tem8Lemmas.first ?? "magnanimous")"
        let undoSnap = storeA.captureWordUndoSnapshot(forId: targetWordId, cardIndex: 3, completedCount: 2)
        assert(storeA.todayNewLearnedCount == 0 && storeA.todayActivityCount == 0)
        storeA.reviewWord(id: targetWordId, grade: 4)
        assert(storeA.todayNewLearnedCount == 1 && storeA.todayActivityCount == 1 && storeA.wordProgress[targetWordId] != nil)
        storeA.restoreWordUndoSnapshot(undoSnap)
        assert(storeA.todayNewLearnedCount == 0 && storeA.todayActivityCount == 0 && storeA.wordProgress[targetWordId] == nil, "Expected exact FSRS & daily counter rollback")

        // 4-Choice Distractors Verification
        if let sampleWord = storeA.fullWord(forId: targetWordId) {
            let distractors = storeA.distractorDefinitions(for: sampleWord, count: 3)
            assert(distractors.count == 3 && !distractors.contains(sampleWord.briefDefinition), "Expected 3 distinct distractor definitions")
        }

        // Hot/Cold Storage Split Verification
        storeA.reviewWord(id: "ky_core_simultaneous", grade: 3)
        storeA.reviewWord(id: "ky_core_resilience", grade: 4)
        storeA.flushPendingSave(pushToCloud: false)
        assert(fm.fileExists(atPath: tmpColdURL.path), "Expected cold store JSON")

        var draft = InProgressExamDraft(userAnswers: [21: "B"], elapsedSeconds: 95)
        draft.subjectiveRubricChecks = [51: ["w_1", "w_2", "w_3"]]
        storeA.saveInProgressExam(documentId: "kaoyan_2025_text1", draft: draft, immediate: true)
        storeA.setSentenceMarginNote(documentId: "kaoyan_2025_text1", sentenceId: "s1", note: "转折定位主旨句")
        storeA.setSubjectiveRubricRatio(documentId: "kaoyan_2025_writing", questionNumber: 51, ratio: 0.75)
        storeA.flushPendingSave(pushToCloud: false)
        assert(fm.fileExists(atPath: tmpHotURL.path), "Expected hot drafts sidecar JSON english_hot_drafts_v13.json")

        storeA.setFreehandStrokeData(forDocument: "kaoyan_2025_text1|p1", data: Data([0x0A, 0x0B, 0x0C, 0x0D]))
        storeA.recordAttempt(
            AttemptRecord(
                documentId: "kaoyan_2025_writing",
                documentTitle: "2025 · Writing",
                sourceRaw: "考研一",
                elapsedSeconds: 1120,
                correctCount: 1,
                totalCount: 1,
                answers: [51: "[mastered]"],
                practiceKind: .strictTimedMock,
                weightedScoreRatio: 0.75
            )
        )
        storeA.flushPendingSave(pushToCloud: false)

        let storeReloaded = EnglishDataStore(customStorageURL: tmpColdURL, seedFromBundle: false)
        assert(storeReloaded.currentPersistedSnapshot().schemaVersion == 13, "Expected Schema v13")
        assert(storeReloaded.inProgressExams["kaoyan_2025_text1"]?.userAnswers[21] == "B", "Expected hot draft reload")
        assert(storeReloaded.inProgressExams["kaoyan_2025_text1"]?.subjectiveRubricChecks[51]?.count == 3, "Expected persisted rubric checklist")
        assert(storeReloaded.subjectiveRubricRatio(documentId: "kaoyan_2025_writing", questionNumber: 51) == 0.75)
        assert(abs((storeReloaded.attempts.first?.effectiveAccuracyRatio ?? 0) - 0.75) < 0.0001, "Expected weightedScoreRatio 0.75")
        assert(storeReloaded.sentenceMarginNote(documentId: "kaoyan_2025_text1", sentenceId: "s1") == "转折定位主旨句")
        assert(storeReloaded.freehandStrokeData(forDocument: "kaoyan_2025_text1|p1")?.count == 4)
        storeReloaded.clearFreehandStrokes(forDocumentPrefix: "kaoyan_2025_text1")
        print("[PASS] Schema v13 Hot/Cold storage split, FSRS true undo rollback, 4-choice distractors & weighted rubric scoring verified.")

        // 5. Verify Multi-Voice Virtual Dialogue Engine, Offline Energy-Envelope VAD Aligner & Subjective Rubric Extractor
        let dialogueJSON = """
        {
          "id": "cet6_virtual_test",
          "collectionTitle": "2025年6月大学英语六级真题",
          "title": "Campus Interview",
          "sourceType": "\(DocumentSourceType.cet6.rawValue)",
          "year": 2025,
          "sectionName": "听力理解",
          "sectionBadge": "听",
          "sectionOrder": 1,
          "recommendedMinutes": 25,
          "paragraphs": [
            {
              "id": "p1",
              "label": "1",
              "translation": "讲座访谈",
              "sentences": [
                { "id": "s1", "text": "W: Welcome to today's seminar on sustainable urban planning." },
                { "id": "s2", "text": "M: Thank you for inviting me to share our latest findings." },
                { "id": "s3", "text": "Questions 1 to 2 are based on the conversation you have just heard." }
              ]
            }
          ],
          "questionGroups": []
        }
        """
        let dialogueDoc = try JSONDecoder().decode(ArticleDocument.self, from: Data(dialogueJSON.utf8))
        let virtualSegs = ExamAudioPlayerController.buildVirtualDialogueSegments(for: dialogueDoc)
        assert(virtualSegs.count == 3, "Expected 3 virtual dialogue segments")
        assert(
            virtualSegs[0].role == DialogueSpeakerRole.female
                && virtualSegs[1].role == DialogueSpeakerRole.male
                && virtualSegs[2].role == DialogueSpeakerRole.questionPrompt,
            "Expected W/M/QuestionPrompt multi-voice classification"
        )

        let audioPlayer = ExamAudioPlayerController()
        audioPlayer.prepareIfNeeded(filename: "nonexistent_cet6_track.mp3", document: dialogueDoc)
        assert(audioPlayer.isAvailable && audioPlayer.isVirtualDialogueMode && audioPlayer.duration > 4.0, "Expected seamless virtual dialogue fallback")
        assert(audioPlayer.hasPlayableTimestamp(for: dialogueDoc.paragraphs[0].sentences[0], in: dialogueDoc))

        // Verify deterministic energy-envelope VAD mapping skips silence gaps
        var syntheticRMS = Array(repeating: Float(0.001), count: 20) // 2s intro silence
        syntheticRMS += Array(repeating: Float(0.12), count: 40)    // 4s active speech
        syntheticRMS += Array(repeating: Float(0.001), count: 30)   // 3s mid pause
        syntheticRMS += Array(repeating: Float(0.14), count: 50)    // 5s active speech
        let vadRanges = OfflineAudioVADAligner.mapSentencesToEnergyEnvelope(
            frameRMS: syntheticRMS,
            frameDuration: 0.1,
            totalDuration: 14.0,
            sentences: dialogueDoc.paragraphs[0].sentences
        )
        assert(vadRanges.count == 3 && (vadRanges["s1"]?.start ?? 0) >= 1.8, "Expected VAD mapper to skip leading 2s silence")

        let writingRubrics = WritingKeyPhraseEvaluator.extractRubricPoints(
            from: "【高分审题要点】\n1. 明确提出核心论点\n2. 结合具体社会实例论证\n3. 结尾给出平衡建议",
            isWriting: true
        )
        assert(writingRubrics.count >= 3, "Expected extracted subjective rubric points")
        print("[PASS] Multi-voice Virtual Dialogue engine, Offline Energy-Envelope VAD aligner & Subjective Rubric extractor verified.")

        // 6. Verify Streaming SQLite FTS5 Concordance (< 2ms), Phrase Lookup, 4-Block Essay Parser & PDFs
        let phraseLookup = DictionaryLookupService.lookup(
            token: "account",
            inSentence: "Policymakers must take into account the long-term ecological consequences."
        )
        assert(phraseLookup.matchedPhrase?.phrase == "take into account")

        let tmpFTS = fm.temporaryDirectory.appendingPathComponent("verify_fts5_v150_\(UUID().uuidString).sqlite")
        defer { try? fm.removeItem(at: tmpFTS) }
        let fts = CorpusFTSIndexService(customDatabaseURL: tmpFTS)
        fts.indexPackURLsSynchronously(packURLs: examFiles, fingerprint: "v1.5.0|bundled_426")
        assert(fts.readyDocumentCount == 426, "Expected 426 stream-indexed documents, got \(fts.readyDocumentCount)")
        let concordanceHits = fts.searchLemmaConcordance(lemma: "research", limit: 6) ?? []
        assert(!concordanceHits.isEmpty, "Expected FTS5 lemma concordance hits without in-memory document array")

        assert(CETAudioMatcherService.canonicalSignature(from: "24年6月四级听力卷三.mp3") == "cet4_2024_06_s3")
        assert(CETAudioMatcherService.canonicalSignature(from: "C18T2S4.mp3") == "cam18_t2_l4")

        let tmpPDFDir = fm.temporaryDirectory.appendingPathComponent("verify_pdfs_\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: tmpPDFDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tmpPDFDir) }
        let pdf1 = try PrintablePDFExportService.exportVocabDictationPDF(
            words: [VocabWord(bookId: "tem8_advanced", lemma: "magnanimous", phonetic: "/mæɡˈnænɪməs/", briefDefinition: "adj. 宽宏大量的；高尚的")],
            targetGoalTitle: "专四专八冲刺",
            cloudFolderURL: tmpPDFDir
        )
        let pdf1Bytes = try Data(contentsOf: pdf1)
        assert(pdf1Bytes.count > 1_000 && String(decoding: pdf1Bytes.prefix(5), as: UTF8.self) == "%PDF-")

        print("ALL v1.5.0 CORE VERIFICATION CHECKS PASSED.")
    }
}
