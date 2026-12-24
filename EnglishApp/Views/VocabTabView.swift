import SwiftUI

struct VocabTabView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(EnglishDataStore.self) private var dataStore
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        @Bindable var bindableStore = store
        let category = store.selectedVocabCategory
        let deckWords = dataStore.words(in: category, searchText: store.vocabSearchText)
        let dueWords = dataStore.dueWords(in: category)

        NavigationStack {
            VStack(spacing: 0) {
                deckCategoryStrip
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 10)

                if store.vocabStudyMode == .flashcard {
                    flashcardDeckBody(category: category, dueWords: dueWords, allDeckWords: deckWords)
                } else {
                    wordListBody(words: deckWords)
                }
            }
            .background(EnglishPalette.canvas)
            .navigationTitle("单词")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Picker("模式", selection: $bindableStore.vocabStudyMode) {
                        ForEach(VocabStudyMode.allCases) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 168)
                }
            }
        }
    }

    private var deckCategoryStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(VocabDeckCategory.allCases) { cat in
                    let isSelected = store.selectedVocabCategory == cat
                    let total = dataStore.words(in: cat).count
                    let due = dataStore.dueWords(in: cat).count

                    Button {
                        store.selectedVocabCategory = cat
                        store.flashcardRevealed = false
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: cat.icon)
                                .font(.caption.weight(.semibold))
                            VStack(alignment: .leading, spacing: 1) {
                                Text(cat.title)
                                    .font(.subheadline.weight(.semibold))
                                Text("待背 \(due) / 共 \(total)")
                                    .font(.caption2.monospacedDigit())
                                    .opacity(0.82)
                            }
                        }
                        .padding(.horizontal, 13)
                        .padding(.vertical, 9)
                        .background(isSelected ? EnglishPalette.accent : EnglishPalette.surface)
                        .foregroundStyle(isSelected ? .white : EnglishPalette.ink)
                        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .strokeBorder(isSelected ? EnglishPalette.accent : EnglishPalette.border(for: colorScheme), lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func flashcardDeckBody(category: VocabDeckCategory, dueWords: [VocabWord], allDeckWords: [VocabWord]) -> some View {
        ScrollView {
            VStack(spacing: 18) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(category.subtitle)
                            .font(.caption)
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        Text("今日学习进度：\(min(dataStore.todayActivityCount, dataStore.dailyWordGoal)) / \(dataStore.dailyWordGoal) 词")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(EnglishPalette.ink)
                    }
                    Spacer()
                    ProgressView(
                        value: Double(min(dataStore.todayActivityCount, dataStore.dailyWordGoal)),
                        total: Double(max(dataStore.dailyWordGoal, 1))
                    )
                    .tint(EnglishPalette.accent)
                    .frame(width: 110)
                }
                .padding(14)
                .frame(maxWidth: 680)
                .englishFlatCard(cornerRadius: 12)

                if let current = dueWords.first ?? allDeckWords.first {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack {
                            Text(category.title)
                                .font(.caption.weight(.bold))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(EnglishPalette.accent.opacity(0.15))
                                .foregroundStyle(EnglishPalette.accent)
                                .clipShape(Capsule())

                            if dueWords.isEmpty {
                                Text("今日待复习已清零 · 超额巩固中")
                                    .font(.caption)
                                    .foregroundStyle(.green)
                            }

                            Spacer()

                            Button {
                                dataStore.toggleStar(wordId: current.id)
                            } label: {
                                Image(systemName: current.isStarred ? "star.fill" : "star")
                                    .foregroundStyle(current.isStarred ? EnglishPalette.accent : .secondary)
                            }
                            .buttonStyle(.plain)
                        }

                        VStack(spacing: 8) {
                            Text(current.lemma)
                                .font(.system(size: 36, weight: .bold, design: .serif))
                                .foregroundStyle(EnglishPalette.ink)
                            if !current.phonetic.isEmpty {
                                Text(current.phonetic)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 18)

                        if store.flashcardRevealed {
                            Divider()

                            Text(current.briefDefinition)
                                .font(.headline)
                                .foregroundStyle(EnglishPalette.ink)

                            if !current.examNote.isEmpty {
                                HStack(alignment: .top, spacing: 8) {
                                    Image(systemName: "lightbulb.fill")
                                        .font(.caption)
                                        .foregroundStyle(EnglishPalette.accent)
                                        .padding(.top, 2)
                                    Text(current.examNote)
                                        .font(.caption.weight(.medium))
                                        .foregroundStyle(EnglishPalette.ink)
                                }
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(EnglishPalette.accent.opacity(0.11))
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                            }

                            if !current.occurrences.isEmpty {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text("考纲与真题语境例句（\(current.occurrences.count)）")
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(EnglishPalette.accent)

                                    ForEach(current.occurrences) { occ in
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(occ.sentenceText)
                                                .font(.subheadline)
                                                .foregroundStyle(EnglishPalette.ink)
                                            Text(occ.sentenceTranslation)
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                        .padding(10)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .background(EnglishPalette.canvas)
                                        .clipShape(RoundedRectangle(cornerRadius: 8))
                                    }
                                }
                            }

                            HStack(spacing: 10) {
                                gradeButton("重来", subtitle: "30分钟", grade: 1, color: .red, wordId: current.id)
                                gradeButton("困难", subtitle: "1天", grade: 2, color: .orange, wordId: current.id)
                                gradeButton("良好", subtitle: "按记忆曲线", grade: 3, color: EnglishPalette.accent, wordId: current.id)
                                gradeButton("轻松", subtitle: "拉长间隔", grade: 4, color: .green, wordId: current.id)
                            }
                            .padding(.top, 6)
                        } else {
                            Button {
                                withAnimation(.easeInOut(duration: 0.18)) {
                                    store.flashcardRevealed = true
                                }
                            } label: {
                                Text("点击查看释义、考点辨析与真题例句")
                                    .font(.subheadline.weight(.semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 13)
                                    .background(EnglishPalette.accent)
                                    .foregroundStyle(.white)
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(22)
                    .frame(maxWidth: 680)
                    .englishFlatCard(cornerRadius: 16)
                } else {
                    ContentUnavailableView(
                        "该词库暂无词条",
                        systemImage: "bookmark.slash",
                        description: Text(category == .collected ? "在“题库”做完阅读进入复盘态后，点击任意生词即可连同真题原句收入此处。" : "暂无匹配的搜索词条")
                    )
                    .padding(.top, 48)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity)
        }
    }

    private func wordListBody(words: [VocabWord]) -> some View {
        @Bindable var bindableStore = store
        return VStack(spacing: 10) {
            HStack(spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField("搜索单词或中文释义...", text: $bindableStore.vocabSearchText)
                        .autocorrectionDisabled()
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .englishFlatCard(cornerRadius: 9)

                Button {
                    store.maskDefinitionsInList.toggle()
                    store.revealedListWordIds.removeAll()
                } label: {
                    Label(store.maskDefinitionsInList ? "已遮罩释义" : "遮罩自测", systemImage: store.maskDefinitionsInList ? "eye.slash.fill" : "eye")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 11)
                        .padding(.vertical, 9)
                        .englishFlatCard(cornerRadius: 9, isHighlighted: store.maskDefinitionsInList)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)

            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(words) { word in
                        let showDef = !store.maskDefinitionsInList || store.revealedListWordIds.contains(word.id)
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(word.lemma)
                                    .font(.system(size: 18, weight: .bold, design: .serif))
                                    .foregroundStyle(EnglishPalette.ink)
                                if !word.phonetic.isEmpty {
                                    Text(word.phonetic)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                if word.isMastered {
                                    Text("已掌握")
                                        .font(.caption2.weight(.semibold))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.green.opacity(0.16))
                                        .foregroundStyle(.green)
                                        .clipShape(Capsule())
                                }
                                Button {
                                    dataStore.toggleStar(wordId: word.id)
                                } label: {
                                    Image(systemName: word.isStarred ? "star.fill" : "star")
                                        .font(.caption)
                                        .foregroundStyle(word.isStarred ? EnglishPalette.accent : .secondary)
                                }
                                .buttonStyle(.plain)
                            }

                            Text(word.briefDefinition)
                                .font(.subheadline)
                                .foregroundStyle(EnglishPalette.ink)
                                .blur(radius: showDef ? 0 : 5)
                                .onTapGesture {
                                    if store.maskDefinitionsInList {
                                        store.toggleWordRowReveal(word.id)
                                    }
                                }

                            if !word.examNote.isEmpty && showDef {
                                Text(word.examNote)
                                    .font(.caption)
                                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                            }
                        }
                        .padding(14)
                        .englishFlatCard(cornerRadius: 12)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 20)
            }
        }
    }

    private func gradeButton(_ title: String, subtitle: String, grade: Int, color: Color, wordId: String) -> some View {
        Button {
            dataStore.reviewWord(id: wordId, grade: grade)
            store.flashcardRevealed = false
        } label: {
            VStack(spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.bold))
                Text(subtitle)
                    .font(.caption2)
                    .opacity(0.8)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9)
            .background(color.opacity(0.15))
            .foregroundStyle(color)
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}
