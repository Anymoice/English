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
        .sheet(item: $bindableLibrary.inspectingWordDetail) { word in
            WordEntryDetailSheet(wordId: word.id, fallbackWord: word)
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
            .frame(minWidth: 740, minHeight: 620)
        }
        #endif
    }

    // MARK: - Top Bar (Left Desk Grid Button + Center Full-Syllabus Search Capsule + Right Collected Book)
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

                TextField("检索 12,142 大纲词、词根、派生、替换或中文...", text: $bindableLibrary.homeQuickLookupText)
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
                library.openBookDetail(VocabBookMeta.collectedBook)
            } label: {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: "bookmark")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(EnglishPalette.ink)
                        .frame(width: 38, height: 38)

                    if dataStore.hasStarredOrCollectedWords {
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

    // MARK: - Spacious Minimal Home Body (Monochrome + Brown Micro-Accent)
    private var minimalCheckInHomeBody: some View {
        let book = dataStore.activeBook
        let stats = dataStore.detailedStats(forBook: book.id)
        let newQuota = min(dataStore.dailyWordGoal, max(stats.unlearned, dataStore.todayNewLearnedCount))

        return ScrollView(showsIndicators: false) {
            VStack(spacing: 0) {
                Spacer().frame(height: 50)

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

                Spacer().frame(height: 56)

                // Current Official Syllabus WordBook Card (Tap title -> 书桌 Desk, Tap 词表 -> Full Word List)
                VStack(alignment: .leading, spacing: 16) {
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
                            library.openBookDetail(book)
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

                    Text("官方全量大纲词库 · 每词含：词义 · 词根词缀 · 派生 · 形近 · 同义替换 · 搭配 · 例句")
                        .font(.system(size: 11.5))
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        .lineLimit(1)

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

                Spacer().frame(height: 44)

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
                    if stats.total == 0 {
                        library.showingVocabDesk = true
                    } else {
                        library.startVocabStudySession(for: book, dataStore: dataStore)
                    }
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

                Spacer().frame(height: 18)

                HStack(spacing: 6) {
                    Circle()
                        .fill(EnglishPalette.logoBrown(for: colorScheme))
                        .frame(width: 5.5, height: 5.5)
                    Text("内置高考3500 / 四级4754 / 六级6014 / 考研5500 / 托福雅思共 \(dataStore.totalSyllabusEntriesCount) 条大纲词汇")
                        .font(.system(size: 11.5))
                        .monospacedDigit()
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                }
                .padding(.bottom, 32)
            }
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - Instant Top Search Lookup Overlay (Tappable for Full 7-Dimension Sheet)
    private var quickDictionaryResultsList: some View {
        let hits = dataStore.globalSearchWords(library.homeQuickLookupText)
        let fallback = DictionaryLookupService.lookup(
            token: library.homeQuickLookupText,
            inSentence: library.homeQuickLookupText
        )

        return ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                if hits.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(fallback.lemma)
                            .font(.system(size: 20, weight: .bold, design: .serif))
                            .foregroundStyle(EnglishPalette.ink)
                        Text(fallback.definition)
                            .font(.subheadline)
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .englishFlatCard(cornerRadius: 14)
                } else {
                    Text("全阶段大纲词库检索 (\(hits.count)) · 轻触展开七维详解")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        .padding(.horizontal, 4)

                    ForEach(hits) { word in
                        Button {
                            library.inspectingWordDetail = word
                        } label: {
                            VStack(alignment: .leading, spacing: 7) {
                                HStack(alignment: .firstTextBaseline, spacing: 8) {
                                    Text(word.lemma)
                                        .font(.system(size: 18, weight: .bold, design: .serif))
                                        .foregroundStyle(EnglishPalette.ink)
                                    if !word.phonetic.isEmpty {
                                        Text(word.phonetic)
                                            .font(.caption)
                                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                    }
                                    Spacer()
                                    Text("七维详解 ›")
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                }

                                Text(word.briefDefinition)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(EnglishPalette.ink)
                                    .multilineTextAlignment(.leading)

                                if !word.etymology.isEmpty {
                                    Text("构词：\(word.etymology)")
                                        .font(.caption)
                                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                        .lineLimit(1)
                                }

                                if !word.synonyms.isEmpty {
                                    Text("近义替换：\(word.synonyms.prefix(3).map(\.word).joined(separator: " / "))")
                                        .font(.caption)
                                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                        .lineLimit(1)
                                }
                            }
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .englishFlatCard(cornerRadius: 14)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(16)
        }
    }
}

// MARK: - 书桌 (VocabDeskView)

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

    // MARK: - Desk Tab 1: 单词书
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
                                    Button("\(b.title)（\(dataStore.detailedStats(forBook: b.id).total) 词）") {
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
                                library.openBookDetail(currentBook)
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
                    ForEach([15, 25, 30, 50, 80, 120, 200], id: \.self) { quota in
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
                        Text("智能高频优先出词")
                            .font(.system(size: 15.5, weight: .bold))
                            .foregroundStyle(EnglishPalette.ink)
                        Text(dataStore.smartWordOrderEnabled ? "已开启，按历年真题考频与 FSRS 遗忘风险优先排布" : "已关闭，按 A–Z 字母表固定顺序背诵全量大纲")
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
                    library.openBookDetail(currentBook, masked: true)
                }
                deskQuickToolItem(symbol: "chart.pie.fill", title: "熟练度分布", highlightBrown: true) {
                    library.showingMasteryDistribution = true
                }
                deskQuickToolItem(symbol: "arrow.triangle.2.circlepath", title: "重新学习", highlightBrown: false) {
                    library.showingResetBookAlert = true
                }
                deskQuickToolItem(symbol: "bookmark.square.fill", title: "生词收藏", highlightBrown: false) {
                    library.openBookDetail(VocabBookMeta.collectedBook)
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

            // 5. Stage Selector + Categorized Official Full Syllabus Book Cards
            if library.deskShelfScope == .official {
                HStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 1)
                        .fill(EnglishPalette.logoBrown(for: colorScheme))
                        .frame(width: 3, height: 12)
                    Text("全量官方考纲词库 · 共 \(dataStore.totalSyllabusEntriesCount) 词条（\(dataStore.uniqueSyllabusHeadwordsCount) 独立词头七维全覆盖）")
                        .font(.system(size: 11.5, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                }
                .padding(.horizontal, 4)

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

    // MARK: - Desk Tab 2: 短语
    private var phrasesDeskBody: some View {
        let activeWordBook = dataStore.activeBook
        let pairedPhraseBook = dataStore.pairedPhraseBookForActiveBook ?? dataStore.phraseBooksOnly.first!
        let samplePhrase = dataStore.sampleWord(inBook: pairedPhraseBook.id)

        return VStack(alignment: .leading, spacing: 20) {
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
                                Text("配套大纲短语 (\(dataStore.detailedStats(forBook: pairedPhraseBook.id).total) 条)")
                                    .font(.system(size: 11, weight: .bold))
                                    .monospacedDigit()
                                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                            }

                            Text(samplePhrase?.lemma ?? "be subject to")
                                .font(.system(size: 15, weight: .bold, design: .serif))
                                .foregroundStyle(EnglishPalette.ink)

                            Text(samplePhrase?.briefDefinition ?? "受制于；须经……批准")
                                .font(.system(size: 12))
                                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                .lineLimit(1)

                            if let ex = samplePhrase?.primaryFrontExample {
                                Text(ex.en)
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
                            library.openBookDetail(pairedPhraseBook)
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

            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("单独背短语")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(EnglishPalette.ink)
                    Text("四大阶段 1,460 条考纲短语与词伙")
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
                    library.openBookDetail(book)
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
                        .font(.system(size: 11.5, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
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
                    library.openBookDetail(book)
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
                Text("\(count) 词 (\(String(format: "%.1f", ratio * 100))%)")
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

// MARK: - WordBookDetailView (Full-Scale Syllabus List with Filter Chips, Fast Paging & 7-Dimension Sheet)

struct WordBookDetailView: View {
    let book: VocabBookMeta

    @Environment(LibraryStore.self) private var library
    @Environment(EnglishDataStore.self) private var dataStore
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        @Bindable var bindableLibrary = library
        let stats = dataStore.detailedStats(forBook: book.id)
        let allRows = dataStore.rowItems(
            inBook: book.id,
            searchText: library.bookDetailSearchText,
            filter: library.bookDetailFilter
        )
        let visibleRows = Array(allRows.prefix(library.bookListDisplayLimit))
        let isCurrent = dataStore.activeBook.id == book.id

        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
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
                        metricCell(title: "考纲总词量", value: "\(stats.total)")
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

                // Search & Masking Bar
                HStack(spacing: 10) {
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        TextField("搜索本册单词、词根、派生、替换或搭配...", text: $bindableLibrary.bookDetailSearchText)
                            .textFieldStyle(.plain)
                            .font(.subheadline)
                        if !library.bookDetailSearchText.isEmpty {
                            Button {
                                library.bookDetailSearchText = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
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

                // Filter Chips Row (全部 / 未学 / 学习中 / 已牢记 / 已收藏)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(WordBookListFilter.allCases) { item in
                            let selected = library.bookDetailFilter == item
                            Button {
                                library.selectBookDetailFilter(item)
                            } label: {
                                Text(item.rawValue)
                                    .font(.system(size: 12.5, weight: selected ? .bold : .medium))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6.5)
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

                if allRows.isEmpty {
                    Text(book.id == VocabBookMeta.collectedBook.id
                         ? "在“题库”做真题或复盘时，轻触任意英文单词即可连同考场原句与七维构词解析一键归档至此；在任意大纲词书中点亮书签也会同步汇总于此。"
                         : "当前筛选条件下暂无词条")
                        .font(.caption)
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 36)
                        .padding(.horizontal, 16)
                        .englishFlatCard(cornerRadius: 14)
                } else {
                    HStack {
                        Text("匹配 \(allRows.count) 词 · 轻触任意词条展开七维全解")
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        Spacer()
                        Text(dataStore.smartWordOrderEnabled ? "考频优先序" : "A–Z 字母序")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                    }
                    .padding(.horizontal, 4)

                    LazyVStack(spacing: 9) {
                        ForEach(visibleRows) { row in
                            wordRow(row: row)
                        }
                    }

                    if visibleRows.count < allRows.count {
                        HStack(spacing: 10) {
                            Button {
                                library.loadMoreBookWords(step: 200)
                            } label: {
                                Text("继续加载 200 词（已显示 \(visibleRows.count)/\(allRows.count)）")
                                    .font(.system(size: 13, weight: .bold))
                                    .monospacedDigit()
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(EnglishPalette.ink)
                                    .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(EnglishPressButtonStyle())

                            Button {
                                library.showAllBookWords(total: allRows.count)
                            } label: {
                                Text("全部展开")
                                    .font(.system(size: 12.5, weight: .semibold))
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 12)
                                    .background(EnglishPalette.surface)
                                    .foregroundStyle(EnglishPalette.ink)
                                    .clipShape(Capsule())
                                    .overlay(
                                        Capsule()
                                            .strokeBorder(EnglishPalette.border(for: colorScheme), lineWidth: 0.5)
                                    )
                            }
                            .buttonStyle(EnglishPressButtonStyle())
                        }
                        .padding(.top, 4)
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

    private func wordRow(row: WordListRowItem) -> some View {
        let masked = library.maskDefinitionsInBookList && !library.revealedListWordIds.contains(row.id)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("#\(row.rank)")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))

                Text(row.lemma)
                    .font(.system(size: 17.5, weight: .bold, design: .serif))
                    .foregroundStyle(EnglishPalette.ink)

                if !row.phonetic.isEmpty {
                    Text(row.phonetic)
                        .font(.caption)
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        .lineLimit(1)
                }

                Spacer()

                if let status = row.statusLabel {
                    Text(status)
                        .font(.system(size: 10.5, weight: .semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(row.isMastered ? EnglishPalette.logoBrownSoft(for: colorScheme) : EnglishPalette.subtleFill(for: colorScheme))
                        .foregroundStyle(row.isMastered ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.mutedInk(for: colorScheme))
                        .clipShape(Capsule())
                } else if !library.maskDefinitionsInBookList {
                    Text("七维详解 ›")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                }

                Button {
                    dataStore.toggleStar(wordId: row.id)
                } label: {
                    Image(systemName: row.isStarred ? "bookmark.fill" : "bookmark")
                        .font(.caption)
                        .foregroundStyle(row.isStarred ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.mutedInk(for: colorScheme))
                }
                .buttonStyle(.plain)
            }

            if masked {
                HStack(spacing: 6) {
                    Image(systemName: "hand.tap")
                        .font(.system(size: 11))
                    Text("轻触显影词义与构词速记")
                        .font(.caption.weight(.semibold))
                }
                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(EnglishPalette.subtleFill(for: colorScheme))
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            } else {
                Text(row.briefDefinition)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(EnglishPalette.ink)
                    .lineLimit(2)

                if !row.etymology.isEmpty {
                    Text("词根词缀：\(row.etymology)")
                        .font(.caption)
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        .lineLimit(1)
                }

                HStack(spacing: 6) {
                    if row.corpusFreq > 0 {
                        miniDimensionTag("本库真题 \(row.corpusFreq)次", accent: true)
                    }
                    miniDimensionTag("派生词")
                    miniDimensionTag("形近易混")
                    miniDimensionTag("同义替换")
                    miniDimensionTag("固定搭配")
                    miniDimensionTag("双语例句")
                }
            }
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .englishFlatCard(cornerRadius: 12)
        .contentShape(Rectangle())
        .onTapGesture {
            if library.maskDefinitionsInBookList {
                library.toggleWordRowReveal(row.id)
            } else if let hydrated = dataStore.fullWord(forId: row.id) {
                library.inspectingWordDetail = hydrated
            }
        }
    }

    private func miniDimensionTag(_ text: String, accent: Bool = false) -> some View {
        Text(text)
            .font(.system(size: 10, weight: accent ? .semibold : .medium))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(accent ? EnglishPalette.logoBrownSoft(for: colorScheme) : EnglishPalette.subtleFill(for: colorScheme))
            .foregroundStyle(accent ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.mutedInk(for: colorScheme))
            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
    }
}

// MARK: - Standalone 7-Dimension Inspector Sheet (From Search or Word List)

struct WordEntryDetailSheet: View {
    let wordId: String
    let fallbackWord: VocabWord

    @Environment(EnglishDataStore.self) private var dataStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let word = dataStore.fullWord(forId: wordId) ?? fallbackWord

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .center) {
                            Text(word.isMastered ? "已深度牢记" : (word.reviewCount > 0 ? "已复习 \(word.reviewCount) 次" : "待学习词条"))
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(EnglishPalette.subtleFill(for: colorScheme))
                                .foregroundStyle(word.isMastered ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.mutedInk(for: colorScheme))
                                .clipShape(Capsule())

                            Spacer()

                            Button {
                                dataStore.markWordMastered(id: word.id)
                            } label: {
                                Label(word.isMastered ? "已标熟" : "标记已熟", systemImage: word.isMastered ? "checkmark.circle.fill" : "checkmark.circle")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(word.isMastered ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.mutedInk(for: colorScheme))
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

                        Text(word.lemma)
                            .font(.system(size: 32, weight: .bold, design: .serif))
                            .foregroundStyle(EnglishPalette.ink)

                        if !word.phonetic.isEmpty {
                            Text(word.phonetic)
                                .font(.system(size: 15.5))
                                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        }
                    }
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .englishFlatCard(cornerRadius: 16)

                    VocabSevenDimensionsDetailView(word: word)
                }
                .padding(16)
            }
            .background(EnglishPalette.canvas)
            .navigationTitle("词汇全维详解")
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
}

// MARK: - 背词界面 (VocabStudySessionView — Full 7-Dimension Study Workspace)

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
                      let word = dataStore.fullWord(forId: wordId) {
                activeFlashcardBody(word: word)
            } else {
                sessionCompletedView
            }
        }
        .background(EnglishPalette.canvas)
    }

    private var topSessionBar: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Button(action: onClose) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(EnglishPalette.ink)
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.plain)

                if session.canGoBack {
                    Button {
                        withAnimation(.easeOut(duration: 0.15)) {
                            session.goBack()
                        }
                    } label: {
                        Text("上一词")
                            .font(.system(size: 11.5, weight: .semibold))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(EnglishPalette.subtleFill(for: colorScheme))
                            .foregroundStyle(EnglishPalette.ink)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }

                Spacer()

                Text(session.book.title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                    .lineLimit(1)

                Spacer()

                Button {
                    withAnimation(.easeOut(duration: 0.15)) {
                        session.showContextHintOnFront.toggle()
                    }
                } label: {
                    Text(session.showContextHintOnFront ? "例句助记" : "纯词盲背")
                        .font(.system(size: 11, weight: .semibold))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(session.showContextHintOnFront ? EnglishPalette.logoBrownSoft(for: colorScheme) : EnglishPalette.subtleFill(for: colorScheme))
                        .foregroundStyle(session.showContextHintOnFront ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.mutedInk(for: colorScheme))
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)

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
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .background(EnglishPalette.surface)
        .overlay(alignment: .bottom) { Divider() }
    }

    private func activeFlashcardBody(word: VocabWord) -> some View {
        VStack(spacing: 0) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    // Top Headword & Recall Prompt Card
                    VStack(alignment: .leading, spacing: 16) {
                        HStack(spacing: 10) {
                            Text(word.reviewCount == 0 ? "新学词条" : "复习巩固 · 已背 \(word.reviewCount) 次")
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3.5)
                                .background(EnglishPalette.subtleFill(for: colorScheme))
                                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                .clipShape(Capsule())

                            Spacer()

                            Button {
                                dataStore.markWordMastered(id: word.id)
                                withAnimation(.easeOut(duration: 0.15)) {
                                    session.advance(requeueCurrent: false)
                                }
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
                                .font(.system(size: 34, weight: .bold, design: .serif))
                                .foregroundStyle(EnglishPalette.ink)

                            if !word.phonetic.isEmpty {
                                Text(word.phonetic)
                                    .font(.system(size: 16))
                                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                            }
                        }

                        // Front Recall Context Box (before revealing full 7 dimensions)
                        if !session.isRevealed {
                            if session.showContextHintOnFront, let frontEx = word.primaryFrontExample {
                                VStack(alignment: .leading, spacing: 7) {
                                    HStack {
                                        Text("语境助忆例句")
                                            .font(.caption2.weight(.bold))
                                            .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                        Spacer()
                                        if let src = frontEx.source, !src.isEmpty {
                                            Text(src)
                                                .font(.system(size: 10.5))
                                                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                        }
                                    }

                                    Text(VocabTextHighlighter.highlightedSentence(frontEx.en, lemma: word.lemma, accent: EnglishPalette.logoBrown(for: colorScheme)))
                                        .font(.system(size: 16.5, weight: .regular, design: .serif))
                                        .lineSpacing(4)
                                        .foregroundStyle(EnglishPalette.ink)
                                }
                                .padding(13)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(EnglishPalette.subtleFill(for: colorScheme))
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }

                            VStack(spacing: 8) {
                                Image(systemName: "hand.tap")
                                    .font(.system(size: 20))
                                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                Text("回想该词意思、词根派生与搭配，轻触卡片展开七维精析")
                                    .font(.caption)
                                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                    .multilineTextAlignment(.center)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 26)
                        }
                    }
                    .padding(18)
                    .englishFlatCard(cornerRadius: 18)

                    // Revealed Full 7-Dimension Breakdown
                    if session.isRevealed {
                        VocabSevenDimensionsDetailView(word: word)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 22)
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
                    Text("看答案 · 展开七维精析")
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

            Text("已完成《\(session.book.title)》本轮 \(session.completedCount) 项考纲词汇/短语七维精练。")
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

// MARK: - Shared 7-Dimension Structured Study Cards (词义 / 词根词缀 / 派生词 / 长得相似词 / 意义相近可替换词 / 固定搭配 / 例句)

struct VocabSevenDimensionsDetailView: View {
    let word: VocabWord
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let allExamples = word.allDisplayExamples

        VStack(alignment: .leading, spacing: 12) {
            // 1. 该词意思 (Core Meaning + Exam Trap/Polysemy Tip)
            VStack(alignment: .leading, spacing: 10) {
                sectionHeader(number: "01", title: "该词意思", subtitle: "核心词性与考纲释义", highlightBrown: true)

                Text(word.briefDefinition)
                    .font(.system(size: 19.5, weight: .bold))
                    .lineSpacing(3)
                    .foregroundStyle(EnglishPalette.ink)

                if !word.examNote.isEmpty {
                    HStack(alignment: .top, spacing: 9) {
                        RoundedRectangle(cornerRadius: 1.5)
                            .fill(EnglishPalette.logoBrown(for: colorScheme))
                            .frame(width: 3)
                        Text(word.examNote)
                            .font(.system(size: 13.5))
                            .lineSpacing(3)
                            .foregroundStyle(EnglishPalette.ink)
                    }
                    .padding(11)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(EnglishPalette.logoBrownSoft(for: colorScheme))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .englishFlatCard(cornerRadius: 16)

            // 2. 词根词缀 (Etymology & Affix Breakdown)
            if !word.etymology.isEmpty {
                VStack(alignment: .leading, spacing: 9) {
                    sectionHeader(number: "02", title: "词根词缀", subtitle: "构词拆解与底层助记", highlightBrown: false)

                    Text(word.etymology)
                        .font(.system(size: 14.5, weight: .medium))
                        .lineSpacing(4)
                        .foregroundStyle(EnglishPalette.ink)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(EnglishPalette.subtleFill(for: colorScheme))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .englishFlatCard(cornerRadius: 16)
            }

            // 3. 派生词 (Derivatives / Word Family)
            if !word.derivatives.isEmpty {
                relatedListCard(
                    number: "03",
                    title: "派生词",
                    subtitle: "同根词族与词性拓展",
                    items: word.derivatives,
                    highlightWordBrown: false
                )
            }

            // 4. 长得相似词 (Look-Alikes / Orthographic Confusables)
            if !word.lookAlikes.isEmpty {
                relatedListCard(
                    number: "04",
                    title: "长得相似词",
                    subtitle: "形近易混对比 · 防考场看走眼",
                    items: word.lookAlikes,
                    highlightWordBrown: true
                )
            }

            // 5. 意义相近词 / 可以替换的词 (Synonyms & Paraphrase Upgrades)
            if !word.synonyms.isEmpty {
                relatedListCard(
                    number: "05",
                    title: "意义相近词 / 可替换词",
                    subtitle: "阅读同义改写 · 写作升级替换",
                    items: word.synonyms,
                    highlightWordBrown: false
                )
            }

            // 6. 固定搭配 (High-Frequency Collocations)
            if !word.collocations.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    sectionHeader(number: "06", title: "固定搭配", subtitle: "完形阅读高频词伙与写作句型", highlightBrown: false)

                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(word.collocations) { col in
                            VStack(alignment: .leading, spacing: 3) {
                                Text(col.word)
                                    .font(.system(size: 15, weight: .bold, design: .serif))
                                    .foregroundStyle(EnglishPalette.ink)
                                Text(col.meaning)
                                    .font(.system(size: 13))
                                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(EnglishPalette.subtleFill(for: colorScheme))
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .englishFlatCard(cornerRadius: 16)
            }

            // 7. 例句 (Bilingual Authentic Exam & Practical Examples)
            if !allExamples.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    sectionHeader(number: "07", title: "例句", subtitle: "真题语境与双语精译", highlightBrown: false)

                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(Array(allExamples.enumerated()), id: \.element.id) { idx, ex in
                            VStack(alignment: .leading, spacing: 6) {
                                HStack(alignment: .firstTextBaseline) {
                                    Text("例 \(idx + 1)")
                                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                    Spacer()
                                    if let src = ex.source, !src.isEmpty {
                                        Text(src)
                                            .font(.system(size: 11))
                                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                            .lineLimit(1)
                                    }
                                }

                                Text(VocabTextHighlighter.highlightedSentence(ex.en, lemma: word.lemma, accent: EnglishPalette.logoBrown(for: colorScheme)))
                                    .font(.system(size: 15.5, weight: .regular, design: .serif))
                                    .lineSpacing(4)
                                    .foregroundStyle(EnglishPalette.ink)

                                if !ex.zh.isEmpty {
                                    Text(ex.zh)
                                        .font(.system(size: 13.5))
                                        .lineSpacing(3)
                                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                }
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(EnglishPalette.subtleFill(for: colorScheme))
                            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                        }
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .englishFlatCard(cornerRadius: 16)
            }
        }
    }

    private func sectionHeader(number: String, title: String, subtitle: String, highlightBrown: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Text(number)
                .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
            Text(title)
                .font(.system(size: 15.5, weight: .bold))
                .foregroundStyle(highlightBrown ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.ink)
            Text("· \(subtitle)")
                .font(.system(size: 11.5))
                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                .lineLimit(1)
            Spacer()
        }
    }

    private func relatedListCard(
        number: String,
        title: String,
        subtitle: String,
        items: [VocabRelatedItem],
        highlightWordBrown: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader(number: number, title: title, subtitle: subtitle, highlightBrown: highlightWordBrown)

            VStack(spacing: 7) {
                ForEach(items) { item in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(item.word)
                            .font(.system(size: 15, weight: .bold, design: .serif))
                            .foregroundStyle(highlightWordBrown ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.ink)
                            .frame(minWidth: 96, alignment: .leading)

                        Text(item.meaning)
                            .font(.system(size: 13.5))
                            .foregroundStyle(EnglishPalette.ink.opacity(0.86))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8.5)
                    .background(EnglishPalette.subtleFill(for: colorScheme))
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .englishFlatCard(cornerRadius: 16)
    }
}

enum VocabTextHighlighter {
    static func highlightedSentence(_ sentence: String, lemma: String, accent: Color) -> AttributedString {
        var attr = AttributedString(sentence)
        let tokens = lemma
            .lowercased()
            .replacingOccurrences(of: "...", with: " ")
            .replacingOccurrences(of: "(", with: " ")
            .replacingOccurrences(of: ")", with: " ")
            .replacingOccurrences(of: "/", with: " ")
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { $0.count >= 3 && !["the", "and", "for", "into", "with", "from"].contains($0) }

        guard !tokens.isEmpty else { return attr }

        let lowerSentence = sentence.lowercased()
        for tok in tokens {
            let stem = tok.count >= 6 ? String(tok.dropLast(1)) : tok
            var searchStart = lowerSentence.startIndex
            while let range = lowerSentence.range(of: stem, range: searchStart..<lowerSentence.endIndex) {
                var wordEnd = range.upperBound
                while wordEnd < lowerSentence.endIndex, lowerSentence[wordEnd].isLetter {
                    wordEnd = lowerSentence.index(after: wordEnd)
                }
                let isWordStart = range.lowerBound == lowerSentence.startIndex
                    || !lowerSentence[lowerSentence.index(before: range.lowerBound)].isLetter
                if isWordStart,
                   let attrStart = AttributedString.Index(range.lowerBound, within: attr),
                   let attrEnd = AttributedString.Index(wordEnd, within: attr) {
                    attr[attrStart..<attrEnd].foregroundColor = accent
                    attr[attrStart..<attrEnd].inlinePresentationIntent = .stronglyEmphasized
                }
                searchStart = wordEnd
            }
        }
        return attr
    }
}
