import SwiftUI

/// 手表端 8 套表盘主题。
///
/// 注意：第三方 App 不能直接替换系统表盘，这里做的是「App 内表盘 + 复杂功能」：
/// 抬腕打开 Persist 看到的表盘，以及同步到表盘 complication 的颜色/文案。
/// 不假装能改系统表盘，避免用户点了“应用”却什么也没发生。
struct WatchFaceStyle: Identifiable, Hashable {
    let id: String
    let name: String
    let subtitle: String
    let top: Color
    let bottom: Color
    let accent: Color
    let accent2: Color
    let symbol: String

    static let all: [WatchFaceStyle] = [
        .init(id: "mist", name: "紫雾", subtitle: "默认 · 安静一点",
              top: Color(red: 0.09, green: 0.07, blue: 0.16),
              bottom: Color(red: 0.06, green: 0.15, blue: 0.18),
              accent: Color(red: 0.62, green: 0.46, blue: 0.98),
              accent2: Color(red: 1.00, green: 0.55, blue: 0.72),
              symbol: "sparkles"),
        .init(id: "ocean", name: "海盐", subtitle: "冷色 · 专注",
              top: Color(red: 0.04, green: 0.10, blue: 0.17),
              bottom: Color(red: 0.03, green: 0.20, blue: 0.26),
              accent: Color(red: 0.35, green: 0.78, blue: 1.00),
              accent2: Color(red: 0.36, green: 0.92, blue: 0.83),
              symbol: "water.waves"),
        .init(id: "forest", name: "森林", subtitle: "低饱和 · 恢复",
              top: Color(red: 0.06, green: 0.12, blue: 0.10),
              bottom: Color(red: 0.08, green: 0.20, blue: 0.14),
              accent: Color(red: 0.36, green: 0.90, blue: 0.58),
              accent2: Color(red: 0.76, green: 0.92, blue: 0.48),
              symbol: "leaf.fill"),
        .init(id: "sunset", name: "日落", subtitle: "暖色 · 收尾",
              top: Color(red: 0.17, green: 0.08, blue: 0.09),
              bottom: Color(red: 0.28, green: 0.12, blue: 0.10),
              accent: Color(red: 1.00, green: 0.58, blue: 0.32),
              accent2: Color(red: 1.00, green: 0.78, blue: 0.36),
              symbol: "sun.horizon.fill"),
        .init(id: "sakura", name: "樱花", subtitle: "柔粉 · 轻",
              top: Color(red: 0.18, green: 0.08, blue: 0.15),
              bottom: Color(red: 0.25, green: 0.10, blue: 0.18),
              accent: Color(red: 1.00, green: 0.56, blue: 0.76),
              accent2: Color(red: 0.98, green: 0.78, blue: 0.88),
              symbol: "camera.macro"),
        .init(id: "cream", name: "奶油", subtitle: "纸感 · 阅读",
              top: Color(red: 0.14, green: 0.12, blue: 0.10),
              bottom: Color(red: 0.22, green: 0.18, blue: 0.13),
              accent: Color(red: 0.98, green: 0.82, blue: 0.52),
              accent2: Color(red: 0.94, green: 0.90, blue: 0.78),
              symbol: "book.closed.fill"),
        .init(id: "graphite", name: "石墨", subtitle: "极简 · 黑",
              top: Color(red: 0.07, green: 0.07, blue: 0.08),
              bottom: Color(red: 0.13, green: 0.13, blue: 0.15),
              accent: Color(red: 0.80, green: 0.82, blue: 0.86),
              accent2: Color(red: 0.55, green: 0.58, blue: 0.64),
              symbol: "circle.grid.cross"),
        .init(id: "aurora", name: "极光", subtitle: "高对比 · 夜",
              top: Color(red: 0.03, green: 0.04, blue: 0.10),
              bottom: Color(red: 0.02, green: 0.16, blue: 0.18),
              accent: Color(red: 0.30, green: 0.98, blue: 0.82),
              accent2: Color(red: 0.58, green: 0.42, blue: 1.00),
              symbol: "wand.and.stars")
    ]

    static func style(id: String) -> WatchFaceStyle {
        all.first(where: { $0.id == id }) ?? all[0]
    }

    var gradient: LinearGradient {
        LinearGradient(colors: [top, bottom], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}
