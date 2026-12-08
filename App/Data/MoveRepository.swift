import Foundation

/// 动作库的查询入口。视图只描述「筛什么」，具体怎么匹配、怎么排序都收在这里。
struct MoveFilter {
    var group: String = "全部"
    var equipment: String = "全部"
    var query: String = ""
    var favorites: Set<String> = []
}

enum MoveRepository {
    static let all: [MoveItem] = allMoves
    private static let byName: [String: MoveItem] = Dictionary(all.map { ($0.name, $0) },
                                                                uniquingKeysWith: { first, _ in first })
    static let groups = ["全部", "收藏", "胸", "背", "腿", "肩", "手臂", "核心"]

    /// 3D 缩略图只拿得到名字，这里做一次 O(1) 回查。
    static func named(_ name: String) -> MoveItem? { byName[name] }
    static let equipmentOptions = ["全部", "哑铃", "杠铃", "器械", "自重", "弹力带"]

    static func search(_ filter: MoveFilter) -> [MoveItem] {
        let keyword = filter.query.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = all.filter { move in
            if filter.group == "收藏" {
                guard filter.favorites.contains(move.name) else { return false }
            } else if filter.group != "全部", move.group != filter.group {
                return false
            }
            if filter.equipment != "全部", move.equipment != filter.equipment {
                return false
            }
            guard !keyword.isEmpty else { return true }
            return move.name.localizedCaseInsensitiveContains(keyword)
                || move.code.localizedCaseInsensitiveContains(keyword)
                || move.group.contains(keyword)
                || move.equipment.contains(keyword)
                || move.cue.contains(keyword)
        }
        // 收藏置顶，其余保持原库顺序（胸 → 背 → 腿 → 肩 → 手臂 → 核心）
        let favorites = base.filter { filter.favorites.contains($0.name) }
        let rest = base.filter { !filter.favorites.contains($0.name) }
        return favorites + rest
    }

    /// 把「替代动作」那段自由文本拆成能点/能看的真实动作。
    static func alternatives(for move: MoveItem) -> [MoveItem] {
        guard !move.alt.isEmpty else { return [] }
        let separators = CharacterSet(charactersIn: "/、,，")
        let tokens = move.alt.components(separatedBy: separators)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        var output: [MoveItem] = []
        for token in tokens {
            if let exact = all.first(where: { $0.name == token }) {
                if !output.contains(where: { $0.name == exact.name }) { output.append(exact) }
                continue
            }
            if let fuzzy = all.first(where: { $0.name.contains(token) || token.contains($0.name) }),
               !output.contains(where: { $0.name == fuzzy.name }) {
                output.append(fuzzy)
            }
        }
        return output
    }

    static func related(to move: MoveItem, limit: Int = 6) -> [MoveItem] {
        let sameGroup = all.filter { $0.group == move.group && $0.name != move.name }
        let sameGear = all.filter { $0.equipment == move.equipment && $0.group != move.group && $0.name != move.name }
        var output: [MoveItem] = []
        for move in sameGroup + sameGear where !output.contains(where: { $0.name == move.name }) {
            output.append(move)
            if output.count >= limit { break }
        }
        return output
    }

    static func media(for move: MoveItem) -> MoveMedia? {
        MoveMediaLibrary.media(for: move.name)
    }

    /// 单个动作的训练轨迹：上次什么时候练、近 30 天多少组/多少吨、隔了几天。
    static func stats(for move: MoveItem, store: TWStore) -> MoveTrainingStats {
        let code = move.code
        let cutoffDate = Calendar.current.date(byAdding: .day, value: -29, to: Date()) ?? Date()
        let cutoff = DateFormatter.twDay.string(from: cutoffDate)
        var lastDate: String?
        var sets30 = 0
        var tonnage30: Double = 0
        var dates = Set<String>()
        var totalSets = 0
        for session in store.sessions {
            for record in session.records ?? [] where record.warmup != true
                && (record.move == move.name || record.moveCode == code) {
                totalSets += 1
                let day = record.date.isEmpty ? session.date : record.date
                if lastDate == nil || day > (lastDate ?? "") { lastDate = day }
                if day >= cutoff {
                    sets30 += 1
                    tonnage30 += record.weight * Double(record.reps)
                    dates.insert(day)
                }
            }
        }
        var daysSince: Int?
        if let lastDate,
           let date = DateFormatter.twDay.date(from: lastDate) {
            daysSince = Calendar.current.dateComponents([.day],
                                                        from: Calendar.current.startOfDay(for: date),
                                                        to: Calendar.current.startOfDay(for: Date())).day
        }
        return MoveTrainingStats(lastDate: lastDate,
                                 daysSince: daysSince,
                                 sets30: sets30,
                                 tonnage30: tonnage30,
                                 sessions30: dates.count,
                                 totalSets: totalSets)
    }
}

struct MoveTrainingStats {
    let lastDate: String?
    let daysSince: Int?
    let sets30: Int
    let tonnage30: Double
    let sessions30: Int
    let totalSets: Int

    var lastText: String {
        guard let daysSince else { return "还没练过" }
        switch daysSince {
        case 0: return "今天"
        case 1: return "昨天"
        default: return "\(daysSince) 天前"
        }
    }
}
