import SwiftUI

enum ExamPracticeMode: String, CaseIterable, Identifiable, Sendable {
    case instantStudy = "边做边析"
    case timedMock = "模考计时"

    var id: String { rawValue }
}

enum TranslationVisibility: String, CaseIterable, Identifiable, Sendable {
    case tapToReveal = "按段点译"
    case visible = "每段译文"
    case hidden = "隐藏译文"

    var id: String { rawValue }

    var shortLabel: String {
        switch self {
        case .tapToReveal: return "译·点开"
        case .visible: return "译·全显"
        case .hidden: return "译·隐藏"
        }
    }

    var nextMode: TranslationVisibility {
        switch self {
        case .tapToReveal: return .visible
        case .visible: return .hidden
        case .hidden: return .tapToReveal
        }
    }
}

struct ZoomableFigureItem: Identifiable {
    let filename: String
    var id: String { filename }
}

struct CleanRetakeUndoSnapshot {
    let userAnswers: [Int: String]
    let subjectiveDrafts: [Int: String]
    let flaggedQuestions: Set<Int>
    let revealedQuestionNumbers: Set<Int>
    let translationMode: TranslationVisibility
}

/// Policy configuring the shared ExamWorkspaceSplitBodyView across Single-Paper Practice & Full-Mock Exam
struct ExamWorkspacePolicy: Equatable, Sendable {
    var lockStudyAidsBeforeSubmit: Bool
    var isFullMockAutoSequencing: Bool
    var persistInProgressDrafts: Bool

    static let singlePractice = ExamWorkspacePolicy(
        lockStudyAidsBeforeSubmit: false,
        isFullMockAutoSequencing: false,
        persistInProgressDrafts: true
    )

    static let fullMockExam = ExamWorkspacePolicy(
        lockStudyAidsBeforeSubmit: true,
        isFullMockAutoSequencing: true,
        persistInProgressDrafts: false
    )
}

// MARK: - Unified Question Status Pill (Deduplicates 4 Separate Pill Implementations)

struct ExamQuestionStatusPill: View {
    let number: Int
    let answerPreview: String
    let isAnswered: Bool
    let isCurrent: Bool
    let isFlagged: Bool
    let showAnalysisResult: Bool
    let isCorrect: Bool
    var compactGridCell: Bool = false
    let action: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let bg: Color = {
            if showAnalysisResult && isAnswered {
                return isCorrect ? EnglishPalette.ink : EnglishPalette.logoBrownSoft(for: colorScheme)
            }
            return isAnswered ? EnglishPalette.ink : EnglishPalette.subtleFill(for: colorScheme)
        }()

        let fg: Color = {
            if showAnalysisResult && isAnswered {
                return isCorrect ? EnglishPalette.invertedInk(for: colorScheme) : EnglishPalette.logoBrown(for: colorScheme)
            }
            return isAnswered ? EnglishPalette.invertedInk(for: colorScheme) : EnglishPalette.ink
        }()

        Button(action: action) {
            if compactGridCell {
                VStack(spacing: 1.5) {
                    HStack(spacing: 2.5) {
                        Text("\(number)")
                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                        if isFlagged {
                            Circle()
                                .fill(isAnswered && (!showAnalysisResult || isCorrect) ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.logoBrown(for: colorScheme))
                                .frame(width: 4.5, height: 4.5)
                        }
                    }
                    Text(isAnswered ? String(answerPreview.prefix(4)) : "未答")
                        .font(.system(size: 9.5, weight: .semibold))
                        .lineLimit(1)
                        .opacity(isAnswered ? 0.9 : 0.52)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .background(bg)
                .foregroundStyle(fg)
                .clipShape(RoundedRectangle(cornerRadius: EnglishRadius.sm, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: EnglishRadius.sm, style: .continuous)
                        .strokeBorder(isCurrent ? EnglishPalette.logoBrown(for: colorScheme) : Color.clear, lineWidth: 1.6)
                )
            } else {
                HStack(spacing: 2.5) {
                    Text("\(number)")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                    if isFlagged {
                        Circle()
                            .fill(EnglishPalette.logoBrown(for: colorScheme))
                            .frame(width: 4.5, height: 4.5)
                    }
                }
                .frame(minWidth: 30, minHeight: 26)
                .padding(.horizontal, 4)
                .background(bg)
                .foregroundStyle(fg)
                .clipShape(RoundedRectangle(cornerRadius: EnglishRadius.sm, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: EnglishRadius.sm, style: .continuous)
                        .strokeBorder(isCurrent ? EnglishPalette.logoBrown(for: colorScheme) : Color.clear, lineWidth: 1.6)
                )
            }
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Zoomable Authentic Exam Figure Sheet (Backed by NSCache)

struct ExamFigureZoomSheet: View {
    let filename: String
    let title: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView([.horizontal, .vertical], showsIndicators: true) {
                if let img = ExamResourceLocator.swiftUIImage(filename: filename) {
                    img
                        .resizable()
                        .scaledToFit()
                        .frame(minWidth: 340, maxWidth: 960)
                        .padding(16)
                        .background(Color.white)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.white)
            .navigationTitle(title)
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

// MARK: - Editorial Left-Rule Paragraph Translation Card (Borderless Inner Design)

struct ParagraphTranslationCard: View {
    let documentId: String
    let sourceTitle: String
    let paragraph: ArticleParagraph
    let requireTap: Bool
    let isRevealed: Bool
    let onToggle: () -> Void
    let onSavedToast: (String) -> Void
    var onRequestSystemTranslation: ((String) -> Void)? = nil

    @Environment(EnglishDataStore.self) private var dataStore
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let paragraphLabel = paragraph.label
        let translation = paragraph.translation

        if !requireTap || isRevealed {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 7) {
                    EnglishPlainMetaText(
                        text: paragraphLabel.map { "译 · 第 \($0) 段" } ?? "段译",
                        highlight: true
                    )

                    Spacer()

                    #if canImport(Translation)
                    if let onRequestSystemTranslation, !paragraph.sentences.isEmpty {
                        Button {
                            let joined = paragraph.sentences.map(\.text).joined(separator: " ")
                            onRequestSystemTranslation(joined)
                        } label: {
                            HStack(spacing: 2.5) {
                                Image(systemName: "globe")
                                    .font(.system(size: 10))
                                Text("系统精译")
                                    .font(.system(size: 11, weight: .medium))
                            }
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        }
                        .buttonStyle(.plain)
                    }
                    #endif

                    if !paragraph.sentences.isEmpty {
                        Menu {
                            ForEach(Array(paragraph.sentences.enumerated()), id: \.element.id) { idx, sent in
                                let isSaved = dataStore.isSentenceSaved(documentId: documentId, sentenceId: sent.id)
                                Button {
                                    let added = dataStore.toggleSavedSentence(
                                        documentId: documentId,
                                        sourceTitle: sourceTitle,
                                        sentenceId: sent.id,
                                        englishText: sent.text,
                                        chineseTranslation: translation
                                    )
                                    onSavedToast(added ? "已收入真题长难句本" : "已从长难句本移除")
                                } label: {
                                    Label(
                                        "第 \(idx + 1) 句：\(String(sent.text.replacingOccurrences(of: "\n", with: " ").prefix(34)))...",
                                        systemImage: isSaved ? "quote.bubble.fill" : "quote.bubble"
                                    )
                                }
                            }
                        } label: {
                            HStack(spacing: 3) {
                                Image(systemName: "quote.bubble")
                                    .font(.system(size: 10.5))
                                Text("收长难句")
                                    .font(.system(size: 11, weight: .semibold))
                            }
                            .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                        }
                        .buttonStyle(.plain)
                    }

                    if requireTap {
                        Button("收起", action: onToggle)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                            .buttonStyle(.plain)
                    }
                }

                let paraGrammar = GrammarPatternDetector.detect(in: paragraph.sentences.map(\.text).joined(separator: " "))
                if !paraGrammar.isEmpty {
                    ParagraphGrammarLinksStrip(points: paraGrammar)
                }

                Text(translation)
                    .font(.system(size: 13.5))
                    .lineSpacing(4.2)
                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                    .fixedSize(horizontal: false, vertical: true)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        if requireTap { onToggle() }
                    }

                let longestSent = paragraph.sentences.max(by: { $0.text.count < $1.text.count })
                let paraClauseKey = "para_clause_\(documentId)_\(paragraph.id)"
                if let longestSent, longestSent.text.split(separator: " ").count >= 20 {
                    ParagraphClauseToggleBlock(clauseKey: paraClauseKey, sentenceText: longestSent.text)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .englishEditorialLeftRule(useAccent: true, fillBackground: true)
        } else {
            Button(action: onToggle) {
                HStack(spacing: 6) {
                    Text(paragraphLabel.map { "点开第 \($0) 段译文" } ?? "点开本段译文")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                }
                .englishEditorialLeftRule(useAccent: false, fillBackground: true)
            }
            .buttonStyle(.plain)
        }
    }
}

struct ParagraphGrammarLinksStrip: View {
    let points: [DetectedGrammarPoint]
    @Environment(LibraryStore.self) private var library
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(points) { pt in
                    Button {
                        if let hit = library.grammarTopic(forId: pt.topicId) {
                            library.quickInspectingGrammarTopic = hit.topic
                        }
                    } label: {
                        Text("\(pt.code) \(pt.shortLabel) ›")
                            .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

struct ParagraphClauseToggleBlock: View {
    let clauseKey: String
    let sentenceText: String
    @Environment(LibraryStore.self) private var library
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let expanded = library.expandedClauseSentenceIds.contains(clauseKey)
        VStack(alignment: .leading, spacing: 6) {
            Button {
                withAnimation(EnglishMotion.snappy) {
                    library.toggleClauseTree(sentenceKey: clauseKey)
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "point.3.connected.trianglepath.dotted")
                        .font(.system(size: 10, weight: .bold))
                    Text(expanded ? "收起本段长难句主干" : "拆解本段长难句主干 ›")
                        .font(.system(size: 11, weight: .bold))
                }
                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
            }
            .buttonStyle(.plain)

            if expanded {
                SentenceClauseTreeView(sentenceText: sentenceText)
            }
        }
    }
}
