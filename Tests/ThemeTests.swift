import XCTest

final class ThemeTests: XCTestCase {
    func testSevenThemesHaveUniqueTexture() {
        XCTAssertEqual(TWTheme.all.count, 7)
        XCTAssertEqual(Set(TWTheme.all.map(\.id)).count, 7)
        XCTAssertEqual(Set(TWTheme.all.map(\.textureKind)).count, 7,
                       "七套主题不能共用同一种材质")
    }

    func testEveryThemeHasFourAccents() {
        for t in TWTheme.all {
            XCTAssertFalse(t.brandLight.isEqual(t.accentLight), "\(t.id) 品牌色和强调色相同")
            XCTAssertFalse(t.brand2Light.isEqual(t.highlightLight), "\(t.id) 第二品牌色和高光相同")
        }
    }
}
