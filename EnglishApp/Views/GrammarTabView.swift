import SwiftUI

struct GrammarTabView: View {
    @Environment(LibraryStore.self) private var library
    @Environment(EnglishDataStore.self) private var dataStore
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        @Bindable var bindableLibrary = library
        let visibleCategories = library.filteredGrammarCategories(bookmarkedIds: dataStore.bookmarkedGrammarTopicIds)

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    compactTopControlBlock(bindableLibrary: bindableLibrary)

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
                .padding(.bottom, 30)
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
    }

    // MARK: - Clean Minimal Top Search & 3-Part Switcher
    private func compactTopControlBlock(@Bindable bindableLibrary: LibraryStore) -> some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 13.5))
                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                TextField("搜索 36 讲语法目录（如：虚拟、独立主格、长难句）", text: $bindableLibrary.grammarSearchText)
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
            .padding(.vertical, 9.5)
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
                            .padding(.vertical, 7.5)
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

    // MARK: - Minimalist Apple-Books Style Table of Contents Group Card
    private func minimalModuleGroupCard(_ category: GrammarCategory) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(category.title)
                    .font(.system(size: 14, weight: .bold))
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
                            .padding(.leading, 52)
                    }
                }
            }
            .englishFlatCard(cornerRadius: 14)
        }
    }

    private func minimalChapterRow(topic: GrammarTopic) -> some View {
        let isMastered = dataStore.masteredGrammarTopicIds.contains(topic.id)
        let isSaved = dataStore.bookmarkedGrammarTopicIds.contains(topic.id)

        return HStack(spacing: 12) {
            Text(topic.code)
                .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                .frame(width: 34, alignment: .leading)

            Text(topic.title)
                .font(.system(size: 15.5, weight: .medium))
                .foregroundStyle(EnglishPalette.ink)
                .lineLimit(1)
                .multilineTextAlignment(.leading)

            Spacer(minLength: 6)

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
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme).opacity(0.6))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 14)
        .contentShape(Rectangle())
    }
}

// MARK: - Masterclass Detailed Chapter View (Strong Typographic Scale & Font-Size Contrast)

struct GrammarTopicDetailView: View {
    let categoryTitle: String
    let topic: GrammarTopic

    @Environment(LibraryStore.self) private var library
    @Environment(EnglishDataStore.self) private var dataStore
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let isMastered = dataStore.masteredGrammarTopicIds.contains(topic.id)
        let isSaved = dataStore.bookmarkedGrammarTopicIds.contains(topic.id)

        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                // HERO TITLE & CONCEPTUAL LECTURE (24pt Title vs 12pt Tag vs 16.5pt Body)
                VStack(alignment: .leading, spacing: 16) {
                    Text("CHAPTER \(topic.code)  ·  \(topic.levelTag)")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))

                    Text(topic.title)
                        .font(.system(size: 24, weight: .bold))
                        .lineSpacing(3)
                        .foregroundStyle(EnglishPalette.ink)

                    Divider()

                    chapterSectionTitle("一、核心本质与底层原理")

                    Text(topic.coreLogic)
                        .font(.system(size: 16.5, weight: .regular))
                        .lineSpacing(6.5)
                        .foregroundStyle(EnglishPalette.ink)

                    if let deep = topic.deepDive, !deep.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 6) {
                                Image(systemName: "lightbulb.max.fill")
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                Text("命题逻辑与进阶深度剖析")
                                    .font(.system(size: 13.5, weight: .bold))
                                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                            }
                            Text(deep)
                                .font(.system(size: 15, weight: .regular))
                                .lineSpacing(5.5)
                                .foregroundStyle(EnglishPalette.ink.opacity(0.9))
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(EnglishPalette.subtleFill(for: colorScheme))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }

                    // Syntax Formula Block
                    VStack(alignment: .leading, spacing: 6) {
                        Text("标准句法结构公式")
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        Text(topic.formula)
                            .font(.system(size: 14, weight: .semibold, design: .monospaced))
                            .lineSpacing(4)
                            .foregroundStyle(EnglishPalette.ink)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(EnglishPalette.logoBrownSoft(for: colorScheme))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .padding(20)
                .englishFlatCard(cornerRadius: 18)

                // SECTION 2: Structured Multi-Column Comparison Matrix
                if let table = topic.comparisonTable, !table.headers.isEmpty {
                    comparisonTableCard(table)
                }

                // SECTION 3: Granular Sub-Rules & Edge Cases (15.5pt Body vs 12pt Monospaced Index)
                VStack(alignment: .leading, spacing: 16) {
                    chapterSectionTitle("三、细分语法规则与高频特例")

                    ForEach(Array(topic.details.enumerated()), id: \.offset) { index, item in
                        HStack(alignment: .top, spacing: 12) {
                            Text(String(format: "%02d", index + 1))
                                .font(.system(size: 12, weight: .bold, design: .monospaced))
                                .padding(.horizontal, 6.5)
                                .padding(.vertical, 3)
                                .background(EnglishPalette.subtleFill(for: colorScheme))
                                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                                .padding(.top, 1)

                            Text(item)
                                .font(.system(size: 15.5, weight: .regular))
                                .lineSpacing(5.5)
                                .foregroundStyle(EnglishPalette.ink)
                        }
                        if index < topic.details.count - 1 {
                            Divider()
                        }
                    }
                }
                .padding(20)
                .englishFlatCard(cornerRadius: 18)

                // SECTION 4: Error Diagnostics (16pt Serif Corrected vs 13.5pt Reason)
                if !topic.mistakes.isEmpty {
                    VStack(alignment: .leading, spacing: 16) {
                        chapterSectionTitle("四、典型病句诊断与规范修正")

                        ForEach(Array(topic.mistakes.enumerated()), id: \.offset) { _, pair in
                            VStack(alignment: .leading, spacing: 10) {
                                HStack(alignment: .top, spacing: 8) {
                                    Text("✗ 误用")
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                    Text(pair.wrong)
                                        .font(.system(size: 14.5, design: .serif))
                                        .strikethrough(true, color: EnglishPalette.logoBrown(for: colorScheme).opacity(0.75))
                                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                }

                                HStack(alignment: .top, spacing: 8) {
                                    Text("✓ 规范")
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundStyle(EnglishPalette.ink)
                                    Text(pair.right)
                                        .font(.system(size: 16, weight: .semibold, design: .serif))
                                        .lineSpacing(3)
                                        .foregroundStyle(EnglishPalette.ink)
                                }

                                Text("病因剖析：\(pair.reason)")
                                    .font(.system(size: 13.5))
                                    .lineSpacing(4)
                                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                            }
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(EnglishPalette.subtleFill(for: colorScheme))
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                    }
                    .padding(20)
                    .englishFlatCard(cornerRadius: 18)
                }

                // SECTION 5: Parsed Bilingual Exam Sentences (18pt Serif English vs 14.5pt Zh vs 13pt Analysis)
                VStack(alignment: .leading, spacing: 16) {
                    chapterSectionTitle("五、真题级双语例句与结构精拆")

                    ForEach(Array(topic.examples.enumerated()), id: \.offset) { idx, ex in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(ex.en)
                                .font(.system(size: 18, weight: .medium, design: .serif))
                                .lineSpacing(5)
                                .foregroundStyle(EnglishPalette.ink)

                            Text(ex.zh)
                                .font(.system(size: 14.5))
                                .lineSpacing(4)
                                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))

                            if let note = ex.structureNote, !note.isEmpty {
                                HStack(alignment: .top, spacing: 7) {
                                    Text("拆解")
                                        .font(.system(size: 10.5, weight: .bold))
                                        .padding(.horizontal, 5.5)
                                        .padding(.vertical, 2)
                                        .background(EnglishPalette.logoBrownSoft(for: colorScheme))
                                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                        .clipShape(RoundedRectangle(cornerRadius: 4))
                                        .padding(.top, 1)

                                    Text(note)
                                        .font(.system(size: 13))
                                        .lineSpacing(3.5)
                                        .foregroundStyle(EnglishPalette.ink.opacity(0.86))
                                }
                                .padding(.top, 2)
                            }
                        }
                        if idx < topic.examples.count - 1 {
                            Divider()
                        }
                    }
                }
                .padding(20)
                .englishFlatCard(cornerRadius: 18)

                // SECTION 6: High-Contrast Takeaway Tip
                HStack(alignment: .top, spacing: 12) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(EnglishPalette.logoBrown(for: colorScheme))
                        .frame(width: 4)

                    VStack(alignment: .leading, spacing: 6) {
                        Text("考场实战秒杀锦囊")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                        Text(topic.examTip)
                            .font(.system(size: 15.5, weight: .medium))
                            .lineSpacing(4.5)
                            .foregroundStyle(EnglishPalette.ink)
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(EnglishPalette.logoBrownSoft(for: colorScheme))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                // SECTION 7: Interactive Self-Check Quiz
                if let quiz = topic.quiz {
                    interactiveQuizCard(quiz)
                }

                // Bottom Bookmark & Master Buttons
                HStack(spacing: 12) {
                    Button {
                        dataStore.toggleGrammarBookmarked(topic.id)
                    } label: {
                        Label(isSaved ? "已收藏本讲" : "收藏重点", systemImage: isSaved ? "bookmark.fill" : "bookmark")
                            .font(.system(size: 15, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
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
                            .font(.system(size: 15, weight: .bold))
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
            .padding(.bottom, 16)
        }
        .background(EnglishPalette.canvas)
        .navigationTitle(topic.code + " 语法详讲")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    private func chapterSectionTitle(_ title: String) -> some View {
        HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 1.5)
                .fill(EnglishPalette.logoBrown(for: colorScheme))
                .frame(width: 3.5, height: 17)
            Text(title)
                .font(.system(size: 18.5, weight: .bold))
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
                .padding(.vertical, 11)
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
                    .padding(.vertical, 11)
                    .background(rIdx.isMultiple(of: 2) ? Color.clear : EnglishPalette.subtleFill(for: colorScheme).opacity(0.35))
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(EnglishPalette.border(for: colorScheme), lineWidth: 0.6)
            )
        }
        .padding(20)
        .englishFlatCard(cornerRadius: 18)
    }

    private func interactiveQuizCard(_ quiz: GrammarQuizItem) -> some View {
        let selectedIdx = library.grammarQuizSelections[topic.id]

        return VStack(alignment: .leading, spacing: 14) {
            chapterSectionTitle("六、随堂真题单选自测")

            Text(quiz.question)
                .font(.system(size: 16.5, weight: .medium, design: .serif))
                .lineSpacing(4.5)
                .foregroundStyle(EnglishPalette.ink)

            VStack(spacing: 9) {
                ForEach(Array(quiz.options.enumerated()), id: \.offset) { idx, optionText in
                    let isChosen = selectedIdx == idx
                    let isAnswer = idx == quiz.answerIndex

                    Button {
                        withAnimation(.easeOut(duration: 0.15)) {
                            library.grammarQuizSelections[topic.id] = idx
                        }
                    } label: {
                        HStack {
                            Text(optionText)
                                .font(.system(size: 14.5, weight: isChosen ? .bold : .regular))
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
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .background(quizOptionFill(selectedIdx: selectedIdx, idx: idx, answerIndex: quiz.answerIndex))
                        .foregroundStyle(quizOptionForeground(selectedIdx: selectedIdx, idx: idx, answerIndex: quiz.answerIndex))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(EnglishPalette.border(for: colorScheme), lineWidth: 0.5)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

            if let selectedIdx {
                VStack(alignment: .leading, spacing: 5) {
                    Text(selectedIdx == quiz.answerIndex ? "✓ 回答正确" : "✗ 易错警示（正确答案：\(quiz.options[quiz.answerIndex])）")
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundStyle(selectedIdx == quiz.answerIndex ? EnglishPalette.ink : EnglishPalette.logoBrown(for: colorScheme))
                    Text(quiz.explanation)
                        .font(.system(size: 13.5))
                        .lineSpacing(4)
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                }
                .padding(13)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(EnglishPalette.subtleFill(for: colorScheme))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
        .padding(20)
        .englishFlatCard(cornerRadius: 18)
    }

    private func quizOptionFill(selectedIdx: Int?, idx: Int, answerIndex: Int) -> Color {
        guard let selectedIdx else { return EnglishPalette.subtleFill(for: colorScheme) }
        if idx == answerIndex { return EnglishPalette.ink }
        if idx == selectedIdx { return EnglishPalette.logoBrownSoft(for: colorScheme) }
        return EnglishPalette.subtleFill(for: colorScheme).opacity(0.5)
    }

    private func quizOptionForeground(selectedIdx: Int?, idx: Int, answerIndex: Int) -> Color {
        guard let selectedIdx else { return EnglishPalette.ink }
        if idx == answerIndex { return EnglishPalette.invertedInk(for: colorScheme) }
        if idx == selectedIdx { return EnglishPalette.logoBrown(for: colorScheme) }
        return EnglishPalette.mutedInk(for: colorScheme)
    }
}
