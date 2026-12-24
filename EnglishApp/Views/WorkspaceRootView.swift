import SwiftUI
import UniformTypeIdentifiers

struct WorkspaceRootView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(EnglishDataStore.self) private var dataStore

    var body: some View {
        @Bindable var bindableStore = store

        NavigationSplitView {
            List(selection: $bindableStore.selectedFilter) {
                Section("学习模块") {
                    ForEach(LibraryStore.SidebarSection.allCases) { item in
                        HStack {
                            Label(item.rawValue, systemImage: item.icon)
                            Spacer()
                            if item == .flashcards && !dataStore.vocabWords.isEmpty {
                                Text("\(dataStore.dueVocabWords.count)/\(dataStore.vocabWords.count)")
                                    .font(.caption.monospacedDigit().weight(.semibold))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(EnglishPalette.accent.opacity(0.16))
                                    .foregroundStyle(EnglishPalette.accent)
                                    .clipShape(Capsule())
                            } else if item == .history && !dataStore.attempts.isEmpty {
                                Text("\(dataStore.attempts.count)")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .tag(item)
                    }
                }

                if store.selectedFilter != .flashcards && store.selectedFilter != .history {
                    Section("当前文库 (\(store.filteredDocuments.count))") {
                        ForEach(store.filteredDocuments) { doc in
                            let isSelected = store.activeDocument?.id == doc.id
                            Button {
                                store.selectedDocumentId = doc.id
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack(spacing: 6) {
                                        Text(doc.sourceType.badgeTitle)
                                            .font(.caption2.weight(.semibold))
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(EnglishPalette.accent.opacity(0.15))
                                            .foregroundStyle(EnglishPalette.accent)
                                            .clipShape(RoundedRectangle(cornerRadius: 4))
                                        Text(doc.collectionTitle)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                    Text(doc.title)
                                        .font(.subheadline.weight(isSelected ? .semibold : .regular))
                                        .foregroundStyle(isSelected ? EnglishPalette.accent : EnglishPalette.ink)
                                        .lineLimit(2)
                                }
                                .padding(.vertical, 3)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .navigationTitle("English")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        store.showingImporter = true
                    } label: {
                        Label("导入题库", systemImage: "square.and.arrow.down")
                    }
                    .help("导入标准 .json 真题或外刊包")
                }
            }
        } detail: {
            switch store.selectedFilter {
            case .flashcards:
                FlashcardReviewView()
            case .history:
                AttemptHistoryView()
            default:
                if let doc = store.activeDocument {
                    if doc.isExamPaper {
                        ExamSplitWorkspaceView(
                            document: doc,
                            session: store.examSession(for: doc)
                        )
                        .id(doc.id)
                    } else {
                        ImmersiveArticleReaderView(
                            document: doc,
                            session: store.readerSession(for: doc)
                        )
                        .id(doc.id)
                    }
                } else {
                    ContentUnavailableView(
                        "该分类下暂无真题或语料",
                        systemImage: "doc.text.magnifyingglass",
                        description: Text("点击左上角导入按钮即可载入本地转换好的 .json 题库包。")
                    )
                }
            }
        }
        .background(EnglishPalette.canvas)
        .onChange(of: store.selectedFilter) { _, newValue in
            if newValue != .flashcards && newValue != .history {
                store.selectedDocumentId = store.filteredDocuments.first?.id
            }
        }
        .fileImporter(
            isPresented: $bindableStore.showingImporter,
            allowedContentTypes: [UTType.json],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                if let firstURL = urls.first {
                    do {
                        _ = try store.importDocument(from: firstURL)
                    } catch {
                        store.importErrorMessage = "题库 JSON 格式校验未通过：\(error.localizedDescription)"
                    }
                }
            case .failure(let error):
                store.importErrorMessage = error.localizedDescription
            }
        }
        .alert("导入失败", isPresented: Binding(
            get: { store.importErrorMessage != nil },
            set: { if !$0 { store.importErrorMessage = nil } }
        )) {
            Button("确定", role: .cancel) { store.importErrorMessage = nil }
        } message: {
            Text(store.importErrorMessage ?? "")
        }
    }
}
