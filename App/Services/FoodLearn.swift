import Foundation

/// 用户确认过的「读到的字 → 哪款食物」记在本地，下次同一张包装直接命中。
/// 库再全也追不上每个人的零食柜，这一层才是越用越准的关键。
///
/// v2 起每条带次数和最近时间：同一个词被确认三次，说明它真的稳定；
/// 只确认过一次（可能当时手滑）的，分不要给到和确认十次一样高。
enum FoodLearn {
    /// 旧格式：word → foodName（保留读取，用于无痛迁移）
    private static let legacyKey = "tw.foodlearn.v1"
    /// 新格式：word → Entry 的 JSON
    private static let key = "tw.foodlearn.v2"

    struct Entry: Codable, Hashable {
        var food: String
        var count: Int
        var lastAt: Date
    }

    // MARK: - 读写

    private static func load() -> [String: Entry] {
        if let data = UserDefaults.standard.data(forKey: key),
           let map = try? JSONDecoder().decode([String: Entry].self, from: data) {
            return map
        }
        // 从 v1 迁移：老用户的学习记录不能丢
        if let old = UserDefaults.standard.dictionary(forKey: legacyKey) as? [String: String],
           !old.isEmpty {
            var map: [String: Entry] = [:]
            let now = Date()
            for (w, f) in old { map[w] = Entry(food: f, count: 1, lastAt: now) }
            save(map)
            return map
        }
        return [:]
    }

    private static func save(_ map: [String: Entry]) {
        guard let data = try? JSONEncoder().encode(map) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }

    // MARK: - 查询

    /// 给匹配引擎用的「读到的字 → 食物名」
    static func snapshot() -> [String: String] {
        var out: [String: String] = [:]
        for (w, e) in load() { out[w] = e.food }
        return out
    }

    /// 每个词被确认过几次
    static func counts() -> [String: Int] {
        var out: [String: Int] = [:]
        for (w, e) in load() { out[w] = e.count }
        return out
    }

    static func lookup(_ word: String) -> String? {
        load()[word]?.food
    }

    /// 命中分：确认过 1 次给 91，确认 10 次以上给 99。
    /// 原来一律 97 —— 学错一次就永久压过所有精确匹配。
    static func score(_ word: String) -> Double {
        let n = load()[word]?.count ?? 0
        guard n > 0 else { return 0 }
        return min(99, 90 + Double(min(9, n)))
    }

    static var count: Int { load().count }

    /// 学习记录明细，设置页可以逐条删
    static func entries() -> [(word: String, food: String, count: Int, lastAt: Date)] {
        load().map { (word: $0.key, food: $0.value.food, count: $0.value.count, lastAt: $0.value.lastAt) }
            .sorted { $0.lastAt > $1.lastAt }
    }

    // MARK: - 写入

    /// 只在用户真的把这条记进餐食时调用，避免误学
    static func remember(word: String, food: String) {
        let w = word.trimmingCharacters(in: .whitespacesAndNewlines)
        guard w.count >= 2, w.count <= 16, !food.isEmpty else { return }
        var map = load()
        if var old = map[w], old.food == food {
            old.count += 1
            old.lastAt = Date()
            map[w] = old
        } else {
            map[w] = Entry(food: food, count: 1, lastAt: Date())
        }
        // 别让误学无限长：上限 300 条，超出丢最久没用的
        if map.count > 300 {
            let keep = map.sorted { $0.value.lastAt > $1.value.lastAt }.prefix(300)
            map = Dictionary(uniqueKeysWithValues: keep.map { ($0.key, $0.value) })
        }
        save(map)
    }

    /// 删掉一条错学的
    static func forget(_ word: String) {
        var map = load()
        guard map.removeValue(forKey: word) != nil else { return }
        save(map)
    }

    static func forgetAll() {
        UserDefaults.standard.removeObject(forKey: key)
        UserDefaults.standard.removeObject(forKey: legacyKey)
    }
}