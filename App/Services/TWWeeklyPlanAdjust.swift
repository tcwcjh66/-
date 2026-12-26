import Foundation

/// 3.111：下周训练计划整体微调。
/// 同时看近 6 周节奏、最近 4 周完成率、最近表现的 RIR，
/// 一次给整套方案里的每个动作算出下周重量和组数，纯函数方便单测。
struct TWWeeklySetInput: Equatable {
    let date: String
    let move: String
    let weight: Double
    let reps: Int
    let rir: Int?
    let warmup: Bool
}

struct TWSessionCompletion: Equatable {
    let date: String
    let sets: Int
    let plannedSets: Int
}

struct TWPlanAdjustTarget: Equatable {
    let day: String
    let move: String
    let sets: Int
    let repsLow: Int
    let repsHigh: Int
}

struct TWWeeklyAdjustItem: Identifiable, Equatable {
    var id: String { "\(day)|\(move)" }
    let day: String
    let move: String
    let action: TWProgression.Action
    let currentKg: Double?
    let nextKg: Double?
    let setsBefore: Int
    let setsAfter: Int
    let doneSets: Int
    let targetSets: Int
    let avgRIR: Double?
    let reason: String

    var weightChanged: Bool {
        guard let c = currentKg, let n = nextKg else { return false }
        return abs(n - c) > 0.001
    }

    var setsChanged: Bool { setsAfter != setsBefore }

    var hasChange: Bool { weightChanged || setsChanged }

    var badge: String {
        if weightChanged, setsChanged {
            let diff = (nextKg ?? 0) - (currentKg ?? 0)
            let sign = diff >= 0 ? "+" : ""
            return "\(sign)\(TWProgression.fmt(diff)) kg · \(setsAfter - setsBefore > 0 ? "+" : "")\(setsAfter - setsBefore) 组"
        }
        if weightChanged {
            let diff = (nextKg ?? 0) - (currentKg ?? 0)
            let sign = diff >= 0 ? "+" : ""
            return "\(sign)\(TWProgression.fmt(diff)) kg"
        }
        if setsChanged {
            let d = setsAfter - setsBefore
            return "\(d > 0 ? "+" : "")\(d) 组"
        }
        return "保持"
    }

    var weightText: String {
        guard let c = currentKg else { return "重量按原计划" }
        guard let n = nextKg else { return "\(TWProgression.fmt(c)) kg" }
        return "\(TWProgression.fmt(c)) → \(TWProgression.fmt(n)) kg"
    }

    var setsText: String {
        setsChanged ? "\(setsBefore) → \(setsAfter) 组" : "\(setsBefore) 组"
    }
}

enum TWWeeklyAdjustMode: String, Equatable {
    case deload
    case consolidate
    case progress
}

struct TWWeeklyPlanSummary: Equatable {
    let mode: TWWeeklyAdjustMode
    let title: String
    let detail: String
    let activeWeeks: Int
    let completion: Double?
    let avgRIR: Double?
    let weightUpCount: Int
    let setsDelta: Int
}

struct TWWeeklyPlanResult: Equatable {
    let summary: TWWeeklyPlanSummary
    let items: [TWWeeklyAdjustItem]
}

enum TWWeeklyPlanAdjust {
    /// 自然周键（周一为一周起点，形如 2026-W52），用于「下周计划」的生效期。
    static func weekKey(for date: Date, calendar: Calendar = .current) -> String {
        let y = calendar.component(.yearForWeekOfYear, from: date)
        let w = calendar.component(.weekOfYear, from: date)
        return String(format: "%d-W%02d", y, w)
    }

    /// 下周的计划键：应用后覆盖「下周」整周，再下一周自然失效。
    static func nextWeekKey(from date: Date = Date(), calendar: Calendar = .current) -> String {
        let next = calendar.date(byAdding: .day, value: 7, to: date) ?? date
        return weekKey(for: next, calendar: calendar)
    }

    /// 最近 4 周（含 today 往前 27 天）的窗口起点。
    static func windowStart(today: String) -> String? {
        guard let d = TWTrainingTrend.parseDate(today) else { return nil }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        guard let start = cal.date(byAdding: .day, value: -27, to: d) else { return nil }
        return TWTrainingTrend.dateString(start)
    }

    static func make(targets: [TWPlanAdjustTarget],
                     recent: [TWWeeklySetInput],
                     completions: [TWSessionCompletion],
                     trend: [TWWeekTrend],
                     today: String) -> TWWeeklyPlanResult {
        let start = windowStart(today: today) ?? ""
        let inWindow: (String) -> Bool = { date in
            guard TWTrainingTrend.parseDate(date) != nil else { return false }
            return date >= start && date <= today
        }

        let recentSets = recent.filter {
            !$0.warmup && $0.weight > 0 && $0.reps > 0 && inWindow($0.date)
        }
        let recentSessions = completions.filter { inWindow($0.date) && $0.plannedSets > 0 }

        let activeWeeks = trend.filter { $0.sessions > 0 }.count
        let lastSets = trend.last?.sets ?? 0
        let prevSets = trend.dropLast().last?.sets ?? 0

        let completion: Double? = {
            let planned = recentSessions.reduce(0) { $0 + $1.plannedSets }
            guard planned > 0 else { return nil }
            let done = recentSessions.reduce(0) { $0 + max(0, $1.sets) }
            return min(1.2, Double(done) / Double(planned))
        }()

        let rirs = recentSets.compactMap(\.rir)
        let overallRIR: Double? = rirs.isEmpty ? nil : Double(rirs.reduce(0, +)) / Double(rirs.count)

        let mode: TWWeeklyAdjustMode
        if let c = completion, let r = overallRIR, c < 0.65, r <= 0.75, activeWeeks >= 1 {
            mode = .deload
        } else if activeWeeks >= 2,
                  (completion ?? 1.0) >= 0.85,
                  (overallRIR ?? 2.0) >= 1.8,
                  lastSets >= prevSets {
            mode = .progress
        } else {
            mode = .consolidate
        }

        let items = targets.map { target -> TWWeeklyAdjustItem in
            let matching = recentSets.filter { $0.move == target.move }
            guard let latestDate = matching.map(\.date).max() else {
                return TWWeeklyAdjustItem(day: target.day, move: target.move, action: .hold,
                                          currentKg: nil, nextKg: nil,
                                          setsBefore: target.sets, setsAfter: target.sets,
                                          doneSets: 0, targetSets: target.sets, avgRIR: nil,
                                          reason: "近 4 周没有这个动作的记录，先按原计划")
            }
            let working = matching.filter { $0.date == latestDate }
            let current = working.last?.weight ?? 0
            let done = working.count
            var setsAfter = target.sets
            let localRIRs = working.compactMap(\.rir)
            let avgRIR: Double? = localRIRs.isEmpty ? nil
                : Double(localRIRs.reduce(0, +)) / Double(localRIRs.count)
            let rir = avgRIR ?? 2.0
            let maxReps = working.map(\.reps).max() ?? 0
            let allHitUpper = done > 0 && working.allSatisfy { $0.reps >= target.repsHigh }
            let allBelowLow = done > 0 && working.allSatisfy { $0.reps < target.repsLow }
            let severeDrop = done < Int(ceil(Double(target.sets) * 0.6))
            let enoughSets = done >= min(target.sets, 3)

            func deloadItem(_ why: String) -> TWWeeklyAdjustItem {
                let next = max(2.5, ((max(2.5, current * 0.9) * 2).rounded() / 2))
                let after = max(1, target.sets - 1)
                return TWWeeklyAdjustItem(day: target.day, move: target.move, action: .deload,
                                          currentKg: current, nextKg: next,
                                          setsBefore: target.sets, setsAfter: after,
                                          doneSets: done, targetSets: target.sets, avgRIR: avgRIR,
                                          reason: why)
            }

            func holdItem(_ why: String) -> TWWeeklyAdjustItem {
                TWWeeklyAdjustItem(day: target.day, move: target.move, action: .hold,
                                   currentKg: current, nextKg: current,
                                   setsBefore: target.sets, setsAfter: target.sets,
                                   doneSets: done, targetSets: target.sets, avgRIR: avgRIR,
                                   reason: why)
            }

            func increaseItem(addSet: Bool) -> TWWeeklyAdjustItem {
                let inc = TWProgression.isLowerBody(target.move) ? 5.0 : 2.5
                let next = current + inc
                if addSet, target.sets < 5 { setsAfter = target.sets + 1 }
                var why = "最近 \(done) 组都做到 \(target.repsHigh) 次，平均余力 RIR \(TWProgression.fmt(rir))，下次加 \(TWProgression.fmt(inc)) kg"
                if addSet, setsAfter > target.sets {
                    why += "；余力充足，再加 1 组巩固"
                }
                return TWWeeklyAdjustItem(day: target.day, move: target.move, action: .increase,
                                          currentKg: current, nextKg: next,
                                          setsBefore: target.sets, setsAfter: setsAfter,
                                          doneSets: done, targetSets: target.sets, avgRIR: avgRIR,
                                          reason: why)
            }

            if mode == .deload {
                return deloadItem("整体减载：近 4 周完成率和余力都偏低，下周重量减约 10%、组数减 1")
            }

            if severeDrop || (allBelowLow && rir <= 0) {
                return deloadItem("只完成 \(done)/\(target.sets) 组，次数或余力没兜住，建议减 10% 重新爬")
            }
            if allHitUpper, rir >= 2, enoughSets {
                return increaseItem(addSet: mode == .progress && rir >= 2.5)
            }
            if allHitUpper, rir >= 2, !enoughSets {
                return holdItem("最近只记了 \(done)/\(target.sets) 组，先把计划组数补满再加重")
            }
            if allHitUpper, rir < 2 {
                return holdItem("次数到了但余力偏低（平均 RIR \(TWProgression.fmt(rir))），先稳住这个重量")
            }
            if !allBelowLow, maxReps >= target.repsHigh {
                return holdItem("还没全部做到 \(target.repsHigh) 次上限，保持重量")
            }
            if !allBelowLow {
                return holdItem("最多 \(maxReps) 次，还没到 \(target.repsHigh) 次上限，保持重量继续攒次数")
            }
            return holdItem("次数还没到 \(target.repsLow) 次下限，先稳住重量")
        }

        let weightUpCount = items.filter { ($0.nextKg ?? 0) > ($0.currentKg ?? 0) + 0.001 }.count
        let setsDelta = items.reduce(0) { $0 + ($1.setsAfter - $1.setsBefore) }
        let pctText = completion.map { "\(Int(($0 * 100).rounded()))%" } ?? "暂无"
        let rirText = overallRIR.map { TWProgression.fmt($0) } ?? "暂无"
        let base = "近 6 周 \(activeWeeks) 周在练 · 完成率 \(pctText) · 平均 RIR \(rirText)"
        let title: String
        let detail: String
        switch mode {
        case .deload:
            title = "整体减载一周"
            detail = base + "：有记录的动作下周重量减约 10%、组数减 1，没记录的先按原计划，把恢复补回来。"
        case .progress:
            title = "推进一周"
            detail = base + "：做满次数的动作加重量；余力充足的动作再加 1 组。"
        case .consolidate:
            title = "巩固节奏一周"
            detail = base + "：先稳住总量，只给做满次数的动作小幅加重。"
        }

        return TWWeeklyPlanResult(
            summary: TWWeeklyPlanSummary(mode: mode, title: title, detail: detail,
                                         activeWeeks: activeWeeks, completion: completion,
                                         avgRIR: overallRIR, weightUpCount: weightUpCount,
                                         setsDelta: setsDelta),
            items: items)
    }
}