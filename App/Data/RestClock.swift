import Foundation
import Combine

/// 组间休息的轻量镜像：训练页自己仍然管计时，
/// 这里只把剩余秒数同步给 RootView，好让底部导航上方浮一条迷你计时条。
/// 不持有任何训练数据，切页时由训练页负责收掉。
final class TWRestClock: ObservableObject {
    static let shared = TWRestClock()

    @Published private(set) var active = false
    @Published private(set) var remain = 0
    @Published private(set) var total = 0
    @Published private(set) var move = ""
    @Published private(set) var next = ""

    private var timer: Timer?
    /// 训练页离开后由这里接管倒计时，切到饮食/身体也不中断
    private var detached = false

    private init() {}

    var clock: String {
        String(format: "%d:%02d", max(0, remain) / 60, max(0, remain) % 60)
    }

    func show(remain: Int, total: Int, move: String, next: String) {
        self.remain = max(0, remain)
        self.total = max(0, total)
        self.move = move
        self.next = next
        active = true
        startTimerIfNeeded()
    }

    func tick(remain: Int) {
        guard active else { return }
        self.remain = max(0, remain)
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        guard active else { return }
        active = false
        remain = 0
        total = 0
        move = ""
        next = ""
    }

    /// 训练页出现：本地计时接管，避免双跳
    func attach() {
        detached = false
        timer?.invalidate()
        timer = nil
    }

    /// 训练页离开：全局计时接管
    func detach() {
        detached = true
        startTimerIfNeeded()
    }

    private func startTimerIfNeeded() {
        guard active, detached, timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            self?.step()
        }
    }

    private func step() {
        guard active else {
            timer?.invalidate()
            timer = nil
            return
        }
        if remain > 0 {
            remain -= 1
        }
        if remain <= 0 {
            let wasActive = active
            stop()
            if wasActive {
                NotificationCenter.default.post(name: .twRestFinished, object: nil)
            }
        }
    }
}

extension Notification.Name {
    /// 点底部迷你计时条：让训练页滚到完整计时卡
    static let twRestScroll = Notification.Name("tw.rest.scroll")
    /// 点迷你计时条右侧「跳过」：结束这次组间休息
    static let twRestSkip = Notification.Name("tw.rest.skip")
    /// 离开训练页后倒计时归零；由根视图负责响铃和收掉实况
    static let twRestFinished = Notification.Name("tw.rest.finished")
}
