import SwiftUI
import UIKit
import Combine

/// 七套界面主题：只换品牌色和背景光晕，营养/心率/完成这几类语义色保持固定，
/// 不然换个主题「蛋白」就从珊瑚变蓝，数据读起来会乱。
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
    var swatches: [Color] {
        [Color(uiColor: brandLight), Color(uiColor: brand2Light), Color(uiColor: accentLight)]
    }

    static let all: [TWTheme] = [
        TWTheme(
            id: "mist", name: "紫雾", tagline: "原来的紫粉奶油",
            brandLight: ui(0.545, 0.361, 0.965), brandDark: ui(0.706, 0.588, 0.996),
            brand2Light: ui(0.655, 0.545, 0.980), brand2Dark: ui(0.800, 0.706, 1.0),
            accentLight: ui(0.957, 0.447, 0.714), accentDark: ui(0.976, 0.560, 0.808),
            lightBG: [ui(0.957, 0.945, 0.984), ui(0.984, 0.945, 0.965), ui(0.933, 0.976, 0.957)],
            darkBG: [ui(0.070, 0.063, 0.098), ui(0.086, 0.071, 0.114), ui(0.055, 0.075, 0.086)]
        ),
        TWTheme(
            id: "ocean", name: "海盐", tagline: "蓝青，像清晨泳池",
            brandLight: ui(0.145, 0.416, 0.929), brandDark: ui(0.400, 0.647, 1.0),
            brand2Light: ui(0.188, 0.702, 0.851), brand2Dark: ui(0.435, 0.851, 0.945),
            accentLight: ui(0.286, 0.851, 0.894), accentDark: ui(0.522, 0.941, 0.965),
            lightBG: [ui(0.933, 0.965, 1.0), ui(0.910, 0.980, 0.984), ui(0.929, 0.976, 0.957)],
            darkBG: [ui(0.043, 0.078, 0.125), ui(0.039, 0.102, 0.125), ui(0.031, 0.086, 0.102)]
        ),
        TWTheme(
            id: "sunset", name: "日落", tagline: "橙橘，训练完的傍晚",
            brandLight: ui(0.945, 0.361, 0.227), brandDark: ui(1.0, 0.565, 0.420),
            brand2Light: ui(0.976, 0.616, 0.180), brand2Dark: ui(1.0, 0.753, 0.384),
            accentLight: ui(0.945, 0.310, 0.529), accentDark: ui(0.984, 0.510, 0.647),
            lightBG: [ui(1.0, 0.949, 0.918), ui(1.0, 0.941, 0.894), ui(1.0, 0.969, 0.910)],
            darkBG: [ui(0.118, 0.071, 0.063), ui(0.133, 0.090, 0.051), ui(0.102, 0.071, 0.047)]
        ),
        TWTheme(
            id: "forest", name: "森林", tagline: "苔绿，安静但有力",
            brandLight: ui(0.114, 0.502, 0.337), brandDark: ui(0.361, 0.796, 0.553),
            brand2Light: ui(0.353, 0.671, 0.337), brand2Dark: ui(0.573, 0.855, 0.529),
            accentLight: ui(0.671, 0.839, 0.325), accentDark: ui(0.784, 0.914, 0.471),
            lightBG: [ui(0.937, 0.973, 0.949), ui(0.918, 0.969, 0.933), ui(0.961, 0.980, 0.914)],
            darkBG: [ui(0.047, 0.090, 0.071), ui(0.055, 0.102, 0.075), ui(0.063, 0.098, 0.047)]
        ),
        TWTheme(
            id: "sakura", name: "樱花", tagline: "粉白，轻一点",
            brandLight: ui(0.855, 0.267, 0.502), brandDark: ui(0.984, 0.518, 0.667),
            brand2Light: ui(0.655, 0.384, 0.671), brand2Dark: ui(0.831, 0.612, 0.847),
            accentLight: ui(0.984, 0.718, 0.776), accentDark: ui(1.0, 0.804, 0.847),
            lightBG: [ui(1.0, 0.949, 0.969), ui(0.992, 0.941, 0.980), ui(1.0, 0.961, 0.949)],
            darkBG: [ui(0.114, 0.063, 0.086), ui(0.102, 0.063, 0.102), ui(0.110, 0.071, 0.071)]
        ),
        TWTheme(
            id: "graphite", name: "石墨", tagline: "灰阶，最克制",
            brandLight: ui(0.251, 0.290, 0.341), brandDark: ui(0.706, 0.741, 0.792),
            brand2Light: ui(0.376, 0.420, 0.471), brand2Dark: ui(0.812, 0.839, 0.878),
            accentLight: ui(0.522, 0.573, 0.635), accentDark: ui(0.639, 0.690, 0.749),
            lightBG: [ui(0.949, 0.957, 0.969), ui(0.933, 0.945, 0.957), ui(0.961, 0.965, 0.973)],
            darkBG: [ui(0.059, 0.071, 0.086), ui(0.071, 0.086, 0.106), ui(0.051, 0.067, 0.078)]
        ),
        TWTheme(
            id: "cream", name: "奶油", tagline: "暖棕，像旧皮质护腕",
            brandLight: ui(0.635, 0.435, 0.235), brandDark: ui(0.878, 0.706, 0.475),
            brand2Light: ui(0.788, 0.576, 0.353), brand2Dark: ui(0.941, 0.784, 0.584),
            accentLight: ui(0.929, 0.737, 0.263), accentDark: ui(0.965, 0.835, 0.439),
            lightBG: [ui(0.984, 0.957, 0.918), ui(0.980, 0.941, 0.894), ui(0.969, 0.969, 0.937)],
            darkBG: [ui(0.102, 0.078, 0.063), ui(0.110, 0.090, 0.067), ui(0.082, 0.078, 0.063)]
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

    @Published private(set) var current: TWTheme
    /// 由根视图持续写入的纵向滚动位置；换主题重建页面前暂存，重建后恢复
    var scrollOffset: CGFloat = 0
    /// apply 前捕获的位置，等新页面装好后由 RootView 消费
    private(set) var pendingRestore: CGFloat?

    private init() {
        let saved = UserDefaults.standard.string(forKey: Self.key) ?? "mist"
        current = TWTheme.find(saved)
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
    }

    /// RootView 取走捕获值，避免下一次无关刷新又恢复旧位置
    func consumePendingRestore() -> CGFloat? {
        defer { pendingRestore = nil }
        return pendingRestore
    }
}
