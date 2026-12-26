import Foundation

/// 3.112：周肌群容量与弱项推荐。纯逻辑，不依赖 Store，方便单测。
struct TWMuscleBalanceRow: Identifiable, Equatable {
    let group: String
    let sets: Int
    let target: Int
    let daysSince: Int?

    var id: String { group }
    var remaining: Int { max(0, target - sets) }
    var progress: Double { target > 0 ? Double(sets) / Double(target) : 0 }
    /// 4 天没碰这个肌群就算久未练，和弱项推荐口径一致。
    var isStale: Bool { (daysSince ?? 99) >= 4 }

    enum Status: String {
        case empty = "未练"
        case low = "偏少"
        case onTarget = "达标"
        case over = "偏多"
    }

    var status: Status {
        if sets == 0 { return .empty }
        if Double(sets) >= Double(target) * 1.25 { return .over }
        if sets < target { return .low }
        return .onTarget
    }

    var advice: String {
        switch status {
        case .empty:
            return "本周还没练\(group)，先排 1 个动作打底"
        case .low:
            return "还差 \(remaining) 组，下次优先补\(group)"
        case .onTarget:
            return "已经达标，保持这个节奏"
        case .over:
            return "已经偏多，注意恢复"
        }
    }
}

struct TWMuscleWeakPoint: Identifiable, Equatable {
    let group: String
    let sets: Int
    let target: Int
    let daysSince: Int?
    let score: Double

    var id: String { group }
    var gap: Int { max(0, target - sets) }
    var line: String {
        var parts: [String] = []
        if gap > 0 { parts.append("还差 \(gap) 组") }
        if let d = daysSince {
            parts.append(d == 0 ? "今天练过" : "\(d) 天没练")
        } else {
            parts.append("本周还没练")
        }
        return "优先补\(group)：" + parts.joined(separator: "，")
    }
}

enum TWMuscleBalance {
    static let order = ["胸", "背", "腿", "肩", "手臂", "核心"]
    static let targets: [String: Int] = [
        "胸": 12, "背": 14, "腿": 16, "肩": 10, "手臂": 8, "核心": 8
    ]

    static func rows(done: [String: Int], days: [String: Int] = [:]) -> [TWMuscleBalanceRow] {
        order.map { g in
            TWMuscleBalanceRow(group: g,
                               sets: max(0, done[g] ?? 0),
                               target: targets[g] ?? 10,
                               daysSince: days[g])
        }
    }

    static func weakPoints(done: [String: Int], days: [String: Int] = [:], limit: Int = 3) -> [TWMuscleWeakPoint] {
        let items: [TWMuscleWeakPoint] = order.compactMap { g in
            guard let target = targets[g] else { return nil }
            let sets = max(0, done[g] ?? 0)
            let d = days[g]
            let gap = max(0, target - sets)
            let stale: Bool
            if let d {
                stale = d >= 4
            } else {
                stale = gap > 0 && sets == 0
            }
            guard gap > 0 || stale else { return nil }
            let staleDays = d ?? (stale ? 7 : 0)
            let staleBonus = Double(min(staleDays, 14)) * 0.35
            let score = Double(gap) * 2.0 + staleBonus + (sets == 0 ? 2.0 : 0)
            return TWMuscleWeakPoint(group: g, sets: sets, target: target, daysSince: d, score: score)
        }
        return Array(items.sorted { a, b in
            if abs(a.score - b.score) > 0.0001 { return a.score > b.score }
            let ai = order.firstIndex(of: a.group) ?? 99
            let bi = order.firstIndex(of: b.group) ?? 99
            return ai < bi
        }.prefix(max(0, limit)))
    }

    static func summary(done: [String: Int], days: [String: Int] = [:]) -> String {
        let rows = rows(done: done, days: days)
        let total = rows.reduce(0) { $0 + $1.sets }
        let target = rows.reduce(0) { $0 + $1.target }
        let weak = weakPoints(done: done, days: days, limit: 1).first
        if let w = weak {
            return "本周 \(total)/\(target) 组 · \(w.line)"
        }
        return "本周 \(total)/\(target) 组 · 各肌群都达标"
    }
}
