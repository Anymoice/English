import SwiftUI

struct PassageFlowToken: Identifiable {
    let id: String
    let token: String
    let sentence: ArticleSentence
    let wordIndexInSentence: Int
}

/// Isolated 1Hz WPM readout — subscribes to `ExamClockState` so the 1-second timer tick NEVER invalidates paragraph text!
struct ExamLiveWPMMetaLabel: View {
    let clock: ExamClockState
    let wordCount: Int

    var body: some View {
        if let wpm = clock.liveWPM(wordCount: wordCount) {
            EnglishPlainMetaText(text: "· \(wpm) WPM", highlight: true)
        }
    }
}

struct ExamPassageReaderPane: View {
    let document: ArticleDocument
    var session: ExamSessionController
    let policy: ExamWorkspacePolicy

    @Environment(EnglishDataStore.self) private var dataStore
    @Environment(\.colorScheme) private var colorScheme

    private var orderedQuestions: [QuestionItem] { document.allQuestions }
    private var validQuestionNumbers: Set<Int> { Set(orderedQuestions.map(\.number)) }
    private var questionsByNumber: [Int: QuestionItem] {
        Dictionary(uniqueKeysWithValues: orderedQuestions.map { ($0.number, $0) })
    }

    private var studyAidsUnlocked: Bool {
        session.isSubmitted || !policy.lockStudyAidsBeforeSubmit
    }

    private var kaoyan1TranslationUnderlinedSentences: [String: Int] {
        guard document.sourceType == .kaoyan && document.sectionBadge == "译" else { return [:] }
        var map: [String: Int] = [:]
        for q in orderedQuestions {
            for sid in q.evidenceSentenceIds {
                map[sid] = q.number
            }
        }
        return map
    }

    private var evidenceQuestionsBySentenceId: [String: [Int]] {
        guard studyAidsUnlocked, !session.cleanRetakeMode else { return [:] }
        var map: [String: [Int]] = [:]
        for q in orderedQuestions where session.isAnalysisVisible(for: q.number, lockBeforeSubmit: policy.lockStudyAidsBeforeSubmit) || !session.activeEvidenceSentenceIds.intersection(q.evidenceSentenceIds).isEmpty {
            for sid in q.evidenceSentenceIds {
                if !(map[sid]?.contains(q.number) ?? false) {
                    map[sid, default: []].append(q.number)
                }
            }
        }
        return map
    }

    var body: some View {
        let collectedSet = studyAidsUnlocked ? dataStore.collectedOrStarredLemmas : []
        let wordCount = document.totalPassageWordCount
        let isListeningPaper = document.sectionBadge.hasPrefix("L") || document.sectionBadge == "听" || document.questionTypeGroup.contains("听力")
        let showNoteOrOptionSheet = isListeningPaper && !session.isSubmitted && (!studyAidsUnlocked || !session.showListeningTranscriptBeforeSubmit)

        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    // Unboxed Plain Monospaced Metadata Header
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 5) {
                            EnglishPlainMetaText(text: document.sessionLabel, highlight: true)
                            EnglishPlainMetaText(text: "· \(wordCount) 词")
                            if studyAidsUnlocked {
                                ExamLiveWPMMetaLabel(clock: session.clock, wordCount: wordCount)
                            }
                            Spacer()
                            if !studyAidsUnlocked {
                                EnglishPlainMetaText(text: "闭卷考场 · 译文与查词已锁定")
                            } else if session.showThoughtGroupChunks {
                                EnglishPlainMetaText(text: "意群切分已开启", highlight: true)
                            }
                        }

                        Text(document.title)
                            .font(dataStore.englishFontStyle.font(size: 18.0 + dataStore.englishFontSizeScale.delta, weight: .bold))
                            .foregroundStyle(EnglishPalette.ink)
                    }
                    .padding(.horizontal, 2)

                    // In-Passage Keyword Search Bar (⌘F)
                    if studyAidsUnlocked && session.showingPassageSearch {
                        passageInlineSearchBar
                    }

                    // Freehand Ink Toolbar (only when drawing mode is active)
                    if session.freehandInk.isDrawingEnabled && !session.cleanRetakeMode {
                        freehandInkToolbar
                    }

                    // Dual-Mode Listening Paper Switcher
                    if isListeningPaper && studyAidsUnlocked {
                        listeningDualModeSwitcher
                    }

                    if showNoteOrOptionSheet {
                        listeningExamPaperLeftSheetView
                    } else {
                        LazyVStack(alignment: .leading, spacing: 14) {
                            ForEach(document.paragraphs) { paragraph in
                                paragraphCardView(
                                    paragraph: paragraph,
                                    collectedSet: collectedSet,
                                    isListeningPaper: isListeningPaper
                                )
                                .id(paragraph.id)
                            }
                        }
                    }
                }
                .frame(maxWidth: EnglishPalette.editorialMaxMeasure, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
            .onChange(of: session.scrollTargetParagraphId) { _, targetId in
                guard let targetId else { return }
                withAnimation(EnglishMotion.snappy) {
                    proxy.scrollTo(targetId, anchor: .center)
                }
            }
        }
        .popover(isPresented: Binding(
            get: { studyAidsUnlocked && session.selectedWordEntry != nil },
            set: { if !$0 { session.clearWordSelection() } }
        )) {
            if let entry = session.selectedWordEntry, let sentence = session.selectedWordSentence {
                WordLookupPopoverView(
                    document: document,
                    session: session,
                    entry: entry,
                    sentence: sentence
                )
                .presentationCompactAdaptation(.popover)
            }
        }
    }

    private var passageInlineSearchBar: some View {
        let hits = session.matchingParagraphIds(in: document)
        let queryTrimmed = session.passageSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines)

        return HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12.5, weight: .bold))
                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))

            TextField(
                "页内查找英文词句或可见译文 (⌘F)...",
                text: Binding(
                    get: { session.passageSearchQuery },
                    set: { session.updatePassageSearchQuery($0, in: document) }
                )
            )
            .textFieldStyle(.plain)
            .font(.system(size: 13))
            .autocorrectionDisabled()
            #if os(iOS)
            .textInputAutocapitalization(.never)
            #endif
            .onSubmit {
                session.stepPassageSearch(delta: 1, in: document)
            }

            if !queryTrimmed.isEmpty {
                EnglishPlainMetaText(
                    text: hits.isEmpty ? "0 匹配" : "\(min(hits.count, session.passageSearchCurrentIndex + 1))/\(hits.count) 段",
                    highlight: !hits.isEmpty
                )
            }

            Button {
                session.stepPassageSearch(delta: -1, in: document)
            } label: {
                Image(systemName: "chevron.up")
                    .font(.system(size: 11, weight: .bold))
                    .frame(width: 24, height: 24)
                    .englishInnerSurface(cornerRadius: EnglishRadius.xs)
                    .foregroundStyle(hits.isEmpty ? EnglishPalette.mutedInk(for: colorScheme).opacity(0.4) : EnglishPalette.ink)
            }
            .buttonStyle(.plain)
            .disabled(hits.isEmpty)

            Button {
                session.stepPassageSearch(delta: 1, in: document)
            } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 11, weight: .bold))
                    .frame(width: 24, height: 24)
                    .englishInnerSurface(cornerRadius: EnglishRadius.xs)
                    .foregroundStyle(hits.isEmpty ? EnglishPalette.mutedInk(for: colorScheme).opacity(0.4) : EnglishPalette.ink)
            }
            .buttonStyle(.plain)
            .disabled(hits.isEmpty)

            Button {
                withAnimation(EnglishMotion.micro) {
                    session.togglePassageSearch()
                }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .frame(width: 22, height: 22)
                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 7.5)
        .englishFlatCard(cornerRadius: EnglishRadius.md, highlightBorder: true)
    }

    private var freehandInkToolbar: some View {
        HStack(spacing: 6) {
            Image(systemName: "pencil.tip.crop.circle")
                .font(.system(size: 12.5, weight: .bold))
                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
            ForEach(FreehandInkToolMode.allCases) { mode in
                let active = session.freehandInk.toolMode == mode
                Button {
                    session.freehandInk.toolMode = mode
                } label: {
                    Text(mode.rawValue)
                        .font(.system(size: 11, weight: active ? .bold : .medium))
                        .padding(.horizontal, 8.5)
                        .padding(.vertical, 4)
                        .background(active ? EnglishPalette.ink : EnglishPalette.subtleFill(for: colorScheme))
                        .foregroundStyle(active ? EnglishPalette.invertedInk(for: colorScheme) : EnglishPalette.ink)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
            Spacer()
            Button {
                session.freehandInk.clearCachedStrokes(forDocumentPrefix: document.id)
                dataStore.clearFreehandStrokes(forDocumentPrefix: document.id)
                session.freehandInk.clearTriggerCounter += 1
            } label: {
                Text("清空笔迹")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
            }
            .buttonStyle(.plain)

            Button {
                session.freehandInk.isDrawingEnabled = false
            } label: {
                Text("点词阅读")
                    .font(.system(size: 11, weight: .bold))
                    .padding(.horizontal, 8.5)
                    .padding(.vertical, 4)
                    .background(EnglishPalette.logoBrownSoft(for: colorScheme))
                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .englishFlatCard(cornerRadius: EnglishRadius.md, highlightBorder: true)
    }

    private var listeningDualModeSwitcher: some View {
        HStack(spacing: 4) {
            let showingSheet = !session.showListeningTranscriptBeforeSubmit && !session.isSubmitted
            Button {
                withAnimation(EnglishMotion.snappy) {
                    session.showListeningTranscriptBeforeSubmit = false
                }
            } label: {
                Text(document.sourceType == .ielts ? "考卷笔记题单" : "全卷选项预读")
                    .font(.system(size: 12, weight: showingSheet ? .bold : .medium))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(showingSheet ? EnglishPalette.surface : Color.clear)
                    .foregroundStyle(showingSheet ? EnglishPalette.ink : EnglishPalette.mutedInk(for: colorScheme))
                    .clipShape(RoundedRectangle(cornerRadius: EnglishRadius.sm, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(session.isSubmitted)

            let showingTranscript = session.showListeningTranscriptBeforeSubmit || session.isSubmitted
            Button {
                withAnimation(EnglishMotion.snappy) {
                    session.showListeningTranscriptBeforeSubmit = true
                }
            } label: {
                Text("双语精听原文（点 ▶ 单句精听）")
                    .font(.system(size: 12, weight: showingTranscript ? .bold : .medium))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(showingTranscript ? EnglishPalette.surface : Color.clear)
                    .foregroundStyle(showingTranscript ? EnglishPalette.ink : EnglishPalette.mutedInk(for: colorScheme))
                    .clipShape(RoundedRectangle(cornerRadius: EnglishRadius.sm, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .padding(3)
        .englishInnerSurface(cornerRadius: EnglishRadius.sm)
    }

    // MARK: - Paragraph Card (Fast AttributedString Prose vs Cloze Slot Renderer)

    @ViewBuilder
    private func paragraphCardView(
        paragraph: ArticleParagraph,
        collectedSet: Set<String>,
        isListeningPaper: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if paragraph.isFramedBox == true {
                framedLetterPromptBox(paragraph: paragraph, collectedSet: collectedSet)
            } else {
                if let label = paragraph.label, !label.isEmpty,
                   let headingMatch = listOfHeadingsTarget(forParagraphLabel: label) {
                    inlineParagraphHeadingPickerBar(label: label, targetQuestion: headingMatch.question, group: headingMatch.group)
                }

                HStack(alignment: .firstTextBaseline, spacing: 9) {
                    if let label = paragraph.label, !label.isEmpty {
                        let matchedQs = matchedQuestionBadges(forParagraphLabel: label)
                        VStack(alignment: .leading, spacing: 2) {
                            EnglishPlainMetaText(text: label, highlight: true)
                            if !matchedQs.isEmpty {
                                Text(matchedQs)
                                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                    .padding(.horizontal, 4)
                                    .padding(.vertical, 1)
                                    .englishInnerSurface(cornerRadius: EnglishRadius.xs, tintBrown: true)
                                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                            }
                        }
                        .frame(minWidth: matchedQs.isEmpty ? 18 : 30, alignment: .leading)
                    }

                    if paragraphRequiresInteractiveSlotChips(paragraph) {
                        clozeOrPartBFlowParagraphView(paragraph: paragraph, collectedSet: collectedSet)
                    } else {
                        fastAttributedParagraphView(
                            paragraph: paragraph,
                            collectedSet: collectedSet,
                            isListeningPaper: isListeningPaper
                        )
                    }
                }
            }

            // Authentic Exam Figure (Cached in NSCache)
            if let figName = paragraph.imageFilename, !figName.isEmpty,
               let swiftImg = ExamResourceLocator.swiftUIImage(filename: figName) {
                Button {
                    session.zoomedFigure = ZoomableFigureItem(filename: figName)
                } label: {
                    VStack(spacing: 5) {
                        swiftImg
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: .infinity, maxHeight: 300)
                            .padding(8)
                            .background(Color.white)
                            .clipShape(RoundedRectangle(cornerRadius: EnglishRadius.sm, style: .continuous))
                        EnglishPlainMetaText(text: "原卷插图 · 轻触高清缩放")
                    }
                }
                .buttonStyle(.plain)
            }

            if studyAidsUnlocked && !session.cleanRetakeMode {
                let notes = paragraph.sentences.compactMap { s -> (String, String, String)? in
                    let n = dataStore.sentenceMarginNote(documentId: document.id, sentenceId: s.id)
                    guard !n.isEmpty else { return nil }
                    let cleanQuote = s.text.replacingOccurrences(of: "\n", with: " ")
                    let snippet = cleanQuote.count > 38 ? "\(cleanQuote.prefix(36))…" : cleanQuote
                    return (s.id, snippet, n)
                }
                if !notes.isEmpty {
                    VStack(alignment: .leading, spacing: 5) {
                        ForEach(notes, id: \.0) { _, snippet, noteText in
                            VStack(alignment: .leading, spacing: 1.5) {
                                Text("“\(snippet)”")
                                    .font(dataStore.englishFontStyle.font(size: 11.5, weight: .medium))
                                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                    .lineLimit(1)
                                Text(noteText)
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundStyle(EnglishPalette.ink.opacity(0.92))
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .englishEditorialLeftRule(useAccent: true, fillBackground: true)
                }
            }

            if studyAidsUnlocked && session.translationMode != .hidden && !paragraph.translation.isEmpty {
                ParagraphTranslationCard(
                    documentId: document.id,
                    sourceTitle: "\(document.sessionLabel) · \(document.sectionName)",
                    paragraph: paragraph,
                    requireTap: session.translationMode == .tapToReveal,
                    isRevealed: session.revealedParagraphIds.contains(paragraph.id),
                    onToggle: {
                        withAnimation(EnglishMotion.snappy) {
                            session.toggleParagraphReveal(paragraph.id)
                        }
                    },
                    onSavedToast: { msg in
                        session.showToast(msg)
                    },
                    onRequestSystemTranslation: { englishText in
                        session.systemTranslationText = englishText
                        session.showingSystemTranslationSheet = true
                    }
                )
            }
        }
        .padding(14)
        .overlay {
            if !session.cleanRetakeMode {
                PassageFreehandInkOverlay(anchorKey: "\(document.id)|\(paragraph.id)", controller: session.freehandInk)
                    .clipShape(RoundedRectangle(cornerRadius: EnglishRadius.md, style: .continuous))
            }
        }
        .englishFlatCard(cornerRadius: EnglishRadius.md)
    }

    // MARK: - Fast Native AttributedString Renderer (Replaces ~1,000 Buttons with ~15 Text Nodes!)

    private func paragraphRequiresInteractiveSlotChips(_ paragraph: ArticleParagraph) -> Bool {
        guard document.sectionBadge == "完" || document.sectionBadge == "B" || document.sectionBadge == "选" || document.sectionBadge == "译" else {
            return false
        }
        for sent in paragraph.sentences {
            if sent.text.contains("[") || (document.sectionBadge == "译" && sent.text.contains("(")) {
                for wordSub in sent.text.split(whereSeparator: { $0.isWhitespace || $0.isNewline }) {
                    if parseQuestionMarker(from: String(wordSub)) != nil {
                        return true
                    }
                }
            }
        }
        return false
    }

    @ViewBuilder
    private func fastAttributedParagraphView(
        paragraph: ArticleParagraph,
        collectedSet: Set<String>,
        isListeningPaper: Bool
    ) -> some View {
        let sentencesById = Dictionary(uniqueKeysWithValues: paragraph.sentences.map { ($0.id, $0) })
        let isStandaloneHeadline = (document.sectionBadge == "B")
            && (paragraph.label == nil || paragraph.label?.isEmpty == true)
            && paragraph.sentences.count == 1
            && !paragraph.sentences[0].text.hasSuffix(".")
            && paragraph.sentences[0].text.count <= 90

        let attributed = buildParagraphAttributedString(
            paragraph: paragraph,
            collectedSet: collectedSet,
            isListeningPaper: isListeningPaper,
            isHeadline: isStandaloneHeadline
        )

        Text(attributed)
            .lineSpacing(5.2 + max(0, dataStore.englishFontSizeScale.delta * 0.4))
            .frame(maxWidth: .infinity, alignment: .leading)
            .environment(\.openURL, OpenURLAction { url in
                handleParagraphLinkTap(url: url, paragraph: paragraph, sentencesById: sentencesById)
                return .handled
            })
    }

    private func buildParagraphAttributedString(
        paragraph: ArticleParagraph,
        collectedSet: Set<String>,
        isListeningPaper: Bool,
        isHeadline: Bool
    ) -> AttributedString {
        let fontStyle = dataStore.englishFontStyle
        let sizeDelta = dataStore.englishFontSizeScale.delta
        let baseSize = (isHeadline ? 17.5 : 16.2) + sizeDelta
        let regularFont = fontStyle.font(size: baseSize, weight: isHeadline ? .bold : .regular)
        let boldFont = fontStyle.font(size: baseSize, weight: .bold)

        let spokenSentenceId = session.audioPlayer.activeSpokenSentenceId(in: document)
        let transUnderlineMap = kaoyan1TranslationUnderlinedSentences
        let reverseEvMap = evidenceQuestionsBySentenceId
        let showAnalysisForCur = session.isAnalysisVisible(for: session.currentQuestionNumber, lockBeforeSubmit: policy.lockStudyAidsBeforeSubmit)
        let activeParaphraseWords: Set<String> = (studyAidsUnlocked && showAnalysisForCur)
            ? ParaphraseHubService.activeParaphrasePassageWords(for: questionsByNumber[session.currentQuestionNumber])
            : []
        let searchQueryLow: String = (studyAidsUnlocked && session.showingPassageSearch)
            ? session.passageSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            : ""
        let searchQueryParts: [String] = searchQueryLow.split(whereSeparator: \.isWhitespace).map(String.init)

        var result = AttributedString()

        for (sIdx, sentence) in paragraph.sentences.enumerated() {
            let dialogueSplit = sentence.speakerDialogueSplit
            if sIdx > 0 {
                result.append(AttributedString(dialogueSplit != nil ? "\n" : " "))
            }

            let isSpokenNow = (spokenSentenceId == sentence.id)
            let isLoopingThis = (session.audioPlayer.abLoopSentenceId == sentence.id)
            let hlTone = (studyAidsUnlocked && !session.cleanRetakeMode)
                ? dataStore.sentenceHighlightTone(documentId: document.id, sentenceId: sentence.id)
                : 0
            let isEvidence = (studyAidsUnlocked && session.activeEvidenceSentenceIds.contains(sentence.id)) || isSpokenNow
            let sentBg: Color? = (isEvidence || hlTone == 1)
                ? EnglishPalette.logoBrownSoft(for: colorScheme)
                : (hlTone == 2 ? EnglishPalette.subtleFill(for: colorScheme) : nil)

            // 1-Tap Inline Sentence Play / 2nd-Tap AB Loop Hotspot in Listening Transcript Mode (Real MP3, VAD-Aligned, or Virtual Dialogue!)
            if isListeningPaper && studyAidsUnlocked && session.audioPlayer.isAvailable && session.audioPlayer.hasPlayableTimestamp(for: sentence, in: document) {
                var playGlyph = AttributedString(isLoopingThis ? "↻ " : (isSpokenNow ? "▮▮ " : "▶ "))
                playGlyph.font = .system(size: 11.5, weight: .bold, design: .monospaced)
                playGlyph.foregroundColor = (isSpokenNow || isLoopingThis)
                    ? EnglishPalette.logoBrown(for: colorScheme)
                    : EnglishPalette.mutedInk(for: colorScheme)
                if let enc = sentence.id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
                   let u = URL(string: "english-play://\(enc)") {
                    playGlyph.link = u
                }
                result.append(playGlyph)
            }

            let baseBody: String
            if let ds = dialogueSplit {
                var spkAttr = AttributedString("[\(ds.speaker)] ")
                spkAttr.font = .system(size: 11.5, weight: .bold, design: .monospaced)
                spkAttr.foregroundColor = EnglishPalette.logoBrown(for: colorScheme)
                result.append(spkAttr)
                baseBody = ds.utterance
            } else {
                baseBody = sentence.text
            }

            let rawWords = baseBody
                .replacingOccurrences(of: "\n", with: " \n ")
                .split(separator: " ", omittingEmptySubsequences: true)
                .map(String.init)

            let nonNewlineWords = rawWords.filter { $0 != "\n" }
            var matchedSearchWordIndices: Set<Int> = []
            if !searchQueryParts.isEmpty {
                if searchQueryParts.count == 1 {
                    let needle = searchQueryParts[0]
                    for (wIdx, w) in nonNewlineWords.enumerated() where w.lowercased().contains(needle) {
                        matchedSearchWordIndices.insert(wIdx)
                    }
                } else if nonNewlineWords.count >= searchQueryParts.count {
                    for start in 0...(nonNewlineWords.count - searchQueryParts.count) {
                        var ok = true
                        for offset in 0..<searchQueryParts.count {
                            let cleanW = nonNewlineWords[start + offset].trimmingCharacters(in: .punctuationCharacters).lowercased()
                            if !cleanW.contains(searchQueryParts[offset]) {
                                ok = false
                                break
                            }
                        }
                        if ok {
                            for offset in 0..<searchQueryParts.count {
                                matchedSearchWordIndices.insert(start + offset)
                            }
                        }
                    }
                }
            }

            // Build clean word list for multi-word phrase expansion
            var actualWordIndex = 0
            let encodedSid = sentence.id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? sentence.id

            for (idx, tok) in rawWords.enumerated() {
                if tok == "\n" {
                    result.append(AttributedString("\n"))
                    continue
                }
                if idx > 0 && rawWords[idx - 1] != "\n" {
                    var sp = AttributedString(" ")
                    if let sentBg { sp.backgroundColor = sentBg }
                    result.append(sp)
                }

                let tokenKey = "\(paragraph.id)|\(sentence.id)|\(actualWordIndex)"
                let isSelectedWord = studyAidsUnlocked && session.isTokenWithinActiveSelection(
                    sentenceId: sentence.id,
                    wordIndex: actualWordIndex,
                    fallbackKey: tokenKey
                )
                let isSearchHit = matchedSearchWordIndices.contains(actualWordIndex)
                let cleanedLow = tok.trimmingCharacters(in: .punctuationCharacters).lowercased()
                let isParaphraseMatch = isEvidence && !activeParaphraseWords.isEmpty && activeParaphraseWords.contains(cleanedLow)
                let inNotebook = studyAidsUnlocked && !session.cleanRetakeMode && Self.matchesCollectedSet(token: tok, collectedSet: collectedSet)
                let transQNum = transUnderlineMap[sentence.id]

                var wordAttr = AttributedString(tok)
                wordAttr.font = (isSelectedWord || isSearchHit || isEvidence || isParaphraseMatch || tok == "Directions:") ? boldFont : regularFont
                wordAttr.foregroundColor = isSelectedWord
                    ? EnglishPalette.invertedInk(for: colorScheme)
                    : (isSearchHit ? Color.white : (isParaphraseMatch ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.ink))

                if isSelectedWord {
                    wordAttr.backgroundColor = EnglishPalette.ink
                } else if isSearchHit {
                    wordAttr.backgroundColor = EnglishPalette.logoBrown(for: colorScheme)
                } else if let sentBg {
                    wordAttr.backgroundColor = sentBg
                }

                if !isSelectedWord && !isSearchHit {
                    if isParaphraseMatch || inNotebook {
                        wordAttr.underlineStyle = Text.LineStyle(pattern: .solid, color: EnglishPalette.logoBrown(for: colorScheme))
                    } else if hlTone == 3 || transQNum != nil {
                        wordAttr.underlineStyle = Text.LineStyle(pattern: .solid, color: EnglishPalette.ink.opacity(0.72))
                    }
                }

                if studyAidsUnlocked, let linkURL = URL(string: "english-tok://\(encodedSid)/\(actualWordIndex)") {
                    wordAttr.link = linkURL
                }
                result.append(wordAttr)

                if studyAidsUnlocked && session.showThoughtGroupChunks && Self.isThoughtGroupBoundaryWord(tok) {
                    var slash = AttributedString(" /")
                    slash.font = .system(size: 12.5, weight: .bold, design: .monospaced)
                    slash.foregroundColor = EnglishPalette.logoBrown(for: colorScheme).opacity(0.75)
                    result.append(slash)
                }

                actualWordIndex += 1
            }

            // Subtle 1-Tap Sentence Highlighter Hotspot (✦ / ★)
            if studyAidsUnlocked && !session.cleanRetakeMode {
                var hlGlyph = AttributedString(hlTone > 0 ? " ★" : " ✦")
                hlGlyph.font = .system(size: 10.5, weight: .semibold)
                hlGlyph.foregroundColor = hlTone > 0
                    ? EnglishPalette.logoBrown(for: colorScheme)
                    : EnglishPalette.mutedInk(for: colorScheme).opacity(0.34)
                if let hu = URL(string: "english-hl://\(encodedSid)") {
                    hlGlyph.link = hu
                }
                result.append(hlGlyph)
            }

            if let qNums = reverseEvMap[sentence.id], !qNums.isEmpty {
                for qn in qNums {
                    result.append(AttributedString(" "))
                    var qBadge = AttributedString("[Q\(qn)]")
                    qBadge.font = .system(size: 11, weight: .bold, design: .monospaced)
                    qBadge.foregroundColor = (session.currentQuestionNumber == qn)
                        ? EnglishPalette.logoBrown(for: colorScheme)
                        : EnglishPalette.ink
                    if let qu = URL(string: "english-qjump://\(qn)") {
                        qBadge.link = qu
                    }
                    result.append(qBadge)
                }
            }
        }

        return result
    }

    private static func isThoughtGroupBoundaryWord(_ token: String) -> Bool {
        if let last = token.last, ",;:—".contains(last) { return true }
        return false
    }

    private func handleParagraphLinkTap(
        url: URL,
        paragraph: ArticleParagraph,
        sentencesById: [String: ArticleSentence]
    ) {
        switch url.scheme {
        case "english-qjump":
            if let host = url.host, let qNum = Int(host) {
                EnglishHaptics.lightImpact()
                withAnimation(EnglishMotion.snappy) {
                    session.selectQuestion(qNum, in: document, forceScroll: false, lockBeforeSubmit: policy.lockStudyAidsBeforeSubmit)
                }
            }
        case "english-hl":
            guard studyAidsUnlocked && !session.cleanRetakeMode else { return }
            let sid = (url.host ?? "").removingPercentEncoding ?? (url.host ?? "")
            guard let sent = sentencesById[sid] else { return }
            EnglishHaptics.lightImpact()
            _ = dataStore.cycleSentenceHighlightTone(documentId: document.id, sentenceId: sent.id)
        case "english-play":
            let sid = (url.host ?? "").removingPercentEncoding ?? (url.host ?? "")
            guard let sent = sentencesById[sid] else { return }
            EnglishHaptics.lightImpact()
            let curSpoken = session.audioPlayer.activeSpokenSentenceId(in: document)
            if session.audioPlayer.abLoopSentenceId == sent.id {
                session.audioPlayer.clearABLoop()
            } else if curSpoken == sent.id && session.audioPlayer.isPlaying {
                // 2nd tap on currently playing sentence -> lock into single-sentence AB loop!
                session.audioPlayer.playSentence(sent, theoreticalMax: document.theoreticalAudioDuration, enableLoop: true, documentId: document.id)
                session.showToast("已开启本句 AB 循环精听（再点 ↻ 退出循环）")
            } else {
                session.audioPlayer.playSentence(sent, theoreticalMax: document.theoreticalAudioDuration, enableLoop: false, documentId: document.id)
            }
        case "english-tok":
            guard studyAidsUnlocked else { return }
            let sid = (url.host ?? "").removingPercentEncoding ?? (url.host ?? "")
            let idxStr = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            guard let sent = sentencesById[sid], let wordIdx = Int(idxStr) else { return }
            EnglishHaptics.lightImpact()
            session.selectSentenceWordAt(
                paragraphId: paragraph.id,
                sentence: sent,
                wordIndex: wordIdx,
                paragraphTranslation: paragraph.translation,
                documentId: document.id,
                dataStore: dataStore
            )
        default:
            break
        }
    }

    // MARK: - Framed Letter Box & Cloze / Part B Interactive Slot Renderer

    private func framedLetterPromptBox(paragraph: ArticleParagraph, collectedSet: Set<String>) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            fastAttributedParagraphView(paragraph: paragraph, collectedSet: collectedSet, isListeningPaper: false)
            if let signOff = paragraph.boxSignOff, !signOff.isEmpty {
                HStack {
                    Spacer()
                    Text(signOff)
                        .font(dataStore.englishFontStyle.font(size: 15.5 + dataStore.englishFontSizeScale.delta, weight: .regular))
                        .multilineTextAlignment(.trailing)
                        .lineSpacing(3)
                        .foregroundStyle(EnglishPalette.ink)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(
            RoundedRectangle(cornerRadius: EnglishRadius.xs, style: .continuous)
                .strokeBorder(EnglishPalette.ink.opacity(0.65), lineWidth: 1.0)
        )
    }

    @ViewBuilder
    private func clozeOrPartBFlowParagraphView(paragraph: ArticleParagraph, collectedSet: Set<String>) -> some View {
        let blocks = buildSlotFlowBlocks(for: paragraph)
        let fontStyle = dataStore.englishFontStyle
        let sizeDelta = dataStore.englishFontSizeScale.delta
        let fontDesign: Font.Design = fontStyle.isSerifFamily ? .serif : .default

        VStack(alignment: .leading, spacing: 7) {
            if paragraph.label == "序" {
                EnglishPlainMetaText(text: "段落排序作答链 · 轻触空位切换题号", highlight: true)
            }
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, blockTokens in
                WordFlowLayout(horizontalSpacing: 4.5, verticalSpacing: 5.5 + max(0, sizeDelta * 0.5)) {
                    ForEach(blockTokens) { item in
                        let rawTok = item.token
                        let cleanTok = rawTok.replacingOccurrences(of: "_{3,}", with: "", options: .regularExpression)
                        if cleanTok.isEmpty || rawTok == "____" || rawTok == "_____" {
                            EmptyView()
                        } else if let parsed = parseQuestionMarker(from: cleanTok) {
                            interactiveBlankOrTranslationMarker(parsed: parsed, fontDesign: fontDesign)
                        } else {
                            let isSelected = studyAidsUnlocked && session.isTokenWithinActiveSelection(
                                sentenceId: item.sentence.id,
                                wordIndex: item.wordIndexInSentence,
                                fallbackKey: item.id
                            )
                            let isEvidence = studyAidsUnlocked && session.activeEvidenceSentenceIds.contains(item.sentence.id)
                            let inNotebook = studyAidsUnlocked && !session.cleanRetakeMode && Self.matchesCollectedSet(token: cleanTok, collectedSet: collectedSet)

                            Button {
                                guard studyAidsUnlocked else { return }
                                EnglishHaptics.lightImpact()
                                session.selectSentenceWordAt(
                                    paragraphId: paragraph.id,
                                    sentence: item.sentence,
                                    wordIndex: item.wordIndexInSentence,
                                    paragraphTranslation: paragraph.translation,
                                    documentId: document.id,
                                    dataStore: dataStore
                                )
                            } label: {
                                Text(cleanTok)
                                    .font(fontStyle.font(size: 16.0 + sizeDelta, weight: (isSelected || isEvidence) ? .bold : .regular))
                                    .foregroundStyle(isSelected ? EnglishPalette.invertedInk(for: colorScheme) : EnglishPalette.ink)
                                    .padding(.horizontal, isSelected ? 4 : (isEvidence ? 2 : 0))
                                    .background(
                                        RoundedRectangle(cornerRadius: EnglishRadius.xs, style: .continuous)
                                            .fill(isSelected ? EnglishPalette.ink : (isEvidence ? EnglishPalette.logoBrownSoft(for: colorScheme) : Color.clear))
                                    )
                                    .overlay(alignment: .bottom) {
                                        if !isSelected && inNotebook {
                                            Rectangle()
                                                .fill(EnglishPalette.logoBrown(for: colorScheme))
                                                .frame(height: 1.8)
                                                .offset(y: 1.2)
                                        }
                                    }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    private func buildSlotFlowBlocks(for paragraph: ArticleParagraph) -> [[PassageFlowToken]] {
        var blocks: [[PassageFlowToken]] = [[]]
        var globalIdx = 0
        for sentence in paragraph.sentences {
            var wordIdx = 0
            let lines = sentence.text.components(separatedBy: "\n")
            for (lIdx, line) in lines.enumerated() {
                if lIdx > 0 && !blocks[blocks.count - 1].isEmpty {
                    blocks.append([])
                }
                for sub in line.split(separator: " ") {
                    let tok = String(sub)
                    blocks[blocks.count - 1].append(
                        PassageFlowToken(
                            id: "\(paragraph.id)|\(sentence.id)|\(wordIdx)",
                            token: tok,
                            sentence: sentence,
                            wordIndexInSentence: wordIdx
                        )
                    )
                    wordIdx += 1
                    globalIdx += 1
                }
            }
        }
        return blocks.filter { !$0.isEmpty }
    }

    @ViewBuilder
    private func interactiveBlankOrTranslationMarker(
        parsed: (leading: String, number: Int, isParenStyle: Bool, trailing: String),
        fontDesign: Font.Design
    ) -> some View {
        let markerNum = parsed.number
        let isFocused = session.currentQuestionNumber == markerNum
        let isTranslationBadge = parsed.isParenStyle && document.sourceType == .kaoyan && document.sectionBadge == "译"

        HStack(spacing: 1) {
            if !parsed.leading.isEmpty {
                Text(parsed.leading)
                    .font(.system(size: 16, design: fontDesign))
                    .foregroundStyle(EnglishPalette.ink)
            }
            Button {
                EnglishHaptics.lightImpact()
                withAnimation(EnglishMotion.snappy) {
                    session.selectQuestion(markerNum, in: document, forceScroll: false, lockBeforeSubmit: policy.lockStudyAidsBeforeSubmit)
                }
            } label: {
                if isTranslationBadge {
                    Text("(\(markerNum))")
                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 5.5)
                        .padding(.vertical, 1.5)
                        .background(isFocused ? EnglishPalette.ink : EnglishPalette.subtleFill(for: colorScheme))
                        .foregroundStyle(isFocused ? EnglishPalette.invertedInk(for: colorScheme) : EnglishPalette.logoBrown(for: colorScheme))
                        .clipShape(RoundedRectangle(cornerRadius: EnglishRadius.xs, style: .continuous))
                } else {
                    let slotInfo = clozeOrPartBSlotPresentation(for: markerNum, isFocused: isFocused)
                    Text(slotInfo.label)
                        .font(.system(size: 13.5, weight: .bold, design: slotInfo.useSerif ? fontDesign : .monospaced))
                        .padding(.horizontal, 7.5)
                        .padding(.vertical, 2)
                        .background(slotInfo.bg)
                        .foregroundStyle(slotInfo.fg)
                        .clipShape(RoundedRectangle(cornerRadius: EnglishRadius.xs, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: EnglishRadius.xs, style: .continuous)
                                .strokeBorder(slotInfo.border, lineWidth: slotInfo.borderWidth)
                        )
                }
            }
            .buttonStyle(.plain)

            if !parsed.trailing.isEmpty {
                Text(parsed.trailing)
                    .font(.system(size: 16, design: fontDesign))
                    .foregroundStyle(EnglishPalette.ink)
            }
        }
    }

    private func clozeOrPartBSlotPresentation(
        for qNum: Int,
        isFocused: Bool
    ) -> (label: String, bg: Color, fg: Color, border: Color, borderWidth: CGFloat, useSerif: Bool) {
        let pickedKey = (session.userAnswers[qNum] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let showAnalysis = session.isAnalysisVisible(for: qNum, lockBeforeSubmit: policy.lockStudyAidsBeforeSubmit)
        let qItem = questionsByNumber[qNum]
        let isPartB = document.sectionBadge == "B"

        func displayWord(forKey key: String) -> String {
            guard !key.isEmpty else { return "" }
            if isPartB { return "[\(key)]" }
            if let opts = qItem?.options,
               let hit = opts.first(where: { AnswerEvaluator.normalize($0.key) == AnswerEvaluator.normalize(key) }) {
                return hit.text.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            return key
        }

        let pickedDisplay = displayWord(forKey: pickedKey)
        let acceptedKey = qItem?.acceptedAnswers.first ?? ""
        let acceptedDisplay = displayWord(forKey: acceptedKey)

        if showAnalysis, let qItem {
            let isCorrect = !pickedKey.isEmpty && AnswerEvaluator.isCorrect(userAnswer: pickedKey, acceptedAnswers: qItem.acceptedAnswers)
            if isCorrect {
                return ("\(qNum) · \(pickedDisplay) ✓", EnglishPalette.ink, EnglishPalette.invertedInk(for: colorScheme), isFocused ? EnglishPalette.logoBrown(for: colorScheme) : Color.clear, isFocused ? 1.5 : 0, !isPartB)
            } else {
                let wrongPart = pickedDisplay.isEmpty ? "未填" : pickedDisplay
                return ("\(qNum) · \(wrongPart) → \(acceptedDisplay)", EnglishPalette.logoBrownSoft(for: colorScheme), EnglishPalette.logoBrown(for: colorScheme), EnglishPalette.logoBrown(for: colorScheme), isFocused ? 1.5 : 0.8, !isPartB)
            }
        }

        if !pickedDisplay.isEmpty {
            return ("\(qNum) · \(pickedDisplay)", isFocused ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.ink, isFocused ? Color.white : EnglishPalette.invertedInk(for: colorScheme), Color.clear, 0, !isPartB)
        } else {
            let emptyLabel = isPartB ? "[ \(qNum) · 选段 ]" : "___ \(qNum) ___"
            return (emptyLabel, isFocused ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.logoBrownSoft(for: colorScheme), isFocused ? Color.white : EnglishPalette.logoBrown(for: colorScheme), EnglishPalette.logoBrown(for: colorScheme).opacity(0.42), 0.7, false)
        }
    }

    // MARK: - Dual-Mode Listening Sheet & Inline List of Headings Picker

    @ViewBuilder
    private var listeningExamPaperLeftSheetView: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(document.questionGroups) { grp in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        Text(grp.title)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(EnglishPalette.ink)
                        Spacer()
                        ForEach(grp.highlightedRuleBadges, id: \.self) { b in
                            Text(b)
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .padding(.horizontal, 6.5)
                                .padding(.vertical, 2)
                                .englishInnerSurface(cornerRadius: EnglishRadius.xs, tintBrown: true)
                                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                        }
                    }

                    if !grp.conciseInstructionText.isEmpty {
                        Text(grp.conciseInstructionText)
                            .font(.system(size: 11.5))
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                    }

                    if let figName = grp.imageFilename, !figName.isEmpty,
                       let swiftImg = ExamResourceLocator.swiftUIImage(filename: figName) {
                        Button {
                            session.zoomedFigure = ZoomableFigureItem(filename: figName)
                        } label: {
                            swiftImg
                                .resizable()
                                .scaledToFit()
                                .frame(maxHeight: 240)
                                .padding(6)
                                .background(Color.white)
                                .clipShape(RoundedRectangle(cornerRadius: EnglishRadius.sm))
                        }
                        .buttonStyle(.plain)
                    }

                    if let noteLines = grp.noteSheetLines, !noteLines.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(Array(noteLines.enumerated()), id: \.offset) { _, line in
                                noteSheetInteractiveLine(line: line)
                            }
                        }
                        .padding(11)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .englishInnerSurface(cornerRadius: EnglishRadius.sm)
                    } else {
                        VStack(alignment: .leading, spacing: 8) {
                            if let shared = grp.sharedOptions, !shared.isEmpty {
                                VStack(alignment: .leading, spacing: 4) {
                                    ForEach(shared) { opt in
                                        Text("\(opt.key). \(opt.splitBilingualParts.english)")
                                            .font(dataStore.englishFontStyle.font(size: 13.5, weight: .medium))
                                            .foregroundStyle(EnglishPalette.ink)
                                    }
                                }
                                .padding(9)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .englishInnerSurface(cornerRadius: EnglishRadius.sm)
                            }

                            ForEach(grp.questions) { q in
                                let picked = (session.userAnswers[q.number] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                                let isFocused = session.currentQuestionNumber == q.number
                                VStack(alignment: .leading, spacing: 5) {
                                    Button {
                                        session.selectQuestion(q.number, in: document, forceScroll: false, lockBeforeSubmit: policy.lockStudyAidsBeforeSubmit)
                                    } label: {
                                        HStack(alignment: .top, spacing: 6) {
                                            Text("Q\(q.number)")
                                                .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(isFocused ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.ink)
                                                .foregroundStyle(Color.white)
                                                .clipShape(RoundedRectangle(cornerRadius: EnglishRadius.xs))
                                            Text(q.prompt)
                                                .font(dataStore.englishFontStyle.font(size: 14, weight: .semibold))
                                                .foregroundStyle(EnglishPalette.ink)
                                                .multilineTextAlignment(.leading)
                                            Spacer()
                                        }
                                    }
                                    .buttonStyle(.plain)

                                    if let qOpts = q.options, !qOpts.isEmpty {
                                        VStack(alignment: .leading, spacing: 4) {
                                            ForEach(qOpts) { opt in
                                                let sel = AnswerEvaluator.normalize(picked) == AnswerEvaluator.normalize(opt.key)
                                                Button {
                                                    guard !session.isSubmitted else { return }
                                                    session.currentQuestionNumber = q.number
                                                    session.setAnswer(
                                                        opt.key,
                                                        for: q.number,
                                                        in: document,
                                                        dataStore: policy.persistInProgressDrafts ? dataStore : nil
                                                    )
                                                } label: {
                                                    HStack(alignment: .top, spacing: 6) {
                                                        Text(opt.key)
                                                            .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                                                            .frame(width: 18, alignment: .leading)
                                                        Text(opt.splitBilingualParts.english)
                                                            .font(dataStore.englishFontStyle.font(size: 13.5, weight: sel ? .bold : .regular))
                                                            .multilineTextAlignment(.leading)
                                                        Spacer()
                                                    }
                                                    .padding(.horizontal, 9)
                                                    .padding(.vertical, 6)
                                                    .background(sel ? EnglishPalette.ink : EnglishPalette.subtleFill(for: colorScheme))
                                                    .foregroundStyle(sel ? EnglishPalette.invertedInk(for: colorScheme) : EnglishPalette.ink)
                                                    .clipShape(RoundedRectangle(cornerRadius: EnglishRadius.sm, style: .continuous))
                                                }
                                                .buttonStyle(.plain)
                                            }
                                        }
                                        .padding(.leading, 6)
                                    }
                                }
                                .padding(8)
                                .background(
                                    RoundedRectangle(cornerRadius: EnglishRadius.sm, style: .continuous)
                                        .fill(isFocused ? EnglishPalette.logoBrownSoft(for: colorScheme).opacity(0.45) : Color.clear)
                                )
                            }
                        }
                    }
                }
                .padding(13)
                .englishFlatCard(cornerRadius: EnglishRadius.md)
            }
        }
    }

    @ViewBuilder
    private func noteSheetInteractiveLine(line: String) -> some View {
        let pattern = "\\[(\\d{1,2})\\]\\s*_{2,}"
        if let regex = try? NSRegularExpression(pattern: pattern),
           let m = regex.firstMatch(in: line, range: NSRange(location: 0, length: (line as NSString).length)),
           let qNum = Int((line as NSString).substring(with: m.range(at: 1))) {
            let ns = line as NSString
            let prefix = ns.substring(to: m.range.location)
            let suffix = ns.substring(from: m.range.location + m.range.length)
            let ans = (session.userAnswers[qNum] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let isFocused = session.currentQuestionNumber == qNum

            HStack(alignment: .center, spacing: 5) {
                if !prefix.trimmingCharacters(in: .whitespaces).isEmpty {
                    Text(prefix)
                        .font(dataStore.englishFontStyle.font(size: 14.5, weight: .regular))
                        .foregroundStyle(EnglishPalette.ink)
                }
                Button {
                    EnglishHaptics.lightImpact()
                    session.selectQuestion(qNum, in: document, forceScroll: false, lockBeforeSubmit: policy.lockStudyAidsBeforeSubmit)
                } label: {
                    Text(ans.isEmpty ? "[ \(qNum) ] ________" : "[\(qNum)] \(ans)")
                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(isFocused ? EnglishPalette.logoBrown(for: colorScheme) : (ans.isEmpty ? EnglishPalette.surface : EnglishPalette.ink))
                        .foregroundStyle(isFocused ? Color.white : (ans.isEmpty ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.invertedInk(for: colorScheme)))
                        .clipShape(RoundedRectangle(cornerRadius: EnglishRadius.xs, style: .continuous))
                }
                .buttonStyle(.plain)
                if !suffix.trimmingCharacters(in: .whitespaces).isEmpty {
                    Text(suffix)
                        .font(dataStore.englishFontStyle.font(size: 14.5, weight: .regular))
                        .foregroundStyle(EnglishPalette.ink)
                }
                Spacer(minLength: 0)
            }
        } else {
            let isSectionTitle = !line.hasPrefix("•") && !line.hasPrefix("-") && line.count <= 48 && line == line.uppercased()
            Text(line)
                .font(dataStore.englishFontStyle.font(size: isSectionTitle ? 14.5 : 14.0, weight: isSectionTitle ? .bold : .medium))
                .foregroundStyle(isSectionTitle ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.ink)
                .padding(.top, isSectionTitle ? 3 : 0)
        }
    }

    private func matchedQuestionBadges(forParagraphLabel label: String) -> String {
        let up = label.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard up.count <= 2, up.first?.isLetter == true else { return "" }
        var matchedNums: [Int] = []
        for g in document.questionGroups where g.type == .matching && document.sectionBadge != "选" {
            for q in g.questions {
                let picked = (session.userAnswers[q.number] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                if picked == up {
                    matchedNums.append(q.number)
                }
            }
        }
        guard !matchedNums.isEmpty else { return "" }
        return matchedNums.map { "Q\($0)" }.joined(separator: "·")
    }

    private func listOfHeadingsTarget(forParagraphLabel label: String) -> (group: QuestionGroup, question: QuestionItem)? {
        let cleanLabel = label.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard cleanLabel.count == 1, cleanLabel.first?.isLetter == true else { return nil }
        for grp in document.questionGroups where grp.isListOfHeadingsGroup {
            for q in grp.questions {
                let pUp = q.prompt.uppercased()
                if pUp.range(of: "(?:PARAGRAPH|SECTION)\\s+\(cleanLabel)\\b", options: .regularExpression) != nil || pUp == cleanLabel {
                    return (grp, q)
                }
            }
        }
        return nil
    }

    @ViewBuilder
    private func inlineParagraphHeadingPickerBar(label: String, targetQuestion: QuestionItem, group: QuestionGroup) -> some View {
        let opts = group.sharedOptions ?? targetQuestion.options ?? []
        let picked = (session.userAnswers[targetQuestion.number] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let usedByOtherParagraphs: Set<String> = Set(
            group.questions
                .filter { $0.number != targetQuestion.number }
                .compactMap { (session.userAnswers[$0.number] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
                .filter { !$0.isEmpty }
        )
        let pickedHeadingText = opts.first(where: { $0.key.lowercased() == picked.lowercased() })?.splitBilingualParts.english ?? ""

        HStack(spacing: 6) {
            Menu {
                ForEach(opts) { opt in
                    let used = usedByOtherParagraphs.contains(opt.key.lowercased())
                    Button {
                        guard !session.isSubmitted else { return }
                        session.currentQuestionNumber = targetQuestion.number
                        session.setAnswer(
                            opt.key,
                            for: targetQuestion.number,
                            in: document,
                            dataStore: policy.persistInProgressDrafts ? dataStore : nil
                        )
                    } label: {
                        Text(used ? "[已用] \(opt.key). \(opt.splitBilingualParts.english)" : "\(opt.key). \(opt.splitBilingualParts.english)")
                    }
                }
                if !picked.isEmpty && !session.isSubmitted {
                    Divider()
                    Button("清除本段标题", role: .destructive) {
                        session.setAnswer("", for: targetQuestion.number, in: document, dataStore: policy.persistInProgressDrafts ? dataStore : nil)
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "list.number")
                        .font(.system(size: 10.5, weight: .bold))
                    Text(picked.isEmpty ? "Q\(targetQuestion.number) 选择本段小标题 (Paragraph \(label))" : "Q\(targetQuestion.number) · [\(picked)] \(pickedHeadingText)")
                        .font(.system(size: 11.5, weight: .bold))
                        .lineLimit(1)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 9, weight: .bold))
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 4.5)
                .background(picked.isEmpty ? EnglishPalette.logoBrownSoft(for: colorScheme) : EnglishPalette.ink)
                .foregroundStyle(picked.isEmpty ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.invertedInk(for: colorScheme))
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            Spacer()
        }
    }

    private static func matchesCollectedSet(token: String, collectedSet: Set<String>) -> Bool {
        guard !collectedSet.isEmpty else { return false }
        let cleaned = token.trimmingCharacters(in: .punctuationCharacters).lowercased()
        guard cleaned.count >= 2 else { return false }
        if collectedSet.contains(cleaned) { return true }
        if cleaned.hasSuffix("ies") && cleaned.count > 4 {
            if collectedSet.contains(String(cleaned.dropLast(3)) + "y") { return true }
        }
        if cleaned.hasSuffix("s") && !cleaned.hasSuffix("ss") && cleaned.count > 3 {
            if collectedSet.contains(String(cleaned.dropLast(1))) { return true }
        }
        if cleaned.hasSuffix("es") && cleaned.count > 4 {
            if collectedSet.contains(String(cleaned.dropLast(2))) { return true }
        }
        if cleaned.hasSuffix("ed") && cleaned.count > 4 {
            if collectedSet.contains(String(cleaned.dropLast(2))) || collectedSet.contains(String(cleaned.dropLast(1))) {
                return true
            }
        }
        if cleaned.hasSuffix("ing") && cleaned.count > 5 {
            let stem = String(cleaned.dropLast(3))
            if collectedSet.contains(stem) || collectedSet.contains(stem + "e") {
                return true
            }
        }
        return false
    }

    private func parseQuestionMarker(from token: String) -> (leading: String, number: Int, isParenStyle: Bool, trailing: String)? {
        let leadSet = CharacterSet(charactersIn: "\"'“”‘’")
        let trailSet = CharacterSet(charactersIn: ".,;:!?%\"'“”‘’")

        var rest = Substring(token)
        var leading = ""
        while let first = rest.unicodeScalars.first, leadSet.contains(first) {
            leading.unicodeScalars.append(first)
            rest = rest.dropFirst()
        }
        var trailingScalars: [UnicodeScalar] = []
        while let last = rest.unicodeScalars.last, trailSet.contains(last) {
            trailingScalars.insert(last, at: 0)
            rest = rest.dropLast()
        }
        var trailing = ""
        for sc in trailingScalars { trailing.unicodeScalars.append(sc) }

        if rest.hasPrefix("[") && rest.hasSuffix("]") {
            let digits = rest.dropFirst().dropLast()
            if let num = Int(digits), validQuestionNumbers.contains(num) {
                return (leading, num, false, trailing)
            }
        }
        if rest.hasPrefix("(") && rest.hasSuffix(")") {
            let digits = rest.dropFirst().dropLast()
            if let num = Int(digits), validQuestionNumbers.contains(num) {
                return (leading, num, true, trailing)
            }
        }
        return nil
    }
}
