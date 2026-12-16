import XCTest

final class FoodQuickTests: XCTestCase {
    /// 饮食页速记 chips 的 16 个名字必须在食物库里查得到，否则 chips 会静默缺项。
    func testQuickFoodNamesExistInFoodBase() {
        let names = [
            "白米饭", "鸡蛋", "鸡胸肉", "无糖豆浆", "全麦面包", "燕麦片",
            "香蕉", "苹果", "全脂牛奶", "原味酸奶", "美式咖啡（无糖）", "拿铁（全脂奶）",
            "煮玉米", "蒸红薯", "卤蛋", "西兰花"
        ]
        for name in names {
            let food = FoodBase.byName[name]
            XCTAssertNotNil(food, "\(name) 不在 FoodBase 里")
            XCTAssertGreaterThan(food?.portion ?? 0, 0, "\(name) 没有一份的克数")
            XCTAssertGreaterThan(food?.kcal ?? 0, 0, "\(name) 热量为 0")
        }
    }
}
