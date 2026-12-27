import SwiftUI
import UIKit

/// 3.114：多方案效果对比。把每个方案的实际训练次数、吨位、平均组数/时长、近 30 天活跃度和跳过动作数摆在一起。
struct PlanCompareSheet: View {
    @EnvironmentObject private var store: TWStore
    @Environment(\.dismiss) private var dismiss

    private var stats: [TWPlanStats] { store.planComparisonStats() }
    private var badges: [String: [String]] { TWPlanCompare.badges(stats) }
    private var currentName: String {
        let plans = store.allPlans
        guard plans.indices.contains(store.planPick) else { return "" }
        return plans[store.planPick].name
    }

    var body: some View {
        ZStack {
            AuroraBG()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    Capsule()
                        .fill(TWColor.ink3.opacity(0.35))
                        .frame(width: 34, height: 4)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 8)

                    HStack(alignment: .top, spacing: 8) {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 7) {
                                Image(systemName: "chart.bar.xaxis")
                                    .font(.tw(19, .bold))
                                    .foregroundStyle(TWColor.blue)
                                Text("多方案效果对比")
                                    .font(.tw(24, .heavy))
                                    .foregroundStyle(TWColor.ink)
                                    .accessibilityIdentifier("planCompareTitle")
                            }
                            Text("按历史记录统计每个方案的真实完成情况，样本少时只看趋势")
                                .font(.tw(11.5))
                                .foregroundStyle(TWColor.ink3)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 4)
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.tw(13, .bold))
                                .foregroundStyle(TWColor.ink3)
                                .frame(width: 34, height: 34)
                                .background { Circle().fill(TWColor.glass(0.5)) }
                        }
                        .buttonStyle(.twQuiet)
                        .accessibilityLabel("关闭方案对比")
                        .accessibilityIdentifier("planCompareClose")
                    }

                    if stats.allSatisfy({ $0.sessions == 0 }) {
                        VStack(spacing: 8) {
                            Image(systemName: "chart.bar")
                                .font(.tw(26, .light))
                                .foregroundStyle(TWColor.ink3)
                            Text("还没有可对比的训练记录")
                                .font(.tw(15, .bold))
                                .foregroundStyle(TWColor.ink)
                            Text("用任意方案练完一次并结算，这里就会开始累计该方案的次数、吨位与节奏。")
                                .font(.tw(11.5))
                                .foregroundStyle(TWColor.ink3)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 26)
                        .padding(.horizontal, 18)
                        .twGlass(radius: 18)
                        .accessibilityIdentifier("planCompareEmpty")
                    }

                    ForEach(Array(stats.enumerated()), id: \.element.id) { pair in
                        statCard(index: pair.offset, stat: pair.element)
                    }

                    Text("只统计本机已结算训练；跳过动作数来自训练结算时的记录。不同方案难度不同，对比只作选方案参考。")
                        .font(.tw(10.5))
                        .foregroundStyle(TWColor.ink3)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.bottom, 24)
                }
                .padding(.horizontal, 18)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("planCompareSheet")
    }

    private func statCard(index: Int, stat s: TWPlanStats) -> some View {
        let tags = badges[s.name] ?? []
        let isCurrent = s.name == currentName
        let planIdx = store.allPlans.firstIndex(where: { $0.name == s.name })
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(s.name)
                            .font(.tw(14.5, .bold))
                            .foregroundStyle(TWColor.ink)
                            .lineLimit(1)
                        if isCurrent {
                            Text("当前")
                                .font(.tw(8.5, .heavy))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background { Capsule().fill(TWColor.purple) }
                        }
                    }
                    Text("\(s.tag) · \(s.daysPerWeek) 天/周 · 最近 \(s.lastDate.isEmpty ? "未练" : s.lastDateShort)")
                        .font(.tw(10))
                        .foregroundStyle(TWColor.ink3)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                if let idx = planIdx, !isCurrent {
                    Button {
                        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                        withAnimation(.snappy(duration: 0.2)) { store.setPlan(idx, day: 0) }
                        dismiss()
                    } label: {
                        Text("切到这套")
                            .font(.tw(10.5, .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 6)
                            .background { Capsule().fill(TWColor.purple) }
                    }
                    .buttonStyle(.twQuiet)
                    .accessibilityIdentifier("planCompareUse-\(index)")
                }
            }

            if !tags.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        ForEach(tags, id: \.self) { t in
                            Text(t)
                                .font(.tw(9.5, .bold))
                                .foregroundStyle(TWColor.amber)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background { Capsule().fill(TWColor.amber.opacity(0.12)) }
                        }
                    }
                }
            }

            HStack(spacing: 0) {
                metric("\(s.sessions)", "次训练")
                metric(s.tonnage > 0 ? s.tonnageText : "—", "总吨位")
                metric(s.sessions > 0 ? "\(s.avgSets)" : "—", "平均组数")
                metric(s.sessions > 0 ? "\(s.avgMinutes)" : "—", "平均分钟")
            }

            HStack(spacing: 10) {
                Text("近 30 天 \(s.sessions30) 次 · \(Int(s.tonnage30)) kg")
                    .font(.tw(10, .semibold))
                    .foregroundStyle(TWColor.blue)
                Spacer(minLength: 0)
                if s.skipped > 0 {
                    Text("跳过 \(s.skipped) 个动作")
                        .font(.tw(10, .semibold))
                        .foregroundStyle(TWColor.coral)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .twGlass(radius: 18)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("planCompareRow-\(index)")
    }

    private func metric(_ v: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(v)
                .font(.tw(16, .heavy))
                .foregroundStyle(TWColor.ink)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.72)
            Text(label)
                .font(.tw(9.5))
                .foregroundStyle(TWColor.ink3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}