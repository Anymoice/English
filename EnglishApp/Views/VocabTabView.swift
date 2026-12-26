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


#if os(iOS)
struct AutoFocusIOSSpellingField: UIViewRepresentable {
    @Binding var text: String
    let placeholder: String
    let focusKey: String
    let fontStyle: EnglishFontStyle
    let onSubmit: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> UITextField {
        let tf = UITextField()
        tf.delegate = context.coordinator
        tf.placeholder = placeholder
        tf.autocorrectionType = .no
        tf.autocapitalizationType = .none
        tf.spellCheckingType = .no
        tf.smartQuotesType = .no
        tf.smartDashesType = .no
        tf.keyboardType = .asciiCapable
        tf.returnKeyType = .done
        tf.font = fontStyle.uiFont(size: 22, weight: .bold)
        tf.textColor = UIColor.label
        tf.addTarget(context.coordinator, action: #selector(Coordinator.textChanged(_:)), for: .editingChanged)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
            tf.becomeFirstResponder()
        }
        context.coordinator.lastFocusKey = focusKey
        return tf
    }

    func updateUIView(_ uiView: UITextField, context: Context) {
        context.coordinator.parent = self
        let targetFont = fontStyle.uiFont(size: 22, weight: .bold)
        if uiView.font != targetFont {
            uiView.font = targetFont
        }
        if uiView.text != text {
            uiView.text = text
        }
        if context.coordinator.lastFocusKey != focusKey {
            context.coordinator.lastFocusKey = focusKey
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) {
                if !uiView.isFirstResponder {
                    uiView.becomeFirstResponder()
                }
            }
        }
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: AutoFocusIOSSpellingField
        var lastFocusKey: String = ""

        init(_ parent: AutoFocusIOSSpellingField) {
            self.parent = parent
        }

        @objc func textChanged(_ sender: UITextField) {
            parent.text = sender.text ?? ""
        }

        func textFieldShouldReturn(_ textField: UITextField) -> Bool {
            parent.onSubmit()
            return false
        }
    }
}
#endif

struct ExamCorpusConcordanceBlock: View {
    let queryLemma: String
    var onJumpComplete: (() -> Void)? = nil

    @Environment(LibraryStore.self) private var library
    @Environment(EnglishDataStore.self) private var dataStore
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let hits = library.examCorpusHits(forLemma: queryLemma, limit: 8)
        if !hits.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("真题考源 · 历年原句出现 \(hits.count)\(hits.count >= 8 ? "+" : "") 处")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                    Spacer()
                }

                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(hits.enumerated()), id: \.element.id) { idx, hit in
                        VStack(alignment: .leading, spacing: 5) {
                            HStack(spacing: 6) {
                                Text(hit.sourceBadge)
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                Spacer()
                                Button {
                                    SpeechService.shared.speak(hit.sentence.text, accent: dataStore.pronunciationAccent)
                                } label: {
                                    Image(systemName: "speaker.wave.2")
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                }
                                .buttonStyle(.plain)

                                Button {
                                    onJumpComplete?()
                                    library.openExamAtCorpusHit(hit, dataStore: dataStore)
                                } label: {
                                    Text("跳转原卷 ›")
                                        .font(.system(size: 11.5, weight: .bold))
                                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                }
                                .buttonStyle(.plain)
                            }

                            Text(
                                VocabTextHighlighter.highlightedSentence(
                                    hit.sentence.text.replacingOccurrences(of: "\n", with: " "),
                                    lemma: queryLemma,
                                    accent: EnglishPalette.logoBrown(for: colorScheme)
                                )
                            )
                            .font(dataStore.englishFontStyle.font(size: 14.5, weight: .regular))
                            .lineSpacing(3.5)
                            .foregroundStyle(EnglishPalette.ink)

                            if !hit.translation.isEmpty {
                                Text(hit.translation)
                                    .font(.system(size: 12.5))
                                    .lineSpacing(2.5)
                                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                    .lineLimit(2)
                            }
                        }
                        if idx < hits.count - 1 {
                            Divider().opacity(0.55)
                        }
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .englishFlatCard(cornerRadius: 15)
        }
    }
}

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

                    Text("词义 · 词根 · 派生 · 形近 · 近义 · 搭配 · 例句 · 组末拼写")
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

// MARK: - 极简重构后的「书桌」(VocabDeskView — 3 Crisp Breathing Sections)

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
                // 1. 当前在学卡片（融合轻量四操作：词表 · 刷词 · 统计 · 重置）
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

                // 2. 学习计划两行紧凑卡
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
                            SpeechService.shared.speak(currentBook.kind == .phrase ? "take into account" : "simultaneous", accent: next)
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

                // 3. 单行清爽分类胶囊 + 极简书架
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

// MARK: - WordBookDetailView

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
                         ? "在“题库”阅读中轻触任意单词加入生词本，或在任意词书中点亮书签，都会汇总于此。"
                         : "当前筛选条件下暂无词条")
                        .font(.caption)
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 36)
                        .padding(.horizontal, 16)
                        .englishFlatCard(cornerRadius: 14)
                } else {
                    HStack {
                        Text("共 \(allRows.count) 词")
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

                Text(row.lemma)
                    .font(dataStore.englishFontStyle.font(size: 17, weight: .bold))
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

// MARK: - Standalone Word Detail Sheet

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
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .center, spacing: 14) {
                            Text(word.isMastered ? "已牢记" : (word.reviewCount > 0 ? "已背 \(word.reviewCount) 次" : "新词"))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(word.isMastered ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.mutedInk(for: colorScheme))

                            Spacer()

                            Button {
                                EnglishHaptics.successNotification()
                                withAnimation(.spring(response: 0.28, dampingFraction: 0.55)) {
                                    dataStore.markWordMastered(id: word.id)
                                }
                            } label: {
                                Image(systemName: word.isMastered ? "checkmark.seal.fill" : "checkmark.seal")
                                    .font(.system(size: 17, weight: .semibold))
                                    .foregroundStyle(word.isMastered ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.mutedInk(for: colorScheme))
                                    .symbolEffect(.bounce, value: word.isMastered)
                                    .frame(width: 32, height: 32)
                            }
                            .buttonStyle(EnglishPressButtonStyle())

                            Button {
                                EnglishHaptics.lightImpact()
                                dataStore.toggleStar(wordId: word.id)
                            } label: {
                                Image(systemName: word.isStarred ? "bookmark.fill" : "bookmark")
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundStyle(word.isStarred ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.mutedInk(for: colorScheme))
                                    .frame(width: 32, height: 32)
                            }
                            .buttonStyle(.plain)
                        }

                        Text(word.lemma)
                            .font(dataStore.englishFontStyle.font(size: 32, weight: .bold))
                            .foregroundStyle(EnglishPalette.ink)

                        HStack(spacing: 10) {
                            if !word.phonetic.isEmpty {
                                Text(word.phonetic)
                                    .font(.system(size: 15.5))
                                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                            }
                            Button {
                                SpeechService.shared.speak(word.lemma, accent: dataStore.pronunciationAccent)
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "speaker.wave.2.fill")
                                        .font(.system(size: 12))
                                    Text(dataStore.pronunciationAccent.shortLabel)
                                        .font(.system(size: 11.5, weight: .semibold))
                                }
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(EnglishPalette.subtleFill(for: colorScheme))
                                .foregroundStyle(EnglishPalette.ink)
                                .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .englishFlatCard(cornerRadius: 16)

                    VocabSevenDimensionsDetailView(word: word)

                    ExamCorpusConcordanceBlock(queryLemma: word.lemma) {
                        dismiss()
                    }
                }
                .padding(16)
            }
            .background(EnglishPalette.canvas)
            .navigationTitle("词条详解")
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

// MARK: - 背词 + 组末拼写一体化界面 (VocabStudySessionView)

struct VocabStudySessionView: View {
    var session: VocabStudySessionController
    var onClose: () -> Void

    @Environment(EnglishDataStore.self) private var dataStore
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        @Bindable var bindableSession = session

        VStack(spacing: 0) {
            topSessionBar

            switch session.phase {
            case .memorizing:
                if let wordId = session.currentWordId,
                   let word = dataStore.fullWord(forId: wordId) {
                    activeFlashcardBody(word: word)
                } else {
                    sessionCompletedView
                }

            case .spelling:
                if let wordId = session.currentWordId,
                   let word = dataStore.fullWord(forId: wordId) {
                    groupSpellingConsolidationBody(word: word, bindableSession: bindableSession)
                        .onAppear {
                            maybeAutoSpeakSpelling(word: word)
                        }
                        .onChange(of: session.spellingIndex) { _, _ in
                            if let nextId = session.currentWordId,
                               let nextWord = dataStore.fullWord(forId: nextId) {
                                maybeAutoSpeakSpelling(word: nextWord)
                            }
                        }
                } else {
                    sessionCompletedView
                }

            case .finished:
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

                if session.phase == .spelling {
                    Text("第 \(session.groupNumber) 组 · 拼写 \(min(session.spellingIndex + 1, session.spellingQueueIds.count))/\(session.spellingQueueIds.count)")
                        .font(.caption.monospacedDigit().weight(.bold))
                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                } else {
                    Text(session.book.title)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        .lineLimit(1)
                }

                Spacer()

                if session.phase == .memorizing {
                    Button {
                        withAnimation(.easeOut(duration: 0.15)) {
                            session.frontHintMode = session.frontHintMode.nextMode
                            session.showContextHintOnFront = (session.frontHintMode != .blind)
                        }
                    } label: {
                        Text(session.frontHintMode.rawValue)
                            .font(.system(size: 11, weight: .semibold))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(session.frontHintMode != .blind ? EnglishPalette.logoBrownSoft(for: colorScheme) : EnglishPalette.subtleFill(for: colorScheme))
                            .foregroundStyle(session.frontHintMode != .blind ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.mutedInk(for: colorScheme))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)

                    Text("\(min(session.currentIndex + 1, session.wordIds.count))/\(session.wordIds.count)")
                        .font(.caption.monospacedDigit().weight(.bold))
                        .foregroundStyle(EnglishPalette.ink)
                } else if session.phase == .spelling {
                    Button {
                        withAnimation(.easeOut(duration: 0.16)) {
                            session.skipCurrentGroupSpelling()
                        }
                    } label: {
                        Text("跳过拼写")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                    }
                    .buttonStyle(.plain)
                }
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(EnglishPalette.subtleFill(for: colorScheme))
                    Capsule()
                        .fill(EnglishPalette.logoBrown(for: colorScheme))
                        .frame(width: max(6, geo.size.width * session.progressFraction))
                }
            }
            .frame(height: 3.5)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(EnglishPalette.surface)
        .overlay(alignment: .bottom) { Divider() }
    }

    // MARK: - Phase 1: Flashcard Memorization
    private func activeFlashcardBody(word: VocabWord) -> some View {
        VStack(spacing: 0) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 11) {
                    // Headword Card
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(spacing: 8) {
                            Text(word.reviewCount == 0 ? "新词 · 第 \(session.groupNumber) 组" : "已背 \(word.reviewCount) 次")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))

                            Spacer()

                            // Pure Icon "标熟" Button with Bounce + Scale + Tint Micro-Animation
                            Button {
                                triggerAnimatedInstantMastery(wordId: word.id)
                            } label: {
                                Image(systemName: session.isMasterAnimating || word.isMastered ? "checkmark.seal.fill" : "checkmark.seal")
                                    .font(.system(size: 17, weight: .semibold))
                                    .foregroundStyle(
                                        session.isMasterAnimating || word.isMastered
                                            ? EnglishPalette.logoBrown(for: colorScheme)
                                            : EnglishPalette.mutedInk(for: colorScheme)
                                    )
                                    .scaleEffect(session.isMasterAnimating ? 1.26 : 1.0)
                                    .symbolEffect(.bounce, value: session.masterBounceCount)
                                    .frame(width: 34, height: 34)
                                    .background(
                                        Circle()
                                            .fill(session.isMasterAnimating ? EnglishPalette.logoBrownSoft(for: colorScheme) : EnglishPalette.subtleFill(for: colorScheme))
                                    )
                            }
                            .buttonStyle(.plain)
                            .disabled(session.isMasterAnimating)
                            .keyboardShortcut("m", modifiers: [])

                            Button {
                                EnglishHaptics.lightImpact()
                                dataStore.toggleStar(wordId: word.id)
                            } label: {
                                Image(systemName: word.isStarred ? "bookmark.fill" : "bookmark")
                                    .font(.system(size: 15.5, weight: .semibold))
                                    .foregroundStyle(word.isStarred ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.mutedInk(for: colorScheme))
                                    .frame(width: 34, height: 34)
                                    .background(Circle().fill(EnglishPalette.subtleFill(for: colorScheme)))
                            }
                            .buttonStyle(.plain)
                            .keyboardShortcut("s", modifiers: [])
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            Text(word.lemma)
                                .font(dataStore.englishFontStyle.font(size: 34, weight: .bold))
                                .foregroundStyle(EnglishPalette.ink)

                            HStack(spacing: 10) {
                                if !word.phonetic.isEmpty {
                                    Text(word.phonetic)
                                        .font(.system(size: 15.5))
                                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                }

                                Button {
                                    SpeechService.shared.speak(word.lemma, accent: dataStore.pronunciationAccent)
                                } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: "speaker.wave.2.fill")
                                            .font(.system(size: 12))
                                        Text(dataStore.pronunciationAccent.shortLabel)
                                            .font(.system(size: 11.5, weight: .semibold))
                                    }
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4)
                                    .background(EnglishPalette.subtleFill(for: colorScheme))
                                    .foregroundStyle(EnglishPalette.ink)
                                    .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                                .keyboardShortcut("p", modifiers: [])
                            }
                        }

                        if !session.isRevealed {
                            if session.frontHintMode != .blind, let frontEx = word.primaryFrontExample {
                                Divider()
                                VStack(alignment: .leading, spacing: 7) {
                                    HStack {
                                        if let src = frontEx.source, !src.isEmpty {
                                            Text(src)
                                                .font(.system(size: 11, weight: .bold))
                                                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                                .lineLimit(1)
                                        } else {
                                            Text(session.frontHintMode == .cloze ? "语境挖空回忆" : "语境原句")
                                                .font(.system(size: 11, weight: .bold))
                                                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                        }
                                        Spacer()
                                        Button {
                                            SpeechService.shared.speak(frontEx.en, accent: dataStore.pronunciationAccent)
                                        } label: {
                                            Label("读原句", systemImage: "speaker.wave.2")
                                                .font(.system(size: 10.5, weight: .semibold))
                                                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                        }
                                        .buttonStyle(.plain)
                                    }

                                    if session.frontHintMode == .cloze {
                                        Text(VocabTextHighlighter.maskedSentence(frontEx.en, lemma: word.lemma))
                                            .font(dataStore.englishFontStyle.font(size: 16, weight: .regular))
                                            .lineSpacing(4)
                                            .foregroundStyle(EnglishPalette.ink)
                                    } else {
                                        Text(VocabTextHighlighter.highlightedSentence(frontEx.en, lemma: word.lemma, accent: EnglishPalette.logoBrown(for: colorScheme)))
                                            .font(dataStore.englishFontStyle.font(size: 16, weight: .regular))
                                            .lineSpacing(4)
                                            .foregroundStyle(EnglishPalette.ink)
                                    }
                                }
                                .padding(.top, 2)
                            }

                            Text("轻触卡片查看释义")
                                .font(.caption)
                                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 22)
                        }
                    }
                    .padding(18)
                    .englishFlatCard(cornerRadius: 16)
                    .scaleEffect(session.isMasterAnimating ? 0.985 : 1.0)
                    .opacity(session.isMasterAnimating ? 0.65 : 1.0)

                    // Revealed Pure 7 Flat Blocks
                    if session.isRevealed {
                        VocabSevenDimensionsDetailView(word: word)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 20)
            }
            .contentShape(Rectangle())
            .onTapGesture {
                if !session.isRevealed {
                    withAnimation(.easeOut(duration: 0.16)) {
                        session.isRevealed = true
                    }
                }
            }

            bottomThreeGradeControls(word: word)
        }
    }

    private func triggerAnimatedInstantMastery(wordId: String) {
        EnglishHaptics.successNotification()
        withAnimation(.spring(response: 0.24, dampingFraction: 0.52)) {
            session.masterBounceCount += 1
            session.isMasterAnimating = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) {
            dataStore.markWordMastered(id: wordId)
            withAnimation(.easeOut(duration: 0.18)) {
                session.isMasterAnimating = false
                session.skipMasteredAndAdvance()
            }
        }
    }

    @ViewBuilder
    private func bottomThreeGradeControls(word: VocabWord) -> some View {
        VStack(spacing: 0) {
            Divider()
            if !session.isRevealed {
                Button {
                    EnglishHaptics.lightImpact()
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
                .keyboardShortcut(.space, modifiers: [])
                .padding(16)
            } else {
                // Calibrated FSRS-5 4-Grade Memory Curve Controls (忘记 / 困难 / 良好 / 简单)
                HStack(spacing: 8) {
                    gradeButton(word: word, grade: 1, title: "忘记", shortcutKey: "1", emphasizeBrown: true)
                    gradeButton(word: word, grade: 2, title: "困难", shortcutKey: "2", emphasizeBrown: false)
                    gradeButton(word: word, grade: 3, title: "良好", shortcutKey: "3", emphasizeBrown: false)
                    gradeButton(word: word, grade: 4, title: "简单", shortcutKey: "4", emphasizeBrown: false)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
        }
        .background(EnglishPalette.surface)
    }

    private func gradeButton(word: VocabWord, grade: Int, title: String, shortcutKey: Character, emphasizeBrown: Bool) -> some View {
        let intervalText = word.predictedIntervalLabel(forGrade: grade)
        return Button {
            EnglishHaptics.lightImpact()
            dataStore.reviewWord(id: word.id, grade: grade)
            withAnimation(.easeOut(duration: 0.16)) {
                session.recordGradeAndAdvance(grade: grade)
            }
        } label: {
            VStack(spacing: 2.5) {
                Text(title)
                    .font(.system(size: 14.5, weight: .bold))
                    .foregroundStyle(emphasizeBrown ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.ink)
                Text(intervalText)
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(emphasizeBrown ? EnglishPalette.logoBrown(for: colorScheme).opacity(0.85) : EnglishPalette.mutedInk(for: colorScheme))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(emphasizeBrown ? EnglishPalette.logoBrownSoft(for: colorScheme) : EnglishPalette.subtleFill(for: colorScheme))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(EnglishPressButtonStyle())
        .keyboardShortcut(KeyEquivalent(shortcutKey), modifiers: [])
    }

    // MARK: - Phase 2: End-of-Group Spelling Consolidation ("背完一组再拼写")
    private func groupSpellingConsolidationBody(
        word: VocabWord,
        @Bindable bindableSession: VocabStudySessionController
    ) -> some View {
        VStack(spacing: 0) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(spacing: 8) {
                            Text("本组拼写巩固")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                            Spacer()
                            if !word.phonetic.isEmpty {
                                Text(word.phonetic)
                                    .font(.system(size: 13.5))
                                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                            }
                            Button {
                                SpeechService.shared.speak(word.lemma, accent: dataStore.pronunciationAccent)
                            } label: {
                                HStack(spacing: 3) {
                                    Image(systemName: "speaker.wave.2.fill")
                                        .font(.system(size: 11.5))
                                    Text("听音")
                                        .font(.system(size: 11.5, weight: .semibold))
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3.5)
                                .background(EnglishPalette.subtleFill(for: colorScheme))
                                .foregroundStyle(EnglishPalette.ink)
                                .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }

                        Text(word.briefDefinition)
                            .font(.system(size: 21, weight: .bold))
                            .lineSpacing(3)
                            .foregroundStyle(EnglishPalette.ink)

                        if let ex = word.primaryFrontExample {
                            Divider()
                            VStack(alignment: .leading, spacing: 5) {
                                Text(VocabTextHighlighter.maskedSentence(ex.en, lemma: word.lemma))
                                    .font(dataStore.englishFontStyle.font(size: 15.5, weight: .regular))
                                    .lineSpacing(3.5)
                                    .foregroundStyle(EnglishPalette.ink.opacity(0.9))
                                if !ex.zh.isEmpty {
                                    Text(ex.zh)
                                        .font(.system(size: 13))
                                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                }
                            }
                        }

                        Divider()

                        // Letter pattern hint & Input Box
                        HStack {
                            Text("提示：\(session.maskedHintPattern(for: word.lemma))")
                                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                            Spacer()
                            if session.spellingHintLevel < 2 {
                                Button {
                                    EnglishHaptics.lightImpact()
                                    session.revealMoreSpellingHint()
                                } label: {
                                    Text(session.spellingHintLevel == 0 ? "首字母提示" : "再提示一点")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        #if os(iOS)
                        AutoFocusIOSSpellingField(
                            text: $bindableSession.spellingInput,
                            placeholder: "在此拼写英文单词或短语...",
                            focusKey: "\(session.groupNumber)_\(session.spellingIndex)",
                            fontStyle: dataStore.englishFontStyle,
                            onSubmit: {
                                handleSpellingSubmit(expectedLemma: word.lemma)
                            }
                        )
                        .frame(height: 32)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(EnglishPalette.subtleFill(for: colorScheme))
                        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                        #else
                        TextField("在此拼写英文单词或短语...", text: $bindableSession.spellingInput)
                            .textFieldStyle(.plain)
                            .font(dataStore.englishFontStyle.font(size: 22, weight: .bold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .background(EnglishPalette.subtleFill(for: colorScheme))
                            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                            .autocorrectionDisabled()
                            .onSubmit {
                                handleSpellingSubmit(expectedLemma: word.lemma)
                            }
                        #endif

                        switch session.spellingFeedback {
                        case .typing:
                            EmptyView()

                        case .correct(let matched):
                            HStack(spacing: 8) {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(EnglishPalette.ink)
                                Text("拼写正确：\(matched)")
                                    .font(dataStore.englishFontStyle.font(size: 15, weight: .bold))
                                    .foregroundStyle(EnglishPalette.ink)
                            }
                            .padding(.top, 2)

                        case .wrong(let expected, let typed):
                            VStack(alignment: .leading, spacing: 6) {
                                HStack(spacing: 6) {
                                    Text("你的拼写：")
                                        .font(.caption)
                                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                    Text(typed)
                                        .font(dataStore.englishFontStyle.font(size: 15, weight: .semibold))
                                        .strikethrough(true, color: EnglishPalette.logoBrown(for: colorScheme))
                                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                }
                                HStack(spacing: 6) {
                                    Text("正确拼写：")
                                        .font(.caption)
                                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                    Text(expected)
                                        .font(dataStore.englishFontStyle.font(size: 17, weight: .bold))
                                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                }
                                Text("已加入本组末尾重拼，请对照正确拼写再练一次。")
                                    .font(.caption2)
                                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                            }
                            .padding(.top, 4)
                        }
                    }
                    .padding(18)
                    .englishFlatCard(cornerRadius: 16)
                }
                .padding(16)
            }

            VStack(spacing: 0) {
                Divider()
                HStack(spacing: 10) {
                    if case .wrong = session.spellingFeedback {
                        Button {
                            withAnimation(.easeOut(duration: 0.15)) {
                                session.retryAfterWrongSpelling()
                            }
                        } label: {
                            Text("立即重拼")
                                .font(.system(size: 15.5, weight: .bold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .background(EnglishPalette.subtleFill(for: colorScheme))
                                .foregroundStyle(EnglishPalette.ink)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(EnglishPressButtonStyle())

                        Button {
                            withAnimation(.easeOut(duration: 0.16)) {
                                session.advanceSpellingCard()
                            }
                        } label: {
                            Text("下一词（稍后重现）")
                                .font(.system(size: 15.5, weight: .bold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .background(EnglishPalette.ink)
                                .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                                .clipShape(Capsule())
                        }
                        .buttonStyle(EnglishPressButtonStyle())
                    } else {
                        Button {
                            session.spellingInput = word.lemma
                            handleSpellingSubmit(expectedLemma: word.lemma)
                        } label: {
                            Text("看答案")
                                .font(.system(size: 14.5, weight: .semibold))
                                .padding(.horizontal, 18)
                                .padding(.vertical, 13)
                                .background(EnglishPalette.subtleFill(for: colorScheme))
                                .foregroundStyle(EnglishPalette.ink)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(EnglishPressButtonStyle())

                        Button {
                            handleSpellingSubmit(expectedLemma: word.lemma)
                        } label: {
                            Text("核对拼写")
                                .font(.system(size: 15.5, weight: .bold))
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
            }
            .background(EnglishPalette.surface)
        }
    }

    private func maybeAutoSpeakSpelling(word: VocabWord) {
        guard dataStore.autoSpeakInSpelling else { return }
        let key = "\(session.groupNumber)_\(session.spellingIndex)_\(word.lemma)"
        guard session.lastAutoSpokenSpellingKey != key else { return }
        session.lastAutoSpokenSpellingKey = key
        SpeechService.shared.speak(word.lemma, accent: dataStore.pronunciationAccent)
    }

    private func handleSpellingSubmit(expectedLemma: String) {
        if case .correct = session.spellingFeedback {
            session.advanceSpellingCard()
            return
        }
        let ok = session.checkCurrentSpelling(expectedLemma: expectedLemma)
        if ok {
            EnglishHaptics.successNotification()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.42) {
                if case .correct = session.spellingFeedback {
                    withAnimation(.easeOut(duration: 0.16)) {
                        session.advanceSpellingCard()
                    }
                }
            }
        } else {
            EnglishHaptics.warningNotification()
        }
    }

    private var sessionCompletedView: some View {
        VStack(spacing: 18) {
            Spacer()
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 46))
                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))

            Text("本轮背诵与拼写完成")
                .font(.title3.weight(.bold))
                .foregroundStyle(EnglishPalette.ink)

            Text("已完成《\(session.book.title)》\(session.completedCount) 词记忆与 \(session.spelledCount) 次拼写检验。")
                .font(.subheadline)
                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)

            Button(action: onClose) {
                Text("返回主页")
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

// MARK: - Pure 7 Flat Blocks Study View (词义 / 词根 / 派生 / 形近 / 近义 / 搭配 / 例句 — Zero Inner Nested Color Boxes!)

struct VocabSevenDimensionsDetailView: View {
    let word: VocabWord
    @Environment(EnglishDataStore.self) private var dataStore
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let allExamples = word.allDisplayExamples

        VStack(alignment: .leading, spacing: 10) {
            // 1. 词义
            VStack(alignment: .leading, spacing: 9) {
                cleanBlockTitle("词义")

                Text(word.briefDefinition)
                    .font(.system(size: 18.5, weight: .bold))
                    .lineSpacing(3)
                    .foregroundStyle(EnglishPalette.ink)

                if !word.examNote.isEmpty {
                    Text(word.examNote)
                        .font(.system(size: 13))
                        .lineSpacing(3)
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .englishFlatCard(cornerRadius: 15)

            // 2. 词根
            if !word.etymology.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    cleanBlockTitle("词根")

                    Text(word.etymology)
                        .font(.system(size: 14.5))
                        .lineSpacing(4)
                        .foregroundStyle(EnglishPalette.ink)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .englishFlatCard(cornerRadius: 15)
            }

            // 3. 派生
            if !word.derivatives.isEmpty {
                pureRelatedBlock(title: "派生", items: word.derivatives)
            }

            // 4. 形近易混词拼写差异对照表 (Item 11b: Orthographic Letter-Diff Highlight)
            if !word.lookAlikes.isEmpty {
                lookAlikeComparisonTableBlock(headword: word.lemma, headMeaning: word.briefDefinition, items: word.lookAlikes)
            }

            // 5. 近义
            if !word.synonyms.isEmpty {
                pureRelatedBlock(title: "近义", items: word.synonyms)
            }

            // 6. 搭配
            if !word.collocations.isEmpty {
                VStack(alignment: .leading, spacing: 9) {
                    cleanBlockTitle("搭配")

                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(Array(word.collocations.enumerated()), id: \.element.id) { idx, col in
                            VStack(alignment: .leading, spacing: 2.5) {
                                Text(col.word)
                                    .font(dataStore.englishFontStyle.font(size: 15, weight: .semibold))
                                    .foregroundStyle(EnglishPalette.ink)
                                Text(col.meaning)
                                    .font(.system(size: 13))
                                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                            }
                            if idx < word.collocations.count - 1 {
                                Divider().opacity(0.55)
                            }
                        }
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .englishFlatCard(cornerRadius: 15)
            }

            // 7. 例句
            if !allExamples.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    cleanBlockTitle("例句")

                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(Array(allExamples.enumerated()), id: \.element.id) { idx, ex in
                            VStack(alignment: .leading, spacing: 5) {
                                Text(VocabTextHighlighter.highlightedSentence(ex.en, lemma: word.lemma, accent: EnglishPalette.logoBrown(for: colorScheme)))
                                    .font(dataStore.englishFontStyle.font(size: 15.5, weight: .regular))
                                    .lineSpacing(4)
                                    .foregroundStyle(EnglishPalette.ink)

                                if !ex.zh.isEmpty {
                                    Text(ex.zh)
                                        .font(.system(size: 13.5))
                                        .lineSpacing(3)
                                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                }
                            }
                            if idx < allExamples.count - 1 {
                                Divider().opacity(0.55)
                            }
                        }
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .englishFlatCard(cornerRadius: 15)
            }
        }
    }

    private func cleanBlockTitle(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
    }

    private func pureRelatedBlock(title: String, items: [VocabRelatedItem]) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            cleanBlockTitle(title)

            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(items.enumerated()), id: \.element.id) { idx, item in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(item.word)
                            .font(dataStore.englishFontStyle.font(size: 15, weight: .semibold))
                            .foregroundStyle(EnglishPalette.ink)
                            .frame(minWidth: 94, alignment: .leading)

                        Text(item.meaning)
                            .font(.system(size: 13.5))
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    if idx < items.count - 1 {
                        Divider().opacity(0.55)
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .englishFlatCard(cornerRadius: 15)
    }

    private func lookAlikeComparisonTableBlock(headword: String, headMeaning: String, items: [VocabRelatedItem]) -> some View {
        let accent = EnglishPalette.logoBrown(for: colorScheme)
        return VStack(alignment: .leading, spacing: 9) {
            HStack {
                cleanBlockTitle("形近易混对比")
                Spacer()
                Text("差异字母已高亮")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(accent)
            }

            VStack(alignment: .leading, spacing: 7) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("本词")
                        .font(.system(size: 10, weight: .bold))
                        .padding(.horizontal, 5.5)
                        .padding(.vertical, 1.5)
                        .background(EnglishPalette.ink)
                        .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                    Text(headword)
                        .font(dataStore.englishFontStyle.font(size: 15, weight: .bold))
                        .foregroundStyle(EnglishPalette.ink)
                        .frame(minWidth: 92, alignment: .leading)
                    Text(headMeaning)
                        .font(.system(size: 13))
                        .foregroundStyle(EnglishPalette.ink.opacity(0.88))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                Divider().opacity(0.55)

                ForEach(Array(items.enumerated()), id: \.element.id) { idx, item in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Button {
                            SpeechService.shared.speak(item.word, accent: dataStore.pronunciationAccent)
                        } label: {
                            Image(systemName: "speaker.wave.2")
                                .font(.system(size: 11))
                                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                .frame(width: 24)
                        }
                        .buttonStyle(.plain)

                        Text(VocabTextHighlighter.orthographicDiffAttributed(candidate: item.word, against: headword, accent: accent))
                            .font(dataStore.englishFontStyle.font(size: 15, weight: .semibold))
                            .foregroundStyle(EnglishPalette.ink)
                            .frame(minWidth: 92, alignment: .leading)

                        Text(item.meaning)
                            .font(.system(size: 13.5))
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    if idx < items.count - 1 {
                        Divider().opacity(0.55)
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .englishFlatCard(cornerRadius: 15)
    }
}

enum VocabTextHighlighter {
    static func orthographicDiffAttributed(candidate: String, against reference: String, accent: Color) -> AttributedString {
        let candChars = Array(candidate)
        let refChars = Array(reference.lowercased())
        let candLower = Array(candidate.lowercased())
        let n = candLower.count
        let m = refChars.count
        guard n > 0, m > 0 else { return AttributedString(candidate) }

        // LCS matching indices in candidate so only differing letters highlight in terracotta-brown bold
        var dp = Array(repeating: Array(repeating: 0, count: m + 1), count: n + 1)
        for i in stride(from: n - 1, through: 0, by: -1) {
            for j in stride(from: m - 1, through: 0, by: -1) {
                if candLower[i] == refChars[j] {
                    dp[i][j] = 1 + dp[i + 1][j + 1]
                } else {
                    dp[i][j] = max(dp[i + 1][j], dp[i][j + 1])
                }
            }
        }
        var matchedIndices = Set<Int>()
        var i = 0, j = 0
        while i < n && j < m {
            if candLower[i] == refChars[j] {
                matchedIndices.insert(i)
                i += 1; j += 1
            } else if dp[i + 1][j] >= dp[i][j + 1] {
                i += 1
            } else {
                j += 1
            }
        }

        var out = AttributedString()
        for (idx, ch) in candChars.enumerated() {
            var part = AttributedString(String(ch))
            if !matchedIndices.contains(idx) {
                part.foregroundColor = accent
                part.inlinePresentationIntent = .stronglyEmphasized
            }
            out.append(part)
        }
        return out
    }

    static func highlightedSentence(_ sentence: String, lemma: String, accent: Color) -> AttributedString {
        var attr = AttributedString(sentence)
        let tokens = significantTokens(from: lemma)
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

    static func maskedSentence(_ sentence: String, lemma: String) -> String {
        let tokens = significantTokens(from: lemma)
        guard !tokens.isEmpty else { return sentence }
        var output = sentence
        for tok in tokens {
            let stem = tok.count >= 6 ? String(tok.dropLast(1)) : tok
            let pattern = "\\b" + NSRegularExpression.escapedPattern(for: stem) + "[A-Za-z]*"
            if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) {
                let nsRange = NSRange(output.startIndex..<output.endIndex, in: output)
                output = regex.stringByReplacingMatches(in: output, options: [], range: nsRange, withTemplate: "______")
            }
        }
        return output
    }

    private static func significantTokens(from lemma: String) -> [String] {
        lemma
            .lowercased()
            .replacingOccurrences(of: "...", with: " ")
            .replacingOccurrences(of: "(", with: " ")
            .replacingOccurrences(of: ")", with: " ")
            .replacingOccurrences(of: "/", with: " ")
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { $0.count >= 3 && !["the", "and", "for", "into", "with", "from"].contains($0) }
    }
}
