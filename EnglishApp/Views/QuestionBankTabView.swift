import SwiftUI
import UniformTypeIdentifiers

struct QuestionBankTabView: View {
    @Environment(LibraryStore.self) private var library
    @Environment(EnglishDataStore.self) private var dataStore
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        @Bindable var bindableLibrary = library

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    examCategoryFilterBar

                    yearSequenceFilterStrip

                    chronologicalYearTimeline
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 28)
            }
            .background(EnglishPalette.canvas)
            .navigationTitle("题库")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        library.showingImporter = true
                    } label: {
                        Label("导入题包", systemImage: "square.and.arrow.down")
                            .font(.subheadline)
                    }
                }
            }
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
            .frame(minWidth: 940, minHeight: 640)
        }
        #endif
    }

    private var examCategoryFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(QuestionBankExamFilter.allCases) { item in
                    let selected = library.bankExamFilter == item
                    Button {
                        withAnimation(.easeOut(duration: 0.16)) {
                            library.bankExamFilter = item
                            if library.selectedExamYear != 0 && !library.availableYearsForCurrentFilter.contains(library.selectedExamYear) {
                                library.selectedExamYear = 0
                            }
                        }
                    } label: {
                        Text(item.rawValue)
                            .font(.subheadline.weight(selected ? .semibold : .regular))
                            .padding(.horizontal, 15)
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

    private var yearSequenceFilterStrip: some View {
        let years = library.availableYearsForCurrentFilter

        return HStack(spacing: 8) {
            Text("年份序列")
                .font(.caption.weight(.semibold))
                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    yearChip(year: 0, label: "全部年份")
                    ForEach(years, id: \.self) { yr in
                        yearChip(year: yr, label: "\(yr) 真题")
                    }
                }
            }
        }
    }

    private func yearChip(year: Int, label: String) -> some View {
        let selected = library.selectedExamYear == year
        return Button {
            withAnimation(.easeOut(duration: 0.15)) {
                library.selectedExamYear = year
            }
        } label: {
            Text(label)
                .font(.caption.monospacedDigit().weight(selected ? .bold : .medium))
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(selected ? EnglishPalette.logoBrownSoft(for: colorScheme) : EnglishPalette.subtleFill(for: colorScheme))
                .foregroundStyle(selected ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.mutedInk(for: colorScheme))
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(
                            selected ? EnglishPalette.logoBrown(for: colorScheme).opacity(0.45) : Color.clear,
                            lineWidth: 0.75
                        )
                )
        }
        .buttonStyle(.plain)
    }

    private var chronologicalYearTimeline: some View {
        let sections = library.yearGroupedExamSections
        let newestYear = sections.first?.year

        return VStack(alignment: .leading, spacing: 22) {
            ForEach(sections) { section in
                let completedInYear = section.papers.filter { dataStore.isDocumentCompleted($0.id) }.count
                let isNewest = section.year == newestYear

                VStack(alignment: .leading, spacing: 12) {
                    // Chronological Year Header
                    HStack(alignment: .center, spacing: 10) {
                        Circle()
                            .fill(isNewest ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.ink)
                            .frame(width: 9, height: 9)

                        Text("\(section.year) 年度真题序列")
                            .font(.system(size: 18, weight: .bold, design: .monospaced))
                            .foregroundStyle(EnglishPalette.ink)

                        if isNewest {
                            Text("NEW")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(EnglishPalette.logoBrownSoft(for: colorScheme))
                                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                        }

                        Spacer()

                        Text("已刷 \(completedInYear)/\(section.papers.count) 套")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                    }

                    // Timeline Rail + Year's Exam Papers
                    HStack(alignment: .top, spacing: 12) {
                        Rectangle()
                            .fill(EnglishPalette.border(for: colorScheme))
                            .frame(width: 1.5)
                            .padding(.leading, 3.7)

                        VStack(spacing: 12) {
                            ForEach(section.papers) { doc in
                                examPaperCard(doc: doc)
                            }
                        }
                    }
                }
            }
        }
    }

    private func examPaperCard(doc: ArticleDocument) -> some View {
        let best = dataStore.bestAttempt(forDocument: doc.id)

        return Button {
            library.activeExamDocument = doc
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Text(doc.sourceType.badgeTitle)
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(EnglishPalette.ink)
                        .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))

                    Text(doc.sessionLabel)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(EnglishPalette.ink)

                    Spacer()

                    Text(doc.paperTypeTag)
                        .font(.caption2.weight(.medium))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(EnglishPalette.subtleFill(for: colorScheme))
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                }

                Text(doc.title)
                    .font(.system(size: 16, weight: .bold, design: .serif))
                    .foregroundStyle(EnglishPalette.ink)
                    .multilineTextAlignment(.leading)

                HStack(spacing: 12) {
                    Label("\(doc.recommendedMinutes) 分钟", systemImage: "clock")
                        .font(.caption2)
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))

                    Label("\(doc.allQuestions.count) 题", systemImage: "checklist")
                        .font(.caption2)
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))

                    Spacer()

                    if let best {
                        Text("最佳 \(best.correctCount)/\(best.totalCount)")
                            .font(.caption2.monospacedDigit().weight(.bold))
                            .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                    }

                    HStack(spacing: 3) {
                        Text(best == nil ? "开始做题" : "进入复盘")
                            .font(.caption.weight(.semibold))
                        Image(systemName: "arrow.up.right")
                            .font(.caption2.weight(.bold))
                    }
                    .foregroundStyle(EnglishPalette.ink)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .englishFlatCard(cornerRadius: 14)
        }
        .buttonStyle(EnglishPressButtonStyle())
    }
}
