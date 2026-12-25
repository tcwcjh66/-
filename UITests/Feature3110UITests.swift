import XCTest

final class Feature3110UITests: XCTestCase {
    func testHistoryInsightLeaderboardFollowsRangeAndSearch() {
        let app = XCUIApplication()
        app.launchArguments = ["-twSkipOnboarding", "-twSkipNotifyPrompt",
                               "-twTab", "train", "-twDemoHistory",
                               "-twOpenTrainingHistory", "-twHistoryRange", "30"]
        app.launch()

        XCTAssertTrue(app.staticTexts["全部训练记录"].waitForExistence(timeout: 60),
                      "全部训练记录页没有打开")
        XCTAssertTrue(app.staticTexts["PPL 六日分化 · 推 A"].waitForExistence(timeout: 75),
                      "演示历史记录未加载")

        let trendCard = app.descendants(matching: .any)
            .matching(identifier: "trainingTrendCard").firstMatch
        XCTAssertTrue(trendCard.waitForExistence(timeout: 15), "近 30 天训练历史缺少近 6 周训练节奏")
        let summary = app.staticTexts["trainingTrendSummary"]
        XCTAssertTrue(summary.waitForExistence(timeout: 10), "周趋势缺少节奏总结")
        XCTAssertEqual(summary.label, "6 周里 2 周在练 · 共 13 组 · 本周比上周多 3 组")

        let card = app.descendants(matching: .any)
            .matching(identifier: "trainingInsightCard").firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 15), "近 30 天训练历史缺少动作进步榜")

        let bench = app.descendants(matching: .any)
            .matching(identifier: "insightMove-杠铃平板卧推").firstMatch
        XCTAssertTrue(bench.waitForExistence(timeout: 10), "进步榜没有列出卧推提升")
        XCTAssertTrue(bench.label.contains("+3 kg"), "卧推涨幅应为 +3 kg，实际：\(bench.label)")
        XCTAssertTrue(bench.label.contains("35 kg × 6") && bench.label.contains("37.5 kg × 6"),
                      "进步榜应同时显示最早与最近最佳组：\(bench.label)")

        let search = app.textFields["trainingHistorySearch"]
        XCTAssertTrue(search.waitForExistence(timeout: 10), "缺少历史搜索框")
        search.tap()
        search.typeText("PPL")

        let count = app.staticTexts["historyCountValue"]
        expectation(for: NSPredicate(format: "label == '1'"), evaluatedWith: count)
        waitForExpectations(timeout: 15)
        expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: card)
        waitForExpectations(timeout: 10)
    }
}
