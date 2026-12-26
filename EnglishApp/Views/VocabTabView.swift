import SwiftUI
#if os(iOS)
import UIKit
#endif

enum EnglishHaptics {
    static func lightImpact() {
        #if os(iOS)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        #endif
    }

    static func successNotification() {
        #if os(iOS)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        #endif
    }

    static func warningNotification() {
        #if os(iOS)
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
        #endif
    }
}

// MARK: - Vocab Home, Desk & Word-Book List Views (Modularized < 720 Lines)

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
        .englishVocabLookupHost(scope: "root", allowNestedDetailSheet: true)
        .sheet(item: Binding(
            get: { library.inspectingWordDetail ?? (library.activeStudySession == nil ? library.vocabLookup.inspectingFullWord : nil) },
            set: {
                library.inspectingWordDetail = $0
                if library.activeStudySession == nil {
                    library.vocabLookup.inspectingFullWord = $0
                }
            }
        )) { word in
            WordEntryDetailSheet(wordId: word.id, fallbackWord: word, lookupScope: "rootDetail")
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

    // MARK: - Top Bar
    private func topSearchHeaderBar(@Bindable bindableLibrary: LibraryStore) -> some View {
        HStack(spacing: 12) {
            Button {
                library.openVocabDesk(activeBook: dataStore.activeBook)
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

                TextField("查单词、词根、派生、近义或中文...", text: $bindableLibrary.homeQuickLookupText)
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

    // MARK: - Minimal Home Body
    private var minimalCheckInHomeBody: some View {
        let book = dataStore.activeBook
        let stats = dataStore.detailedStats(forBook: book.id)
        let newQuota = min(dataStore.dailyWordGoal, max(stats.unlearned, dataStore.todayNewLearnedCount))

        return ScrollView(showsIndicators: false) {
            VStack(spacing: 0) {
                Spacer().frame(height: 50)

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

                Spacer().frame(height: 54)

                VStack(alignment: .leading, spacing: 15) {
                    HStack(alignment: .center) {
                        Button {
                            library.openVocabDesk(activeBook: book)
                        } label: {
                            HStack(spacing: 5) {
                                Text(book.title)
                                    .font(.system(size: 17, weight: .bold))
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
                                Image(systemName: "list.bullet")
                                    .font(.system(size: 13, weight: .semibold))
                                Text("词表")
                                    .font(.system(size: 13.5, weight: .semibold))
                            }
                            .foregroundStyle(EnglishPalette.ink)
                        }
                        .buttonStyle(.plain)
                    }

                    Text("词义 · 词根 · 派生 · 形近 · 近义 · 搭配 · 例句点词即查 · 组末拼写")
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
                            Text("\(stats.learnedTotal)/\(stats.total)")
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
                .padding(.vertical, 19)
                .englishFlatCard(cornerRadius: 18)
                .padding(.horizontal, 20)

                Spacer().frame(height: 42)

                HStack(spacing: 34) {
                    HStack(spacing: 8) {
                        Text("新学")
                            .font(.system(size: 13.5))
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        Text("\(dataStore.todayNewLearnedCount)/\(max(newQuota, dataStore.dailyWordGoal))")
                            .font(.system(size: 15.5, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(EnglishPalette.ink)
                    }

                    HStack(spacing: 8) {
                        Text("复习")
                            .font(.system(size: 13.5))
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        Text("\(dataStore.todayReviewedCount)/\(dataStore.todayReviewedCount + stats.dueReview)")
                            .font(.system(size: 15.5, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(EnglishPalette.ink)
                    }
                }

                Spacer().frame(height: 26)

                Button {
                    if stats.total == 0 {
                        library.openVocabDesk(activeBook: book)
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

                Spacer().frame(height: 30)

                fsrsSevenDayForecastCard(bookId: book.id)
                    .padding(.horizontal, 20)

                Spacer().frame(height: 90)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func fsrsSevenDayForecastCard(bookId: String) -> some View {
        let points = dataStore.upcoming7DayReviewForecast(forBook: bookId)
        let maxDue = max(1, points.map(\.dueCount).max() ?? 1)
        let totalWeekDue = points.reduce(0) { $0 + $1.dueCount }

        return VStack(alignment: .leading, spacing: 11) {
            HStack {
                Text("FSRS-5 未来 7 日复习负荷预测")
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundStyle(EnglishPalette.ink)
                Spacer()
                Text("累计待复现 \(totalWeekDue) 词")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
            }

            HStack(alignment: .bottom, spacing: 8) {
                ForEach(points) { pt in
                    let barHeight = pt.dueCount == 0 ? 4.0 : max(8.0, CGFloat(pt.dueCount) / CGFloat(maxDue) * 44.0)
                    VStack(spacing: 5) {
                        Text("\(pt.dueCount)")
                            .font(.system(size: 10, weight: pt.dueCount > 0 ? .bold : .regular, design: .monospaced))
                            .foregroundStyle(pt.isToday && pt.dueCount > 0 ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.mutedInk(for: colorScheme))

                        RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                            .fill(
                                pt.dueCount == 0
                                    ? EnglishPalette.subtleFill(for: colorScheme)
                                    : (pt.isToday ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.ink.opacity(0.82))
                            )
                            .frame(maxWidth: .infinity)
                            .frame(height: barHeight)

                        Text(pt.dayLabel)
                            .font(.system(size: 10.5, weight: pt.isToday ? .bold : .medium))
                            .foregroundStyle(pt.isToday ? EnglishPalette.ink : EnglishPalette.mutedInk(for: colorScheme))
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 76, alignment: .bottom)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .englishFlatCard(cornerRadius: 16)
    }

    // MARK: - Top Search Results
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
                            .font(dataStore.englishFontStyle.font(size: 20, weight: .bold))
                            .foregroundStyle(EnglishPalette.ink)
                        Text(fallback.definition)
                            .font(.subheadline)
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .englishFlatCard(cornerRadius: 14)
                } else {
                    Text("检索结果 (\(hits.count))")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        .padding(.horizontal, 4)

                    ForEach(hits) { word in
                        Button {
                            library.inspectingWordDetail = word
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack(alignment: .firstTextBaseline, spacing: 8) {
                                    Text(word.lemma)
                                        .font(dataStore.englishFontStyle.font(size: 18, weight: .bold))
                                        .foregroundStyle(EnglishPalette.ink)
                                    if !word.phonetic.isEmpty {
                                        Text(word.phonetic)
                                            .font(.caption)
                                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                }

                                Text(word.briefDefinition)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(EnglishPalette.ink)
                                    .multilineTextAlignment(.leading)

                                if !word.etymology.isEmpty {
                                    Text("词根：\(word.etymology)")
                                        .font(.caption)
                                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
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

                ExamCorpusConcordanceBlock(queryLemma: library.homeQuickLookupText)
            }
            .padding(16)
            .padding(.bottom, 76)
        }
    }
}

// MARK: - 极简「书桌」(VocabDeskView — 涵盖 高考 / 四六级 / 专四专八 / 考研 / 托福雅思 / 短语 / 生词本)

struct VocabDeskView: View {
    @Environment(LibraryStore.self) private var library
    @Environment(EnglishDataStore.self) private var dataStore
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        @Bindable var bindableLibrary = library
        let currentBook = dataStore.activeBook
        let stats = dataStore.detailedStats(forBook: currentBook.id)

        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .top, spacing: 14) {
                        deskBookCover(book: currentBook, width: 64, height: 86, isCurrent: true)

                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("当前在学")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                Spacer()
                                Text("\(stats.learnedTotal) / \(stats.total)")
                                    .font(.system(size: 12, weight: .semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                            }

                            Text(currentBook.title)
                                .font(.system(size: 16.5, weight: .bold))
                                .foregroundStyle(EnglishPalette.ink)
                                .lineLimit(2)

                            Spacer(minLength: 2)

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

                    Divider()

                    HStack(spacing: 0) {
                        inlineBookActionButton(symbol: "list.bullet", title: "词表") {
                            library.openBookDetail(currentBook, masked: false)
                        }
                        inlineBookActionButton(symbol: "eye.slash", title: "刷词") {
                            library.openBookDetail(currentBook, masked: true)
                        }
                        inlineBookActionButton(symbol: "chart.pie", title: "统计") {
                            library.showingMasteryDistribution = true
                        }
                        inlineBookActionButton(symbol: "arrow.counterclockwise", title: "重置") {
                            library.showingResetBookAlert = true
                        }
                    }
                }
                .padding(16)
                .englishFlatCard(cornerRadius: 16)

                VStack(spacing: 11) {
                    Menu {
                        ForEach([15, 25, 30, 50, 80, 120, 200], id: \.self) { quota in
                            Button("每日新学 \(quota) 词") {
                                dataStore.updatePreferences(dailyGoal: quota)
                            }
                        }
                    } label: {
                        HStack {
                            Text("每日新学量")
                                .font(.system(size: 14.5, weight: .medium))
                                .foregroundStyle(EnglishPalette.ink)
                            Spacer()
                            if stats.dueReview > 0 {
                                Text("待复习 \(stats.dueReview)")
                                    .font(.system(size: 12))
                                    .monospacedDigit()
                                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                            }
                            Text("\(dataStore.dailyWordGoal) 词")
                                .font(.system(size: 14, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(EnglishPalette.ink)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        }
                    }
                    .buttonStyle(.plain)

                    Divider()

                    Menu {
                        Button("每 5 词一组拼写") { dataStore.updatePreferences(spellingBatchSize: 5) }
                        Button("每 10 词一组拼写（推荐）") { dataStore.updatePreferences(spellingBatchSize: 10) }
                        Button("每 15 词一组拼写") { dataStore.updatePreferences(spellingBatchSize: 15) }
                        Divider()
                        Button("关闭组末拼写") { dataStore.updatePreferences(spellingBatchSize: 0) }
                    } label: {
                        HStack {
                            Text("组末拼写巩固")
                                .font(.system(size: 14.5, weight: .medium))
                                .foregroundStyle(EnglishPalette.ink)
                            Spacer()
                            Text(dataStore.spellingGroupSize <= 0 ? "已关闭" : "每 \(dataStore.spellingGroupSize) 词一组")
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(dataStore.spellingGroupSize <= 0 ? EnglishPalette.mutedInk(for: colorScheme) : EnglishPalette.ink)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        }
                    }
                    .buttonStyle(.plain)

                    Divider()

                    HStack(spacing: 10) {
                        Text("发音与听音拼写")
                            .font(.system(size: 14.5, weight: .medium))
                            .foregroundStyle(EnglishPalette.ink)
                        Spacer()
                        Button {
                            let next: PronunciationAccent = dataStore.pronunciationAccent == .uk ? .us : .uk
                            dataStore.updatePreferences(accent: next)
                            SpeechService.shared.speak(currentBook.kind == .phrase ? "be commensurate with" : "simultaneous", accent: next)
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "speaker.wave.2.fill")
                                    .font(.system(size: 11))
                                Text(dataStore.pronunciationAccent.shortLabel)
                                    .font(.system(size: 12, weight: .bold))
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4.5)
                            .background(EnglishPalette.subtleFill(for: colorScheme))
                            .foregroundStyle(EnglishPalette.ink)
                            .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)

                        Toggle(
                            "",
                            isOn: Binding(
                                get: { dataStore.autoSpeakInSpelling },
                                set: { dataStore.updatePreferences(autoSpeakSpelling: $0) }
                            )
                        )
                        .labelsHidden()
                        .controlSize(.small)
                        .tint(EnglishPalette.logoBrown(for: colorScheme))
                    }

                    Divider()

                    HStack {
                        Text("真题高频优先排序")
                            .font(.system(size: 14.5, weight: .medium))
                            .foregroundStyle(EnglishPalette.ink)
                        Spacer()
                        Toggle(
                            "",
                            isOn: Binding(
                                get: { dataStore.smartWordOrderEnabled },
                                set: { dataStore.updatePreferences(smartOrder: $0) }
                            )
                        )
                        .labelsHidden()
                        .controlSize(.small)
                        .tint(EnglishPalette.logoBrown(for: colorScheme))
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 13)
                .englishFlatCard(cornerRadius: 16)

                VStack(alignment: .leading, spacing: 10) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 7) {
                            ForEach(VocabDeskFilterTab.allCases) { tab in
                                let selected = library.deskFilterTab == tab
                                Button {
                                    withAnimation(.easeOut(duration: 0.15)) {
                                        library.deskFilterTab = tab
                                    }
                                } label: {
                                    Text(tab.rawValue)
                                        .font(.system(size: 13, weight: selected ? .bold : .medium))
                                        .padding(.horizontal, 13)
                                        .padding(.vertical, 7)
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

                    VStack(spacing: 9) {
                        ForEach(dataStore.books(forDeskTab: library.deskFilterTab)) { book in
                            cleanShelfBookRow(book: book)
                        }
                    }
                }
                .padding(.top, 2)
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 96)
        }
        .background(EnglishPalette.canvas)
        .navigationTitle("书桌")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .alert("确定清空当前词书进度？", isPresented: $bindableLibrary.showingResetBookAlert) {
            Button("取消", role: .cancel) {}
            Button("确认重置", role: .destructive) {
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

    private func inlineBookActionButton(symbol: String, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: .semibold))
                Text(title)
                    .font(.system(size: 13, weight: .medium))
            }
            .foregroundStyle(EnglishPalette.ink)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
        }
        .buttonStyle(EnglishPressButtonStyle())
    }

    private func cleanShelfBookRow(book: VocabBookMeta) -> some View {
        let isCurrent = dataStore.activeBook.id == book.id
        let stats = dataStore.detailedStats(forBook: book.id)
        let unitLabel = book.kind == .phrase ? "条短语" : "词"

        return HStack(spacing: 12) {
            deskBookCover(book: book, width: 48, height: 64, isCurrent: isCurrent)

            VStack(alignment: .leading, spacing: 4) {
                Text(book.title)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(EnglishPalette.ink)
                    .lineLimit(1)

                Text("\(stats.total) \(unitLabel) · 已学 \(stats.learnedTotal)")
                    .font(.system(size: 12))
                    .monospacedDigit()
                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
            }

            Spacer(minLength: 6)

            Button {
                EnglishHaptics.lightImpact()
                dataStore.setActiveBook(book.id)
            } label: {
                Text(isCurrent ? "在学" : "选择")
                    .font(.system(size: 12, weight: .bold))
                    .padding(.horizontal, 13)
                    .padding(.vertical, 6.5)
                    .background(isCurrent ? EnglishPalette.subtleFill(for: colorScheme) : EnglishPalette.ink)
                    .foregroundStyle(isCurrent ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.invertedInk(for: colorScheme))
                    .clipShape(Capsule())
            }
            .buttonStyle(EnglishPressButtonStyle())
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 11)
        .englishFlatCard(cornerRadius: 14, highlightBorder: isCurrent)
        .contentShape(Rectangle())
        .onTapGesture {
            library.openBookDetail(book)
        }
    }

    private func deskBookCover(book: VocabBookMeta, width: CGFloat, height: CGFloat, isCurrent: Bool) -> some View {
        ZStack(alignment: .topTrailing) {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(EnglishPalette.subtleFill(for: colorScheme))
                .frame(width: width, height: height)
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(EnglishPalette.border(for: colorScheme), lineWidth: 0.5)
                )
                .overlay(alignment: .leading) {
                    Rectangle()
                        .fill(EnglishPalette.ink.opacity(0.12))
                        .frame(width: 3)
                        .padding(.vertical, 5)
                        .padding(.leading, 4)
                }
                .overlay(alignment: .bottomLeading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(book.stage.coverCode)
                            .font(dataStore.englishFontStyle.font(size: 11.5, weight: .bold))
                            .foregroundStyle(EnglishPalette.ink)
                        Rectangle()
                            .fill(isCurrent ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.ink.opacity(0.35))
                            .frame(width: 16, height: 1.8)
                    }
                    .padding(.leading, 10)
                    .padding(.bottom, 7)
                }

            if isCurrent {
                EnglishBrownBookmarkRibbon(width: 10, height: 14)
                    .offset(x: -4, y: -1)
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
            VStack(alignment: .leading, spacing: 16) {
                Text(book.title)
                    .font(.headline.weight(.bold))

                distRow(label: "未学", count: stats.unlearned, total: stats.total, color: EnglishPalette.mutedInk(for: colorScheme))
                distRow(label: "学习中", count: stats.learning, total: stats.total, color: EnglishPalette.ink)
                distRow(label: "已牢记", count: stats.mastered, total: stats.total, color: EnglishPalette.logoBrown(for: colorScheme))

                Spacer()
            }
            .padding(20)
            .background(EnglishPalette.canvas)
            .navigationTitle("熟练度统计")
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

// MARK: - WordBookDetailView (Supports Quick Word-Tap Popover + Full Detail Sheet)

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
                VStack(alignment: .leading, spacing: 13) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(book.stage.shortTitle) · \(book.level)")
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
                                Text("设为在学")
                                    .font(.subheadline.weight(.semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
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
                                Text("开始学习")
                            }
                            .font(.subheadline.weight(.bold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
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
                        TextField("搜索单词、词根、派生或中文...", text: $bindableLibrary.bookDetailSearchText)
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
                            Text(library.maskDefinitionsInBookList ? "遮罩中" : "遮罩")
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
                         ? "在“题库”阅读或“背单词”例句中轻触任意单词加入生词本，都会汇总于此。"
                         : "当前筛选条件下暂无词条")
                        .font(.caption)
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 36)
                        .padding(.horizontal, 16)
                        .englishFlatCard(cornerRadius: 14)
                } else {
                    HStack {
                        Text("共 \(allRows.count) 词 · 点英文速查弹窗 · 点卡片看全页")
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        Spacer()
                        Text(dataStore.smartWordOrderEnabled ? "高频优先" : "A–Z 顺序")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                    }
                    .padding(.horizontal, 4)

                    LazyVStack(spacing: 8) {
                        ForEach(visibleRows) { row in
                            wordRow(row: row)
                        }
                    }

                    if visibleRows.count < allRows.count {
                        HStack(spacing: 10) {
                            Button {
                                library.loadMoreBookWords(step: 200)
                            } label: {
                                Text("加载更多（\(visibleRows.count)/\(allRows.count)）")
                                    .font(.system(size: 13, weight: .bold))
                                    .monospacedDigit()
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 11)
                                    .background(EnglishPalette.ink)
                                    .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(EnglishPressButtonStyle())

                            Button {
                                library.showAllBookWords(total: allRows.count)
                            } label: {
                                Text("全部")
                                    .font(.system(size: 12.5, weight: .semibold))
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 11)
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
            .padding(.bottom, 76)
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
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("#\(row.rank)")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))

                Button {
                    EnglishHaptics.lightImpact()
                    library.vocabLookup.tapDirectExpression(
                        contextId: "root|row_\(row.id)",
                        expression: row.lemma,
                        contextZh: row.briefDefinition,
                        sourceTitle: book.title
                    )
                } label: {
                    Text(row.lemma)
                        .font(dataStore.englishFontStyle.font(size: 17, weight: .bold))
                        .foregroundStyle(EnglishPalette.ink)
                }
                .buttonStyle(.plain)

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
                        .foregroundStyle(row.isMastered ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.mutedInk(for: colorScheme))
                }

                Button {
                    SpeechService.shared.speak(row.lemma, accent: dataStore.pronunciationAccent)
                } label: {
                    Image(systemName: "speaker.wave.2")
                        .font(.caption)
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                }
                .buttonStyle(.plain)

                Button {
                    EnglishHaptics.lightImpact()
                    dataStore.toggleStar(wordId: row.id)
                } label: {
                    Image(systemName: row.isStarred ? "bookmark.fill" : "bookmark")
                        .font(.caption)
                        .foregroundStyle(row.isStarred ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.mutedInk(for: colorScheme))
                }
                .buttonStyle(.plain)
            }

            if masked {
                Text("轻触显影词义")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                    .padding(.vertical, 2)
            } else {
                Text(row.briefDefinition)
                    .font(.subheadline)
                    .foregroundStyle(EnglishPalette.ink)
                    .lineLimit(2)
            }
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 11)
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
}
