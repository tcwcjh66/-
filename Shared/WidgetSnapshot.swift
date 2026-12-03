import Foundation

/// 主 App 写给小组件的轻量快照。
/// 免费签名拿不到 App Group 时读不到，小组件会自动退回入口模式，不显示假数字。
struct TWWidgetSnapshot: Codable, Equatable {
    var picks: [String] = []
    var weekSets: Int = 0
    var weekTarget: Int = 0
    var updated: Double = 0

    var weekPct: Double {
        guard weekTarget > 0 else { return 0 }
        return min(1, Double(weekSets) / Double(weekTarget))
    }
}

enum TWWidgetStore {
    static let suiteName = "group.com.tiancaiwei.app"
    private static let key = "tw.widget.snapshot.v1"

    static func read() -> TWWidgetSnapshot? {
        guard let d = UserDefaults(suiteName: suiteName),
              let data = d.data(forKey: key),
              let snap = try? JSONDecoder().decode(TWWidgetSnapshot.self, from: data) else { return nil }
        return snap
    }

    static func write(_ snap: TWWidgetSnapshot) {
        guard let d = UserDefaults(suiteName: suiteName),
              let data = try? JSONEncoder().encode(snap) else { return }
        d.set(data, forKey: key)
    }
}
