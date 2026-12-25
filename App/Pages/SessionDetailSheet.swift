import SwiftUI
import UIKit

struct SessionDetailSheet: View {
    let session: SessionLog
    /// 历史页传入：确认删除后回调，由列表页统一做撤销条和 PR 重算。
    var onDelete: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: TWStore
    @State private var showSets = false
    @State private var showDeleteConfirm = false
    @State private var noteText = ""
    @State private var noteMsg: String? = nil
    @State private var shareImg: UIImage? = nil
    @State private var cardMsg: String? = nil

    private var current: SessionLog {
        store.sessions.first(where: { $0.id == session.id }) ?? session
    }

    private var records: [SetRecord] {
        current.records ?? []
    }

    private var digests: [TWMovementDigest] {
        TWTrainingDigest.movements(from: records.map {
            TWTrainingSetIn(move: $0.move, weight: $0.weight, reps: $0.reps,
                            warmup: $0.warmup == true)
        })
    }

    private func tonnage(of s: SessionLog) -> Double {
        if let t = s.tonnage { return t }
        return (s.records ?? []).filter { $0.warmup != true }
            .reduce(0) { $0 + $1.weight * Double($1.reps) }
    }

    private func digests(of s: SessionLog) -> [TWMovementDigest] {
        TWTrainingDigest.movements(from: (s.records ?? []).map {
            TWTrainingSetIn(move: $0.move, weight: $0.weight, reps: $0.reps,
                            warmup: $0.warmup == true)
        })
    }

    private var compareResult: TWTrainingCompareResult? {
        let inputs = store.sessions.map { s in
            TWTrainingCompareInput(id: s.id, date: s.date, plan: s.plan, day: s.day,
                                   sets: s.sets, minutes: s.minutes, tonnage: tonnage(of: s),
                                   movements: digests(of: s))
        }
        guard let cur = inputs.first(where: { $0.id == current.id }) else { return nil }
        return TWTrainingCompare.compare(current: cur, all: inputs)
    }

    private var dateText: String {
        let p = current.date.split(separator: "-")
        guard p.count == 3 else { return current.date }
        return "\(p[0]) 年 \(p[1]) 月 \(p[2]) 日"
    }

    private var noteTrimmed: String {
        noteText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var headline: String {
        if current.sets >= 25 { return "这顿练得挺狠" }
        if current.sets >= 15 { return "节奏很稳" }
        if current.sets >= 8 { return "完成得不错" }
        return "开了个头"
    }

    @MainActor
    private func saveCard() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        guard cardMsg == nil else { return }
        let note = (current.note ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let sub = note.isEmpty ? "历史训练 · 回来看看那天的状态" : String(note.prefix(46))
        guard let img = TWShareCard.render(entry: current, streak: 0,
                                           headline: headline, subline: sub) else {
            cardMsg = "渲染失败，再试一次"
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { cardMsg = nil }
            return
        }
        TWShareCard.save(img) { ok in
            cardMsg = ok ? "已存进相簿" : "没存成，去设置给相册权限"
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { cardMsg = nil }
        }
        shareImg = img
    }

    private func saveNote() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        store.setSessionNote(id: current.id, note: noteText)
        noteMsg = "已保存"
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { noteMsg = nil }
    }

    var body: some View {
        ZStack {
            AuroraBG()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    Capsule()
                        .fill(TWColor.ink3.opacity(0.4))
                        .frame(width: 34, height: 4)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 8)

                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(current.day.isEmpty ? current.plan : current.day)
                                .font(.tw(26, .heavy))
                                .foregroundStyle(TWColor.ink)
                            Text("\(current.plan) · \(dateText)")
                                .font(.tw(12.5, .medium))
                                .foregroundStyle(TWColor.ink3)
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
                        .accessibilityIdentifier("sessionDetailCloseButton")
                    }

                    HStack(spacing: 0) {
                        stat(title: "总组数", value: "\(current.sets)", unit: "组", tint: TWColor.purple)
                        Rectangle().fill(TWColor.ink3.opacity(0.16)).frame(width: 0.8, height: 30)
                        stat(title: "时长", value: "\(current.minutes)", unit: "分钟", tint: TWColor.blue)
                        Rectangle().fill(TWColor.ink3.opacity(0.16)).frame(width: 0.8, height: 30)
                        stat(title: "动作", value: "\(current.moves)", unit: "个", tint: TWColor.mint)
                    }
                    .padding(.vertical, 14)
                    .twGlass(radius: 18)

                    if let w = current.warmupSets, w > 0 {
                        Text("这次还有 \(w) 组热身，已经剔出去了，不算在上面的总组数里。")
                            .font(.tw(11.5))
                            .foregroundStyle(TWColor.ink3)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if let t = current.tonnage, t > 0 {
                        HStack(spacing: 6) {
                            Image(systemName: "scalemass")
                                .font(.tw(11, .semibold))
                                .foregroundStyle(TWColor.mint)
                            Text("总容量 \(Int(t)) kg")
                                .font(.tw(12, .semibold))
                                .foregroundStyle(TWColor.ink2)
                            Text("· 重量 × 次数累计")
                                .font(.tw(10.5))
                                .foregroundStyle(TWColor.ink3)
                        }
                    }

                    compareCard

                    if !records.isEmpty {
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            showSets = true
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "list.bullet.rectangle")
                                    .font(.tw(14, .bold))
                                    .foregroundStyle(TWColor.purple)
                                    .frame(width: 32, height: 32)
                                    .background { Circle().fill(TWColor.purple.opacity(0.10)) }
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("逐组明细")
                                        .font(.tw(13.5, .semibold))
                                        .foregroundStyle(TWColor.ink)
                                    Text("\(records.count) 组 · 点开看每组重量与次数")
                                        .font(.tw(10.5))
                                        .foregroundStyle(TWColor.ink3)
                                }
                                Spacer(minLength: 4)
                                Image(systemName: "chevron.right")
                                    .font(.tw(10, .bold))
                                    .foregroundStyle(TWColor.ink3.opacity(0.6))
                            }
                            .padding(13)
                            .background {
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .fill(TWColor.glass(0.42))
                            }
                        }
                        .buttonStyle(.twQuiet)
                        .accessibilityIdentifier("sessionSetsButton")
                    } else {
                        Text("这次训练来自旧版本，只保存了总组数，没有逐组明细。")
                            .font(.tw(11.5))
                            .foregroundStyle(TWColor.ink3)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if !digests.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 6) {
                                Image(systemName: "chart.bar.doc.horizontal")
                                    .font(.tw(13, .bold))
                                    .foregroundStyle(TWColor.purple)
                                Text("按动作看")
                                    .font(.tw(15.5, .bold))
                                    .foregroundStyle(TWColor.ink)
                                Spacer(minLength: 0)
                                GlassPill(text: "\(digests.count) 个动作", tint: TWColor.purple)
                            }
                            ForEach(digests) { d in
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                                        Text(d.move)
                                            .font(.tw(13, .semibold))
                                            .foregroundStyle(TWColor.ink)
                                            .lineLimit(1)
                                        Spacer(minLength: 4)
                                        Text("\(d.sets) 组")
                                            .font(.tw(11, .bold))
                                            .foregroundStyle(TWColor.purple)
                                    }
                                    HStack(spacing: 5) {
                                        Text("最佳 \(d.bestText)")
                                        Text("·")
                                        Text("容量 \(Int(d.tonnage)) kg")
                                    }
                                    .font(.tw(10.5))
                                    .foregroundStyle(TWColor.ink3)
                                }
                                .padding(.vertical, 3)
                                .accessibilityElement(children: .combine)
                                .accessibilityIdentifier("digestRow-\(d.move)")
                                if d.id != digests.last?.id {
                                    Rectangle().fill(TWColor.ink3.opacity(0.10)).frame(height: 0.6)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(15)
                        .twGlass(radius: 17)
                    } else if let names = current.moveNames, !names.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("这次练了什么")
                                .font(.tw(15.5, .bold))
                                .foregroundStyle(TWColor.ink)
                            ForEach(Array(names.enumerated()), id: \.offset) { pair in
                                HStack(spacing: 9) {
                                    Circle()
                                        .fill(TWColor.mint)
                                        .frame(width: 18, height: 18)
                                        .overlay {
                                            Image(systemName: "checkmark")
                                                .font(.tw(9, .bold))
                                                .foregroundStyle(.white)
                                        }
                                    Text(pair.element)
                                        .font(TWFont.body.weight(.semibold))
                                        .foregroundStyle(TWColor.ink)
                                    Spacer(minLength: 0)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                        .twGlass()
                    }

                    if let skipped = current.skippedMoves, !skipped.isEmpty {
                        Text("这次跳过：\(skipped.joined(separator: "、"))")
                            .font(.tw(11))
                            .foregroundStyle(TWColor.ink3)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 6) {
                            Text("训练备注")
                                .font(.tw(13.5, .bold))
                                .foregroundStyle(TWColor.ink2)
                            Spacer(minLength: 0)
                            if let msg = noteMsg {
                                Text(msg)
                                    .font(.tw(10.5, .bold))
                                    .foregroundStyle(TWColor.mint)
                            }
                        }
                        TextField("补一句当时的状态、重量调整或下次要注意的事", text: $noteText, axis: .vertical)
                            .font(.tw(12.5))
                            .foregroundStyle(TWColor.ink)
                            .lineLimit(2...5)
                            .padding(10)
                            .background {
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .fill(TWColor.glass(0.5))
                            }
                            .accessibilityIdentifier("sessionNoteField")
                        HStack(spacing: 8) {
                            Text("历史里随时能改，也会跟着备份带走。")
                                .font(.tw(10))
                                .foregroundStyle(TWColor.ink3)
                            Spacer(minLength: 0)
                            Button {
                                saveNote()
                            } label: {
                                Text("保存备注")
                                    .font(.tw(11.5, .bold))
                                    .foregroundStyle(TWColor.purple)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background { Capsule().fill(TWColor.purple.opacity(0.12)) }
                            }
                            .buttonStyle(.twQuiet)
                            .accessibilityIdentifier("saveSessionNoteButton")
                        }
                    }
                    .padding(15)
                    .twGlass(radius: 17)

                    Button {
                        saveCard()
                    } label: {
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
                    .accessibilityIdentifier("shareSessionCardButton")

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
                        .buttonStyle(.twQuiet)
                    }

                    Text("这次训练帮助：训练 \(current.minutes) 分钟，按每小时约 300 kcal 估算，约消耗 \(current.minutes * 5) kcal。")
                        .font(.tw(11.5))
                        .foregroundStyle(TWColor.ink3)
                        .fixedSize(horizontal: false, vertical: true)

                    Button {
                        dismiss()
                    } label: {
                        Text("知道了")
                            .font(.tw(16, .bold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background {
                                RoundedRectangle(cornerRadius: 15, style: .continuous)
                                    .fill(LinearGradient(colors: [TWColor.purple, TWColor.violet],
                                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                            }
                    }
                    .buttonStyle(.twQuiet)
                    .padding(.bottom, onDelete == nil ? 24 : 10)

                    if onDelete != nil {
                        Button(role: .destructive) {
                            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                            showDeleteConfirm = true
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "trash")
                                    .font(.tw(12.5, .bold))
                                Text("删除这次记录")
                                    .font(.tw(13.5, .bold))
                            }
                            .foregroundStyle(TWColor.coral)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background {
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(TWColor.coral.opacity(0.10))
                            }
                        }
                        .buttonStyle(.twQuiet)
                        .accessibilityIdentifier("deleteSessionButton")
                        .padding(.bottom, 24)
                    }
                }
                .padding(.horizontal, 18)
            }
        }
        .alert("删除这次训练记录？", isPresented: $showDeleteConfirm) {
            Button("取消", role: .cancel) {}
            Button("删除", role: .destructive) {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                onDelete?()
            }
        } message: {
            Text("删除后 8 秒内可在历史页撤销；相关动作的 PR 会按剩余记录重算。")
        }
        .onAppear {
            noteText = current.note ?? ""
        }
        .onDisappear {
            let saved = (current.note ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if noteTrimmed != saved {
                store.setSessionNote(id: current.id, note: noteText)
            }
        }
        .sheet(isPresented: $showSets) {
            TrainingSetsSheet(session: current)
                .environmentObject(store)
                .presentationDetents([.large])
                .presentationCornerRadius(28)
        }
    }

    @ViewBuilder
    private var compareCard: some View {
        if let cmp = compareResult {
            VStack(alignment: .leading, spacing: 11) {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.left.arrow.right")
                        .font(.tw(12, .bold))
                        .foregroundStyle(TWColor.mint)
                    Text(cmp.match.title)
                        .font(.tw(15, .bold))
                        .foregroundStyle(TWColor.ink)
                    Spacer(minLength: 4)
                    Text(compareDate(cmp.previous.date))
                        .font(.tw(10.5, .semibold))
                        .foregroundStyle(TWColor.ink3)
                }

                HStack(spacing: 0) {
                    deltaStat("容量", deltaKg(cmp.tonnageDelta), tint: deltaColor(cmp.tonnageDelta))
                    Rectangle().fill(TWColor.ink3.opacity(0.14)).frame(width: 0.8, height: 26)
                    deltaStat("组数", deltaInt(cmp.setsDelta, unit: "组"), tint: deltaColor(Double(cmp.setsDelta)))
                    Rectangle().fill(TWColor.ink3.opacity(0.14)).frame(width: 0.8, height: 26)
                    deltaStat("时长", deltaInt(cmp.minutesDelta, unit: "分"), tint: deltaColor(Double(cmp.minutesDelta)))
                }

                if cmp.sharedMoves.isEmpty {
                    Text("两次没有重复动作，先看总量变化。")
                        .font(.tw(10.5))
                        .foregroundStyle(TWColor.ink3)
                } else {
                    Rectangle().fill(TWColor.ink3.opacity(0.10)).frame(height: 0.6)
                    ForEach(cmp.sharedMoves) { m in
                        HStack(alignment: .center, spacing: 8) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(m.move)
                                    .font(.tw(12.5, .semibold))
                                    .foregroundStyle(TWColor.ink)
                                    .lineLimit(1)
                                Text("上次 \(m.prevText) → 这次 \(m.curText)")
                                    .font(.tw(10))
                                    .foregroundStyle(TWColor.ink3)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.75)
                            }
                            Spacer(minLength: 4)
                            Text(m.deltaText)
                                .font(.tw(11, .bold))
                                .foregroundStyle(trendColor(m.trend))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 4)
                                .background { Capsule().fill(trendColor(m.trend).opacity(0.12)) }
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("compareMove-\(m.move)")
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(15)
            .twGlass(radius: 17)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("trainingCompareCard")
        }
    }

    private func compareDate(_ raw: String) -> String {
        let p = raw.split(separator: "-")
        return p.count == 3 ? "上次 \(p[1])/\(p[2])" : "上次"
    }

    private func deltaKg(_ d: Double) -> String {
        if abs(d) < 0.5 { return "持平" }
        return "\(d > 0 ? "+" : "−")\(TWTrainingDigest.fmtKg(abs(d))) kg"
    }

    private func deltaInt(_ d: Int, unit: String) -> String {
        if d == 0 { return "持平" }
        return "\(d > 0 ? "+" : "−")\(abs(d)) \(unit)"
    }

    private func deltaColor(_ d: Double) -> Color {
        if d > 0.5 { return TWColor.mint }
        if d < -0.5 { return TWColor.coral }
        return TWColor.ink3
    }

    private func trendColor(_ t: Int) -> Color {
        if t > 0 { return TWColor.mint }
        if t < 0 { return TWColor.coral }
        return TWColor.ink3
    }

    private func deltaStat(_ title: String, _ value: String, tint: Color) -> some View {
        VStack(spacing: 2) {
            Text(title)
                .font(.tw(9.5, .semibold))
                .foregroundStyle(TWColor.ink3)
            Text(value)
                .font(.tw(13, .bold))
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity)
    }

    private func stat(title: String, value: String, unit: String, tint: Color) -> some View {
        VStack(spacing: 3) {
            Text(title)
                .font(TWFont.micro.weight(.semibold))
                .foregroundStyle(TWColor.ink3)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(value)
                    .font(.tw(20, .heavy))
                    .foregroundStyle(tint)
                Text(unit)
                    .font(.tw(10.5, .medium))
                    .foregroundStyle(TWColor.ink3)
            }
        }
        .frame(maxWidth: .infinity)
    }
}