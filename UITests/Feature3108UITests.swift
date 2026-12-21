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
        XCTAssertFalse(app.staticTexts["居家哑铃全套 · 全身 A"].exists,
                       "训练历史搜索没有隐藏不匹配记录")

        // 清空后应恢复全部记录
        let clear = app.buttons["清空搜索"]
        XCTAssertTrue(clear.waitForExistence(timeout: 5), "筛选后缺少清空搜索按钮")
        clear.tap()
        XCTAssertTrue(app.staticTexts["居家哑铃全套 · 全身 A"].waitForExistence(timeout: 15),
                      "清空搜索后没有恢复全部训练记录")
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