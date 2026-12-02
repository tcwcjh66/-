import Foundation
import EventKit

/// 把今天的训练写进系统「提醒事项」：开练时建清单，练完自动勾掉。
/// 只用 EventKit 的提醒，不碰 App Group / iCloud / HealthKit，
/// 免费签名（AltStore 自签）下也能正常工作。
enum TWReminders {
    private static let store = EKEventStore()
    private static let listName = "Persist 训练"
    private static let onKey = "tw.reminders.on"
    private static let idsKey = "tw.reminders.ids"

    static var isOn: Bool {
        get { UserDefaults.standard.bool(forKey: onKey) }
        set { UserDefaults.standard.set(newValue, forKey: onKey) }
    }

    /// 申请提醒事项权限。iOS 17 起是「完整访问」那套。
    @discardableResult
    static func requestAccess() async -> Bool {
        if #available(iOS 17.0, *) {
            return (try? await store.requestFullAccessToReminders()) ?? false
        } else {
            return await withCheckedContinuation { (c: CheckedContinuation<Bool, Never>) in
                store.requestAccess(to: .reminder) { ok, _ in c.resume(returning: ok) }
            }
        }
    }

    /// 没有「Persist 训练」就建一个；建不了（比如没有本地账户）就返回 nil，静默跳过
    private static func list() -> EKCalendar? {
        if let c = store.calendars(for: .reminder).first(where: { $0.title == listName }) {
            return c
        }
        let c = EKCalendar(for: .reminder, eventStore: store)
        c.title = listName
        c.source = store.defaultCalendarForNewReminders()?.source
            ?? store.sources.first { $0.sourceType == .local }
        do {
            try store.saveCalendar(c, commit: true)
            return c
        } catch {
            return nil
        }
    }

    /// 开练时调用：先清掉上一轮建的，再按今天的动作重建，晚上 19:00 到期
    static func sync(moves: [String], plan: String = "") {
        guard isOn, !moves.isEmpty else { return }
        Task {
            guard await requestAccess() else { return }
            clear()
            guard let list = list() else { return }
            var ids: [String] = []
            for name in moves.prefix(8) {
                let r = EKReminder(eventStore: store)
                r.calendar = list
                r.title = name
                r.notes = plan.isEmpty ? "Persist 训练" : "Persist · \(plan)"
                var comps = Calendar.current.dateComponents([.year, .month, .day], from: Date())
                comps.hour = 19
                comps.minute = 0
                r.dueDateComponents = comps
                if (try? store.save(r, commit: false)) != nil {
                    ids.append(r.calendarItemIdentifier)
                }
            }
            try? store.commit()
            UserDefaults.standard.set(ids, forKey: idsKey)
        }
    }

    /// 练完：把这一轮建的提醒全部标成已完成
    static func complete() {
        let ids = UserDefaults.standard.stringArray(forKey: idsKey) ?? []
        guard !ids.isEmpty else { return }
        for id in ids {
            guard let r = store.calendarItem(withIdentifier: id) as? EKReminder else { continue }
            r.isCompleted = true
            try? store.save(r, commit: false)
        }
        try? store.commit()
        UserDefaults.standard.removeObject(forKey: idsKey)
    }

    /// 清掉自己建的条目。只动我们存过 id 的那些，不碰用户自己的提醒
    private static func clear() {
        let ids = UserDefaults.standard.stringArray(forKey: idsKey) ?? []
        guard !ids.isEmpty else { return }
        for id in ids {
            guard let r = store.calendarItem(withIdentifier: id) as? EKReminder else { continue }
            try? store.remove(r, commit: false)
        }
        try? store.commit()
        UserDefaults.standard.removeObject(forKey: idsKey)
    }
}
