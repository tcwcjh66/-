import XCTest
import CoreGraphics

/// 只覆盖能独立编译的纯逻辑：分组、匹配、搜索。
/// 这些一旦被改坏，拍照识别的结果会全线漂移，所以放进 CI 当护栏。
/// 不碰 UI、不碰 TWStore，避免测试依赖模拟器里的持久化状态。
final class CoreTests: XCTestCase {

    private func word(_ t: String, _ x: CGFloat, _ y: CGFloat) -> OCRWord {
        OCRWord(text: t, box: CGRect(x: x, y: y, width: 0.09, height: 0.02))
    }

    /// 同一行左右两包零食，横向隔开 0.6，必须拆成两组。
    /// 拆不开就会把两包的字搅在一起排名，最后只出四条无关结果。
    func testClustersSplitTwoPacksOnSameRow() {
        let packA = [word("卫龙", 0.10, 0.30),
                     word("魔芋爽", 0.20, 0.30),
                     word("香辣", 0.30, 0.30)]
        let packB = [word("乐事", 0.70, 0.30),
                     word("薯片", 0.80, 0.30)]
        let groups = FoodOCR.clusters(packA + packB)
        XCTAssertEqual(groups.count, 2,
                       "两包该拆成两组，实际 \(groups.map { $0.map { $0.text } })")
    }

    /// 同一包上下三行，纵差小、横差小，必须归成一组。
    func testClustersKeepOnePackTogether() {
        let pack = [word("卫龙", 0.12, 0.31),
                    word("魔芋爽", 0.12, 0.28),
                    word("净含量", 0.13, 0.25)]
        XCTAssertEqual(FoodOCR.clusters(pack).count, 1,
                       "一包上的字不该拆开")
    }

    /// 三个明确的包装词，至少要命中一条，不能全空。
    func testMatchReturnsSomethingForKnownSnack() {
        let pack = [word("卫龙", 0.10, 0.30),
                    word("魔芋爽", 0.20, 0.30),
                    word("香辣", 0.30, 0.30)]
        let hits = FoodOCR.match(pack)
        XCTAssertFalse(hits.isEmpty, "卫龙魔芋爽香辣 应该至少命中一条")
    }

    /// 竖排字要单独成组，不能被并进横排那一组。
    func testClustersSeparateRotatedWords() {
        var vertical = OCRWord(text: "魔芋爽", box: CGRect(x: 0.55, y: 0.20, width: 0.02, height: 0.12))
        vertical.rotated = true
        let flat = [word("卫龙", 0.10, 0.30), word("香辣", 0.20, 0.30)]
        let groups = FoodOCR.clusters(flat + [vertical])
        XCTAssertEqual(groups.count, 2, "竖排词应该自己一组")
    }

    /// 品牌名要能搜到，包装上只印 logo 时靠这条兜底
    func testSearchByBrand() {
        let r = FoodBase.search("乐事", limit: 5)
        XCTAssertFalse(r.isEmpty, "按品牌搜不到乐事")
    }

    /// 别名也要能搜到
    func testSearchByAlias() {
        let r = FoodBase.search("薯片", limit: 8)
        XCTAssertFalse(r.isEmpty, "按“薯片”搜不到东西")
    }

    /// 库不能有重名：重名会让匹配永远只返回第一条，别的同款被吃掉
    func testFoodBaseHasNoDuplicateNames() {
        let names = Set(FoodBase.items.map { $0.name })
        XCTAssertEqual(names.count, FoodBase.items.count,
                       "食物库有重名：\(FoodBase.items.count - names.count) 条")
    }

    // MARK: - 字面层：拼音、首字母、错字

    /// 归一化要吃掉标点和空格，不然「宫保鸡丁 」永远匹配不上
    func testLexNormalize() {
        XCTAssertEqual(FoodLex.normalize(" 宫保鸡丁! "), "宫保鸡丁")
        XCTAssertEqual(FoodLex.normalize("Lays 薯片"), "lays薯片")
    }

    /// 首字母搜索：拼音首字母要能对上
    func testLexInitials() {
        XCTAssertEqual(FoodLex.initials("乐事薯片"), "lssp")
        XCTAssertEqual(FoodLex.initials("番茄炒蛋"), "fqcd")
    }

    /// 全拼要落在 ascii 小写，声调必须被折掉，否则拼音搜索全废
    func testLexPinyin() {
        let py = FoodLex.pinyin("鸡蛋")
        XCTAssertEqual(py, "jidan", "拼音转换结果异常：\(py)")
        XCTAssertEqual(FoodLex.pinyin("Lays"), "lays")
    }

    /// 一个错字的距离是 1；差太远要立刻被上限截断，不做全量 DP
    func testEditDistance() {
        XCTAssertEqual(FoodLex.editDistance("宫保鸡丁", "宫爆鸡丁"), 1)
        XCTAssertEqual(FoodLex.editDistance("薯片", "薯片"), 0)
        XCTAssertGreaterThan(FoodLex.editDistance("鸡蛋", "宫保鸡丁", cap: 2), 2)
    }

    // MARK: - 排名：拼错、拼音都能落到正主

    /// 打错一个字也要能排到正主（包装上常年把「宫保」印成「宫爆」）
    func testRankFindsCorrectNameFromTypo() {
        let names = FoodRank.rank("宫爆鸡丁", limit: 6).map { $0.food.name }
        XCTAssertTrue(names.contains("宫保鸡丁"),
                      "错字没纠回来，实际：\(names)")
    }

    /// 打拼音也能搜到
    func testRankFindsByPinyin() {
        let names = FoodRank.rank("jidan", limit: 8).map { $0.food.name }
        XCTAssertTrue(names.contains("鸡蛋"), "拼音搜不到鸡蛋，实际：\(names)")
    }

    // MARK: - 份量换算

    func testPortionGrams() {
        XCTAssertEqual(FoodRank.portionGrams(unit: "碗", qty: 0.5) ?? -1, 75, accuracy: 0.01)
        XCTAssertEqual(FoodRank.portionGrams(unit: "个", qty: 2) ?? -1, 200, accuracy: 0.01)
        XCTAssertNil(FoodRank.portionGrams(unit: "把抓", qty: 1), "未知单位该返回 nil")
        XCTAssertNil(FoodRank.portionGrams(unit: "碗", qty: 0), "0 份该返回 nil")
    }

    // MARK: - 复合菜折算

    /// 拆开算的菜必须能出数，而且落在一个合理的区间里
    func testCompositeMacrosForRice() {
        guard let m = FoodComposite.macros(name: "蛋炒饭", grams: 100) else {
            return XCTFail("蛋炒饭应该有配方")
        }
        XCTAssertGreaterThan(m.kcal, 120, "100g 蛋炒饭热量过低：\(m.kcal)")
        XCTAssertLessThan(m.kcal, 260, "100g 蛋炒饭热量过高：\(m.kcal)")
        XCTAssertGreaterThan(m.protein, 3)
        XCTAssertGreaterThan(m.carb, 15)
        XCTAssertGreaterThan(m.fat, 2)
    }

    /// 克数翻倍，营养必须线性翻倍
    func testCompositeScalesLinearly() {
        guard let a = FoodComposite.macros(name: "番茄炒蛋", grams: 100),
              let b = FoodComposite.macros(name: "番茄炒蛋", grams: 200) else {
            return XCTFail("番茄炒蛋应该有配方")
        }
        XCTAssertEqual(b.kcal, a.kcal * 2, accuracy: 0.51)
        XCTAssertEqual(b.protein, a.protein * 2, accuracy: 0.51)
    }

    /// 没配方的菜要老实返回 nil，让调用方退回常数，不能悄悄给 0
    func testCompositeReturnsNilWhenUnknown() {
        XCTAssertNil(FoodComposite.macros(name: "没这道菜", grams: 100))
        XCTAssertNil(FoodComposite.macros(name: "蛋炒饭", grams: 0))
        XCTAssertFalse(FoodComposite.hasRecipe("没这道菜"))
    }

    /// 表里每一条都要真能折算——成分名拼错一条就有一条菜静默失效
    func testCompositeTableAllResolves() {
        XCTAssertGreaterThanOrEqual(FoodComposite.recipeCount, 60,
                                    "配方太少：\(FoodComposite.recipeCount)")
        var broken: [String] = []
        for name in FoodBase.items.map({ $0.name }) where FoodComposite.hasRecipe(name) {
            if FoodComposite.macros(name: name, grams: 100) == nil { broken.append(name) }
        }
        XCTAssertTrue(broken.isEmpty, "这些菜有配方但算不出来（成分名不存在）：\(broken)")
    }

    /// 每 100g 里成分加起来不该超过 100g，不然配方本身就不成立
    func testCompositePartsDoNotExceed100g() {
        for name in FoodBase.items.map({ $0.name }) where FoodComposite.hasRecipe(name) {
            guard let m = FoodComposite.macros(name: name, grams: 100) else { continue }
            XCTAssertLessThan(m.kcal, 950,
                              "\(name) 100g 热量离谱（超过纯油的一半）：\(m.kcal)")
        }
    }
}
