import XCTest

/// 3.113：训练日历热图、个人纪录榜、月度训练报告的 UI 冒烟。
final class Feature3113UITests: XCTestCase {
    private func el(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func scrollToHittable(_ app: XCUIApplication, _ element: XCUIElement, maxSwipes: Int = 12) {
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

    // MARK: - 日历热图 + 月报入口

    func testHistoryCalendarCardAndMonthlyEntry() {
        let app = launchHistory(extra: ["-twScrollToCalendar"])
        let card = el(app, "historyCalendarCard")
        XCTAssertTrue(card.waitForExistence(timeout: 15), "历史页缺少近 12 周训练日历卡")
        scrollToHittable(app, card, maxSwipes: 12)
        XCTAssertTrue(card.exists)
        XCTAssertTrue(el(app, "historyCalendarHeatmap").exists, "缺少热图网格")
        XCTAssertTrue(el(app, "calendarCell-0").exists, "热图缺少格子")
        XCTAssertTrue(el(app, "historyCalendarStreak").exists, "缺少连续天数摘要")

        let monthly = app.buttons["historyCalendarMonthlyButton"]
        scrollToHittable(app, monthly, maxSwipes: 8)
        XCTAssertTrue(monthly.exists, "缺少本月月报入口")
        monthly.tap()
        XCTAssertTrue(el(app, "monthlyReportSheet").waitForExistence(timeout: 15), "训练月报没有打开")
        app.buttons["monthlyReportClose"].tap()
        XCTAssertTrue(card.waitForExistence(timeout: 10), "关闭月报后应回到训练历史页")
    }

    // MARK: - 个人纪录榜

    func testPRBoardSearchSortAndOpenMoveHistory() {
        let app = launchHistory(extra: ["-twOpenPRBoard"], waitForDemo: false)
        XCTAssertTrue(el(app, "prBoardSheet").waitForExistence(timeout: 75), "个人纪录榜没有打开")
        XCTAssertTrue(app.staticTexts["prBoardTitle"].waitForExistence(timeout: 15))
        let first = el(app, "prBoardRow-0")
        XCTAssertTrue(first.waitForExistence(timeout: 75), "纪录榜没有动作行")
        XCTAssertTrue(first.label.contains("估算 1RM"), "纪录榜行应显示 e1RM：\(first.label)")

        // 搜索框只验存在与可聚焦，中文输入交给纯逻辑单测覆盖，避免模拟器键盘输入不稳定。
        let search = app.textFields["prBoardSearch"]
        XCTAssertTrue(search.waitForExistence(timeout: 10), "缺少纪录榜动作搜索框")

        let recent = app.buttons["prBoardSort-recent"]
        XCTAssertTrue(recent.exists, "缺少最近突破排序")
        recent.tap()

        let row = el(app, "prBoardRow-0")
        XCTAssertTrue(row.exists)
        row.tap()
        XCTAssertTrue(app.staticTexts["moveHistoryTitle"].waitForExistence(timeout: 15),
                      "点纪录榜行应打开动作历史")
        app.buttons["moveHistoryClose"].tap()
        XCTAssertTrue(app.buttons["prBoardClose"].waitForExistence(timeout: 10))
        app.buttons["prBoardClose"].tap()
        XCTAssertTrue(app.staticTexts["全部训练记录"].waitForExistence(timeout: 10))
    }

    // MARK: - 月度训练报告

    func testMonthlyReportShowsMetricsAndSwitchesMonth() {
        let app = launchHistory(extra: ["-twOpenMonthlyReport",
                                        "-twMonthlyReportMonth", monthKey(daysAgo: 1)],
                                waitForDemo: false)
        XCTAssertTrue(el(app, "monthlyReportSheet").waitForExistence(timeout: 75), "月度训练报告没有打开")
        let title = app.staticTexts["monthlyReportTitle"]
        XCTAssertTrue(title.waitForExistence(timeout: 15))
        XCTAssertTrue(el(app, "monthlyReportHero").waitForExistence(timeout: 75), "月报缺少总览卡")
        XCTAssertTrue(el(app, "monthlyReportSessions").exists, "月报缺少训练次数")
        XCTAssertTrue(el(app, "monthlyReportSets").exists, "月报缺少正式组")
        XCTAssertTrue(el(app, "monthlyReportTonnage").exists, "月报缺少总吨位")
        XCTAssertTrue(el(app, "monthlyReportMinutes").exists, "月报缺少训练时长")
        XCTAssertTrue(el(app, "monthlyReportWeekChart").exists, "月报缺少每周训练量图")
        XCTAssertTrue(el(app, "monthlyWeekBar-0").exists, "缺少周训练量柱")
        XCTAssertTrue(el(app, "monthlyReportTopMove").exists, "月报缺少本月最常练")

        let firstTitle = title.label
        let prev = app.buttons["monthlyReportPrev"]
        XCTAssertTrue(prev.exists, "缺少上个月切换按钮")
        XCTAssertTrue(prev.isEnabled, "演示数据应能切到更早月份")
        prev.tap()
        expectation(for: NSPredicate(format: "label != %@", firstTitle), evaluatedWith: title)
        waitForExpectations(timeout: 10)

        app.buttons["monthlyReportClose"].tap()
        XCTAssertTrue(app.staticTexts["全部训练记录"].waitForExistence(timeout: 10))
    }
}