import SwiftUI
import UIKit

/// 3.111：下周训练计划整体调整。
/// 把近 6 周节奏、最近 4 周完成率和 RIR 汇总成一次可校对、可一键应用的方案。
struct WeeklyPlanAdjustSheet: View {
    let plan: PlanTemplate
    @EnvironmentObject private var store: TWStore
    @Environment(\.dismiss) private var dismiss
    @State private var applied = false

    private var today: String { DateFormatter.twDay.string(from: Date()) }

    private var recentInputs: [TWWeeklySetInput] {
        var out: [TWWeeklySetInput] = []
        for s in store.sessions {
            for r in (s.records ?? []) {
                out.append(TWWeeklySetInput(date: r.date.isEmpty ? s.date : r.date,
                                            move: r.move, weight: r.weight, reps: r.reps,
                                            rir: r.rir, warmup: r.warmup == true))
            }
        }
        return out
    }

    private var completions: [TWSessionCompletion] {
        store.sessions.compactMap { s in
            guard let p = s.plannedSets, p > 0 else { return nil }
            return TWSessionCompletion(date: s.date, sets: s.sets, plannedSets: p)
        }
    }

    private var trendPoints: [TWWeekTrend] {
        let inputs = store.sessions.map { s -> TWTrainingCompareInput in
            let sets = (s.records ?? []).map {
                TWTrainingSetIn(move: $0.move, weight: $0.weight, reps: $0.reps,
                                warmup: $0.warmup == true)
            }
            let volume: Double
            if let t = s.tonnage { volume = t }
            else {
                volume = (s.records ?? []).filter { $0.warmup != true }
                    .reduce(0) { $0 + $1.weight * Double($1.reps) }
            }
            return TWTrainingCompareInput(id: s.id, date: s.date, plan: s.plan, day: s.day,
                                          sets: s.sets, minutes: s.minutes, tonnage: volume,
                                          movements: TWTrainingDigest.movements(from: sets))
        }
        return TWTrainingTrend.points(in: inputs, weeks: 6, today: today)
    }

    private var targets: [TWPlanAdjustTarget] {
        plan.days.flatMap { d in
            d.items.map { item in
                let r = TWProgression.parseReps(item.reps)
                return TWPlanAdjustTarget(day: d.title, move: item.name,
                                          sets: max(1, intPrefix(item.sets)),
                                          repsLow: r.low, repsHigh: r.high)
            }
        }
    }

    private var result: TWWeeklyPlanResult {
        TWWeeklyPlanAdjust.make(targets: targets,
                                recent: recentInputs,
                                completions: completions,
                                trend: trendPoints,
                                today: today)
    }

    private var changeCount: Int { result.items.filter(\.hasChange).count }
    private var appliedCount: Int { result.items.filter { $0.nextKg != nil }.count }

    var body: some View {
        let res = result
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
                            Text("下周计划调整")
                                .font(.tw(25, .heavy))
                                .foregroundStyle(TWColor.ink)
                            Text("\(plan.name) · 近 6 周节奏 × 完成率 × RIR")
                                .font(.tw(11.5, .medium))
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
                        .accessibilityLabel("关闭下周计划调整")
                        .accessibilityIdentifier("weeklyAdjustClose")
                    }

                    summaryCard(res.summary)
                    infoNote

                    if res.items.isEmpty {
                        Text("这套方案还没有可调整的动作。")
                            .font(.tw(12))
                            .foregroundStyle(TWColor.ink3)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 20)
                            .twGlass(radius: 16)
                    } else {
                        ForEach(dayGroups(res.items), id: \.day) { group in
                            dayCard(group.day, items: group.items)
                        }
                    }

                    if applied {
                        HStack(spacing: 7) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.tw(13, .bold))
                            Text("已应用到下周 · 共 \(appliedCount) 个动作 · 下次训练自动带入")
                                .font(.tw(11.5, .bold))
                                .lineLimit(2)
                        }
                        .foregroundStyle(TWColor.mint)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 10)
                        .background {
                            RoundedRectangle(cornerRadius: 13, style: .continuous)
                                .fill(TWColor.mint.opacity(0.11))
                        }
                        .accessibilityIdentifier("weeklyAppliedBanner")
                    }

                    Button {
                        if applied {
                            dismiss()
                            return
                        }
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        store.applyWeeklyAdjustments(plan: plan.name, items: res.items)
                        withAnimation(.snappy(duration: 0.22)) { applied = true }
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: applied ? "checkmark.circle.fill" : "calendar.badge.checkmark")
                                .font(.tw(13.5, .bold))
                            Text(applied ? "已应用 · 点此关闭"
                                 : (changeCount > 0 ? "一键应用到下周 · \(changeCount) 项调整"
                                    : "保存下周计划 · 保持当前重量/组数"))
                                .font(.tw(14.5, .bold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.78)
                        }
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background {
                            RoundedRectangle(cornerRadius: 15, style: .continuous)
                                .fill(LinearGradient(colors: applied
                                                     ? [TWColor.mint, TWColor.blue]
                                                     : [TWColor.purple, TWColor.violet],
                                                     startPoint: .leading, endPoint: .trailing))
                        }
                    }
                    .buttonStyle(.twQuiet)
                    .accessibilityIdentifier("weeklyApplyButton")
                    .padding(.bottom, 24)
                }
                .padding(.horizontal, 18)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("weeklyAdjustSheet")
    }

    private var infoNote: some View {
        HStack(alignment: .top, spacing: 7) {
            Image(systemName: "info.circle")
                .font(.tw(10.5, .semibold))
                .foregroundStyle(TWColor.ink3)
                .padding(.top, 1)
            Text("按最近 4 周逐组表现、近 6 周训练节奏和完成率计算；应用后只影响这套方案下周的重量和组数，随时可在「怎么加重量」卡里撤销。")
                .font(.tw(10))
                .foregroundStyle(TWColor.ink3)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 2)
    }

    private func summaryCard(_ s: TWWeeklyPlanSummary) -> some View {
        let tint: Color = s.mode == .deload ? TWColor.coral
            : (s.mode == .progress ? TWColor.mint : TWColor.blue)
        let icon: String = s.mode == .deload ? "arrow.down.right.circle.fill"
            : (s.mode == .progress ? "arrow.up.right.circle.fill" : "equal.circle.fill")
        return VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 8) {
                ZStack {
                    Circle().fill(tint.opacity(0.14)).frame(width: 30, height: 30)
                    Image(systemName: icon)
                        .font(.tw(13, .bold))
                        .foregroundStyle(tint)
                }
                Text(s.title)
                    .font(.tw(16, .bold))
                    .foregroundStyle(TWColor.ink)
                    .accessibilityIdentifier("weeklyAdjustTitle")
                Spacer(minLength: 4)
                Text(s.mode == .deload ? "减载" : (s.mode == .progress ? "推进" : "巩固"))
                    .font(.tw(10, .bold))
                    .foregroundStyle(tint)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background { Capsule().fill(tint.opacity(0.11)) }
            }

            Text(s.detail)
                .font(.tw(11.5))
                .foregroundStyle(TWColor.ink2)
                .lineSpacing(2.5)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("weeklyAdjustDetail")

            HStack(spacing: 0) {
                mini("活跃周", "\(s.activeWeeks) 周", TWColor.blue)
                divider
                mini("完成率", s.completion.map { "\(Int(($0 * 100).rounded()))%" } ?? "—", TWColor.purple)
                divider
                mini("平均 RIR", s.avgRIR.map { TWProgression.fmt($0) } ?? "—", TWColor.mint)
                divider
                mini("调整", changeCount > 0 ? "\(changeCount) 项" : "保持", TWColor.coral)
            }
        }
        .padding(14)
        .twGlass(radius: 18)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("weeklyAdjustSummary")
    }

    private var divider: some View {
        Rectangle().fill(TWColor.ink3.opacity(0.15)).frame(width: 0.8, height: 26)
    }

    private func mini(_ title: String, _ value: String, _ tint: Color) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.tw(13.5, .heavy))
                .foregroundStyle(tint)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(title)
                .font(.tw(8.5, .semibold))
                .foregroundStyle(TWColor.ink3)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }

    private struct DayGroup {
        let day: String
        let items: [TWWeeklyAdjustItem]
    }

    private func dayGroups(_ items: [TWWeeklyAdjustItem]) -> [DayGroup] {
        var order: [String] = []
        var bucket: [String: [TWWeeklyAdjustItem]] = [:]
        for item in items {
            if bucket[item.day] == nil { order.append(item.day); bucket[item.day] = [] }
            bucket[item.day, default: []].append(item)
        }
        return order.map { DayGroup(day: $0, items: bucket[$0] ?? []) }
    }

    private func dayCard(_ day: String, items: [TWWeeklyAdjustItem]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text(day)
                    .font(.tw(13.5, .bold))
                    .foregroundStyle(TWColor.ink2)
                Spacer()
                Text("\(items.count) 个动作")
                    .font(.tw(9.5, .semibold))
                    .foregroundStyle(TWColor.ink3)
            }

            VStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { pair in
                    itemRow(pair.element)
                    if pair.offset < items.count - 1 {
                        Rectangle()
                            .fill(TWColor.ink3.opacity(0.11))
                            .frame(height: 0.7)
                            .padding(.vertical, 8)
                    }
                }
            }
        }
        .padding(13)
        .twGlass(radius: 18)
    }

    private func itemRow(_ item: TWWeeklyAdjustItem) -> some View {
        let tint: Color = item.action == .increase ? TWColor.mint
            : (item.action == .deload ? TWColor.coral : TWColor.ink3)
        return HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                Text(item.move)
                    .font(.tw(12.5, .semibold))
                    .foregroundStyle(TWColor.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                HStack(spacing: 5) {
                    Text(item.weightText)
                        .foregroundStyle(item.weightChanged ? tint : TWColor.ink3)
                    Text("·")
                    Text(item.setsText)
                        .foregroundStyle(item.setsChanged ? tint : TWColor.ink3)
                }
                .font(.tw(10, .semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                Text(item.reason)
                    .font(.tw(9.5))
                    .foregroundStyle(TWColor.ink3)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            Text(item.badge)
                .font(.tw(10.5, .bold))
                .foregroundStyle(tint)
                .monospacedDigit()
                .lineLimit(1)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background { Capsule().fill(tint.opacity(0.11)) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("weeklyAdjust-\(item.day)-\(item.move)")
    }

    private func intPrefix(_ s: String) -> Int {
        var digits = ""
        for ch in s {
            if ch.isNumber { digits.append(ch) }
            else if !digits.isEmpty { break }
        }
        return Int(digits) ?? 3
    }
}