import XCTest

/// 3.113：近 12 周训练日历、个人纪录榜、月度训练报告的纯逻辑回归。
final class Feature3113Tests: XCTestCase {

    // MARK: - 训练日历热图与连续天数

    func testCalendarBuildsTwelveWeekGridAndLevels() {
        let today = "2026-12-26" // 周六
        let inputs = [
            TWCalendarSessionInput(date: "2026-12-26", sets: 8, tonnage: 1000),
            TWCalendarSessionInput(date: "2026-12-25", sets: 5, tonnage: 800),
            TWCalendarSessionInput(date: "2026-12-24", sets: 2, tonnage: 300),
            TWCalendarSessionInput(date: "2026-10-05", sets: 13, tonnage: 1800),
            TWCalendarSessionInput(date: "2026-10-04", sets: 10, tonnage: 900), // 超出 12 周范围
            TWCalendarSessionInput(date: "not-a-date", sets: 3, tonnage: 100)
        ]
        let cells = TWTrainingCalendar.cells(sessions: inputs, today: today)
        XCTAssertEqual(cells.count, 84)
        XCTAssertEqual(cells[0].date, "2026-10-05")
        XCTAssertEqual(cells[0].week, 0)
        XCTAssertEqual(cells[0].weekday, 0)
        XCTAssertEqual(cells[0].sets, 13)
        XCTAssertEqual(cells[0].level, 4)
        XCTAssertFalse(cells[0].isFuture)
        XCTAssertTrue(cells[0].isActive)

        XCTAssertEqual(cells[82].date, "2026-12-26")
        XCTAssertEqual(cells[82].sets, 8)
        XCTAssertEqual(cells[82].level, 2)
        XCTAssertFalse(cells[82].isFuture)

        XCTAssertEqual(cells[83].date, "2026-12-27")
        XCTAssertTrue(cells[83].isFuture)
        XCTAssertEqual(cells[83].level, 0)
        XCTAssertFalse(cells[83].isActive)

        XCTAssertEqual(cells[1].date, "2026-10-06")
        XCTAssertEqual(cells[1].sets, 0)
        XCTAssertEqual(cells[1].level, 0)

        let labels = TWTrainingCalendar.monthLabels(for: cells)
        XCTAssertEqual(labels.count, 12)
        XCTAssertEqual(labels[0], "10月")
        XCTAssertEqual(labels[4], "11月")
        XCTAssertEqual(labels[9], "12月")
        XCTAssertEqual(labels[1], "")
    }

    func testCalendarActiveDatesAndStreaks() {
        let cells = TWTrainingCalendar.cells(sessions: [
            TWCalendarSessionInput(date: "2026-12-24", sets: 4, tonnage: 400),
            TWCalendarSessionInput(date: "2026-12-25", sets: 6, tonnage: 600),
            TWCalendarSessionInput(date: "2026-12-26", sets: 3, tonnage: 300),
            TWCalendarSessionInput(date: "2026-10-05", sets: 10, tonnage: 1000)
        ], today: "2026-12-26")
        let active = TWTrainingCalendar.activeDates(in: cells)
        XCTAssertEqual(active.count, 4)
        XCTAssertEqual(TWTrainingCalendar.currentStreak(activeDates: active, today: "2026-12-26"), 3)
        XCTAssertEqual(TWTrainingCalendar.longestStreak(activeDates: active), 3)

        // 今天还没练时从昨天往前数，不把白天没练算断签
        let yesterday = Set(["2026-12-24", "2026-12-25"])
        XCTAssertEqual(TWTrainingCalendar.currentStreak(activeDates: yesterday, today: "2026-12-26"), 2)
        // 跨月连续
        let crossMonth = Set(["2026-11-30", "2026-12-01"])
        XCTAssertEqual(TWTrainingCalendar.currentStreak(activeDates: crossMonth, today: "2026-12-02"), 2)
        XCTAssertEqual(TWTrainingCalendar.longestStreak(activeDates: crossMonth), 2)
        // 中断后归零
        XCTAssertEqual(TWTrainingCalendar.currentStreak(activeDates: Set(["2026-12-20"]), today: "2026-12-26"), 0)
        XCTAssertEqual(TWTrainingCalendar.longestStreak(activeDates: []), 0)
    }

    // MARK: - 个人纪录榜

    private func prInputs() -> [TWPRBoardSetInput] {
        [
            // 深蹲：e1RM 最高 105×5，最大重量 110×3
            TWPRBoardSetInput(code: "mv_squat", move: "杠铃深蹲", weight: 100, reps: 5,
                              date: "2026-12-01", warmup: false),
            TWPRBoardSetInput(code: "mv_squat", move: "杠铃深蹲", weight: 110, reps: 3,
                              date: "2026-12-08", warmup: false),
            TWPRBoardSetInput(code: "mv_squat", move: "杠铃深蹲", weight: 105, reps: 5,
                              date: "2026-12-15", warmup: false),
            TWPRBoardSetInput(code: "mv_squat", move: "杠铃深蹲", weight: 200, reps: 5,
                              date: "2026-12-15", warmup: true),      // 热身忽略
            TWPRBoardSetInput(code: "mv_squat", move: "杠铃深蹲", weight: 0, reps: 10,
                              date: "2026-12-15", warmup: false),     // 0 重量忽略
            TWPRBoardSetInput(code: "mv_squat", move: "杠铃深蹲", weight: 60, reps: 31,
                              date: "2026-12-15", warmup: false),     // 次数超限忽略
            TWPRBoardSetInput(code: "mv_squat", move: "杠铃深蹲", weight: 80, reps: 5,
                              date: "", warmup: false),               // 空日期忽略
            // 卧推：两次有效
            TWPRBoardSetInput(code: "mv_bench", move: "杠铃平板卧推", weight: 40, reps: 8,
                              date: "2026-11-01", warmup: false),
            TWPRBoardSetInput(code: "mv_bench", move: "杠铃平板卧推", weight: 42.5, reps: 6,
                              date: "2026-11-15", warmup: false),
            // 划船：日期最近但 e1RM 更低
            TWPRBoardSetInput(code: "mv_row", move: "杠铃划船", weight: 50, reps: 5,
                              date: "2026-12-20", warmup: false)
        ]
    }

    func testPRBoardAggregatesBestAndHeaviestSets() {
        let rows = TWPRBoard.build(from: prInputs())
        XCTAssertEqual(rows.map(\.move), ["杠铃深蹲", "杠铃划船", "杠铃平板卧推"])

        let squat = rows[0]
        XCTAssertEqual(squat.code, "mv_squat")
        XCTAssertEqual(squat.formalSets, 3)
        XCTAssertEqual(squat.bestWeight, 105, accuracy: 0.0001)
        XCTAssertEqual(squat.bestReps, 5)
        XCTAssertEqual(squat.bestDate, "2026-12-15")
        XCTAssertEqual(squat.bestE1RM, 122.5, accuracy: 0.0001)
        XCTAssertEqual(squat.heaviestWeight, 110, accuracy: 0.0001)
        XCTAssertEqual(squat.heaviestReps, 3)
        XCTAssertEqual(squat.heaviestDate, "2026-12-08")
        XCTAssertEqual(squat.tonnage, 1355, accuracy: 0.0001)
        XCTAssertEqual(squat.lastDate, "2026-12-15")
        XCTAssertEqual(squat.bestText, "105 kg × 5")
        XCTAssertEqual(squat.heaviestText, "110 kg × 3")

        let bench = rows[2]
        XCTAssertEqual(bench.bestWeight, 42.5, accuracy: 0.0001)
        XCTAssertEqual(bench.bestReps, 6)
        XCTAssertEqual(bench.bestDate, "2026-11-15")
        XCTAssertEqual(bench.formalSets, 2)
    }

    func testPRBoardSortAndSearch() {
        let rows = TWPRBoard.build(from: prInputs())
        // 默认按 1RM：深蹲 122.5 > 划船 58.3 > 卧推 51
        XCTAssertEqual(TWPRBoard.ranked(rows, query: "", sort: .e1rm).map(\.move),
                       ["杠铃深蹲", "杠铃划船", "杠铃平板卧推"])
        // 最近突破：划船 12/20 > 深蹲 12/15 > 卧推 11/15
        XCTAssertEqual(TWPRBoard.ranked(rows, query: "", sort: .recent).map(\.move),
                       ["杠铃划船", "杠铃深蹲", "杠铃平板卧推"])
        // 搜索
        XCTAssertEqual(TWPRBoard.ranked(rows, query: "卧推", sort: .e1rm).map(\.move),
                       ["杠铃平板卧推"])
        XCTAssertTrue(TWPRBoard.ranked(rows, query: "不存在", sort: .e1rm).isEmpty)

        // 按组数：新增一个 4 组的轻重量动作应排第一
        var many = prInputs()
        for i in 1...4 {
            many.append(TWPRBoardSetInput(code: "mv_curl", move: "哑铃弯举", weight: 10, reps: 12,
                                          date: "2026-12-0\(i)", warmup: false))
        }
        let ranked = TWPRBoard.ranked(TWPRBoard.build(from: many), query: "", sort: .sets)
        XCTAssertEqual(ranked.first?.move, "哑铃弯举")
        XCTAssertEqual(ranked.first?.formalSets, 4)
    }

    // MARK: - 月度训练报告

    private func monthInput(_ date: String, sets: Int, minutes: Int, tonnage: Double,
                            moves: [(String, Int)]) -> TWTrainingCompareInput {
        TWTrainingCompareInput(id: UUID(), date: date, plan: "P", day: "D",
                               sets: sets, minutes: minutes, tonnage: tonnage,
                               movements: moves.map {
                                   TWMovementDigest(move: $0.0, sets: $0.1,
                                                    bestWeight: 40, bestReps: 8, tonnage: tonnage)
                               })
    }

    private func reportInputs() -> [TWTrainingCompareInput] {
        [
            monthInput("2026-12-03", sets: 5, minutes: 40, tonnage: 1000,
                       moves: [("杠铃平板卧推", 3), ("杠铃划船", 2)]),
            monthInput("2026-12-10", sets: 8, minutes: 50, tonnage: 1600,
                       moves: [("杠铃平板卧推", 4), ("杠铃深蹲", 4)]),
            monthInput("2026-12-24", sets: 4, minutes: 30, tonnage: 800,
                       moves: [("杠铃深蹲", 4)]),
            monthInput("2026-11-12", sets: 10, minutes: 45, tonnage: 2000,
                       moves: [("杠铃深蹲", 6)]),
            monthInput("2026-11-20", sets: 6, minutes: 30, tonnage: 1700,
                       moves: [("杠铃平板卧推", 4)])
        ]
    }

    func testMonthlyReportTotalsWeeksAndTopMove() {
        let inputs = reportInputs()
        XCTAssertEqual(TWMonthlyReportBuilder.months(from: inputs), ["2026-12", "2026-11"])
        XCTAssertEqual(TWMonthlyReportBuilder.previousMonthKey("2026-01"), "2025-12")
        XCTAssertEqual(TWMonthlyReportBuilder.previousMonthKey("2026-12"), "2026-11")
        XCTAssertNil(TWMonthlyReportBuilder.previousMonthKey("bad"))

        let r = TWMonthlyReportBuilder.build(from: inputs, monthKey: "2026-12")
        XCTAssertEqual(r.title, "2026 年 12 月")
        XCTAssertEqual(r.sessions, 3)
        XCTAssertEqual(r.activeDays, 3)
        XCTAssertEqual(r.sets, 17)
        XCTAssertEqual(r.minutes, 120)
        XCTAssertEqual(r.tonnage, 3400, accuracy: 0.0001)
        XCTAssertEqual(r.averageMinutes, 40)
        XCTAssertEqual(r.averageSets, 6)
        XCTAssertEqual(r.topMove, "杠铃深蹲")
        XCTAssertEqual(r.topMoveSets, 8)
        XCTAssertEqual(r.tonnageTextShort, "3400 kg")
        XCTAssertTrue(r.hasPrevious)

        XCTAssertEqual(r.prevSessions, 2)
        XCTAssertEqual(r.prevSets, 16)
        XCTAssertEqual(r.prevMinutes, 75)
        XCTAssertEqual(r.prevTonnage, 3700, accuracy: 0.0001)
        XCTAssertEqual(r.sessionsDeltaText, "较上月 +1 次")
        XCTAssertEqual(r.setsDeltaText, "较上月 +1 组")
        XCTAssertEqual(r.minutesDeltaText, "较上月 +45 分")
        XCTAssertEqual(r.tonnageDeltaText, "较上月 −8%")

        XCTAssertEqual(r.weeks.count, 5)
        XCTAssertEqual(r.weeks[0].sessions, 1)
        XCTAssertEqual(r.weeks[0].sets, 5)
        XCTAssertEqual(r.weeks[0].activeDays, 1)
        XCTAssertEqual(r.weeks[1].sets, 8)
        XCTAssertEqual(r.weeks[2].sets, 0)
        XCTAssertEqual(r.weeks[3].sets, 4)
        XCTAssertEqual(r.weeks[3].tonnage, 800, accuracy: 0.0001)
        XCTAssertEqual(r.weeks[4].sessions, 0)
    }

    func testMonthlyReportEmptyMonthAndDeltaHelpers() {
        let inputs = reportInputs()
        let empty = TWMonthlyReportBuilder.build(from: inputs, monthKey: "2026-10")
        XCTAssertEqual(empty.sessions, 0)
        XCTAssertEqual(empty.weeks.count, 5)
        XCTAssertTrue(empty.weeks.allSatisfy { $0.sets == 0 && $0.sessions == 0 })
        XCTAssertEqual(empty.topMove, "")
        XCTAssertEqual(empty.tonnageDeltaText, "本月还没有训练")
        XCTAssertFalse(empty.hasPrevious, "10 月本身和上个月 9 月都没有记录")

        XCTAssertEqual(TWMonthlyReportBuilder.percentDelta(current: 100, previous: 0), "上月无可对比数据")
        XCTAssertEqual(TWMonthlyReportBuilder.percentDelta(current: 100, previous: 100), "与上月持平")
        XCTAssertEqual(TWMonthlyReportBuilder.percentDelta(current: 150, previous: 100), "较上月 +50%")
        XCTAssertEqual(TWMonthlyReportBuilder.countDelta(current: 3, previous: 3, unit: "次"), "与上月持平")
        XCTAssertEqual(TWMonthlyReportBuilder.countDelta(current: 3, previous: 5, unit: "组"), "较上月 −2 组")
    }
}