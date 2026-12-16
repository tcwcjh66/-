import XCTest

final class MoveMediaTests: XCTestCase {
    private let approximateNames: Set<String> = [
        "窄距地板卧推", "绳索耸肩", "暂停高脚杯深蹲", "绳索俯身飞鸟", "单臂绳索侧平举",
        "器械侧平举", "俯身杠铃耸肩", "哑铃交替弯举", "直杆绳索弯举", "平板支撑交替抬腿", "前臂侧支撑",
    ]

    func testEveryMoveHasTwoFrames() {
        XCTAssertEqual(MoveMediaLibrary.all.count, 245)
        for (name, media) in MoveMediaLibrary.all {
            XCTAssertFalse(media.startAsset.isEmpty, "\(name) 缺少起始帧")
            XCTAssertFalse(media.endAsset.isEmpty, "\(name) 缺少发力帧")
            XCTAssertNotEqual(media.startAsset, media.endAsset, "\(name) 两帧重复")
        }
        XCTAssertEqual(Set(MoveMediaLibrary.all.values.flatMap { [$0.startAsset, $0.endAsset] }).count, 245 * 2,
                       "有动作的起始帧或发力帧图片被别的动作复用")
    }

    func testEveryLibraryMoveHasMedia() {
        let missing = allMoves.filter { !MoveMediaLibrary.hasMedia($0.name) }.map(\.name)
        XCTAssertTrue(missing.isEmpty, "这些动作缺媒体：\(missing)")
    }

    func testCodesAreUnique() {
        let codes = MoveMediaLibrary.all.values.map(\.code)
        XCTAssertEqual(Set(codes).count, 245)
        XCTAssertFalse(codes.contains(""))
    }

    func testNewMovesUseDedicatedAssets() {
        let newMoves = MoveMediaLibrary.all.filter { item in
            guard let n = Int(item.value.code.dropFirst(3)) else { return false }
            return n >= 89
        }
        XCTAssertEqual(newMoves.count, 157)
        XCTAssertEqual(Set(newMoves.map { $0.value.startAsset }).count, 157,
                       "新增动作仍在复用旧图，起始帧 asset 不唯一")
        let marked = newMoves.filter { $0.value.approximate }
        XCTAssertEqual(Set(marked.keys), approximateNames, "近似示意的动作清单发生变化")
        for (name, media) in newMoves where !media.approximate {
            XCTAssertFalse(media.primary.isEmpty, "\(name) 缺少主要肌群")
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
    func testApproximateMediaIsExplicitlyMarked() {
        let left = MoveMediaLibrary.all.filter { $0.value.approximate }
        XCTAssertEqual(Set(left.keys), approximateNames, "近似示意图必须在界面上显式标注")
    }

    func testFixedMovesHaveDirectVideo() {
        let names = ["保加利亚分腿蹲", "靠墙静蹲", "Y 字举", "鸟狗", "龙旗"]
        for name in names {
            let item = baseMoves.first { $0.name == name }
            XCTAssertNotNil(item, "\(name) 不在动作库里")
            XCTAssertFalse(item?.video.isEmpty ?? true, "\(name) 没有直接教学视频")
        }
    }

    func testVideoFeedbackMarksAndRestoresByCode() {
        var raw = ""
        raw = VideoFeedback.markBroken("mv_01", raw: raw)
        raw = VideoFeedback.markBroken("mv_02", raw: raw)
        raw = VideoFeedback.markBroken("mv_01", raw: raw)
        XCTAssertTrue(VideoFeedback.isBroken("mv_01", raw: raw))
        XCTAssertTrue(VideoFeedback.isBroken("mv_02", raw: raw))
        raw = VideoFeedback.restore("mv_01", raw: raw)
        XCTAssertFalse(VideoFeedback.isBroken("mv_01", raw: raw))
        XCTAssertTrue(VideoFeedback.isBroken("mv_02", raw: raw))
        XCTAssertEqual(raw, "mv_02")
    }

    func testVideoFeedbackKeepsOnlyRecentEighty() {
        var raw = ""
        for i in 0..<85 { raw = VideoFeedback.markBroken("mv_\(i)", raw: raw) }
        XCTAssertEqual(raw.split(separator: "|").count, 80)
        XCTAssertFalse(VideoFeedback.isBroken("mv_0", raw: raw))
        XCTAssertTrue(VideoFeedback.isBroken("mv_84", raw: raw))
    }

    func testEveryBaseMoveHasDirectVideo() {
        let withVideo = baseMoves.filter { !$0.video.isEmpty }
        XCTAssertEqual(withVideo.count, baseMoves.count, "核心动作还有没配精讲视频的：\(baseMoves.filter { $0.video.isEmpty }.map(\.name))")
        XCTAssertEqual(withVideo.count, 88, "核心动作视频覆盖应为 88 条，实际 \(withVideo.count)")
        XCTAssertEqual(Set(withVideo.map(\.video)).count, withVideo.count, "存在重复的教学视频直链")
        for item in withVideo {
            XCTAssertTrue(item.video.hasPrefix("https://www.iesdouyin.com/share/video/"),
                          "\(item.name) 的视频不是抖音直链：\(item.video)")
        }
    }

}
