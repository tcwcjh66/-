import SwiftUI

/// 大屏 / 折叠屏展开态的 Duo 双栏动作库：左栏选动作，右栏实时 3D 和解剖。
/// iPhone 合上时仍走原来的单栏，不强行塞两栏。
struct DuoLibraryPage: View {
    @EnvironmentObject private var store: TWStore
    @State private var selectedCode: String = MoveRepository.all.first?.code ?? "mv_01"
    @State private var group: String = "全部"
    @State private var showDetail = false

    private var selected: MoveItem {
        MoveRepository.all.first(where: { $0.code == selectedCode }) ?? MoveRepository.all[0]
    }

    private var media: MoveMedia? { MoveRepository.media(for: selected) }

    private var moves: [MoveItem] {
        group == "全部" ? MoveRepository.all : MoveRepository.all.filter { $0.group == group }
    }

    var body: some View {
        GeometryReader { geo in
            HStack(spacing: 0) {
                leftPane(width: min(330, geo.size.width * 0.42))
                Rectangle()
                    .fill(TWColor.ink.opacity(0.07))
                    .frame(width: 0.7)
                rightPane
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .twDeepLink)) { note in
            guard let cmd = note.object as? String, cmd.hasPrefix("lib:move:") else { return }
            let name = String(cmd.dropFirst("lib:move:".count))
            if let hit = MoveRepository.all.first(where: { $0.name == name }) {
                selectedCode = hit.code
                group = "全部"
            }
        }
        .sheet(isPresented: $showDetail) {
            MoveDetailSheet(move: selected)
                .environmentObject(store)
                .presentationDetents([.large])
                .presentationCornerRadius(28)
        }
    }

    private func leftPane(width: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("动作库")
                        .font(.tw(28, .heavy, .rounded))
                        .foregroundStyle(TWColor.ink)
                    Text("Duo 双栏 · 左选右看")
                        .font(.tw(10.5, .semibold))
                        .foregroundStyle(TWColor.mint)
                }
                Spacer()
                Text("\(MoveRepository.all.count)")
                    .font(.tw(20, .heavy, .rounded))
                    .foregroundStyle(TWColor.purple)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(MoveRepository.groups, id: \.self) { g in
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            withAnimation(.snappy(duration: 0.18)) { group = g }
                            if let first = (g == "全部" ? MoveRepository.all : MoveRepository.all.filter { $0.group == g }).first {
                                selectedCode = first.code
                            }
                        } label: {
                            Text(g)
                                .font(.tw(11, .bold))
                                .foregroundStyle(group == g ? .white : TWColor.ink2)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background {
                                    Capsule().fill(group == g
                                                   ? AnyShapeStyle(LinearGradient(colors: [TWColor.purple, TWColor.violet],
                                                                                  startPoint: .leading, endPoint: .trailing))
                                                   : AnyShapeStyle(TWColor.glass(0.48)))
                                }
                        }
                        .buttonStyle(.twQuiet)
                    }
                }
                .padding(.vertical, 1)
            }

            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(spacing: 6) {
                    ForEach(moves) { move in
                        row(move)
                    }
                }
                .padding(.bottom, 20)
            }
        }
        .padding(.leading, 18)
        .padding(.trailing, 10)
        .padding(.top, 6)
        .frame(width: width)
    }

    private func row(_ move: MoveItem) -> some View {
        let active = move.code == selectedCode
        return Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            withAnimation(.snappy(duration: 0.18)) { selectedCode = move.code }
        } label: {
            HStack(spacing: 9) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(TWColor.glass(active ? 0.7 : 0.4))
                    if let m = MoveRepository.media(for: move) {
                        Image(m.startAsset)
                            .resizable()
                            .scaledToFill()
                    } else {
                        Image(systemName: "figure.strengthtraining.traditional")
                            .font(.tw(16, .semibold))
                            .foregroundStyle(TWColor.ink3)
                    }
                }
                .frame(width: 38, height: 38)
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))

                VStack(alignment: .leading, spacing: 1) {
                    Text(move.name)
                        .font(.tw(12.5, .bold))
                        .foregroundStyle(TWColor.ink)
                        .lineLimit(1)
                    Text("\(move.group) · \(move.equipment)")
                        .font(.tw(9.5))
                        .foregroundStyle(TWColor.ink3)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                if store.favoriteMoves.contains(move.name) {
                    Image(systemName: "heart.fill")
                        .font(.tw(9))
                        .foregroundStyle(TWColor.pink)
                }
                if active {
                    Image(systemName: "chevron.right")
                        .font(.tw(8, .bold))
                        .foregroundStyle(TWColor.purple)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(active ? TWColor.purple.opacity(0.09) : Color.clear)
            }
        }
        .buttonStyle(.twQuiet)
    }

    private var rightPane: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 13) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(selected.name)
                            .font(.tw(25, .heavy, .rounded))
                            .foregroundStyle(TWColor.ink)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("\(selected.group) · \(selected.equipment) · \(selected.level)")
                            .font(.tw(11, .semibold))
                            .foregroundStyle(TWColor.ink3)
                    }
                    Spacer(minLength: 6)
                    Button {
                        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                        showDetail = true
                    } label: {
                        Text("详情")
                            .font(.tw(11.5, .bold))
                            .foregroundStyle(TWColor.purple)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 7)
                            .background { Capsule().fill(TWColor.purple.opacity(0.10)) }
                    }
                    .buttonStyle(.twQuiet)
                }

                Move3DView(move: selected)
                    .frame(height: 360)
                    .background {
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .fill(
                                RadialGradient(colors: [
                                    TWColor.mint.opacity(0.16),
                                    Color.clear
                                ], center: .center, startRadius: 8, endRadius: 220)
                            )
                    }
                    .overlay(alignment: .bottomLeading) {
                        HStack(spacing: 5) {
                            Circle().fill(TWColor.mint).frame(width: 5, height: 5)
                            Text("3D LIVE · 拖拽旋转")
                                .font(.tw(9, .semibold))
                                .tracking(1)
                                .foregroundStyle(TWColor.ink3)
                        }
                        .padding(12)
                    }

                if let media {
                    VStack(alignment: .leading, spacing: 7) {
                        Text("靶向肌群")
                            .font(.tw(13, .bold))
                            .foregroundStyle(TWColor.ink)
                        FlowTags(tags: Array(media.primary.prefix(3)), tint: TWColor.mint)
                        if !media.secondary.isEmpty {
                            Text("协同 " + media.secondary.prefix(4).joined(separator: " / "))
                                .font(.tw(10.5))
                                .foregroundStyle(TWColor.ink3)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("动作提示")
                        .font(.tw(13, .bold))
                        .foregroundStyle(TWColor.ink)
                    Text(selected.cue)
                        .font(.tw(12))
                        .foregroundStyle(TWColor.ink2)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .twGlass(radius: 16)

                Text("程序化 3D 预览；200 个动作按肌群与器械映射，不是原版扫描模型。")
                    .font(.tw(9.5))
                    .foregroundStyle(TWColor.ink3)
            }
            .padding(.horizontal, 18)
            .padding(.top, 6)
            .padding(.bottom, 20)
        }
    }
}

private struct FlowTags: View {
    let tags: [String]
    let tint: Color
    var body: some View {
        HStack(spacing: 6) {
            ForEach(tags, id: \.self) { t in
                Text(t)
                    .font(.tw(10, .semibold))
                    .foregroundStyle(tint)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background { Capsule().fill(tint.opacity(0.11)) }
            }
        }
    }
}
