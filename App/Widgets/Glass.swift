import SwiftUI

/// 液态玻璃容器。
/// 用系统材质打底（真实模糊 + vibrancy），再叠三层：顶部高光渐变、着色层、0.8pt 亮边。
/// 这样在 iOS 26 之前也能拿到接近原生的透镜质感，且不依赖尚未普及的 glassEffect API。
struct GlassSurface: ViewModifier {
    var radius: CGFloat = 18
    var tint: Color = .white
    var tintAmount: Double = 0
    var shadow: Bool = true

    @Environment(\.colorScheme) private var scheme
    @ObservedObject private var theme = TWThemeManager.shared

    /// 所有主题共用岩团的实心奶油白卡片；主题色只以一层很淡的 wash 参与，
    /// 这样换主题时卡片结构、圆角、阴影完全一致，只有色相微微不同。
    private var themeWash: Color {
        guard let c = theme.current.lightBG.first else { return .white }
        return Color(uiColor: c).opacity(0.12)
    }

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background {
                ZStack {
                    // 浅色下统一用实心奶油白，省掉整层离屏模糊；深色仍保留系统材质。
                    if scheme == .dark {
                        shape.fill(.ultraThinMaterial)
                    } else {
                        shape.fill(Color(red: 1.0, green: 0.996, blue: 0.988).opacity(0.94))
                        shape.fill(themeWash)
                    }

                    shape.fill(
                        LinearGradient(
                            colors: scheme == .light
                                ? [Color.white.opacity(0.30), Color.white.opacity(0.02), Color.clear]
                                : [
                                    TWColor.glass(0.46),
                                    TWColor.glass(0.14),
                                    TWColor.glass(0.06)
                                  ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )

                    if tintAmount > 0 {
                        shape.fill(tint.opacity(tintAmount))
                    }

                    shape.strokeBorder(
                        LinearGradient(
                            colors: scheme == .light
                                ? [Color.black.opacity(0.045), Color.black.opacity(0.025), Color.black.opacity(0.035)]
                                : [
                                    TWColor.glass(0.92),
                                    TWColor.glass(0.34),
                                    TWColor.glass(0.55)
                                  ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.8
                    )

                    // 浅色下没有实时模糊了，补一条极淡内边，别让卡片显得发平
                    if scheme == .light {
                        shape.strokeBorder(Color.black.opacity(0.045), lineWidth: 1)
                    }
                }
            }
            .clipShape(shape)
            .compositingGroup()
            .shadow(
                color: shadow
                    ? (scheme == .light ? Color.black.opacity(0.075) : TWColor.cardShadow)
                    : .clear,
                radius: shadow ? (scheme == .light ? 18 : 12) : 0,
                x: 0,
                y: shadow ? (scheme == .light ? 8 : 5) : 0
            )
    }
}

extension View {
    func twGlass(
        radius: CGFloat = 18,
        tint: Color = .white,
        tintAmount: Double = 0,
        shadow: Bool = true
    ) -> some View {
        modifier(GlassSurface(radius: radius, tint: tint, tintAmount: tintAmount, shadow: shadow))
    }
}

// MARK: - 滚动状态（给逐帧动画用）

private struct TWScrollPauseKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// 手指正在拖 / 惯性还没停时为 true，逐帧动画据此暂停，别跟滚动抢帧。
    var twScrollPause: Bool {
        get { self[TWScrollPauseKey.self] }
        set { self[TWScrollPauseKey.self] = newValue }
    }
}

/// 内凹的小胶囊（用于数字/标签）
struct GlassPill: View {
    var text: String
    var tint: Color = TWColor.purple

    var body: some View {
        Text(text)
            .font(TWFont.body.weight(.semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background {
                Capsule(style: .continuous)
                    .fill(tint.opacity(0.12))
                    .overlay {
                        Capsule(style: .continuous)
                            .strokeBorder(tint.opacity(0.22), lineWidth: 0.7)
                    }
            }
    }
}

/// 分段选择器（胶囊组），对应网页 .cf-segs
struct SegGroup<T: Hashable>: View {
    let items: [T]
    let label: (T) -> String
    @Binding var selected: T

    var body: some View {
        HStack(spacing: 6) {
            ForEach(items, id: \.self) { item in
                let on = item == selected
                Button {
                    withAnimation(.snappy(duration: 0.22)) { selected = item }
                } label: {
                    Text(label(item))
                        .font(.tw(14.5, on ? .bold : .medium))
                        .foregroundStyle(on ? .white : TWColor.ink2)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background {
                            Capsule(style: .continuous)
                                .fill(on
                                      ? AnyShapeStyle(LinearGradient(colors: [TWColor.purple, TWColor.violet], startPoint: .topLeading, endPoint: .bottomTrailing))
                                      : AnyShapeStyle(TWColor.glass(0.55)))
                        }
                }
                .buttonStyle(.twQuiet)
            }
            Spacer(minLength: 0)
        }
    }
}
