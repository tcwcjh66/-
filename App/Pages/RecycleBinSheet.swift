import SwiftUI
import UIKit

/// 3.112：最近删除的训练记录回收站。保留 7 天，可逐条恢复；恢复后 PR 同步重算。
struct RecycleBinSheet: View {
    @EnvironmentObject private var store: TWStore
    @Environment(\.dismiss) private var dismiss
    @State private var confirmClear = false
    @State private var restoredName: String? = nil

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

                    HStack(alignment: .top, spacing: 10) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("最近删除")
                                .font(.tw(26, .heavy))
                                .foregroundStyle(TWColor.ink)
                                .accessibilityIdentifier("recycleTitle")
                            Text("保留 7 天 · 恢复后组数与相关动作 PR 会自动重算")
                                .font(.tw(11.5))
                                .foregroundStyle(TWColor.ink3)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 8)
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
                        .accessibilityLabel("关闭最近删除")
                        .accessibilityIdentifier("recycleClose")
                    }

                    if let name = restoredName {
                        HStack(spacing: 8) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(TWColor.mint)
                            Text("已恢复「\(name)」到训练记录")
                                .font(.tw(12, .semibold))
                                .foregroundStyle(TWColor.ink)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .twGlass(radius: 14)
                        .accessibilityIdentifier("recycleRestoredBanner")
                    }

                    if store.deletedSessions.isEmpty {
                        emptyCard
                    } else {
                        ForEach(Array(store.deletedSessions.enumerated()), id: \.element.id) { pair in
                            rowCard(pair.element, index: pair.offset)
                        }

                        Button(role: .destructive) {
                            confirmClear = true
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "trash")
                                Text("清空最近删除")
                            }
                            .font(.tw(12.5, .semibold))
                            .foregroundStyle(TWColor.coral)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                        }
                        .buttonStyle(.twQuiet)
                        .accessibilityIdentifier("recycleClearButton")
                    }

                    Text("删除超过 7 天后会自动清理；清空后无法恢复。")
                        .font(.tw(10.5))
                        .foregroundStyle(TWColor.ink3)
                        .padding(.bottom, 24)
                }
                .padding(.horizontal, 18)
            }
        }
        .confirmationDialog("清空最近删除？", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("全部清空", role: .destructive) {
                store.clearDeletedSessions()
                restoredName = nil
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("清空后这些训练记录无法再恢复。")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("recycleBinSheet")
    }

    private var emptyCard: some View {
        VStack(spacing: 8) {
            Image(systemName: "clock.arrow.circlepath")
                .font(.tw(24, .bold))
                .foregroundStyle(TWColor.ink3)
            Text("最近删除是空的")
                .font(.tw(14, .bold))
                .foregroundStyle(TWColor.ink)
            Text("在训练详情里删除记录后，会先放到这里保留 7 天。")
                .font(.tw(11.5))
                .foregroundStyle(TWColor.ink3)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 26)
        .padding(.horizontal, 16)
        .twGlass(radius: 18)
        .accessibilityIdentifier("recycleEmptyState")
    }

    private func rowCard(_ item: TWDeletedSession, index: Int) -> some View {
        let s = item.session
        return VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(s.plan.isEmpty ? "自由训练" : s.plan) · \(s.day.isEmpty ? "训练" : s.day)")
                        .font(.tw(13.5, .bold))
                        .foregroundStyle(TWColor.ink)
                        .lineLimit(1)
                    Text("\(s.date) · \(s.sets) 组 · \(s.minutes) 分\(s.tonnage.map { " · \(Int($0)) kg" } ?? "")")
                        .font(.tw(10.5))
                        .foregroundStyle(TWColor.ink3)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                Spacer(minLength: 4)
                Text(agoText(item.deletedAt))
                    .font(.tw(9.5, .semibold))
                    .foregroundStyle(TWColor.ink3)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background { Capsule().fill(TWColor.glass(0.45)) }
            }

            HStack(spacing: 8) {
                Button {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    withAnimation(.snappy(duration: 0.2)) {
                        if store.restoreDeletedSession(id: item.id) {
                            restoredName = s.date
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.uturn.backward")
                        Text("恢复到训练记录")
                    }
                    .font(.tw(12.5, .bold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(LinearGradient(colors: [TWColor.purple, TWColor.violet],
                                                 startPoint: .topLeading,
                                                 endPoint: .bottomTrailing))
                    }
                }
                .buttonStyle(.twQuiet)
                .accessibilityIdentifier("recycleRestore-\(index)")
            }
        }
        .padding(13)
        .twGlass(radius: 18)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("recycleRow-\(index)")
    }

    private func agoText(_ date: Date) -> String {
        let sec = max(0, Int(Date().timeIntervalSince(date)))
        if sec < 60 { return "刚刚删除" }
        if sec < 3600 { return "\(sec / 60) 分钟前删除" }
        if sec < 86400 { return "\(sec / 3600) 小时前删除" }
        return "\(max(1, sec / 86400)) 天前删除"
    }
}
