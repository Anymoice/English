import SwiftUI
import Observation
import Combine

enum WorkspaceStage: String, CaseIterable {
    case exam = "模考刷题"
    case review = "精读复盘"
}

enum TranslationVisibility: String, CaseIterable, Identifiable {
    case hidden = "隐藏译文"
    case masked = "遮罩点击"
    case visible = "双语常显"

    var id: String { rawValue }
}

@MainActor
@Observable
final class ExamSessionController {
    var stage: WorkspaceStage = .exam
    var translationMode: TranslationVisibility = .hidden
    var useSerifTypography: Bool = true
    var leftSplitRatio: CGFloat = 0.53
    var dragStartRatio: CGFloat?

    var userAnswers: [Int: String] = [:]
    var flaggedQuestions: Set<Int> = []
    var focusedQuestionNumber: Int?
    var activeEvidenceSentenceIds: Set<String> = []
    var scrollTargetSentenceId: String?
    var revealedParagraphIds: Set<String> = []

    var remainingSeconds: Int
    var elapsedSeconds: Int = 0
    var timerActive: Bool = true

    var selectedWordEntry: WordLookupEntry?
    var selectedWordSentence: ArticleSentence?
    var selectedWordParagraphTranslation: String = ""
    var savedWordToast: String?

    private let recommendedMinutes: Int

    init(document: ArticleDocument) {
        self.recommendedMinutes = document.recommendedMinutes
        self.remainingSeconds = document.recommendedMinutes * 60
        self.focusedQuestionNumber = document.allQuestions.first?.number
    }

    func resetToExamMode(firstQuestionNumber: Int?) {
        userAnswers = [:]
        flaggedQuestions = []
        activeEvidenceSentenceIds = []
        revealedParagraphIds = []
        translationMode = .hidden
        remainingSeconds = recommendedMinutes * 60
        elapsedSeconds = 0
        focusedQuestionNumber = firstQuestionNumber
        stage = .exam
        timerActive = true
    }

    func toggleParagraphReveal(_ paragraphId: String) {
        if revealedParagraphIds.contains(paragraphId) {
            revealedParagraphIds.remove(paragraphId)
        } else {
            revealedParagraphIds.insert(paragraphId)
        }
    }
}

struct ExamSplitWorkspaceView: View {
    let document: ArticleDocument
    var session: ExamSessionController

    @Environment(EnglishDataStore.self) private var dataStore
    @Environment(\.colorScheme) private var colorScheme

    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        @Bindable var bindableSession = session

        VStack(spacing: 0) {
            topControlBar(bindableSession: bindableSession)

            GeometryReader { geo in
                let totalWidth = max(geo.size.width, 700)
                let leftWidth = max(320, min(totalWidth - 320, totalWidth * session.leftSplitRatio))

                HStack(spacing: 0) {
                    passagePane
                        .frame(width: leftWidth)

                    splitDivider(totalWidth: totalWidth)

                    questionPane
                        .frame(maxWidth: .infinity)
                }
            }

            bottomNavigatorStrip
        }
        .background(EnglishPalette.canvas)
        .onReceive(ticker) { _ in
            guard session.stage == .exam, session.timerActive else { return }
            session.elapsedSeconds += 1
            if session.remainingSeconds > 0 {
                session.remainingSeconds -= 1
            }
        }
        .overlay(alignment: .top) {
            if let toast = session.savedWordToast {
                Text(toast)
                    .font(.subheadline.weight(.medium))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .background(EnglishPalette.accent)
                    .foregroundStyle(.white)
                    .clipShape(Capsule())
                    .padding(.top, 58)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
    }

    // MARK: - Top Control Bar
    private func topControlBar(@Bindable bindableSession: ExamSessionController) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(document.collectionTitle) · \(document.title)")
                    .font(.headline)
                    .foregroundStyle(EnglishPalette.ink)
                    .lineLimit(1)
                if let subtitle = document.subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        .lineLimit(1)
                }
            }

            Spacer()

            if session.stage == .exam {
                Button {
                    session.timerActive.toggle()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: session.timerActive ? "timer" : "pause.circle.fill")
                        Text(formatSeconds(session.remainingSeconds))
                            .font(.system(.subheadline, design: .monospaced).weight(.semibold))
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 5)
                    .background(session.remainingSeconds < 180 ? EnglishPalette.accent.opacity(0.18) : EnglishPalette.canvas)
                    .foregroundStyle(session.remainingSeconds < 180 ? EnglishPalette.accent : EnglishPalette.ink)
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .help("点击暂停或继续倒计时")
            } else {
                let score = gradedScore
                Text("得分 \(score.correct) / \(score.total)")
                    .font(.subheadline.weight(.bold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(EnglishPalette.accent.opacity(0.16))
                    .foregroundStyle(EnglishPalette.accent)
                    .clipShape(Capsule())

                Picker("译文", selection: $bindableSession.translationMode) {
                    ForEach(TranslationVisibility.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 230)
            }

            Button {
                session.useSerifTypography.toggle()
            } label: {
                Text(session.useSerifTypography ? "衬线 Aa" : "无衬线 Aa")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .englishFlatCard(cornerRadius: 8)
            }
            .buttonStyle(.plain)

            if session.stage == .exam {
                Button {
                    submitExam()
                } label: {
                    Text("交卷进入复盘")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .background(EnglishPalette.accent)
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)
            } else {
                Button {
                    session.resetToExamMode(firstQuestionNumber: document.allQuestions.first?.number)
                } label: {
                    Text("重刷本篇")
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .englishFlatCard(cornerRadius: 8)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .background(EnglishPalette.surface)
        .overlay(alignment: .bottom) {
            Divider()
        }
    }

    // MARK: - Smooth 120fps Split Divider
    private func splitDivider(totalWidth: CGFloat) -> some View {
        Rectangle()
            .fill(EnglishPalette.border(for: colorScheme))
            .frame(width: 8)
            .overlay {
                Capsule()
                    .fill(EnglishPalette.mutedInk(for: colorScheme).opacity(0.45))
                    .frame(width: 3, height: 34)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(coordinateSpace: .global)
                    .onChanged { value in
                        let start = session.dragStartRatio ?? session.leftSplitRatio
                        if session.dragStartRatio == nil { session.dragStartRatio = session.leftSplitRatio }
                        let proposed = start + (value.translation.width / max(totalWidth, 1))
                        session.leftSplitRatio = min(0.68, max(0.34, proposed))
                    }
                    .onEnded { _ in
                        session.dragStartRatio = nil
                    }
            )
    }

    // MARK: - Left Passage Reader Pane
    private var passagePane: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if session.stage == .review {
                        HStack(spacing: 8) {
                            Image(systemName: "hand.tap")
                                .foregroundStyle(EnglishPalette.accent)
                            Text("复盘精读已开启：点击右侧“定位原文”自动高亮证据句；点击原文任意英文单词即可查词并连同真题原句收入闪卡。")
                                .font(.caption)
                                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        }
                        .padding(10)
                        .englishFlatCard(cornerRadius: 8)
                    }

                    ForEach(document.paragraphs) { paragraph in
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(alignment: .top, spacing: 10) {
                                if let label = paragraph.label {
                                    Text(label)
                                        .font(.subheadline.weight(.bold))
                                        .foregroundStyle(EnglishPalette.accent)
                                        .frame(width: 20, alignment: .leading)
                                        .padding(.top, 2)
                                }

                                VStack(alignment: .leading, spacing: 9) {
                                    ForEach(paragraph.sentences) { sentence in
                                        sentenceView(sentence, paragraphTranslation: paragraph.translation)
                                            .id(sentence.id)
                                    }

                                    if session.stage == .review && session.translationMode != .hidden {
                                        ParagraphTranslationBlock(
                                            translation: paragraph.translation,
                                            isMasked: session.translationMode == .masked,
                                            isRevealed: session.revealedParagraphIds.contains(paragraph.id),
                                            onTapToggle: {
                                                withAnimation(.easeInOut(duration: 0.2)) {
                                                    session.toggleParagraphReveal(paragraph.id)
                                                }
                                            }
                                        )
                                    }
                                }
                            }
                        }
                        .padding(15)
                        .englishFlatCard(cornerRadius: 12)
                    }
                }
                .padding(18)
            }
            .onChange(of: session.scrollTargetSentenceId) { _, targetId in
                guard let targetId else { return }
                withAnimation(.easeInOut(duration: 0.35)) {
                    proxy.scrollTo(targetId, anchor: .center)
                }
            }
        }
        .popover(isPresented: Binding(
            get: { session.selectedWordEntry != nil },
            set: { if !$0 { session.selectedWordEntry = nil } }
        )) {
            if let entry = session.selectedWordEntry, let sentence = session.selectedWordSentence {
                wordLookupPopover(entry: entry, sentence: sentence)
            }
        }
    }

    @ViewBuilder
    private func sentenceView(_ sentence: ArticleSentence, paragraphTranslation: String) -> some View {
        let isEvidence = session.stage == .review && session.activeEvidenceSentenceIds.contains(sentence.id)
        let fontDesign: Font.Design = session.useSerifTypography ? .serif : .default

        if session.stage == .exam {
            Text(sentence.text)
                .font(.system(size: 16.5, weight: .regular, design: fontDesign))
                .lineSpacing(5)
                .foregroundStyle(EnglishPalette.ink)
                .textSelection(.enabled)
        } else {
            let tokens = sentence.text.split(separator: " ").map(String.init)
            WordFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                ForEach(Array(tokens.enumerated()), id: \.offset) { _, token in
                    Button {
                        let result = DictionaryLookupService.lookup(token: token, inSentence: sentence.text)
                        session.selectedWordSentence = sentence
                        session.selectedWordParagraphTranslation = paragraphTranslation
                        session.selectedWordEntry = result
                    } label: {
                        Text(token)
                            .font(.system(size: 16.5, weight: isEvidence ? .medium : .regular, design: fontDesign))
                            .foregroundStyle(EnglishPalette.ink)
                            .padding(.vertical, 1)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, isEvidence ? 10 : 0)
            .padding(.vertical, isEvidence ? 8 : 0)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isEvidence ? EnglishPalette.accent.opacity(0.18) : Color.clear)
            )
            .overlay(alignment: .leading) {
                if isEvidence {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(EnglishPalette.accent)
                        .frame(width: 3.5)
                }
            }
        }
    }

    private func wordLookupPopover(entry: WordLookupEntry, sentence: ArticleSentence) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(entry.lemma)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(EnglishPalette.ink)
                if !entry.phonetic.isEmpty {
                    Text(entry.phonetic)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }

            Text(entry.definition)
                .font(.subheadline)
                .foregroundStyle(EnglishPalette.ink)
                .fixedSize(horizontal: false, vertical: true)

            Divider()

            Text(sentence.text)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(3)

            Button {
                saveWord(entry: entry, sentence: sentence)
            } label: {
                Label("收入生词闪卡（附本句真题语境）", systemImage: "bookmark.fill")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(EnglishPalette.accent)
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .frame(width: 320)
    }

    // MARK: - Right Question Pane
    private var questionPane: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ForEach(document.questionGroups) { group in
                        VStack(alignment: .leading, spacing: 12) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(group.title)
                                    .font(.headline)
                                    .foregroundStyle(EnglishPalette.ink)
                                Text(group.instruction)
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(EnglishPalette.accent)
                            }

                            if let pool = group.sharedOptions, !pool.isEmpty {
                                VStack(alignment: .leading, spacing: 4) {
                                    ForEach(pool) { opt in
                                        Text("\(opt.key). \(opt.text)")
                                            .font(.caption)
                                            .foregroundStyle(EnglishPalette.ink)
                                    }
                                }
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(EnglishPalette.canvas)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                            }

                            ForEach(group.questions) { question in
                                QuestionCardView(
                                    groupType: group.type,
                                    sharedOptions: group.sharedOptions,
                                    question: question,
                                    stage: session.stage,
                                    answer: Binding(
                                        get: { session.userAnswers[question.number] ?? "" },
                                        set: { session.userAnswers[question.number] = $0 }
                                    ),
                                    isFlagged: session.flaggedQuestions.contains(question.number),
                                    isActiveFocus: session.focusedQuestionNumber == question.number,
                                    onToggleFlag: {
                                        if session.flaggedQuestions.contains(question.number) {
                                            session.flaggedQuestions.remove(question.number)
                                        } else {
                                            session.flaggedQuestions.insert(question.number)
                                        }
                                    },
                                    onLocateEvidence: {
                                        session.focusedQuestionNumber = question.number
                                        session.activeEvidenceSentenceIds = Set(question.evidenceSentenceIds)
                                        session.scrollTargetSentenceId = nil
                                        DispatchQueue.main.async {
                                            session.scrollTargetSentenceId = question.evidenceSentenceIds.first
                                        }
                                    }
                                )
                                .id("q_\(question.number)")
                            }
                        }
                        .padding(16)
                        .englishFlatCard(cornerRadius: 12)
                    }
                }
                .padding(18)
            }
            .onChange(of: session.focusedQuestionNumber) { _, qNum in
                guard let qNum else { return }
                withAnimation(.easeInOut(duration: 0.25)) {
                    proxy.scrollTo("q_\(qNum)", anchor: .center)
                }
            }
        }
    }

    // MARK: - Bottom Question Navigator
    private var bottomNavigatorStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Text("题号导航")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                    .padding(.trailing, 4)

                ForEach(document.allQuestions) { q in
                    let ans = session.userAnswers[q.number] ?? ""
                    let answered = !ans.trimmingCharacters(in: .whitespaces).isEmpty
                    let correct = AnswerEvaluator.isCorrect(userAnswer: ans, acceptedAnswers: q.acceptedAnswers)
                    let isCurrent = session.focusedQuestionNumber == q.number

                    Button {
                        session.focusedQuestionNumber = q.number
                        if session.stage == .review {
                            session.activeEvidenceSentenceIds = Set(q.evidenceSentenceIds)
                            session.scrollTargetSentenceId = q.evidenceSentenceIds.first
                        }
                    } label: {
                        HStack(spacing: 3) {
                            Text("\(q.number)")
                                .font(.caption.monospacedDigit().weight(.bold))
                            if session.flaggedQuestions.contains(q.number) {
                                Circle()
                                    .fill(EnglishPalette.accent)
                                    .frame(width: 5, height: 5)
                            }
                        }
                        .frame(minWidth: 32, minHeight: 28)
                        .padding(.horizontal, 4)
                        .background(pillBackground(answered: answered, correct: correct))
                        .foregroundStyle(pillForeground(answered: answered))
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .strokeBorder(isCurrent ? EnglishPalette.accent : Color.clear, lineWidth: 1.8)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 9)
        }
        .background(EnglishPalette.surface)
        .overlay(alignment: .top) {
            Divider()
        }
    }

    private func pillBackground(answered: Bool, correct: Bool) -> Color {
        if session.stage == .review {
            return correct ? Color.green.opacity(0.22) : Color.red.opacity(0.20)
        }
        return answered ? EnglishPalette.ink : EnglishPalette.canvas
    }

    private func pillForeground(answered: Bool) -> Color {
        if session.stage == .review {
            return EnglishPalette.ink
        }
        return answered ? EnglishPalette.surface : EnglishPalette.ink
    }

    private var gradedScore: (correct: Int, total: Int) {
        let questions = document.allQuestions
        let correct = questions.filter {
            AnswerEvaluator.isCorrect(userAnswer: session.userAnswers[$0.number] ?? "", acceptedAnswers: $0.acceptedAnswers)
        }.count
        return (correct, questions.count)
    }

    private func submitExam() {
        session.timerActive = false
        session.stage = .review
        session.translationMode = .masked
        let score = gradedScore
        let record = AttemptRecord(
            documentId: document.id,
            documentTitle: document.title,
            sourceRaw: document.sourceType.rawValue,
            elapsedSeconds: session.elapsedSeconds,
            correctCount: score.correct,
            totalCount: score.total,
            answers: session.userAnswers
        )
        dataStore.recordAttempt(record)

        if let firstFocus = document.allQuestions.first(where: {
            !AnswerEvaluator.isCorrect(userAnswer: session.userAnswers[$0.number] ?? "", acceptedAnswers: $0.acceptedAnswers)
        }) ?? document.allQuestions.first {
            session.focusedQuestionNumber = firstFocus.number
            session.activeEvidenceSentenceIds = Set(firstFocus.evidenceSentenceIds)
            session.scrollTargetSentenceId = firstFocus.evidenceSentenceIds.first
        }
    }

    private func saveWord(entry: WordLookupEntry, sentence: ArticleSentence) {
        let saved = dataStore.captureWord(
            entry: entry,
            sourceTitle: "\(document.collectionTitle) · \(document.title)",
            sentence: sentence,
            paragraphTranslation: session.selectedWordParagraphTranslation
        )
        session.selectedWordEntry = nil

        withAnimation {
            session.savedWordToast = "已加入闪卡：\(saved.lemma)（累计 \(saved.occurrences.count) 处真题/外刊语境）"
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
            withAnimation { session.savedWordToast = nil }
        }
    }

    private func formatSeconds(_ total: Int) -> String {
        String(format: "%02d:%02d", total / 60, total % 60)
    }
}

struct ParagraphTranslationBlock: View {
    let translation: String
    let isMasked: Bool
    let isRevealed: Bool
    let onTapToggle: () -> Void

    var body: some View {
        let showClear = !isMasked || isRevealed
        Text(translation)
            .font(.system(size: 14))
            .lineSpacing(4)
            .foregroundStyle(.secondary)
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(EnglishPalette.canvas)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .blur(radius: showClear ? 0 : 5.5)
            .overlay {
                if !showClear {
                    Text("点击显影本段参考译文")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(EnglishPalette.accent)
                }
            }
            .onTapGesture {
                if isMasked {
                    onTapToggle()
                }
            }
    }
}

struct QuestionCardView: View {
    let groupType: QuestionGroupType
    let sharedOptions: [QuestionOption]?
    let question: QuestionItem
    let stage: WorkspaceStage
    @Binding var answer: String
    let isFlagged: Bool
    let isActiveFocus: Bool
    let onToggleFlag: () -> Void
    let onLocateEvidence: () -> Void

    private var isCorrect: Bool {
        AnswerEvaluator.isCorrect(userAnswer: answer, acceptedAnswers: question.acceptedAnswers)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 8) {
                Text("\(question.number)")
                    .font(.caption.monospacedDigit().weight(.bold))
                    .frame(width: 24, height: 24)
                    .background(EnglishPalette.accent.opacity(0.16))
                    .foregroundStyle(EnglishPalette.accent)
                    .clipShape(Circle())

                Text(question.prompt)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(EnglishPalette.ink)

                Spacer()

                Button(action: onToggleFlag) {
                    Image(systemName: isFlagged ? "flag.fill" : "flag")
                        .font(.caption)
                        .foregroundStyle(isFlagged ? EnglishPalette.accent : .secondary)
                }
                .buttonStyle(.plain)
            }

            questionInputArea

            if stage == .review {
                reviewAnalysisBox
            }
        }
        .padding(12)
        .background(EnglishPalette.canvas.opacity(0.65))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(isActiveFocus ? EnglishPalette.accent : Color.clear, lineWidth: 1.3)
        )
    }

    @ViewBuilder
    private var questionInputArea: some View {
        switch groupType {
        case .tfng:
            HStack(spacing: 8) {
                ForEach(["TRUE", "FALSE", "NOT GIVEN"], id: \.self) { item in
                    choicePill(key: item, title: item, fullWidth: false)
                }
            }
        case .singleChoice:
            VStack(alignment: .leading, spacing: 6) {
                ForEach(question.options ?? []) { opt in
                    choicePill(key: opt.key, title: "\(opt.key). \(opt.text)", fullWidth: true)
                }
            }
        case .gapFill:
            TextField("输入答案（已禁用自动拼写纠错）...", text: $answer)
                .textFieldStyle(.roundedBorder)
                .autocorrectionDisabled()
                #if os(iOS)
                .textInputAutocapitalization(.never)
                #endif
                .disabled(stage == .review)
        case .matching:
            let opts = sharedOptions ?? question.options ?? []
            HStack(spacing: 8) {
                Text("匹配段落 / 选项：")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                ForEach(opts) { opt in
                    choicePill(key: opt.key, title: opt.key, fullWidth: false)
                }
            }
        case .multiSelect:
            let opts = question.options ?? sharedOptions ?? []
            VStack(alignment: .leading, spacing: 6) {
                ForEach(opts) { opt in
                    choicePill(key: opt.key, title: "\(opt.key). \(opt.text)", fullWidth: true)
                }
            }
        }
    }

    private func choicePill(key: String, title: String, fullWidth: Bool) -> some View {
        let selected = AnswerEvaluator.normalize(answer) == AnswerEvaluator.normalize(key)
        return Button {
            guard stage == .exam else { return }
            answer = key
        } label: {
            Text(title)
                .font(.caption.weight(selected ? .bold : .regular))
                .multilineTextAlignment(.leading)
                .frame(maxWidth: fullWidth ? .infinity : nil, alignment: .leading)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(selected ? EnglishPalette.accent : EnglishPalette.surface)
                .foregroundStyle(selected ? .white : EnglishPalette.ink)
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var reviewAnalysisBox: some View {
        VStack(alignment: .leading, spacing: 8) {
            Divider()
            HStack {
                Label(
                    isCorrect ? "回答正确" : "标准答案：\(question.acceptedAnswers.joined(separator: " / "))",
                    systemImage: isCorrect ? "checkmark.circle.fill" : "xmark.circle.fill"
                )
                .font(.caption.weight(.bold))
                .foregroundStyle(isCorrect ? .green : .red)

                Spacer()

                Button(action: onLocateEvidence) {
                    Label("定位原文证据句", systemImage: "scope")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(EnglishPalette.accent.opacity(0.16))
                        .foregroundStyle(EnglishPalette.accent)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }

            if !question.paraphrases.isEmpty {
                ForEach(question.paraphrases, id: \.questionPhrase) { pair in
                    HStack(spacing: 6) {
                        Text("同义替换")
                            .font(.caption2.weight(.bold))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(EnglishPalette.accent.opacity(0.14))
                            .foregroundStyle(EnglishPalette.accent)
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                        Text("\(pair.questionPhrase)  ↔  \(pair.passagePhrase)")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(EnglishPalette.ink)
                    }
                }
            }

            Text(question.explanation)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
