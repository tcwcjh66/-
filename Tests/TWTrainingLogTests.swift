import XCTest

final class TWTrainingLogTests: XCTestCase {
    private func set(_ move: String, _ kg: Double, _ reps: Int, warmup: Bool = false) -> TWTrainingSetIn {
        TWTrainingSetIn(move: move, weight: kg, reps: reps, warmup: warmup)
    }

    func testDigestGroupsMovesAndKeepsOrder() {
        let list = [
            set("杠铃深蹲", 40, 8),
            set("杠铃平板卧推", 35, 8),
            set("杠铃深蹲", 42.5, 6),
            set("杠铃深蹲", 42.5, 5),
            set("杠铃平板卧推", 37.5, 6)
        ]
        let out = TWTrainingDigest.movements(from: list)
        XCTAssertEqual(out.map { $0.move }, ["杠铃深蹲", "杠铃平板卧推"])
        XCTAssertEqual(out[0].sets, 3)
        XCTAssertEqual(out[0].bestWeight, 42.5, accuracy: 0.001)
        XCTAssertEqual(out[0].bestReps, 6)
        let expected = 787.5
        XCTAssertEqual(out[0].tonnage, expected, accuracy: 0.01)
        XCTAssertEqual(out[1].bestText, "37.5 kg × 6")
    }

    func testDigestIgnoresWarmupAndWarmupOnlyMoves() {
        let list = [
            set("杠铃深蹲", 20, 8, warmup: true),
            set("杠铃深蹲", 40, 8),
            set("空杆拉伸", 0, 10, warmup: true)
        ]
        let out = TWTrainingDigest.movements(from: list)
        XCTAssertEqual(out.count, 1)
        XCTAssertEqual(out[0].sets, 1)
        XCTAssertEqual(out[0].bestWeight, 40, accuracy: 0.001)
        XCTAssertEqual(out[0].tonnage, 320, accuracy: 0.01)
    }

    func testDigestTiesSameWeightUseMostReps() {
        let list = [set("杠铃划船", 40, 8), set("杠铃划船", 40, 10), set("杠铃划船", 40, 9)]
        let out = TWTrainingDigest.movements(from: list)
        XCTAssertEqual(out[0].bestReps, 10)
        XCTAssertEqual(out[0].tonnage, 40 * 27, accuracy: 0.01)
    }

    func testMatchesEmptyQueryAndFields() {
        XCTAssertTrue(TWTrainingDigest.matches(query: "  ", plan: "5×5", day: "训练 A",
                                               moves: ["杠铃深蹲"], note: nil))
        XCTAssertTrue(TWTrainingDigest.matches(query: "ppl", plan: "PPL 六日分化", day: "推 A",
                                               moves: ["卧推"], note: nil))
        XCTAssertTrue(TWTrainingDigest.matches(query: "深蹲", plan: "5×5", day: "训练 A",
                                               moves: ["杠铃深蹲", "卧推"], note: nil))
        XCTAssertTrue(TWTrainingDigest.matches(query: "状态不错", plan: "5×5", day: "训练 A",
                                               moves: [], note: "今天状态不错"))
        XCTAssertFalse(TWTrainingDigest.matches(query: "硬拉", plan: "PPL", day: "推 A",
                                                moves: ["卧推"], note: "肩有点紧"))
    }

    func testMonthKeyAndTitle() {
        XCTAssertEqual(TWTrainingDigest.monthKey("2026-12-20"), "2026-12")
        XCTAssertEqual(TWTrainingDigest.monthTitle("2026-12-20"), "2026 年 12 月")
        XCTAssertEqual(TWTrainingDigest.monthTitle("2026-01-03"), "2026 年 1 月")
        XCTAssertEqual(TWTrainingDigest.monthTitle("bad"), "bad")
    }

    func testCSVEscapesQuotesCommasNewlines() {
        XCTAssertEqual(TWTrainingCSV.escape("普通文本"), "普通文本")
        XCTAssertEqual(TWTrainingCSV.escape("a,b"), "\"a,b\"")
        XCTAssertEqual(TWTrainingCSV.escape("说\"好\""), "\"说\"\"好\"\"\"")
        XCTAssertEqual(TWTrainingCSV.escape("第一行\n第二行"), "\"第一行\n第二行\"")
    }

    func testCSVCompletionClampsTo100AndHandlesMissing() {
        XCTAssertEqual(TWTrainingCSV.completion(sets: 8, planned: 10), "80%")
        XCTAssertEqual(TWTrainingCSV.completion(sets: 15, planned: 10), "100%")
        XCTAssertEqual(TWTrainingCSV.completion(sets: 0, planned: 10), "0%")
        XCTAssertEqual(TWTrainingCSV.completion(sets: 5, planned: nil), "")
        XCTAssertEqual(TWTrainingCSV.completion(sets: 5, planned: 0), "")
    }

    func testCSVTableContainsSummaryAndSets() {
        let row = TWTrainingCSV.Row(
            date: "2026-12-20", plan: "5×5 新手力量", day: "训练 A",
            moves: 2, sets: 3, plannedSets: 4, minutes: 42, tonnage: 1240,
            warmupSets: 1, moveNames: ["杠铃深蹲", "杠铃卧推"],
            note: "状态不错, 下次加 2.5kg",
            setRows: [
                TWTrainingCSVSet(date: "2026-12-20", move: "杠铃深蹲", weight: 20, reps: 8, rir: 3, warmup: true),
                TWTrainingCSVSet(date: "2026-12-20", move: "杠铃深蹲", weight: 40, reps: 8, rir: 2, warmup: false)
            ])
        let out = TWTrainingCSV.table(rows: [row])
        XCTAssertTrue(out.contains("【训练汇总】"))
        XCTAssertTrue(out.contains("日期,方案,训练日,动作数,正式组数,计划组数,完成率,时长分,总容量kg,热身组,动作,备注"))
        XCTAssertTrue(out.contains("2026-12-20,5×5 新手力量,训练 A,2,3,4,75%,42,1240,1,杠铃深蹲 / 杠铃卧推,\"状态不错, 下次加 2.5kg\""))
        XCTAssertTrue(out.contains("【每组明细】"))
        XCTAssertTrue(out.contains("2026-12-20,杠铃深蹲,20.0,8,3,热身"))
        XCTAssertTrue(out.contains("2026-12-20,杠铃深蹲,40.0,8,2,正式"))
    }

    func testCSVTableEmptyAndMissingOptionalFields() {
        let row = TWTrainingCSV.Row(
            date: "2026-11-13", plan: "居家", day: "全身 A",
            moves: 2, sets: 6, plannedSets: nil, minutes: 31, tonnage: 0,
            warmupSets: 0, moveNames: ["高脚杯深蹲"], note: "", setRows: [])
        let out = TWTrainingCSV.table(rows: [row])
        XCTAssertTrue(out.contains("2026-11-13,居家,全身 A,2,6,,,31,0,0,高脚杯深蹲,"))
        XCTAssertTrue(out.contains("【每组明细】"))
        XCTAssertFalse(out.contains(",热身\n"))
    }

    func testFileDataStartsWithUTF8BOM() {
        let data = TWTrainingCSV.fileData(rows: [])
        XCTAssertNotNil(data)
        XCTAssertEqual(Array(data!.prefix(3)), [0xEF, 0xBB, 0xBF])
    }

    // MARK: - 3.109 时间范围与历史对比

    func testHistoryRangeCutoffsAndBoundaries() {
        let today = "2026-12-22"
        XCTAssertNil(TWHistoryRange.cutoff(for: .all, today: today))
        XCTAssertEqual(TWHistoryRange.cutoff(for: .d30, today: today), "2026-11-23")
        XCTAssertEqual(TWHistoryRange.cutoff(for: .d90, today: today), "2026-09-24")
        XCTAssertEqual(TWHistoryRange.cutoff(for: .ytd, today: today), "2026-01-01")

        XCTAssertTrue(TWHistoryRange.all.includes(date: "bad", today: today))
        XCTAssertTrue(TWHistoryRange.d30.includes(date: "2026-11-23", today: today))
        XCTAssertFalse(TWHistoryRange.d30.includes(date: "2026-11-22", today: today))
        XCTAssertTrue(TWHistoryRange.d30.includes(date: today, today: today))
        XCTAssertFalse(TWHistoryRange.d30.includes(date: "2026-12-23", today: today))
        XCTAssertFalse(TWHistoryRange.d30.includes(date: "bad", today: today))
        XCTAssertTrue(TWHistoryRange.d90.includes(date: "2026-09-24", today: today))
        XCTAssertFalse(TWHistoryRange.d90.includes(date: "2026-09-23", today: today))
        XCTAssertTrue(TWHistoryRange.ytd.includes(date: "2026-01-01", today: today))
        XCTAssertFalse(TWHistoryRange.ytd.includes(date: "2025-12-31", today: today))
    }

    private func compareInput(_ id: UUID, _ date: String, plan: String, day: String,
                              sets: Int = 5, minutes: Int = 30, tonnage: Double = 1000,
                              movements: [TWMovementDigest] = []) -> TWTrainingCompareInput {
        TWTrainingCompareInput(id: id, date: date, plan: plan, day: day,
                               sets: sets, minutes: minutes, tonnage: tonnage,
                               movements: movements)
    }

    func testComparePrefersSamePlanDayThenPlanThenAnyPrevious() {
        let curID = UUID()
        let aID = UUID(), bID = UUID(), cID = UUID(), futureID = UUID()
        let cur = compareInput(curID, "2026-12-20", plan: "5×5", day: "训练 A")
        let same = compareInput(aID, "2026-12-10", plan: "5×5", day: "训练 A")
        let samePlanOtherDay = compareInput(bID, "2026-12-15", plan: "5×5", day: "训练 B")
        let other = compareInput(cID, "2026-12-18", plan: "PPL", day: "训练 A")
        let future = compareInput(futureID, "2026-12-25", plan: "PPL", day: "训练 A")

        let r1 = TWTrainingCompare.previous(for: cur, in: [cur, same, samePlanOtherDay, other, future])
        XCTAssertEqual(r1?.0.id, aID)
        XCTAssertEqual(r1?.1, .sameDayPlan)

        let r2 = TWTrainingCompare.previous(for: cur, in: [cur, samePlanOtherDay, other, future])
        XCTAssertEqual(r2?.0.id, bID)
        XCTAssertEqual(r2?.1, .samePlan)

        let r3 = TWTrainingCompare.previous(for: cur, in: [cur, other, future])
        XCTAssertEqual(r3?.0.id, cID)
        XCTAssertEqual(r3?.1, .anyPrevious)

        XCTAssertNil(TWTrainingCompare.previous(for: cur, in: [cur, future]))
        XCTAssertNil(TWTrainingCompare.compare(current: cur, all: [cur]))
    }

    func testCompareComputesSharedMoveDeltasAndSummary() {
        let curID = UUID(), prevID = UUID()
        let prevMoves = [
            TWMovementDigest(move: "杠铃深蹲", sets: 3, bestWeight: 40, bestReps: 8, tonnage: 1000),
            TWMovementDigest(move: "杠铃平板卧推", sets: 2, bestWeight: 37.5, bestReps: 6, tonnage: 450),
            TWMovementDigest(move: "杠铃推举", sets: 2, bestWeight: 25, bestReps: 8, tonnage: 400)
        ]
        let curMoves = [
            TWMovementDigest(move: "杠铃深蹲", sets: 3, bestWeight: 42.5, bestReps: 6, tonnage: 830),
            TWMovementDigest(move: "杠铃平板卧推", sets: 3, bestWeight: 37.5, bestReps: 8, tonnage: 785),
            TWMovementDigest(move: "杠铃划船", sets: 2, bestWeight: 40, bestReps: 10, tonnage: 800)
        ]
        let prev = compareInput(prevID, "2026-12-17", plan: "PPL", day: "推 A",
                                sets: 5, minutes: 38, tonnage: 1015, movements: prevMoves)
        let cur = compareInput(curID, "2026-12-20", plan: "5×5", day: "训练 A",
                               sets: 8, minutes: 52, tonnage: 2415, movements: curMoves)
        let r = TWTrainingCompare.compare(current: cur, all: [cur, prev])
        XCTAssertNotNil(r)
        XCTAssertEqual(r?.match, .anyPrevious)
        XCTAssertEqual(r?.tonnageDelta ?? 0, 1400, accuracy: 0.01)
        XCTAssertEqual(r?.setsDelta, 3)
        XCTAssertEqual(r?.minutesDelta, 14)
        XCTAssertEqual(r?.sharedMoves.map { $0.move }, ["杠铃深蹲", "杠铃平板卧推"])

        let squat = r?.sharedMoves[0]
        XCTAssertEqual(squat?.deltaText, "+2.5 kg")
        XCTAssertEqual(squat?.trend, 1)
        let bench = r?.sharedMoves[1]
        XCTAssertEqual(bench?.deltaText, "+2 次")
        XCTAssertEqual(bench?.trend, 1)
    }

    func testCompareMoveFlatAndRegressionText() {
        let flat = TWCompareMove(move: "卧推", prevWeight: 40, prevReps: 8, curWeight: 40, curReps: 8)
        XCTAssertEqual(flat.deltaText, "持平")
        XCTAssertEqual(flat.trend, 0)
        let downWeight = TWCompareMove(move: "深蹲", prevWeight: 42.5, prevReps: 6, curWeight: 40, curReps: 6)
        XCTAssertEqual(downWeight.deltaText, "−2.5 kg")
        XCTAssertEqual(downWeight.trend, -1)
        let downReps = TWCompareMove(move: "推举", prevWeight: 25, prevReps: 8, curWeight: 25, curReps: 6)
        XCTAssertEqual(downReps.deltaText, "−2 次")
        XCTAssertEqual(downReps.trend, -1)
    }

    // MARK: - 3.110 动作进步榜

    private func insight(_ move: String, _ weight: Double, _ reps: Int) -> TWMovementDigest {
        TWMovementDigest(move: move, sets: 3, bestWeight: weight, bestReps: reps,
                         tonnage: weight * Double(reps) * 3)
    }

    func testInsightMoversCompareEarliestAndLatestByE1RM() {
        let a = compareInput(UUID(), "2026-12-01", plan: "PPL", day: "推 A",
                             movements: [insight("杠铃平板卧推", 35, 6)])
        let b = compareInput(UUID(), "2026-12-10", plan: "PPL", day: "推 A",
                             movements: [insight("杠铃平板卧推", 37.5, 6),
                                         insight("杠铃深蹲", 40, 8)])
        let c = compareInput(UUID(), "2026-12-20", plan: "5×5", day: "训练 A",
                             movements: [insight("杠铃平板卧推", 40, 6),
                                         insight("杠铃深蹲", 45, 6)])
        let out = TWTrainingInsight.movers(in: [c, a, b])
        XCTAssertEqual(out.map { $0.move }, ["杠铃平板卧推", "杠铃深蹲"])
        let bench = out[0]
        XCTAssertEqual(bench.sessions, 3)
        XCTAssertEqual(bench.firstWeight, 35, accuracy: 0.001)
        XCTAssertEqual(bench.firstReps, 6)
        XCTAssertEqual(bench.lastWeight, 40, accuracy: 0.001)
        XCTAssertEqual(bench.lastReps, 6)
        XCTAssertEqual(bench.firstShort, "12/01")
        XCTAssertEqual(bench.lastShort, "12/20")
        XCTAssertEqual(bench.deltaE1RM, 6, accuracy: 0.001) // 35×1.2=42 → 40×1.2=48
        XCTAssertEqual(bench.deltaText, "+6 kg") // fmtKg 整数不带小数
        XCTAssertEqual(bench.percentText, "+14%")
        let squat = out[1]
        XCTAssertEqual(squat.deltaE1RM, 3.333, accuracy: 0.01) // 40×1.2667 → 45×1.2=54
        XCTAssertEqual(squat.deltaText, "+3.3 kg")
    }

    func testInsightMoversSkipsFlatRegressionAndSingleDate() {
        let a = compareInput(UUID(), "2026-12-01", plan: "PPL", day: "推 A",
                             movements: [insight("杠铃平板卧推", 37.5, 6),
                                         insight("杠铃深蹲", 45, 6),
                                         insight("俯卧撑", 0, 15)])
        let b = compareInput(UUID(), "2026-12-20", plan: "PPL", day: "推 A",
                             movements: [insight("杠铃平板卧推", 37.5, 6),
                                         insight("杠铃深蹲", 42.5, 6),
                                         insight("俯卧撑", 0, 20)])
        let c = compareInput(UUID(), "2026-12-21", plan: "5×5", day: "训练 A",
                             movements: [insight("杠铃推举", 30, 6)])
        XCTAssertTrue(TWTrainingInsight.movers(in: [a, b, c]).isEmpty)
        XCTAssertTrue(TWTrainingInsight.movers(in: [a, b, c], limit: 0).isEmpty)
    }

    func testInsightMoversLimitAndSameDayBestPick() {
        let early = compareInput(UUID(), "2026-12-01", plan: "PPL", day: "推 A",
                                 movements: [insight("杠铃划船", 40, 10)])
        let sameDayWorse = compareInput(UUID(), "2026-12-10", plan: "PPL", day: "推 A",
                                        movements: [insight("杠铃划船", 40, 8)])
        let sameDayBest = compareInput(UUID(), "2026-12-10", plan: "5×5", day: "训练 A",
                                       movements: [insight("杠铃划船", 45, 10),
                                                   insight("杠铃推举", 20, 8)])
        let earlyPress = compareInput(UUID(), "2026-12-02", plan: "PPL", day: "推 A",
                                      movements: [insight("杠铃推举", 20, 8)])
        let out = TWTrainingInsight.movers(in: [early, sameDayWorse, sameDayBest, earlyPress], limit: 1)
        XCTAssertEqual(out.count, 1)
        XCTAssertEqual(out[0].move, "杠铃划船")
        XCTAssertEqual(out[0].sessions, 2)
        XCTAssertEqual(out[0].lastWeight, 45, accuracy: 0.001)
        XCTAssertEqual(out[0].lastReps, 10)
        XCTAssertEqual(TWTrainingInsight.shortDate("bad"), "bad")
    }

    // MARK: - 3.110 近 6 周训练节奏

    func testTrendBucketsByMondayAndAggregatesSets() {
        let inputs = [
            compareInput(UUID(), "2026-12-24", plan: "5×5", day: "训练 A", sets: 8, tonnage: 2415),
            compareInput(UUID(), "2026-12-21", plan: "PPL", day: "推 A", sets: 5, tonnage: 985),
            compareInput(UUID(), "2026-12-20", plan: "PPL", day: "推 B", sets: 4, tonnage: 600),
            compareInput(UUID(), "2026-12-14", plan: "PPL", day: "推 A", sets: 3, tonnage: 500),
            compareInput(UUID(), "2026-12-08", plan: "PPL", day: "拉 A", sets: 2, tonnage: 300),
            compareInput(UUID(), "2026-11-01", plan: "旧记录", day: "全身", sets: 9, tonnage: 999)
        ]
        let out = TWTrainingTrend.points(in: inputs, weeks: 6, today: "2026-12-25")
        XCTAssertEqual(out.map { $0.startDate },
                       ["2026-11-16", "2026-11-23", "2026-11-30", "2026-12-07", "2026-12-14", "2026-12-21"])
        XCTAssertEqual(out.map { $0.label },
                       ["11/16", "11/23", "11/30", "12/7", "12/14", "12/21"])
        XCTAssertEqual(out.map { $0.sessions }, [0, 0, 0, 1, 2, 2])
        XCTAssertEqual(out.map { $0.sets }, [0, 0, 0, 2, 7, 13])
        XCTAssertEqual(out.last?.tonnage ?? 0, 3400, accuracy: 0.01)
        XCTAssertEqual(TWTrainingTrend.recencyText(points: out),
                       "6 周里 3 周在练 · 共 22 组 · 本周比上周多 6 组")
    }

    func testTrendSundayBelongsToPreviousWeekAndInvalidDatesSkipped() {
        let inputs = [
            compareInput(UUID(), "2026-12-20", plan: "PPL", day: "推 A", sets: 4),
            compareInput(UUID(), "2026-12-25", plan: "PPL", day: "推 A", sets: 1),
            compareInput(UUID(), "2026-13-99", plan: "bad", day: "bad", sets: 99),
            compareInput(UUID(), "bad", plan: "bad", day: "bad", sets: 88)
        ]
        let one = TWTrainingTrend.points(in: inputs, weeks: 1, today: "2026-12-25")
        XCTAssertEqual(one.count, 1)
        XCTAssertEqual(one[0].startDate, "2026-12-21")
        XCTAssertEqual(one[0].sessions, 1)
        XCTAssertEqual(one[0].sets, 1)

        let two = TWTrainingTrend.points(in: inputs, weeks: 2, today: "2026-12-25")
        XCTAssertEqual(two.map { $0.startDate }, ["2026-12-14", "2026-12-21"])
        XCTAssertEqual(two.map { $0.sets }, [4, 1])
        XCTAssertNil(TWTrainingTrend.parseDate("2026-02-30"))
        XCTAssertNil(TWTrainingTrend.parseDate("2026-12"))
        XCTAssertTrue(TWTrainingTrend.points(in: inputs, weeks: 0, today: "2026-12-25").isEmpty)
        XCTAssertTrue(TWTrainingTrend.points(in: inputs, weeks: 6, today: "bad").isEmpty)
    }

    func testTrendRecencyTextHandlesQuietAndEqualWeeks() {
        let quiet = (0..<2).map { i in
            TWWeekTrend(startDate: "2026-12-0\(i + 1)", label: "12/\(i + 1)",
                        sessions: 0, sets: 0, tonnage: 0)
        }
        XCTAssertEqual(TWTrainingTrend.recencyText(points: quiet), "2 周里 0 周在练 · 共 0 组")
        let started = [
            TWWeekTrend(startDate: "2026-12-01", label: "12/1", sessions: 0, sets: 0, tonnage: 0),
            TWWeekTrend(startDate: "2026-12-08", label: "12/8", sessions: 1, sets: 6, tonnage: 300)
        ]
        XCTAssertEqual(TWTrainingTrend.recencyText(points: started),
                       "2 周里 1 周在练 · 共 6 组 · 本周已练 6 组")
        let flat = [
            TWWeekTrend(startDate: "2026-12-01", label: "12/1", sessions: 1, sets: 6, tonnage: 300),
            TWWeekTrend(startDate: "2026-12-08", label: "12/8", sessions: 1, sets: 6, tonnage: 350)
        ]
        XCTAssertEqual(TWTrainingTrend.recencyText(points: flat),
                       "2 周里 2 周在练 · 共 12 组 · 本周与上周持平")
        let less = [
            TWWeekTrend(startDate: "2026-12-01", label: "12/1", sessions: 1, sets: 9, tonnage: 500),
            TWWeekTrend(startDate: "2026-12-08", label: "12/8", sessions: 1, sets: 4, tonnage: 300)
        ]
        XCTAssertEqual(TWTrainingTrend.recencyText(points: less),
                       "2 周里 2 周在练 · 共 13 组 · 本周比上周少 5 组")
        XCTAssertEqual(TWTrainingTrend.recencyText(points: []), "")
    }
}
