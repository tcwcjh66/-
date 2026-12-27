import XCTest

/// 3.114：计划闭环、疲劳减载、方案对比、身体×训练联动、里程碑、分享快照与 Watch 看板摘要。
final class Feature3114Tests: XCTestCase {

    // MARK: - 计划顺延 / 补练 / 跳过动作

    private func planDays() -> [TWPlanDaySummary] {
        [
            TWPlanDaySummary(index: 0, title: "推日", moveNames: ["杠铃卧推", "上斜哑铃卧推", "绳索夹胸"]),
            TWPlanDaySummary(index: 1, title: "拉日", moveNames: ["引体向上", "杠铃划船", "面拉"]),
            TWPlanDaySummary(index: 2, title: "腿日", moveNames: ["杠铃深蹲", "罗马尼亚硬拉", "腿举"])
        ]
    }

    private func planSession(plan: String = "三分化", day: String, date: String,
                             skipped: [String] = []) -> TWPlanSessionInput {
        TWPlanSessionInput(plan: plan, day: day, date: date, sets: 12,
                           tonnage: 3200, minutes: 55, skippedMoves: skipped)
    }

    func testPlanFlowNoHistoryStartsAtFirstDay() {
        let s = TWPlanFlow.suggest(planName: "三分化", days: planDays(), sessions: [],
                                   today: "2026-12-26")
        XCTAssertEqual(s?.kind, .noHistory)
        XCTAssertEqual(s?.nextDayIndex, 0)
        XCTAssertEqual(s?.nextDayTitle, "推日")
        XCTAssertFalse(s?.isActionable ?? true)
        XCTAssertNil(TWPlanFlow.suggest(planName: "三分化", days: [], sessions: [],
                                        today: "2026-12-26"))
    }

    func testPlanFlowRotatesAndWrapsNextDay() {
        // 昨天练了推日 → 今天接拉日
        let recent = [planSession(day: "推日", date: "2026-12-25")]
        let s = TWPlanFlow.suggest(planName: "三分化", days: planDays(), sessions: recent,
                                   today: "2026-12-26")
        XCTAssertEqual(s?.kind, .onTrack)
        XCTAssertEqual(s?.nextDayIndex, 1)
        XCTAssertEqual(s?.nextDayTitle, "拉日")
        XCTAssertEqual(s?.daysSinceLast, 1)
        XCTAssertFalse(s?.isActionable ?? true)

        // 上次练了腿日 → 轮换回到推日
        let leg = [planSession(day: "腿日", date: "2026-12-25")]
        let wrap = TWPlanFlow.suggest(planName: "三分化", days: planDays(), sessions: leg,
                                      today: "2026-12-26")
        XCTAssertEqual(wrap?.nextDayIndex, 0)
        XCTAssertEqual(wrap?.nextDayTitle, "推日")
    }

    func testPlanFlowResumeAndOverdue() {
        let days = planDays()
        // 隔 2 天：提示接上，但还不算逾期
        let resume = TWPlanFlow.suggest(planName: "三分化", days: days,
                                        sessions: [planSession(day: "推日", date: "2026-12-24")],
                                        today: "2026-12-26")
        XCTAssertEqual(resume?.kind, .resume)
        XCTAssertEqual(resume?.daysSinceLast, 2)
        XCTAssertEqual(resume?.nextDayIndex, 1)
        XCTAssertFalse(resume?.isActionable ?? true)

        // 5 天没练：逾期，直接顺延到轮换的下一天（不跳天、不补旧课）
        let overdue = TWPlanFlow.suggest(planName: "三分化", days: days,
                                         sessions: [planSession(day: "推日", date: "2026-12-21")],
                                         today: "2026-12-26")
        XCTAssertEqual(overdue?.kind, .overdue)
        XCTAssertTrue(overdue?.isOverdue ?? false)
        XCTAssertTrue(overdue?.isActionable ?? false)
        XCTAssertEqual(overdue?.nextDayIndex, 1)
        XCTAssertEqual(overdue?.nextDayTitle, "拉日")
        XCTAssertEqual(overdue?.daysSinceLast, 5)

        // 10 天没练也是顺延下一练，不会要求补完落下的课
        let long = TWPlanFlow.suggest(planName: "三分化", days: days,
                                      sessions: [planSession(day: "腿日", date: "2026-12-16")],
                                      today: "2026-12-26")
        XCTAssertEqual(long?.kind, .overdue)
        XCTAssertEqual(long?.nextDayIndex, 0)
        XCTAssertEqual(long?.daysSinceLast, 10)
    }

    func testPlanFlowCarryoverMovesAreDedupedAndStillInPlan() {
        let last = planSession(day: "推日", date: "2026-12-25",
                               skipped: ["上斜哑铃卧推", "早已删掉的动作", "上斜哑铃卧推", "  "])
        let s = TWPlanFlow.suggest(planName: "三分化", days: planDays(), sessions: [last],
                                   today: "2026-12-26")
        XCTAssertEqual(s?.carryoverMoves, ["上斜哑铃卧推"])
        XCTAssertEqual(s?.carryoverDayIndex, 0) // 只出现在推日
        XCTAssertTrue(s?.hasCarryover ?? false)
        XCTAssertTrue(s?.isActionable ?? false)
        XCTAssertTrue(s?.detail.contains("上斜哑铃卧推") ?? false)
        // 下一次仍是下周的拉日，不会被跳过动作带偏轮换
        XCTAssertEqual(s?.nextDayIndex, 1)

        // 只保留仍有效的动作：全是不存在的动作时不算补回
        let gone = planSession(day: "推日", date: "2026-12-25", skipped: ["不存在的动作"])
        let s2 = TWPlanFlow.suggest(planName: "三分化", days: planDays(), sessions: [gone],
                                    today: "2026-12-26")
        XCTAssertTrue(s2?.carryoverMoves.isEmpty ?? false)
        XCTAssertNil(s2?.carryoverDayIndex)
    }

    func testPlanFlowCarryoverChoosesOverlapDayAndPrioritize() {
        // 跳过了腿日的深蹲与腿举 → 补回日仍是腿日
        let last = planSession(day: "推日", date: "2026-12-25", skipped: ["杠铃深蹲", "腿举"])
        let s = TWPlanFlow.suggest(planName: "三分化", days: planDays(), sessions: [last],
                                   today: "2026-12-26")
        XCTAssertEqual(s?.carryoverDayIndex, 2)
        XCTAssertTrue(s?.detail.contains("腿日") ?? false)

        XCTAssertEqual(TWPlanFlow.prioritize(names: ["杠铃卧推", "上斜哑铃卧推", "绳索夹胸", "面拉"],
                                             carryover: ["绳索夹胸", "面拉"]),
                       ["绳索夹胸", "面拉", "杠铃卧推", "上斜哑铃卧推"])
        // 没有命中时保持原顺序
        XCTAssertEqual(TWPlanFlow.prioritize(names: ["A", "B", "C"], carryover: ["X"]), ["A", "B", "C"])
        XCTAssertEqual(TWPlanFlow.prioritize(names: ["A", "B"], carryover: []), ["A", "B"])
        XCTAssertEqual(TWPlanFlow.daysBetween("2026-12-26", "2027-01-02"), 7)
        XCTAssertNil(TWPlanFlow.daysBetween("bad", "2026-12-26"))
    }

    // MARK: - 连续高疲劳 / 减载周

    func testFatigueAdvisorRirAverageTriggers() {
        // 6 个正式组，平均 1.0：贴近力竭
        let advice = TWFatigueAdvisor.advice(recentRirs: [0, 1, 1, 1, 1, 2],
                                             hardWeekStreak: 0, sleepDebtMin: 0,
                                             stalledCount: 0, isDeloadWeek: false)
        XCTAssertNotNil(advice)
        XCTAssertTrue(advice?.reasons.first?.contains("平均余力") ?? false)
        XCTAssertTrue(advice?.detail.contains("组数减半") ?? false)

        // 只有 5 组：样本不够，不报
        XCTAssertNil(TWFatigueAdvisor.advice(recentRirs: [0, 0, 0, 0, 0],
                                             hardWeekStreak: 0, sleepDebtMin: 0,
                                             stalledCount: 0, isDeloadWeek: false))
        // 平均 1.5：还有余力，不报
        XCTAssertNil(TWFatigueAdvisor.advice(recentRirs: [1, 1, 2, 2, 2, 1],
                                             hardWeekStreak: 0, sleepDebtMin: 0,
                                             stalledCount: 0, isDeloadWeek: false))
        // 不在 0...5 的脏 RIR 被忽略
        XCTAssertNil(TWFatigueAdvisor.advice(recentRirs: [0, 0, 0, 0, 0, 9, 12],
                                             hardWeekStreak: 0, sleepDebtMin: 0,
                                             stalledCount: 0, isDeloadWeek: false))
    }

    func testFatigueAdvisorOtherSignalsAndDeload() {
        XCTAssertNil(TWFatigueAdvisor.advice(recentRirs: [], hardWeekStreak: 2, sleepDebtMin: 60,
                                             stalledCount: 0, isDeloadWeek: false))
        let sleep = TWFatigueAdvisor.advice(recentRirs: [], hardWeekStreak: 0, sleepDebtMin: 240,
                                            stalledCount: 0, isDeloadWeek: false)
        XCTAssertTrue(sleep?.reasons.contains(where: { $0.contains("睡眠缺口") }) ?? false)

        let stalled = TWFatigueAdvisor.advice(recentRirs: [], hardWeekStreak: 0, sleepDebtMin: 0,
                                              stalledCount: 2, isDeloadWeek: false)
        XCTAssertTrue(stalled?.reasons.contains(where: { $0.contains("卡住") }) ?? false)

        let hard = TWFatigueAdvisor.advice(recentRirs: [], hardWeekStreak: 6, sleepDebtMin: 0,
                                           stalledCount: 0, isDeloadWeek: false)
        XCTAssertTrue(hard?.reasons.contains(where: { $0.contains("连续 6 周") }) ?? false)

        // 多个信号合并成一条建议
        let combo = TWFatigueAdvisor.advice(recentRirs: [0, 0, 1, 1, 1, 1], hardWeekStreak: 6,
                                            sleepDebtMin: 300, stalledCount: 3, isDeloadWeek: false)
        XCTAssertEqual(combo?.reasons.count, 4)

        // 已经是减载周：不重复建议
        XCTAssertNil(TWFatigueAdvisor.advice(recentRirs: [0, 0, 0, 0, 0, 0], hardWeekStreak: 8,
                                             sleepDebtMin: 400, stalledCount: 4, isDeloadWeek: true))
    }

    // MARK: - 多方案对比

    private func compareInput(plan: String, date: String, sets: Int, minutes: Int,
                              tonnage: Double, skipped: [String] = []) -> TWPlanSessionInput {
        TWPlanSessionInput(plan: plan, day: "D", date: date, sets: sets, tonnage: tonnage,
                           minutes: minutes, skippedMoves: skipped)
    }

    func testPlanCompareTotalsRankingAndBadges() {
        let plans = [
            TWPlanMeta(name: "A 方案", tag: "增肌", daysPerWeek: 4),
            TWPlanMeta(name: "B 方案", tag: "力量", daysPerWeek: 3),
            TWPlanMeta(name: "C 方案", tag: "徒手", daysPerWeek: 2)
        ]
        let today = "2026-12-20"
        let sessions = [
            compareInput(plan: "A 方案", date: "2026-12-19", sets: 12, minutes: 50, tonnage: 1000, skipped: ["面拉"]),
            compareInput(plan: "A 方案", date: "2026-12-10", sets: 10, minutes: 40, tonnage: 1000),
            compareInput(plan: "A 方案", date: "2026-10-01", sets: 8, minutes: 35, tonnage: 500),
            compareInput(plan: "B 方案", date: "2026-10-02", sets: 9, minutes: 45, tonnage: 9000),
            // 今天的训练不算进已结算的另一个未来日期之外，但近 30 天包含今天
            compareInput(plan: "B 方案", date: "2026-12-20", sets: 4, minutes: 20, tonnage: 300)
        ]
        let stats = TWPlanCompare.build(plans: plans, sessions: sessions, today: today)
        XCTAssertEqual(stats.count, 3)
        let a = stats.first { $0.name == "A 方案" }!
        XCTAssertEqual(a.sessions, 3)
        XCTAssertEqual(a.sets, 30)
        XCTAssertEqual(a.minutes, 125)
        XCTAssertEqual(a.tonnage, 2500, accuracy: 0.001)
        XCTAssertEqual(a.skipped, 1)
        XCTAssertEqual(a.sessions30, 2)
        XCTAssertEqual(a.tonnage30, 2000, accuracy: 0.001)
        XCTAssertEqual(a.lastDate, "2026-12-19")
        XCTAssertEqual(a.avgSets, 10)
        XCTAssertEqual(a.avgMinutes, 42)
        XCTAssertTrue(a.tonnageText.contains("kg"))

        let b = stats.first { $0.name == "B 方案" }!
        XCTAssertEqual(b.sessions, 2)
        XCTAssertEqual(b.sessions30, 1)
        XCTAssertEqual(b.tonnage30, 300, accuracy: 0.001)
        let c = stats.first { $0.name == "C 方案" }!
        XCTAssertEqual(c.sessions, 0)
        XCTAssertEqual(c.lastDate, "")
        XCTAssertEqual(c.avgSets, 0)

        let ranked = TWPlanCompare.ranked(stats)
        XCTAssertEqual(ranked.map(\.name), ["A 方案", "B 方案", "C 方案"])

        let badges = TWPlanCompare.badges(stats)
        XCTAssertTrue(badges["B 方案"]?.contains("容量最高") ?? false)
        XCTAssertTrue(badges["A 方案"]?.contains("出勤最多") ?? false)
        XCTAssertTrue(badges["A 方案"]?.contains("近 30 天最勤") ?? false)
        XCTAssertFalse(badges["A 方案"]?.contains("最近活跃") ?? true)
        XCTAssertTrue(badges["B 方案"]?.contains("最近活跃") ?? false)
        XCTAssertNil(badges["C 方案"])

        // 完全没有训练时没有任何标签
        let empty = TWPlanCompare.build(plans: plans, sessions: [], today: today)
        XCTAssertTrue(TWPlanCompare.badges(empty).isEmpty)
    }

    // MARK: - 连续打卡里程碑

    func testStreakMilestones() {
        XCTAssertEqual(TWTrainingCalendar.milestoneDays, [7, 30, 100])
        let ms = TWTrainingCalendar.milestones(current: 12, longest: 35)
        XCTAssertEqual(ms.map(\.days), [7, 30, 100])
        XCTAssertTrue(ms[0].unlocked)
        XCTAssertTrue(ms[1].unlocked)
        XCTAssertFalse(ms[2].unlocked)
        XCTAssertEqual(ms[0].remaining, 0)
        XCTAssertEqual(ms[2].remaining, 88)
        XCTAssertEqual(ms[2].title, "连续 100 天")

        let fresh = TWTrainingCalendar.milestones(current: 3, longest: 3)
        XCTAssertFalse(fresh[0].unlocked)
        XCTAssertEqual(fresh[0].remaining, 4)
        // 曾经冲到过 30 天但当前断了：里程碑仍算解锁
        let back = TWTrainingCalendar.milestones(current: 0, longest: 30)
        XCTAssertTrue(back[0].unlocked)
        XCTAssertTrue(back[1].unlocked)
        XCTAssertEqual(back[2].remaining, 100)
    }

    // MARK: - 月报 / 纪录榜分享快照

    private func monthInputs(count: Int) -> [TWTrainingCompareInput] {
        (1...max(1, count)).map { day in
            TWTrainingCompareInput(id: UUID(),
                                   date: String(format: "2026-12-%02d", day),
                                   plan: "三分化", day: "推日",
                                   sets: 5, minutes: 30, tonnage: 500,
                                   movements: [TWMovementDigest(move: "杠铃卧推", sets: 5,
                                                                bestWeight: 60, bestReps: 8,
                                                                tonnage: 500)])
        }
    }

    func testMonthShareSnapshotVerdictsAndFields() {
        let report = TWMonthlyReportBuilder.build(from: monthInputs(count: 16), monthKey: "2026-12")
        let snap = TWInsightShare.month(report)
        XCTAssertEqual(snap.title, "2026 年 12 月")
        XCTAssertEqual(snap.sessions, 16)
        XCTAssertEqual(snap.activeDays, 16)
        XCTAssertEqual(snap.sets, 80)
        XCTAssertEqual(snap.verdict, "这个月练得很扎实")
        XCTAssertEqual(snap.topMove, "杠铃卧推")
        XCTAssertEqual(snap.topMoveSets, 80)
        XCTAssertEqual(snap.weekSets.count, 5)
        XCTAssertEqual(snap.weekSets, [35, 35, 10, 0, 0])
        XCTAssertEqual(snap.weekLabels.count, 5)
        XCTAssertTrue(snap.tonnageText.contains("kg"))

        let eight = TWMonthlyReportBuilder.build(from: monthInputs(count: 8), monthKey: "2026-12")
        XCTAssertEqual(TWInsightShare.month(eight).verdict, "这个月节奏保住了")
        let one = TWMonthlyReportBuilder.build(from: monthInputs(count: 1), monthKey: "2026-12")
        XCTAssertEqual(TWInsightShare.month(one).verdict, "这个月重新找回节奏")
        let empty = TWMonthlyReportBuilder.build(from: [], monthKey: "2026-12")
        let emptySnap = TWInsightShare.month(empty)
        XCTAssertEqual(emptySnap.verdict, "这个月还没有训练")
        XCTAssertEqual(emptySnap.sessions, 0)
        XCTAssertEqual(emptySnap.topMove, "")
        XCTAssertEqual(emptySnap.weekSets, [0, 0, 0, 0, 0])
    }

    func testPRShareSnapshotLimitsAndEmptyState() {
        let sets = (0..<7).map { i in
            TWPRBoardSetInput(code: "mv_\(i)", move: "动作 \(i)", weight: Double(100 - i * 5),
                              reps: 5, date: "2026-12-01", warmup: false)
        }
        let rows = TWPRBoard.build(from: sets)
        XCTAssertEqual(rows.count, 7)
        let snap = TWInsightShare.pr(rows, limit: 5)
        XCTAssertEqual(snap.title, "个人纪录榜")
        XCTAssertEqual(snap.rows.count, 5)
        XCTAssertEqual(snap.rows.map(\.rank), [1, 2, 3, 4, 5])
        XCTAssertEqual(snap.rows.first?.move, rows.first?.move)
        XCTAssertFalse(snap.rows.first?.e1rm.isEmpty ?? true)
        XCTAssertEqual(snap.rows.first?.sets, 1)
        XCTAssertTrue(snap.subtitle.contains("7 个动作"))

        let empty = TWInsightShare.pr([], limit: 5)
        XCTAssertTrue(empty.rows.isEmpty)
        XCTAssertEqual(empty.subtitle, "还没有带重量的正式组")

        // 少于 limit 时原样返回
        let three = TWInsightShare.pr(Array(rows.prefix(3)), limit: 5)
        XCTAssertEqual(three.rows.count, 3)
    }

    // MARK: - 身体 × 训练联动

    func testLifestyleWeightTonnageAndProtein() {
        let today = "2026-12-26" // 周六，本周一 12-21
        let weights = [
            TWWeightPoint(date: "2026-12-01", kg: 70.0),
            TWWeightPoint(date: "2026-12-15", kg: 69.4),
            TWWeightPoint(date: "2026-12-25", kg: 69.0)
        ]
        let proteins = [
            TWProteinDay(date: "2026-12-23", protein: 140),
            TWProteinDay(date: "2026-12-24", protein: 100),
            TWProteinDay(date: "2026-12-25", protein: 125),
            TWProteinDay(date: "2026-12-26", protein: 130),
            TWProteinDay(date: "2026-12-22", protein: 110),
            TWProteinDay(date: "2026-11-01", protein: 200) // 窗口外
        ]
        let inputs = [
            TWTrainingCompareInput(id: UUID(), date: "2026-12-02", plan: "P", day: "D",
                                   sets: 8, minutes: 40, tonnage: 640,
                                   movements: []),
            TWTrainingCompareInput(id: UUID(), date: "2026-12-16", plan: "P", day: "D",
                                   sets: 8, minutes: 40, tonnage: 1000,
                                   movements: [])
        ]
        let s = TWLifestyleInsights.build(weights: weights, proteinDays: proteins, hrvDays: [],
                                          inputs: inputs, today: today, proteinGoal: 120,
                                          waterToday: 1500, waterTarget: 2000)
        XCTAssertEqual(s.weeks.count, 4)
        XCTAssertEqual(s.weeks.map(\.weight), [70.0, nil, 69.4, 69.0] as [Double?])
        XCTAssertEqual(s.weeks.map(\.sessions), [1, 0, 1, 0])
        XCTAssertEqual(s.weeks.map(\.tonnage), [640, 0, 1000, 0])
        XCTAssertEqual(s.weightPointCount, 3)
        XCTAssertEqual(s.weightChange ?? 0, -1.0, accuracy: 0.001)
        XCTAssertEqual(s.weightHeadline, "近 4 周体重 −1.0 kg")
        XCTAssertTrue(s.weightDetail.contains("2 次训练"))
        XCTAssertTrue(s.weightDetail.contains("1640 kg"))
        XCTAssertTrue(s.weightDetail.contains("不作因果结论"))
        XCTAssertEqual(s.tonnageTotal, 1640, accuracy: 0.001)
        XCTAssertEqual(s.sessionsTotal, 2)

        XCTAssertEqual(s.proteinLoggedDays, 5)
        XCTAssertEqual(s.proteinHitDays, 3) // 140, 125, 130
        XCTAssertEqual(s.proteinAverage, 121.0, accuracy: 0.001)
        XCTAssertEqual(s.proteinStreak, 2) // 26 与 25 连续达标
        XCTAssertEqual(s.proteinHeadline, "近 14 天蛋白达标 3/5 天")
        XCTAssertTrue(s.proteinDetail.contains("日均 121 g"))
        XCTAssertTrue(s.proteinDetail.contains("目标 120 g"))
        XCTAssertTrue(s.proteinDetail.contains("连续达标 2 天"))
        XCTAssertEqual(s.waterText, "今天饮水 1500/2000 ml · 75%")

        // 今天没记蛋白但昨天达标：连续天数从昨天往前数，不因白天没记断签
        let noToday = TWLifestyleInsights.build(weights: [], proteinDays: Array(proteins.prefix(3)),
                                                hrvDays: [], inputs: [], today: today,
                                                proteinGoal: 120, waterToday: 0, waterTarget: 0)
        XCTAssertEqual(noToday.proteinStreak, 1) // 25 日达标
        XCTAssertTrue(noToday.waterText.contains("还没设饮水目标"))
        XCTAssertEqual(noToday.weightHeadline, "记两次体重就能对照训练量")
        XCTAssertNil(noToday.weightChange)
        XCTAssertTrue(noToday.proteinHeadline.contains("近 14 天蛋白达标"))
    }

    func testLifestyleHRVCorrelation() {
        let today = "2026-12-26"
        let hrv = [
            TWHRVDay(date: "2026-12-21", hrv: 40),
            TWHRVDay(date: "2026-12-22", hrv: 50),
            TWHRVDay(date: "2026-12-23", hrv: 60),
            TWHRVDay(date: "2026-12-24", hrv: 70),
            TWHRVDay(date: "2026-12-20", hrv: 35) // 有 HRV 没训练，不配对
        ]
        let tonnages = [("2026-12-21", 100.0), ("2026-12-22", 110.0),
                        ("2026-12-23", 130.0), ("2026-12-24", 140.0)]
        let inputs = tonnages.map { d, t in
            TWTrainingCompareInput(id: UUID(), date: d, plan: "P", day: "D",
                                   sets: 5, minutes: 30, tonnage: t, movements: [])
        }
        let s = TWLifestyleInsights.build(weights: [], proteinDays: [], hrvDays: hrv,
                                          inputs: inputs, today: today, proteinGoal: 120,
                                          waterToday: 0, waterTarget: 0)
        XCTAssertEqual(s.hrvSampleCount, 4)
        XCTAssertEqual(s.hrvBaseline ?? 0, 55.0, accuracy: 0.001)
        XCTAssertEqual(s.hrvHighTonnage ?? 0, 135.0, accuracy: 0.001)
        XCTAssertEqual(s.hrvLowTonnage ?? 0, 105.0, accuracy: 0.001)
        XCTAssertEqual(s.hrvDeltaPct ?? 0, 28.571, accuracy: 0.01)
        XCTAssertTrue(s.hrvVerdict.contains("平均容量高 29%") || s.hrvVerdict.contains("平均容量高 28%"))
        XCTAssertTrue(s.hrvVerdict.contains("4 天配对"))

        // 只有 3 对：不硬算结论
        let fewer = TWLifestyleInsights.build(weights: [], proteinDays: [], hrvDays: Array(hrv.prefix(3)),
                                              inputs: Array(inputs.prefix(3)), today: today,
                                              proteinGoal: 120, waterToday: 0, waterTarget: 0)
        XCTAssertEqual(fewer.hrvSampleCount, 3)
        XCTAssertNil(fewer.hrvHighTonnage)
        XCTAssertNil(fewer.hrvDeltaPct)
        XCTAssertTrue(fewer.hrvVerdict.contains("至少 4 天"))
        XCTAssertFalse(fewer.hrvVerdict.contains("平均容量"))

        // 同一天两次训练：吨位合并到同一天再与 HRV 配对
        var doubled = Array(inputs.prefix(3))
        doubled.append(TWTrainingCompareInput(id: UUID(), date: "2026-12-21", plan: "P2", day: "D",
                                              sets: 3, minutes: 20, tonnage: 50, movements: []))
        let merged = TWLifestyleInsights.build(weights: [], proteinDays: [], hrvDays: Array(hrv.prefix(3)),
                                              inputs: doubled, today: today, proteinGoal: 120,
                                              waterToday: 0, waterTarget: 0)
        XCTAssertEqual(merged.hrvSampleCount, 3)
        XCTAssertNil(merged.hrvHighTonnage)
    }

    // MARK: - Watch 看板摘要

    private func watchInput(date: String, plan: String = "三分化", day: String = "推日",
                            sets: Int, tonnage: Double) -> TWTrainingCompareInput {
        TWTrainingCompareInput(id: UUID(), date: date, plan: plan, day: day,
                               sets: sets, minutes: 40, tonnage: tonnage, movements: [])
    }

    func testWatchDigestWeeklyMonthlyRecentAndPR() {
        let today = "2026-12-26" // 周六；本周一 12-21
        let inputs = [
            watchInput(date: "2026-12-26", sets: 5, tonnage: 1000),
            watchInput(date: "2026-12-22", plan: "三分化", day: "拉日", sets: 4, tonnage: 800),
            watchInput(date: "2026-12-20", sets: 3, tonnage: 500),
            watchInput(date: "2026-11-30", sets: 6, tonnage: 1500)
        ]
        let pr = TWPRBoard.build(from: [
            TWPRBoardSetInput(code: "mv_bench", move: "杠铃卧推", weight: 70, reps: 5,
                              date: "2026-12-26", warmup: false)
        ]).first
        let d = TWWatchDigest.make(inputs: inputs, today: today, streak: 4, bestPR: pr)
        XCTAssertTrue(d.hasData)
        XCTAssertEqual(d.weekSessions, 2)
        XCTAssertEqual(d.weekSets, 9)
        XCTAssertEqual(d.streak, 4)
        XCTAssertEqual(d.monthSessions, 3)
        XCTAssertEqual(d.monthTonnage, 2300, accuracy: 0.001)
        XCTAssertEqual(d.recentTitle, "三分化 · 推日")
        XCTAssertEqual(d.recentSets, 5)
        XCTAssertFalse(d.recentDate.isEmpty)
        XCTAssertEqual(d.prMove, "杠铃卧推")
        XCTAssertTrue(d.prText.contains("kg"))

        // 未来日期不算「最近」；空数据返回空态
        let future = TWWatchDigest.make(inputs: inputs + [watchInput(date: "2026-12-28", sets: 2, tonnage: 200)],
                                        today: today, streak: 0, bestPR: nil)
        XCTAssertEqual(future.recentTitle, "三分化 · 推日")
        let empty = TWWatchDigest.make(inputs: [], today: today, streak: 0, bestPR: nil)
        XCTAssertFalse(empty.hasData)
        XCTAssertEqual(empty.weekSessions, 0)
        XCTAssertEqual(empty.monthSessions, 0)
        XCTAssertEqual(empty.recentTitle, "")
        XCTAssertEqual(empty.recentDate, "")
        XCTAssertEqual(empty.prMove, "")
        XCTAssertTrue(empty.prText.isEmpty)
    }

    // MARK: - 删除 / 回收站边界 & 备份导入后的派生结果

    func testRecycledSessionExcludedFromDerivedStatisticsAndRestoreBringsItBack() {
        // Store 只把已结算、未删除的 sessions 喂给派生输入；回收站里的记录不参与日历/PR/月报/Watch。
        let active = watchInput(date: "2026-12-25", sets: 5, tonnage: 500)
        let recycled = watchInput(date: "2026-12-20", plan: "P", day: "D", sets: 10, tonnage: 2000)
        let activeSets = [
            TWPRBoardSetInput(code: "mv_a", move: "卧推", weight: 60, reps: 5,
                              date: "2026-12-25", warmup: false)
        ]
        let recycledSets = [
            TWPRBoardSetInput(code: "mv_b", move: "硬拉", weight: 120, reps: 5,
                              date: "2026-12-20", warmup: false)
        ]

        // 已删除：只有 active 的数据
        let calDeleted = TWTrainingCalendar.cells(sessions: [TWCalendarSessionInput(date: active.date, sets: active.sets, tonnage: active.tonnage)],
                                                  today: "2026-12-26")
        let prDeleted = TWPRBoard.build(from: activeSets)
        let monthDeleted = TWMonthlyReportBuilder.build(from: [active], monthKey: "2026-12")
        let watchDeleted = TWWatchDigest.make(inputs: [active], today: "2026-12-26",
                                              streak: 1, bestPR: prDeleted.first)
        XCTAssertEqual(prDeleted.map(\.move), ["卧推"])
        XCTAssertEqual(monthDeleted.sessions, 1)
        XCTAssertEqual(monthDeleted.sets, 5)
        XCTAssertEqual(monthDeleted.tonnage, 500, accuracy: 0.001)
        XCTAssertEqual(watchDeleted.weekSessions, 1)
        XCTAssertFalse(calDeleted.contains(where: { $0.date == "2026-12-20" && $0.sessions > 0 }))

        // 从回收站恢复 / 导入备份后回到 sessions：派生输入重新包含它
        let active2 = [active, recycled]
        let calAll = TWTrainingCalendar.cells(sessions: active2.map { TWCalendarSessionInput(date: $0.date, sets: $0.sets, tonnage: $0.tonnage) },
                                              today: "2026-12-26")
        let prAll = TWPRBoard.build(from: activeSets + recycledSets)
        let monthAll = TWMonthlyReportBuilder.build(from: active2, monthKey: "2026-12")
        let watchAll = TWWatchDigest.make(inputs: active2, today: "2026-12-26",
                                          streak: 1, bestPR: prAll.first)
        XCTAssertEqual(Set(prAll.map(\.move)), Set(["卧推", "硬拉"]))
        XCTAssertEqual(monthAll.sessions, 2)
        XCTAssertEqual(monthAll.sets, 15)
        XCTAssertEqual(watchAll.monthSessions, 2)
        XCTAssertEqual(watchAll.weekSessions, 1) // 12-20 属于上周（周一 12-14 那周）
        XCTAssertTrue(calAll.contains(where: { $0.date == "2026-12-20" && $0.sessions == 1 && $0.sets == 10 }))
        // 日历格子不会泄漏移除日期之外的数据
        XCTAssertFalse(calDeleted.contains(where: { $0.date == "2026-12-20" && $0.sets == 10 }))
    }

    func testBackupImportReplacesDerivedResultsInsteadOfMergingStaleData() {
        // 备份导入会把整份数据替换成备份内容；派生输入重建后必须等于按新数据从零计算的结果。
        let old = monthInputs(count: 4)
        let oldReport = TWMonthlyReportBuilder.build(from: old, monthKey: "2026-12")
        XCTAssertEqual(oldReport.sessions, 4)

        let imported = [
            TWTrainingCompareInput(id: UUID(), date: "2026-12-05", plan: "新方案", day: "全身",
                                   sets: 6, minutes: 35, tonnage: 900,
                                   movements: [TWMovementDigest(move: "高脚杯深蹲", sets: 6,
                                                                bestWeight: 30, bestReps: 10,
                                                                tonnage: 900)]),
            TWTrainingCompareInput(id: UUID(), date: "2026-12-06", plan: "新方案", day: "全身",
                                   sets: 7, minutes: 40, tonnage: 1100,
                                   movements: [TWMovementDigest(move: "高脚杯深蹲", sets: 7,
                                                                bestWeight: 32, bestReps: 10,
                                                                tonnage: 1100)])
        ]
        let rebuilt = TWMonthlyReportBuilder.build(from: imported, monthKey: "2026-12")
        XCTAssertEqual(rebuilt.sessions, 2)
        XCTAssertEqual(rebuilt.sets, 13)
        XCTAssertEqual(rebuilt.minutes, 75)
        XCTAssertEqual(rebuilt.tonnage, 2000, accuracy: 0.001)
        XCTAssertEqual(rebuilt.topMove, "高脚杯深蹲")
        XCTAssertEqual(rebuilt.topMoveSets, 13)
        XCTAssertNotEqual(rebuilt, oldReport)

        let watch = TWWatchDigest.make(inputs: imported, today: "2026-12-06", streak: 2, bestPR: nil)
        XCTAssertEqual(watch.weekSessions, 2) // 12-05、12-06 都在 11-30 开始那周
        XCTAssertEqual(watch.monthSessions, 2)
        XCTAssertEqual(watch.recentTitle, "新方案 · 全身")

        // 导入空备份：所有派生结果回到空态
        let emptyReport = TWMonthlyReportBuilder.build(from: [], monthKey: "2026-12")
        XCTAssertEqual(emptyReport.sessions, 0)
        XCTAssertEqual(emptyReport.topMove, "")
        XCTAssertTrue(TWPRBoard.build(from: []).isEmpty)
    }
}