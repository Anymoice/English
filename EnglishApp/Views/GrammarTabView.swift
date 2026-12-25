import SwiftUI

struct GrammarTabView: View {
    @Environment(LibraryStore.self) private var library
    @Environment(EnglishDataStore.self) private var dataStore
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        @Bindable var bindableLibrary = library
        let visibleCategories = library.filteredGrammarCategories(bookmarkedIds: dataStore.bookmarkedGrammarTopicIds)
        let drillStats = library.grammarDrillStats(records: dataStore.grammarQuizRecords)

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 15) {
                    compactTopControlBlock(bindableLibrary: bindableLibrary)

                    mockDrillDashboardCard(stats: drillStats)

                    if visibleCategories.isEmpty {
                        Text("无匹配章节，请尝试更换搜索词或分篇")
                            .font(.subheadline)
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 40)
                            .englishFlatCard(cornerRadius: 14)
                    } else {
                        ForEach(visibleCategories) { category in
                            minimalModuleGroupCard(category)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 92)
            }
            .background(EnglishPalette.canvas)
            .navigationTitle("语法")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    HStack(spacing: 12) {
                        Text("已学 \(dataStore.masteredGrammarTopicIds.count)/\(library.allGrammarTopicsCount)")
                            .font(.caption.monospacedDigit().weight(.semibold))
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))

                        Button {
                            library.showBookmarkedGrammarOnly.toggle()
                        } label: {
                            Image(systemName: library.showBookmarkedGrammarOnly ? "bookmark.fill" : "bookmark")
                                .foregroundStyle(library.showBookmarkedGrammarOnly ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.ink)
                        }
                    }
                }
            }
        }
        #if os(iOS)
        .fullScreenCover(item: $bindableLibrary.activeGrammarDrillSession) { drillSession in
            GrammarMockDrillSessionView(session: drillSession) {
                library.activeGrammarDrillSession = nil
            }
        }
        #else
        .sheet(item: $bindableLibrary.activeGrammarDrillSession) { drillSession in
            GrammarMockDrillSessionView(session: drillSession) {
                library.activeGrammarDrillSession = nil
            }
            .frame(minWidth: 720, minHeight: 580)
        }
        #endif
    }

    // MARK: - 180-Question Grammar Mock Training Banner Card
    private func mockDrillDashboardCard(
        stats: (answered: Int, correct: Int, wrongEntries: [GrammarDrillEntry], total: Int)
    ) -> some View {
        let accuracyText = stats.answered > 0
            ? "\(Int((Double(stats.correct) / Double(stats.answered) * 100).rounded()))%"
            : "--"

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("语法模拟题库特训")
                    .font(.system(size: 15.5, weight: .bold))
                    .foregroundStyle(EnglishPalette.ink)
                Spacer()
                Text("已刷 \(stats.answered)/\(stats.total) 题 · 正确率 \(accuracyText)")
                    .font(.system(size: 12, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
            }

            HStack(spacing: 10) {
                Button {
                    EnglishHaptics.lightImpact()
                    library.startRandomGrammarMockSession(count: 15, records: dataStore.grammarQuizRecords)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "bolt.fill")
                            .font(.system(size: 12))
                        Text("随机 15 题特训")
                            .font(.system(size: 13.5, weight: .bold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10.5)
                    .background(EnglishPalette.ink)
                    .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                    .clipShape(Capsule())
                }
                .buttonStyle(EnglishPressButtonStyle())

                Button {
                    EnglishHaptics.lightImpact()
                    library.startWrongGrammarReviewSession(records: dataStore.grammarQuizRecords)
                } label: {
                    Text("错题复盘 (\(stats.wrongEntries.count))")
                        .font(.system(size: 13.5, weight: .semibold))
                        .monospacedDigit()
                        .padding(.horizontal, 15)
                        .padding(.vertical, 10.5)
                        .background(stats.wrongEntries.isEmpty ? EnglishPalette.subtleFill(for: colorScheme) : EnglishPalette.logoBrownSoft(for: colorScheme))
                        .foregroundStyle(stats.wrongEntries.isEmpty ? EnglishPalette.mutedInk(for: colorScheme) : EnglishPalette.logoBrown(for: colorScheme))
                        .clipShape(Capsule())
                }
                .buttonStyle(EnglishPressButtonStyle())
                .disabled(stats.wrongEntries.isEmpty)
            }
        }
        .padding(15)
        .englishFlatCard(cornerRadius: 15)
    }

    private func compactTopControlBlock(@Bindable bindableLibrary: LibraryStore) -> some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 13.5))
                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                TextField("搜索 36 讲语法与 180 道模拟题考点...", text: $bindableLibrary.grammarSearchText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 14))
                if !library.grammarSearchText.isEmpty {
                    Button {
                        library.grammarSearchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 14))
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 9)
            .englishFlatCard(cornerRadius: 11)

            HStack(spacing: 6) {
                ForEach(library.allGrammarParts, id: \.self) { partName in
                    let selected = library.selectedGrammarPart == partName
                    Button {
                        withAnimation(.easeOut(duration: 0.15)) {
                            library.selectedGrammarPart = partName
                        }
                    } label: {
                        Text(partName == "特殊句式与实战" ? "从句与长难句" : partName)
                            .font(.system(size: 13, weight: selected ? .bold : .medium))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 7)
                            .background(selected ? EnglishPalette.ink : EnglishPalette.surface)
                            .foregroundStyle(selected ? EnglishPalette.invertedInk(for: colorScheme) : EnglishPalette.mutedInk(for: colorScheme))
                            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .strokeBorder(selected ? Color.clear : EnglishPalette.border(for: colorScheme), lineWidth: 0.5)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func minimalModuleGroupCard(_ category: GrammarCategory) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(category.title)
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                Spacer()
                Text(category.part)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
            }
            .padding(.horizontal, 4)

            VStack(spacing: 0) {
                ForEach(Array(category.topics.enumerated()), id: \.element.id) { index, topic in
                    NavigationLink {
                        GrammarTopicDetailView(categoryTitle: category.title, topic: topic)
                    } label: {
                        minimalChapterRow(topic: topic)
                    }
                    .buttonStyle(.plain)

                    if index < category.topics.count - 1 {
                        Divider()
                            .padding(.leading, 50)
                    }
                }
            }
            .englishFlatCard(cornerRadius: 14)
        }
    }

    private func minimalChapterRow(topic: GrammarTopic) -> some View {
        let isMastered = dataStore.masteredGrammarTopicIds.contains(topic.id)
        let isSaved = dataStore.bookmarkedGrammarTopicIds.contains(topic.id)
        let quizzes = topic.allQuizzes
        let doneQuizCount = quizzes.enumerated().filter { idx, q in
            dataStore.grammarQuizRecords[q.resolvedId(topicId: topic.id, index: idx)] != nil
        }.count

        return HStack(spacing: 10) {
            Text(topic.code)
                .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                .frame(width: 34, alignment: .leading)

            Text(topic.title)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(EnglishPalette.ink)
                .lineLimit(1)
                .multilineTextAlignment(.leading)

            Spacer(minLength: 4)

            if doneQuizCount > 0 {
                Text("\(doneQuizCount)/\(quizzes.count)题")
                    .font(.system(size: 11, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(doneQuizCount == quizzes.count ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.mutedInk(for: colorScheme))
            }

            if isSaved {
                Circle()
                    .fill(EnglishPalette.logoBrown(for: colorScheme))
                    .frame(width: 6, height: 6)
            }

            if isMastered {
                Image(systemName: "checkmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
            }

            Image(systemName: "chevron.right")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme).opacity(0.6))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12.5)
        .contentShape(Rectangle())
    }
}

// MARK: - Masterclass Detailed Chapter View + 5-Question Graded Mock Drill Bank

struct GrammarTopicDetailView: View {
    let categoryTitle: String
    let topic: GrammarTopic

    @Environment(EnglishDataStore.self) private var dataStore
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let isMastered = dataStore.masteredGrammarTopicIds.contains(topic.id)
        let isSaved = dataStore.bookmarkedGrammarTopicIds.contains(topic.id)
        let quizzes = topic.allQuizzes

        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // SECTION 1: Hero Title, Core Logic, Deep Dive & Formula
                VStack(alignment: .leading, spacing: 15) {
                    Text("CHAPTER \(topic.code)  ·  \(topic.levelTag)")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))

                    Text(topic.title)
                        .font(.system(size: 23, weight: .bold))
                        .lineSpacing(3)
                        .foregroundStyle(EnglishPalette.ink)

                    Divider()

                    chapterSectionTitle("一、核心本质与底层原理")

                    Text(topic.coreLogic)
                        .font(.system(size: 16, weight: .regular))
                        .lineSpacing(6)
                        .foregroundStyle(EnglishPalette.ink)

                    if let deep = topic.deepDive, !deep.isEmpty {
                        VStack(alignment: .leading, spacing: 7) {
                            Text("命题逻辑与深度剖析")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                            Text(deep)
                                .font(.system(size: 14.5))
                                .lineSpacing(5)
                                .foregroundStyle(EnglishPalette.ink.opacity(0.9))
                        }
                        .padding(13)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(EnglishPalette.subtleFill(for: colorScheme))
                        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                    }

                    if let strategy = topic.longSentenceStrategy, !strategy.isEmpty {
                        VStack(alignment: .leading, spacing: 7) {
                            HStack(spacing: 5) {
                                Image(systemName: "scope")
                                    .font(.system(size: 12, weight: .bold))
                                Text("考场长难句拆解与破题实战")
                                    .font(.system(size: 13, weight: .bold))
                            }
                            .foregroundStyle(EnglishPalette.ink)

                            Text(strategy)
                                .font(.system(size: 14.5))
                                .lineSpacing(5)
                                .foregroundStyle(EnglishPalette.ink.opacity(0.9))
                        }
                        .padding(13)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(EnglishPalette.subtleFill(for: colorScheme))
                        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                    }

                    VStack(alignment: .leading, spacing: 5) {
                        Text("标准句法结构公式")
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        Text(topic.formula)
                            .font(.system(size: 13.5, weight: .semibold, design: .monospaced))
                            .lineSpacing(4)
                            .foregroundStyle(EnglishPalette.ink)
                    }
                    .padding(13)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(EnglishPalette.logoBrownSoft(for: colorScheme))
                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                }
                .padding(18)
                .englishFlatCard(cornerRadius: 16)

                // SECTION 2: Structured Comparison Matrix
                if let table = topic.comparisonTable, !table.headers.isEmpty {
                    comparisonTableCard(table)
                }

                // SECTION 3: Granular Sub-Rules & Edge Cases
                VStack(alignment: .leading, spacing: 14) {
                    chapterSectionTitle("三、细分语法规则与高频特例")

                    ForEach(Array(topic.details.enumerated()), id: \.offset) { index, item in
                        HStack(alignment: .top, spacing: 10) {
                            Text(String(format: "%02d", index + 1))
                                .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                .padding(.top, 2)

                            Text(item)
                                .font(.system(size: 15))
                                .lineSpacing(5)
                                .foregroundStyle(EnglishPalette.ink)
                        }
                        if index < topic.details.count - 1 {
                            Divider()
                        }
                    }
                }
                .padding(18)
                .englishFlatCard(cornerRadius: 16)

                // SECTION 4: Error Diagnostics
                if !topic.mistakes.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        chapterSectionTitle("四、典型病句诊断与规范修正")

                        ForEach(Array(topic.mistakes.enumerated()), id: \.offset) { idx, pair in
                            VStack(alignment: .leading, spacing: 8) {
                                HStack(alignment: .top, spacing: 8) {
                                    Text("✗ 误用")
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                    Text(pair.wrong)
                                        .font(dataStore.englishFontStyle.font(size: 14.5, weight: .regular))
                                        .strikethrough(true, color: EnglishPalette.logoBrown(for: colorScheme).opacity(0.75))
                                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                }

                                HStack(alignment: .top, spacing: 8) {
                                    Text("✓ 规范")
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundStyle(EnglishPalette.ink)
                                    Text(pair.right)
                                        .font(dataStore.englishFontStyle.font(size: 15.5, weight: .semibold))
                                        .lineSpacing(3)
                                        .foregroundStyle(EnglishPalette.ink)
                                }

                                Text("解析：\(pair.reason)")
                                    .font(.system(size: 13))
                                    .lineSpacing(3.5)
                                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                            }
                            if idx < topic.mistakes.count - 1 {
                                Divider()
                            }
                        }
                    }
                    .padding(18)
                    .englishFlatCard(cornerRadius: 16)
                }

                // SECTION 5: Parsed Bilingual Exam Sentences
                VStack(alignment: .leading, spacing: 14) {
                    chapterSectionTitle("五、真题级双语例句与结构精拆")

                    ForEach(Array(topic.examples.enumerated()), id: \.offset) { idx, ex in
                        VStack(alignment: .leading, spacing: 7) {
                            Text(ex.en)
                                .font(dataStore.englishFontStyle.font(size: 17, weight: .medium))
                                .lineSpacing(4.5)
                                .foregroundStyle(EnglishPalette.ink)

                            Text(ex.zh)
                                .font(.system(size: 14))
                                .lineSpacing(3.5)
                                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))

                            if let note = ex.structureNote, !note.isEmpty {
                                Text("结构拆解：\(note)")
                                    .font(.system(size: 12.5))
                                    .lineSpacing(3.5)
                                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                            }
                        }
                        if idx < topic.examples.count - 1 {
                            Divider()
                        }
                    }
                }
                .padding(18)
                .englishFlatCard(cornerRadius: 16)

                // SECTION 6: Takeaway Tip
                HStack(alignment: .top, spacing: 12) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(EnglishPalette.logoBrown(for: colorScheme))
                        .frame(width: 3.5)

                    VStack(alignment: .leading, spacing: 5) {
                        Text("考场秒杀锦囊")
                            .font(.system(size: 12.5, weight: .bold))
                            .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                        Text(topic.examTip)
                            .font(.system(size: 15, weight: .medium))
                            .lineSpacing(4)
                            .foregroundStyle(EnglishPalette.ink)
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .englishFlatCard(cornerRadius: 16)

                // SECTION 7: Multi-Question Graded Mock Drill Bank (5 Questions per Chapter)
                if !quizzes.isEmpty {
                    multiQuestionDrillSection(quizzes: quizzes)
                }

                // Bottom Bookmark & Master Buttons
                HStack(spacing: 12) {
                    Button {
                        dataStore.toggleGrammarBookmarked(topic.id)
                    } label: {
                        Label(isSaved ? "已收藏本讲" : "收藏重点", systemImage: isSaved ? "bookmark.fill" : "bookmark")
                            .font(.system(size: 14.5, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12.5)
                            .background(isSaved ? EnglishPalette.logoBrownSoft(for: colorScheme) : EnglishPalette.surface)
                            .foregroundStyle(isSaved ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.ink)
                            .clipShape(Capsule())
                            .overlay(
                                Capsule()
                                    .strokeBorder(EnglishPalette.border(for: colorScheme), lineWidth: 0.6)
                            )
                    }
                    .buttonStyle(EnglishPressButtonStyle())

                    Button {
                        dataStore.toggleGrammarMastered(topic.id)
                    } label: {
                        Label(isMastered ? "已掌握本讲" : "标记已学完", systemImage: isMastered ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 14.5, weight: .bold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12.5)
                            .background(EnglishPalette.ink)
                            .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(EnglishPressButtonStyle())
                }
            }
            .padding(16)
            .padding(.bottom, 76)
        }
        .background(EnglishPalette.canvas)
        .navigationTitle(topic.code + " 语法详讲")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    private func multiQuestionDrillSection(quizzes: [GrammarQuizItem]) -> some View {
        let quizIds = quizzes.enumerated().map { $1.resolvedId(topicId: topic.id, index: $0) }
        let answeredCount = quizIds.filter { dataStore.grammarQuizRecords[$0] != nil }.count
        let correctCount = quizzes.enumerated().filter { idx, q in
            let qid = q.resolvedId(topicId: topic.id, index: idx)
            return dataStore.grammarQuizRecords[qid] == q.answerIndex
        }.count

        return VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center) {
                chapterSectionTitle("六、本讲分层模拟训练（\(quizzes.count) 题）")
                Spacer()
                if answeredCount > 0 {
                    Text("答对 \(correctCount)/\(answeredCount)")
                        .font(.system(size: 12, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))

                    Button {
                        dataStore.clearGrammarQuizSelections(quizIds: quizIds)
                    } label: {
                        Text("重做")
                            .font(.system(size: 11.5, weight: .semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3.5)
                            .background(EnglishPalette.subtleFill(for: colorScheme))
                            .foregroundStyle(EnglishPalette.ink)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }

            ForEach(Array(quizzes.enumerated()), id: \.offset) { qIndex, quiz in
                let qid = quiz.resolvedId(topicId: topic.id, index: qIndex)
                let selectedIdx = dataStore.grammarQuizRecords[qid]

                VStack(alignment: .leading, spacing: 11) {
                    HStack(spacing: 7) {
                        Text("第 \(qIndex + 1) 题")
                            .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(EnglishPalette.ink)
                        if let tag = quiz.difficultyTag, !tag.isEmpty {
                            Text(tag)
                                .font(.system(size: 10.5, weight: .semibold))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(EnglishPalette.subtleFill(for: colorScheme))
                                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                .clipShape(Capsule())
                        }
                        Spacer()
                    }

                    Text(quiz.question)
                        .font(dataStore.englishFontStyle.font(size: 15.5, weight: .medium))
                        .lineSpacing(4)
                        .foregroundStyle(EnglishPalette.ink)

                    VStack(spacing: 7) {
                        ForEach(Array(quiz.options.enumerated()), id: \.offset) { optIdx, optionText in
                            let isChosen = selectedIdx == optIdx
                            let isAnswer = optIdx == quiz.answerIndex

                            Button {
                                EnglishHaptics.lightImpact()
                                withAnimation(.easeOut(duration: 0.15)) {
                                    dataStore.recordGrammarQuizSelection(quizId: qid, optionIndex: optIdx)
                                }
                            } label: {
                                HStack {
                                    Text(optionText)
                                        .font(.system(size: 14, weight: (isChosen || (selectedIdx != nil && isAnswer)) ? .bold : .regular))
                                        .multilineTextAlignment(.leading)
                                    Spacer()
                                    if selectedIdx != nil {
                                        if isAnswer {
                                            Image(systemName: "checkmark.circle.fill")
                                        } else if isChosen {
                                            Image(systemName: "xmark.circle.fill")
                                        }
                                    }
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)
                                .background(quizOptionFill(selectedIdx: selectedIdx, idx: optIdx, answerIndex: quiz.answerIndex))
                                .foregroundStyle(quizOptionForeground(selectedIdx: selectedIdx, idx: optIdx, answerIndex: quiz.answerIndex))
                                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    if let selectedIdx {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(selectedIdx == quiz.answerIndex ? "✓ 回答正确" : "✗ 正确答案：\(quiz.options[quiz.answerIndex])")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(selectedIdx == quiz.answerIndex ? EnglishPalette.ink : EnglishPalette.logoBrown(for: colorScheme))
                            Text(quiz.explanation)
                                .font(.system(size: 13))
                                .lineSpacing(3.5)
                                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        }
                        .padding(.top, 2)
                    }

                    if qIndex < quizzes.count - 1 {
                        Divider().padding(.top, 4)
                    }
                }
            }
        }
        .padding(18)
        .englishFlatCard(cornerRadius: 16)
    }

    private func chapterSectionTitle(_ title: String) -> some View {
        HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 1.5)
                .fill(EnglishPalette.logoBrown(for: colorScheme))
                .frame(width: 3.5, height: 16)
            Text(title)
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(EnglishPalette.ink)
        }
    }

    private func comparisonTableCard(_ table: GrammarComparisonTable) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            chapterSectionTitle("二、核心概念多维对比表")

            VStack(spacing: 0) {
                HStack(alignment: .top, spacing: 10) {
                    ForEach(Array(table.headers.enumerated()), id: \.offset) { _, header in
                        Text(header)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(EnglishPalette.ink)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(EnglishPalette.subtleFill(for: colorScheme))

                ForEach(Array(table.rows.enumerated()), id: \.offset) { rIdx, row in
                    Divider()
                    HStack(alignment: .top, spacing: 10) {
                        ForEach(Array(row.enumerated()), id: \.offset) { cIdx, cell in
                            Text(cell)
                                .font(.system(size: cIdx == 0 ? 13.5 : 13, weight: cIdx == 0 ? .bold : .regular))
                                .lineSpacing(3)
                                .foregroundStyle(cIdx == 0 ? EnglishPalette.ink : EnglishPalette.mutedInk(for: colorScheme))
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(rIdx.isMultiple(of: 2) ? Color.clear : EnglishPalette.subtleFill(for: colorScheme).opacity(0.35))
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(EnglishPalette.border(for: colorScheme), lineWidth: 0.6)
            )
        }
        .padding(18)
        .englishFlatCard(cornerRadius: 16)
    }

    private func quizOptionFill(selectedIdx: Int?, idx: Int, answerIndex: Int) -> Color {
        guard let selectedIdx else { return EnglishPalette.subtleFill(for: colorScheme) }
        if idx == answerIndex { return EnglishPalette.ink }
        if idx == selectedIdx { return EnglishPalette.logoBrownSoft(for: colorScheme) }
        return EnglishPalette.subtleFill(for: colorScheme).opacity(0.45)
    }

    private func quizOptionForeground(selectedIdx: Int?, idx: Int, answerIndex: Int) -> Color {
        guard let selectedIdx else { return EnglishPalette.ink }
        if idx == answerIndex { return EnglishPalette.invertedInk(for: colorScheme) }
        if idx == selectedIdx { return EnglishPalette.logoBrown(for: colorScheme) }
        return EnglishPalette.mutedInk(for: colorScheme)
    }
}

// MARK: - Interactive Single-Question Grammar Mock Drill Session View

struct GrammarMockDrillSessionView: View {
    var session: GrammarDrillSessionController
    var onClose: () -> Void

    @Environment(EnglishDataStore.self) private var dataStore
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 0) {
            topDrillBar

            if session.isFinished {
                drillCompletedBody
            } else if let entry = session.currentEntry {
                activeDrillQuestionBody(entry: entry)
            }
        }
        .background(EnglishPalette.canvas)
    }

    private var topDrillBar: some View {
        VStack(spacing: 9) {
            HStack {
                Button(action: onClose) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(EnglishPalette.ink)
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.plain)

                Spacer()

                Text(session.sessionTitle)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(EnglishPalette.ink)

                Spacer()

                Text("\(min(session.currentIndex + 1, session.entries.count))/\(session.entries.count)")
                    .font(.caption.monospacedDigit().weight(.bold))
                    .foregroundStyle(EnglishPalette.ink)
            }

            GeometryReader { geo in
                let ratio = session.entries.isEmpty ? 1.0 : min(1.0, Double(session.currentIndex) / Double(session.entries.count))
                ZStack(alignment: .leading) {
                    Capsule().fill(EnglishPalette.subtleFill(for: colorScheme))
                    Capsule()
                        .fill(EnglishPalette.logoBrown(for: colorScheme))
                        .frame(width: max(6, geo.size.width * ratio))
                }
            }
            .frame(height: 3.5)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(EnglishPalette.surface)
        .overlay(alignment: .bottom) { Divider() }
    }

    private func activeDrillQuestionBody(entry: GrammarDrillEntry) -> some View {
        let selectedIdx = session.sessionSelections[entry.quizId]

        return VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 13) {
                        HStack(spacing: 7) {
                            Text("\(entry.topicCode) · \(entry.topicTitle)")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                .lineLimit(1)
                            Spacer()
                            if let tag = entry.quiz.difficultyTag {
                                Text(tag)
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(EnglishPalette.subtleFill(for: colorScheme))
                                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                    .clipShape(Capsule())
                            }
                        }

                        Text(entry.quiz.question)
                            .font(dataStore.englishFontStyle.font(size: 17, weight: .medium))
                            .lineSpacing(4.5)
                            .foregroundStyle(EnglishPalette.ink)

                        VStack(spacing: 8) {
                            ForEach(Array(entry.quiz.options.enumerated()), id: \.offset) { idx, opt in
                                let isChosen = selectedIdx == idx
                                let isAnswer = idx == entry.quiz.answerIndex
                                Button {
                                    EnglishHaptics.lightImpact()
                                    withAnimation(.easeOut(duration: 0.15)) {
                                        session.sessionSelections[entry.quizId] = idx
                                        dataStore.recordGrammarQuizSelection(quizId: entry.quizId, optionIndex: idx)
                                    }
                                } label: {
                                    HStack {
                                        Text(opt)
                                            .font(.system(size: 14.5, weight: (isChosen || (selectedIdx != nil && isAnswer)) ? .bold : .regular))
                                            .multilineTextAlignment(.leading)
                                        Spacer()
                                        if selectedIdx != nil {
                                            if isAnswer {
                                                Image(systemName: "checkmark.circle.fill")
                                            } else if isChosen {
                                                Image(systemName: "xmark.circle.fill")
                                            }
                                        }
                                    }
                                    .padding(.horizontal, 13)
                                    .padding(.vertical, 11.5)
                                    .background(optionFill(selectedIdx: selectedIdx, idx: idx, answerIndex: entry.quiz.answerIndex))
                                    .foregroundStyle(optionFg(selectedIdx: selectedIdx, idx: idx, answerIndex: entry.quiz.answerIndex))
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(18)
                    .englishFlatCard(cornerRadius: 16)

                    if let selectedIdx {
                        VStack(alignment: .leading, spacing: 7) {
                            Text(selectedIdx == entry.quiz.answerIndex ? "✓ 回答正确" : "✗ 正确答案：\(entry.quiz.options[entry.quiz.answerIndex])")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(selectedIdx == entry.quiz.answerIndex ? EnglishPalette.ink : EnglishPalette.logoBrown(for: colorScheme))
                            Text(entry.quiz.explanation)
                                .font(.system(size: 14))
                                .lineSpacing(4.5)
                                .foregroundStyle(EnglishPalette.ink.opacity(0.88))
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .englishFlatCard(cornerRadius: 15)
                    }
                }
                .padding(16)
            }

            VStack(spacing: 0) {
                Divider()
                HStack(spacing: 10) {
                    if session.currentIndex > 0 {
                        Button {
                            withAnimation(.easeOut(duration: 0.15)) {
                                session.currentIndex -= 1
                            }
                        } label: {
                            Text("上一题")
                                .font(.system(size: 14.5, weight: .semibold))
                                .padding(.horizontal, 18)
                                .padding(.vertical, 13)
                                .background(EnglishPalette.subtleFill(for: colorScheme))
                                .foregroundStyle(EnglishPalette.ink)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(EnglishPressButtonStyle())
                    }

                    Button {
                        withAnimation(.easeOut(duration: 0.16)) {
                            session.currentIndex += 1
                        }
                    } label: {
                        Text(session.currentIndex + 1 == session.entries.count ? "完成特训" : "下一题")
                            .font(.system(size: 15.5, weight: .bold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(EnglishPalette.ink)
                            .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(EnglishPressButtonStyle())
                }
                .padding(16)
            }
            .background(EnglishPalette.surface)
        }
    }

    private var drillCompletedBody: some View {
        let total = max(1, session.entries.count)
        let pct = Int((Double(session.correctCount) / Double(total) * 100).rounded())

        return VStack(spacing: 16) {
            Spacer()
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 46))
                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))

            Text("语法模拟特训完成")
                .font(.title3.weight(.bold))
                .foregroundStyle(EnglishPalette.ink)

            Text("本组共 \(session.entries.count) 题 · 答对 \(session.correctCount) 题（正确率 \(pct)%）")
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))

            Button(action: onClose) {
                Text("返回语法主页")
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

    private func optionFill(selectedIdx: Int?, idx: Int, answerIndex: Int) -> Color {
        guard let selectedIdx else { return EnglishPalette.subtleFill(for: colorScheme) }
        if idx == answerIndex { return EnglishPalette.ink }
        if idx == selectedIdx { return EnglishPalette.logoBrownSoft(for: colorScheme) }
        return EnglishPalette.subtleFill(for: colorScheme).opacity(0.45)
    }

    private func optionFg(selectedIdx: Int?, idx: Int, answerIndex: Int) -> Color {
        guard let selectedIdx else { return EnglishPalette.ink }
        if idx == answerIndex { return EnglishPalette.invertedInk(for: colorScheme) }
        if idx == selectedIdx { return EnglishPalette.logoBrown(for: colorScheme) }
        return EnglishPalette.mutedInk(for: colorScheme)
    }
}
