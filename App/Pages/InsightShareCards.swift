import SwiftUI
import UIKit

/// 3.114：训练月报与个人纪录榜的分享长图。统一紫调成绩单视觉，340pt 宽 3x 渲染。
enum TWMonthCard {
    @MainActor
    static func render(_ s: TWMonthShareSnapshot) -> UIImage? {
        let card = MonthShareCardContent(s: s).frame(width: 340, height: 620)
        let r = ImageRenderer(content: card)
        r.scale = 3
        return r.uiImage
    }
}

enum TWPRCard {
    @MainActor
    static func render(_ s: TWPRShareSnapshot) -> UIImage? {
        let card = PRShareCardContent(s: s).frame(width: 340, height: 620)
        let r = ImageRenderer(content: card)
        r.scale = 3
        return r.uiImage
    }
}

struct MonthShareCardContent: View {
    let s: TWMonthShareSnapshot

    private var maxWeek: Int { max(1, s.weekSets.max() ?? 1) }

    var body: some View {
        ZStack {
            LinearGradient(colors: [
                Color(red: 0.10, green: 0.09, blue: 0.22),
                Color(red: 0.30, green: 0.20, blue: 0.60),
                Color(red: 0.48, green: 0.31, blue: 0.92)
            ], startPoint: .topLeading, endPoint: .bottomTrailing)

            Circle()
                .fill(Color(red: 0.64, green: 0.48, blue: 0.99).opacity(0.45))
                .frame(width: 240, height: 240)
                .blur(radius: 70)
                .offset(x: 130, y: -190)

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Image(systemName: "chart.bar.doc.horizontal.fill")
                        .font(.system(size: 12, weight: .bold))
                    Text("Persist · 训练月报")
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                    Spacer()
                }
                .foregroundStyle(.white.opacity(0.9))

                Text(s.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.62))
                    .padding(.top, 6)

                Text(s.verdict)
                    .font(.system(size: 25, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.top, 10)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 0) {
                    stat("\(s.sessions)", "次训练")
                    stat("\(s.sets)", "正式组")
                    stat("\(s.minutes)", "分钟")
                    stat("\(s.activeDays)", "活跃天")
                }
                .padding(.top, 18)

                HStack(spacing: 8) {
                    Text("总吨位 \(s.tonnageText)")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.white.opacity(0.9))
                    Text(s.tonnageDelta)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white.opacity(0.78))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background { Capsule().fill(.white.opacity(0.14)) }
                }
                .padding(.top, 12)

                Rectangle()
                    .fill(.white.opacity(0.16))
                    .frame(height: 0.7)
                    .padding(.vertical, 16)

                Text("每周训练量 · 组")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.62))

                HStack(alignment: .bottom, spacing: 10) {
                    ForEach(Array(s.weekSets.enumerated()), id: \.offset) { pair in
                        let v = pair.element
                        let h = v > 0 ? max(8, CGFloat(v) / CGFloat(maxWeek) * 74) : 3
                        VStack(spacing: 4) {
                            Text(v > 0 ? "\(v)" : "—")
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundStyle(.white.opacity(v > 0 ? 0.92 : 0.45))
                                .monospacedDigit()
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(v > 0
                                      ? LinearGradient(colors: [Color(red: 0.72, green: 0.62, blue: 1.0),
                                                                Color(red: 0.44, green: 0.74, blue: 1.0)],
                                                       startPoint: .top, endPoint: .bottom)
                                      : LinearGradient(colors: [.white.opacity(0.14), .white.opacity(0.14)],
                                                       startPoint: .top, endPoint: .bottom))
                                .frame(height: h)
                            Text(pair.offset < s.weekLabels.count ? s.weekLabels[pair.offset] : "")
                                .font(.system(size: 8, weight: .medium))
                                .foregroundStyle(.white.opacity(0.55))
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: 112, alignment: .bottom)
                .padding(.top, 8)

                if !s.topMove.isEmpty {
                    HStack(spacing: 8) {
                        Image(systemName: "flame.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Color(red: 1.0, green: 0.62, blue: 0.42))
                        Text("本月最常练 \(s.topMove) · \(s.topMoveSets) 组")
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundStyle(.white.opacity(0.92))
                            .lineLimit(1)
                    }
                    .padding(.top, 14)
                }

                Spacer(minLength: 0)

                Text("Persist · 本机记录，不含模拟数据")
                    .font(.system(size: 9))
                    .foregroundStyle(.white.opacity(0.4))
            }
            .padding(22)
        }
    }

    private func stat(_ v: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(v)
                .font(.system(size: 20, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .monospacedDigit()
            Text(label)
                .font(.system(size: 9.5))
                .foregroundStyle(.white.opacity(0.55))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct PRShareCardContent: View {
    let s: TWPRShareSnapshot

    var body: some View {
        ZStack {
            LinearGradient(colors: [
                Color(red: 0.10, green: 0.09, blue: 0.20),
                Color(red: 0.36, green: 0.18, blue: 0.54),
                Color(red: 0.82, green: 0.36, blue: 0.62)
            ], startPoint: .topLeading, endPoint: .bottomTrailing)

            Circle()
                .fill(Color(red: 1.0, green: 0.55, blue: 0.76).opacity(0.38))
                .frame(width: 240, height: 240)
                .blur(radius: 70)
                .offset(x: 130, y: -200)

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Image(systemName: "trophy.fill")
                        .font(.system(size: 12, weight: .bold))
                    Text("Persist · 个人纪录榜")
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                    Spacer()
                }
                .foregroundStyle(.white.opacity(0.92))

                Text(s.title)
                    .font(.system(size: 28, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.top, 14)

                Text(s.subtitle)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.7))
                    .padding(.top, 5)

                Rectangle()
                    .fill(.white.opacity(0.16))
                    .frame(height: 0.7)
                    .padding(.vertical, 14)

                if s.rows.isEmpty {
                    Text("做完一组带重量的正式训练，这里会记下你的第一个纪录。")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white.opacity(0.72))
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    VStack(spacing: 10) {
                        ForEach(s.rows) { row in
                            HStack(alignment: .center, spacing: 9) {
                                Text("\(row.rank)")
                                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                                    .foregroundStyle(.white)
                                    .frame(width: 24, height: 24)
                                    .background {
                                        Circle().fill(row.rank == 1
                                                      ? Color(red: 0.98, green: 0.75, blue: 0.14).opacity(0.9)
                                                      : Color.white.opacity(0.14))
                                    }
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(row.move)
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                    Text("最佳 \(row.best) · 最大 \(row.heaviest) · \(row.sets) 组")
                                        .font(.system(size: 9.5, weight: .medium))
                                        .foregroundStyle(.white.opacity(0.62))
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.78)
                                }
                                Spacer(minLength: 4)
                                VStack(alignment: .trailing, spacing: 1) {
                                    Text(row.e1rm)
                                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                                        .foregroundStyle(Color(red: 0.82, green: 0.72, blue: 1.0))
                                        .monospacedDigit()
                                    Text("估算 1RM")
                                        .font(.system(size: 8))
                                        .foregroundStyle(.white.opacity(0.48))
                                }
                            }
                        }
                    }
                }

                Spacer(minLength: 0)

                Text("1RM 为 Epley 估算，只统计有重量的正式组；Persist 本机记录")
                    .font(.system(size: 8.5))
                    .foregroundStyle(.white.opacity(0.42))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(22)
        }
    }
}