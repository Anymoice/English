import SwiftUI

struct VocabTabView: View {
    @Environment(LibraryStore.self) private var library
    @Environment(EnglishDataStore.self) private var dataStore
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        @Bindable var bindableLibrary = library

        NavigationStack {
            VStack(spacing: 0) {
                topSearchHeaderBar(bindableLibrary: bindableLibrary)

                if !library.homeQuickLookupText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    quickDictionaryResultsList
                } else {
                    minimalCheckInHomeBody
                }
            }
            .background(EnglishPalette.canvas)
            #if os(iOS)
            .toolbar(.hidden, for: .navigationBar)
            #endif
            .navigationDestination(isPresented: $bindableLibrary.showingVocabDesk) {
                VocabDeskView()
            }
            .navigationDestination(item: $bindableLibrary.inspectingBook) { book in
                WordBookDetailView(book: book)
            }
        }
        #if os(iOS)
        .fullScreenCover(item: $bindableLibrary.activeStudySession) { session in
            VocabStudySessionView(session: session) {
                library.activeStudySession = nil
            }
        }
        #else
        .sheet(item: $bindableLibrary.activeStudySession) { session in
            VocabStudySessionView(session: session) {
                library.activeStudySession = nil
            }
            .frame(minWidth: 680, minHeight: 540)
        }
        #endif
    }

    // MARK: - Top Bar (IMG_1183: Left Desk Grid Button + Center Lookup Capsule + Right Starred/Collected Book)
    private func topSearchHeaderBar(@Bindable bindableLibrary: LibraryStore) -> some View {
        HStack(spacing: 12) {
            Button {
                library.selectedVocabStage = dataStore.activeBook.stage == .collected ? .kaoyan : dataStore.activeBook.stage
                library.showingVocabDesk = true
            } label: {
                Image(systemName: "square.grid.2x2")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(EnglishPalette.ink)
                    .frame(width: 38, height: 38)
            }
            .buttonStyle(.plain)

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))

                TextField("输入想查词或检索词库的中英文", text: $bindableLibrary.homeQuickLookupText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 14))

                if !library.homeQuickLookupText.isEmpty {
                    Button {
                        library.homeQuickLookupText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 14))
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(EnglishPalette.subtleFill(for: colorScheme))
            .clipShape(Capsule())

            Button {
                library.bookDetailSearchText = ""
                library.inspectingBook = VocabBookMeta.collectedBook
            } label: {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: "bookmark")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(EnglishPalette.ink)
                        .frame(width: 38, height: 38)

                    if !dataStore.starredOrCollectedWords.isEmpty {
                        Circle()
                            .fill(EnglishPalette.logoBrown(for: colorScheme))
                            .frame(width: 7, height: 7)
                            .offset(x: -6, y: 7)
                    }
                }
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 10)
    }

    // MARK: - Spacious Minimal Home Body (IMG_1183 Layout in Monochrome + Brown Micro-Accent)
    private var minimalCheckInHomeBody: some View {
        let book = dataStore.activeBook
        let stats = dataStore.detailedStats(forBook: book.id)
        let newQuota = min(dataStore.dailyWordGoal, max(stats.unlearned, dataStore.todayNewLearnedCount))

        return ScrollView(showsIndicators: false) {
            VStack(spacing: 0) {
                Spacer().frame(height: 54)

                // Check-in Days Hero
                VStack(spacing: 10) {
                    HStack(spacing: 5) {
                        Text("已打卡天数")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        Image(systemName: "bookmark.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                    }

                    Text("\(dataStore.activeStudyDaysCount)")
                        .font(.system(size: 64, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(EnglishPalette.ink)
                }

                Spacer().frame(height: 62)

                // Current WordBook Card (Tap title -> 书桌 Desk, Tap 词表 -> Word List)
                VStack(alignment: .leading, spacing: 18) {
                    HStack(alignment: .center) {
                        Button {
                            library.selectedVocabStage = book.stage == .collected ? .kaoyan : book.stage
                            library.showingVocabDesk = true
                        } label: {
                            HStack(spacing: 5) {
                                Text(book.title)
                                    .font(.system(size: 17.5, weight: .bold))
                                    .foregroundStyle(EnglishPalette.ink)
                                    .lineLimit(1)
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                            }
                        }
                        .buttonStyle(.plain)

                        Spacer()

                        Button {
                            library.bookDetailSearchText = ""
                            library.inspectingBook = book
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "text.book.closed")
                                    .font(.system(size: 13, weight: .semibold))
                                Text("词表")
                                    .font(.system(size: 14, weight: .semibold))
                            }
                            .foregroundStyle(EnglishPalette.ink)
                        }
                        .buttonStyle(.plain)
                    }

                    VStack(spacing: 8) {
                        HStack {
                            Text("已学 \(stats.learnedPercentageText)")
                                .font(.system(size: 12.5, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(EnglishPalette.ink)
                            Spacer()
                            Text("\(stats.learnedTotal)/\(stats.total) 词")
                                .font(.system(size: 12.5))
                                .monospacedDigit()
                                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        }

                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule()
                                    .fill(EnglishPalette.subtleFill(for: colorScheme))
                                Capsule()
                                    .fill(EnglishPalette.logoBrown(for: colorScheme))
                                    .frame(width: max(stats.learnedTotal > 0 ? 6 : 2, geo.size.width * stats.learnedRatio))
                            }
                        }
                        .frame(height: 4.5)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 20)
                .englishFlatCard(cornerRadius: 18)
                .padding(.horizontal, 20)

                Spacer().frame(height: 48)

                // Today's New vs Review Counts
                HStack(spacing: 34) {
                    HStack(spacing: 8) {
                        Text("新学词")
                            .font(.system(size: 13.5))
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        Text("\(dataStore.todayNewLearnedCount)/\(max(newQuota, dataStore.dailyWordGoal))")
                            .font(.system(size: 15.5, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(EnglishPalette.ink)
                    }

                    HStack(spacing: 8) {
                        Text("复习词")
                            .font(.system(size: 13.5))
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        Text("\(dataStore.todayReviewedCount)/\(dataStore.todayReviewedCount + stats.dueReview)")
                            .font(.system(size: 15.5, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(EnglishPalette.ink)
                    }
                }

                Spacer().frame(height: 28)

                // Large Pill Primary CTA Button ("开始学习")
                Button {
                    library.startVocabStudySession(for: book, dataStore: dataStore)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "arrow.right.circle")
                            .font(.system(size: 19, weight: .semibold))
                        Text(stats.total == 0 ? "前往书桌选书" : "开始学习")
                            .font(.system(size: 18, weight: .bold))
                    }
                    .frame(maxWidth: 310)
                    .frame(height: 54)
                    .background(EnglishPalette.ink)
                    .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                    .clipShape(Capsule())
                }
                .buttonStyle(EnglishPressButtonStyle())
                .simultaneousGesture(TapGesture().onEnded {
                    if stats.total == 0 {
                        library.showingVocabDesk = true
                    }
                })

                Spacer().frame(height: 18)

                HStack(spacing: 6) {
                    Circle()
                        .fill(EnglishPalette.logoBrown(for: colorScheme))
                        .frame(width: 5.5, height: 5.5)
                    Text("轻触上方词书名或左上角图标可进入「书桌」切换阶段词书与短语")
                        .font(.system(size: 11.5))
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                }
                .padding(.bottom, 32)
            }
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - Instant Top Search Lookup Overlay
    private var quickDictionaryResultsList: some View {
        let hits = dataStore.globalSearchWords(library.homeQuickLookupText)
        let fallback = DictionaryLookupService.lookup(
            token: library.homeQuickLookupText,
            inSentence: library.homeQuickLookupText
        )

        return ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                if hits.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(fallback.lemma)
                            .font(.system(size: 20, weight: .bold, design: .serif))
                        Text(fallback.definition)
                            .font(.subheadline)
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .englishFlatCard(cornerRadius: 14)
                } else {
                    Text("词库与短语检索结果 (\(hits.count))")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        .padding(.horizontal, 4)

                    ForEach(hits) { word in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(word.lemma)
                                    .font(.system(size: 18, weight: .bold, design: .serif))
                                    .foregroundStyle(EnglishPalette.ink)
                                if !word.phonetic.isEmpty {
                                    Text(word.phonetic)
                                        .font(.caption)
                                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                }
                                Spacer()
                                Button {
                                    dataStore.toggleStar(wordId: word.id)
                                } label: {
                                    Image(systemName: word.isStarred ? "bookmark.fill" : "bookmark")
                                        .font(.caption)
                                        .foregroundStyle(word.isStarred ? EnglishPalette.logoBrown(for: colorScheme) : .secondary)
                                }
                                .buttonStyle(.plain)
                            }
                            Text(word.briefDefinition)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(EnglishPalette.ink)
                            if !word.examNote.isEmpty {
                                Text(word.examNote)
                                    .font(.caption)
                                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                            }
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .englishFlatCard(cornerRadius: 14)
                    }
                }
            }
            .padding(16)
        }
    }
}

// MARK: - 书桌 (VocabDeskView — IMG_1184 "单词书" & IMG_1185 "短语" in Monochrome + Logo Brown)

struct VocabDeskView: View {
    @Environment(LibraryStore.self) private var library
    @Environment(EnglishDataStore.self) private var dataStore
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        @Bindable var bindableLibrary = library

        VStack(spacing: 0) {
            deskTopUnderlineTabs

            ScrollView {
                if library.deskTopTab == .wordBooks {
                    wordBooksDeskBody
                } else {
                    phrasesDeskBody
                }
            }
        }
        .background(EnglishPalette.canvas)
        .navigationTitle("书桌")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .alert("确定清空当前词书背诵进度？", isPresented: $bindableLibrary.showingResetBookAlert) {
            Button("取消", role: .cancel) {}
            Button("重新学习", role: .destructive) {
                dataStore.resetBookProgress(bookId: dataStore.activeBook.id)
            }
        } message: {
            Text("将把《\(dataStore.activeBook.title)》的所有词条重置为未学状态。")
        }
        .sheet(isPresented: $bindableLibrary.showingMasteryDistribution) {
            MasteryDistributionSheet(book: dataStore.activeBook)
                .presentationDetents([.medium])
        }
    }

    private var deskTopUnderlineTabs: some View {
        HStack(spacing: 28) {
            ForEach(VocabDeskTopTab.allCases) { tab in
                let active = library.deskTopTab == tab
                Button {
                    withAnimation(.easeOut(duration: 0.16)) {
                        library.deskTopTab = tab
                    }
                } label: {
                    VStack(spacing: 6) {
                        Text(tab.rawValue)
                            .font(.system(size: 18, weight: active ? .bold : .regular))
                            .foregroundStyle(active ? EnglishPalette.ink : EnglishPalette.mutedInk(for: colorScheme))

                        Capsule()
                            .fill(active ? EnglishPalette.logoBrown(for: colorScheme) : Color.clear)
                            .frame(width: 26, height: 3.5)
                    }
                }
                .buttonStyle(.plain)
            }
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 6)
        .background(EnglishPalette.canvas)
    }

    // MARK: - Desk Tab 1: 单词书 (IMG_1184)
    private var wordBooksDeskBody: some View {
        let currentBook = dataStore.activeBook
        let stats = dataStore.detailedStats(forBook: currentBook.id)

        return VStack(alignment: .leading, spacing: 16) {
            // 1. 正在学习 Card
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("正在学习")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(EnglishPalette.ink)
                    Spacer()
                    Menu {
                        ForEach(VocabStage.standardStages) { st in
                            Section(st.rawValue) {
                                ForEach(dataStore.wordBooks(for: st)) { b in
                                    Button(b.title) {
                                        dataStore.setActiveBook(b.id)
                                        library.selectedVocabStage = st
                                    }
                                }
                            }
                        }
                    } label: {
                        Text("+ 换本词书")
                            .font(.system(size: 12.5, weight: .semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                            .overlay(
                                Capsule()
                                    .strokeBorder(EnglishPalette.logoBrown(for: colorScheme).opacity(0.6), lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                }

                HStack(alignment: .top, spacing: 14) {
                    deskBookCover(book: currentBook, width: 76, height: 102, isCurrent: true)

                    VStack(alignment: .leading, spacing: 7) {
                        Text(currentBook.title)
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(EnglishPalette.ink)

                        Text(currentBook.subtitle)
                            .font(.system(size: 12.5))
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                            .lineLimit(2)

                        Spacer(minLength: 4)

                        HStack {
                            Text("已学: \(stats.learnedTotal)/\(stats.total) 词")
                                .font(.system(size: 12))
                                .monospacedDigit()
                                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))

                            Spacer()

                            Button {
                                library.bookDetailSearchText = ""
                                library.inspectingBook = currentBook
                            } label: {
                                Text("查看词表")
                                    .font(.system(size: 12, weight: .semibold))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(EnglishPalette.subtleFill(for: colorScheme))
                                    .foregroundStyle(EnglishPalette.ink)
                                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }

                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(EnglishPalette.subtleFill(for: colorScheme))
                                Capsule()
                                    .fill(EnglishPalette.logoBrown(for: colorScheme))
                                    .frame(width: max(stats.learnedTotal > 0 ? 6 : 2, geo.size.width * stats.learnedRatio))
                            }
                        }
                        .frame(height: 4)
                    }
                }
            }
            .padding(18)
            .englishFlatCard(cornerRadius: 18)

            // 2. 每日任务量 & 智能出词 Card
            VStack(alignment: .leading, spacing: 14) {
                Menu {
                    ForEach([15, 25, 30, 50, 80, 120], id: \.self) { quota in
                        Button("每日新学 \(quota) 词（建议复习 \(quota * 3) 词）") {
                            dataStore.updatePreferences(dailyGoal: quota)
                        }
                    }
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 5) {
                            HStack(spacing: 8) {
                                Text("每日任务量")
                                    .font(.system(size: 15.5, weight: .bold))
                                    .foregroundStyle(EnglishPalette.ink)
                                Text(stats.dueReview == 0 ? "当前无积压复习" : "待复习 \(stats.dueReview)")
                                    .font(.system(size: 11, weight: .semibold))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 4)
                                            .strokeBorder(EnglishPalette.logoBrown(for: colorScheme).opacity(0.5), lineWidth: 0.8)
                                    )
                            }
                            Text("新词: \(dataStore.dailyWordGoal)   待复习词: \(stats.dueReview)   复习比例: 1:3")
                                .font(.system(size: 12.5))
                                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                    }
                }
                .buttonStyle(.plain)

                Divider()

                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("智能出词")
                            .font(.system(size: 15.5, weight: .bold))
                            .foregroundStyle(EnglishPalette.ink)
                        Text(dataStore.smartWordOrderEnabled ? "已开启，根据 FSRS 遗忘风险动态排布词汇顺序" : "已关闭，按字母表固定顺序背诵")
                            .font(.system(size: 12.5))
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                    }
                    Spacer()
                    Toggle(
                        "",
                        isOn: Binding(
                            get: { dataStore.smartWordOrderEnabled },
                            set: { dataStore.updatePreferences(smartOrder: $0) }
                        )
                    )
                    .labelsHidden()
                    .tint(EnglishPalette.logoBrown(for: colorScheme))
                }
            }
            .padding(18)
            .englishFlatCard(cornerRadius: 18)

            // 3. Four Quick Tool Icons Row (极速刷词 / 熟练度分布 / 重新学习 / 生词收藏)
            HStack(spacing: 0) {
                deskQuickToolItem(symbol: "bolt.doc.fill", title: "极速刷词", highlightBrown: false) {
                    library.maskDefinitionsInBookList = true
                    library.revealedListWordIds.removeAll()
                    library.inspectingBook = currentBook
                }
                deskQuickToolItem(symbol: "chart.pie.fill", title: "熟练度分布", highlightBrown: true) {
                    library.showingMasteryDistribution = true
                }
                deskQuickToolItem(symbol: "arrow.triangle.2.circlepath", title: "重新学习", highlightBrown: false) {
                    library.showingResetBookAlert = true
                }
                deskQuickToolItem(symbol: "bookmark.square.fill", title: "生词收藏", highlightBrown: false) {
                    library.bookDetailSearchText = ""
                    library.inspectingBook = VocabBookMeta.collectedBook
                }
            }
            .padding(.vertical, 16)
            .englishFlatCard(cornerRadius: 18)

            // 4. Segmented Scope Switcher (阶段词书库 | 自定义生词本)
            HStack(spacing: 4) {
                ForEach(VocabDeskShelfScope.allCases) { scope in
                    let active = library.deskShelfScope == scope
                    Button {
                        withAnimation(.easeOut(duration: 0.16)) {
                            library.deskShelfScope = scope
                        }
                    } label: {
                        Text(scope.rawValue)
                            .font(.system(size: 14, weight: active ? .bold : .medium))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(active ? EnglishPalette.surface : Color.clear)
                            .foregroundStyle(active ? EnglishPalette.ink : EnglishPalette.mutedInk(for: colorScheme))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(4)
            .background(EnglishPalette.subtleFill(for: colorScheme))
            .clipShape(Capsule())

            // 5. Stage Selector + Categorized Book Cards
            if library.deskShelfScope == .official {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(VocabStage.standardStages) { stage in
                            let selected = library.selectedVocabStage == stage
                            Button {
                                withAnimation(.easeOut(duration: 0.15)) {
                                    library.selectedVocabStage = stage
                                }
                            } label: {
                                Text(stage.rawValue)
                                    .font(.system(size: 13.5, weight: selected ? .bold : .regular))
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 7.5)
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

                ForEach(dataStore.wordBooks(for: library.selectedVocabStage)) { book in
                    shelfBookCard(book: book)
                }
            } else {
                shelfBookCard(book: VocabBookMeta.collectedBook)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 32)
    }

    // MARK: - Desk Tab 2: 短语 (IMG_1185)
    private var phrasesDeskBody: some View {
        let activeWordBook = dataStore.activeBook
        let pairedPhraseBook = dataStore.pairedPhraseBookForActiveBook ?? dataStore.phraseBooksOnly.first!
        let samplePhrase = dataStore.words(inBook: pairedPhraseBook.id).first

        return VStack(alignment: .leading, spacing: 20) {
            // 1. 背单词书 · 配套短语 Pairing Card
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("背单词书 · 配套短语")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(EnglishPalette.ink)
                    Text("轻松记认 · 无惧长句阅读")
                        .font(.system(size: 12.5))
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                }

                VStack(spacing: 14) {
                    HStack(spacing: 14) {
                        deskBookCover(book: activeWordBook, width: 82, height: 112, isCurrent: true)

                        Image(systemName: "plus")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))

                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 5) {
                                RoundedRectangle(cornerRadius: 1)
                                    .fill(EnglishPalette.logoBrown(for: colorScheme))
                                    .frame(width: 2.5, height: 11)
                                Text("配套高频短语")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                            }

                            Text(samplePhrase?.lemma ?? "be subject to")
                                .font(.system(size: 15, weight: .bold, design: .serif))
                                .foregroundStyle(EnglishPalette.ink)

                            Text(samplePhrase?.briefDefinition ?? "受制于；须经……批准")
                                .font(.system(size: 12))
                                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                .lineLimit(1)

                            if let occ = samplePhrase?.occurrences.first {
                                Text(occ.sentenceText)
                                    .font(.system(size: 11, design: .serif))
                                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                    .lineLimit(2)
                            }
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(EnglishPalette.subtleFill(for: colorScheme))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }

                    HStack(spacing: 10) {
                        Button {
                            library.bookDetailSearchText = ""
                            library.inspectingBook = pairedPhraseBook
                        } label: {
                            Text("查看短语词表")
                                .font(.system(size: 13.5, weight: .semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(EnglishPalette.subtleFill(for: colorScheme))
                                .foregroundStyle(EnglishPalette.ink)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(EnglishPressButtonStyle())

                        Button {
                            library.startVocabStudySession(for: pairedPhraseBook, dataStore: dataStore)
                        } label: {
                            Text("开始背配套短语")
                                .font(.system(size: 13.5, weight: .bold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(EnglishPalette.ink)
                                .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                                .clipShape(Capsule())
                        }
                        .buttonStyle(EnglishPressButtonStyle())
                    }
                }
                .padding(16)
                .englishFlatCard(cornerRadius: 18)
            }

            // 2. 单独背短语 Grid Showcase
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("单独背短语")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(EnglishPalette.ink)
                    Text("完形固定搭配 · 提升翻译写作")
                        .font(.system(size: 12.5))
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                }

                LazyVGrid(
                    columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)],
                    spacing: 12
                ) {
                    ForEach(dataStore.phraseBooksOnly) { pBook in
                        phraseBookGridCard(pBook)
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 32)
    }

    private func phraseBookGridCard(_ book: VocabBookMeta) -> some View {
        let stats = dataStore.detailedStats(forBook: book.id)
        let isCurrent = dataStore.activeBook.id == book.id

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                Text(book.stage.shortTitle)
                    .font(.system(size: 10.5, weight: .bold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(EnglishPalette.ink)
                    .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                Spacer()
                if isCurrent {
                    EnglishBrownBookmarkRibbon(width: 11, height: 15)
                }
            }

            Text(book.title)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(EnglishPalette.ink)
                .lineLimit(2)
                .frame(minHeight: 38, alignment: .topLeading)

            Text("\(stats.learnedTotal)/\(stats.total) 短语")
                .font(.system(size: 11.5))
                .monospacedDigit()
                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))

            HStack(spacing: 6) {
                Button {
                    library.bookDetailSearchText = ""
                    library.inspectingBook = book
                } label: {
                    Text("词表")
                        .font(.system(size: 12, weight: .semibold))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .background(EnglishPalette.subtleFill(for: colorScheme))
                        .foregroundStyle(EnglishPalette.ink)
                        .clipShape(RoundedRectangle(cornerRadius: 7))
                }
                .buttonStyle(.plain)

                Button {
                    library.startVocabStudySession(for: book, dataStore: dataStore)
                } label: {
                    Text("开背")
                        .font(.system(size: 12, weight: .bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(EnglishPalette.ink)
                        .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                        .clipShape(RoundedRectangle(cornerRadius: 7))
                }
                .buttonStyle(EnglishPressButtonStyle())
            }
        }
        .padding(14)
        .englishFlatCard(cornerRadius: 16, highlightBorder: isCurrent)
    }

    private func shelfBookCard(book: VocabBookMeta) -> some View {
        let isCurrent = dataStore.activeBook.id == book.id
        let stats = dataStore.detailedStats(forBook: book.id)

        return HStack(spacing: 14) {
            deskBookCover(book: book, width: 60, height: 80, isCurrent: isCurrent)

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(book.tag)
                        .font(.system(size: 10.5, weight: .semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(EnglishPalette.subtleFill(for: colorScheme))
                        .foregroundStyle(EnglishPalette.ink)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                    Text("\(stats.total) 词")
                        .font(.system(size: 11.5))
                        .monospacedDigit()
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                }

                Text(book.title)
                    .font(.system(size: 15.5, weight: .bold))
                    .foregroundStyle(EnglishPalette.ink)
                    .lineLimit(1)

                Text(book.subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            VStack(spacing: 6) {
                Button {
                    dataStore.setActiveBook(book.id)
                } label: {
                    Text(isCurrent ? "正在学" : "设为在学")
                        .font(.system(size: 12, weight: .bold))
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6.5)
                        .background(isCurrent ? EnglishPalette.logoBrownSoft(for: colorScheme) : EnglishPalette.ink)
                        .foregroundStyle(isCurrent ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.invertedInk(for: colorScheme))
                        .clipShape(Capsule())
                }
                .buttonStyle(EnglishPressButtonStyle())

                Button {
                    library.bookDetailSearchText = ""
                    library.inspectingBook = book
                } label: {
                    Text("查看词表")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .englishFlatCard(cornerRadius: 16, highlightBorder: isCurrent)
    }

    private func deskQuickToolItem(symbol: String, title: String, highlightBrown: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(highlightBrown ? EnglishPalette.logoBrownSoft(for: colorScheme) : EnglishPalette.subtleFill(for: colorScheme))
                    .frame(width: 44, height: 44)
                    .overlay {
                        Image(systemName: symbol)
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(highlightBrown ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.ink)
                    }
                Text(title)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(EnglishPalette.ink)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(EnglishPressButtonStyle())
    }

    private func deskBookCover(book: VocabBookMeta, width: CGFloat, height: CGFloat, isCurrent: Bool) -> some View {
        ZStack(alignment: .topTrailing) {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(EnglishPalette.subtleFill(for: colorScheme))
                .frame(width: width, height: height)
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(EnglishPalette.border(for: colorScheme), lineWidth: 0.6)
                )
                .overlay(alignment: .leading) {
                    Rectangle()
                        .fill(EnglishPalette.ink.opacity(0.14))
                        .frame(width: 3.5)
                        .padding(.vertical, 6)
                        .padding(.leading, 5)
                }
                .overlay(alignment: .bottomLeading) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(book.stage.coverCode)
                            .font(.system(size: 13, weight: .bold, design: .serif))
                            .foregroundStyle(EnglishPalette.ink)
                        Text(book.kind == .phrase ? "PHRASE" : "VOCAB")
                            .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        Rectangle()
                            .fill(isCurrent ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.ink.opacity(0.45))
                            .frame(width: 20, height: 2)
                    }
                    .padding(.leading, 12)
                    .padding(.bottom, 9)
                }

            if isCurrent {
                EnglishBrownBookmarkRibbon(width: 11, height: 15)
                    .offset(x: -5, y: -1)
            }
        }
    }
}

struct MasteryDistributionSheet: View {
    let book: VocabBookMeta
    @Environment(EnglishDataStore.self) private var dataStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let stats = dataStore.detailedStats(forBook: book.id)

        NavigationStack {
            VStack(alignment: .leading, spacing: 18) {
                Text(book.title)
                    .font(.headline.weight(.bold))

                distRow(label: "未学习新词", count: stats.unlearned, total: stats.total, color: EnglishPalette.mutedInk(for: colorScheme))
                distRow(label: "记忆巩固中", count: stats.learning, total: stats.total, color: EnglishPalette.ink)
                distRow(label: "已深度牢记", count: stats.mastered, total: stats.total, color: EnglishPalette.logoBrown(for: colorScheme))

                Spacer()
            }
            .padding(20)
            .background(EnglishPalette.canvas)
            .navigationTitle("熟练度分布")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }

    private func distRow(label: String, count: Int, total: Int, color: Color) -> some View {
        let ratio = total > 0 ? Double(count) / Double(total) : 0
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(label).font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(count) 词 (\(Int((ratio * 100).rounded()))%)")
                    .font(.caption.monospacedDigit().weight(.bold))
                    .foregroundStyle(color)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(EnglishPalette.subtleFill(for: colorScheme))
                    Capsule().fill(color).frame(width: max(count > 0 ? 6 : 0, geo.size.width * ratio))
                }
            }
            .frame(height: 7)
        }
        .padding(14)
        .englishFlatCard(cornerRadius: 12)
    }
}

// MARK: - WordBookDetailView & VocabStudySessionView

struct WordBookDetailView: View {
    let book: VocabBookMeta

    @Environment(LibraryStore.self) private var library
    @Environment(EnglishDataStore.self) private var dataStore
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        @Bindable var bindableLibrary = library
        let stats = dataStore.detailedStats(forBook: book.id)
        let bookWords = dataStore.words(inBook: book.id, searchText: library.bookDetailSearchText)
        let isCurrent = dataStore.activeBook.id == book.id

        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("\(book.stage.rawValue) · \(book.level)")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                            Text(book.title)
                                .font(.title3.weight(.bold))
                                .foregroundStyle(EnglishPalette.ink)
                        }
                        Spacer()
                        if isCurrent {
                            EnglishBrownBookmarkRibbon(width: 13, height: 18)
                        }
                    }

                    HStack(spacing: 10) {
                        metricCell(title: "总词量", value: "\(stats.total)")
                        metricCell(title: "学习中", value: "\(stats.learning)")
                        metricCell(title: "已牢记", value: "\(stats.mastered)")
                    }

                    HStack(spacing: 10) {
                        if !isCurrent {
                            Button {
                                dataStore.setActiveBook(book.id)
                            } label: {
                                Text("设为正在学")
                                    .font(.subheadline.weight(.semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 11)
                                    .background(EnglishPalette.subtleFill(for: colorScheme))
                                    .foregroundStyle(EnglishPalette.ink)
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(EnglishPressButtonStyle())
                        }

                        Button {
                            library.startVocabStudySession(for: book, dataStore: dataStore)
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "arrow.right.circle.fill")
                                Text("开始学习本册")
                            }
                            .font(.subheadline.weight(.bold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(EnglishPalette.ink.opacity(stats.total == 0 ? 0.35 : 1.0))
                            .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                            .clipShape(Capsule())
                        }
                        .buttonStyle(EnglishPressButtonStyle())
                        .disabled(stats.total == 0)
                    }
                }
                .padding(16)
                .englishFlatCard(cornerRadius: 16)

                HStack(spacing: 10) {
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        TextField("搜索本册单词、短语或考点...", text: $bindableLibrary.bookDetailSearchText)
                            .textFieldStyle(.plain)
                            .font(.subheadline)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .englishFlatCard(cornerRadius: 10)

                    Button {
                        library.maskDefinitionsInBookList.toggle()
                        library.revealedListWordIds.removeAll()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: library.maskDefinitionsInBookList ? "eye.slash.fill" : "eye")
                            Text(library.maskDefinitionsInBookList ? "遮罩中" : "遮罩刷词")
                        }
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(library.maskDefinitionsInBookList ? EnglishPalette.ink : EnglishPalette.surface)
                        .foregroundStyle(library.maskDefinitionsInBookList ? EnglishPalette.invertedInk(for: colorScheme) : EnglishPalette.ink)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(EnglishPalette.border(for: colorScheme), lineWidth: 0.5)
                        )
                    }
                    .buttonStyle(.plain)
                }

                if bookWords.isEmpty {
                    Text(book.id == VocabBookMeta.collectedBook.id
                         ? "在“题库”做完真题进入复盘后，点击任意英文词即可一键收集至此。"
                         : "未找到匹配的词条")
                        .font(.caption)
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 36)
                        .englishFlatCard(cornerRadius: 14)
                } else {
                    VStack(spacing: 9) {
                        ForEach(bookWords) { word in
                            wordRow(word: word)
                        }
                    }
                }
            }
            .padding(16)
        }
        .background(EnglishPalette.canvas)
        .navigationTitle("词表")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    private func metricCell(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
            Text(value)
                .font(.headline.monospacedDigit().weight(.bold))
                .foregroundStyle(EnglishPalette.ink)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(EnglishPalette.subtleFill(for: colorScheme))
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
    }

    private func wordRow(word: VocabWord) -> some View {
        let masked = library.maskDefinitionsInBookList && !library.revealedListWordIds.contains(word.id)
        return VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(word.lemma)
                    .font(.system(size: 17.5, weight: .bold, design: .serif))
                    .foregroundStyle(EnglishPalette.ink)

                if !word.phonetic.isEmpty {
                    Text(word.phonetic)
                        .font(.caption)
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                }

                Spacer()

                Button {
                    dataStore.toggleStar(wordId: word.id)
                } label: {
                    Image(systemName: word.isStarred ? "bookmark.fill" : "bookmark")
                        .font(.caption)
                        .foregroundStyle(word.isStarred ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.mutedInk(for: colorScheme))
                }
                .buttonStyle(.plain)
            }

            Text(word.briefDefinition)
                .font(.subheadline)
                .foregroundStyle(EnglishPalette.ink)
                .blur(radius: masked ? 6 : 0)
                .overlay(alignment: .leading) {
                    if masked {
                        Text("轻触显影释义")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                    }
                }

            if !masked, !word.examNote.isEmpty {
                Text(word.examNote)
                    .font(.caption)
                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
            }
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .englishFlatCard(cornerRadius: 12)
        .contentShape(Rectangle())
        .onTapGesture {
            if library.maskDefinitionsInBookList {
                library.toggleWordRowReveal(word.id)
            }
        }
    }
}

struct VocabStudySessionView: View {
    var session: VocabStudySessionController
    var onClose: () -> Void

    @Environment(EnglishDataStore.self) private var dataStore
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 0) {
            topSessionBar

            if session.isFinished {
                sessionCompletedView
            } else if let wordId = session.currentWordId,
                      let word = dataStore.vocabWords.first(where: { $0.id == wordId }) {
                activeFlashcardBody(word: word)
            } else {
                sessionCompletedView
            }
        }
        .background(EnglishPalette.canvas)
    }

    private var topSessionBar: some View {
        VStack(spacing: 10) {
            HStack {
                Button(action: onClose) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(EnglishPalette.ink)
                }
                .buttonStyle(.plain)

                Spacer()

                Text(session.book.title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                    .lineLimit(1)

                Spacer()

                Text("\(min(session.currentIndex + 1, session.wordIds.count))/\(session.wordIds.count)")
                    .font(.caption.monospacedDigit().weight(.bold))
                    .foregroundStyle(EnglishPalette.ink)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(EnglishPalette.subtleFill(for: colorScheme))
                    Capsule()
                        .fill(EnglishPalette.logoBrown(for: colorScheme))
                        .frame(width: max(6, geo.size.width * session.progressFraction))
                }
            }
            .frame(height: 4)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .background(EnglishPalette.surface)
        .overlay(alignment: .bottom) { Divider() }
    }

    private func activeFlashcardBody(word: VocabWord) -> some View {
        VStack(spacing: 16) {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    HStack {
                        Text(word.reviewCount == 0 ? "新学" : "复习 · 已背 \(word.reviewCount) 次")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(EnglishPalette.subtleFill(for: colorScheme))
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                            .clipShape(Capsule())

                        Spacer()

                        Button {
                            dataStore.markWordMastered(id: word.id)
                            session.advance(requeueCurrent: false)
                        } label: {
                            Label("太简单·标熟", systemImage: "checkmark.circle")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        }
                        .buttonStyle(.plain)

                        Button {
                            dataStore.toggleStar(wordId: word.id)
                        } label: {
                            Image(systemName: word.isStarred ? "bookmark.fill" : "bookmark")
                                .font(.subheadline)
                                .foregroundStyle(word.isStarred ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.mutedInk(for: colorScheme))
                        }
                        .buttonStyle(.plain)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text(word.lemma)
                            .font(.system(size: 36, weight: .bold, design: .serif))
                            .foregroundStyle(EnglishPalette.ink)

                        if !word.phonetic.isEmpty {
                            Text(word.phonetic)
                                .font(.system(size: 16))
                                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        }
                    }

                    if let firstOcc = word.occurrences.first {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("真题语境例句")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                            Text(firstOcc.sentenceText)
                                .font(.system(size: 17.5, weight: .regular, design: .serif))
                                .lineSpacing(5)
                                .foregroundStyle(EnglishPalette.ink)

                            if session.isRevealed {
                                Text(firstOcc.sentenceTranslation)
                                    .font(.system(size: 14.5))
                                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                    .padding(.top, 2)
                            }
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(EnglishPalette.subtleFill(for: colorScheme))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }

                    if session.isRevealed {
                        Divider()

                        VStack(alignment: .leading, spacing: 14) {
                            VStack(alignment: .leading, spacing: 5) {
                                Text("核心词义")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                Text(word.briefDefinition)
                                    .font(.system(size: 21, weight: .bold))
                                    .foregroundStyle(EnglishPalette.ink)
                            }

                            if !word.examNote.isEmpty {
                                HStack(alignment: .top, spacing: 10) {
                                    RoundedRectangle(cornerRadius: 1.5)
                                        .fill(EnglishPalette.logoBrown(for: colorScheme))
                                        .frame(width: 3.5)
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text("考场搭配与替换要点")
                                            .font(.caption.weight(.bold))
                                            .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                        Text(word.examNote)
                                            .font(.system(size: 14.5))
                                            .lineSpacing(3)
                                            .foregroundStyle(EnglishPalette.ink)
                                    }
                                }
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(EnglishPalette.logoBrownSoft(for: colorScheme))
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            }
                        }
                    } else {
                        VStack(spacing: 6) {
                            Image(systemName: "hand.tap")
                                .font(.title3)
                                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                            Text("结合例句回想词义，轻触屏幕显影详解")
                                .font(.caption)
                                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 32)
                    }
                }
                .padding(20)
                .englishFlatCard(cornerRadius: 18)
                .padding(.horizontal, 16)
                .padding(.top, 16)
            }
            .contentShape(Rectangle())
            .onTapGesture {
                if !session.isRevealed {
                    withAnimation(.easeOut(duration: 0.16)) {
                        session.isRevealed = true
                    }
                }
            }

            bottomGradingControls(word: word)
        }
    }

    @ViewBuilder
    private func bottomGradingControls(word: VocabWord) -> some View {
        VStack(spacing: 0) {
            Divider()
            if !session.isRevealed {
                Button {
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
                .padding(16)
            } else {
                HStack(spacing: 8) {
                    gradeButton(word: word, grade: 1, title: "不认识", intervalHint: "本组重现", emphasizeBrown: true)
                    gradeButton(word: word, grade: 2, title: "模糊", intervalHint: "1 天后", emphasizeBrown: false)
                    gradeButton(word: word, grade: 3, title: "认识", intervalHint: "3 天后", emphasizeBrown: false)
                    gradeButton(word: word, grade: 4, title: "太熟", intervalHint: "7 天+", emphasizeBrown: false)
                }
                .padding(16)
            }
        }
        .background(EnglishPalette.surface)
    }

    private func gradeButton(word: VocabWord, grade: Int, title: String, intervalHint: String, emphasizeBrown: Bool) -> some View {
        Button {
            dataStore.reviewWord(id: word.id, grade: grade)
            withAnimation(.easeOut(duration: 0.16)) {
                session.advance(requeueCurrent: grade == 1)
            }
        } label: {
            VStack(spacing: 3) {
                Text(title)
                    .font(.system(size: 14.5, weight: .bold))
                    .foregroundStyle(emphasizeBrown ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.ink)
                Text(intervalHint)
                    .font(.system(size: 10.5))
                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 11)
            .background(emphasizeBrown ? EnglishPalette.logoBrownSoft(for: colorScheme) : EnglishPalette.subtleFill(for: colorScheme))
            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        }
        .buttonStyle(EnglishPressButtonStyle())
    }

    private var sessionCompletedView: some View {
        VStack(spacing: 18) {
            Spacer()
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 46))
                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))

            Text("今日打卡任务完成")
                .font(.title3.weight(.bold))
                .foregroundStyle(EnglishPalette.ink)

            Text("已完成《\(session.book.title)》本轮 \(session.completedCount) 项词汇/短语训练。")
                .font(.subheadline)
                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)

            Button(action: onClose) {
                Text("返回单词主页")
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
