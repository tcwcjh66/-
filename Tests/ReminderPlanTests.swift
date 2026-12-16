import XCTest

final class ReminderPlanTests: XCTestCase {
    func testWaterSlotsBetweenStartAndEnd() {
        let s = TWReminderPlan.slots(start: 8 * 60, end: 22 * 60, every: 120)
        XCTAssertEqual(s.count, 7)
        XCTAssertEqual(s.first?.hour, 8)
        XCTAssertEqual(s.last?.hour, 20)
        XCTAssertEqual(s.last?.minute, 0)
    }

    func testEveryIsAtLeastFifteenMinutes() {
        let s = TWReminderPlan.slots(start: 9 * 60, end: 10 * 60, every: 1)
        XCTAssertEqual(s.count, 4)
    }

    func testEndNotAfterStartStillProducesOneSlot() {
        let s = TWReminderPlan.slots(start: 21 * 60, end: 8 * 60, every: 90)
        XCTAssertEqual(s.count, 1)
        XCTAssertEqual(s.first?.hour, 21)
    }

    func testSlotsCapAtSixteen() {
        let s = TWReminderPlan.slots(start: 0, end: 1440, every: 15)
        XCTAssertEqual(s.count, 16)
    }

    func testTimeFormattingWrapsAtMidnight() {
        XCTAssertEqual(TWReminderPlan.hm(7 * 60 + 5), "07:05")
        XCTAssertEqual(TWReminderPlan.hm(1440 + 30), "00:30")
    }
}