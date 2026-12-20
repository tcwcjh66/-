import Foundation
import WidgetKit

/// 主 App 侧：把今日推荐和周组数写进 App Group，供小组件读取。
/// 没签名 App Group 时写入会落在本机默认域，小组件读不到，自动显示入口模式。
enum WidgetBridge {
    private static var lastKey = ""
    private static var lastAt: Date = .distantPast

    static func refresh(store: TWStore) {
        // 先把小组件里原地点的补水事件写回主数据，再重算快照
        let pending = TWWidgetStore.drainPendingWater()
        if !pending.isEmpty {
            pending.forEach { store.addWaterML($0) }
            TWLog.add("widget", "小组件原地补水 \(pending.count) 次")
        }
        let picks = TrainingEcosystem.todayPicks(store: store).map(\.move.name)
        let weekSets = store.weeklyGroupSets().reduce(0) { $0 + $1.sets }
        let target = store.weeklyGoal
        // 今日目标 4 项：练了 / 水喝够 / 记过饮食 / 步数到 6000
        let todayKey = DateFormatter.twDay.string(from: Date())
        let trained = store.sessionStart != nil || store.sessions.contains { $0.date == todayKey }
        let waterDone = store.waterML >= store.waterTargetML
        let dietDone = !store.meals.isEmpty
        let stepsDone = store.stepsForDisplay >= 6000
        let goalDone = [trained, waterDone, dietDone, stepsDone].filter { $0 }.count
        let goalTotal = 4
        let steps = store.stepsForDisplay
        let waterML = store.waterML
        let key = "\(picks.joined(separator: "|"))#\(weekSets)#\(target)#\(goalDone)#\(steps)#\(waterML)#\(store.waterTarget)#\(store.cupSize)"
        let now = Date()
        guard key != lastKey || now.timeIntervalSince(lastAt) > 300 else { return }
        lastKey = key
        lastAt = now
        let snap = TWWidgetSnapshot(picks: picks, weekSets: weekSets,
                                    weekTarget: target, updated: now.timeIntervalSince1970,
                                    goalDone: goalDone, goalTotal: goalTotal,
                                    steps: steps, waterML: waterML,
                                    waterCups: store.waterCups, waterTarget: store.waterTarget,
                                    waterTargetML: store.waterTargetML)
        TWWidgetStore.write(snap)
        WidgetCenter.shared.reloadAllTimelines()
    }
}
