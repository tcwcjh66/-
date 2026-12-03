import Foundation

/// 动作库不是孤立列表：从恢复度、最近训练和手头器械里挑出今天最该练的三个动作。
struct MovePick: Identifiable, Hashable {
    var id: String { move.name }
    let move: MoveItem
    let reason: String
}

enum TrainingEcosystem {
    static func todayPicks(store: TWStore, limit: Int = 3) -> [MovePick] {
        let available = allMoves.filter { store.canDo($0) }
        guard !available.isEmpty else { return [] }

        let recovery = TWRecovery.today(store)
        let recent = Array(store.sessions.prefix(4))
        var loadByGroup: [String: Int] = [:]
        for session in recent {
            let names = session.moveNames ?? (session.records ?? []).map(\.move)
            for name in Set(names) {
                guard let move = allMoves.first(where: { $0.name == name }) else { continue }
                loadByGroup[move.group, default: 0] += 1
            }
        }

        // 恢复低就先核心/手臂，别把最重的一天塞给身体；否则优先最近没练的肌群。
        let preferredGroups: [String]
        if let recovery, recovery.value < 45 {
            preferredGroups = ["核心", "手臂", "肩"]
        } else {
            preferredGroups = ["胸", "背", "腿", "肩", "手臂", "核心"]
                .sorted { (loadByGroup[$0] ?? 0) < (loadByGroup[$1] ?? 0) }
        }

        var picks: [MovePick] = []
        func add(_ move: MoveItem, _ reason: String) {
            guard picks.count < limit, !picks.contains(where: { $0.move.name == move.name }) else { return }
            picks.append(MovePick(move: move, reason: reason))
        }

        // 收藏优先：这是用户自己投票过的偏好
        if let favorite = store.favoriteMoves.first(where: { name in
            available.contains(where: { $0.name == name })
        }), let move = available.first(where: { $0.name == favorite }) {
            add(move, "你收藏的动作")
        }

        if let recovery, recovery.value < 45, let core = available.first(where: { $0.group == "核心" }) {
            add(core, "恢复 \(recovery.value)，今天别硬顶")
        }

        for group in preferredGroups {
            let pool = available.filter { $0.group == group }
            let compound = pool.first { $0.equipment != "自重" } ?? pool.first
            guard let move = compound else { continue }
            let reason = (loadByGroup[group] ?? 0) == 0
                ? "最近几次没练\(group)，补上"
                : "\(group) 的训练量还不多"
            add(move, reason)
        }

        // 库很小或器械受限时的兜底：至少给满三张卡
        for move in available where picks.count < limit {
            add(move, "今天适合练")
        }
        return picks
    }
}
