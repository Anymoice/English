import WidgetKit
import SwiftUI

// Pure Monochrome + Terracotta Micro-Accent Desktop & Home-Screen Widget (Zero Swift Macros!)

struct EnglishWidgetPayload: Codable {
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

    static var placeholder: EnglishWidgetPayload {
        EnglishWidgetPayload(
            updatedAt: .now,
            targetGoalTitle: "雅思冲刺 7.5+",
            daysUntilExam: 45,
            todayActivity: 24,
            dailyGoal: 30,
            activeDays: 18,
            featuredLemma: "resilience",
            featuredPhonetic: "/rɪˈzɪliəns/",
            featuredDefinition: "n. 韧性；恢复力；适应逆境的能力",
            featuredClozeSentence: "Psychological ______ enables individuals to adapt constructively to academic challenges.",
            featuredSourceBadge: "剑雅与考研高频核心词",
            recent28Heatmap: [3, 12, 25, 0, 18, 32, 40, 10, 22, 35, 16, 28, 30, 42, 8, 19, 27, 36, 15, 24, 38, 11, 29, 33, 21, 37, 26, 24]
        )
    }
}

struct EnglishWidgetEntry: TimelineEntry {
    let date: Date
    let payload: EnglishWidgetPayload
}

struct EnglishWidgetProvider: TimelineProvider {
    private static let suiteName = "group.com.anymoice.english"
    private static let payloadKey = "English.widgetPayload.v1"

    private func loadPayload() -> EnglishWidgetPayload {
        if let groupData = UserDefaults(suiteName: Self.suiteName)?.data(forKey: Self.payloadKey),
           let decoded = try? JSONDecoder().decode(EnglishWidgetPayload.self, from: groupData) {
            return decoded
        }
        if let stdData = UserDefaults.standard.data(forKey: Self.payloadKey),
           let decoded = try? JSONDecoder().decode(EnglishWidgetPayload.self, from: stdData) {
            return decoded
        }
        return .placeholder
    }

    func placeholder(in context: Context) -> EnglishWidgetEntry {
        EnglishWidgetEntry(date: .now, payload: .placeholder)
    }

    func getSnapshot(in context: Context, completion: @escaping (EnglishWidgetEntry) -> Void) {
        completion(EnglishWidgetEntry(date: .now, payload: loadPayload()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<EnglishWidgetEntry>) -> Void) {
        let entry = EnglishWidgetEntry(date: .now, payload: loadPayload())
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
        if family == .systemSmall {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 4) {
                    Circle()
                        .fill(brownAccent)
                        .frame(width: 6, height: 6)
                    Text(p.daysUntilExam.map { "距考试 \($0) 天" } ?? p.targetGoalTitle)
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(brownAccent)
                        .lineLimit(1)
                    Spacer()
                    Text("\(p.activeDays)d")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(mutedInk)
                }

                Spacer(minLength: 2)

                Text(p.featuredLemma)
                    .font(.system(size: 19, weight: .bold, design: .serif))
                    .foregroundStyle(Color.primary)
                    .lineLimit(1)

                Text(p.featuredDefinition)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(mutedInk)
                    .lineLimit(2)

                Spacer(minLength: 2)

                HStack {
                    Text("今日 \(p.todayActivity)/\(max(1, p.dailyGoal))")
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Color.primary)
                    Spacer()
                }
            }
            .containerBackground(for: .widget) {
                scheme == .dark ? Color(white: 0.08) : Color.white
            }
        } else {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 5) {
                        Text("真题原句生词")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(brownAccent)
                        if let left = p.daysUntilExam {
                            Text("· 倒计时 \(left) 天")
                                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                .foregroundStyle(mutedInk)
                        }
                    }

                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(p.featuredLemma)
                            .font(.system(size: 20, weight: .bold, design: .serif))
                            .foregroundStyle(Color.primary)
                        Text(p.featuredPhonetic)
                            .font(.system(size: 11))
                            .foregroundStyle(mutedInk)
                            .lineLimit(1)
                    }

                    Text(p.featuredDefinition)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.primary)
                        .lineLimit(1)

                    Text(p.featuredClozeSentence)
                        .font(.system(size: 11.5, design: .serif))
                        .foregroundStyle(mutedInk)
                        .lineLimit(2)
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

                    Text("打卡 \(p.activeDays) 天 · 今日 \(p.todayActivity)")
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

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: EnglishWidgetProvider()) { entry in
            EnglishWidgetView(entry: entry)
        }
        .configurationDisplayName("English 真题生词与热力")
        .description("展示真题原句生词、考试倒计时与近 4 周极简刷题热力点阵。")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
