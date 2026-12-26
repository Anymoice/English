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
            ZStack {
                Button("") {
                    library.showingGlobalSpotlight = true
                }
                .keyboardShortcut("k", modifiers: [.command])

                Button("") {
                    library.showingShortcutCheatSheet.toggle()
                }
                .keyboardShortcut("/", modifiers: [.command])
            }
            .frame(width: 0, height: 0)
            .opacity(0)
            .allowsHitTesting(false)
        }
        .sheet(isPresented: $bindableLibrary.showingGlobalSpotlight) {
            GlobalCorpusSpotlightSheet(controller: library.spotlightController) {
                library.showingGlobalSpotlight = false
            }
            .onAppear {
                if CorpusFTSIndexService.shared.readyDocumentCount == 0 {
                    library.ensureAllSubjectsHydratedIfNeeded()
                }
            }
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
        .sheet(isPresented: $bindableLibrary.showingShortcutCheatSheet) {
            KeyboardShortcutCheatSheetView {
                library.showingShortcutCheatSheet = false
            }
            #if os(macOS)
            .frame(minWidth: 520, minHeight: 460)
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

struct KeyboardShortcutCheatSheetView: View {
    let onClose: () -> Void
    @Environment(\.colorScheme) private var colorScheme

    private let sections: [(title: String, items: [(keys: String, desc: String)])] = [
        ("全局与模块切换", [
            ("⌘K", "全库真题与 15 本考纲词库秒级检索"),
            ("⇧⌘P", "打开全库真题同义替换总库"),
            ("⇧⌘W", "打开高分句式仿写夹"),
            ("⌘1 – ⌘4", "快速切换 单词 / 题库 / 语法 / 我的"),
            ("⌘/", "打开或关闭本快捷键速查面板")
        ]),
        ("真题分栏阅读与模考", [
            ("⌘F", "页内原文关键词查找与 ↑/↓ 匹配跳转"),
            ("[ / ] 或 ⌘← / ⌘→", "切换上一题 / 下一题并自动定位原文"),
            ("1 / 2 / 3 / 4", "客观题快速选择 A / B / C / D"),
            ("T / F / N", "判断题快速选择 TRUE(YES) / FALSE(NO) / NG"),
            ("Space", "听力音频或离线多声线播放 / 暂停"),
            ("⌘T / ⌘E / ⌘M", "切换双语译文 / 展开本题精析 / 无痕二刷"),
            ("双击分栏线", "一键重置双栏比例至黄金 52 : 48")
        ]),
        ("背单词与 FSRS 记忆", [
            ("Space", "翻转闪卡查看完整七维释义"),
            ("1 / 2 / 3 / 4", "FSRS 评分（忘记 / 困难 / 良好 / 简单）或四选一作答"),
            ("⌘Z", "真撤回上一词并无损回滚 FSRS 记忆曲线"),
            ("P / M / S", "朗读发音 / 一键标熟 / 加入生词本")
        ])
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(sections, id: \.title) { sec in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(sec.title)
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))

                            ForEach(Array(sec.items.enumerated()), id: \.offset) { idx, item in
                                HStack(spacing: 12) {
                                    Text(item.keys)
                                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3.5)
                                        .englishInnerSurface(cornerRadius: EnglishRadius.xs)
                                        .foregroundStyle(EnglishPalette.ink)

                                    Text(item.desc)
                                        .font(.system(size: 13.5))
                                        .foregroundStyle(EnglishPalette.ink)
                                    Spacer()
                                }
                                if idx < sec.items.count - 1 {
                                    Divider().opacity(0.5)
                                }
                            }
                        }
                        .padding(15)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .englishFlatCard(cornerRadius: EnglishRadius.md)
                    }
                }
                .padding(16)
            }
            .background(EnglishPalette.canvas)
            .navigationTitle("键盘快捷键速查 (iPad & Mac)")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成", action: onClose)
                }
            }
        }
    }
}
