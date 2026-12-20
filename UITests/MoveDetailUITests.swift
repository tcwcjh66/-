import XCTest

final class MoveDetailUITests: XCTestCase {
    func testMoveDetailShowsFromLaunchArgument() {
        let app = XCUIApplication()
        app.launchArguments = ["-twSkipOnboarding", "-twMoveCode", "mv_01"]
        app.launch()

        // SwiftUI 的 ScrollView 在 XCUI 里可能是 scrollViews，不一定是 otherElements；
        // 用任意后代按 identifier 找，避免因为元素类型变化把真功能判失败。
        let sheet = app.descendants(matching: .any)
            .matching(identifier: "moveDetailSheet")
            .firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 25),
                      "动作详情没有在 25 秒内出现；检查深链参数和 sheet 时序")
        XCTAssertTrue(app.staticTexts["杠铃平板卧推"].exists,
                      "详情页标题不是杠铃平板卧推")
        XCTAssertTrue(app.staticTexts["动作要点"].exists,
                      "详情页缺少动作要点区块")
    }

    func testMove3DOpensFromDetail() {
        let app = XCUIApplication()
        app.launchArguments = ["-twSkipOnboarding", "-twMoveCode", "mv_01"]
        app.launch()

        let button = app.buttons["move3DButton"]
        XCTAssertTrue(button.waitForExistence(timeout: 25), "动作详情没有出现 3D 入口")
        button.tap()
        XCTAssertTrue(app.descendants(matching: .any)
            .matching(identifier: "move3DSheet")
            .firstMatch
            .waitForExistence(timeout: 15), "3D 预览没有打开")
    }

    func testLibraryShowsTodayPicks() {
        let app = XCUIApplication()
        app.launchArguments = ["-twSkipOnboarding", "-twTab", "lib"]
        app.launch()

        XCTAssertTrue(app.staticTexts["动作库"].waitForExistence(timeout: 20),
                      "动作库页没有打开")
        XCTAssertTrue(app.staticTexts["今天练什么"].waitForExistence(timeout: 10),
                      "动作库缺少今日推荐")
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "245 个动作")).firstMatch.exists,
                      "动作库没有显示 245 条")
    }

    func testNewMoveHasDedicatedImage() {
        let app = XCUIApplication()
        app.launchArguments = ["-twSkipOnboarding", "-twMoveCode", "mv_89"]
        app.launch()

        XCTAssertTrue(app.staticTexts["宽距杠铃卧推"].waitForExistence(timeout: 25),
                      "新动作详情没有打开")
        XCTAssertFalse(app.staticTexts["示意"].exists,
                       "新动作仍被标成近似示意")
    }

    func testLibrarySearchAndFilter() {
        let app = XCUIApplication()
        app.launchArguments = ["-twSkipOnboarding", "-twTab", "lib"]
        app.launch()

        let field = app.textFields["libSearchField"]
        XCTAssertTrue(field.waitForExistence(timeout: 20), "找不到动作库搜索框")
        field.tap()
        field.typeText("卧推")
        XCTAssertTrue(app.staticTexts["杠铃平板卧推"].waitForExistence(timeout: 5),
                      "搜索卧推后没有结果")
        XCTAssertFalse(app.staticTexts["深蹲"].exists, "搜索没有过滤掉不相关动作")
    }
    func testVideoFilterShowsEightyEightCuratedMoves() {
        let app = XCUIApplication()
        app.launchArguments = ["-twSkipOnboarding", "-twVideoFilter"]
        app.launch()

        XCTAssertTrue(app.staticTexts["动作库"].waitForExistence(timeout: 20),
                      "动作库页没有打开")
        let subtitle = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "88 个精讲")).firstMatch
        XCTAssertTrue(subtitle.waitForExistence(timeout: 10),
                      "精讲筛选没有显示 88 条")
        XCTAssertTrue(app.staticTexts["杠铃平板卧推"].waitForExistence(timeout: 5),
                      "精讲筛选里缺少核心动作")
    }

    func testThemePickerShowsAllSevenAndApplies() {
        let app = XCUIApplication()
        app.launchArguments = ["-twSkipOnboarding", "-twOpenSettings"]
        app.launch()

        XCTAssertTrue(app.staticTexts["界面主题"].waitForExistence(timeout: 20),
                      "设置页没有打开主题选择")

        let ids = ["rockdaily", "nightglass", "mist", "ocean", "sunset", "forest", "sakura", "graphite", "cream"]
        for id in ids {
            let card = app.buttons["themeCard-\(id)"]
            for _ in 0..<3 where !card.exists {
                app.swipeUp()
            }
            XCTAssertTrue(card.waitForExistence(timeout: 5),
                          "主题选择卡缺了 \(id)")
        }

        let target = app.buttons["themeCard-cream"]
        if !target.isHittable { app.swipeUp() }
        XCTAssertTrue(target.isHittable, "奶油主题卡不在可点区域")
        target.tap()
        let apply = app.buttons["应用主题"]
        XCTAssertTrue(apply.waitForExistence(timeout: 5), "选中奶油后没有出现应用按钮")
        apply.tap()
        XCTAssertTrue(app.staticTexts["今天"].waitForExistence(timeout: 12),
                      "应用主题后没有回到首页")
    }

}

final class MemoryPageUITests: XCTestCase {
    func testMemoryPageOpensWithDailyGoals() {
        let app = XCUIApplication()
        app.launchArguments = ["-twSkipOnboarding", "-twTab", "memory"]
        app.launch()

        XCTAssertTrue(app.staticTexts["memoryPageTitle"].waitForExistence(timeout: 25),
                      "记忆页没有打开")
        XCTAssertTrue(app.staticTexts["memoryDailyGoals"].exists,
                      "记忆页缺少每日目标")
        // 3.79 的页头是「记忆」，不再重复写「随身记忆」；每日目标卡已经覆盖入口验收

    }

    func testMemoryRecordSegmentShowsAllDayRecording() {
        let app = XCUIApplication()
        app.launchArguments = ["-twSkipOnboarding", "-twTab", "memory", "-twMemoryTab", "record"]
        app.launch()

        XCTAssertTrue(app.staticTexts["memoryAllDayRecording"].waitForExistence(timeout: 25),
                      "录音分段没有打开全天录音卡")
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "自动备份")).firstMatch.exists,
                      "缺少 7 天自动备份说明")
    }
}
