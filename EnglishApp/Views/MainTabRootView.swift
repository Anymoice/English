import SwiftUI

struct MainTabRootView: View {
    @Environment(LibraryStore.self) private var library
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        @Bindable var bindableLibrary = library

        Group {
            #if os(iOS)
            if #available(iOS 18.0, *) {
                TabView(selection: $bindableLibrary.selectedTab) {
                    Tab(MainTabItem.vocab.title, systemImage: MainTabItem.vocab.icon, value: MainTabItem.vocab) {
                        VocabTabView()
                    }
                    Tab(MainTabItem.questionBank.title, systemImage: MainTabItem.questionBank.icon, value: MainTabItem.questionBank) {
                        QuestionBankTabView()
                    }
                    Tab(MainTabItem.grammar.title, systemImage: MainTabItem.grammar.icon, value: MainTabItem.grammar) {
                        GrammarTabView()
                    }
                    Tab(MainTabItem.profile.title, systemImage: MainTabItem.profile.icon, value: MainTabItem.profile) {
                        ProfileTabView()
                    }
                }
            } else {
                legacyTabView(bindableLibrary: bindableLibrary)
            }
            #else
            legacyTabView(bindableLibrary: bindableLibrary)
                .frame(minWidth: 960, minHeight: 680)
            #endif
        }
        .tint(EnglishPalette.ink)
        .background {
            Button("") {
                library.ensureAllSubjectsHydratedIfNeeded()
                library.showingGlobalSpotlight = true
            }
            .keyboardShortcut("k", modifiers: [.command])
            .frame(width: 0, height: 0)
            .opacity(0)
            .allowsHitTesting(false)
        }
        .sheet(isPresented: $bindableLibrary.showingGlobalSpotlight) {
            GlobalCorpusSpotlightSheet(controller: library.spotlightController) {
                library.showingGlobalSpotlight = false
            }
            .onAppear { library.ensureAllSubjectsHydratedIfNeeded() }
            #if os(macOS)
            .frame(minWidth: 720, minHeight: 540)
            #endif
        }
        .sheet(isPresented: $bindableLibrary.showingParaphraseHub) {
            ParaphraseHubSheetView(controller: library.paraphraseController) {
                library.showingParaphraseHub = false
            }
            .onAppear { library.ensureAllSubjectsHydratedIfNeeded() }
            #if os(macOS)
            .frame(minWidth: 720, minHeight: 540)
            #endif
        }
        .sheet(isPresented: $bindableLibrary.showingWritingVault) {
            WritingImitationVaultSheetView(
                controller: library.writingVaultController,
                onInsertSentence: library.pendingWritingInsertCallback
            ) {
                library.pendingWritingInsertCallback = nil
                library.showingWritingVault = false
            }
            #if os(macOS)
            .frame(minWidth: 720, minHeight: 540)
            #endif
        }
    }

    private func legacyTabView(@Bindable bindableLibrary: LibraryStore) -> some View {
        TabView(selection: $bindableLibrary.selectedTab) {
            VocabTabView()
                .tabItem { Label(MainTabItem.vocab.title, systemImage: MainTabItem.vocab.icon) }
                .tag(MainTabItem.vocab)
            QuestionBankTabView()
                .tabItem { Label(MainTabItem.questionBank.title, systemImage: MainTabItem.questionBank.icon) }
                .tag(MainTabItem.questionBank)
            GrammarTabView()
                .tabItem { Label(MainTabItem.grammar.title, systemImage: MainTabItem.grammar.icon) }
                .tag(MainTabItem.grammar)
            ProfileTabView()
                .tabItem { Label(MainTabItem.profile.title, systemImage: MainTabItem.profile.icon) }
                .tag(MainTabItem.profile)
        }
    }
}
