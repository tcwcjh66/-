import AppIntents
import Foundation

/// 小组件原地补水：写共享快照 + 待同步队列，不打开 App。
struct QuickWaterIntent: AppIntent {
    static var title: LocalizedStringResource = "快捷记水"
    static var description: IntentDescription = IntentDescription("在小组件里直接加 250 或 300 毫升水。")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "毫升")
    var ml: Int

    init() { ml = 250 }
    init(ml: Int) { self.ml = ml }

    func perform() async throws -> some IntentResult {
        TWWidgetStore.addWaterInPlace(ml)
        return .result()
    }
}

/// 控制中心 / 锁屏入口：打开 App 并直接执行对应深链（记水或开练）。
struct OpenPersistIntent: AppIntent {
    static var title: LocalizedStringResource = "打开 Persist 快捷动作"
    static var description: IntentDescription = IntentDescription("打开 App 并直达记水或训练。")
    static var openAppWhenRun: Bool = true

    @Parameter(title: "路径")
    var route: String

    init() { route = "today" }
    init(route: String) { self.route = route }

    func perform() async throws -> some IntentResult {
        UserDefaults.standard.set(route, forKey: "tw.control.pendingRoute.v1")
        NotificationCenter.default.post(name: Notification.Name("tw.control.route"), object: route)
        return .result()
    }
}
