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
    static let groups = ["全部", "收藏", "胸", "背", "腿", "肩", "手臂", "核心"]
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
}
