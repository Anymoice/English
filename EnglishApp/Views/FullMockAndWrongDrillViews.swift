import SwiftUI
import Combine

// MARK: - 1. Full-Mock Timed Exam Workspace (Locked Translations/Answers + Multi-Section Switcher + Score Report)

struct FullMockExamWorkspaceView: View {
    var mockSession: MockExamSessionController
    var onExit: () -> Void

    @Environment(LibraryStore.self) private var library
    @Environment(EnglishDataStore.self) private var dataStore
    @Environment(\.colorScheme) private var colorScheme

    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        @Bindable var bindableMock = mockSession
        let doc = mockSession.activeDocument
        let questions = doc.allQuestions
        let activeQNum = mockSession.currentQuestionByDoc[doc.id] ?? (questions.first?.number ?? 1)
        let qIdx = questions.firstIndex(where: { $0.number == activeQNum }) ?? 0

        VStack(spacing: 0) {
            // Top Exam Room Header Bar
            HStack(spacing: 10) {
                Button {
                    mockSession.audioPlayer.stop()
                    onExit()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .bold))
                        Text(mockSession.title)
                            .font(.system(size: 14, weight: .bold))
                            .lineLimit(1)
                    }
                    .foregroundStyle(EnglishPalette.ink)
                }
                .buttonStyle(.plain)

                Spacer()

                Button {
                    mockSession.showingAnswerSheetMatrix = true
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "square.grid.3x3.topleft.filled")
                            .font(.system(size: 10.5, weight: .bold))
                        Text("答题卡 \(mockSession.answeredQuestionCount)/\(mockSession.totalQuestionCount)")
                            .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                    }
                    .padding(.horizontal, 9.5)
                    .padding(.vertical, 5)
                    .background(EnglishPalette.subtleFill(for: colorScheme))
                    .foregroundStyle(EnglishPalette.ink)
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)

                HStack(spacing: 4) {
                    Image(systemName: mockSession.isSubmitted ? "checkmark.seal.fill" : "timer")
                        .font(.system(size: 11.5, weight: .bold))
                    Text(formatMMSS(mockSession.remainingSeconds))
                        .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5.5)
                .background(
                    mockSession.remainingSeconds < 300 && !mockSession.isSubmitted
                        ? EnglishPalette.logoBrownSoft(for: colorScheme)
                        : EnglishPalette.subtleFill(for: colorScheme)
                )
                .foregroundStyle(
                    mockSession.remainingSeconds < 300 && !mockSession.isSubmitted
                        ? EnglishPalette.logoBrown(for: colorScheme)
                        : EnglishPalette.ink
                )
                .clipShape(Capsule())

                if mockSession.isSubmitted {
                    Button {
                        mockSession.showingReportSheet = true
                    } label: {
                        Text("成绩单")
                            .font(.system(size: 12, weight: .bold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(EnglishPalette.logoBrown(for: colorScheme))
                            .foregroundStyle(Color.white)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                } else {
                    Button {
                        EnglishHaptics.successNotification()
                        mockSession.submitAll(dataStore: dataStore, library: library)
                    } label: {
                        Text("交卷出分")
                            .font(.system(size: 12, weight: .bold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(EnglishPalette.ink)
                            .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(EnglishPressButtonStyle())
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(EnglishPalette.surface)
            .overlay(alignment: .bottom) { Divider() }

            // Multi-Section Switcher Strip
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Array(mockSession.docs.enumerated()), id: \.element.id) { idx, secDoc in
                        let isSel = idx == mockSession.activeDocIndex
                        let secAns = mockSession.answersByDoc[secDoc.id] ?? [:]
                        let secDrafts = mockSession.draftsByDoc[secDoc.id] ?? [:]
                        let doneCnt = secDoc.allQuestions.filter {
                            !(secAns[$0.number] ?? "").isEmpty || !(secDrafts[$0.number] ?? "").isEmpty
                        }.count

                        Button {
                            withAnimation(.easeOut(duration: 0.15)) {
                                mockSession.activeDocIndex = idx
                            }
                            mockSession.prepareAudioForActiveSection(autoPlayIfListening: false)
                        } label: {
                            HStack(spacing: 5) {
                                Text(secDoc.sectionBadge)
                                    .font(.system(size: 11, weight: .bold, design: .serif))
                                Text(secDoc.sectionName)
                                    .font(.system(size: 12, weight: isSel ? .bold : .medium))
                                    .lineLimit(1)
                                Text("\(doneCnt)/\(secDoc.allQuestions.count)")
                                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                    .opacity(0.75)
                            }
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6.5)
                            .background(isSel ? EnglishPalette.ink : EnglishPalette.subtleFill(for: colorScheme))
                            .foregroundStyle(isSel ? EnglishPalette.invertedInk(for: colorScheme) : EnglishPalette.ink)
                            .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
            }
            .background(EnglishPalette.surface)
            .overlay(alignment: .bottom) { Divider() }

            if let audioFile = doc.audioFilename, !audioFile.isEmpty {
                mockListeningAudioBar(audioFilename: audioFile)
            }

            // Responsive Split Passage + Question Pane (Translations & Explanations Strictly Locked Until Submit!)
            GeometryReader { geo in
                let isWide = geo.size.width >= 720
                if isWide {
                    HStack(spacing: 0) {
                        mockPassagePane(doc: doc)
                            .frame(width: geo.size.width * 0.53)
                        Divider()
                        mockQuestionPane(doc: doc, questions: questions, activeIndex: qIdx)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                } else {
                    VStack(spacing: 0) {
                        mockPassagePane(doc: doc)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        Divider()
                        mockQuestionPane(doc: doc, questions: questions, activeIndex: qIdx)
                            .frame(height: geo.size.height * 0.48)
                    }
                }
            }
        }
        .background(EnglishPalette.canvas)
        .onAppear {
            mockSession.prepareAudioForActiveSection(autoPlayIfListening: false)
        }
        .onDisappear {
            mockSession.audioPlayer.stop()
        }
        .onReceive(ticker) { _ in
            mockSession.tickOneSecond()
            if mockSession.remainingSeconds == 0 && !mockSession.isSubmitted {
                mockSession.submitAll(dataStore: dataStore, library: library)
            }
        }
        .sheet(isPresented: $bindableMock.showingAnswerSheetMatrix) {
            MockGlobalAnswerSheetDrawer(mockSession: mockSession)
        }
        .sheet(isPresented: $bindableMock.showingReportSheet) {
            MockExamScoreReportSheet(mockSession: mockSession, onCloseAll: onExit)
        }
    }

    private func mockPassagePane(doc: ArticleDocument) -> some View {
        let isBlindListening = (doc.sectionBadge == "听" || doc.sectionBadge.hasPrefix("L")) && !mockSession.isSubmitted

        return ScrollView {
            VStack(alignment: .leading, spacing: 11) {
                HStack {
                    Text("\(doc.sessionLabel) · \(doc.paperTypeTag)")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                    Spacer()
                    Text(mockSession.isSubmitted ? "已交卷 · 双语对照已解锁" : "全真考场 · 译文与解析已锁定")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                }

                Text(doc.title)
                    .font(dataStore.englishFontStyle.font(size: 17.5 + dataStore.englishFontSizeScale.delta, weight: .bold))
                    .foregroundStyle(EnglishPalette.ink)

                if isBlindListening {
                    mockListeningNoteAndOptionSheet(doc: doc)
                } else {
                    ForEach(doc.paragraphs) { para in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(alignment: .top, spacing: 8) {
                                if let lbl = para.label, !lbl.isEmpty {
                                    Text(lbl)
                                        .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                        .frame(minWidth: 20, alignment: .leading)
                                }
                                Text(para.sentences.map(\.text).joined(separator: " "))
                                    .font(dataStore.englishFontStyle.font(size: 16.0 + dataStore.englishFontSizeScale.delta, weight: .regular))
                                    .lineSpacing(4.5)
                                    .foregroundStyle(EnglishPalette.ink)
                            }
                            if let fig = para.imageFilename, !fig.isEmpty,
                               let img = BundledExamFigureLoader.swiftUIImage(filename: fig) {
                                img
                                    .resizable()
                                    .scaledToFit()
                                    .frame(maxHeight: 260)
                                    .padding(6)
                                    .background(Color.white)
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                            }
                            if mockSession.isSubmitted && !para.translation.isEmpty {
                                Text(para.translation)
                                    .font(.system(size: 13))
                                    .lineSpacing(3.5)
                                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                    .padding(9)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(EnglishPalette.subtleFill(for: colorScheme))
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                            }
                        }
                        .padding(12)
                        .englishFlatCard(cornerRadius: 12)
                    }
                }
            }
            .padding(14)
        }
    }

    private func mockQuestionPane(doc: ArticleDocument, questions: [QuestionItem], activeIndex: Int) -> some View {
        let q = questions.indices.contains(activeIndex) ? questions[activeIndex] : nil
        let grp = q.flatMap { doc.group(forQuestionNumber: $0.number) }
        let secAns = mockSession.answersByDoc[doc.id] ?? [:]

        return VStack(spacing: 0) {
            // Question Strip
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    ForEach(questions) { item in
                        let ans = (secAns[item.number] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                        let hasDraft = !(mockSession.draftsByDoc[doc.id]?[item.number] ?? "").isEmpty
                        let isCur = item.number == q?.number
                        let isCorr = mockSession.isSubmitted && AnswerEvaluator.isCorrect(userAnswer: ans, acceptedAnswers: item.acceptedAnswers)

                        Button {
                            mockSession.currentQuestionByDoc[doc.id] = item.number
                        } label: {
                            Text("\(item.number)")
                                .font(.system(size: 12, weight: .bold, design: .monospaced))
                                .frame(minWidth: 30, minHeight: 26)
                                .background(
                                    mockSession.isSubmitted
                                        ? (isCorr ? EnglishPalette.ink : EnglishPalette.logoBrownSoft(for: colorScheme))
                                        : ((!ans.isEmpty || hasDraft) ? EnglishPalette.ink : EnglishPalette.subtleFill(for: colorScheme))
                                )
                                .foregroundStyle(
                                    mockSession.isSubmitted
                                        ? (isCorr ? EnglishPalette.invertedInk(for: colorScheme) : EnglishPalette.logoBrown(for: colorScheme))
                                        : ((!ans.isEmpty || hasDraft) ? EnglishPalette.invertedInk(for: colorScheme) : EnglishPalette.ink)
                                )
                                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .strokeBorder(isCur ? EnglishPalette.logoBrown(for: colorScheme) : Color.clear, lineWidth: 1.6)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
            }
            .background(EnglishPalette.surface)
            .overlay(alignment: .bottom) { Divider() }

            if let q {
                let userAns = secAns[q.number] ?? ""
                ScrollView {
                    VStack(alignment: .leading, spacing: 11) {
                        HStack {
                            Text("第 \(q.number) 题")
                                .font(.system(size: 12, weight: .bold, design: .monospaced))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3.5)
                                .background(EnglishPalette.ink)
                                .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                                .clipShape(Capsule())

                            Spacer()

                            if activeIndex > 0 {
                                Button("上一题") {
                                    mockSession.currentQuestionByDoc[doc.id] = questions[activeIndex - 1].number
                                }
                                .font(.system(size: 12, weight: .semibold))
                                .buttonStyle(.plain)
                            }
                            if activeIndex + 1 < questions.count {
                                Button("下一题 ›") {
                                    mockSession.currentQuestionByDoc[doc.id] = questions[activeIndex + 1].number
                                }
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                .buttonStyle(.plain)
                            } else if mockSession.activeDocIndex + 1 < mockSession.docs.count {
                                Button("下一节 ›") {
                                    mockSession.activeDocIndex += 1
                                }
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                .buttonStyle(.plain)
                            }
                        }

                        if let grp, !grp.conciseInstructionText.isEmpty {
                            Text(grp.conciseInstructionText)
                                .font(.system(size: 11.5))
                                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        }

                        Text(q.prompt)
                            .font(dataStore.englishFontStyle.font(size: 15.5, weight: .semibold))
                            .foregroundStyle(EnglishPalette.ink)

                        mockAnswerControls(doc: doc, group: grp, question: q, userAnswer: userAns)

                        if mockSession.isSubmitted {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("标准答案：\(q.acceptedAnswers.joined(separator: " / "))")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                Text(q.explanation)
                                    .font(.system(size: 13.5))
                                    .lineSpacing(4)
                                    .foregroundStyle(EnglishPalette.ink)
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .englishFlatCard(cornerRadius: 12, highlightBorder: true)
                        }
                    }
                    .padding(14)
                }
            }
        }
    }

    @ViewBuilder
    private func mockAnswerControls(doc: ArticleDocument, group: QuestionGroup?, question: QuestionItem, userAnswer: String) -> some View {
        let gType = group?.type ?? .singleChoice
        if group?.isYesNoNotGiven == true || gType == .tfng {
            let choices = (group?.isYesNoNotGiven == true) ? ["YES", "NO", "NOT GIVEN"] : ["TRUE", "FALSE", "NOT GIVEN"]
            HStack(spacing: 8) {
                ForEach(choices, id: \.self) { label in
                    let sel = AnswerEvaluator.normalize(userAnswer) == AnswerEvaluator.normalize(label)
                    Button {
                        guard !mockSession.isSubmitted else { return }
                        var m = mockSession.answersByDoc[doc.id] ?? [:]
                        m[question.number] = label
                        mockSession.answersByDoc[doc.id] = m
                    } label: {
                        Text(label)
                            .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(sel ? EnglishPalette.ink : EnglishPalette.subtleFill(for: colorScheme))
                            .foregroundStyle(sel ? EnglishPalette.invertedInk(for: colorScheme) : EnglishPalette.ink)
                            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        } else if gType == .gapFill {
            TextField(
                "输入填空答案...",
                text: Binding(
                    get: { mockSession.answersByDoc[doc.id]?[question.number] ?? "" },
                    set: { val in
                        var m = mockSession.answersByDoc[doc.id] ?? [:]
                        m[question.number] = val
                        mockSession.answersByDoc[doc.id] = m
                    }
                )
            )
            .textFieldStyle(.roundedBorder)
            .autocorrectionDisabled()
            .disabled(mockSession.isSubmitted)
        } else if gType == .subjective {
            TextField(
                "在此输入全真模考作文 / 译文作答内容...",
                text: Binding(
                    get: { mockSession.draftsByDoc[doc.id]?[question.number] ?? "" },
                    set: { val in
                        var m = mockSession.draftsByDoc[doc.id] ?? [:]
                        m[question.number] = val
                        mockSession.draftsByDoc[doc.id] = m
                    }
                ),
                axis: .vertical
            )
            .lineLimit(5...12)
            .font(.system(size: 14))
            .padding(10)
            .background(EnglishPalette.subtleFill(for: colorScheme))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .disabled(mockSession.isSubmitted)
        } else {
            let opts = question.options ?? group?.sharedOptions ?? []
            VStack(alignment: .leading, spacing: 6) {
                ForEach(opts) { opt in
                    let sel = AnswerEvaluator.normalize(userAnswer) == AnswerEvaluator.normalize(opt.key)
                    Button {
                        guard !mockSession.isSubmitted else { return }
                        var m = mockSession.answersByDoc[doc.id] ?? [:]
                        m[question.number] = opt.key
                        mockSession.answersByDoc[doc.id] = m
                    } label: {
                        HStack(alignment: .top, spacing: 8) {
                            Text(opt.key)
                                .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                                .frame(width: 20, alignment: .leading)
                            Text(opt.splitBilingualParts.english)
                                .font(dataStore.englishFontStyle.font(size: 14.5, weight: sel ? .semibold : .regular))
                                .multilineTextAlignment(.leading)
                            Spacer()
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 9)
                        .background(sel ? EnglishPalette.ink : EnglishPalette.subtleFill(for: colorScheme))
                        .foregroundStyle(sel ? EnglishPalette.invertedInk(for: colorScheme) : EnglishPalette.ink)
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    @ViewBuilder
    private func mockListeningAudioBar(audioFilename: String) -> some View {
        let ap = mockSession.audioPlayer
        HStack(spacing: 8) {
            if ap.isAvailable {
                Button {
                    EnglishHaptics.lightImpact()
                    ap.togglePlayPause()
                } label: {
                    Image(systemName: ap.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 12, weight: .bold))
                        .frame(width: 28, height: 28)
                        .background(EnglishPalette.ink)
                        .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)

                Slider(
                    value: Binding(
                        get: { min(ap.currentTime, max(0.1, ap.duration)) },
                        set: { ap.seek(to: $0) }
                    ),
                    in: 0...max(0.1, ap.duration)
                )
                .tint(EnglishPalette.logoBrown(for: colorScheme))

                Text("\(formatMMSS(Int(ap.currentTime)))/\(formatMMSS(Int(ap.duration)))")
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))

                Text("播完自动切下一节")
                    .font(.system(size: 10, weight: .bold))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3.5)
                    .background(EnglishPalette.logoBrownSoft(for: colorScheme))
                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                    .clipShape(Capsule())
            } else {
                Image(systemName: "waveform")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                Text("未检出本节音频 \(audioFilename)（支持外置 Audio 目录挂载）")
                    .font(.system(size: 11))
                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                Spacer()
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6.5)
        .background(EnglishPalette.surface)
        .overlay(alignment: .bottom) { Divider() }
    }

    @ViewBuilder
    private func mockListeningNoteAndOptionSheet(doc: ArticleDocument) -> some View {
        let secAns = mockSession.answersByDoc[doc.id] ?? [:]
        VStack(alignment: .leading, spacing: 10) {
            ForEach(doc.questionGroups) { grp in
                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        Text(grp.title)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(EnglishPalette.ink)
                        Spacer()
                        ForEach(grp.highlightedRuleBadges, id: \.self) { b in
                            Text(b)
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(EnglishPalette.logoBrownSoft(for: colorScheme))
                                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                .clipShape(RoundedRectangle(cornerRadius: 4))
                        }
                    }
                    if let noteLines = grp.noteSheetLines, !noteLines.isEmpty {
                        VStack(alignment: .leading, spacing: 5.5) {
                            ForEach(Array(noteLines.enumerated()), id: \.offset) { _, line in
                                Text(line)
                                    .font(dataStore.englishFontStyle.font(size: 14, weight: .regular))
                                    .foregroundStyle(EnglishPalette.ink)
                            }
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(EnglishPalette.subtleFill(for: colorScheme).opacity(0.65))
                        .clipShape(RoundedRectangle(cornerRadius: 9))
                    } else {
                        ForEach(grp.questions) { q in
                            let picked = secAns[q.number] ?? ""
                            VStack(alignment: .leading, spacing: 4) {
                                Button {
                                    mockSession.currentQuestionByDoc[doc.id] = q.number
                                } label: {
                                    Text("Q\(q.number). \(q.prompt)")
                                        .font(dataStore.englishFontStyle.font(size: 13.5, weight: .semibold))
                                        .foregroundStyle(EnglishPalette.ink)
                                        .multilineTextAlignment(.leading)
                                }
                                .buttonStyle(.plain)

                                if let opts = q.options, !opts.isEmpty {
                                    ForEach(opts) { opt in
                                        let sel = AnswerEvaluator.normalize(picked) == AnswerEvaluator.normalize(opt.key)
                                        Button {
                                            var m = mockSession.answersByDoc[doc.id] ?? [:]
                                            m[q.number] = opt.key
                                            mockSession.answersByDoc[doc.id] = m
                                            mockSession.currentQuestionByDoc[doc.id] = q.number
                                        } label: {
                                            HStack(spacing: 6) {
                                                Text(opt.key)
                                                    .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                                                Text(opt.splitBilingualParts.english)
                                                    .font(dataStore.englishFontStyle.font(size: 13, weight: sel ? .bold : .regular))
                                                    .multilineTextAlignment(.leading)
                                                Spacer()
                                            }
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 5)
                                            .background(sel ? EnglishPalette.ink : EnglishPalette.subtleFill(for: colorScheme))
                                            .foregroundStyle(sel ? EnglishPalette.invertedInk(for: colorScheme) : EnglishPalette.ink)
                                            .clipShape(RoundedRectangle(cornerRadius: 7))
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(12)
                .englishFlatCard(cornerRadius: 12)
            }
        }
    }

    private func formatMMSS(_ sec: Int) -> String {
        String(format: "%02d:%02d", sec / 60, sec % 60)
    }
}

struct MockGlobalAnswerSheetDrawer: View {
    var mockSession: MockExamSessionController
    @Environment(LibraryStore.self) private var library
    @Environment(EnglishDataStore.self) private var dataStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(Array(mockSession.docs.enumerated()), id: \.element.id) { idx, secDoc in
                        let secAns = mockSession.answersByDoc[secDoc.id] ?? [:]
                        let secDrafts = mockSession.draftsByDoc[secDoc.id] ?? [:]
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("\(secDoc.sectionBadge) · \(secDoc.sectionName)")
                                    .font(.system(size: 13.5, weight: .bold))
                                    .foregroundStyle(EnglishPalette.ink)
                                Spacer()
                                let done = secDoc.allQuestions.filter {
                                    !(secAns[$0.number] ?? "").isEmpty || !(secDrafts[$0.number] ?? "").isEmpty
                                }.count
                                Text("已答 \(done)/\(secDoc.allQuestions.count)")
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                            }
                            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 6), spacing: 6) {
                                ForEach(secDoc.allQuestions) { q in
                                    let ans = (secAns[q.number] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                                    let dr = (secDrafts[q.number] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                                    let answered = !ans.isEmpty || !dr.isEmpty
                                    Button {
                                        mockSession.activeDocIndex = idx
                                        mockSession.currentQuestionByDoc[secDoc.id] = q.number
                                        mockSession.prepareAudioForActiveSection(autoPlayIfListening: false)
                                        dismiss()
                                    } label: {
                                        VStack(spacing: 1) {
                                            Text("\(q.number)")
                                                .font(.system(size: 12, weight: .bold, design: .monospaced))
                                            Text(answered ? (ans.isEmpty ? "已写" : String(ans.prefix(3))) : "未答")
                                                .font(.system(size: 9.5))
                                                .opacity(answered ? 0.9 : 0.55)
                                        }
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 6)
                                        .background(answered ? EnglishPalette.ink : EnglishPalette.subtleFill(for: colorScheme))
                                        .foregroundStyle(answered ? EnglishPalette.invertedInk(for: colorScheme) : EnglishPalette.ink)
                                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .padding(12)
                        .englishFlatCard(cornerRadius: 13)
                    }

                    if !mockSession.isSubmitted {
                        Button {
                            dismiss()
                            mockSession.submitAll(dataStore: dataStore, library: library)
                        } label: {
                            Text("核对无误 · 立即交卷出分")
                                .font(.system(size: 14, weight: .bold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(EnglishPalette.ink)
                                .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                                .clipShape(Capsule())
                        }
                        .buttonStyle(EnglishPressButtonStyle())
                    }
                }
                .padding(16)
            }
            .background(EnglishPalette.canvas)
            .navigationTitle("整卷答题卡总览")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("继续作答") { dismiss() }
                }
            }
        }
    }
}

struct MockExamScoreReportSheet: View {
    var mockSession: MockExamSessionController
    var onCloseAll: () -> Void

    @Environment(LibraryStore.self) private var library
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let hero = mockSession.headlineScoreSummary(library: library)
        let rows = mockSession.sectionBreakdowns(library: library)

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(mockSession.title)
                                .font(.system(size: 13.5, weight: .bold))
                                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                            Spacer()
                            Text(hero.badge)
                                .font(.system(size: 11.5, weight: .bold))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 3.5)
                                .background(EnglishPalette.logoBrownSoft(for: colorScheme))
                                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                .clipShape(Capsule())
                        }
                        Text(hero.headline)
                            .font(.system(size: 36, weight: .bold, design: .serif))
                            .monospacedDigit()
                            .foregroundStyle(EnglishPalette.ink)
                        Text("总耗时 \(mockSession.totalElapsedSeconds / 60) 分 \(mockSession.totalElapsedSeconds % 60) 秒 · 各节成绩已自动计入学习档案与错题本")
                            .font(.system(size: 12))
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .englishFlatCard(cornerRadius: 16, highlightBorder: true)

                    VStack(alignment: .leading, spacing: 9) {
                        Text("分题型正确率与耗时诊断")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(EnglishPalette.ink)

                        ForEach(rows) { row in
                            HStack(spacing: 10) {
                                Text(row.sectionBadge)
                                    .font(.system(size: 12, weight: .bold, design: .serif))
                                    .frame(width: 28, height: 28)
                                    .background(EnglishPalette.subtleFill(for: colorScheme))
                                    .clipShape(Circle())
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(row.sectionName)
                                        .font(.system(size: 13.5, weight: .bold))
                                        .foregroundStyle(EnglishPalette.ink)
                                    Text("耗时 \(row.elapsedSeconds / 60)m \(row.elapsedSeconds % 60)s · 折算 \(String(format: "%.1f", row.earnedScaled))/\(String(format: "%.1f", row.maxScaled))")
                                        .font(.system(size: 11.5))
                                        .monospacedDigit()
                                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                }
                                Spacer()
                                Text("\(row.correct)/\(row.total)")
                                    .font(.system(size: 13.5, weight: .bold, design: .monospaced))
                                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                            }
                            .padding(11)
                            .englishFlatCard(cornerRadius: 12)
                        }
                    }

                    HStack(spacing: 10) {
                        Button {
                            dismiss()
                        } label: {
                            Text("留在试卷看双语解析")
                                .font(.system(size: 13.5, weight: .bold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(EnglishPalette.subtleFill(for: colorScheme))
                                .foregroundStyle(EnglishPalette.ink)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)

                        Button {
                            dismiss()
                            onCloseAll()
                        } label: {
                            Text("完成并返回题库")
                                .font(.system(size: 13.5, weight: .bold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(EnglishPalette.ink)
                                .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                                .clipShape(Capsule())
                        }
                        .buttonStyle(EnglishPressButtonStyle())
                    }
                }
                .padding(16)
            }
            .background(EnglishPalette.canvas)
            .navigationTitle("全真模考成绩单")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
        }
    }
}

// MARK: - 2. Random 15-Question Wrong-Pool Retake Drill (2 Consecutive Correct Retries Auto-Archive!)

struct WrongQuestionDrillSheetView: View {
    var drill: WrongQuestionDrillController
    var onClose: () -> Void

    @Environment(EnglishDataStore.self) private var dataStore
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if drill.isFinished {
                    VStack(spacing: 16) {
                        Spacer()
                        Image(systemName: "checkmark.seal.fill")
                            .font(.system(size: 44))
                            .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                        Text("本轮错题抽查完成")
                            .font(.title3.weight(.bold))
                            .foregroundStyle(EnglishPalette.ink)
                        Text("答对 \(drill.correctCount) / \(drill.items.count) 题 · 本轮连续两次做对自动归档移出 \(drill.archivedInThisSession.count) 题")
                            .font(.subheadline)
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 24)
                        Button("完成返回", action: onClose)
                            .font(.subheadline.weight(.bold))
                            .padding(.horizontal, 30)
                            .padding(.vertical, 12)
                            .background(EnglishPalette.ink)
                            .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                            .clipShape(Capsule())
                            .buttonStyle(.plain)
                        Spacer()
                    }
                } else if let item = drill.currentItem {
                    let picked = drill.selections[item.key] ?? ""
                    let revealed = drill.revealedKeys.contains(item.key)
                    let opts = item.question.options ?? item.group.sharedOptions ?? []
                    let streak = dataStore.wrongQuestionStreaks[item.key] ?? 0

                    ScrollView {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Text("\(drill.currentIndex + 1) / \(drill.items.count)")
                                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3.5)
                                    .background(EnglishPalette.ink)
                                    .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                                    .clipShape(Capsule())

                                Text("\(String(item.document.year)) \(item.document.sourceType.badgeTitle) · \(item.document.sectionName)")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                    .lineLimit(1)

                                Spacer()

                                Text("连对进度 \(min(2, streak))/2")
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                            }

                            Text(item.question.prompt)
                                .font(dataStore.englishFontStyle.font(size: 16, weight: .semibold))
                                .lineSpacing(3.5)
                                .foregroundStyle(EnglishPalette.ink)

                            if item.group.isYesNoNotGiven || item.group.type == .tfng {
                                let labels = item.group.isYesNoNotGiven ? ["YES", "NO", "NOT GIVEN"] : ["TRUE", "FALSE", "NOT GIVEN"]
                                HStack(spacing: 8) {
                                    ForEach(labels, id: \.self) { lb in
                                        drillChoiceButton(item: item, key: lb, text: lb, picked: picked, revealed: revealed)
                                    }
                                }
                            } else if item.group.type == .gapFill {
                                HStack(spacing: 8) {
                                    TextField(
                                        "输入正确答案...",
                                        text: Binding(
                                            get: { drill.selections[item.key] ?? "" },
                                            set: { drill.selections[item.key] = $0 }
                                        )
                                    )
                                    .textFieldStyle(.roundedBorder)
                                    .autocorrectionDisabled()
                                    .disabled(revealed)

                                    if !revealed {
                                        Button("核对") {
                                            submitDrillAnswer(item: item, answer: drill.selections[item.key] ?? "")
                                        }
                                        .font(.system(size: 13, weight: .bold))
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 8)
                                        .background(EnglishPalette.ink)
                                        .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                                        .clipShape(Capsule())
                                        .buttonStyle(.plain)
                                    }
                                }
                            } else {
                                VStack(alignment: .leading, spacing: 7) {
                                    ForEach(opts) { opt in
                                        drillChoiceButton(
                                            item: item,
                                            key: opt.key,
                                            text: "\(opt.key)  \(opt.splitBilingualParts.english)",
                                            picked: picked,
                                            revealed: revealed
                                        )
                                    }
                                }
                            }

                            if revealed {
                                VStack(alignment: .leading, spacing: 8) {
                                    if drill.archivedInThisSession.contains(item.key) {
                                        Label("已连续 2 次做对，自动移出高频错题池", systemImage: "sparkles")
                                            .font(.system(size: 12.5, weight: .bold))
                                            .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                    }
                                    Text("标准答案：\(item.question.acceptedAnswers.joined(separator: " / "))（上次错选：\(item.lastUserAnswer)）")
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundStyle(EnglishPalette.ink)
                                    Text(item.question.explanation)
                                        .font(.system(size: 13.5))
                                        .lineSpacing(4)
                                        .foregroundStyle(EnglishPalette.ink.opacity(0.9))

                                    Button {
                                        withAnimation(.easeOut(duration: 0.16)) {
                                            drill.currentIndex += 1
                                        }
                                    } label: {
                                        Text(drill.currentIndex + 1 < drill.items.count ? "下一道错题 ›" : "查看本轮小结")
                                            .font(.system(size: 14, weight: .bold))
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 11)
                                            .background(EnglishPalette.ink)
                                            .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                                            .clipShape(Capsule())
                                    }
                                    .buttonStyle(EnglishPressButtonStyle())
                                }
                                .padding(13)
                                .englishFlatCard(cornerRadius: 13, highlightBorder: true)
                            }
                        }
                        .padding(16)
                    }
                }
            }
            .background(EnglishPalette.canvas)
            .navigationTitle(drill.title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("退出", action: onClose)
                }
            }
        }
    }

    private func drillChoiceButton(
        item: AggregatedExamQuestionItem,
        key: String,
        text: String,
        picked: String,
        revealed: Bool
    ) -> some View {
        let isSel = AnswerEvaluator.normalize(picked) == AnswerEvaluator.normalize(key)
        let isAcc = item.question.acceptedAnswers.contains { AnswerEvaluator.normalize($0) == AnswerEvaluator.normalize(key) }

        return Button {
            guard !revealed else { return }
            submitDrillAnswer(item: item, answer: key)
        } label: {
            HStack {
                Text(text)
                    .font(dataStore.englishFontStyle.font(size: 14, weight: (revealed && isAcc) ? .bold : .regular))
                    .multilineTextAlignment(.leading)
                Spacer()
                if revealed {
                    if isAcc {
                        Image(systemName: "checkmark.circle.fill")
                    } else if isSel {
                        Image(systemName: "xmark.circle.fill")
                    }
                }
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 10)
            .background(
                revealed && isAcc
                    ? EnglishPalette.ink
                    : (revealed && isSel ? EnglishPalette.logoBrownSoft(for: colorScheme) : EnglishPalette.subtleFill(for: colorScheme))
            )
            .foregroundStyle(
                revealed && isAcc
                    ? EnglishPalette.invertedInk(for: colorScheme)
                    : (revealed && isSel ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.ink)
            )
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func submitDrillAnswer(item: AggregatedExamQuestionItem, answer: String) {
        let trimmed = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        drill.selections[item.key] = trimmed
        drill.revealedKeys.insert(item.key)
        let ok = AnswerEvaluator.isCorrect(userAnswer: trimmed, acceptedAnswers: item.question.acceptedAnswers)
        if ok { EnglishHaptics.successNotification() } else { EnglishHaptics.warningNotification() }
        let archived = dataStore.recordWrongQuestionRetry(questionKey: item.key, isCorrect: ok)
        if archived {
            drill.archivedInThisSession.insert(item.key)
        }
    }
}
