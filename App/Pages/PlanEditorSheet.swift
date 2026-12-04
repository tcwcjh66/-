import SwiftUI
import UIKit

/// 自建训练方案：动作、组数、次数、重量、每个动作的休息秒数，全部自己排。
struct PlanEditorSheet: View {
    @EnvironmentObject var store: TWStore
    @Environment(\.dismiss) private var dismiss

    @State private var draft = CustomPlan()
    @State private var editIndex: Int?
    @State private var loaded = false
    @State private var showMovePicker = false
    @State private var pickerDay = 0

    init(editIndex: Int? = nil) {
        _editIndex = State(initialValue: editIndex)
    }

    var body: some View {
        NavigationStack {
            List {
                Section("方案") {
                    TextField("方案名，例如「宿舍哑铃 4 天」", text: $draft.name)
                    TextField("频率，例如「每周 4 次」", text: $draft.cycle)
                }

                ForEach(Array(draft.days.indices), id: \.self) { di in
                    Section {
                        TextField("这天的名字，例如「推日」", text: $draft.days[di].title)

                        ForEach(Array(draft.days[di].sets.indices), id: \.self) { si in
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text(draft.days[di].sets[si].name.isEmpty ? "未命名动作" : draft.days[di].sets[si].name)
                                        .font(.tw(15, .semibold))
                                    Spacer()
                                    Button {
                                        draft.days[di].sets[si].name = ""
                                    } label: {
                                        Image(systemName: "arrow.triangle.2.circlepath")
                                            .font(TWFont.caption)
                                    }
                                    .buttonStyle(.borderless)
                                    .foregroundStyle(TWColor.purple)
                                }

                                HStack(spacing: 14) {
                                    Stepper("组数 \(draft.days[di].sets[si].sets)",
                                            value: $draft.days[di].sets[si].sets, in: 1...12)
                                        .font(.tw(13))
                                }

                                HStack(spacing: 12) {
                                    TextField("次数", text: $draft.days[di].sets[si].reps)
                                        .frame(width: 56)
                                        .textFieldStyle(.roundedBorder)
                                    TextField("重量", text: $draft.days[di].sets[si].weight)
                                        .frame(width: 78)
                                        .textFieldStyle(.roundedBorder)
                                    Stepper("休息 \(draft.days[di].sets[si].restSec)s",
                                            value: $draft.days[di].sets[si].restSec, in: 10...300, step: 5)
                                        .font(TWFont.caption)
                                }
                            }
                            .padding(.vertical, 3)
                        }
                        .onDelete { idx in
                            draft.days[di].sets.remove(atOffsets: idx)
                        }

                        Button {
                            pickerDay = di
                            showMovePicker = true
                        } label: {
                            Label("从动作库挑一个", systemImage: "plus.circle.fill")
                                .font(TWFont.body.weight(.semibold))
                        }
                    } header: {
                        Text("第 \(di + 1) 天")
                    }
                }
                .onDelete { idx in
                    if draft.days.count > 1 { draft.days.remove(atOffsets: idx) }
                }

                Section {
                    Button {
                        draft.days.append(CustomDay(title: "第 \(draft.days.count + 1) 天"))
                    } label: {
                        Label("加一天", systemImage: "calendar.badge.plus")
                    }
                }

                if editIndex != nil {
                    Section {
                        Button {
                            generateNextPhase()
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        } label: {
                            Label("按下阶段生成重量", systemImage: "arrow.up.forward.circle.fill")
                                .font(TWFont.body.weight(.semibold))
                        }
                        Text("按每个动作最近一次的实际重量 +2.5kg；没练过的动作保持原样。生成后还能手动改。")
                            .font(TWFont.micro)
                            .foregroundStyle(TWColor.ink3)
                    }
                }

                Section {
                    Button(role: .destructive) {
                        if let i = editIndex, i >= 0, i < store.customPlans.count {
                            store.customPlans.remove(at: i)
                            store.persist()
                        }
                        dismiss()
                    } label: {
                        Label("删除这个方案", systemImage: "trash")
                    }
                }
            }
            .navigationTitle(editIndex == nil ? "新建方案" : "编辑方案")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                        .fontWeight(.bold)
                }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                if let i = editIndex, i >= 0, i < store.customPlans.count {
                    draft = store.customPlans[i]
                }
            }
            .sheet(isPresented: $showMovePicker) {
                MovePickerSheet { name in
                    let item = CustomSet(name: name, sets: 3, reps: "10", weight: "", restSec: 45)
                    if pickerDay < draft.days.count {
                        draft.days[pickerDay].sets.append(item)
                    }
                    showMovePicker = false
                }
                .environmentObject(store)
            }
        }
    }

    /// 下阶段：每个动作取最近一次实际重量，加 2.5kg 写回方案
    private func generateNextPhase() {
        for di in draft.days.indices {
            for si in draft.days[di].sets.indices {
                let name = draft.days[di].sets[si].name
                guard !name.isEmpty else { continue }
                var base: Double = 0
                if let rec = store.lastRecord(move: name), rec.weight > 0 {
                    base = rec.weight
                } else if let w = number(in: draft.days[di].sets[si].weight), w > 0 {
                    base = w
                }
                guard base > 0 else { continue }
                let next = ((base + 2.5) * 2).rounded() / 2
                draft.days[di].sets[si].weight = next == next.rounded()
                    ? String(Int(next))
                    : String(format: "%.1f", next)
            }
        }
        store.persist()
    }

    private func number(in text: String) -> Double? {
        var s = ""
        for ch in text {
            if ch.isNumber || ch == "." { s.append(ch) }
            else if !s.isEmpty { break }
        }
        return Double(s)
    }

    private func save() {
        var clean = draft
        clean.name = clean.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.name.isEmpty { clean.name = "我的方案" }
        clean.days = clean.days.map { d in
            var dd = d
            if dd.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                dd.title = "训练日"
            }
            dd.sets = dd.sets.filter { !$0.name.isEmpty }
            return dd
        }

        if let i = editIndex, i >= 0, i < store.customPlans.count {
            store.customPlans[i] = clean
        } else {
            store.customPlans.append(clean)
            store.planPick = planTemplates.count + store.customPlans.count - 1
            store.dayPick = 0
        }
        store.persist()
        dismiss()
    }
}

/// 从 88 个动作里挑一个，可按部位筛
struct MovePickerSheet: View {
    @EnvironmentObject var store: TWStore
    @Environment(\.dismiss) private var dismiss
    @State private var q = ""
    var onPick: (String) -> Void

    private var groups: [String] {
        Array(Set(store.availableMoves.map { $0.group })).sorted()
    }

    private var filtered: [MoveItem] {
        guard !q.isEmpty else { return store.availableMoves }
        return store.availableMoves.filter { $0.name.contains(q) || $0.group.contains(q) }
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(Array(Set(filtered.map { $0.group })).sorted(), id: \.self) { g in
                    Section(g) {
                        ForEach(filtered.filter { $0.group == g }, id: \.name) { m in
                            Button {
                                onPick(m.name)
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(m.name)
                                            .font(.tw(15, .semibold))
                                        Text(m.equipment)
                                            .font(TWFont.micro)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: "plus")
                                        .foregroundStyle(TWColor.purple)
                                }
                            }
                        }
                    }
                }
            }
            .searchable(text: $q, prompt: "搜动作或部位")
            .navigationTitle("动作库")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
    }
}

/// 组间休息的全局覆盖设置
struct RestSettingSheet: View {
    @EnvironmentObject var store: TWStore
    @Environment(\.dismiss) private var dismiss
    @State private var value: Double = 0
    /// 传了动作名就只改这个动作的休息，之后一直记住；留空改全局
    var move: String = ""

    private let presets = [0, 30, 45, 60, 90, 120]

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 18) {
                Text(move.isEmpty ? "组间休息" : "组间休息 · \(move)")
                    .font(.tw(26, .heavy, .rounded))

                Text(value == 0
                     ? (move.isEmpty
                        ? "跟随动作自带：每个方案里写多少秒就歇多少秒。"
                        : "跟随动作自带：这个动作先按方案里的秒数歇。")
                     : (move.isEmpty
                        ? "统一 \(Int(value)) 秒：不管方案里写多少，每组做完都歇这么久。"
                        : "\(move) 以后都歇 \(Int(value)) 秒，换个动作不受影响。"))
                    .font(.tw(13))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 8) {
                    ForEach(presets, id: \.self) { p in
                        Button {
                            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                            withAnimation(.snappy) { value = Double(p) }
                        } label: {
                            Text(p == 0 ? "跟随" : "\(p)s")
                                .font(.tw(13.5, .bold))
                                .foregroundStyle(value == Double(p) ? .white : TWColor.purple)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background {
                                    Capsule().fill(value == Double(p)
                                                   ? AnyShapeStyle(LinearGradient(colors: [TWColor.purple, TWColor.violet],
                                                                                  startPoint: .leading, endPoint: .trailing))
                                                   : AnyShapeStyle(TWColor.purple.opacity(0.12)))
                                }
                        }
                        .buttonStyle(.twQuiet)
                    }
                }

                Slider(value: $value, in: 0...180, step: 5)
                    .tint(TWColor.purple)

                Text("\(Int(value)) 秒")
                    .font(.tw(13, .semibold))
                    .foregroundStyle(TWColor.ink3)

                Spacer()

                Button {
                    let sec = Int(value)
                    if move.isEmpty {
                        store.restOverride = sec
                    } else {
                        store.restByMove[move] = sec
                    }
                    store.persist()
                    dismiss()
                } label: {
                    Text("保存")
                        .font(.tw(16, .bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background {
                            RoundedRectangle(cornerRadius: 15, style: .continuous)
                                .fill(LinearGradient(colors: [TWColor.purple, TWColor.blue],
                                                     startPoint: .leading, endPoint: .trailing))
                        }
                }
                .buttonStyle(.twQuiet)
            }
            .padding(20)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
            .onAppear {
                value = Double(move.isEmpty
                               ? store.restOverride
                               : (store.restByMove[move] ?? store.restOverride))
            }
        }
    }
}
