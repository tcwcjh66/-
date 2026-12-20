import XCTest

/// 3.106 新增界面的冒烟用例：提醒中心、自动备份入口、训练逐组卡、情绪卡、饮食速记、身体六卡。
final class Feature3106UITests: XCTestCase {
    func testReminderCenterOpensWithAllSections() {
        let app = XCUIApplication()
        app.launchArguments = ["-twSkipOnboarding", "-twSkipNotifyPrompt",
                               "-twOpenSettings", "-twOpenReminderCenter", "-twReminderDemo"]
        app.launch()

        XCTAssertTrue(app.staticTexts["提醒中心"].waitForExistence(timeout: 25),
                      "提醒中心没有打开")
        XCTAssertTrue(app.staticTexts["喝水提醒"].waitForExistence(timeout: 5),
                      "提醒中心缺少喝水提醒")
        XCTAssertTrue(app.staticTexts["久坐提醒"].exists,
                      "提醒中心缺少久坐提醒")
        XCTAssertTrue(app.staticTexts["签名到期提醒"].exists,
                      "提醒中心缺少签名到期提醒")
    }

    func testSettingsExposesReminderCenterAndManualBackup() {
        let app = XCUIApplication()
        app.launchArguments = ["-twSkipOnboarding", "-twSkipNotifyPrompt", "-twOpenSettings"]
        app.launch()

        XCTAssertTrue(app.staticTexts["设置"].waitForExistence(timeout: 25), "设置页没有打开")
        XCTAssertTrue(app.buttons["reminderCenterEntry"].waitForExistence(timeout: 8),
                      "设置页缺少提醒中心入口")
        XCTAssertTrue(app.buttons["backupNowButton"].waitForExistence(timeout: 8),
                      "设置页缺少立即备份按钮")
    }

    func testTrainingFlowShowsAgainSetCard() {
        let app = XCUIApplication()
        app.launchArguments = ["-twSkipOnboarding", "-twSkipNotifyPrompt",
                               "-twTab", "train", "-twAutoStart", "-twAutoSets", "-twAutoHistory"]
        app.launch()

        XCTAssertTrue(app.staticTexts["训练"].waitForExistence(timeout: 25), "训练页没有打开")
        let again = app.descendants(matching: .any).matching(identifier: "againSetButton").firstMatch
        XCTAssertTrue(again.waitForExistence(timeout: 10), "训练中缺少再做一组按钮")
        let history = app.descendants(matching: .any).matching(identifier: "historyRefRow").firstMatch
        XCTAssertTrue(history.waitForExistence(timeout: 6), "训练中缺少历史参考行")
    }

    func testMoodHeroAndQuickFoodCardsExist() {
        let app = XCUIApplication()
        app.launchArguments = ["-twSkipOnboarding", "-twSkipNotifyPrompt", "-twDemoData"]
        app.launch()

        let mood = app.descendants(matching: .any).matching(identifier: "moodHeroCard").firstMatch
        XCTAssertTrue(mood.waitForExistence(timeout: 25), "首页缺少情绪卡")
        let calm = app.descendants(matching: .any).matching(identifier: "moodChip-calm").firstMatch
        XCTAssertTrue(calm.waitForExistence(timeout: 5), "情绪卡缺少平静选项")
    }

    func testDietQuickFoodAndBioOverview() {
        let app = XCUIApplication()
        app.launchArguments = ["-twSkipOnboarding", "-twSkipNotifyPrompt", "-twTab", "meal"]
        app.launch()
        XCTAssertTrue(app.staticTexts["速记 · 一秒记常见与易忘"].waitForExistence(timeout: 25),
                      "饮食页缺少速记卡")
        XCTAssertTrue(app.buttons["记一份白米饭，261千卡"].exists || app.buttons["记一份白米饭，174千卡"].exists,
                      "速记卡缺少白米饭")

        app.terminate()
        app.launchArguments = ["-twSkipOnboarding", "-twSkipNotifyPrompt", "-twTab", "weight", "-twDemoData"]
        app.launch()
        let overview = app.descendants(matching: .any).matching(identifier: "bioOverviewCard").firstMatch
        XCTAssertTrue(overview.waitForExistence(timeout: 25), "身体页缺少今日身体六卡")
        let mind = app.descendants(matching: .any).matching(identifier: "mindBodyCard").firstMatch
        XCTAssertTrue(mind.exists, "身体页缺少身体与心情卡")
    }
}
