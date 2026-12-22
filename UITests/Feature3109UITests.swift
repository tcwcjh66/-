import XCTest

final class Feature3109UITests: XCTestCase {
    func testHistoryRangeFiltersStatsAndRestoresAll() {
        let app = XCUIApplication()
        app.launchArguments = ["-twSkipOnboarding", "-twSkipNotifyPrompt",
                               "-twTab", "train", "-twDemoHistory",
                               "-twOpenTrainingHistory", "-twHistoryRange", "30"]
        app.launch()

        XCTAssertTrue(app.staticTexts["全部训练记录"].waitForExistence(timeout: 60),
                      "全部训练记录页没有打开")
        // 等演示数据加载完成（PPL 在近 30 天内，应当出现）
        XCTAssertTrue(app.staticTexts["PPL 六日分化 · 推 A"].waitForExistence(timeout: 75),
                      "近 30 天筛选下没有看到 PPL 记录")

        let count = app.staticTexts["historyCountValue"]
        XCTAssertTrue(count.waitForExistence(timeout: 10), "历史页缺少次数统计")
        XCTAssertEqual(count.label, "2", "近 30 天应只统计最近两次训练")

        let all = app.buttons["historyRange-all"]
        XCTAssertTrue(all.waitForExistence(timeout: 10), "缺少「全部」时间筛选")
        all.tap()
        expectation(for: NSPredicate(format: "label == '3'"), evaluatedWith: count)
        waitForExpectations(timeout: 15)

        let d30 = app.buttons["historyRange-d30"]
        XCTAssertTrue(d30.waitForExistence(timeout: 10), "缺少「近 30 天」筛选")
        d30.tap()
        expectation(for: NSPredicate(format: "label == '2'"), evaluatedWith: count)
        waitForExpectations(timeout: 15)
    }

    func testTrainingDetailShowsCompareCard() {
        let app = XCUIApplication()
        app.launchArguments = ["-twSkipOnboarding", "-twSkipNotifyPrompt",
                               "-twTab", "train", "-twDemoHistory",
                               "-twOpenTrainingHistory", "-twOpenTrainingDetail"]
        app.launch()

        let card = app.descendants(matching: .any)
            .matching(identifier: "trainingCompareCard").firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 90), "训练详情缺少与上次训练对比卡")

        let bench = app.descendants(matching: .any)
            .matching(identifier: "compareMove-杠铃平板卧推").firstMatch
        XCTAssertTrue(bench.waitForExistence(timeout: 10), "对比卡没有列出重复动作卧推")
    }
}