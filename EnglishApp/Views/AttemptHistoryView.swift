import SwiftUI

struct AttemptHistoryView: View {
    @Environment(EnglishDataStore.self) private var dataStore

    var body: some View {
        let records = dataStore.attempts

        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("历次模考与刷题档案")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(EnglishPalette.ink)
                    .padding(.bottom, 4)

                if records.isEmpty {
                    ContentUnavailableView(
                        "尚无刷题记录",
                        systemImage: "clock.arrow.circlepath",
                        description: Text("完成任一篇真题并点击“交卷进入复盘”，得分与耗时会自动归档至此。")
                    )
                    .padding(.top, 40)
                } else {
                    ForEach(records) { rec in
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 8) {
                                    Text(rec.sourceRaw)
                                        .font(.caption2.weight(.bold))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(EnglishPalette.accent.opacity(0.15))
                                        .foregroundStyle(EnglishPalette.accent)
                                        .clipShape(RoundedRectangle(cornerRadius: 4))
                                    Text(rec.completedAt.formatted(date: .abbreviated, time: .shortened))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Text(rec.documentTitle)
                                    .font(.headline)
                                    .foregroundStyle(EnglishPalette.ink)
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 3) {
                                Text("\(rec.correctCount) / \(rec.totalCount)")
                                    .font(.title3.monospacedDigit().weight(.bold))
                                    .foregroundStyle(EnglishPalette.accent)
                                Text(String(format: "耗时 %02d:%02d", rec.elapsedSeconds / 60, rec.elapsedSeconds % 60))
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(16)
                        .englishFlatCard(cornerRadius: 12)
                    }
                }
            }
            .frame(maxWidth: 820)
            .padding(28)
            .frame(maxWidth: .infinity)
        }
        .background(EnglishPalette.canvas)
    }
}
