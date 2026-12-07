import SwiftUI

/// 第二层主题：不只换色，再给每套主题一层很淡的材质/几何。
/// 图案都是静态 Canvas，不逐帧重绘；开「减弱动态效果」也不会动。
enum TWTextureKind: Hashable {
    case aurora   // 紫雾：极光带
    case waves    // 海盐：水波
    case sun      // 日落：日轮与横向暖带
    case leaves   // 森林：叶脉
    case petals   // 樱花：花瓣散景
    case circuit  // 石墨：电路网格
    case paper    // 奶油：纸纹
    case rings    // 岩团：右上角同心彩弧
}

extension TWTheme {
    var textureKind: TWTextureKind {
        switch id {
        case "rockdaily": return .rings
        case "ocean": return .waves
        case "sunset": return .sun
        case "forest": return .leaves
        case "sakura": return .petals
        case "graphite": return .circuit
        case "cream": return .paper
        default: return .aurora
        }
    }
}

struct TWThemeTexture: View {
    let theme: TWTheme
    var strength: Double = 1
    var compact: Bool = false
    @Environment(\.colorScheme) private var scheme

    private var alpha: Double {
        (scheme == .dark ? 0.20 : 0.105) * strength
    }

    var body: some View {
        Canvas { context, size in
            let a = alpha
            switch theme.textureKind {
            case .aurora:
                aurora(&context, size, alpha: a)
            case .waves:
                waves(&context, size, alpha: a)
            case .sun:
                sun(&context, size, alpha: a)
            case .leaves:
                leaves(&context, size, alpha: a)
            case .petals:
                petals(&context, size, alpha: a)
            case .circuit:
                circuit(&context, size, alpha: a)
            case .paper:
                paper(&context, size, alpha: a)
            case .rings:
                rings(&context, size, alpha: a)
            }
        }
        .blendMode(scheme == .dark ? .screen : .softLight)
        .allowsHitTesting(false)
    }

    // MARK: - 紫雾

    private func aurora(_ context: inout GraphicsContext, _ size: CGSize, alpha a: Double) {
        for i in 0..<4 {
            let y = size.height * (0.14 + CGFloat(i) * 0.19)
            var p = Path()
            p.move(to: CGPoint(x: -24, y: y))
            p.addCurve(
                to: CGPoint(x: size.width + 24, y: y + size.height * 0.10),
                control1: CGPoint(x: size.width * 0.30, y: y - size.height * 0.08),
                control2: CGPoint(x: size.width * 0.68, y: y + size.height * 0.16)
            )
            let color = i.isMultiple(of: 2) ? theme.brand : theme.accent
            context.stroke(p, with: .color(color.opacity(a * 0.62)), lineWidth: 1.1)
        }
        for i in 0..<9 {
            let x = size.width * (0.08 + CGFloat(i) * 0.11)
            let y = size.height * (0.18 + CGFloat((i * 7) % 5) * 0.15)
            let r: CGFloat = compact ? 1.2 : 1.8
            context.fill(
                Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                with: .color(theme.highlight.opacity(a * 0.45))
            )
        }
    }

    // MARK: - 海盐

    private func waves(_ context: inout GraphicsContext, _ size: CGSize, alpha a: Double) {
        for i in 0..<7 {
            let base = size.height * (0.18 + CGFloat(i) * 0.105)
            var p = Path()
            for step in 0...28 {
                let x = size.width * CGFloat(step) / 28
                let wave = CGFloat(sin(Double(step) * 0.62 + Double(i)))
                let y = base + wave * size.height * 0.018
                if step == 0 { p.move(to: CGPoint(x: x, y: y)) }
                else { p.addLine(to: CGPoint(x: x, y: y)) }
            }
            let color = i.isMultiple(of: 3) ? theme.highlight : theme.brand2
            context.stroke(p, with: .color(color.opacity(a * (i.isMultiple(of: 3) ? 0.55 : 0.34))),
                           lineWidth: i.isMultiple(of: 3) ? 1.25 : 0.75)
        }
        for i in 0..<2 {
            var p = Path()
            let x = size.width * (0.58 + CGFloat(i) * 0.14)
            p.move(to: CGPoint(x: x, y: -10))
            p.addLine(to: CGPoint(x: x - size.width * 0.18, y: size.height + 10))
            context.stroke(p, with: .color(theme.highlight.opacity(a * 0.28)), lineWidth: 5)
        }
    }

    // MARK: - 日落

    private func sun(_ context: inout GraphicsContext, _ size: CGSize, alpha a: Double) {
        let center = CGPoint(x: size.width * 0.82, y: size.height * 0.13)
        let radius = min(size.width, size.height) * 0.18
        context.fill(
            Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius,
                                   width: radius * 2, height: radius * 2)),
            with: .color(theme.highlight.opacity(a * 0.22))
        )
        context.stroke(
            Path(ellipseIn: CGRect(x: center.x - radius * 0.78, y: center.y - radius * 0.78,
                                   width: radius * 1.56, height: radius * 1.56)),
            with: .color(theme.accent.opacity(a * 0.32)),
            lineWidth: 1
        )
        for i in 0..<6 {
            let y = size.height * (0.24 + CGFloat(i) * 0.105)
            var p = Path()
            p.move(to: CGPoint(x: 0, y: y))
            p.addLine(to: CGPoint(x: size.width, y: y + 5))
            context.stroke(p, with: .color(theme.brand2.opacity(a * 0.22)), lineWidth: 1)
        }
    }

    // MARK: - 森林

    private func leaves(_ context: inout GraphicsContext, _ size: CGSize, alpha a: Double) {
        for i in 0..<5 {
            let startX = size.width * (0.08 + CGFloat(i) * 0.23)
            let startY = size.height * (i.isMultiple(of: 2) ? 0.93 : 0.07)
            let endY = size.height * (i.isMultiple(of: 2) ? 0.22 : 0.78)
            var stem = Path()
            stem.move(to: CGPoint(x: startX, y: startY))
            stem.addCurve(
                to: CGPoint(x: startX + size.width * 0.12, y: endY),
                control1: CGPoint(x: startX - size.width * 0.06, y: (startY + endY) * 0.58),
                control2: CGPoint(x: startX + size.width * 0.18, y: (startY + endY) * 0.30)
            )
            context.stroke(stem, with: .color(theme.brand2.opacity(a * 0.35)), lineWidth: 0.9)
            for j in 1...4 {
                let t = CGFloat(j) / 5
                let x = startX + size.width * 0.12 * t
                let y = startY + (endY - startY) * t
                let leafW = size.width * 0.045
                let leafH = leafW * 0.42
                var leaf = Path()
                leaf.move(to: CGPoint(x: x, y: y))
                leaf.addQuadCurve(to: CGPoint(x: x + leafW, y: y - leafH),
                                  control: CGPoint(x: x + leafW * 0.55, y: y - leafH * 1.5))
                leaf.addQuadCurve(to: CGPoint(x: x, y: y),
                                  control: CGPoint(x: x + leafW * 0.55, y: y + leafH * 0.35))
                context.fill(leaf, with: .color(theme.highlight.opacity(a * 0.23)))
            }
        }
    }

    // MARK: - 樱花

    private func petals(_ context: inout GraphicsContext, _ size: CGSize, alpha a: Double) {
        var seed: UInt64 = 0x5A4B3C2D1E0F
        func rnd() -> CGFloat {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return CGFloat(Double((seed >> 33) & 0xFFFF) / 65535)
        }
        for i in 0..<22 {
            let x = size.width * rnd()
            let y = size.height * rnd()
            let w = (compact ? CGFloat(4) : CGFloat(8)) + rnd() * (compact ? 3 : 7)
            let h = w * 1.65
            var g = context
            g.translateBy(x: x, y: y)
            g.rotate(by: .degrees(Double(rnd() * 180)))
            let rect = CGRect(x: -w / 2, y: -h / 2, width: w, height: h)
            let color = i.isMultiple(of: 3) ? theme.highlight : theme.accent
            g.fill(Path(ellipseIn: rect), with: .color(color.opacity(a * 0.26)))
        }
        for i in 0..<7 {
            let x = size.width * (0.10 + CGFloat(i) * 0.13)
            let y = size.height * (0.16 + CGFloat((i * 3) % 4) * 0.20)
            let w: CGFloat = compact ? 8 : 15
            var p = Path()
            p.addEllipse(in: CGRect(x: x, y: y, width: w, height: w * 0.48))
            context.stroke(p, with: .color(theme.brand.opacity(a * 0.22)), lineWidth: 0.7)
        }
    }

    // MARK: - 石墨

    private func circuit(_ context: inout GraphicsContext, _ size: CGSize, alpha a: Double) {
        let step = max(compact ? CGFloat(22) : CGFloat(34), min(size.width, size.height) / 11)
        var x: CGFloat = 0
        while x < size.width {
            var p = Path()
            p.move(to: CGPoint(x: x, y: 0))
            p.addLine(to: CGPoint(x: x, y: size.height))
            context.stroke(p, with: .color(theme.brand.opacity(a * 0.28)), lineWidth: 0.55)
            x += step
        }
        var y: CGFloat = 0
        while y < size.height {
            var p = Path()
            p.move(to: CGPoint(x: 0, y: y))
            p.addLine(to: CGPoint(x: size.width, y: y))
            context.stroke(p, with: .color(theme.brand.opacity(a * 0.22)), lineWidth: 0.55)
            y += step
        }
        let traces: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
            (0.10, 0.22, 0.30, 0.22), (0.30, 0.22, 0.30, 0.36),
            (0.68, 0.72, 0.88, 0.72), (0.88, 0.72, 0.88, 0.58),
            (0.16, 0.78, 0.16, 0.88), (0.16, 0.88, 0.34, 0.88)
        ]
        for t in traces {
            var p = Path()
            p.move(to: CGPoint(x: size.width * t.0, y: size.height * t.1))
            p.addLine(to: CGPoint(x: size.width * t.2, y: size.height * t.3))
            context.stroke(p, with: .color(theme.highlight.opacity(a * 0.55)), lineWidth: 1.0)
            for point in [CGPoint(x: size.width * t.0, y: size.height * t.1),
                          CGPoint(x: size.width * t.2, y: size.height * t.3)] {
                let r: CGFloat = compact ? 1.3 : 2.1
                context.fill(Path(ellipseIn: CGRect(x: point.x - r, y: point.y - r,
                                                    width: r * 2, height: r * 2)),
                             with: .color(theme.highlight.opacity(a * 0.85)))
            }
        }
    }

    // MARK: - 岩团

    /// 右上角四圈很淡的同心圆弧，对应目标应用的能量环语言。
    /// 只取右上半弧，避免整屏都是圆；底色越干净，越能把首页的粗环托出来。
    private func rings(_ context: inout GraphicsContext, _ size: CGSize, alpha a: Double) {
        let center = CGPoint(x: size.width * 0.92, y: size.height * 0.08)
        let minSide = min(size.width, size.height)
        let colors = [theme.brand, theme.brand2, theme.accent, theme.highlight]
        for i in 0..<4 {
            let radius = minSide * (0.20 + CGFloat(i) * 0.13)
            var p = Path()
            p.addArc(center: center,
                     radius: radius,
                     startAngle: .degrees(105),
                     endAngle: .degrees(305),
                     clockwise: false)
            context.stroke(
                p,
                with: .color(colors[i].opacity(a * (0.52 - Double(i) * 0.07))),
                style: StrokeStyle(lineWidth: compact ? 2.2 : 5.5, lineCap: .round)
            )
        }

        // 几个很小的实心点，近看能看出不是一张纯渐变
        for i in 0..<7 {
            let angle = Double(112 + i * 26) * .pi / 180
            let r = minSide * (0.19 + CGFloat(i % 3) * 0.12)
            let point = CGPoint(x: center.x + CGFloat(cos(angle)) * r,
                                y: center.y + CGFloat(sin(angle)) * r)
            let dot: CGFloat = compact ? 1.3 : 2.4
            context.fill(
                Path(ellipseIn: CGRect(x: point.x - dot, y: point.y - dot,
                                       width: dot * 2, height: dot * 2)),
                with: .color(colors[i % colors.count].opacity(a * 0.55))
            )
        }
    }

    // MARK: - 奶油

    private func paper(_ context: inout GraphicsContext, _ size: CGSize, alpha a: Double) {
        var seed: UInt64 = 0xC0FFEE
        func rnd() -> CGFloat {
            seed = seed &* 6364136223846793005 &+ 1
            return CGFloat(Double((seed >> 33) & 0xFFFF) / 65535)
        }
        for _ in 0..<260 {
            let x = size.width * rnd()
            let y = size.height * rnd()
            let r: CGFloat = 0.35 + rnd() * 0.75
            context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r, height: r)),
                         with: .color(theme.brand.opacity(a * 0.22)))
        }
        for i in 0..<13 {
            let y = size.height * (0.05 + CGFloat(i) * 0.075)
            var p = Path()
            p.move(to: CGPoint(x: 0, y: y))
            p.addQuadCurve(to: CGPoint(x: size.width, y: y + 2),
                           control: CGPoint(x: size.width * 0.48, y: y - 2))
            context.stroke(p, with: .color(theme.brand2.opacity(a * 0.16)), lineWidth: 0.7)
        }
    }
}
