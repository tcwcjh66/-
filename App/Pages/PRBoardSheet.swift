import SwiftUI
import UIKit

/// 3.113：个人纪录榜。把全部训练里每个动作的历史最佳 e1RM、最大重量组、组数与日期集中展示。
struct PRBoardSheet: View {
    @EnvironmentObject private var store: TWStore
    @Environment(\.dismiss) private var dismiss

    @State private var query = ""
    @State private var sort: TWPRBoardSort = .e1rm
    @State private var moveDetail: MoveHistoryTarget?
    @State private var shareImg: UIImage?
    @State private var cardMsg: String?

    private var allRows: [TWPRBoardRow] {
        TWPRBoard.build(from: store.prBoardInputs())
    }

    private var rows: [TWPRBoardRow] {
        TWPRBoard.ranked(allRows, query: query, sort: sort)
    }

    var body: some View {
        ZStack {
            AuroraBG()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    Capsule()
                        .fill(TWColor.ink3.opacity(0.35))
                        .frame(width: 34, height: 4)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 8)

                    header

                    if allRows.isEmpty {
                        emptyCard
                    } else {
                        searchBar
                        sortChips
                        if !rows.isEmpty { shareRow }
                        if rows.isEmpty {
                            noMatchCard
                        } else {
                            ForEach(Array(rows.enumerated()), id: \.element.id) { pair in
                                rowCard(rank: pair.offset + 1, row: pair.element)
                            }
                        }
                    }

                    Text("1RM 为 Epley 估算，只用于同一动作的纵向比较；只统计有重量、次数 1–30 的正式组。")
                        .font(.tw(10.5))
                        .foregroundStyle(TWColor.ink3)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.bottom, 24)
                }
                .padding(.horizontal, 18)
            }
            .scrollDismissesKeyboard(.immediately)
        }
        .sheet(item: $moveDetail) { target in
            MoveHistorySheet(move: target.name)
                .environmentObject(store)
                .presentationDetents([.large])
                .presentationCornerRadius(28)
        }
        .onAppear { refreshShareImage() }
        .onChange(of: rows) { _, _ in refreshShareImage() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("prBoardSheet")
    }

    private var shareRow: some View {
        HStack(spacing: 10) {
            Button {
                saveCard()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: cardMsg == nil ? "square.and.arrow.down" : "checkmark.circle.fill")
                        .font(.tw(12.5, .bold))
                    Text(cardMsg ?? "存到相册")
                        .font(.tw(13.5, .bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .background {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(LinearGradient(colors: [TWColor.purple, TWColor.violet],
                                             startPoint: .leading, endPoint: .trailing))
                }
            }
            .buttonStyle(.twQuiet)
            .accessibilityIdentifier("prSaveCard")

            if let img = shareImg {
                ShareLink(item: Image(uiImage: img),
                          preview: SharePreview("Persist 个人纪录榜", image: Image(uiImage: img))) {
                    HStack(spacing: 6) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.tw(12.5, .bold))
                        Text("分享长图")
                            .font(.tw(13.5, .bold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                    .foregroundStyle(TWColor.purple)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(TWColor.purple.opacity(0.12))
                    }
                }
                .buttonStyle(.twQuiet)
                .accessibilityIdentifier("prShareCard")
            }
        }
    }

    @MainActor
    private func refreshShareImage() {
        guard !rows.isEmpty else {
            shareImg = nil
            return
        }
        shareImg = TWPRCard.render(TWInsightShare.pr(rows, limit: 5))
    }

    @MainActor
    private func saveCard() {
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        guard !rows.isEmpty else { return }
        guard let img = shareImg ?? TWPRCard.render(TWInsightShare.pr(rows, limit: 5)) else {
            cardMsg = "渲染失败"
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { cardMsg = nil }
            return
        }
        shareImg = img
        TWShareCard.save(img) { ok in
            cardMsg = ok ? "已存进相簿" : "没存成，去设置给相册权限"
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { cardMsg = nil }
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 7) {
                    Image(systemName: "trophy.fill")
                        .font(.tw(19, .bold))
                        .foregroundStyle(TWColor.amber)
                    Text("个人纪录榜")
                        .font(.tw(26, .heavy))
                        .foregroundStyle(TWColor.ink)
                        .accessibilityIdentifier("prBoardTitle")
                }
                Text(allRows.isEmpty
                     ? "练出带重量的一组，这里就会记下你的最好成绩"
                     : "\(allRows.count) 个动作 · 点任意一项看它的历史曲线")
                    .font(.tw(11.5))
                    .foregroundStyle(TWColor.ink3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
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
            .accessibilityLabel("关闭个人纪录榜")
            .accessibilityIdentifier("prBoardClose")
        }
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.tw(12.5, .semibold))
                .foregroundStyle(TWColor.ink3)
            TextField("搜动作名，如卧推", text: $query)
                .font(.tw(13))
                .foregroundStyle(TWColor.ink)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .accessibilityIdentifier("prBoardSearch")
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.tw(14))
                        .foregroundStyle(TWColor.ink3.opacity(0.7))
                }
                .buttonStyle(.twQuiet)
                .accessibilityLabel("清空动作搜索")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background {
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(TWColor.glass(0.55))
        }
    }

    private var sortChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 7) {
                ForEach(TWPRBoardSort.allCases) { option in
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        sort = option
                    } label: {
                        Text(option.title)
                            .font(.tw(11.5, .bold))
                            .foregroundStyle(sort == option ? .white : TWColor.ink2)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 7)
                            .background {
                                Capsule().fill(sort == option ? TWColor.purple : TWColor.glass(0.5))
                            }
                    }
                    .buttonStyle(.twQuiet)
                    .accessibilityIdentifier("prBoardSort-\(option.id)")
                    .accessibilityAddTraits(sort == option ? .isSelected : [])
                }
            }
        }
    }

    private var emptyCard: some View {
        VStack(spacing: 9) {
            Image(systemName: "trophy")
                .font(.tw(28, .light))
                .foregroundStyle(TWColor.amber.opacity(0.8))
            Text("还没有个人纪录")
                .font(.tw(15, .bold))
                .foregroundStyle(TWColor.ink)
            Text("做一组带重量的正式训练后，这里会按动作列出最好 e1RM 和最大重量。")
                .font(.tw(11.5))
                .foregroundStyle(TWColor.ink3)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .padding(.horizontal, 18)
        .twGlass(radius: 18)
        .accessibilityIdentifier("prBoardEmpty")
    }

    private var noMatchCard: some View {
        VStack(spacing: 6) {
            Text("没有匹配「\(query)」的动作")
                .font(.tw(13, .bold))
                .foregroundStyle(TWColor.ink)
            Text("换个关键词，或者清空搜索看完整榜单。")
                .font(.tw(11))
                .foregroundStyle(TWColor.ink3)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 22)
        .twGlass(radius: 16)
        .accessibilityIdentifier("prBoardNoMatch")
    }

    private func rowCard(rank: Int, row: TWPRBoardRow) -> some View {
        Button {
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            moveDetail = MoveHistoryTarget(name: row.move)
        } label: {
            HStack(alignment: .center, spacing: 10) {
                rankBadge(rank)
                VStack(alignment: .leading, spacing: 3) {
                    Text(row.move)
                        .font(.tw(14, .bold))
                        .foregroundStyle(TWColor.ink)
                        .lineLimit(1)
                    Text("最佳 \(row.bestText) · \(row.bestDateShort)")
                        .font(.tw(10.5))
                        .foregroundStyle(TWColor.ink2)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Text("最大重量 \(row.heaviestText) · \(row.heaviestDateShort) · \(row.formalSets) 组")
                        .font(.tw(9.5))
                        .foregroundStyle(TWColor.ink3)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 1) {
                    Text(TWTrainingDigest.fmtKg(row.bestE1RM))
                        .font(.tw(19, .heavy))
                        .foregroundStyle(TWColor.purple)
                        .monospacedDigit()
                    Text("e1RM kg")
                        .font(.tw(8.5, .semibold))
                        .foregroundStyle(TWColor.ink3)
                }
                Image(systemName: "chevron.right")
                    .font(.tw(9.5, .bold))
                    .foregroundStyle(TWColor.ink3.opacity(0.7))
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .twGlass(radius: 16)
        }
        .buttonStyle(.twQuiet)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(row.move)，估算 1RM \(row.e1rmText)，历史最佳 \(row.bestText)，最大重量 \(row.heaviestText)，\(row.formalSets) 组")
        .accessibilityHint("查看这个动作的历史")
        .accessibilityIdentifier("prBoardRow-\(rank - 1)")
    }

    private func rankBadge(_ rank: Int) -> some View {
        let tint: Color = rank == 1 ? TWColor.amber : (rank == 2 ? TWColor.blue : (rank == 3 ? TWColor.coral : TWColor.ink3))
        return Text("\(rank)")
            .font(.tw(11, .heavy))
            .foregroundStyle(rank <= 3 ? .white : TWColor.ink2)
            .frame(width: 24, height: 24)
            .background {
                Circle().fill(rank <= 3 ? tint.opacity(0.9) : TWColor.glass(0.5))
            }
            .monospacedDigit()
    }
}