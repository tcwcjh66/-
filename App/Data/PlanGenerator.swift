import Foundation

/// 按器械、目标、训练天数和当前弱项自动排一份可编辑方案。
/// 生成结果就是普通的 CustomPlan，进来后仍可在方案编辑器里改动作、组数、重量。
struct WeakPoint: Identifiable {
    var id: String { group }
    let group: String
    let sets: Int
    let target: Int
    let daysSince: Int?
    let suggestedMoves: [MoveItem]

    var gap: Int { max(0, target - sets) }

    var score: Double {
        var s = Double(gap) * 10
        if let daysSince { s += min(Double(daysSince), 21) * 1.5 }
        if sets == 0 { s += 8 }
        return s
    }

    var advice: String {
        if sets == 0 { return "这周还没练，先补 3–4 组找感觉。" }
        if gap >= 8 { return "离周目标还差 \(gap) 组，下次主练它。" }
        if gap > 0 { return "还差 \(gap) 组，加两个动作就够。" }
        if let daysSince, daysSince >= 7 { return "组数够了，但已经 \(daysSince) 天没练，安排一次轻量维持。" }
        return "这周容量够了，保持就行。"
    }
}

enum PlanGenerator {
    static let goalNames = ["增肌", "力量", "减脂"]

    /// 每天练哪些肌群。第一个是主项，后面的做辅助。
    private static let splits: [Int: [[String]]] = [
        3: [["胸", "肩", "手臂"], ["背", "手臂"], ["腿", "核心"]],
        4: [["胸", "背", "肩"], ["腿", "核心"], ["胸", "背", "手臂"], ["腿", "核心"]],
        5: [["胸", "手臂"], ["背", "手臂"], ["腿", "核心"], ["肩", "手臂"], ["核心", "腿"]]
    ]

    private static let dayTitles: [Int: [String]] = [
        3: ["推日", "拉日", "腿日"],
        4: ["上肢 A", "下肢 A", "上肢 B", "下肢 B"],
        5: ["胸日", "背日", "腿日", "肩日", "核心日"]
    ]

    static func make(store: TWStore, daysPerWeek: Int, goal: Int, focusGroup: String? = nil) -> CustomPlan {
        let days = min(5, max(3, daysPerWeek))
        let mode = min(2, max(0, goal))
        let split = splits[days] ?? splits[3]!
        let titles = dayTitles[days] ?? dayTitles[3]!

        var usedCodes = Set<String>()
        var planDays: [CustomDay] = []

        for (di, groups) in split.enumerated() {
            var selected: [MoveItem] = []
            for (gi, group) in groups.enumerated() {
                let want = gi == 0 ? (mode == 1 ? 3 : 2) : 1
                let candidates = candidatesFor(group: group, store: store,
                                               preferred: focusGroup == group,
                                               used: usedCodes,
                                               rotate: di + gi)
                for move in candidates.prefix(want) where !selected.contains(where: { $0.code == move.code }) {
                    selected.append(move)
                    usedCodes.insert(move.code)
                }
            }

            // 动作库被器械限制时，允许从可做的动作里补到 4 个，别生成空训练日
            if selected.count < 4 {
                for move in store.availableMoves where !selected.contains(where: { $0.code == move.code }) {
                    selected.append(move)
                    if selected.count >= 4 { break }
                }
            }

            let sets = selected.map { set(for: $0, goal: mode, store: store) }
            planDays.append(CustomDay(title: titles[di], sets: sets))
        }

        let focusText = focusGroup.map { " · 补\($0)" } ?? ""
        return CustomPlan(
            name: "\(goalNames[mode]) · \(days) 天\(focusText)",
            tag: "智能生成",
            cycle: "每周 \(days) 次",
            days: planDays
        )
    }

    private static func candidatesFor(group: String, store: TWStore,
                                      preferred: Bool, used: Set<String>,
                                      rotate: Int) -> [MoveItem] {
        let all = store.availableMoves.filter { $0.group == group }
        guard !all.isEmpty else { return [] }
        let fresh = all.filter { !used.contains($0.code) }
        let pool = fresh.isEmpty ? all : fresh
        let sorted = pool.sorted { a, b in
            let ac = compoundScore(a)
            let bc = compoundScore(b)
            if ac != bc { return ac > bc }
            return a.code < b.code
        }
        guard !sorted.isEmpty else { return [] }
        let start = max(0, rotate) % sorted.count
        var out = Array(sorted[start...]) + Array(sorted[..<start])
        if preferred, let first = out.first(where: { compoundScore($0) >= 2 }) {
            out.removeAll { $0.code == first.code }
            out.insert(first, at: 0)
        }
        return out
    }

    private static func compoundScore(_ m: MoveItem) -> Int {
        let keywords = ["深蹲", "硬拉", "卧推", "划船", "推举", "引体", "下拉", "腿举", "臀推", "臂屈伸"]
        var score = keywords.contains(where: { m.name.contains($0) }) ? 2 : 0
        if m.equipment != "自重" { score += 1 }
        return score
    }

    private static func set(for move: MoveItem, goal: Int, store: TWStore) -> CustomSet {
        let compound = compoundScore(move) >= 2
        let sets: Int
        let reps: String
        let rest: Int
        switch goal {
        case 1:
            sets = compound ? 5 : 4
            reps = compound ? "3–5" : "6–8"
            rest = compound ? 180 : 120
        case 2:
            sets = 3
            reps = compound ? "12–15" : "15–20"
            rest = 45
        default:
            sets = compound ? 4 : 3
            reps = compound ? "8–12" : "12–15"
            rest = compound ? 90 : 60
        }
        let target = Int(reps.prefix { $0.isNumber }) ?? 10
        let weight = store.suggestWeight(move: move.name, targetReps: target)
        return CustomSet(name: move.name,
                         sets: sets,
                         reps: reps,
                         weight: weight.map { $0.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int($0))" : String(format: "%.1f", $0) } ?? "",
                         restSec: rest,
                         note: "")
    }
}

extension TrainingEcosystem {
    /// 按周目标缺口和距上次训练天数排弱项；只返回需要补的肌群。
    static func weakPoints(store: TWStore, limit: Int = 3) -> [WeakPoint] {
        let sets = Dictionary(uniqueKeysWithValues: store.weeklyGroupSets().map { ($0.group, $0.sets) })
        let order = ["胸", "背", "腿", "肩", "手臂", "核心"]
        let points = order.compactMap { group -> WeakPoint? in
            guard let target = weeklyTargets[group] else { return nil }
            let done = sets[group] ?? 0
            let days = store.daysSinceTrain(group: group)
            let gap = max(0, target - done)
            let stale = (days ?? 99) >= 7
            guard gap > 0 || stale else { return nil }
            let moves = store.availableMoves
                .filter { $0.group == group }
                .sorted { a, b in
                    let ac = a.name.contains("深蹲") || a.name.contains("卧推") || a.name.contains("划船")
                        || a.name.contains("硬拉") || a.name.contains("推举")
                    let bc = b.name.contains("深蹲") || b.name.contains("卧推") || b.name.contains("划船")
                        || b.name.contains("硬拉") || b.name.contains("推举")
                    if ac != bc { return ac }
                    return a.code < b.code
                }
                .prefix(2)
            return WeakPoint(group: group, sets: done, target: target, daysSince: days,
                             suggestedMoves: Array(moves))
        }
        return Array(points.sorted { $0.score > $1.score }.prefix(limit))
    }
}
