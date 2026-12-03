import SwiftUI

/// 一段可以插值的圆弧。
/// 之前用 `.trim` + `.animation`，trim 本身不是 animatableData，
/// 动画中途被新值打断时（倒计时每秒一跳、连点 +1 杯水）会直接跳到新位置。
/// 做成 Shape 之后由系统逐帧插值，打断也能从当前角度接着走，不会「咯噔」。
private struct ArcShape: Shape, Animatable {
    var progress: Double

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let clamped = min(max(progress, 0), 1)
        var p = Path()
        guard clamped > 0.0001 else { return p }
        let r = min(rect.width, rect.height) / 2
        p.addArc(center: CGPoint(x: rect.midX, y: rect.midY),
                 radius: r,
                 startAngle: .degrees(-90),
                 endAngle: .degrees(-90 + 360 * clamped),
                 clockwise: false)
        return p
    }
}

/// 单环。
/// value 变化不再瞬间跳变：环自身挂一个高阻尼弹簧（TWMotion.ring），
/// 所以每秒一次的倒计时、每次 +1 杯水，环都是滑过去的，而不是「咯噔一下」。
struct ProgressRing: View {
    var value: Double
    var lineWidth: CGFloat
    var colors: [Color]
    var size: CGFloat
    /// 四环错峰用：每环晚 60ms 起跑
    var delay: Double = 0

    @Environment(\.accessibilityReduceMotion) private var reduce

    private var shown: Double { min(max(value, 0), 1) }

    private var gradient: AngularGradient {
        AngularGradient(gradient: Gradient(colors: colors),
                        center: .center,
                        startAngle: .degrees(0),
                        endAngle: .degrees(360))
    }

    var body: some View {
        ZStack {
            Circle()
                .stroke(TWColor.ink3.opacity(0.16), lineWidth: lineWidth)
                .frame(width: size, height: size)

            ArcShape(progress: shown)
                .stroke(gradient,
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .frame(width: size, height: size)
                .shadow(color: colors.first?.opacity(0.30) ?? .clear, radius: 7, x: 0, y: 0)
        }
        .animation(reduce ? .linear(duration: 0.20) : TWMotion.ring.delay(delay), value: shown)
    }
}

struct FourRings: View {
    var move: Double
    var exercise: Double
    var stand: Double
    var hrv: Double
    /// 首页紧凑卡会传 122；默认仍是原来的 176，其他页面不受影响。
    var size: CGFloat = 176

    private var completion: Int {
        let avg = (move + exercise + stand + hrv) / 4
        return Int((avg * 100).rounded())
    }

    var body: some View {
        let line = max(5, size * 0.0625)
        ZStack {
            // 由外到内逐环落位，像手表上刚填满的样子
            ProgressRing(value: move, lineWidth: line,
                         colors: [TWColor.purple, TWColor.violet], size: size)
            ProgressRing(value: exercise, lineWidth: line,
                         colors: [TWColor.pink, TWColor.coral], size: size * 0.83, delay: 0.06)
            ProgressRing(value: stand, lineWidth: line,
                         colors: [TWColor.mint, TWColor.mintSoft], size: size * 0.66, delay: 0.12)
            ProgressRing(value: hrv, lineWidth: line,
                         colors: [TWColor.amber, Color(red: 1.0, green: 0.86, blue: 0.48)], size: size * 0.49, delay: 0.18)

            // 中间给一个总完成度，四环为 0 时也不至于只剩一个空靶心
            VStack(spacing: 0) {
                Text("\(completion)%")
                    .font(.system(size: max(12, size * 0.15), weight: .heavy, design: .rounded))
                    .foregroundStyle(TWColor.ink)
                    .monospacedDigit()
                Text("完成")
                    .font(.system(size: max(7, size * 0.075), weight: .semibold, design: .rounded))
                    .foregroundStyle(TWColor.ink3)
            }
        }
        .frame(width: size, height: size)
    }
}

/// 巨型刻度盘
struct BigDial: View {
    var body: some View {
        GeometryReader { geo in
            let r = min(geo.size.width, geo.size.height) / 2
            ZStack {
                ForEach(0..<72, id: \.self) { i in
                    let major = (i % 6 == 0)
                    Capsule(style: .continuous)
                        .fill(TWColor.glass(major ? 0.92 : 0.46))
                        .frame(width: major ? 2.6 : 1.3, height: major ? 17 : 9)
                        .offset(y: -(r - 10))
                        .rotationEffect(.degrees(Double(i) * 5.0))
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }
}