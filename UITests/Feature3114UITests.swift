import XCTest

/// 3.114：日历点开当天训练、里程碑、月报/纪录榜分享、方案对比、身体×训练联动卡的 UI 冒烟。
final class Feature3114UITests: XCTestCase {
    private func el(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func scrollToHittable(_ app: XCUIApplication, _ element: XCUIElement, maxSwipes: Int = 14) {
        var n = 0
        while !element.isHittable && n < maxSwipes {
            app.swipeUp()
            n += 1
        }
    }

    private func monthKey(daysAgo: Int) -> String {
        let cal = Calendar.current
        let d = cal.date(byAdding: .day, value: -daysAgo, to: Date()) ?? Date()
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM"
        return f.string(from: d)
    }

    private func launchHistory(extra: [String] = [], waitForDemo: Bool = true) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-twSkipOnboarding", "-twSkipNotifyPrompt",
                               "-twTab", "train", "-twDemoHistory",
                               "-twOpenTrainingHistory", "-twHistoryRange", "30"] + extra
        app.launch()
        if waitForDemo {
            XCTAssertTrue(app.staticTexts["全部训练记录"].waitForExistence(timeout: 60),
                          "全部训练记录页没有打开")
            XCTAssertTrue(app.staticTexts["PPL 六日分化 · 推 A"].waitForExistence(timeout: 75),
                          "演示历史记录未加载")
        }
        return app
    }

    // MARK: - 日历格点开当天训练 + 里程碑

    func testCalendarDaySheetAndMilestones() {
        // -twOpenDayDemo 会直接打开最近训练日期对应的当天训练列表
        let app = launchHistory(extra: ["-twScrollToCalendar", "-twOpenDayDemo"], waitForDemo: false)
        XCTAssertTrue(el(app, "historyDaySheet").waitForExistence(timeout: 75), "点日历格应打开当天训练列表")
        XCTAssertTrue(app.staticTexts["historyDayTitle"].waitForExistence(timeout: 15), "缺少当天训练标题")
        let row = el(app, "historyDayRow-0")
        XCTAssertTrue(row.waitForExistence(timeout: 20), "当天训练列表缺少训练记录行")
        row.tap()
        XCTAssertTrue(app.buttons["sessionDetailCloseButton"].waitForExistence(timeout: 15),
                      "点当天训练行应打开训练详情")
        app.buttons["sessionDetailCloseButton"].tap()
        XCTAssertTrue(app.buttons["historyDayClose"].waitForExistence(timeout: 10), "关闭详情后应回到当天列表")
        app.buttons["historyDayClose"].tap()

        // 回到历史页：日历卡里出现 7 / 30 / 100 天里程碑
        let card = el(app, "historyCalendarCard")
        XCTAssertTrue(card.waitForExistence(timeout: 15), "关闭当天列表后应回到训练历史页")
        scrollToHittable(app, card, maxSwipes: 14)
        XCTAssertTrue(card.exists)
        let m7 = el(app, "historyCalendarMilestone-7")
        let m30 = el(app, "historyCalendarMilestone-30")
        let m100 = el(app, "historyCalendarMilestone-100")
        scrollToHittable(app, m100, maxSwipes: 8)
        XCTAssertTrue(m7.exists, "日历卡缺少 7 天里程碑")
        XCTAssertTrue(m30.exists, "日历卡缺少 30 天里程碑")
        XCTAssertTrue(m100.exists, "日历卡缺少 100 天里程碑")
        XCTAssertTrue(m7.label.contains("7"), "里程碑文案不对：\(m7.label)")
    }

    // MARK: - 月报：最常练直达动作历史 + 分享按钮

    func testMonthlyReportTopMoveJumpAndShareButtons() {
        let app = launchHistory(extra: ["-twOpenMonthlyReport",
                                        "-twMonthlyReportMonth", monthKey(daysAgo: 1)],
                                waitForDemo: false)
        XCTAssertTrue(el(app, "monthlyReportSheet").waitForExistence(timeout: 75), "月度训练报告没有打开")
        XCTAssertTrue(el(app, "monthlyReportHero").waitForExistence(timeout: 75), "月报缺少总览卡")
        let top = el(app, "monthlyReportTopMove")
        scrollToHittable(app, top, maxSwipes: 10)
        XCTAssertTrue(top.exists, "月报缺少本月最常练入口")
        XCTAssertTrue(el(app, "monthlySaveCard").exists, "月报缺少存到相册按钮")
        XCTAssertTrue(el(app, "monthlyShareCard").exists, "月报缺少分享长图按钮")

        top.tap()
        XCTAssertTrue(app.staticTexts["moveHistoryTitle"].waitForExistence(timeout: 15),
                      "点本月最常练应打开动作历史")
        app.buttons["moveHistoryClose"].tap()
        XCTAssertTrue(el(app, "monthlyReportSheet").waitForExistence(timeout: 10), "关闭动作历史后应回到月报")
        app.buttons["monthlyReportClose"].tap()
        XCTAssertTrue(app.staticTexts["全部训练记录"].waitForExistence(timeout: 10))
    }

    // MARK: - 个人纪录榜：分享按钮

    func testPRBoardShareButtons() {
        let app = launchHistory(extra: ["-twOpenPRBoard"], waitForDemo: false)
        XCTAssertTrue(el(app, "prBoardSheet").waitForExistence(timeout: 75), "个人纪录榜没有打开")
        XCTAssertTrue(el(app, "prBoardRow-0").waitForExistence(timeout: 75), "纪录榜没有动作行")
        XCTAssertTrue(el(app, "prSaveCard").exists, "纪录榜缺少存到相册按钮")
        XCTAssertTrue(el(app, "prShareCard").exists, "纪录榜缺少分享长图按钮")
        app.buttons["prBoardClose"].tap()
    }

    // MARK: - 方案对比

    func testPlanCompareSheetAndEntry() {
        let app = XCUIApplication()
        app.launchArguments = ["-twSkipOnboarding", "-twSkipNotifyPrompt",
                               "-twTab", "train", "-twDemoData", "-twOpenPlanCompare"]
        app.launch()
        XCTAssertTrue(el(app, "planCompareSheet").waitForExistence(timeout: 75), "多方案效果对比页没有打开")
        XCTAssertTrue(app.staticTexts["planCompareTitle"].waitForExistence(timeout: 15))
        XCTAssertTrue(el(app, "planCompareRow-0").waitForExistence(timeout: 20), "方案对比缺少方案卡")
        app.buttons["planCompareClose"].tap()
        let entry = el(app, "planCompareButton")
        XCTAssertTrue(entry.waitForExistence(timeout: 10), "方案栏缺少方案对比入口")
    }

    // MARK: - 身体 × 训练联动卡

    func testBioLifestyleCard() {
        let app = XCUIApplication()
        app.launchArguments = ["-twSkipOnboarding", "-twSkipNotifyPrompt",
                               "-twTab", "bio", "-twDemoData"]
        app.launch()
        let overview = el(app, "bioOverviewCard")
        XCTAssertTrue(overview.waitForExistence(timeout: 60), "身体页没有打开")
        let card = el(app, "bioLifestyleCard")
        scrollToHittable(app, card, maxSwipes: 18)
        XCTAssertTrue(card.exists, "身体页缺少身体 × 训练联动卡")
        XCTAssertTrue(app.staticTexts["身体 × 训练联动"].exists, "联动卡标题缺失")
    }
}