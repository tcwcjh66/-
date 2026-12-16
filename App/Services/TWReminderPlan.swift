import Foundation

/// 提醒中心的时间表计算：纯函数，方便单测。
/// 所有时间都是「当天第几分钟」（0...1439），区间左闭右开。
enum TWReminderPlan {
    struct Slot: Equatable {
        let hour: Int
        let minute: Int
    }

    /// 从 start 到 end（不含 end），每 every 分钟一个点，最多 16 个，至少 1 个。
    static func slots(start: Int, end: Int, every: Int) -> [Slot] {
        let s = min(1439, max(0, start))
        let step = max(15, every)
        var e = min(1440, max(0, end))
        if e <= s { e = s + step }
        var out: [Slot] = []
        var t = s
        while t < e && out.count < 16 {
            out.append(Slot(hour: t / 60, minute: t % 60))
            t += step
        }
        if out.isEmpty { out.append(Slot(hour: s / 60, minute: s % 60)) }
        return out
    }

    static func hm(_ minutes: Int) -> String {
        let m = ((minutes % 1440) + 1440) % 1440
        return String(format: "%02d:%02d", m / 60, m % 60)
    }

    static let weekdays = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"]
}