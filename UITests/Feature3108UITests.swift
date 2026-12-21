import XCTest

final class Feature3108UITests: XCTestCase {
    func testTrainingHistoryShowsStatsSearchAndExport() {
        let app = XCUIApplication()
        app.launchArguments = ["-twSkipOnboarding", "-twSkipNotifyPrompt",
                               "-twTab", "train", "-twDemoHistory", "-twOpenTrainingHistory",
                               "-twHistoryQuery", "PPL"]
        app.launch()

        XCTAssertTrue(app.staticTexts["全部训练记录"].waitForExistence(timeout: 60),
                      "全部训练记录页没有打开")
        XCTAssertTrue(app.textFields["trainingHistorySearch"].waitForExistence(timeout: 10),
                      "训练历史页缺少搜索框")
        // 慢 runner 上 Store 的大数组是后台加载，等筛选结果出来再检查导出入口
        XCTAssertTrue(app.staticTexts["PPL 六日分化 · 推 A"].waitForExistence(timeout: 75),
                      "训练历史搜索没有筛出 PPL 记录")
        let export = app.descendants(matching: .any).matching(identifier: "trainingHistoryExport").firstMatch
        XCTAssertTrue(export.waitForExistence(timeout: 10), "训练历史页缺少 CSV 导出入口")
        // 底层训练页历史卡也含记录标题，不能用标题 exists 判断筛选；改看统计次数 3 → 1 → 3。
        let count = app.staticTexts["historyCountValue"]
        XCTAssertTrue(count.waitForExistence(timeout: 5), "训练历史页缺少筛选次数统计")
        XCTAssertEqual(count.label, "1", "训练历史搜索后次数应只剩 1 次")

        // 清空后应恢复全部 3 条记录
        let clear = app.buttons["清空搜索"]
        XCTAssertTrue(clear.waitForExistence(timeout: 5), "筛选后缺少清空搜索按钮")
        clear.tap()
        let restored = NSPredicate(format: "label == '3'")
        expectation(for: restored, evaluatedWith: count)
        waitForExpectations(timeout: 15)
        XCTAssertFalse(clear.exists, "清空后仍显示清空搜索按钮")
    }

    func testTrainingDetailShowsDigestNoteAndShare() {
        let app = XCUIApplication()
        app.launchArguments = ["-twSkipOnboarding", "-twSkipNotifyPrompt",
                               "-twTab", "train", "-twDemoHistory",
                               "-twOpenTrainingHistory", "-twOpenTrainingDetail"]
        app.launch()

        let digest = app.descendants(matching: .any)
            .matching(identifier: "digestRow-杠铃深蹲").firstMatch
        XCTAssertTrue(digest.waitForExistence(timeout: 60), "训练详情缺少按动作小结")

        let share = app.descendants(matching: .any)
            .matching(identifier: "shareSessionCardButton").firstMatch
        for _ in 0..<5 where !share.exists {
            app.swipeUp()
        }
        XCTAssertTrue(share.waitForExistence(timeout: 6), "训练详情缺少成绩单按钮")

        let note = app.descendants(matching: .any)
            .matching(identifier: "sessionNoteField").firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 5), "训练详情缺少备注输入框")
    }
}