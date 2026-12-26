import SwiftUI
import Observation
#if os(iOS) && canImport(PencilKit)
import PencilKit
import UIKit
#elseif os(macOS)
import AppKit
#endif

// MARK: - 1. Controllers for Global Spotlight, Paraphrase Hub & Writing Imitation Vault (Zero Swift Macros)

@MainActor
@Observable
final class CorpusSpotlightController {
    var queryText: String = ""
    var scope: CorpusSpotlightScope = .all
    var subjectFilter: DocumentSourceType? = nil
}

@MainActor
@Observable
final class ParaphraseHubController {
    var searchText: String = ""
    var selectedSubject: DocumentSourceType? = nil
    var showStarredOnly: Bool = false
    var maskRightSideForRecall: Bool = false
    var revealedEntryIds: Set<String> = []

    func toggleReveal(_ id: String) {
        if revealedEntryIds.contains(id) {
            revealedEntryIds.remove(id)
        } else {
            revealedEntryIds.insert(id)
        }
    }
}

@MainActor
@Observable
final class WritingVaultController {
    var selectedCategory: WritingTemplateCategory = .all
    var showSavedOnly: Bool = false
    var blindPracticeTemplateIds: Set<String> = []
    var draftInputs: [String: String] = [:]
    var copiedToastId: String? = nil

    func toggleBlindPractice(_ id: String, existingSaved: String) {
        if blindPracticeTemplateIds.contains(id) {
            blindPracticeTemplateIds.remove(id)
        } else {
            if draftInputs[id] == nil && !existingSaved.isEmpty {
                draftInputs[id] = existingSaved
            }
            blindPracticeTemplateIds.insert(id)
        }
    }
}

enum FreehandInkToolMode: String, CaseIterable, Identifiable, Sendable {
    case brownMarker = "重点棕笔"
    case darkPen = "细线黑笔"
    case eraser = "橡皮擦"

    var id: String { rawValue }
}

// MARK: - 2. Item 9: ⌘K Global Corpus Spotlight Search Sheet (2,007 Papers + 12,142 Headwords)

struct GlobalCorpusSpotlightSheet: View {
    var controller: CorpusSpotlightController
    var onDismiss: () -> Void

    @Environment(LibraryStore.self) private var library
    @Environment(EnglishDataStore.self) private var dataStore
    @Environment(\.colorScheme) private var colorScheme

    private let quickSuggestions = [
        "resilience", "artificial intelligence", "sustainable",
        "climate change", "skeptical", "unprecedented"
    ]

    var body: some View {
        @Bindable var bindable = controller

        let searchOutcome = CorpusFTSIndexService.shared.search(
            query: controller.queryText,
            documents: library.documents,
            scope: controller.scope,
            subjectFilter: controller.subjectFilter,
            limit: 36
        )
        let vocabHits: [VocabWord] = (controller.scope == .all || controller.scope == .vocabulary)
            ? Array(dataStore.globalSearchWords(controller.queryText).prefix(controller.scope == .vocabulary ? 24 : 6))
            : []

        NavigationStack {
            VStack(spacing: 0) {
                VStack(spacing: 9) {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))

                        TextField("检索全库 \(library.documents.count) 篇真题原句、题干、同义替换或考纲词...", text: $bindable.queryText)
                            .textFieldStyle(.plain)
                            .font(.system(size: 14.5))
                            .autocorrectionDisabled()
                            #if os(iOS)
                            .textInputAutocapitalization(.never)
                            #endif

                        if !controller.queryText.isEmpty {
                            Button {
                                controller.queryText = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 14))
                                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9.5)
                    .background(EnglishPalette.subtleFill(for: colorScheme))
                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(CorpusSpotlightScope.allCases) { sc in
                                let active = controller.scope == sc
                                Button {
                                    controller.scope = sc
                                } label: {
                                    Text(sc.rawValue)
                                        .font(.system(size: 11.5, weight: active ? .bold : .medium))
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(active ? EnglishPalette.ink : EnglishPalette.surface)
                                        .foregroundStyle(active ? EnglishPalette.invertedInk(for: colorScheme) : EnglishPalette.ink)
                                        .clipShape(Capsule())
                                        .overlay(
                                            Capsule().strokeBorder(active ? Color.clear : EnglishPalette.border(for: colorScheme), lineWidth: 0.5)
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            subjectFilterChip(title: "全科目", target: nil)
                            ForEach(DocumentSourceType.selectableSubjects) { subj in
                                subjectFilterChip(title: subj.badgeTitle, target: subj)
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(EnglishPalette.surface)
                .overlay(alignment: .bottom) { Divider() }

                ScrollView {
                    VStack(alignment: .leading, spacing: 11) {
                        if controller.queryText.trimmingCharacters(in: .whitespacesAndNewlines).count < 2 {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Text("热门真题语料检索词")
                                        .font(.system(size: 12.5, weight: .bold))
                                        .foregroundStyle(EnglishPalette.ink)
                                    Spacer()
                                    let readyCnt = CorpusFTSIndexService.shared.readyDocumentCount
                                    Text(readyCnt > 0 ? "SQLite FTS5 索引已就绪（\(readyCnt) 篇）" : "语料库实时就绪（\(library.documents.count) 篇）")
                                        .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                }

                                WordFlowLayout(horizontalSpacing: 7, verticalSpacing: 7) {
                                    ForEach(quickSuggestions, id: \.self) { word in
                                        Button {
                                            controller.queryText = word
                                        } label: {
                                            Text(word)
                                                .font(.system(size: 12.5, weight: .semibold))
                                                .padding(.horizontal, 11)
                                                .padding(.vertical, 6)
                                                .background(EnglishPalette.surface)
                                                .foregroundStyle(EnglishPalette.ink)
                                                .clipShape(Capsule())
                                                .overlay(
                                                    Capsule().strokeBorder(EnglishPalette.border(for: colorScheme), lineWidth: 0.5)
                                                )
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                            .padding(14)
                            .englishFlatCard(cornerRadius: 14)
                        } else {
                            HStack {
                                Text("匹配词条 \(vocabHits.count) 项 · 真题语料 \(searchOutcome.hits.count) 处")
                                    .font(.system(size: 11.5, weight: .bold))
                                    .foregroundStyle(EnglishPalette.ink)
                                Spacer()
                                Text(
                                    String(
                                        format: "%@ · %.1f ms",
                                        searchOutcome.usedFTS5 ? "FTS5 全文引擎" : "内存扫描",
                                        searchOutcome.elapsedMs
                                    )
                                )
                                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                            }
                            .padding(.horizontal, 2)

                            if !vocabHits.isEmpty {
                                VStack(alignment: .leading, spacing: 7) {
                                    Text("考纲与生词本词条")
                                        .font(.system(size: 11.5, weight: .bold))
                                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))

                                    ForEach(vocabHits) { w in
                                        Button {
                                            onDismiss()
                                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                                                library.selectedTab = .vocab
                                                library.inspectingWordDetail = w
                                            }
                                        } label: {
                                            HStack(spacing: 8) {
                                                Text(w.lemma)
                                                    .font(dataStore.englishFontStyle.font(size: 15.5, weight: .bold))
                                                    .foregroundStyle(EnglishPalette.ink)
                                                if !w.phonetic.isEmpty {
                                                    Text(w.phonetic)
                                                        .font(.system(size: 12))
                                                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                                }
                                                Text(w.briefDefinition)
                                                    .font(.system(size: 12.5))
                                                    .foregroundStyle(EnglishPalette.ink.opacity(0.86))
                                                    .lineLimit(1)
                                                Spacer()
                                                Image(systemName: "chevron.right")
                                                    .font(.system(size: 11, weight: .semibold))
                                                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                            }
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 9)
                                            .englishFlatCard(cornerRadius: 11)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }

                            if !searchOutcome.hits.isEmpty {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text("历年真题原卷命中")
                                        .font(.system(size: 11.5, weight: .bold))
                                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))

                                    ForEach(searchOutcome.hits) { hit in
                                        Button {
                                            onDismiss()
                                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
                                                library.openSpotlightHit(hit, dataStore: dataStore)
                                            }
                                        } label: {
                                            VStack(alignment: .leading, spacing: 5) {
                                                HStack(spacing: 6) {
                                                    Text(hit.kind.rawValue)
                                                        .font(.system(size: 10, weight: .bold))
                                                        .padding(.horizontal, 6)
                                                        .padding(.vertical, 2)
                                                        .background(EnglishPalette.logoBrownSoft(for: colorScheme))
                                                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                                        .clipShape(RoundedRectangle(cornerRadius: 4))
                                                    Text(hit.paperBadge)
                                                        .font(.system(size: 11.5, weight: .bold))
                                                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                                        .lineLimit(1)
                                                    Spacer()
                                                    Text("直跳原卷 ›")
                                                        .font(.system(size: 11, weight: .semibold))
                                                        .foregroundStyle(EnglishPalette.ink)
                                                }

                                                Text(hit.primaryText)
                                                    .font(dataStore.englishFontStyle.font(size: 14, weight: .medium))
                                                    .foregroundStyle(EnglishPalette.ink)
                                                    .multilineTextAlignment(.leading)
                                                    .lineLimit(3)

                                                if !hit.secondaryText.isEmpty {
                                                    Text(hit.secondaryText)
                                                        .font(.system(size: 12))
                                                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                                        .multilineTextAlignment(.leading)
                                                        .lineLimit(2)
                                                }
                                            }
                                            .padding(12)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                            .englishFlatCard(cornerRadius: 12)
                                        }
                                        .buttonStyle(EnglishPressButtonStyle())
                                    }
                                }
                            } else if vocabHits.isEmpty {
                                Text("未检索到匹配内容，试试输入词根前缀、中文关键词或同义短语。")
                                    .font(.system(size: 13))
                                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 36)
                            }
                        }
                    }
                    .padding(16)
                }
                .background(EnglishPalette.canvas)
            }
            .navigationTitle("全库真题语料检索 (⌘K)")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("关闭", action: onDismiss)
                }
            }
        }
    }

    private func subjectFilterChip(title: String, target: DocumentSourceType?) -> some View {
        let active = controller.subjectFilter == target
        return Button {
            controller.subjectFilter = target
        } label: {
            Text(title)
                .font(.system(size: 11, weight: active ? .bold : .medium))
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(active ? EnglishPalette.logoBrownSoft(for: colorScheme) : EnglishPalette.subtleFill(for: colorScheme))
                .foregroundStyle(active ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.mutedInk(for: colorScheme))
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 3. Item 10: Dynamic Countdown Daily Study Plan ("今日备考三件事")

struct TodayStudyPlanBannerView: View {
    @Environment(LibraryStore.self) private var library
    @Environment(EnglishDataStore.self) private var dataStore
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let todayKey = EnglishDataStore.dayKey(for: .now)
        let todayWordsDone = dataStore.todayNewLearnedCount + dataStore.todayReviewedCount
        let wordTarget = max(10, dataStore.dailyWordGoal)
        let step1Done = todayWordsDone >= wordTarget

        let todayPaperDone = dataStore.attempts.contains {
            EnglishDataStore.dayKey(for: $0.completedAt) == todayKey
        }
        let recommendedPaper = library.nextRecommendedPaper(dataStore: dataStore)

        let activeWrongs = library.wrongQuestionItems(dataStore: dataStore)
        let step3Done = activeWrongs.isEmpty || dataStore.todayActivityCount >= (wordTarget + 8)
        let doneTotal = (step1Done ? 1 : 0) + (todayPaperDone ? 1 : 0) + (step3Done ? 1 : 0)

        let daysLeft: Int? = dataStore.examCountdownDate.map { target in
            let cal = Calendar.current
            return max(0, cal.dateComponents([.day], from: cal.startOfDay(for: .now), to: cal.startOfDay(for: target)).day ?? 0)
        }

        VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(.easeOut(duration: 0.16)) {
                    library.todayPlanCollapsed.toggle()
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: doneTotal == 3 ? "checkmark.seal.fill" : "sparkles")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))

                    Text("今日备考三件事")
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundStyle(EnglishPalette.ink)

                    if let daysLeft {
                        Text("· 距考试 \(daysLeft) 天")
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                    } else {
                        Text("· \(dataStore.targetGoal.rawValue)")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                    }

                    Spacer()

                    Text("\(doneTotal)/3 达标")
                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(doneTotal == 3 ? EnglishPalette.logoBrownSoft(for: colorScheme) : EnglishPalette.subtleFill(for: colorScheme))
                        .foregroundStyle(doneTotal == 3 ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.ink)
                        .clipShape(Capsule())

                    Image(systemName: library.todayPlanCollapsed ? "chevron.down" : "chevron.up")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                }
            }
            .buttonStyle(.plain)

            if !library.todayPlanCollapsed {
                VStack(spacing: 5.5) {
                    planRow(
                        isDone: step1Done,
                        title: "FSRS 词汇推进：\(min(todayWordsDone, wordTarget))/\(wordTarget) 词（\(dataStore.activeBook.title)）",
                        actionLabel: step1Done ? "加练" : "去背词"
                    ) {
                        library.selectedTab = .vocab
                        library.startVocabStudySession(for: dataStore.activeBook, dataStore: dataStore)
                    }

                    if let paper = recommendedPaper {
                        planRow(
                            isDone: todayPaperDone,
                            title: "精练 1 篇未刷真题：\(paper.displayYearOrBookLabel) · \(paper.sectionName)",
                            actionLabel: todayPaperDone ? "再刷1篇" : "立即开刷"
                        ) {
                            library.activeExamDocument = paper
                        }
                    }

                    planRow(
                        isDone: step3Done,
                        title: activeWrongs.isEmpty
                            ? "错题池已清空 · 速览真题高频同义替换"
                            : "攻克历史错题池：待二刷 \(activeWrongs.count) 题",
                        actionLabel: activeWrongs.isEmpty ? "同义库" : "抽练错题"
                    ) {
                        if activeWrongs.isEmpty {
                            library.showingParaphraseHub = true
                        } else {
                            library.startRandomWrongQuestionsDrill(count: min(10, activeWrongs.count), dataStore: dataStore)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8.5)
        .englishFlatCard(cornerRadius: 12, highlightBorder: doneTotal == 3)
    }

    private func planRow(
        isDone: Bool,
        title: String,
        actionLabel: String,
        action: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 7) {
            Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(isDone ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.mutedInk(for: colorScheme))

            Text(title)
                .font(.system(size: 11.5, weight: isDone ? .medium : .semibold))
                .strikethrough(isDone, color: EnglishPalette.mutedInk(for: colorScheme))
                .foregroundStyle(isDone ? EnglishPalette.mutedInk(for: colorScheme) : EnglishPalette.ink)
                .lineLimit(1)

            Spacer(minLength: 4)

            Button(action: action) {
                Text(actionLabel)
                    .font(.system(size: 10.5, weight: .bold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(isDone ? EnglishPalette.subtleFill(for: colorScheme) : EnglishPalette.ink)
                    .foregroundStyle(isDone ? EnglishPalette.ink : EnglishPalette.invertedInk(for: colorScheme))
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
        }
    }
}

// MARK: - 4. Item 4: Cross-Corpus Paraphrase Hub Sheet ("真题同义替换总库")

struct ParaphraseHubSheetView: View {
    var controller: ParaphraseHubController
    var onDismiss: () -> Void

    @Environment(LibraryStore.self) private var library
    @Environment(EnglishDataStore.self) private var dataStore
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        @Bindable var bindable = controller
        let allEntries = ParaphraseHubService.aggregateEntries(from: library.documents, limit: 360)
        let q = controller.searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let filtered = allEntries.filter { item in
            if controller.showStarredOnly && !dataStore.starredParaphraseIds.contains(item.id) {
                return false
            }
            if let subj = controller.selectedSubject, item.subjectType != subj {
                return false
            }
            guard !q.isEmpty else { return true }
            return item.questionPhrase.lowercased().contains(q)
                || item.passagePhrase.lowercased().contains(q)
                || item.chineseNuance.lowercased().contains(q)
                || item.sourceBadge.lowercased().contains(q)
        }

        NavigationStack {
            VStack(spacing: 0) {
                VStack(spacing: 8) {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 13))
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        TextField("搜索题干词、原文替换词或中文考点...", text: $bindable.searchText)
                            .textFieldStyle(.plain)
                            .font(.system(size: 13.5))
                        Button {
                            controller.maskRightSideForRecall.toggle()
                            controller.revealedEntryIds.removeAll()
                        } label: {
                            Text(controller.maskRightSideForRecall ? "遮盖自测·开" : "遮盖自测")
                                .font(.system(size: 11, weight: .bold))
                                .padding(.horizontal, 8.5)
                                .padding(.vertical, 4.5)
                                .background(controller.maskRightSideForRecall ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.surface)
                                .foregroundStyle(controller.maskRightSideForRecall ? Color.white : EnglishPalette.ink)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 7.5)
                    .background(EnglishPalette.subtleFill(for: colorScheme))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            paraphraseFilterChip(title: "全部 (\(allEntries.count))", subj: nil, starredOnly: false)
                            paraphraseFilterChip(title: "已收藏 (\(dataStore.starredParaphraseIds.count))", subj: nil, starredOnly: true)
                            ForEach(DocumentSourceType.selectableSubjects) { s in
                                paraphraseFilterChip(title: s.badgeTitle, subj: s, starredOnly: false)
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(EnglishPalette.surface)
                .overlay(alignment: .bottom) { Divider() }

                ScrollView {
                    LazyVStack(spacing: 9) {
                        ForEach(filtered) { item in
                            let starred = dataStore.starredParaphraseIds.contains(item.id)
                            let isMasked = controller.maskRightSideForRecall && !controller.revealedEntryIds.contains(item.id)

                            VStack(alignment: .leading, spacing: 7) {
                                HStack(spacing: 6) {
                                    Text(item.sourceBadge)
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                    Spacer()
                                    Button {
                                        SpeechService.shared.speak("\(item.questionPhrase). \(item.passagePhrase)", accent: dataStore.pronunciationAccent)
                                    } label: {
                                        Image(systemName: "speaker.wave.2")
                                            .font(.system(size: 12))
                                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                    }
                                    .buttonStyle(.plain)

                                    Button {
                                        dataStore.toggleStarredParaphrase(item.id)
                                    } label: {
                                        Image(systemName: starred ? "star.fill" : "star")
                                            .font(.system(size: 13))
                                            .foregroundStyle(starred ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.mutedInk(for: colorScheme))
                                    }
                                    .buttonStyle(.plain)

                                    if let docId = item.documentId,
                                       let qNum = item.questionNumber,
                                       let doc = library.documents.first(where: { $0.id == docId }) {
                                        Button {
                                            onDismiss()
                                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
                                                library.openExamAtQuestion(document: doc, questionNumber: qNum, dataStore: dataStore)
                                            }
                                        } label: {
                                            Text("原题 ›")
                                                .font(.system(size: 11, weight: .semibold))
                                                .foregroundStyle(EnglishPalette.ink)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }

                                HStack(spacing: 8) {
                                    Text(item.questionPhrase)
                                        .font(dataStore.englishFontStyle.font(size: 14.5, weight: .bold))
                                        .foregroundStyle(EnglishPalette.ink)
                                        .frame(maxWidth: .infinity, alignment: .leading)

                                    Image(systemName: "arrow.left.and.right")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))

                                    Button {
                                        if controller.maskRightSideForRecall {
                                            controller.toggleReveal(item.id)
                                        }
                                    } label: {
                                        Text(isMasked ? "点击揭晓原文替换词" : item.passagePhrase)
                                            .font(
                                                isMasked
                                                    ? .system(size: 12, weight: .semibold)
                                                    : dataStore.englishFontStyle.font(size: 14.5, weight: .semibold)
                                            )
                                            .foregroundStyle(isMasked ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.ink)
                                            .padding(.horizontal, isMasked ? 9 : 0)
                                            .padding(.vertical, isMasked ? 4 : 0)
                                            .background(isMasked ? EnglishPalette.logoBrownSoft(for: colorScheme) : Color.clear)
                                            .clipShape(Capsule())
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                    }
                                    .buttonStyle(.plain)
                                }

                                if !item.chineseNuance.isEmpty {
                                    Text(item.chineseNuance)
                                        .font(.system(size: 12))
                                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                        .lineLimit(2)
                                }
                            }
                            .padding(13)
                            .englishFlatCard(cornerRadius: 13)
                        }
                    }
                    .padding(16)
                }
                .background(EnglishPalette.canvas)
            }
            .navigationTitle("真题同义替换总库")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成", action: onDismiss)
                }
            }
        }
    }

    private func paraphraseFilterChip(title: String, subj: DocumentSourceType?, starredOnly: Bool) -> some View {
        let active = (controller.showStarredOnly == starredOnly) && (controller.selectedSubject == subj)
        return Button {
            controller.showStarredOnly = starredOnly
            controller.selectedSubject = subj
        } label: {
            Text(title)
                .font(.system(size: 11.5, weight: active ? .bold : .medium))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(active ? EnglishPalette.ink : EnglishPalette.subtleFill(for: colorScheme))
                .foregroundStyle(active ? EnglishPalette.invertedInk(for: colorScheme) : EnglishPalette.ink)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 5. Item 8: High-Scoring Writing Sentence Imitation & Template Vault Sheet

struct WritingImitationVaultSheetView: View {
    var controller: WritingVaultController
    var onInsertSentence: ((String) -> Void)? = nil
    var onDismiss: () -> Void

    @Environment(EnglishDataStore.self) private var dataStore
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let list = WritingTemplateVaultService.templates.filter { item in
            if controller.showSavedOnly && !dataStore.savedWritingTemplateIds.contains(item.id) {
                return false
            }
            if controller.selectedCategory != .all && item.category != controller.selectedCategory {
                return false
            }
            return true
        }

        NavigationStack {
            VStack(spacing: 0) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(WritingTemplateCategory.allCases) { cat in
                            let active = !controller.showSavedOnly && controller.selectedCategory == cat
                            Button {
                                controller.showSavedOnly = false
                                controller.selectedCategory = cat
                            } label: {
                                Text(cat.rawValue)
                                    .font(.system(size: 11.5, weight: active ? .bold : .medium))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5.5)
                                    .background(active ? EnglishPalette.ink : EnglishPalette.subtleFill(for: colorScheme))
                                    .foregroundStyle(active ? EnglishPalette.invertedInk(for: colorScheme) : EnglishPalette.ink)
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }

                        let favActive = controller.showSavedOnly
                        Button {
                            controller.showSavedOnly.toggle()
                        } label: {
                            Text("收藏夹 (\(dataStore.savedWritingTemplateIds.count))")
                                .font(.system(size: 11.5, weight: favActive ? .bold : .medium))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5.5)
                                .background(favActive ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.subtleFill(for: colorScheme))
                                .foregroundStyle(favActive ? Color.white : EnglishPalette.ink)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                }
                .background(EnglishPalette.surface)
                .overlay(alignment: .bottom) { Divider() }

                ScrollView {
                    VStack(spacing: 11) {
                        ForEach(list) { tpl in
                            templateCard(tpl)
                        }
                    }
                    .padding(16)
                }
                .background(EnglishPalette.canvas)
            }
            .navigationTitle("高分范文句式仿写与语料夹")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成", action: onDismiss)
                }
            }
        }
    }

    private func templateCard(_ tpl: WritingSentenceTemplate) -> some View {
        let isSaved = dataStore.savedWritingTemplateIds.contains(tpl.id)
        let savedDraft = dataStore.customWritingImitations[tpl.id] ?? ""
        let isPracticing = controller.blindPracticeTemplateIds.contains(tpl.id)
        let currentDraft = controller.draftInputs[tpl.id] ?? savedDraft

        return VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 6) {
                Text(tpl.examScope)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                Text("· \(tpl.title)")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(EnglishPalette.ink)
                Spacer()

                Button {
                    SpeechService.shared.speak(tpl.modelExample, accent: dataStore.pronunciationAccent)
                } label: {
                    Image(systemName: "speaker.wave.2")
                        .font(.system(size: 12))
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                }
                .buttonStyle(.plain)

                Button {
                    dataStore.toggleSavedWritingTemplate(tpl.id)
                } label: {
                    Image(systemName: isSaved ? "bookmark.fill" : "bookmark")
                        .font(.system(size: 13.5))
                        .foregroundStyle(isSaved ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.mutedInk(for: colorScheme))
                }
                .buttonStyle(.plain)
            }

            Text("【中文回译提示】\(tpl.chinesePrompt)")
                .font(.system(size: 12.5))
                .lineSpacing(3)
                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))

            if isPracticing {
                VStack(alignment: .leading, spacing: 7) {
                    TextField(
                        "看上方中文盲写英文高分句（自动核对核心句式词块）...",
                        text: Binding(
                            get: { controller.draftInputs[tpl.id] ?? savedDraft },
                            set: {
                                controller.draftInputs[tpl.id] = $0
                                dataStore.saveCustomWritingImitation(templateId: tpl.id, text: $0)
                            }
                        ),
                        axis: .vertical
                    )
                    .lineLimit(2...4)
                    .font(.system(size: 13.5))
                    .padding(9)
                    .background(EnglishPalette.subtleFill(for: colorScheme))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                    if !currentDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        let check = WritingTemplateVaultService.evaluateImitation(userText: currentDraft, template: tpl)
                        HStack(spacing: 5) {
                            Text("句式契合度 \(check.scorePercentage)%：")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                            ForEach(check.matched, id: \.self) { kw in
                                Text("✓ \(kw)")
                                    .font(.system(size: 10.5, weight: .bold))
                                    .foregroundStyle(EnglishPalette.ink)
                            }
                            ForEach(check.missed, id: \.self) { kw in
                                Text("缺 \(kw)")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                            }
                        }
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 5) {
                    Text(tpl.englishSkeleton)
                        .font(dataStore.englishFontStyle.font(size: 14, weight: .bold))
                        .lineSpacing(3)
                        .foregroundStyle(EnglishPalette.ink)
                        .textSelection(.enabled)

                    Text("范例：\(tpl.modelExample)")
                        .font(dataStore.englishFontStyle.font(size: 13, weight: .regular))
                        .lineSpacing(3)
                        .foregroundStyle(EnglishPalette.ink.opacity(0.84))
                        .textSelection(.enabled)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(EnglishPalette.subtleFill(for: colorScheme))
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            }

            HStack(spacing: 8) {
                Button {
                    withAnimation(.easeOut(duration: 0.15)) {
                        controller.toggleBlindPractice(tpl.id, existingSaved: savedDraft)
                    }
                } label: {
                    Text(isPracticing ? "展开标准句式对照" : "遮盖英文 · 盲译仿写")
                        .font(.system(size: 11.5, weight: .bold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5.5)
                        .background(isPracticing ? EnglishPalette.logoBrownSoft(for: colorScheme) : EnglishPalette.subtleFill(for: colorScheme))
                        .foregroundStyle(isPracticing ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.ink)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)

                Spacer()

                if let onInsertSentence {
                    Button {
                        onInsertSentence(tpl.englishSkeleton)
                        onDismiss()
                    } label: {
                        Text("插入当前作文草稿")
                            .font(.system(size: 11.5, weight: .bold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5.5)
                            .background(EnglishPalette.ink)
                            .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                } else {
                    Button {
                        copyStringToSystemPasteboard(tpl.modelExample)
                        controller.copiedToastId = tpl.id
                    } label: {
                        Text(controller.copiedToastId == tpl.id ? "已复制金句" : "复制范句")
                            .font(.system(size: 11.5, weight: .semibold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5.5)
                            .background(EnglishPalette.subtleFill(for: colorScheme))
                            .foregroundStyle(EnglishPalette.ink)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(14)
        .englishFlatCard(cornerRadius: 14)
    }

    private func copyStringToSystemPasteboard(_ str: String) {
        #if os(iOS)
        UIPasteboard.general.string = str
        #elseif os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(str, forType: .string)
        #endif
    }
}

// MARK: - 6. Item 7: Visual Long-Sentence Clause Hierarchy Tree Component

struct SentenceClauseTreeView: View {
    let sentenceText: String
    @Environment(EnglishDataStore.self) private var dataStore
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let segments = SentenceClauseDecomposer.decompose(sentenceText)

        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: "point.3.connected.trianglepath.dotted")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                Text("长难句主干与修饰层剥离（先抓主干，再挂从句）")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
            }

            ForEach(segments) { seg in
                let isTrunk = seg.role == .mainCore
                HStack(alignment: .top, spacing: 7) {
                    if seg.indentLevel > 0 {
                        Rectangle()
                            .fill(EnglishPalette.border(for: colorScheme))
                            .frame(width: 1.5)
                            .padding(.leading, 8)
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(seg.role.rawValue)
                                .font(.system(size: 10, weight: .bold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1.5)
                                .background(isTrunk ? EnglishPalette.ink : EnglishPalette.logoBrownSoft(for: colorScheme))
                                .foregroundStyle(isTrunk ? EnglishPalette.invertedInk(for: colorScheme) : EnglishPalette.logoBrown(for: colorScheme))
                                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))

                            Text(seg.tip)
                                .font(.system(size: 10.5))
                                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                .lineLimit(1)
                        }

                        Text(seg.text)
                            .font(dataStore.englishFontStyle.font(size: isTrunk ? 14.0 : 13.0, weight: isTrunk ? .bold : .regular))
                            .foregroundStyle(isTrunk ? EnglishPalette.ink : EnglishPalette.ink.opacity(0.86))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.vertical, 4)
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(isTrunk ? EnglishPalette.surface : Color.clear)
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            }
        }
        .padding(10)
        .background(EnglishPalette.subtleFill(for: colorScheme))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

// MARK: - 7. Item 12: Paragraph-Anchored Transparent Freehand Annotation Overlay (Zero Drift on Font Zoom / Translation Toggle)

struct MacVectorInkPoint: Codable, Hashable, Sendable {
    let x: Double
    let y: Double
}

struct MacVectorInkStroke: Codable, Hashable, Sendable {
    let isBrown: Bool
    var points: [MacVectorInkPoint]
}

@MainActor
@Observable
final class FreehandInkController {
    var isDrawingEnabled: Bool = false
    var toolMode: FreehandInkToolMode = .brownMarker
    var macStrokesByKey: [String: [MacVectorInkStroke]] = [:]
    var macActivePointsByKey: [String: [MacVectorInkPoint]] = [:]
    var clearTriggerCounter: Int = 0

    func loadMacStrokes(for key: String, from data: Data?) {
        if let data, let decoded = try? JSONDecoder().decode([MacVectorInkStroke].self, from: data) {
            macStrokesByKey[key] = decoded
        } else {
            macStrokesByKey.removeValue(forKey: key)
        }
        macActivePointsByKey.removeValue(forKey: key)
    }

    func encodedMacData(for key: String) -> Data? {
        guard let strokes = macStrokesByKey[key], !strokes.isEmpty else { return nil }
        return try? JSONEncoder().encode(strokes)
    }

    func clearCachedStrokes(forDocumentPrefix documentId: String) {
        let prefix = documentId + "|"
        for k in Array(macStrokesByKey.keys) where k == documentId || k.hasPrefix(prefix) {
            macStrokesByKey.removeValue(forKey: k)
        }
        for k in Array(macActivePointsByKey.keys) where k == documentId || k.hasPrefix(prefix) {
            macActivePointsByKey.removeValue(forKey: k)
        }
    }
}

#if os(iOS) && canImport(PencilKit)
struct iOSPencilKitOverlayView: UIViewRepresentable {
    let anchorKey: String
    let isDrawingEnabled: Bool
    let toolMode: FreehandInkToolMode
    let clearCounter: Int
    let initialData: Data?
    let colorScheme: ColorScheme
    let onSaveData: (Data?) -> Void

    final class Coordinator: NSObject, PKCanvasViewDelegate {
        var loadedAnchorKey: String = ""
        var lastClearCounter: Int = 0
        var isProgrammaticLoad: Bool = false
        var onSaveData: (Data?) -> Void

        init(onSaveData: @escaping (Data?) -> Void) {
            self.onSaveData = onSaveData
        }

        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
            guard !isProgrammaticLoad else { return }
            let strokesEmpty = canvasView.drawing.strokes.isEmpty
            onSaveData(strokesEmpty ? nil : canvasView.drawing.dataRepresentation())
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(onSaveData: onSaveData)
    }

    func makeUIView(context: Context) -> PKCanvasView {
        let canvas = PKCanvasView()
        canvas.isOpaque = false
        canvas.backgroundColor = .clear
        canvas.drawingPolicy = .anyInput
        canvas.isScrollEnabled = false
        canvas.delegate = context.coordinator
        loadDrawingIfNeeded(into: canvas, coordinator: context.coordinator)
        applyToolAndHitTesting(to: canvas)
        return canvas
    }

    func updateUIView(_ uiView: PKCanvasView, context: Context) {
        context.coordinator.onSaveData = onSaveData
        if context.coordinator.loadedAnchorKey != anchorKey {
            loadDrawingIfNeeded(into: uiView, coordinator: context.coordinator)
        }
        if context.coordinator.lastClearCounter != clearCounter {
            context.coordinator.lastClearCounter = clearCounter
            context.coordinator.isProgrammaticLoad = true
            uiView.drawing = PKDrawing()
            context.coordinator.isProgrammaticLoad = false
            onSaveData(nil)
        }
        applyToolAndHitTesting(to: uiView)
    }

    private func loadDrawingIfNeeded(into canvas: PKCanvasView, coordinator: Coordinator) {
        coordinator.loadedAnchorKey = anchorKey
        coordinator.lastClearCounter = clearCounter
        coordinator.isProgrammaticLoad = true
        if let initialData, let drawing = try? PKDrawing(data: initialData) {
            canvas.drawing = drawing
        } else {
            canvas.drawing = PKDrawing()
        }
        coordinator.isProgrammaticLoad = false
    }

    private func applyToolAndHitTesting(to canvas: PKCanvasView) {
        canvas.isUserInteractionEnabled = isDrawingEnabled
        switch toolMode {
        case .brownMarker:
            let uiBrown = UIColor(red: 0.659, green: 0.365, blue: 0.259, alpha: 0.72)
            canvas.tool = PKInkingTool(.marker, color: uiBrown, width: 8.0)
        case .darkPen:
            let uiInk = (colorScheme == .dark) ? UIColor.white : UIColor.black
            canvas.tool = PKInkingTool(.pen, color: uiInk, width: 2.2)
        case .eraser:
            canvas.tool = PKEraserTool(.vector)
        }
    }
}
#endif

struct PassageFreehandInkOverlay: View {
    let anchorKey: String
    var controller: FreehandInkController
    @Environment(EnglishDataStore.self) private var dataStore
    @Environment(\.colorScheme) private var colorScheme

    init(anchorKey: String, controller: FreehandInkController) {
        self.anchorKey = anchorKey
        self.controller = controller
    }

    init(documentId: String, controller: FreehandInkController) {
        self.anchorKey = documentId
        self.controller = controller
    }

    var body: some View {
        #if os(iOS) && canImport(PencilKit)
        iOSPencilKitOverlayView(
            anchorKey: anchorKey,
            isDrawingEnabled: controller.isDrawingEnabled,
            toolMode: controller.toolMode,
            clearCounter: controller.clearTriggerCounter,
            initialData: dataStore.freehandStrokeData(forDocument: anchorKey),
            colorScheme: colorScheme
        ) { newData in
            dataStore.setFreehandStrokeData(forDocument: anchorKey, data: newData)
        }
        .allowsHitTesting(controller.isDrawingEnabled)
        #else
        Canvas { ctx, _ in
            let brown = EnglishPalette.logoBrown(for: colorScheme).opacity(0.76)
            let dark = EnglishPalette.ink.opacity(0.85)
            let strokes = controller.macStrokesByKey[anchorKey] ?? []
            let activePoints = controller.macActivePointsByKey[anchorKey] ?? []

            for stroke in strokes where stroke.points.count >= 2 {
                var path = Path()
                path.move(to: CGPoint(x: stroke.points[0].x, y: stroke.points[0].y))
                for pt in stroke.points.dropFirst() {
                    path.addLine(to: CGPoint(x: pt.x, y: pt.y))
                }
                ctx.stroke(
                    path,
                    with: .color(stroke.isBrown ? brown : dark),
                    style: StrokeStyle(lineWidth: stroke.isBrown ? 4.5 : 2.0, lineCap: .round, lineJoin: .round)
                )
            }

            if activePoints.count >= 2 {
                var live = Path()
                live.move(to: CGPoint(x: activePoints[0].x, y: activePoints[0].y))
                for pt in activePoints.dropFirst() {
                    live.addLine(to: CGPoint(x: pt.x, y: pt.y))
                }
                let isBrown = (controller.toolMode == .brownMarker)
                ctx.stroke(
                    live,
                    with: .color(isBrown ? brown : dark),
                    style: StrokeStyle(lineWidth: isBrown ? 4.5 : 2.0, lineCap: .round, lineJoin: .round)
                )
            }
        }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 1)
                .onChanged { val in
                    guard controller.isDrawingEnabled else { return }
                    if controller.toolMode == .eraser {
                        let loc = val.location
                        var current = controller.macStrokesByKey[anchorKey] ?? []
                        current.removeAll { st in
                            st.points.contains { hypot($0.x - loc.x, $0.y - loc.y) < 18 }
                        }
                        controller.macStrokesByKey[anchorKey] = current
                    } else {
                        var pts = controller.macActivePointsByKey[anchorKey] ?? []
                        pts.append(MacVectorInkPoint(x: val.location.x, y: val.location.y))
                        controller.macActivePointsByKey[anchorKey] = pts
                    }
                }
                .onEnded { _ in
                    guard controller.isDrawingEnabled else { return }
                    let pts = controller.macActivePointsByKey[anchorKey] ?? []
                    if controller.toolMode != .eraser && pts.count >= 2 {
                        var current = controller.macStrokesByKey[anchorKey] ?? []
                        current.append(
                            MacVectorInkStroke(
                                isBrown: controller.toolMode == .brownMarker,
                                points: pts
                            )
                        )
                        controller.macStrokesByKey[anchorKey] = current
                    }
                    controller.macActivePointsByKey.removeValue(forKey: anchorKey)
                    dataStore.setFreehandStrokeData(forDocument: anchorKey, data: controller.encodedMacData(for: anchorKey))
                }
        )
        .allowsHitTesting(controller.isDrawingEnabled)
        .onAppear {
            controller.loadMacStrokes(for: anchorKey, from: dataStore.freehandStrokeData(forDocument: anchorKey))
        }
        .onChange(of: anchorKey) { _, newKey in
            controller.loadMacStrokes(for: newKey, from: dataStore.freehandStrokeData(forDocument: newKey))
        }
        .onChange(of: controller.clearTriggerCounter) { _, _ in
            controller.macStrokesByKey.removeValue(forKey: anchorKey)
            controller.macActivePointsByKey.removeValue(forKey: anchorKey)
            dataStore.setFreehandStrokeData(forDocument: anchorKey, data: nil)
        }
        #endif
    }
}
