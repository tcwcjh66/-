import SwiftUI

/// 手表端 9 套表盘主题。
///
/// 注意：第三方 App 不能直接替换系统表盘，这里做的是「App 内表盘 + 复杂功能」：
/// 抬腕打开 Persist 看到的表盘，以及同步到表盘 complication 的颜色/文案。
/// 不假装能改系统表盘，避免用户点了“应用”却什么也没发生。
struct WatchFaceStyle: Identifiable {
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
        .init(id: "nightglass", name: "夜琉璃", subtitle: "暗夜 · 紫青玻璃",
              top: Color(red: 0.020, green: 0.016, blue: 0.055),
              bottom: Color(red: 0.012, green: 0.055, blue: 0.078),
              accent: Color(red: 0.635, green: 0.520, blue: 1.00),
              accent2: Color(red: 0.400, green: 0.949, blue: 0.902),
              symbol: "moon.stars.fill"),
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

/// App 内的动态表盘背景。不是系统表盘替换，只是让抬腕看到的 Persist 表盘真的会动。
/// 9 套主题各有自己的粒子/光带语言，30fps 渲染，静止时 TimelineView 会降频。
struct WatchFaceLiveBackground: View {
    let style: WatchFaceStyle
    var speed: Double = 1

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate * speed
            ZStack {
                style.gradient
                Canvas { ctx, size in
                    draw(ctx: &ctx, size: size, t: t)
                }
            }
        }
        .allowsHitTesting(false)
    }

    private func draw(ctx: inout GraphicsContext, size: CGSize, t: Double) {
        let w = size.width
        let h = size.height
        let tt = CGFloat(t)

        // 两团缓慢游动的柔光，所有主题共用
        ctx.addFilter(.blur(radius: max(18, w * 0.16)))
        let b1 = CGPoint(x: w * (0.28 + 0.12 * sn(t * 0.22)),
                         y: h * (0.30 + 0.08 * cs(t * 0.18)))
        ctx.fill(Path(ellipseIn: CGRect(x: b1.x - w * 0.18, y: b1.y - w * 0.18,
                                        width: w * 0.36, height: w * 0.36)),
                 with: .color(style.accent.opacity(0.18)))
        let b2 = CGPoint(x: w * (0.72 + 0.10 * cs(t * 0.16)),
                         y: h * (0.68 + 0.07 * sn(t * 0.21)))
        ctx.fill(Path(ellipseIn: CGRect(x: b2.x - w * 0.16, y: b2.y - w * 0.16,
                                        width: w * 0.32, height: w * 0.32)),
                 with: .color(style.accent2.opacity(0.13)))

        switch style.id {
        case "ocean":
            for i in 0..<18 {
                let seed = CGFloat(i) * 0.618
                let x = w * (0.08 + 0.84 * fract(seed + 0.07 * sn(t * 0.20 + Double(i))))
                let progress = fract(CGFloat(tt) * 0.035 + seed)
                let y = h * (1.05 - progress * 1.1)
                let r = 1.2 + 3.2 * fract(seed * 3.1)
                let rect = CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)
                ctx.stroke(Path(ellipseIn: rect), with: .color(style.accent.opacity(0.24)), lineWidth: 0.7)
            }
        case "sakura":
            for i in 0..<14 {
                let seed = CGFloat(i) * 0.517
                let x = w * fract(seed + 0.035 * sn(t * 0.5 + Double(i) * 1.7))
                let y = h * fract(seed * 0.8 + CGFloat(tt) * 0.018)
                let s = 2.0 + 3.6 * fract(seed * 2.3)
                var p = Path()
                p.addEllipse(in: CGRect(x: x, y: y, width: s * 1.6, height: s))
                ctx.fill(p, with: .color(style.accent.opacity(0.32)))
            }
        case "forest":
            for i in 0..<16 {
                let seed = CGFloat(i) * 0.731
                let x = w * fract(seed + 0.06 * sn(t * 0.28 + Double(i)))
                let y = h * fract(seed * 1.3 + CGFloat(tt) * 0.012)
                let r = 1.0 + 2.2 * fract(seed * 4.7)
                let alpha = 0.20 + 0.25 * (0.5 + 0.5 * sn(t * 0.8 + Double(i)))
                ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                         with: .color(style.accent.opacity(Double(alpha))))
            }
        case "sunset":
            for i in 0..<20 {
                let seed = CGFloat(i) * 0.433
                let x = w * fract(seed + 0.02 * sn(t * 0.17 + Double(i)))
                let y = h * fract(seed * 0.6 + CGFloat(tt) * 0.008)
                let r = 0.8 + 1.6 * fract(seed * 3.9)
                ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r, height: r)),
                         with: .color(style.accent2.opacity(0.30)))
            }
        case "cream":
            for i in 0..<24 {
                let seed = CGFloat(i) * 0.377
                let y = h * fract(seed + CGFloat(tt) * 0.003)
                let x = w * fract(seed * 2.7)
                var p = Path()
                p.move(to: CGPoint(x: x, y: y))
                p.addLine(to: CGPoint(x: x + w * (0.06 + 0.10 * fract(seed)), y: y + 0.4))
                ctx.stroke(p, with: .color(style.accent2.opacity(0.10)), lineWidth: 0.6)
            }
        case "graphite":
            let step = max(18, w / 9)
            var grid = Path()
            var x: CGFloat = 0
            while x < w { grid.move(to: CGPoint(x: x, y: 0)); grid.addLine(to: CGPoint(x: x, y: h)); x += step }
            var y: CGFloat = 0
            while y < h { grid.move(to: CGPoint(x: 0, y: y)); grid.addLine(to: CGPoint(x: w, y: y)); y += step }
            ctx.stroke(grid, with: .color(style.accent.opacity(0.055)), lineWidth: 0.5)
            let scanY = h * fract(CGFloat(tt) * 0.045)
            var scan = Path()
            scan.move(to: CGPoint(x: 0, y: scanY))
            scan.addLine(to: CGPoint(x: w, y: scanY))
            ctx.stroke(scan, with: .color(style.accent.opacity(0.18)), lineWidth: 1)
        case "nightglass":
            // 夜琉璃：三条倾斜的紫青玻璃带，慢速横向漂移。
            for band in 0..<3 {
                let y0 = h * (0.18 + CGFloat(band) * 0.22)
                let shift = w * 0.08 * sn(t * 0.08 + Double(band))
                var p = Path()
                p.move(to: CGPoint(x: -w * 0.2 + shift, y: y0))
                p.addCurve(
                    to: CGPoint(x: w * 1.2 + shift, y: y0 + h * 0.16),
                    control1: CGPoint(x: w * 0.32 + shift, y: y0 - h * 0.12),
                    control2: CGPoint(x: w * 0.68 + shift, y: y0 + h * 0.28)
                )
                let color = band == 1 ? style.accent2 : style.accent
                ctx.stroke(p, with: .color(color.opacity(0.16)),
                           style: StrokeStyle(lineWidth: max(5, w * 0.045), lineCap: .round))
            }
        case "aurora":
            for band in 0..<3 {
                var p = Path()
                let baseY = h * (0.30 + CGFloat(band) * 0.13)
                p.move(to: CGPoint(x: -w * 0.1, y: baseY))
                var x: CGFloat = -w * 0.1
                while x < w * 1.1 {
                    let y = baseY + sn(Double(x / max(w, 1)) * 5.2 + t * (0.35 + Double(band) * 0.08)) * h * 0.05
                    p.addLine(to: CGPoint(x: x, y: y))
                    x += max(4, w / 34)
                }
                ctx.stroke(p, with: .color((band == 1 ? style.accent2 : style.accent).opacity(0.16)),
                           style: StrokeStyle(lineWidth: max(4, w * 0.035), lineCap: .round))
            }
        default:
            for i in 0..<18 {
                let seed = CGFloat(i) * 0.593
                let x = w * fract(seed + 0.05 * sn(t * 0.4 + Double(i) * 1.3))
                let y = h * fract(seed * 1.6 + CGFloat(tt) * 0.015)
                let r = 0.8 + 2.0 * fract(seed * 5.1)
                let alpha = 0.16 + 0.28 * (0.5 + 0.5 * sn(t * 1.1 + Double(i)))
                ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r, height: r)),
                         with: .color(style.accent.opacity(Double(alpha))))
            }
        }
    }

    private func sn(_ x: Double) -> CGFloat { CGFloat(sin(x)) }
    private func cs(_ x: Double) -> CGFloat { CGFloat(cos(x)) }

    private func fract(_ x: CGFloat) -> CGFloat {
        x - floor(x)
    }

    private func fract(_ x: Double) -> Double {
        x - floor(x)
    }
}
