import XCTest

final class MoveMediaTests: XCTestCase {
    func testEveryMoveHasTwoFrames() {
        XCTAssertEqual(MoveMediaLibrary.all.count, 88)
        for (name, media) in MoveMediaLibrary.all {
            XCTAssertFalse(media.startAsset.isEmpty, "\(name) 缺少起始帧")
            XCTAssertFalse(media.endAsset.isEmpty, "\(name) 缺少发力帧")
            XCTAssertNotEqual(media.startAsset, media.endAsset, "\(name) 两帧重复")
        }
    }

    func testCodesAreUnique() {
        let codes = MoveMediaLibrary.all.values.map(\.code)
        XCTAssertEqual(Set(codes).count, 88)
        XCTAssertFalse(codes.contains(""))
    }

    func testMuscleTagsAreChinese() {
        for (name, media) in MoveMediaLibrary.all {
            XCTAssertFalse(media.primary.isEmpty, "\(name) 缺少主要肌群")
            for muscle in media.primary + media.secondary {
                XCTAssertFalse(muscle.isEmpty, "\(name) 有空白肌群标签")
            }
        }
    }
}
