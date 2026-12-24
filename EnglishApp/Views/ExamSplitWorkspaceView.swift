import SwiftUI
import Observation
import Combine

enum ExamPracticeMode: String, CaseIterable, Identifiable {
    case instantStudy = "边做边析"
    case timedMock = "模考计时"

    var id: String { rawValue }
}

enum TranslationVisibility: String, CaseIterable, Identifiable {
    case tapToReveal = "按段点译"
    case visible = "每段译文"
    case hidden = "隐藏译文"

    var id: String { rawValue }

    var shortLabel: String {
        switch self {
        case .tapToReveal: return "译·点开"
        case .visible: return "译·全显"
        case .hidden: return "译·隐藏"
        }
    }

    var nextMode: TranslationVisibility {
        switch self {
        case .tapToReveal: return .visible
        case .visible: return .hidden
        case .hidden: return .tapToReveal
        }
    }
}

@MainActor
@Observable
final class ExamSessionController {
    var practiceMode: ExamPracticeMode = .instantStudy
    var isSubmitted: Bool = false
    var translationMode: TranslationVisibility = .tapToReveal
    var useSerifTypography: Bool

    // Wide (iPad / Mac) horizontal split & Mobile vertical single-screen split
    var leftSplitRatio: CGFloat = 0.53
    var dragStartRatio: CGFloat?
    var mobileDockRatio: CGFloat = 0.50
    var mobileDragStartRatio: CGFloat?

    var userAnswers: [Int: String] = [:]
    var subjectiveDrafts: [Int: String] = [:]
    var revealedQuestionNumbers: Set<Int> = []
    var flaggedQuestions: Set<Int> = []
    var currentQuestionNumber: Int
    var activeEvidenceSentenceIds: Set<String> = []
    var scrollTargetSentenceId: String?
    var revealedParagraphIds: Set<String> = []
    var showSharedOptionsDrawer: Bool = false

    var remainingSeconds: Int
    var elapsedSeconds: Int = 0
    var timerActive: Bool = true

    var selectedWordEntry: WordLookupEntry?
    var selectedWordSentence: ArticleSentence?
    var selectedWordParagraphTranslation: String = ""
    var savedWordToast: String?

    private let recommendedMinutes: Int

    init(document: ArticleDocument, useSerif: Bool = true) {
        self.recommendedMinutes = document.recommendedMinutes
        self.remainingSeconds = document.recommendedMinutes * 60
        self.useSerifTypography = useSerif
        let firstQ = document.allQuestions.first?.number ?? 1
        self.currentQuestionNumber = firstQ
        if document.sectionBadge == "完" || document.sectionBadge == "B" || document.sectionBadge == "译" {
            if let q = document.allQuestions.first {
                self.activeEvidenceSentenceIds = Set(q.evidenceSentenceIds)
            }
        }
    }

    func resetSession(document: ArticleDocument) {
        userAnswers = [:]
        subjectiveDrafts = [:]
        revealedQuestionNumbers = []
        flaggedQuestions = []
        revealedParagraphIds = []
        isSubmitted = false
        remainingSeconds = recommendedMinutes * 60
        elapsedSeconds = 0
        timerActive = true
        let firstQ = document.allQuestions.first?.number ?? 1
        currentQuestionNumber = firstQ
        if document.sectionBadge == "完" || document.sectionBadge == "B" || document.sectionBadge == "译",
           let q = document.allQuestions.first {
            activeEvidenceSentenceIds = Set(q.evidenceSentenceIds)
            scrollTargetSentenceId = q.evidenceSentenceIds.first
        } else {
            activeEvidenceSentenceIds = []
            scrollTargetSentenceId = nil
        }
    }

    func isAnalysisVisible(for questionNumber: Int) -> Bool {
        if isSubmitted { return true }
        if revealedQuestionNumbers.contains(questionNumber) { return true }
        if practiceMode == .instantStudy {
            let ans = (userAnswers[questionNumber] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return !ans.isEmpty
        }
        return false
    }

    func toggleParagraphReveal(_ paragraphId: String) {
        if revealedParagraphIds.contains(paragraphId) {
            revealedParagraphIds.remove(paragraphId)
        } else {
            revealedParagraphIds.insert(paragraphId)
        }
    }

    func toggleQuestionAnalysis(_ question: QuestionItem) {
        if revealedQuestionNumbers.contains(question.number) {
            revealedQuestionNumbers.remove(question.number)
        } else {
            revealedQuestionNumbers.insert(question.number)
            locateEvidence(for: question)
        }
    }

    func locateEvidence(for question: QuestionItem) {
        activeEvidenceSentenceIds = Set(question.evidenceSentenceIds)
        scrollTargetSentenceId = nil
        let target = question.evidenceSentenceIds.first
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            self.scrollTargetSentenceId = target
        }
    }

    func selectQuestion(_ qNum: Int, in document: ArticleDocument, forceScroll: Bool = false) {
        currentQuestionNumber = qNum
        guard let q = document.allQuestions.first(where: { $0.number == qNum }) else { return }
        let autoAnchorSection = (document.sectionBadge == "完" || document.sectionBadge == "B" || document.sectionBadge == "译")
        if forceScroll || autoAnchorSection || isAnalysisVisible(for: qNum) {
            locateEvidence(for: q)
        }
    }
}

struct ExamSplitWorkspaceView: View {
    let document: ArticleDocument
    var session: ExamSessionController
    var onExit: () -> Void

    @Environment(EnglishDataStore.self) private var dataStore
    @Environment(\.colorScheme) private var colorScheme

    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var orderedQuestions: [QuestionItem] {
        document.allQuestions
    }

    private var validQuestionNumbers: Set<Int> {
        Set(orderedQuestions.map(\.number))
    }

    var body: some View {
        @Bindable var bindableSession = session

        GeometryReader { geo in
            let isWideLayout = geo.size.width >= 740

            VStack(spacing: 0) {
                topUnifiedBar(bindableSession: bindableSession, isWide: isWideLayout)

                if isWideLayout {
                    let totalWidth = geo.size.width
                    let leftWidth = max(340, min(totalWidth - 360, totalWidth * session.leftSplitRatio))
                    HStack(spacing: 0) {
                        bilingualPassagePane
                            .frame(width: leftWidth)
                        horizontalSplitHandle(totalWidth: totalWidth)
                        unifiedPagedQuestionDock(bindableSession: bindableSession, isWide: true)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                } else {
                    let availableHeight = max(360, geo.size.height - 52)
                    let dockHeight = min(
                        availableHeight * 0.74,
                        max(availableHeight * 0.28, availableHeight * session.mobileDockRatio)
                    )

                    VStack(spacing: 0) {
                        bilingualPassagePane
                            .frame(maxWidth: .infinity, maxHeight: .infinity)

                        verticalMobileSplitHandle(availableHeight: availableHeight)

                        unifiedPagedQuestionDock(bindableSession: bindableSession, isWide: false)
                            .frame(height: dockHeight)
                    }
                }
            }
        }
        .background(EnglishPalette.canvas)
        .onReceive(ticker) { _ in
            guard !session.isSubmitted, session.timerActive else { return }
            session.elapsedSeconds += 1
            if session.remainingSeconds > 0 {
                session.remainingSeconds -= 1
            }
        }
        .onChange(of: session.currentQuestionNumber) { _, newNum in
            session.selectQuestion(newNum, in: document)
        }
        .overlay(alignment: .top) {
            if let toast = session.savedWordToast {
                Text(toast)
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(EnglishPalette.ink)
                    .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                    .clipShape(Capsule())
                    .padding(.top, 54)
            }
        }
    }

    // MARK: - 1. Compact Top Unified Control Bar
    private func topUnifiedBar(@Bindable bindableSession: ExamSessionController, isWide: Bool) -> some View {
        HStack(spacing: 8) {
            Button(action: onExit) {
                HStack(spacing: 3) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 14, weight: .bold))
                    Text("\(document.year)·\(document.sectionName)")
                        .font(.system(size: 14, weight: .bold))
                        .lineLimit(1)
                }
                .foregroundStyle(EnglishPalette.ink)
            }
            .buttonStyle(.plain)

            Spacer(minLength: 4)

            // 1-Tap Bilingual Paragraph Translation Cycle Pill (按段点译 -> 每段译文 -> 隐藏译文)
            Button {
                withAnimation(.easeOut(duration: 0.16)) {
                    session.translationMode = session.translationMode.nextMode
                }
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: "character.bubble")
                        .font(.system(size: 11, weight: .semibold))
                    Text(session.translationMode.shortLabel)
                        .font(.system(size: 11.5, weight: .bold))
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 5.5)
                .background(
                    session.translationMode == .visible
                        ? EnglishPalette.logoBrownSoft(for: colorScheme)
                        : EnglishPalette.subtleFill(for: colorScheme)
                )
                .foregroundStyle(
                    session.translationMode == .visible
                        ? EnglishPalette.logoBrown(for: colorScheme)
                        : EnglishPalette.ink
                )
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)

            // Practice Mode Switcher (边做边析 vs 模考计时) or Timer / Score
            if !session.isSubmitted {
                Menu {
                    ForEach(ExamPracticeMode.allCases) { mode in
                        Button {
                            session.practiceMode = mode
                        } label: {
                            HStack {
                                Text(mode.rawValue)
                                if session.practiceMode == mode {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                    Divider()
                    Button(session.timerActive ? "暂停计时" : "继续计时") {
                        session.timerActive.toggle()
                    }
                } label: {
                    HStack(spacing: 4) {
                        if session.practiceMode == .timedMock {
                            Image(systemName: session.timerActive ? "timer" : "pause.circle.fill")
                                .font(.system(size: 11, weight: .semibold))
                            Text(formatSeconds(session.remainingSeconds))
                                .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                        } else {
                            Text("边做边析")
                                .font(.system(size: 11.5, weight: .bold))
                            Image(systemName: "chevron.down")
                                .font(.system(size: 9, weight: .bold))
                        }
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5.5)
                    .background(EnglishPalette.subtleFill(for: colorScheme))
                    .foregroundStyle(EnglishPalette.ink)
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)

                Button {
                    submitExam()
                } label: {
                    Text("交卷")
                        .font(.system(size: 12, weight: .bold))
                        .padding(.horizontal, 11)
                        .padding(.vertical, 5.5)
                        .background(EnglishPalette.ink)
                        .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                        .clipShape(Capsule())
                }
                .buttonStyle(EnglishPressButtonStyle())
            } else {
                let score = gradedScore
                Text("\(score.correct)/\(score.total)")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(EnglishPalette.logoBrownSoft(for: colorScheme))
                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                    .clipShape(Capsule())

                Button {
                    session.resetSession(document: document)
                } label: {
                    Text("重刷")
                        .font(.system(size: 12, weight: .semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .englishFlatCard(cornerRadius: 8)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(EnglishPalette.surface)
        .overlay(alignment: .bottom) { Divider() }
    }

    // MARK: - 2. Upper / Left Scrollable Bilingual Passage Reader (每段一翻译 + 点词查词 + 证据句联动)
    private var bilingualPassagePane: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 11) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(document.sessionLabel)
                                .font(.system(size: 11.5, weight: .bold))
                                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                            Text("·")
                                .font(.caption2)
                                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                            Text(document.paperTypeTag)
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                            Spacer()
                            Text("点词可查词收词")
                                .font(.system(size: 10.5))
                                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        }

                        Text(document.title)
                            .font(.system(size: 18, weight: .bold, design: .serif))
                            .foregroundStyle(EnglishPalette.ink)
                    }
                    .padding(.horizontal, 4)

                    ForEach(document.paragraphs) { paragraph in
                        VStack(alignment: .leading, spacing: 9) {
                            HStack(alignment: .top, spacing: 8) {
                                if let label = paragraph.label, !label.isEmpty {
                                    Text(label)
                                        .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                        .frame(minWidth: 20, alignment: .leading)
                                        .padding(.top, 3)
                                }

                                VStack(alignment: .leading, spacing: 7) {
                                    ForEach(paragraph.sentences) { sentence in
                                        interactiveSentenceView(
                                            sentence,
                                            paragraphTranslation: paragraph.translation
                                        )
                                        .id(sentence.id)
                                    }
                                }
                            }

                            if session.translationMode != .hidden && !paragraph.translation.isEmpty {
                                ParagraphTranslationCard(
                                    paragraphLabel: paragraph.label,
                                    translation: paragraph.translation,
                                    requireTap: session.translationMode == .tapToReveal,
                                    isRevealed: session.revealedParagraphIds.contains(paragraph.id),
                                    onToggle: {
                                        withAnimation(.easeOut(duration: 0.16)) {
                                            session.toggleParagraphReveal(paragraph.id)
                                        }
                                    }
                                )
                            }
                        }
                        .padding(12)
                        .englishFlatCard(cornerRadius: 13)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
            }
            .onChange(of: session.scrollTargetSentenceId) { _, targetId in
                guard let targetId else { return }
                withAnimation(.easeInOut(duration: 0.3)) {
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
                    .presentationCompactAdaptation(.popover)
            }
        }
    }

    private func extractQuestionMarkerNumber(from token: String) -> Int? {
        let trimmed = token.trimmingCharacters(in: CharacterSet(charactersIn: ".,;:!?\"'“”‘’"))
        if trimmed.hasPrefix("[") && trimmed.hasSuffix("]") {
            let digits = trimmed.dropFirst().dropLast()
            if let num = Int(digits), validQuestionNumbers.contains(num) {
                return num
            }
        }
        if trimmed.hasPrefix("(") && trimmed.hasSuffix(")") {
            let digits = trimmed.dropFirst().dropLast()
            if let num = Int(digits), validQuestionNumbers.contains(num) {
                return num
            }
        }
        return nil
    }

    @ViewBuilder
    private func interactiveSentenceView(_ sentence: ArticleSentence, paragraphTranslation: String) -> some View {
        let isEvidence = session.activeEvidenceSentenceIds.contains(sentence.id)
        let fontDesign: Font.Design = session.useSerifTypography ? .serif : .default
        let tokens = sentence.text.split(separator: " ").map(String.init)

        WordFlowLayout(horizontalSpacing: 4.5, verticalSpacing: 4) {
            ForEach(Array(tokens.enumerated()), id: \.offset) { _, token in
                if token == "____" || token == "_____" {
                    EmptyView()
                } else if let markerNum = extractQuestionMarkerNumber(from: token) {
                    let isFocusedBlank = session.currentQuestionNumber == markerNum
                    let picked = (session.userAnswers[markerNum] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    let labelText = picked.isEmpty ? "[\(markerNum)]" : "[\(markerNum)·\(picked.prefix(4))]"
                    Button {
                        withAnimation(.easeOut(duration: 0.18)) {
                            session.selectQuestion(markerNum, in: document, forceScroll: false)
                        }
                    } label: {
                        Text(labelText)
                            .font(.system(size: 13.5, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(
                                isFocusedBlank
                                    ? EnglishPalette.logoBrown(for: colorScheme)
                                    : EnglishPalette.logoBrownSoft(for: colorScheme)
                            )
                            .foregroundStyle(isFocusedBlank ? Color.white : EnglishPalette.logoBrown(for: colorScheme))
                            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                    }
                    .buttonStyle(.plain)
                } else {
                    Button {
                        let result = DictionaryLookupService.lookup(token: token, inSentence: sentence.text)
                        session.selectedWordSentence = sentence
                        session.selectedWordParagraphTranslation = paragraphTranslation
                        session.selectedWordEntry = result
                    } label: {
                        Text(token)
                            .font(.system(size: 16, weight: isEvidence ? .medium : .regular, design: fontDesign))
                            .foregroundStyle(EnglishPalette.ink)
                            .padding(.vertical, 0.5)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal, isEvidence ? 9 : 0)
        .padding(.vertical, isEvidence ? 6 : 0)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isEvidence ? EnglishPalette.logoBrownSoft(for: colorScheme) : Color.clear)
        )
        .overlay(alignment: .leading) {
            if isEvidence {
                RoundedRectangle(cornerRadius: 2)
                    .fill(EnglishPalette.logoBrown(for: colorScheme))
                    .frame(width: 3)
            }
        }
    }

    // MARK: - 3. Split Divider Handles (Mobile Vertical & Wide Horizontal)
    private func verticalMobileSplitHandle(availableHeight: CGFloat) -> some View {
        HStack(spacing: 8) {
            HStack(spacing: 4) {
                splitPresetPill(title: "读文", targetRatio: 0.32)
                splitPresetPill(title: "同屏", targetRatio: 0.50)
                splitPresetPill(title: "看析", targetRatio: 0.68)
            }

            Spacer()

            Capsule()
                .fill(EnglishPalette.mutedInk(for: colorScheme).opacity(0.42))
                .frame(width: 36, height: 4.5)

            Spacer()

            Text("上下拖动调高")
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
        }
        .padding(.horizontal, 12)
        .frame(height: 28)
        .background(EnglishPalette.surface)
        .overlay(alignment: .top) { Divider() }
        .overlay(alignment: .bottom) { Divider() }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(coordinateSpace: .global)
                .onChanged { value in
                    let start = session.mobileDragStartRatio ?? session.mobileDockRatio
                    if session.mobileDragStartRatio == nil {
                        session.mobileDragStartRatio = session.mobileDockRatio
                    }
                    let delta = -value.translation.height / max(availableHeight, 1)
                    session.mobileDockRatio = min(0.74, max(0.28, start + delta))
                }
                .onEnded { _ in
                    session.mobileDragStartRatio = nil
                }
        )
    }

    private func splitPresetPill(title: String, targetRatio: CGFloat) -> some View {
        let isSelected = abs(session.mobileDockRatio - targetRatio) < 0.06
        return Button {
            withAnimation(.easeOut(duration: 0.18)) {
                session.mobileDockRatio = targetRatio
            }
        } label: {
            Text(title)
                .font(.system(size: 10.5, weight: isSelected ? .bold : .medium))
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(isSelected ? EnglishPalette.ink : EnglishPalette.subtleFill(for: colorScheme))
                .foregroundStyle(isSelected ? EnglishPalette.invertedInk(for: colorScheme) : EnglishPalette.mutedInk(for: colorScheme))
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func horizontalSplitHandle(totalWidth: CGFloat) -> some View {
        Rectangle()
            .fill(EnglishPalette.border(for: colorScheme))
            .frame(width: 8)
            .overlay {
                Capsule()
                    .fill(EnglishPalette.mutedInk(for: colorScheme).opacity(0.45))
                    .frame(width: 3, height: 36)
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

    // MARK: - 4. Unified Lower / Right Single-Question Paging + Answering + Analysis Dock
    private func unifiedPagedQuestionDock(@Bindable bindableSession: ExamSessionController, isWide: Bool) -> some View {
        let questions = orderedQuestions
        let currentIdx = questions.firstIndex(where: { $0.number == session.currentQuestionNumber }) ?? 0
        let hasPrev = currentIdx > 0
        let hasNext = currentIdx + 1 < questions.count

        return VStack(spacing: 0) {
            // Top Question Pager Strip: [ ‹ 上一题 | Scrollable Question Pills 1..N | 下一题 › ]
            HStack(spacing: 6) {
                Button {
                    guard hasPrev else { return }
                    withAnimation(.easeInOut(duration: 0.2)) {
                        session.selectQuestion(questions[currentIdx - 1].number, in: document)
                    }
                } label: {
                    HStack(spacing: 2) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 11, weight: .bold))
                        Text("上一题")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5.5)
                    .background(EnglishPalette.subtleFill(for: colorScheme))
                    .foregroundStyle(hasPrev ? EnglishPalette.ink : EnglishPalette.mutedInk(for: colorScheme).opacity(0.45))
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(!hasPrev)

                ScrollViewReader { stripProxy in
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 5) {
                            ForEach(questions) { q in
                                questionNumberPill(q)
                                    .id("pill_\(q.number)")
                            }
                        }
                        .padding(.horizontal, 2)
                    }
                    .onChange(of: session.currentQuestionNumber) { _, qNum in
                        withAnimation(.easeOut(duration: 0.2)) {
                            stripProxy.scrollTo("pill_\(qNum)", anchor: .center)
                        }
                    }
                }

                Button {
                    guard hasNext else { return }
                    withAnimation(.easeInOut(duration: 0.2)) {
                        session.selectQuestion(questions[currentIdx + 1].number, in: document)
                    }
                } label: {
                    HStack(spacing: 2) {
                        Text("下一题")
                            .font(.system(size: 12, weight: .semibold))
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .bold))
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5.5)
                    .background(EnglishPalette.subtleFill(for: colorScheme))
                    .foregroundStyle(hasNext ? EnglishPalette.ink : EnglishPalette.mutedInk(for: colorScheme).opacity(0.45))
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(!hasNext)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(EnglishPalette.surface)
            .overlay(alignment: .bottom) { Divider() }

            // Paged Question + In-Place Analysis Content
            #if os(iOS)
            TabView(selection: $bindableSession.currentQuestionNumber) {
                ForEach(questions) { question in
                    singleQuestionAndAnalysisPage(
                        question: question,
                        questionIndex: questions.firstIndex(where: { $0.number == question.number }) ?? 0,
                        totalQuestions: questions.count
                    )
                    .tag(question.number)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            #else
            if let activeQuestion = questions.first(where: { $0.number == session.currentQuestionNumber }) ?? questions.first {
                singleQuestionAndAnalysisPage(
                    question: activeQuestion,
                    questionIndex: currentIdx,
                    totalQuestions: questions.count
                )
            }
            #endif
        }
        .background(EnglishPalette.canvas)
    }

    private func questionNumberPill(_ q: QuestionItem) -> some View {
        let ans = session.userAnswers[q.number] ?? ""
        let answered = !ans.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let analysisShown = session.isAnalysisVisible(for: q.number)
        let correct = AnswerEvaluator.isCorrect(userAnswer: ans, acceptedAnswers: q.acceptedAnswers)
        let isCurrent = session.currentQuestionNumber == q.number

        let bg: Color = {
            if analysisShown && answered {
                return correct ? EnglishPalette.ink : EnglishPalette.logoBrownSoft(for: colorScheme)
            }
            return answered ? EnglishPalette.ink : EnglishPalette.subtleFill(for: colorScheme)
        }()

        let fg: Color = {
            if analysisShown && answered {
                return correct ? EnglishPalette.invertedInk(for: colorScheme) : EnglishPalette.logoBrown(for: colorScheme)
            }
            return answered ? EnglishPalette.invertedInk(for: colorScheme) : EnglishPalette.ink
        }()

        return Button {
            withAnimation(.easeInOut(duration: 0.18)) {
                session.selectQuestion(q.number, in: document)
            }
        } label: {
            HStack(spacing: 2) {
                Text("\(q.number)")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                if session.flaggedQuestions.contains(q.number) {
                    Circle()
                        .fill(EnglishPalette.logoBrown(for: colorScheme))
                        .frame(width: 4.5, height: 4.5)
                }
            }
            .frame(minWidth: 30, minHeight: 26)
            .padding(.horizontal, 4)
            .background(bg)
            .foregroundStyle(fg)
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(isCurrent ? EnglishPalette.logoBrown(for: colorScheme) : Color.clear, lineWidth: 1.6)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Single Question + Options + In-Place Detailed Analysis Page
    private func singleQuestionAndAnalysisPage(
        question: QuestionItem,
        questionIndex: Int,
        totalQuestions: Int
    ) -> some View {
        let group = document.group(forQuestionNumber: question.number)
        let groupType = group?.type ?? .singleChoice
        let sharedOptions = group?.sharedOptions
        let userAnswer = session.userAnswers[question.number] ?? ""
        let showAnalysis = session.isAnalysisVisible(for: question.number)
        let evidenceParaLabel = question.evidenceSentenceIds.first.flatMap { document.paragraphLabel(containingSentenceId: $0) }

        return ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                // Card 1: Question Stem + Interactive Options
                VStack(alignment: .leading, spacing: 11) {
                    HStack(alignment: .center, spacing: 8) {
                        Text("第 \(question.number) 题")
                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3.5)
                            .background(EnglishPalette.ink)
                            .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                            .clipShape(Capsule())

                        Text("\(questionIndex + 1) / \(totalQuestions)")
                            .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))

                        if let pLabel = evidenceParaLabel, showAnalysis || document.sectionBadge == "完" || document.sectionBadge == "译" {
                            Text("第 \(pLabel) 段")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                        }

                        Spacer()

                        Button {
                            session.locateEvidence(for: question)
                        } label: {
                            HStack(spacing: 3) {
                                Image(systemName: "scope")
                                    .font(.system(size: 11, weight: .bold))
                                Text("定位原文")
                                    .font(.system(size: 11.5, weight: .semibold))
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(EnglishPalette.logoBrownSoft(for: colorScheme))
                            .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                            .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)

                        Button {
                            if session.flaggedQuestions.contains(question.number) {
                                session.flaggedQuestions.remove(question.number)
                            } else {
                                session.flaggedQuestions.insert(question.number)
                            }
                        } label: {
                            Image(systemName: session.flaggedQuestions.contains(question.number) ? "bookmark.fill" : "bookmark")
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(
                                    session.flaggedQuestions.contains(question.number)
                                        ? EnglishPalette.logoBrown(for: colorScheme)
                                        : EnglishPalette.mutedInk(for: colorScheme)
                                )
                        }
                        .buttonStyle(.plain)
                    }

                    Text(question.prompt)
                        .font(.system(size: 15.5, weight: .semibold))
                        .lineSpacing(3.5)
                        .foregroundStyle(EnglishPalette.ink)
                        .fixedSize(horizontal: false, vertical: true)

                    questionInputControls(
                        groupType: groupType,
                        sharedOptions: sharedOptions,
                        question: question,
                        userAnswer: userAnswer,
                        showAnalysis: showAnalysis
                    )

                    if !session.isSubmitted {
                        HStack {
                            Button {
                                withAnimation(.easeOut(duration: 0.18)) {
                                    session.toggleQuestionAnalysis(question)
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: showAnalysis ? "chevron.up.circle.fill" : "lightbulb.fill")
                                        .font(.system(size: 12))
                                    Text(showAnalysis ? "收起本题解析" : "查看答案与精析")
                                        .font(.system(size: 12.5, weight: .bold))
                                }
                                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                            }
                            .buttonStyle(.plain)

                            Spacer()

                            Text("左右滑动或点上方按钮翻题")
                                .font(.system(size: 11))
                                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        }
                        .padding(.top, 2)
                    }
                }
                .padding(13)
                .englishFlatCard(cornerRadius: 14)

                // Card 2: In-Place Answer & Detailed Analysis (Same Page!)
                if showAnalysis {
                    inPlaceAnalysisCard(
                        question: question,
                        groupType: groupType,
                        userAnswer: userAnswer,
                        questionIndex: questionIndex,
                        totalQuestions: totalQuestions
                    )
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
        }
    }

    @ViewBuilder
    private func questionInputControls(
        groupType: QuestionGroupType,
        sharedOptions: [QuestionOption]?,
        question: QuestionItem,
        userAnswer: String,
        showAnalysis: Bool
    ) -> some View {
        switch groupType {
        case .singleChoice, .multiSelect:
            let opts = question.options ?? sharedOptions ?? []
            VStack(alignment: .leading, spacing: 7) {
                ForEach(opts) { opt in
                    objectiveOptionButton(
                        key: opt.key,
                        englishText: opt.text,
                        chineseText: nil,
                        question: question,
                        userAnswer: userAnswer,
                        showAnalysis: showAnalysis
                    )
                }
            }

        case .matching:
            let opts = sharedOptions ?? question.options ?? []
            VStack(alignment: .leading, spacing: 7) {
                ForEach(opts) { opt in
                    let parts = opt.splitBilingualParts
                    objectiveOptionButton(
                        key: opt.key,
                        englishText: parts.english,
                        chineseText: (showAnalysis || session.translationMode == .visible) ? parts.chinese : nil,
                        question: question,
                        userAnswer: userAnswer,
                        showAnalysis: showAnalysis
                    )
                }
            }

        case .tfng:
            HStack(spacing: 8) {
                ForEach(["TRUE", "FALSE", "NOT GIVEN"], id: \.self) { item in
                    objectiveOptionButton(
                        key: item,
                        englishText: item,
                        chineseText: nil,
                        question: question,
                        userAnswer: userAnswer,
                        showAnalysis: showAnalysis
                    )
                }
            }

        case .gapFill:
            TextField(
                "输入答案（免自动纠错）...",
                text: Binding(
                    get: { session.userAnswers[question.number] ?? "" },
                    set: { session.userAnswers[question.number] = $0 }
                )
            )
            .textFieldStyle(.roundedBorder)
            .autocorrectionDisabled()
            #if os(iOS)
            .textInputAutocapitalization(.never)
            #endif
            .disabled(session.isSubmitted)

        case .subjective:
            VStack(alignment: .leading, spacing: 9) {
                TextField(
                    "可在此输入你的试译或写作提纲草稿（选填），随后点击下方自评立即展开参考译文/范文与采分点...",
                    text: Binding(
                        get: { session.subjectiveDrafts[question.number] ?? "" },
                        set: { session.subjectiveDrafts[question.number] = $0 }
                    ),
                    axis: .vertical
                )
                .lineLimit(2...5)
                .font(.system(size: 13.5))
                .padding(10)
                .background(EnglishPalette.subtleFill(for: colorScheme))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .disabled(session.isSubmitted)

                HStack(spacing: 8) {
                    subjectiveSelfEvalButton(
                        title: "准确掌握 · 看解析",
                        storedValue: "[mastered]",
                        isSelected: userAnswer == "[mastered]",
                        question: question
                    )
                    subjectiveSelfEvalButton(
                        title: "需重点复盘 · 看解析",
                        storedValue: "[review]",
                        isSelected: userAnswer == "[review]",
                        question: question
                    )
                }
            }
        }
    }

    private func objectiveOptionButton(
        key: String,
        englishText: String,
        chineseText: String?,
        question: QuestionItem,
        userAnswer: String,
        showAnalysis: Bool
    ) -> some View {
        let isSelected = AnswerEvaluator.normalize(userAnswer) == AnswerEvaluator.normalize(key)
        let isAccepted = question.acceptedAnswers.contains { AnswerEvaluator.normalize($0) == AnswerEvaluator.normalize(key) }

        let bg: Color = {
            if showAnalysis {
                if isAccepted { return EnglishPalette.ink }
                if isSelected { return EnglishPalette.logoBrownSoft(for: colorScheme) }
            }
            return isSelected ? EnglishPalette.ink : EnglishPalette.subtleFill(for: colorScheme).opacity(0.75)
        }()

        let fg: Color = {
            if showAnalysis {
                if isAccepted { return EnglishPalette.invertedInk(for: colorScheme) }
                if isSelected { return EnglishPalette.logoBrown(for: colorScheme) }
            }
            return isSelected ? EnglishPalette.invertedInk(for: colorScheme) : EnglishPalette.ink
        }()

        return Button {
            guard !session.isSubmitted else { return }
            withAnimation(.easeOut(duration: 0.16)) {
                session.userAnswers[question.number] = key
                if session.practiceMode == .instantStudy {
                    session.locateEvidence(for: question)
                }
            }
        } label: {
            HStack(alignment: .top, spacing: 9) {
                Text(key)
                    .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                    .frame(minWidth: 22, minHeight: 22)
                    .background(
                        Circle()
                            .fill(
                                (isSelected || (showAnalysis && isAccepted))
                                    ? Color.white.opacity(0.18)
                                    : EnglishPalette.surface
                            )
                    )

                VStack(alignment: .leading, spacing: 4) {
                    Text(englishText)
                        .font(.system(size: 14, weight: (isSelected || (showAnalysis && isAccepted)) ? .semibold : .regular))
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)

                    if let zh = chineseText, !zh.isEmpty {
                        Text(zh)
                            .font(.system(size: 12.5))
                            .opacity(0.86)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                Spacer(minLength: 4)

                if showAnalysis {
                    if isAccepted {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 14, weight: .bold))
                    } else if isSelected {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 14, weight: .bold))
                    }
                }
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 9.5)
            .background(bg)
            .foregroundStyle(fg)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(
                        showAnalysis && isSelected && !isAccepted
                            ? EnglishPalette.logoBrown(for: colorScheme)
                            : EnglishPalette.border(for: colorScheme),
                        lineWidth: showAnalysis && isSelected && !isAccepted ? 1.0 : 0.5
                    )
            )
        }
        .buttonStyle(.plain)
    }

    private func subjectiveSelfEvalButton(
        title: String,
        storedValue: String,
        isSelected: Bool,
        question: QuestionItem
    ) -> some View {
        Button {
            guard !session.isSubmitted else { return }
            withAnimation(.easeOut(duration: 0.16)) {
                session.userAnswers[question.number] = storedValue
                session.revealedQuestionNumbers.insert(question.number)
                if storedValue == "[review]" {
                    session.flaggedQuestions.insert(question.number)
                }
                session.locateEvidence(for: question)
            }
        } label: {
            Text(title)
                .font(.system(size: 12.5, weight: .bold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background(
                    isSelected
                        ? (storedValue == "[mastered]" ? EnglishPalette.ink : EnglishPalette.logoBrown(for: colorScheme))
                        : EnglishPalette.subtleFill(for: colorScheme)
                )
                .foregroundStyle(
                    isSelected
                        ? (storedValue == "[mastered]" ? EnglishPalette.invertedInk(for: colorScheme) : Color.white)
                        : EnglishPalette.ink
                )
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    // MARK: - In-Place Answer & Detailed Analysis Card
    private func inPlaceAnalysisCard(
        question: QuestionItem,
        groupType: QuestionGroupType,
        userAnswer: String,
        questionIndex: Int,
        totalQuestions: Int
    ) -> some View {
        let trimmedAns = userAnswer.trimmingCharacters(in: .whitespacesAndNewlines)
        let isCorrect = AnswerEvaluator.isCorrect(userAnswer: trimmedAns, acceptedAnswers: question.acceptedAnswers)
        let questions = orderedQuestions
        let hasNext = questionIndex + 1 < totalQuestions

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                if groupType == .subjective {
                    Label("参考答案与逐句精析", systemImage: "text.quote")
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                } else {
                    Label(
                        trimmedAns.isEmpty
                            ? "标准答案：\(question.acceptedAnswers.joined(separator: " / "))"
                            : (isCorrect
                                ? "回答正确 · 答案 \(question.acceptedAnswers.joined(separator: "/"))"
                                : "答错 · 标准答案 \(question.acceptedAnswers.joined(separator: "/"))（你选 \(trimmedAns)）"),
                        systemImage: isCorrect ? "checkmark.seal.fill" : "sparkles"
                    )
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundStyle(isCorrect ? EnglishPalette.ink : EnglishPalette.logoBrown(for: colorScheme))
                }

                Spacer()

                Button {
                    session.locateEvidence(for: question)
                } label: {
                    Text("高亮原文证据")
                        .font(.system(size: 11.5, weight: .semibold))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(EnglishPalette.subtleFill(for: colorScheme))
                        .foregroundStyle(EnglishPalette.ink)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }

            if !question.paraphrases.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(question.paraphrases, id: \.questionPhrase) { pair in
                        HStack(alignment: .top, spacing: 6) {
                            Text("同义替换")
                                .font(.system(size: 10.5, weight: .bold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(EnglishPalette.logoBrownSoft(for: colorScheme))
                                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                .clipShape(RoundedRectangle(cornerRadius: 4))
                            Text("\(pair.questionPhrase) ↔ \(pair.passagePhrase)")
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(EnglishPalette.ink)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }

            Divider()

            Text(question.explanation)
                .font(.system(size: 14))
                .lineSpacing(4.5)
                .foregroundStyle(EnglishPalette.ink.opacity(0.9))
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)

            // Quick Bottom Next Question / Finish Button inside Analysis Card
            HStack(spacing: 10) {
                if hasNext {
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            session.selectQuestion(questions[questionIndex + 1].number, in: document)
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Text("继续下一题（第 \(questions[questionIndex + 1].number) 题）")
                            Image(systemName: "arrow.right")
                        }
                        .font(.system(size: 13, weight: .bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9.5)
                        .background(EnglishPalette.subtleFill(for: colorScheme))
                        .foregroundStyle(EnglishPalette.ink)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(EnglishPressButtonStyle())
                } else if !session.isSubmitted {
                    Button {
                        submitExam()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "checkmark.circle.fill")
                            Text("完成本篇并保存刷题记录")
                        }
                        .font(.system(size: 13, weight: .bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9.5)
                        .background(EnglishPalette.ink)
                        .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(EnglishPressButtonStyle())
                }
            }
            .padding(.top, 4)
        }
        .padding(13)
        .englishFlatCard(cornerRadius: 14, highlightBorder: true)
    }

    // MARK: - Word Dictionary Popover
    private func wordLookupPopover(entry: WordLookupEntry, sentence: ArticleSentence) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(entry.lemma)
                    .font(.system(size: 20, weight: .bold, design: .serif))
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
                Label("收入真题生词本", systemImage: "bookmark.fill")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(EnglishPalette.ink)
                    .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(EnglishPressButtonStyle())
        }
        .padding(16)
        .frame(width: 300)
    }

    // MARK: - Submission & Scoring
    private var gradedScore: (correct: Int, total: Int) {
        let questions = orderedQuestions
        let correct = questions.filter {
            AnswerEvaluator.isCorrect(userAnswer: session.userAnswers[$0.number] ?? "", acceptedAnswers: $0.acceptedAnswers)
        }.count
        return (correct, questions.count)
    }

    private func submitExam() {
        session.timerActive = false
        session.isSubmitted = true
        session.translationMode = .visible
        let score = gradedScore
        let record = AttemptRecord(
            documentId: document.id,
            documentTitle: "\(document.year) · \(document.sectionName) (\(document.title))",
            sourceRaw: document.sourceType.badgeTitle,
            elapsedSeconds: max(1, session.elapsedSeconds),
            correctCount: score.correct,
            totalCount: score.total,
            answers: session.userAnswers
        )
        dataStore.recordAttempt(record)

        if let currentQ = orderedQuestions.first(where: { $0.number == session.currentQuestionNumber }) {
            session.locateEvidence(for: currentQ)
        }
    }

    private func saveWord(entry: WordLookupEntry, sentence: ArticleSentence) {
        let saved = dataStore.captureWord(
            entry: entry,
            sourceTitle: "\(document.sessionLabel) · \(document.sectionName)",
            sentence: sentence,
            paragraphTranslation: session.selectedWordParagraphTranslation
        )
        session.selectedWordEntry = nil

        withAnimation {
            session.savedWordToast = "已收入真题生词本：\(saved.lemma)（累计 \(saved.occurrences.count) 处真题语境）"
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            withAnimation { session.savedWordToast = nil }
        }
    }

    private func formatSeconds(_ total: Int) -> String {
        String(format: "%02d:%02d", total / 60, total % 60)
    }
}

// MARK: - Crisp Flat Paragraph-by-Paragraph Translation Block (Zero Blur!)
struct ParagraphTranslationCard: View {
    let paragraphLabel: String?
    let translation: String
    let requireTap: Bool
    let isRevealed: Bool
    let onToggle: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if !requireTap || isRevealed {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 5) {
                    Text("段译")
                        .font(.system(size: 10, weight: .bold))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(EnglishPalette.logoBrownSoft(for: colorScheme))
                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                        .clipShape(RoundedRectangle(cornerRadius: 4))

                    if let label = paragraphLabel, !label.isEmpty {
                        Text("第 \(label) 段参考译文")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                    }

                    Spacer()

                    if requireTap {
                        Text("收起")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                    }
                }

                Text(translation)
                    .font(.system(size: 13.5))
                    .lineSpacing(4)
                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(EnglishPalette.subtleFill(for: colorScheme))
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            .contentShape(Rectangle())
            .onTapGesture {
                if requireTap { onToggle() }
            }
        } else {
            Button(action: onToggle) {
                HStack(spacing: 6) {
                    Image(systemName: "character.bubble")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                    Text(
                        paragraphLabel.map { "点击查看第 \($0) 段中文译文" } ?? "点击查看本段中文译文"
                    )
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7.5)
                .background(EnglishPalette.subtleFill(for: colorScheme))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(.plain)
        }
    }
}
