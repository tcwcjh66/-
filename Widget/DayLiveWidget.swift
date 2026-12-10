import ActivityKit
import SwiftUI
import WidgetKit

/// 锁屏「息屏岛」：暗紫琉璃底 + 角色 + 今日完成度 + 饮水/训练/热量。
/// 点整张卡回今天，右下角 +300 ml 直接进水记录。
struct TWDayLiveWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TWDayAttributes.self) { context in
            TWDayLiveLockView(state: context.state)
                .activityBackgroundTint(Color(red: 0.045, green: 0.035, blue: 0.090))
                .activitySystemActionForegroundColor(.white)
                .widgetURL(URL(string: "twfit://today"))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 8) {
                        Image("DayAvatar")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 34, height: 42)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("今天 \(context.state.pct)%")
                                .font(.system(size: 14, weight: .heavy, design: .rounded))
                                .foregroundStyle(.white)
                            Text(context.state.message)
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.58))
                                .lineLimit(1)
                        }
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(spacing: 3) {
                        Link(destination: URL(string: "twfit://water?ml=250")!) {
                            Text("+250")
                                .font(.system(size: 8.5, weight: .heavy, design: .rounded))
                                .foregroundStyle(.white)
                                .frame(width: 44, height: 17)
                                .background {
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(.white.opacity(0.12))
                                }
                        }
                        Link(destination: URL(string: "twfit://water?ml=300")!) {
                            HStack(spacing: 3) {
                                Image(systemName: "drop.fill")
                                    .font(.system(size: 9, weight: .bold))
                                Text("+300")
                                    .font(.system(size: 9, weight: .heavy, design: .rounded))
                            }
                            .foregroundStyle(.white)
                            .frame(width: 44, height: 21)
                            .background {
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(Color(red: 0.30, green: 0.52, blue: 1.0).opacity(0.48))
                            }
                        }
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack(spacing: 8) {
                        diChip("水 \(context.state.water)/\(context.state.waterTarget) ml", "drop.fill")
                        diChip("\(context.state.sets) 组", "dumbbell.fill")
                        diChip("\(context.state.kcal) kcal", "fork.knife")
                    }
                }
            } compactLeading: {
                Image("DayAvatar")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 17, height: 21)
            } compactTrailing: {
                Text("\(context.state.pct)%")
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .monospacedDigit()
            } minimal: {
                Image(systemName: context.state.water >= context.state.waterTarget ? "checkmark" : "drop.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.white)
            }
            .keylineTint(Color(red: 0.55, green: 0.45, blue: 1.0))
        }
    }

    private func diChip(_ text: String, _ icon: String) -> some View {
        HStack(spacing: 3) {
            Image(systemName: icon)
                .font(.system(size: 8, weight: .bold))
            Text(text)
                .font(.system(size: 9, weight: .semibold))
                .lineLimit(1)
        }
        .foregroundStyle(.white.opacity(0.72))
    }
}

private struct TWDayLiveLockView: View {
    let state: TWDayAttributes.ContentState

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image("DayAvatar")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 48, height: 60)

                VStack(alignment: .leading, spacing: 1) {
                    Text("PERSIST · 今天")
                        .font(.system(size: 9, weight: .heavy))
                        .tracking(1.6)
                        .foregroundStyle(.white.opacity(0.52))
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text("\(state.pct)%")
                            .font(.system(size: 31, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .monospacedDigit()
                        Text("完成")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.45))
                    }
                }

                Spacer(minLength: 0)

                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(state.water)")
                        .font(.system(size: 19, weight: .heavy, design: .rounded))
                        .foregroundStyle(Color(red: 0.50, green: 0.78, blue: 1.0))
                        .monospacedDigit()
                    Text("/ \(state.waterTarget) ml")
                        .font(.system(size: 8.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.45))
                }
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.13))
                    Capsule()
                        .fill(LinearGradient(colors: [Color(red: 0.63, green: 0.40, blue: 1.0),
                                                      Color(red: 0.98, green: 0.42, blue: 0.70)],
                                             startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(4, geo.size.width * CGFloat(state.pct) / 100))
                }
            }
            .frame(height: 5)

            HStack(spacing: 6) {
                chip("\(state.sets) 组", "dumbbell.fill", Color(red: 0.50, green: 0.86, blue: 0.72))
                chip("\(state.kcal) kcal", "fork.knife", Color(red: 1.0, green: 0.70, blue: 0.45))
                chip("目标 \(state.goals)/4", "circle.grid.2x2.fill", Color(red: 0.62, green: 0.66, blue: 1.0))
                Spacer(minLength: 0)
                HStack(spacing: 4) {
                    waterLink(250, strong: false)
                    waterLink(300, strong: true)
                }
            }

            Text(state.message)
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(.white.opacity(0.42))
                .lineLimit(1)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    private func waterLink(_ ml: Int, strong: Bool) -> some View {
        Link(destination: URL(string: "twfit://water?ml=\(ml)")!) {
            Text("+\(ml)")
                .font(.system(size: 8.5, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, strong ? 7 : 6)
                .padding(.vertical, 5)
                .background {
                    Capsule().fill(Color(red: 0.27, green: 0.46, blue: 1.0).opacity(strong ? 0.55 : 0.24))
                }
        }
    }

    private func chip(_ text: String, _ icon: String, _ tint: Color) -> some View {
        HStack(spacing: 3) {
            Image(systemName: icon)
                .font(.system(size: 8, weight: .bold))
                .foregroundStyle(tint)
            Text(text)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.white.opacity(0.72))
                .lineLimit(1)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .background {
            Capsule().fill(.white.opacity(0.08))
        }
    }
}
