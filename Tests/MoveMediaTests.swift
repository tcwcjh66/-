import XCTest

final class MoveMediaTests: XCTestCase {
    func testEveryMoveHasTwoFrames() {
        XCTAssertEqual(MoveMediaLibrary.all.count, 200)
        for (name, media) in MoveMediaLibrary.all {
            XCTAssertFalse(media.startAsset.isEmpty, "\(name) 缺少起始帧")
            XCTAssertFalse(media.endAsset.isEmpty, "\(name) 缺少发力帧")
            XCTAssertNotEqual(media.startAsset, media.endAsset, "\(name) 两帧重复")
        }
    }

    func testCodesAreUnique() {
        let codes = MoveMediaLibrary.all.values.map(\.code)
        XCTAssertEqual(Set(codes).count, 200)
        XCTAssertFalse(codes.contains(""))
    }

    func testNewMovesUseDedicatedAssets() {
        let newMoves = MoveMediaLibrary.all.filter { item in
            guard let n = Int(item.value.code.dropFirst(3)) else { return false }
            return n >= 89
        }
        XCTAssertEqual(newMoves.count, 112)
        XCTAssertEqual(Set(newMoves.map { $0.value.startAsset }).count, 112,
                       "新增动作仍在复用旧图，起始帧 asset 不唯一")
        for (name, media) in newMoves {
            XCTAssertFalse(media.approximate, "\(name) 仍是近似图")
        }
    }

    func testMuscleTagsAreChinese() {
        for (name, media) in MoveMediaLibrary.all {
            XCTAssertFalse(media.primary.isEmpty, "\(name) 缺少主要肌群")
            for muscle in media.primary + media.secondary {
                XCTAssertFalse(muscle.isEmpty, "\(name) 有空白肌群标签")
            }
        }
    }
    func testNoApproximateMediaLeft() {
        let left = MoveMediaLibrary.all.filter { $0.value.approximate }
        XCTAssertTrue(left.isEmpty, "仍有近似图：\(left.keys.sorted())")
    }

    func testFixedMovesHaveDirectVideo() {
        let names = ["保加利亚分腿蹲", "靠墙静蹲", "Y 字举", "鸟狗", "龙旗"]
        for name in names {
            let item = baseMoves.first { $0.name == name }
            XCTAssertNotNil(item, "\(name) 不在动作库里")
            XCTAssertFalse(item?.video.isEmpty ?? true, "\(name) 没有直接教学视频")
        }
    }

    func testVideoCoverageAtLeast45() {
        let withVideo = baseMoves.filter { !$0.video.isEmpty }
        XCTAssertGreaterThanOrEqual(withVideo.count, 45, "精讲视频覆盖不足 45 条：\(withVideo.count)")
        XCTAssertEqual(Set(withVideo.map(\.video)).count, withVideo.count, "存在重复的教学视频直链")
        for item in withVideo {
            XCTAssertTrue(item.video.hasPrefix("https://www.iesdouyin.com/share/video/"),
                          "\(item.name) 的视频不是抖音直链：\(item.video)")
        }
    }

}
