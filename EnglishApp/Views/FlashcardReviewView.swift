import SwiftUI

struct FlashcardReviewView: View {
    @Environment(LibraryStore.self) private var libraryStore
    @Environment(EnglishDataStore.self) private var dataStore

    var body: some View {
        let dueWords = dataStore.dueVocabWords
        let allWords = dataStore.sortedVocabWords

        VStack(spacing: 22) {
            if let current = dueWords.first ?? allWords.first {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Text(current.deckName)
                            .font(.caption.weight(.bold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(EnglishPalette.accent.opacity(0.15))
                            .foregroundStyle(EnglishPalette.accent)
                            .clipShape(Capsule())
                        Spacer()
                        Text("今日待复习 \(dueWords.count) · 总词库 \(allWords.count)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    VStack(spacing: 8) {
                        Text(current.lemma)
                            .font(.system(size: 38, weight: .bold, design: .serif))
                            .foregroundStyle(EnglishPalette.ink)
                        if !current.phonetic.isEmpty {
                            Text(current.phonetic)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 18)

                    if libraryStore.flashcardRevealed {
                        Divider()
                        Text(current.briefDefinition)
                            .font(.headline)
                            .foregroundStyle(EnglishPalette.ink)

                        if !current.occurrences.isEmpty {
                            Text("跨真题与外刊真实语境（共 \(current.occurrences.count) 处）")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(EnglishPalette.accent)
                                .padding(.top, 4)

                            ScrollView {
                                VStack(alignment: .leading, spacing: 8) {
                                    ForEach(current.occurrences) { occ in
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(occ.sourceTitle)
                                                .font(.caption2.weight(.semibold))
                                                .foregroundStyle(EnglishPalette.accent)
                                            Text(occ.sentenceText)
                                                .font(.subheadline)
                                                .foregroundStyle(EnglishPalette.ink)
                                            Text(occ.sentenceTranslation)
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                        .padding(10)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .background(EnglishPalette.canvas)
                                        .clipShape(RoundedRectangle(cornerRadius: 8))
                                    }
                                }
                            }
                            .frame(maxHeight: 220)
                        }

                        HStack(spacing: 10) {
                            gradeButton("重来 (1)", grade: 1, key: "1", color: .red, lemma: current.lemma)
                            gradeButton("困难 (2)", grade: 2, key: "2", color: .orange, lemma: current.lemma)
                            gradeButton("良好 (3)", grade: 3, key: "3", color: EnglishPalette.accent, lemma: current.lemma)
                            gradeButton("轻松 (4)", grade: 4, key: "4", color: .green, lemma: current.lemma)
                        }
                        .padding(.top, 6)
                    } else {
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                libraryStore.flashcardRevealed = true
                            }
                        } label: {
                            Text("显示释义与真题原句（Space）")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(EnglishPalette.accent)
                                .foregroundStyle(.white)
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                        }
                        .buttonStyle(.plain)
                        .keyboardShortcut(.space, modifiers: [])
                    }
                }
                .padding(24)
                .frame(maxWidth: 660)
                .englishFlatCard(cornerRadius: 16)
            } else {
                ContentUnavailableView(
                    "生词闪卡舱为空",
                    systemImage: "rectangle.stack.badge.plus",
                    description: Text("在阅读复盘态或 CGTN 外刊精读中点击任意生词，即可连同真实考场原句一键收入闪卡。")
                )
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(EnglishPalette.canvas)
    }

    private func gradeButton(_ title: String, grade: Int, key: Character, color: Color, lemma: String) -> some View {
        Button {
            dataStore.reviewWord(lemma: lemma, grade: grade)
            libraryStore.flashcardRevealed = false
        } label: {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(color.opacity(0.16))
                .foregroundStyle(color)
                .clipShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .keyboardShortcut(KeyEquivalent(key), modifiers: [])
    }
}
