import SwiftUI
import UIKit
import Foundation

/// 年度回顾：把这一年的训练、体重、习惯压成一张能存相册的长图。
struct YearReviewPage: View {
    @EnvironmentObject var store: TWStore
    @Environment(\.dismiss) private var dismiss

    @State private var cardMsg: String? = nil
    @State private var appeared = false

    private let year = Calendar.current.component(.year, from: Date())
    private var prefix: String { "\(year)-" }

    private var yearSessions: [SessionLog] {
        store.sessions.filter { $0.date.hasPrefix(prefix) }
    }

    private var totalSets: Int { yearSessions.reduce(0) { $0 + $1.sets } }
    private var totalMins: Int { yearSessions.reduce(0) { $0 + $1.minutes } }
    private var totalTonnage: Double { yearSessions.reduce(0) { $0 + ($1.tonnage ?? 0) } }
    private var trainDays: Int { Set(yearSessions.map { $0.date }).count }

    private var topMove: String {
        var counter: [String: Int] = [:]
        for s in yearSessions {
            if let records = s.records {
                for r in records where r.warmup != true {
                    counter[r.move, default: 0] += 1
                }
            } else {
                for m in s.moveNames ?? [] { counter[m, default: 0] += 1 }
            }
        }
        return counter.max { $0.value < $1.value }?.key ?? "还没有记录"
    }

    private var bestMonth: String {
        var counter: [Int: Int] = [:]
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        for s in yearSessions {
            guard let d = f.date(from: s.date) else { continue }
            counter[Calendar.current.component(.month, from: d), default: 0] += s.sets
        }
        guard let top = counter.max(by: { $0.value < $1.value }), top.value > 0 else { return "—" }
        return "\(top.key) 月"
    }

    private var weightText: String {
        let logs = store.weightLogs.filter { $0.id.hasPrefix(prefix) }.sorted { $0.id < $1.id }
        guard let first = logs.first, let last = logs.last, logs.count >= 2 else { return "记录不足" }
        let d = last.kg - first.kg
        if abs(d) < 0.05 { return "基本没变" }
        return String(format: "%@%.1f kg", d > 0 ? "+" : "", d)
    }

    private var longestStreak: Int {
        let days = Set(yearSessions.map { $0.date }).sorted()
        guard !days.isEmpty else { return 0 }
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        var best = 1
        var run = 1
        for i in 1..<days.count {
            guard let prev = f.date(from: days[i - 1]), let cur = f.date(from: days[i]) else { continue }
            let gap = Calendar.current.dateComponents([.day], from: prev, to: cur).day ?? 0
            if gap == 1 {
                run += 1
                best = max(best, run)
            } else {
                run = 1
            }
        }
        return best
    }

    private var snapshot: YearSnapshot {
        YearSnapshot(year: year,
                     days: trainDays,
                     sets: totalSets,
                     mins: totalMins,
                     tonnage: totalTonnage,
                     topMove: topMove,
                     bestMonth: bestMonth,
                     weight: weightText,
                     streak: longestStreak)
    }

    var body: some View {
        ZStack {
            AuroraBG()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(verbatim: "\(year) 年度回顾")
                                .font(.tw(26, .heavy, .rounded))
                                .foregroundStyle(TWColor.ink)
                            Text("只算本机记录，不补模拟数据")
                                .font(TWFont.caption)
                                .foregroundStyle(TWColor.ink3)
                        }
                        Spacer()
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.tw(13, .bold))
                                .foregroundStyle(TWColor.ink2)
                                .frame(width: 34, height: 34)
                                .background { Circle().fill(TWColor.glass(0.6)) }
                        }
                        .buttonStyle(.twQuiet)
                    }

                    bigCard

                    HStack(spacing: 10) {
                        smallStat("\(trainDays)", "训练天数", TWColor.mint)
                        smallStat("\(longestStreak)", "最长连练", TWColor.amber)
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        infoRow("练得最多的动作", topMove)
                        divider
                        infoRow("最猛的一个月", bestMonth)
                        divider
                        infoRow("体重变化", weightText)
                        divider
                        infoRow("总训练时长", "\(totalMins / 60) 小时 \(totalMins % 60) 分")
                    }
                    .padding(16)
                    .twGlass()

                    Button {
                        saveCard()
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "square.and.arrow.down")
                                .font(.tw(15, .bold))
                            Text(cardMsg ?? "生成年度长图")
                                .font(.tw(15.5, .bold))
                        }
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .background {
                            RoundedRectangle(cornerRadius: 17, style: .continuous)
                                .fill(LinearGradient(colors: [TWColor.pink, TWColor.purple],
                                                     startPoint: .leading, endPoint: .trailing))
                        }
                    }
                    .buttonStyle(.twQuiet)
                    .disabled(cardMsg != nil)

                    Text("长图会存进相簿，可以直接发朋友圈。")
                        .font(TWFont.micro)
                        .foregroundStyle(TWColor.ink3)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.bottom, 20)
                }
                .padding(18)
                .opacity(appeared ? 1 : 0)
                .offset(y: appeared ? 0 : 10)
            }
        }
        .onAppear { withAnimation(.easeOut(duration: 0.35)) { appeared = true } }
    }

    private var bigCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("这一年，你练了")
                .font(.tw(13, .semibold))
                .foregroundStyle(TWColor.ink2)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(totalSets)")
                    .font(.tw(52, .heavy, .rounded))
                    .foregroundStyle(TWColor.purple)
                    .monospacedDigit()
                Text("组")
                    .font(.tw(15, .bold))
                    .foregroundStyle(TWColor.ink3)
            }
            HStack(spacing: 0) {
                statCell("\(trainDays)", "天")
                statCell("\(Int(totalTonnage))", "kg 容量")
                statCell("\(totalMins / 60)", "小时")
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .twGlass()
    }

    private func statCell(_ v: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(v)
                .font(.tw(19, .heavy, .rounded))
                .foregroundStyle(TWColor.ink)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.tw(10.5))
                .foregroundStyle(TWColor.ink3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func smallStat(_ v: String, _ label: String, _ tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(v)
                .font(.tw(24, .heavy, .rounded))
                .foregroundStyle(tint)
                .monospacedDigit()
            Text(label)
                .font(TWFont.micro)
                .foregroundStyle(TWColor.ink3)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .twGlass(radius: 16)
    }

    private func infoRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
                .font(.tw(13))
                .foregroundStyle(TWColor.ink2)
            Spacer()
            Text(value)
                .font(.tw(13.5, .semibold))
                .foregroundStyle(TWColor.ink)
                .lineLimit(1)
        }
    }

    private var divider: some View {
        Rectangle().fill(TWColor.ink3.opacity(0.12)).frame(height: 0.7)
    }

    @MainActor
    private func saveCard() {
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        guard let img = TWYearCard.render(snapshot) else {
            cardMsg = "渲染失败"
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { cardMsg = nil }
            return
        }
        TWShareCard.save(img) { ok in
            cardMsg = ok ? "已存进相簿" : "没存成，去设置给相册权限"
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { cardMsg = nil }
        }
    }
}

// MARK: - 年度长图

struct YearSnapshot {
    var year: Int
    var days: Int
    var sets: Int
    var mins: Int
    var tonnage: Double
    var topMove: String
    var bestMonth: String
    var weight: String
    var streak: Int
}

enum TWYearCard {
    @MainActor
    static func render(_ s: YearSnapshot) -> UIImage? {
        let card = YearCardContent(s: s).frame(width: 340, height: 600)
        let r = ImageRenderer(content: card)
        r.scale = 3
        return r.uiImage
    }
}

struct YearCardContent: View {
    let s: YearSnapshot

    var body: some View {
        ZStack {
            LinearGradient(colors: [
                Color(red: 0.12, green: 0.08, blue: 0.22),
                Color(red: 0.42, green: 0.18, blue: 0.52),
                Color(red: 0.86, green: 0.35, blue: 0.60)
            ], startPoint: .topLeading, endPoint: .bottomTrailing)

            Circle()
                .fill(Color(red: 1.0, green: 0.55, blue: 0.75).opacity(0.42))
                .frame(width: 240, height: 240)
                .blur(radius: 70)
                .offset(x: 130, y: -210)

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Image(systemName: "bolt.heart.fill")
                        .font(.system(size: 12, weight: .bold))
                    Text("Persist · 年度回顾")
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                    Spacer()
                }
                .foregroundStyle(.white.opacity(0.9))

                Text(verbatim: "\(s.year)")
                    .font(.system(size: 64, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white.opacity(0.16))
                    .padding(.top, 2)

                Text("这一年，你练了 \(s.sets) 组")
                    .font(.system(size: 24, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.top, -20)
                    .fixedSize(horizontal: false, vertical: true)

                Text("\(s.days) 天到场 · \(Int(s.tonnage)) kg 总容量 · \(s.mins / 60) 小时")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.75))
                    .padding(.top, 6)

                Rectangle()
                    .fill(.white.opacity(0.18))
                    .frame(height: 0.7)
                    .padding(.vertical, 18)

                HStack(spacing: 0) {
                    stat("\(s.days)", "训练天数")
                    stat("\(s.streak)", "最长连练")
                    stat("\(s.sets)", "总组数")
                }

                VStack(alignment: .leading, spacing: 10) {
                    line("练得最多", s.topMove)
                    line("最猛一个月", s.bestMonth)
                    line("体重变化", s.weight)
                }
                .padding(.top, 22)

                Spacer(minLength: 0)

                Text("把训练变成习惯，剩下的交给时间。")
                    .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.9))

                HStack(spacing: 5) {
                    Image(systemName: "iphone")
                        .font(.system(size: 9))
                    Text("本机记录，不含模拟数据")
                        .font(.system(size: 9))
                }
                .foregroundStyle(.white.opacity(0.4))
                .padding(.top, 8)
            }
            .padding(22)
        }
    }

    private func stat(_ v: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(v)
                .font(.system(size: 20, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(label)
                .font(.system(size: 9))
                .foregroundStyle(.white.opacity(0.55))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func line(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.55))
            Spacer()
            Text(value)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
        }
    }
}
