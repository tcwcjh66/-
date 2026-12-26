import SwiftUI
import UIKit

/// 本次训练与历史训练的逐组明细：记错重量、次数、RIR 或热身标记时，
/// 不用重新开一场训练；历史记录修正后自动重算组数、吨量与相关动作 PR。
struct TrainingSetsSheet: View {
    var live: Bool = false
    var session: SessionLog? = nil
    var defaultMove: String = ""

    @EnvironmentObject private var store: TWStore
    @Environment(\.dismiss) private var dismiss
    @State private var editing: TrainingSetTarget?

    /// 历史明细总是读 Store 里的最新副本，编辑完当前 sheet 立即刷新。
    private var activeSession: SessionLog? {
        if live { return nil }
        guard let s = session else { return nil }
        return store.sessions.first(where: { $0.id == s.id }) ?? s
    }

    private var records: [SetRecord] {
        if live { return store.sessionRecords }
        return activeSession?.records ?? []
    }

    private var canEdit: Bool {
        live || activeSession?.records != nil
    }

    private var formalSetCount: Int {
        records.filter { $0.warmup != true }.count
    }

    private var totalSets: Int {
        if live { return store.sessionSets }
        return activeSession?.sets ?? formalSetCount
    }

    private var warmupSets: Int {
        if live { return store.sessionWarmupSets }
        if let s = activeSession, let w = s.warmupSets { return w }
        return records.filter { $0.warmup == true }.count
    }

    private var tonnage: Double {
        if live { return store.sessionTonnage }
        if let s = activeSession, let t = s.tonnage { return t }
        return records.filter { $0.warmup != true }
            .reduce(0) { $0 + $1.weight * Double($1.reps) }
    }

    private var groups: [TrainingMoveGroup] {
        var order: [String] = []
        var map: [String: [TrainingSetRow]] = [:]
        for (i, rec) in records.enumerated() {
            if map[rec.move] == nil { order.append(rec.move) }
            map[rec.move, default: []].append(
                TrainingSetRow(id: i, order: (map[rec.move]?.count ?? 0) + 1, record: rec)
            )
        }
        return order.map { TrainingMoveGroup(move: $0, rows: map[$0] ?? []) }
    }

    private var addMove: String {
        if !defaultMove.isEmpty { return defaultMove }
        if let last = records.last?.move, !last.isEmpty { return last }
        return activeSession?.moveNames?.first ?? ""
    }

    var body: some View {
        ZStack {
            AuroraBG()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    Capsule()
                        .fill(TWColor.ink3.opacity(0.35))
                        .frame(width: 34, height: 4)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 8)

                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(live ? "本次明细" : "逐组明细")
                                .font(.tw(26, .heavy))
                                .foregroundStyle(TWColor.ink)
                            Text(canEdit
                                 ? "点任意一组修正重量、次数、RIR 或热身标记"
                                 : "这次训练每一组的重量与次数")
                                .font(.tw(12))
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
                    }

                    HStack(spacing: 0) {
                        stat("正式组", "\(totalSets)", "组", TWColor.purple)
                        divider
                        stat("热身", "\(warmupSets)", "组", TWColor.amber)
                        divider
                        stat("容量", "\(Int(tonnage))", "kg", TWColor.mint)
                    }
                    .padding(.vertical, 14)
                    .twGlass(radius: 18)

                    if groups.isEmpty {
                        emptyCard
                    } else {
                        ForEach(groups) { group in
                            groupCard(group)
                        }
                    }

                    if canEdit {
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            editing = TrainingSetTarget(index: nil,
                                                        move: addMove,
                                                        record: nil,
                                                        sessionID: live ? nil : activeSession?.id,
                                                        canDelete: true,
                                                        formalCount: formalSetCount)
                        } label: {
                            HStack(spacing: 7) {
                                Image(systemName: "plus.circle.fill")
                                    .font(TWFont.body.weight(.bold))
                                Text(addMove.isEmpty ? "先在上一个页面点一个动作" : "补记一组 · \(addMove)")
                                    .font(.tw(14, .bold))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(addMove.isEmpty ? TWColor.ink3 : .white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background {
                                RoundedRectangle(cornerRadius: 15, style: .continuous)
                                    .fill(addMove.isEmpty
                                          ? AnyShapeStyle(TWColor.glass(0.45))
                                          : AnyShapeStyle(LinearGradient(colors: [TWColor.purple, TWColor.violet],
                                                                         startPoint: .topLeading,
                                                                         endPoint: .bottomTrailing)))
                            }
                        }
                        .buttonStyle(.twQuiet)
                        .disabled(addMove.isEmpty)
                        .accessibilityIdentifier("setsAddButton")
                    } else if !live && session?.records == nil {
                        Text("这次训练来自旧版本，只留下总组数，没有逐组明细。")
                            .font(.tw(11.5))
                            .foregroundStyle(TWColor.ink3)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Text(live
                         ? "修正只影响这一组；已经产生的 PR 不会回退，避免误删历史最好成绩。"
                         : (canEdit
                            ? "修正后会重算组数、吨量与相关动作 PR；训练时长保持不变。"
                            : "这次训练来自旧版本，没有逐组明细可改。"))
                        .font(.tw(10.5))
                        .foregroundStyle(TWColor.ink3.opacity(0.85))
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.bottom, 20)
                }
                .padding(.horizontal, 18)
            }
        }
        .sheet(item: $editing) { target in
            TrainingSetEditSheet(move: target.move,
                                 index: target.index,
                                 initial: target.record,
                                 sessionID: target.sessionID,
                                 canDelete: target.canDelete,
                                 formalSetCount: target.formalCount)
                .environmentObject(store)
        }
    }

    private var divider: some View {
        Rectangle()
            .fill(TWColor.ink3.opacity(0.14))
            .frame(width: 0.8, height: 30)
    }

    private func stat(_ title: String, _ value: String, _ unit: String, _ tint: Color) -> some View {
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

    private var emptyCard: some View {
        VStack(spacing: 9) {
            Image(systemName: "list.bullet.rectangle.portrait")
                .font(.tw(26, .light))
                .foregroundStyle(TWColor.purple.opacity(0.7))
            Text(live ? "还没记下任何一组" : "这次没有逐组记录")
                .font(.tw(14, .bold))
                .foregroundStyle(TWColor.ink)
            Text(live ? "回到训练页记一组，或点下面「补记一组」。" : "旧版本的训练只保存总组数和时长。")
                .font(.tw(11.5))
                .foregroundStyle(TWColor.ink3)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .twGlass()
    }

    private func groupCard(_ group: TrainingMoveGroup) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(group.move)
                    .font(.tw(15.5, .bold))
                    .foregroundStyle(TWColor.ink)
                    .lineLimit(1)
                Spacer(minLength: 6)
                Text("\(group.rows.count) 组 · \(Int(group.volume)) kg")
                    .font(.tw(10.5, .semibold))
                    .foregroundStyle(TWColor.ink3)
            }
            .padding(.horizontal, 15)
            .padding(.top, 14)
            .padding(.bottom, 8)

            ForEach(group.rows) { row in
                if canEdit {
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        editing = TrainingSetTarget(index: row.id,
                                                    move: group.move,
                                                    record: row.record,
                                                    sessionID: live ? nil : activeSession?.id,
                                                    canDelete: row.record.warmup == true || formalSetCount > 1,
                                                    formalCount: formalSetCount)
                    } label: {
                        rowView(row, editable: true)
                    }
                    .buttonStyle(.twQuiet)
                    .accessibilityIdentifier("trainingSetRow-\(row.id)")
                } else {
                    rowView(row, editable: false)
                }

                if row.id != (group.rows.last?.id ?? -1) {
                    Rectangle()
                        .fill(TWColor.ink3.opacity(0.10))
                        .frame(height: 0.7)
                        .padding(.leading, 48)
                }
            }
            .padding(.bottom, 6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .twGlass()
    }

    private func rowView(_ row: TrainingSetRow, editable: Bool) -> some View {
        let rec = row.record
        return HStack(spacing: 10) {
            Text("\(row.order)")
                .font(.tw(11, .bold))
                .foregroundStyle(TWColor.ink3)
                .frame(width: 24, height: 24)
                .background { Circle().fill(TWColor.glass(0.45)) }

            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(fmtKg(rec.weight))
                        .font(.tw(17, .heavy))
                        .foregroundStyle(TWColor.ink)
                    Text("kg")
                        .font(.tw(10.5, .semibold))
                        .foregroundStyle(TWColor.ink3)
                    Text("×")
                        .font(.tw(11, .medium))
                        .foregroundStyle(TWColor.ink3)
                        .padding(.horizontal, 1)
                    Text("\(rec.reps)")
                        .font(.tw(17, .heavy))
                        .foregroundStyle(TWColor.ink)
                    Text("次")
                        .font(.tw(10.5, .semibold))
                        .foregroundStyle(TWColor.ink3)
                }
                HStack(spacing: 5) {
                    if rec.warmup == true {
                        badge("热身", TWColor.amber)
                    } else {
                        badge("正式", TWColor.mint)
                    }
                    if let rir = rec.rir {
                        badge("RIR \(rir)", TWColor.blue)
                    }
                    Text("\(Int(rec.weight * Double(rec.reps))) kg")
                        .font(.tw(9.5, .medium))
                        .foregroundStyle(TWColor.ink3)
                }
            }

            Spacer(minLength: 4)

            if editable {
                Image(systemName: "chevron.right")
                    .font(.tw(9.5, .bold))
                    .foregroundStyle(TWColor.ink3.opacity(0.55))
            }
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 9)
        .contentShape(Rectangle())
    }

    private func badge(_ text: String, _ tint: Color) -> some View {
        Text(text)
            .font(.tw(9, .bold))
            .foregroundStyle(tint)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background { Capsule().fill(tint.opacity(0.12)) }
    }

    private func fmtKg(_ v: Double) -> String {
        String(format: v == v.rounded() ? "%.0f" : "%.1f", v)
    }
}

// MARK: - 编辑一组

private struct TrainingSetEditSheet: View {
    let move: String
    let index: Int?
    let initial: SetRecord?
    let sessionID: UUID?
    let canDelete: Bool
    let formalSetCount: Int

    @EnvironmentObject private var store: TWStore
    @Environment(\.dismiss) private var dismiss
    @State private var weightText: String
    @State private var repsText: String
    @State private var rir: Int
    @State private var warmup: Bool
    @State private var confirmDelete = false

    init(move: String, index: Int?, initial: SetRecord?,
         sessionID: UUID? = nil, canDelete: Bool = true, formalSetCount: Int = 0) {
        self.move = move
        self.index = index
        self.initial = initial
        self.sessionID = sessionID
        self.canDelete = canDelete
        self.formalSetCount = formalSetCount
        let w = initial?.weight ?? 20
        let r = initial?.reps ?? 8
        _weightText = State(initialValue: Self.fmt(w))
        _repsText = State(initialValue: "\(r)")
        _rir = State(initialValue: initial?.rir ?? 2)
        _warmup = State(initialValue: initial?.warmup == true)
    }

    private var isHistoryEdit: Bool { sessionID != nil }
    private var locksWarmup: Bool {
        isHistoryEdit && index != nil && initial?.warmup != true && formalSetCount <= 1
    }

    private var weight: Double {
        let raw = weightText.replacingOccurrences(of: ",", with: ".")
        return min(500, max(0, Double(raw) ?? 0))
    }

    private var reps: Int {
        min(50, max(1, Int(repsText) ?? 0))
    }

    private var canSave: Bool {
        !move.isEmpty && weight > 0 && reps > 0
    }

    var body: some View {
        ZStack {
            AuroraBG()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    Capsule()
                        .fill(TWColor.ink3.opacity(0.35))
                        .frame(width: 34, height: 4)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 8)

                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(index == nil ? "补记一组" : "修正这一组")
                                .font(.tw(24, .heavy))
                                .foregroundStyle(TWColor.ink)
                            Text(move.isEmpty ? "没有选中动作" : move)
                                .font(.tw(12.5, .semibold))
                                .foregroundStyle(TWColor.purple)
                                .lineLimit(1)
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
                    }

                    VStack(spacing: 13) {
                        inputRow(title: "重量", unit: "kg",
                                 text: $weightText,
                                 minus: {
                                     weightText = Self.fmt(max(0, weight - 2.5))
                                 },
                                 plus: {
                                     weightText = Self.fmt(min(500, weight + 2.5))
                                 })
                        inputRow(title: "次数", unit: "次",
                                 text: $repsText,
                                 minus: {
                                     repsText = "\(max(1, reps - 1))"
                                 },
                                 plus: {
                                     repsText = "\(min(50, reps + 1))"
                                 })
                    }
                    .padding(15)
                    .twGlass(radius: 18)

                    VStack(alignment: .leading, spacing: 9) {
                        Text("这组还剩几次余力")
                            .font(.tw(11, .semibold))
                            .foregroundStyle(TWColor.ink3)
                        HStack(spacing: 7) {
                            ForEach([0, 1, 2, 3], id: \.self) { n in
                                Button {
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                    withAnimation(.snappy(duration: 0.15)) { rir = n }
                                } label: {
                                    Text(n == 3 ? "3+" : "\(n)")
                                        .font(.tw(12.5, .bold))
                                        .foregroundStyle(rir == n ? .white : TWColor.ink2)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 9)
                                        .background {
                                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                .fill(rir == n
                                                      ? AnyShapeStyle(LinearGradient(colors: [TWColor.purple, TWColor.violet],
                                                                                     startPoint: .top, endPoint: .bottom))
                                                      : AnyShapeStyle(TWColor.glass(0.45)))
                                        }
                                }
                                .buttonStyle(.twQuiet)
                                .accessibilityLabel("这组还剩 \(n) 次余力")
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Toggle(isOn: $warmup) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("热身组")
                                .font(.tw(13.5, .semibold))
                                .foregroundStyle(TWColor.ink)
                            Text(locksWarmup
                                 ? "最后 1 个正式组不能改成热身；要删整场请回详情页"
                                 : "热身只进明细，不计正式组数、吨位和 PR")
                                .font(.tw(10.5))
                                .foregroundStyle(locksWarmup ? TWColor.coral : TWColor.ink3)
                        }
                    }
                    .tint(TWColor.amber)
                    .disabled(locksWarmup)
                    .padding(14)
                    .twGlass(radius: 16)

                    Button {
                        save()
                    } label: {
                        Text(index == nil ? "记下这一组" : "保存修正")
                            .font(.tw(15.5, .bold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background {
                                RoundedRectangle(cornerRadius: 15, style: .continuous)
                                    .fill(canSave
                                          ? AnyShapeStyle(LinearGradient(colors: [TWColor.purple, TWColor.violet],
                                                                         startPoint: .topLeading,
                                                                         endPoint: .bottomTrailing))
                                          : AnyShapeStyle(TWColor.ink3.opacity(0.25)))
                            }
                    }
                    .buttonStyle(.twQuiet)
                    .disabled(!canSave)

                    if let index, canDelete {
                        Button(role: .destructive) {
                            confirmDelete = true
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "trash")
                                Text("删除这一组")
                            }
                            .font(.tw(12.5, .semibold))
                            .foregroundStyle(TWColor.coral)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                        }
                        .buttonStyle(.twQuiet)
                    }

                    Text("重量和次数可以直接输入，也可以按 2.5kg / 1 次微调。")
                        .font(.tw(10.5))
                        .foregroundStyle(TWColor.ink3)
                        .padding(.bottom, 20)
                }
                .padding(.horizontal, 18)
            }
        }
        .confirmationDialog("删除这一组？", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("删除", role: .destructive) {
                if let index {
                    if let sid = sessionID {
                        store.deleteHistoricalRecord(sessionID: sid, recordIndex: index)
                    } else {
                        store.deleteSessionRecord(at: index)
                    }
                }
                dismiss()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text(isHistoryEdit
                 ? "组数、吨量和相关动作 PR 会一起重算。"
                 : "组数和吨位会一起减掉；已经产生的 PR 不会回退。")
        }
    }

    private func inputRow(title: String, unit: String, text: Binding<String>,
                          minus: @escaping () -> Void,
                          plus: @escaping () -> Void) -> some View {
        HStack(spacing: 9) {
            Text(title)
                .font(.tw(12.5, .semibold))
                .foregroundStyle(TWColor.ink3)
                .frame(width: 36, alignment: .leading)

            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                minus()
            } label: {
                Image(systemName: "minus")
                    .font(.tw(11, .heavy))
                    .foregroundStyle(TWColor.ink2)
                    .frame(width: 32, height: 32)
                    .background { Circle().fill(TWColor.glass(0.55)) }
            }
            .buttonStyle(.twQuiet)

            TextField("0", text: text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.center)
                .font(.tw(24, .heavy))
                .foregroundStyle(TWColor.ink)
                .frame(maxWidth: .infinity)
                .textFieldStyle(.plain)

            Text(unit)
                .font(.tw(11.5, .semibold))
                .foregroundStyle(TWColor.ink3)
                .frame(width: 22, alignment: .leading)

            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                plus()
            } label: {
                Image(systemName: "plus")
                    .font(.tw(11, .heavy))
                    .foregroundStyle(.white)
                    .frame(width: 32, height: 32)
                    .background { Circle().fill(TWColor.purple.opacity(0.85)) }
            }
            .buttonStyle(.twQuiet)
        }
    }

    private func save() {
        guard canSave else { return }
        var ok = true
        if let sid = sessionID {
            if let index {
                ok = store.updateHistoricalRecord(sessionID: sid, recordIndex: index,
                                                  weight: weight, reps: reps,
                                                  rir: rir, warmup: warmup)
            } else {
                ok = store.addHistoricalRecord(sessionID: sid, move: move,
                                               weight: weight, reps: reps,
                                               rir: rir, warmup: warmup)
            }
        } else if let index {
            store.updateSessionRecord(at: index, weight: weight, reps: reps,
                                      rir: rir, warmup: warmup)
        } else {
            store.addSet(weight: weight, reps: reps, move: move,
                         rir: rir, warmup: warmup)
        }
        if ok {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
        dismiss()
    }

    private static func fmt(_ v: Double) -> String {
        String(format: v == v.rounded() ? "%.0f" : "%.1f", v)
    }
}

// MARK: - 数据载体

private struct TrainingSetTarget: Identifiable {
    let id = UUID()
    let index: Int?
    let move: String
    let record: SetRecord?
    let sessionID: UUID?
    let canDelete: Bool
    let formalCount: Int

    init(index: Int?, move: String, record: SetRecord?,
         sessionID: UUID? = nil, canDelete: Bool = true, formalCount: Int = 0) {
        self.index = index
        self.move = move
        self.record = record
        self.sessionID = sessionID
        self.canDelete = canDelete
        self.formalCount = formalCount
    }
}

private struct TrainingSetRow: Identifiable {
    let id: Int
    let order: Int
    let record: SetRecord
}

private struct TrainingMoveGroup: Identifiable {
    var id: String { move }
    let move: String
    let rows: [TrainingSetRow]

    var volume: Double {
        rows.filter { $0.record.warmup != true }
            .reduce(0) { $0 + $1.record.weight * Double($1.record.reps) }
    }
}
