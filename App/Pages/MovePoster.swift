import SwiftUI
import UIKit
import Photos

/// 动作图鉴长图：收藏版 / PR 版，最多 8 个动作，直接存相册或分享。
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
                        Text("我的收藏 \(store.favoriteMoves.count)").tag(0)
                        Text("我的 PR \(store.prs.count)").tag(1)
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
                                .font(.tw(28, .semibold))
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
                                .font(.tw(14, .bold))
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
                                    .font(.tw(14, .bold))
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

                    Text("最多放 8 个动作。收藏版按你收藏的顺序，PR 版按成绩排序。")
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
                        .font(.tw(14, .bold))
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
        let items = selectedItems()
        guard !items.isEmpty else {
            image = nil
            shareURL = nil
            return
        }
        let heading = mode == 0 ? "我的收藏" : "我的力量名片"
        guard let ui = MovePoster.render(items: items, heading: heading) else { return }
        image = ui
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("Persist-动作图鉴-\(mode == 0 ? "收藏" : "PR").png")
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
