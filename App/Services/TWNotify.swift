import Foundation
import UserNotifications
import AudioToolbox

/// 本地提醒：喝水 / 训练 / 称重 / 睡前记录。
/// 全部用 UNCalendarNotificationTrigger 每天重复，不联网、不需要任何 entitlement。
enum TWNotify {
    enum Kind: String, CaseIterable, Identifiable {
        case water, sit, train, weigh, sleep, weekly

        var id: String { rawValue }

        var label: String {
            switch self {
            case .water: return "喝水"
            case .sit: return "久坐提醒"
            case .train: return "训练"
            case .weigh: return "称体重"
            case .sleep: return "睡前记录"
            case .weekly: return "周报"
            }
        }

        var icon: String {
            switch self {
            case .water: return "drop.fill"
            case .sit: return "figure.walk"
            case .train: return "figure.strengthtraining.traditional"
            case .weigh: return "scalemass.fill"
            case .sleep: return "moon.zzz.fill"
            case .weekly: return "doc.text.image"
            }
        }

        var detail: String {
            switch self {
            case .water:
                return "每天 \(TWReminderPlan.hm(TWNotify.waterStart))–\(TWReminderPlan.hm(TWNotify.waterEnd)) · 每 \(TWNotify.waterEvery / 60) 小时"
            case .sit:
                return "每天 \(TWReminderPlan.hm(TWNotify.sitStart))–\(TWReminderPlan.hm(TWNotify.sitEnd)) · 每 \(TWNotify.sitEvery) 分钟"
            case .train: return "每天 \(TWReminderPlan.hm(TWNotify.trainMinute))"
            case .weigh: return "每天 07:30"
            case .sleep: return "每天 \(TWReminderPlan.hm(TWNotify.sleepMinute))"
            case .weekly: return "每\(TWReminderPlan.weekdays[TWNotify.weeklyWeekday]) \(TWReminderPlan.hm(TWNotify.weeklyMinute))"
            }
        }

        var body: String {
            switch self {
            case .water: return "端起杯子喝几口。今天的水还差多少？"
            case .sit: return "起来走两分钟，肩颈和腰都松一下。"
            case .train: return "15 分钟也能补一组，练完记得点结束。"
            case .weigh: return "空腹上秤，记一笔体重，趋势才有意义。"
            case .sleep: return "记下今晚的睡眠，明天能看到恢复情况。"
            case .weekly: return "上周练了几次、容量涨没涨，点开看一眼。"
            }
        }
    }

    // MARK: - 提醒中心配置（全部存 UserDefaults，本地触发，不联网）

    private static func int(_ key: String, _ def: Int) -> Int {
        let v = UserDefaults.standard.object(forKey: key) as? NSNumber
        return v?.intValue ?? def
    }

    private static func setInt(_ key: String, _ v: Int) {
        UserDefaults.standard.set(min(1439, max(0, v)), forKey: key)
    }

    static var waterStart: Int { int("tw.remind.water.start", 8 * 60) }
    static var waterEnd: Int { int("tw.remind.water.end", 22 * 60) }
    static var waterEvery: Int { max(60, int("tw.remind.water.every", 120)) }
    static var sitStart: Int { int("tw.remind.sit.start", 9 * 60) }
    static var sitEnd: Int { int("tw.remind.sit.end", 18 * 60) }
    static var sitEvery: Int { max(30, int("tw.remind.sit.every", 90)) }
    static var trainMinute: Int { int("tw.remind.train.min", 19 * 60) }
    static var sleepMinute: Int { int("tw.remind.sleep.min", 22 * 60 + 30) }
    static var weeklyWeekday: Int { min(7, max(1, int("tw.remind.weekly.weekday", 2))) }
    static var weeklyMinute: Int { int("tw.remind.weekly.min", 9 * 60) }

    static func setWaterStart(_ v: Int) { setInt("tw.remind.water.start", v) }
    static func setWaterEnd(_ v: Int) { setInt("tw.remind.water.end", v) }
    static func setWaterEvery(_ v: Int) { UserDefaults.standard.set(max(60, v), forKey: "tw.remind.water.every") }
    static func setSitStart(_ v: Int) { setInt("tw.remind.sit.start", v) }
    static func setSitEnd(_ v: Int) { setInt("tw.remind.sit.end", v) }
    static func setSitEvery(_ v: Int) { UserDefaults.standard.set(max(30, v), forKey: "tw.remind.sit.every") }
    static func setTrainMinute(_ v: Int) { setInt("tw.remind.train.min", v) }
    static func setSleepMinute(_ v: Int) { setInt("tw.remind.sleep.min", v) }
    static func setWeeklyWeekday(_ v: Int) { UserDefaults.standard.set(min(7, max(1, v)), forKey: "tw.remind.weekly.weekday") }
    static func setWeeklyMinute(_ v: Int) { setInt("tw.remind.weekly.min", v) }

    /// 免费签名到期提醒：第 5 天 09:00。默认开。
    static var isExpiryOn: Bool {
        let v = UserDefaults.standard.object(forKey: "tw.remind.expiry.on") as? NSNumber
        return v?.boolValue ?? true
    }

    static func setExpiryOn(_ on: Bool) {
        UserDefaults.standard.set(on, forKey: "tw.remind.expiry.on")
    }

    // MARK: 今日暂停 & 喝水跳过一次

    private static let pausedDayKey = "tw.remind.paused.day"
    private static let waterSkipKey = "tw.remind.water.skip.v1"

    /// 暂停今天剩下所有定时提醒，明天自动恢复。
    static var isPausedToday: Bool {
        UserDefaults.standard.string(forKey: pausedDayKey) == DateFormatter.twDay.string(from: Date())
    }

    static func setPausedToday(_ on: Bool) {
        if on {
            UserDefaults.standard.set(DateFormatter.twDay.string(from: Date()), forKey: pausedDayKey)
        } else {
            UserDefaults.standard.removeObject(forKey: pausedDayKey)
        }
        reschedule()
    }

    /// 记录饮水后把今天下一个喝水时间点跳过；次日自动恢复。
    /// 用 "日期:索引,索引" 存，最多记最近两个，避免一次性通知超过系统 64 条上限。
    private static var skippedWaterToday: [Int] {
        guard let raw = UserDefaults.standard.string(forKey: waterSkipKey) else { return [] }
        let parts = raw.split(separator: ":", maxSplits: 1).map(String.init)
        guard parts.count == 2, parts[0] == DateFormatter.twDay.string(from: Date()) else { return [] }
        return parts[1].split(separator: ",").compactMap { Int($0) }
    }

    static func skipNextWaterSlot(now: Date = Date()) {
        guard isOn(.water), !isPausedToday else { return }
        let c = Calendar.current.dateComponents([.hour, .minute], from: now)
        let minute = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        let skipped = skippedWaterToday
        guard let idx = TWReminderPlan.nextSlotIndex(slots: waterSlots, afterMinute: minute,
                                                     skipped: Set(skipped)) else { return }
        let kept = Array((skipped + [idx]).suffix(2))
        let value = DateFormatter.twDay.string(from: Date()) + ":" + kept.map(String.init).joined(separator: ",")
        UserDefaults.standard.set(value, forKey: waterSkipKey)
        reschedule()
    }

    static var waterSlots: [TWReminderPlan.Slot] {
        TWReminderPlan.slots(start: waterStart, end: waterEnd, every: waterEvery)
    }

    static var sitSlots: [TWReminderPlan.Slot] {
        TWReminderPlan.slots(start: sitStart, end: sitEnd, every: sitEvery)
    }

    private static func key(_ k: Kind) -> String { "tw.notif." + k.rawValue }

    /// 喝水提醒的请求 ID，供「已喝一杯」时清掉通知中心里那条
    static var waterIDs: [String] { (0..<16).map { "tw.notif.req.water-\($0)" } }

    static func isOn(_ k: Kind) -> Bool {
        UserDefaults.standard.bool(forKey: key(k))
    }

    static func set(_ k: Kind, _ on: Bool) {
        UserDefaults.standard.set(on, forKey: key(k))
    }

    static func anyOn() -> Bool {
        Kind.allCases.contains { isOn($0) }
    }

    /// 申请通知权限；已拒绝就返回 false，界面据此提示去系统设置里打开。
    @discardableResult
    static func requestPermission() async -> Bool {
        let c = UNUserNotificationCenter.current()
        let settings = await c.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return true
        case .denied:
            return false
        case .notDetermined:
            return (try? await c.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        @unknown default:
            return false
        }
    }

    static func denied() async -> Bool {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        return settings.authorizationStatus == .denied
    }

    /// 按当前开关重排全部提醒。改开关后调一次，App 启动也调一次。
    /// 训练进行中：喝水、称重这类定时提醒先撤掉，别在组间轰炸
    static func suspendForTraining() {
        let ids = configIDs
        guard !ids.isEmpty else { return }
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids)
    }

    /// 练完把撤掉的提醒按原样排回来
    static func resumeAfterTraining() {
        reschedule()
    }

    static func reschedule() {
        registerCategories()
        let c = UNUserNotificationCenter.current()
        c.removePendingNotificationRequests(withIdentifiers: configIDs)
        guard anyOn(), !isPausedToday else { return }

        if isOn(.water) {
            let skipped = Set(skippedWaterToday)
            for (i, slot) in waterSlots.enumerated() {
                if skipped.contains(i) {
                    // 今天这一次跳过；接着 7 天用一次性通知补上，下次打开 App 会恢复成重复通知
                    for day in 1...7 {
                        addOnce(id: "water-skip-\(i)-\(day)", kind: .water,
                                hour: slot.hour, minute: slot.minute, dayOffset: day)
                    }
                } else {
                    add(id: "water-\(i)", kind: .water, hour: slot.hour, minute: slot.minute)
                }
            }
        }
        if isOn(.sit) {
            for (i, slot) in sitSlots.enumerated() {
                add(id: "sit-\(i)", kind: .sit, hour: slot.hour, minute: slot.minute)
            }
        }
        if isOn(.train) {
            add(id: "train", kind: .train, hour: trainMinute / 60, minute: trainMinute % 60)
        }
        if isOn(.weigh) { add(id: "weigh", kind: .weigh, hour: 7, minute: 30) }
        if isOn(.sleep) {
            add(id: "sleep", kind: .sleep, hour: sleepMinute / 60, minute: sleepMinute % 60)
        }
        if isOn(.weekly) {
            add(id: "weekly", kind: .weekly, hour: weeklyMinute / 60,
                minute: weeklyMinute % 60, weekday: weeklyWeekday)
        }
    }

    // MARK: - 锁屏按钮

    static let waterCategory = "TW_WATER"
    static let trainCategory = "TW_TRAIN"
    static let restCategory = "TW_REST"
    private static var restIDs: [String] { [restID] }

    /// 注册带按钮的通知分类，锁屏上能直接处理，不用先解锁
    static func registerCategories() {
        // 锁屏上直接记，不强制先解锁（同文件上方的注释一直是这么写的，实现却挂了这个选项）
        let drank = UNNotificationAction(identifier: "TW_WATER_DONE", title: "已喝一杯",
                                         options: [])
        let later = UNNotificationAction(identifier: "TW_WATER_SNOOZE", title: "20 分钟后", options: [])
        let water = UNNotificationCategory(identifier: waterCategory,
                                           actions: [drank, later],
                                           intentIdentifiers: [], options: [])
        let skip = UNNotificationAction(identifier: "TW_TRAIN_SKIP", title: "今天不练", options: [])
        let tomorrow = UNNotificationAction(identifier: "TW_TRAIN_TOMORROW", title: "推迟到明天", options: [])
        let start = UNNotificationAction(identifier: "TW_TRAIN_START", title: "现在开始", options: [.foreground])
        let train = UNNotificationCategory(identifier: trainCategory,
                                           actions: [start, skip, tomorrow],
                                           intentIdentifiers: [], options: [])
        let again = UNNotificationAction(identifier: "TW_REST_AGAIN", title: "再歇 30 秒", options: [])
        let next = UNNotificationAction(identifier: "TW_REST_NEXT", title: "开始下一组", options: [.foreground])
        let rest = UNNotificationCategory(identifier: restCategory,
                                          actions: [again, next], intentIdentifiers: [], options: [])
        UNUserNotificationCenter.current().setNotificationCategories([water, train, rest])
    }

    private static func add(id: String, kind: Kind, hour: Int, minute: Int, weekday: Int? = nil) {
        let content = UNMutableNotificationContent()
        content.title = kind.label
        content.body = kind.body
        content.sound = .default
        if kind == .water { content.categoryIdentifier = waterCategory }
        if kind == .train { content.categoryIdentifier = trainCategory }
        var comps = DateComponents()
        comps.hour = hour
        comps.minute = minute
        if let weekday { comps.weekday = weekday }
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: "tw.notif.req." + id, content: content, trigger: trigger)
        )
    }

    private static func addOnce(id: String, kind: Kind, hour: Int, minute: Int, dayOffset: Int) {
        let cal = Calendar.current
        guard let day = cal.date(byAdding: .day, value: dayOffset, to: cal.startOfDay(for: Date())),
              let fire = cal.date(bySettingHour: hour, minute: minute, second: 0, of: day),
              fire.timeIntervalSinceNow > 1 else { return }
        let content = UNMutableNotificationContent()
        content.title = kind.label
        content.body = kind.body
        content.sound = .default
        if kind == .water { content.categoryIdentifier = waterCategory }
        if kind == .train { content.categoryIdentifier = trainCategory }
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: fire.timeIntervalSinceNow, repeats: false)
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: "tw.notif.req." + id, content: content, trigger: trigger)
        )
    }

    /// 提醒中心可配置的定时（喝水/久坐/训练/称重/睡前/周报）与喝水跳过的补发。
    private static var configIDs: [String] {
        var ids: [String] = []
        for i in 0..<16 {
            ids.append("tw.notif.req.water-\(i)"); ids.append("tw.notif.req.sit-\(i)")
            for d in 1...7 { ids.append("tw.notif.req.water-skip-\(i)-\(d)") }
        }
        ids += ["tw.notif.req.train", "tw.notif.req.weigh", "tw.notif.req.sleep", "tw.notif.req.weekly"]
        return ids
    }

    private static func allIDs() -> [String] {
        var ids = configIDs
        // 下面这些以前只 add 从不 remove，会一直挂在通知中心
        ids += [waterSnoozeID, restAgainID, restID, backupID, expiryID, overtimeID]
        for w in 1...7 { ids.append(smartPlanPrefix + "\(w)") }
        ids += [smartGapID, smartWeekID]
        return ids
    }

    /// 一次性全清（退出登录、重置数据这类场景用）
    static func clearAll() {
        let c = UNUserNotificationCenter.current()
        c.removePendingNotificationRequests(withIdentifiers: allIDs())
        c.removeDeliveredNotifications(withIdentifiers: allIDs())
    }

    /// 通知中心里已经弹出来的那条也收掉：
    /// 点了「已喝一杯」还挂着一条「喝水」很怪
    static func clearDelivered(_ ids: [String]) {
        guard !ids.isEmpty else { return }
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ids)
    }

    // MARK: - 备份提醒

    private static let backupID = "tw.notif.req.backup"
    private static let nudgeKey = "tw.backupNudged.v1"

    /// 超过 14 天没导出，明天 9:00 提醒一次；7 天内不重复骚扰。
    static func scheduleBackup(lastExport: Date?, hasData: Bool) {
        let c = UNUserNotificationCenter.current()
        c.removePendingNotificationRequests(withIdentifiers: [backupID])
        guard hasData else { return }

        let days: Int
        if let d = lastExport {
            days = Int(floor(max(0, Date().timeIntervalSince(d)) / 86400))
        } else {
            days = 999
        }
        guard days >= 14 else { return }

        let nudged = UserDefaults.standard.double(forKey: nudgeKey)
        if nudged > 0, Date().timeIntervalSince1970 - nudged < 7 * 86400 { return }

        let cal = Calendar.current
        var at = cal.dateComponents([.year, .month, .day], from: Date())
        at.hour = 9
        at.minute = 0
        guard let today9 = cal.date(from: at),
              let fire = cal.date(byAdding: .day, value: 1, to: today9) else { return }

        let content = UNMutableNotificationContent()
        content.title = "该备份了"
        content.body = days == 999
            ? "还没导出过。设置 → 数据 → 导出全部数据，存一份 JSON 到「文件」，重装时能一键恢复。"
            : "上次导出是 \(days) 天前。导一份 JSON 到「文件」，万一重装失败也捡得回来。"
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(
            timeInterval: max(60, fire.timeIntervalSinceNow), repeats: false)
        c.add(UNNotificationRequest(identifier: backupID, content: content, trigger: trigger))
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: nudgeKey)
    }

    static func cancelBackup() {
        UNUserNotificationCenter.current()
            .removePendingNotificationRequests(withIdentifiers: [backupID])
    }

    // MARK: - 签名到期

    private static let expiryID = "tw.notif.req.expiry"

    /// 第 5 天 9:00 推一次「该重装了」。一次性通知，不重复。
    static func scheduleExpiry(installAt: Date) {
        let c = UNUserNotificationCenter.current()
        c.removePendingNotificationRequests(withIdentifiers: [expiryID])
        guard isExpiryOn else { return }
        let cal = Calendar.current
        var day = cal.dateComponents([.year, .month, .day], from: installAt)
        day.hour = 0
        day.minute = 0
        guard let base = cal.date(from: day),
              let fire = cal.date(byAdding: .day, value: 5, to: base) else { return }
        var at = cal.dateComponents([.year, .month, .day], from: fire)
        at.hour = 9
        at.minute = 0
        guard let fireDate = cal.date(from: at), fireDate > Date() else { return }

        let content = UNMutableNotificationContent()
        content.title = "免费签名还剩 2 天"
        content.body = "这次安装到第 5 天了。连数据线用 Sideloadly 重装一遍就行，记录都在，不会丢。"
        content.sound = .default
        let trigger = UNCalendarNotificationTrigger(dateMatching: at, repeats: false)
        c.add(UNNotificationRequest(identifier: expiryID, content: content, trigger: trigger))
    }

    static func cancelExpiry() {
        UNUserNotificationCenter.current()
            .removePendingNotificationRequests(withIdentifiers: [expiryID])
    }

    // MARK: - 智能提醒（按真实节奏重排，每次打开 App 刷一遍）

    private static let smartPlanPrefix = "tw.notif.req.smart.plan."
    private static let smartGapID = "tw.notif.req.smart.gap"
    private static let smartWeekID = "tw.notif.req.smart.week"

    /// 训练日提前两小时、断练三天、周日还差几次。
    /// 这三条都跟着真实数据走，不用用户再手动设一遍。
    static func rescheduleSmart(planWeekdays: Set<Int>,
                                gapDays: Int,
                                weeklyDone: Int,
                                weeklyGoal: Int,
                                trainMinute: Int = 19 * 60,
                                hasData: Bool) {
        let c = UNUserNotificationCenter.current()
        var old: [String] = []
        for w in 1...7 { old.append(smartPlanPrefix + "\(w)") }
        old += [smartGapID, smartWeekID]
        c.removePendingNotificationRequests(withIdentifiers: old)

        guard hasData, !isPausedToday else { return }

        // 训练日：按设置的训练时间提前两小时
        let tm = min(1439, max(0, trainMinute))
        let fireTotal = (tm - 120 + 1440) % 1440
        for w in planWeekdays {
            let content = UNMutableNotificationContent()
            content.title = "今天排了训练"
            content.body = "两小时后开始（\(TWReminderPlan.hm(tm))）。先把动作过一遍，组间别拖太长。"
            content.sound = .default
            var comps = DateComponents()
            comps.weekday = w
            comps.hour = fireTotal / 60
            comps.minute = fireTotal % 60
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
            c.add(UNNotificationRequest(identifier: smartPlanPrefix + "\(w)",
                                        content: content, trigger: trigger))
        }

        // 断练：明天 19:30 一次性提醒
        if gapDays >= 3 && gapDays < 999 {
            let content = UNMutableNotificationContent()
            content.title = "已经 \(gapDays) 天没练"
            content.body = "哪怕二十分钟，两组深蹲加一组俯卧撑也算续上。"
            content.sound = .default
            let trigger = UNTimeIntervalNotificationTrigger(
                timeInterval: secondsUntilTomorrow(hour: 19, minute: 30), repeats: false)
            c.add(UNNotificationRequest(identifier: smartGapID, content: content, trigger: trigger))
        }

        // 周日 18:00 提醒本周还差几次（已达标就不排）
        if weeklyDone < weeklyGoal {
            let content = UNMutableNotificationContent()
            content.title = "本周还差 \(weeklyGoal - weeklyDone) 次"
            content.body = "今天是这周最后一天，补一次这周就完整了。"
            content.sound = .default
            var comps = DateComponents()
            comps.weekday = 1
            comps.hour = 18
            comps.minute = 0
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
            c.add(UNNotificationRequest(identifier: smartWeekID, content: content, trigger: trigger))
        }
    }

    private static func secondsUntilTomorrow(hour: Int, minute: Int) -> TimeInterval {
        let cal = Calendar.current
        guard let tomorrow = cal.date(byAdding: .day, value: 1, to: Date()) else { return 3600 }
        var comps = cal.dateComponents([.year, .month, .day], from: tomorrow)
        comps.hour = hour
        comps.minute = minute
        guard let at = cal.date(from: comps) else { return 3600 }
        return max(60, at.timeIntervalSinceNow)
    }

    // MARK: - 训练忘结束

    private static let overtimeID = "tw.notif.req.sessionOvertime"

    /// 开练后排一条 2 小时的一次性提醒；正常结束会撤掉。
    static func scheduleSessionOvertime(after sec: Int = 2 * 60 * 60) {
        let c = UNUserNotificationCenter.current()
        c.removePendingNotificationRequests(withIdentifiers: [overtimeID])
        let content = UNMutableNotificationContent()
        content.title = "还在练吗？"
        content.body = "这次训练已经 2 小时了。练完点一下「结束」，别让记录和锁屏卡一直挂着。"
        content.sound = .default
        content.categoryIdentifier = trainCategory
        content.userInfo = ["route": "train"]
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(60, Double(sec)), repeats: false)
        c.add(UNNotificationRequest(identifier: overtimeID, content: content, trigger: trigger))
    }

    static func cancelSessionOvertime() {
        UNUserNotificationCenter.current()
            .removePendingNotificationRequests(withIdentifiers: [overtimeID])
        UNUserNotificationCenter.current()
            .removeDeliveredNotifications(withIdentifiers: [overtimeID])
    }

    // MARK: - 组间休息

    private static let restID = "tw.notif.req.rest"
    private static let restAgainID = "tw.notif.req.rest.again"
    private static let waterSnoozeID = "tw.notif.req.water.snooze"

    /// 开始休息时约一条一次性通知：锁屏、切后台、App 被杀都能响。
    static func scheduleRest(after sec: Int, move: String) {
        let c = UNUserNotificationCenter.current()
        c.removePendingNotificationRequests(withIdentifiers: [restID])
        guard sec > 0 else { return }

        let content = UNMutableNotificationContent()
        content.title = "休息结束"
        content.body = move.isEmpty ? "该下一组了。" : "\(move) 的休息结束了，该下一组。"
        content.sound = .default
        content.categoryIdentifier = restCategory
        content.interruptionLevel = .active
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, Double(sec)), repeats: false)
        c.add(UNNotificationRequest(identifier: restID, content: content, trigger: trigger))
    }

    static func cancelRest() {
        UNUserNotificationCenter.current()
            .removePendingNotificationRequests(withIdentifiers: [restID])
        UNUserNotificationCenter.current()
            .removeDeliveredNotifications(withIdentifiers: [restID])
    }

    /// 通知按钮「20 分钟后」：推迟的那一杯，20 分钟之后再弹一次
    static func scheduleWaterSnooze(after sec: Int = 20 * 60) {
        let c = UNUserNotificationCenter.current()
        c.removePendingNotificationRequests(withIdentifiers: [waterSnoozeID])
        let content = UNMutableNotificationContent()
        content.title = "该喝水了"
        content.body = "刚才推迟的那一杯，现在补上。"
        content.sound = .default
        content.categoryIdentifier = waterCategory
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(30, Double(sec)), repeats: false)
        c.add(UNNotificationRequest(identifier: waterSnoozeID, content: content, trigger: trigger))
    }

    /// 通知按钮「再歇 30 秒」：刚才那条也带上休息按钮，别让第二次变成只能点开 App
    static func scheduleRestAgain(after sec: Int = 30) {
        let c = UNUserNotificationCenter.current()
        c.removePendingNotificationRequests(withIdentifiers: [restAgainID])
        let content = UNMutableNotificationContent()
        content.title = "再歇 30 秒"
        content.body = "30 秒到了，下一组。"
        content.sound = .default
        content.categoryIdentifier = restCategory
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(5, Double(sec)), repeats: false)
        c.add(UNNotificationRequest(identifier: restAgainID, content: content, trigger: trigger))
    }

    /// App 在前台时系统不弹横幅，自己响一声 + 震两下。
    static func playRestAlert() {
        AudioServicesPlaySystemSound(1005)
        AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
    }
}
