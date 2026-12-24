import SwiftUI

struct GrammarTabView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(EnglishDataStore.self) private var dataStore
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        @Bindable var bindableStore = store
        let filteredCategories = store.filteredGrammarCategories(bookmarkedIds: dataStore.bookmarkedGrammarTopicIds)

        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(.secondary)
                        TextField("搜索语法点（如：同位语、虚拟语气、倒装、非谓语）...", text: $bindableStore.grammarSearchText)
                            .autocorrectionDisabled()
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .englishFlatCard(cornerRadius: 9)

                    Button {
                        store.showBookmarkedGrammarOnly.toggle()
                    } label: {
                        Label("重点夹", systemImage: store.showBookmarkedGrammarOnly ? "bookmark.fill" : "bookmark")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 11)
                            .padding(.vertical, 9)
                            .englishFlatCard(cornerRadius: 9, isHighlighted: store.showBookmarkedGrammarOnly)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        categoryChip(id: "all", title: "全部体系 (\(store.allGrammarTopicsCount))")
                        ForEach(store.grammarCategories) { cat in
                            categoryChip(id: cat.id, title: cat.title.components(separatedBy: "：").last ?? cat.title)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                }

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 18) {
                        grammarProgressSummaryCard

                        ForEach(filteredCategories) { category in
                            VStack(alignment: .leading, spacing: 10) {
                                HStack(spacing: 8) {
                                    Image(systemName: category.icon)
                                        .foregroundStyle(EnglishPalette.accent)
                                    Text(category.title)
                                        .font(.headline)
                                        .foregroundStyle(EnglishPalette.ink)
                                }
                                Text(category.summary)
                                    .font(.caption)
                                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))

                                ForEach(category.topics) { topic in
                                    NavigationLink(value: topic) {
                                        grammarTopicRow(topic)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        if filteredCategories.isEmpty {
                            ContentUnavailableView(
                                "未找到匹配的语法专题",
                                systemImage: "text.magnifyingglass",
                                description: Text("尝试更换关键词或关闭“重点夹”筛选。")
                            )
                            .padding(.top, 36)
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: 920)
                    .frame(maxWidth: .infinity)
                }
            }
            .background(EnglishPalette.canvas)
            .navigationTitle("语法")
            .navigationDestination(for: GrammarTopic.self) { topic in
                GrammarTopicDetailView(topic: topic)
            }
        }
    }

    private var grammarProgressSummaryCard: some View {
        let mastered = dataStore.masteredGrammarTopicIds.count
        let total = max(store.allGrammarTopicsCount, 1)
        return HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("英语核心语法全景体系（句法 · 时态 · 非谓语 · 三大从句 · 特殊句式 · 长难句拆解）")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(EnglishPalette.ink)
                Text("已掌握 \(mastered) / \(store.allGrammarTopicsCount) 个核心明细专题 · 已收藏 \(dataStore.bookmarkedGrammarTopicIds.count) 个重点")
                    .font(.caption)
                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
            }
            Spacer()
            ProgressView(value: Double(mastered), total: Double(total))
                .tint(EnglishPalette.accent)
                .frame(width: 90)
        }
        .padding(14)
        .englishFlatCard(cornerRadius: 12)
    }

    private func categoryChip(id: String, title: String) -> some View {
        let selected = store.selectedGrammarCategoryId == id
        return Button {
            store.selectedGrammarCategoryId = id
        } label: {
            Text(title)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 13)
                .padding(.vertical, 7)
                .background(selected ? EnglishPalette.accent : EnglishPalette.surface)
                .foregroundStyle(selected ? .white : EnglishPalette.ink)
                .clipShape(Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(selected ? EnglishPalette.accent : EnglishPalette.border(for: colorScheme), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }

    private func grammarTopicRow(_ topic: GrammarTopic) -> some View {
        let isMastered = dataStore.masteredGrammarTopicIds.contains(topic.id)
        let isBookmarked = dataStore.bookmarkedGrammarTopicIds.contains(topic.id)

        return HStack(alignment: .top, spacing: 12) {
            Text(topic.code)
                .font(.caption.monospacedDigit().weight(.bold))
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .background(EnglishPalette.accent.opacity(0.15))
                .foregroundStyle(EnglishPalette.accent)
                .clipShape(RoundedRectangle(cornerRadius: 6))

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(topic.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(EnglishPalette.ink)
                    if isBookmarked {
                        Image(systemName: "bookmark.fill")
                            .font(.caption2)
                            .foregroundStyle(EnglishPalette.accent)
                    }
                    if isMastered {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.caption)
                            .foregroundStyle(.green)
                    }
                }
                Text(topic.coreLogic)
                    .font(.caption)
                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.top, 4)
        }
        .padding(13)
        .englishFlatCard(cornerRadius: 11)
    }
}

struct GrammarTopicDetailView: View {
    let topic: GrammarTopic

    @Environment(EnglishDataStore.self) private var dataStore
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let isMastered = dataStore.masteredGrammarTopicIds.contains(topic.id)
        let isBookmarked = dataStore.bookmarkedGrammarTopicIds.contains(topic.id)

        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("专题 \(topic.code)")
                            .font(.caption.monospacedDigit().weight(.bold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(EnglishPalette.accent.opacity(0.15))
                            .foregroundStyle(EnglishPalette.accent)
                            .clipShape(Capsule())
                        Spacer()
                        Button {
                            dataStore.toggleGrammarBookmarked(topic.id)
                        } label: {
                            Label(isBookmarked ? "已入重点夹" : "加入重点夹", systemImage: isBookmarked ? "bookmark.fill" : "bookmark")
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .englishFlatCard(cornerRadius: 8, isHighlighted: isBookmarked)
                        }
                        .buttonStyle(.plain)

                        Button {
                            dataStore.toggleGrammarMastered(topic.id)
                        } label: {
                            Label(isMastered ? "已掌握" : "标记掌握", systemImage: isMastered ? "checkmark.circle.fill" : "circle")
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(isMastered ? Color.green.opacity(0.18) : EnglishPalette.surface)
                                .foregroundStyle(isMastered ? .green : EnglishPalette.ink)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                        .buttonStyle(.plain)
                    }

                    Text(topic.title)
                        .font(.title2.weight(.bold))
                        .foregroundStyle(EnglishPalette.ink)

                    Text(topic.coreLogic)
                        .font(.subheadline)
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                }
                .padding(16)
                .englishFlatCard(cornerRadius: 13)

                VStack(alignment: .leading, spacing: 6) {
                    Label("句法结构公式", systemImage: "function")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(EnglishPalette.accent)
                    Text(topic.formula)
                        .font(.system(.subheadline, design: .monospaced).weight(.semibold))
                        .foregroundStyle(EnglishPalette.ink)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .englishFlatCard(cornerRadius: 12)

                VStack(alignment: .leading, spacing: 10) {
                    Label("分类规则与辨析明细", systemImage: "list.bullet.indent")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(EnglishPalette.ink)

                    ForEach(Array(topic.details.enumerated()), id: \.offset) { idx, rule in
                        HStack(alignment: .top, spacing: 9) {
                            Text("\(idx + 1).")
                                .font(.caption.monospacedDigit().weight(.bold))
                                .foregroundStyle(EnglishPalette.accent)
                                .padding(.top, 2)
                            Text(rule)
                                .font(.subheadline)
                                .lineSpacing(4)
                                .foregroundStyle(EnglishPalette.ink)
                        }
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .englishFlatCard(cornerRadius: 12)

                VStack(alignment: .leading, spacing: 10) {
                    Label("真题级典型例句拆解", systemImage: "quote.opening")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(EnglishPalette.ink)

                    ForEach(topic.examples, id: \.en) { ex in
                        VStack(alignment: .leading, spacing: 5) {
                            Text(ex.en)
                                .font(.system(size: 16, weight: .medium, design: .serif))
                                .foregroundStyle(EnglishPalette.ink)
                            Text(ex.zh)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(EnglishPalette.canvas)
                        .clipShape(RoundedRectangle(cornerRadius: 9))
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .englishFlatCard(cornerRadius: 12)

                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(EnglishPalette.accent)
                        .padding(.top, 2)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("考场实战避坑指南")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(EnglishPalette.accent)
                        Text(topic.examTip)
                            .font(.subheadline)
                            .lineSpacing(4)
                            .foregroundStyle(EnglishPalette.ink)
                    }
                }
                .padding(15)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(EnglishPalette.accent.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            .padding(16)
            .frame(maxWidth: 860)
            .frame(maxWidth: .infinity)
        }
        .background(EnglishPalette.canvas)
        .navigationTitle(topic.code)
    }
}
