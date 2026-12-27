import Foundation

// MARK: - 3.114 身体 × 训练联动：体重/吨位、蛋白/饮水达标、HRV/训练容量

struct TWWeightPoint: Equatable {
    let date: String
    let kg: Double
}

struct TWProteinDay: Equatable {
    let date: String
    let protein: Double
}

struct TWHRVDay: Equatable {
    let date: String
    let hrv: Int
}

struct TWWeekWeightTonnage: Identifiable, Equatable {
    let weekStart: String
    let label: String
    let weight: Double?
    let tonnage: Double
    let sessions: Int

    var id: String { weekStart }
}

struct TWLifestyleSummary: Equatable {
    let weeks: [TWWeekWeightTonnage]
    let weightChange: Double?
    let weightPointCount: Int
    let tonnageTotal: Double
    let sessionsTotal: Int
    let weightHeadline: String
    let weightDetail: String

    let proteinHitDays: Int
    let proteinLoggedDays: Int
    let proteinAverage: Double
    let proteinGoal: Double
    let proteinStreak: Int
    let proteinHeadline: String
    let proteinDetail: String

    let waterToday: Int
    let waterTarget: Int
    let waterText: String

    let hrvHighTonnage: Double?
    let hrvLowTonnage: Double?
    let hrvBaseline: Double?
    let hrvDeltaPct: Double?
    let hrvSampleCount: Int
    let hrvVerdict: String
}

enum TWLifestyleInsights {
    static func build(weights: [TWWeightPoint],
                      proteinDays: [TWProteinDay],
                      hrvDays: [TWHRVDay],
                      inputs: [TWTrainingCompareInput],
                      today: String,
                      proteinGoal: Double,
                      waterToday: Int,
                      waterTarget: Int) -> TWLifestyleSummary {
        let goal = proteinGoal > 0 ? proteinGoal : 120
        let cal: Calendar = {
            var c = Calendar(identifier: .gregorian)
            c.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
            return c
        }()

        // 近 4 个自然周：每周取该周最后一次体重 + 当周训练次数/吨位
        var weeks: [TWWeekWeightTonnage] = []
        if let todayDate = TWTrainingTrend.parseDate(today) {
            let monday = TWTrainingTrend.monday(of: todayDate)
            for offset in stride(from: 21, through: 0, by: -7) {
                guard let start = cal.date(byAdding: .day, value: -offset, to: monday),
                      let end = cal.date(byAdding: .day, value: 6, to: start) else { continue }
                let ds = TWTrainingTrend.dateString(start)
                let de = TWTrainingTrend.dateString(end)
                let inWeekW = weights.filter { $0.date >= ds && $0.date <= de }.sorted { $0.date < $1.date }
                let inWeekS = inputs.filter { $0.date >= ds && $0.date <= de }
                let parts = ds.split(separator: "-")
                let label = parts.count == 3 ? "\(Int(parts[1]) ?? 0)/\(Int(parts[2]) ?? 0)" : ds
                weeks.append(TWWeekWeightTonnage(weekStart: ds,
                                                 label: label,
                                                 weight: inWeekW.last?.kg,
                                                 tonnage: inWeekS.reduce(0) { $0 + max(0, $1.tonnage) },
                                                 sessions: inWeekS.count))
            }
        }

        let windowStart = weeks.first?.weekStart ?? today
        let windowEnd: String
        if let lastWeek = weeks.last {
            windowEnd = TWHistoryRange.shift(lastWeek.weekStart, by: 6) ?? lastWeek.weekStart
        } else {
            windowEnd = today
        }
        let windowWeights = weights.filter { $0.date >= windowStart && $0.date <= windowEnd }
            .sorted { $0.date < $1.date }
        let weightChange: Double? = windowWeights.count >= 2
            ? (windowWeights.last?.kg ?? 0) - (windowWeights.first?.kg ?? 0)
            : nil
        let tonnageTotal = weeks.reduce(0) { $0 + $1.tonnage }
        let sessionsTotal = weeks.reduce(0) { $0 + $1.sessions }

        let weightHeadline: String
        let weightDetail: String
        if let ch = weightChange {
            if abs(ch) < 0.2 {
                weightHeadline = "近 4 周体重基本持平"
            } else {
                weightHeadline = String(format: "近 4 周体重 %@%.1f kg", ch > 0 ? "+" : "−", abs(ch))
            }
            weightDetail = "同期 \(sessionsTotal) 次训练 · \(Int(tonnageTotal.rounded())) kg 吨位；只看同周趋势，样本少不作因果结论。"
        } else {
            weightHeadline = "记两次体重就能对照训练量"
            weightDetail = "同期 \(sessionsTotal) 次训练 · \(Int(tonnageTotal.rounded())) kg 吨位；体重至少记两次才看得出方向。"
        }

        // 近 14 天蛋白达标
        let proteinStart = TWHistoryRange.shift(today, by: -13) ?? today
        let validProtein = proteinDays.filter { $0.date >= proteinStart && $0.date <= today && $0.protein > 0 }
        let hitDays = validProtein.filter { $0.protein >= goal }.count
        let loggedDays = validProtein.count
        let avg = loggedDays > 0 ? validProtein.reduce(0) { $0 + $1.protein } / Double(loggedDays) : 0
        var byDay: [String: Double] = [:]
        for p in validProtein { byDay[p.date] = max(byDay[p.date] ?? 0, p.protein) }
        var streak = 0
        var cursor = today
        if (byDay[cursor] ?? 0) < goal, let y = TWHistoryRange.shift(today, by: -1) {
            cursor = y
        }
        while let v = byDay[cursor], v >= goal {
            streak += 1
            guard let prev = TWHistoryRange.shift(cursor, by: -1) else { break }
            cursor = prev
        }
        let proteinHeadline = loggedDays > 0
            ? "近 14 天蛋白达标 \(hitDays)/\(loggedDays) 天"
            : "近 14 天还没有蛋白记录"
        let proteinDetail = loggedDays > 0
            ? "日均 \(Int(avg.rounded())) g · 目标 \(Int(goal.rounded())) g · 连续达标 \(streak) 天"
            : "记下饮食后，这里会统计达标天数、日均蛋白与连续达标。"

        // 今日饮水
        let waterText: String
        if waterTarget > 0 {
            let pct = min(999, Int((Double(max(0, waterToday)) / Double(waterTarget) * 100).rounded()))
            waterText = "今天饮水 \(waterToday)/\(waterTarget) ml · \(pct)%"
        } else {
            waterText = "今天还没设饮水目标"
        }

        // HRV 与训练容量：近 28 天同一天既有 HRV 又有训练吨位的配对
        let hrvStart = TWHistoryRange.shift(today, by: -27) ?? today
        var hrvByDay: [String: Int] = [:]
        for h in hrvDays where h.date >= hrvStart && h.date <= today && h.hrv > 0 {
            hrvByDay[h.date] = max(hrvByDay[h.date] ?? 0, h.hrv)
        }
        var tonnageByDay: [String: Double] = [:]
        for s in inputs where s.date >= hrvStart && s.date <= today && s.tonnage > 0 {
            tonnageByDay[s.date, default: 0] += s.tonnage
        }
        let pairs: [(hrv: Int, tonnage: Double)] = hrvByDay.keys.sorted().compactMap { d in
            guard let h = hrvByDay[d], let t = tonnageByDay[d], t > 0 else { return nil }
            return (h, t)
        }
        var highAvg: Double?
        var lowAvg: Double?
        var baseline: Double?
        var deltaPct: Double?
        let hrvVerdict: String
        if pairs.count >= 4 {
            let sortedHrv = pairs.map { $0.hrv }.sorted()
            let mid = sortedHrv.count / 2
            let median: Double = sortedHrv.count % 2 == 1
                ? Double(sortedHrv[mid])
                : (Double(sortedHrv[mid - 1]) + Double(sortedHrv[mid])) / 2
            baseline = median
            let high = pairs.filter { Double($0.hrv) >= median }.map { $0.tonnage }
            let low = pairs.filter { Double($0.hrv) < median }.map { $0.tonnage }
            if !high.isEmpty && !low.isEmpty {
                let hi = high.reduce(0, +) / Double(high.count)
                let lo = low.reduce(0, +) / Double(low.count)
                highAvg = hi
                lowAvg = lo
                let pct = lo > 0 ? (hi - lo) / lo * 100 : 0
                deltaPct = pct
                if pct >= 8 {
                    hrvVerdict = "HRV 高于个人中位数的日子，平均容量高 \(Int(pct.rounded()))%（\(pairs.count) 天配对，本地粗算仅供观察）。"
                } else if pct <= -8 {
                    hrvVerdict = "HRV 偏低的日子反而练得更多（高 \(Int(abs(pct).rounded()))%）——注意别硬撑（\(pairs.count) 天配对，本地粗算仅供观察）。"
                } else {
                    hrvVerdict = "HRV 高低两组训练容量接近，恢复对容量影响暂不明显（\(pairs.count) 天配对，本地粗算仅供观察）。"
                }
            } else {
                hrvVerdict = "HRV 数值都落在同一侧，暂时拉不开高低分组（\(pairs.count) 天配对）。"
            }
        } else {
            hrvVerdict = "至少 4 天同时有 HRV 和训练记录才能对照，现在只有 \(pairs.count) 天。"
        }

        return TWLifestyleSummary(weeks: weeks,
                                  weightChange: weightChange,
                                  weightPointCount: windowWeights.count,
                                  tonnageTotal: tonnageTotal,
                                  sessionsTotal: sessionsTotal,
                                  weightHeadline: weightHeadline,
                                  weightDetail: weightDetail,
                                  proteinHitDays: hitDays,
                                  proteinLoggedDays: loggedDays,
                                  proteinAverage: avg,
                                  proteinGoal: goal,
                                  proteinStreak: streak,
                                  proteinHeadline: proteinHeadline,
                                  proteinDetail: proteinDetail,
                                  waterToday: waterToday,
                                  waterTarget: waterTarget,
                                  waterText: waterText,
                                  hrvHighTonnage: highAvg,
                                  hrvLowTonnage: lowAvg,
                                  hrvBaseline: baseline,
                                  hrvDeltaPct: deltaPct,
                                  hrvSampleCount: pairs.count,
                                  hrvVerdict: hrvVerdict)
    }
}