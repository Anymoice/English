import SwiftUI

struct ProfileTabView: View {
    @Environment(LibraryStore.self) private var library
    @Environment(EnglishDataStore.self) private var dataStore
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        @Bindable var bindableLibrary = library

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    studyPassCard

                    kpiGrid

                    heatmapCard

                    recentAttemptsCard

                    preferencesGroupCard
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 28)
            }
            .background(EnglishPalette.canvas)
            .navigationTitle("我的")
            .alert("确定重置全部学习记录？", isPresented: $bindableLibrary.showingResetConfirmation) {
                Button("取消", role: .cancel) {}
                Button("确认重置", role: .destructive) {
                    dataStore.resetLearningProgress()
                }
            } message: {
                Text("将清空刷题档案、语法掌握记录与自收生词，内置 8 本阶段词书与 12 套历年真题保持完好。")
            }
        }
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
                    Text("在背：\(dataStore.activeBook.title)")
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

    private var kpiGrid: some View {
        let totalCorrect = dataStore.attempts.reduce(0) { $0 + $1.correctCount }
        let totalQuestions = dataStore.attempts.reduce(0) { $0 + $1.totalCount }
        let accuracyText = totalQuestions > 0
            ? "\(Int((Double(totalCorrect) / Double(totalQuestions) * 100).rounded()))%"
            : "--"

        return LazyVGrid(
            columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)],
            spacing: 10
        ) {
            kpiTile(title: "累计活跃天数", value: "\(dataStore.activeStudyDaysCount) 天", icon: "calendar")
            kpiTile(title: "已掌握核心词", value: "\(dataStore.masteredWordsCount) 词", icon: "character.book.closed")
            kpiTile(title: "真题模考正确率", value: accuracyText, icon: "scope")
            kpiTile(title: "语法百科已掌握", value: "\(dataStore.masteredGrammarTopicIds.count)/\(library.allGrammarTopicsCount)", icon: "text.book.closed")
        }
    }

    private func kpiTile(title: String, value: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: icon)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                Spacer()
            }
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
                Text("尚未提交过真题试卷。前往“题库”按年份序列选择任意一套即可开始计时练习。")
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
                            Text("\(record.sourceRaw) · 用时 \(record.elapsedSeconds / 60)m \(record.elapsedSeconds % 60)s")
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
                EnglishSettingIconBadge(symbol: "target", useLogoBrown: true)
                Text("每日背词与练习目标")
                    .font(.subheadline)
                    .foregroundStyle(EnglishPalette.ink)
                Spacer()
                Stepper(
                    "\(dataStore.dailyWordGoal)",
                    value: Binding(
                        get: { dataStore.dailyWordGoal },
                        set: { dataStore.updatePreferences(dailyGoal: $0) }
                    ),
                    in: 10...150,
                    step: 10
                )
                .font(.subheadline.monospacedDigit().weight(.semibold))
            }

            Divider()

            HStack(spacing: 10) {
                EnglishSettingIconBadge(symbol: "textformat")
                Toggle(
                    "真题原文启用衬线学术排版",
                    isOn: Binding(
                        get: { dataStore.preferSerifPassageFont },
                        set: { dataStore.updatePreferences(preferSerif: $0) }
                    )
                )
                .font(.subheadline)
                .tint(EnglishPalette.logoBrown(for: colorScheme))
            }

            Divider()

            HStack(spacing: 10) {
                EnglishSettingIconBadge(symbol: "info.circle")
                Text("版本信息")
                    .font(.subheadline)
                    .foregroundStyle(EnglishPalette.ink)
                Spacer()
                Text("English v0.3.0 · 黑白灰书卷版")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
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
