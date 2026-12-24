import SwiftUI
import Observation

@MainActor
@Observable
final class ReaderSessionController {
    var translationMode: TranslationVisibility = .masked
    var revealedParagraphIds: Set<String> = []
    var selectedEntry: WordLookupEntry?
    var selectedSentence: ArticleSentence?
    var selectedTranslation: String = ""
    var savedToast: String?

    func toggleReveal(_ paragraphId: String) {
        if revealedParagraphIds.contains(paragraphId) {
            revealedParagraphIds.remove(paragraphId)
        } else {
            revealedParagraphIds.insert(paragraphId)
        }
    }
}

struct ImmersiveArticleReaderView: View {
    let document: ArticleDocument
    var session: ReaderSessionController

    @Environment(EnglishDataStore.self) private var dataStore

    var body: some View {
        @Bindable var bindableSession = session

        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(document.collectionTitle)
                            .font(.caption.weight(.bold))
                            .foregroundStyle(EnglishPalette.accent)
                        Text(document.title)
                            .font(.title2.weight(.bold))
                            .foregroundStyle(EnglishPalette.ink)
                        if let subtitle = document.subtitle {
                            Text(subtitle)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    Picker("译文模式", selection: $bindableSession.translationMode) {
                        ForEach(TranslationVisibility.allCases) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 240)
                }
                .padding(.bottom, 6)

                ForEach(document.paragraphs) { paragraph in
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(paragraph.sentences) { sentence in
                            let tokens = sentence.text.split(separator: " ").map(String.init)
                            WordFlowLayout(horizontalSpacing: 5, verticalSpacing: 6) {
                                ForEach(Array(tokens.enumerated()), id: \.offset) { _, token in
                                    Button {
                                        let res = DictionaryLookupService.lookup(token: token, inSentence: sentence.text)
                                        session.selectedSentence = sentence
                                        session.selectedTranslation = paragraph.translation
                                        session.selectedEntry = res
                                    } label: {
                                        Text(token)
                                            .font(.system(size: 17.5, design: .serif))
                                            .foregroundStyle(EnglishPalette.ink)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        if session.translationMode != .hidden {
                            ParagraphTranslationBlock(
                                translation: paragraph.translation,
                                isMasked: session.translationMode == .masked,
                                isRevealed: session.revealedParagraphIds.contains(paragraph.id),
                                onTapToggle: {
                                    withAnimation(.easeInOut(duration: 0.2)) {
                                        session.toggleReveal(paragraph.id)
                                    }
                                }
                            )
                        }
                    }
                    .padding(16)
                    .englishFlatCard(cornerRadius: 12)
                }
            }
            .frame(maxWidth: 820)
            .padding(28)
            .frame(maxWidth: .infinity)
        }
        .background(EnglishPalette.canvas)
        .overlay(alignment: .top) {
            if let toast = session.savedToast {
                Text(toast)
                    .font(.subheadline.weight(.medium))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .background(EnglishPalette.accent)
                    .foregroundStyle(.white)
                    .clipShape(Capsule())
                    .padding(.top, 18)
            }
        }
        .popover(isPresented: Binding(
            get: { session.selectedEntry != nil },
            set: { if !$0 { session.selectedEntry = nil } }
        )) {
            if let entry = session.selectedEntry, let sentence = session.selectedSentence {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(entry.lemma)
                            .font(.title3.weight(.bold))
                        if !entry.phonetic.isEmpty {
                            Text(entry.phonetic)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Text(entry.definition)
                        .font(.subheadline)
                    Button {
                        let saved = dataStore.captureWord(
                            entry: entry,
                            sourceTitle: "\(document.collectionTitle) · \(document.title)",
                            sentence: sentence,
                            paragraphTranslation: session.selectedTranslation
                        )
                        session.selectedEntry = nil
                        withAnimation {
                            session.savedToast = "已加入闪卡：\(saved.lemma)（累计 \(saved.occurrences.count) 处语境）"
                        }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
                            withAnimation { session.savedToast = nil }
                        }
                    } label: {
                        Label("加入生词闪卡（附外刊原句）", systemImage: "bookmark.fill")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(EnglishPalette.accent)
                            .foregroundStyle(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    .buttonStyle(.plain)
                }
                .padding(16)
                .frame(width: 310)
            }
        }
    }
}
