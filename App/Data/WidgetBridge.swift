import Foundation
import WidgetKit

/// 主 App 侧：把今日推荐和周组数写进 App Group，供小组件读取。
/// 没签名 App Group 时写入会落在本机默认域，小组件读不到，自动显示入口模式。
enum WidgetBridge {
    private static var lastKey = ""
    private static var lastAt: Date = .distantPast

    static func refresh(store: TWStore) {
        let picks = TrainingEcosystem.todayPicks(store: store).map(\.move.name)
        let weekSets = store.weeklyGroupSets().reduce(0) { $0 + $1.sets }
        let target = store.weeklyGoal
        let key = "\(picks.joined(separator: "|"))#\(weekSets)#\(target)"
        let now = Date()
        guard key != lastKey || now.timeIntervalSince(lastAt) > 300 else { return }
        lastKey = key
        lastAt = now
        let snap = TWWidgetSnapshot(picks: picks, weekSets: weekSets,
                                    weekTarget: target, updated: now.timeIntervalSince1970)
        TWWidgetStore.write(snap)
        WidgetCenter.shared.reloadAllTimelines()
    }
}
