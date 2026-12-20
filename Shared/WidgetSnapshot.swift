import Foundation

/// 主 App 写给小组件的轻量快照。
/// 免费签名拿不到 App Group 时读不到，小组件会自动退回入口模式，不显示假数字。
struct TWWidgetSnapshot: Codable, Equatable {
    var picks: [String] = []
    var weekSets: Int = 0
    var weekTarget: Int = 0
    var updated: Double = 0

    // 3.105 今日目标卡：训练 / 饮水 / 饮食 / 步数 四项，老快照没有这些字段也能解码。
    var goalDone: Int? = nil
    var goalTotal: Int? = nil
    var steps: Int? = nil
    var waterML: Int? = nil
    var waterCups: Int? = nil
    var waterTarget: Int? = nil
    var waterTargetML: Int? = nil

    var weekPct: Double {
        guard weekTarget > 0 else { return 0 }
        return min(1, Double(weekSets) / Double(weekTarget))
    }

    var goalPct: Double {
        guard let total = goalTotal, total > 0 else { return 0 }
        return min(1, Double(goalDone ?? 0) / Double(total))
    }
}

enum TWWidgetStore {
    static let suiteName = "group.com.tiancaiwei.app"
    private static let key = "tw.widget.snapshot.v1"
    private static let pendingWaterKey = "tw.widget.pendingWater.v1"

    /// 只有拿到 App Group 容器时，小组件里点的「原地记水」才能写回主 App；
    /// 免费签名没有这个 entitlement，自动退回深链入口。
    static var isShared: Bool {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: suiteName) != nil
    }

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

    /// 小组件原地补水：先把快照里的饮水量抬起来，界面立即有反馈；
    /// 同时把事件塞进待同步队列，主 App 下次激活时 drain 并写回精确杯数。
    static func addWaterInPlace(_ ml: Int) {
        guard ml > 0 else { return }
        var snap = read() ?? TWWidgetSnapshot()
        snap.waterML = (snap.waterML ?? 0) + ml
        snap.waterCups = (snap.waterCups ?? 0) + 1
        snap.waterTargetML = snap.waterTargetML ?? 2000
        snap.waterTarget = snap.waterTarget ?? 8
        snap.updated = Date().timeIntervalSince1970
        write(snap)
        guard let d = UserDefaults(suiteName: suiteName) else { return }
        var arr = (d.array(forKey: pendingWaterKey) as? [[String: Any]]) ?? []
        arr.append(["ml": ml, "at": Date().timeIntervalSince1970])
        if arr.count > 40 { arr.removeFirst(arr.count - 40) }
        d.set(arr, forKey: pendingWaterKey)
    }

    /// 主 App 读取并清空小组件待同步的饮水事件，返回每次的毫升数。
    static func drainPendingWater() -> [Int] {
        guard let d = UserDefaults(suiteName: suiteName),
              let arr = d.array(forKey: pendingWaterKey) as? [[String: Any]] else { return [] }
        d.removeObject(forKey: pendingWaterKey)
        return arr.compactMap { ($0["ml"] as? NSNumber)?.intValue }.filter { $0 > 0 }
    }
}
