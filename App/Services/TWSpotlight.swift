import Foundation
import CoreSpotlight
import UniformTypeIdentifiers

/// 把动作和食物塞进系统搜索：桌面下拉搜「卧推」「蜜雪」，不用先开 App。
/// 免费签名可用，不需要任何 entitlement。
enum TWSpotlight {
    static let domain = "com.tiancaiwei.spotlight"
    private static let versionKey = "tw.spotlight.version"
    private static let countKey = "tw.spotlight.count"

    /// 运行状态页要显示「已索引多少条」
    static var indexedCount: Int {
        UserDefaults.standard.integer(forKey: countKey)
    }

    static func indexIfNeeded(force: Bool = false) {
        // 版本号里带上库规模：库里增删条目时会自动重建
        let version = "v4-\(FoodBase.items.count)-\(allMoves.count)-\(planTemplates.count)"
        if !force, UserDefaults.standard.string(forKey: versionKey) == version { return }
        UserDefaults.standard.set(version, forKey: versionKey)

        let moves = allMoves
        let foods = FoodBase.items
        let plans = planTemplates

        DispatchQueue.global(qos: .utility).async {
            var items: [CSSearchableItem] = []

            for m in moves {
                let a = CSSearchableItemAttributeSet(contentType: .text)
                a.title = m.name
                a.contentDescription = "\(m.group) · \(m.equipment) · \(m.pr)"
                a.keywords = [m.name, m.group, m.equipment, "动作"]
                items.append(CSSearchableItem(uniqueIdentifier: "move:\(m.name)",
                                              domainIdentifier: domain,
                                              attributeSet: a))
            }

            for f in foods {
                let a = CSSearchableItemAttributeSet(contentType: .text)
                a.title = f.name
                a.contentDescription = f.macroLine
                a.keywords = [f.name, f.group] + (f.brand.isEmpty ? [] : [f.brand])
                items.append(CSSearchableItem(uniqueIdentifier: "food:\(f.name)",
                                              domainIdentifier: domain,
                                              attributeSet: a))
            }

            for p in plans {
                let a = CSSearchableItemAttributeSet(contentType: .text)
                a.title = p.name
                let days = p.days.map { "\($0.title)" }.joined(separator: " / ")
                a.contentDescription = "\(p.days.count) 天 · \(days)"
                a.keywords = [p.name, "训练计划", "计划"] + p.days.map { $0.title }
                items.append(CSSearchableItem(uniqueIdentifier: "plan:\(p.name)",
                                              domainIdentifier: domain,
                                              attributeSet: a))
            }

            // 分批写入，并且等上一批回调再写下一批：
            // 原来 900 多条一口气发 5 个异步请求，索引服务会静默丢掉后面的
            let index = CSSearchableIndex.default()
            // 先清空本域旧条目：方案改名、动作删除后不会留下搜得到但点不开的幽灵
            index.deleteSearchableItems(withDomainIdentifiers: [domain]) { _ in
                write(items, to: index, from: 0)
            }
        }
    }

    /// 逐批写入，全部完成后再记数量
    private static func write(_ items: [CSSearchableItem], to index: CSSearchableIndex, from start: Int) {
        guard start < items.count else {
            UserDefaults.standard.set(items.count, forKey: countKey)
            return
        }
        let end = min(start + 200, items.count)
        let part = Array(items[start..<end])
        index.indexSearchableItems(part) { _ in
            write(items, to: index, from: end)
        }
    }
}
