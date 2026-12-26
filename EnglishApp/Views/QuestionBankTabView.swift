import SwiftUI
import UniformTypeIdentifiers

struct QuestionBankTabView: View {
    @Environment(LibraryStore.self) private var library
    @Environment(EnglishDataStore.self) private var dataStore
    @Environment(ICloudFolderSyncService.self) private var cloudSync
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        @Bindable var bindableLibrary = library

        VStack(spacing: 0) {
            topCenteredSubjectHeader

            dimensionAndNotebooksHeader

            if library.examBrowseDimension == .byYear {
                byYearSplitMasterDetailView
            } else {
                byQuestionTypeListView
            }
        }
        .background(EnglishPalette.canvas)
        .fileImporter(
            isPresented: $bindableLibrary.showingImporter,
            allowedContentTypes: [.json, .audio],
            allowsMultipleSelection: true
        ) { result in
            if case .success(let urls) = result, !urls.isEmpty {
                do {
                    _ = try library.importDocuments(from: urls)
                    if cloudSync.isConnected {
                        cloudSync.syncNow(dataStore: dataStore, libraryStore: library)
                    }
                } catch {
                    library.importErrorMessage = error.localizedDescription
                }
            }
        }
        .sheet(item: $bindableLibrary.activeExamNotebookSheet) { kind in
            ExamNotebookSheetView(kind: kind)
        }
        .sheet(item: $bindableLibrary.activeWrongQuestionDrill) { drill in
            WrongQuestionDrillSheetView(drill: drill) {
                library.activeWrongQuestionDrill = nil
            }
        }
        #if os(iOS)
        .fullScreenCover(item: $bindableLibrary.activeMockExamSession) { mock in
            FullMockExamWorkspaceView(mockSession: mock) {
                library.activeMockExamSession = nil
            }
        }
        #else
        .sheet(item: $bindableLibrary.activeMockExamSession) { mock in
            FullMockExamWorkspaceView(mockSession: mock) {
                library.activeMockExamSession = nil
            }
            .frame(minWidth: 1040, minHeight: 700)
        }
        #endif
        #if os(iOS)
        .fullScreenCover(item: $bindableLibrary.activeExamDocument) { doc in
            let session = library.examSession(for: doc, defaultSerif: dataStore.preferSerifPassageFont, dataStore: dataStore)
            ExamSplitWorkspaceView(document: doc, session: session) {
                library.activeExamDocument = nil
            }
        }
        #else
        .sheet(item: $bindableLibrary.activeExamDocument) { doc in
            let session = library.examSession(for: doc, defaultSerif: dataStore.preferSerifPassageFont, dataStore: dataStore)
            ExamSplitWorkspaceView(document: doc, session: session) {
                library.activeExamDocument = nil
            }
            .frame(minWidth: 1020, minHeight: 680)
        }
        #endif
    }

    // MARK: - Compact Top Subject Header (with Paper Count Badges)
    private var topCenteredSubjectHeader: some View {
        ZStack {
            Menu {
                ForEach(DocumentSourceType.selectableSubjects) { subj in
                    let count = library.paperCount(for: subj)
                    Button {
                        withAnimation(.easeOut(duration: 0.16)) {
                            library.selectExamSubject(subj)
                        }
                    } label: {
                        HStack {
                            Text("\(subj.dropdownTitle)（\(count) 篇）")
                            if library.selectedExamSubject == subj {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    Text(library.selectedExamSubject.dropdownTitle)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(EnglishPalette.ink)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 7.5)
                .background(EnglishPalette.surface)
                .clipShape(Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(EnglishPalette.border(for: colorScheme), lineWidth: 0.6)
                )
            }
            .buttonStyle(.plain)

            HStack {
                Button {
                    library.ensureAllSubjectsHydratedIfNeeded()
                    library.showingGlobalSpotlight = true
                } label: {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(EnglishPalette.ink)
                        .frame(width: 32, height: 32)
                        .background(EnglishPalette.surface)
                        .clipShape(Circle())
                        .overlay(
                            Circle()
                                .strokeBorder(EnglishPalette.border(for: colorScheme), lineWidth: 0.6)
                        )
                }
                .buttonStyle(.plain)

                Spacer()

                Button {
                    library.showingImporter = true
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(EnglishPalette.ink)
                        .frame(width: 32, height: 32)
                        .background(EnglishPalette.surface)
                        .clipShape(Circle())
                        .overlay(
                            Circle()
                                .strokeBorder(EnglishPalette.border(for: colorScheme), lineWidth: 0.6)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 7)
    }

    // MARK: - Compact Segmented Bar + 3 Study Notebooks Strip (错题本 · 收藏题 · 长难句本)
    private var dimensionAndNotebooksHeader: some View {
        let wrongCount = library.wrongQuestionItems(dataStore: dataStore).count
        let bookmarkCount = library.bookmarkedQuestionItems(dataStore: dataStore).count
        let sentenceCount = dataStore.savedSentences.count

        return VStack(spacing: 7) {
            HStack(spacing: 4) {
                ForEach(ExamBrowseDimension.allCases) { dim in
                    let active = library.examBrowseDimension == dim
                    Button {
                        withAnimation(.easeOut(duration: 0.16)) {
                            library.examBrowseDimension = dim
                        }
                    } label: {
                        Text(dim.rawValue)
                            .font(.system(size: 13.5, weight: active ? .bold : .medium))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6.5)
                            .background(active ? EnglishPalette.surface : Color.clear)
                            .foregroundStyle(active ? EnglishPalette.ink : EnglishPalette.mutedInk(for: colorScheme))
                            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3)
            .background(EnglishPalette.subtleFill(for: colorScheme))
            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))

            HStack(spacing: 5) {
                notebookQuickPill(
                    icon: "exclamationmark.triangle",
                    title: "错题",
                    count: wrongCount,
                    highlight: wrongCount > 0
                ) {
                    library.ensureAllSubjectsHydratedIfNeeded()
                    library.notebookPracticeSelections.removeAll()
                    library.notebookPracticeRevealedKeys.removeAll()
                    library.activeExamNotebookSheet = .wrongQuestions
                }

                notebookQuickPill(
                    icon: "bookmark",
                    title: "收藏",
                    count: bookmarkCount,
                    highlight: false
                ) {
                    library.ensureAllSubjectsHydratedIfNeeded()
                    library.notebookPracticeSelections.removeAll()
                    library.notebookPracticeRevealedKeys.removeAll()
                    library.activeExamNotebookSheet = .bookmarkedQuestions
                }

                notebookQuickPill(
                    icon: "quote.bubble",
                    title: "长难句",
                    count: sentenceCount,
                    highlight: false
                ) {
                    library.ensureAllSubjectsHydratedIfNeeded()
                    library.activeExamNotebookSheet = .savedSentences
                }

                notebookQuickPill(
                    icon: "arrow.left.arrow.right",
                    title: "同义库",
                    count: dataStore.starredParaphraseIds.count,
                    highlight: false
                ) {
                    library.ensureAllSubjectsHydratedIfNeeded()
                    library.showingParaphraseHub = true
                }

                notebookQuickPill(
                    icon: "text.append",
                    title: "范文夹",
                    count: dataStore.savedWritingTemplateIds.count,
                    highlight: false
                ) {
                    library.pendingWritingInsertCallback = nil
                    library.showingWritingVault = true
                }
            }

            TodayStudyPlanBannerView()
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 7)
    }

    private func notebookQuickPill(
        icon: String,
        title: String,
        count: Int,
        highlight: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(highlight ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.mutedInk(for: colorScheme))
                Text(title)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(EnglishPalette.ink)
                Text("\(count)")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(highlight ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.mutedInk(for: colorScheme))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .background(EnglishPalette.surface)
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(EnglishPalette.border(for: colorScheme), lineWidth: 0.5)
            )
        }
        .buttonStyle(EnglishPressButtonStyle())
    }

    // MARK: - Mode 1: 按年份 (Compact Left Year Sidebar + 100-Pt Scaled Score + Right Section Cards)
    private var byYearSplitMasterDetailView: some View {
        let years = library.sortedYearsForSelectedSubject
        let activePapers = library.papersInActiveSidebarYear
        let doneInActiveYear = activePapers.filter { dataStore.isDocumentCompleted($0.id) }.count
        let yearTotalQs = activePapers.reduce(0) { $0 + $1.allQuestions.count }
        let scaledSummary = library.scaledYearScore(year: library.activeSidebarYear, dataStore: dataStore)

        let isIELTS = library.selectedExamSubject == .ielts
        let isCET = (library.selectedExamSubject == .cet4 || library.selectedExamSubject == .cet6)

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                Text(library.sidebarHeaderTitle(forYear: library.activeSidebarYear))
                    .font(.system(size: 12, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                Text("· 已做 \(doneInActiveYear)/\(activePapers.count) 篇 · 共 \(yearTotalQs) 题")
                    .font(.system(size: 11.5))
                    .monospacedDigit()
                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                Spacer()
                if let scaledSummary, !isIELTS, !isCET {
                    Text(String(format: "套卷估分 %.1f / %.0f 分", scaledSummary.earnedPoints, scaledSummary.attemptedMaxPoints))
                        .font(.system(size: 11, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                } else {
                    Text(isIELTS ? "共 \(years.count) 册" : "共 \(years.count) 年")
                        .font(.system(size: 11, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                }
            }
            .padding(.horizontal, 16)

            HStack(alignment: .top, spacing: 9) {
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 6) {
                        ForEach(years, id: \.self) { yr in
                            yearSidebarPill(year: yr)
                        }
                    }
                    .padding(.bottom, 92)
                }
                .frame(width: 60)

                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 6.5) {
                        if let scaledSummary,
                           (library.selectedExamSubject == .kaoyan || library.selectedExamSubject == .kaoyan2) {
                            HStack(spacing: 8) {
                                Image(systemName: "chart.bar.doc.horizontal")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                Text(
                                    scaledSummary.completedSections == scaledSummary.totalSections
                                        ? String(format: "整卷 100 分制总评：%.1f / 100 分", scaledSummary.earnedPoints)
                                        : String(format: "已完成 %d/%d 节 · 折算得分 %.1f / %.0f 分（整卷 100 分）",
                                                 scaledSummary.completedSections,
                                                 scaledSummary.totalSections,
                                                 scaledSummary.earnedPoints,
                                                 scaledSummary.attemptedMaxPoints)
                                )
                                .font(.system(size: 11.5, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(EnglishPalette.ink)
                                Spacer()
                            }
                            .padding(.horizontal, 11)
                            .padding(.vertical, 8)
                            .englishFlatCard(cornerRadius: 11, highlightBorder: true)
                        }

                        if isIELTS {
                            let testSummaries = library.ieltsTestBandSummaries(year: library.activeSidebarYear, dataStore: dataStore)
                            ForEach(testSummaries) { tSummary in
                                let testDocs = activePapers.filter { LibraryStore.ieltsTestNumber(for: $0) == tSummary.testNumber }
                                ieltsTestHeaderAndBandCard(summary: tSummary)
                                ForEach(testDocs) { doc in
                                    sectionPaperRowCard(doc: doc, showYearPrefix: false)
                                }
                            }
                        } else if isCET {
                            let setSummaries = library.cetSetScoreSummaries(year: library.activeSidebarYear, dataStore: dataStore)
                            ForEach(Array(setSummaries.enumerated()), id: \.element.id) { idx, cSummary in
                                cetSetHeaderAndScoreCard(summary: cSummary, isFirst: idx == 0)
                                ForEach(cSummary.docs) { doc in
                                    sectionPaperRowCard(doc: doc, showYearPrefix: false)
                                }
                            }
                        } else {
                            if !activePapers.isEmpty {
                                HStack {
                                    Text("\(String(library.activeSidebarYear)) 真题整卷演练（180 分钟锁定解析）")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                    Spacer()
                                    Button {
                                        library.startFullMockExam(
                                            title: "\(String(library.activeSidebarYear)) \(library.selectedExamSubject.badgeTitle) 全真模考",
                                            subtitle: "180 分钟整卷闭卷计时",
                                            docs: activePapers,
                                            totalMinutes: 180
                                        )
                                    } label: {
                                        HStack(spacing: 3) {
                                            Image(systemName: "timer")
                                                .font(.system(size: 10, weight: .bold))
                                            Text("全真模考")
                                                .font(.system(size: 11, weight: .bold))
                                        }
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 4)
                                        .background(EnglishPalette.ink)
                                        .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                                        .clipShape(Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                            }
                            ForEach(activePapers) { doc in
                                sectionPaperRowCard(doc: doc, showYearPrefix: false)
                            }
                        }

                        if doneInActiveYear > 0 {
                            HStack(spacing: 8) {
                                Text(isIELTS ? "需要重刷本册真题？" : "需要重刷本年真题？")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))

                                Button {
                                    let ids = Set(activePapers.map(\.id))
                                    dataStore.clearAttempts(forDocumentIds: ids)
                                    library.resetSessions(forDocumentIds: ids)
                                } label: {
                                    Text(isIELTS ? "重置本册" : "重置本年")
                                        .font(.system(size: 11.5, weight: .bold))
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(EnglishPalette.logoBrownSoft(for: colorScheme))
                                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                        .clipShape(Capsule())
                                }
                                .buttonStyle(EnglishPressButtonStyle())
                            }
                            .padding(.top, 8)
                        }
                    }
                    .padding(.bottom, 92)
                }
            }
            .padding(.horizontal, 14)
        }
    }

    @ViewBuilder
    private func cetSetHeaderAndScoreCard(summary: CETSetScoreSummary, isFirst: Bool) -> some View {
        HStack(spacing: 7) {
            Text(summary.displayTitle)
                .font(.system(size: 12.5, weight: .bold, design: .serif))
                .foregroundStyle(EnglishPalette.ink)

            if let proj = summary.projected710 {
                let isFull = summary.completedSections >= summary.totalSections && summary.totalSections >= 5
                let finalScore = isFull ? summary.earned710 : proj
                let passed = finalScore >= 425.0
                let tag = finalScore >= 550.0 ? "优秀" : (passed ? "过级" : "待冲刺")
                Text(
                    isFull
                        ? String(format: "总评 %.0f / 710 (%@)", finalScore, tag)
                        : String(format: "预估 %.0f / 710 (%d/%d节)", finalScore, summary.completedSections, summary.totalSections)
                )
                .font(.system(size: 10.5, weight: .bold))
                .monospacedDigit()
                .padding(.horizontal, 7.5)
                .padding(.vertical, 2.5)
                .background(passed ? EnglishPalette.logoBrownSoft(for: colorScheme) : EnglishPalette.subtleFill(for: colorScheme))
                .foregroundStyle(passed ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.ink)
                .clipShape(Capsule())
            }

            Spacer(minLength: 4)

            if !summary.docs.isEmpty {
                Button {
                    let mins = (library.selectedExamSubject == .cet4) ? 125 : 130
                    library.startFullMockExam(
                        title: "\(String(library.activeSidebarYear))年\(summary.displayTitle) 全真模考",
                        subtitle: "\(mins) 分钟闭卷计时 · 710分制成绩单",
                        docs: summary.docs,
                        totalMinutes: mins
                    )
                } label: {
                    HStack(spacing: 2.5) {
                        Image(systemName: "timer")
                            .font(.system(size: 9.5, weight: .bold))
                        Text("全真模考")
                            .font(.system(size: 10.5, weight: .bold))
                    }
                    .padding(.horizontal, 7.5)
                    .padding(.vertical, 3)
                    .background(EnglishPalette.subtleFill(for: colorScheme))
                    .foregroundStyle(EnglishPalette.ink)
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6.5)
        .padding(.top, isFirst ? 0 : 4)
    }

    @ViewBuilder
    private func ieltsTestHeaderAndBandCard(summary: IELTSTestBandSummary) -> some View {
        HStack(spacing: 7) {
            Text("Test \(summary.testNumber)")
                .font(.system(size: 12.5, weight: .bold, design: .serif))
                .foregroundStyle(EnglishPalette.ink)

            if let rBand = summary.readingBand {
                let isFull = summary.readingCompleted >= summary.readingTotalSections && summary.readingTotalSections >= 3
                Text(
                    isFull
                        ? String(format: "阅读 Band %.1f (%d/%d)", rBand, summary.readingCorrect, summary.readingAttemptedQuestions)
                        : String(format: "阅读预估 Band %.1f (%d/%d篇)", rBand, summary.readingCompleted, summary.readingTotalSections)
                )
                .font(.system(size: 10.5, weight: .bold))
                .monospacedDigit()
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(EnglishPalette.logoBrownSoft(for: colorScheme))
                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                .clipShape(Capsule())
            }

            if let lBand = summary.listeningBand {
                let isFull = summary.listeningCompleted >= summary.listeningTotalSections && summary.listeningTotalSections >= 4
                Text(
                    isFull
                        ? String(format: "听力 Band %.1f (%d/%d)", lBand, summary.listeningCorrect, summary.listeningAttemptedQuestions)
                        : String(format: "听力预估 Band %.1f (%d/%d节)", lBand, summary.listeningCompleted, summary.listeningTotalSections)
                )
                .font(.system(size: 10.5, weight: .bold))
                .monospacedDigit()
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(EnglishPalette.subtleFill(for: colorScheme))
                .foregroundStyle(EnglishPalette.ink)
                .clipShape(Capsule())
            }

            Spacer(minLength: 4)

            let testPapers = library.papers(inYear: library.activeSidebarYear).filter {
                LibraryStore.ieltsTestNumber(for: $0) == summary.testNumber
            }
            let lDocs = testPapers.filter { $0.sectionBadge.hasPrefix("L") }
            let rDocs = testPapers.filter { $0.sectionBadge.hasPrefix("P") }
            let fullWrittenDocs = testPapers.filter {
                $0.sectionBadge.hasPrefix("L") || $0.sectionBadge.hasPrefix("P") || $0.sectionBadge.hasPrefix("W")
            }

            if !lDocs.isEmpty {
                Button {
                    library.startFullMockExam(
                        title: "\(library.sidebarLabel(forYear: library.activeSidebarYear)) Test \(summary.testNumber) 听力模考",
                        subtitle: "35 分钟连播计时 · Part 1–4 播完自动切节",
                        docs: lDocs,
                        totalMinutes: 35
                    )
                } label: {
                    Text("听力模考")
                        .font(.system(size: 10.5, weight: .bold))
                        .padding(.horizontal, 7.5)
                        .padding(.vertical, 3)
                        .background(EnglishPalette.subtleFill(for: colorScheme))
                        .foregroundStyle(EnglishPalette.ink)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }

            if !rDocs.isEmpty {
                Button {
                    library.startFullMockExam(
                        title: "\(library.sidebarLabel(forYear: library.activeSidebarYear)) Test \(summary.testNumber) 阅读模考",
                        subtitle: "60 分钟闭卷计时 · 9分制折算成绩单",
                        docs: rDocs,
                        totalMinutes: 60
                    )
                } label: {
                    Text("阅读模考")
                        .font(.system(size: 10.5, weight: .bold))
                        .padding(.horizontal, 7.5)
                        .padding(.vertical, 3)
                        .background(EnglishPalette.subtleFill(for: colorScheme))
                        .foregroundStyle(EnglishPalette.ink)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }

            if !lDocs.isEmpty && !rDocs.isEmpty {
                Button {
                    library.startFullMockExam(
                        title: "\(library.sidebarLabel(forYear: library.activeSidebarYear)) Test \(summary.testNumber) 听说读写整卷连考",
                        subtitle: "155 分钟全真连考 · 听力播完自动进入阅读与写作",
                        docs: fullWrittenDocs,
                        totalMinutes: 155
                    )
                } label: {
                    HStack(spacing: 2.5) {
                        Image(systemName: "timer")
                            .font(.system(size: 9.5, weight: .bold))
                        Text("全套连考")
                            .font(.system(size: 10.5, weight: .bold))
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(EnglishPalette.ink)
                    .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6.5)
        .padding(.top, summary.testNumber > 1 ? 4 : 0)
    }

    private func yearSidebarPill(year: Int) -> some View {
        let isSelected = library.activeSidebarYear == year
        let yearPapers = library.papers(inYear: year)
        let doneCount = yearPapers.filter { dataStore.isDocumentCompleted($0.id) }.count
        let allDone = !yearPapers.isEmpty && doneCount == yearPapers.count

        return Button {
            withAnimation(.easeOut(duration: 0.14)) {
                library.activeSidebarYear = year
            }
        } label: {
            VStack(spacing: 1.5) {
                HStack(spacing: 2.5) {
                    Text(library.sidebarLabel(forYear: year))
                        .font(.system(size: 13.5, weight: .bold, design: .serif))
                        .monospacedDigit()
                    if allDone {
                        Circle()
                            .fill(EnglishPalette.logoBrown(for: colorScheme))
                            .frame(width: 4.5, height: 4.5)
                    }
                }
                Text("\(doneCount)/\(yearPapers.count)")
                    .font(.system(size: 10, weight: .medium))
                    .monospacedDigit()
                    .opacity(0.74)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 7.5)
            .background(isSelected ? EnglishPalette.ink : EnglishPalette.surface)
            .foregroundStyle(isSelected ? EnglishPalette.invertedInk(for: colorScheme) : EnglishPalette.ink)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(isSelected ? Color.clear : EnglishPalette.border(for: colorScheme), lineWidth: 0.5)
            )
        }
        .buttonStyle(.plain)
    }

    private func sectionPaperRowCard(doc: ArticleDocument, showYearPrefix: Bool) -> some View {
        let best = dataStore.bestAttempt(forDocument: doc.id)
        let inProgress = library.hasInProgressAnswers(for: doc.id, dataStore: dataStore)

        return Button {
            library.activeExamDocument = doc
        } label: {
            HStack(spacing: 10) {
                Circle()
                    .fill(inProgress ? EnglishPalette.logoBrownSoft(for: colorScheme) : EnglishPalette.subtleFill(for: colorScheme))
                    .frame(width: 30, height: 30)
                    .overlay {
                        Text(doc.sectionBadge)
                            .font(.system(size: 12, weight: .bold, design: .serif))
                            .foregroundStyle(inProgress ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.ink)
                    }

                VStack(alignment: .leading, spacing: 2.5) {
                    Text(showYearPrefix ? "\(library.sidebarLabel(forYear: doc.year)) · \(doc.sectionName)" : doc.sectionName)
                        .font(.system(size: 14.5, weight: .bold))
                        .foregroundStyle(EnglishPalette.ink)
                        .lineLimit(1)

                    Text("\(doc.allQuestions.count) 题 · 建议 \(doc.recommendedMinutes)m · \(doc.title)")
                        .font(.system(size: 11))
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                statusCapsule(best: best, inProgress: inProgress)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 8.5)
            .englishFlatCard(cornerRadius: 12, highlightBorder: inProgress)
        }
        .buttonStyle(EnglishPressButtonStyle())
    }

    @ViewBuilder
    private func statusCapsule(best: AttemptRecord?, inProgress: Bool) -> some View {
        if inProgress {
            HStack(spacing: 3) {
                Image(systemName: "play.fill")
                    .font(.system(size: 8))
                Text("继续")
                    .font(.system(size: 11, weight: .bold))
            }
            .padding(.horizontal, 8.5)
            .padding(.vertical, 4)
            .background(EnglishPalette.logoBrown(for: colorScheme))
            .foregroundStyle(.white)
            .clipShape(Capsule())
        } else if let best {
            let pct = Int((Double(best.correctCount) / Double(max(1, best.totalCount)) * 100).rounded())
            HStack(spacing: 2.5) {
                Image(systemName: "checkmark")
                    .font(.system(size: 9, weight: .bold))
                Text("\(pct)%")
                    .font(.system(size: 11, weight: .bold))
                    .monospacedDigit()
            }
            .padding(.horizontal, 8.5)
            .padding(.vertical, 4)
            .background(EnglishPalette.ink)
            .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
            .clipShape(Capsule())
        } else {
            Text("未做")
                .font(.system(size: 11, weight: .medium))
                .padding(.horizontal, 8.5)
                .padding(.vertical, 4)
                .background(EnglishPalette.subtleFill(for: colorScheme))
                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                .clipShape(Capsule())
        }
    }

    // MARK: - Mode 2: 按题型 (Compact Cards)
    private var byQuestionTypeListView: some View {
        let groups = library.papersGroupedByQuestionType

        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                ForEach(groups) { group in
                    LazyVStack(alignment: .leading, spacing: 7) {
                        HStack {
                            Text(group.groupTitle)
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(EnglishPalette.ink)
                            Spacer()
                            EnglishPlainMetaText(text: "\(group.papers.count) 篇")
                        }
                        .padding(.horizontal, 4)

                        ForEach(group.papers) { doc in
                            sectionPaperRowCard(doc: doc, showYearPrefix: true)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .padding(.bottom, 92)
        }
    }
}

// MARK: - Dedicated Wrong-Questions, Bookmarked-Questions & Saved-Long-Sentences Sheet

struct ExamNotebookSheetView: View {
    let kind: ExamNotebookSheetKind

    @Environment(LibraryStore.self) private var library
    @Environment(EnglishDataStore.self) private var dataStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        @Bindable var bindableLibrary = library

        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    switch kind {
                    case .wrongQuestions:
                        let items = library.wrongQuestionItems(dataStore: dataStore)
                        if items.isEmpty {
                            emptyPlaceholder(
                                icon: "checkmark.seal",
                                title: "当前暂无待攻克错题",
                                subtitle: dataStore.dismissedWrongQuestionKeys.isEmpty
                                    ? "完成任意真题交卷后，答错的题目会自动归集至此供独立二刷复盘。"
                                    : "已掌握的错题已被你移出。如需重新拉回全部历史错题，可点击下方恢复。"
                            )
                            if !dataStore.dismissedWrongQuestionKeys.isEmpty {
                                Button {
                                    dataStore.restoreAllDismissedWrongQuestions()
                                } label: {
                                    Text("恢复已移出的历史错题（\(dataStore.dismissedWrongQuestionKeys.count) 题）")
                                        .font(.caption.weight(.bold))
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 10)
                                        .background(EnglishPalette.subtleFill(for: colorScheme))
                                        .foregroundStyle(EnglishPalette.ink)
                                        .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        } else {
                            let weakness = library.wrongQuestionTypeStats(dataStore: dataStore)
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("高频错题专项抽查（共 \(items.count) 题待攻克）")
                                            .font(.system(size: 14.5, weight: .bold))
                                            .foregroundStyle(EnglishPalette.ink)
                                        Text("连续 2 次重练做对自动归档移出错题池")
                                            .font(.system(size: 11.5))
                                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                    }
                                    Spacer()
                                    Button {
                                        library.startRandomWrongQuestionsDrill(count: 15, dataStore: dataStore)
                                    } label: {
                                        HStack(spacing: 4) {
                                            Image(systemName: "bolt.fill")
                                                .font(.system(size: 11))
                                            Text("抽 15 题重练")
                                                .font(.system(size: 12.5, weight: .bold))
                                        }
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 8)
                                        .background(EnglishPalette.ink)
                                        .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                                        .clipShape(Capsule())
                                    }
                                    .buttonStyle(EnglishPressButtonStyle())
                                }

                                if !weakness.isEmpty {
                                    Divider()
                                    ScrollView(.horizontal, showsIndicators: false) {
                                        HStack(spacing: 7) {
                                            ForEach(weakness.prefix(6)) { w in
                                                VStack(alignment: .leading, spacing: 2) {
                                                    Text("\(w.subjectTitle) · \(w.typeTitle)")
                                                        .font(.system(size: 11, weight: .bold))
                                                        .foregroundStyle(EnglishPalette.ink)
                                                    Text("正确率 \(w.accuracyPercentage)% · 错 \(w.activeWrongCount) 题")
                                                        .font(.system(size: 10.5, design: .monospaced))
                                                        .foregroundStyle(w.activeWrongCount > 0 ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.mutedInk(for: colorScheme))
                                                }
                                                .padding(.horizontal, 9)
                                                .padding(.vertical, 6)
                                                .background(EnglishPalette.subtleFill(for: colorScheme))
                                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                            }
                                        }
                                    }
                                }
                            }
                            .padding(13)
                            .englishFlatCard(cornerRadius: 14, highlightBorder: true)

                            ForEach(items) { item in
                                aggregatedQuestionPracticeCard(item: item, isWrongMode: true)
                            }
                        }

                    case .bookmarkedQuestions:
                        let items = library.bookmarkedQuestionItems(dataStore: dataStore)
                        if items.isEmpty {
                            emptyPlaceholder(
                                icon: "bookmark",
                                title: "暂无重点收藏题",
                                subtitle: "在做题界面轻触题卡右上角书签图标，即可将经典好题归入此处反复揣摩。"
                            )
                        } else {
                            ForEach(items) { item in
                                aggregatedQuestionPracticeCard(item: item, isWrongMode: false)
                            }
                        }

                    case .savedSentences:
                        if dataStore.savedSentences.isEmpty {
                            emptyPlaceholder(
                                icon: "quote.bubble",
                                title: "暂无收藏长难句",
                                subtitle: "在真题阅读点词弹窗或展开段译卡片时点击「收藏长难句」，即可连同译文与出处存入此处。"
                            )
                        } else {
                            ForEach(dataStore.savedSentences) { saved in
                                savedSentenceCard(saved: saved, bindableLibrary: bindableLibrary)
                            }
                        }
                    }
                }
                .padding(16)
            }
            .background(EnglishPalette.canvas)
            .navigationTitle(kind.rawValue)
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

    private func emptyPlaceholder(icon: String, title: String, subtitle: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 30))
                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
            Text(title)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(EnglishPalette.ink)
            Text(subtitle)
                .font(.caption)
                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 18)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 44)
        .englishFlatCard(cornerRadius: 15)
    }

    private func aggregatedQuestionPracticeCard(item: AggregatedExamQuestionItem, isWrongMode: Bool) -> some View {
        let rePicked = library.notebookPracticeSelections[item.key] ?? ""
        let revealed = library.notebookPracticeRevealedKeys.contains(item.key) || !rePicked.isEmpty
        let opts = item.question.options ?? item.group.sharedOptions ?? []

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text("\(item.document.displayYearOrBookLabel) \(item.document.sourceType.badgeTitle) · \(item.document.sectionName) · 第 \(item.question.number) 题")
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))

                Spacer()

                Button {
                    library.openExamAtQuestion(
                        document: item.document,
                        questionNumber: item.question.number,
                        dataStore: dataStore
                    )
                } label: {
                    Text("原卷精读 ›")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(EnglishPalette.ink)
                }
                .buttonStyle(.plain)
            }

            Text(item.question.prompt)
                .font(.system(size: 15, weight: .semibold))
                .lineSpacing(3)
                .foregroundStyle(EnglishPalette.ink)

            if !opts.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(opts) { opt in
                        let parts = opt.splitBilingualParts
                        let isSelected = rePicked == opt.key
                        let isAccepted = item.question.acceptedAnswers.contains { AnswerEvaluator.normalize($0) == AnswerEvaluator.normalize(opt.key) }

                        Button {
                            withAnimation(.easeOut(duration: 0.15)) {
                                library.notebookPracticeSelections[item.key] = opt.key
                                library.notebookPracticeRevealedKeys.insert(item.key)
                                if isWrongMode {
                                    _ = dataStore.recordWrongQuestionRetry(questionKey: item.key, isCorrect: isAccepted)
                                }
                            }
                        } label: {
                            HStack(alignment: .top, spacing: 8) {
                                Text(opt.key)
                                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                                    .frame(width: 20, alignment: .leading)
                                Text(parts.english)
                                    .font(.system(size: 13.5, weight: (revealed && isAccepted) ? .semibold : .regular))
                                    .multilineTextAlignment(.leading)
                                    .lineLimit(3)
                                Spacer()
                                if revealed {
                                    if isAccepted {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(.system(size: 13))
                                    } else if isSelected {
                                        Image(systemName: "xmark.circle.fill")
                                            .font(.system(size: 13))
                                    }
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(
                                revealed && isAccepted
                                    ? EnglishPalette.ink
                                    : (revealed && isSelected
                                        ? EnglishPalette.logoBrownSoft(for: colorScheme)
                                        : EnglishPalette.subtleFill(for: colorScheme))
                            )
                            .foregroundStyle(
                                revealed && isAccepted
                                    ? EnglishPalette.invertedInk(for: colorScheme)
                                    : (revealed && isSelected ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.ink)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            HStack(spacing: 10) {
                Button {
                    withAnimation(.easeOut(duration: 0.15)) {
                        if library.notebookPracticeRevealedKeys.contains(item.key) {
                            library.notebookPracticeRevealedKeys.remove(item.key)
                            library.notebookPracticeSelections.removeValue(forKey: item.key)
                        } else {
                            library.notebookPracticeRevealedKeys.insert(item.key)
                        }
                    }
                } label: {
                    Text(revealed ? "隐去解析重做" : "查看答案与解析")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                }
                .buttonStyle(.plain)

                if isWrongMode && !item.lastUserAnswer.isEmpty {
                    Text("上次误选 \(item.lastUserAnswer)")
                        .font(.system(size: 11))
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                }

                Spacer()

                if isWrongMode {
                    Button {
                        withAnimation(.easeOut(duration: 0.15)) {
                            dataStore.dismissWrongQuestion(
                                documentId: item.document.id,
                                questionNumber: item.question.number
                            )
                        }
                    } label: {
                        Text("已掌握 · 移出")
                            .font(.system(size: 11.5, weight: .semibold))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4.5)
                            .background(EnglishPalette.subtleFill(for: colorScheme))
                            .foregroundStyle(EnglishPalette.ink)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                } else {
                    Button {
                        withAnimation(.easeOut(duration: 0.15)) {
                            dataStore.toggleQuestionBookmark(
                                documentId: item.document.id,
                                questionNumber: item.question.number
                            )
                        }
                    } label: {
                        Text("取消收藏")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                    }
                    .buttonStyle(.plain)
                }
            }

            if revealed {
                Divider()
                Text("标准答案：\(item.question.acceptedAnswers.joined(separator: " / "))")
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundStyle(EnglishPalette.ink)
                Text(item.question.explanation)
                    .font(.system(size: 13))
                    .lineSpacing(3.5)
                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
            }
        }
        .padding(14)
        .englishFlatCard(cornerRadius: 14)
    }

    private func savedSentenceCard(saved: SavedExamSentence, @Bindable bindableLibrary: LibraryStore) -> some View {
        let isEditingNote = library.editingNoteSentenceId == saved.id

        return VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 8) {
                Text(saved.sourceTitle)
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))

                Spacer()

                Button {
                    SpeechService.shared.speak(saved.englishText, accent: dataStore.pronunciationAccent)
                } label: {
                    Image(systemName: "speaker.wave.2.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(EnglishPalette.ink)
                }
                .buttonStyle(.plain)

                Button {
                    library.openExamAtSavedSentence(saved, dataStore: dataStore)
                } label: {
                    Text("回溯原文 ›")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(EnglishPalette.ink)
                }
                .buttonStyle(.plain)
            }

            Text(saved.englishText)
                .font(dataStore.englishFontStyle.font(size: 15.5 + dataStore.englishFontSizeScale.delta * 0.5, weight: .medium))
                .lineSpacing(4)
                .foregroundStyle(EnglishPalette.ink)
                .textSelection(.enabled)

            if library.expandedClauseSentenceIds.contains(saved.id) {
                SentenceClauseTreeView(sentenceText: saved.englishText)
            }

            if !saved.chineseTranslation.isEmpty {
                Text(saved.chineseTranslation)
                    .font(.system(size: 13))
                    .lineSpacing(3.5)
                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
            }

            if isEditingNote {
                HStack(spacing: 8) {
                    TextField("添加你的主干拆解或翻译心得...", text: $bindableLibrary.editingNoteDraftText)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 12.5))

                    Button("保存") {
                        dataStore.updateSavedSentenceNote(id: saved.id, note: library.editingNoteDraftText)
                        library.editingNoteSentenceId = nil
                    }
                    .font(.system(size: 12, weight: .bold))
                }
            } else if !saved.note.isEmpty {
                Text("笔记：\(saved.note)")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
            }

            HStack(spacing: 12) {
                Button {
                    withAnimation(.easeOut(duration: 0.16)) {
                        library.toggleClauseTree(sentenceKey: saved.id)
                    }
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "point.3.connected.trianglepath.dotted")
                            .font(.system(size: 10.5, weight: .bold))
                        Text(library.expandedClauseSentenceIds.contains(saved.id) ? "收起拆解" : "主干拆解")
                            .font(.system(size: 11.5, weight: .bold))
                    }
                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                }
                .buttonStyle(.plain)

                Button {
                    library.editingNoteDraftText = saved.note
                    library.editingNoteSentenceId = isEditingNote ? nil : saved.id
                } label: {
                    Text(saved.note.isEmpty ? "添加拆解笔记" : "编辑笔记")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                }
                .buttonStyle(.plain)

                Spacer()

                Button {
                    withAnimation(.easeOut(duration: 0.15)) {
                        dataStore.removeSavedSentence(id: saved.id)
                    }
                } label: {
                    Text("移除")
                        .font(.system(size: 11.5))
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .englishFlatCard(cornerRadius: 14)
    }
}
