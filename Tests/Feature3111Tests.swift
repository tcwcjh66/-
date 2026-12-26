import XCTest
@testable import TianCaiWei

final class Feature3111Tests: XCTestCase {
    // MARK: - PR 重算

    func testPRRebuildSkipsWarmupAndInvalidAndPicksBestByCode() {
        let sets = [
            TWPRSetInput(code: "bench", weight: 90, reps: 5, warmup: true), // 热身不算
            TWPRSetInput(code: "bench", weight: 60, reps: 5, warmup: false), // e1RM 70
            TWPRSetInput(code: "bench", weight: 65, reps: 4, warmup: false), // e1RM 73.67
            TWPRSetInput(code: "bench", weight: 0, reps: 10, warmup: false),
            TWPRSetInput(code: "bench", weight: 70, reps: 0, warmup: false),
            TWPRSetInput(code: "squat", weight: 100, reps: 5, warmup: false) // e1RM 116.67
        ]
        let all = TWTrainingPR.best(in: sets)
        XCTAssertEqual(all["bench"]?.weight, 65)
        XCTAssertEqual(all["bench"]?.reps, 4)
        XCTAssertEqual(all["bench"]?.e1rm ?? 0, 65 * (1 + 4.0 / 30.0), accuracy: 0.001)
        XCTAssertEqual(all["squat"]?.weight, 100)

        // 删除卧推那条大重量记录后，剩余最佳应回落到 60×5
        let afterDelete = TWTrainingPR.best(in: sets.filter { $0.code != "bench" || $0.weight != 65 })
        XCTAssertEqual(afterDelete["bench"]?.weight, 60)
        XCTAssertEqual(afterDelete["bench"]?.reps, 5)

        let onlyBench = TWTrainingPR.best(in: sets, codes: ["bench"])
        XCTAssertNotNil(onlyBench["bench"])
        XCTAssertNil(onlyBench["squat"])

        // 只剩无效记录时不会凭空造 PR
        XCTAssertTrue(TWTrainingPR.best(in: sets.filter { $0.warmup || $0.weight <= 0 || $0.reps <= 0 }).isEmpty)
    }

    func testPRTextMatchesStoreFormatting() {
        XCTAssertEqual(TWTrainingPR.text(weight: 60, reps: 5), "60kg × 5")
        XCTAssertEqual(TWTrainingPR.text(weight: 37.5, reps: 6), "37.5kg × 6")
        XCTAssertEqual(TWTrainingPR.text(weight: 0, reps: 12), "自重 × 12")
    }

    // MARK: - 下周计划调整

    private func trend(_ weeklySets: [Int]) -> [TWWeekTrend] {
        weeklySets.enumerated().map { i, sets in
            TWWeekTrend(startDate: String(format: "2026-11-%02d", 2 + i * 7),
                        label: "11/\(2 + i * 7)",
                        sessions: sets > 0 ? 1 : 0, sets: sets, tonnage: Double(sets) * 100)
        }
    }

    private func input(_ date: String, _ move: String, _ weight: Double, _ reps: Int,
                       rir: Int? = 2, warmup: Bool = false) -> TWWeeklySetInput {
        TWWeeklySetInput(date: date, move: move, weight: weight, reps: reps,
                         rir: rir, warmup: warmup)
    }

    func testWeeklyAdjustConsolidatesAndStillIncreasesTopReps() {
        let target = TWPlanAdjustTarget(day: "训练 A", move: "杠铃平板卧推",
                                        sets: 5, repsLow: 5, repsHigh: 5)
        let recent = [
            input("2026-12-24", "杠铃平板卧推", 35, 8, rir: 2),
            input("2026-12-24", "杠铃平板卧推", 35, 8, rir: 2),
            input("2026-12-24", "杠铃平板卧推", 37.5, 6, rir: 2),
            input("2026-12-24", "杠铃平板卧推", 60, 3, rir: 0, warmup: true)
        ]
        let completions = [
            TWSessionCompletion(date: "2026-12-24", sets: 8, plannedSets: 15),
            TWSessionCompletion(date: "2026-12-16", sets: 5, plannedSets: 6)
        ]
        let res = TWWeeklyPlanAdjust.make(targets: [target], recent: recent,
                                          completions: completions,
                                          trend: trend([0, 0, 0, 0, 5, 8]),
                                          today: "2026-12-25")
        XCTAssertEqual(res.summary.mode, .consolidate)
        XCTAssertEqual(res.summary.title, "巩固节奏一周")
        XCTAssertEqual(res.summary.completion ?? 0, 13.0 / 21.0, accuracy: 0.001)
        let item = res.items[0]
        XCTAssertEqual(item.action, .increase)
        XCTAssertEqual(item.currentKg, 37.5)
        XCTAssertEqual(item.nextKg, 40)
        XCTAssertEqual(item.setsBefore, 5)
        XCTAssertEqual(item.setsAfter, 5) // 巩固周只加重量，不再加组
        XCTAssertTrue(item.reason.contains("下次加 2.5 kg"))
        XCTAssertEqual(item.badge, "+2.5 kg")
    }

    func testWeeklyAdjustProgressAddsSetWhenRIRIsHigh() {
        let target = TWPlanAdjustTarget(day: "推 A", move: "杠铃平板卧推",
                                        sets: 4, repsLow: 8, repsHigh: 10)
        let recent = (0..<4).map { _ in
            input("2026-12-24", "杠铃平板卧推", 42.5, 10, rir: 3)
        }
        let completions = [
            TWSessionCompletion(date: "2026-12-24", sets: 6, plannedSets: 6),
            TWSessionCompletion(date: "2026-12-17", sets: 5, plannedSets: 5),
            TWSessionCompletion(date: "2026-12-10", sets: 6, plannedSets: 6)
        ]
        let res = TWWeeklyPlanAdjust.make(targets: [target], recent: recent,
                                          completions: completions,
                                          trend: trend([4, 5, 5, 6, 5, 6]),
                                          today: "2026-12-25")
        XCTAssertEqual(res.summary.mode, .progress)
        XCTAssertEqual(res.summary.title, "推进一周")
        let item = res.items[0]
        XCTAssertEqual(item.action, .increase)
        XCTAssertEqual(item.nextKg, 45)
        XCTAssertEqual(item.setsBefore, 4)
        XCTAssertEqual(item.setsAfter, 5)
        XCTAssertTrue(item.reason.contains("余力充足"))
        XCTAssertEqual(item.badge, "+2.5 kg · +1 组")
        XCTAssertEqual(res.summary.weightUpCount, 1)
        XCTAssertEqual(res.summary.setsDelta, 1)
    }

    func testWeeklyAdjustDeloadsWholePlanWhenCompletionAndRIRDrop() {
        let targets = [
            TWPlanAdjustTarget(day: "训练 A", move: "杠铃深蹲", sets: 4, repsLow: 5, repsHigh: 5),
            TWPlanAdjustTarget(day: "训练 A", move: "杠铃平板卧推", sets: 5, repsLow: 5, repsHigh: 5),
            TWPlanAdjustTarget(day: "训练 B", move: "硬拉", sets: 2, repsLow: 5, repsHigh: 5)
        ]
        let recent = [
            input("2026-12-24", "杠铃深蹲", 90, 3, rir: 0),
            TWSessionCompletion(date: "2026-12-24", sets: 3, plannedSets: 12)
        ]
        let res = TWWeeklyPlanAdjust.make(targets: targets, recent: recent,
                                          completions: [TWSessionCompletion(date: "2026-12-24", sets: 3, plannedSets: 12)],
                                          trend: trend([0, 0, 0, 0, 0, 3]),
                                          today: "2026-12-25")
        XCTAssertEqual(res.summary.mode, .deload)
        let squat = res.items[0]
        XCTAssertEqual(squat.action, .deload)
        XCTAssertEqual(squat.nextKg, 81) // 90 × 0.9 = 81
        XCTAssertEqual(squat.setsAfter, 3)
        let bench = res.items[1]
        XCTAssertEqual(bench.action, .hold)
        XCTAssertNil(bench.nextKg)
    }

    func testWeeklyAdjustNextWeekKeyRollsOverYearBoundary() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 8 * 3600)!
        cal.firstWeekday = 2
        cal.minimumDaysInFirstWeek = 4
        // 2026 是 ISO 53 周年：2026-12-25 周五属于 2026-W52，下周（12/28 起）是 2026-W53。
        guard let fri = cal.date(from: DateComponents(year: 2026, month: 12, day: 25, hour: 12)) else {
            return XCTFail("测试日期构造失败")
        }
        XCTAssertEqual(TWWeeklyPlanAdjust.weekKey(for: fri, calendar: cal), "2026-W52")
        XCTAssertEqual(TWWeeklyPlanAdjust.nextWeekKey(from: fri, calendar: cal), "2026-W53")

        // 周日晚上应用，同样落在下一周整周生效，而不是被周日当成同一周覆盖。
        guard let sun = cal.date(from: DateComponents(year: 2026, month: 12, day: 27, hour: 22)) else {
            return XCTFail("测试日期构造失败")
        }
        XCTAssertEqual(TWWeeklyPlanAdjust.nextWeekKey(from: sun, calendar: cal), "2026-W53")

        // 到 2027-W01（1/4 周一）时，保存的 2026-W53 计划键已经过期，Store 读取时会忽略并清理。
        guard let nextMon = cal.date(from: DateComponents(year: 2027, month: 1, day: 4, hour: 9)) else {
            return XCTFail("测试日期构造失败")
        }
        XCTAssertEqual(TWWeeklyPlanAdjust.weekKey(for: nextMon, calendar: cal), "2027-W01")
        XCTAssertLessThan("2026-W53", "2027-W01")
    }

    func testWeeklyAdjustIgnoresRecordsOutsideFourWeekWindow() {
        let target = TWPlanAdjustTarget(day: "训练 A", move: "硬拉", sets: 3, repsLow: 5, repsHigh: 5)
        let stale = [
            input("2026-11-01", "硬拉", 100, 5, rir: 3)
        ]
        XCTAssertEqual(TWWeeklyPlanAdjust.windowStart(today: "2026-12-25"), "2026-11-28")
        let res = TWWeeklyPlanAdjust.make(targets: [target], recent: stale,
                                          completions: [],
                                          trend: trend([0, 0, 0, 0, 0, 0]),
                                          today: "2026-12-25")
        let item = res.items[0]
        XCTAssertEqual(item.action, .hold)
        XCTAssertNil(item.currentKg)
        XCTAssertNil(item.nextKg)
        XCTAssertTrue(item.reason.contains("近 4 周没有"))

        let fresh = [input("2026-11-28", "硬拉", 100, 5, rir: 1)]
        let hold = TWWeeklyPlanAdjust.make(targets: [target], recent: fresh,
                                           completions: [],
                                           trend: trend([0, 0, 0, 0, 0, 5]),
                                           today: "2026-12-25").items[0]
        XCTAssertEqual(hold.action, .hold) // 余力偏低，不加重
        XCTAssertEqual(hold.nextKg, 100)
        XCTAssertEqual(hold.setsAfter, 3)
    }
}