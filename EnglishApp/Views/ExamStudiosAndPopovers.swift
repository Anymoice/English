import SwiftUI

// MARK: - 1. Enriched Multi-Dimension Word & Continuous Phrase Lookup Popover (v1.4.0)

struct WordLookupPopoverView: View {
    let document: ArticleDocument
    var session: ExamSessionController
    let entry: WordLookupEntry
    let sentence: ArticleSentence

    @Environment(LibraryStore.self) private var library
    @Environment(EnglishDataStore.self) private var dataStore
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let fullSyl = SyllabusLexiconService.shared.fullEntry(forLemma: entry.lemma)
        let alreadyCollected = dataStore.isLemmaInNotebook(entry.lemma)
        let canExpandLeft = session.canExpandSelectionLeft
        let canExpandRight = session.canExpandSelectionRight
        let isMultiWordSpan = session.selectedSpanEnd > session.selectedSpanStart

        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(entry.lemma)
                        .font(dataStore.englishFontStyle.font(size: 20.5, weight: .bold))
                        .foregroundStyle(EnglishPalette.ink)
                    if !entry.phonetic.isEmpty {
                        Text(entry.phonetic)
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

                    if let hydrated = dataStore.fullWordForLemma(entry.lemma) {
                        Button {
                            session.clearWordSelection()
                            session.inspectingFullWordDetail = hydrated
                        } label: {
                            Text("完整详解 ›")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                        }
                        .buttonStyle(.plain)
                    }
                }

                // Continuous Adjacent-Word Phrase Expansion Strip (1-tap extend selection left/right to form 2-6 word phrases!)
                if session.selectedSentenceWords.count > 1 {
                    HStack(spacing: 6) {
                        EnglishPlainMetaText(text: isMultiWordSpan ? "已选 \(session.selectedSpanWordCount) 词短语" : "连续选词")
                        Spacer()
                        Button {
                            EnglishHaptics.lightImpact()
                            session.expandSelectedWordSpan(leftDelta: -1, rightDelta: 0)
                        } label: {
                            Text("← 左扩")
                                .font(.system(size: 11, weight: .semibold))
                                .padding(.horizontal, 7.5)
                                .padding(.vertical, 3.5)
                                .englishInnerSurface(cornerRadius: EnglishRadius.xs)
                                .foregroundStyle(canExpandLeft ? EnglishPalette.ink : EnglishPalette.mutedInk(for: colorScheme).opacity(0.4))
                        }
                        .buttonStyle(.plain)
                        .disabled(!canExpandLeft)

                        Button {
                            EnglishHaptics.lightImpact()
                            session.expandSelectedWordSpan(leftDelta: 0, rightDelta: 1)
                        } label: {
                            Text("右扩 →")
                                .font(.system(size: 11, weight: .semibold))
                                .padding(.horizontal, 7.5)
                                .padding(.vertical, 3.5)
                                .englishInnerSurface(cornerRadius: EnglishRadius.xs)
                                .foregroundStyle(canExpandRight ? EnglishPalette.ink : EnglishPalette.mutedInk(for: colorScheme).opacity(0.4))
                        }
                        .buttonStyle(.plain)
                        .disabled(!canExpandRight)

                        if isMultiWordSpan {
                            Button {
                                session.resetWordSpanToAnchor()
                            } label: {
                                Text("重置")
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Text(fullSyl?.briefDefinition ?? entry.definition)
                    .font(.system(size: 15, weight: .semibold))
                    .lineSpacing(2.5)
                    .foregroundStyle(EnglishPalette.ink)
                    .fixedSize(horizontal: false, vertical: true)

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
                                saveWord(entry: phEntry)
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

                Divider()

                let sentAlreadySaved = dataStore.isSentenceSaved(documentId: document.id, sentenceId: sentence.id)
                let curHighlight = dataStore.sentenceHighlightTone(documentId: document.id, sentenceId: sentence.id)
                let grammarHits = GrammarPatternDetector.detect(in: sentence.text)

                VStack(alignment: .leading, spacing: 7) {
                    Text(sentence.text.replacingOccurrences(of: "\n", with: " "))
                        .font(dataStore.englishFontStyle.font(size: 12.5, weight: .regular))
                        .foregroundStyle(.secondary)
                        .lineLimit(3)

                    if session.audioPlayer.isAvailable, session.audioPlayer.hasPlayableTimestamp(for: sentence, in: document) {
                        HStack(spacing: 6) {
                            Button {
                                session.audioPlayer.playSentence(sentence, theoreticalMax: document.theoreticalAudioDuration, enableLoop: false, documentId: document.id)
                            } label: {
                                Label("单句点读", systemImage: "play.fill")
                                    .font(.system(size: 11, weight: .bold))
                                    .padding(.horizontal, 8.5)
                                    .padding(.vertical, 4)
                                    .background(EnglishPalette.ink)
                                    .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)

                            let isLoopingThis = session.audioPlayer.abLoopSentenceId == sentence.id
                            Button {
                                if isLoopingThis {
                                    session.audioPlayer.clearABLoop()
                                } else {
                                    session.audioPlayer.playSentence(sentence, theoreticalMax: document.theoreticalAudioDuration, enableLoop: true, documentId: document.id)
                                }
                            } label: {
                                Label(isLoopingThis ? "停止AB循环" : "AB复读本句", systemImage: "repeat")
                                    .font(.system(size: 11, weight: .bold))
                                    .padding(.horizontal, 8.5)
                                    .padding(.vertical, 4)
                                    .background(isLoopingThis ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.logoBrownSoft(for: colorScheme))
                                    .foregroundStyle(isLoopingThis ? Color.white : EnglishPalette.logoBrown(for: colorScheme))
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    HStack(spacing: 5) {
                        ForEach([(1, "定位棕"), (2, "转折灰"), (3, "下划线"), (0, "清除")], id: \.0) { tone, lbl in
                            let active = (curHighlight == tone && tone > 0)
                            Button {
                                dataStore.setSentenceHighlightTone(documentId: document.id, sentenceId: sentence.id, tone: tone)
                            } label: {
                                Text(lbl)
                                    .font(.system(size: 10.5, weight: active ? .bold : .medium))
                                    .padding(.horizontal, 7.5)
                                    .padding(.vertical, 3.5)
                                    .background(active ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.subtleFill(for: colorScheme))
                                    .foregroundStyle(active ? Color.white : EnglishPalette.ink)
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    TextField(
                        "添加本句随手批注（自动防抖同步）...",
                        text: Binding(
                            get: { session.marginNoteDraft },
                            set: {
                                session.marginNoteDraft = $0
                                dataStore.setSentenceMarginNote(documentId: document.id, sentenceId: sentence.id, note: $0)
                            }
                        )
                    )
                    .textFieldStyle(.plain)
                    .font(.system(size: 11.5))
                    .padding(.horizontal, 8.5)
                    .padding(.vertical, 5.5)
                    .englishInnerSurface(cornerRadius: EnglishRadius.sm)

                    if !grammarHits.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(grammarHits) { gh in
                                    Button {
                                        if let found = library.grammarTopic(forId: gh.topicId) {
                                            session.clearWordSelection()
                                            library.quickInspectingGrammarTopic = found.topic
                                        }
                                    } label: {
                                        Text("\(gh.code) \(gh.shortLabel) ›")
                                            .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                            .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }

                    let popClauseKey = "pop_\(document.id)_\(sentence.id)"
                    HStack(spacing: 12) {
                        Button {
                            EnglishHaptics.lightImpact()
                            let added = dataStore.toggleSavedSentence(
                                documentId: document.id,
                                sourceTitle: "\(document.sessionLabel) · \(document.sectionName)",
                                sentenceId: sentence.id,
                                englishText: sentence.text,
                                chineseTranslation: session.selectedWordParagraphTranslation
                            )
                            session.showToast(added ? "已收入真题长难句本" : "已从长难句本移除")
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: sentAlreadySaved ? "quote.bubble.fill" : "quote.bubble")
                                    .font(.system(size: 11))
                                Text(sentAlreadySaved ? "已收长难句" : "收藏长难句")
                                    .font(.system(size: 11.5, weight: .semibold))
                            }
                            .foregroundStyle(sentAlreadySaved ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.mutedInk(for: colorScheme))
                        }
                        .buttonStyle(.plain)

                        if sentence.text.split(separator: " ").count >= 14 {
                            Button {
                                withAnimation(EnglishMotion.snappy) {
                                    library.toggleClauseTree(sentenceKey: popClauseKey)
                                }
                            } label: {
                                HStack(spacing: 3) {
                                    Image(systemName: "point.3.connected.trianglepath.dotted")
                                        .font(.system(size: 10.5, weight: .bold))
                                    Text(library.expandedClauseSentenceIds.contains(popClauseKey) ? "收起拆解" : "主干拆解")
                                        .font(.system(size: 11.5, weight: .bold))
                                }
                                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    if library.expandedClauseSentenceIds.contains(popClauseKey) {
                        SentenceClauseTreeView(sentenceText: sentence.text)
                    }
                }

                HStack(spacing: 8) {
                    if alreadyCollected {
                        Button {
                            EnglishHaptics.lightImpact()
                            dataStore.removeWordFromNotebook(lemma: entry.lemma)
                            session.clearWordSelection()
                        } label: {
                            Label("移出生词本", systemImage: "bookmark.slash")
                                .font(.system(size: 13, weight: .semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                                .englishInnerSurface(cornerRadius: EnglishRadius.sm)
                                .foregroundStyle(EnglishPalette.ink)
                        }
                        .buttonStyle(EnglishPressButtonStyle())

                        Button {
                            saveWord(entry: entry)
                        } label: {
                            Text("追加本句")
                                .font(.system(size: 13, weight: .bold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 9)
                                .englishInnerSurface(cornerRadius: EnglishRadius.sm, tintBrown: true)
                                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                        }
                        .buttonStyle(EnglishPressButtonStyle())
                    } else {
                        Button {
                            saveWord(entry: entry)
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
        .frame(width: 332)
        .frame(maxHeight: 405)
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

    private func saveWord(entry: WordLookupEntry) {
        EnglishHaptics.successNotification()
        let saved = dataStore.captureWord(
            entry: entry,
            sourceTitle: "\(document.sessionLabel) · \(document.sectionName)",
            sentence: sentence,
            paragraphTranslation: session.selectedWordParagraphTranslation
        )
        session.clearWordSelection()
        session.showToast("已收入生词本：\(saved.lemma)")
    }
}

// MARK: - 2. Sentence-by-Sentence Listening Dictation Studio Panel

struct ListeningDictationStudioPanel: View {
    let document: ArticleDocument
    var session: ExamSessionController

    @Environment(EnglishDataStore.self) private var dataStore
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let sentences = ListeningDictationController.practiceSentences(in: document)
        let ds = session.dictationStudio
        let safeIdx = min(max(0, ds.currentSentenceIndex), max(0, sentences.count - 1))
        let activeSent = sentences.indices.contains(safeIdx) ? sentences[safeIdx] : nil

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 7) {
                EnglishPlainMetaText(text: "精听逐句听写舱", highlight: true)

                if !sentences.isEmpty {
                    Button {
                        ds.selectSentence(index: safeIdx - 1, total: sentences.count)
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 10.5, weight: .bold))
                            .padding(5)
                            .englishInnerSurface(cornerRadius: EnglishRadius.sm)
                    }
                    .buttonStyle(.plain)
                    .disabled(safeIdx == 0)

                    EnglishPlainMetaText(text: "\(safeIdx + 1)/\(sentences.count)")

                    Button {
                        ds.selectSentence(index: safeIdx + 1, total: sentences.count)
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10.5, weight: .bold))
                            .padding(5)
                            .englishInnerSurface(cornerRadius: EnglishRadius.sm)
                    }
                    .buttonStyle(.plain)
                    .disabled(safeIdx + 1 >= sentences.count)
                }

                if let activeSent {
                    Button {
                        if session.audioPlayer.isAvailable, session.audioPlayer.hasPlayableTimestamp(for: activeSent, in: document) {
                            session.audioPlayer.playSentence(activeSent, theoreticalMax: document.theoreticalAudioDuration, enableLoop: true, documentId: document.id)
                        } else {
                            SpeechService.shared.speak(activeSent.text, accent: dataStore.pronunciationAccent)
                        }
                    } label: {
                        Label(session.audioPlayer.isAvailable ? "循环本句" : "播报本句", systemImage: "repeat")
                            .font(.system(size: 10.5, weight: .bold))
                            .padding(.horizontal, 8.5)
                            .padding(.vertical, 4)
                            .background(EnglishPalette.ink)
                            .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }

                Spacer()

                Button {
                    ds.showFirstLetterHint.toggle()
                } label: {
                    Text(ds.showFirstLetterHint ? "首字母·显" : "首字母提示")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(ds.showFirstLetterHint ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.mutedInk(for: colorScheme))
                }
                .buttonStyle(.plain)
            }

            if let activeSent {
                if ds.showFirstLetterHint && !ds.isEvaluated {
                    Text(ListeningDictationController.maskedFirstLetterHint(for: activeSent.text))
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        .lineLimit(2)
                }

                HStack(spacing: 8) {
                    TextField(
                        "盲听输入本句英文，自动诊断连读弱读与单复数/时态词尾...",
                        text: Binding(
                            get: { ds.userInput },
                            set: { ds.userInput = $0 }
                        )
                    )
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 13))
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    #endif
                    .onSubmit {
                        ds.checkAgainst(sentence: activeSent)
                    }

                    Button {
                        ds.checkAgainst(sentence: activeSent)
                    } label: {
                        Text("核对")
                            .font(.system(size: 12, weight: .bold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6.5)
                            .background(EnglishPalette.logoBrown(for: colorScheme))
                            .foregroundStyle(Color.white)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }

                if ds.isEvaluated {
                    VStack(alignment: .leading, spacing: 5) {
                        EnglishPlainMetaText(text: "精准度 \(ds.accuracyPct)% · \(ds.diagnosticSummary)", highlight: true)
                        WordFlowLayout(horizontalSpacing: 4.5, verticalSpacing: 4.5) {
                            ForEach(ds.diffs) { d in
                                switch d.status {
                                case .matched:
                                    Text(d.token)
                                        .font(.system(size: 12.5, weight: .semibold))
                                        .foregroundStyle(EnglishPalette.ink)
                                case .grammarSlip:
                                    Text(d.typedNote.map { "\($0)→\(d.token)" } ?? "[弱读:\(d.token)]")
                                        .font(.system(size: 12, weight: .bold))
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1.5)
                                        .englishInnerSurface(cornerRadius: EnglishRadius.xs, tintBrown: true)
                                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                case .missing:
                                    Text("[漏:\(d.token)]")
                                        .font(.system(size: 12, weight: .bold))
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1.5)
                                        .background(EnglishPalette.ink)
                                        .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                                        .clipShape(RoundedRectangle(cornerRadius: EnglishRadius.xs))
                                case .extra:
                                    Text(d.token)
                                        .font(.system(size: 12))
                                        .strikethrough(true)
                                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                }
                            }
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8.5)
        .background(EnglishPalette.surface)
        .overlay(alignment: .bottom) { Divider() }
    }
}

// MARK: - 3. IELTS Speaking Offline Studio Panel (Borderless Inner Surface)

struct IELTSSpeakingStudioPanel: View {
    let documentId: String
    let questionNumber: Int
    var sp: SpeakingRecorderController

    @Environment(EnglishDataStore.self) private var dataStore
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let key = "\(documentId)_q\(questionNumber)"

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "mic.circle.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                Text(questionNumber == 2 ? "Part 2 话题卡模考舱（1m 准备 + 2m 录音）" : "口语本地录音自测舱")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(EnglishPalette.ink)
                Spacer()
                switch sp.phase {
                case .idle:
                    EnglishPlainMetaText(text: "未录音")
                case .preparing(let rem):
                    EnglishPlainMetaText(text: "准备 \(formatMMSS(rem))", highlight: true)
                case .recording(let el):
                    EnglishPlainMetaText(text: "录音 \(formatMMSS(el))/02:00", highlight: true)
                case .recorded(let dur):
                    EnglishPlainMetaText(text: "已录 \(dur)s")
                }
            }

            HStack(spacing: 8) {
                if questionNumber == 2 {
                    Button {
                        sp.syncKey(key)
                        sp.startOneMinutePrep()
                    } label: {
                        Label("1分钟准备", systemImage: "timer")
                            .font(.system(size: 11.5, weight: .semibold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(EnglishPalette.surface)
                            .foregroundStyle(EnglishPalette.ink)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }

                if case .recording = sp.phase {
                    Button {
                        sp.finishRecording()
                    } label: {
                        Label("结束录音", systemImage: "stop.fill")
                            .font(.system(size: 11.5, weight: .bold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(EnglishPalette.logoBrown(for: colorScheme))
                            .foregroundStyle(Color.white)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                } else {
                    Button {
                        sp.syncKey(key)
                        sp.startRecording(for: key)
                    } label: {
                        Label("开始录音", systemImage: "mic.fill")
                            .font(.system(size: 11.5, weight: .bold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(EnglishPalette.ink)
                            .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }

                if case .recorded = sp.phase {
                    Button {
                        sp.togglePlayback(for: key)
                    } label: {
                        Label(sp.isPlayingBack ? "停止回放" : "回放录音", systemImage: sp.isPlayingBack ? "stop.circle" : "play.circle.fill")
                            .font(.system(size: 11.5, weight: .bold))
                            .padding(.horizontal, 11)
                            .padding(.vertical, 7)
                            .englishInnerSurface(cornerRadius: EnglishRadius.lg, tintBrown: true)
                            .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                    }
                    .buttonStyle(.plain)

                    Button {
                        sp.runOfflineASRDiagnostics(for: key, accent: dataStore.pronunciationAccent)
                    } label: {
                        HStack(spacing: 4) {
                            if sp.isTranscribing {
                                ProgressView().controlSize(.mini)
                            } else {
                                Image(systemName: "waveform.badge.magnifyingglass")
                                    .font(.system(size: 11, weight: .bold))
                            }
                            Text(sp.isTranscribing ? "转写中..." : "离线语速诊断")
                                .font(.system(size: 11.5, weight: .bold))
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background(EnglishPalette.surface)
                        .foregroundStyle(EnglishPalette.ink)
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(sp.isTranscribing)
                }
            }

            if let diag = sp.diagnostics {
                VStack(alignment: .leading, spacing: 4) {
                    EnglishPlainMetaText(text: "\(diag.wpm) WPM · \(diag.fluencyBadge)", highlight: true)
                    Text("\(diag.fillerSummary) · 词汇不重复率 \(diag.uniqueLexicalPct)%（共 \(diag.wordCount) 词）")
                        .font(.system(size: 11))
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                    if !diag.transcript.isEmpty {
                        Text("识别文本：\(diag.transcript)")
                            .font(dataStore.englishFontStyle.font(size: 12.5, weight: .regular))
                            .foregroundStyle(EnglishPalette.ink.opacity(0.88))
                            .lineLimit(4)
                            .textSelection(.enabled)
                    }
                }
                .englishEditorialLeftRule(useAccent: true, fillBackground: false)
            }

            if let msg = sp.statusToast {
                Text(msg)
                    .font(.system(size: 11))
                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
            }
        }
        .padding(10)
        .englishInnerSurface(cornerRadius: EnglishRadius.sm)
        .onAppear {
            sp.syncKey(key)
        }
    }

    private func formatMMSS(_ total: Int) -> String {
        String(format: "%02d:%02d", total / 60, total % 60)
    }
}

// MARK: - 4. Borderless Writing Critique & Editorial Left-Rule 4-Block Essay Breakdown

struct WritingCritiqueAndStructureView: View {
    let document: ArticleDocument
    let question: QuestionItem
    var session: ExamSessionController

    @Environment(LibraryStore.self) private var library
    @Environment(EnglishDataStore.self) private var dataStore
    @Environment(\.colorScheme) private var colorScheme

    private func formattedRubricScorePreview(checkedCount: Int, totalPoints: Int) -> String {
        guard totalPoints > 0 else { return "自评计分" }
        let ratio = Double(checkedCount) / Double(totalPoints)
        if document.sourceType == .ielts {
            let band = ((4.5 + ratio * 4.0) * 2.0).rounded() / 2.0
            return String(format: "折算 Band %.1f", band)
        } else if document.sourceType == .cet4 || document.sourceType == .cet6 {
            let maxPts = LibraryStore.cetSectionMaxPoints710(for: document)
            return String(format: "折算 %.1f/%.1f 分", maxPts * ratio, maxPts)
        } else {
            let qCount = max(1, document.allQuestions.count)
            let maxPts = library.sectionMaxPoints(for: document) / Double(qCount)
            return String(format: "折算 %.1f/%.1f 分", maxPts * ratio, maxPts)
        }
    }

    var body: some View {
        let draft = (session.subjectiveDrafts[question.number] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let eval = WritingKeyPhraseEvaluator.evaluate(draft: draft, explanation: question.explanation)
        let cacheKey = "\(document.id)_q\(question.number)"
        let essayBlocks = ModelEssayStructureParser.parseBlocks(from: question.explanation)
        let isWritingSec = document.sectionName.contains("写作") || document.sectionName.contains("Writing") || document.id.contains("writing") || document.sectionBadge.hasPrefix("W") || document.sectionBadge == "作"
        let rubricPoints = WritingKeyPhraseEvaluator.extractRubricPoints(from: question.explanation, isWriting: isWritingSec)
        let checkedSet = session.subjectiveRubricChecks[question.number] ?? []

        VStack(alignment: .leading, spacing: 10) {
            if !rubricPoints.isEmpty {
                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        EnglishPlainMetaText(
                            text: "写译采分点自评量表 · 已达标 \(checkedSet.count)/\(rubricPoints.count)",
                            highlight: true
                        )
                        Spacer()
                        Text(formattedRubricScorePreview(checkedCount: checkedSet.count, totalPoints: rubricPoints.count))
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                    }

                    ForEach(rubricPoints) { pt in
                        let isChecked = checkedSet.contains(pt.id)
                        Button {
                            EnglishHaptics.lightImpact()
                            session.toggleSubjectiveRubricPoint(
                                pt.id,
                                totalPoints: rubricPoints.count,
                                for: question.number,
                                documentId: document.id,
                                dataStore: dataStore
                            )
                        } label: {
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: isChecked ? "checkmark.circle.fill" : "circle")
                                    .font(.system(size: 13.5, weight: .bold))
                                    .foregroundStyle(isChecked ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.mutedInk(for: colorScheme))
                                    .padding(.top, 1)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(pt.label)
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundStyle(EnglishPalette.ink)
                                    Text(pt.detail)
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                        .multilineTextAlignment(.leading)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(.vertical, 3)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .englishInnerSurface(cornerRadius: EnglishRadius.sm)
            }

            if !draft.isEmpty && eval.totalTracked > 0 {
                VStack(alignment: .leading, spacing: 6) {
                    EnglishPlainMetaText(
                        text: "采分词组核验 · 命中 \(eval.hitPhrases.count)/\(eval.totalTracked) (\(eval.coveragePercentage)%)",
                        highlight: true
                    )
                    WordFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                        ForEach(eval.hitPhrases, id: \.self) { hp in
                            Text("✓ \(hp)")
                                .font(.system(size: 11, weight: .bold))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(EnglishPalette.ink)
                                .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                                .clipShape(Capsule())
                        }
                        ForEach(eval.missedPhrases.prefix(6), id: \.self) { mp in
                            Text("+ \(mp)")
                                .font(.system(size: 11, weight: .medium))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(EnglishPalette.surface)
                                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                .clipShape(Capsule())
                        }
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .englishInnerSurface(cornerRadius: EnglishRadius.sm)
            }

            HStack {
                Button {
                    let promptJoined = document.paragraphs.flatMap(\.sentences).map(\.text).joined(separator: "\n")
                    Task {
                        await session.aiCritique.requestCritique(
                            cacheKey: cacheKey,
                            examTitle: "\(document.sessionLabel) · \(document.sectionName)",
                            promptText: promptJoined,
                            userDraft: draft,
                            referenceText: question.explanation
                        )
                    }
                } label: {
                    HStack(spacing: 5) {
                        if session.aiCritique.isRequesting {
                            ProgressView().controlSize(.mini)
                        } else {
                            Image(systemName: "wand.and.stars")
                                .font(.system(size: 11.5, weight: .bold))
                        }
                        Text(session.aiCritique.isRequesting ? "正在四维阅卷精批..." : "AI 四维阅卷精批（本地 Ollama / 自定义 API）")
                            .font(.system(size: 11.5, weight: .bold))
                    }
                    .padding(.horizontal, 10.5)
                    .padding(.vertical, 6.5)
                    .englishInnerSurface(cornerRadius: EnglishRadius.lg, tintBrown: true)
                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                }
                .buttonStyle(.plain)
                .disabled(session.aiCritique.isRequesting)

                Spacer()
            }

            if let err = session.aiCritique.errorMessage {
                Text(err)
                    .font(.system(size: 11.5))
                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
            }

            if let critique = session.aiCritique.critiqueByDocQuestion[cacheKey], !critique.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    EnglishPlainMetaText(text: "AI 四维阅卷诊断与升格建议", highlight: true)
                    Text(critique)
                        .font(.system(size: 13))
                        .lineSpacing(4)
                        .foregroundStyle(EnglishPalette.ink)
                        .textSelection(.enabled)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .englishEditorialLeftRule(useAccent: true, fillBackground: true)
            }

            if !essayBlocks.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    EnglishPlainMetaText(text: "高分范文四段式论证结构与逻辑衔接词", highlight: true)

                    ForEach(essayBlocks) { blk in
                        VStack(alignment: .leading, spacing: 5) {
                            HStack(spacing: 6) {
                                Text(blk.stageBadge)
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(EnglishPalette.ink)
                                EnglishPlainMetaText(text: "· \(blk.roleSummary)")
                                Spacer()
                                Button {
                                    SpeechService.shared.speak(blk.englishParagraph, accent: dataStore.pronunciationAccent)
                                } label: {
                                    Image(systemName: "speaker.wave.2")
                                        .font(.system(size: 11))
                                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                }
                                .buttonStyle(.plain)
                            }

                            Text(blk.englishParagraph)
                                .font(dataStore.englishFontStyle.font(size: 13.8, weight: .regular))
                                .lineSpacing(3.8)
                                .foregroundStyle(EnglishPalette.ink)
                                .textSelection(.enabled)

                            if !blk.connectors.isEmpty {
                                HStack(spacing: 6) {
                                    EnglishPlainMetaText(text: "衔接词:")
                                    Text(blk.connectors.joined(separator: "  ·  "))
                                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .englishEditorialLeftRule(useAccent: true, fillBackground: true)
                    }
                }
            }
        }
    }
}
