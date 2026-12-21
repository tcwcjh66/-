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
}