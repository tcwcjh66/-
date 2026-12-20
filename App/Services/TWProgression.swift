import Foundation

/// 训练自动进阶：根据这次训练的组数、次数上限和 RIR，给出下一次同动作的建议重量。
/// 纯函数，不碰界面和存储，方便单测。
enum TWProgression {
    enum Action: String, Equatable {
        case increase, hold, deload
    }

    struct Target: Equatable {
        let move: String
        let sets: Int
        let repsLow: Int
        let repsHigh: Int
    }

    /// 与 Store.SetRecord 解耦的纯输入，单测不需要拉起整个 Store。
    struct SetInput: Equatable {
        let move: String
        let weight: Double
        let reps: Int
        let rir: Int?
        let warmup: Bool?
    }

    struct Suggestion: Identifiable, Equatable {
        var id: String { move }
        let move: String
        let currentKg: Double
        let nextKg: Double?
        let action: Action
        let reason: String
        let doneSets: Int
        let targetSets: Int
        let targetRepsHigh: Int

        var badge: String {
            switch action {
            case .increase: return "建议 +\(TWProgression.fmt(nextKg.map { $0 - currentKg } ?? 0)) kg"
            case .deload: return "建议减载"
            case .hold: return "保持重量"
            }
        }

        var nextText: String {
            guard let kg = nextKg else { return TWProgression.fmt(currentKg) + " kg" }
            return TWProgression.fmt(kg) + " kg"
        }
    }

    static func key(plan: String, day: String, move: String) -> String {
        "\(plan)|\(day)|\(move)"
    }

    static func fmt(_ kg: Double) -> String {
        let v = (kg * 2).rounded() / 2
        return v == v.rounded() ? String(Int(v)) : String(format: "%.1f", v)
    }

    /// 从 "5" / "5–6" / "8-12" 这类计划文案里取次数下限和上限。
    static func parseReps(_ s: String) -> (low: Int, high: Int) {
        var nums: [Int] = []
        var cur = ""
        for ch in s {
            if ch.isNumber {
                cur.append(ch)
            } else if !cur.isEmpty, let v = Int(cur) {
                nums.append(v); cur = ""
            }
        }
        if !cur.isEmpty, let v = Int(cur) { nums.append(v) }
        guard let first = nums.first, first > 0 else { return (8, 12) }
        let second = nums.count > 1 ? nums[1] : first
        return (min(first, second), max(first, second))
    }

    /// 大肌群复合动作加 5 kg，其余加 2.5 kg（与常见 5×5 / 双重渐进一致）。
    static func isLowerBody(_ move: String) -> Bool {
        let keys = ["深蹲", "硬拉", "腿举", "腿弯举", "腿屈伸", "提踵", "臀", "箭步蹲", "保加利亚"]
        return keys.contains { move.contains($0) }
    }

    static func targets(for day: PlanDay) -> [Target] {
        day.items.map { item in
            let reps = parseReps(item.reps)
            return Target(move: item.name,
                          sets: max(1, firstInt(item.sets)),
                          repsLow: reps.low,
                          repsHigh: reps.high)
        }
    }

    private static func firstInt(_ s: String) -> Int {
        var digits = ""
        for ch in s {
            if ch.isNumber { digits.append(ch) } else if !digits.isEmpty { break }
        }
        return Int(digits) ?? 1
    }

    static func suggestions(records: [SetInput], targets: [Target]) -> [Suggestion] {
        var out: [Suggestion] = []
        for t in targets {
            let working = records.filter { $0.move == t.move && $0.warmup != true && $0.weight > 0 && $0.reps > 0 }
            guard !working.isEmpty, let last = working.last else { continue }
            let current = last.weight
            let done = working.count
            let rirs = working.compactMap(\.rir)
            let avgRir = rirs.isEmpty ? 2.0 : Double(rirs.reduce(0, +)) / Double(rirs.count)
            let maxReps = working.map(\.reps).max() ?? 0
            let setsOK = done >= t.sets
            let allHitUpper = setsOK && working.allSatisfy { $0.reps >= t.repsHigh }
            let severeDrop = done < Int(ceil(Double(t.sets) * 0.6))
            let allBelowLow = working.allSatisfy { $0.reps < t.repsLow }
            let deload = severeDrop || (allBelowLow && avgRir <= 0)

            if deload {
                let raw = max(2.5, current * 0.9)
                let next = max(2.5, (raw * 2).rounded() / 2)
                out.append(Suggestion(
                    move: t.move, currentKg: current, nextKg: next, action: .deload,
                    reason: "只完成 \(done)/\(t.sets) 组，次数或余力没兜住，建议减 10% 重新爬",
                    doneSets: done, targetSets: t.sets, targetRepsHigh: t.repsHigh))
            } else if allHitUpper {
                if avgRir >= 2 {
                    let inc = isLowerBody(t.move) ? 5.0 : 2.5
                    out.append(Suggestion(
                        move: t.move, currentKg: current, nextKg: current + inc, action: .increase,
                        reason: "\(done) 组都做到 \(t.repsHigh) 次，平均余力 RIR \(fmt(avgRir))，下次加 \(fmt(inc)) kg",
                        doneSets: done, targetSets: t.sets, targetRepsHigh: t.repsHigh))
                } else {
                    out.append(Suggestion(
                        move: t.move, currentKg: current, nextKg: current, action: .hold,
                        reason: "次数到了但余力偏低（平均 RIR \(fmt(avgRir))），先稳住这个重量",
                        doneSets: done, targetSets: t.sets, targetRepsHigh: t.repsHigh))
                }
            } else {
                let why: String
                if !setsOK {
                    why = "完成 \(done)/\(t.sets) 组，先补齐组数再加重"
                } else if maxReps < t.repsHigh {
                    why = "最多 \(maxReps) 次，还没到 \(t.repsHigh) 次上限，保持重量继续攒次数"
                } else {
                    why = "还没全部到 \(t.repsHigh) 次上限，保持重量"
                }
                out.append(Suggestion(
                    move: t.move, currentKg: current, nextKg: current, action: .hold,
                    reason: why, doneSets: done, targetSets: t.sets, targetRepsHigh: t.repsHigh))
            }
        }
        return out
    }
}
