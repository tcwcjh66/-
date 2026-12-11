import XCTest

final class ThemeTests: XCTestCase {
    func testEveryThemeUsesRingsTexture() {
        XCTAssertEqual(TWTheme.all.count, 9)
        XCTAssertEqual(Set(TWTheme.all.map(\.id)).count, 9)
        // 3.7x 起主题统一共用岩团同心彩弧，只换品牌色；纹理函数留给以后做实验。
        XCTAssertEqual(Set(TWTheme.all.map(\.textureKind)), [.rings],
                       "九套主题当前应统一使用同心彩弧材质")
        XCTAssertEqual(TWTheme.find("rockdaily").textureKind, .rings,
                       "岩团必须有自己的同心彩弧材质")
        XCTAssertEqual(TWTheme.all.first?.id, "rockdaily",
                       "新装默认落到岩团，才能直接看到 1:1 首页")
    }

    func testWatchFacesIncludeNightglass() {
        XCTAssertEqual(WatchFaceStyle.all.count, 9)
        XCTAssertEqual(Set(WatchFaceStyle.all.map(\.id)).count, 9)
        let night = WatchFaceStyle.style(id: "nightglass")
        XCTAssertEqual(night.name, "夜琉璃")
        XCTAssertEqual(night.symbol, "moon.stars.fill")
    }

    func testEveryThemeHasFourAccents() {
        for t in TWTheme.all {
            XCTAssertFalse(t.brandLight.isEqual(t.accentLight), "\(t.id) 品牌色和强调色相同")
            XCTAssertFalse(t.brand2Light.isEqual(t.highlightLight), "\(t.id) 第二品牌色和高光相同")
        }
    }
}
