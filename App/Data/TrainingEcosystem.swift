import Foundation

/// 动作库不是孤立列表：从周容量缺口、恢复度、最近训练和手头器械里，
/// 给今天挑三个最该练的动作。换一批靠 offset 轮换，不引入随机数，结果可复现。
struct MovePick: Identifiable, Hashable {
    var id: String { move.code }
    let move: MoveItem
    let reason: String
    let score: Double
}

enum TrainingEcosystem {
    /// 每个肌群的周组数目标（接近 10–20 组/周的训练量分配）
    static let weeklyTargets: [String: Int] = [
        "胸": 12, "背": 14, "腿": 16, "肩": 10, "手臂": 8, "核心": 8
    ]

    static func todayPicks(store: TWStore, limit: Int = 3, offset: Int = 0) -> [MovePick] {
        guard limit > 0 else { return [] }
        let available = allMoves.filter { store.canDo($0) && !store.hiddenMoves.contains($0.name) }
        guard !available.isEmpty else { return [] }

        let recovery = TWRecovery.today(store)
        let weekSets = Dictionary(uniqueKeysWithValues: store.weeklyGroupSets().map { ($0.group, $0.sets) })

        // 最近 6 次训练的肌群出现次数：越常出现，越往后排
        var recentGroupCount: [String: Int] = [:]
        let recent = Array(store.sessions.prefix(6))
        for session in recent {
            let names = session.moveNames ?? (session.records ?? []).map(\.move)
            for name in Set(names) {
                guard let move = allMoves.first(where: { $0.name == name }) else { continue }
                recentGroupCount[move.group, default: 0] += 1
            }
        }

        let scored: [(move: MoveItem, score: Double, reason: String)] = available.map { move in
            let done = weekSets[move.group] ?? 0
            let target = weeklyTargets[move.group] ?? 10
            let gap = max(0, target - done)
            var score = Double(gap) * 5.0

            if done >= target { score -= 7 }
            score -= Double(recentGroupCount[move.group] ?? 0) * 4

            if let days = MoveRepository.stats(for: move, store: store).daysSince {
                if days <= 2 { score -= 14 }
                else if days >= 10 { score += 4 }
            }

            if store.favoriteMoves.contains(move.name) { score += 6 }

            if let recovery, recovery.value < 45 {
                if ["胸", "背", "腿"].contains(move.group) { score -= 10 }
                if ["核心", "手臂", "肩"].contains(move.group) { score += 8 }
            } else if let recovery, recovery.value >= 70,
                      ["胸", "背", "腿"].contains(move.group) {
                score += 3
            }

            // 自重动作随时能练，器械受限时优先兜底
            if move.equipment == "自重" { score += 1 }

            let reason: String
            if let recovery, recovery.value < 45, ["核心", "手臂", "肩"].contains(move.group) {
                reason = "恢复 \(recovery.value)，今天轻一点"
            } else if done == 0 {
                reason = "这周\(move.group)还是 0 组"
            } else if gap > 0 {
                reason = "\(move.group)还差 \(gap) 组"
            } else if store.favoriteMoves.contains(move.name) {
                reason = "你收藏的动作"
            } else {
                reason = "今天适合练"
            }
            return (move, score, reason)
        }
        .sorted {
            if abs($0.score - $1.score) > 0.001 { return $0.score > $1.score }
            return $0.move.code < $1.move.code
        }

        guard !scored.isEmpty else { return [] }
        let start = max(0, offset) % scored.count
        let rotated = Array(scored[start...]) + Array(scored[..<start])

        var picks: [MovePick] = []
        var usedGroups = Set<String>()
        // 先保证三个动作不都来自同一个肌群
        for item in rotated where picks.count < limit {
            if usedGroups.contains(item.move.group), picks.count < limit - 1 { continue }
            picks.append(MovePick(move: item.move, reason: item.reason, score: item.score))
            usedGroups.insert(item.move.group)
        }
        // 动作库被器械限制得很窄时，允许同肌群补满
        for item in rotated where picks.count < limit {
            if picks.contains(where: { $0.move.code == item.move.code }) { continue }
            picks.append(MovePick(move: item.move, reason: item.reason, score: item.score))
        }
        return picks
    }
}
