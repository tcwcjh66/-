import AppIntents
import Foundation

// MARK: - 记水

struct LogWaterIntent: AppIntent {
    static var title: LocalizedStringResource = "记一杯水"
    static var description: IntentDescription = IntentDescription("给今天加一杯水，默认 250 毫升。")
    static var openAppWhenRun: Bool = false

    // 有默认值：说「记一杯水」Siri 不会再追问「几杯」
    @Parameter(title: "杯数", default: 1)
    var cups: Int

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let left = await MainActor.run { () -> Int in
            let s = TWStore.shared
            s.addWater(cups)
            return s.waterTarget - s.waterCups
        }
        if left > 0 {
            return .result(dialog: "记下了，还差 \(left) 杯到今天的量。")
        }
        return .result(dialog: "记下了，今天的量已经够了。")
    }
}

// MARK: - 记体重

struct LogWeightIntent: AppIntent {
    static var title: LocalizedStringResource = "记录体重"
    static var description: IntentDescription = IntentDescription("把今天的体重记进去，单位公斤。")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "公斤")
    var kg: Double

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let ok = await MainActor.run { () -> Bool in
            guard kg > 20, kg < 300 else { return false }
            TWStore.shared.logWeight(kg)
            return true
        }
        guard ok else {
            return .result(dialog: "体重得在 20 到 300 公斤之间，这次没记。")
        }
        let one = String(format: "%.1f", kg)
        return .result(dialog: "记下了，今天 \(one) 公斤。")
    }
}

// MARK: - 查今天

struct TodayStepsIntent: AppIntent {
    static var title: LocalizedStringResource = "今天走多少步"
    static var description: IntentDescription = IntentDescription("读出今天已经记下的步数和活动能量。")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let info = await MainActor.run { () -> (Int, Int) in
            let s = TWStore.shared
            return (s.stepsForDisplay, Int(s.moveKcal))
        }
        return .result(dialog: "今天 \(info.0) 步，活动 \(info.1) 千卡。")
    }
}

// MARK: - 记一组

/// 训练中手上有汗、戴着护腕，说一句就记下来，不用解锁点屏幕。
struct LogSetIntent: AppIntent {
    static var title: LocalizedStringResource = "记一组"
    static var description: IntentDescription = IntentDescription("训练时记一组：说重量和次数，动作不说就记当前第一个。")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "动作", description: "比如卧推；不填就记当前训练的第一个动作")
    var move: String?

    @Parameter(title: "重量（公斤）")
    var kg: Double

    @Parameter(title: "次数")
    var reps: Int

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard kg > 0, reps > 0, reps <= 60 else {
            return .result(dialog: "重量和次数得是正数，次数别超过 60，这次没记。")
        }
        let r = await MainActor.run { () -> (String, Int, Bool) in
            let s = TWStore.shared
            let name = (move?.isEmpty == false ? move! : (s.sessionMoves.first ?? "训练"))
            if s.sessionStart == nil {
                s.startSession(moves: name == "训练" ? [] : [name])
            }
            let old = s.prBest[name] ?? 0
            s.addSet(weight: kg, reps: reps, move: name, rir: 2)
            let newPR = (s.prBest[name] ?? 0) > old + 0.01
            return (name, s.sessionSets, newPR)
        }
        let prText = r.2 ? "，这把破纪录了" : ""
        return .result(dialog: "\(r.0) 记下第 \(r.1) 组：\(kg) 公斤 \(reps) 次\(prText)。")
    }
}

// MARK: - 开始训练

struct StartTrainingIntent: AppIntent {
    static var title: LocalizedStringResource = "开始训练"
    static var description: IntentDescription = IntentDescription("按当前方案的今天这一练，直接开一场训练。")
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let r = await MainActor.run { () -> (String, String, Int) in
            let s = TWStore.shared
            let plans = s.allPlans
            let pi = min(max(s.planPick, 0), max(plans.count - 1, 0))
            let tpl = plans[pi]
            let di = min(max(s.dayPick, 0), max(tpl.days.count - 1, 0))
            let d = tpl.days[di]
            s.startSession(moves: d.items.map(\.name))
            return (tpl.name, d.title, d.items.count)
        }
        return .result(dialog: "开始 \(r.0) · \(r.1)，\(r.2) 个动作。练完一组跟我说「记一组」。")
    }
}

// MARK: - 今天练什么

struct TodayTrainingIntent: AppIntent {
    static var title: LocalizedStringResource = "今天练什么"
    static var description: IntentDescription = IntentDescription("读出今天排的训练日和动作，不用打开 App。")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let r = await MainActor.run { () -> (String, String, String) in
            let s = TWStore.shared
            let plans = s.allPlans
            let pi = min(max(s.planPick, 0), max(plans.count - 1, 0))
            let tpl = plans[pi]
            let di = min(max(s.dayPick, 0), max(tpl.days.count - 1, 0))
            let d = tpl.days[di]
            let moves = d.items.prefix(4).map { $0.name }.joined(separator: "、")
            let rest: String
            if let train = s.todayIsTrainingDay {
                rest = train ? "今天排了训练。" : "今天排的是休息日，想练也能直接开始。"
            } else {
                rest = ""
            }
            return (tpl.name, d.title, rest + "今天：\(moves)。")
        }
        return .result(dialog: "\(r.0) · \(r.1)。\(r.2)")
    }
}

// MARK: - 查训练进度

struct TrainingProgressIntent: AppIntent {
    static var title: LocalizedStringResource = "训练进度"
    static var description: IntentDescription = IntentDescription("读出今天做了几组、这周练了几次，不用打开 App。")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let r = await MainActor.run { () -> (Int, Int, Int) in
            let s = TWStore.shared
            let cutoff = DateFormatter.twDay.string(from: Date().addingTimeInterval(-6 * 86400))
            let week = s.sessions.filter { $0.date >= cutoff }
            return (s.sessionSets, week.count, week.reduce(0) { $0 + $1.sets })
        }
        if r.0 == 0 && r.1 == 0 {
            return .result(dialog: "今天还没记组，这周也还没开练。说一句「开始训练」就能开一场。")
        }
        return .result(dialog: "今天已记 \(r.0) 组；这周练了 \(r.1) 次，共 \(r.2) 组。")
    }
}

// MARK: - 换动作

/// 「用哑铃练胸」——不进 App 也能把训练页切到对应动作
struct SwapMoveIntent: AppIntent {
    static var title: LocalizedStringResource = "换个动作"
    static var description: IntentDescription = IntentDescription("按肌群或器械找动作，直接切到训练页那个动作。")
    static var openAppWhenRun: Bool = true

    @Parameter(title: "肌群", description: "比如胸、背、腿；不填就按器械找")
    var group: String?

    @Parameter(title: "器械", description: "比如哑铃、杠铃、器械")
    var gear: String?

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let r = await MainActor.run { () -> (String, Bool) in
            let s = TWStore.shared
            let pool = s.availableMoves
            let picked = pool.first {
                (group?.isEmpty == false && $0.group.contains(group!))
                    || (gear?.isEmpty == false && $0.equipment.contains(gear!))
            } ?? pool.first { group?.isEmpty == false ? $0.group.contains(group!) : false }
            guard let m = picked else { return ("", false) }
            NotificationCenter.default.post(name: .twDeepLink, object: "train:move:\(m.name)")
            s.pendingMovePick = m.name
            return (m.name, true)
        }
        guard r.1 else {
            return .result(dialog: "没找到对得上的动作，打开 App 按肌群挑一个吧。")
        }
        return .result(dialog: "切到 \(r.0) 了。")
    }
}

// MARK: - 再来一组

/// 不带参数、也不用开口：表盘或锁屏上放一个按钮，点一下就是「上一组的重量和次数」。
/// 手表装不了这个 App（免费签名上不了表），但快捷指令跑在配对的手机上，
/// 所以点表盘 = 手机上记一组 —— 免费条件下最接近「手表 App」的手感。
struct RepeatLastSetIntent: AppIntent {
    static var title: LocalizedStringResource = "再来一组"
    static var description: IntentDescription = IntentDescription("不填任何东西，按上一次的重量和次数再记一组，顺带把休息倒计时和锁屏一起续上。")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let r = await MainActor.run { () -> (String, Double, Int, Int, Bool, Bool) in
            let s = TWStore.shared
            let plans = s.allPlans
            let pi = min(max(s.planPick, 0), max(plans.count - 1, 0))
            let tpl = plans[pi]
            let di = min(max(s.dayPick, 0), max(tpl.days.count - 1, 0))
            let day = tpl.days[di]
            let moves = day.items.map(\.name)
            let started = s.sessionStart != nil
            if !started { s.startSession(moves: moves) }

            let name = s.sessionMoves.first ?? moves.first ?? "训练"
            let item = day.items.first { $0.name == name }
            // 先照这一场里刚做的那一组来；这场还没做过，才退回上次训练
            let cur = s.sessionRecords.last { $0.move == name && $0.warmup != true }
            let hist = s.lastRecord(move: name)
            let kg = cur?.weight ?? hist?.weight ?? 20
            let reps = cur?.reps ?? hist?.reps ?? 8
            let rir = cur?.rir ?? hist?.rir ?? 2

            let old = s.prBest[name] ?? 0
            s.addSet(weight: kg, reps: reps, move: name, rir: rir)
            let newPR = (s.prBest[name] ?? 0) > old + 0.01

            // 和训练页一样把休息续上：锁屏倒计时、到点通知、手表上的组数
            let base = s.restOverride > 0
                ? s.restOverride
                : (item.map { $0.restSec > 0 ? $0.restSec : twRestSeconds($0.rest) } ?? 90)
            let sec = s.adaptiveRest(base: base, rir: rir)
            TWRestLive.adopt()
            if !TWRestLive.running { TWRestLive.begin(plan: tpl.name) }
            let planned = Set(moves)
            let done = s.sessionRecords.filter { planned.contains($0.move) && $0.warmup != true }.count
            let total = max(1, day.items.reduce(0) { $0 + max(1, twLeadInt($1.sets)) })
            let idx = moves.firstIndex(of: name) ?? 0
            let next = idx + 1 < moves.count ? moves[idx + 1] : name
            TWNotify.scheduleRest(after: sec, move: name)
            TWRestLive.start(seconds: sec, move: name, next: next,
                             setNo: s.sessionSets, done: done, total: total)
            return (name, kg, reps, s.sessionSets, newPR, started)
        }
        let kg = String(format: "%g", r.1)
        let pr = r.4 ? "，破纪录了" : ""
        let head = r.5 ? "" : "已开练，"
        return .result(dialog: "\(head)\(r.0) 第 \(r.3) 组：\(kg) 公斤 \(r.2) 次\(pr)。")
    }
}

// MARK: - 结束训练

/// 收工也要能一句话完成：躺在地上喘气的时候，不想再爬起来点屏幕。
struct FinishTrainingIntent: AppIntent {
    static var title: LocalizedStringResource = "结束训练"
    static var description: IntentDescription = IntentDescription("收工：结束这场训练，顺带汇报练了多久、几组、总共搬了多少。")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let r = await MainActor.run { () -> (Int, Double, Int)? in
            let s = TWStore.shared
            guard let start = s.sessionStart else { return nil }
            let plans = s.allPlans
            let pi = min(max(s.planPick, 0), max(plans.count - 1, 0))
            let tpl = plans[pi]
            let di = min(max(s.dayPick, 0), max(tpl.days.count - 1, 0))
            let d = tpl.days[di]
            let sets = s.sessionSets
            let ton = s.sessionTonnage
            let mins = max(1, Int(Date().timeIntervalSince(start) / 60))
            let planned = max(1, d.items.reduce(0) { $0 + max(1, twLeadInt($1.sets)) })
            _ = s.endSession(plan: tpl.name, day: d.title, moves: d.items.count,
                             moveNames: d.items.map(\.name), plannedSets: planned)
            // 收尾和训练页的「结束」按钮一致：别让休息通知和锁屏卡留到明天
            TWNotify.cancelRest()
            TWRestLive.endAll()
            return (sets, ton, mins)
        }
        guard let r else { return .result(dialog: "现在没有在练，不用收工。") }
        if r.0 == 0 { return .result(dialog: "收工了，不过这次一组都没记。") }
        let ton = r.1 >= 1000 ? String(format: "%.1f 吨", r.1 / 1000) : "\(Int(r.1.rounded())) 公斤"
        return .result(dialog: "收工。\(r.2) 分钟，\(r.0) 组，搬了 \(ton)。")
    }
}

// MARK: - 记一餐

/// 手上带油、手机架在一边，说一句「记一份鸡胸三百大卡」就够了。
/// 蛋白/碳水/脂肪按 25% / 45% / 30% 的能量比折算成克数：
/// 这是通用配比，只在大卡数是模糊录入时用，比一律记 0 克有用得多。
struct LogMealIntent: AppIntent {
    static var title: LocalizedStringResource = "记一餐"
    static var description: IntentDescription = IntentDescription("按名字和大卡数记一餐，蛋白质和碳水按通用比例折算。")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "吃了什么")
    var name: String

    @Parameter(title: "多少大卡")
    var kcal: Double

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return .result(dialog: "得先说吃了什么，这次没记。")
        }
        guard kcal > 0, kcal <= 4000 else {
            return .result(dialog: "一餐的大卡数得在 0 到 4000 之间，这次没记。")
        }

        let left = await MainActor.run { () -> Int in
            let s = TWStore.shared
            s.addMeal(MealEntry(name: trimmed,
                                grams: 0,
                                kcal: kcal,
                                protein: kcal * 0.25 / 4,
                                carb: kcal * 0.45 / 4,
                                fat: kcal * 0.30 / 9,
                                veg: 0,
                                slot: twMealSlot(),
                                time: Date()))
            return Int(s.dietLeft.rounded())
        }

        let k = Int(kcal.rounded())
        if left > 0 {
            return .result(dialog: "记下了，\(trimmed) \(k) 千卡。今天还剩 \(left) 千卡。")
        }
        return .result(dialog: "记下了，\(trimmed) \(k) 千卡。今天已经到量了。")
    }
}

// MARK: - 还能吃多少

struct CaloriesLeftIntent: AppIntent {
    static var title: LocalizedStringResource = "今天还能吃多少"
    static var description: IntentDescription = IntentDescription("读出今天还剩多少千卡，以及蛋白质还差多少。")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let r = await MainActor.run { () -> (Int, Int, Int) in
            let s = TWStore.shared
            return (Int(s.dietLeft.rounded()), Int(s.protein.rounded()), Int(s.proteinGoal.rounded()))
        }
        let gap = r.2 - r.1
        if r.0 <= 0 {
            return .result(dialog: gap > 0
                           ? "今天的热量已经吃满了，蛋白质还差 \(gap) 克。"
                           : "今天的热量已经吃满，蛋白质也够了。")
        }
        if gap > 0 {
            return .result(dialog: "今天还剩 \(r.0) 千卡，蛋白质还差 \(gap) 克。")
        }
        return .result(dialog: "今天还剩 \(r.0) 千卡，蛋白质也够了。")
    }
}

/// 「4 组」→ 4；解析不出就按 3 算，和训练页的口径一致
private func twLeadInt(_ s: String) -> Int {
    Int(s.prefix { $0.isNumber }) ?? 3
}

/// 时段和饮食页 autoSlot 同一套口径（那边是 private，这里留一份等价的）
private func twMealSlot(_ date: Date = Date()) -> String {
    switch Calendar.current.component(.hour, from: date) {
    case 5..<10:  return "早餐"
    case 10..<15: return "午餐"
    case 15..<21: return "晚餐"
    default:      return "加餐"
    }
}

/// 把 PlanItem.rest 的文案换成秒：「45 秒」/「2 分钟」/「3–5 分钟」都按上限取下界算，
/// 和训练页 restSeconds 的口径一致（那边是 private，这里留一份等价的）。
private func twRestSeconds(_ text: String) -> Int {
    let t = text.replacingOccurrences(of: " ", with: "")
    let isMin = t.contains("分钟")
    let raw = t.replacingOccurrences(of: "分钟", with: "").replacingOccurrences(of: "秒", with: "")
    let head = raw.replacingOccurrences(of: "–", with: "-")
        .split(separator: "-").first.map(String.init) ?? ""
    let v = Double(head) ?? (isMin ? 2 : 45)
    return max(10, Int((isMin ? v * 60 : v).rounded()))
}

// MARK: - Siri 短语

struct TWAppShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: LogWaterIntent(),
            phrases: [
                "给\(.applicationName)记一杯水",
                "用\(.applicationName)喝水打卡"
            ],
            shortTitle: "记一杯水",
            systemImageName: "drop.fill"
        )
        AppShortcut(
            intent: TodayStepsIntent(),
            phrases: ["\(.applicationName)今天走多少步"],
            shortTitle: "今天多少步",
            systemImageName: "figure.walk"
        )
        AppShortcut(
            intent: LogWeightIntent(),
            phrases: ["用\(.applicationName)记体重"],
            shortTitle: "记体重",
            systemImageName: "scalemass.fill"
        )
        AppShortcut(
            intent: LogSetIntent(),
            phrases: ["给\(.applicationName)记一组", "\(.applicationName)记一组"],
            shortTitle: "记一组",
            systemImageName: "plus.circle.fill"
        )
        AppShortcut(
            intent: RepeatLastSetIntent(),
            phrases: [
                "\(.applicationName)再来一组",
                "给\(.applicationName)再来一组"
            ],
            shortTitle: "再来一组",
            systemImageName: "arrow.clockwise.circle.fill"
        )
        AppShortcut(
            intent: StartTrainingIntent(),
            phrases: ["用\(.applicationName)开始训练", "\(.applicationName)开练"],
            shortTitle: "开始训练",
            systemImageName: "play.circle.fill"
        )
        AppShortcut(
            intent: FinishTrainingIntent(),
            phrases: [
                "\(.applicationName)结束训练",
                "用\(.applicationName)收工"
            ],
            shortTitle: "结束训练",
            systemImageName: "stop.circle.fill"
        )
        AppShortcut(
            intent: TodayTrainingIntent(),
            phrases: ["\(.applicationName)今天练什么"],
            shortTitle: "今天练什么",
            systemImageName: "figure.strengthtraining.traditional"
        )
        AppShortcut(
            intent: SwapMoveIntent(),
            phrases: [
                "\(.applicationName)换个动作",
                "用\(.applicationName)练胸",
                "用\(.applicationName)找个动作"
            ],
            shortTitle: "换个动作",
            systemImageName: "arrow.triangle.2.circlepath"
        )
        AppShortcut(
            intent: TrainingProgressIntent(),
            phrases: [
                "\(.applicationName)今天练了几组",
                "\(.applicationName)这周练了几次",
                "\(.applicationName)训练进度"
            ],
            shortTitle: "训练进度",
            systemImageName: "chart.bar.fill"
        )
        AppShortcut(
            intent: LogMealIntent(),
            phrases: [
                "用\(.applicationName)记一餐",
                "\(.applicationName)记一餐"
            ],
            shortTitle: "记一餐",
            systemImageName: "fork.knife"
        )
        AppShortcut(
            intent: CaloriesLeftIntent(),
            phrases: [
                "\(.applicationName)今天还能吃多少",
                "\(.applicationName)还剩多少热量"
            ],
            shortTitle: "还能吃多少",
            systemImageName: "flame.fill"
        )
    }
}
