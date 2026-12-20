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
// MARK: - 3.107 记水后跳过下一次提醒

final class ReminderPlanSkipTests: XCTestCase {
    private let slots = TWReminderPlan.slots(start: 8 * 60, end: 22 * 60, every: 120)

    func testNextSlotAfterMinuteSkipsAlreadyUsed() {
        // 09:30 之后下一个是 10:00（索引 1）
        XCTAssertEqual(TWReminderPlan.nextSlotIndex(slots: slots, afterMinute: 9 * 60 + 30, skipped: []), 1)
        // 已经跳过索引 1，就顺延到 12:00（索引 2）
        XCTAssertEqual(TWReminderPlan.nextSlotIndex(slots: slots, afterMinute: 9 * 60 + 30, skipped: [1]), 2)
    }

    func testNextSlotIsStrictlyAfterMinute() {
        // 08:00 整点刚记过水，不应再跳回 08:00 自己
        XCTAssertEqual(TWReminderPlan.nextSlotIndex(slots: slots, afterMinute: 8 * 60, skipped: []), 1)
    }

    func testNextSlotNilAtEndOfDay() {
        XCTAssertNil(TWReminderPlan.nextSlotIndex(slots: slots, afterMinute: 20 * 60, skipped: []))
        XCTAssertNil(TWReminderPlan.nextSlotIndex(slots: slots, afterMinute: 23 * 60, skipped: []))
    }

    func testNextSlotSkipsAllRemaining() {
        let all = Set(1..<slots.count)
        XCTAssertNil(TWReminderPlan.nextSlotIndex(slots: slots, afterMinute: 8 * 60, skipped: all))
    }
}
