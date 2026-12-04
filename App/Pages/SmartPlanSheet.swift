import SwiftUI

/// 智能方案：选训练天数和目标，按手头器械和本周弱项自动排，生成后还能改。
struct SmartPlanSheet: View {
    @EnvironmentObject var store: TWStore
    @Environment(\.dismiss) private var dismiss

    var focusGroup: String? = nil

    @State private var daysPerWeek = 4
    @State private var goal = 0
    @State private var preview: CustomPlan?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("一周练几天")
                            .font(.tw(13, .bold))
                            .foregroundStyle(TWColor.ink2)
                        Picker("训练天数", selection: $daysPerWeek) {
                            Text("3 天").tag(3)
                            Text("4 天").tag(4)
                            Text("5 天").tag(5)
                        }
                        .pickerStyle(.segmented)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("目标")
                            .font(.tw(13, .bold))
                            .foregroundStyle(TWColor.ink2)
                        Picker("目标", selection: $goal) {
                            ForEach(Array(PlanGenerator.goalNames.enumerated()), id: \.offset) { pair in
                                Text(pair.element).tag(pair.offset)
                            }
                        }
                        .pickerStyle(.segmented)
                    }

                    if let f = focusGroup, !f.isEmpty {
                        Label("这次优先补\(f)，弱项动作会排在每天前面。", systemImage: "target")
                            .font(TWFont.caption)
                            .foregroundStyle(TWColor.purple)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background { RoundedRectangle(cornerRadius: 12).fill(TWColor.purple.opacity(0.09)) }
                    }

                    if let p = preview {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text(p.name)
                                    .font(.tw(16, .bold))
                                    .foregroundStyle(TWColor.ink)
                                Spacer()
                                GlassPill(text: p.cycle, tint: TWColor.blue)
                            }
                            ForEach(p.days) { day in
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(day.title)
                                        .font(.tw(12.5, .bold))
                                        .foregroundStyle(TWColor.purple)
                                    ForEach(day.sets) { set in
                                        HStack(spacing: 6) {
                                            Text(set.name)
                                                .font(.tw(12.5, .semibold))
                                                .foregroundStyle(TWColor.ink)
                                            Spacer(minLength: 4)
                                            Text("\(set.sets)×\(set.reps)\(set.weight.isEmpty ? "" : " · \(set.weight)kg")")
                                                .font(TWFont.micro)
                                                .foregroundStyle(TWColor.ink3)
                                                .lineLimit(1)
                                        }
                                    }
                                }
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background { RoundedRectangle(cornerRadius: 12).fill(TWColor.glass(0.45)) }
                            }
                        }
                    } else {
                        Text("正在按你的器械和记录排…")
                            .font(TWFont.caption)
                            .foregroundStyle(TWColor.ink3)
                    }

                    Button {
                        guard let p = preview else { return }
                        store.addGeneratedPlan(p)
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                        dismiss()
                    } label: {
                        Text("生成并启用")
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
                    .disabled(preview == nil)

                    Text("只从你手上有的器械里挑动作；生成的方案是普通自定义方案，随时能改。")
                        .font(.tw(10.5))
                        .foregroundStyle(TWColor.ink3)
                }
                .padding(18)
            }
            .background(AuroraBG())
            .navigationTitle("智能训练计划")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
        .onAppear { refresh() }
        .onChange(of: daysPerWeek) { _ in refresh() }
        .onChange(of: goal) { _ in refresh() }
    }

    private func refresh() {
        preview = PlanGenerator.make(store: store, daysPerWeek: daysPerWeek,
                                     goal: goal, focusGroup: focusGroup)
    }
}
