import Foundation
import Combine

#if canImport(ActivityKit)
import ActivityKit

/// 锁屏「息屏岛」的本地起停。和训练实况分开：训练卡负责休息倒计时，
/// 这张卡负责一整天，锁屏和灵动岛都能看到完成度、饮水、训练组数。
enum TWDayLive {
    private static let enabledKey = "tw.dayLive.on"
    private static var active: Activity<TWDayAttributes>? {
        Activity<TWDayAttributes>.activities.first
    }
    private static weak var store: TWStore?
    private static var bag: AnyCancellable?

    static var enabled: Bool {
        UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true
    }

    /// App 启动 / 回前台时调用：接管旧卡，没卡就新建一张。
    static func start(store: TWStore) {
        self.store = store
        guard enabled else {
            end()
            return
        }
        observe(store)
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        if active == nil {
            request()
        } else {
            refresh()
        }
    }

    static func setEnabled(_ on: Bool, store: TWStore) {
        UserDefaults.standard.set(on, forKey: enabledKey)
        self.store = store
        if on {
            start(store: store)
        } else {
            end()
        }
    }

    /// 记水、加餐、记组之后由 store 的 objectWillChange 兜住，不用每个入口手写一遍。
    private static func observe(_ store: TWStore) {
        guard bag == nil else { return }
        bag = store.objectWillChange
            .debounce(for: .seconds(0.8), scheduler: RunLoop.main)
            .sink { _ in refresh() }
    }

    static func refresh() {
        guard enabled, let store = store else { return }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let content = ActivityContent(state: state(from: store), staleDate: endOfDay())
        if let a = active {
            Task { await a.update(content) }
        } else {
            request()
        }
    }

    private static func request() {
        guard enabled, let store = store else { return }
        let content = ActivityContent(state: state(from: store), staleDate: endOfDay())
        do {
            _ = try Activity.request(
                attributes: TWDayAttributes(day: dayKey()),
                content: content,
                pushType: nil
            )
        } catch {
            // 用户关了系统「实时活动」或系统限流时静默失败，不打扰主流程
        }
    }

    static func end() {
        Task {
            for a in Activity<TWDayAttributes>.activities {
                await a.end(nil, dismissalPolicy: .immediate)
            }
        }
    }

    private static func state(from store: TWStore) -> TWDayAttributes.ContentState {
        let rings = [store.ringMove, store.ringExercise, store.ringStand, store.ringHrv]
        let pct = Int(((rings.reduce(0, +) / 4) * 100).rounded())
        let goals = rings.filter { $0 >= 0.995 }.count
        let water = store.waterML
        let target = max(store.waterTargetML, 1)
        let todaySets = store.sessionStart != nil
            ? store.sessionSets
            : (store.sessions.first(where: { $0.date == dayKey() })?.sets ?? 0)

        let message: String
        if store.sessionStart != nil {
            message = "训练中 · 已 \(store.sessionSets) 组"
        } else if water < target {
            message = "再喝 \(target - water) ml 收工"
        } else if goals < 4 {
            message = "还差 \(4 - goals) 项完成今天"
        } else {
            message = "今天四项都亮了"
        }

        return TWDayAttributes.ContentState(
            pct: pct,
            goals: goals,
            water: water,
            waterTarget: target,
            sets: todaySets,
            kcal: Int(store.dietKcal.rounded()),
            message: message,
            updatedAt: Date()
        )
    }

    private static func dayKey() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }

    private static func endOfDay() -> Date {
        let cal = Calendar.current
        let start = cal.startOfDay(for: Date())
        return cal.date(byAdding: .day, value: 1, to: start)?.addingTimeInterval(3600) ?? Date().addingTimeInterval(6 * 3600)
    }
}
#endif
