import SwiftUI

struct MainTabRootView: View {
    @Environment(LibraryStore.self) private var store

    var body: some View {
        @Bindable var bindableStore = store

        TabView(selection: $bindableStore.selectedTab) {
            VocabTabView()
                .tabItem {
                    Label(MainTabItem.vocab.title, systemImage: MainTabItem.vocab.icon)
                }
                .tag(MainTabItem.vocab)

            QuestionBankTabView()
                .tabItem {
                    Label(MainTabItem.questionBank.title, systemImage: MainTabItem.questionBank.icon)
                }
                .tag(MainTabItem.questionBank)

            GrammarTabView()
                .tabItem {
                    Label(MainTabItem.grammar.title, systemImage: MainTabItem.grammar.icon)
                }
                .tag(MainTabItem.grammar)

            ProfileTabView()
                .tabItem {
                    Label(MainTabItem.profile.title, systemImage: MainTabItem.profile.icon)
                }
                .tag(MainTabItem.profile)
        }
        .tint(EnglishPalette.accent)
    }
}
