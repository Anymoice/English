import SwiftUI
import UniformTypeIdentifiers

struct QuestionBankTabView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(EnglishDataStore.self) private var dataStore
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        @Bindable var bindableStore = store

        NavigationStack {
            Group {
                if let activeDoc = store.activeExamDocument {
                    ExamSplitWorkspaceView(
                        document: activeDoc,
                        session: store.examSession(for: activeDoc, defaultSerif: dataStore.preferSerifPassageFont),
                        onExit: { store.activeExamDocument = nil }
                    )
                    #if os(iOS)
                    .toolbar(.hidden, for: .tabBar)
                    #endif
                } else {
                    questionBankCatalog
                }
            }
            .background(EnglishPalette.canvas)
            .navigationTitle(store.activeExamDocument == nil ? "题库" : "")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                if store.activeExamDocument == nil {
                    ToolbarItem(placement: .primaryAction) {
                        Button {
                            store.showingImporter = true
                        } label: {
                            Label("导入真题", systemImage: "square.and.arrow.down")
                        }
                    }
                }
            }
            .fileImporter(
                isPresented: $bindableStore.showingImporter,
                allowedContentTypes: [UTType.json],
                allowsMultipleSelection: false
            ) { result in
                switch result {
                case .success(let urls):
                    if let first = urls.first {
                        do {
                            let doc = try store.importDocument(from: first)
                            store.activeExamDocument = doc
                        } catch {
                            store.importErrorMessage = "JSON 题库格式校验未通过：\(error.localizedDescription)"
                        }
                    }
                case .failure(let err):
                    store.importErrorMessage = err.localizedDescription
                }
            }
            .alert("导入提示", isPresented: Binding(
                get: { store.importErrorMessage != nil },
                set: { if !$0 { store.importErrorMessage = nil } }
            )) {
                Button("确定", role: .cancel) { store.importErrorMessage = nil }
            } message: {
                Text(store.importErrorMessage ?? "")
            }
        }
    }

    private var questionBankCatalog: some View {
        VStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(QuestionBankFilter.allCases) { filter in
                        let selected = store.bankFilter == filter
                        Button {
                            store.bankFilter = filter
                        } label: {
                            Text(filter.rawValue)
                                .font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 16)
                                .padding(.vertical, 8)
                                .background(selected ? EnglishPalette.accent : EnglishPalette.surface)
                                .foregroundStyle(selected ? .white : EnglishPalette.ink)
                                .clipShape(Capsule())
                                .overlay(
                                    Capsule()
                                        .strokeBorder(selected ? EnglishPalette.accent : EnglishPalette.border(for: colorScheme), lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }

            ScrollView {
                LazyVStack(spacing: 12) {
                    ForEach(store.examBankDocuments) { doc in
                        let lastAttempt = dataStore.attempts.first(where: { $0.documentId == doc.id })
                        Button {
                            store.activeExamDocument = doc
                        } label: {
                            HStack(alignment: .center, spacing: 14) {
                                Image(systemName: doc.sourceType.systemIcon)
                                    .font(.system(size: 18, weight: .semibold))
                                    .foregroundStyle(EnglishPalette.accent)
                                    .frame(width: 42, height: 42)
                                    .background(EnglishPalette.accent.opacity(0.14))
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                                VStack(alignment: .leading, spacing: 4) {
                                    HStack(spacing: 6) {
                                        Text(doc.sourceType.badgeTitle)
                                            .font(.caption2.weight(.bold))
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
                                        .font(.headline)
                                        .foregroundStyle(EnglishPalette.ink)
                                        .multilineTextAlignment(.leading)

                                    HStack(spacing: 12) {
                                        Label("\(doc.allQuestions.count) 题", systemImage: "checklist")
                                        Label("\(doc.recommendedMinutes) 分钟", systemImage: "clock")
                                        if let last = lastAttempt {
                                            Text("最近得分 \(last.correctCount)/\(last.totalCount)")
                                                .foregroundStyle(EnglishPalette.accent)
                                                .fontWeight(.semibold)
                                        }
                                    }
                                    .font(.caption)
                                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                                }

                                Spacer()

                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                            }
                            .padding(15)
                            .englishFlatCard(cornerRadius: 13)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(16)
                .frame(maxWidth: 920)
                .frame(maxWidth: .infinity)
            }
        }
    }
}
