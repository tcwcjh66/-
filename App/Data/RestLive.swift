import Foundation

#if canImport(ActivityKit)
import ActivityKit

/// 训练实况：训练一进来就挂一张卡，休息时在同一张卡上切成倒计时。
/// 全程本地起停，不依赖推送服务，也不需要任何 entitlement。
enum TWRestLive {
    /// 当前有没有在跑，避免重复起
    private(set) static var running = false

    private static var active: Activity<TWRestAttributes>? {
        Activity<TWRestAttributes>.activities.first
    }

    /// 接手上一次进程留下的活动。
    /// 进程被杀过之后 running 变回 false，但锁屏上的卡还在 ——
    /// 原来 begin 被「已有活动」挡掉、setProgress 被「没在跑」挡掉，那张卡就永久冻结。
    static func adopt() {
        guard !running else { return }
        if Activity<TWRestAttributes>.activities.first != nil { running = true }
    }

    /// 训练开始：「训练中 · 第 1 组」的常驻卡
    static func begin(plan: String) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        adopt()
        guard active == nil else { return }
        // 训练态也给一个过期时间：万一 App 被删/崩了没收拾，三小时后系统自动收卡
        let state = TWRestAttributes.ContentState(endAt: Date(), total: 0,
                                                  phase: "training", setNo: 1)
        do {
            _ = try Activity.request(
                attributes: TWRestAttributes(plan: plan),
                content: ActivityContent(state: state,
                                         staleDate: Date().addingTimeInterval(3 * 3600)),
                pushType: nil
            )
            running = true
        } catch {
            running = false
        }
    }

    /// 记完一组：把卡上的组号往前推，不打断正在走的休息
    /// - move / kg：当前动作与这一组的重量。锁屏上直接显示「卧推 · 60kg · 第 3 组」，
    ///   不用解锁就知道下一组该上多少。
    static func setProgress(_ setNo: Int, done: Int = 0, total: Int = 0,
                            move: String = "", kg: Double = 0) {
        adopt()
        guard running, let a = active else { return }
        let state = TWRestAttributes.ContentState(endAt: Date(), total: 0,
                                                  phase: "training", setNo: setNo,
                                                  planDone: done, planTotal: total,
                                                  moveNow: move.isEmpty ? nil : move,
                                                  kgNow: kg > 0 ? kg : nil)
        Task { await a.update(ActivityContent(state: state, staleDate: nil)) }
    }

    /// 组间休息：优先复用已有的训练卡，没有就新建一张
    static func start(seconds: Int, move: String, next: String, setNo: Int = 0,
                      done: Int = 0, total: Int = 0, nextKg: Double = 0) {
        guard seconds > 0 else { return }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let state = TWRestAttributes.ContentState(
            endAt: Date().addingTimeInterval(Double(seconds)),
            total: seconds, phase: "rest", setNo: setNo, move: move, next: next,
            nextKg: max(0, nextKg), planDone: done, planTotal: total
        )
        let content = ActivityContent(state: state, staleDate: state.endAt)

        if let a = active {
            running = true
            Task { await a.update(content) }
            return
        }
        do {
            _ = try Activity.request(attributes: TWRestAttributes(plan: ""),
                                     content: content, pushType: nil)
            running = true
        } catch {
            running = false
        }
    }

    static func endAll() {
        running = false
        Task {
            for a in Activity<TWRestAttributes>.activities {
                await a.end(nil, dismissalPolicy: .immediate)
            }
        }
    }
}
#endif
