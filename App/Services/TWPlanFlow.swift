import Foundation

// MARK: - 3.114 训练计划闭环：顺延 / 补练 / 跳过动作 / 多方案对比 / 疲劳减载

struct TWPlanDaySummary: Equatable {
    let index: Int
    let title: String
    let moveNames: [String]
}

struct TWPlanSessionInput: Equatable {
    let plan: String
    let day: String
    let date: String
    let sets: Int
    let tonnage: Double
    let minutes: Int
    let skippedMoves: [String]
}

enum TWPlanFlowKind: String, Equatable {
    case noHistory
    case onTrack
    case resume
    case overdue
}

struct TWPlanFlowSuggestion: Equatable {
    let kind: TWPlanFlowKind
    let headline: String
    let detail: String
    let nextDayIndex: Int
    let nextDayTitle: String
    let daysSinceLast: Int?
    let carryoverMoves: [String]
    let carryoverDayIndex: Int?

    var isOverdue: Bool { kind == .overdue }
    var hasCarryover: Bool { !carryoverMoves.isEmpty }
    var isActionable: Bool { isOverdue || hasCarryover }
}

enum TWPlanFlow {
    private static var utcCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return cal
    }

    private static func parseDay(_ raw: String) -> Date? {
        let p = raw.split(separator: "-")
        guard p.count == 3, let y = Int(p[0]), let m = Int(p[1]), let d = Int(p[2]),
              (1...12).contains(m), (1...31).contains(d) else { return nil }
        var comps = DateComponents()
        comps.year = y; comps.month = m; comps.day = d; comps.hour = 12
        let cal = utcCalendar
        guard let date = cal.date(from: comps) else { return nil }
        let back = cal.dateComponents([.year, .month, .day], from: date)
        guard back.year == y, back.month == m, back.day == d else { return nil }
        return date
    }

    static func daysBetween(_ from: String, _ to: String) -> Int? {
        guard let a = parseDay(from), let b = parseDay(to) else { return nil }
        return utcCalendar.dateComponents([.day], from: a, to: b).day
    }

    /// 跳过动作排到当天动作列表最前，其余保持原顺序。
    static func prioritize(names: [String], carryover: [String]) -> [String] {
        guard !carryover.isEmpty else { return names }
        let carrySet = Set(carryover)
        let first = names.filter { carrySet.contains($0) }
        let rest = names.filter { !carrySet.contains($0) }
        return first + rest
    }

    /// 根据同一方案最近一次训练与动作清单给出节奏建议：
    /// 超过 overdueDays 天没练则顺延到轮换的下一天；上次成果里跳过且方案里仍存在的动作作为优先补回。
    static func suggest(planName: String,
                        days: [TWPlanDaySummary],
                        sessions: [TWPlanSessionInput],
                        today: String,
                        overdueDays: Int = 5) -> TWPlanFlowSuggestion? {
        guard !days.isEmpty else { return nil }
        let mine = sessions.filter { $0.plan == planName }.sorted { $0.date > $1.date }
        guard let last = mine.first else {
            let first = days[0]
            return TWPlanFlowSuggestion(kind: .noHistory,
                                        headline: "这个方案还没开练",
                                        detail: "从「\(first.title)」开始第一练，之后会自动按轮换顺序接着排。",
                                        nextDayIndex: first.index,
                                        nextDayTitle: first.title,
                                        daysSinceLast: nil,
                                        carryoverMoves: [],
                                        carryoverDayIndex: nil)
        }

        let lastIndex = days.firstIndex(where: { $0.title == last.day })?.index ?? days[0].index
        let nextPos = days.firstIndex(where: { $0.index == lastIndex }).map { ($0 + 1) % days.count } ?? 0
        let next = days[nextPos]
        let daysSince = daysBetween(last.date, today).map { max(0, $0) }

        let allNames = Set(days.flatMap { $0.moveNames })
        var seen = Set<String>()
        var carryover: [String] = []
        for raw in last.skippedMoves {
            let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty, allNames.contains(name), !seen.contains(name) else { continue }
            seen.insert(name)
            carryover.append(name)
        }

        var carryDay: Int?
        if !carryover.isEmpty {
            let carrySet = Set(carryover)
            var bestOverlap = 0
            for day in days {
                let overlap = day.moveNames.filter { carrySet.contains($0) }.count
                if overlap > bestOverlap {
                    bestOverlap = overlap
                    carryDay = day.index
                }
            }
            if carryDay == nil { carryDay = lastIndex }
        }

        var detail = "按轮换顺序继续，不需要从头再来。"
        var kind: TWPlanFlowKind = .onTrack
        var headline = "上次练完「\(last.day)」，下一次「\(next.title)」"
        if let d = daysSince, d >= overdueDays {
            kind = .overdue
            headline = "已 \(d) 天没练，今天顺延到「\(next.title)」"
            detail = "不跳天、不补旧课：直接接着练「\(next.title)」，把节奏接回来。"
        } else if let d = daysSince, d >= 2 {
            kind = .resume
            headline = "距上次 \(d) 天，接着练「\(next.title)」"
        }
        if !carryover.isEmpty, let ci = carryDay,
           let cday = days.first(where: { $0.index == ci }) {
            let names = carryover.joined(separator: "、")
            detail += " 上次跳过的 \(names) 可以切回「\(cday.title)」优先补回。"
        }

        return TWPlanFlowSuggestion(kind: kind,
                                    headline: headline,
                                    detail: detail,
                                    nextDayIndex: next.index,
                                    nextDayTitle: next.title,
                                    daysSinceLast: daysSince,
                                    carryoverMoves: carryover,
                                    carryoverDayIndex: carryDay)
    }
}

// MARK: - 3.114 连续高疲劳自动建议减载周

struct TWFatigueAdvice: Equatable {
    let headline: String
    let detail: String
    let reasons: [String]
}

enum TWFatigueAdvisor {
    /// 综合近 7 天余力（RIR）、连续堆量周数、睡眠缺口与停滞动作，命中任一信号就建议本周减载。
    static func advice(recentRirs: [Int],
                       hardWeekStreak: Int,
                       sleepDebtMin: Int,
                       stalledCount: Int,
                       isDeloadWeek: Bool) -> TWFatigueAdvice? {
        if isDeloadWeek { return nil }
        var reasons: [String] = []
        let valid = recentRirs.filter { $0 >= 0 && $0 <= 5 }
        if valid.count >= 6 {
            let avg = Double(valid.reduce(0, +)) / Double(valid.count)
            if avg <= 1.2 {
                reasons.append("近 7 天 \(valid.count) 个正式组平均余力只有 \(String(format: "%.1f", avg))，几乎每组都贴近力竭")
            }
        }
        if sleepDebtMin >= 240 {
            reasons.append("近 7 天累计睡眠缺口 \(sleepDebtMin / 60) 小时")
        }
        if stalledCount >= 2 {
            reasons.append("已有 \(stalledCount) 个动作卡住超过三周")
        }
        if hardWeekStreak >= 6 {
            reasons.append("连续 \(hardWeekStreak) 周每周 20 组以上")
        }
        guard !reasons.isEmpty else { return nil }
        return TWFatigueAdvice(headline: "该减载了",
                               detail: reasons.joined(separator: "；") + "。这周组数减半、重量不动，把恢复补回来。",
                               reasons: reasons)
    }
}

// MARK: - 3.114 多方案效果对比

struct TWPlanMeta: Equatable {
    let name: String
    let tag: String
    let daysPerWeek: Int
}

struct TWPlanStats: Identifiable, Equatable {
    let name: String
    let tag: String
    let daysPerWeek: Int
    let sessions: Int
    let sets: Int
    let minutes: Int
    let tonnage: Double
    let skipped: Int
    let sessions30: Int
    let tonnage30: Double
    let lastDate: String

    var id: String { name }
    var avgSets: Int { sessions > 0 ? Int((Double(sets) / Double(sessions)).rounded()) : 0 }
    var avgMinutes: Int { sessions > 0 ? Int((Double(minutes) / Double(sessions)).rounded()) : 0 }
    var avgTonnage: Double { sessions > 0 ? tonnage / Double(sessions) : 0 }
    var tonnageText: String {
        tonnage >= 10000 ? String(format: "%.1f t", tonnage / 1000) : "\(Int(tonnage)) kg"
    }
    var lastDateShort: String { TWTrainingInsight.shortDate(lastDate) }
}

enum TWPlanCompare {
    /// 每个方案一行：总训练次数 / 组数 / 吨位 / 平均时长 / 近 30 天活跃度 / 跳过动作数。
    static func build(plans: [TWPlanMeta],
                      sessions: [TWPlanSessionInput],
                      today: String) -> [TWPlanStats] {
        let cutoff = TWHistoryRange.shift(today, by: -29) ?? ""
        return plans.map { p in
            let mine = sessions.filter { $0.plan == p.name }
            let recent = cutoff.isEmpty ? [] : mine.filter { $0.date >= cutoff && $0.date <= today }
            return TWPlanStats(name: p.name,
                               tag: p.tag,
                               daysPerWeek: p.daysPerWeek,
                               sessions: mine.count,
                               sets: mine.reduce(0) { $0 + max(0, $1.sets) },
                               minutes: mine.reduce(0) { $0 + max(0, $1.minutes) },
                               tonnage: mine.reduce(0) { $0 + max(0, $1.tonnage) },
                               skipped: mine.reduce(0) { $0 + $1.skippedMoves.count },
                               sessions30: recent.count,
                               tonnage30: recent.reduce(0) { $0 + max(0, $1.tonnage) },
                               lastDate: mine.map(\.date).max() ?? "")
        }
    }

    static func ranked(_ stats: [TWPlanStats]) -> [TWPlanStats] {
        stats.sorted { a, b in
            if a.sessions != b.sessions { return a.sessions > b.sessions }
            if abs(a.tonnage - b.tonnage) > 0.001 { return a.tonnage > b.tonnage }
            return a.name < b.name
        }
    }

    /// 方案 → 拿到的标签：容量最高 / 出勤最多 / 近 30 天最勤 / 最近活跃。样本为 0 的不参与。
    static func badges(_ stats: [TWPlanStats]) -> [String: [String]] {
        let active = stats.filter { $0.sessions > 0 }
        guard !active.isEmpty else { return [:] }
        let maxTon = active.map(\.tonnage).max() ?? 0
        let maxSessions = active.map(\.sessions).max() ?? 0
        let maxRecent = active.map(\.sessions30).max() ?? 0
        let latest = active.map(\.lastDate).max() ?? ""
        var out: [String: [String]] = [:]
        for s in stats {
            var tags: [String] = []
            if s.sessions > 0 && maxTon > 0 && abs(s.tonnage - maxTon) <= 0.001 { tags.append("容量最高") }
            if s.sessions > 0 && s.sessions == maxSessions { tags.append("出勤最多") }
            if s.sessions30 > 0 && s.sessions30 == maxRecent { tags.append("近 30 天最勤") }
            if !latest.isEmpty && s.lastDate == latest { tags.append("最近活跃") }
            if !tags.isEmpty { out[s.name] = tags }
        }
        return out
    }
}