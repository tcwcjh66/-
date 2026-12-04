import Foundation

// 动作图示：free-exercise-db（Public Domain / Unlicense），
// 已统一做方形裁切与深紫/粉白双色调处理；起始帧 + 发力帧用于自动演示。

struct MoveMedia: Hashable {
    let startAsset: String
    let endAsset: String
    let primary: [String]
    let secondary: [String]
    /// 公开库里没有完全对应素材，当前是近似示意；UI 会标出来。
    var approximate: Bool = false
    /// 复用同一张图时仍给每条动作一个稳定 ID，避免收藏/PR 串档。
    var codeOverride: String? = nil

    var code: String { codeOverride ?? String(startAsset.prefix(5)) }
}

enum MoveMediaLibrary {
    static let base: [String: MoveMedia] = [
        "杠铃平板卧推": MoveMedia(startAsset: "mv_01_0", endAsset: "mv_01_1", primary: ["胸大肌"], secondary: ["三角肌", "肱三头肌"]),
        "上斜杠铃卧推": MoveMedia(startAsset: "mv_02_0", endAsset: "mv_02_1", primary: ["胸大肌"], secondary: ["三角肌", "肱三头肌"]),
        "哑铃上斜卧推": MoveMedia(startAsset: "mv_03_0", endAsset: "mv_03_1", primary: ["胸大肌"], secondary: ["三角肌", "肱三头肌"]),
        "下斜卧推": MoveMedia(startAsset: "mv_04_0", endAsset: "mv_04_1", primary: ["胸大肌"], secondary: ["三角肌", "肱三头肌"]),
        "哑铃平板飞鸟": MoveMedia(startAsset: "mv_05_0", endAsset: "mv_05_1", primary: ["胸大肌"], secondary: []),
        "绳索夹胸": MoveMedia(startAsset: "mv_06_0", endAsset: "mv_06_1", primary: ["胸大肌"], secondary: ["三角肌"]),
        "器械推胸": MoveMedia(startAsset: "mv_07_0", endAsset: "mv_07_1", primary: ["胸大肌"], secondary: ["三角肌", "肱三头肌"]),
        "俯卧撑": MoveMedia(startAsset: "mv_08_0", endAsset: "mv_08_1", primary: ["胸大肌"], secondary: ["三角肌", "肱三头肌"]),
        "双杠臂屈伸": MoveMedia(startAsset: "mv_09_0", endAsset: "mv_09_1", primary: ["胸大肌"], secondary: ["三角肌", "肱三头肌"]),
        "窄距卧推": MoveMedia(startAsset: "mv_10_0", endAsset: "mv_10_1", primary: ["肱三头肌"], secondary: ["胸大肌", "三角肌"]),
        "哑铃仰卧上拉": MoveMedia(startAsset: "mv_11_0", endAsset: "mv_11_1", primary: ["胸大肌"], secondary: ["背阔肌", "三角肌", "肱三头肌"]),
        "地板卧推": MoveMedia(startAsset: "mv_12_0", endAsset: "mv_12_1", primary: ["肱三头肌"], secondary: ["胸大肌", "三角肌"]),
        "弹力带夹胸": MoveMedia(startAsset: "mv_13_0", endAsset: "mv_13_1", primary: ["胸大肌"], secondary: ["三角肌", "肱三头肌"]),
        "硬拉": MoveMedia(startAsset: "mv_14_0", endAsset: "mv_14_1", primary: ["竖脊肌"], secondary: ["小腿", "前臂", "臀大肌", "腘绳肌", "背阔肌", "中背", "股四头肌", "斜方肌"]),
        "罗马尼亚硬拉": MoveMedia(startAsset: "mv_15_0", endAsset: "mv_15_1", primary: ["腘绳肌"], secondary: ["小腿", "臀大肌", "竖脊肌"]),
        "引体向上": MoveMedia(startAsset: "mv_16_0", endAsset: "mv_16_1", primary: ["背阔肌"], secondary: ["肱二头肌", "中背"]),
        "宽握引体": MoveMedia(startAsset: "mv_17_0", endAsset: "mv_17_1", primary: ["背阔肌"], secondary: ["肱二头肌", "中背", "三角肌"]),
        "高位下拉": MoveMedia(startAsset: "mv_18_0", endAsset: "mv_18_1", primary: ["背阔肌"], secondary: ["肱二头肌", "中背", "三角肌"]),
        "杠铃划船": MoveMedia(startAsset: "mv_19_0", endAsset: "mv_19_1", primary: ["中背"], secondary: ["肱二头肌", "背阔肌", "三角肌"]),
        "单臂哑铃划船": MoveMedia(startAsset: "mv_20_0", endAsset: "mv_20_1", primary: ["中背"], secondary: ["肱二头肌", "背阔肌", "三角肌"]),
        "T 杠划船": MoveMedia(startAsset: "mv_21_0", endAsset: "mv_21_1", primary: ["中背"], secondary: ["肱二头肌", "背阔肌"]),
        "坐姿绳索划船": MoveMedia(startAsset: "mv_22_0", endAsset: "mv_22_1", primary: ["中背"], secondary: ["肱二头肌", "背阔肌", "三角肌"]),
        "直臂下压": MoveMedia(startAsset: "mv_23_0", endAsset: "mv_23_1", primary: ["背阔肌"], secondary: []),
        "面拉": MoveMedia(startAsset: "mv_24_0", endAsset: "mv_24_1", primary: ["三角肌"], secondary: ["中背"]),
        "山羊挺身": MoveMedia(startAsset: "mv_25_0", endAsset: "mv_25_1", primary: ["竖脊肌"], secondary: ["臀大肌", "腘绳肌"]),
        "杠铃耸肩": MoveMedia(startAsset: "mv_26_0", endAsset: "mv_26_1", primary: ["斜方肌"], secondary: []),
        "反向飞鸟": MoveMedia(startAsset: "mv_27_0", endAsset: "mv_27_1", primary: ["三角肌"], secondary: []),
        "杠铃深蹲": MoveMedia(startAsset: "mv_28_0", endAsset: "mv_28_1", primary: ["股四头肌"], secondary: ["小腿", "臀大肌", "腘绳肌", "竖脊肌"]),
        "高脚杯深蹲": MoveMedia(startAsset: "mv_29_0", endAsset: "mv_29_1", primary: ["股四头肌"], secondary: ["小腿", "臀大肌", "腘绳肌", "三角肌"]),
        "保加利亚分腿蹲": MoveMedia(startAsset: "mv_30_0", endAsset: "mv_30_1", primary: ["股四头肌"], secondary: ["臀大肌", "腘绳肌"], approximate: true),
        "腿举": MoveMedia(startAsset: "mv_31_0", endAsset: "mv_31_1", primary: ["股四头肌"], secondary: ["小腿", "臀大肌", "腘绳肌"]),
        "腿屈伸": MoveMedia(startAsset: "mv_32_0", endAsset: "mv_32_1", primary: ["股四头肌"], secondary: []),
        "腿弯举": MoveMedia(startAsset: "mv_33_0", endAsset: "mv_33_1", primary: ["腘绳肌"], secondary: []),
        "站姿提踵": MoveMedia(startAsset: "mv_34_0", endAsset: "mv_34_1", primary: ["小腿"], secondary: []),
        "坐姿提踵": MoveMedia(startAsset: "mv_35_0", endAsset: "mv_35_1", primary: ["小腿"], secondary: []),
        "臀桥": MoveMedia(startAsset: "mv_36_0", endAsset: "mv_36_1", primary: ["臀大肌"], secondary: ["腘绳肌"]),
        "杠铃臀推": MoveMedia(startAsset: "mv_37_0", endAsset: "mv_37_1", primary: ["臀大肌"], secondary: ["小腿", "腘绳肌"]),
        "箭步蹲": MoveMedia(startAsset: "mv_38_0", endAsset: "mv_38_1", primary: ["股四头肌"], secondary: ["小腿", "臀大肌", "腘绳肌"]),
        "登台阶": MoveMedia(startAsset: "mv_39_0", endAsset: "mv_39_1", primary: ["臀大肌"], secondary: ["腘绳肌", "股四头肌"]),
        "相扑硬拉": MoveMedia(startAsset: "mv_40_0", endAsset: "mv_40_1", primary: ["腘绳肌"], secondary: ["内收肌", "前臂", "臀大肌", "竖脊肌", "中背", "股四头肌", "斜方肌"]),
        "髋外展": MoveMedia(startAsset: "mv_41_0", endAsset: "mv_41_1", primary: ["臀中肌"], secondary: ["臀大肌"]),
        "靠墙静蹲": MoveMedia(startAsset: "mv_42_0", endAsset: "mv_42_1", primary: ["股四头肌"], secondary: ["臀大肌", "腘绳肌"], approximate: true),
        "哑铃肩上推举": MoveMedia(startAsset: "mv_43_0", endAsset: "mv_43_1", primary: ["三角肌"], secondary: ["肱三头肌"]),
        "杠铃推举": MoveMedia(startAsset: "mv_44_0", endAsset: "mv_44_1", primary: ["三角肌"], secondary: ["肱三头肌"]),
        "侧平举": MoveMedia(startAsset: "mv_45_0", endAsset: "mv_45_1", primary: ["三角肌"], secondary: []),
        "绳索侧平举": MoveMedia(startAsset: "mv_46_0", endAsset: "mv_46_1", primary: ["三角肌"], secondary: ["中背", "斜方肌"]),
        "前平举": MoveMedia(startAsset: "mv_47_0", endAsset: "mv_47_1", primary: ["三角肌"], secondary: []),
        "俯身反向飞鸟": MoveMedia(startAsset: "mv_48_0", endAsset: "mv_48_1", primary: ["三角肌"], secondary: []),
        "阿诺德推举": MoveMedia(startAsset: "mv_49_0", endAsset: "mv_49_1", primary: ["三角肌"], secondary: ["肱三头肌"]),
        "器械肩推": MoveMedia(startAsset: "mv_50_0", endAsset: "mv_50_1", primary: ["三角肌"], secondary: ["肱三头肌"]),
        "直立划船": MoveMedia(startAsset: "mv_51_0", endAsset: "mv_51_1", primary: ["三角肌"], secondary: ["斜方肌"]),
        "Y 字举": MoveMedia(startAsset: "mv_52_0", endAsset: "mv_52_1", primary: ["三角肌"], secondary: [], approximate: true),
        "倒立撑": MoveMedia(startAsset: "mv_53_0", endAsset: "mv_53_1", primary: ["三角肌"], secondary: ["肱三头肌"]),
        "哑铃耸肩": MoveMedia(startAsset: "mv_54_0", endAsset: "mv_54_1", primary: ["斜方肌"], secondary: []),
        "哑铃二头弯举": MoveMedia(startAsset: "mv_55_0", endAsset: "mv_55_1", primary: ["肱二头肌"], secondary: ["前臂"]),
        "杠铃弯举": MoveMedia(startAsset: "mv_56_0", endAsset: "mv_56_1", primary: ["肱二头肌"], secondary: ["前臂"]),
        "锤式弯举": MoveMedia(startAsset: "mv_57_0", endAsset: "mv_57_1", primary: ["肱二头肌"], secondary: []),
        "牧师椅弯举": MoveMedia(startAsset: "mv_58_0", endAsset: "mv_58_1", primary: ["肱二头肌"], secondary: []),
        "集中弯举": MoveMedia(startAsset: "mv_59_0", endAsset: "mv_59_1", primary: ["肱二头肌"], secondary: ["前臂"]),
        "斜托弯举": MoveMedia(startAsset: "mv_60_0", endAsset: "mv_60_1", primary: ["肱二头肌"], secondary: []),
        "绳索下压": MoveMedia(startAsset: "mv_61_0", endAsset: "mv_61_1", primary: ["肱三头肌"], secondary: []),
        "仰卧臂屈伸": MoveMedia(startAsset: "mv_62_0", endAsset: "mv_62_1", primary: ["肱三头肌"], secondary: ["前臂"]),
        "过顶臂屈伸": MoveMedia(startAsset: "mv_63_0", endAsset: "mv_63_1", primary: ["肱三头肌"], secondary: []),
        "窄距俯卧撑": MoveMedia(startAsset: "mv_64_0", endAsset: "mv_64_1", primary: ["肱三头肌"], secondary: ["胸大肌", "三角肌"]),
        "腕弯举": MoveMedia(startAsset: "mv_65_0", endAsset: "mv_65_1", primary: ["前臂"], secondary: []),
        "反握弯举": MoveMedia(startAsset: "mv_66_0", endAsset: "mv_66_1", primary: ["肱二头肌"], secondary: ["前臂"]),
        "平板支撑": MoveMedia(startAsset: "mv_67_0", endAsset: "mv_67_1", primary: ["腹直肌"], secondary: []),
        "侧平板": MoveMedia(startAsset: "mv_68_0", endAsset: "mv_68_1", primary: ["腹直肌"], secondary: ["三角肌"]),
        "卷腹": MoveMedia(startAsset: "mv_69_0", endAsset: "mv_69_1", primary: ["腹直肌"], secondary: []),
        "悬垂举腿": MoveMedia(startAsset: "mv_70_0", endAsset: "mv_70_1", primary: ["腹直肌"], secondary: []),
        "仰卧举腿": MoveMedia(startAsset: "mv_71_0", endAsset: "mv_71_1", primary: ["腹直肌"], secondary: []),
        "死虫": MoveMedia(startAsset: "mv_72_0", endAsset: "mv_72_1", primary: ["腹直肌"], secondary: []),
        "鸟狗": MoveMedia(startAsset: "mv_73_0", endAsset: "mv_73_1", primary: ["竖脊肌"], secondary: ["臀大肌", "腘绳肌"], approximate: true),
        "健腹轮": MoveMedia(startAsset: "mv_74_0", endAsset: "mv_74_1", primary: ["腹直肌"], secondary: ["三角肌"]),
        "俄罗斯转体": MoveMedia(startAsset: "mv_75_0", endAsset: "mv_75_1", primary: ["腹直肌"], secondary: ["竖脊肌"]),
        "登山跑": MoveMedia(startAsset: "mv_76_0", endAsset: "mv_76_1", primary: ["股四头肌"], secondary: ["胸大肌", "腘绳肌", "三角肌"]),
        "Pallof 推": MoveMedia(startAsset: "mv_77_0", endAsset: "mv_77_1", primary: ["腹直肌"], secondary: ["胸大肌", "三角肌", "肱三头肌"]),
        "负重体前屈": MoveMedia(startAsset: "mv_78_0", endAsset: "mv_78_1", primary: ["腘绳肌"], secondary: ["腹直肌", "臀大肌", "竖脊肌"]),
        "空中蹬自行车": MoveMedia(startAsset: "mv_79_0", endAsset: "mv_79_1", primary: ["腹直肌"], secondary: []),
        "反向卷腹": MoveMedia(startAsset: "mv_80_0", endAsset: "mv_80_1", primary: ["腹直肌"], secondary: []),
        "V 字两头起": MoveMedia(startAsset: "mv_81_0", endAsset: "mv_81_1", primary: ["腹直肌"], secondary: []),
        "仰卧起坐": MoveMedia(startAsset: "mv_82_0", endAsset: "mv_82_1", primary: ["腹直肌"], secondary: []),
        "触踝卷腹": MoveMedia(startAsset: "mv_83_0", endAsset: "mv_83_1", primary: ["腹直肌"], secondary: []),
        "剪刀腿": MoveMedia(startAsset: "mv_84_0", endAsset: "mv_84_1", primary: ["腹直肌"], secondary: []),
        "悬垂抬膝": MoveMedia(startAsset: "mv_85_0", endAsset: "mv_85_1", primary: ["腹直肌"], secondary: []),
        "绳索跪姿卷腹": MoveMedia(startAsset: "mv_86_0", endAsset: "mv_86_1", primary: ["腹直肌"], secondary: []),
        "负重侧屈": MoveMedia(startAsset: "mv_87_0", endAsset: "mv_87_1", primary: ["腹直肌"], secondary: []),
        "龙旗": MoveMedia(startAsset: "mv_88_0", endAsset: "mv_88_1", primary: ["腹直肌"], secondary: [], approximate: true),
    ]

    static let all: [String: MoveMedia] = base.merging(extraMoveMedia) { _, new in new }

    static func media(for name: String) -> MoveMedia? { all[name] }
    static func hasMedia(_ name: String) -> Bool { all[name] != nil }
    static func code(for name: String) -> String? { all[name]?.code }
    static func name(forCode code: String) -> String? {
        all.first(where: { $0.value.code == code })?.key
    }
}
