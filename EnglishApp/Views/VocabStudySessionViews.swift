import SwiftUI
#if os(iOS)
import UIKit
#endif

#if os(iOS)
struct AutoFocusIOSSpellingField: UIViewRepresentable {
    @Binding var text: String
    let placeholder: String
    let focusKey: String
    let fontStyle: EnglishFontStyle
    let onSubmit: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> UITextField {
        let tf = UITextField()
        tf.delegate = context.coordinator
        tf.placeholder = placeholder
        tf.autocorrectionType = .no
        tf.autocapitalizationType = .none
        tf.spellCheckingType = .no
        tf.smartQuotesType = .no
        tf.smartDashesType = .no
        tf.keyboardType = .asciiCapable
        tf.returnKeyType = .done
        tf.font = fontStyle.uiFont(size: 22, weight: .bold)
        tf.textColor = UIColor.label
        tf.addTarget(context.coordinator, action: #selector(Coordinator.textChanged(_:)), for: .editingChanged)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
            tf.becomeFirstResponder()
        }
        context.coordinator.lastFocusKey = focusKey
        return tf
    }

    func updateUIView(_ uiView: UITextField, context: Context) {
        context.coordinator.parent = self
        let targetFont = fontStyle.uiFont(size: 22, weight: .bold)
        if uiView.font != targetFont {
            uiView.font = targetFont
        }
        if uiView.text != text {
            uiView.text = text
        }
        if context.coordinator.lastFocusKey != focusKey {
            context.coordinator.lastFocusKey = focusKey
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) {
                if !uiView.isFirstResponder {
                    uiView.becomeFirstResponder()
                }
            }
        }
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: AutoFocusIOSSpellingField
        var lastFocusKey: String = ""

        init(_ parent: AutoFocusIOSSpellingField) {
            self.parent = parent
        }

        @objc func textChanged(_ sender: UITextField) {
            parent.text = sender.text ?? ""
        }

        func textFieldShouldReturn(_ textField: UITextField) -> Bool {
            parent.onSubmit()
            return false
        }
    }
}
#endif

// MARK: - 背词（闪卡精背 / 四选一速刷）+ FSRS 真回滚 + 点词即查弹窗 + 组末拼写一体化界面

struct VocabStudySessionView: View {
    var session: VocabStudySessionController
    var onClose: () -> Void

    @Environment(LibraryStore.self) private var library
    @Environment(EnglishDataStore.self) private var dataStore
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        @Bindable var bindableSession = session
        @Bindable var bindableLookup = library.vocabLookup

        VStack(spacing: 0) {
            topSessionBar

            switch session.phase {
            case .memorizing:
                if let wordId = session.currentWordId,
                   let word = dataStore.fullWord(forId: wordId) {
                    if session.interactionMode == .fourChoice {
                        fourChoiceQuickQuizBody(word: word)
                    } else {
                        activeFlashcardBody(word: word)
                    }
                } else {
                    sessionCompletedView
                }

            case .spelling:
                if let wordId = session.currentWordId,
                   let word = dataStore.fullWord(forId: wordId) {
                    groupSpellingConsolidationBody(word: word, bindableSession: bindableSession)
                        .onAppear {
                            maybeAutoSpeakSpelling(word: word)
                        }
                        .onChange(of: session.spellingIndex) { _, _ in
                            if let nextId = session.currentWordId,
                               let nextWord = dataStore.fullWord(forId: nextId) {
                                maybeAutoSpeakSpelling(word: nextWord)
                            }
                        }
                } else {
                    sessionCompletedView
                }

            case .finished:
                sessionCompletedView
            }
        }
        .background(EnglishPalette.canvas)
        .englishVocabLookupHost(scope: "session", allowNestedDetailSheet: true)
        .sheet(item: $bindableLookup.inspectingFullWord) { fullWord in
            WordEntryDetailSheet(wordId: fullWord.id, fallbackWord: fullWord, lookupScope: "nestedSessionDetail")
        }
    }

    // MARK: - Top Progress & Mode Switcher Bar

    private var topSessionBar: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                Button {
                    library.vocabLookup.clear()
                    onClose()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(EnglishPalette.ink)
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.plain)

                if session.canGoBack {
                    Button {
                        EnglishHaptics.lightImpact()
                        library.vocabLookup.clear()
                        withAnimation(.easeOut(duration: 0.16)) {
                            session.undoLastReview(dataStore: dataStore)
                        }
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "arrow.uturn.backward")
                                .font(.system(size: 10, weight: .bold))
                            Text("撤回")
                                .font(.system(size: 11.5, weight: .semibold))
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(EnglishPalette.subtleFill(for: colorScheme))
                        .foregroundStyle(EnglishPalette.ink)
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut("z", modifiers: [.command])
                }

                Spacer()

                if session.phase == .spelling {
                    Text("第 \(session.groupNumber) 组 · 拼写 \(min(session.spellingIndex + 1, session.spellingQueueIds.count))/\(session.spellingQueueIds.count)")
                        .font(.caption.monospacedDigit().weight(.bold))
                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                } else {
                    HStack(spacing: 3) {
                        ForEach(VocabStudyInteractionMode.allCases) { mode in
                            let active = session.interactionMode == mode
                            Button {
                                EnglishHaptics.lightImpact()
                                withAnimation(EnglishMotion.snappy) {
                                    session.interactionMode = mode
                                    session.selectedChoiceDefinition = nil
                                    session.isRevealed = false
                                }
                            } label: {
                                Text(mode.rawValue)
                                    .font(.system(size: 11, weight: active ? .bold : .medium))
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4)
                                    .background(active ? EnglishPalette.ink : Color.clear)
                                    .foregroundStyle(active ? EnglishPalette.invertedInk(for: colorScheme) : EnglishPalette.mutedInk(for: colorScheme))
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(2)
                    .background(EnglishPalette.subtleFill(for: colorScheme))
                    .clipShape(Capsule())
                }

                Spacer()

                if session.phase == .memorizing {
                    if session.interactionMode == .flashcard {
                        Button {
                            withAnimation(.easeOut(duration: 0.15)) {
                                session.frontHintMode = session.frontHintMode.nextMode
                                session.showContextHintOnFront = (session.frontHintMode != .blind)
                            }
                        } label: {
                            Text(session.frontHintMode.rawValue)
                                .font(.system(size: 11, weight: .semibold))
                                .padding(.horizontal, 8.5)
                                .padding(.vertical, 4)
                                .background(session.frontHintMode != .blind ? EnglishPalette.logoBrownSoft(for: colorScheme) : EnglishPalette.subtleFill(for: colorScheme))
                                .foregroundStyle(session.frontHintMode != .blind ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.mutedInk(for: colorScheme))
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }

                    Text("\(min(session.currentIndex + 1, session.wordIds.count))/\(session.wordIds.count)")
                        .font(.caption.monospacedDigit().weight(.bold))
                        .foregroundStyle(EnglishPalette.ink)
                } else if session.phase == .spelling {
                    Button {
                        withAnimation(.easeOut(duration: 0.16)) {
                            session.skipCurrentGroupSpelling()
                        }
                    } label: {
                        Text("跳过拼写")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                    }
                    .buttonStyle(.plain)
                }
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(EnglishPalette.subtleFill(for: colorScheme))
                    Capsule()
                        .fill(EnglishPalette.logoBrown(for: colorScheme))
                        .frame(width: max(6, geo.size.width * session.progressFraction))
                }
            }
            .frame(height: 3.5)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(EnglishPalette.surface)
        .overlay(alignment: .bottom) { Divider() }
    }

    // MARK: - Phase 1A: Flashcard Memorization (Every Word in Examples & 7-Dim Blocks Clickable!)

    private func activeFlashcardBody(word: VocabWord) -> some View {
        VStack(spacing: 0) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 11) {
                    VStack(alignment: .leading, spacing: 14) {
                        cardTopStatusRow(word: word)
                        headwordPronunciationBlock(word: word)

                        if !session.isRevealed {
                            if session.frontHintMode != .blind, let frontEx = word.primaryFrontExample {
                                Divider()
                                VStack(alignment: .leading, spacing: 7) {
                                    HStack {
                                        if let src = frontEx.source, !src.isEmpty {
                                            Text(src)
                                                .font(.system(size: 11, weight: .bold))
                                                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                                .lineLimit(1)
                                        } else {
                                            Text(session.frontHintMode == .cloze ? "语境挖空回忆（点句中任意词可查释义）" : "语境原句（点句中任意词可查释义）")
                                                .font(.system(size: 11, weight: .bold))
                                                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                        }
                                        Spacer()
                                        Button {
                                            SpeechService.shared.speak(frontEx.en, accent: dataStore.pronunciationAccent)
                                        } label: {
                                            Label("读原句", systemImage: "speaker.wave.2")
                                                .font(.system(size: 10.5, weight: .semibold))
                                                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                        }
                                        .buttonStyle(.plain)
                                    }

                                    let frontSentenceText = (session.frontHintMode == .cloze)
                                        ? VocabTextHighlighter.maskedSentence(frontEx.en, lemma: word.lemma)
                                        : frontEx.en

                                    VocabClickableEnglishText(
                                        text: frontSentenceText,
                                        contextKey: "front_\(word.id)",
                                        translation: frontEx.zh,
                                        sourceTitle: frontEx.source ?? "\(session.book.title) · 语境原句",
                                        highlightLemma: session.frontHintMode == .cloze ? nil : word.lemma,
                                        fontSize: 16.0,
                                        fontWeight: .regular,
                                        lineSpacing: 4.0
                                    )
                                }
                                .padding(.top, 2)
                            }

                            Button {
                                EnglishHaptics.lightImpact()
                                withAnimation(.easeOut(duration: 0.16)) {
                                    session.isRevealed = true
                                }
                            } label: {
                                Text("轻触此处或底部按钮查看完整七维释义")
                                    .font(.caption)
                                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 22)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(18)
                    .englishFlatCard(cornerRadius: 16)
                    .scaleEffect(session.isMasterAnimating ? 0.985 : 1.0)
                    .opacity(session.isMasterAnimating ? 0.65 : 1.0)

                    if session.isRevealed {
                        VocabSevenDimensionsDetailView(word: word)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 20)
            }

            bottomFourGradeControls(word: word)
        }
    }

    // MARK: - Phase 1B: 4-Choice Contextual Quick-Quiz Mode (四选一速刷)

    private func fourChoiceQuickQuizBody(word: VocabWord) -> some View {
        let options = buildFourChoices(for: word)
        let chosen = session.selectedChoiceDefinition

        return VStack(spacing: 0) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 14) {
                        cardTopStatusRow(word: word)
                        headwordPronunciationBlock(word: word)

                        if let frontEx = word.primaryFrontExample {
                            Divider()
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    EnglishPlainMetaText(text: "语境提示 · 点句中任意词即弹窗查词", highlight: true)
                                    Spacer()
                                    Button {
                                        SpeechService.shared.speak(frontEx.en, accent: dataStore.pronunciationAccent)
                                    } label: {
                                        Image(systemName: "speaker.wave.2")
                                            .font(.system(size: 11.5))
                                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                    }
                                    .buttonStyle(.plain)
                                }

                                VocabClickableEnglishText(
                                    text: frontEx.en,
                                    contextKey: "quiz_\(word.id)",
                                    translation: chosen != nil ? frontEx.zh : "",
                                    sourceTitle: frontEx.source ?? session.book.title,
                                    highlightLemma: word.lemma,
                                    fontSize: 15.5,
                                    fontWeight: .regular,
                                    lineSpacing: 4.0
                                )

                                if chosen != nil && !frontEx.zh.isEmpty {
                                    Text(frontEx.zh)
                                        .font(.system(size: 13))
                                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                }
                            }
                        }
                    }
                    .padding(18)
                    .englishFlatCard(cornerRadius: 16)

                    // 4 Options Stack
                    VStack(spacing: 9) {
                        ForEach(Array(options.enumerated()), id: \.offset) { idx, optDef in
                            let letter = ["A", "B", "C", "D"][idx]
                            let isCorrectOption = (optDef == word.briefDefinition)
                            let isPicked = (chosen == optDef)
                            let hasAnswered = (chosen != nil)

                            Button {
                                guard chosen == nil else { return }
                                handleFourChoicePick(optionDef: optDef, word: word)
                            } label: {
                                HStack(alignment: .center, spacing: 11) {
                                    Text(letter)
                                        .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                                        .frame(width: 24, height: 24)
                                        .background(
                                            Circle().fill(
                                                hasAnswered && isCorrectOption
                                                    ? EnglishPalette.ink
                                                    : (isPicked ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.subtleFill(for: colorScheme))
                                            )
                                        )
                                        .foregroundStyle(
                                            (hasAnswered && isCorrectOption) || isPicked
                                                ? EnglishPalette.invertedInk(for: colorScheme)
                                                : EnglishPalette.ink
                                        )

                                    Text(optDef)
                                        .font(.system(size: 14.5, weight: (hasAnswered && isCorrectOption) ? .bold : .medium))
                                        .foregroundStyle(
                                            hasAnswered && isPicked && !isCorrectOption
                                                ? EnglishPalette.logoBrown(for: colorScheme)
                                                : EnglishPalette.ink
                                        )
                                        .multilineTextAlignment(.leading)
                                        .frame(maxWidth: .infinity, alignment: .leading)

                                    if hasAnswered {
                                        if isCorrectOption {
                                            Image(systemName: "checkmark.circle.fill")
                                                .foregroundStyle(EnglishPalette.ink)
                                        } else if isPicked {
                                            Image(systemName: "xmark.circle.fill")
                                                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                        }
                                    }
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 13)
                                .englishFlatCard(
                                    cornerRadius: 14,
                                    highlightBorder: hasAnswered && (isCorrectOption || isPicked)
                                )
                            }
                            .buttonStyle(EnglishPressButtonStyle())
                            .keyboardShortcut(KeyEquivalent(Character("\(idx + 1)")), modifiers: [])
                        }
                    }

                    if chosen != nil && chosen != word.briefDefinition {
                        VocabSevenDimensionsDetailView(word: word)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 20)
            }

            if let picked = chosen, picked != word.briefDefinition {
                VStack(spacing: 0) {
                    Divider()
                    Button {
                        EnglishHaptics.lightImpact()
                        withAnimation(.easeOut(duration: 0.16)) {
                            session.recordGradeAndAdvance(grade: 1, dataStore: dataStore)
                        }
                    } label: {
                        Text("记入错词重现 · 下一词")
                            .font(.system(size: 16, weight: .bold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13.5)
                            .background(EnglishPalette.ink)
                            .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(EnglishPressButtonStyle())
                    .keyboardShortcut(.space, modifiers: [])
                    .padding(16)
                }
                .background(EnglishPalette.surface)
            }
        }
    }

    private func buildFourChoices(for word: VocabWord) -> [String] {
        let distractors = dataStore.distractorDefinitions(for: word, count: 3)
        var all = [word.briefDefinition] + distractors
        while all.count < 4 {
            all.append("n./v. 特定学术语境延伸义 (\(all.count))")
        }
        all = Array(all.prefix(4))
        // Deterministic rotation by lemma + currentIndex so options stay stable across re-renders
        let hashSeed = abs(word.lemma.unicodeScalars.reduce(session.currentIndex &+ 19) { $0 &* 37 &+ Int($1.value) })
        let shift = hashSeed % 4
        var rotated: [String] = []
        for i in 0..<4 {
            rotated.append(all[(i + shift) % 4])
        }
        if hashSeed % 2 == 1 && rotated.count == 4 {
            rotated.swapAt(1, 3)
        }
        return rotated
    }

    private func handleFourChoicePick(optionDef: String, word: VocabWord) {
        session.selectedChoiceDefinition = optionDef
        if optionDef == word.briefDefinition {
            EnglishHaptics.successNotification()
            let curIdx = session.currentIndex
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.36) {
                guard session.currentIndex == curIdx, session.selectedChoiceDefinition == optionDef else { return }
                withAnimation(.easeOut(duration: 0.16)) {
                    session.recordGradeAndAdvance(grade: 3, dataStore: dataStore)
                }
            }
        } else {
            EnglishHaptics.warningNotification()
            session.isRevealed = true
        }
    }

    // MARK: - Shared Card Subviews

    private func cardTopStatusRow(word: VocabWord) -> some View {
        HStack(spacing: 8) {
            Text(word.reviewCount == 0 ? "新词 · 第 \(session.groupNumber) 组" : "已背 \(word.reviewCount) 次")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))

            Spacer()

            Button {
                triggerAnimatedInstantMastery(wordId: word.id)
            } label: {
                Image(systemName: session.isMasterAnimating || word.isMastered ? "checkmark.seal.fill" : "checkmark.seal")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(
                        session.isMasterAnimating || word.isMastered
                            ? EnglishPalette.logoBrown(for: colorScheme)
                            : EnglishPalette.mutedInk(for: colorScheme)
                    )
                    .scaleEffect(session.isMasterAnimating ? 1.26 : 1.0)
                    .symbolEffect(.bounce, value: session.masterBounceCount)
                    .frame(width: 34, height: 34)
                    .background(
                        Circle()
                            .fill(session.isMasterAnimating ? EnglishPalette.logoBrownSoft(for: colorScheme) : EnglishPalette.subtleFill(for: colorScheme))
                    )
            }
            .buttonStyle(.plain)
            .disabled(session.isMasterAnimating)
            .keyboardShortcut("m", modifiers: [])

            Button {
                EnglishHaptics.lightImpact()
                dataStore.toggleStar(wordId: word.id)
            } label: {
                Image(systemName: word.isStarred ? "bookmark.fill" : "bookmark")
                    .font(.system(size: 15.5, weight: .semibold))
                    .foregroundStyle(word.isStarred ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.mutedInk(for: colorScheme))
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(EnglishPalette.subtleFill(for: colorScheme)))
            }
            .buttonStyle(.plain)
            .keyboardShortcut("s", modifiers: [])
        }
    }

    private func headwordPronunciationBlock(word: VocabWord) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                EnglishHaptics.lightImpact()
                library.vocabLookup.tapDirectExpression(
                    contextId: "session|head_\(word.id)",
                    expression: word.lemma,
                    contextZh: word.briefDefinition,
                    sourceTitle: session.book.title
                )
            } label: {
                Text(word.lemma)
                    .font(dataStore.englishFontStyle.font(size: 34, weight: .bold))
                    .foregroundStyle(EnglishPalette.ink)
                    .multilineTextAlignment(.leading)
            }
            .buttonStyle(.plain)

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
                .keyboardShortcut("p", modifiers: [])
            }
        }
    }

    private func triggerAnimatedInstantMastery(wordId: String) {
        EnglishHaptics.successNotification()
        library.vocabLookup.clear()
        withAnimation(.spring(response: 0.24, dampingFraction: 0.52)) {
            session.masterBounceCount += 1
            session.isMasterAnimating = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) {
            withAnimation(.easeOut(duration: 0.18)) {
                session.isMasterAnimating = false
                session.skipMasteredAndAdvance(wordId: wordId, dataStore: dataStore)
            }
        }
    }

    @ViewBuilder
    private func bottomFourGradeControls(word: VocabWord) -> some View {
        VStack(spacing: 0) {
            Divider()
            if !session.isRevealed {
                Button {
                    EnglishHaptics.lightImpact()
                    withAnimation(.easeOut(duration: 0.16)) {
                        session.isRevealed = true
                    }
                } label: {
                    Text("看答案")
                        .font(.system(size: 16.5, weight: .bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(EnglishPalette.ink)
                        .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                        .clipShape(Capsule())
                }
                .buttonStyle(EnglishPressButtonStyle())
                .keyboardShortcut(.space, modifiers: [])
                .padding(16)
            } else {
                HStack(spacing: 8) {
                    gradeButton(word: word, grade: 1, title: "忘记", shortcutKey: "1", emphasizeBrown: true)
                    gradeButton(word: word, grade: 2, title: "困难", shortcutKey: "2", emphasizeBrown: false)
                    gradeButton(word: word, grade: 3, title: "良好", shortcutKey: "3", emphasizeBrown: false)
                    gradeButton(word: word, grade: 4, title: "简单", shortcutKey: "4", emphasizeBrown: false)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
        }
        .background(EnglishPalette.surface)
    }

    private func gradeButton(word: VocabWord, grade: Int, title: String, shortcutKey: Character, emphasizeBrown: Bool) -> some View {
        let intervalText = word.predictedIntervalLabel(forGrade: grade)
        return Button {
            EnglishHaptics.lightImpact()
            library.vocabLookup.clear()
            withAnimation(.easeOut(duration: 0.16)) {
                session.recordGradeAndAdvance(grade: grade, dataStore: dataStore)
            }
        } label: {
            VStack(spacing: 2.5) {
                Text(title)
                    .font(.system(size: 14.5, weight: .bold))
                    .foregroundStyle(emphasizeBrown ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.ink)
                Text(intervalText)
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(emphasizeBrown ? EnglishPalette.logoBrown(for: colorScheme).opacity(0.85) : EnglishPalette.mutedInk(for: colorScheme))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(emphasizeBrown ? EnglishPalette.logoBrownSoft(for: colorScheme) : EnglishPalette.subtleFill(for: colorScheme))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(EnglishPressButtonStyle())
        .keyboardShortcut(KeyEquivalent(shortcutKey), modifiers: [])
    }

    // MARK: - Phase 2: End-of-Group Spelling Consolidation (Surrounding Words Also Clickable!)

    private func groupSpellingConsolidationBody(
        word: VocabWord,
        @Bindable bindableSession: VocabStudySessionController
    ) -> some View {
        VStack(spacing: 0) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(spacing: 8) {
                            Text("本组拼写巩固")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                            Spacer()
                            if !word.phonetic.isEmpty {
                                Text(word.phonetic)
                                    .font(.system(size: 13.5))
                                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                            }
                            Button {
                                SpeechService.shared.speak(word.lemma, accent: dataStore.pronunciationAccent)
                            } label: {
                                HStack(spacing: 3) {
                                    Image(systemName: "speaker.wave.2.fill")
                                        .font(.system(size: 11.5))
                                    Text("听音")
                                        .font(.system(size: 11.5, weight: .semibold))
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3.5)
                                .background(EnglishPalette.subtleFill(for: colorScheme))
                                .foregroundStyle(EnglishPalette.ink)
                                .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }

                        Text(word.briefDefinition)
                            .font(.system(size: 21, weight: .bold))
                            .lineSpacing(3)
                            .foregroundStyle(EnglishPalette.ink)

                        if let ex = word.primaryFrontExample {
                            Divider()
                            VStack(alignment: .leading, spacing: 5) {
                                VocabClickableEnglishText(
                                    text: VocabTextHighlighter.maskedSentence(ex.en, lemma: word.lemma),
                                    contextKey: "spell_\(word.id)",
                                    translation: ex.zh,
                                    sourceTitle: ex.source ?? "\(session.book.title) · 拼写语境",
                                    highlightLemma: nil,
                                    fontSize: 15.5,
                                    fontWeight: .regular,
                                    lineSpacing: 3.5
                                )
                                if !ex.zh.isEmpty {
                                    Text(ex.zh)
                                        .font(.system(size: 13))
                                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                }
                            }
                        }

                        Divider()

                        HStack {
                            Text("提示：\(session.maskedHintPattern(for: word.lemma))")
                                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                            Spacer()
                            if session.spellingHintLevel < 2 {
                                Button {
                                    EnglishHaptics.lightImpact()
                                    session.revealMoreSpellingHint()
                                } label: {
                                    Text(session.spellingHintLevel == 0 ? "首字母提示" : "再提示一点")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        #if os(iOS)
                        AutoFocusIOSSpellingField(
                            text: $bindableSession.spellingInput,
                            placeholder: "在此拼写英文单词或短语...",
                            focusKey: "\(session.groupNumber)_\(session.spellingIndex)",
                            fontStyle: dataStore.englishFontStyle,
                            onSubmit: {
                                handleSpellingSubmit(expectedLemma: word.lemma)
                            }
                        )
                        .frame(height: 32)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(EnglishPalette.subtleFill(for: colorScheme))
                        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                        #else
                        TextField("在此拼写英文单词或短语...", text: $bindableSession.spellingInput)
                            .textFieldStyle(.plain)
                            .font(dataStore.englishFontStyle.font(size: 22, weight: .bold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .background(EnglishPalette.subtleFill(for: colorScheme))
                            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                            .autocorrectionDisabled()
                            .onSubmit {
                                handleSpellingSubmit(expectedLemma: word.lemma)
                            }
                        #endif

                        switch session.spellingFeedback {
                        case .typing:
                            EmptyView()

                        case .correct(let matched):
                            HStack(spacing: 8) {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(EnglishPalette.ink)
                                Text("拼写正确：\(matched)")
                                    .font(dataStore.englishFontStyle.font(size: 15, weight: .bold))
                                    .foregroundStyle(EnglishPalette.ink)
                            }
                            .padding(.top, 2)

                        case .wrong(let expected, let typed):
                            VStack(alignment: .leading, spacing: 6) {
                                HStack(spacing: 6) {
                                    Text("你的拼写：")
                                        .font(.caption)
                                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                    Text(typed)
                                        .font(dataStore.englishFontStyle.font(size: 15, weight: .semibold))
                                        .strikethrough(true, color: EnglishPalette.logoBrown(for: colorScheme))
                                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                }
                                HStack(spacing: 6) {
                                    Text("正确拼写：")
                                        .font(.caption)
                                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                    Text(expected)
                                        .font(dataStore.englishFontStyle.font(size: 17, weight: .bold))
                                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                }
                                Text("已加入本组末尾重拼，请对照正确拼写再练一次。")
                                    .font(.caption2)
                                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                            }
                            .padding(.top, 4)
                        }
                    }
                    .padding(18)
                    .englishFlatCard(cornerRadius: 16)
                }
                .padding(16)
            }

            VStack(spacing: 0) {
                Divider()
                HStack(spacing: 10) {
                    if case .wrong = session.spellingFeedback {
                        Button {
                            withAnimation(.easeOut(duration: 0.15)) {
                                session.retryAfterWrongSpelling()
                            }
                        } label: {
                            Text("立即重拼")
                                .font(.system(size: 15.5, weight: .bold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .background(EnglishPalette.subtleFill(for: colorScheme))
                                .foregroundStyle(EnglishPalette.ink)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(EnglishPressButtonStyle())

                        Button {
                            withAnimation(.easeOut(duration: 0.16)) {
                                session.advanceSpellingCard()
                            }
                        } label: {
                            Text("下一词（稍后重现）")
                                .font(.system(size: 15.5, weight: .bold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .background(EnglishPalette.ink)
                                .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                                .clipShape(Capsule())
                        }
                        .buttonStyle(EnglishPressButtonStyle())
                    } else {
                        Button {
                            session.spellingInput = word.lemma
                            handleSpellingSubmit(expectedLemma: word.lemma)
                        } label: {
                            Text("看答案")
                                .font(.system(size: 14.5, weight: .semibold))
                                .padding(.horizontal, 18)
                                .padding(.vertical, 13)
                                .background(EnglishPalette.subtleFill(for: colorScheme))
                                .foregroundStyle(EnglishPalette.ink)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(EnglishPressButtonStyle())

                        Button {
                            handleSpellingSubmit(expectedLemma: word.lemma)
                        } label: {
                            Text("核对拼写")
                                .font(.system(size: 15.5, weight: .bold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .background(EnglishPalette.ink)
                                .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                                .clipShape(Capsule())
                        }
                        .buttonStyle(EnglishPressButtonStyle())
                    }
                }
                .padding(16)
            }
            .background(EnglishPalette.surface)
        }
    }

    private func maybeAutoSpeakSpelling(word: VocabWord) {
        guard dataStore.autoSpeakInSpelling else { return }
        let key = "\(session.groupNumber)_\(session.spellingIndex)_\(word.lemma)"
        guard session.lastAutoSpokenSpellingKey != key else { return }
        session.lastAutoSpokenSpellingKey = key
        SpeechService.shared.speak(word.lemma, accent: dataStore.pronunciationAccent)
    }

    private func handleSpellingSubmit(expectedLemma: String) {
        if case .correct = session.spellingFeedback {
            session.advanceSpellingCard()
            return
        }
        let ok = session.checkCurrentSpelling(expectedLemma: expectedLemma)
        if ok {
            EnglishHaptics.successNotification()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.42) {
                if case .correct = session.spellingFeedback {
                    withAnimation(.easeOut(duration: 0.16)) {
                        session.advanceSpellingCard()
                    }
                }
            }
        } else {
            EnglishHaptics.warningNotification()
        }
    }

    private var sessionCompletedView: some View {
        VStack(spacing: 18) {
            Spacer()
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 46))
                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))

            Text("本轮背诵与拼写完成")
                .font(.title3.weight(.bold))
                .foregroundStyle(EnglishPalette.ink)

            Text("已完成《\(session.book.title)》\(session.completedCount) 词记忆与 \(session.spelledCount) 次拼写检验。")
                .font(.subheadline)
                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)

            Button {
                library.vocabLookup.clear()
                onClose()
            } label: {
                Text("返回主页")
                    .font(.subheadline.weight(.bold))
                    .padding(.horizontal, 32)
                    .padding(.vertical, 13)
                    .background(EnglishPalette.ink)
                    .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                    .clipShape(Capsule())
            }
            .buttonStyle(EnglishPressButtonStyle())
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }
}
