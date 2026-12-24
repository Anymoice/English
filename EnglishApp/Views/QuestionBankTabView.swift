import SwiftUI
import UniformTypeIdentifiers

struct QuestionBankTabView: View {
    @Environment(LibraryStore.self) private var library
    @Environment(EnglishDataStore.self) private var dataStore
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        @Bindable var bindableLibrary = library

        VStack(spacing: 0) {
            topCenteredSubjectHeader

            dimensionSegmentedBar

            if library.examBrowseDimension == .byYear {
                byYearSplitMasterDetailView
            } else {
                byQuestionTypeListView
            }
        }
        .background(EnglishPalette.canvas)
        .fileImporter(
            isPresented: $bindableLibrary.showingImporter,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let first = urls.first {
                do {
                    _ = try library.importDocument(from: first)
                } catch {
                    library.importErrorMessage = error.localizedDescription
                }
            }
        }
        #if os(iOS)
        .fullScreenCover(item: $bindableLibrary.activeExamDocument) { doc in
            let session = library.examSession(for: doc, defaultSerif: dataStore.preferSerifPassageFont)
            ExamSplitWorkspaceView(document: doc, session: session) {
                library.activeExamDocument = nil
            }
        }
        #else
        .sheet(item: $bindableLibrary.activeExamDocument) { doc in
            let session = library.examSession(for: doc, defaultSerif: dataStore.preferSerifPassageFont)
            ExamSplitWorkspaceView(document: doc, session: session) {
                library.activeExamDocument = nil
            }
            .frame(minWidth: 960, minHeight: 660)
        }
        #endif
    }

    // MARK: - Top Bar: Centered Subject Capsule Menu + Right Import Circle Button
    private var topCenteredSubjectHeader: some View {
        ZStack {
            Menu {
                ForEach(DocumentSourceType.selectableSubjects) { subj in
                    Button {
                        withAnimation(.easeOut(duration: 0.16)) {
                            library.selectExamSubject(subj)
                        }
                    } label: {
                        HStack {
                            Text(subj.dropdownTitle)
                            if library.selectedExamSubject == subj {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Text(library.selectedExamSubject.dropdownTitle)
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(EnglishPalette.ink)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 9)
                .background(EnglishPalette.surface)
                .clipShape(Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(EnglishPalette.border(for: colorScheme), lineWidth: 0.6)
                )
            }
            .buttonStyle(.plain)

            HStack {
                Spacer()
                Button {
                    library.showingImporter = true
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(EnglishPalette.ink)
                        .frame(width: 36, height: 36)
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
        .padding(.top, 10)
        .padding(.bottom, 10)
    }

    // MARK: - Full-Width Pill Switcher: [ 按年份 | 按题型 ]
    private var dimensionSegmentedBar: some View {
        HStack(spacing: 4) {
            ForEach(ExamBrowseDimension.allCases) { dim in
                let active = library.examBrowseDimension == dim
                Button {
                    withAnimation(.easeOut(duration: 0.16)) {
                        library.examBrowseDimension = dim
                    }
                } label: {
                    Text(dim.rawValue)
                        .font(.system(size: 14.5, weight: active ? .bold : .medium))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(active ? EnglishPalette.surface : Color.clear)
                        .foregroundStyle(active ? EnglishPalette.ink : EnglishPalette.mutedInk(for: colorScheme))
                        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(EnglishPalette.subtleFill(for: colorScheme))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .padding(.horizontal, 16)
        .padding(.bottom, 10)
    }

    // MARK: - Mode 1: 按年份 (Left Year Sidebar 2025->2007 + Right 9 Section Cards)
    private var byYearSplitMasterDetailView: some View {
        let years = library.sortedYearsForSelectedSubject
        let activePapers = library.papersInActiveSidebarYear
        let doneInActiveYear = activePapers.filter { dataStore.isDocumentCompleted($0.id) }.count
        let yearTotalQs = activePapers.reduce(0) { $0 + $1.allQuestions.count }

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 5) {
                Text("\(library.activeSidebarYear) 年")
                    .font(.system(size: 12.5, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                Text("· 已做 \(doneInActiveYear)/\(activePapers.count) 篇 · 共 \(yearTotalQs) 题")
                    .font(.system(size: 12.5))
                    .monospacedDigit()
                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                Spacer()
                Text("共 \(years.count) 年真题")
                    .font(.system(size: 11.5, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
            }
            .padding(.horizontal, 18)

            HStack(alignment: .top, spacing: 12) {
                // Left Scrollable Year Rail (2025 -> 2007)
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 8) {
                        ForEach(years, id: \.self) { yr in
                            yearSidebarPill(year: yr)
                        }
                    }
                    .padding(.bottom, 24)
                }
                .frame(width: 78)

                // Right Section Cards for Selected Year
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 10) {
                        ForEach(activePapers) { doc in
                            sectionPaperRowCard(doc: doc, showYearPrefix: false)
                        }

                        if doneInActiveYear > 0 {
                            HStack(spacing: 10) {
                                Text("做过的题想重刷？")
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))

                                Button {
                                    let ids = Set(activePapers.map(\.id))
                                    dataStore.clearAttempts(forDocumentIds: ids)
                                    library.resetSessions(forDocumentIds: ids)
                                } label: {
                                    HStack(spacing: 3) {
                                        Text("再来一遍")
                                        Image(systemName: "chevron.right")
                                            .font(.system(size: 10, weight: .bold))
                                    }
                                    .font(.system(size: 12.5, weight: .bold))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6.5)
                                    .background(EnglishPalette.logoBrownSoft(for: colorScheme))
                                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                    .clipShape(Capsule())
                                }
                                .buttonStyle(EnglishPressButtonStyle())
                            }
                            .padding(.top, 12)
                        }
                    }
                    .padding(.bottom, 28)
                }
            }
            .padding(.horizontal, 14)
        }
    }

    private func yearSidebarPill(year: Int) -> some View {
        let isSelected = library.activeSidebarYear == year
        let yearPapers = library.papers(inYear: year)
        let doneCount = yearPapers.filter { dataStore.isDocumentCompleted($0.id) }.count
        let allDone = !yearPapers.isEmpty && doneCount == yearPapers.count

        return Button {
            withAnimation(.easeOut(duration: 0.15)) {
                library.activeSidebarYear = year
            }
        } label: {
            VStack(spacing: 3) {
                HStack(spacing: 3) {
                    Text(String(year))
                        .font(.system(size: 16.5, weight: .bold, design: .serif))
                        .monospacedDigit()
                    if allDone {
                        Circle()
                            .fill(EnglishPalette.logoBrown(for: colorScheme))
                            .frame(width: 5, height: 5)
                    }
                }
                Text("\(doneCount)/\(yearPapers.count)")
                    .font(.system(size: 11, weight: .medium))
                    .monospacedDigit()
                    .opacity(0.75)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 11.5)
            .background(isSelected ? EnglishPalette.ink : EnglishPalette.surface)
            .foregroundStyle(isSelected ? EnglishPalette.invertedInk(for: colorScheme) : EnglishPalette.ink)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(isSelected ? Color.clear : EnglishPalette.border(for: colorScheme), lineWidth: 0.5)
            )
        }
        .buttonStyle(.plain)
    }

    private func sectionPaperRowCard(doc: ArticleDocument, showYearPrefix: Bool) -> some View {
        let best = dataStore.bestAttempt(forDocument: doc.id)
        let inProgress = library.hasInProgressAnswers(for: doc.id)

        return Button {
            library.activeExamDocument = doc
        } label: {
            HStack(spacing: 12) {
                Circle()
                    .fill(inProgress ? EnglishPalette.logoBrownSoft(for: colorScheme) : EnglishPalette.subtleFill(for: colorScheme))
                    .frame(width: 42, height: 42)
                    .overlay {
                        Text(doc.sectionBadge)
                            .font(.system(size: 14.5, weight: .bold, design: .serif))
                            .foregroundStyle(inProgress ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.ink)
                    }

                VStack(alignment: .leading, spacing: 4) {
                    Text(showYearPrefix ? "\(doc.year) · \(doc.sectionName)" : doc.sectionName)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(EnglishPalette.ink)
                        .lineLimit(1)

                    Text("\(doc.allQuestions.count) 题 · \(doc.title)")
                        .font(.system(size: 12))
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        .lineLimit(1)
                }

                Spacer(minLength: 6)

                statusCapsule(best: best, inProgress: inProgress)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 14)
            .englishFlatCard(cornerRadius: 16, highlightBorder: inProgress)
        }
        .buttonStyle(EnglishPressButtonStyle())
    }

    @ViewBuilder
    private func statusCapsule(best: AttemptRecord?, inProgress: Bool) -> some View {
        if inProgress {
            HStack(spacing: 4) {
                Image(systemName: "play.fill")
                    .font(.system(size: 9))
                Text("继续")
                    .font(.system(size: 12, weight: .bold))
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(EnglishPalette.logoBrown(for: colorScheme))
            .foregroundStyle(.white)
            .clipShape(Capsule())
        } else if let best {
            let pct = Int((Double(best.correctCount) / Double(max(1, best.totalCount)) * 100).rounded())
            HStack(spacing: 3) {
                Image(systemName: "checkmark")
                    .font(.system(size: 10, weight: .bold))
                Text("\(pct)%")
                    .font(.system(size: 12, weight: .bold))
                    .monospacedDigit()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5.5)
            .background(EnglishPalette.ink)
            .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
            .clipShape(Capsule())
        } else {
            Text("未做")
                .font(.system(size: 12, weight: .medium))
                .padding(.horizontal, 11)
                .padding(.vertical, 5.5)
                .background(EnglishPalette.subtleFill(for: colorScheme))
                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                .clipShape(Capsule())
        }
    }

    // MARK: - Mode 2: 按题型
    private var byQuestionTypeListView: some View {
        let groups = library.papersGroupedByQuestionType

        return ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                ForEach(groups) { group in
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text(group.groupTitle)
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(EnglishPalette.ink)
                            Spacer()
                            Text("\(group.papers.count) 篇")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        }
                        .padding(.horizontal, 4)

                        ForEach(group.papers) { doc in
                            sectionPaperRowCard(doc: doc, showYearPrefix: true)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 28)
        }
    }
}
