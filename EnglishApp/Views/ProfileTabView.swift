import SwiftUI
import UniformTypeIdentifiers

struct ProfileTabView: View {
    @Environment(LibraryStore.self) private var library
    @Environment(EnglishDataStore.self) private var dataStore
    @Environment(GitHubUpdateChecker.self) private var updateChecker
    @Environment(ICloudFolderSyncService.self) private var cloudSync
    @Environment(\.colorScheme) private var colorScheme
    private let aiConfigController = WritingAICritiqueController()

    var body: some View {
        @Bindable var bindableLibrary = library
        @Bindable var bindableSync = cloudSync

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    studyPassCard

                    icloudFolderSyncCard

                    externalAudioMountAndCountdownCard

                    studyBookletExportCard

                    aiWritingCritiqueConfigCard

                    githubAutoUpdateCard

                    kpiGrid

                    mockTrendAndAccuracyAnalyticsCard

                    heatmapCard

                    englishTypographyCard

                    recentAttemptsCard

                    preferencesGroupCard
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 92)
            }
            .background(EnglishPalette.canvas)
            .navigationTitle("我的")
            .onAppear {
                updateChecker.autoCheckOnAppearIfNeeded()
            }
            .fileImporter(
                isPresented: $bindableSync.showingFolderPicker,
                allowedContentTypes: [.folder],
                allowsMultipleSelection: false
            ) { result in
                if case .success(let urls) = result, let picked = urls.first {
                    cloudSync.bindSelectedFolder(picked, dataStore: dataStore, libraryStore: library)
                }
            }
            .fileImporter(
                isPresented: $bindableLibrary.showingExternalAudioFolderPicker,
                allowedContentTypes: [.folder],
                allowsMultipleSelection: false
            ) { result in
                if case .success(let urls) = result, let picked = urls.first {
                    library.bindExternalAudioFolder(picked)
                }
            }
            .alert("确定重置全部学习记录？", isPresented: $bindableLibrary.showingResetConfirmation) {
                Button("取消", role: .cancel) {}
                Button("确认重置", role: .destructive) {
                    dataStore.resetLearningProgress()
                    library.resetSessions(forDocumentIds: Set(library.documents.map(\.id)))
                }
            } message: {
                Text("将清空本地刷题档案、语法记录、长难句与自收生词，内置 12 本考纲词书与 \(library.documents.count) 篇历年真题保持完好。")
            }
        }
    }

    // MARK: - iCloud Drive Folder-Based Full-Data Sync Card
    private var icloudFolderSyncCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 10) {
                EnglishSettingIconBadge(symbol: "icloud.fill", useLogoBrown: cloudSync.isConnected)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text("iCloud 云盘文件夹同步")
                            .font(.system(size: 15.5, weight: .bold))
                            .foregroundStyle(EnglishPalette.ink)
                        Text(cloudSync.isConnected ? "前台自动增量同步" : "未绑定")
                            .font(.system(size: 10.5, weight: .bold))
                            .padding(.horizontal, 6.5)
                            .padding(.vertical, 1.5)
                            .background(cloudSync.isConnected ? EnglishPalette.logoBrownSoft(for: colorScheme) : EnglishPalette.subtleFill(for: colorScheme))
                            .foregroundStyle(cloudSync.isConnected ? EnglishPalette.logoBrown(for: colorScheme) : EnglishPalette.mutedInk(for: colorScheme))
                            .clipShape(Capsule())
                    }
                    Text(cloudSync.boundFolderDisplayPath ?? "在「iCloud 云盘」新建或选择文件夹即可跨端无损合并全量数据")
                        .font(.system(size: 12))
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        .lineLimit(1)
                }

                Spacer()

                if cloudSync.isConnected {
                    Menu {
                        Button("更换同步文件夹...") {
                            cloudSync.showingFolderPicker = true
                        }
                        Button("断开文件夹同步", role: .destructive) {
                            cloudSync.disconnectFolder()
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                    }
                    .buttonStyle(.plain)
                }
            }

            Text(cloudSync.statusSummaryText)
                .font(.system(size: 12))
                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))

            if cloudSync.isConnected {
                HStack(spacing: 8) {
                    Button {
                        EnglishHaptics.lightImpact()
                        cloudSync.syncNow(dataStore: dataStore, libraryStore: library)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "arrow.triangle.2.circlepath")
                            Text("立即双向同步全部数据")
                        }
                        .font(.system(size: 13, weight: .bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(EnglishPalette.ink)
                        .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(EnglishPressButtonStyle())

                    Button {
                        cloudSync.showingFolderPicker = true
                    } label: {
                        Text("切换目录")
                            .font(.system(size: 12.5, weight: .semibold))
                            .padding(.horizontal, 13)
                            .padding(.vertical, 10)
                            .background(EnglishPalette.subtleFill(for: colorScheme))
                            .foregroundStyle(EnglishPalette.ink)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            } else {
                HStack(spacing: 8) {
                    Button {
                        EnglishHaptics.lightImpact()
                        cloudSync.showingFolderPicker = true
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "folder.badge.plus")
                            Text("选择 / 新建 iCloud 云盘同步文件夹")
                        }
                        .font(.system(size: 13, weight: .bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10.5)
                        .background(EnglishPalette.ink)
                        .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(EnglishPressButtonStyle())

                    #if os(macOS)
                    Button {
                        cloudSync.autoCreateDefaultICloudFolder(dataStore: dataStore, libraryStore: library)
                    } label: {
                        Text("一键创建")
                            .font(.system(size: 12.5, weight: .semibold))
                            .padding(.horizontal, 13)
                            .padding(.vertical, 10.5)
                            .background(EnglishPalette.subtleFill(for: colorScheme))
                            .foregroundStyle(EnglishPalette.ink)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    #endif
                }
            }
        }
        .padding(16)
        .englishFlatCard(cornerRadius: 16, highlightBorder: cloudSync.isConnected)
    }


    // MARK: - v1.1.0 External Audio Directory Mount (Lite IPA Support) & Widget Exam Countdown
    private var externalAudioMountAndCountdownCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                EnglishSettingIconBadge(symbol: "waveform.badge.plus", useLogoBrown: library.externalAudioFolderDisplayPath != nil)
                VStack(alignment: .leading, spacing: 2) {
                    Text("外置听力音频库挂载（免占安装包体积）")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(EnglishPalette.ink)
                    Text(
                        library.externalAudioFolderDisplayPath.map { "已挂载音频目录：\($0)" }
                            ?? "可绑定 iCloud 云盘或「文件」App 中的 Audio 文件夹，轻量 IPA 直接播放剑雅与四六级原声"
                    )
                    .font(.system(size: 12))
                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                }
                Spacer()
                if library.externalAudioFolderDisplayPath != nil {
                    Button("解绑") {
                        library.clearExternalAudioFolder()
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                    .buttonStyle(.plain)
                }
                Button {
                    library.showingExternalAudioFolderPicker = true
                } label: {
                    Text(library.externalAudioFolderDisplayPath == nil ? "挂载目录" : "更换")
                        .font(.system(size: 12.5, weight: .bold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(EnglishPalette.ink)
                        .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }

            VStack(alignment: .leading, spacing: 5) {
                Text("可选：四六级 / 自定义音频镜像前缀 URL（未挂载本地音频时支持单篇按需拉取缓存）")
                    .font(.system(size: 11))
                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                TextField(
                    "例如局域网或云盘直链目录前缀（留空则仅使用本地/外置目录模糊匹配）",
                    text: Binding(
                        get: { dataStore.cetAudioMirrorBaseURL },
                        set: { dataStore.setCETAudioMirrorBaseURL($0) }
                    )
                )
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 11.5, design: .monospaced))
                .autocorrectionDisabled()
            }

            Divider()

            HStack(spacing: 10) {
                EnglishSettingIconBadge(symbol: "calendar.badge.clock", useLogoBrown: dataStore.examCountdownDate != nil)
                Text("目标考试倒计时（联动桌面小组件）")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(EnglishPalette.ink)
                Spacer()
                if let targetDate = dataStore.examCountdownDate {
                    DatePicker(
                        "",
                        selection: Binding(
                            get: { targetDate },
                            set: { dataStore.setExamCountdownDate($0) }
                        ),
                        displayedComponents: .date
                    )
                    .labelsHidden()
                    Button("清除") {
                        dataStore.setExamCountdownDate(nil)
                    }
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                    .buttonStyle(.plain)
                } else {
                    Button {
                        let def = Calendar.current.date(byAdding: .day, value: 60, to: .now) ?? .now
                        dataStore.setExamCountdownDate(def)
                    } label: {
                        Text("设定考试日")
                            .font(.system(size: 12, weight: .bold))
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .background(EnglishPalette.subtleFill(for: colorScheme))
                            .foregroundStyle(EnglishPalette.ink)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(16)
        .englishFlatCard(cornerRadius: 16)
    }

    // MARK: - v1.1.0 Local Ollama / Custom OpenAI-Compatible Writing Critique Config Card
    private var aiWritingCritiqueConfigCard: some View {
        @Bindable var bindableAI = aiConfigController

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                EnglishSettingIconBadge(symbol: "wand.and.stars", useLogoBrown: true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("写译 AI 四维阅卷精批接口（可选）")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(EnglishPalette.ink)
                    Text("支持本地离线 Ollama 或任意兼容 OpenAI /v1/chat/completions 接口（密钥仅存本机）")
                        .font(.system(size: 11.5))
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                }
                Spacer()
            }

            TextField("接口地址 (如 http://localhost:11434/v1/chat/completions)", text: $bindableAI.endpointURL)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 12, design: .monospaced))
                .autocorrectionDisabled()
                .onChange(of: aiConfigController.endpointURL) { _, val in
                    aiConfigController.saveConfig(endpoint: val, model: aiConfigController.modelName, key: aiConfigController.apiKey)
                }

            HStack(spacing: 8) {
                TextField("模型名称 (如 qwen2.5:7b / deepseek-chat)", text: $bindableAI.modelName)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12, design: .monospaced))
                    .autocorrectionDisabled()
                    .onChange(of: aiConfigController.modelName) { _, val in
                        aiConfigController.saveConfig(endpoint: aiConfigController.endpointURL, model: val, key: aiConfigController.apiKey)
                    }

                SecureField("API Key (本地 Ollama 留空)", text: $bindableAI.apiKey)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12, design: .monospaced))
                    .onChange(of: aiConfigController.apiKey) { _, val in
                        aiConfigController.saveConfig(endpoint: aiConfigController.endpointURL, model: aiConfigController.modelName, key: val)
                    }
            }
        }
        .padding(16)
        .englishFlatCard(cornerRadius: 16)
    }

    // MARK: - 1-Tap Markdown Study Booklet Export Card (生词本 + 长难句本 + 错题集)
    private var studyBookletExportCard: some View {
        let wrongItems = library.wrongQuestionItems(dataStore: dataStore)
        let wrongCount = wrongItems.count

        return VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 10) {
                EnglishSettingIconBadge(symbol: "doc.richtext", useLogoBrown: true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("导出 A4 矢量打印讲义 (PDF) 与 Markdown 复习册")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(EnglishPalette.ink)
                    Text("汇总生词本（\(dataStore.collectedWords.count)）、长难句（\(dataStore.savedSentences.count)）与错题（\(wrongCount)）")
                        .font(.system(size: 12))
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                }
                Spacer()
                Button {
                    EnglishHaptics.successNotification()
                    let wrongSection = library.wrongAndBookmarkedMarkdownSummary(dataStore: dataStore)
                    let payload = dataStore.generateStudyBookletMarkdown(wrongQuestionsSection: wrongSection)
                    if let res = cloudSync.exportMarkdownBooklet(filename: payload.filename, content: payload.content) {
                        library.exportedBookletToastMessage = "已导出至：\(res.displayPath)"
                    }
                } label: {
                    Text("导出 .md")
                        .font(.system(size: 12, weight: .bold))
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background(EnglishPalette.ink)
                        .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                        .clipShape(Capsule())
                }
                .buttonStyle(EnglishPressButtonStyle())
            }

            HStack(spacing: 7) {
                pdfQuickExportButton(title: "生词默写单 PDF", icon: "character.book.closed") {
                    var words = dataStore.collectedWords
                    if words.isEmpty {
                        words = dataStore.rowItems(inBook: dataStore.activeWordBookId)
                            .prefix(40)
                            .compactMap { dataStore.fullWord(forId: $0.id) }
                    }
                    let url = try PrintablePDFExportService.exportVocabDictationPDF(
                        words: words,
                        targetGoalTitle: dataStore.targetGoal.rawValue,
                        cloudFolderURL: cloudSync.activeExportFolderURL
                    )
                    return url
                }

                pdfQuickExportButton(title: "无痕错题卷 PDF", icon: "doc.badge.gearshape") {
                    let url = try PrintablePDFExportService.exportCleanWrongQuestionsPDF(
                        items: wrongItems,
                        targetGoalTitle: dataStore.targetGoal.rawValue,
                        cloudFolderURL: cloudSync.activeExportFolderURL
                    )
                    return url
                }

                pdfQuickExportButton(title: "长难句讲义 PDF", icon: "point.3.connected.trianglepath.dotted") {
                    let allParas = ParaphraseHubService.aggregateEntries(from: library.documents, limit: 60)
                    let url = try PrintablePDFExportService.exportSentencesAndParaphrasesPDF(
                        sentences: dataStore.savedSentences,
                        paraphrases: allParas,
                        templates: WritingTemplateVaultService.templates,
                        targetGoalTitle: dataStore.targetGoal.rawValue,
                        cloudFolderURL: cloudSync.activeExportFolderURL
                    )
                    return url
                }
            }

            if let msg = library.exportedBookletToastMessage ?? cloudSync.lastExportedMarkdownPath.map({ "最近导出：\($0)" }) {
                Text(msg)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                    .textSelection(.enabled)
            }
        }
        .padding(16)
        .englishFlatCard(cornerRadius: 16)
    }

    private func pdfQuickExportButton(title: String, icon: String, builder: @escaping () throws -> URL) -> some View {
        Button {
            do {
                EnglishHaptics.successNotification()
                let url = try builder()
                library.exportedBookletToastMessage = "已生成 A4 PDF：\(url.lastPathComponent)（\(url.deletingLastPathComponent().lastPathComponent)）"
            } catch {
                library.exportedBookletToastMessage = "PDF 生成失败：\(error.localizedDescription)"
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 10.5, weight: .semibold))
                Text(title)
                    .font(.system(size: 11, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .padding(.horizontal, 6)
            .background(EnglishPalette.subtleFill(for: colorScheme))
            .foregroundStyle(EnglishPalette.ink)
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(EnglishPressButtonStyle())
    }

    // MARK: - Live GitHub Release Update Checker & 1-Tap IPA Download Card
    private var githubAutoUpdateCard: some View {
        let isNewAvailable: Bool = {
            if case .updateAvailable = updateChecker.state { return true }
            return false
        }()

        return VStack(alignment: .leading, spacing: 13) {
            HStack(alignment: .center, spacing: 10) {
                EnglishSettingIconBadge(symbol: "arrow.down.circle.fill", useLogoBrown: isNewAvailable)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text("GitHub 版本更新与 IPA 下载")
                            .font(.system(size: 15.5, weight: .bold))
                            .foregroundStyle(EnglishPalette.ink)
                        if isNewAvailable {
                            Text("NEW")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1.5)
                                .background(EnglishPalette.logoBrown(for: colorScheme))
                                .foregroundStyle(.white)
                                .clipShape(Capsule())
                        }
                    }
                    Text("当前版本 v\(AppVersion.current) · 仓库 \(AppVersion.repoSlug)")
                        .font(.system(size: 12))
                        .monospacedDigit()
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                }

                Spacer()

                Button {
                    Task { await updateChecker.checkForUpdates() }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 11, weight: .bold))
                        Text("检查更新")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(EnglishPalette.subtleFill(for: colorScheme))
                    .foregroundStyle(EnglishPalette.ink)
                    .clipShape(Capsule())
                }
                .buttonStyle(EnglishPressButtonStyle())
            }

            switch updateChecker.state {
            case .idle, .checking:
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text("正在连接 GitHub Releases 检测最新安装包...")
                        .font(.system(size: 12.5))
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                }
                .padding(.vertical, 4)

            case .upToDate(let latestTag, let ipaURL, let sizeMB):
                HStack {
                    Image(systemName: "checkmark.seal.fill")
                        .foregroundStyle(EnglishPalette.ink)
                        .font(.system(size: 13))
                    Text("当前已是最新版本（GitHub: \(latestTag) · \(sizeMB)）")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                    Spacer()
                }

                HStack(spacing: 8) {
                    Link(destination: ipaURL) {
                        HStack(spacing: 5) {
                            Image(systemName: "arrow.down.to.line")
                            Text("直连下载当前 IPA")
                        }
                        .font(.system(size: 12.5, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(EnglishPalette.subtleFill(for: colorScheme))
                        .foregroundStyle(EnglishPalette.ink)
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    }

                    Link(destination: AppVersion.releasesPageURL) {
                        HStack(spacing: 4) {
                            Text("GitHub Releases")
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 10, weight: .bold))
                        }
                        .font(.system(size: 12.5, weight: .semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(EnglishPalette.subtleFill(for: colorScheme))
                        .foregroundStyle(EnglishPalette.ink)
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    }
                }

            case .updateAvailable(let latestTag, let title, let notes, let ipaURL, let htmlURL, let sizeMB):
                VStack(alignment: .leading, spacing: 8) {
                    Text("发现新版本 \(latestTag)（\(sizeMB)）")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))

                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(EnglishPalette.ink)

                    Text(notes)
                        .font(.system(size: 12))
                        .lineSpacing(3)
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        .lineLimit(4)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(EnglishPalette.logoBrownSoft(for: colorScheme))
                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))

                HStack(spacing: 8) {
                    Link(destination: ipaURL) {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.down.circle.fill")
                            Text("立即下载最新 IPA (\(latestTag))")
                        }
                        .font(.system(size: 13.5, weight: .bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(EnglishPalette.ink)
                        .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }

                    Button {
                        updateChecker.copyURLToClipboard(ipaURL)
                    } label: {
                        Text(updateChecker.copiedLinkToast ? "已复制" : "复制直链")
                            .font(.system(size: 12.5, weight: .semibold))
                            .padding(.horizontal, 11)
                            .padding(.vertical, 11)
                            .background(EnglishPalette.subtleFill(for: colorScheme))
                            .foregroundStyle(EnglishPalette.ink)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)

                    Link(destination: htmlURL) {
                        Image(systemName: "safari")
                            .font(.system(size: 14, weight: .semibold))
                            .padding(11)
                            .background(EnglishPalette.subtleFill(for: colorScheme))
                            .foregroundStyle(EnglishPalette.ink)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }

            case .failed(let message):
                Text(message)
                    .font(.system(size: 12))
                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))

                HStack(spacing: 8) {
                    Link(destination: AppVersion.latestDirectIPAURL) {
                        HStack(spacing: 5) {
                            Image(systemName: "arrow.down.circle")
                            Text("直接下载最新 English.ipa")
                        }
                        .font(.system(size: 13, weight: .bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(EnglishPalette.ink)
                        .foregroundStyle(EnglishPalette.invertedInk(for: colorScheme))
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    }

                    Link(destination: AppVersion.releasesPageURL) {
                        Text("查看仓库")
                            .font(.system(size: 12.5, weight: .semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(EnglishPalette.subtleFill(for: colorScheme))
                            .foregroundStyle(EnglishPalette.ink)
                            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    }
                }
            }
        }
        .padding(16)
        .englishFlatCard(cornerRadius: 16, highlightBorder: isNewAvailable)
    }

    private var studyPassCard: some View {
        let todayDone = dataStore.todayActivityCount
        let goal = max(1, dataStore.dailyWordGoal)
        let ratio = min(1.0, Double(todayDone) / Double(goal))

        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(EnglishPalette.subtleFill(for: colorScheme))
                    .frame(width: 52, height: 52)
                    .overlay(
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .strokeBorder(EnglishPalette.border(for: colorScheme), lineWidth: 0.5)
                    )
                    .overlay {
                        VStack(spacing: 2) {
                            Text("E")
                                .font(.system(size: 25, weight: .bold, design: .serif))
                                .foregroundStyle(EnglishPalette.ink)
                            RoundedRectangle(cornerRadius: 1)
                                .fill(EnglishPalette.logoBrown(for: colorScheme))
                                .frame(width: 18, height: 2.5)
                        }
                    }

                VStack(alignment: .leading, spacing: 4) {
                    Text("English 备考档案")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(EnglishPalette.ink)
                    Text("在学：\(dataStore.activeBook.title)")
                        .font(.caption)
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        .lineLimit(1)
                }

                Spacer()

                Menu {
                    ForEach(StudyGoalTarget.allCases) { item in
                        Button(item.rawValue) {
                            dataStore.updatePreferences(targetGoal: item)
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(dataStore.targetGoal.rawValue)
                            .font(.caption.weight(.semibold))
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.caption2)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(EnglishPalette.subtleFill(for: colorScheme))
                    .foregroundStyle(EnglishPalette.ink)
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("今日学习完成度")
                        .font(.caption)
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                    Spacer()
                    Text("\(todayDone) / \(goal)")
                        .font(.caption.monospacedDigit().weight(.bold))
                        .foregroundStyle(EnglishPalette.ink)
                }

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(EnglishPalette.subtleFill(for: colorScheme))
                        Capsule()
                            .fill(EnglishPalette.logoBrown(for: colorScheme))
                            .frame(width: max(todayDone > 0 ? 6 : 0, geo.size.width * ratio))
                    }
                }
                .frame(height: 5)
            }
        }
        .padding(16)
        .englishFlatCard(cornerRadius: 16)
    }

    // MARK: - v1.4.0 Mock Score Trend Polyline Chart & Per-Question-Type Accuracy Analytics (with Strict-Mock vs All Filter)
    private var mockTrendAndAccuracyAnalyticsCard: some View {
        let scope = dataStore.analyticsAttemptScope
        let filteredAttempts = dataStore.attempts.filter {
            $0.totalCount > 0 && (scope == .allAttempts || $0.practiceKind == .strictTimedMock)
        }
        let recentChronological = Array(filteredAttempts.prefix(12).reversed())
        let typeStats = Array(
            library.wrongQuestionTypeStats(dataStore: dataStore, scope: scope)
                .sorted { $0.accuracyPercentage < $1.accuracyPercentage }
                .prefix(6)
        )
        let accent = EnglishPalette.logoBrown(for: colorScheme)

        return VStack(alignment: .leading, spacing: 13) {
            HStack(spacing: 8) {
                Text("正确率走势与分题型诊断")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(EnglishPalette.ink)
                Spacer()
                HStack(spacing: 3) {
                    ForEach(AnalyticsAttemptScope.allCases) { item in
                        let active = (scope == item)
                        Button {
                            withAnimation(EnglishMotion.snappy) {
                                dataStore.analyticsAttemptScope = item
                            }
                        } label: {
                            Text(item.rawValue)
                                .font(.system(size: 10.5, weight: active ? .bold : .medium))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3.5)
                                .background(active ? EnglishPalette.ink : Color.clear)
                                .foregroundStyle(active ? EnglishPalette.invertedInk(for: colorScheme) : EnglishPalette.mutedInk(for: colorScheme))
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(2.5)
                .englishInnerSurface(cornerRadius: EnglishRadius.lg)
            }

            if recentChronological.count >= 2 {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        EnglishPlainMetaText(text: "近 \(recentChronological.count) 次交卷正确率曲线")
                        Spacer()
                        if let latest = recentChronological.last {
                            let pct = Int((Double(latest.correctCount) / Double(max(1, latest.totalCount)) * 100.0).rounded())
                            EnglishPlainMetaText(text: "最近一次 \(pct)%", highlight: true)
                        }
                    }

                    Canvas { ctx, size in
                        let w = size.width
                        let h = size.height
                        let padX: CGFloat = 12
                        let padY: CGFloat = 10
                        let plotW = max(1, w - padX * 2)
                        let plotH = max(1, h - padY * 2)

                        for guide in [0.25, 0.5, 0.75, 1.0] {
                            let gy = padY + plotH * CGFloat(1.0 - guide)
                            var gPath = Path()
                            gPath.move(to: CGPoint(x: padX, y: gy))
                            gPath.addLine(to: CGPoint(x: w - padX, y: gy))
                            ctx.stroke(gPath, with: .color(EnglishPalette.border(for: colorScheme)), style: StrokeStyle(lineWidth: 0.5, dash: [3, 3]))
                        }

                        let pts: [CGPoint] = recentChronological.enumerated().map { idx, att in
                            let ratio = min(1.0, max(0.0, Double(att.correctCount) / Double(max(1, att.totalCount))))
                            let x = padX + plotW * CGFloat(idx) / CGFloat(max(1, recentChronological.count - 1))
                            let y = padY + plotH * CGFloat(1.0 - ratio)
                            return CGPoint(x: x, y: y)
                        }

                        if pts.count >= 2 {
                            var line = Path()
                            line.move(to: pts[0])
                            for pt in pts.dropFirst() {
                                line.addLine(to: pt)
                            }
                            ctx.stroke(line, with: .color(accent), style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                        }

                        for (idx, pt) in pts.enumerated() {
                            let isLast = (idx == pts.count - 1)
                            let r: CGFloat = isLast ? 4.2 : 3.0
                            let rect = CGRect(x: pt.x - r, y: pt.y - r, width: r * 2, height: r * 2)
                            ctx.fill(Path(ellipseIn: rect), with: .color(isLast ? accent : EnglishPalette.ink))
                        }
                    }
                    .frame(height: 88)
                    .englishInnerSurface(cornerRadius: EnglishRadius.sm)
                }
            } else {
                Text(scope == .strictOnly ? "暂无满 2 次严格闭卷模考记录（可切换右上角「全部练习」查看全量轨迹）。" : "完成 2 次及以上真题或全真模考交卷后，此处将自动绘制个人正确率与分数段进化折线图。")
                    .font(.caption)
                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
            }

            if !typeStats.isEmpty {
                Divider()
                VStack(alignment: .leading, spacing: 8) {
                    EnglishPlainMetaText(text: "各题型正确率短板透视（按薄弱度排序）")

                    ForEach(typeStats) { item in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("\(item.subjectTitle) · \(item.typeTitle)")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(EnglishPalette.ink)
                                Spacer()
                                EnglishPlainMetaText(
                                    text: "\(item.correctCount)/\(item.attemptedCount) (\(item.accuracyPercentage)%)",
                                    highlight: item.accuracyPercentage < 70
                                )
                            }
                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(EnglishPalette.subtleFill(for: colorScheme))
                                    Capsule()
                                        .fill(item.accuracyPercentage < 70 ? accent : EnglishPalette.ink.opacity(0.82))
                                        .frame(width: max(4, geo.size.width * CGFloat(item.accuracyPercentage) / 100.0))
                                }
                            }
                            .frame(height: 5)
                        }
                    }
                }
            }
        }
        .padding(16)
        .englishFlatCard(cornerRadius: EnglishRadius.lg)
    }

    private var kpiGrid: some View {
        let totalCorrect = dataStore.attempts.reduce(0) { $0 + $1.correctCount }
        let totalQuestions = dataStore.attempts.reduce(0) { $0 + $1.totalCount }
        let accuracyText = totalQuestions > 0
            ? "\(Int((Double(totalCorrect) / Double(totalQuestions) * 100).rounded()))%"
            : "--"
        let drillStats = library.grammarDrillStats(records: dataStore.grammarQuizRecords)

        return LazyVGrid(
            columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)],
            spacing: 10
        ) {
            kpiTile(title: "累计打卡天数", value: "\(dataStore.activeStudyDaysCount) 天", icon: "calendar")
            kpiTile(title: "已牢记词汇短语", value: "\(dataStore.masteredWordsCount) 项", icon: "character.book.closed")
            kpiTile(title: "真题累计正确率", value: accuracyText, icon: "scope")
            kpiTile(title: "语法模拟题已练", value: "\(drillStats.answered)/\(drillStats.total)", icon: "text.book.closed")
        }
    }

    private func kpiTile(title: String, value: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: icon)
                .font(.caption.weight(.semibold))
                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
            Text(value)
                .font(.title3.monospacedDigit().weight(.bold))
                .foregroundStyle(EnglishPalette.ink)
            Text(title)
                .font(.caption)
                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .englishFlatCard(cornerRadius: 14)
    }

    private var heatmapCard: some View {
        let days = recent84DayKeys()

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("近 12 周学习热力矩阵")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(EnglishPalette.ink)
                Spacer()
                Text("峰值以棕色点亮")
                    .font(.caption2)
                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
            }

            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 14),
                spacing: 4
            ) {
                ForEach(days, id: \.self) { key in
                    let count = dataStore.dailyActivityCounts[key] ?? 0
                    RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                        .fill(heatColor(for: count))
                        .frame(height: 13)
                }
            }
        }
        .padding(16)
        .englishFlatCard(cornerRadius: 16)
    }

    private func heatColor(for count: Int) -> Color {
        if count <= 0 { return EnglishPalette.subtleFill(for: colorScheme) }
        if count < 8 { return EnglishPalette.ink.opacity(0.22) }
        if count < 20 { return EnglishPalette.ink.opacity(0.50) }
        if count < 35 { return EnglishPalette.ink.opacity(0.82) }
        return EnglishPalette.logoBrown(for: colorScheme)
    }

    private func recent84DayKeys() -> [String] {
        let cal = Calendar.current
        let today = Date()
        return (0..<84).reversed().compactMap { offset in
            guard let date = cal.date(byAdding: .day, value: -offset, to: today) else { return nil }
            return EnglishDataStore.dayKey(for: date)
        }
    }

    private var englishTypographyCard: some View {
        let activeStyle = dataStore.englishFontStyle
        let activeScale = dataStore.englishFontSizeScale

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                EnglishSettingIconBadge(symbol: "textformat", useLogoBrown: true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("英语文字样式与字号选择")
                        .font(.system(size: 15.5, weight: .bold))
                        .foregroundStyle(EnglishPalette.ink)
                    Text("全局同步应用于真题精读、题干选项、单词卡片与语法例句")
                        .font(.system(size: 12))
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                }
                Spacer()
            }

            // Live Exam Sentence Typography Preview Box
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text("实时排版预览 · \(activeStyle.displayName) (\(activeScale.pointPreview))")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                    Spacer()
                    Text(activeStyle.shortTag)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                }
                Text("In 2016, the British professional tennis player Andy Murray was ranked as the world's number one.")
                    .font(activeStyle.font(size: 16.0 + activeScale.delta, weight: .regular))
                    .lineSpacing(4)
                    .foregroundStyle(EnglishPalette.ink)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(EnglishPalette.subtleFill(for: colorScheme))
            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))

            // 4-Step Font Size Scale
            HStack(spacing: 6) {
                ForEach(EnglishFontSizeScale.allCases) { scale in
                    let isSel = activeScale == scale
                    Button {
                        EnglishHaptics.lightImpact()
                        withAnimation(.easeOut(duration: 0.15)) {
                            dataStore.updatePreferences(fontSizeScale: scale)
                        }
                    } label: {
                        Text("\(scale.label) \(scale.pointPreview)")
                            .font(.system(size: 12, weight: isSel ? .bold : .medium))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 7)
                            .background(isSel ? EnglishPalette.ink : EnglishPalette.subtleFill(for: colorScheme))
                            .foregroundStyle(isSel ? EnglishPalette.invertedInk(for: colorScheme) : EnglishPalette.ink)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }

            // 2-Column 8-Typeface Grid
            LazyVGrid(
                columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)],
                spacing: 8
            ) {
                ForEach(EnglishFontStyle.allCases) { style in
                    let isSel = activeStyle == style
                    Button {
                        EnglishHaptics.lightImpact()
                        withAnimation(.easeOut(duration: 0.15)) {
                            dataStore.updatePreferences(fontStyle: style)
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text(style.displayName)
                                    .font(style.font(size: 14.5, weight: .bold))
                                    .lineLimit(1)
                                Spacer(minLength: 2)
                                if isSel {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.system(size: 12.5, weight: .bold))
                                }
                            }
                            Text(style.shortTag)
                                .font(.system(size: 11, weight: .medium))
                                .opacity(0.76)
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 9)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(isSel ? EnglishPalette.ink : EnglishPalette.subtleFill(for: colorScheme))
                        .foregroundStyle(isSel ? EnglishPalette.invertedInk(for: colorScheme) : EnglishPalette.ink)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(16)
        .englishFlatCard(cornerRadius: 16)
    }

    private var recentAttemptsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("最近真题交卷记录")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(EnglishPalette.ink)
                Spacer()
                Text("共 \(dataStore.attempts.count) 次")
                    .font(.caption)
                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
            }

            if dataStore.attempts.isEmpty {
                Text("尚未提交过真题。前往“题库”选择任意单篇即可开启同屏阅读刷题。")
                    .font(.caption)
                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                    .padding(.vertical, 6)
            } else {
                ForEach(Array(dataStore.attempts.prefix(5).enumerated()), id: \.element.id) { idx, record in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(record.documentTitle)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(EnglishPalette.ink)
                                .lineLimit(1)
                            Text("\(record.sourceRaw) · \(record.practiceKind.displayLabel) · 用时 \(record.elapsedSeconds / 60)m \(record.elapsedSeconds % 60)s")
                                .font(.caption2)
                                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                        }
                        Spacer()
                        Text("\(record.correctCount)/\(record.totalCount)")
                            .font(.subheadline.monospacedDigit().weight(.bold))
                            .foregroundStyle(EnglishPalette.logoBrown(for: colorScheme))
                    }
                    if idx < min(5, dataStore.attempts.count) - 1 {
                        Divider()
                    }
                }
            }
        }
        .padding(16)
        .englishFlatCard(cornerRadius: 16)
    }

    private var preferencesGroupCard: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack(spacing: 10) {
                EnglishSettingIconBadge(symbol: "circle.lefthalf.filled")
                Text("界面外观")
                    .font(.subheadline)
                    .foregroundStyle(EnglishPalette.ink)
                Spacer()
                Picker(
                    "外观",
                    selection: Binding(
                        get: { dataStore.appearance },
                        set: { dataStore.updatePreferences(appearance: $0) }
                    )
                ) {
                    ForEach(AppearancePreference.allCases) { item in
                        Text(item.rawValue).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 205)
            }

            Divider()

            HStack(spacing: 10) {
                EnglishSettingIconBadge(symbol: "speaker.wave.2.fill", useLogoBrown: true)
                Text("离线单词发音")
                    .font(.subheadline)
                    .foregroundStyle(EnglishPalette.ink)
                Spacer()
                Picker(
                    "口音",
                    selection: Binding(
                        get: { dataStore.pronunciationAccent },
                        set: {
                            dataStore.updatePreferences(accent: $0)
                            SpeechService.shared.speak("simultaneous", accent: $0)
                        }
                    )
                ) {
                    ForEach(PronunciationAccent.allCases) { acc in
                        Text(acc.rawValue).tag(acc)
                    }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 165)
            }

            Divider()

            HStack(spacing: 10) {
                EnglishSettingIconBadge(symbol: "target", useLogoBrown: true)
                Text("每日新学词目标")
                    .font(.subheadline)
                    .foregroundStyle(EnglishPalette.ink)
                Spacer()
                Stepper(
                    "\(dataStore.dailyWordGoal)",
                    value: Binding(
                        get: { dataStore.dailyWordGoal },
                        set: { dataStore.updatePreferences(dailyGoal: $0) }
                    ),
                    in: 10...200,
                    step: 10
                )
                .font(.subheadline.monospacedDigit().weight(.semibold))
            }



            Divider()

            Button(role: .destructive) {
                library.showingResetConfirmation = true
            } label: {
                HStack(spacing: 10) {
                    EnglishSettingIconBadge(symbol: "arrow.counterclockwise")
                    Text("重置个人学习进度")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.red)
                    Spacer()
                }
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .englishFlatCard(cornerRadius: 16)
    }
}
