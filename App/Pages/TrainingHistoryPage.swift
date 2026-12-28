import SwiftUI
import UIKit

/// 3.108：全部训练记录。按月份归档，支持搜方案/训练日/动作/备注，并能把当前筛选结果导出成专项 CSV。
/// 3.109：新增全部 / 近 30 天 / 近 90 天 / 今年 时间范围筛选，统计、列表和导出同步跟随。
/// 3.110：新增近 6 周训练节奏与动作进步榜，跟随时间范围和搜索条件即时重算。
/// 3.111：支持按动作筛选、点进步榜看单动作历史、删除记录并撤销（联动重算 PR）。
struct TrainingHistoryPage: View {
    @EnvironmentObject private var store: TWStore
    @Environment(\.dismiss) private var dismiss

    @State private var query: String
    @State private var range: TWHistoryRange
    @State private var moveFilter: String
    @State private var detail: SessionLog?
    @State private var moveDetail: MoveHistoryTarget?
    @State private var deletedBackup: SessionLog?
    @State private var exportURL: URL?
    @State private var showRecycle = false
    @State private var showPRBoard = false
    @State private var showMonthlyReport = false
    @State private var dayDetail: HistoryDayTarget?
    @State private var didScrollToCalendar = false

    init() {
        // UI 验收可用 -twHistoryQuery 预置筛选词；正常启动为空。
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-twHistoryQuery"), i + 1 < args.count {
            _query = State(initialValue: args[i + 1])
        } else {
            _query = State(initialValue: "")
        }
        // UI 验收可用 -twHistoryRange 预置时间范围（all / 30 / 90 / ytd）；正常启动为全部。
        var initialRange: TWHistoryRange = .all
        if let i = args.firstIndex(of: "-twHistoryRange"), i + 1 < args.count {
            switch args[i + 1].lowercased() {
            case "30", "d30": initialRange = .d30
            case "90", "d90": initialRange = .d90
            case "ytd", "year": initialRange = .ytd
            default: initialRange = .all
            }
        }
        _range = State(initialValue: initialRange)
        // UI 验收可用 -twHistoryMove 预置动作筛选；正常启动为全部动作。
        if let i = args.firstIndex(of: "-twHistoryMove"), i + 1 < args.count,
           !args[i + 1].isEmpty {
            _moveFilter = State(initialValue: args[i + 1])
        } else {
            _moveFilter = State(initialValue: "")
        }
    }

    private func sessionContainsMove(_ s: SessionLog, _ move: String) -> Bool {
        guard !move.isEmpty else { return true }
        let code = store.moveCode(forName: move)
        let names = (s.moveNames ?? []) + (s.records ?? []).map { $0.move }
        if names.contains(move) { return true }
        return (s.records ?? []).contains { r in
            (r.moveCode ?? store.moveCode(forName: r.move)) == code
        }
    }

    /// 当前时间范围里练过的动作；按出现次数从多到少，方便常练动作排在前面。
    private var availableMoves: [String] {
        let today = DateFormatter.twDay.string(from: Date())
        var count: [String: Int] = [:]
        for s in store.sessions where range.includes(date: s.date, today: today) {
            var seen = Set<String>()
            let records = (s.records ?? []).filter { $0.warmup != true }
            if records.isEmpty {
                for m in (s.moveNames ?? []) {
                    let key = m.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !key.isEmpty, seen.insert(key).inserted { count[key, default: 0] += 1 }
                }
            } else {
                for r in records {
                    let key = r.move.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !key.isEmpty, seen.insert(key).inserted { count[key, default: 0] += 1 }
                }
            }
        }
        return count.keys.sorted { a, b in
            let ca = count[a] ?? 0, cb = count[b] ?? 0
            return ca != cb ? ca > cb : a < b
        }
    }

    private var filtered: [SessionLog] {
        let today = DateFormatter.twDay.string(from: Date())
        return store.sessions.filter { s in
            guard range.includes(date: s.date, today: today) else { return false }
            guard moveFilter.isEmpty || sessionContainsMove(s, moveFilter) else { return false }
            let records = s.records ?? []
            let moves = (s.moveNames ?? []) + records.map { $0.move }
            return TWTrainingDigest.matches(query: query,
                                            plan: s.plan,
                                            day: s.day,
                                            moves: moves,
                                            note: s.note)
        }
    }

    private struct MonthGroup: Identifiable {
        let key: String
        let title: String
        let items: [SessionLog]
        var id: String { key }
    }

    private var groups: [MonthGroup] {
        var bucket: [String: [SessionLog]] = [:]
        for s in filtered {
            bucket[TWTrainingDigest.monthKey(s.date), default: []].append(s)
        }
        return bucket.keys.sorted(by: >).map { key in
            let items = (bucket[key] ?? []).sorted { $0.date > $1.date }
            return MonthGroup(key: key, title: TWTrainingDigest.monthTitle(key), items: items)
        }
    }

    private var totalSets: Int { filtered.reduce(0) { $0 + $1.sets } }
    private var totalMinutes: Int { filtered.reduce(0) { $0 + $1.minutes } }
    private var totalTonnage: Double {
        filtered.reduce(0) { $0 + tonnage(of: $1) }
    }

    private func tonnage(of s: SessionLog) -> Double {
        if let t = s.tonnage { return t }
        return (s.records ?? []).filter { $0.warmup != true }
            .reduce(0) { $0 + $1.weight * Double($1.reps) }
    }

    private func digests(of s: SessionLog) -> [TWMovementDigest] {
        TWTrainingDigest.movements(from: (s.records ?? []).map {
            TWTrainingSetIn(move: $0.move, weight: $0.weight, reps: $0.reps,
                            warmup: $0.warmup == true)
        })
    }

    /// 只统计当前时间范围与搜索词命中的训练；旧记录没有逐组明细时不会凭空造进步。
    private var insightInputs: [TWTrainingCompareInput] {
        filtered.map { s in
            TWTrainingCompareInput(id: s.id, date: s.date, plan: s.plan, day: s.day,
                                   sets: s.sets, minutes: s.minutes, tonnage: tonnage(of: s),
                                   movements: digests(of: s))
        }
    }

    private var insightMoves: [TWInsightMove] {
        TWTrainingInsight.movers(in: insightInputs)
    }

    private var trendPoints: [TWWeekTrend] {
        let today = DateFormatter.twDay.string(from: Date())
        return TWTrainingTrend.points(in: insightInputs, weeks: 6, today: today)
    }

    private func refreshExport() {
        exportURL = filtered.isEmpty ? nil : store.exportTrainingCSVFile(filtered: filtered)
    }

    private func openDemoDetailIfNeeded() {
        let args = ProcessInfo.processInfo.arguments
        guard args.contains("-twOpenTrainingDetail"), detail == nil,
              let first = store.sessions.first else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            if detail == nil { detail = first }
        }
    }

    private func openDemoMoveHistoryIfNeeded() {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-twOpenMoveHistory"), i + 1 < args.count,
              moveDetail == nil else { return }
        let target = args[i + 1]
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            if moveDetail == nil { moveDetail = MoveHistoryTarget(name: target) }
        }
    }

    var body: some View {
        ZStack {
            AuroraBG()

            ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                // 搜索时一滑就收起键盘，结果列表不被挡住

                VStack(alignment: .leading, spacing: 14) {
                    Capsule()
                        .fill(TWColor.ink3.opacity(0.35))
                        .frame(width: 34, height: 4)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 8)

                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("全部训练记录")
                                .font(.tw(26, .heavy))
                                .foregroundStyle(TWColor.ink)
                            Text(store.sessions.isEmpty
                                 ? "练完点结束，记录就会出现在这里"
                                 : "\(store.sessions.count) 次训练 · 按月份归档")
                                .font(.tw(12))
                                .foregroundStyle(TWColor.ink3)
                        }
                        Spacer(minLength: 6)
                        Button {
                            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                            showPRBoard = true
                        } label: {
                            Image(systemName: "trophy.fill")
                                .font(.tw(13, .semibold))
                                .foregroundStyle(TWColor.amber)
                                .frame(width: 34, height: 34)
                                .background { Circle().fill(TWColor.glass(0.5)) }
                        }
                        .buttonStyle(.twQuiet)
                        .accessibilityLabel("个人纪录榜")
                        .accessibilityIdentifier("historyPRBoardButton")
                        Button {
                            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                            showRecycle = true
                        } label: {
                            ZStack(alignment: .topTrailing) {
                                Image(systemName: "clock.arrow.circlepath")
                                    .font(.tw(13, .semibold))
                                    .foregroundStyle(TWColor.ink2)
                                    .frame(width: 34, height: 34)
                                    .background { Circle().fill(TWColor.glass(0.5)) }
                                if !store.deletedSessions.isEmpty {
                                    Text("\(min(store.deletedSessions.count, 99))")
                                        .font(.tw(8.5, .heavy))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 4)
                                        .padding(.vertical, 1)
                                        .background { Capsule().fill(TWColor.coral) }
                                        .offset(x: 3, y: -2)
                                }
                            }
                        }
                        .buttonStyle(.twQuiet)
                        .accessibilityLabel("最近删除，\(store.deletedSessions.count) 条")
                        .accessibilityIdentifier("historyRecycleButton")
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

                    if store.sessions.isEmpty {
                        emptyCard
                    } else {
                        statsCard
                        searchBar
                        rangeChips
                        if !availableMoves.isEmpty {
                            moveFilterChips
                        }
                        trendSection
                        insightSection
                        if filtered.isEmpty {
                            noMatchCard
                        } else {
                            ForEach(groups) { group in
                                monthSection(group.title, items: group.items)
                            }
                        }
                    }

                    Text("只统计本机记录；热身组不计入正式组数和吨位。")
                        .font(TWFont.micro)
                        .foregroundStyle(TWColor.ink3)
                        .padding(.bottom, 24)
                }
                .padding(.horizontal, 18)
            }
            .scrollDismissesKeyboard(.immediately)
            .onAppear { scrollToCalendarIfNeeded(proxy) }
            .onChange(of: store.sessions.count) { _, _ in scrollToCalendarIfNeeded(proxy) }
            }
        }
        .overlay(alignment: .bottom) {
            if let removed = deletedBackup {
                undoBar(removed)
                    .padding(.horizontal, 18)
                    .padding(.bottom, 12)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .sheet(item: $detail) { s in
            SessionDetailSheet(session: s, onDelete: {
                deleteSession(s)
            })
            .environmentObject(store)
            .presentationDetents([.large])
            .presentationCornerRadius(28)
        }
        .sheet(item: $moveDetail) { target in
            MoveHistorySheet(move: target.name)
                .environmentObject(store)
                .presentationDetents([.large])
                .presentationCornerRadius(28)
        }
        .sheet(isPresented: $showRecycle) {
            RecycleBinSheet()
                .environmentObject(store)
                .presentationDetents([.large])
                .presentationCornerRadius(28)
        }
        .sheet(isPresented: $showPRBoard) {
            PRBoardSheet()
                .environmentObject(store)
                .presentationDetents([.large])
                .presentationCornerRadius(28)
        }
        .sheet(isPresented: $showMonthlyReport) {
            MonthlyReportSheet()
                .environmentObject(store)
                .presentationDetents([.large])
                .presentationCornerRadius(28)
        }
        .sheet(item: $dayDetail) { target in
            DaySessionsSheet(target: target)
                .environmentObject(store)
                .presentationDetents([.large])
                .presentationCornerRadius(28)
        }
        .onAppear {
            refreshExport()
            openDemoDetailIfNeeded()
            openDemoMoveHistoryIfNeeded()
            openDemoDayIfNeeded()
            let args = ProcessInfo.processInfo.arguments
            if args.contains("-twOpenRecycle") {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
                    if !showRecycle { showRecycle = true }
                }
            }
            if args.contains("-twOpenPRBoard") {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
                    if !showPRBoard { showPRBoard = true }
                }
            }
            if args.contains("-twOpenMonthlyReport") {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
                    if !showMonthlyReport { showMonthlyReport = true }
                }
            }
        }
        .onChange(of: query) { _, _ in refreshExport() }
        .onChange(of: moveFilter) { _, _ in refreshExport() }
        .onChange(of: range) { _, _ in
            moveFilter = ""
            refreshExport()
        }
        .onChange(of: store.sessions.count) { _, _ in
            refreshExport()
            openDemoDetailIfNeeded()
            openDemoDayIfNeeded()
        }
        .onChange(of: store.sessions.map { $0.note ?? "" }) { _, _ in refreshExport() }
        .task(id: deletedBackup?.id) {
            guard deletedBackup != nil else { return }
            try? await Task<Never, Never>.sleep(nanoseconds: 8_000_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.2)) { deletedBackup = nil }
        }
    }

    /// 截图验收用：带 -twOpenDayDemo 时打开最近一次训练日期对应的当天训练列表。
    private func openDemoDayIfNeeded() {
        guard ProcessInfo.processInfo.arguments.contains("-twOpenDayDemo"), dayDetail == nil,
              let latest = store.sessions.filter({ !$0.date.isEmpty })
                .sorted(by: { $0.date > $1.date }).first else { return }
        let date = latest.date
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
            if dayDetail == nil { dayDetail = HistoryDayTarget(date: date) }
        }
    }

    /// 截图验收用：带 -twScrollToCalendar 时在演示记录到位后把日历卡滚到视口顶部。
    private func scrollToCalendarIfNeeded(_ proxy: ScrollViewProxy) {
        let args = ProcessInfo.processInfo.arguments
        guard args.contains("-twScrollToCalendar"), !didScrollToCalendar, !store.sessions.isEmpty else { return }
        didScrollToCalendar = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
            withAnimation(.easeInOut(duration: 0.25)) {
                proxy.scrollTo("historyCalendarAnchor", anchor: .top)
            }
        }
    }

    private func deleteSession(_ s: SessionLog) {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        detail = nil
        withAnimation(.snappy(duration: 0.2)) {
            if let removed = store.deleteSession(id: s.id) {
                deletedBackup = removed
            }
        }
        refreshExport()
    }

    private func undoDelete() {
        guard let removed = deletedBackup else { return }
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        if store.restoreSession(removed) {
            withAnimation(.snappy(duration: 0.2)) { deletedBackup = nil }
            refreshExport()
        }
    }

    private func undoBar(_ removed: SessionLog) -> some View {
        HStack(spacing: 9) {
            Image(systemName: "trash.fill")
                .font(.tw(12, .bold))
                .foregroundStyle(TWColor.coral)
            Text("已删除 \(removed.date) 的记录")
                .font(.tw(12, .semibold))
                .foregroundStyle(TWColor.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 4)
            Button {
                undoDelete()
            } label: {
                Text("撤销")
                    .font(.tw(12, .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 6)
                    .background { Capsule().fill(TWColor.purple) }
            }
            .buttonStyle(.twQuiet)
            .accessibilityIdentifier("sessionUndoButton")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .twGlass(radius: 16)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("sessionUndoBar")
    }

    private var emptyCard: some View {
        VStack(spacing: 9) {
            Image(systemName: "figure.strengthtraining.traditional")
                .font(.tw(25, .bold))
                .foregroundStyle(TWColor.purple)
            Text("还没有训练记录")
                .font(.tw(15, .bold))
                .foregroundStyle(TWColor.ink)
            Text("回到训练页记完组数再点「结束」，这里会按动作和月份帮你整理好。")
                .font(.tw(11.5))
                .foregroundStyle(TWColor.ink3)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 26)
        .padding(.horizontal, 18)
        .twGlass()
    }

    private var noMatchCard: some View {
        VStack(spacing: 7) {
            Image(systemName: "magnifyingglass")
                .font(.tw(20, .bold))
                .foregroundStyle(TWColor.ink3)
            Text("没有匹配的训练记录")
                .font(.tw(13.5, .bold))
                .foregroundStyle(TWColor.ink)
            Text("换个时间范围、动作筛选、方案名或备注关键词再试。")
                .font(.tw(11))
                .foregroundStyle(TWColor.ink3)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
        .twGlass(radius: 16)
    }

    private var statsCard: some View {
        VStack(spacing: 12) {
            HStack(spacing: 0) {
                stat("次数", "\(filtered.count)", "次", TWColor.purple, id: "historyCountValue")
                divider
                stat("正式组", "\(totalSets)", "组", TWColor.mint)
                divider
                stat("时长", "\(totalMinutes)", "分", TWColor.blue)
                divider
                stat("吨位", Int(totalTonnage) >= 10000
                     ? String(format: "%.1f", totalTonnage / 1000) : "\(Int(totalTonnage))",
                     Int(totalTonnage) >= 10000 ? "t" : "kg", TWColor.coral)
            }

            if let url = exportURL {
                ShareLink(item: url, subject: Text("Persist 训练记录")) {
                    HStack(spacing: 8) {
                        Image(systemName: "tablecells")
                            .font(.tw(12.5, .bold))
                        Text("导出当前列表 CSV · 含每组明细与备注")
                            .font(.tw(11.5, .bold))
                            .lineLimit(1)
                        Spacer(minLength: 2)
                        Image(systemName: "square.and.arrow.up")
                            .font(.tw(11, .bold))
                    }
                    .foregroundStyle(TWColor.mint)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 8)
                    .background {
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(TWColor.mint.opacity(0.10))
                    }
                }
                .buttonStyle(.twQuiet)
                .accessibilityIdentifier("trainingHistoryExport")
            }
        }
        .padding(14)
        .twGlass(radius: 18)
    }

    private var divider: some View {
        Rectangle()
            .fill(TWColor.ink3.opacity(0.16))
            .frame(width: 0.8, height: 28)
    }

    private func stat(_ title: String, _ value: String, _ unit: String, _ tint: Color,
                      id: String? = nil) -> some View {
        VStack(spacing: 2) {
            Text(title)
                .font(.tw(9.5, .semibold))
                .foregroundStyle(TWColor.ink3)
            HStack(alignment: .firstTextBaseline, spacing: 1) {
                Text(value)
                    .font(.tw(17, .heavy))
                    .foregroundStyle(tint)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .accessibilityIdentifier(id ?? "")
                Text(unit)
                    .font(.tw(9.5, .medium))
                    .foregroundStyle(TWColor.ink3)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.tw(12.5, .semibold))
                .foregroundStyle(TWColor.ink3)
            TextField("搜方案、训练日、动作或备注", text: $query)
                .font(.tw(13))
                .foregroundStyle(TWColor.ink)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .onSubmit {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                }
                .accessibilityIdentifier("trainingHistorySearch")
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.tw(14))
                        .foregroundStyle(TWColor.ink3.opacity(0.7))
                }
                .buttonStyle(.twQuiet)
                .accessibilityLabel("清空搜索")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background {
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(TWColor.glass(0.55))
        }
    }

    private var rangeChips: some View {
        HStack(spacing: 7) {
            ForEach(TWHistoryRange.allCases) { r in
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    range = r
                } label: {
                    Text(r.title)
                        .font(.tw(11.5, .bold))
                        .foregroundStyle(range == r ? .white : TWColor.ink2)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background {
                            Capsule().fill(range == r ? TWColor.purple : TWColor.glass(0.5))
                        }
                }
                .buttonStyle(.twQuiet)
                .accessibilityIdentifier("historyRange-\(r.id)")
                .accessibilityAddTraits(range == r ? .isSelected : [])
            }
            Spacer(minLength: 0)
        }
    }

    private var moveFilterChips: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: "figure.strengthtraining.traditional")
                    .font(.tw(9.5, .bold))
                Text("按动作筛选")
                    .font(.tw(10, .semibold))
                Spacer(minLength: 0)
                if !moveFilter.isEmpty {
                    Text("已选 1 个动作")
                        .font(.tw(9.5, .bold))
                        .foregroundStyle(TWColor.purple)
                }
            }
            .foregroundStyle(TWColor.ink3)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        moveFilter = ""
                    } label: {
                        Text("全部动作")
                            .font(.tw(11, .bold))
                            .foregroundStyle(moveFilter.isEmpty ? .white : TWColor.ink2)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6.5)
                            .background {
                                Capsule().fill(moveFilter.isEmpty ? TWColor.purple : TWColor.glass(0.5))
                            }
                    }
                    .buttonStyle(.twQuiet)
                    .accessibilityIdentifier("historyMove-all")
                    .accessibilityAddTraits(moveFilter.isEmpty ? .isSelected : [])

                    ForEach(availableMoves, id: \.self) { m in
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            moveFilter = (moveFilter == m) ? "" : m
                        } label: {
                            Text(m)
                                .font(.tw(11, .bold))
                                .foregroundStyle(moveFilter == m ? .white : TWColor.ink2)
                                .lineLimit(1)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 6.5)
                                .background {
                                    Capsule().fill(moveFilter == m ? TWColor.purple : TWColor.glass(0.5))
                                }
                        }
                        .buttonStyle(.twQuiet)
                        .fixedSize(horizontal: true, vertical: false)
                        .accessibilityIdentifier("historyMove-\(m)")
                        .accessibilityAddTraits(moveFilter == m ? .isSelected : [])
                    }
                }
                .padding(.vertical, 0.5)
            }
        }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var trendSection: some View {
        let pts = trendPoints
        if pts.contains(where: { $0.sessions > 0 }) {
            trendCard(pts)
        }
    }

    private func trendCard(_ pts: [TWWeekTrend]) -> some View {
        let peak = max(1, pts.map { $0.sets }.max() ?? 1)
        return VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(TWColor.blue.opacity(0.14))
                        .frame(width: 28, height: 28)
                    Image(systemName: "chart.bar.fill")
                        .font(.tw(12, .bold))
                        .foregroundStyle(TWColor.blue)
                }
                Text("近 6 周训练节奏")
                    .font(.tw(14.5, .bold))
                    .foregroundStyle(TWColor.ink)
                Spacer(minLength: 4)
                if let last = pts.last {
                    Text("本周 \(last.sets) 组")
                        .font(.tw(10, .bold))
                        .foregroundStyle(TWColor.blue)
                        .monospacedDigit()
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background { Capsule().fill(TWColor.blue.opacity(0.11)) }
                }
            }

            Text(TWTrainingTrend.recencyText(points: pts))
                .font(.tw(10.5))
                .foregroundStyle(TWColor.ink3)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.78)
                .accessibilityIdentifier("trainingTrendSummary")

            HStack(alignment: .bottom, spacing: 8) {
                ForEach(Array(pts.enumerated()), id: \.element.id) { pair in
                    let p = pair.element
                    let isCurrent = pair.offset == pts.count - 1
                    let h = p.sets > 0 ? max(8, CGFloat(p.sets) / CGFloat(peak) * 52) : 0
                    VStack(spacing: 3) {
                        Text(p.sets > 0 ? "\(p.sets)" : "")
                            .font(.tw(9.5, .bold))
                            .foregroundStyle(isCurrent ? TWColor.mint : TWColor.blue)
                            .monospacedDigit()
                            .frame(height: 13)
                        ZStack(alignment: .bottom) {
                            Capsule()
                                .fill(TWColor.ink3.opacity(0.09))
                                .frame(width: 15, height: 52)
                            Capsule()
                                .fill(LinearGradient(
                                    colors: isCurrent
                                        ? [TWColor.mint, TWColor.blue.opacity(0.78)]
                                        : [TWColor.blue.opacity(0.78), TWColor.purple.opacity(0.62)],
                                    startPoint: .bottom, endPoint: .top))
                                .frame(width: 15, height: h)
                        }
                        .frame(height: 52)
                        Text(p.label)
                            .font(.tw(8.5, isCurrent ? .bold : .medium))
                            .foregroundStyle(isCurrent ? TWColor.blue : TWColor.ink3)
                            .monospacedDigit()
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("trendWeek-\(p.startDate)")
                }
            }
            .padding(.top, 1)
        }
        .padding(13)
        .twGlass(radius: 18)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("trainingTrendCard")
    }

    @ViewBuilder
    private var insightSection: some View {
        calendarCard
        muscleWeekCard
        let moves = insightMoves
        if !moves.isEmpty {
            insightCard(moves)
        }
    }

    /// 3.113：近 12 周训练日历热图 + 连续天数 + 本月月报入口。
    private var calendarCard: some View {
        let today = DateFormatter.twDay.string(from: Date())
        let cells = TWTrainingCalendar.cells(sessions: store.trainingCalendarInputs(), today: today)
        let labels = TWTrainingCalendar.monthLabels(for: cells)
        let activeDates = TWTrainingCalendar.activeDates(in: cells)
        let activeDays = activeDates.count
        let current = TWTrainingCalendar.currentStreak(activeDates: activeDates, today: today)
        let longest = TWTrainingCalendar.longestStreak(activeDates: activeDates)
        let milestones = TWTrainingCalendar.milestones(current: current, longest: longest)
        let monthKey = String(today.prefix(7))
        let report = TWMonthlyReportBuilder.build(from: store.trainingCompareInputs(), monthKey: monthKey)
        return VStack(alignment: .leading, spacing: 11) {
            HStack(alignment: .center, spacing: 8) {
                ZStack {
                    Circle()
                        .fill(TWColor.purple.opacity(0.14))
                        .frame(width: 28, height: 28)
                    Image(systemName: "calendar")
                        .font(.tw(12, .bold))
                        .foregroundStyle(TWColor.purple)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text("近 12 周训练日历")
                        .font(.tw(14.5, .bold))
                        .foregroundStyle(TWColor.ink)
                    Text("\(activeDays) 天有训练 · 连续 \(current) 天 · 最长 \(longest) 天")
                        .font(.tw(9.5))
                        .foregroundStyle(TWColor.ink3)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .accessibilityIdentifier("historyCalendarStreak")
                }
                Spacer(minLength: 4)
                Text(current > 0 ? "连续 \(current) 天" : "最长 \(longest) 天")
                    .font(.tw(10, .bold))
                    .foregroundStyle(current > 0 ? TWColor.coral : TWColor.ink3)
                    .monospacedDigit()
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background { Capsule().fill((current > 0 ? TWColor.coral : TWColor.ink3).opacity(0.11)) }
                    .accessibilityIdentifier("historyCalendarActiveDays")
            }

            if cells.count >= TWTrainingCalendar.weeks * 7 {
                HStack(alignment: .top, spacing: 3) {
                    ForEach(0..<TWTrainingCalendar.weeks, id: \.self) { w in
                        VStack(spacing: 3) {
                            Text(labels.indices.contains(w) ? labels[w] : "")
                                .font(.tw(7.5, .semibold))
                                .foregroundStyle(TWColor.ink3)
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                                .frame(height: 9)
                            VStack(spacing: 3) {
                                ForEach(cells.filter { $0.week == w }) { cell in
                                    Button {
                                        guard !cell.isFuture else { return }
                                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                        dayDetail = HistoryDayTarget(date: cell.date)
                                    } label: {
                                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                                            .fill(calendarColor(cell))
                                            .overlay {
                                                if cell.date == today {
                                                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                                                        .strokeBorder(TWColor.amber.opacity(0.9), lineWidth: 1)
                                                }
                                            }
                                            .aspectRatio(1, contentMode: .fit)
                                            .frame(maxWidth: .infinity)
                                    }
                                    .buttonStyle(.twQuiet)
                                    .disabled(cell.isFuture)
                                    .accessibilityLabel(cell.isFuture
                                                        ? "\(cell.date)，未到"
                                                        : "\(cell.date)，\(cell.sessions) 次训练，\(cell.sets) 组")
                                    .accessibilityHint(cell.isFuture ? "" : "查看当天训练")
                                    .accessibilityIdentifier("calendarCell-\(cell.index)")
                                }
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("historyCalendarHeatmap")

                HStack(spacing: 4) {
                    Text("少")
                        .font(.tw(8.5))
                        .foregroundStyle(TWColor.ink3)
                    ForEach(0..<5, id: \.self) { lv in
                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .fill(calendarLevelColor(lv))
                            .frame(width: 8, height: 8)
                    }
                    Text("多")
                        .font(.tw(8.5))
                        .foregroundStyle(TWColor.ink3)
                    Spacer(minLength: 0)
                    Text("周一在上 · 近 12 周")
                        .font(.tw(8.5))
                        .foregroundStyle(TWColor.ink3)
                }

                HStack(spacing: 5) {
                    ForEach(milestones) { m in
                        HStack(spacing: 3) {
                            Image(systemName: m.unlocked ? "checkmark.circle.fill" : "lock.circle")
                                .font(.tw(8.5, .bold))
                            Text(m.unlocked ? m.title : "\(m.title) · 差 \(m.remaining) 天")
                                .font(.tw(8.5, .bold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.65)
                        }
                        .foregroundStyle(m.unlocked ? TWColor.amber : TWColor.ink3)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 4)
                        .frame(maxWidth: .infinity)
                        .background {
                            Capsule().fill(m.unlocked ? TWColor.amber.opacity(0.12) : TWColor.glass(0.42))
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("historyCalendarMilestone-\(m.days)")
                    }
                }
            }

            Button {
                UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                showMonthlyReport = true
            } label: {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(report.title)训练月报")
                            .font(.tw(12, .bold))
                            .foregroundStyle(TWColor.ink)
                        Text("\(report.sessions) 次 · \(report.sets) 组 · \(report.tonnageTextShort) · \(report.tonnageDeltaText)")
                            .font(.tw(10))
                            .foregroundStyle(TWColor.ink3)
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)
                            .monospacedDigit()
                    }
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.right")
                        .font(.tw(10, .bold))
                        .foregroundStyle(TWColor.ink3)
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 9)
                .background {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(TWColor.glass(0.42))
                }
            }
            .buttonStyle(.twQuiet)
            .accessibilityIdentifier("historyCalendarMonthlyButton")
        }
        .padding(14)
        .twGlass(radius: 18)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("historyCalendarCard")
        .id("historyCalendarAnchor")
    }

    private func calendarLevelColor(_ level: Int) -> Color {
        switch level {
        case 0: return TWColor.ink3.opacity(0.12)
        case 1: return TWColor.purple.opacity(0.28)
        case 2: return TWColor.purple.opacity(0.48)
        case 3: return TWColor.purple.opacity(0.68)
        default: return TWColor.purple
        }
    }

    private func calendarColor(_ cell: TWCalendarCell) -> Color {
        if cell.isFuture { return TWColor.ink3.opacity(0.05) }
        return calendarLevelColor(cell.level)
    }

    /// 3.112：历史页也直接给出本周各肌群容量周目标与最该补的一块。
    private var muscleWeekCard: some View {
        let done = Dictionary(uniqueKeysWithValues: store.weeklyGroupSets().map { ($0.group, $0.sets) })
        var days: [String: Int] = [:]
        for g in TWMuscleBalance.order {
            if let d = store.daysSinceTrain(group: g) { days[g] = d }
        }
        let rows = TWMuscleBalance.rows(done: done, days: days)
        let weak = TWMuscleBalance.weakPoints(done: done, days: days, limit: 1).first
        let total = rows.reduce(0) { $0 + $1.sets }
        let target = rows.reduce(0) { $0 + $1.target }
        return VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(TWColor.blue.opacity(0.14))
                        .frame(width: 28, height: 28)
                    Image(systemName: "figure.strengthtraining.traditional")
                        .font(.tw(12, .bold))
                        .foregroundStyle(TWColor.blue)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text("本周肌群容量")
                        .font(.tw(14.5, .bold))
                        .foregroundStyle(TWColor.ink)
                    Text("近 7 天正式组 · 对照每周目标")
                        .font(.tw(9.5))
                        .foregroundStyle(TWColor.ink3)
                }
                Spacer(minLength: 4)
                Text("\(total)/\(target) 组")
                    .font(.tw(10, .bold))
                    .foregroundStyle(TWColor.blue)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background { Capsule().fill(TWColor.blue.opacity(0.11)) }
                    .accessibilityIdentifier("historyMuscleWeekTotal")
            }

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10),
                                GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(rows) { row in
                    let tint = muscleTint(row)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 4) {
                            Text(row.group)
                                .font(.tw(11.5, .bold))
                                .foregroundStyle(TWColor.ink)
                            Spacer(minLength: 2)
                            Text("\(row.sets)/\(row.target)")
                                .font(.tw(10, .heavy))
                                .foregroundStyle(tint)
                                .monospacedDigit()
                            Text(row.status.rawValue)
                                .font(.tw(8.5, .semibold))
                                .foregroundStyle(tint)
                        }
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(TWColor.ink3.opacity(0.12))
                                Capsule().fill(tint)
                                    .frame(width: geo.size.width * min(1, row.progress))
                            }
                        }
                        .frame(height: 5)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 7)
                    .background { RoundedRectangle(cornerRadius: 10).fill(TWColor.glass(0.40)) }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("muscleWeek-\(row.group)")
                }
            }

            if let weak {
                HStack(spacing: 5) {
                    Image(systemName: "target")
                        .font(.tw(9.5, .bold))
                        .foregroundStyle(TWColor.coral)
                    Text(weak.line)
                        .font(.tw(10.5, .semibold))
                        .foregroundStyle(TWColor.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityIdentifier("historyMuscleWeakLine")
            } else {
                Text("本周各肌群都摸到目标了，保持节奏。")
                    .font(.tw(10.5, .semibold))
                    .foregroundStyle(TWColor.mint)
                    .accessibilityIdentifier("historyMuscleWeakLine")
            }
        }
        .padding(14)
        .twGlass(radius: 18)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("historyMuscleWeekCard")
    }

    private func muscleTint(_ row: TWMuscleBalanceRow) -> Color {
        switch row.status {
        case .empty, .low: return TWColor.coral
        case .onTarget: return TWColor.mint
        case .over: return TWColor.amber
        }
    }

    private func insightCard(_ moves: [TWInsightMove]) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(TWColor.mint.opacity(0.14))
                        .frame(width: 28, height: 28)
                    Image(systemName: "chart.line.uptrend.xyaxis")
                        .font(.tw(12, .bold))
                        .foregroundStyle(TWColor.mint)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text("动作进步榜")
                        .font(.tw(14.5, .bold))
                        .foregroundStyle(TWColor.ink)
                    Text("\(range.title) · 最早 → 最近最佳组 · 按估算 1RM")
                        .font(.tw(9.5))
                        .foregroundStyle(TWColor.ink3)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                Spacer(minLength: 4)
                Text("\(moves.count) 项提升")
                    .font(.tw(10, .bold))
                    .foregroundStyle(TWColor.mint)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background { Capsule().fill(TWColor.mint.opacity(0.11)) }
            }

            VStack(spacing: 0) {
                ForEach(Array(moves.enumerated()), id: \.element.id) { pair in
                    insightRow(pair.element)
                    if pair.offset < moves.count - 1 {
                        Rectangle()
                            .fill(TWColor.ink3.opacity(0.12))
                            .frame(height: 0.7)
                            .padding(.vertical, 8)
                    }
                }
            }
        }
        .padding(13)
        .twGlass(radius: 18)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("trainingInsightCard")
    }

    private func insightRow(_ m: TWInsightMove) -> some View {
        Button {
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            moveDetail = MoveHistoryTarget(name: m.move)
        } label: {
            HStack(alignment: .center, spacing: 7) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(m.move)
                        .font(.tw(12.5, .semibold))
                        .foregroundStyle(TWColor.ink)
                        .lineLimit(1)
                    Text("\(m.firstShort) \(m.firstText) → \(m.lastShort) \(m.lastText)")
                        .font(.tw(10))
                        .foregroundStyle(TWColor.ink3)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 2) {
                    Text(m.deltaText)
                        .font(.tw(11.5, .bold))
                        .foregroundStyle(TWColor.mint)
                        .monospacedDigit()
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background { Capsule().fill(TWColor.mint.opacity(0.11)) }
                    Text("\(m.percentText) 估算 1RM")
                        .font(.tw(8.5, .semibold))
                        .foregroundStyle(TWColor.ink3)
                        .monospacedDigit()
                        .lineLimit(1)
                }
                Image(systemName: "chevron.right")
                    .font(.tw(9, .bold))
                    .foregroundStyle(TWColor.ink3.opacity(0.65))
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.twQuiet)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(m.move)，\(m.firstShort) \(m.firstText) 到 \(m.lastShort) \(m.lastText)，提升 \(m.deltaText)，\(m.percentText) 估算 1RM")
        .accessibilityIdentifier("insightMove-\(m.move)")
        .accessibilityHint("查看这个动作的专属历史")
    }

    private func monthSection(_ title: String, items: [SessionLog]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(title)
                    .font(.tw(13.5, .bold))
                    .foregroundStyle(TWColor.ink2)
                Spacer(minLength: 0)
                Text("\(items.count) 次")
                    .font(.tw(10.5, .semibold))
                    .foregroundStyle(TWColor.ink3)
            }
            .padding(.horizontal, 3)
            .padding(.top, 2)

            VStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { pair in
                    historyRow(pair.element)
                    if pair.offset < items.count - 1 {
                        Rectangle()
                            .fill(TWColor.ink3.opacity(0.12))
                            .frame(height: 0.7)
                            .padding(.leading, 52)
                    }
                }
            }
            .padding(.vertical, 3)
            .twGlass(radius: 17)
        }
    }

    private func historyRow(_ s: SessionLog) -> some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            detail = s
        } label: {
            HStack(alignment: .top, spacing: 10) {
                dateBadge(s.date)
                VStack(alignment: .leading, spacing: 4) {
                    Text(s.day.isEmpty ? s.plan : "\(s.plan) · \(s.day)")
                        .font(.tw(13.5, .semibold))
                        .foregroundStyle(TWColor.ink)
                        .lineLimit(1)
                    HStack(spacing: 5) {
                        Text("\(s.sets) 组")
                        Text("·")
                        Text("\(s.minutes) 分钟")
                        Text("·")
                        Text("\(s.moves) 个动作")
                        if tonnage(of: s) > 0 {
                            Text("·")
                            Text("\(Int(tonnage(of: s))) kg")
                        }
                    }
                    .font(.tw(10.5))
                    .foregroundStyle(TWColor.ink3)
                    .lineLimit(1)
                    if let note = s.note, !note.isEmpty {
                        HStack(alignment: .top, spacing: 4) {
                            Image(systemName: "text.quote")
                                .font(.tw(8.5, .semibold))
                                .foregroundStyle(TWColor.purple.opacity(0.8))
                                .padding(.top, 2)
                            Text(note)
                                .font(.tw(10.5))
                                .foregroundStyle(TWColor.ink2)
                                .lineLimit(1)
                        }
                    }
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.tw(10, .bold))
                    .foregroundStyle(TWColor.ink3.opacity(0.6))
                    .padding(.top, 3)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.twQuiet)
        .accessibilityIdentifier("trainingHistoryRow")
    }

    private func dateBadge(_ raw: String) -> some View {
        let parts = raw.split(separator: "-")
        let month = parts.count >= 2 ? String(Int(parts[1]) ?? 0) : "—"
        let day = parts.count >= 3 ? String(Int(parts[2]) ?? 0) : raw
        return VStack(spacing: 0) {
            Text(day)
                .font(.tw(16, .heavy, .rounded))
                .foregroundStyle(TWColor.purple)
                .monospacedDigit()
            Text("\(month) 月")
                .font(.tw(8.5, .semibold))
                .foregroundStyle(TWColor.ink3)
        }
        .frame(width: 38, height: 40)
        .background {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(TWColor.purple.opacity(0.10))
        }
    }
}