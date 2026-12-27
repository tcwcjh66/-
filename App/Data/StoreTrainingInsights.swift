import Foundation

/// 3.113 / 3.114：把 Store 里的训练与身体记录转成纯逻辑分析输入（日历、PR 榜、月报、计划闭环、生活方式与 Watch 看板共用）。
extension TWStore {
    /// 一场训练的吨位：优先用已存值，旧记录回退到逐组重算。
    func trainingTonnageValue(of s: SessionLog) -> Double {
        if let t = s.tonnage { return t }
        return (s.records ?? []).filter { $0.warmup != true }
            .reduce(0) { $0 + $1.weight * Double($1.reps) }
    }

    /// 一场训练的动作小结（正式组，热身不计）。
    func trainingMovements(of s: SessionLog) -> [TWMovementDigest] {
        TWTrainingDigest.movements(from: (s.records ?? []).map {
            TWTrainingSetIn(move: $0.move, weight: $0.weight,
                            reps: $0.reps, warmup: $0.warmup == true)
        })
    }

    /// 单场训练的分析输入；筛选/搜索后的比较、月报与进步榜共用。
    func trainingCompareInput(for s: SessionLog) -> TWTrainingCompareInput {
        TWTrainingCompareInput(id: s.id, date: s.date, plan: s.plan, day: s.day,
                               sets: s.sets, minutes: s.minutes,
                               tonnage: trainingTonnageValue(of: s),
                               movements: trainingMovements(of: s))
    }

    /// 3.114：派生输入按 sessions 失效标记缓存，避免历史页/月报/看板每次重算全部训练。
    func ensureTrainingInsightsCache() {
        guard !insightsCacheValid else { return }
        insightsCachedCompare = sessions.map { trainingCompareInput(for: $0) }
        insightsCachedCalendar = sessions.compactMap { s in
            guard TWTrainingTrend.parseDate(s.date) != nil else { return nil }
            return TWCalendarSessionInput(date: s.date,
                                          sets: s.sets,
                                          tonnage: trainingTonnageValue(of: s))
        }
        var pr: [TWPRBoardSetInput] = []
        pr.reserveCapacity(sessions.reduce(0) { $0 + ($1.records?.count ?? 0) })
        for s in sessions {
            for r in (s.records ?? []) {
                let date = r.date.isEmpty ? s.date : r.date
                let code = r.moveCode ?? moveCode(forName: r.move)
                pr.append(TWPRBoardSetInput(code: code,
                                            move: r.move,
                                            weight: r.weight,
                                            reps: r.reps,
                                            date: date,
                                            warmup: r.warmup == true))
            }
        }
        insightsCachedPR = pr
        insightsCacheValid = true
    }

    func trainingCompareInputs() -> [TWTrainingCompareInput] {
        ensureTrainingInsightsCache()
        return insightsCachedCompare
    }

    /// 近 12 周日历热图输入（只保留可解析的日期）。
    func trainingCalendarInputs() -> [TWCalendarSessionInput] {
        ensureTrainingInsightsCache()
        return insightsCachedCalendar
    }

    /// 个人纪录榜输入：每场逐组明细展开成带动作 code 的正式/热身集合。
    func prBoardInputs() -> [TWPRBoardSetInput] {
        ensureTrainingInsightsCache()
        return insightsCachedPR
    }

    /// 3.114：近 N 天正式组的 RIR 列表，给疲劳减载判断。
    func recentFormalRirs(days: Int = 7) -> [Int] {
        let today = DateFormatter.twDay.string(from: Date())
        let cutoff = TWHistoryRange.shift(today, by: -(max(1, days) - 1)) ?? today
        var out: [Int] = []
        for s in sessions where s.date >= cutoff && s.date <= today {
            for r in (s.records ?? []) where r.warmup != true {
                if let rir = r.rir { out.append(rir) }
            }
        }
        return out
    }

    // MARK: - 3.114 计划闭环 / 方案对比

    private func planSessionInputs() -> [TWPlanSessionInput] {
        sessions.map { s in
            TWPlanSessionInput(plan: s.plan, day: s.day, date: s.date,
                               sets: s.sets, tonnage: trainingTonnageValue(of: s),
                               minutes: s.minutes, skippedMoves: s.skippedMoves ?? [])
        }
    }

    func planFlowSuggestion(for plan: PlanTemplate) -> TWPlanFlowSuggestion? {
        let days = plan.days.enumerated().map { pair in
            TWPlanDaySummary(index: pair.offset, title: pair.element.title,
                             moveNames: pair.element.items.map(\.name))
        }
        return TWPlanFlow.suggest(planName: plan.name,
                                  days: days,
                                  sessions: planSessionInputs(),
                                  today: DateFormatter.twDay.string(from: Date()))
    }

    func planComparisonStats() -> [TWPlanStats] {
        let metas = allPlans.map { TWPlanMeta(name: $0.name, tag: $0.tag, daysPerWeek: $0.daysPerWeek) }
        let stats = TWPlanCompare.build(plans: metas,
                                        sessions: planSessionInputs(),
                                        today: DateFormatter.twDay.string(from: Date()))
        return TWPlanCompare.ranked(stats)
    }

    // MARK: - 3.114 身体 × 训练联动

    func lifestyleSummary() -> TWLifestyleSummary {
        TWLifestyleInsights.build(weights: weightLogs.map { TWWeightPoint(date: $0.id, kg: $0.kg) },
                                  proteinDays: logs.compactMap { d in
                                      guard let p = d.protein, p > 0 else { return nil }
                                      return TWProteinDay(date: d.id, protein: p)
                                  },
                                  hrvDays: logs.compactMap { d in
                                      guard d.hrv > 0 else { return nil }
                                      return TWHRVDay(date: d.id, hrv: d.hrv)
                                  },
                                  inputs: trainingCompareInputs(),
                                  today: DateFormatter.twDay.string(from: Date()),
                                  proteinGoal: proteinGoal,
                                  waterToday: waterML,
                                  waterTarget: waterTargetML)
    }

    // MARK: - 3.114 Watch 看板摘要

    func watchDashboardDigest() -> TWWatchDashboard {
        let best = TWPRBoard.build(from: prBoardInputs()).first
        return TWWatchDigest.make(inputs: trainingCompareInputs(),
                                  today: DateFormatter.twDay.string(from: Date()),
                                  streak: trainingStreak,
                                  bestPR: best)
    }
}