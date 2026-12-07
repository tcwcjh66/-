import SwiftUI

/// 岩团主题的首页主卡。
///
/// 目标不是「再换一套色」，而是把首页的核心信息顺序改成：
/// 中央一个很粗的彩色能量环 → 环里是角色和百分比 → 下方是 4 项目标。
/// 其它主题仍走原来的左立绘 + 四环 + 右指标布局，互不影响。
struct RockDailyHero: View {
    @EnvironmentObject var store: TWStore
    @ObservedObject private var theme = TWThemeManager.shared

    private var completion: Int {
        let avg = (store.ringMove + store.ringExercise + store.ringStand + store.ringHrv) / 4
        return Int((avg * 100).rounded())
    }

    private var goalsMet: Int {
        [store.ringMove, store.ringExercise, store.ringStand, store.ringHrv]
            .filter { $0 >= 0.995 }
            .count
    }

    var body: some View {
        VStack(spacing: 12) {
            ZStack {
                // 只留一条很细的外轮廓，彩色环本身才是主角；
                // 之前 24pt 的灰色外圈在 0% 时会像一个空轮胎。
                Circle()
                    .stroke(Color.black.opacity(0.045), lineWidth: 1)
                    .frame(width: 238, height: 238)

                ProgressRing(
                    value: (store.ringMove + store.ringExercise + store.ringStand + store.ringHrv) / 4,
                    lineWidth: 14,
                    colors: [
                        theme.current.brand,
                        theme.current.accent,
                        theme.current.brand2,
                        TWColor.pink,
                        theme.current.brand
                    ],
                    size: 226
                )

                VStack(spacing: 8) {
                    // 角色约占环内径的 2/3，头部约 75pt；
                    // 留 8pt 呼吸位，百分比完整落在角色下方，不被连帽衫压住。
                    LivingAvatar(
                        asset: store.avatarAsset,
                        mood: store.mood,
                        hour: Calendar.current.component(.hour, from: Date()),
                        boxWidth: 150,
                        boxHeight: 152,
                        artHeight: 150
                    )
                    .id(store.avatarAsset)
                    .frame(width: 150, height: 152)

                    Text("\(completion)%")
                        .font(.system(size: 36, weight: .heavy, design: .rounded))
                        .foregroundStyle(TWColor.ink)
                        .monospacedDigit()

                    Text("今日完成")
                        .font(.tw(10, .semibold))
                        .foregroundStyle(TWColor.ink3)
                }
                .offset(y: -4)
            }
            // 让 238pt 外环完整落在自己的高度里，而不是向下溢出到每日目标行
            .frame(height: 238)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("今日完成 \(completion)%，每日目标 \(goalsMet)/4")

            HStack(spacing: 6) {
                Text("每日目标")
                    .font(.tw(12, .semibold))
                    .foregroundStyle(TWColor.ink2)
                Text("\(goalsMet)/4")
                    .font(.tw(14, .heavy, .rounded))
                    .foregroundStyle(TWColor.ink)
                    .monospacedDigit()
                Text("· 水量 \(store.waterML)ml")
                    .font(.tw(11, .medium))
                    .foregroundStyle(TWColor.ink3)
            }
            .padding(.top, 12)

            HStack(spacing: 0) {
                metric(color: theme.current.brand, label: "活动",
                       value: "\(Int(store.moveKcal))", unit: "/\(Int(store.moveTarget)) kcal")
                metric(color: theme.current.accent, label: "锻炼",
                       value: "\(Int(store.exerciseMin))", unit: "/\(Int(store.exerciseTarget)) 分")
                metric(color: theme.current.brand2, label: "站立",
                       value: "\(Int(store.standHours))", unit: "/\(Int(store.standTarget)) 时")
                metric(color: theme.current.highlight, label: "HRV",
                       value: "\(store.hrv)", unit: "ms")
            }
            .padding(.horizontal, 2)
        }
        .padding(.top, 14)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity)
    }

    private func metric(color: Color, label: String, value: String, unit: String) -> some View {
        VStack(spacing: 3) {
            HStack(spacing: 4) {
                Circle()
                    .fill(color)
                    .frame(width: 5.5, height: 5.5)
                Text(label)
                    .font(.tw(10, .semibold))
                    .foregroundStyle(TWColor.ink2)
            }
            HStack(alignment: .firstTextBaseline, spacing: 1) {
                Text(value)
                    .font(.tw(16, .heavy, .rounded))
                    .foregroundStyle(TWColor.ink)
                    .monospacedDigit()
                Text(unit)
                    .font(.tw(7.5, .medium))
                    .foregroundStyle(TWColor.ink3)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
        }
        .frame(maxWidth: .infinity)
    }
}
