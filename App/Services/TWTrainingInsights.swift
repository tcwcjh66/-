import Foundation

// MARK: - 3.113 近 12 周训练日历热图

struct TWCalendarSessionInput: Equatable {
    let date: String
    let sets: Int
    let tonnage: Double
}

/// 热图的一格。固定 12 周 × 7 天（周一在第一行），最后一列是当前自然周。
struct TWCalendarCell: Identifiable, Equatable {
    let index: Int
    let date: String
    let week: Int
    let weekday: Int
    let sessions: Int
    let sets: Int
    let tonnage: Double
    let isFuture: Bool

    var id: Int { index }
    var isActive: Bool { !isFuture && sessions > 0 }

    /// 0 = 没练，1 = 1–4 组，2 = 5–8 组，3 = 9–12 组，4 = 13 组以上。
    var level: Int {
        guard isActive, sets > 0 else { return 0 }
        if sets <= 4 { return 1 }
        if sets <= 8 { return 2 }
        if sets <= 12 { return 3 }
        return 4
    }
}

enum TWTrainingCalendar {
    static let weeks = 12

    private static var utcCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return cal
    }

    /// 以 today 所在自然周为最后一列，往前铺 12 个自然周，共 84 格；today 之后的日子标为未来格。
    static func cells(sessions: [TWCalendarSessionInput], today: String) -> [TWCalendarCell] {
        guard let todayDate = TWTrainingTrend.parseDate(today) else { return [] }
        let cal = utcCalendar
        let currentMonday = TWTrainingTrend.monday(of: todayDate)
        guard let start = cal.date(byAdding: .day, value: -(weeks - 1) * 7, to: currentMonday) else {
            return []
        }

        var bucket: [String: (sessions: Int, sets: Int, tonnage: Double)] = [:]
        for s in sessions {
            guard TWTrainingTrend.parseDate(s.date) != nil else { continue }
            var acc = bucket[s.date] ?? (0, 0, 0)
            acc.sessions += 1
            acc.sets += max(0, s.sets)
            acc.tonnage += max(0, s.tonnage)
            bucket[s.date] = acc
        }

        var out: [TWCalendarCell] = []
        out.reserveCapacity(weeks * 7)
        for offset in 0..<(weeks * 7) {
            guard let d = cal.date(byAdding: .day, value: offset, to: start) else { continue }
            let ds = TWTrainingTrend.dateString(d)
            let acc = bucket[ds]
            out.append(TWCalendarCell(index: offset,
                                      date: ds,
                                      week: offset / 7,
                                      weekday: offset % 7,
                                      sessions: acc?.sessions ?? 0,
                                      sets: acc?.sets ?? 0,
                                      tonnage: acc?.tonnage ?? 0,
                                      isFuture: ds > today))
        }
        return out
    }

    /// 每列顶部的月份标记：只在该列周一进入新月份时显示，如 "12月"。
    static func monthLabels(for cells: [TWCalendarCell]) -> [String] {
        guard cells.count >= weeks * 7 else { return [] }
        var out: [String] = []
        var lastMonth = -1
        for w in 0..<weeks {
            let parts = cells[w * 7].date.split(separator: "-")
            let month = parts.count >= 2 ? (Int(parts[1]) ?? 0) : 0
            if month > 0 && month != lastMonth {
                out.append("\(month)月")
                lastMonth = month
            } else {
                out.append("")
            }
        }
        return out
    }

    static func activeDates(in cells: [TWCalendarCell]) -> Set<String> {
        Set(cells.filter { $0.isActive }.map(\.date))
    }

    /// 连续打卡：今天练了从今天开始数；今天还没练则从昨天开始数，避免白天还没练就断签。
    static func currentStreak(activeDates: Set<String>, today: String) -> Int {
        var cursor = today
        if !activeDates.contains(cursor) {
            guard let yesterday = TWHistoryRange.shift(today, by: -1) else { return 0 }
            cursor = yesterday
        }
        var count = 0
        while activeDates.contains(cursor) {
            count += 1
            guard let prev = TWHistoryRange.shift(cursor, by: -1) else { break }
            cursor = prev
        }
        return count
    }

    /// 历史最长连续训练天数（按自然日连续）。
    static func longestStreak(activeDates: Set<String>) -> Int {
        let sorted = activeDates.sorted()
        guard !sorted.isEmpty else { return 0 }
        var best = 1
        var run = 1
        for i in 1..<sorted.count {
            if let nextDay = TWHistoryRange.shift(sorted[i - 1], by: 1), nextDay == sorted[i] {
                run += 1
                if run > best { best = run }
            } else {
                run = 1
            }
        }
        return best
    }
}

// MARK: - 3.113 个人纪录榜

struct TWPRBoardSetInput: Equatable {
    let code: String
    let move: String
    let weight: Double
    let reps: Int
    let date: String
    let warmup: Bool
}

struct TWPRBoardRow: Identifiable, Equatable {
    let key: String
    let code: String
    let move: String
    let bestE1RM: Double
    let bestWeight: Double
    let bestReps: Int
    let bestDate: String
    let heaviestWeight: Double
    let heaviestReps: Int
    let heaviestDate: String
    let formalSets: Int
    let lastDate: String
    let tonnage: Double

    var id: String { key }
    var bestText: String { "\(TWTrainingDigest.fmtKg(bestWeight)) kg × \(bestReps)" }
    var e1rmText: String { "\(TWTrainingDigest.fmtKg(bestE1RM)) kg" }
    var heaviestText: String { "\(TWTrainingDigest.fmtKg(heaviestWeight)) kg × \(heaviestReps)" }
    var bestDateShort: String { TWTrainingInsight.shortDate(bestDate) }
    var heaviestDateShort: String { TWTrainingInsight.shortDate(heaviestDate) }
    var lastDateShort: String { TWTrainingInsight.shortDate(lastDate) }
}

enum TWPRBoardSort: String, CaseIterable, Identifiable {
    case e1rm
    case recent
    case sets

    var id: String { rawValue }

    var title: String {
        switch self {
        case .e1rm: return "按 1RM"
        case .recent: return "最近突破"
        case .sets: return "按组数"
        }
    }
}

enum TWPRBoard {
    private struct Builder {
        let key: String
        let code: String
        var move: String
        var bestE1RM: Double
        var bestWeight: Double
        var bestReps: Int
        var bestDate: String
        var heaviestWeight: Double
        var heaviestReps: Int
        var heaviestDate: String
        var formalSets: Int
        var lastDate: String
        var tonnage: Double

        var row: TWPRBoardRow {
            TWPRBoardRow(key: key, code: code, move: move,
                         bestE1RM: bestE1RM,
                         bestWeight: bestWeight, bestReps: bestReps, bestDate: bestDate,
                         heaviestWeight: heaviestWeight, heaviestReps: heaviestReps,
                         heaviestDate: heaviestDate,
                         formalSets: formalSets, lastDate: lastDate, tonnage: tonnage)
        }
    }

    /// 把所有训练里的正式组按动作聚合：e1RM 最高一组、最大重量一组、组数和吨位。
    /// 只统计有重量、次数 1–30、日期非空的正式组，与 PR 重算口径一致。
    static func build(from sets: [TWPRBoardSetInput]) -> [TWPRBoardRow] {
        let valid = sets.filter {
            !$0.warmup && $0.weight > 0 && $0.reps > 0 && $0.reps <= 30
                && !$0.date.isEmpty && !$0.move.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }.sorted { $0.date < $1.date }

        var bucket: [String: Builder] = [:]
        for s in valid {
            let code = s.code.trimmingCharacters(in: .whitespacesAndNewlines)
            let move = s.move.trimmingCharacters(in: .whitespacesAndNewlines)
            let key = code.isEmpty ? "name:\(move)" : code
            let e = TWTrainingInsight.e1rm(s.weight, s.reps)

            if var b = bucket[key] {
                b.formalSets += 1
                b.tonnage += s.weight * Double(s.reps)
                if s.date > b.lastDate { b.lastDate = s.date }

                let eDiff = e - b.bestE1RM
                if eDiff > 0.0001
                    || (abs(eDiff) <= 0.0001
                        && (s.weight > b.bestWeight
                            || (abs(s.weight - b.bestWeight) <= 0.0001 && s.reps > b.bestReps))) {
                    b.bestE1RM = e
                    b.bestWeight = s.weight
                    b.bestReps = s.reps
                    b.bestDate = s.date
                }

                let wDiff = s.weight - b.heaviestWeight
                if wDiff > 0.0001
                    || (abs(wDiff) <= 0.0001 && s.reps > b.heaviestReps) {
                    b.heaviestWeight = s.weight
                    b.heaviestReps = s.reps
                    b.heaviestDate = s.date
                }
                bucket[key] = b
            } else {
                bucket[key] = Builder(key: key, code: code, move: move,
                                      bestE1RM: e, bestWeight: s.weight, bestReps: s.reps,
                                      bestDate: s.date,
                                      heaviestWeight: s.weight, heaviestReps: s.reps,
                                      heaviestDate: s.date,
                                      formalSets: 1, lastDate: s.date,
                                      tonnage: s.weight * Double(s.reps))
            }
        }
        return bucket.values.map(\.row).sorted(by: compareE1RM)
    }

    private static func compareE1RM(_ a: TWPRBoardRow, _ b: TWPRBoardRow) -> Bool {
        if abs(a.bestE1RM - b.bestE1RM) > 0.001 { return a.bestE1RM > b.bestE1RM }
        if abs(a.heaviestWeight - b.heaviestWeight) > 0.001 { return a.heaviestWeight > b.heaviestWeight }
        if a.formalSets != b.formalSets { return a.formalSets > b.formalSets }
        return a.move < b.move
    }

    /// 先按动作名模糊搜索，再按选定排序；结果稳定。
    static func ranked(_ rows: [TWPRBoardRow], query: String, sort: TWPRBoardSort) -> [TWPRBoardRow] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let filtered = q.isEmpty ? rows : rows.filter { $0.move.lowercased().contains(q) }
        return filtered.sorted { a, b in
            switch sort {
            case .e1rm:
                return compareE1RM(a, b)
            case .recent:
                if a.bestDate != b.bestDate { return a.bestDate > b.bestDate }
                return compareE1RM(a, b)
            case .sets:
                if a.formalSets != b.formalSets { return a.formalSets > b.formalSets }
                return compareE1RM(a, b)
            }
        }
    }
}

// MARK: - 3.113 月度训练报告

struct TWMonthWeekBar: Identifiable, Equatable {
    let index: Int
    let label: String
    let sessions: Int
    let activeDays: Int
    let sets: Int
    let tonnage: Double

    var id: Int { index }
}

struct TWMonthlyReport: Equatable {
    let monthKey: String
    let title: String
    let sessions: Int
    let activeDays: Int
    let sets: Int
    let minutes: Int
    let tonnage: Double
    let prevSessions: Int
    let prevSets: Int
    let prevMinutes: Int
    let prevTonnage: Double
    let topMove: String
    let topMoveSets: Int
    let weeks: [TWMonthWeekBar]

    var hasPrevious: Bool {
        prevSessions > 0 || prevSets > 0 || prevMinutes > 0 || prevTonnage > 0.001
    }
    var averageMinutes: Int { sessions > 0 ? Int((Double(minutes) / Double(sessions)).rounded()) : 0 }
    var averageSets: Int { sessions > 0 ? Int((Double(sets) / Double(sessions)).rounded()) : 0 }
    var tonnageTextShort: String {
        tonnage >= 10000 ? String(format: "%.1f t", tonnage / 1000) : "\(Int(tonnage)) kg"
    }
    var tonnageDeltaText: String {
        TWMonthlyReportBuilder.percentDelta(current: tonnage, previous: prevTonnage)
    }
    var sessionsDeltaText: String {
        TWMonthlyReportBuilder.countDelta(current: sessions, previous: prevSessions, unit: "次")
    }
    var setsDeltaText: String {
        TWMonthlyReportBuilder.countDelta(current: sets, previous: prevSets, unit: "组")
    }
    var minutesDeltaText: String {
        TWMonthlyReportBuilder.countDelta(current: minutes, previous: prevMinutes, unit: "分")
    }
}

enum TWMonthlyReportBuilder {
    static let weekLabels = ["1–7 日", "8–14 日", "15–21 日", "22–28 日", "29–31 日"]

    static func parseMonth(_ key: String) -> (year: Int, month: Int)? {
        let p = key.split(separator: "-")
        guard p.count == 2, let y = Int(p[0]), let m = Int(p[1]),
              (1...12).contains(m) else { return nil }
        return (y, m)
    }

    /// "2026-01" → "2025-12"；格式非法返回 nil。
    static func previousMonthKey(_ key: String) -> String? {
        guard let p = parseMonth(key) else { return nil }
        let y = p.month == 1 ? p.year - 1 : p.year
        let m = p.month == 1 ? 12 : p.month - 1
        return String(format: "%04d-%02d", y, m)
    }

    /// 有训练记录的月份，新的在前。
    static func months(from inputs: [TWTrainingCompareInput]) -> [String] {
        var set = Set<String>()
        for s in inputs where !s.date.isEmpty {
            let key = TWTrainingDigest.monthKey(s.date)
            if parseMonth(key) != nil { set.insert(key) }
        }
        return set.sorted(by: >)
    }

    private static func dayNumber(_ date: String) -> Int? {
        let p = date.split(separator: "-")
        guard p.count == 3, let d = Int(p[2]), (1...31).contains(d) else { return nil }
        return d
    }

    static func build(from inputs: [TWTrainingCompareInput], monthKey: String) -> TWMonthlyReport {
        let current = inputs.filter { TWTrainingDigest.monthKey($0.date) == monthKey }
        let prev: [TWTrainingCompareInput]
        if let pk = previousMonthKey(monthKey) {
            prev = inputs.filter { TWTrainingDigest.monthKey($0.date) == pk }
        } else {
            prev = []
        }

        var active = Set<String>()
        var weekAcc = (0..<5).map { _ in
            (sessions: 0, sets: 0, tonnage: 0.0, days: Set<String>())
        }
        var moveSets: [String: Int] = [:]

        for s in current {
            if let d = dayNumber(s.date) {
                let b = min(4, max(0, (d - 1) / 7))
                weekAcc[b].sessions += 1
                weekAcc[b].sets += max(0, s.sets)
                weekAcc[b].tonnage += max(0, s.tonnage)
                weekAcc[b].days.insert(s.date)
                active.insert(s.date)
            }
            for m in s.movements where m.sets > 0 {
                moveSets[m.move, default: 0] += m.sets
            }
        }

        let top = moveSets.sorted { a, b in
            a.value != b.value ? a.value > b.value : a.key < b.key
        }.first

        let weeks = (0..<5).map { i -> TWMonthWeekBar in
            let acc = weekAcc[i]
            return TWMonthWeekBar(index: i,
                                  label: weekLabels[i],
                                  sessions: acc.sessions,
                                  activeDays: acc.days.count,
                                  sets: acc.sets,
                                  tonnage: acc.tonnage)
        }

        return TWMonthlyReport(monthKey: monthKey,
                               title: TWTrainingDigest.monthTitle(monthKey),
                               sessions: current.count,
                               activeDays: active.count,
                               sets: current.reduce(0) { $0 + max(0, $1.sets) },
                               minutes: current.reduce(0) { $0 + max(0, $1.minutes) },
                               tonnage: current.reduce(0) { $0 + max(0, $1.tonnage) },
                               prevSessions: prev.count,
                               prevSets: prev.reduce(0) { $0 + max(0, $1.sets) },
                               prevMinutes: prev.reduce(0) { $0 + max(0, $1.minutes) },
                               prevTonnage: prev.reduce(0) { $0 + max(0, $1.tonnage) },
                               topMove: top?.key ?? "",
                               topMoveSets: top?.value ?? 0,
                               weeks: weeks)
    }

    static func percentDelta(current: Double, previous: Double) -> String {
        if current <= 0 { return "本月还没有训练" }
        guard previous > 0 else { return "上月无可对比数据" }
        let pct = ((current - previous) / previous * 100).rounded()
        if abs(pct) < 1 { return "与上月持平" }
        let sign = pct > 0 ? "+" : "−"
        return "较上月 \(sign)\(Int(abs(pct)))%"
    }

    static func countDelta(current: Int, previous: Int, unit: String) -> String {
        if current <= 0 { return "本月还没有训练" }
        guard previous > 0 else { return "上月无可对比数据" }
        let diff = current - previous
        if diff == 0 { return "与上月持平" }
        return "较上月 \(diff > 0 ? "+" : "−")\(abs(diff)) \(unit)"
    }
}
// MARK: - 3.114 连续打卡里程碑、月报/纪录榜分享快照与 Watch 看板摘要

struct TWStreakMilestone: Identifiable, Equatable {
    let days: Int
    let title: String
    let unlocked: Bool
    let remaining: Int

    var id: Int { days }
}

extension TWTrainingCalendar {
    static var milestoneDays: [Int] { [7, 30, 100] }

    /// 7 / 30 / 100 天里程碑：是否解锁看历史最长连续，remaining 看当前连续还差几天。
    static func milestones(current: Int, longest: Int) -> [TWStreakMilestone] {
        milestoneDays.map { d in
            TWStreakMilestone(days: d,
                              title: "连续 \(d) 天",
                              unlocked: longest >= d,
                              remaining: longest >= d ? 0 : max(0, d - max(0, current)))
        }
    }
}

struct TWMonthShareSnapshot: Equatable {
    let title: String
    let sessions: Int
    let activeDays: Int
    let sets: Int
    let minutes: Int
    let tonnageText: String
    let tonnageDelta: String
    let topMove: String
    let topMoveSets: Int
    let verdict: String
    let weekLabels: [String]
    let weekSets: [Int]
}

struct TWPRShareRow: Identifiable, Equatable {
    let rank: Int
    let move: String
    let e1rm: String
    let best: String
    let heaviest: String
    let sets: Int

    var id: Int { rank }
}

struct TWPRShareSnapshot: Equatable {
    let title: String
    let subtitle: String
    let rows: [TWPRShareRow]
}

enum TWInsightShare {
    static func month(_ report: TWMonthlyReport) -> TWMonthShareSnapshot {
        let verdict: String
        if report.sessions >= 16 {
            verdict = "这个月练得很扎实"
        } else if report.sessions >= 8 {
            verdict = "这个月节奏保住了"
        } else if report.sessions > 0 {
            verdict = "这个月重新找回节奏"
        } else {
            verdict = "这个月还没有训练"
        }
        return TWMonthShareSnapshot(title: report.title,
                                    sessions: report.sessions,
                                    activeDays: report.activeDays,
                                    sets: report.sets,
                                    minutes: report.minutes,
                                    tonnageText: report.tonnageTextShort,
                                    tonnageDelta: report.tonnageDeltaText,
                                    topMove: report.topMove,
                                    topMoveSets: report.topMoveSets,
                                    verdict: verdict,
                                    weekLabels: report.weeks.map(\.label),
                                    weekSets: report.weeks.map(\.sets))
    }

    static func pr(_ rows: [TWPRBoardRow], limit: Int = 5) -> TWPRShareSnapshot {
        let top = Array(rows.prefix(max(0, limit)))
        let items = top.enumerated().map { pair in
            TWPRShareRow(rank: pair.offset + 1,
                         move: pair.element.move,
                         e1rm: pair.element.e1rmText,
                         best: pair.element.bestText,
                         heaviest: pair.element.heaviestText,
                         sets: pair.element.formalSets)
        }
        return TWPRShareSnapshot(title: "个人纪录榜",
                                 subtitle: rows.isEmpty ? "还没有带重量的正式组" : "\(rows.count) 个动作 · 按估算 1RM",
                                 rows: items)
    }
}

struct TWWatchDashboard: Equatable {
    let hasData: Bool
    let weekSessions: Int
    let weekSets: Int
    let streak: Int
    let monthSessions: Int
    let monthTonnage: Double
    let recentTitle: String
    let recentDate: String
    let recentSets: Int
    let prMove: String
    let prText: String
}

enum TWWatchDigest {
    static func make(inputs: [TWTrainingCompareInput],
                     today: String,
                     streak: Int,
                     bestPR: TWPRBoardRow?) -> TWWatchDashboard {
        let weekSessions: Int
        let weekSets: Int
        if let todayDate = TWTrainingTrend.parseDate(today) {
            let cal: Calendar = {
                var c = Calendar(identifier: .gregorian)
                c.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
                return c
            }()
            let monday = TWTrainingTrend.monday(of: todayDate)
            let end = cal.date(byAdding: .day, value: 6, to: monday) ?? todayDate
            let ds = TWTrainingTrend.dateString(monday)
            let de = TWTrainingTrend.dateString(end)
            let thisWeek = inputs.filter { $0.date >= ds && $0.date <= de }
            weekSessions = thisWeek.count
            weekSets = thisWeek.reduce(0) { $0 + max(0, $1.sets) }
        } else {
            weekSessions = 0
            weekSets = 0
        }

        let month = String(today.prefix(7))
        let thisMonth = inputs.filter { TWTrainingDigest.monthKey($0.date) == month }
        let recent = inputs.filter { !$0.date.isEmpty && $0.date <= today }
            .sorted { $0.date > $1.date }.first
        let recentTitle: String
        if let r = recent {
            recentTitle = r.day.isEmpty ? r.plan : "\(r.plan) · \(r.day)"
        } else {
            recentTitle = ""
        }
        return TWWatchDashboard(hasData: !inputs.isEmpty,
                                weekSessions: weekSessions,
                                weekSets: weekSets,
                                streak: max(0, streak),
                                monthSessions: thisMonth.count,
                                monthTonnage: thisMonth.reduce(0) { $0 + max(0, $1.tonnage) },
                                recentTitle: recentTitle,
                                recentDate: TWTrainingInsight.shortDate(recent?.date ?? ""),
                                recentSets: recent?.sets ?? 0,
                                prMove: bestPR?.move ?? "",
                                prText: bestPR?.e1rmText ?? "")
    }
}
