import SwiftUI
import Combine

// MARK: - Isolated 1Hz Countdown Pill for Full-Mock Exam Room

struct MockCountdownPillView: View {
    let clock: ExamClockState
    let isSubmitted: Bool

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let isUrgent = clock.remainingSeconds < 300 && !isSubmitted
        HStack(spacing: 4) {
            Image(systemName: isSubmitted ? "checkmark.seal.fill" : "timer")
                .font(.system(size: 11.5, weight: .bold))
            Text(formatMMSS(clock.remainingSeconds))
                .font(.system(size: 12.5, weight: .bold, design: .monospaced))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5.5)
        .background(isUrgent ? EnglishPalette.logoBrownSoft(for: colorScheme) : EnglishPalette.subtleFill(for: colorScheme))
        .foregroundStyle(isUrgent ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.ink)
        .clipShape(Capsule())
    }

    private func formatMMSS(_ sec: Int) -> String {
        String(format: "%02d:%02d", sec / 60, sec % 60)
    }
}

// MARK: - 1. Full-Mock Timed Exam Workspace (Reuses Shared ExamWorkspaceSplitBodyView Core!)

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
        let secSession = mockSession.sectionSession(for: doc, useSerif: dataStore.preferSerifPassageFont)
        let hasNextSection = mockSession.activeDocIndex + 1 < mockSession.docs.count

        VStack(spacing: 0) {
            // Top Exam Room Header Bar
            HStack(spacing: 10) {
                Button {
                    mockSession.stopAllAudio()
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

                MockCountdownPillView(clock: mockSession.clock, isSubmitted: mockSession.isSubmitted)

                if mockSession.isSubmitted {
                    Button {
                        withAnimation(EnglishMotion.micro) {
                            secSession.translationMode = secSession.translationMode.nextMode
                        }
                    } label: {
                        Text(secSession.translationMode.shortLabel)
                            .font(.system(size: 11.5, weight: .bold))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5.5)
                            .background(secSession.translationMode == .visible ? EnglishPalette.logoBrownSoft(for: colorScheme) : EnglishPalette.subtleFill(for: colorScheme))
                            .foregroundStyle(secSession.translationMode == .visible ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.ink)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)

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
                        let doneCnt = mockSession.answeredCount(for: secDoc)

                        Button {
                            mockSession.switchSection(to: idx, autoPlayIfListening: false, useSerif: dataStore.preferSerifPassageFont)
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

            // Shared Core Workspace (Locked Aids Before Submit, Full Word Lookup & Paraphrase Analysis Unlocked After Submit!)
            ExamWorkspaceSplitBodyView(
                document: doc,
                session: secSession,
                policy: .fullMockExam,
                onAdvanceToNextMockSection: hasNextSection ? {
                    mockSession.switchSection(
                        to: mockSession.activeDocIndex + 1,
                        autoPlayIfListening: false,
                        useSerif: dataStore.preferSerifPassageFont
                    )
                } : nil
            )
            .id(doc.id)
        }
        .background(EnglishPalette.canvas)
        .onAppear {
            let layoutKey = doc.sectionLayoutKey
            secSession.leftSplitRatio = CGFloat(dataStore.splitRatio(forKey: "wide_\(layoutKey)", defaultValue: 0.52))
            secSession.mobileDockRatio = CGFloat(dataStore.splitRatio(forKey: "mobile_\(layoutKey)", defaultValue: 0.50))
            mockSession.prepareAudioForActiveSection(autoPlayIfListening: false, useSerif: dataStore.preferSerifPassageFont)
        }
        .onDisappear {
            mockSession.stopAllAudio()
        }
        .onReceive(ticker) { _ in
            mockSession.tickOneSecond(useSerif: dataStore.preferSerifPassageFont)
            if mockSession.clock.remainingSeconds == 0 && !mockSession.isSubmitted {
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
                LazyVStack(alignment: .leading, spacing: 13) {
                    ForEach(Array(mockSession.docs.enumerated()), id: \.element.id) { idx, secDoc in
                        let secSess = mockSession.sectionSession(for: secDoc, useSerif: dataStore.preferSerifPassageFont)
                        let done = mockSession.answeredCount(for: secDoc)

                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("\(secDoc.sectionBadge) · \(secDoc.sectionName)")
                                    .font(.system(size: 13.5, weight: .bold))
                                    .foregroundStyle(EnglishPalette.ink)
                                Spacer()
                                EnglishPlainMetaText(text: "已答 \(done)/\(secDoc.allQuestions.count)", highlight: done > 0)
                            }
                            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 6), spacing: 6) {
                                ForEach(secDoc.allQuestions) { q in
                                    let ans = (secSess.userAnswers[q.number] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                                    let dr = (secSess.subjectiveDrafts[q.number] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                                    let answered = !ans.isEmpty || !dr.isEmpty
                                    let corr = mockSession.isSubmitted && answered && AnswerEvaluator.isCorrect(userAnswer: ans, acceptedAnswers: q.acceptedAnswers)

                                    ExamQuestionStatusPill(
                                        number: q.number,
                                        answerPreview: ans.isEmpty ? "已写" : ans,
                                        isAnswered: answered,
                                        isCurrent: idx == mockSession.activeDocIndex && secSess.currentQuestionNumber == q.number,
                                        isFlagged: secSess.flaggedQuestions.contains(q.number),
                                        showAnalysisResult: mockSession.isSubmitted,
                                        isCorrect: corr,
                                        compactGridCell: true
                                    ) {
                                        mockSession.switchSection(to: idx, autoPlayIfListening: false, useSerif: dataStore.preferSerifPassageFont)
                                        secSess.selectQuestion(q.number, in: secDoc, forceScroll: true, lockBeforeSubmit: !mockSession.isSubmitted)
                                        dismiss()
                                    }
                                }
                            }
                        }
                        .padding(12)
                        .englishFlatCard(cornerRadius: EnglishRadius.md)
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
                            EnglishPlainMetaText(text: hero.badge, highlight: true)
                        }
                        Text(hero.headline)
                            .font(.system(size: 36, weight: .bold, design: .serif))
                            .monospacedDigit()
                            .foregroundStyle(EnglishPalette.ink)
                        Text("总耗时 \(mockSession.clock.elapsedSeconds / 60) 分 \(mockSession.clock.elapsedSeconds % 60) 秒 · 留卷可享完整点词查词与双语同义替换精析")
                            .font(.system(size: 12))
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .englishFlatCard(cornerRadius: EnglishRadius.lg, highlightBorder: true)

                    VStack(alignment: .leading, spacing: 9) {
                        Text("分题型正确率与耗时诊断")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(EnglishPalette.ink)

                        ForEach(rows) { row in
                            HStack(spacing: 10) {
                                Text(row.sectionBadge)
                                    .font(.system(size: 12, weight: .bold, design: .serif))
                                    .frame(width: 28, height: 28)
                                    .englishInnerSurface(cornerRadius: 14)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(row.sectionName)
                                        .font(.system(size: 13.5, weight: .bold))
                                        .foregroundStyle(EnglishPalette.ink)
                                    EnglishPlainMetaText(
                                        text: "耗时 \(row.elapsedSeconds / 60)m \(row.elapsedSeconds % 60)s · 折算 \(String(format: "%.1f", row.earnedScaled))/\(String(format: "%.1f", row.maxScaled))"
                                    )
                                }
                                Spacer()
                                EnglishPlainMetaText(text: "\(row.correct)/\(row.total)", highlight: true)
                            }
                            .padding(11)
                            .englishFlatCard(cornerRadius: EnglishRadius.md)
                        }
                    }

                    HStack(spacing: 10) {
                        Button {
                            dismiss()
                        } label: {
                            Text("留在试卷看双语精析")
                                .font(.system(size: 13.5, weight: .bold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .englishInnerSurface(cornerRadius: EnglishRadius.lg)
                                .foregroundStyle(EnglishPalette.ink)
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
                        Text("答对 \(drill.correctCount) / \(drill.items.count) 题 · 本轮连对两次自动归档 \(drill.archivedInThisSession.count) 题")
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
                                Text("\(drill.currentIndex + 1)/\(drill.items.count)")
                                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(EnglishPalette.ink)
                                    .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                                    .clipShape(RoundedRectangle(cornerRadius: EnglishRadius.xs))

                                EnglishPlainMetaText(
                                    text: "\(String(item.document.year)) \(item.document.sourceType.badgeTitle) · \(item.document.sectionName)",
                                    highlight: true
                                )
                                .lineLimit(1)

                                Spacer()

                                EnglishPlainMetaText(text: "连对 \(min(2, streak))/2")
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
                                        withAnimation(EnglishMotion.snappy) {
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
                                .englishFlatCard(cornerRadius: EnglishRadius.md, highlightBorder: true)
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
            .clipShape(RoundedRectangle(cornerRadius: EnglishRadius.sm, style: .continuous))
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
