import XCTest

/// 深链解析的护栏。
/// 这些 URL 是小组件、锁屏快捷、Spotlight、快捷指令、通知按钮共用的入口，
/// 改坏一条就是「点了没反应」——最难远程排查的那种问题，所以放进 CI。
final class DeepLinkTests: XCTestCase {

    private func route(_ s: String) -> TWRoute? {
        guard let url = URL(string: s) else { return nil }
        if case .navigate(let r)? = TWDeepLink.parse(url) { return r }
        return nil
    }

    private func health(_ s: String) -> TWHealthPayload? {
        guard let url = URL(string: s) else { return nil }
        if case .health(let h)? = TWDeepLink.parse(url) { return h }
        return nil
    }

    // MARK: - 导航

    func testWaterAddsCupByDefault() {
        XCTAssertEqual(route("twfit://water")?.addWater, true)
        XCTAssertEqual(route("twfit://water")?.tab, .diet)
    }

    func testWaterCanOnlyOpenThePage() {
        // 只是看一眼，不该顺手记一杯
        XCTAssertEqual(route("twfit://water?add=0")?.addWater, false)
    }

    func testMealOpensCamera() {
        let r = route("twfit://meal")
        XCTAssertEqual(r?.tab, .diet)
        XCTAssertEqual(r?.photo, true, "小组件的拍餐格子进来就该直接开相机")
    }

    func testDietFlagsAreIndependent() {
        XCTAssertEqual(route("twfit://diet?search=1")?.searchFood, true)
        XCTAssertEqual(route("twfit://diet?search=1")?.photo, false)
        XCTAssertEqual(route("twfit://diet?scan=1")?.scanFood, true)
    }

    func testTrainNextFromLockScreenButton() {
        let r = route("twfit://train?next=1")
        XCTAssertEqual(r?.tab, .flow)
        XCTAssertEqual(r?.trainNext, true)
        XCTAssertEqual(r?.trainStart, false)
    }

    func testTrainMoveCarriesTheName() {
        let r = route("twfit://train?move=%E5%8D%A7%E6%8E%A8")
        XCTAssertEqual(r?.move, "卧推", "中文动作名要能原样带进来")
    }

    func testTrainWithoutMoveLeavesItNil() {
        let r = route("twfit://train?move=%20%20")
        XCTAssertEqual(r?.tab, .flow)
        XCTAssertNil(r?.move, "空白动作名不该变成一次误切")
    }

    func testBioSleepAndWeekly() {
        XCTAssertEqual(route("twfit://bio?sleep=1")?.sleep, true)
        XCTAssertEqual(route("twfit://bio?weekly=1")?.weekly, true)
        XCTAssertEqual(route("twfit://weight")?.weight, true, "weight 这个 host 就是记体重")
    }

    func testPlanName() {
        let r = route("twfit://plan?name=%E6%8E%A8%E6%8B%89%E8%85%BF")
        XCTAssertEqual(r?.planName, "推拉腿")
    }

    func testSettingsAndSearchLandOnToday() {
        XCTAssertEqual(route("twfit://settings")?.settings, true)
        XCTAssertEqual(route("twfit://settings")?.tab, .today)
        XCTAssertEqual(route("twfit://search")?.search, true)
    }

    // MARK: - 快捷动作

    func testShortcutTypes() {
        XCTAssertEqual(TWDeepLink.route(forShortcut: "tw.shortcut.water")?.addWater, true)
        XCTAssertEqual(TWDeepLink.route(forShortcut: "tw.shortcut.set")?.logSet, true)
        XCTAssertEqual(TWDeepLink.route(forShortcut: "tw.shortcut.photo")?.photo, true)
        XCTAssertNil(TWDeepLink.route(forShortcut: "tw.shortcut.unknown"))
    }

    // MARK: - 健康回传

    func testHealthPayload() {
        let h = health("twfit://hr?bpm=72&hrv=45&steps=8000&sleep=430&deep=95")
        XCTAssertEqual(h?.hr, 72)
        XCTAssertEqual(h?.hrv, 45)
        XCTAssertEqual(h?.steps, 8000)
        XCTAssertEqual(h?.sleepMin, 430)
        XCTAssertEqual(h?.deepMin, 95)
    }

    /// 血氧在快捷指令里两种写法都有：0.98 和 98
    func testSpO2AcceptsBothScales() {
        XCTAssertEqual(health("twfit://hr?spo2=0.98")?.spo2, 98)
        XCTAssertEqual(health("twfit://hr?spo2=98")?.spo2, 98)
    }

    /// 生理上不可能的值必须丢掉，否则会把当天的心率曲线压成一条直线
    func testOutOfRangeValuesAreDropped() {
        XCTAssertNil(health("twfit://hr?bpm=400")?.hr)
        XCTAssertNil(health("twfit://hr?bpm=3")?.hr)
        XCTAssertNil(health("twfit://hr?spo2=12")?.spo2)
    }

    // MARK: - 不该有反应的情况

    func testForeignSchemeIsIgnored() {
        XCTAssertNil(TWDeepLink.parse(URL(string: "https://example.com/water")!))
    }

    func testUnknownHostIsIgnored() {
        // 旧版小组件可能还挂着 twfit://today 之类的尾巴，不能把人拽到别的页
        XCTAssertNil(TWDeepLink.parse(URL(string: "twfit://")!))
        XCTAssertNil(TWDeepLink.parse(URL(string: "twfit://whatever")!))
    }
}