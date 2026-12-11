import SwiftUI

/// 洞悉胶囊：把「今天做到的事」变成一颗可以收起来的胶囊。
/// 不做抽卡概率，也不写假数据；解锁条件全部来自本机记录。
struct CapsuleShelfSheet: View {
    @EnvironmentObject private var store: TWStore
    @Environment(\.dismiss) private var dismiss
    let todayDone: Int
    @State private var pop = false
    @State private var shaking = false
    @State private var drawn: CapsuleItem?

    private struct CapsuleItem: Identifiable {
        var id: String { name }
        let name: String
        let asset: String
        let note: String
        let need: String
        let done: Bool
        let tint: Color
    }

    private var monthKey: String {
        String(DateFormatter.twDay.string(from: Date()).prefix(7))
    }

    private var monthDays: Int {
        store.logs.filter { $0.id.hasPrefix(monthKey) }.count
    }

    private var totalDays: Int { store.logs.count }

    private var items: [CapsuleItem] {
        [
            CapsuleItem(name: "小岩", asset: "avatar", note: "第一次留下记录", need: "记录 0 天",
                        done: true, tint: TWColor.mint),
            CapsuleItem(name: "小睡", asset: "avatar-sleep", note: "睡够 7 小时", need: "记录 3 天",
                        done: totalDays >= 3, tint: TWColor.violet),
            CapsuleItem(name: "小练", asset: "avatar-train", note: "完成 5 次训练", need: "训练 5 次",
                        done: store.sessions.count >= 5, tint: TWColor.purple),
            CapsuleItem(name: "小累", asset: "avatar-tired", note: "连续记录 10 天", need: "记录 10 天",
                        done: totalDays >= 10, tint: TWColor.amber),
            CapsuleItem(name: "小赢", asset: "avatar-win", note: "完成 20 次训练", need: "训练 20 次",
                        done: store.sessions.count >= 20, tint: TWColor.coral),
            CapsuleItem(name: "小隐", asset: "avatar-face", note: "收满 30 天记录", need: "记录 30 天",
                        done: totalDays >= 30, tint: TWColor.blue),
        ]
    }

    private var unlocked: Int { items.filter { $0.done }.count }

    var body: some View {
        ZStack {
            AuroraBG()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Capsule()
                        .fill(TWColor.ink3.opacity(0.4))
                        .frame(width: 34, height: 4)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 8)

                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("洞悉")
                                .font(.tw(26, .heavy))
                                .foregroundStyle(TWColor.ink)
                            Text("把做到的事收进一颗胶囊")
                                .font(.tw(12.5, .medium))
                                .foregroundStyle(TWColor.ink3)
                        }
                        Spacer()
                        Button { dismiss() } label: {
                            Image(systemName: "xmark")
                                .font(.tw(13, .bold))
                                .foregroundStyle(TWColor.ink2)
                                .frame(width: 34, height: 34)
                                .background { Circle().fill(TWColor.glass(0.6)) }
                        }
                        .buttonStyle(.twQuiet)
                    }

                    hero
                        .rotationEffect(.degrees(shaking ? 2.4 : 0))
                        .offset(x: shaking ? 2 : 0)
                        .animation(.easeInOut(duration: 0.10).repeatCount(4, autoreverses: true), value: shaking)
                    drawBar
                    if let drawn { drawnCard(drawn) }
                    grid
                    Text("胶囊只认本机记录，换主题不会丢；卸载重装会清空，已解锁角色只留在本机。")
                        .font(.tw(11.5))
                        .foregroundStyle(TWColor.ink3)
                        .lineSpacing(2.4)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 2)
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 30)
            }
        }
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { pop = true }
        }
    }

    private var hero: some View {
        HStack(spacing: 14) {
            ZStack {
                Capsule()
                    .fill(LinearGradient(colors: [TWColor.purple.opacity(0.20), TWColor.mint.opacity(0.30)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 92, height: 126)
                    .overlay {
                        Capsule().stroke(.white.opacity(0.8), lineWidth: 2)
                    }
                VStack(spacing: 2) {
                    Image("avatar")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 62, height: 62)
                    Text("× \(max(monthDays, todayDone))")
                        .font(.tw(17, .heavy, .rounded))
                        .foregroundStyle(TWColor.ink)
                }
                // 胶囊中间的接缝
                Rectangle()
                    .fill(.white.opacity(0.42))
                    .frame(width: 82, height: 2)
                    .rotationEffect(.degrees(-18))
            }
            .scaleEffect(pop ? 1 : 0.86)
            .animation(.spring(response: 0.55, dampingFraction: 0.68), value: pop)

            VStack(alignment: .leading, spacing: 5) {
                Text("本月胶囊")
                    .font(.tw(12, .semibold))
                    .foregroundStyle(TWColor.ink3)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("\(monthDays)")
                        .font(.tw(34, .heavy, .rounded))
                        .foregroundStyle(TWColor.ink)
                    Text("颗")
                        .font(.tw(13, .bold))
                        .foregroundStyle(TWColor.ink3)
                }
                Text(todayDone >= 4 ? "今天的 4 件事都收进来了" : "今天完成 \(todayDone)/4 件，再收 \(4 - todayDone) 件")
                    .font(.tw(11.5))
                    .foregroundStyle(TWColor.ink2)
                Text("已解锁 \(unlocked) / \(items.count) 个角色")
                    .font(.tw(10.5, .semibold))
                    .foregroundStyle(TWColor.purple)
            }
            Spacer(minLength: 0)
        }
        .padding(15)
        .twGlass(radius: 24)
    }

    /// 不凭空造概率：只从已经解锁的角色里摇一颗，摇到的还是本机记录换来的。
    private var drawBar: some View {
        Button {
            guard !shaking else { return }
            TWHaptic.tap(.medium)
            withAnimation(.spring(response: 0.24, dampingFraction: 0.62)) { shaking = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.58) {
                let pool = items.filter { $0.done }
                let pick = pool.randomElement() ?? items[0]
                withAnimation(.spring(response: 0.45, dampingFraction: 0.74)) {
                    drawn = pick
                    shaking = false
                }
            }
        } label: {
            HStack(spacing: 9) {
                Image(systemName: shaking ? "arrow.triangle.2.circlepath" : "sparkles")
                    .font(.tw(14, .bold))
                    .foregroundStyle(TWColor.purple)
                    .rotationEffect(.degrees(shaking ? 180 : 0))
                VStack(alignment: .leading, spacing: 1) {
                    Text(shaking ? "胶囊在转…" : "摇一颗胶囊")
                        .font(.tw(13, .bold))
                        .foregroundStyle(TWColor.ink)
                    Text(drawn == nil ? "从已解锁的角色里摇一颗，不抽假卡" : "再摇一次，看看今天是谁")
                        .font(.tw(10))
                        .foregroundStyle(TWColor.ink3)
                }
                Spacer(minLength: 0)
                Image(systemName: "hand.tap.fill")
                    .font(.tw(12, .semibold))
                    .foregroundStyle(TWColor.ink3)
            }
            .padding(12)
            .twGlass(radius: 18)
        }
        .buttonStyle(.twQuiet)
    }

    private func drawnCard(_ item: CapsuleItem) -> some View {
        HStack(spacing: 11) {
            Image(item.asset)
                .resizable()
                .scaledToFit()
                .frame(width: 48, height: 48)
                .padding(5)
                .background { Capsule().fill(item.tint.opacity(0.12)) }
            VStack(alignment: .leading, spacing: 2) {
                Text("摇到了 · \(item.name)")
                    .font(.tw(13, .bold))
                    .foregroundStyle(TWColor.ink)
                Text(item.note)
                    .font(.tw(10.5))
                    .foregroundStyle(TWColor.ink3)
            }
            Spacer(minLength: 0)
            Text("已收")
                .font(.tw(9.5, .bold))
                .foregroundStyle(TWColor.mint)
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .background { Capsule().fill(TWColor.mint.opacity(0.12)) }
        }
        .padding(11)
        .twGlass(radius: 16)
        .transition(.scale(scale: 0.94).combined(with: .opacity))
    }

    private var grid: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 11),
                            GridItem(.flexible(), spacing: 11)], spacing: 11) {
            ForEach(items) { item in
                VStack(alignment: .leading, spacing: 8) {
                    ZStack {
                        Capsule()
                            .fill(item.done
                                  ? AnyShapeStyle(LinearGradient(colors: [item.tint.opacity(0.22), item.tint.opacity(0.06)],
                                                                 startPoint: .topLeading, endPoint: .bottomTrailing))
                                  : AnyShapeStyle(TWColor.ink3.opacity(0.08)))
                            .frame(height: 74)
                        HStack(spacing: 0) {
                            Image(item.asset)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 58, height: 58)
                                .saturation(item.done ? 1 : 0)
                                .opacity(item.done ? 1 : 0.38)
                            if !item.done {
                                Image(systemName: "lock.fill")
                                    .font(.tw(11, .bold))
                                    .foregroundStyle(TWColor.ink3.opacity(0.7))
                            }
                        }
                    }
                    Text(item.name)
                        .font(.tw(13, .bold))
                        .foregroundStyle(item.done ? TWColor.ink : TWColor.ink2)
                    Text(item.done ? item.note : item.need)
                        .font(.tw(10.5))
                        .foregroundStyle(TWColor.ink3)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(11)
                .twGlass(radius: 17)
                .opacity(item.done ? 1 : 0.86)
            }
        }
    }
}
