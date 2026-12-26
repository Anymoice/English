import WidgetKit
import SwiftUI
import AppIntents

// Pure Monochrome + Terracotta Micro-Accent Interactive & Lock-Screen Widget (v1.5.0 — Strictly Zero Swift Macros!)

struct WidgetWordPoolItem: Codable, Hashable, Sendable {
    let lemma: String
    let phonetic: String
    let definition: String
    let clozeSentence: String
    let sourceBadge: String
}

struct EnglishWidgetPayload: Codable, Sendable {
    let updatedAt: Date
    let targetGoalTitle: String
    let daysUntilExam: Int?
    let todayActivity: Int
    let dailyGoal: Int
    let activeDays: Int
    let featuredLemma: String
    let featuredPhonetic: String
    let featuredDefinition: String
    let featuredClozeSentence: String
    let featuredSourceBadge: String
    let recent28Heatmap: [Int]
    var featuredPool: [WidgetWordPoolItem]? = nil

    static var placeholder: EnglishWidgetPayload {
        EnglishWidgetPayload(
            updatedAt: .now,
            targetGoalTitle: "专八 / 雅思 7.5+",
            daysUntilExam: 45,
            todayActivity: 24,
            dailyGoal: 30,
            activeDays: 18,
            featuredLemma: "resilience",
            featuredPhonetic: "/rɪˈzɪliəns/",
            featuredDefinition: "n. 韧性；恢复力；适应逆境的能力",
            featuredClozeSentence: "Psychological ______ enables individuals to adapt constructively to academic challenges.",
            featuredSourceBadge: "剑雅与专八考研高频核心词",
            recent28Heatmap: [3, 12, 25, 0, 18, 32, 40, 10, 22, 35, 16, 28, 30, 42, 8, 19, 27, 36, 15, 24, 38, 11, 29, 33, 21, 37, 26, 24],
            featuredPool: [
                WidgetWordPoolItem(
                    lemma: "resilience",
                    phonetic: "/rɪˈzɪliəns/",
                    definition: "n. 韧性；恢复力；适应逆境的能力",
                    clozeSentence: "Psychological ______ enables individuals to adapt constructively to academic challenges.",
                    sourceBadge: "剑雅与专八考研高频核心词"
                ),
                WidgetWordPoolItem(
                    lemma: "ameliorate",
                    phonetic: "/əˈmiːliəreɪt/",
                    definition: "v. 改善；减轻；使好转",
                    clozeSentence: "Targeted urban policies were enacted to ______ housing shortages.",
                    sourceBadge: "英语专业八级（TEM-8）核心词"
                )
            ]
        )
    }
}

enum EnglishWidgetSharedStore {
    static let suiteName = "group.com.anymoice.english"
    static let payloadKey = "English.widgetPayload.v1"
    static let poolIndexKey = "English.widgetPoolIndex.v1"
    static let masteredKey = "English.widgetMasteredLemmas.v1"

    static func defaults() -> UserDefaults {
        UserDefaults(suiteName: suiteName) ?? .standard
    }

    static func loadPayload() -> EnglishWidgetPayload {
        if let groupData = UserDefaults(suiteName: suiteName)?.data(forKey: payloadKey),
           let decoded = try? JSONDecoder().decode(EnglishWidgetPayload.self, from: groupData) {
            return decoded
        }
        if let stdData = UserDefaults.standard.data(forKey: payloadKey),
           let decoded = try? JSONDecoder().decode(EnglishWidgetPayload.self, from: stdData) {
            return decoded
        }
        return .placeholder
    }

    static func activeCard(from payload: EnglishWidgetPayload) -> WidgetWordPoolItem {
        let d = defaults()
        let mastered = Set((d.stringArray(forKey: masteredKey) ?? []).map { $0.lowercased() })
        let rawPool = payload.featuredPool ?? []
        let filtered = rawPool.filter { !mastered.contains($0.lemma.lowercased()) }
        let activePool = filtered.isEmpty ? rawPool : filtered
        if !activePool.isEmpty {
            let idx = max(0, d.integer(forKey: poolIndexKey)) % activePool.count
            return activePool[idx]
        }
        return WidgetWordPoolItem(
            lemma: payload.featuredLemma,
            phonetic: payload.featuredPhonetic,
            definition: payload.featuredDefinition,
            clozeSentence: payload.featuredClozeSentence,
            sourceBadge: payload.featuredSourceBadge
        )
    }

    static func advanceWord() {
        let d = defaults()
        let next = max(0, d.integer(forKey: poolIndexKey)) + 1
        d.set(next, forKey: poolIndexKey)
    }

    static func markCurrentWordMastered() {
        let payload = loadPayload()
        let card = activeCard(from: payload)
        let d = defaults()
        var list = d.stringArray(forKey: masteredKey) ?? []
        let low = card.lemma.lowercased()
        if !list.contains(low) {
            list.append(low)
            d.set(list, forKey: masteredKey)
        }
        d.set(max(0, d.integer(forKey: poolIndexKey)) + 1, forKey: poolIndexKey)
    }
}

// MARK: - Zero-Macro Interactive Widget AppIntents (Parameterless Pure Intents!)

struct NextWidgetWordIntent: AppIntent {
    static var title: LocalizedStringResource = "换一词"
    static var description = IntentDescription("在小组件中切换到下一个待背生词。")

    init() {}

    func perform() async throws -> some IntentResult {
        EnglishWidgetSharedStore.advanceWord()
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

struct MarkWidgetWordMasteredIntent: AppIntent {
    static var title: LocalizedStringResource = "标熟当前词"
    static var description = IntentDescription("将当前小组件展示的单词标记为已牢记并切换下一词。")

    init() {}

    func perform() async throws -> some IntentResult {
        EnglishWidgetSharedStore.markCurrentWordMastered()
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

struct EnglishWidgetEntry: TimelineEntry {
    let date: Date
    let payload: EnglishWidgetPayload
    let activeCard: WidgetWordPoolItem
}

struct EnglishWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> EnglishWidgetEntry {
        let p = EnglishWidgetPayload.placeholder
        return EnglishWidgetEntry(date: .now, payload: p, activeCard: EnglishWidgetSharedStore.activeCard(from: p))
    }

    func getSnapshot(in context: Context, completion: @escaping (EnglishWidgetEntry) -> Void) {
        let p = EnglishWidgetSharedStore.loadPayload()
        completion(EnglishWidgetEntry(date: .now, payload: p, activeCard: EnglishWidgetSharedStore.activeCard(from: p)))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<EnglishWidgetEntry>) -> Void) {
        let p = EnglishWidgetSharedStore.loadPayload()
        let entry = EnglishWidgetEntry(date: .now, payload: p, activeCard: EnglishWidgetSharedStore.activeCard(from: p))
        let nextRefresh = Calendar.current.date(byAdding: .minute, value: 30, to: .now) ?? .now.addingTimeInterval(1800)
        completion(Timeline(entries: [entry], policy: .after(nextRefresh)))
    }
}

struct EnglishWidgetView: View {
    let entry: EnglishWidgetEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var scheme

    private var brownAccent: Color {
        scheme == .dark
            ? Color(red: 0.80, green: 0.49, blue: 0.38)
            : Color(red: 0.659, green: 0.365, blue: 0.259)
    }

    private var mutedInk: Color {
        scheme == .dark ? Color(white: 0.62) : Color(white: 0.44)
    }

    private var cellFill: Color {
        scheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.05)
    }

    var body: some View {
        let p = entry.payload
        let card = entry.activeCard

        switch family {
        case .accessoryCircular:
            let ratio = min(1.0, Double(p.todayActivity) / Double(max(1, p.dailyGoal)))
            Gauge(value: ratio) {
                Text("EN")
                    .font(.system(size: 9, weight: .bold, design: .serif))
            } currentValueLabel: {
                Text("\(p.todayActivity)")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
            }
            .gaugeStyle(.accessoryCircular)
            .containerBackground(for: .widget) { Color.clear }

        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(card.lemma)
                        .font(.system(size: 14.5, weight: .bold, design: .serif))
                        .lineLimit(1)
                    Spacer()
                    Text(p.daysUntilExam.map { "\($0)d" } ?? "\(p.activeDays)d")
                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
                Text(card.definition)
                    .font(.system(size: 11.5, weight: .medium))
                    .lineLimit(1)
                Text("今日 \(p.todayActivity)/\(max(1, p.dailyGoal)) · 打卡 \(p.activeDays) 天")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .containerBackground(for: .widget) { Color.clear }

        case .systemSmall:
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 4) {
                    Circle()
                        .fill(brownAccent)
                        .frame(width: 6, height: 6)
                    Text(p.daysUntilExam.map { "距考 \($0)d" } ?? p.targetGoalTitle)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(brownAccent)
                        .lineLimit(1)
                    Spacer()
                    Text("\(p.activeDays)d")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(mutedInk)
                }

                Spacer(minLength: 1)

                Link(destination: URL(string: "english://vocab/today")!) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(card.lemma)
                            .font(.system(size: 18.5, weight: .bold, design: .serif))
                            .foregroundStyle(Color.primary)
                            .lineLimit(1)

                        Text(card.definition)
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(mutedInk)
                            .lineLimit(2)
                    }
                }

                Spacer(minLength: 2)

                HStack(spacing: 6) {
                    Button(intent: NextWidgetWordIntent()) {
                        Text("换一词")
                            .font(.system(size: 10, weight: .bold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(cellFill)
                            .foregroundStyle(Color.primary)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)

                    Button(intent: MarkWidgetWordMasteredIntent()) {
                        Text("✓ 标熟")
                            .font(.system(size: 10, weight: .bold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(brownAccent.opacity(0.15))
                            .foregroundStyle(brownAccent)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)

                    Spacer(minLength: 0)
                }
            }
            .containerBackground(for: .widget) {
                scheme == .dark ? Color(white: 0.08) : Color.white
            }

        default:
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 5) {
                        Text(card.sourceBadge)
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(brownAccent)
                            .lineLimit(1)
                        if let left = p.daysUntilExam {
                            Text("· \(left)天")
                                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                .foregroundStyle(mutedInk)
                        }
                    }

                    Link(destination: URL(string: "english://vocab/today")!) {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Text(card.lemma)
                                    .font(.system(size: 19.5, weight: .bold, design: .serif))
                                    .foregroundStyle(Color.primary)
                                    .lineLimit(1)
                                if !card.phonetic.isEmpty {
                                    Text(card.phonetic)
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(mutedInk)
                                        .lineLimit(1)
                                }
                            }

                            Text(card.definition)
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(Color.primary)
                                .lineLimit(1)

                            Text(card.clozeSentence)
                                .font(.system(size: 11, design: .serif))
                                .foregroundStyle(mutedInk)
                                .lineLimit(1)
                        }
                    }

                    Spacer(minLength: 0)

                    HStack(spacing: 7) {
                        Button(intent: NextWidgetWordIntent()) {
                            Text("↻ 换一词")
                                .font(.system(size: 10.5, weight: .bold))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(cellFill)
                                .foregroundStyle(Color.primary)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)

                        Button(intent: MarkWidgetWordMasteredIntent()) {
                            Text("✓ 标熟切换")
                                .font(.system(size: 10.5, weight: .bold))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(brownAccent.opacity(0.15))
                                .foregroundStyle(brownAccent)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .trailing, spacing: 6) {
                    Text("近 4 周热力")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(mutedInk)

                    LazyVGrid(
                        columns: Array(repeating: GridItem(.fixed(11), spacing: 3), count: 7),
                        spacing: 3
                    ) {
                        ForEach(Array(p.recent28Heatmap.suffix(28).enumerated()), id: \.offset) { _, val in
                            RoundedRectangle(cornerRadius: 2.2, style: .continuous)
                                .fill(heatColor(val))
                                .frame(width: 11, height: 11)
                        }
                    }

                    Text("打卡 \(p.activeDays)d · 今日 \(p.todayActivity)")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(Color.primary)
                }
            }
            .containerBackground(for: .widget) {
                scheme == .dark ? Color(white: 0.08) : Color.white
            }
        }
    }

    private func heatColor(_ count: Int) -> Color {
        if count <= 0 { return cellFill }
        if count < 10 { return Color.primary.opacity(0.22) }
        if count < 25 { return Color.primary.opacity(0.55) }
        return brownAccent
    }
}

@main
struct EnglishWidgetBundle: Widget {
    let kind: String = "EnglishStudyWidget"

    private var supportedWidgetFamilies: [WidgetFamily] {
        #if os(iOS)
        return [.systemSmall, .systemMedium, .accessoryRectangular, .accessoryCircular]
        #else
        return [.systemSmall, .systemMedium]
        #endif
    }

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: EnglishWidgetProvider()) { entry in
            EnglishWidgetView(entry: entry)
        }
        .configurationDisplayName("English 真题生词与热力")
        .description("支持桌面直接换词、标熟同步、锁屏倒计时及近 4 周极简刷题热力点阵。")
        .supportedFamilies(supportedWidgetFamilies)
    }
}
