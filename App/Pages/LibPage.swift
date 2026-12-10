import SwiftUI
import UIKit
import Combine
import SafariServices

struct LibPage: View {
    @EnvironmentObject var store: TWStore
    @State private var group: String = "全部"
    @State private var query: String = ""
    @State private var queryDraft: String = ""
    @State private var gearFilter: String = "全部"
    @AppStorage("tw.lib.onlyNewMedia") private var onlyNewMedia = false
    @AppStorage("tw.lib.videoOnly") private var videoOnly = false
    @State private var searchWork: DispatchWorkItem?
    @AppStorage("tw.lib.recent") private var recentRaw = ""
    @State private var detail: MoveItem?
    @State private var pickOffset: Int = 0
    @State private var showPoster: Bool = false
    @State private var showPoseAudit: Bool = false
    @State private var poseAuditPage: Int = 0

    private var filtered: [MoveItem] {
        let base = MoveRepository.search(MoveFilter(group: group,
                                                    equipment: gearFilter,
                                                    query: query,
                                                    favorites: Set(store.favoriteMoves)))
        var result = base
        if onlyNewMedia {
            // 新增的 157 条：112 条有独立实拍，第三批 45 条只有程序化 3D。
            // 没有 media 的也归进新增，否则筛出来只有 112 条，和文案对不上。
            result = result.filter { item in
                guard let code = MoveRepository.media(for: item)?.code else { return true }
                guard let n = Int(code.dropFirst(3)) else { return false }
                return n >= 89
            }
        }
        if videoOnly {
            result = result.filter { !$0.video.isEmpty }
        }
        return result
    }

    private var filterAccessibilityLabel: String {
        var parts: [String] = []
        if onlyNewMedia { parts.append("新增 157 条") }
        if videoOnly { parts.append("只看精讲视频") }
        return parts.isEmpty ? "筛选动作库" : "当前筛选：" + parts.joined(separator: "、")
    }

    private var videoCount: Int {
        MoveRepository.all.filter { !$0.video.isEmpty }.count
    }

    private var recentSearches: [String] {
        recentRaw.split(separator: "|").map(String.init).filter { !$0.isEmpty }
    }

    private var picks: [MovePick] {
        TrainingEcosystem.todayPicks(store: store, offset: pickOffset)
    }

    private var showingPicks: Bool {
        group == "全部" && gearFilter == "全部" && query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(spacing: 14) {
            ZStack(alignment: .topTrailing) {
                PageHeader(title: "动作库",
                           subtitle: "\(MoveRepository.all.count) 个动作 · \(videoCount) 个精讲 · 高模 3D 彩色")
                Button {
                    UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                    showPoster = true
                } label: {
                    Image(systemName: "square.and.arrow.up")
                        .font(.tw(15, .semibold))
                        .foregroundStyle(TWColor.purple)
                        .frame(width: 38, height: 38)
                        .background { Circle().fill(TWColor.glass(0.55)) }
                }
                .buttonStyle(.twQuiet)
                .padding(.top, 2)
            }

            searchBar

            if queryDraft.isEmpty, !recentSearches.isEmpty {
                recentSearchRow
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(MoveRepository.groups, id: \.self) { item in
                        Button {
                            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                            withAnimation(.snappy(duration: 0.22)) { group = item }
                        } label: {
                            Text(item)
                                .font(.tw(14, group == item ? .bold : .medium))
                                .foregroundStyle(group == item ? .white : TWColor.ink2)
                                .padding(.horizontal, 15)
                                .padding(.vertical, 9)
                                .background {
                                    Capsule(style: .continuous)
                                        .fill(group == item
                                              ? AnyShapeStyle(LinearGradient(colors: [TWColor.purple, TWColor.violet],
                                                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                                              : AnyShapeStyle(TWColor.glass(0.60)))
                                }
                                .contentShape(Capsule(style: .continuous))
                        }
                        .buttonStyle(.twQuiet)
                    }
                }
                .padding(.vertical, 2)
            }
            .twTrailingFade(0.09)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(MoveRepository.equipmentOptions.filter {
                        $0 == "全部" || store.ownedGear.contains($0)
                    }, id: \.self) { item in
                        Button {
                            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                            withAnimation(.snappy(duration: 0.2)) { gearFilter = item }
                        } label: {
                            Text(item)
                                .font(.tw(12.5, gearFilter == item ? .bold : .medium))
                                .foregroundStyle(gearFilter == item ? TWColor.purple : TWColor.ink3)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 6)
                                .background {
                                    Capsule().fill(gearFilter == item ? TWColor.purple.opacity(0.13) : TWColor.glass(0.45))
                                }
                        }
                        .buttonStyle(.twQuiet)
                    }
                    Spacer(minLength: 0)
                }
            }
            .twTrailingFade(0.09)

            if showingPicks, !picks.isEmpty {
                todayPicksSection
            }

            // 200 条动作不能再用普通 VStack：会一次性渲染所有行和图片，
            // 模拟器上能把动作库和详情 sheet 一起卡到 20 秒以上。
            LazyVStack(spacing: 10) {
                ForEach(filtered) { move in
                    moveRow(move)
                }
            }

            if filtered.isEmpty {
                Text(group == "收藏"
                     ? "还没有收藏的动作，点右侧的心形"
                     : (videoOnly ? "没有匹配的精讲视频，关掉筛选看全部动作" : "没有匹配的动作"))
                    .font(TWFont.body)
                    .foregroundStyle(TWColor.ink3)
                    .padding(.top, 40)
            }
        }
        .sheet(item: $detail) { move in
            MoveDetailSheet(move: move)
                .presentationDetents([.large])
                .presentationCornerRadius(28)
        }
        .sheet(isPresented: $showPoster) {
            MovePosterSheet()
                .environmentObject(store)
                .presentationDetents([.large])
                .presentationCornerRadius(28)
        }
        .sheet(isPresented: $showPoseAudit) {
            PoseAuditSheet(page: poseAuditPage)
                .presentationDetents([.large])
                .presentationCornerRadius(28)
        }
        .onAppear {
            // 验收专用：-twPoseAudit / -twPoseAuditPage 直接打开姿态审计页。
            let args = ProcessInfo.processInfo.arguments
            guard args.contains("-twPoseAudit") else { return }
            if let i = args.firstIndex(of: "-twPoseAuditPage"), args.count > i + 1,
               let n = Int(args[i + 1]) {
                poseAuditPage = n
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
                showPoseAudit = true
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .twDeepLink)) { note in
            guard let command = note.object as? String else { return }
            if command == "lib:video" {
                group = "全部"
                gearFilter = "全部"
                query = ""
                queryDraft = ""
                videoOnly = true
                return
            }
            guard command.hasPrefix("lib:move:") else { return }
            let name = String(command.dropFirst("lib:move:".count))
            if let move = MoveRepository.all.first(where: { $0.name == name }) {
                detail = move
            }
        }
    }

    // MARK: - 今日推荐

    private var todayPicksSection: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("今天练什么")
                        .font(.tw(18, .heavy))
                        .foregroundStyle(TWColor.ink)
                    Text("按恢复度、最近训练和手头器械挑的")
                        .font(.tw(11.5, .medium))
                        .foregroundStyle(TWColor.ink3)
                }
                Spacer(minLength: 0)
                Button {
                    UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                    withAnimation(.snappy(duration: 0.2)) { pickOffset += 3 }
                } label: {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(TWFont.caption.weight(.bold))
                        .foregroundStyle(TWColor.ink3)
                        .frame(width: 30, height: 30)
                        .background { Circle().fill(TWColor.glass(0.45)) }
                }
                .buttonStyle(.twQuiet)
                Button {
                    UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                    openPicks()
                } label: {
                    Text(store.sessionStart == nil ? "开练" : "加入训练")
                        .font(TWFont.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 8)
                        .background {
                            Capsule().fill(LinearGradient(colors: [TWColor.purple, TWColor.violet],
                                                          startPoint: .leading, endPoint: .trailing))
                        }
                }
                .buttonStyle(.twQuiet)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(picks) { pick in
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            detail = pick.move
                        } label: {
                            VStack(alignment: .leading, spacing: 8) {
                                MoveFigure(name: pick.move.name, size: 104)
                                Text(pick.move.name)
                                    .font(TWFont.body.weight(.bold))
                                    .foregroundStyle(TWColor.ink)
                                    .lineLimit(1)
                                Text(pick.reason)
                                    .font(TWFont.micro.weight(.medium))
                                    .foregroundStyle(TWColor.ink3)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                                    .frame(height: 30, alignment: .top)
                            }
                            .frame(width: 128, alignment: .leading)
                            .padding(10)
                            .twGlass(radius: 18)
                        }
                        .buttonStyle(.twQuiet)
                    }
                }
                .padding(.vertical, 2)
            }
            .twTrailingFade(0.09)
        }
        .padding(14)
        .twGlass(radius: 22)
    }

    private func openPicks() {
        guard !picks.isEmpty else { return }
        if store.sessionStart == nil {
            store.startSession(moves: picks.map(\.move.name))
        } else {
            for pick in picks { store.addMoveToSession(pick.move.name) }
        }
    }

    // MARK: - 搜索与行

    private var searchBar: some View {
        HStack(spacing: 9) {
            Image(systemName: "magnifyingglass")
                .font(.tw(15, .semibold))
                .foregroundStyle(TWColor.ink3)
            TextField("搜索动作、器械或肌群", text: $queryDraft)
                .font(TWFont.body.weight(.medium))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .accessibilityIdentifier("libSearchField")
                .onSubmit { commitSearch(queryDraft) }
                .onChange(of: queryDraft) { _, value in
                    // 200 条动作每次按键都重算会掉帧，180ms 后再过滤
                    searchWork?.cancel()
                    let task = DispatchWorkItem {
                        query = value.trimmingCharacters(in: .whitespacesAndNewlines)
                    }
                    searchWork = task
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.18, execute: task)
                }
            if !queryDraft.isEmpty {
                Button {
                    searchWork?.cancel()
                    queryDraft = ""
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.tw(15))
                        .foregroundStyle(TWColor.ink3)
                }
                .buttonStyle(.twQuiet)
                .accessibilityLabel("清空搜索")
            }
            Menu {
                Button {
                    onlyNewMedia = false
                } label: {
                    Label("全部配图", systemImage: onlyNewMedia ? "circle" : "checkmark.circle.fill")
                }
                Button {
                    onlyNewMedia = true
                } label: {
                    Label("新增 157 条", systemImage: onlyNewMedia ? "checkmark.circle.fill" : "circle")
                }
                Divider()
                Button {
                    videoOnly.toggle()
                } label: {
                    Label("只看精讲视频", systemImage: videoOnly ? "checkmark.circle.fill" : "circle")
                }
            } label: {
                Image(systemName: onlyNewMedia || videoOnly ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                    .font(.tw(16, .semibold))
                    .foregroundStyle(onlyNewMedia || videoOnly ? TWColor.purple : TWColor.ink3)
                    .frame(width: 28, height: 28)
            }
            .accessibilityLabel(filterAccessibilityLabel)
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 12)
        .twGlass(radius: 16, shadow: false)
    }

    private var recentSearchRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 7) {
                Image(systemName: "clock.arrow.circlepath")
                    .font(TWFont.micro.weight(.semibold))
                    .foregroundStyle(TWColor.ink3)
                ForEach(recentSearches.prefix(5), id: \.self) { item in
                    Button {
                        queryDraft = item
                        query = item
                    } label: {
                        Text(item)
                            .font(TWFont.micro.weight(.medium))
                            .foregroundStyle(TWColor.ink2)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background { Capsule().fill(TWColor.glass(0.45)) }
                    }
                    .buttonStyle(.twQuiet)
                    .accessibilityLabel("最近搜索 \(item)")
                }
                Spacer(minLength: 0)
            }
        }
        .twTrailingFade(0.09)
    }

    private func commitSearch(_ raw: String) {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        var list = recentSearches.filter { $0 != value }
        list.insert(value, at: 0)
        recentRaw = list.prefix(5).joined(separator: "|")
        queryDraft = value
        query = value
    }

    private func moveRow(_ move: MoveItem) -> some View {
        let favorite = store.favoriteMoves.contains(move.name)
        return HStack(spacing: 11) {
            MoveFigure(name: move.name, size: 54)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    Text(move.name)
                        .font(.tw(16, .bold))
                        .foregroundStyle(TWColor.ink)
                        .lineLimit(1)
                    if MoveRepository.media(for: move)?.approximate == true {
                        Text("示意")
                            .font(.tw(9, .bold))
                            .foregroundStyle(TWColor.amber)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background { Capsule().fill(TWColor.amber.opacity(0.14)) }
                    }
                    if !move.video.isEmpty {
                        Image(systemName: "play.rectangle.fill")
                            .font(.tw(9.5, .bold))
                            .foregroundStyle(TWColor.purple)
                            .accessibilityLabel("有精讲视频")
                    }
                }
                Text("\(move.group) · \(move.equipment) · \(move.level)")
                    .font(.tw(12.5, .medium))
                    .foregroundStyle(TWColor.ink3)
                    .lineLimit(1)
            }

            Spacer(minLength: 0)

            Text(store.prs[move.name] ?? "未记录")
                .font(.tw(11.5, store.prs[move.name] == nil ? .medium : .semibold))
                .foregroundStyle(store.prs[move.name] == nil ? TWColor.ink3 : TWColor.ink2)
                .lineLimit(1)

            Button {
                UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                withAnimation(.snappy(duration: 0.2)) { store.toggleFav(move.name) }
            } label: {
                Image(systemName: favorite ? "heart.fill" : "heart")
                    .font(.tw(18, .semibold))
                    .foregroundStyle(favorite ? TWColor.pink : TWColor.ink3.opacity(0.55))
                    .frame(width: 36, height: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.twQuiet)
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 11)
        .twGlass(radius: 17, shadow: false)
        .contentShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(move.name)，\(move.group)，\(move.equipment)，\(move.level)")
        .accessibilityValue(store.prs[move.name].map { "PR \($0)" } ?? "未记录 PR")
        .accessibilityHint("轻点查看动作详情")
        .onTapGesture {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            detail = move
        }
    }
}

struct MoveDetailSheet: View {
    @EnvironmentObject var store: TWStore
    @Environment(\.dismiss) private var dismiss
    @State private var move: MoveItem
    @State private var showPR = false
    @State private var videoLink: VideoLink?
    @AppStorage("tw.video.broken") private var brokenVideoRaw = ""
    /// 叠加对比选中的第二个动作，空 = 不对比
    @State private var compareMove: String = ""
    @State private var show3D = false

    init(move: MoveItem) {
        _move = State(initialValue: move)
    }

    private var favorite: Bool {
        store.favoriteMoves.contains(move.name)
    }

    private var media: MoveMedia? {
        MoveMediaLibrary.media(for: move.name)
    }

    /// 最近练过的其它动作，最多 8 个，拿来叠曲线比
    private var compareCandidates: [String] {
        var seen: [String] = []
        for session in store.sessions {
            for record in (session.records ?? []) where record.warmup != true && record.move != move.name && !seen.contains(record.move) {
                seen.append(record.move)
                if seen.count >= 8 { return seen }
            }
        }
        return seen
    }

    var body: some View {
        ZStack {
            AuroraBG()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Capsule()
                        .fill(TWColor.ink3.opacity(0.4))
                        .frame(width: 34, height: 4)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 8)

                    MoveHero(name: move.name)

                    HStack(alignment: .top, spacing: 12) {
                        Text(move.name)
                            .font(.tw(27, .heavy))
                            .foregroundStyle(TWColor.ink)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        Button {
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            withAnimation(.snappy(duration: 0.2)) { store.toggleFav(move.name) }
                        } label: {
                            Image(systemName: favorite ? "heart.fill" : "heart")
                                .font(TWFont.headline.weight(.semibold))
                                .foregroundStyle(favorite ? TWColor.pink : TWColor.ink3)
                                .frame(width: 42, height: 42)
                                .background {
                                    Circle().fill(TWColor.glass(0.55))
                                }
                        }
                        .buttonStyle(.twQuiet)
                    }

                    HStack(spacing: 8) {
                        GlassPill(text: move.group, tint: TWColor.purple)
                        GlassPill(text: move.equipment, tint: TWColor.blue)
                        GlassPill(text: move.level, tint: TWColor.amber)
                    }

                    Button {
                        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                        show3D = true
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "cube.transparent.fill")
                                .font(.tw(15, .semibold))
                            Text("3D 动作预览")
                                .font(.tw(13.5, .bold))
                            Spacer()
                            Text("拖拽旋转 · 60fps")
                                .font(.tw(10))
                                .foregroundStyle(TWColor.ink3)
                            Image(systemName: "chevron.right")
                                .font(.tw(9, .bold))
                                .foregroundStyle(TWColor.ink3)
                        }
                        .foregroundStyle(TWColor.ink)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 11)
                        .background {
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(TWColor.glass(0.48))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .strokeBorder(TWColor.mint.opacity(0.25), lineWidth: 1)
                                }
                        }
                    }
                    .buttonStyle(.twQuiet)
                    .accessibilityIdentifier("move3DButton")

                    if let media {
                        muscleBlock(media)
                    }

                    HStack(spacing: 11) {
                        Image(systemName: "trophy.fill")
                            .font(.tw(15, .semibold))
                            .foregroundStyle(TWColor.amber)
                            .frame(width: 34, height: 34)
                            .background {
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(TWColor.amber.opacity(0.12))
                            }

                        VStack(alignment: .leading, spacing: 2) {
                            Text("我的最好成绩")
                                .font(.tw(13, .bold))
                                .foregroundStyle(TWColor.ink)
                            Text(store.prs[move.name] ?? "还没记录")
                                .font(TWFont.caption)
                                .foregroundStyle(store.prs[move.name] == nil ? TWColor.ink3 : TWColor.ink2)
                        }

                        Spacer(minLength: 0)

                        Button {
                            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                            showPR = true
                        } label: {
                            Text(store.prs[move.name] == nil ? "记录" : "更新")
                                .font(.tw(12.5, .bold))
                                .foregroundStyle(TWColor.amber)
                                .padding(.horizontal, 13)
                                .padding(.vertical, 7)
                                .background {
                                    Capsule().fill(TWColor.amber.opacity(0.13))
                                }
                        }
                        .buttonStyle(.twQuiet)
                    }
                    .padding(14)
                    .twGlass()

                    trainingStatsBlock

                    StrengthCurveCard(points: store.e1rmPoints(move: move.name))

                    compareBlock

                    videoBlock

                    cardBlock(title: "动作要点", body: move.cue, tint: TWColor.mint, icon: "checkmark.seal.fill")

                    if !move.error.isEmpty {
                        cardBlock(title: "常见错误", body: move.error, tint: TWColor.amber, icon: "exclamationmark.triangle.fill")
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text("建议组次")
                            .font(TWFont.title.weight(.bold))
                            .foregroundStyle(TWColor.ink)
                        ForEach(["增肌：4 组 × 8–12 次，组间休 90 秒",
                                 "力量：5 组 × 3–5 次，组间休 3 分钟",
                                 "减脂：3 组 × 15–20 次，组间休 45 秒",
                                 "热身：2 组 × 20 次，用一半重量"], id: \.self) { line in
                            HStack(alignment: .top, spacing: 8) {
                                Circle().fill(TWColor.purple.opacity(0.55))
                                    .frame(width: 5, height: 5)
                                    .padding(.top, 7)
                                Text(line)
                                    .font(TWFont.body)
                                    .foregroundStyle(TWColor.ink2)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .twGlass()

                    alternativesBlock

                    Button {
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        if store.sessionStart == nil {
                            store.startSession(moves: [move.name])
                        } else {
                            store.addMoveToSession(move.name)
                        }
                        dismiss()
                    } label: {
                        Text(store.sessionStart == nil ? "用这个动作开练" : "加入本次训练")
                            .font(.tw(16, .bold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 15)
                            .background {
                                RoundedRectangle(cornerRadius: 15, style: .continuous)
                                    .fill(LinearGradient(colors: [TWColor.purple, TWColor.violet],
                                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                            }
                    }
                    .buttonStyle(.twQuiet)

                    Button {
                        dismiss()
                    } label: {
                        Text("知道了")
                            .font(.tw(16, .bold))
                            .foregroundStyle(TWColor.ink2)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background {
                                RoundedRectangle(cornerRadius: 15, style: .continuous)
                                    .fill(TWColor.glass(0.45))
                            }
                    }
                    .buttonStyle(.twQuiet)
                    .padding(.bottom, 26)
                }
                .padding(.horizontal, 18)
            }
        }
        .accessibilityIdentifier("moveDetailSheet")
        .sheet(isPresented: $showPR) {
            PRSheet(moveName: move.name,
                    current: store.prs[move.name]) { weight, reps in
                store.setPR(move.name, weight: weight, reps: reps)
            }
            .presentationDetents([.height(330)])
            .presentationCornerRadius(26)
        }
        .sheet(item: $videoLink) { link in
            SafariSheet(url: link.url)
                .ignoresSafeArea()
        }
        .sheet(isPresented: $show3D) {
            Move3DSheet(move: move, media: media)
                .accessibilityIdentifier("move3DSheet")
                .presentationDetents([.large])
                .presentationCornerRadius(28)
        }
    }

    // MARK: - 肌群

    private func muscleBlock(_ media: MoveMedia) -> some View {
        var tags: [String] = []
        for muscle in media.primary + media.secondary where !tags.contains(muscle) {
            tags.append(muscle)
        }
        return VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 6) {
                Image(systemName: "figure.strengthtraining.traditional")
                    .font(TWFont.body.weight(.semibold))
                    .foregroundStyle(TWColor.purple)
                Text("参与肌群")
                    .font(.tw(16, .bold))
                    .foregroundStyle(TWColor.ink)
                Spacer(minLength: 0)
                Text(media.approximate ? "图示：Free Exercise DB · 近似示意" : "图示：Free Exercise DB")
                    .font(.tw(9.5, .medium))
                    .foregroundStyle(media.approximate ? TWColor.amber : TWColor.ink3)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(Array(tags.enumerated()), id: \.offset) { index, muscle in
                        GlassPill(text: muscle,
                                  tint: index < media.primary.count ? TWColor.purple : TWColor.blue)
                    }
                }
                .padding(.vertical, 2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .twGlass(radius: 18)
    }

    private var trainingStatsBlock: some View {
        let stats = MoveRepository.stats(for: move, store: store)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "chart.bar.xaxis")
                    .font(TWFont.body.weight(.semibold))
                    .foregroundStyle(TWColor.mint)
                Text("训练轨迹")
                    .font(.tw(16, .bold))
                    .foregroundStyle(TWColor.ink)
                Spacer(minLength: 0)
                Button {
                    UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                    withAnimation(.snappy(duration: 0.2)) { store.toggleHiddenMove(move.name) }
                } label: {
                    Text(store.isHiddenMove(move.name) ? "恢复推荐" : "少推荐这个")
                        .font(.tw(10.5, .bold))
                        .foregroundStyle(store.isHiddenMove(move.name) ? TWColor.mint : TWColor.ink3)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background { Capsule().fill(TWColor.glass(0.45)) }
                }
                .buttonStyle(.twQuiet)
            }
            HStack(spacing: 0) {
                statCell("上次", stats.lastText)
                statCell("近 30 天", "\(stats.sets30) 组")
                statCell("总容量", stats.tonnage30 > 0 ? "\(Int(stats.tonnage30)) kg" : "—")
                statCell("累计", "\(stats.totalSets) 组")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .twGlass(radius: 18)
    }

    private func statCell(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.tw(9.5, .medium))
                .foregroundStyle(TWColor.ink3)
            Text(value)
                .font(.tw(13.5, .bold))
                .foregroundStyle(TWColor.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - 曲线叠加对比

    @ViewBuilder
    private var compareBlock: some View {
        let candidates = compareCandidates
        if !candidates.isEmpty {
            VStack(alignment: .leading, spacing: 9) {
                Text("叠加对比")
                    .font(.tw(12.5, .bold))
                    .foregroundStyle(TWColor.ink2)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 7) {
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            withAnimation(.snappy(duration: 0.2)) { compareMove = "" }
                        } label: {
                            compareChip("不对比", on: compareMove.isEmpty, tint: TWColor.ink2)
                        }
                        .buttonStyle(.twQuiet)

                        ForEach(candidates, id: \.self) { name in
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                withAnimation(.snappy(duration: 0.2)) {
                                    compareMove = compareMove == name ? "" : name
                                }
                            } label: {
                                compareChip(name, on: compareMove == name, tint: TWColor.blue)
                            }
                            .buttonStyle(.twQuiet)
                        }
                    }
                    .padding(.vertical, 2)
                }
                if !compareMove.isEmpty {
                    StrengthCurveCompareCard(primaryName: move.name,
                                             primary: store.e1rmPoints(move: move.name),
                                             secondaryName: compareMove,
                                             secondary: store.e1rmPoints(move: compareMove))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .twGlass(radius: 18)
        }
    }

    private func compareChip(_ text: String, on: Bool, tint: Color) -> some View {
        Text(text)
            .font(.tw(11, on ? .bold : .medium))
            .foregroundStyle(on ? .white : TWColor.ink2)
            .lineLimit(1)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background {
                Capsule().fill(on ? AnyShapeStyle(tint) : AnyShapeStyle(TWColor.glass(0.5)))
            }
    }

    // MARK: - 视频与替代动作

    private var videoIsBroken: Bool {
        VideoFeedback.isBroken(move.code, raw: brokenVideoRaw)
    }

    private var videoURLString: String {
        if !move.video.isEmpty, !videoIsBroken { return move.video }
        return moveSearchURL(move.name)
    }

    private func markVideoBroken() {
        brokenVideoRaw = VideoFeedback.markBroken(move.code, raw: brokenVideoRaw)
        if let url = URL(string: moveSearchURL(move.name)) {
            videoLink = VideoLink(url: url)
        }
    }

    private func restoreVideo() {
        brokenVideoRaw = VideoFeedback.restore(move.code, raw: brokenVideoRaw)
    }

    private var videoBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                if let url = URL(string: videoURLString) {
                    videoLink = VideoLink(url: url)
                }
            } label: {
                HStack(spacing: 12) {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(LinearGradient(colors: [TWColor.purple.opacity(0.20), TWColor.blue.opacity(0.12)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 54, height: 54)
                        .overlay {
                            Image(systemName: videoIsBroken ? "magnifyingglass" : "play.fill")
                                .font(.tw(19, .bold))
                                .foregroundStyle(TWColor.purple)
                        }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(videoIsBroken ? "搜同款教学" : (move.video.isEmpty ? "看教学视频" : "看精讲视频"))
                            .font(.tw(16, .bold))
                            .foregroundStyle(TWColor.ink)
                        Text(videoIsBroken
                             ? "直链已失效 · 抖音搜索兜底"
                             : (move.video.isEmpty
                                ? "App 内打开抖音网页，搜标准示范"
                                : "App 内直接看，不用跳出去"))
                            .font(.tw(12.5, .medium))
                            .foregroundStyle(TWColor.ink3)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "play.rectangle")
                        .font(TWFont.caption.weight(.bold))
                        .foregroundStyle(TWColor.purple)
                }
                .padding(14)
                .twGlass()
                .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            }
            .buttonStyle(.twQuiet)
            .accessibilityHint("在 App 内打开教学视频")

            if !move.video.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.circle")
                        .font(.tw(10.5, .semibold))
                        .foregroundStyle(TWColor.ink3)
                    Text(videoIsBroken ? "这条直链已标记失效" : "视频打不开？")
                        .font(.tw(10.5, .medium))
                        .foregroundStyle(TWColor.ink3)
                    Spacer(minLength: 0)
                    Button(videoIsBroken ? "恢复直链" : "标记失效并搜索") {
                        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                        if videoIsBroken { restoreVideo() } else { markVideoBroken() }
                    }
                    .font(.tw(10.5, .bold))
                    .foregroundStyle(videoIsBroken ? TWColor.mint : TWColor.purple)
                    .buttonStyle(.twQuiet)
                    .accessibilityHint(videoIsBroken ? "恢复这条精讲视频直链" : "标记直链失效，并改用抖音搜索")
                }
                .padding(.horizontal, 4)
            }
        }
    }

    @ViewBuilder
    private var alternativesBlock: some View {
        let alternatives = MoveRepository.alternatives(for: move)
        if !alternatives.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(TWFont.body.weight(.semibold))
                        .foregroundStyle(TWColor.blue)
                    Text("替代动作")
                        .font(.tw(16, .bold))
                        .foregroundStyle(TWColor.ink)
                    Spacer(minLength: 0)
                    Text("点一下直接换")
                        .font(.tw(10.5, .medium))
                        .foregroundStyle(TWColor.ink3)
                }
                ForEach(alternatives) { alternative in
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        withAnimation(.snappy(duration: 0.22)) {
                            compareMove = ""
                            move = alternative
                        }
                    } label: {
                        HStack(spacing: 10) {
                            MoveFigure(name: alternative.name, size: 38)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(alternative.name)
                                    .font(TWFont.body.weight(.bold))
                                    .foregroundStyle(TWColor.ink)
                                Text("\(alternative.group) · \(alternative.equipment) · \(alternative.level)")
                                    .font(TWFont.micro.weight(.medium))
                                    .foregroundStyle(TWColor.ink3)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right")
                                .font(TWFont.micro.weight(.bold))
                                .foregroundStyle(TWColor.ink3)
                        }
                        .padding(10)
                        .background {
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(TWColor.glass(0.35))
                        }
                    }
                    .buttonStyle(.twQuiet)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .twGlass(radius: 18)
        }
    }

    private func cardBlock(title: String, body: String, tint: Color, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(TWFont.body.weight(.semibold))
                    .foregroundStyle(tint)
                Text(title)
                    .font(.tw(16, .bold))
                    .foregroundStyle(TWColor.ink)
            }
            Text(body)
                .font(.tw(14.5))
                .foregroundStyle(TWColor.ink2)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .twGlass()
    }
}
