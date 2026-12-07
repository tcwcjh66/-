import XCTest

final class ThemeTests: XCTestCase {
    func testEveryThemeHasUniqueTexture() {
        XCTAssertEqual(TWTheme.all.count, 8)
        XCTAssertEqual(Set(TWTheme.all.map(\.id)).count, 8)
        XCTAssertEqual(Set(TWTheme.all.map(\.textureKind)).count, 8,
                       "八套主题不能共用同一种材质")
        XCTAssertEqual(TWTheme.find("rockdaily").textureKind, .rings,
                       "岩团必须有自己的同心彩弧材质")
        XCTAssertEqual(TWTheme.all.first?.id, "rockdaily",
                       "新装默认落到岩团，才能直接看到 1:1 首页")
    }

    func testEveryThemeHasFourAccents() {
        for t in TWTheme.all {
            XCTAssertFalse(t.brandLight.isEqual(t.accentLight), "\(t.id) 品牌色和强调色相同")
            XCTAssertFalse(t.brand2Light.isEqual(t.highlightLight), "\(t.id) 第二品牌色和高光相同")
        }
    }
}
