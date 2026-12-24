import SwiftUI

struct ProfileTabView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(EnglishDataStore.self) private var dataStore
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        @Bindable var bindableStore = store

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    profileHeaderCard
                    kpiGridSection
                    activityHeatmapCard
                    recentAttemptsCard
                    preferencesCard
                }
                .padding(16)
                .frame(maxWidth: 860)
                .frame(maxWidth: .infinity)
            }
            .background(EnglishPalette.canvas)
            .navigationTitle("我的")
            .alert("确认重置学习进度？", isPresented: $bindableStore.showingResetConfirmation) {
                Button("取消", role: .cancel) {}
                Button("确认重置", role: .destructive) {
                    dataStore.resetLearningProgress()
                }
            } message: {
                Text("将清空刷题记录、自收真题生词与语法掌握标记（内置三大考纲词库与真题不受影响）。")
            }
        }
    }

    private var profileHeaderCard: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(EnglishPalette.accent.opacity(0.16))
                    .frame(width: 56, height: 56)
                Text("E")
                    .font(.system(size: 30, weight: .bold, design: .serif))
                    .foregroundStyle(EnglishPalette.accent)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("English 学习工作台")
                    .font(.headline)
                    .foregroundStyle(EnglishPalette.ink)
                Text("当前主攻目标：\(dataStore.targetGoal.rawValue) · 累计活跃 \(max(dataStore.activeStudyDaysCount, 1)) 天")
                    .font(.caption)
                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
            }

            Spacer()

            Menu {
                ForEach(StudyGoalTarget.allCases) { target in
                    Button(target.rawValue) {
                        dataStore.updatePreferences(targetGoal: target)
                    }
                }
            } label: {
                Text("切换目标")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 11)
                    .padding(.vertical, 7)
                    .englishFlatCard(cornerRadius: 8)
            }
        }
        .padding(16)
        .englishFlatCard(cornerRadius: 14)
    }

    private var kpiGridSection: some View {
        let accuracy: String = {
            let totalQ = dataStore.attempts.reduce(0) { $0 + $1.totalCount }
            let totalC = dataStore.attempts.reduce(0) { $0 + $1.correctCount }
            guard totalQ > 0 else { return "—" }
            return "\(Int((Double(totalC) / Double(totalQ)) * 100))%"
        }()

        return LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
            statTile(title: "总词库 / 已掌握", value: "\(dataStore.masteredWordsCount) / \(dataStore.vocabWords.count)", icon: "character.book.closed.fill")
            statTile(title: "真题交卷 / 平均正确率", value: "\(dataStore.attempts.count) 篇 · \(accuracy)", icon: "checkmark.seal.fill")
            statTile(title: "语法专题已掌握", value: "\(dataStore.masteredGrammarTopicIds.count) / \(store.allGrammarTopicsCount)", icon: "text.book.closed.fill")
            statTile(title: "今日完成学习动作", value: "\(dataStore.todayActivityCount) 次", icon: "flame.fill")
        }
    }

    private func statTile(title: String, value: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                EnglishRowIconBadge(systemName: icon)
                Spacer()
            }
            Text(value)
                .font(.headline.monospacedDigit())
                .foregroundStyle(EnglishPalette.ink)
            Text(title)
                .font(.caption)
                .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .englishFlatCard(cornerRadius: 12)
    }

    private var activityHeatmapCard: some View {
        let cal = Calendar.current
        let today = Date()
        let days: [Date] = (0..<84).reversed().compactMap { offset in
            cal.date(byAdding: .day, value: -offset, to: today)
        }

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("近 12 周学习热力矩阵")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(EnglishPalette.ink)
                Spacer()
                Text("背词、交卷与掌握语法自动点亮")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(0..<12, id: \.self) { week in
                        VStack(spacing: 4) {
                            ForEach(0..<7, id: \.self) { dow in
                                let idx = week * 7 + dow
                                let key = EnglishDataStore.dayKey(for: days[idx])
                                let count = dataStore.dailyActivityCounts[key] ?? 0
                                RoundedRectangle(cornerRadius: 3, style: .continuous)
                                    .fill(heatmapColor(for: count))
                                    .frame(width: 14, height: 14)
                            }
                        }
                    }
                }
                .padding(.vertical, 2)
            }
        }
        .padding(16)
        .englishFlatCard(cornerRadius: 13)
    }

    private func heatmapColor(for count: Int) -> Color {
        if count <= 0 {
            return EnglishPalette.border(for: colorScheme)
        } else if count < 5 {
            return EnglishPalette.accent.opacity(0.35)
        } else if count < 15 {
            return EnglishPalette.accent.opacity(0.68)
        } else {
            return EnglishPalette.accent
        }
    }

    private var recentAttemptsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("最近刷题档案")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(EnglishPalette.ink)
                Spacer()
                if !dataStore.attempts.isEmpty {
                    Text("共 \(dataStore.attempts.count) 次交卷")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if dataStore.attempts.isEmpty {
                Text("尚未提交模考记录。前往“题库”完成一篇四六级、考研或雅思阅读即可在此追踪正确率趋势。")
                    .font(.caption)
                    .foregroundStyle(EnglishPalette.mutedInk(for: colorScheme))
                    .padding(.vertical, 6)
            } else {
                ForEach(dataStore.attempts.prefix(5)) { rec in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(rec.documentTitle)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(EnglishPalette.ink)
                            Text("\(rec.sourceRaw) · \(rec.completedAt.formatted(date: .abbreviated, time: .shortened))")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("\(rec.correctCount) / \(rec.totalCount)")
                            .font(.subheadline.monospacedDigit().weight(.bold))
                            .foregroundStyle(EnglishPalette.accent)
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .padding(16)
        .englishFlatCard(cornerRadius: 13)
    }

    private var preferencesCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("偏好与数据管理")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(EnglishPalette.ink)

            HStack(spacing: 12) {
                EnglishRowIconBadge(systemName: "circle.lefthalf.filled")
                Text("深浅外观模式")
                    .font(.subheadline)
                    .foregroundStyle(EnglishPalette.ink)
                Spacer()
                Picker("外观", selection: Binding(
                    get: { dataStore.appearance },
                    set: { dataStore.updatePreferences(appearance: $0) }
                )) {
                    ForEach(AppearancePreference.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 210)
            }

            Divider()

            HStack(spacing: 12) {
                EnglishRowIconBadge(systemName: "target")
                Text("每日背词目标")
                    .font(.subheadline)
                    .foregroundStyle(EnglishPalette.ink)
                Spacer()
                Picker("目标", selection: Binding(
                    get: { dataStore.dailyWordGoal },
                    set: { dataStore.updatePreferences(dailyGoal: $0) }
                )) {
                    ForEach([20, 30, 50, 80], id: \.self) { val in
                        Text("\(val) 词").tag(val)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 210)
            }

            Divider()

            HStack(spacing: 12) {
                EnglishRowIconBadge(systemName: "textformat")
                Text("阅读原文默认经典衬线体")
                    .font(.subheadline)
                    .foregroundStyle(EnglishPalette.ink)
                Spacer()
                Toggle("", isOn: Binding(
                    get: { dataStore.preferSerifPassageFont },
                    set: { dataStore.updatePreferences(preferSerif: $0) }
                ))
                .labelsHidden()
                .tint(EnglishPalette.accent)
            }

            Divider()

            Button {
                store.showingResetConfirmation = true
            } label: {
                HStack(spacing: 12) {
                    EnglishRowIconBadge(systemName: "arrow.counterclockwise", tint: .red)
                    Text("清空个人练习记录并重置进度")
                        .font(.subheadline)
                        .foregroundStyle(.red)
                    Spacer()
                    Text("English v0.2.0")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .englishFlatCard(cornerRadius: 13)
    }
}
