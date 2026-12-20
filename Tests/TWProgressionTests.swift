import XCTest

final class TWProgressionTests: XCTestCase {
    private func input(_ move: String, kg: Double, reps: Int, rir: Int? = 2,
                       warmup: Bool? = nil) -> TWProgression.SetInput {
        TWProgression.SetInput(move: move, weight: kg, reps: reps, rir: rir, warmup: warmup)
    }

    func testParseRepsVariants() {
        XCTAssertEqual(TWProgression.parseReps("5").low, 5)
        XCTAssertEqual(TWProgression.parseReps("5").high, 5)
        let r1 = TWProgression.parseReps("8–10")
        XCTAssertEqual(r1.low, 8); XCTAssertEqual(r1.high, 10)
        let r2 = TWProgression.parseReps("12-15")
        XCTAssertEqual(r2.low, 12); XCTAssertEqual(r2.high, 15)
        let fallback = TWProgression.parseReps("力竭")
        XCTAssertEqual(fallback.low, 8); XCTAssertEqual(fallback.high, 12)
    }

    func testIncreaseUpperBodyBy2_5() {
        let target = TWProgression.Target(move: "杠铃平板卧推", sets: 5, repsLow: 5, repsHigh: 5)
        let recs = (0..<5).map { _ in input("杠铃平板卧推", kg: 60, reps: 5, rir: 2) }
        let out = TWProgression.suggestions(records: recs, targets: [target])
        XCTAssertEqual(out.count, 1)
        XCTAssertEqual(out[0].action, .increase)
        XCTAssertEqual(out[0].nextKg ?? 0, 62.5, accuracy: 0.001)
        XCTAssertEqual(out[0].doneSets, 5)
    }

    func testIncreaseLowerBodyBy5() {
        let target = TWProgression.Target(move: "杠铃深蹲", sets: 5, repsLow: 5, repsHigh: 5)
        let recs = (0..<5).map { _ in input("杠铃深蹲", kg: 80, reps: 5, rir: 3) }
        let out = TWProgression.suggestions(records: recs, targets: [target])
        XCTAssertEqual(out[0].action, .increase)
        XCTAssertEqual(out[0].nextKg ?? 0, 85, accuracy: 0.001)
    }

    func testHoldWhenRepsBelowHigh() {
        let target = TWProgression.Target(move: "哑铃卧推", sets: 4, repsLow: 8, repsHigh: 10)
        let recs = (0..<4).map { _ in input("哑铃卧推", kg: 20, reps: 8, rir: 2) }
        let out = TWProgression.suggestions(records: recs, targets: [target])
        XCTAssertEqual(out[0].action, .hold)
        XCTAssertEqual(out[0].nextKg ?? 0, 20, accuracy: 0.001)
    }

    func testHoldWhenRIRTooLowDespiteAllReps() {
        let target = TWProgression.Target(move: "哑铃卧推", sets: 4, repsLow: 8, repsHigh: 10)
        let recs = (0..<4).map { _ in input("哑铃卧推", kg: 20, reps: 10, rir: 1) }
        let out = TWProgression.suggestions(records: recs, targets: [target])
        XCTAssertEqual(out[0].action, .hold)
    }

    func testDeloadWhenSevereDrop() {
        let target = TWProgression.Target(move: "杠铃深蹲", sets: 5, repsLow: 5, repsHigh: 5)
        let recs = [input("杠铃深蹲", kg: 100, reps: 5, rir: 2), input("杠铃深蹲", kg: 100, reps: 4, rir: 0)]
        let out = TWProgression.suggestions(records: recs, targets: [target])
        XCTAssertEqual(out[0].action, .deload)
        XCTAssertEqual(out[0].nextKg ?? 0, 90, accuracy: 0.001)
        XCTAssertEqual(out[0].doneSets, 2)
    }

    func testDeloadWhenAllBelowLowAndNoReserve() {
        let target = TWProgression.Target(move: "哑铃卧推", sets: 4, repsLow: 8, repsHigh: 12)
        let recs = (0..<4).map { _ in input("哑铃卧推", kg: 30, reps: 6, rir: 0) }
        let out = TWProgression.suggestions(records: recs, targets: [target])
        XCTAssertEqual(out[0].action, .deload)
        XCTAssertEqual(out[0].nextKg ?? 0, 27, accuracy: 0.001)
    }

    func testWarmupAndBodyweightIgnored() {
        let target = TWProgression.Target(move: "引体向上", sets: 4, repsLow: 6, repsHigh: 10)
        let recs = [input("引体向上", kg: 0, reps: 8, rir: 2),
                    input("引体向上", kg: 12, reps: 10, rir: 2, warmup: true)]
        XCTAssertTrue(TWProgression.suggestions(records: recs, targets: [target]).isEmpty)
    }

    func testNoRIRDefaultsToTwoAndIncrease() {
        let target = TWProgression.Target(move: "哑铃卧推", sets: 4, repsLow: 8, repsHigh: 10)
        let recs = (0..<4).map { _ in input("哑铃卧推", kg: 22.5, reps: 10, rir: nil) }
        let out = TWProgression.suggestions(records: recs, targets: [target])
        XCTAssertEqual(out[0].action, .increase)
        XCTAssertEqual(out[0].nextKg ?? 0, 25, accuracy: 0.001)
    }

    func testKeyEncodesPlanDayMove() {
        XCTAssertEqual(TWProgression.key(plan: "五分化", day: "胸", move: "卧推"), "五分化|胸|卧推")
    }
}
