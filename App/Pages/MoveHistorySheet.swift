import SwiftUI
import UIKit

/// 从动作进步榜点进来的单动作历史页：看这个动作的估算 1RM 曲线、最近成绩和累计容量。
struct MoveHistoryTarget: Identifiable, Equatable {
    let name: String
    var id: String { name }
}

struct MoveHistorySheet: View {
    let move: String
    @EnvironmentObject private var store: TWStore
    @Environment(\.dismiss) private var dismiss

    private struct Row: Identifiable {
        let id: UUID
        let date: String
        let weight: Double
        let reps: Int
        let sets: Int
        let tonnage: Double
        let e1rm: Double
    }

    private var code: String { store.moveCode(forName: move) }

    private var rows: [Row] {
        var out: [Row] = []
        for s in store.sessions {
            let recs = (s.records ?? []).filter { r in
                let rc = r.moveCode ?? store.moveCode(forName: r.move)
                return (r.move == move || rc == code)
                    && r.warmup != true && r.weight > 0 && r.reps > 0
            }
            guard !recs.isEmpty else { continue }
            let best = recs.max { a, b in
                a.weight != b.weight ? a.weight < b.weight : a.reps < b.reps
            } ?? recs[0]
            let volume = recs.reduce(0) { $0 + $1.weight * Double($1.reps) }
            // 单日 e1RM 取当天所有正式组里的最高值，不能只看重量最大的那组（轻重量高次数可能更高）。
            let bestE1RM = recs.map { $0.weight * (1 + Double($0.reps) / 30.0) }.max() ?? 0
            out.append(Row(id: s.id, date: s.date,
                           weight: best.weight, reps: best.reps,
                           sets: recs.count, tonnage: volume,
                           e1rm: bestE1RM))
        }
        return out.sorted { $0.date > $1.date }
    }

    private var points: [E1RMPoint] {
        store.e1rmPoints(move: move, limit: 60)
    }

    private var bestE1RM: Double {
        // 全部历史正式组的最高 e1RM；曲线只展示最近 60 天，不能拿曲线最大值代替全历史最好成绩。
        rows.map(\.e1rm).max() ?? 0
    }

    private var totalTonnage: Double {
        rows.reduce(0) { $0 + $1.tonnage }
    }

    private var totalSets: Int {
        rows.reduce(0) { $0 + $1.sets }
    }

    private var prEvents: [TWPRTimelineEvent] {
        store.prTimeline(move: move)
    }

    var body: some View {
        ZStack {
            AuroraBG()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    Capsule()
                        .fill(TWColor.ink3.opacity(0.35))
                        .frame(width: 34, height: 4)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 8)

                    HStack(alignment: .top, spacing: 10) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("动作历史")
                                .font(.tw(11.5, .bold))
                                .foregroundStyle(TWColor.purple)
                            Text(move)
                                .font(.tw(25, .heavy))
                                .foregroundStyle(TWColor.ink)
                                .lineLimit(2)
                                .minimumScaleFactor(0.75)
                                .accessibilityIdentifier("moveHistoryTitle")
                            Text("只看这个动作 · 曲线按每日最佳组估算 1RM")
                                .font(.tw(11))
                                .foregroundStyle(TWColor.ink3)
                                .lineLimit(2)
                        }
                        Spacer(minLength: 8)
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.tw(13, .bold))
                                .foregroundStyle(TWColor.ink3)
                                .frame(width: 34, height: 34)
                                .background { Circle().fill(TWColor.glass(0.5)) }
                        }
                        .buttonStyle(.twQuiet)
                        .accessibilityLabel("关闭动作历史")
                        .accessibilityIdentifier("moveHistoryClose")
                    }

                    if rows.isEmpty {
                        emptyCard
                    } else {
                        summaryCard
                        prTimelineCard
                        StrengthCurveCard(points: points)
                            .accessibilityElement(children: .contain)
                            .accessibilityIdentifier("moveHistoryCurve")
                        recentCard
                    }

                    Text("只统计有逐组明细的正式组；热身组不计入容量和 1RM。")
                        .font(TWFont.micro)
                        .foregroundStyle(TWColor.ink3)
                        .padding(.bottom, 24)
                }
                .padding(.horizontal, 18)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("moveHistorySheet")
    }

    private var emptyCard: some View {
        VStack(spacing: 8) {
            Image(systemName: "chart.line.uptrend.xyaxis")
                .font(.tw(24, .bold))
                .foregroundStyle(TWColor.ink3)
            Text("还没有逐组记录")
                .font(.tw(14, .bold))
                .foregroundStyle(TWColor.ink)
            Text("下次训练记下这个动作的重量和次数，这里就会出现曲线和成绩。")
                .font(.tw(11.5))
                .foregroundStyle(TWColor.ink3)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 26)
        .padding(.horizontal, 16)
        .twGlass(radius: 18)
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 0) {
                metric("估算 1RM 最好", bestE1RM > 0 ? fmt(bestE1RM) : "—", "kg",
                       TWColor.purple, id: "moveHistoryBestE1RM")
                divider
                metric("最近最佳", rows.first.map { "\(fmt($0.weight))×\($0.reps)" } ?? "—", "",
                       TWColor.mint, id: "moveHistoryLatest")
                divider
                metric("累计容量", Int(totalTonnage) >= 10000
                       ? String(format: "%.1f", totalTonnage / 1000) : "\(Int(totalTonnage))",
                       Int(totalTonnage) >= 10000 ? "t" : "kg", TWColor.blue)
            }
            Text("共 \(rows.count) 次训练 · \(totalSets) 个正式组 · 最近 \(short(rows.first?.date ?? ""))")
                .font(.tw(10.5))
                .foregroundStyle(TWColor.ink3)
                .monospacedDigit()
                .accessibilityIdentifier("moveHistorySummaryLine")
        }
        .padding(14)
        .twGlass(radius: 18)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("moveHistorySummary")
    }

    private var divider: some View {
        Rectangle()
            .fill(TWColor.ink3.opacity(0.16))
            .frame(width: 0.8, height: 30)
    }

    private func metric(_ title: String, _ value: String, _ unit: String,
                        _ tint: Color, id: String? = nil) -> some View {
        VStack(spacing: 2) {
            Text(title)
                .font(.tw(9.5, .semibold))
                .foregroundStyle(TWColor.ink3)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            HStack(alignment: .firstTextBaseline, spacing: 1) {
                Text(value)
                    .font(.tw(16, .heavy))
                    .foregroundStyle(tint)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    .accessibilityIdentifier(id ?? "")
                if !unit.isEmpty {
                    Text(unit)
                        .font(.tw(9.5, .medium))
                        .foregroundStyle(TWColor.ink3)
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// 3.112：只有刷新历史最好 e1RM 的那一天才记一次突破，最新在上。
    private var prTimelineCard: some View {
        let events = prEvents
        let shown = Array(events.reversed().prefix(6))
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("PR 突破时间线")
                    .font(.tw(14.5, .bold))
                    .foregroundStyle(TWColor.ink)
                Spacer()
                Text(events.isEmpty ? "等待首次记录" : "共 \(events.count) 次突破")
                    .font(.tw(9.5, .semibold))
                    .foregroundStyle(events.isEmpty ? TWColor.ink3 : TWColor.coral)
            }

            if shown.isEmpty {
                Text("记下一组正式成绩后，这里会标出每一次刷新估算 1RM 的时间点。")
                    .font(.tw(11))
                    .foregroundStyle(TWColor.ink3)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(shown.enumerated()), id: \.element.id) { pair in
                        let e = pair.element
                        HStack(alignment: .center, spacing: 10) {
                            VStack(spacing: 0) {
                                Circle()
                                    .fill(pair.offset == 0 ? TWColor.coral : TWColor.purple)
                                    .frame(width: 8, height: 8)
                                Rectangle()
                                    .fill(TWColor.ink3.opacity(0.18))
                                    .frame(width: 1.2, height: 26)
                                    .opacity(pair.offset == shown.count - 1 ? 0 : 1)
                            }
                            .frame(width: 12)

                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(short(e.date)) · \(fmt(e.weight)) kg × \(e.reps)")
                                    .font(.tw(12.5, .bold))
                                    .foregroundStyle(TWColor.ink)
                                    .monospacedDigit()
                                Text("e1RM \(fmt(e.e1rm)) kg")
                                    .font(.tw(9.5))
                                    .foregroundStyle(TWColor.ink3)
                                    .monospacedDigit()
                            }
                            Spacer(minLength: 4)
                            Text(e.isFirst ? "首次记录" : "+\(fmt(e.delta)) kg")
                                .font(.tw(10.5, .heavy))
                                .foregroundStyle(e.isFirst ? TWColor.mint : TWColor.coral)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background {
                                    Capsule().fill((e.isFirst ? TWColor.mint : TWColor.coral).opacity(0.11))
                                }
                                .monospacedDigit()
                        }
                        .padding(.vertical, 3)
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("prTimelineRow-\(pair.offset)")
                    }
                }
            }
        }
        .padding(14)
        .twGlass(radius: 18)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("moveHistoryPRTimeline")
    }

    private var recentCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("最近成绩")
                    .font(.tw(14.5, .bold))
                    .foregroundStyle(TWColor.ink)
                Spacer()
                Text("最多显示 8 次")
                    .font(.tw(9.5))
                    .foregroundStyle(TWColor.ink3)
            }

            VStack(spacing: 0) {
                ForEach(Array(rows.prefix(8).enumerated()), id: \.element.id) { pair in
                    let r = pair.element
                    HStack(alignment: .center, spacing: 10) {
                        VStack(spacing: 0) {
                            Text(dayOnly(r.date))
                                .font(.tw(15, .heavy, .rounded))
                                .foregroundStyle(TWColor.purple)
                                .monospacedDigit()
                            Text(monthOnly(r.date))
                                .font(.tw(8.5, .semibold))
                                .foregroundStyle(TWColor.ink3)
                        }
                        .frame(width: 36, height: 36)
                        .background {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(TWColor.purple.opacity(0.10))
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(fmt(r.weight)) kg × \(r.reps)")
                                .font(.tw(13, .bold))
                                .foregroundStyle(TWColor.ink)
                                .monospacedDigit()
                            Text("\(r.sets) 组 · 容量 \(Int(r.tonnage)) kg · e1RM \(fmt(r.e1rm)) kg")
                                .font(.tw(9.5))
                                .foregroundStyle(TWColor.ink3)
                                .monospacedDigit()
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                        }
                        Spacer(minLength: 4)
                    }
                    .padding(.vertical, 7)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier(pair.offset == 0 ? "moveHistoryFirstRow" : "moveHistoryRow-\(pair.offset)")

                    if pair.offset < min(rows.count, 8) - 1 {
                        Rectangle()
                            .fill(TWColor.ink3.opacity(0.12))
                            .frame(height: 0.7)
                    }
                }
            }
        }
        .padding(14)
        .twGlass(radius: 18)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("moveHistoryRecent")
    }

    private func fmt(_ v: Double) -> String {
        String(format: v == v.rounded() ? "%.0f" : "%.1f", v)
    }

    private func short(_ raw: String) -> String {
        let p = raw.split(separator: "-")
        guard p.count == 3 else { return raw.isEmpty ? "—" : raw }
        return "\(Int(p[1]) ?? 0)/\(Int(p[2]) ?? 0)"
    }

    private func dayOnly(_ raw: String) -> String {
        let p = raw.split(separator: "-")
        return p.count >= 3 ? String(Int(p[2]) ?? 0) : "—"
    }

    private func monthOnly(_ raw: String) -> String {
        let p = raw.split(separator: "-")
        return p.count >= 2 ? "\(Int(p[1]) ?? 0) 月" : ""
    }
}