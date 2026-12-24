import SwiftUI

struct VocabTabView: View {
    @Environment(LibraryStore.self) private var library
    @Environment(EnglishDataStore.self) private var dataStore
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        @Bindable var bindableLibrary = library

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    activeBookHeroCard

                    stageStepSection

                    wordBooksShelfSection
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 28)
            }
            .background(EnglishPalette.canvas)
            .navigationTitle("单词")
            .navigationDestination(item: $bindableLibrary.inspectingBook) { book in
                WordBookDetailView(book: book)
            }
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
            .frame(minWidth: 680, minHeight: 540)
        }
        #endif
    }

    // MARK: - Top Active WordBook Quick-Resume Card (Monochrome + Brown Bookmark Corner)
    private var activeBookHeroCard: some View {
        let currentBook = dataStore.activeBook
        let stats = dataStore.bookProgress(bookId: currentBook.id)
        let ratio = stats.total > 0 ? Double(stats.mastered) / Double(stats.total) : 0

        return VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 14) {
                wordBookMiniCover(book: currentBook, isActive: true)

                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        Text("当前在背词书")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                        Text("·")
                            .font(.caption2)
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        Text(currentBook.stage.rawValue)
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                    }

                    Text(currentBook.title)
                        .font(.headline.weight(.bold))
                        .foregroundStyle(EnglishPalette.ink)
                        .fixedSize(horizontal: false, vertical: true)

                    Text("今日待背 \(stats.due) 词  ·  已掌握 \(stats.mastered)/\(stats.total)")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                }

                Spacer(minLength: 0)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(EnglishPalette.subtleFill(for: colorScheme))
                    Capsule()
                        .fill(EnglishPalette.logoBrown(for: colorScheme))
                        .frame(width: max(6, geo.size.width * ratio))
                }
            }
            .frame(height: 5)

            HStack(spacing: 10) {
                Button {
                    library.bookDetailSearchText = ""
                    library.inspectingBook = currentBook
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "list.bullet.rectangle")
                        Text("查看词表")
                    }
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(EnglishPalette.subtleFill(for: colorScheme))
                    .foregroundStyle(EnglishPalette.ink)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(EnglishPressButtonStyle())

                Button {
                    library.startVocabStudySession(for: currentBook, dataStore: dataStore)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "play.fill")
                            .font(.caption)
                        Text(stats.total == 0 ? "暂无生词" : "开始背诵")
                    }
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(EnglishPalette.ink.opacity(stats.total == 0 ? 0.35 : 1.0))
                    .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(EnglishPressButtonStyle())
                .disabled(stats.total == 0)
            }
        }
        .padding(16)
        .englishFlatCard(cornerRadius: 16)
    }

    // MARK: - Step 1: Choose Learning Stage
    private var stageStepSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("STEP 01")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                Text("选择备考阶段")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(EnglishPalette.ink)
                Spacer()
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(VocabStage.allCases) { stage in
                        let isSelected = library.selectedVocabStage == stage
                        let bookCount = dataStore.books(for: stage).count
                        Button {
                            withAnimation(.easeOut(duration: 0.16)) {
                                library.selectedVocabStage = stage
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Text(stage.rawValue)
                                    .font(.subheadline.weight(isSelected ? .semibold : .regular))
                                Text("\(bookCount)")
                                    .font(.caption2.monospacedDigit().weight(.semibold))
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1.5)
                                    .background(
                                        isSelected
                                            ? EnglishPalette.invertedInk(for: colorScheme).opacity(0.18)
                                            : EnglishPalette.subtleFill(for: colorScheme)
                                    )
                                    .clipShape(Capsule())
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .background(isSelected ? EnglishPalette.ink : EnglishPalette.surface)
                            .foregroundStyle(isSelected ? EnglishPalette.invertedInk(for: colorScheme) : EnglishPalette.ink)
                            .clipShape(Capsule())
                            .overlay(
                                Capsule()
                                    .strokeBorder(
                                        isSelected ? Color.clear : EnglishPalette.border(for: colorScheme),
                                        lineWidth: 0.5
                                    )
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Text(library.selectedVocabStage.stageSubtitle)
                .font(.caption)
                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
        }
    }

    // MARK: - Step 2: Choose WordBook in Stage
    private var wordBooksShelfSection: some View {
        let stageBooks = dataStore.books(for: library.selectedVocabStage)

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("STEP 02")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                Text("选择阶段词书并开始背诵")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(EnglishPalette.ink)
                Spacer()
                Text("共 \(stageBooks.count) 本")
                    .font(.caption)
                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
            }

            ForEach(stageBooks) { book in
                wordBookRowCard(book: book)
            }
        }
    }

    private func wordBookRowCard(book: VocabBookMeta) -> some View {
        let isCurrent = dataStore.activeBook.id == book.id
        let stats = dataStore.bookProgress(bookId: book.id)
        let ratio = stats.total > 0 ? Double(stats.mastered) / Double(stats.total) : 0

        return VStack(alignment: .leading, spacing: 14) {
            Button {
                library.bookDetailSearchText = ""
                library.inspectingBook = book
            } label: {
                HStack(alignment: .top, spacing: 14) {
                    wordBookMiniCover(book: book, isActive: isCurrent)

                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) {
                            Text(book.tag)
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(EnglishPalette.subtleFill(for: colorScheme))
                                .foregroundStyle(EnglishPalette.ink)
                                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))

                            Text(book.level)
                                .font(.caption2)
                                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))

                            Spacer()

                            if isCurrent {
                                Text("正在背诵")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                            }
                        }

                        Text(book.title)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(EnglishPalette.ink)
                            .multilineTextAlignment(.leading)

                        Text(book.subtitle)
                            .font(.caption)
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                            .multilineTextAlignment(.leading)
                            .lineLimit(2)
                    }
                }
            }
            .buttonStyle(.plain)

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(stats.mastered)/\(stats.total) 已掌握 · 待复习 \(stats.due)")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(EnglishPalette.subtleFill(for: colorScheme))
                            Capsule()
                                .fill(isCurrent ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.ink)
                                .frame(width: max(stats.mastered > 0 ? 6 : 0, geo.size.width * ratio))
                        }
                    }
                    .frame(height: 4)
                }

                Spacer(minLength: 8)

                Button {
                    library.bookDetailSearchText = ""
                    library.inspectingBook = book
                } label: {
                    Text("词书详情")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background(EnglishPalette.subtleFill(for: colorScheme))
                        .foregroundStyle(EnglishPalette.ink)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(EnglishPressButtonStyle())

                Button {
                    library.startVocabStudySession(for: book, dataStore: dataStore)
                } label: {
                    Text(isCurrent ? "继续背诵" : "选择并背诵")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(EnglishPalette.ink.opacity(stats.total == 0 ? 0.35 : 1.0))
                        .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(EnglishPressButtonStyle())
                .disabled(stats.total == 0)
            }
        }
        .padding(15)
        .englishFlatCard(cornerRadius: 14, highlightBorder: isCurrent)
    }

    private func wordBookMiniCover(book: VocabBookMeta, isActive: Bool) -> some View {
        ZStack(alignment: .topTrailing) {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(EnglishPalette.subtleFill(for: colorScheme))
                .frame(width: 56, height: 74)
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(EnglishPalette.border(for: colorScheme), lineWidth: 0.5)
                )
                .overlay(alignment: .bottomLeading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(book.stage.coverCode)
                            .font(.system(size: 13, weight: .bold, design: .serif))
                            .foregroundStyle(EnglishPalette.ink)
                        Rectangle()
                            .fill(isActive ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.mutedInk(for: colorScheme))
                            .frame(width: 18, height: 2)
                    }
                    .padding(8)
                }

            if isActive {
                EnglishBrownBookmarkRibbon(width: 11, height: 15)
                    .offset(x: -4, y: -1)
            }
        }
    }
}

// MARK: - WordBook Detail & Self-Test Word List View

struct WordBookDetailView: View {
    let book: VocabBookMeta

    @Environment(LibraryStore.self) private var library
    @Environment(EnglishDataStore.self) private var dataStore
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        @Bindable var bindableLibrary = library
        let stats = dataStore.bookProgress(bookId: book.id)
        let bookWords = dataStore.words(inBook: book.id, searchText: library.bookDetailSearchText)
        let isCurrent = dataStore.activeBook.id == book.id

        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 5) {
                            HStack(spacing: 6) {
                                Text(book.stage.rawValue)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                Text("·")
                                    .font(.caption2)
                                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                Text(book.level)
                                    .font(.caption2)
                                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                            }
                            Text(book.title)
                                .font(.title3.weight(.bold))
                                .foregroundStyle(EnglishPalette.ink)
                            Text(book.subtitle)
                                .font(.caption)
                                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        }
                        Spacer()
                        if isCurrent {
                            EnglishBrownBookmarkRibbon(width: 13, height: 18)
                        }
                    }

                    HStack(spacing: 10) {
                        metricCell(title: "总词量", value: "\(stats.total)")
                        metricCell(title: "待背/复习", value: "\(stats.due)")
                        metricCell(title: "已掌握", value: "\(stats.mastered)")
                    }

                    HStack(spacing: 10) {
                        if !isCurrent {
                            Button {
                                dataStore.setActiveBook(book.id)
                            } label: {
                                Text("设为在背词书")
                                    .font(.subheadline.weight(.semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 11)
                                    .background(EnglishPalette.subtleFill(for: colorScheme))
                                    .foregroundStyle(EnglishPalette.ink)
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            }
                            .buttonStyle(EnglishPressButtonStyle())
                        }

                        Button {
                            library.startVocabStudySession(for: book, dataStore: dataStore)
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "play.fill")
                                    .font(.caption)
                                Text(stats.total == 0 ? "暂无单词可背" : "开始本册沉浸背诵")
                            }
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(EnglishPalette.ink.opacity(stats.total == 0 ? 0.35 : 1.0))
                            .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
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
                        TextField("搜索本册单词、释义或考点...", text: $bindableLibrary.bookDetailSearchText)
                            .textFieldStyle(.plain)
                            .font(.subheadline)
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 9)
                    .englishFlatCard(cornerRadius: 10)

                    Button {
                        library.maskDefinitionsInBookList.toggle()
                        library.revealedListWordIds.removeAll()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: library.maskDefinitionsInBookList ? "eye.slash.fill" : "eye")
                            Text(library.maskDefinitionsInBookList ? "遮罩中" : "遮罩自测")
                        }
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 11)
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

                if bookWords.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "tray")
                            .font(.title2)
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        Text(book.id == VocabBookMeta.collectedBook.id
                             ? "在“题库”做完真题进入复盘后，点击任意英文词即可一键收集至此。"
                             : "未检索到匹配的词条")
                            .font(.caption)
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 36)
                    .englishFlatCard(cornerRadius: 14)
                } else {
                    VStack(spacing: 10) {
                        ForEach(bookWords) { word in
                            wordRow(word: word)
                        }
                    }
                }
            }
            .padding(16)
        }
        .background(EnglishPalette.canvas)
        .navigationTitle(book.stage.shortTitle + "词书")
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

    private func wordRow(word: VocabWord) -> some View {
        let masked = library.maskDefinitionsInBookList && !library.revealedListWordIds.contains(word.id)
        return VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(word.lemma)
                    .font(.system(size: 17, weight: .bold, design: .serif))
                    .foregroundStyle(EnglishPalette.ink)

                if !word.phonetic.isEmpty {
                    Text(word.phonetic)
                        .font(.caption)
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                }

                Spacer()

                if word.isMastered {
                    Text("已掌握")
                        .font(.caption2.weight(.medium))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(EnglishPalette.subtleFill(for: colorScheme))
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        .clipShape(Capsule())
                }

                Button {
                    dataStore.toggleStar(wordId: word.id)
                } label: {
                    Image(systemName: word.isStarred ? "bookmark.fill" : "bookmark")
                        .font(.caption)
                        .foregroundStyle(word.isStarred ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.mutedInk(for: colorScheme))
                }
                .buttonStyle(.plain)
            }

            Text(word.briefDefinition)
                .font(.subheadline)
                .foregroundStyle(EnglishPalette.ink)
                .blur(radius: masked ? 6 : 0)
                .overlay(alignment: .leading) {
                    if masked {
                        Text("轻触显影释义")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                    }
                }

            if !masked, !word.examNote.isEmpty {
                Text(word.examNote)
                    .font(.caption)
                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
            }
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .englishFlatCard(cornerRadius: 12)
        .contentShape(Rectangle())
        .onTapGesture {
            if library.maskDefinitionsInBookList {
                library.toggleWordRowReveal(word.id)
            }
        }
    }
}

// MARK: - Step 3: Full-Screen Immersive Vocab Study Session View (FSRS)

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
                      let word = dataStore.vocabWords.first(where: { $0.id == wordId }) {
                activeFlashcardBody(word: word)
            } else {
                sessionCompletedView
            }
        }
        .background(EnglishPalette.canvas)
    }

    private var topSessionBar: some View {
        VStack(spacing: 10) {
            HStack {
                Button(action: onClose) {
                    HStack(spacing: 4) {
                        Image(systemName: "xmark")
                            .font(.subheadline.weight(.semibold))
                        Text("结束")
                            .font(.subheadline.weight(.medium))
                    }
                    .foregroundStyle(EnglishPalette.ink)
                }
                .buttonStyle(.plain)

                Spacer()

                Text(session.book.title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                    .lineLimit(1)

                Spacer()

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
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .background(EnglishPalette.surface)
        .overlay(alignment: .bottom) { Divider() }
    }

    private func activeFlashcardBody(word: VocabWord) -> some View {
        VStack(spacing: 16) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    HStack(alignment: .center) {
                        Text(session.book.stage.rawValue)
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(EnglishPalette.subtleFill(for: colorScheme))
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                            .clipShape(Capsule())

                        Spacer()

                        Button {
                            dataStore.markWordMastered(id: word.id)
                            session.advance(requeueCurrent: false)
                        } label: {
                            Text("直接标熟")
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
                            .font(.system(size: 36, weight: .bold, design: .serif))
                            .foregroundStyle(EnglishPalette.ink)

                        if !word.phonetic.isEmpty {
                            Text(word.phonetic)
                                .font(.subheadline)
                                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        }
                    }

                    if let firstOcc = word.occurrences.first {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("考场语境原句")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                            Text(firstOcc.sentenceText)
                                .font(.system(size: 17, weight: .regular, design: .serif))
                                .lineSpacing(5)
                                .foregroundStyle(EnglishPalette.ink)

                            if session.isRevealed {
                                Text(firstOcc.sentenceTranslation)
                                    .font(.subheadline)
                                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                    .padding(.top, 2)
                            }
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(EnglishPalette.subtleFill(for: colorScheme))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }

                    if session.isRevealed {
                        Divider()

                        VStack(alignment: .leading, spacing: 14) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("核心释义")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                Text(word.briefDefinition)
                                    .font(.title3.weight(.bold))
                                    .foregroundStyle(EnglishPalette.ink)
                            }

                            if !word.examNote.isEmpty {
                                HStack(alignment: .top, spacing: 10) {
                                    RoundedRectangle(cornerRadius: 1.5)
                                        .fill(EnglishPalette.logoBrown(for: colorScheme))
                                        .frame(width: 3)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text("命题考点与替换")
                                            .font(.caption2.weight(.bold))
                                            .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                        Text(word.examNote)
                                            .font(.subheadline)
                                            .foregroundStyle(EnglishPalette.ink)
                                    }
                                }
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(EnglishPalette.logoBrownSoft(for: colorScheme))
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            }

                            if word.occurrences.count > 1 {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text("更多真题出现记录 (\(word.occurrences.count - 1))")
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                    ForEach(word.occurrences.dropFirst()) { occ in
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(occ.sourceTitle)
                                                .font(.caption2.weight(.semibold))
                                                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                                            Text(occ.sentenceText)
                                                .font(.caption)
                                                .foregroundStyle(EnglishPalette.ink)
                                        }
                                        .padding(10)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .background(EnglishPalette.subtleFill(for: colorScheme))
                                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    }
                                }
                            }
                        }
                    } else {
                        VStack(spacing: 6) {
                            Image(systemName: "hand.tap")
                                .font(.title3)
                                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                            Text("先在脑中回想词义，轻触下方揭晓答案")
                                .font(.caption)
                                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 28)
                    }
                }
                .padding(20)
                .englishFlatCard(cornerRadius: 18)
                .padding(.horizontal, 16)
                .padding(.top, 16)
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
                    Text("显示释义与真题考点")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(EnglishPalette.ink)
                        .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(EnglishPressButtonStyle())
                .padding(16)
            } else {
                HStack(spacing: 8) {
                    gradeButton(word: word, grade: 1, title: "重来", intervalHint: "本轮重现", emphasizeBrown: true)
                    gradeButton(word: word, grade: 2, title: "模糊", intervalHint: "1 天后", emphasizeBrown: false)
                    gradeButton(word: word, grade: 3, title: "认识", intervalHint: "3 天后", emphasizeBrown: false)
                    gradeButton(word: word, grade: 4, title: "牢记", intervalHint: "7 天+", emphasizeBrown: false)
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
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(emphasizeBrown ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.ink)
                Text(intervalHint)
                    .font(.caption2)
                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 11)
            .background(emphasizeBrown ? EnglishPalette.logoBrownSoft(for: colorScheme) : EnglishPalette.subtleFill(for: colorScheme))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(
                        emphasizeBrown ? EnglishPalette.logoBrown(for: colorScheme).opacity(0.35) : EnglishPalette.border(for: colorScheme),
                        lineWidth: 0.5
                    )
            )
        }
        .buttonStyle(EnglishPressButtonStyle())
    }

    private var sessionCompletedView: some View {
        VStack(spacing: 18) {
            Spacer()
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 44))
                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))

            Text("本轮词书背诵已完成")
                .font(.title3.weight(.bold))
                .foregroundStyle(EnglishPalette.ink)

            Text("已完成《\(session.book.title)》本组 \(session.completedCount) 词的记忆调度，FSRS 间隔算法已自动更新下次复习时间。")
                .font(.subheadline)
                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)

            Button(action: onClose) {
                Text("返回词书架")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 28)
                    .padding(.vertical, 12)
                    .background(EnglishPalette.ink)
                    .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(EnglishPressButtonStyle())
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }
}
