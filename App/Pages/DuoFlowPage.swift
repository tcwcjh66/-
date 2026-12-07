import SwiftUI

/// Duo 宽屏训练台：左栏今天计划与动作切换，右栏完整 0 打字记组面板。
/// 两块各自滚动；点左栏动作会通过深链把右栏训练台切到该动作。
struct DuoFlowPage: View {
    @EnvironmentObject var store: TWStore
    @State private var selected: String = ""

    private var planIndex: Int {
        min(max(store.planPick, 0), max(store.allPlans.count - 1, 0))
    }

    private var plan: PlanTemplate { store.allPlans[planIndex] }

    private var dayIndex: Int {
        min(max(store.dayPick, 0), max(plan.days.count - 1, 0))
    }

    private var day: PlanDay { plan.days[dayIndex] }

    private var doneNames: Set<String> {
        Set(store.sessionRecords.filter { $0.warmup != true }.map(\.move))
    }

    var body: some View {
        GeometryReader { geo in
            let leftWidth = min(304, geo.size.width * 0.42)
            HStack(spacing: 0) {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    header
                    progressCard
                    moveList
                    Color.clear.frame(height: 24)
                }
                .padding(.horizontal, 18)
                .padding(.top, 20)
            }
            .frame(width: leftWidth)
            .background(TWColor.glass(0.30))

            Rectangle()
                .fill(TWColor.ink.opacity(0.07))
                .frame(width: 1)
                .ignoresSafeArea()

            ScrollView(.vertical, showsIndicators: false) {
                FlowPage()
                    .padding(.horizontal, 18)
                    .padding(.bottom, 24)
            }
            .frame(maxWidth: .infinity)
            }
        }
        .onAppear {
            if selected.isEmpty, let first = day.items.first?.name {
                select(first, post: true)
            }
        }
        .onChange(of: dayIndex) { _, _ in
            if let first = day.items.first?.name { select(first, post: true) }
        }
        .onChange(of: planIndex) { _, _ in
            if let first = day.items.first?.name { select(first, post: true) }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 7) {
                Text("Duo")
                    .font(.tw(10, .heavy))
                    .foregroundStyle(TWColor.purple)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background { Capsule().fill(TWColor.purple.opacity(0.12)) }
                Text("训练台")
                    .font(.tw(22, .heavy))
                    .foregroundStyle(TWColor.ink)
                Spacer(minLength: 0)
                Image(systemName: "rectangle.split.2x1.fill")
                    .font(.tw(13, .semibold))
                    .foregroundStyle(TWColor.ink3)
            }
            Text("\(plan.name) · \(day.title)")
                .font(.tw(11.5, .medium))
                .foregroundStyle(TWColor.ink3)
                .lineLimit(2)
        }
    }

    private var progressCard: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .stroke(TWColor.ink.opacity(0.08), lineWidth: 7)
                Circle()
                    .trim(from: 0, to: max(0.02, progress))
                    .stroke(TWColor.mint, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text("\(Int(progress * 100))%")
                    .font(.tw(12, .heavy, .rounded))
                    .foregroundStyle(TWColor.ink)
            }
            .frame(width: 58, height: 58)

            VStack(alignment: .leading, spacing: 5) {
                Text("今天练什么")
                    .font(.tw(12, .bold))
                    .foregroundStyle(TWColor.ink)
                Text("\(doneCount)/\(totalSets) 组 · \(day.items.count) 个动作")
                    .font(.tw(10.5, .medium))
                    .foregroundStyle(TWColor.ink3)
                Text("右栏直接记组，无需键盘")
                    .font(.tw(10))
                    .foregroundStyle(TWColor.mint)
            }
            Spacer(minLength: 0)
        }
        .padding(13)
        .twGlass(radius: 18, tint: TWColor.mint, tintAmount: 0.05)
    }

    private var moveList: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("今日动作")
                    .font(.tw(12.5, .heavy))
                    .foregroundStyle(TWColor.ink)
                Spacer()
                Text("点一下切到右栏")
                    .font(.tw(9.5))
                    .foregroundStyle(TWColor.ink3)
            }
            ForEach(Array(day.items.enumerated()), id: \.element.id) { idx, item in
                let isSel = selected == item.name
                let isDone = doneNames.contains(item.name)
                Button {
                    select(item.name, post: true)
                } label: {
                    HStack(spacing: 10) {
                        ZStack {
                            Circle()
                                .fill(isDone ? TWColor.mint : TWColor.ink.opacity(0.06))
                            if isDone {
                                Image(systemName: "checkmark")
                                    .font(.tw(9, .heavy))
                                    .foregroundStyle(.white)
                            } else {
                                Text("\(idx + 1)")
                                    .font(.tw(10, .bold, .rounded))
                                    .foregroundStyle(TWColor.ink3)
                            }
                        }
                        .frame(width: 24, height: 24)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name)
                                .font(.tw(12.5, isSel ? .bold : .semibold))
                                .foregroundStyle(TWColor.ink)
                                .lineLimit(1)
                            Text("\(item.sets) 组 · \(item.reps) 次")
                                .font(.tw(9.5))
                                .foregroundStyle(TWColor.ink3)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: isSel ? "chevron.right.circle.fill" : "chevron.right")
                            .font(.tw(13, .semibold))
                            .foregroundStyle(isSel ? TWColor.purple : TWColor.ink3.opacity(0.5))
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 9)
                    .background {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(isSel ? TWColor.purple.opacity(0.10) : TWColor.glass(0.34))
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(isSel ? TWColor.purple.opacity(0.25) : TWColor.ink.opacity(0.05), lineWidth: 1)
                    }
                }
                .buttonStyle(.twQuiet)
            }
        }
    }

    private var totalSets: Int {
        max(1, day.items.reduce(0) { $0 + (Int($1.sets.filter(\.isNumber)) ?? 3) })
    }

    private var doneCount: Int {
        let names = Set(day.items.map(\.name))
        return store.sessionRecords.filter { names.contains($0.move) && $0.warmup != true }.count
    }

    private var progress: Double {
        min(1, Double(doneCount) / Double(totalSets))
    }

    private func select(_ name: String, post: Bool) {
        selected = name
        guard post else { return }
        NotificationCenter.default.post(name: .twDeepLink, object: "train:move:\(name)")
    }
}
