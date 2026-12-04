import SwiftUI
import UIKit
import Photos

/// 动作图鉴长图：收藏版 / PR 版 / 月度总结 / 单动作 PR 卡，直接存相册或分享。
struct MovePosterSheet: View {
    @EnvironmentObject var store: TWStore
    @Environment(\.dismiss) private var dismiss
    @State private var mode = 0
    @State private var image: UIImage?
    @State private var shareURL: URL?
    @State private var toast = ""
    @State private var showToast = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    Picker("", selection: $mode) {
                        Text("收藏 \(store.favoriteMoves.count)").tag(0)
                        Text("PR 榜 \(store.prs.count)").tag(1)
                        Text("本月").tag(2)
                        Text("单动作").tag(3)
                    }
                    .pickerStyle(.segmented)

                    if let image {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .shadow(color: TWColor.purple.opacity(0.22), radius: 18, y: 10)
                    } else {
                        VStack(spacing: 8) {
                            Image(systemName: "photo.on.rectangle.angled")
                                .font(TWFont.display.weight(.semibold))
                                .foregroundStyle(TWColor.ink3)
                            Text("还没有可排版的记录")
                                .font(.tw(13))
                                .foregroundStyle(TWColor.ink3)
                        }
                        .frame(height: 460)
                    }

                    HStack(spacing: 10) {
                        Button {
                            guard let image else { return }
                            TWShareCard.save(image) { ok in
                                toast = ok ? "已存进相册" : "没有相册权限，去设置里打开"
                                showToast = true
                            }
                        } label: {
                            Label("存相册", systemImage: "square.and.arrow.down")
                                .font(TWFont.body.weight(.bold))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background {
                                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                                        .fill(LinearGradient(colors: [TWColor.purple, TWColor.violet],
                                                             startPoint: .leading, endPoint: .trailing))
                                }
                        }
                        .buttonStyle(.twQuiet)

                        if let shareURL, let image {
                            ShareLink(item: shareURL,
                                      preview: SharePreview("Persist 动作图鉴",
                                                            image: Image(uiImage: image))) {
                                Label("分享", systemImage: "square.and.arrow.up")
                                    .font(TWFont.body.weight(.bold))
                                    .foregroundStyle(TWColor.purple)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background {
                                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                                            .fill(TWColor.purple.opacity(0.12))
                                    }
                            }
                            .buttonStyle(.twQuiet)
                        }
                    }

                    Text("收藏版按收藏顺序，PR 榜按成绩排序；本月看训练量，单动作卡挑成绩最好的一个。")
                        .font(.tw(10.5))
                        .foregroundStyle(TWColor.ink3)
                        .multilineTextAlignment(.center)
                }
                .padding(18)
            }
            .background(AuroraBG())
            .navigationTitle("动作图鉴")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                        .font(TWFont.body.weight(.bold))
                        .foregroundStyle(TWColor.purple)
                }
            }
        }
        .onAppear { render() }
        .onChange(of: mode) { _ in render() }
        .alert("", isPresented: $showToast) {
            Button("好", role: .cancel) {}
        } message: {
            Text(toast)
        }
    }

    @MainActor
    private func render() {
        let ui: UIImage?
        let name: String
        switch mode {
        case 2:
            ui = MovePoster.renderMonthly(store: store)
            name = "本月"
        case 3:
            ui = MovePoster.renderSinglePR(store: store)
            name = "单动作"
        default:
            let items = selectedItems()
            guard !items.isEmpty else {
                image = nil
                shareURL = nil
                return
            }
            let heading = mode == 0 ? "我的收藏" : "我的力量名片"
            ui = MovePoster.render(items: items, heading: heading)
            name = mode == 0 ? "收藏" : "PR"
        }
        guard let ui else {
            image = nil
            shareURL = nil
            return
        }
        image = ui
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("Persist-动作图鉴-\(name).png")
        if let data = ui.pngData(), (try? data.write(to: url)) != nil {
            shareURL = url
        } else {
            shareURL = nil
        }
    }

    private func selectedItems() -> [MovePosterItem] {
        var moves: [MoveItem] = []
        if mode == 0 {
            moves = store.favoriteMoves.compactMap { name in
                MoveRepository.all.first(where: { $0.name == name })
            }
        } else {
            moves = MoveRepository.all
                .filter { store.prs[$0.name] != nil }
                .sorted {
                    let a = prValue(store.prs[$0.name] ?? "")
                    let b = prValue(store.prs[$1.name] ?? "")
                    if abs(a - b) > 0.001 { return a > b }
                    return $0.code < $1.code
                }
        }
        if moves.isEmpty { moves = Array(MoveRepository.all.prefix(8)) }
        return moves.prefix(8).map { move in
            MovePosterItem(move: move, pr: store.prs[move.name] ?? "未记录")
        }
    }

    private func prValue(_ text: String) -> Double {
        let number = text.prefix { $0.isNumber || $0 == "." }
        return Double(number) ?? 0
    }
}

struct MovePosterItem: Identifiable {
    var id: String { move.code }
    let move: MoveItem
    let pr: String
}

enum MovePoster {
    @MainActor
    static func render(items: [MovePosterItem], heading: String) -> UIImage? {
        let card = MovePosterContent(items: items, heading: heading)
            .frame(width: 360, height: 640)
        let renderer = ImageRenderer(content: card)
        renderer.scale = 3
        return renderer.uiImage
    }

    @MainActor
    static func renderMonthly(store: TWStore) -> UIImage? {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM"
        let month = f.string(from: Date())
        let sessions = store.sessions.filter { $0.date.hasPrefix(month) }
        guard !sessions.isEmpty else { return nil }
        let records = sessions.flatMap { $0.records ?? [] }.filter { $0.warmup != true }
        let sets = records.count
        let tonnage = records.reduce(0) { $0 + $1.weight * Double($1.reps) }
        let days = Set(sessions.map(\.date)).count
        let groups = store.weeklyGroupSets(days: 31)
        let topMoves = Dictionary(grouping: records, by: \.move)
            .mapValues(\.count)
            .sorted { $0.value > $1.value }
            .prefix(4)
        let prCount = store.prs.count

        let card = MovePosterMonthly(month: month, days: days, sets: sets,
                                     tonnage: tonnage, prCount: prCount,
                                     groups: Array(groups.prefix(4)),
                                     topMoves: Array(topMoves))
            .frame(width: 360, height: 640)
        let renderer = ImageRenderer(content: card)
        renderer.scale = 3
        return renderer.uiImage
    }

    @MainActor
    static func renderSinglePR(store: TWStore) -> UIImage? {
        let ranked = MoveRepository.all
            .filter { store.prs[$0.name] != nil }
            .sorted {
                let a = number(store.prs[$0.name] ?? "")
                let b = number(store.prs[$1.name] ?? "")
                if abs(a - b) > 0.001 { return a > b }
                return $0.code < $1.code
            }
        guard let move = ranked.first else { return nil }
        let card = MovePosterSinglePR(move: move,
                                      pr: store.prs[move.name] ?? "未记录",
                                      e1rm: store.prBest[move.name] ?? 0)
            .frame(width: 360, height: 640)
        let renderer = ImageRenderer(content: card)
        renderer.scale = 3
        return renderer.uiImage
    }

    private static func number(_ text: String) -> Double {
        Double(text.prefix { $0.isNumber || $0 == "." }) ?? 0
    }
}

struct MovePosterMonthly: View {
    let month: String
    let days: Int
    let sets: Int
    let tonnage: Double
    let prCount: Int
    let groups: [(group: String, sets: Int)]
    let topMoves: [(key: String, value: Int)]

    var body: some View {
        ZStack {
            LinearGradient(colors: [
                Color(red: 0.07, green: 0.08, blue: 0.18),
                Color(red: 0.25, green: 0.13, blue: 0.40),
                Color(red: 0.45, green: 0.20, blue: 0.34)
            ], startPoint: .topLeading, endPoint: .bottomTrailing)
            Circle()
                .fill(Color(red: 1.0, green: 0.45, blue: 0.60).opacity(0.22))
                .frame(width: 260, height: 260).blur(radius: 80)
                .offset(x: 150, y: -200)

            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Label("Persist", systemImage: "bolt.heart.fill")
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                    Spacer()
                    Text(month).font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.5))
                }
                .foregroundStyle(.white.opacity(0.9))

                Text("本月训练总结")
                    .font(.system(size: 28, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.top, 16)

                Text("练了 \(days) 天 · \(sets) 组 · \(Int(tonnage))kg 容量")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.62))
                    .padding(.top, 5)

                HStack(spacing: 8) {
                    bigStat("\(days)", "训练天数")
                    bigStat("\(sets)", "总组数")
                    bigStat("\(Int(tonnage))", "总容量 kg")
                }
                .padding(.top, 18)

                VStack(alignment: .leading, spacing: 9) {
                    Text("肌群分布")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white.opacity(0.55))
                    ForEach(Array(groups.enumerated()), id: \.offset) { _, row in
                        HStack(spacing: 8) {
                            Text(row.group).font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.white).frame(width: 34, alignment: .leading)
                            GeometryReader { geo in
                                Capsule().fill(.white.opacity(0.12))
                                    .overlay(alignment: .leading) {
                                        Capsule().fill(Color(red: 0.98, green: 0.50, blue: 0.68))
                                            .frame(width: geo.size.width * min(1, Double(row.sets) / 30))
                                    }
                            }
                            .frame(height: 6)
                            Text("\(row.sets)").font(.system(size: 10, weight: .bold))
                                .foregroundStyle(.white.opacity(0.7)).frame(width: 24, alignment: .trailing)
                        }
                    }
                }
                .padding(.top, 20)

                VStack(alignment: .leading, spacing: 7) {
                    Text("练得最多")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white.opacity(0.55))
                    ForEach(Array(topMoves.enumerated()), id: \.offset) { index, row in
                        HStack {
                            Text("\(index + 1). \(row.key)")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.white)
                            Spacer()
                            Text("\(row.value) 组")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(.white.opacity(0.55))
                        }
                    }
                }
                .padding(.top, 20)

                Spacer(minLength: 0)

                HStack {
                    Text("累计 PR \(prCount) 个")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.6))
                    Spacer()
                    Text("本机记录，不含模拟数据")
                        .font(.system(size: 8))
                        .foregroundStyle(.white.opacity(0.35))
                }
            }
            .padding(20)
        }
    }

    private func bigStat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.system(size: 23, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            Text(label)
                .font(.system(size: 8.5, weight: .medium))
                .foregroundStyle(.white.opacity(0.5))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background { RoundedRectangle(cornerRadius: 12).fill(.white.opacity(0.07)) }
    }
}

struct MovePosterSinglePR: View {
    let move: MoveItem
    let pr: String
    let e1rm: Double

    var body: some View {
        ZStack {
            LinearGradient(colors: [
                Color(red: 0.10, green: 0.07, blue: 0.18),
                Color(red: 0.34, green: 0.16, blue: 0.45),
                Color(red: 0.60, green: 0.25, blue: 0.38)
            ], startPoint: .topLeading, endPoint: .bottomTrailing)

            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Label("Persist", systemImage: "bolt.heart.fill")
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                    Spacer()
                    Text("个人纪录").font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.5))
                }
                .foregroundStyle(.white.opacity(0.9))

                Text("这一下，算数。")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.55))
                    .padding(.top, 18)

                Text(move.name)
                    .font(.system(size: 30, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.top, 6)

                if let media = MoveMediaLibrary.media(for: move.name) {
                    Image(media.startAsset)
                        .resizable()
                        .scaledToFill()
                        .frame(height: 250)
                        .frame(maxWidth: .infinity)
                        .clipped()
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .padding(.top, 16)
                }

                Text(pr)
                    .font(.system(size: 36, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.top, 16)

                if e1rm > 0 {
                    Text("估算 1RM \(Int(e1rm))kg")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.55))
                        .padding(.top, 2)
                }

                Spacer(minLength: 0)

                Text("图示：Free Exercise DB · 本机记录")
                    .font(.system(size: 8))
                    .foregroundStyle(.white.opacity(0.35))
            }
            .padding(20)
        }
    }
}

struct MovePosterContent: View {
    let items: [MovePosterItem]
    let heading: String

    var body: some View {
        ZStack {
            LinearGradient(colors: [
                Color(red: 0.10, green: 0.07, blue: 0.18),
                Color(red: 0.24, green: 0.14, blue: 0.42),
                Color(red: 0.40, green: 0.22, blue: 0.58)
            ], startPoint: .topLeading, endPoint: .bottomTrailing)

            Circle()
                .fill(Color(red: 0.95, green: 0.48, blue: 0.72).opacity(0.22))
                .frame(width: 240, height: 240)
                .blur(radius: 70)
                .offset(x: 150, y: -180)
            Circle()
                .fill(Color(red: 0.45, green: 0.35, blue: 1.0).opacity(0.22))
                .frame(width: 240, height: 240)
                .blur(radius: 80)
                .offset(x: -150, y: 240)

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Image(systemName: "bolt.heart.fill")
                        .font(.system(size: 12, weight: .bold))
                    Text("Persist")
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                    Spacer()
                    Text("动作图鉴")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.55))
                }
                .foregroundStyle(.white.opacity(0.9))

                Text(heading)
                    .font(.system(size: 27, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.top, 14)

                Text("\(items.count) 个动作 · 来自本机训练记录")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.55))
                    .padding(.top, 4)

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 9), GridItem(.flexible(), spacing: 9)],
                          spacing: 9) {
                    ForEach(items.prefix(8)) { item in
                        VStack(alignment: .leading, spacing: 4) {
                            if let media = MoveMediaLibrary.media(for: item.move.name) {
                                Image(media.startAsset)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(height: 78)
                                    .frame(maxWidth: .infinity)
                                    .clipped()
                                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                            }
                            Text(item.move.name)
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            Text(item.pr)
                                .font(.system(size: 9, weight: .medium))
                                .foregroundStyle(.white.opacity(0.52))
                                .lineLimit(1)
                        }
                        .padding(7)
                        .background {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(.white.opacity(0.075))
                        }
                    }
                }
                .padding(.top, 16)

                Spacer(minLength: 0)

                HStack(spacing: 5) {
                    Image(systemName: "iphone")
                        .font(.system(size: 8))
                    Text("Persist · 本机记录，不含模拟数据")
                        .font(.system(size: 8))
                }
                .foregroundStyle(.white.opacity(0.38))
            }
            .padding(20)
        }
    }
}
