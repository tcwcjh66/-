import SwiftUI
import UIKit
import Combine

/// 九套界面主题：共用岩团同一套排版、卡片材质、纹理和动效，只换品牌色与背景色。
/// 营养/心率/完成这几类语义色保持固定，不然换个主题「蛋白」就从珊瑚变蓝，
/// 数据读起来会乱。主题不再接管任何页面结构。
struct TWTheme: Identifiable {
    let id: String
    let name: String
    let tagline: String
    let brandLight: UIColor
    let brandDark: UIColor
    let brand2Light: UIColor
    let brand2Dark: UIColor
    let accentLight: UIColor
    let accentDark: UIColor
    /// 第四束高光，专门给背景加一口“电”，不参与按钮和语义色
    let highlightLight: UIColor
    let highlightDark: UIColor
    let lightBG: [UIColor]
    let darkBG: [UIColor]

    var brand: Color {
        let l = brandLight, d = brandDark
        return Color(UIColor { $0.userInterfaceStyle == .dark ? d : l })
    }
    var brand2: Color {
        let l = brand2Light, d = brand2Dark
        return Color(UIColor { $0.userInterfaceStyle == .dark ? d : l })
    }
    var accent: Color {
        let l = accentLight, d = accentDark
        return Color(UIColor { $0.userInterfaceStyle == .dark ? d : l })
    }
    var highlight: Color {
        let l = highlightLight, d = highlightDark
        return Color(UIColor { $0.userInterfaceStyle == .dark ? d : l })
    }
    var swatches: [Color] {
        [Color(uiColor: brandLight), Color(uiColor: brand2Light),
         Color(uiColor: accentLight), Color(uiColor: highlightLight)]
    }

    static let all: [TWTheme] = [
        TWTheme(
            id: "rockdaily", name: "岩团", tagline: "奶油白配五色能量环",
            brandLight: ui(0.357, 0.333, 0.929), brandDark: ui(0.565, 0.545, 1.0),
            brand2Light: ui(0.902, 0.349, 0.831), brand2Dark: ui(1.0, 0.573, 0.914),
            accentLight: ui(0.208, 0.780, 0.961), accentDark: ui(0.420, 0.875, 1.0),
            highlightLight: ui(0.761, 0.918, 0.361), highlightDark: ui(0.812, 0.953, 0.451),
            lightBG: [ui(0.996, 0.984, 0.961), ui(1.0, 0.992, 0.973), ui(0.976, 0.973, 1.0)],
            darkBG: [ui(0.039, 0.035, 0.067), ui(0.071, 0.047, 0.102), ui(0.031, 0.063, 0.086)]
        ),
        TWTheme(
            id: "nightglass", name: "夜琉璃", tagline: "暗夜紫黑底，紫粉青三色玻璃",
            brandLight: ui(0.455, 0.333, 0.965), brandDark: ui(0.635, 0.520, 1.0),
            brand2Light: ui(0.925, 0.290, 0.749), brand2Dark: ui(1.0, 0.478, 0.831),
            accentLight: ui(0.263, 0.855, 0.816), accentDark: ui(0.400, 0.949, 0.902),
            highlightLight: ui(0.553, 0.761, 1.0), highlightDark: ui(0.647, 0.855, 1.0),
            lightBG: [ui(0.953, 0.941, 1.0), ui(1.0, 0.933, 0.980), ui(0.906, 0.988, 0.980)],
            darkBG: [ui(0.020, 0.016, 0.055), ui(0.055, 0.027, 0.094), ui(0.012, 0.055, 0.078)]
        ),
        TWTheme(
            id: "mist", name: "紫雾", tagline: "紫粉里透一点薄荷",
            brandLight: ui(0.520, 0.302, 0.965), brandDark: ui(0.722, 0.580, 1.0),
            brand2Light: ui(0.780, 0.302, 0.929), brand2Dark: ui(0.902, 0.553, 1.0),
            accentLight: ui(0.980, 0.420, 0.663), accentDark: ui(1.0, 0.620, 0.804),
            highlightLight: ui(0.361, 0.910, 0.839), highlightDark: ui(0.455, 1.0, 0.918),
            lightBG: [ui(0.953, 0.929, 1.0), ui(1.0, 0.941, 0.973), ui(0.914, 1.0, 0.976)],
            darkBG: [ui(0.043, 0.027, 0.078), ui(0.082, 0.039, 0.110), ui(0.027, 0.078, 0.071)]
        ),
        TWTheme(
            id: "ocean", name: "海盐", tagline: "钴蓝撞泳池青",
            brandLight: ui(0.114, 0.310, 0.851), brandDark: ui(0.420, 0.647, 1.0),
            brand2Light: ui(0.024, 0.714, 0.831), brand2Dark: ui(0.353, 0.871, 0.949),
            accentLight: ui(0.133, 0.831, 0.933), accentDark: ui(0.553, 0.949, 1.0),
            highlightLight: ui(0.655, 0.953, 0.816), highlightDark: ui(0.702, 1.0, 0.878),
            lightBG: [ui(0.918, 0.953, 1.0), ui(0.902, 0.984, 1.0), ui(0.902, 1.0, 0.965)],
            darkBG: [ui(0.024, 0.063, 0.122), ui(0.016, 0.102, 0.133), ui(0.016, 0.078, 0.094)]
        ),
        TWTheme(
            id: "sunset", name: "日落", tagline: "橘红卷着蜜桃金",
            brandLight: ui(0.941, 0.306, 0.141), brandDark: ui(1.0, 0.580, 0.380),
            brand2Light: ui(0.961, 0.620, 0.039), brand2Dark: ui(1.0, 0.780, 0.361),
            accentLight: ui(0.984, 0.302, 0.427), accentDark: ui(1.0, 0.553, 0.651),
            highlightLight: ui(0.992, 0.902, 0.541), highlightDark: ui(1.0, 0.925, 0.600),
            lightBG: [ui(1.0, 0.945, 0.902), ui(1.0, 0.957, 0.851), ui(1.0, 0.914, 0.894)],
            darkBG: [ui(0.110, 0.039, 0.027), ui(0.122, 0.071, 0.016), ui(0.094, 0.039, 0.055)]
        ),
        TWTheme(
            id: "forest", name: "森林", tagline: "苔绿点亮青柠",
            brandLight: ui(0.059, 0.624, 0.369), brandDark: ui(0.361, 0.863, 0.580),
            brand2Light: ui(0.396, 0.639, 0.051), brand2Dark: ui(0.722, 0.918, 0.361),
            accentLight: ui(0.176, 0.831, 0.749), accentDark: ui(0.451, 0.949, 0.871),
            highlightLight: ui(0.851, 0.976, 0.616), highlightDark: ui(0.902, 1.0, 0.659),
            lightBG: [ui(0.910, 0.984, 0.937), ui(0.941, 0.984, 0.875), ui(0.902, 1.0, 0.980)],
            darkBG: [ui(0.016, 0.078, 0.051), ui(0.043, 0.086, 0.016), ui(0.016, 0.086, 0.078)]
        ),
        TWTheme(
            id: "sakura", name: "樱花", tagline: "樱花粉撞蜜桃橙",
            brandLight: ui(0.910, 0.263, 0.576), brandDark: ui(1.0, 0.553, 0.722),
            brand2Light: ui(0.957, 0.451, 0.722), brand2Dark: ui(1.0, 0.678, 0.820),
            accentLight: ui(0.992, 0.729, 0.451), accentDark: ui(1.0, 0.780, 0.553),
            highlightLight: ui(0.992, 0.902, 0.541), highlightDark: ui(1.0, 0.925, 0.659),
            lightBG: [ui(1.0, 0.941, 0.969), ui(1.0, 0.918, 0.945), ui(1.0, 0.957, 0.910)],
            darkBG: [ui(0.102, 0.031, 0.071), ui(0.118, 0.039, 0.086), ui(0.102, 0.051, 0.031)]
        ),
        TWTheme(
            id: "graphite", name: "石墨", tagline: "冷银底，电光蓝紫",
            brandLight: ui(0.357, 0.357, 0.965), brandDark: ui(0.553, 0.553, 1.0),
            brand2Light: ui(0.024, 0.714, 0.831), brand2Dark: ui(0.353, 0.878, 0.949),
            accentLight: ui(0.753, 0.149, 0.831), accentDark: ui(0.878, 0.420, 0.976),
            highlightLight: ui(0.647, 0.953, 0.988), highlightDark: ui(0.651, 0.976, 1.0),
            lightBG: [ui(0.933, 0.949, 1.0), ui(0.906, 0.980, 1.0), ui(0.965, 0.925, 1.0)],
            darkBG: [ui(0.031, 0.039, 0.086), ui(0.031, 0.078, 0.125), ui(0.071, 0.039, 0.110)]
        ),
        TWTheme(
            id: "cream", name: "奶油", tagline: "焦糖配奶油金",
            brandLight: ui(0.706, 0.325, 0.035), brandDark: ui(0.949, 0.722, 0.451),
            brand2Light: ui(0.851, 0.467, 0.024), brand2Dark: ui(1.0, 0.831, 0.502),
            accentLight: ui(0.961, 0.620, 0.039), accentDark: ui(1.0, 0.878, 0.502),
            highlightLight: ui(0.992, 0.902, 0.541), highlightDark: ui(1.0, 0.941, 0.682),
            lightBG: [ui(1.0, 0.969, 0.902), ui(1.0, 0.945, 0.839), ui(1.0, 0.980, 0.910)],
            darkBG: [ui(0.102, 0.071, 0.024), ui(0.110, 0.082, 0.031), ui(0.086, 0.071, 0.024)]
        )
    ]
    static func find(_ id: String) -> TWTheme {
        all.first(where: { $0.id == id }) ?? all[0]
    }
}

private func ui(_ r: Double, _ g: Double, _ b: Double) -> UIColor {
    UIColor(red: r, green: g, blue: b, alpha: 1)
}

final class TWThemeManager: ObservableObject {
    static let shared = TWThemeManager()
    private static let key = "tw.theme.id"
    /// 3.84 之前默认是 mist；老用户升级后只迁一次，之后仍可手动选回紫雾
    private static let rockMigrationKey = "tw.theme.rockdaily.migrated.v1"

    @Published private(set) var current: TWTheme
    /// 由根视图持续写入的纵向滚动位置；换主题重建页面前暂存，重建后恢复
    var scrollOffset: CGFloat = 0
    /// apply 前捕获的位置，等新页面装好后由 RootView 消费
    private(set) var pendingRestore: CGFloat?

    private init() {
        // 截图/验收启动参数必须在第一帧之前生效；否则会先渲染旧主题、再走一次
        // apply + 滚动恢复，ScrollView 被重建后容易把内容顶到状态栏下面。
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-twTheme"), args.count > i + 1 {
            current = TWTheme.find(args[i + 1])
            return
        }
        let d = UserDefaults.standard
        let saved = d.string(forKey: Self.key) ?? "rockdaily"
        if saved == "mist", !d.bool(forKey: Self.rockMigrationKey) {
            current = TWTheme.find("rockdaily")
            d.set("rockdaily", forKey: Self.key)
            d.set(true, forKey: Self.rockMigrationKey)
        } else {
            current = TWTheme.find(saved)
        }
    }

    func apply(_ id: String) {
        let theme = TWTheme.find(id)
        guard theme.id != current.id else { return }
        pendingRestore = scrollOffset
        let anim: Animation = UIAccessibility.isReduceMotionEnabled
            ? .linear(duration: 0.18)
            : .easeInOut(duration: 0.28)
        withAnimation(anim) {
            current = theme
        }
        UserDefaults.standard.set(theme.id, forKey: Self.key)
        // 用户手动选过主题，就不再让 3.84 的默认迁移覆盖他的选择
        UserDefaults.standard.set(true, forKey: Self.rockMigrationKey)
    }

    /// RootView 取走捕获值，避免下一次无关刷新又恢复旧位置
    func consumePendingRestore() -> CGFloat? {
        defer { pendingRestore = nil }
        return pendingRestore
    }
}
