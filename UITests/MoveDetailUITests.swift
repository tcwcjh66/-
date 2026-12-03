import XCTest

final class MoveDetailUITests: XCTestCase {
    func testMoveDetailShowsFromLaunchArgument() {
        let app = XCUIApplication()
        app.launchArguments = ["-twSkipOnboarding", "-twMoveCode", "mv_01"]
        app.launch()

        let sheet = app.otherElements["moveDetailSheet"]
        XCTAssertTrue(sheet.waitForExistence(timeout: 25),
                      "动作详情没有在 25 秒内出现；检查深链参数和 sheet 时序")
        XCTAssertTrue(app.staticTexts["杠铃平板卧推"].exists,
                      "详情页标题不是杠铃平板卧推")
        XCTAssertTrue(app.staticTexts["动作要点"].exists,
                      "详情页缺少动作要点区块")
    }

    func testLibraryShowsTodayPicks() {
        let app = XCUIApplication()
        app.launchArguments = ["-twSkipOnboarding", "-twTab", "lib"]
        app.launch()

        XCTAssertTrue(app.staticTexts["动作库"].waitForExistence(timeout: 20),
                      "动作库页没有打开")
        XCTAssertTrue(app.staticTexts["今天练什么"].waitForExistence(timeout: 10),
                      "动作库缺少今日推荐")
    }
}
