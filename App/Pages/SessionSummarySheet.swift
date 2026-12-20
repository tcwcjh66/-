import SwiftUI

/// 训练结束后的结算页。只展示这次真实记下来的数字，不编造重量。
struct SessionSummarySheet: View {
    var entry: SessionLog
    var prev: SessionLog?
    var streak: Int
    @EnvironmentObject var store: TWStore
    @Environment(\.dismiss) private var dismiss
    @State private var appeared = false
    @State private var cardMsg: String? = nil
    @State private var shareImg: UIImage? = nil
    @State private var noteText: String = ""

    private var setDelta: Int? {
        guard let p = prev else { return nil }
        return entry.sets - p.sets
    }

    private var minDelta: Int? {
        guard let p = prev else { return nil }
        return entry.minutes - p.minutes
    }

    private var headline: String {
        if entry.sets >= 25 { return "这顿练得挺狠" }
        if entry.sets >= 15 { return "节奏很稳" }
        if entry.sets >= 8 { return "完成得不错" }
        return "开了个头"
    }

    @MainActor
    private func saveCard() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        guard cardMsg == nil else { return }
        guard let img = TWShareCard.render(entry: entry, streak: streak, headline: headline, subline: subline) else {
            cardMsg = "渲染失败，再试一次"
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { cardMsg = nil }
            return
        }
        TWShareCard.save(img) { ok in
            cardMsg = ok ? "已存进相簿" : "没存成，去设置给相册权限"
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { cardMsg = nil }
        }
        // 同时备一份，按钮变成「发给朋友」
        shareImg = img
    }

    private var subline: String {
        if let d = setDelta, d > 0 {
            return "比上次同样的 \(entry.day) 多做了 \(d) 组"
        }
        if let d = setDelta, d == 0 {
            return "跟上一次 \(entry.day) 打平"
        }
        if let d = setDelta {
            return "比上次少 \(abs(d)) 组，今天可能是留力了"
        }
        return "这是第一记录这个 \(entry.day)"
    }

    var body: some View {
        ZStack {
            AuroraBG()

            ScrollView {
                VStack(spacing: 18) {
                    Capsule()
                        .fill(TWColor.ink3.opacity(0.4))
                        .frame(width: 34, height: 4)
                        .padding(.top, 8)

                    ZStack(alignment: .bottom) {
                        // 练完切胜利态：举奖杯大笑那版
                        LivingAvatar(asset: "avatar-win", mood: "win", hour: -1,
                                     boxWidth: 220, boxHeight: 220, artHeight: 210)
                            .frame(height: 220)
                            .scaleEffect(appeared ? 1 : 0.58)
                            .opacity(appeared ? 1 : 0)

                        HStack(spacing: 5) {
                            Image(systemName: "checkmark")
                                .font(.tw(10, .heavy))
                            Text("训练完成")
                                .font(.tw(11.5, .bold))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background {
                            Capsule().fill(LinearGradient(colors: [TWColor.mint, TWColor.blue],
                                                          startPoint: .leading, endPoint: .trailing))
                        }
                        .shadow(color: TWColor.mint.opacity(0.35), radius: 9, y: 4)
                        .padding(.bottom, 4)
                    }
                    .frame(height: 220)

                    VStack(spacing: 6) {
                        Text(headline)
                            .font(.tw(24, .heavy))
                            .foregroundStyle(TWColor.ink)
                        Text("\(entry.plan) · \(entry.day)")
                            .font(.tw(13, .semibold))
                            .foregroundStyle(TWColor.purple)
                        Text(subline)
                            .font(.tw(12.5))
                            .foregroundStyle(TWColor.ink3)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 24)
                    }

                    HStack(spacing: 10) {
                        stat("\(entry.sets)", "组", TWColor.purple)
                        stat("\(entry.minutes)", "分钟", TWColor.blue)
                        stat("\(entry.moves)", "个动作", TWColor.coral)
                    }
                    .padding(.horizontal, 18)

                    VStack(spacing: 0) {
                        row("计划", "\(entry.plan)")
                        if let planned = entry.plannedSets, planned > 0 {
                            divider
                            row("完成度", "\(min(entry.sets, planned))/\(planned) 组 · \(min(100, Int(Double(entry.sets) / Double(planned) * 100)))%")
                        }
                        divider
                        row("训练日", entry.day)
                        divider
                        row("做完的动作", (entry.moveNames ?? []).joined(separator: " · "))
                        if let skipped = entry.skippedMoves, !skipped.isEmpty {
                            row("这次跳过", skipped.joined(separator: " · "))
                        }
                        if streak > 1 {
                            divider
                            row("连续训练", "\(streak) 天")
                        }
                        if let m = minDelta {
                            divider
                            row("时长变化", m > 0 ? "多了 \(m) 分钟" : (m == 0 ? "持平" : "少了 \(abs(m)) 分钟"))
                        }
                        if let t = entry.tonnage, t > 0 {
                            divider
                            row("总吨位", "\(Int(t)) kg（重量 × 次数累计）")
                        }
                        if let w = entry.warmupSets, w > 0 {
                            divider
                            row("热身组", "\(w) 组 · 已剔除，不计入上面的组数和吨位")
                        }
                    }
                    .padding(16)
                    .twGlass()

                    progressionAdviceCard

                    VStack(alignment: .leading, spacing: 8) {
                        Text("这次留一句话")
                            .font(.tw(12.5, .bold))
                            .foregroundStyle(TWColor.ink2)
                        TextField("比如：状态一般，卧推降了 5kg；下次先睡好", text: $noteText, axis: .vertical)
                            .font(.tw(12.5))
                            .foregroundStyle(TWColor.ink)
                            .lineLimit(2...4)
                            .padding(10)
                            .background {
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .fill(TWColor.glass(0.5))
                            }
                        Text("写在这次记录里，历史详情能看到；不写也行。")
                            .font(.tw(10))
                            .foregroundStyle(TWColor.ink3)
                    }
                    .padding(16)
                    .twGlass()

                    Button { saveCard() } label: {
                        HStack(spacing: 7) {
                            Image(systemName: cardMsg == nil ? "square.and.arrow.down" : "checkmark.circle.fill")
                                .font(TWFont.body.weight(.bold))
                            Text(cardMsg ?? "存一张成绩单")
                                .font(.tw(15, .bold))
                        }
                        .foregroundStyle(TWColor.purple)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background {
                            RoundedRectangle(cornerRadius: 15, style: .continuous)
                                .fill(TWColor.purple.opacity(0.12))
                        }
                    }
                    .buttonStyle(.twQuiet)
                    .padding(.horizontal, 18)

                    // 直接发出去：系统分享面板，微信/朋友圈/备忘录都在里面
                    if let img = shareImg {
                        ShareLink(item: Image(uiImage: img), preview: SharePreview("Persist 成绩单")) {
                            HStack(spacing: 7) {
                                Image(systemName: "square.and.arrow.up")
                                    .font(TWFont.body.weight(.bold))
                                Text("发给朋友")
                                    .font(.tw(15, .bold))
                            }
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background {
                                RoundedRectangle(cornerRadius: 15, style: .continuous)
                                    .fill(LinearGradient(colors: [TWColor.pink, TWColor.coral],
                                                         startPoint: .leading, endPoint: .trailing))
                            }
                        }
                        .padding(.horizontal, 18)
                    }

                    Button {
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        dismiss()
                    } label: {
                        Text("收工")
                            .font(.tw(16, .bold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 15)
                            .background {
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .fill(LinearGradient(colors: [TWColor.purple, TWColor.violet],
                                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                            }
                    }
                    .buttonStyle(.twQuiet)
                    .padding(.horizontal, 18)
                    .padding(.bottom, 24)
                }
            }
        }
        .onAppear {
            noteText = entry.note ?? ""
            withAnimation(.spring(response: 0.5, dampingFraction: 0.7)) { appeared = true }
        }
        .onDisappear {
            store.setSessionNote(id: entry.id, note: noteText)
        }
    }

    private var advice: [TWProgression.Suggestion] {
        store.progressionSuggestions(for: entry)
    }

    @ViewBuilder
    private var progressionAdviceCard: some View {
        let list = advice
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 7) {
                    Image(systemName: "arrow.up.right.circle.fill")
                        .font(.tw(14, .bold))
                        .foregroundStyle(TWColor.mint)
                    Text("下次怎么练")
                        .font(.tw(15, .bold))
                        .foregroundStyle(TWColor.ink)
                    Spacer(minLength: 0)
                    GlassPill(text: "按 RIR 自动进阶", tint: TWColor.mint)
                }
                ForEach(list) { s in
                    HStack(alignment: .top, spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(s.move)
                                .font(.tw(13.5, .semibold))
                                .foregroundStyle(TWColor.ink)
                                .lineLimit(1)
                            Text(s.reason)
                                .font(TWFont.micro)
                                .foregroundStyle(TWColor.ink3)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 4)
                        VStack(alignment: .trailing, spacing: 5) {
                            Text(s.action == .hold
                                 ? "保持 \(TWProgression.fmt(s.currentKg)) kg"
                                 : "\(s.badge) → \(s.nextText)")
                                .font(.tw(10.5, .bold))
                                .foregroundStyle(tint(s.action))
                                .multilineTextAlignment(.trailing)
                            if s.action != .hold, let kg = s.nextKg {
                                let adopted = store.progressionOverride(plan: entry.plan, day: entry.day, move: s.move) == kg
                                Button(adopted ? "已采纳" : "采纳") {
                                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                                    store.acceptProgression(plan: entry.plan, day: entry.day,
                                                            move: s.move, kg: kg)
                                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                                }
                                .font(.tw(10.5, .bold))
                                .foregroundStyle(adopted ? TWColor.ink3 : TWColor.purple)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background {
                                    Capsule().fill(adopted ? TWColor.ink3.opacity(0.10) : TWColor.purple.opacity(0.13))
                                }
                                .buttonStyle(.twQuiet)
                                .disabled(adopted)
                            }
                        }
                    }
                    if s.id != list.last?.id {
                        Rectangle().fill(TWColor.ink3.opacity(0.10)).frame(height: 0.6)
                    }
                }
                Text("采纳后，下次选中这个训练日的同一个动作会自动带入建议重量。")
                    .font(.tw(10))
                    .foregroundStyle(TWColor.ink3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(16)
            .twGlass()
            .accessibilityIdentifier("progressionAdviceCard")
        }
    }

    private func tint(_ a: TWProgression.Action) -> Color {
        switch a {
        case .increase: return TWColor.mint
        case .deload: return TWColor.coral
        case .hold: return TWColor.ink2
        }
    }

    private var divider: some View {
        Rectangle()
            .fill(TWColor.ink3.opacity(0.12))
            .frame(height: 0.7)
    }

    private func stat(_ v: String, _ unit: String, _ tint: Color) -> some View {
        VStack(spacing: 3) {
            Text(v)
                .font(.tw(26, .heavy))
                .foregroundStyle(tint)
                .monospacedDigit()
            Text(unit)
                .font(.tw(11.5, .semibold))
                .foregroundStyle(TWColor.ink3)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 15)
        .background {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(TWColor.glass(0.5))
        }
    }

    private func row(_ k: String, _ v: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(k)
                .font(.tw(12.5, .medium))
                .foregroundStyle(TWColor.ink3)
                .frame(width: 74, alignment: .leading)
            Text(v.isEmpty ? "—" : v)
                .font(.tw(12.5, .semibold))
                .foregroundStyle(TWColor.ink)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 9)
    }
}
