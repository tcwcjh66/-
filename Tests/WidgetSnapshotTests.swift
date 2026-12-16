import XCTest

final class WidgetSnapshotTests: XCTestCase {
    func testGoalPctAndDefaults() {
        let empty = TWWidgetSnapshot()
        XCTAssertEqual(empty.goalPct, 0)
        XCTAssertEqual(empty.weekPct, 0)
        XCTAssertNil(empty.goalTotal)
    }

    func testGoalPctHalfAndClamped() {
        let half = TWWidgetSnapshot(picks: [], weekSets: 0, weekTarget: 4, updated: 0,
                                    goalDone: 2, goalTotal: 4, steps: 1689, waterML: 1550,
                                    waterCups: 6, waterTarget: 8, waterTargetML: 2000)
        XCTAssertEqual(half.goalPct, 0.5, accuracy: 0.0001)
        XCTAssertEqual(half.goalDone, 2)
        XCTAssertEqual(half.waterML, 1550)

        let over = TWWidgetSnapshot(picks: [], weekSets: 5, weekTarget: 4, updated: 0,
                                    goalDone: 9, goalTotal: 4)
        XCTAssertEqual(over.goalPct, 1)
        XCTAssertEqual(over.weekPct, 1)
    }

    /// 老版本写下的快照没有今日目标字段，解码不能失败。
    func testLegacySnapshotDecodes() throws {
        let raw = #"{"picks":["杠铃深蹲"],"weekSets":3,"weekTarget":4,"updated":123}"#
        let snap = try JSONDecoder().decode(TWWidgetSnapshot.self, from: Data(raw.utf8))
        XCTAssertEqual(snap.picks, ["杠铃深蹲"])
        XCTAssertEqual(snap.weekSets, 3)
        XCTAssertNil(snap.goalTotal)
        XCTAssertNil(snap.steps)
        XCTAssertEqual(snap.goalPct, 0)
    }

    func testRoundTripKeepsGoalFields() throws {
        let snap = TWWidgetSnapshot(picks: ["杠铃平板卧推"], weekSets: 9, weekTarget: 14, updated: 1,
                                    goalDone: 3, goalTotal: 4, steps: 4200, waterML: 1000,
                                    waterCups: 4, waterTarget: 8, waterTargetML: 2000)
        let data = try JSONEncoder().encode(snap)
        let back = try JSONDecoder().decode(TWWidgetSnapshot.self, from: data)
        XCTAssertEqual(back, snap)
        XCTAssertEqual(back.goalPct, 0.75, accuracy: 0.0001)
    }
}
