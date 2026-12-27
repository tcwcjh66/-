import SwiftUI
import UIKit

/// 3.113：月度训练报告。按月汇总训练次数、组数、吨位、时长、每周分布与最常练动作。
struct MonthlyReportSheet: View {
    @EnvironmentObject private var store: TWStore
    @Environment(\.dismiss) private var dismiss

    @State private var monthKey: String
    @State private var moveDetail: MoveHistoryTarget?
    @State private var shareImg: UIImage?
    @State private var cardMsg: String?

    init() {
        let todayKey = String(DateFormatter.twDay.string(from: Date()).prefix(7))
        var initial = todayKey
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-twMonthlyReportMonth"), i + 1 < args.count {
            let raw = args[i + 1]
            if TWMonthlyReportBuilder.parseMonth(raw) != nil { initial = raw }
        }
        _monthKey = State(initialValue: initial)
    }

    private var inputs: [TWTrainingCompareInput] {
        store.trainingCompareInputs()
    }

    /// 有记录的月份 + 当前月，新的在前；用一个固定锚点避免切换时列表跳动。
    private var months: [String] {
        let current = String(DateFormatter.twDay.string(from: Date()).prefix(7))
        var list = TWMonthlyReportBuilder.months(from: inputs)
        if !list.contains(current) { list.append(current) }
        if !list.contains(monthKey) { list.append(monthKey) }
        return Array(Set(list)).sorted(by: >)
    }

    private var report: TWMonthlyReport {
        TWMonthlyReportBuilder.build(from: inputs, monthKey: monthKey)
    }

    private var olderMonth: String? {
        guard let idx = months.firstIndex(of: monthKey), idx + 1 < months.count else { return nil }
        return months[idx + 1]
    }

    private var newerMonth: String? {
        guard let idx = months.firstIndex(of: monthKey), idx > 0 else { return nil }
        return months[idx - 1]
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

                    header
                    monthSwitcher
                    if report.sessions > 0 { shareRow }

                    if report.sessions == 0 {
                        emptyMonthCard
                    } else {
                        heroCard
                        metricsGrid
                        weekChartCard
                        topMoveCard
                    }

                    Text("按自然月统计；正式组与吨位不计热身，旧记录缺少逐组明细时最常练动作按“无明细”处理。")
                        .font(.tw(10.5))
                        .foregroundStyle(TWColor.ink3)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.bottom, 24)
                }
                .padding(.horizontal, 18)
            }
        }
        .sheet(item: $moveDetail) { target in
            MoveHistorySheet(move: target.name)
                .environmentObject(store)
                .presentationDetents([.large])
                .presentationCornerRadius(28)
        }
        .onAppear { refreshShareImage() }
        .onChange(of: report) { _, _ in refreshShareImage() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("monthlyReportSheet")
    }

    private var shareRow: some View {
        HStack(spacing: 10) {
            Button {
                saveCard()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: cardMsg == nil ? "square.and.arrow.down" : "checkmark.circle.fill")
                        .font(.tw(12.5, .bold))
                    Text(cardMsg ?? "存到相册")
                        .font(.tw(13.5, .bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(LinearGradient(colors: [TWColor.purple, TWColor.violet],
                                             startPoint: .leading, endPoint: .trailing))
                }
            }
            .buttonStyle(.twQuiet)
            .accessibilityIdentifier("monthlySaveCard")

            if let img = shareImg {
                ShareLink(item: Image(uiImage: img),
                          preview: SharePreview("Persist 训练月报", image: Image(uiImage: img))) {
                    HStack(spacing: 6) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.tw(12.5, .bold))
                        Text("分享长图")
                            .font(.tw(13.5, .bold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                    .foregroundStyle(TWColor.purple)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(TWColor.purple.opacity(0.12))
                    }
                }
                .buttonStyle(.twQuiet)
                .accessibilityIdentifier("monthlyShareCard")
            }
        }
    }

    @MainActor
    private func refreshShareImage() {
        guard report.sessions > 0 else {
            shareImg = nil
            return
        }
        shareImg = TWMonthCard.render(TWInsightShare.month(report))
    }

    @MainActor
    private func saveCard() {
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        guard report.sessions > 0 else { return }
        guard let img = shareImg ?? TWMonthCard.render(TWInsightShare.month(report)) else {
            cardMsg = "渲染失败"
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { cardMsg = nil }
            return
        }
        shareImg = img
        TWShareCard.save(img) { ok in
            cardMsg = ok ? "已存进相簿" : "没存成，去设置给相册权限"
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { cardMsg = nil }
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 7) {
                    Image(systemName: "chart.bar.doc.horizontal.fill")
                        .font(.tw(19, .bold))
                        .foregroundStyle(TWColor.blue)
                    Text("训练月报")
                        .font(.tw(26, .heavy))
                        .foregroundStyle(TWColor.ink)
                        .accessibilityIdentifier("monthlyReportHeading")
                }
                Text("看清楚这个月练了多少、比上月进步多少")
                    .font(.tw(11.5))
                    .foregroundStyle(TWColor.ink3)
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
            .accessibilityLabel("关闭训练月报")
            .accessibilityIdentifier("monthlyReportClose")
        }
    }

    private var monthSwitcher: some View {
        HStack(spacing: 10) {
            Button {
                guard let m = olderMonth else { return }
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                withAnimation(.snappy(duration: 0.2)) { monthKey = m }
            } label: {
                Image(systemName: "chevron.left")
                    .font(.tw(12, .bold))
                    .foregroundStyle(olderMonth == nil ? TWColor.ink3.opacity(0.35) : TWColor.ink2)
                    .frame(width: 34, height: 34)
                    .background { Circle().fill(TWColor.glass(0.5)) }
            }
            .buttonStyle(.twQuiet)
            .disabled(olderMonth == nil)
            .accessibilityLabel("上个月")
            .accessibilityIdentifier("monthlyReportPrev")

            Text(report.title)
                .font(.tw(15, .bold))
                .foregroundStyle(TWColor.ink)
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("monthlyReportTitle")

            Button {
                guard let m = newerMonth else { return }
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                withAnimation(.snappy(duration: 0.2)) { monthKey = m }
            } label: {
                Image(systemName: "chevron.right")
                    .font(.tw(12, .bold))
                    .foregroundStyle(newerMonth == nil ? TWColor.ink3.opacity(0.35) : TWColor.ink2)
                    .frame(width: 34, height: 34)
                    .background { Circle().fill(TWColor.glass(0.5)) }
            }
            .buttonStyle(.twQuiet)
            .disabled(newerMonth == nil)
            .accessibilityLabel("下个月")
            .accessibilityIdentifier("monthlyReportNext")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .twGlass(radius: 16)
    }

    private var heroCard: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(report.sessions) 次训练")
                    .font(.tw(24, .heavy))
                    .foregroundStyle(TWColor.ink)
                    .monospacedDigit()
                Text("\(report.activeDays) 天有训练 · 平均每次 \(report.averageSets) 组 / \(report.averageMinutes) 分钟")
                    .font(.tw(11))
                    .foregroundStyle(TWColor.ink3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 3) {
                Text(report.tonnageDeltaText)
                    .font(.tw(10.5, .heavy))
                    .foregroundStyle(TWColor.mint)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background { Capsule().fill(TWColor.mint.opacity(0.11)) }
                Text("吨位环比")
                    .font(.tw(8.5, .semibold))
                    .foregroundStyle(TWColor.ink3)
            }
        }
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .twGlass(radius: 20)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("monthlyReportHero")
    }

    private var metricsGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10),
                            GridItem(.flexible(), spacing: 10)], spacing: 10) {
            metricCard(title: "训练次数", value: "\(report.sessions)", unit: "次",
                       note: report.sessionsDeltaText, tint: TWColor.purple,
                       id: "monthlyReportSessions")
            metricCard(title: "正式组", value: "\(report.sets)", unit: "组",
                       note: report.setsDeltaText, tint: TWColor.mint,
                       id: "monthlyReportSets")
            metricCard(title: "总吨位", value: tonnageValue, unit: tonnageUnit,
                       note: report.tonnageDeltaText, tint: TWColor.coral,
                       id: "monthlyReportTonnage")
            metricCard(title: "训练时长", value: "\(report.minutes)", unit: "分",
                       note: report.minutesDeltaText, tint: TWColor.blue,
                       id: "monthlyReportMinutes")
        }
    }

    private var tonnageValue: String {
        report.tonnage >= 10000 ? String(format: "%.1f", report.tonnage / 1000) : "\(Int(report.tonnage))"
    }

    private var tonnageUnit: String {
        report.tonnage >= 10000 ? "t" : "kg"
    }

    private func metricCard(title: String, value: String, unit: String, note: String,
                            tint: Color, id: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.tw(10.5, .semibold))
                .foregroundStyle(TWColor.ink3)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(value)
                    .font(.tw(22, .heavy))
                    .foregroundStyle(tint)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(unit)
                    .font(.tw(9.5, .semibold))
                    .foregroundStyle(TWColor.ink3)
            }
            Text(note)
                .font(.tw(9.5, .semibold))
                .foregroundStyle(TWColor.ink3)
                .lineLimit(1)
                .minimumScaleFactor(0.72)
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .twGlass(radius: 16)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(id)
    }

    private var weekChartCard: some View {
        let maxSets = max(1, report.weeks.map(\.sets).max() ?? 1)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("每周训练量")
                    .font(.tw(14.5, .bold))
                    .foregroundStyle(TWColor.ink)
                Spacer()
                Text("按自然周 · 单位 组")
                    .font(.tw(9.5, .semibold))
                    .foregroundStyle(TWColor.ink3)
            }
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(report.weeks) { bar in
                    let h = bar.sets > 0
                        ? max(8, CGFloat(bar.sets) / CGFloat(maxSets) * 76)
                        : 3
                    VStack(spacing: 4) {
                        Text(bar.sets > 0 ? "\(bar.sets)" : "—")
                            .font(.tw(9.5, .bold))
                            .foregroundStyle(bar.sets > 0 ? TWColor.ink2 : TWColor.ink3)
                            .monospacedDigit()
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(bar.sets > 0
                                  ? AnyShapeStyle(LinearGradient(colors: [TWColor.purple, TWColor.violet],
                                                                 startPoint: .top, endPoint: .bottom))
                                  : AnyShapeStyle(TWColor.ink3.opacity(0.14)))
                            .frame(height: h)
                        Text(bar.label)
                            .font(.tw(8))
                            .foregroundStyle(TWColor.ink3)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("\(bar.label)，\(bar.sessions) 次训练，\(bar.sets) 组")
                    .accessibilityIdentifier("monthlyWeekBar-\(bar.index)")
                }
            }
            .frame(height: 126, alignment: .bottom)
        }
        .padding(14)
        .twGlass(radius: 18)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("monthlyReportWeekChart")
    }

    private var topMoveCard: some View {
        Button {
            guard !report.topMove.isEmpty else { return }
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            moveDetail = MoveHistoryTarget(name: report.topMove)
        } label: {
            HStack(alignment: .center, spacing: 10) {
                ZStack {
                    Circle()
                        .fill(TWColor.purple.opacity(0.14))
                        .frame(width: 34, height: 34)
                    Image(systemName: "flame.fill")
                        .font(.tw(14, .bold))
                        .foregroundStyle(TWColor.coral)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("本月最常练")
                        .font(.tw(10.5, .semibold))
                        .foregroundStyle(TWColor.ink3)
                    if report.topMove.isEmpty {
                        Text("旧记录没有逐组明细，这个月暂时算不出最常练动作")
                            .font(.tw(11.5, .semibold))
                            .foregroundStyle(TWColor.ink2)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text(report.topMove)
                            .font(.tw(15, .bold))
                            .foregroundStyle(TWColor.ink)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 4)
                if !report.topMove.isEmpty {
                    Text("\(report.topMoveSets) 组")
                        .font(.tw(11, .heavy))
                        .foregroundStyle(TWColor.purple)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background { Capsule().fill(TWColor.purple.opacity(0.11)) }
                        .monospacedDigit()
                    Image(systemName: "chevron.right")
                        .font(.tw(10, .bold))
                        .foregroundStyle(TWColor.ink3.opacity(0.7))
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .twGlass(radius: 18)
        }
        .buttonStyle(.twQuiet)
        .disabled(report.topMove.isEmpty)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(report.topMove.isEmpty
                            ? "本月最常练，暂无逐组明细"
                            : "本月最常练 \(report.topMove)，\(report.topMoveSets) 组，查看动作历史")
        .accessibilityIdentifier("monthlyReportTopMove")
    }

    private var emptyMonthCard: some View {
        VStack(spacing: 9) {
            Image(systemName: "calendar.badge.minus")
                .font(.tw(28, .light))
                .foregroundStyle(TWColor.ink3)
            Text("这个月还没有训练记录")
                .font(.tw(15, .bold))
                .foregroundStyle(TWColor.ink)
            Text(olderMonth == nil
                 ? "点上方月份箭头可以查看更早的记录。"
                 : "点上方月份箭头切到上个月，或者回训练页开练。")
                .font(.tw(11.5))
                .foregroundStyle(TWColor.ink3)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .padding(.horizontal, 18)
        .twGlass(radius: 18)
        .accessibilityIdentifier("monthlyReportEmpty")
    }
}