import SwiftUI

/// 训练热力图：一列一周、一行一天，颜色越深当天练得越多。
/// 数据来自 store.sessions，缺的日子留空格，不补假数据。
struct TrainingHeatmap: View {
    /// dayKey(yyyy-MM-dd) → 当天总吨位
    var values: [String: Double]
    var weeks: Int = 18
    var cell: CGFloat = 12
    var emptyAction: (() -> Void)? = nil

    private var maxV: Double {
        max(values.values.max() ?? 1, 1)
    }

    /// 一天只算一次；weeks 也要进缓存键，空状态 8 周和有记录 18 周不能串
    private static var keyCache: (day: String, weeks: Int, cols: [[String]])?

    private var dayKeys: [[String]] {
        let stamp = DateFormatter.twDay.string(from: Date())
        if let c = Self.keyCache, c.day == stamp, c.weeks == weeks { return c.cols }
        let cols = buildKeys()
        Self.keyCache = (stamp, weeks, cols)
        return cols
    }

    private func buildKeys() -> [[String]] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        // 对齐到本周最后一天，让最后一列是"本周"
        var out: [[String]] = []
        let start = cal.date(byAdding: .day, value: -(weeks * 7 - 1), to: today) ?? today
        for w in 0..<weeks {
            var col: [String] = []
            for d in 0..<7 {
                let day = cal.date(byAdding: .day, value: w * 7 + d, to: start) ?? start
                col.append(DateFormatter.twDay.string(from: day))
            }
            out.append(col)
        }
        return out
    }

    private func tint(_ v: Double) -> Color {
        guard v > 0 else { return TWColor.ink3.opacity(0.13) }
        let p = min(v / maxV, 1)
        return TWColor.purple.opacity(0.18 + 0.72 * p)
    }

    /// 0 数据时不要铺 8 周 56 个空格：只留最近 7 天的一条，卡片能矮三分之一，
    /// 也不让「开始第一次训练」被一大片灰格推到屏幕外。
    private var emptyStrip: some View {
        let days = dayKeys.last ?? []
        return VStack(spacing: 5) {
            HStack(spacing: 6) {
                ForEach(days, id: \.self) { key in
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(TWColor.ink3.opacity(0.13))
                        .frame(width: 32, height: 32)
                        .overlay {
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .stroke(Color.black.opacity(0.035), lineWidth: 0.5)
                        }
                }
            }
            HStack(spacing: 6) {
                ForEach(days, id: \.self) { key in
                    Text(String(key.suffix(5)).replacingOccurrences(of: "-", with: "/"))
                        .font(.tw(7.5, .medium))
                        .foregroundStyle(TWColor.ink3)
                        .frame(width: 32)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .center)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "square.grid.3x3.fill")
                    .font(TWFont.caption.weight(.semibold))
                    .foregroundStyle(TWColor.purple)
                Text("训练热力")
                    .font(.tw(15.5, .bold))
                    .foregroundStyle(TWColor.ink)
                Spacer(minLength: 0)
                Text(values.isEmpty ? "最近 7 天 · 0 天" : "近 \(weeks) 周 · \(values.count) 天")
                    .font(.tw(10.5))
                    .foregroundStyle(TWColor.ink3)
            }

            if values.isEmpty {
                emptyStrip
            } else {
                HStack(alignment: .top, spacing: 4) {
                    ForEach(Array(dayKeys.enumerated()), id: \.offset) { col in
                        VStack(spacing: 4) {
                            ForEach(Array(col.element.enumerated()), id: \.offset) { row in
                                RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                                    .fill(tint(values[row.element] ?? 0))
                                    .frame(width: cell, height: cell)
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                                            .stroke(Color.black.opacity(0.035), lineWidth: 0.5)
                                    }
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .center)
            }

            HStack(spacing: 5) {
                Text("少").font(.tw(10)).foregroundStyle(TWColor.ink3)
                ForEach(0..<4, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(TWColor.purple.opacity(i == 0 ? 0.10 : 0.18 + 0.24 * Double(i)))
                        .frame(width: 9, height: 9)
                }
                Text("多").font(.tw(10)).foregroundStyle(TWColor.ink3)
                Spacer(minLength: 0)
                if values.isEmpty {
                    Text("练一次就点亮第一格")
                        .font(.tw(10))
                        .foregroundStyle(TWColor.ink3)
                }
            }

            if values.isEmpty, let emptyAction {
                Button {
                    UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                    emptyAction()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "play.fill")
                            .font(.tw(9, .bold))
                        Text("开始第一次训练")
                            .font(TWFont.micro.weight(.bold))
                    }
                    .foregroundStyle(TWColor.purple)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 7)
                    .background { Capsule().fill(TWColor.purple.opacity(0.12)) }
                }
                .buttonStyle(.twQuiet)
            }
        }
        .padding(15)
        .twGlass(radius: 18)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(values.isEmpty ? "训练热力图，最近 7 天，0 天有记录" : "训练热力图，近 \(weeks) 周，\(values.count) 天有记录")
    }
}
