import Foundation

/// 训练历史页、详情页与专项 CSV 共用的纯逻辑。
/// 不依赖 Store / SwiftUI，方便单测直接编译。

struct TWTrainingSetIn: Hashable {
    var move: String
    var weight: Double
    var reps: Int
    var warmup: Bool = false
}

struct TWMovementDigest: Identifiable, Hashable {
    var id: String { move }
    let move: String
    let sets: Int
    let bestWeight: Double
    let bestReps: Int
    let tonnage: Double

    /// 例如 "40 kg × 8"
    var bestText: String {
        "\(TWTrainingDigest.fmtKg(bestWeight)) kg × \(bestReps)"
    }
}

enum TWTrainingDigest {
    static func fmtKg(_ v: Double) -> String {
        String(format: v == v.rounded() ? "%.0f" : "%.1f", v)
    }

    /// 把一次训练的逐组记录聚合成按动作的小结：正式组数、最佳组（重量优先、同重量取次数多）、总吨位。
    /// 热身组不参与；只做过热身（或没有正式组）的动作不出现。按动作第一次出现的顺序返回。
    static func movements(from sets: [TWTrainingSetIn]) -> [TWMovementDigest] {
        var order: [String] = []
        var bucket: [String: [TWTrainingSetIn]] = [:]

        for s in sets where !s.warmup && s.reps > 0 {
            if bucket[s.move] == nil {
                order.append(s.move)
                bucket[s.move] = []
            }
            bucket[s.move, default: []].append(s)
        }

        return order.compactMap { move in
            guard let list = bucket[move], !list.isEmpty else { return nil }
            let totalSets = list.count
            let tonnage = list.reduce(0) { $0 + $1.weight * Double($1.reps) }
            var best = list[0]
            for s in list.dropFirst() {
                if s.weight > best.weight
                    || (s.weight == best.weight && s.reps > best.reps) {
                    best = s
                }
            }
            return TWMovementDigest(move: move,
                                    sets: totalSets,
                                    bestWeight: best.weight,
                                    bestReps: best.reps,
                                    tonnage: tonnage)
        }
    }

    /// 按方案 / 训练日 / 动作名 / 备注模糊过滤。空查询等于全匹配。
    static func matches(query: String,
                        plan: String,
                        day: String,
                        moves: [String],
                        note: String?) -> Bool {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return true }
        if plan.lowercased().contains(q) || day.lowercased().contains(q) { return true }
        if moves.contains(where: { $0.lowercased().contains(q) }) { return true }
        if let note, note.lowercased().contains(q) { return true }
        return false
    }

    /// "2026-12-20" → "2026-12"；无法解析时原样返回。
    static func monthKey(_ date: String) -> String {
        let p = date.split(separator: "-")
        guard p.count >= 2 else { return date }
        return "\(p[0])-\(p[1])"
    }

    /// "2026-12-20" → "2026 年 12 月"；无法解析时原样返回。
    static func monthTitle(_ date: String) -> String {
        let p = date.split(separator: "-")
        guard p.count >= 2, let m = Int(p[1]) else { return date }
        return "\(p[0]) 年 \(m) 月"
    }
}

/// 3.109：全部训练记录的时间范围筛选。纯字符串日期（yyyy-MM-dd）比较，方便单测。
enum TWHistoryRange: String, CaseIterable, Identifiable {
    case all
    case d30
    case d90
    case ytd

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return "全部"
        case .d30: return "近 30 天"
        case .d90: return "近 90 天"
        case .ytd: return "今年"
        }
    }

    /// 以 today 为最后一天（含）计算最早日期。all 返回 nil。
    static func cutoff(for range: TWHistoryRange, today: String) -> String? {
        switch range {
        case .all:
            return nil
        case .ytd:
            let p = today.split(separator: "-")
            return p.count >= 1 ? "\(p[0])-01-01" : nil
        case .d30:
            return shift(today, by: -29)
        case .d90:
            return shift(today, by: -89)
        }
    }

    /// "2026-12-22" → "2026-11-23"（days 为负则往前推）。
    static func shift(_ day: String, by days: Int) -> String? {
        let p = day.split(separator: "-")
        guard p.count == 3,
              let y = Int(p[0]), let m = Int(p[1]), let d = Int(p[2]) else { return nil }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        var comp = DateComponents()
        comp.year = y; comp.month = m; comp.day = d
        guard let base = cal.date(from: comp),
              let shifted = cal.date(byAdding: .day, value: days, to: base) else { return nil }
        let out = cal.dateComponents([.year, .month, .day], from: shifted)
        guard let oy = out.year, let om = out.month, let od = out.day else { return nil }
        return String(format: "%04d-%02d-%02d", oy, om, od)
    }

    /// 判断某天的记录是否落在范围里；无法解析的日期只有「全部」保留。
    func includes(date: String, today: String) -> Bool {
        guard self != .all else { return true }
        guard let cutoff = Self.cutoff(for: self, today: today) else { return true }
        guard Self.shift(date, by: 0) != nil else { return false }
        return date >= cutoff && date <= today
    }
}

struct TWTrainingCompareInput: Hashable {
    var id: UUID
    var date: String
    var plan: String
    var day: String
    var sets: Int
    var minutes: Int
    var tonnage: Double
    var movements: [TWMovementDigest]
}

enum TWCompareMatch: String, Equatable {
    case sameDayPlan
    case samePlan
    case anyPrevious

    var title: String {
        switch self {
        case .sameDayPlan: return "和上次同训练比"
        case .samePlan: return "和上次同方案比"
        case .anyPrevious: return "和上次训练比"
        }
    }
}

struct TWCompareMove: Identifiable, Hashable {
    var id: String { move }
    let move: String
    let prevWeight: Double
    let prevReps: Int
    let curWeight: Double
    let curReps: Int

    var prevText: String { "\(TWTrainingDigest.fmtKg(prevWeight)) kg × \(prevReps)" }
    var curText: String { "\(TWTrainingDigest.fmtKg(curWeight)) kg × \(curReps)" }

    private var weightDelta: Double { curWeight - prevWeight }
    private var repsDelta: Int { curReps - prevReps }

    /// 重量优先，同重量再看次数；例如 "+2.5 kg" / "+2 次" / "持平"。
    var deltaText: String {
        if abs(weightDelta) >= 0.01 {
            let v = TWTrainingDigest.fmtKg(abs(weightDelta))
            return weightDelta > 0 ? "+\(v) kg" : "−\(v) kg"
        }
        if repsDelta != 0 {
            return repsDelta > 0 ? "+\(repsDelta) 次" : "−\(abs(repsDelta)) 次"
        }
        return "持平"
    }

    /// 1 进步 / -1 退步 / 0 持平；同重量时次数作主，不同重量按估算 1RM 综合判断。
    var trend: Int {
        let curE = curWeight * (1 + Double(curReps) / 30)
        let prevE = prevWeight * (1 + Double(prevReps) / 30)
        if curE > prevE + 0.05 { return 1 }
        if curE < prevE - 0.05 { return -1 }
        return 0
    }
}

struct TWTrainingCompareResult: Hashable {
    let match: TWCompareMatch
    let previous: TWTrainingCompareInput
    let tonnageDelta: Double
    let setsDelta: Int
    let minutesDelta: Int
    let sharedMoves: [TWCompareMove]
}

enum TWTrainingCompare {
    /// 选最近一次更早的训练：先同方案同训练日，再同方案，最后任意更早一次。
    static func previous(for current: TWTrainingCompareInput,
                         in all: [TWTrainingCompareInput]) -> (TWTrainingCompareInput, TWCompareMatch)? {
        let earlier = all.filter { $0.id != current.id && $0.date < current.date }
        guard !earlier.isEmpty else { return nil }
        let sorted = earlier.sorted { $0.date > $1.date }

        let sameDay = sorted.filter { $0.plan == current.plan && $0.day == current.day }
        if let p = sameDay.first { return (p, .sameDayPlan) }
        let samePlan = sorted.filter { $0.plan == current.plan }
        if let p = samePlan.first { return (p, .samePlan) }
        if let p = sorted.first { return (p, .anyPrevious) }
        return nil
    }

    static func compare(current: TWTrainingCompareInput,
                        all: [TWTrainingCompareInput]) -> TWTrainingCompareResult? {
        guard let (prev, match) = previous(for: current, in: all) else { return nil }
        let prevByMove = Dictionary(uniqueKeysWithValues: prev.movements.map { ($0.move, $0) })
        var shared: [TWCompareMove] = []
        for m in current.movements {
            guard let p = prevByMove[m.move] else { continue }
            shared.append(TWCompareMove(move: m.move,
                                        prevWeight: p.bestWeight, prevReps: p.bestReps,
                                        curWeight: m.bestWeight, curReps: m.bestReps))
        }
        return TWTrainingCompareResult(match: match,
                                       previous: prev,
                                       tonnageDelta: current.tonnage - prev.tonnage,
                                       setsDelta: current.sets - prev.sets,
                                       minutesDelta: current.minutes - prev.minutes,
                                       sharedMoves: shared)
    }
}

/// 3.110：训练洞察。按筛选范围内的历史记录，比较同一动作最早与最近一次最佳组的估算 1RM。
struct TWInsightMove: Identifiable, Hashable {
    var id: String { move }
    let move: String
    let sessions: Int
    let firstDate: String
    let lastDate: String
    let firstWeight: Double
    let firstReps: Int
    let lastWeight: Double
    let lastReps: Int
    let deltaE1RM: Double
    let percent: Double

    var deltaText: String {
        "\(deltaE1RM > 0 ? "+" : "−")\(TWTrainingDigest.fmtKg(abs(deltaE1RM))) kg"
    }

    var percentText: String {
        String(format: "%+.0f%%", percent)
    }

    var firstText: String { "\(TWTrainingDigest.fmtKg(firstWeight)) kg × \(firstReps)" }
    var lastText: String { "\(TWTrainingDigest.fmtKg(lastWeight)) kg × \(lastReps)" }
    var firstShort: String { TWTrainingInsight.shortDate(firstDate) }
    var lastShort: String { TWTrainingInsight.shortDate(lastDate) }
}

enum TWTrainingInsight {
    /// Epley 估算 1RM，和力量曲线 / PR 共用同一口径。
    static func e1rm(_ weight: Double, _ reps: Int) -> Double {
        weight * (1 + Double(reps) / 30)
    }

    /// "2026-12-18" → "12/18"；解析失败时原样返回。
    static func shortDate(_ date: String) -> String {
        let p = date.split(separator: "-")
        guard p.count == 3 else { return date }
        return "\(p[1])/\(p[2])"
    }

    /// 只保留真正有提升的负重动作：同一动作至少跨两个日期，最近一次最佳组 e1RM 高于最早一次。
    /// 排序按 e1RM 增长公斤数降序；同涨幅时练得次数多的靠前，再按动作名稳定排序。
    static func movers(in inputs: [TWTrainingCompareInput], limit: Int = 3) -> [TWInsightMove] {
        guard limit > 0 else { return [] }
        // 动作 → 日期 → 当天最佳组（同一天多条记录只留 e1RM 最高的）
        var byMove: [String: [String: TWMovementDigest]] = [:]
        for s in inputs {
            for m in s.movements where m.bestWeight > 0 && m.bestReps > 0 {
                var dates = byMove[m.move] ?? [:]
                if let old = dates[s.date] {
                    if e1rm(m.bestWeight, m.bestReps) > e1rm(old.bestWeight, old.bestReps) + 0.001 {
                        dates[s.date] = m
                    }
                } else {
                    dates[s.date] = m
                }
                byMove[m.move] = dates
            }
        }

        var out: [TWInsightMove] = []
        for (move, dates) in byMove {
            let keys = dates.keys.sorted()
            guard keys.count >= 2,
                  let first = dates[keys[0]],
                  let last = dates[keys[keys.count - 1]] else { continue }
            let start = e1rm(first.bestWeight, first.bestReps)
            let end = e1rm(last.bestWeight, last.bestReps)
            let delta = end - start
            guard delta > 0.05 else { continue }
            out.append(TWInsightMove(move: move,
                                     sessions: keys.count,
                                     firstDate: keys[0],
                                     lastDate: keys[keys.count - 1],
                                     firstWeight: first.bestWeight, firstReps: first.bestReps,
                                     lastWeight: last.bestWeight, lastReps: last.bestReps,
                                     deltaE1RM: delta,
                                     percent: start > 0 ? delta / start * 100 : 0))
        }
        out.sort {
            if abs($0.deltaE1RM - $1.deltaE1RM) > 0.001 { return $0.deltaE1RM > $1.deltaE1RM }
            if $0.sessions != $1.sessions { return $0.sessions > $1.sessions }
            return $0.move < $1.move
        }
        return Array(out.prefix(limit))
    }
}

/// 3.110：近 N 周训练节奏。按自然周（周一到周日）汇总筛选后的训练次数、组数与吨位。
struct TWWeekTrend: Identifiable, Hashable {
    var id: String { startDate }
    let startDate: String   // 周一，yyyy-MM-dd
    let label: String       // M/d
    let sessions: Int
    let sets: Int
    let tonnage: Double
}

enum TWTrainingTrend {
    private static var utcCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal
    }

    /// 严格解析 yyyy-MM-dd；非法日期返回 nil，不把脏数据算进周趋势。
    static func parseDate(_ raw: String) -> Date? {
        let p = raw.split(separator: "-")
        guard p.count == 3,
              let y = Int(p[0]), let m = Int(p[1]), let d = Int(p[2]),
              (1...12).contains(m), (1...31).contains(d) else { return nil }
        var comps = DateComponents()
        comps.year = y; comps.month = m; comps.day = d; comps.hour = 12
        let cal = utcCalendar
        guard let date = cal.date(from: comps) else { return nil }
        let back = cal.dateComponents([.year, .month, .day], from: date)
        guard back.year == y, back.month == m, back.day == d else { return nil }
        return date
    }

    static func dateString(_ date: Date) -> String {
        let c = utcCalendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// 所在自然周的周一（周一为一周起点，周日归上一周）。
    static func monday(of date: Date) -> Date {
        let cal = utcCalendar
        let weekday = cal.component(.weekday, from: date) // 周日 1，周一 2 … 周六 7
        let back = (weekday + 5) % 7
        return cal.date(byAdding: .day, value: -back, to: date) ?? date
    }

    /// 以 today 所在周为最后一周，往前返回 weeks 个自然周（时间正序）。
    static func points(in inputs: [TWTrainingCompareInput], weeks: Int = 6, today: String) -> [TWWeekTrend] {
        guard weeks > 0, let todayDate = parseDate(today) else { return [] }
        let cal = utcCalendar
        let currentMonday = monday(of: todayDate)

        var bucket: [String: (sessions: Int, sets: Int, tonnage: Double)] = [:]
        for s in inputs {
            guard let d = parseDate(s.date) else { continue }
            let key = dateString(monday(of: d))
            var acc = bucket[key] ?? (0, 0, 0)
            acc.sessions += 1
            acc.sets += s.sets
            acc.tonnage += s.tonnage
            bucket[key] = acc
        }

        var out: [TWWeekTrend] = []
        for i in stride(from: weeks - 1, through: 0, by: -1) {
            guard let m = cal.date(byAdding: .day, value: -7 * i, to: currentMonday) else { continue }
            let key = dateString(m)
            let acc = bucket[key] ?? (0, 0, 0)
            out.append(TWWeekTrend(startDate: key,
                                   label: TWTrainingInsight.shortDate(key),
                                   sessions: acc.sessions,
                                   sets: acc.sets,
                                   tonnage: acc.tonnage))
        }
        return out
    }

    /// 一句话节奏总结：活跃周数、总组数、本周与上周对比。
    static func recencyText(points: [TWWeekTrend]) -> String {
        guard !points.isEmpty else { return "" }
        let active = points.filter { $0.sessions > 0 }.count
        let totalSets = points.reduce(0) { $0 + $1.sets }
        var parts = ["\(points.count) 周里 \(active) 周在练", "共 \(totalSets) 组"]
        if let cur = points.last, let prev = points.dropLast().last {
            if cur.sets == 0 && prev.sets == 0 {
                // 两周都没练就不硬写环比，避免制造压力
            } else if prev.sets == 0 {
                parts.append("本周已练 \(cur.sets) 组")
            } else if cur.sets > prev.sets {
                parts.append("本周比上周多 \(cur.sets - prev.sets) 组")
            } else if cur.sets < prev.sets {
                parts.append("本周比上周少 \(prev.sets - cur.sets) 组")
            } else {
                parts.append("本周与上周持平")
            }
        }
        return parts.joined(separator: " · ")
    }
}

/// 训练记录专项 CSV：训练汇总 + 每组明细。带 UTF-8 BOM，Excel 打开中文不乱码。
struct TWTrainingCSVSet: Hashable {
    var date: String
    var move: String
    var weight: Double
    var reps: Int
    var rir: Int?
    var warmup: Bool
}

enum TWTrainingCSV {
    struct Row {
        var date: String
        var plan: String
        var day: String
        var moves: Int
        var sets: Int
        var plannedSets: Int?
        var minutes: Int
        var tonnage: Double
        var warmupSets: Int
        var moveNames: [String]
        var note: String
        var setRows: [TWTrainingCSVSet]
    }

    /// RFC 4180：含逗号 / 双引号 / 换行时整体加引号，内部引号翻倍。
    static func escape(_ raw: String) -> String {
        if raw.contains(",") || raw.contains("\"") || raw.contains("\n") || raw.contains("\r") {
            return "\"" + raw.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return raw
    }

    static func completion(sets: Int, planned: Int?) -> String {
        guard let planned, planned > 0 else { return "" }
        let pct = min(100, Int((Double(sets) / Double(planned) * 100).rounded()))
        return "\(pct)%"
    }

    static func table(rows: [Row]) -> String {
        var lines: [String] = []
        lines.append("Persist 训练记录 CSV")
        lines.append("")
        lines.append("【训练汇总】")
        lines.append("日期,方案,训练日,动作数,正式组数,计划组数,完成率,时长分,总容量kg,热身组,动作,备注")
        for r in rows {
            lines.append([
                r.date,
                escape(r.plan),
                escape(r.day),
                "\(r.moves)",
                "\(r.sets)",
                r.plannedSets.map(String.init) ?? "",
                completion(sets: r.sets, planned: r.plannedSets),
                "\(r.minutes)",
                String(format: "%.0f", r.tonnage),
                "\(r.warmupSets)",
                escape(r.moveNames.joined(separator: " / ")),
                escape(r.note)
            ].joined(separator: ","))
        }
        lines.append("")

        lines.append("【每组明细】")
        lines.append("日期,动作,重量kg,次数,RIR,类型")
        for r in rows {
            for s in r.setRows {
                lines.append([
                    s.date,
                    escape(s.move),
                    String(format: "%.1f", s.weight),
                    "\(s.reps)",
                    s.rir.map(String.init) ?? "",
                    s.warmup ? "热身" : "正式"
                ].joined(separator: ","))
            }
        }
        return lines.joined(separator: "\n")
    }

    static func fileData(rows: [Row]) -> Data? {
        ("\u{FEFF}" + table(rows: rows)).data(using: .utf8)
    }
}