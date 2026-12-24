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
                VStack(alignment: .leading, spacing: 16) {
                    encyclopediaHeaderCard

                    partSelectorBar

                    searchAndBookmarkBar(bindableLibrary: bindableLibrary)

                    moduleQuickJumper

                    if visibleCategories.isEmpty {
                        Text("未检索到匹配的语法章节，请尝试其他关键词或切换分篇")
                            .font(.caption)
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 36)
                            .englishFlatCard(cornerRadius: 14)
                    } else {
                        ForEach(visibleCategories) { category in
                            grammarModuleSection(category)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 28)
            }
            .background(EnglishPalette.canvas)
            .navigationTitle("语法")
        }
    }

    private var encyclopediaHeaderCard: some View {
        let total = max(1, library.allGrammarTopicsCount)
        let mastered = dataStore.masteredGrammarTopicIds.count
        let ratio = min(1.0, Double(mastered) / Double(total))

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("英语语法全解百科 · 三大篇 10 模块")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(EnglishPalette.ink)
                    Text("词法体系 · 核心句法 · 复合从句与长难句三步拆解（共 \(library.allGrammarTopicsCount) 讲精编讲义）")
                        .font(.caption)
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                }
                Spacer()
                Text("\(mastered)/\(library.allGrammarTopicsCount)")
                    .font(.subheadline.monospacedDigit().weight(.bold))
                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(EnglishPalette.subtleFill(for: colorScheme))
                    Capsule()
                        .fill(EnglishPalette.logoBrown(for: colorScheme))
                        .frame(width: max(mastered > 0 ? 6 : 0, geo.size.width * ratio))
                }
            }
            .frame(height: 5)
        }
        .padding(16)
        .englishFlatCard(cornerRadius: 16)
    }

    private var partSelectorBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(library.allGrammarParts, id: \.self) { partName in
                    let selected = library.selectedGrammarPart == partName
                    Button {
                        withAnimation(.easeOut(duration: 0.15)) {
                            library.selectedGrammarPart = partName
                            library.selectedGrammarCategoryId = "all"
                        }
                    } label: {
                        Text(partName)
                            .font(.subheadline.weight(selected ? .semibold : .regular))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(selected ? EnglishPalette.ink : EnglishPalette.surface)
                            .foregroundStyle(selected ? EnglishPalette.invertedInk(for: colorScheme) : EnglishPalette.ink)
                            .clipShape(Capsule())
                            .overlay(
                                Capsule()
                                    .strokeBorder(selected ? Color.clear : EnglishPalette.border(for: colorScheme), lineWidth: 0.5)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func searchAndBookmarkBar(@Bindable bindableLibrary: LibraryStore) -> some View {
        HStack(spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("检索从句、虚拟语气、独立主格、that vs what...", text: $bindableLibrary.grammarSearchText)
                    .textFieldStyle(.plain)
                    .font(.subheadline)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 9)
            .englishFlatCard(cornerRadius: 10)

            Button {
                library.showBookmarkedGrammarOnly.toggle()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: library.showBookmarkedGrammarOnly ? "bookmark.fill" : "bookmark")
                    Text("收藏")
                }
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 11)
                .padding(.vertical, 10)
                .background(library.showBookmarkedGrammarOnly ? EnglishPalette.logoBrownSoft(for: colorScheme) : EnglishPalette.surface)
                .foregroundStyle(library.showBookmarkedGrammarOnly ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.ink)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(EnglishPalette.border(for: colorScheme), lineWidth: 0.5)
                )
            }
            .buttonStyle(.plain)
        }
    }

    private var moduleQuickJumper: some View {
        let cats = library.categoriesInSelectedPart
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                modulePill(id: "all", title: "全部模块 (\(cats.count))")
                ForEach(cats) { cat in
                    modulePill(id: cat.id, title: cat.title)
                }
            }
        }
    }

    private func modulePill(id: String, title: String) -> some View {
        let selected = library.selectedGrammarCategoryId == id
        return Button {
            withAnimation(.easeOut(duration: 0.15)) {
                library.selectedGrammarCategoryId = id
            }
        } label: {
            Text(title)
                .font(.caption.weight(selected ? .bold : .regular))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(selected ? EnglishPalette.subtleFill(for: colorScheme).opacity(1.6) : EnglishPalette.surface)
                .foregroundStyle(selected ? EnglishPalette.ink : EnglishPalette.mutedInk(for: colorScheme))
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(selected ? EnglishPalette.ink.opacity(0.35) : EnglishPalette.border(for: colorScheme), lineWidth: 0.6)
                )
        }
        .buttonStyle(.plain)
    }

    private func grammarModuleSection(_ category: GrammarCategory) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(category.part)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                Text(category.title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(EnglishPalette.ink)
                Spacer()
                Text("\(category.topics.count) 讲")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
            }
            Text(category.summary)
                .font(.caption)
                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))

            VStack(spacing: 10) {
                ForEach(category.topics) { topic in
                    NavigationLink {
                        GrammarTopicDetailView(categoryTitle: category.title, topic: topic)
                    } label: {
                        grammarChapterRow(topic)
                    }
                    .buttonStyle(EnglishPressButtonStyle())
                }
            }
        }
        .padding(.top, 4)
    }

    private func grammarChapterRow(_ topic: GrammarTopic) -> some View {
        let isMastered = dataStore.masteredGrammarTopicIds.contains(topic.id)
        let isSaved = dataStore.bookmarkedGrammarTopicIds.contains(topic.id)

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(topic.code)
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2.5)
                    .background(EnglishPalette.ink)
                    .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))

                Text(topic.levelTag)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))

                Spacer()

                if isSaved {
                    Image(systemName: "bookmark.fill")
                        .font(.caption2)
                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                }
                if isMastered {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(EnglishPalette.ink)
                }
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
            }

            Text(topic.title)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(EnglishPalette.ink)
                .multilineTextAlignment(.leading)

            Text(topic.coreLogic)
                .font(.caption)
                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                .lineLimit(2)
                .multilineTextAlignment(.leading)

            HStack(spacing: 10) {
                if topic.comparisonTable != nil {
                    tagChip("对比矩阵表")
                }
                tagChip("\(topic.details.count) 条细则")
                if !topic.mistakes.isEmpty {
                    tagChip("正误诊断")
                }
                if topic.quiz != nil {
                    tagChip("随堂自测")
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .englishFlatCard(cornerRadius: 14)
    }

    private func tagChip(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10.5, weight: .medium))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(EnglishPalette.subtleFill(for: colorScheme))
            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
    }
}

// MARK: - Rich Chapter Textbook Detail View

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
            VStack(alignment: .leading, spacing: 16) {
                // 1. Header & Core Principle
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 8) {
                        Text("CHAPTER \(topic.code)")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                        Text("·")
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        Text(topic.levelTag)
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        Spacer()
                    }

                    Text(topic.title)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(EnglishPalette.ink)

                    Text(topic.coreLogic)
                        .font(.subheadline)
                        .lineSpacing(4.5)
                        .foregroundStyle(EnglishPalette.ink)

                    VStack(alignment: .leading, spacing: 5) {
                        Text("核心句法公式")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        Text(topic.formula)
                            .font(.system(size: 13, weight: .semibold, design: .monospaced))
                            .foregroundStyle(EnglishPalette.ink)
                            .lineSpacing(3)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(EnglishPalette.subtleFill(for: colorScheme))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .padding(16)
                .englishFlatCard(cornerRadius: 16)

                // 2. Structured Multi-Column Comparison Table
                if let table = topic.comparisonTable, !table.headers.isEmpty {
                    comparisonTableCard(table)
                }

                // 3. Detailed Sub-Rules & Exceptions
                VStack(alignment: .leading, spacing: 12) {
                    sectionHeader(number: "01", title: "细分语法规则与考场特例")

                    ForEach(Array(topic.details.enumerated()), id: \.offset) { index, item in
                        HStack(alignment: .top, spacing: 10) {
                            Text(String(format: "%02d", index + 1))
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                .padding(.top, 2)

                            Text(item)
                                .font(.subheadline)
                                .lineSpacing(4)
                                .foregroundStyle(EnglishPalette.ink)
                        }
                        if index < topic.details.count - 1 {
                            Divider()
                        }
                    }
                }
                .padding(16)
                .englishFlatCard(cornerRadius: 16)

                // 4. Error Diagnostics (Wrong vs Right)
                if !topic.mistakes.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        sectionHeader(number: "02", title: "高频病句诊断与修正")

                        ForEach(Array(topic.mistakes.enumerated()), id: \.offset) { idx, pair in
                            VStack(alignment: .leading, spacing: 8) {
                                HStack(alignment: .top, spacing: 8) {
                                    Text("✗ 误")
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                    Text(pair.wrong)
                                        .font(.system(size: 13.5, design: .serif))
                                        .strikethrough(true, color: EnglishPalette.logoBrown(for: colorScheme).opacity(0.7))
                                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                }

                                HStack(alignment: .top, spacing: 8) {
                                    Text("✓ 正")
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(EnglishPalette.ink)
                                    Text(pair.right)
                                        .font(.system(size: 14, weight: .semibold, design: .serif))
                                        .foregroundStyle(EnglishPalette.ink)
                                }

                                Text("诊断：\(pair.reason)")
                                    .font(.caption)
                                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(EnglishPalette.subtleFill(for: colorScheme))
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            if idx < topic.mistakes.count - 1 {
                                Spacer().frame(height: 2)
                            }
                        }
                    }
                    .padding(16)
                    .englishFlatCard(cornerRadius: 16)
                }

                // 5. Parsed Bilingual Exam Examples
                VStack(alignment: .leading, spacing: 12) {
                    sectionHeader(number: "03", title: "真题级双语例句与结构精析")

                    ForEach(Array(topic.examples.enumerated()), id: \.offset) { idx, ex in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(ex.en)
                                .font(.system(size: 16, weight: .medium, design: .serif))
                                .lineSpacing(4)
                                .foregroundStyle(EnglishPalette.ink)

                            Text(ex.zh)
                                .font(.subheadline)
                                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))

                            if let note = ex.structureNote, !note.isEmpty {
                                HStack(alignment: .top, spacing: 6) {
                                    Circle()
                                        .fill(EnglishPalette.logoBrown(for: colorScheme))
                                        .frame(width: 5, height: 5)
                                        .padding(.top, 5)
                                    Text(note)
                                        .font(.caption)
                                        .foregroundStyle(EnglishPalette.ink.opacity(0.85))
                                }
                                .padding(.top, 2)
                            }
                        }
                        if idx < topic.examples.count - 1 {
                            Divider()
                        }
                    }
                }
                .padding(16)
                .englishFlatCard(cornerRadius: 16)

                // 6. High-Yield Exam Pitfall Tip (Subtle Brown Left Rule)
                HStack(alignment: .top, spacing: 12) {
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(EnglishPalette.logoBrown(for: colorScheme))
                        .frame(width: 3.5)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("考场实战秒杀锦囊")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                        Text(topic.examTip)
                            .font(.subheadline)
                            .lineSpacing(3.5)
                            .foregroundStyle(EnglishPalette.ink)
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(EnglishPalette.logoBrownSoft(for: colorScheme))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                // 7. Interactive Self-Check Quiz
                if let quiz = topic.quiz {
                    interactiveQuizCard(quiz)
                }

                // 8. Bookmark & Master Actions
                HStack(spacing: 12) {
                    Button {
                        dataStore.toggleGrammarBookmarked(topic.id)
                    } label: {
                        Label(isSaved ? "已收藏本章" : "收藏重点", systemImage: isSaved ? "bookmark.fill" : "bookmark")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(isSaved ? EnglishPalette.logoBrownSoft(for: colorScheme) : EnglishPalette.surface)
                            .foregroundStyle(isSaved ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.ink)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(EnglishPalette.border(for: colorScheme), lineWidth: 0.5)
                            )
                    }
                    .buttonStyle(EnglishPressButtonStyle())

                    Button {
                        dataStore.toggleGrammarMastered(topic.id)
                    } label: {
                        Label(isMastered ? "已掌握本章" : "标记已掌握", systemImage: isMastered ? "checkmark.circle.fill" : "circle")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(EnglishPalette.ink)
                            .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(EnglishPressButtonStyle())
                }
            }
            .padding(16)
        }
        .background(EnglishPalette.canvas)
        .navigationTitle(categoryTitle)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    private func sectionHeader(number: String, title: String) -> some View {
        HStack(spacing: 8) {
            Text(number)
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
            Text(title)
                .font(.headline.weight(.bold))
                .foregroundStyle(EnglishPalette.ink)
        }
    }

    private func comparisonTableCard(_ table: GrammarComparisonTable) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader(number: "矩阵", title: "核心概念对比速查表")

            VStack(spacing: 0) {
                HStack(alignment: .top, spacing: 8) {
                    ForEach(Array(table.headers.enumerated()), id: \.offset) { _, header in
                        Text(header)
                            .font(.caption.weight(.bold))
                            .foregroundStyle(EnglishPalette.ink)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 9)
                .background(EnglishPalette.subtleFill(for: colorScheme))

                ForEach(Array(table.rows.enumerated()), id: \.offset) { rIdx, row in
                    Divider()
                    HStack(alignment: .top, spacing: 8) {
                        ForEach(Array(row.enumerated()), id: \.offset) { cIdx, cell in
                            Text(cell)
                                .font(.caption)
                                .fontWeight(cIdx == 0 ? .semibold : .regular)
                                .foregroundStyle(cIdx == 0 ? EnglishPalette.ink : EnglishPalette.mutedInk(for: colorScheme))
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 9)
                    .background(rIdx.isMultiple(of: 2) ? Color.clear : EnglishPalette.subtleFill(for: colorScheme).opacity(0.35))
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(EnglishPalette.border(for: colorScheme), lineWidth: 0.5)
            )
        }
        .padding(16)
        .englishFlatCard(cornerRadius: 16)
    }

    private func interactiveQuizCard(_ quiz: GrammarQuizItem) -> some View {
        let selectedIdx = library.grammarQuizSelections[topic.id]

        return VStack(alignment: .leading, spacing: 12) {
            sectionHeader(number: "自测", title: "随堂考场真题演练")

            Text(quiz.question)
                .font(.system(size: 15, weight: .medium, design: .serif))
                .lineSpacing(3.5)
                .foregroundStyle(EnglishPalette.ink)

            VStack(spacing: 8) {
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
                                .font(.caption.weight(isChosen ? .semibold : .regular))
                                .multilineTextAlignment(.leading)
                            Spacer()
                            if selectedIdx != nil {
                                if isAnswer {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.caption)
                                } else if isChosen {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.caption)
                                }
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(quizOptionFill(selectedIdx: selectedIdx, idx: idx, answerIndex: quiz.answerIndex))
                        .foregroundStyle(quizOptionForeground(selectedIdx: selectedIdx, idx: idx, answerIndex: quiz.answerIndex))
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .strokeBorder(EnglishPalette.border(for: colorScheme), lineWidth: 0.5)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

            if let selectedIdx {
                VStack(alignment: .leading, spacing: 4) {
                    Text(selectedIdx == quiz.answerIndex ? "✓ 回答正确" : "✗ 易错提醒（正解：\(quiz.options[quiz.answerIndex])）")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(selectedIdx == quiz.answerIndex ? EnglishPalette.ink : EnglishPalette.logoBrown(for: colorScheme))
                    Text(quiz.explanation)
                        .font(.caption)
                        .lineSpacing(3)
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                }
                .padding(11)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(EnglishPalette.subtleFill(for: colorScheme))
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            }
        }
        .padding(16)
        .englishFlatCard(cornerRadius: 16)
    }

    private func quizOptionFill(selectedIdx: Int?, idx: Int, answerIndex: Int) -> Color {
        guard let selectedIdx else { return EnglishPalette.subtleFill(for: colorScheme) }
        if idx == answerIndex {
            return EnglishPalette.ink
        }
        if idx == selectedIdx {
            return EnglishPalette.logoBrownSoft(for: colorScheme)
        }
        return EnglishPalette.subtleFill(for: colorScheme).opacity(0.5)
    }

    private func quizOptionForeground(selectedIdx: Int?, idx: Int, answerIndex: Int) -> Color {
        guard let selectedIdx else { return EnglishPalette.ink }
        if idx == answerIndex {
            return EnglishPalette.invertedInk(for: colorScheme)
        }
        if idx == selectedIdx {
            return EnglishPalette.logoBrown(for: colorScheme)
        }
        return EnglishPalette.mutedInk(for: colorScheme)
    }
}
