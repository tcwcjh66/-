import XCTest

/// 3.111：动作筛选、单动作历史、删除撤销、下周计划调整、周报长图分享的 UI 冒烟。
final class Feature3111UITests: XCTestCase {
    private func el(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func scrollToHittable(_ app: XCUIApplication, _ element: XCUIElement, maxSwipes: Int = 8) {
        var n = 0
        while !element.isHittable && n < maxSwipes {
            app.swipeUp()
            n += 1
        }
    }

    private func waitLabel(_ element: XCUIElement, _ label: String, timeout: TimeInterval = 15) {
        expectation(for: NSPredicate(format: "label == %@", label), evaluatedWith: element)
        waitForExpectations(timeout: timeout)
    }

    private func launchHistory(extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-twSkipOnboarding", "-twSkipNotifyPrompt",
                               "-twTab", "train", "-twDemoHistory",
                               "-twOpenTrainingHistory", "-twHistoryRange", "30"] + extra
        app.launch()
        XCTAssertTrue(app.staticTexts["全部训练记录"].waitForExistence(timeout: 60),
                      "全部训练记录页没有打开")
        XCTAssertTrue(app.staticTexts["PPL 六日分化 · 推 A"].waitForExistence(timeout: 75),
                      "演示历史记录未加载")
        return app
    }

    // MARK: - 动作筛选 + 导出跟随

    func testMoveFilterUpdatesStatsAndKeepsExport() {
        let app = launchHistory()
        let count = app.staticTexts["historyCountValue"]
        waitLabel(count, "2")

        let rowing = el(app, "historyMove-杠铃划船")
        XCTAssertTrue(rowing.waitForExistence(timeout: 10), "缺少按动作筛选 chip（杠铃划船）")
        scrollToHittable(app, rowing, maxSwipes: 2)
        rowing.tap()
        waitLabel(count, "1")
        expectation(for: NSPredicate(format: "exists == false"),
                    evaluatedWith: app.staticTexts["PPL 六日分化 · 推 A"])
        waitForExpectations(timeout: 10)
        XCTAssertTrue(el(app, "trainingHistoryExport").exists, "动作筛选后 CSV 导出按钮应保留")

        let all = el(app, "historyMove-all")
        scrollToHittable(app, all, maxSwipes: 2)
        all.tap()
        waitLabel(count, "2")
    }

    // MARK: - 进步榜联动单动作历史

    func testInsightOpensMoveHistoryWithCurveAndRecentBest() {
        let app = launchHistory()
        let bench = el(app, "insightMove-杠铃平板卧推")
        XCTAssertTrue(bench.waitForExistence(timeout: 15), "进步榜没有列出卧推提升")
        scrollToHittable(app, bench)
        bench.tap()

        let title = app.staticTexts["moveHistoryTitle"]
        XCTAssertTrue(title.waitForExistence(timeout: 15), "点进步榜动作没有打开专属历史页")
        XCTAssertEqual(title.label, "杠铃平板卧推")
        XCTAssertTrue(el(app, "moveHistorySheet").exists)
        XCTAssertTrue(el(app, "moveHistoryCurve").waitForExistence(timeout: 10), "缺少 1RM 力量曲线")
        let best = app.staticTexts["moveHistoryBestE1RM"]
        XCTAssertTrue(best.waitForExistence(timeout: 10), "缺少估算 1RM 最好成绩")
        XCTAssertEqual(best.label, "45")
        let first = el(app, "moveHistoryFirstRow")
        XCTAssertTrue(first.waitForExistence(timeout: 10), "缺少最近成绩列表")
        XCTAssertTrue(first.label.contains("37.5 kg × 6"), "最近成绩应显示 37.5 kg × 6：\(first.label)")

        app.buttons["moveHistoryClose"].tap()
        expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: title)
        waitForExpectations(timeout: 10)
    }

    // MARK: - 删除记录 + 8 秒撤销

    func testDeleteSessionShowsUndoAndRestoresCount() {
        let app = launchHistory()
        let count = app.staticTexts["historyCountValue"]
        waitLabel(count, "2")

        let firstRow = app.buttons.matching(identifier: "trainingHistoryRow").firstMatch
        XCTAssertTrue(firstRow.waitForExistence(timeout: 15), "缺少训练历史行")
        scrollToHittable(app, firstRow, maxSwipes: 3)
        firstRow.tap()

        let del = app.buttons["deleteSessionButton"]
        XCTAssertTrue(del.waitForExistence(timeout: 15), "详情页缺少删除记录入口")
        scrollToHittable(app, del, maxSwipes: 8)
        del.tap()

        let alert = app.alerts["删除这次训练记录？"]
        XCTAssertTrue(alert.waitForExistence(timeout: 10), "删除前应二次确认")
        alert.buttons["删除"].tap()

        waitLabel(count, "1")
        let undo = app.buttons["sessionUndoButton"]
        XCTAssertTrue(undo.waitForExistence(timeout: 10), "删除后应出现短时撤销条")
        undo.tap()
        waitLabel(count, "2")
        expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: undo)
        waitForExpectations(timeout: 10)
    }

    // MARK: - 下周计划整体调整

    func testWeeklyPlanAdjustSheetAppliesAndUndoes() {
        let app = XCUIApplication()
        app.launchArguments = ["-twSkipOnboarding", "-twSkipNotifyPrompt",
                               "-twTab", "train", "-twDemoHistory", "-twOpenWeeklyAdjust"]
        app.launch()

        let sheet = el(app, "weeklyAdjustSheet")
        XCTAssertTrue(sheet.waitForExistence(timeout: 75), "下周计划调整页没有打开")
        let title = app.staticTexts["weeklyAdjustTitle"]
        XCTAssertTrue(title.waitForExistence(timeout: 15))
        XCTAssertEqual(title.label, "巩固节奏一周", "演示数据应落在巩固周")

        let bench = el(app, "weeklyAdjust-训练 A-杠铃平板卧推")
        XCTAssertTrue(bench.waitForExistence(timeout: 10), "周调整应列出卧推")
        XCTAssertTrue(bench.label.contains("+2.5 kg"), "卧推应建议 +2.5 kg：\(bench.label)")
        XCTAssertTrue(bench.label.contains("37.5 → 40 kg"), "卧推重量应显示 37.5 → 40 kg：\(bench.label)")

        let apply = app.buttons["weeklyApplyButton"]
        XCTAssertTrue(apply.waitForExistence(timeout: 10))
        scrollToHittable(app, apply, maxSwipes: 10)
        apply.tap()
        let applied = el(app, "weeklyAppliedBanner")
        XCTAssertTrue(applied.waitForExistence(timeout: 10), "应用后缺少已应用提示")
        scrollToHittable(app, apply, maxSwipes: 4)
        apply.tap() // 已应用 · 点此关闭

        let appliedText = app.staticTexts["weeklyAdjustAppliedText"]
        XCTAssertTrue(appliedText.waitForExistence(timeout: 15), "训练页应显示下周调整已应用")
        let undo = app.buttons["weeklyUndoButton"]
        scrollToHittable(app, undo, maxSwipes: 10)
        XCTAssertTrue(undo.exists)
        undo.tap()
        expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: appliedText)
        waitForExpectations(timeout: 10)
    }

    // MARK: - 周报长图保存 / 分享

    func testWeeklyReportShowsSaveAndShareCardButtons() {
        let app = XCUIApplication()
        app.launchArguments = ["-twSkipOnboarding", "-twSkipNotifyPrompt",
                               "-twTab", "bio", "-twDemoData", "-twOpenWeeklyReport"]
        app.launch()

        let save = app.buttons["weeklySaveCardButton"]
        XCTAssertTrue(save.waitForExistence(timeout: 75), "周报页没有打开或缺少保存长图按钮")
        let share = el(app, "weeklyShareCard")
        XCTAssertTrue(share.waitForExistence(timeout: 15), "周报长图没有渲染出分享入口")
        scrollToHittable(app, save, maxSwipes: 8)
        XCTAssertTrue(save.isHittable)
        scrollToHittable(app, share, maxSwipes: 8)
        XCTAssertTrue(share.isHittable, "分享周报长图按钮应可点")
    }
}