import SwiftUI

/// 一个颜色两种外观：浅色用浅色值，深色用深色值，系统切换时自动跟随。
private func dyn(_ l: (Double, Double, Double), _ d: (Double, Double, Double)) -> Color {
    Color(UIColor { t in
        let c = t.userInterfaceStyle == .dark ? d : l
        return UIColor(red: c.0, green: c.1, blue: c.2, alpha: 1)
    })
}

/// 六个字号档：新代码只从这里取，别再散写 10.5 / 13.5。
enum TWFont {
    static let micro   = Font.tw(11)
    static let caption = Font.tw(12)
    static let body    = Font.tw(14)
    static let title   = Font.tw(17)
    static let headline = Font.tw(22)
    static let display = Font.tw(28)
}

extension Font {
    /// 跟着系统字号缩放的自定义字体。
    /// 直接写 .system(size:) 不会响应「设置 → 显示与亮度 → 文字大小」，
    /// 这里过一遍 UIFontMetrics，用户把字调大 App 才会跟着变大。
    static func tw(_ size: CGFloat,
                   _ weight: Font.Weight = .regular,
                   _ design: Font.Design = .default) -> Font {
        let scaled = UIFontMetrics(forTextStyle: .body).scaledValue(for: size)
        return .system(size: scaled, weight: weight, design: design)
    }
}

enum TWColor {
    static let ink    = dyn((0.090, 0.086, 0.110), (0.949, 0.945, 0.969))
    static let ink2   = dyn((0.427, 0.416, 0.471), (0.769, 0.753, 0.824))
    static let ink3   = dyn((0.647, 0.631, 0.686), (0.573, 0.557, 0.635))

    /// 品牌色跟着「界面主题」走；粉、珊瑚、蓝、琥珀、薄荷是语义色，不随主题变。
    static var purple: Color { TWThemeManager.shared.current.brand }
    static var violet: Color { TWThemeManager.shared.current.brand2 }
    static let pink   = Color(red: 0.957, green: 0.447, blue: 0.714)
    static let coral  = Color(red: 0.984, green: 0.443, blue: 0.522)
    static let mint   = Color(red: 0.204, green: 0.827, blue: 0.600)
    static let mintSoft = Color(red: 0.369, green: 0.918, blue: 0.831)
    static let blue   = Color(red: 0.184, green: 0.420, blue: 1.0)
    static let amber  = Color(red: 0.984, green: 0.749, blue: 0.141)

    static let cardShadow = Color(UIColor { t in
        t.userInterfaceStyle == .dark
            ? UIColor(red: 0, green: 0, blue: 0, alpha: 0.42)
            : UIColor(red: 0.235, green: 0.157, blue: 0.431, alpha: 0.10)
    })

    /// 卡片填充底色（深色下不能再用纯白半透明，否则会糊成一片灰白）
    static let fill = Color(UIColor { t in
        t.userInterfaceStyle == .dark
            ? UIColor(red: 1, green: 1, blue: 1, alpha: 0.075)
            : UIColor(red: 1, green: 1, blue: 1, alpha: 0.55)
    })

    /// 玻璃高光用的白色。深色下压到三成左右，否则整块卡片会发白。
    static func glass(_ v: Double) -> Color {
        Color(UIColor { t in
            t.userInterfaceStyle == .dark
                ? UIColor(red: 1, green: 1, blue: 1, alpha: CGFloat(v) * 0.34)
                : UIColor(red: 1, green: 1, blue: 1, alpha: CGFloat(v))
        })
    }

    static let fillSoft = Color(UIColor { t in
        t.userInterfaceStyle == .dark
            ? UIColor(red: 1, green: 1, blue: 1, alpha: 0.05)
            : UIColor(red: 1, green: 1, blue: 1, alpha: 0.42)
    })
}

/// 整块背景：浅色是奶油紫 + 四角光晕；深色是墨蓝底 + 低饱和紫青微光。
struct AuroraBG: View {
    @Environment(\.colorScheme) private var scheme
    /// 减弱动态效果时不挪背景
    @Environment(\.accessibilityReduceMotion) private var reduce
    @ObservedObject private var parallax = TWParallax.shared
    @ObservedObject private var theme = TWThemeManager.shared

    private var tilt: CGPoint { reduce ? .zero : parallax.tilt }

    var body: some View {
        let t = theme.current
        let bg = scheme == .dark ? t.darkBG : t.lightBG
        // 岩团要的是干净的奶油纸底，四角光晕只留一丝色相，不能抢首页的彩环
        let rock = t.id == "rockdaily"
        ZStack {
            // 底色不再是一块均匀的奶油，让每个主题从左上到右下先有色相偏移
            LinearGradient(
                colors: bg.map { Color(uiColor: $0) },
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            // 一层很淡的对角色带，给纯色底加一点方向感
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0),
                    .init(color: t.brand.opacity(scheme == .dark ? 0.18 : (rock ? 0.035 : 0.10)), location: 0.34),
                    .init(color: t.accent.opacity(scheme == .dark ? 0.15 : (rock ? 0.030 : 0.08)), location: 0.62),
                    .init(color: .clear, location: 1)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            // 四角光晕：品牌色、强调色、第二品牌色、冷高光各守一角，
            // 比原来三团同位置的紫雾更有层次，石墨也不会再是一块灰。
            RadialGradient(
                colors: [t.brand.opacity(scheme == .dark ? 0.64 : (rock ? 0.085 : 0.38)), .clear],
                center: UnitPoint(x: 0.10, y: 0.08),
                startRadius: 0, endRadius: 380
            )

            RadialGradient(
                colors: [t.accent.opacity(scheme == .dark ? 0.50 : (rock ? 0.065 : 0.30)), .clear],
                center: UnitPoint(x: 0.92, y: 0.13),
                startRadius: 0, endRadius: 360
            )

            RadialGradient(
                colors: [t.brand2.opacity(scheme == .dark ? 0.46 : (rock ? 0.060 : 0.26)), .clear],
                center: UnitPoint(x: 0.82, y: 0.92),
                startRadius: 0, endRadius: 390
            )

            RadialGradient(
                colors: [t.highlight.opacity(scheme == .dark ? 0.34 : (rock ? 0.045 : 0.18)), .clear],
                center: UnitPoint(x: 0.12, y: 0.78),
                startRadius: 0, endRadius: 330
            )

            // 岩团在浅色下再压一层奶油纸底：四角光晕只留一丝色相，
            // 否则截图会偏成淡紫，和目标应用的暖白差一截。
            if rock && scheme == .light {
                Color(uiColor: bg[0]).opacity(0.78)
            }

            // 第二层主题：极光带、水波、叶脉、花瓣、电路网格、纸纹。
            // 放在光晕之后，近看才有材质，远看仍由大色块主导。
            TWThemeTexture(theme: t, strength: scheme == .dark ? 1.05 : 0.9)
        }
        // 渐变是静态的，栅格成一张位图，滚动时不再逐帧重画
        .drawingGroup()
        // 整张位图跟着手轻微偏移：远山近水有纵深，但一个像素的渐变都不用重算。
        // 放大 6% 是为了让偏移之后不露边。
        .scaleEffect(1.06)
        .offset(x: reduce ? 0 : tilt.x * 7, y: reduce ? 0 : tilt.y * 5)
        .animation(reduce ? .linear(duration: 0.18)
                          : .interpolatingSpring(stiffness: 26, damping: 12),
                   value: tilt)
        .ignoresSafeArea()
        // 引用计数：页面和弹层可能同时存在，最后一个消失才真的关掉陀螺仪
        .onAppear {
            if !reduce { TWParallax.shared.acquire() }
        }
        .onDisappear {
            if !reduce { TWParallax.shared.release() }
        }
    }
}

extension View {
    /// 统一大标题风格
    func twTitle() -> some View {
        self.font(.tw(36, .heavy))
    }
}

struct TwGradientText: View {
    let text: String
    var size: CGFloat = 34
    @Environment(\.colorScheme) private var scheme
    @ObservedObject private var theme = TWThemeManager.shared

    private var colors: [Color] {
        // 第三段用主题强调色，不能固定粉：石墨/奶油/森林下会拖一条不搭的粉尾。
        return [theme.current.brand, theme.current.brand2, theme.current.accent]
    }

    var body: some View {
        Text(text)
            .font(.tw(size, .heavy))
            .foregroundStyle(
                LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing)
            )
    }
}

extension View {
    /// 横向滚动末尾的渐隐：暗示还有内容，又不出现被硬切一半的白卡。
    /// 不能直接给 ScrollView 加 mask：mask 会按内容宽度铺，渐变落在屏幕外，
    /// 所以改成在视口右缘用 destinationOut 擦出一段透明渐变。
    func twTrailingFade(_ fraction: CGFloat = 0.07) -> some View {
        overlay(alignment: .trailing) {
            if fraction > 0 {
                GeometryReader { geo in
                    LinearGradient(stops: [
                        .init(color: .black.opacity(0), location: 0),
                        .init(color: .black, location: 1)
                    ], startPoint: .leading, endPoint: .trailing)
                    .frame(width: max(1, geo.size.width * fraction))
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .blendMode(.destinationOut)
                }
                .allowsHitTesting(false)
            }
        }
        .compositingGroup()
    }
}
