import XCTest

/// 3.107 新增界面的冒烟用例：提醒中心暂停今日/训练时间、备份卡导出入口、结算自动进阶建议。
final class Feature3107UITests: XCTestCase {
    func testReminderCenterShowsPauseAndTrainTime() {
        let app = XCUIApplication()
        app.launchArguments = ["-twSkipOnboarding", "-twSkipNotifyPrompt",
                               "-twOpenSettings", "-twOpenReminderCenter",
                               "-twReminderDemo", "-twReminderTrain"]
        app.launch()

        XCTAssertTrue(app.staticTexts["提醒中心"].waitForExistence(timeout: 25),
                      "提醒中心没有打开")
        let pause = app.buttons["reminderPauseButton"]
        XCTAssertTrue(pause.waitForExistence(timeout: 10), "提醒中心缺少暂停今日按钮")
        let hittable = NSPredicate(format: "isHittable == true")
        expectation(for: hittable, evaluatedWith: pause)
        waitForExpectations(timeout: 10)
        // 用归一化坐标点击，避开辅助功能快照查询偶发的超时。
        pause.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let paused = app.staticTexts["今日提醒已暂停"]
        if !paused.waitForExistence(timeout: 5), !paused.exists {
            // 慢 runner 上第一次点击偶发没命中，再补一次
            pause.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        XCTAssertTrue(paused.waitForExistence(timeout: 8),
                      "点暂停今日后状态没有同步")
        XCTAssertTrue(app.buttons["reminderPauseButton"].waitForExistence(timeout: 3),
                      "暂停后按钮消失")

        let picker = app.descendants(matching: .any)
            .matching(identifier: "reminderTrainTimePicker").firstMatch
        for _ in 0..<6 where !picker.exists {
            app.swipeUp()
        }
        XCTAssertTrue(picker.waitForExistence(timeout: 5),
                      "提醒中心缺少训练日提醒时间选择器")
    }

    func testSettingsBackupCardShowsExportAndManualBackup() {
        let app = XCUIApplication()
        app.launchArguments = ["-twSkipOnboarding", "-twSkipNotifyPrompt",
                               "-twOpenSettings", "-twScrollBackup", "-twDemoData"]
        app.launch()

        XCTAssertTrue(app.staticTexts["设置"].waitForExistence(timeout: 20), "设置页没有打开")
        let export = app.buttons["exportToFilesButton"]
        XCTAssertTrue(export.waitForExistence(timeout: 10), "设置页缺少存到文件入口")
        let backup = app.buttons["backupNowButton"]
        XCTAssertTrue(backup.exists, "设置页缺少立即备份按钮")
        let line = app.staticTexts["autoBackupLine"]
        XCTAssertTrue(line.exists, "设置页缺少自动备份状态行")
    }

    func testTrainingSummaryShowsProgressionAdvice() {
        let app = XCUIApplication()
        app.launchArguments = ["-twSkipOnboarding", "-twSkipNotifyPrompt",
                               "-twTab", "train", "-twAutoAdvice"]
        app.launch()

        XCTAssertTrue(app.staticTexts["下次怎么练"].waitForExistence(timeout: 30),
                      "结算页缺少自动进阶建议卡")
        let card = app.descendants(matching: .any)
            .matching(identifier: "progressionAdviceCard").firstMatch
        XCTAssertTrue(card.exists, "缺少进阶建议卡容器")
        XCTAssertTrue(app.buttons["采纳"].firstMatch.exists, "进阶建议缺少采纳按钮")
    }
}
