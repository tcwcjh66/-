import XCTest

final class MovePack245Tests: XCTestCase {
    func testThirdPackAddsFortyFiveUniqueMoves() {
        XCTAssertEqual(extraMoves245.count, 45)
        XCTAssertEqual(Set(extraMoves245.map(\.name)).count, 45)

        let oldNames = Set(baseMoves.map(\.name) + extraMoves.map(\.name))
        for move in extraMoves245 {
            XCTAssertFalse(oldNames.contains(move.name), "\(move.name) 与前两批重名")
            XCTAssertFalse(move.cue.isEmpty, "\(move.name) 缺少动作要领")
            XCTAssertFalse(move.group.isEmpty, "\(move.name) 缺少肌群")
        }
    }

    func testThirdPackCoversAllGroups() {
        let groups = Set(extraMoves245.map(\.group))
        XCTAssertEqual(groups, Set(["胸", "背", "腿", "肩", "手臂", "核心"]))
    }
}
