import XCTest

/// 3.112：历史逐组编辑、回收站、PR 时间线、周肌群容量卡、方案分享/导入的 UI 冒烟。
final class Feature3112UITests: XCTestCase {
    private func el(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func scrollToHittable(_ app: XCUIApplication, _ element: XCUIElement, maxSwipes: Int = 9) {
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

    // MARK: - 回收站：删除进回收站，再恢复

    func testRecycleBinRestoresDeletedSession() {
        let app = launchHistory()
        let count = app.staticTexts["historyCountValue"]
        waitLabel(count, "2")

        let firstRow = app.buttons.matching(identifier: "trainingHistoryRow").firstMatch
        XCTAssertTrue(firstRow.waitForExistence(timeout: 15))
        scrollToHittable(app, firstRow, maxSwipes: 3)
        firstRow.tap()

        let del = app.buttons["deleteSessionButton"]
        XCTAssertTrue(del.waitForExistence(timeout: 15))
        scrollToHittable(app, del, maxSwipes: 8)
        del.tap()
        let alert = app.alerts["删除这次训练记录？"]
        XCTAssertTrue(alert.waitForExistence(timeout: 10))
        alert.buttons["删除"].tap()
        waitLabel(count, "1")

        // 回到顶部点「最近删除」
        for _ in 0..<4 { app.swipeDown() }
        let recycle = app.buttons["historyRecycleButton"]
        XCTAssertTrue(recycle.waitForExistence(timeout: 10), "历史页缺少最近删除入口")
        scrollToHittable(app, recycle, maxSwipes: 6)
        recycle.tap()

        XCTAssertTrue(app.staticTexts["recycleTitle"].waitForExistence(timeout: 15), "回收站没有打开")
        let restore = app.buttons["recycleRestore-0"]
        XCTAssertTrue(restore.waitForExistence(timeout: 10), "回收站缺少恢复按钮")
        restore.tap()
        XCTAssertTrue(el(app, "recycleRestoredBanner").waitForExistence(timeout: 10), "恢复后没有成功提示")
        XCTAssertTrue(el(app, "recycleEmptyState").waitForExistence(timeout: 10), "恢复后回收站应清空")
        app.buttons["recycleClose"].tap()

        waitLabel(count, "2")
    }

    // MARK: - 历史逐组明细可修改

    func testHistorySetSheetIsEditable() {
        let app = launchHistory()
        let firstRow = app.buttons.matching(identifier: "trainingHistoryRow").firstMatch
        XCTAssertTrue(firstRow.waitForExistence(timeout: 15))
        scrollToHittable(app, firstRow, maxSwipes: 3)
        firstRow.tap()

        let setsButton = app.buttons["sessionSetsButton"]
        XCTAssertTrue(setsButton.waitForExistence(timeout: 15), "详情页缺少逐组明细入口")
        scrollToHittable(app, setsButton, maxSwipes: 8)
        setsButton.tap()

        let row = el(app, "trainingSetRow-0")
        XCTAssertTrue(row.waitForExistence(timeout: 15), "历史逐组明细应可点编辑")
        scrollToHittable(app, row, maxSwipes: 6)
        row.tap()
        XCTAssertTrue(app.staticTexts["修正这一组"].waitForExistence(timeout: 15), "没有进入修正这一组页")
        let save = app.buttons["保存修正"]
        XCTAssertTrue(save.waitForExistence(timeout: 10))
        scrollToHittable(app, save, maxSwipes: 6)
        save.tap()
        expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: app.staticTexts["修正这一组"])
        waitForExpectations(timeout: 10)
    }

    // MARK: - 单动作 PR 突破时间线

    func testMoveHistoryShowsPRTimeline() {
        let app = launchHistory()
        let bench = el(app, "insightMove-杠铃平板卧推")
        XCTAssertTrue(bench.waitForExistence(timeout: 15), "进步榜没有列出卧推提升")
        scrollToHittable(app, bench, maxSwipes: 12)
        bench.tap()

        XCTAssertTrue(app.staticTexts["moveHistoryTitle"].waitForExistence(timeout: 15))
        let timeline = el(app, "moveHistoryPRTimeline")
        scrollToHittable(app, timeline, maxSwipes: 10)
        XCTAssertTrue(timeline.exists, "动作历史缺少 PR 突破时间线")
        let row0 = el(app, "prTimelineRow-0")
        XCTAssertTrue(row0.waitForExistence(timeout: 10), "没有 PR 突破事件")
        XCTAssertTrue(row0.label.contains("e1RM"), "PR 事件应显示 e1RM：\(row0.label)")
        app.buttons["moveHistoryClose"].tap()
    }

    // MARK: - 历史页周肌群容量

    func testHistoryShowsWeeklyMuscleVolume() {
        let app = launchHistory()
        let card = el(app, "historyMuscleWeekCard")
        XCTAssertTrue(card.waitForExistence(timeout: 15), "历史页缺少本周肌群容量卡")
        scrollToHittable(app, card, maxSwipes: 10)
        XCTAssertTrue(card.exists)
        let chest = el(app, "muscleWeek-胸")
        XCTAssertTrue(chest.exists, "肌群容量卡缺少胸肌行")
        XCTAssertTrue(chest.label.contains("/12"), "胸肌周目标应为 12 组：\(chest.label)")
        XCTAssertTrue(el(app, "historyMuscleWeakLine").exists, "缺少弱项推荐行")
    }

    // MARK: - 方案分享口令

    func testPlanShareShowsCodeAndCopies() {
        let app = XCUIApplication()
        app.launchArguments = ["-twSkipOnboarding", "-twSkipNotifyPrompt",
                               "-twTab", "train", "-twDemoData", "-twSharePlanIndex", "0"]
        app.launch()

        XCTAssertTrue(el(app, "planShareSheet").waitForExistence(timeout: 75), "方案分享页没有打开")
        let code = app.staticTexts["planShareCode"]
        XCTAssertTrue(code.waitForExistence(timeout: 15), "缺少方案口令")
        XCTAssertTrue(code.label.hasPrefix("PST1."), "方案口令应以 PST1. 开头：\(code.label.prefix(20))")
        let copy = app.buttons["planShareCopy"]
        XCTAssertTrue(copy.waitForExistence(timeout: 10))
        copy.tap()
        let copied = app.buttons["planShareCopy"]
        expectation(for: NSPredicate(format: "label CONTAINS %@", "已复制"), evaluatedWith: copied)
        waitForExpectations(timeout: 10)
    }

    // MARK: - 方案导入并启用

    func testPlanImportParsesAndApplies() {
        let app = XCUIApplication()
        app.launchArguments = ["-twSkipOnboarding", "-twSkipNotifyPrompt",
                               "-twTab", "train", "-twDemoData",
                               "-twOpenPlanImport", "-twPlanImportDemo"]
        app.launch()

        XCTAssertTrue(el(app, "planImportSheet").waitForExistence(timeout: 75), "导入方案页没有打开")
        let parse = app.buttons["planImportParse"]
        XCTAssertTrue(parse.waitForExistence(timeout: 15))
        scrollToHittable(app, parse, maxSwipes: 6)
        parse.tap()

        let name = app.staticTexts["planImportPreviewName"]
        XCTAssertTrue(name.waitForExistence(timeout: 15), "方案口令没有解析出预览")
        let confirm = app.buttons["planImportConfirm"]
        scrollToHittable(app, confirm, maxSwipes: 8)
        confirm.tap()
        XCTAssertTrue(el(app, "planImportDoneBanner").waitForExistence(timeout: 10), "导入后缺少成功横幅")
        for _ in 0..<4 { app.swipeDown() }
        let close = app.buttons["planImportClose"]
        XCTAssertTrue(close.waitForExistence(timeout: 10), "导入页缺少关闭按钮")
        close.tap()
        XCTAssertTrue(app.buttons["planImportButton"].waitForExistence(timeout: 10), "方案栏应保留导入入口")
    }
}
