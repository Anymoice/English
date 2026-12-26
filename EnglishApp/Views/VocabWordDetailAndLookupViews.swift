import SwiftUI

// MARK: - Scoped Host Environment for Vocab Inline Word-Tap Popover

private struct VocabLookupScopeKey: EnvironmentKey {
    static let defaultValue: String = "root"
}

extension EnvironmentValues {
    var vocabLookupScope: String {
        get { self[VocabLookupScopeKey.self] }
        set { self[VocabLookupScopeKey.self] = newValue }
    }
}

extension VocabWordTapLookupController {
    var activeHostScope: String {
        guard let pipeIdx = activeContextId.firstIndex(of: "|") else { return "root" }
        return String(activeContextId[..<pipeIdx])
    }
}

// MARK: - 1. Clickable English Sentence / Phrase View for Vocab Flashcards, Spelling & 7-Dim Blocks

struct VocabClickableEnglishText: View {
    let text: String
    let contextKey: String
    var translation: String = ""
    var sourceTitle: String = "词书语境精读"
    var highlightLemma: String? = nil
    var fontSize: CGFloat = 15.5
    var fontWeight: Font.Weight = .regular
    var lineSpacing: CGFloat = 4.0

    @Environment(LibraryStore.self) private var library
    @Environment(EnglishDataStore.self) private var dataStore
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.vocabLookupScope) private var lookupScope

    var body: some View {
        let scopedId = "\(lookupScope)|\(contextKey)"
        let cleanLine = text.replacingOccurrences(of: "\n", with: " ")
        let attr = buildClickableAttributed(
            sentence: cleanLine,
            scopedContextId: scopedId
        )

        Text(attr)
            .lineSpacing(lineSpacing)
            .environment(\.openURL, OpenURLAction { url in
                guard url.scheme == "english-vtok",
                      let host = url.host,
                      let wordIdx = Int(host) else {
                    return .discarded
                }
                EnglishHaptics.lightImpact()
                library.vocabLookup.tapWord(
                    contextId: scopedId,
                    sentenceEn: cleanLine,
                    sentenceZh: translation,
                    sourceTitle: sourceTitle,
                    wordIndex: wordIdx
                )
                return .handled
            })
    }

    private func buildClickableAttributed(sentence: String, scopedContextId: String) -> AttributedString {
        let words = sentence.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
        guard !words.isEmpty else { return AttributedString(sentence) }

        let fontStyle = dataStore.englishFontStyle
        let baseFont = fontStyle.font(size: fontSize, weight: fontWeight)
        let boldFont = fontStyle.font(size: fontSize, weight: .bold)
        let accent = EnglishPalette.logoBrown(for: colorScheme)
        let lemmaStems = highlightLemma.map { VocabTextHighlighter.lemmaMatchStems(from: $0) } ?? []
        let collectedSet = dataStore.collectedOrStarredLemmas

        var result = AttributedString()
        for (idx, tok) in words.enumerated() {
            if idx > 0 {
                let prevSelected = library.vocabLookup.isWordSelected(contextId: scopedContextId, wordIndex: idx - 1)
                let curSelected = library.vocabLookup.isWordSelected(contextId: scopedContextId, wordIndex: idx)
                var sp = AttributedString(" ")
                if prevSelected && curSelected {
                    sp.backgroundColor = EnglishPalette.ink
                }
                result.append(sp)
            }

            let isBlankMask = tok.contains("___")
            let alphaLow = tok.trimmingCharacters(in: CharacterSet.letters.inverted).lowercased()
            let isSelected = !isBlankMask && library.vocabLookup.isWordSelected(contextId: scopedContextId, wordIndex: idx)
            let isTargetHeadword = !isBlankMask && !alphaLow.isEmpty && lemmaStems.contains(where: { alphaLow.hasPrefix($0) })
            let isInNotebook = !isBlankMask && !isTargetHeadword && alphaLow.count >= 3 && collectedSet.contains(alphaLow)

            var part = AttributedString(tok)
            part.font = (isSelected || isTargetHeadword) ? boldFont : baseFont

            if isSelected {
                part.foregroundColor = EnglishPalette.invertedInk(for: colorScheme)
                part.backgroundColor = EnglishPalette.ink
            } else if isTargetHeadword {
                part.foregroundColor = accent
            } else {
                part.foregroundColor = EnglishPalette.ink
            }

            if !isSelected && isInNotebook {
                part.underlineStyle = Text.LineStyle(pattern: .solid, color: accent.opacity(0.85))
            }

            if !isBlankMask && !alphaLow.isEmpty,
               let u = URL(string: "english-vtok://\(idx)") {
                part.link = u
            }
            result.append(part)
        }
        return result
    }
}

// MARK: - 2. Inline Word & Continuous Phrase Lookup Popover for Vocab Module

struct VocabInlineWordLookupPopover: View {
    let entry: WordLookupEntry
    var allowFullDetailJump: Bool = true

    @Environment(LibraryStore.self) private var library
    @Environment(EnglishDataStore.self) private var dataStore
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let lookup = library.vocabLookup
        let fullSyl = SyllabusLexiconService.shared.fullEntry(forLemma: entry.lemma)
        let alreadyCollected = dataStore.isLemmaInNotebook(entry.lemma)
        let isMultiWordSpan = lookup.spanEnd > lookup.spanStart

        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 10) {
                // Header: Lemma + Phonetic + Pronunciation + Jump to Full 7-Dim Sheet
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(entry.lemma)
                        .font(dataStore.englishFontStyle.font(size: 20.5, weight: .bold))
                        .foregroundStyle(EnglishPalette.ink)

                    let ph = fullSyl?.phonetic.isEmpty == false ? (fullSyl?.phonetic ?? entry.phonetic) : entry.phonetic
                    if !ph.isEmpty {
                        Text(ph)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    Button {
                        SpeechService.shared.speak(entry.lemma, accent: dataStore.pronunciationAccent)
                    } label: {
                        Image(systemName: "speaker.wave.2.fill")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(EnglishPalette.ink)
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    if allowFullDetailJump, let hydrated = dataStore.fullWordForLemma(entry.lemma) {
                        Button {
                            lookup.clear()
                            lookup.inspectingFullWord = hydrated
                        } label: {
                            Text("完整详解 ›")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                        }
                        .buttonStyle(.plain)
                    }
                }

                // Continuous Multi-Word Phrase Expansion Bar (← 左扩 / 右扩 → / 重置)
                if lookup.selectedWords.count > 1 {
                    HStack(spacing: 6) {
                        EnglishPlainMetaText(text: isMultiWordSpan ? "已选 \(lookup.selectedSpanWordCount) 词短语" : "连续选词")
                        Spacer()
                        Button {
                            EnglishHaptics.lightImpact()
                            lookup.expandSpan(leftDelta: -1, rightDelta: 0)
                        } label: {
                            Text("← 左扩")
                                .font(.system(size: 11, weight: .semibold))
                                .padding(.horizontal, 7.5)
                                .padding(.vertical, 3.5)
                                .englishInnerSurface(cornerRadius: EnglishRadius.xs)
                                .foregroundStyle(lookup.canExpandLeft ? EnglishPalette.ink : EnglishPalette.mutedInk(for: colorScheme).opacity(0.4))
                        }
                        .buttonStyle(.plain)
                        .disabled(!lookup.canExpandLeft)

                        Button {
                            EnglishHaptics.lightImpact()
                            lookup.expandSpan(leftDelta: 0, rightDelta: 1)
                        } label: {
                            Text("右扩 →")
                                .font(.system(size: 11, weight: .semibold))
                                .padding(.horizontal, 7.5)
                                .padding(.vertical, 3.5)
                                .englishInnerSurface(cornerRadius: EnglishRadius.xs)
                                .foregroundStyle(lookup.canExpandRight ? EnglishPalette.ink : EnglishPalette.mutedInk(for: colorScheme).opacity(0.4))
                        }
                        .buttonStyle(.plain)
                        .disabled(!lookup.canExpandRight)

                        if isMultiWordSpan {
                            Button {
                                lookup.resetSpanToAnchor()
                            } label: {
                                Text("重置")
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                // Primary Meaning
                Text(fullSyl?.briefDefinition ?? entry.definition)
                    .font(.system(size: 15, weight: .semibold))
                    .lineSpacing(2.5)
                    .foregroundStyle(EnglishPalette.ink)
                    .fixedSize(horizontal: false, vertical: true)

                // Contextual Multi-Word Phrase Hit Card
                if let phraseHit = entry.matchedPhrase, !isMultiWordSpan {
                    let phraseSaved = dataStore.isLemmaInNotebook(phraseHit.phrase)
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) {
                            EnglishPlainMetaText(text: "语境短语", highlight: true)
                            Text(phraseHit.phrase)
                                .font(dataStore.englishFontStyle.font(size: 14.5, weight: .bold))
                                .foregroundStyle(EnglishPalette.ink)
                            Spacer()
                            Button {
                                SpeechService.shared.speak(phraseHit.phrase, accent: dataStore.pronunciationAccent)
                            } label: {
                                Image(systemName: "speaker.wave.2")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                            }
                            .buttonStyle(.plain)
                            Button {
                                let phEntry = WordLookupEntry(
                                    surface: phraseHit.phrase,
                                    lemma: phraseHit.phrase,
                                    phonetic: phraseHit.phonetic,
                                    definition: phraseHit.definition
                                )
                                saveWordToNotebook(phEntry)
                            } label: {
                                Text(phraseSaved ? "已收短语" : "+ 收短语")
                                    .font(.system(size: 10.5, weight: .bold))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(phraseSaved ? EnglishPalette.subtleFill(for: colorScheme) : EnglishPalette.ink)
                                    .foregroundStyle(phraseSaved ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.invertedInk(for: colorScheme))
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                        Text(phraseHit.definition)
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(EnglishPalette.ink.opacity(0.9))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(9)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .englishInnerSurface(cornerRadius: EnglishRadius.sm)
                }

                if let note = fullSyl?.examNote, !note.isEmpty {
                    Text(note)
                        .font(.system(size: 11.5))
                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                        .fixedSize(horizontal: false, vertical: true)
                }

                // 7-Dimension Lexical Preview (词根 / 派生 / 形近 / 近义 / 搭配)
                if let full = fullSyl {
                    Divider()
                    VStack(alignment: .leading, spacing: 5.5) {
                        if !full.etymology.isEmpty {
                            popoverMiniRow(label: "词根", content: full.etymology)
                        }
                        if !full.derivatives.isEmpty {
                            let derivText = full.derivatives.prefix(3).map { "\($0.word) (\($0.meaning))" }.joined(separator: "；")
                            popoverMiniRow(label: "派生", content: derivText)
                        }
                        if !full.lookAlikes.isEmpty {
                            let lookText = full.lookAlikes.prefix(3).map { "\($0.word) (\($0.meaning))" }.joined(separator: "；")
                            popoverMiniRow(label: "形近", content: lookText)
                        }
                        if !full.synonyms.isEmpty {
                            let synText = full.synonyms.prefix(3).map(\.word).joined(separator: " / ")
                            popoverMiniRow(label: "近义", content: synText)
                        }
                        if !full.collocations.isEmpty {
                            let colText = full.collocations.prefix(2).map { "\($0.word) \($0.meaning)" }.joined(separator: " · ")
                            popoverMiniRow(label: "搭配", content: colText)
                        }
                    }
                }

                if !lookup.selectedContextSentenceEn.isEmpty {
                    Divider()
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            EnglishPlainMetaText(text: lookup.selectedContextSource, highlight: true)
                            Spacer()
                            Button {
                                SpeechService.shared.speak(lookup.selectedContextSentenceEn, accent: dataStore.pronunciationAccent)
                            } label: {
                                Label("读例句", systemImage: "speaker.wave.2")
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                            }
                            .buttonStyle(.plain)
                        }
                        Text(lookup.selectedContextSentenceEn)
                            .font(dataStore.englishFontStyle.font(size: 12.5, weight: .regular))
                            .foregroundStyle(.secondary)
                            .lineLimit(3)
                        if !lookup.selectedContextSentenceZh.isEmpty {
                            Text(lookup.selectedContextSentenceZh)
                                .font(.system(size: 11.5))
                                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                .lineLimit(2)
                        }
                    }
                }

                // Collect / Remove Action Row
                HStack(spacing: 8) {
                    if alreadyCollected {
                        Button {
                            EnglishHaptics.lightImpact()
                            dataStore.removeWordFromNotebook(lemma: entry.lemma)
                            lookup.clear()
                            lookup.showToast("已从生词本移除：\(entry.lemma)")
                        } label: {
                            Label("移出生词本", systemImage: "bookmark.slash")
                                .font(.system(size: 13, weight: .semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                                .englishInnerSurface(cornerRadius: EnglishRadius.sm)
                                .foregroundStyle(EnglishPalette.ink)
                        }
                        .buttonStyle(EnglishPressButtonStyle())

                        if !lookup.selectedContextSentenceEn.isEmpty {
                            Button {
                                saveWordToNotebook(entry)
                            } label: {
                                Text("追加本句")
                                    .font(.system(size: 13, weight: .bold))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 9)
                                    .englishInnerSurface(cornerRadius: EnglishRadius.sm, tintBrown: true)
                                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                            }
                            .buttonStyle(EnglishPressButtonStyle())
                        }
                    } else {
                        Button {
                            saveWordToNotebook(entry)
                        } label: {
                            Label(isMultiWordSpan ? "收入真题生词/短语本" : "收入真题生词本", systemImage: "bookmark.fill")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9.5)
                                .background(EnglishPalette.ink)
                                .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                                .clipShape(RoundedRectangle(cornerRadius: EnglishRadius.sm, style: .continuous))
                        }
                        .buttonStyle(EnglishPressButtonStyle())
                    }
                }
            }
            .padding(15)
        }
        .frame(width: 330)
        .frame(maxHeight: 400)
    }

    private func popoverMiniRow(label: String, content: String) -> some View {
        HStack(alignment: .top, spacing: 7) {
            Text(label)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                .frame(width: 26, alignment: .leading)
            Text(content)
                .font(.system(size: 12))
                .lineSpacing(2)
                .foregroundStyle(EnglishPalette.ink.opacity(0.9))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func saveWordToNotebook(_ targetEntry: WordLookupEntry) {
        EnglishHaptics.successNotification()
        let lookup = library.vocabLookup
        let sentText = lookup.selectedContextSentenceEn.isEmpty ? targetEntry.surface : lookup.selectedContextSentenceEn
        let syntheticSentence = ArticleSentence(
            id: "vocab_\(abs(sentText.hashValue))",
            text: sentText,
            audioStart: nil,
            audioEnd: nil
        )
        let saved = dataStore.captureWord(
            entry: targetEntry,
            sourceTitle: lookup.selectedContextSource,
            sentence: syntheticSentence,
            paragraphTranslation: lookup.selectedContextSentenceZh
        )
        lookup.clear()
        lookup.showToast("已收入生词本：\(saved.lemma)")
    }
}

// MARK: - Reusable Scoped Popover + Toast + Full-Detail Sheet Host Modifier

struct VocabLookupHostModifier: ViewModifier {
    let scope: String
    var allowNestedDetailSheet: Bool = true

    @Environment(LibraryStore.self) private var library
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content
            .environment(\.vocabLookupScope, scope)
            .popover(isPresented: Binding(
                get: { library.vocabLookup.isPresented && library.vocabLookup.activeHostScope == scope },
                set: { if !$0 && library.vocabLookup.activeHostScope == scope { library.vocabLookup.clear() } }
            )) {
                if let entry = library.vocabLookup.selectedWordEntry {
                    VocabInlineWordLookupPopover(entry: entry, allowFullDetailJump: allowNestedDetailSheet)
                        .presentationCompactAdaptation(.popover)
                }
            }
            .overlay(alignment: .bottom) {
                if let toast = library.vocabLookup.toastMessage, allowNestedDetailSheet {
                    Text(toast)
                        .font(.system(size: 12.5, weight: .bold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(EnglishPalette.ink)
                        .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                        .clipShape(Capsule())
                        .padding(.bottom, 74)
                        .transition(.opacity)
                }
            }
    }
}

extension View {
    func englishVocabLookupHost(scope: String, allowNestedDetailSheet: Bool = true) -> some View {
        modifier(VocabLookupHostModifier(scope: scope, allowNestedDetailSheet: allowNestedDetailSheet))
    }
}

// MARK: - 3. Real Exam Concordance Block (Sub-2ms FTS5 + Clickable Words!)

struct ExamCorpusConcordanceBlock: View {
    let queryLemma: String
    var onJumpComplete: (() -> Void)? = nil

    @Environment(LibraryStore.self) private var library
    @Environment(EnglishDataStore.self) private var dataStore
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let hits = library.examCorpusHits(forLemma: queryLemma, limit: 8)
        if !hits.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("真题考源 · 历年原句出现 \(hits.count)\(hits.count >= 8 ? "+" : "") 处")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                    Spacer()
                    EnglishPlainMetaText(text: "点任意词即查")
                }

                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(hits.enumerated()), id: \.element.id) { idx, hit in
                        VStack(alignment: .leading, spacing: 5) {
                            HStack(spacing: 6) {
                                Text(hit.sourceBadge)
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                Spacer()
                                Button {
                                    SpeechService.shared.speak(hit.sentenceText, accent: dataStore.pronunciationAccent)
                                } label: {
                                    Image(systemName: "speaker.wave.2")
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                }
                                .buttonStyle(.plain)

                                Button {
                                    onJumpComplete?()
                                    library.openExamAtCorpusHit(hit, dataStore: dataStore)
                                } label: {
                                    Text("跳转原卷 ›")
                                        .font(.system(size: 11.5, weight: .bold))
                                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                }
                                .buttonStyle(.plain)
                            }

                            VocabClickableEnglishText(
                                text: hit.sentenceText,
                                contextKey: "conc_\(hit.id)",
                                translation: hit.translation,
                                sourceTitle: hit.sourceBadge,
                                highlightLemma: queryLemma,
                                fontSize: 14.5,
                                fontWeight: .regular,
                                lineSpacing: 3.5
                            )

                            if !hit.translation.isEmpty {
                                Text(hit.translation)
                                    .font(.system(size: 12.5))
                                    .lineSpacing(2.5)
                                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                    .lineLimit(2)
                            }
                        }
                        if idx < hits.count - 1 {
                            Divider().opacity(0.55)
                        }
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .englishFlatCard(cornerRadius: 15)
        }
    }
}

// MARK: - 4. Standalone Word Entry Detail Sheet (with Interactive Word-Tap Lookup!)

struct WordEntryDetailSheet: View {
    let wordId: String
    let fallbackWord: VocabWord
    var lookupScope: String = "detailSheet"

    @Environment(EnglishDataStore.self) private var dataStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let word = dataStore.fullWord(forId: wordId) ?? fallbackWord

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .center, spacing: 14) {
                            Text(word.isMastered ? "已牢记" : (word.reviewCount > 0 ? "已背 \(word.reviewCount) 次" : "新词"))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(word.isMastered ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.mutedInk(for: colorScheme))

                            Spacer()

                            Button {
                                EnglishHaptics.successNotification()
                                withAnimation(.spring(response: 0.28, dampingFraction: 0.55)) {
                                    dataStore.markWordMastered(id: word.id)
                                }
                            } label: {
                                Image(systemName: word.isMastered ? "checkmark.seal.fill" : "checkmark.seal")
                                    .font(.system(size: 17, weight: .semibold))
                                    .foregroundStyle(word.isMastered ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.mutedInk(for: colorScheme))
                                    .symbolEffect(.bounce, value: word.isMastered)
                                    .frame(width: 32, height: 32)
                            }
                            .buttonStyle(EnglishPressButtonStyle())

                            Button {
                                EnglishHaptics.lightImpact()
                                dataStore.toggleStar(wordId: word.id)
                            } label: {
                                Image(systemName: word.isStarred ? "bookmark.fill" : "bookmark")
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundStyle(word.isStarred ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.mutedInk(for: colorScheme))
                                    .frame(width: 32, height: 32)
                            }
                            .buttonStyle(.plain)
                        }

                        Text(word.lemma)
                            .font(dataStore.englishFontStyle.font(size: 32, weight: .bold))
                            .foregroundStyle(EnglishPalette.ink)

                        HStack(spacing: 10) {
                            if !word.phonetic.isEmpty {
                                Text(word.phonetic)
                                    .font(.system(size: 15.5))
                                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                            }
                            Button {
                                SpeechService.shared.speak(word.lemma, accent: dataStore.pronunciationAccent)
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "speaker.wave.2.fill")
                                        .font(.system(size: 12))
                                    Text(dataStore.pronunciationAccent.shortLabel)
                                        .font(.system(size: 11.5, weight: .semibold))
                                }
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(EnglishPalette.subtleFill(for: colorScheme))
                                .foregroundStyle(EnglishPalette.ink)
                                .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .englishFlatCard(cornerRadius: 16)

                    VocabSevenDimensionsDetailView(word: word)

                    ExamCorpusConcordanceBlock(queryLemma: word.lemma) {
                        dismiss()
                    }
                }
                .padding(16)
            }
            .background(EnglishPalette.canvas)
            .navigationTitle("词条详解")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
        .englishVocabLookupHost(scope: lookupScope, allowNestedDetailSheet: false)
    }
}

// MARK: - 5. Pure 7 Flat Blocks Study View (词义 / 词根 / 派生 / 形近 / 近义 / 搭配 / 例句 — Every Word Tappable!)

struct VocabSevenDimensionsDetailView: View {
    let word: VocabWord

    @Environment(LibraryStore.self) private var library
    @Environment(EnglishDataStore.self) private var dataStore
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.vocabLookupScope) private var lookupScope

    var body: some View {
        let allExamples = word.allDisplayExamples

        VStack(alignment: .leading, spacing: 10) {
            // 1. 词义
            VStack(alignment: .leading, spacing: 9) {
                cleanBlockTitle("词义")

                Text(word.briefDefinition)
                    .font(.system(size: 18.5, weight: .bold))
                    .lineSpacing(3)
                    .foregroundStyle(EnglishPalette.ink)

                if !word.examNote.isEmpty {
                    Text(word.examNote)
                        .font(.system(size: 13))
                        .lineSpacing(3)
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .englishFlatCard(cornerRadius: 15)

            // 2. 词根
            if !word.etymology.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    cleanBlockTitle("词根")

                    Text(word.etymology)
                        .font(.system(size: 14.5))
                        .lineSpacing(4)
                        .foregroundStyle(EnglishPalette.ink)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .englishFlatCard(cornerRadius: 15)
            }

            // 3. 派生 (1-tap lookup popover on any derivative!)
            if !word.derivatives.isEmpty {
                pureRelatedBlock(title: "派生", items: word.derivatives, tag: "deriv")
            }

            // 4. 形近易混词拼写差异对照表 (1-tap lookup popover on any look-alike!)
            if !word.lookAlikes.isEmpty {
                lookAlikeComparisonTableBlock(headword: word.lemma, headMeaning: word.briefDefinition, items: word.lookAlikes)
            }

            // 5. 近义 (1-tap lookup popover on any synonym!)
            if !word.synonyms.isEmpty {
                pureRelatedBlock(title: "近义", items: word.synonyms, tag: "syn")
            }

            // 6. 搭配 (every word in collocation is clickable for instant word/phrase lookup!)
            if !word.collocations.isEmpty {
                VStack(alignment: .leading, spacing: 9) {
                    HStack {
                        cleanBlockTitle("搭配")
                        Spacer()
                        EnglishPlainMetaText(text: "点词查释义")
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(Array(word.collocations.enumerated()), id: \.element.id) { idx, col in
                            VStack(alignment: .leading, spacing: 2.5) {
                                VocabClickableEnglishText(
                                    text: col.word,
                                    contextKey: "col_\(word.id)_\(idx)",
                                    translation: col.meaning,
                                    sourceTitle: "\(word.lemma) · 高频搭配",
                                    fontSize: 15.0,
                                    fontWeight: .semibold,
                                    lineSpacing: 2.5
                                )
                                Text(col.meaning)
                                    .font(.system(size: 13))
                                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                            }
                            if idx < word.collocations.count - 1 {
                                Divider().opacity(0.55)
                            }
                        }
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .englishFlatCard(cornerRadius: 15)
            }

            // 7. 例句 (every English word in every example is clickable just like the true-exam reader!)
            if !allExamples.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        cleanBlockTitle("例句")
                        Spacer()
                        EnglishPlainMetaText(text: "轻触任意单词弹窗查词")
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(Array(allExamples.enumerated()), id: \.element.id) { idx, ex in
                            VStack(alignment: .leading, spacing: 5) {
                                HStack(spacing: 6) {
                                    if let src = ex.source, !src.isEmpty {
                                        Text(src)
                                            .font(.system(size: 11, weight: .bold))
                                            .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                    }
                                    Spacer()
                                    Button {
                                        SpeechService.shared.speak(ex.en, accent: dataStore.pronunciationAccent)
                                    } label: {
                                        Image(systemName: "speaker.wave.2")
                                            .font(.system(size: 11.5))
                                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                    }
                                    .buttonStyle(.plain)
                                }

                                VocabClickableEnglishText(
                                    text: ex.en,
                                    contextKey: "ex_\(word.id)_\(idx)",
                                    translation: ex.zh,
                                    sourceTitle: ex.source ?? "\(word.lemma) · 语境例句",
                                    highlightLemma: word.lemma,
                                    fontSize: 15.5,
                                    fontWeight: .regular,
                                    lineSpacing: 4.0
                                )

                                if !ex.zh.isEmpty {
                                    Text(ex.zh)
                                        .font(.system(size: 13.5))
                                        .lineSpacing(3)
                                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                }
                            }
                            if idx < allExamples.count - 1 {
                                Divider().opacity(0.55)
                            }
                        }
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .englishFlatCard(cornerRadius: 15)
            }
        }
    }

    private func cleanBlockTitle(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
    }

    private func pureRelatedBlock(title: String, items: [VocabRelatedItem], tag: String) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                cleanBlockTitle(title)
                Spacer()
                EnglishPlainMetaText(text: "点词弹窗详解")
            }

            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(items.enumerated()), id: \.element.id) { idx, item in
                    let ctxId = "\(lookupScope)|\(tag)_\(word.id)_\(idx)"
                    let isSelected = library.vocabLookup.isPresented && library.vocabLookup.activeContextId == ctxId
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Button {
                            EnglishHaptics.lightImpact()
                            library.vocabLookup.tapDirectExpression(
                                contextId: ctxId,
                                expression: item.word,
                                contextZh: item.meaning,
                                sourceTitle: "\(word.lemma) · \(title)关联词"
                            )
                        } label: {
                            Text(item.word)
                                .font(dataStore.englishFontStyle.font(size: 15, weight: .semibold))
                                .padding(.horizontal, isSelected ? 5 : 0)
                                .padding(.vertical, isSelected ? 1.5 : 0)
                                .background(isSelected ? EnglishPalette.ink : Color.clear)
                                .foregroundStyle(isSelected ? EnglishPalette.invertedInk(for: colorScheme) : EnglishPalette.ink)
                                .clipShape(RoundedRectangle(cornerRadius: EnglishRadius.xs))
                                .frame(minWidth: 94, alignment: .leading)
                        }
                        .buttonStyle(.plain)

                        Text(item.meaning)
                            .font(.system(size: 13.5))
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    if idx < items.count - 1 {
                        Divider().opacity(0.55)
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .englishFlatCard(cornerRadius: 15)
    }

    private func lookAlikeComparisonTableBlock(headword: String, headMeaning: String, items: [VocabRelatedItem]) -> some View {
        let accent = EnglishPalette.logoBrown(for: colorScheme)
        return VStack(alignment: .leading, spacing: 9) {
            HStack {
                cleanBlockTitle("形近易混对比")
                Spacer()
                Text("差异字母高亮 · 点词即查")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(accent)
            }

            VStack(alignment: .leading, spacing: 7) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("本词")
                        .font(.system(size: 10, weight: .bold))
                        .padding(.horizontal, 5.5)
                        .padding(.vertical, 1.5)
                        .background(EnglishPalette.ink)
                        .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                    Text(headword)
                        .font(dataStore.englishFontStyle.font(size: 15, weight: .bold))
                        .foregroundStyle(EnglishPalette.ink)
                        .frame(minWidth: 92, alignment: .leading)
                    Text(headMeaning)
                        .font(.system(size: 13))
                        .foregroundStyle(EnglishPalette.ink.opacity(0.88))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                Divider().opacity(0.55)

                ForEach(Array(items.enumerated()), id: \.element.id) { idx, item in
                    let ctxId = "\(lookupScope)|look_\(word.id)_\(idx)"
                    let isSelected = library.vocabLookup.isPresented && library.vocabLookup.activeContextId == ctxId
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Button {
                            SpeechService.shared.speak(item.word, accent: dataStore.pronunciationAccent)
                        } label: {
                            Image(systemName: "speaker.wave.2")
                                .font(.system(size: 11))
                                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                .frame(width: 24)
                        }
                        .buttonStyle(.plain)

                        Button {
                            EnglishHaptics.lightImpact()
                            library.vocabLookup.tapDirectExpression(
                                contextId: ctxId,
                                expression: item.word,
                                contextZh: item.meaning,
                                sourceTitle: "与 \(headword) 形近易混"
                            )
                        } label: {
                            if isSelected {
                                Text(item.word)
                                    .font(dataStore.englishFontStyle.font(size: 15, weight: .bold))
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1.5)
                                    .background(EnglishPalette.ink)
                                    .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                                    .clipShape(RoundedRectangle(cornerRadius: EnglishRadius.xs))
                                    .frame(minWidth: 92, alignment: .leading)
                            } else {
                                Text(VocabTextHighlighter.orthographicDiffAttributed(candidate: item.word, against: headword, accent: accent))
                                    .font(dataStore.englishFontStyle.font(size: 15, weight: .semibold))
                                    .foregroundStyle(EnglishPalette.ink)
                                    .frame(minWidth: 92, alignment: .leading)
                            }
                        }
                        .buttonStyle(.plain)

                        Text(item.meaning)
                            .font(.system(size: 13.5))
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    if idx < items.count - 1 {
                        Divider().opacity(0.55)
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .englishFlatCard(cornerRadius: 15)
    }
}

// MARK: - 6. Lexical Text Highlighting & Cloze Masking Utilities

enum VocabTextHighlighter {
    static func orthographicDiffAttributed(candidate: String, against reference: String, accent: Color) -> AttributedString {
        let candChars = Array(candidate)
        let refChars = Array(reference.lowercased())
        let candLower = Array(candidate.lowercased())
        let n = candLower.count
        let m = refChars.count
        guard n > 0, m > 0 else { return AttributedString(candidate) }

        var dp = Array(repeating: Array(repeating: 0, count: m + 1), count: n + 1)
        for i in stride(from: n - 1, through: 0, by: -1) {
            for j in stride(from: m - 1, through: 0, by: -1) {
                if candLower[i] == refChars[j] {
                    dp[i][j] = 1 + dp[i + 1][j + 1]
                } else {
                    dp[i][j] = max(dp[i + 1][j], dp[i][j + 1])
                }
            }
        }
        var matchedIndices = Set<Int>()
        var i = 0, j = 0
        while i < n && j < m {
            if candLower[i] == refChars[j] {
                matchedIndices.insert(i)
                i += 1; j += 1
            } else if dp[i + 1][j] >= dp[i][j + 1] {
                i += 1
            } else {
                j += 1
            }
        }

        var out = AttributedString()
        for (idx, ch) in candChars.enumerated() {
            var part = AttributedString(String(ch))
            if !matchedIndices.contains(idx) {
                part.foregroundColor = accent
                part.inlinePresentationIntent = .stronglyEmphasized
            }
            out.append(part)
        }
        return out
    }

    static func highlightedSentence(_ sentence: String, lemma: String, accent: Color) -> AttributedString {
        var attr = AttributedString(sentence)
        let stems = lemmaMatchStems(from: lemma)
        guard !stems.isEmpty else { return attr }

        let lowerSentence = sentence.lowercased()
        for stem in stems {
            var searchStart = lowerSentence.startIndex
            while let range = lowerSentence.range(of: stem, range: searchStart..<lowerSentence.endIndex) {
                var wordEnd = range.upperBound
                while wordEnd < lowerSentence.endIndex, lowerSentence[wordEnd].isLetter {
                    wordEnd = lowerSentence.index(after: wordEnd)
                }
                let isWordStart = range.lowerBound == lowerSentence.startIndex
                    || !lowerSentence[lowerSentence.index(before: range.lowerBound)].isLetter
                if isWordStart,
                   let attrStart = AttributedString.Index(range.lowerBound, within: attr),
                   let attrEnd = AttributedString.Index(wordEnd, within: attr) {
                    attr[attrStart..<attrEnd].foregroundColor = accent
                    attr[attrStart..<attrEnd].inlinePresentationIntent = .stronglyEmphasized
                }
                searchStart = wordEnd
            }
        }
        return attr
    }

    static func maskedSentence(_ sentence: String, lemma: String) -> String {
        let stems = lemmaMatchStems(from: lemma)
        guard !stems.isEmpty else { return sentence }
        var output = sentence
        for stem in stems {
            let pattern = "\\b" + NSRegularExpression.escapedPattern(for: stem) + "[A-Za-z]*"
            if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) {
                let nsRange = NSRange(output.startIndex..<output.endIndex, in: output)
                output = regex.stringByReplacingMatches(in: output, options: [], range: nsRange, withTemplate: "______")
            }
        }
        return output
    }

    static func lemmaMatchStems(from lemma: String) -> [String] {
        let tokens = significantTokens(from: lemma)
        return tokens.map { tok in
            tok.count >= 6 ? String(tok.dropLast(1)) : tok
        }
    }

    private static func significantTokens(from lemma: String) -> [String] {
        lemma
            .lowercased()
            .replacingOccurrences(of: "...", with: " ")
            .replacingOccurrences(of: "(", with: " ")
            .replacingOccurrences(of: ")", with: " ")
            .replacingOccurrences(of: "/", with: " ")
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { $0.count >= 3 && !["the", "and", "for", "into", "with", "from", "oneself", "somebody", "something"].contains($0) }
    }
}
