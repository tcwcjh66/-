import SwiftUI
import Combine

@main
struct TianCaiWeiApp: App {
    @UIApplicationDelegateAdaptor(TWAppDelegate.self) private var appDelegate

    init() {
        TWCrashGuard.install()
        TWCrashGuard.checkLastCrash()
        // 触觉引擎提前预热：不然每个按钮的第一次点击都要等 Taptic 唤醒
        TWHaptic.prepare()
        // 首启把动作和食物塞进系统搜索，之后按库版本决定要不要重建。
        // 900 多条一次编会拖慢冷启动，等首帧出来 3 秒再放到后台跑。
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            TWSpotlight.indexIfNeeded()
        }
    }

    @StateObject private var store = TWStore.shared
    @StateObject private var theme = TWThemeManager.shared
    @Environment(\.scenePhase) private var scenePhase
    /// 前台每 5 分钟把当下数值写进今天这一格，这样没训练的日子图里也有点
    private let ticker = Timer.publish(every: 300, on: .main, in: .common).autoconnect()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environmentObject(store.live)
                .tint(theme.current.brand)
                .onAppear {
                    PhoneLink.shared.store = store
                    PhoneLink.shared.pushToWatch()
                    // 训练没结算就重进 App 时不要把喝水/称重提醒重新排上，
                    // 否则「训练中撤掉提醒」在冷启动后会被无声复活
                    if store.sessionStart != nil || store.pendingSession != nil {
                        TWNotify.suspendForTraining()
                    } else {
                        TWNotify.reschedule()
                    }
                    // 免费签名 7 天，第 5 天提醒重装；中途重签过会自动重算
                    let install = TWSideload.touch()
                    TWNotify.scheduleExpiry(installAt: install)
                    // 14 天没导出就提醒一次，别等重装才发现没备份
                    TWNotify.scheduleBackup(
                        lastExport: TWStore.lastExportAt,
                        hasData: !store.sessions.isEmpty || !store.meals.isEmpty
                            || !store.weightLogs.isEmpty || !store.logs.isEmpty)
                    // 智能提醒：训练日提前两小时、断练三天、周日还差几次
                    TWNotify.rescheduleSmart(
                        planWeekdays: store.reminderWeekdays,
                        gapDays: store.gapDays(),
                        weeklyDone: store.weeklyDone(),
                        weeklyGoal: store.weeklyGoal,
                        trainMinute: TWNotify.trainMinute,
                        hasData: !store.sessions.isEmpty)
                    StepLive.shared.bind(store)
                    StepLive.shared.start()
                    store.rollIfNewDay()
                    store.upsertToday()
                }
                .onReceive(ticker) { _ in
                    guard scenePhase == .active else { return }
                    store.upsertToday()
                }
                .onChange(of: scenePhase) { _, phase in
                    // 回到前台：补一次历史 + 确保实时推送在跑
                    if phase == .active {
                        store.rollIfNewDay()
                        store.upsertToday()
                        StepLive.shared.start()
                        StepLive.shared.refresh()
                    }
                    else if phase == .background {
                        // 走之前把这天的最终步数落盘，否则切后台后的步数就丢了
                        store.upsertToday()
                        StepLive.shared.stop()
                    }
                }
        }
    }
}
