import SwiftUI
import UIKit

/// 3.114：从训练日历的某一天点进来，查看当天所有训练记录，并可继续点进详情。
struct HistoryDayTarget: Identifiable, Equatable {
    let date: String
    var id: String { date }
}

struct DaySessionsSheet: View {
    @EnvironmentObject private var store: TWStore
    @Environment(\.dismiss) private var dismiss
    let target: HistoryDayTarget

    @State private var detail: SessionLog?

    private var sessions: [SessionLog] {
        store.sessions.filter { $0.date == target.date }
            .sorted { $0.id.uuidString < $1.id.uuidString }
    }

    private var dateTitle: String {
        let p = target.date.split(separator: "-")
        guard p.count == 3, let m = Int(p[1]), let d = Int(p[2]) else { return target.date }
        return "\(m) 月 \(d) 日训练"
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
                                Image(systemName: "calendar.circle.fill")
                                    .font(.tw(19, .bold))
                                    .foregroundStyle(TWColor.purple)
                                Text(dateTitle)
                                    .font(.tw(24, .heavy))
                                    .foregroundStyle(TWColor.ink)
                                    .accessibilityIdentifier("historyDayTitle")
                            }
                            Text(sessions.isEmpty
                                 ? "这一天没有训练记录"
                                 : "\(sessions.count) 次训练 · \(sessions.reduce(0) { $0 + $1.sets }) 组")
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
                        .accessibilityLabel("关闭当天训练")
                        .accessibilityIdentifier("historyDayClose")
                    }

                    if sessions.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "moon.zzz")
                                .font(.tw(26, .light))
                                .foregroundStyle(TWColor.ink3)
                            Text("这一天是休息日")
                                .font(.tw(15, .bold))
                                .foregroundStyle(TWColor.ink)
                            Text("没有保存的训练记录。休息也是训练的一部分，明天继续。")
                                .font(.tw(11.5))
                                .foregroundStyle(TWColor.ink3)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 28)
                        .padding(.horizontal, 18)
                        .twGlass(radius: 18)
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("historyDayEmpty")
                    } else {
                        ForEach(Array(sessions.enumerated()), id: \.element.id) { pair in
                            rowCard(index: pair.offset, session: pair.element)
                        }
                    }

                    Text("点任意一次训练可以看逐组明细、修改备注或生成成绩单。")
                        .font(.tw(10.5))
                        .foregroundStyle(TWColor.ink3)
                        .padding(.bottom, 24)
                }
                .padding(.horizontal, 18)
            }
        }
        .sheet(item: $detail) { s in
            SessionDetailSheet(session: s)
                .environmentObject(store)
                .presentationDetents([.large])
                .presentationCornerRadius(28)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("historyDaySheet")
    }

    private func rowCard(index: Int, session s: SessionLog) -> some View {
        Button {
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            detail = s
        } label: {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(s.day.isEmpty ? "训练" : s.day)
                        .font(.tw(14.5, .bold))
                        .foregroundStyle(TWColor.ink)
                        .lineLimit(1)
                    Text(s.plan)
                        .font(.tw(10.5, .medium))
                        .foregroundStyle(TWColor.ink3)
                        .lineLimit(1)
                    Text("\(s.sets) 组 · \(s.minutes) 分钟 · \(Int(store.trainingTonnageValue(of: s))) kg")
                        .font(.tw(10))
                        .foregroundStyle(TWColor.ink3)
                        .lineLimit(1)
                        .monospacedDigit()
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.tw(10, .bold))
                    .foregroundStyle(TWColor.ink3.opacity(0.7))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .twGlass(radius: 16)
        }
        .buttonStyle(.twQuiet)
        .accessibilityIdentifier("historyDayRow-\(index)")
    }
}