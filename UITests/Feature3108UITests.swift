import XCTest

final class Feature3108UITests: XCTestCase {
    func testTrainingHistoryShowsStatsSearchAndExport() {
        let app = XCUIApplication()
        app.launchArguments = ["-twSkipOnboarding", "-twSkipNotifyPrompt",
                               "-twTab", "train", "-twDemoHistory", "-twOpenTrainingHistory"]
        app.launch()

        XCTAssertTrue(app.staticTexts["全部训练记录"].waitForExistence(timeout: 25),
                      "全部训练记录页没有打开")
        let export = app.descendants(matching: .any).matching(identifier: "trainingHistoryExport").firstMatch
        XCTAssertTrue(export.waitForExistence(timeout: 8), "训练历史页缺少 CSV 导出入口")
        XCTAssertTrue(app.staticTexts["5×5 新手力量 · 训练 A"].waitForExistence(timeout: 8),
                      "训练历史页缺少演示训练记录")

        let search = app.descendants(matching: .any).matching(identifier: "trainingHistorySearch").firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5), "训练历史页缺少搜索框")
        search.tap()
        search.typeText("PPL")
        // 回车收起键盘，避免筛出来的单条记录被键盘盖住
        search.typeText("\n")
        XCTAssertTrue(app.staticTexts["PPL 六日分化 · 推 A"].waitForExistence(timeout: 10),
                      "训练历史搜索没有筛出 PPL 记录")
        XCTAssertFalse(app.staticTexts["5×5 新手力量 · 训练 A"].exists,
                       "训练历史搜索没有隐藏不匹配记录")
    }

    func testTrainingDetailShowsDigestNoteAndShare() {
        let app = XCUIApplication()
        app.launchArguments = ["-twSkipOnboarding", "-twSkipNotifyPrompt",
                               "-twTab", "train", "-twDemoHistory",
                               "-twOpenTrainingHistory", "-twOpenTrainingDetail"]
        app.launch()

        let digest = app.descendants(matching: .any)
            .matching(identifier: "digestRow-杠铃深蹲").firstMatch
        XCTAssertTrue(digest.waitForExistence(timeout: 25), "训练详情缺少按动作小结")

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