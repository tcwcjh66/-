import SwiftUI
import Combine
import UIKit

struct FlowPage: View {
    @EnvironmentObject var store: TWStore
    /// 切后台时把休息交给系统通知，回前台再收回自己响，避免双响
    @Environment(\.scenePhase) private var scenePhase

    @State private var total: Int = 90
    @State private var remain: Int = 90
    @State private var running: Bool = false
    @State private var tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    @State private var doneMoves: Set<String> = []
    @State private var restFrom: String = ""
    @State private var summaryEntry: SessionLog?
    @State private var summaryPrev: SessionLog?
    @State private var summaryStreak: Int = 1
    @State private var setWeight: Double = 20
    @State private var setReps: Int = 8
    /// 这组还剩几次余力，0 = 力竭；默认留两次
    @State private var rir: Int = 2
    /// 这一组标成热身：进明细，不进组数/吨位/PR。记完自动弹回 false。
    @State private var isWarmupSet = false
    /// 最近点过的动作，用来知道“记一组”记的是哪个动作
    @State private var activeMove: String = ""
    @State private var warmupOpen = false
    @State private var restNext: String = ""
    @State private var detailSession: SessionLog?
    @State private var showHistoryAll = false
    @State private var didOpenHistoryHook = false
    @State private var showEndConfirm = false
    @State private var pendingPlan: Int?
    @State private var showSwitchConfirm = false
    @State private var showPlanEditor = false
    @State private var editPlanIndex: Int?
    @State private var showSmartPlan = false
    @State private var showPlanImport = false
    @State private var showPlanCompare = false
    @State private var shareTarget: FlowPlanShareTarget?
    @State private var showWeeklyAdjust = false
    @State private var showRestSet = false
    @State private var showSessionSets = false
    /// 本次训练替换过的动作：key 是计划里的原名，value 是实际练的动作。
    /// 只影响这次训练，不动计划模板。
    @State private var swapped: [String: String] = [:]
    @State private var swapTarget: PlanItem?
    /// 这次训练打算先跳过的动作，key 是「训练日｜计划动作名」，只影响本次
    @State private var skipped: Set<String> = []
    /// 手表回传的组带了调过的重量/次数：换动作时不要被「上次记录」覆盖
    @State private var keepWatchValues = false

    /// 这组自己的秒表：组间休息管“歇多久”，它管“这一组做了多久”
    @State private var setRun = false
    @State private var setElapsed = 0
    @State private var tempoOn = TWTempo.isOn
    @State private var weightNote = ""
    /// 这次休息为什么是这个时长（自适应 / 热身），显示在倒计时卡上
    @State private var restNote = ""
    /// 练后拉伸：展开状态和单条计时
    @State private var stretchOpen = false
    @State private var stretchLeft = 0
    @State private var stretchNow = ""

    private var planIndex: Int {
        min(max(store.planPick, 0), max(store.allPlans.count - 1, 0))
    }

    private var dayIndex: Int {
        min(max(store.dayPick, 0), plan.days.count - 1)
    }

    private var plan: PlanTemplate {
        store.allPlans[planIndex]
    }

    /// 今天计划的总组数，和已经记下来的计划内组数
    private var planTotalSets: Int {
        max(1, day.items.reduce(0) { $0 + effectiveSets(for: $1) })
    }

    /// 3.111：下周计划调整优先于单次采纳的进阶重量，最后才回落到上次训练重量。
    private func effectiveKg(move: String) -> Double? {
        if let adj = store.weeklyAdjustment(plan: plan.name, day: day.title, move: move),
           adj.weightKg > 0 {
            return adj.weightKg
        }
        if let kg = store.progressionOverride(plan: plan.name, day: day.title, move: move), kg > 0 {
            return kg
        }
        return nil
    }

    private func effectiveSets(for item: PlanItem) -> Int {
        if let adj = store.weeklyAdjustment(plan: plan.name, day: day.title, move: item.name) {
            return max(1, adj.sets)
        }
        return max(1, firstInt(item.sets))
    }

    private var planDoneSets: Int {
        let names = Set(day.items.map { swapped[$0.name] ?? $0.name })
        return store.sessionRecords.filter { names.contains($0.move) && $0.warmup != true }.count
    }

    private var planPct: Int {
        min(100, Int(Double(planDoneSets) / Double(planTotalSets) * 100))
    }

    private var day: PlanDay {
        plan.days[dayIndex]
    }

    /// 3.114：基于最近一次同方案训练给出的节奏建议与跳过动作补回提示。
    private var planFlow: TWPlanFlowSuggestion? {
        store.planFlowSuggestion(for: plan)
    }

    /// 把上次跳过、今天又排到的动作稳定排在最前，其余保持原顺序。
    private var dayItems: [PlanItem] {
        guard let f = planFlow, !f.carryoverMoves.isEmpty else { return day.items }
        let order = f.carryoverMoves
        return day.items.enumerated().sorted { a, b in
            let ai = order.firstIndex(of: a.element.name) ?? Int.max
            let bi = order.firstIndex(of: b.element.name) ?? Int.max
            if ai != bi { return ai < bi }
            return a.offset < b.offset
        }.map(\.element)
    }

    private var progress: Double {
        total > 0 ? Double(remain) / Double(total) : 0
    }

    private var clock: String {
        String(format: "%d:%02d", remain / 60, remain % 60)
    }

    var body: some View {
        VStack(spacing: 14) {
            PageHeader(title: "训练", subtitle: "\(plan.name) · \(day.title) · \(plan.days.count) 日轮换")

            planPicker
            planTools
            pendingCard
            flowCard

            if plan.days.count > 1 {
                dayTabs
            }

            tipCard
            warmupCard
            sessionBar
            setCard
            sessionCard
            timerCard.id("flowRestTimer")
            progressionCard
            stallCard
            deloadCard
            stretchCard
            calendarCard
            historyCard
        }
        .overlay(alignment: .top) {
            if let b = store.prBurst {
                HStack(spacing: 6) {
                    Image(systemName: "trophy.fill")
                        .font(TWFont.caption.weight(.bold))
                        .foregroundStyle(TWColor.amber)
                    Text(b)
                        .font(.tw(12.5, .bold))
                        .foregroundStyle(TWColor.ink)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background { Capsule().fill(TWColor.glass(0.9)) }
                .overlay { Capsule().stroke(TWColor.amber.opacity(0.45), lineWidth: 1) }
                .padding(.top, 6)
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.snappy(duration: 0.25), value: store.prBurst)
        .onReceive(NotificationCenter.default.publisher(for: .twDeepLink)) { note in
            guard let cmd = note.object as? String else { return }
            if cmd == "train:start" {
                startToday()
            } else if cmd.hasPrefix("train:move:") {
                activeMove = String(cmd.dropFirst("train:move:".count))
            } else if cmd == "train:next" {
                // 通知按钮「开始下一组」：撤掉休息、把实况卡切回训练态，停在记组区
                TWNotify.cancelRest()
                TWRestLive.setProgress(store.sessionSets + 1, done: planDoneSets, total: planTotalSets, move: activeMove, kg: setWeight)
                withAnimation(TWMotion.quick) {
                    running = false
                    remain = 0
                }
                TWRestClock.shared.stop()
                if !restNext.isEmpty { activeMove = restNext }
                pushLiveSync()
                TWHaptic.tap(.rigid)
            } else if cmd == "train:log" {
                // 长按图标「记一组」：没开练就先开，再按上次的重量次数补一组
                if store.sessionStart == nil { startToday() }
                let name = store.sessionMoves.first ?? activeMove
                guard !name.isEmpty else { return }
                let last = store.lastRecord(move: name)
                withAnimation(.snappy(duration: 0.2)) {
                    store.addSet(weight: last?.weight ?? 20, reps: last?.reps ?? 8,
                                 move: name, rir: last?.rir ?? 2)
                }
                TWRestLive.setProgress(store.sessionSets + 1, done: planDoneSets, total: planTotalSets, move: activeMove, kg: setWeight)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .twRestSkip)) { _ in
            guard running else { return }
            TWNotify.cancelRest()
            withAnimation(.snappy(duration: 0.25)) {
                running = false
                remain = 0
            }
            TWRestClock.shared.stop()
            TWRestLive.setProgress(store.sessionSets + 1, done: planDoneSets,
                                   total: planTotalSets, move: activeMove, kg: setWeight)
        }
        .onDisappear {
            // 离开训练页后交给全局时钟继续走，切去饮食/身体也不会断
            TWRestClock.shared.detach()
        }
        .onAppear {
            // 模拟器截图专用：直接开练并补两组，验收训练中逐组卡。
            let args = ProcessInfo.processInfo.arguments
            if args.contains("-twOpenWeeklyAdjust"), !showWeeklyAdjust {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) {
                    if !showWeeklyAdjust { showWeeklyAdjust = true }
                }
            }
            if args.contains("-twOpenPlanCompare"), !showPlanCompare {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) {
                    if !showPlanCompare { showPlanCompare = true }
                }
            }
            // 模拟器截图专用：按计划目标补满前两个动作并直接结束，验收「下次怎么练」建议卡。
            if args.contains("-twAutoAdvice"), store.sessionStart == nil {
                startTraining()
                for item in day.items.prefix(2) {
                    let nm = swapped[item.name] ?? item.name
                    let rep = TWProgression.parseReps(item.reps)
                    let sets = effectiveSets(for: item)
                    let kg = store.lastRecord(move: nm)?.weight ?? 20
                    for _ in 0..<sets {
                        store.addSet(weight: kg, reps: rep.high, move: nm, rir: 2)
                    }
                }
                if let e = store.endSession(plan: plan.name, day: day.title,
                                            moves: day.items.count,
                                            moveNames: day.items.map { $0.name },
                                            plannedSets: planTotalSets) {
                    summaryEntry = e
                    summaryPrev = nil
                    summaryStreak = max(1, store.trainingStreak)
                }
            }
            
            if args.contains("-twAutoStart"), store.sessionStart == nil {
                startTraining()
                if args.contains("-twAutoSets"), !activeMove.isEmpty {
                    store.addSet(weight: 20, reps: 8, move: activeMove, rir: 2)
                    store.addSet(weight: 20, reps: 8, move: activeMove, rir: 1)
                }
            }
            // 3.108 截图/UI 测试：直接打开全部训练记录页。
            if args.contains("-twOpenTrainingHistory"), !didOpenHistoryHook {
                didOpenHistoryHook = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
                    showHistoryAll = true
                }
            }
            // 训练中从别的页回来 / 冷启动回来：把逐组卡的当前动作和重量从 PhoneLink 接回来
            if store.sessionStart != nil && activeMove.isEmpty {
                let live = PhoneLink.shared.liveMove
                activeMove = live.isEmpty ? (store.sessionMoves.first ?? "") : live
                if PhoneLink.shared.liveKg > 0 {
                    setWeight = PhoneLink.shared.liveKg
                    setReps = PhoneLink.shared.liveReps
                    rir = PhoneLink.shared.liveRir
                }
                // 手表刚点过「完成一组」回来：把剩下的休息秒数接回页面
                if let end = PhoneLink.shared.liveRestEnd, end > Date() {
                    let left = max(1, Int(end.timeIntervalSinceNow))
                    total = 60
                    remain = left
                    running = true
                    restFrom = activeMove
                    restNext = PhoneLink.shared.liveNext
                }
            }
            // 3.112 截图/UI 验收：打开导入方案页，或按方案下标打开分享口令页。
            if args.contains("-twOpenPlanImport") {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                    if !showPlanImport { showPlanImport = true }
                }
            }
            if let si = args.firstIndex(of: "-twSharePlanIndex"), si + 1 < args.count {
                let idx = Int(args[si + 1]) ?? 0
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                    if idx >= 0, idx < store.allPlans.count, shareTarget == nil {
                        let tpl = store.allPlans[idx]
                        shareTarget = FlowPlanShareTarget(plan: tpl,
                                                          code: store.shareCode(forPlanAt: idx))
                    }
                }
            }
            // Siri「换个动作」先记名字，页面出现时再接走
            let pick = store.pendingMovePick
            guard !pick.isEmpty else { return }
            activeMove = pick
            store.pendingMovePick = ""
        }
        .onChange(of: activeMove) { _, name in
            defer { pushLiveSync() }
            if keepWatchValues {
                keepWatchValues = false
                return
            }
            // 0 打字训练台：换动作自动带入上次重量/次数，不用键盘
            guard !name.isEmpty else { return }
            // 练后采纳过进阶目标：下次优先带入建议重量
            if let adviceKg = effectiveKg(move: name), adviceKg > 0 {
                setWeight = adviceKg
                if let last = store.lastRecord(move: name) {
                    setReps = last.reps
                    if let r = last.rir { rir = r }
                }
                if store.weeklyAdjustment(plan: plan.name, day: day.title, move: name) != nil {
                    weightNote = "下周计划已调整 \(fmtKg(adviceKg))kg · 自动带入"
                } else {
                    weightNote = "已采纳进阶建议 \(fmtKg(adviceKg))kg · 自动带入"
                }
                return
            }
            guard let last = store.lastRecord(move: name), last.weight > 0 else { return }
            setWeight = last.weight
            setReps = last.reps
            if let r = last.rir { rir = r }
            weightNote = "上次 \(fmtKg(last.weight))kg × \(last.reps) · 已自动带入"
        }
        .onChange(of: setWeight) { _, _ in pushLiveSync() }
        .onChange(of: setReps) { _, _ in pushLiveSync() }
        .onChange(of: rir) { _, _ in pushLiveSync() }
        .onReceive(NotificationCenter.default.publisher(for: .twWatchSetDone)) { _ in
            watchSetApplied()
        }
        .onReceive(NotificationCenter.default.publisher(for: .twRestSync)) { note in
            // 后台回来：全局时钟按真实时间扣完，训练页接回同一条时间线
            guard let seconds = note.object as? Int else { return }
            remain = max(0, seconds)
            total = max(total, TWRestClock.shared.total)
            running = remain > 0
        }
        .onReceive(tick) { _ in
            tickSet()
            if stretchLeft > 0 {
                stretchLeft -= 1
                if stretchLeft == 0 {
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    TWVoice.speak("\(stretchNow) 拉完了，换下一个")
                }
            }
            guard running else { return }
            if remain > 0 {
                remain -= 1
                TWRestClock.shared.tick(remain: remain)
                TWVoice.tick(remain)
            } else {
                running = false
                TWRestClock.shared.stop()
                // 前台自己响（系统不会弹横幅），顺带撤掉还没触发的那条通知
                TWNotify.cancelRest()
                TWRestLive.endAll()
                TWNotify.playRestAlert()
                TWVoice.announceNext(restNext)
                advanceAfterRestIfNeeded()
                pushLiveSync()
            }
        }
        .onAppear {
            TWRestClock.shared.attach()
            // 从别的页回来：把全局时钟的剩余秒数接回本地 UI
            if TWRestClock.shared.active {
                remain = TWRestClock.shared.remain
                total = TWRestClock.shared.total
                running = true
            } else if running {
                running = false
                remain = 0
            }
            // 休息提醒要靠通知权限，第一次进来问一次，之后不再弹
            // 模拟器截图时用启动参数跳过，避免系统弹窗盖住整页
            if !ProcessInfo.processInfo.arguments.contains("-twSkipNotifyPrompt") {
                Task { await TWNotify.requestPermission() }
            }
            // 只有真的在练才挂卡；顺手接管上次没结束的活动，避免冷启动后卡冻结
            TWRestLive.adopt()
            if store.sessionStart != nil {
                TWRestLive.begin(plan: plan.name)
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                // 回到前台：自己响，撤掉系统那条，别双响
                if running { TWNotify.cancelRest() }
            } else if running && remain > 0 {
                // 揣兜里 / 切走：交给系统通知，到点照样响
                TWNotify.scheduleRest(after: remain, move: restFrom)
            }
        }
        .sheet(item: $summaryEntry) { e in
            SessionSummarySheet(entry: e, prev: summaryPrev, streak: summaryStreak)
                .presentationDetents([.large])
                .presentationCornerRadius(28)
        }
        .sheet(item: $detailSession) { s in
            SessionDetailSheet(session: s)
                .environmentObject(store)
                .presentationDetents([.medium, .large])
                .presentationCornerRadius(28)
        }
        .sheet(isPresented: $showHistoryAll) {
            TrainingHistoryPage()
                .environmentObject(store)
                .presentationDetents([.large])
                .presentationCornerRadius(28)
        }
        .sheet(isPresented: $showPlanEditor) {
            PlanEditorSheet(editIndex: editPlanIndex)
                .environmentObject(store)
        }
        .sheet(isPresented: $showPlanImport) {
            PlanImportSheet()
                .environmentObject(store)
                .presentationDetents([.large])
                .presentationCornerRadius(28)
        }
        .sheet(item: $shareTarget) { target in
            PlanShareSheet(plan: target.plan, code: target.code)
                .environmentObject(store)
                .presentationDetents([.large])
                .presentationCornerRadius(28)
        }
        .sheet(isPresented: $showSmartPlan) {
            SmartPlanSheet()
                .environmentObject(store)
        }
        .sheet(isPresented: $showWeeklyAdjust) {
            WeeklyPlanAdjustSheet(plan: plan)
                .environmentObject(store)
                .presentationDetents([.large])
                .presentationCornerRadius(28)
        }
        .sheet(isPresented: $showPlanCompare) {
            PlanCompareSheet()
                .environmentObject(store)
                .presentationDetents([.large])
                .presentationCornerRadius(28)
        }
        .sheet(isPresented: $showRestSet) {
            RestSettingSheet(move: activeMove)
                .environmentObject(store)
                .presentationDetents([.height(420)])
                .presentationCornerRadius(26)
        }
        .sheet(isPresented: $showSessionSets) {
            TrainingSetsSheet(live: true, defaultMove: activeMove)
                .environmentObject(store)
                .presentationDetents([.large])
                .presentationCornerRadius(28)
        }
        .sheet(item: $swapTarget) { item in
            SwapMoveSheet(current: swapped[item.name] ?? item.name) { picked in
                withAnimation(.snappy(duration: 0.2)) {
                    if picked == item.name {
                        swapped[item.name] = nil
                    } else {
                        swapped[item.name] = picked
                    }
                }
                activeMove = picked
                restFrom = ""
                restNext = ""
                restNote = ""
            }
            .environmentObject(store)
        }
        .confirmationDialog("正在训练，切换方案会清空当前组数？",
                            isPresented: $showSwitchConfirm,
                            titleVisibility: .visible) {
            Button("切换", role: .destructive) {
                if let p = pendingPlan {
                    withAnimation(.snappy(duration: 0.22)) {
                        store.setPlan(p, day: 0)
                        doneMoves.removeAll()
                        skipped.removeAll()
                    }
                }
                pendingPlan = nil
            }
            Button("继续当前训练", role: .cancel) { pendingPlan = nil }
        } message: {
            Text("已经记了 \(store.sessionSets) 组，切过去这些数据不会保留。")
        }
        .confirmationDialog("结束这次训练？",
                            isPresented: $showEndConfirm,
                            titleVisibility: .visible) {
            Button("结束并结算") {
                finishSession()
            }
            Button("继续训练", role: .cancel) {}
        } message: {
            if store.sessionSets > 0 {
                Text("已记录 \(store.sessionSets) 组 · \(Int(store.sessionTonnage)) kg 容量。结束后会生成结算与下次进阶建议。")
            } else {
                Text("还没记录任何一组，结束后不会保存训练记录。")
            }
        }
    }

    // MARK: - 上次没结算的训练

    @ViewBuilder
    private var pendingCard: some View {
        if let p = store.pendingSession, store.sessionStart == nil {
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 6) {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(TWFont.caption.weight(.semibold))
                        .foregroundStyle(TWColor.amber)
                    Text("上次的训练没结算")
                        .font(TWFont.body.weight(.bold))
                        .foregroundStyle(TWColor.ink)
                    Spacer(minLength: 0)
                    Text(p.start.formatted(date: .omitted, time: .shortened))
                        .font(.tw(10))
                        .foregroundStyle(TWColor.ink3)
                }
                Text("\(p.records.count) 组明细 · 容量 \(Int(p.tonnage)) kg")
                    .font(TWFont.micro)
                    .foregroundStyle(TWColor.ink2)
                Text("接着记会把这批组带回来，收工后一起进统计。")
                    .font(.tw(10.5))
                    .foregroundStyle(TWColor.ink3)
                HStack(spacing: 8) {
                    Button {
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        store.resumePendingSession()
                    } label: {
                        Text("接着记")
                            .font(.tw(12.5, .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background {
                                Capsule().fill(LinearGradient(colors: [TWColor.mint, TWColor.blue],
                                                              startPoint: .leading, endPoint: .trailing))
                            }
                    }
                    .buttonStyle(.twQuiet)

                    Button {
                        store.discardPendingSession()
                    } label: {
                        Text("丢弃")
                            .font(TWFont.caption.weight(.semibold))
                            .foregroundStyle(TWColor.ink3)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background { Capsule().fill(TWColor.glass(0.5)) }
                    }
                    .buttonStyle(.twQuiet)
                    Spacer(minLength: 0)
                }
            }
            .padding(15)
            .frame(maxWidth: .infinity, alignment: .leading)
            .twGlass()
        }
    }

    // MARK: - 3.114 计划闭环卡：错过顺延 / 跳过动作优先补回

    @ViewBuilder
    private var flowCard: some View {
        if let f = planFlow, f.isActionable {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 7) {
                    Image(systemName: f.isOverdue ? "calendar.badge.clock" : "arrow.uturn.backward.circle.fill")
                        .font(TWFont.body.weight(.semibold))
                        .foregroundStyle(f.isOverdue ? TWColor.amber : TWColor.purple)
                    Text(f.headline)
                        .font(.tw(14.5, .bold))
                        .foregroundStyle(TWColor.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                Text(f.detail)
                    .font(TWFont.caption)
                    .foregroundStyle(TWColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    if f.isOverdue {
                        Button {
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            withAnimation(.snappy(duration: 0.22)) {
                                store.setPlan(planIndex, day: f.nextDayIndex)
                                doneMoves.removeAll()
                                skipped.removeAll()
                                activeMove = ""
                            }
                        } label: {
                            Text("顺延到今天 · \(f.nextDayTitle)")
                                .font(.tw(12.5, .bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 13)
                                .padding(.vertical, 8)
                                .background {
                                    Capsule().fill(LinearGradient(colors: [TWColor.purple, TWColor.violet],
                                                                  startPoint: .leading, endPoint: .trailing))
                                }
                        }
                        .buttonStyle(.twQuiet)
                        .accessibilityIdentifier("flowResumeButton")
                    }
                    if f.hasCarryover, let ci = f.carryoverDayIndex {
                        Button {
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            withAnimation(.snappy(duration: 0.22)) {
                                store.setPlan(planIndex, day: ci)
                                doneMoves.removeAll()
                                skipped.removeAll()
                                activeMove = f.carryoverMoves.first ?? ""
                            }
                        } label: {
                            Text("先补回上次跳过")
                                .font(.tw(12.5, .bold))
                                .foregroundStyle(TWColor.purple)
                                .padding(.horizontal, 13)
                                .padding(.vertical, 8)
                                .background { Capsule().fill(TWColor.purple.opacity(0.12)) }
                        }
                        .buttonStyle(.twQuiet)
                        .accessibilityIdentifier("flowCarryoverButton")
                    }
                    Spacer(minLength: 0)
                }
            }
            .padding(15)
            .frame(maxWidth: .infinity, alignment: .leading)
            .twGlass(radius: 18)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("planFlowCard")
        }
    }

    // MARK: - 方案选择

    private var planTools: some View {
        HStack(spacing: 8) {
            Button {
                UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                editPlanIndex = nil
                showPlanEditor = true
            } label: {
                toolChip("自定义", icon: "plus.circle.fill", active: false)
            }
            .buttonStyle(.twQuiet)

            Button {
                UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                showSmartPlan = true
            } label: {
                toolChip("智能计划", icon: "wand.and.stars", active: false)
            }
            .buttonStyle(.twQuiet)

            if store.planPick >= planTemplates.count {
                Button {
                    UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                    editPlanIndex = store.planPick - planTemplates.count
                    showPlanEditor = true
                } label: {
                    toolChip("编辑当前", icon: "slider.horizontal.3", active: true)
                }
                .buttonStyle(.twQuiet)
            }

            Spacer(minLength: 0)

            Button {
                UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                NotificationCenter.default.post(name: .twShortcut, object: "lib")
            } label: {
                Image(systemName: "books.vertical.fill")
                    .font(.tw(14, .semibold))
                    .foregroundStyle(TWColor.ink2)
                    .frame(width: 30, height: 30)
                    .background { Circle().fill(TWColor.glass(0.58)) }
            }
            .buttonStyle(.twQuiet)
            .accessibilityLabel("动作库")

            Button {
                UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                showRestSet = true
            } label: {
                toolChip(restChipText,
                         icon: "timer", active: (store.restByMove[activeMove] ?? 0) > 0 || store.restOverride > 0)
            }
            .buttonStyle(.twQuiet)
        }
    }

    private func toolChip(_ text: String, icon: String, active: Bool) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(TWFont.micro.weight(.bold))
            Text(text)
                .font(.tw(11.5, .bold))
        }
        .foregroundStyle(active ? TWColor.purple : TWColor.ink2)
        .padding(.horizontal, 11)
        .padding(.vertical, 7)
        .background {
            Capsule().fill(active ? TWColor.purple.opacity(0.13) : TWColor.glass(0.55))
        }
        .overlay {
            Capsule().stroke(TWColor.glass(0.7), lineWidth: 0.8)
        }
    }

    private var planPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 9) {
                ForEach(Array(store.allPlans.enumerated()), id: \.element.id) { pair in
                    Button {
                        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                        if store.sessionStart != nil && store.sessionSets > 0 {
                            pendingPlan = pair.offset
                            showSwitchConfirm = true
                        } else {
                            withAnimation(.snappy(duration: 0.22)) {
                                store.setPlan(pair.offset, day: 0)
                                doneMoves.removeAll()
                                skipped.removeAll()
                            }
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(pair.element.name)
                                .font(.tw(12.5, planIndex == pair.offset ? .heavy : .bold))
                                .foregroundStyle(planIndex == pair.offset ? .white : TWColor.ink)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                            Text("\(pair.element.daysPerWeek) 天/周 · \(pair.element.level)")
                                .font(.tw(10, .medium))
                                .foregroundStyle(planIndex == pair.offset ? TWColor.glass(0.80) : TWColor.ink3)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                        }
                        .padding(.horizontal, 13)
                        .padding(.vertical, 8)
                        .frame(width: 108, alignment: .leading)
                        .background {
                            RoundedRectangle(cornerRadius: 13, style: .continuous)
                                .fill(planIndex == pair.offset
                                      ? AnyShapeStyle(LinearGradient(colors: [TWColor.purple, TWColor.violet],
                                                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                                      : AnyShapeStyle(TWColor.glass(0.58)))
                        }
                        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.twQuiet)
                    .contextMenu {
                        Button {
                            withAnimation(.snappy(duration: 0.2)) {
                                store.duplicatePlan(at: pair.offset)
                                doneMoves.removeAll()
                                skipped.removeAll()
                            }
                        } label: {
                            Label("复制为新方案", systemImage: "plus.square.on.square")
                        }
                        Button {
                            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                            shareTarget = FlowPlanShareTarget(plan: pair.element,
                                                              code: store.shareCode(forPlanAt: pair.offset))
                        } label: {
                            Label("分享方案", systemImage: "square.and.arrow.up")
                        }
                        if pair.offset != planIndex {
                            Button {
                                withAnimation(.snappy(duration: 0.2)) {
                                    store.setPlan(pair.offset, day: 0)
                                    doneMoves.removeAll()
                                    skipped.removeAll()
                                }
                            } label: {
                                Label("设为当前方案", systemImage: "checkmark.circle")
                            }
                        }
                        if pair.offset >= planTemplates.count {
                            Button(role: .destructive) {
                                withAnimation(.snappy(duration: 0.2)) {
                                    store.deletePlan(at: pair.offset)
                                    doneMoves.removeAll()
                                    skipped.removeAll()
                                }
                            } label: {
                                Label("删除这个方案", systemImage: "trash")
                            }
                        }
                    }
                }

                Button {
                    UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                    showPlanImport = true
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: "square.and.arrow.down")
                            .font(.tw(13, .bold))
                            .foregroundStyle(TWColor.purple)
                        Text("导入方案")
                            .font(.tw(10.5, .bold))
                            .foregroundStyle(TWColor.ink2)
                            .lineLimit(1)
                    }
                    .frame(width: 76, height: 48)
                    .background {
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .fill(TWColor.glass(0.50))
                            .overlay {
                                RoundedRectangle(cornerRadius: 13, style: .continuous)
                                    .strokeBorder(TWColor.purple.opacity(0.25), lineWidth: 0.8)
                            }
                    }
                    .contentShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                }
                .buttonStyle(.twQuiet)
                .accessibilityLabel("导入方案")
                .accessibilityIdentifier("planImportButton")

                Button {
                    UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                    showPlanCompare = true
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: "chart.bar.xaxis")
                            .font(.tw(13, .bold))
                            .foregroundStyle(TWColor.blue)
                        Text("方案对比")
                            .font(.tw(10.5, .bold))
                            .foregroundStyle(TWColor.ink2)
                            .lineLimit(1)
                    }
                    .frame(width: 76, height: 48)
                    .background {
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .fill(TWColor.glass(0.50))
                            .overlay {
                                RoundedRectangle(cornerRadius: 13, style: .continuous)
                                    .strokeBorder(TWColor.blue.opacity(0.25), lineWidth: 0.8)
                            }
                    }
                    .contentShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                }
                .buttonStyle(.twQuiet)
                .accessibilityLabel("对比所有训练方案")
                .accessibilityIdentifier("planCompareButton")
            }
            .padding(.vertical, 2)
        }
        .contentMargins(.trailing, 18, for: .scrollContent)
        // 默认三张方案卡正好排满，最后一张不该被渐隐吃掉；第四张起才提示还能滑。
        .twTrailingFade(store.allPlans.count > 3 ? 0.12 : 0)
    }

    // MARK: - 训练日切换

    private var dayTabs: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 5) {
                ForEach(Array(plan.days.enumerated()), id: \.element.id) { pair in
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        withAnimation(.snappy(duration: 0.2)) {
                            store.setPlan(planIndex, day: pair.offset)
                            doneMoves.removeAll()
                            skipped.removeAll()
                        }
                    } label: {
                        Text(pair.element.title)
                            .font(.tw(13, dayIndex == pair.offset ? .bold : .medium))
                            .foregroundStyle(dayIndex == pair.offset ? .white : TWColor.ink3)
                            .frame(minWidth: 44)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 8)
                            .background {
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(dayIndex == pair.offset
                                          ? AnyShapeStyle(LinearGradient(colors: [TWColor.purple, TWColor.violet],
                                                                         startPoint: .leading, endPoint: .trailing))
                                          : AnyShapeStyle(TWColor.glass(0.46)))
                            }
                            .lineLimit(1)
                    }
                    .buttonStyle(.twQuiet)
                }

                if let hint = store.nextDayHint,
                   hint.plan == plan.name,
                   hint.day != day.title,
                   let idx = plan.days.firstIndex(where: { $0.title == hint.day }) {
                    Button {
                        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                        withAnimation(.snappy(duration: 0.2)) {
                            store.setPlan(planIndex, day: idx)
                            doneMoves.removeAll()
                            skipped.removeAll()
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "arrow.turn.down.right")
                                .font(.tw(9, .bold))
                            Text("接着上次 · \(hint.day)")
                                .font(.tw(11.5, .semibold))
                                .lineLimit(1)
                        }
                        .foregroundStyle(TWColor.mint)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background { Capsule().fill(TWColor.mint.opacity(0.12)) }
                    }
                    .buttonStyle(.twQuiet)
                }
            }
            .padding(.vertical, 1)
        }
    }

    // MARK: - 今日动作

    private var tipCard: some View {
        Group {
            if let tip = store.trainTip {
                Button {
                    jumpTo(group: tip.group)
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "target")
                            .font(.tw(15, .bold))
                            .foregroundStyle(TWColor.mint)
                            .frame(width: 32, height: 32)
                            .background {
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(TWColor.mint.opacity(0.12))
                            }

                        VStack(alignment: .leading, spacing: 1) {
                            Text(tip.days.map { "距上次练\(tip.group) \($0) 天" } ?? "还没练过\(tip.group)")
                                .font(.tw(13.5, .bold))
                                .foregroundStyle(TWColor.ink)
                                .lineLimit(1)
                            Text(tip.urgent ? "恢复够了，今天正好安排\(tip.group)" : "\(tip.group)还在恢复，先把别的练完")
                                .font(.tw(10.5))
                                .foregroundStyle(TWColor.ink3)
                                .lineLimit(1)
                        }

                        Spacer(minLength: 4)

                        Text("切到这天")
                            .font(.tw(10.5, .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background { Capsule().fill(TWColor.mint) }
                    }
                    .padding(12)
                    .twGlass(radius: 16)
                }
                .buttonStyle(.twQuiet)
            }
        }
    }

    /// 从通知/语音/深链进来，直接开今天这一练
    private func startToday() {
        guard store.sessionStart == nil else { return }
        startTraining()
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    /// 在当前方案里找 focus 对上这个肌群的那天，直接切过去
    private func jumpTo(group: String) {
        if let i = plan.days.firstIndex(where: {
            $0.focus.contains(group) || $0.title.contains(group)
        }) {
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            withAnimation(.snappy(duration: 0.25)) { store.dayPick = i }
        }
    }

    private var sessionBar: some View {
        Group {
            if let start = store.sessionStart {
                VStack(spacing: 11) {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("训练中")
                            .font(.tw(13, .bold))
                            .foregroundStyle(TWColor.purple)
                        Text("已 \(store.sessionSets) 组 · \(elapsed(from: start))" +
                             (store.sessionTonnage > 0 ? " · \(Int(store.sessionTonnage)) kg 总量" : ""))
                            .font(.tw(12.5, .medium))
                            .foregroundStyle(TWColor.ink3)
                        Text("计划完成 \(min(planDoneSets, planTotalSets))/\(planTotalSets) 组 · \(planPct)%")
                            .font(.tw(10.5, .semibold))
                            .foregroundStyle(planPct >= 80 ? TWColor.mint : TWColor.amber)
                    }
                    Spacer(minLength: 0)

                    Button {
                        let warm = isWarmupSet
                        withAnimation(.snappy(duration: 0.2)) {
                            store.addSet(weight: setWeight, reps: setReps, move: activeMove,
                                         rir: rir, warmup: warm)
                        }
                        // 热身只记一组就弹回正式，避免后面忘了关
                        if warm { isWarmupSet = false }
                        TWRestLive.setProgress(store.sessionSets + 1, done: planDoneSets, total: planTotalSets, move: activeMove, kg: setWeight)
                    } label: {
                        Text(isWarmupSet ? "记热身" : "记一组")
                            .font(TWFont.body.weight(.bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background {
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(LinearGradient(colors: isWarmupSet
                                                         ? [TWColor.amber, TWColor.coral]
                                                         : [TWColor.purple, TWColor.violet],
                                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                            }
                    }
                    // 按下即缩、即震，不等松手
                    .buttonStyle(TWPress(scale: 0.95, weight: .rigid))

                    Button {
                        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                        showEndConfirm = true
                    } label: {
                        Text("结束")
                            .font(TWFont.body.weight(.bold))
                            .foregroundStyle(TWColor.ink2)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background {
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(TWColor.glass(0.55))
                            }
                    }
                    .buttonStyle(TWPress(scale: 0.95, weight: .soft))
                    .accessibilityIdentifier("endSessionButton")
                }

                if store.sessionSets > 0 || !store.sessionRecords.isEmpty {
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        showSessionSets = true
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: "list.bullet.rectangle")
                                .font(.tw(11, .bold))
                            Text("本次明细")
                                .font(.tw(11.5, .semibold))
                            Text("\(store.sessionSets) 组")
                                .font(.tw(10.5, .medium))
                                .foregroundStyle(TWColor.ink3)
                            Spacer(minLength: 4)
                            Text("修正")
                                .font(.tw(10.5, .bold))
                                .foregroundStyle(TWColor.purple)
                            Image(systemName: "chevron.right")
                                .font(.tw(8.5, .bold))
                                .foregroundStyle(TWColor.ink3.opacity(0.6))
                        }
                        .foregroundStyle(TWColor.ink2)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background {
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .fill(TWColor.glass(0.40))
                        }
                    }
                    .buttonStyle(.twQuiet)
                }

                loadRow

                plateRow

                quickWeightsRow

                historyRefRow

                againRow

                completedSetsRow

                warmupRow

                percentRow

                }
                .padding(14)
                .twGlass(radius: 18)
            } else {
                Button {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    withAnimation(.snappy(duration: 0.2)) {
                        startTraining()
                    }
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "play.circle.fill")
                            .font(TWFont.title.weight(.bold))
                        Text("开始今天的训练")
                            .font(.tw(15, .bold))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(LinearGradient(colors: [TWColor.purple, TWColor.violet],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing))
                    }
                }
                .buttonStyle(.twQuiet)
            }
        }
    }

    private func fmtKg(_ v: Double) -> String {
        String(format: v == v.rounded() ? "%.0f" : "%.1f", v)
    }

    /// 把 "8–12" / "10 次" 这类文案里的第一个数字取出来当目标次数
    private func firstInt(_ s: String) -> Int {
        var digits = ""
        for ch in s {
            if ch.isNumber { digits.append(ch) }
            else if !digits.isEmpty { break }
        }
        return Int(digits) ?? 8
    }

    private func elapsed(from start: Date) -> String {
        let s = Int(Date().timeIntervalSince(start))
        return "\(s / 60) 分钟"
    }

    /// 把 PlanItem.rest 的文案解析成秒（"45 秒" / "2 分钟" / "3–5 分钟" → 取区间下限）
    private func restSeconds(_ text: String) -> Int {
        let t = text.replacingOccurrences(of: " ", with: "")
        let isMin = t.contains("分钟")
        let raw = t.replacingOccurrences(of: "分钟", with: "").replacingOccurrences(of: "秒", with: "")
        let head = raw.replacingOccurrences(of: "–", with: "-")
            .split(separator: "-").first.map(String.init) ?? ""
        let v = Double(head) ?? (isMin ? 2 : 45)
        return max(10, Int((isMin ? v * 60 : v).rounded()))
    }

    /// 本次训练跳过 / 恢复一个动作。跳过只影响这一轮，不改方案本身。
    private func toggleSkip(_ item: PlanItem, key: String) {
        let name = swapped[item.name] ?? item.name
        if skipped.contains(key) {
            skipped.remove(key)
            if store.sessionStart != nil { store.unskipMove(name) }
        } else {
            skipped.insert(key)
            doneMoves.remove(key)
            if store.sessionStart != nil { store.skipMove(name) }
            if activeMove == name {
                activeMove = dayItems.first { !skipped.contains(self.moveKey($0)) }
                    .map { swapped[$0.name] ?? $0.name } ?? ""
            }
        }
    }

    private func moveKey(_ item: PlanItem) -> String {
        "\(day.title)｜\(item.name)"
    }

    private var skippedNames: [String] {
        dayItems.filter { skipped.contains(moveKey($0)) }
            .map { swapped[$0.name] ?? $0.name }
    }

    /// 统一开练入口：把本次跳过的动作排除在「已安排」之外，但保留在结算里
    private func startTraining() {
        let skip = skippedNames
        let moves = dayItems.map { swapped[$0.name] ?? $0.name }.filter { !skip.contains($0) }
        store.startSession(moves: moves, skipped: skip)
        doneMoves.removeAll()
        activeMove = moves.first ?? ""
        TWRestLive.begin(plan: plan.name)
        pushLiveSync()
    }

    /// 3.108：结束前先二次确认，确认后统一收尾（结算、清空休息、撤掉实况卡）。
    private func finishSession() {
        withAnimation(.snappy(duration: 0.2)) {
            if let e = store.endSession(plan: plan.name, day: day.title,
                                        moves: max(0, day.items.count - skippedNames.count),
                                        moveNames: day.items
                                            .filter { !skipped.contains("\(day.title)｜\($0.name)") }
                                            .map { swapped[$0.name] ?? $0.name },
                                        plannedSets: planTotalSets) {
                summaryEntry = e
                summaryPrev = store.sessions.dropFirst()
                    .first { $0.plan == e.plan && $0.day == e.day }
                summaryStreak = max(1, store.trainingStreak)
            }
            doneMoves.removeAll()
            skipped.removeAll()
            running = false
            restFrom = ""
            restNext = ""
            restNote = ""
        }
        TWNotify.cancelRest()
        TWRestLive.endAll()
        PhoneLink.shared.syncLive(move: "", kg: setWeight, reps: setReps, rir: rir,
                                  restEnd: nil, next: "", done: 0, total: 0)
    }

    /// 把逐组卡的当前状态推给手表（动作 / 重量 / 次数 / 余力 / 休息截止时间）。
    private func pushLiveSync() {
        let end: Date? = (running && remain > 0 && store.sessionStart != nil)
            ? Date().addingTimeInterval(TimeInterval(remain)) : nil
        PhoneLink.shared.syncLive(move: activeMove, kg: setWeight, reps: setReps, rir: rir,
                                  restEnd: end, next: restNext,
                                  done: planDoneSets, total: planTotalSets)
    }

    /// 手表上点了「完成一组」：手机已经把这一组记进当前训练，这里把页面状态接上并开始 60 秒休息。
    private func watchSetApplied() {
        guard store.sessionStart != nil else { return }
        let move = PhoneLink.shared.liveMove
        if !move.isEmpty && activeMove != move {
            keepWatchValues = true
            activeMove = move
        }
        setWeight = PhoneLink.shared.liveKg
        setReps = PhoneLink.shared.liveReps
        rir = PhoneLink.shared.liveRir
        let sec = 60
        withAnimation(.snappy(duration: 0.25)) {
            total = sec
            remain = sec
            running = true
            restFrom = move
            restNext = PhoneLink.shared.liveNext
        }
        TWRestClock.shared.show(remain: sec, total: sec, move: move, next: restNext)
        TWNotify.scheduleRest(after: sec, move: move)
        TWRestLive.setProgress(store.sessionSets + 1, done: planDoneSets, total: planTotalSets,
                               move: move, kg: setWeight)
        TWRestLive.start(seconds: sec, move: move, next: restNext, setNo: store.sessionSets + 1,
                         done: planDoneSets, total: planTotalSets,
                         nextKg: progressKg(for: restNext))
        pushLiveSync()
    }

    private var restChipText: String {
        if let v = store.restByMove[activeMove], v > 0 { return "休息 \(v)s" }
        if store.restOverride > 0 { return "休息 \(store.restOverride)s" }
        return "休息 · 跟随"
    }

    private func toggleDone(_ name: String, key: String, rest: String, next: String) {
        if skipped.contains(key) { return }
        if store.sessionStart == nil {
            startTraining()
        }
        if doneMoves.contains(key) {
            doneMoves.remove(key)
        } else {
            doneMoves.insert(key)
            activeMove = name
            // 这组结束，秒表归零，接着走休息倒计时
            setRun = false
            setElapsed = 0
            weightNote = ""
            let warm = isWarmupSet
            store.addSet(weight: setWeight, reps: setReps, move: name, rir: rir, warmup: warm)
            if warm { isWarmupSet = false }
            // 基准是这个动作自己的 rest；有全局覆盖就用覆盖值
            let base = store.restFor(move: name, base: restSeconds(rest))
            // 热身组固定歇短一点；正式组按上一组的余力自适应（力竭多歇、轻松少歇）
            let sec = warm ? min(45, base) : store.adaptiveRest(base: base, rir: rir)
            if warm {
                restNote = "热身组，固定歇 \(sec) 秒"
            } else if rir <= 1 {
                restNote = "上一组很吃力，休息加了 20%"
            } else if rir >= 3 {
                restNote = "上一组还有余力，休息减了 20%"
            } else {
                restNote = ""
            }
            withAnimation(.snappy(duration: 0.25)) {
                total = sec
                remain = sec
                running = true
                restFrom = name
                restNext = next
            }
            TWRestClock.shared.show(remain: sec, total: sec, move: name, next: next)
            // 就算把手机揣兜里、切出去刷视频，到点也会响
            TWNotify.scheduleRest(after: sec, move: name)
            TWRestLive.setProgress(store.sessionSets + 1, done: planDoneSets, total: planTotalSets, move: activeMove, kg: setWeight)
            TWRestLive.start(seconds: sec, move: name, next: next, setNo: store.sessionSets + 1,
                             done: planDoneSets, total: planTotalSets,
                             nextKg: progressKg(for: next))
            TWVoice.resetCountdown()
            TWVoice.announceRest(sec, move: name)
            pushLiveSync()
        }
    }

    /// 今天的计划里哪个条目现在对应这个动作（已经替换过的按替换后的名字找）
    private func planItem(for name: String) -> PlanItem? {
        day.items.first { (swapped[$0.name] ?? $0.name) == name }
    }

    /// 锁屏卡上的「预计重量」：下一个动作上次练到的重量，没有就返回 0 不显示
    private func progressKg(for move: String) -> Double {
        guard !move.isEmpty else { return 0 }
        if let kg = effectiveKg(move: move), kg > 0 {
            return kg
        }
        return store.lastRecord(move: move)?.weight ?? 0
    }

    /// 休息结束时，如果刚做完的动作已达到计划组数，自动把当前动作推进到下一个。
    private func advanceAfterRestIfNeeded() {
        guard store.sessionStart != nil, !restNext.isEmpty, restNext != activeMove,
              !restFrom.isEmpty, activeMove == restFrom,
              let item = planItem(for: restFrom) else { return }
        let target = effectiveSets(for: item)
        let done = store.sessionRecords.filter { $0.move == restFrom && $0.warmup != true }.count
        guard done >= target else { return }
        let next = restNext
        keepWatchValues = false
        withAnimation(.snappy(duration: 0.25)) {
            activeMove = next
        }
        weightNote = "上一动作已完成，自动进入 \(next)"
        TWHaptic.tap(.soft)
        pushLiveSync()
    }

    /// 休息卡上「下一个」那一行：带上上次重量，省得自己回忆
    private var nextLineText: String {
        let kg = progressKg(for: restNext)
        guard kg > 0 else { return "下一个：\(restNext)" }
        return "下一个：\(restNext) · 上次 \(fmtKg(kg))kg"
    }

    /// 百分比强度条：按这个动作最好成绩换算，点一下填进这组
    private var percentChips: [TWPctRow] {
        guard !activeMove.isEmpty else { return [] }
        return store.percentTable(move: activeMove)
    }

    @ViewBuilder
    private var percentRow: some View {
        if !percentChips.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("\(activeMove) 的强度换算 · 点一下填进这组")
                    .font(.tw(10.5, .semibold))
                    .foregroundStyle(TWColor.ink3)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 7) {
                        ForEach(percentChips) { r in
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                setWeight = r.kg
                                setReps = r.reps
                                weightNote = "\(r.pct)% 强度 · 目标 \(r.reps) 次"
                            } label: {
                                VStack(spacing: 1) {
                                    Text("\(r.pct)%")
                                        .font(.tw(9.5, .bold))
                                        .foregroundStyle(TWColor.ink3)
                                    Text("\(fmtKg(r.kg))kg")
                                        .font(.tw(12.5, .heavy))
                                        .foregroundStyle(TWColor.purple)
                                    Text("×\(r.reps)")
                                        .font(.tw(9))
                                        .foregroundStyle(TWColor.ink3)
                                }
                                .padding(.horizontal, 9)
                                .padding(.vertical, 6)
                                .background {
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(TWColor.purple.opacity(0.09))
                                }
                            }
                            .buttonStyle(.twQuiet)
                        }
                    }
                }
            }
        }
    }

    /// 卡住和堆量的提醒：只在真到了的时候出现，没数据就不占地方
    @ViewBuilder
    private var stallCard: some View {
        let stalls = store.stalledMoves()
        let jump = store.volumeJump
        if !stalls.isEmpty || jump != nil {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 7) {
                    Image(systemName: "exclamationmark.circle")
                        .font(.tw(13, .semibold))
                        .foregroundStyle(TWColor.amber)
                    Text("进度提醒")
                        .font(.tw(14.5, .bold))
                        .foregroundStyle(TWColor.ink)
                    Spacer()
                    GlassPill(text: stalls.isEmpty ? "只看量" : "\(stalls.count) 个卡住", tint: TWColor.amber)
                }

                if let j = jump {
                    HStack(alignment: .top, spacing: 7) {
                        Circle().fill(TWColor.coral.opacity(0.6))
                            .frame(width: 4, height: 4)
                            .padding(.top, 6)
                        Text("本周 \(j.now) 组，比上周 \(j.prev) 组多了 \(j.pct)%，先别再加量，把吃和睡跟上")
                            .font(TWFont.caption)
                            .foregroundStyle(TWColor.ink2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                ForEach(stalls) { st in
                    HStack(alignment: .center, spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(st.move)
                                .font(.tw(13, .semibold))
                                .foregroundStyle(TWColor.ink)
                            Text("\(st.days) 天没破 \(fmtKg(st.best))kg · 现在 \(fmtKg(st.last))kg")
                                .font(.tw(10.5))
                                .foregroundStyle(TWColor.ink3)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 4)
                        VStack(alignment: .trailing, spacing: 5) {
                            Button {
                                UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                                activeMove = st.move
                                setWeight = max(2.5, (st.last * 0.9 * 2).rounded() / 2)
                                weightNote = "降到 \(fmtKg(setWeight))kg 重新爬，两周没动就换动作"
                            } label: {
                                Text("降到 90%")
                                    .font(.tw(10.5, .bold))
                                    .foregroundStyle(TWColor.amber)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background { Capsule().fill(TWColor.amber.opacity(0.13)) }
                            }
                            .buttonStyle(.twQuiet)

                            // 卡住的动作直接换变式，不用退出去翻动作库
                            if let item = planItem(for: st.move) {
                                Button {
                                    UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                                    swapTarget = item
                                } label: {
                                    Text("换变式")
                                        .font(.tw(10.5, .bold))
                                        .foregroundStyle(TWColor.blue)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 4)
                                        .background { Capsule().fill(TWColor.blue.opacity(0.13)) }
                                }
                                .buttonStyle(.twQuiet)
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .twGlass()
        }
    }

    private var loadRow: some View {
        VStack(spacing: 9) {
            HStack(spacing: 9) {
                loadChip("重量", String(format: "%g", setWeight) + " kg",
                         minus: { setWeight = max(0, setWeight - 2.5) },
                         plus: { setWeight = min(500, setWeight + 2.5) })
                loadChip("次数", "\(setReps) 次",
                         minus: { setReps = max(1, setReps - 1) },
                         plus: { setReps = min(50, setReps + 1) })
            }
            rirRow
        }
    }

    /// 余力次数：记完这组还剩几下的余量，比「次数做满没」更能决定该不该加重量
    private var rirRow: some View {
        HStack(spacing: 7) {
            Text("还能再做")
                .font(.tw(10.5, .semibold))
                .foregroundStyle(TWColor.ink3)
            ForEach([0, 1, 2, 3], id: \.self) { n in
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.snappy(duration: 0.15)) { rir = n }
                } label: {
                    Text(n == 3 ? "3+" : "\(n)")
                        .font(.tw(11.5, .bold))
                        .foregroundStyle(rir == n ? .white : TWColor.ink2)
                        .frame(width: 30, height: 24)
                        .background {
                            Capsule().fill(rir == n
                                           ? AnyShapeStyle(LinearGradient(colors: [TWColor.purple, TWColor.violet],
                                                                          startPoint: .top, endPoint: .bottom))
                                           : AnyShapeStyle(TWColor.glass(0.5)))
                        }
                }
                .buttonStyle(.twQuiet)
                .accessibilityLabel("这组还剩 \(n) 次余力")
            }
            Spacer(minLength: 0)
            Text(rir <= 1 ? "已经到头，别再加" : "留有余力")
                .font(.tw(10.5, .medium))
                .foregroundStyle(rir <= 1 ? TWColor.coral : TWColor.ink3)
        }
        .padding(.horizontal, 3)
    }

    /// 热身组开关：打开后「记一组」变成「记热身」，只进明细
    private var warmupRow: some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            withAnimation(.snappy(duration: 0.15)) { isWarmupSet.toggle() }
        } label: {
            HStack(spacing: 7) {
                Image(systemName: isWarmupSet ? "flame.fill" : "flame")
                    .font(.tw(11.5, .bold))
                Text(isWarmupSet ? "这组算热身 · 不计组数/吨位" : "标记成热身组")
                    .font(.tw(11.5, .semibold))
                Spacer(minLength: 0)
                if store.sessionWarmupSets > 0 {
                    Text("已热身 \(store.sessionWarmupSets) 组")
                        .font(.tw(10.5, .medium))
                        .foregroundStyle(TWColor.ink3)
                }
            }
            .foregroundStyle(isWarmupSet ? TWColor.amber : TWColor.ink3)
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(isWarmupSet ? TWColor.amber.opacity(0.14) : TWColor.glass(0.42))
            }
        }
        .buttonStyle(.twQuiet)
    }

    private func loadChip(_ title: String, _ value: String,
                          minus: @escaping () -> Void,
                          plus: @escaping () -> Void) -> some View {
        HStack(spacing: 6) {
            Text(title)
                .font(.tw(10.5, .semibold))
                .foregroundStyle(TWColor.ink3)
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                minus()
            } label: {
                Image(systemName: "minus")
                    .font(.tw(10, .heavy))
                    .foregroundStyle(TWColor.ink2)
                    .frame(width: 22, height: 22)
                    .background { Circle().fill(TWColor.glass(0.6)) }
            }
            .buttonStyle(.twQuiet)
            Text(value)
                .font(.tw(12.5, .bold))
                .foregroundStyle(TWColor.ink)
                .monospacedDigit()
                .frame(minWidth: 44)
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                plus()
            } label: {
                Image(systemName: "plus")
                    .font(.tw(10, .heavy))
                    .foregroundStyle(.white)
                    .frame(width: 22, height: 22)
                    .background { Circle().fill(TWColor.purple.opacity(0.85)) }
            }
            .buttonStyle(.twQuiet)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background {
            Capsule().fill(TWColor.glass(0.42))
        }
    }

    /// 片重微调：参考片里那排 −10 / −5 / −2.5 / −1 / +1 / +2.5 / +5 / +10，不用反复点 ±2.5。
    private var plateRow: some View {
        let deltas: [Double] = [-10, -5, -2.5, -1, 1, 2.5, 5, 10]
        return VStack(alignment: .leading, spacing: 5) {
            Text("片重调整")
                .font(.tw(10.5, .semibold))
                .foregroundStyle(TWColor.ink3)
            HStack(spacing: 4) {
                ForEach(deltas, id: \.self) { d in
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        let raw = max(0, min(500, setWeight + d))
                        setWeight = (raw * 2).rounded() / 2
                        weightNote = "\(d > 0 ? "+" : "") \(fmtKg(d)) kg → 当前 \(fmtKg(setWeight)) kg"
                    } label: {
                        Text((d > 0 ? "+" : "") + (d == d.rounded() ? String(Int(d)) : String(format: "%.1f", d)))
                            .font(.tw(10.5, .heavy))
                            .foregroundStyle(d < 0 ? TWColor.ink2 : TWColor.purple)
                            .monospacedDigit()
                            .frame(maxWidth: .infinity)
                            .frame(height: 28)
                            .background {
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(TWColor.glass(0.42))
                            }
                    }
                    .buttonStyle(.twQuiet)
                    .accessibilityLabel(d < 0 ? "减 \(fmtKg(abs(d))) 公斤" : "加 \(fmtKg(d)) 公斤")
                }
            }
        }
    }

    /// 快捷重量：10/15/20/25/30/40 kg 一格直达。
    private var quickWeightsRow: some View {
        let presets: [Double] = [10, 15, 20, 25, 30, 40]
        return HStack(spacing: 5) {
            Text("快捷")
                .font(.tw(10.5, .semibold))
                .foregroundStyle(TWColor.ink3)
            ForEach(presets, id: \.self) { kg in
                let on = abs(setWeight - kg) < 0.01
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    setWeight = kg
                    weightNote = "快捷重量 \(fmtKg(kg)) kg"
                } label: {
                    Text("\(Int(kg))")
                        .font(.tw(11, .heavy))
                        .foregroundStyle(on ? .white : TWColor.ink2)
                        .monospacedDigit()
                        .frame(maxWidth: .infinity)
                        .frame(height: 28)
                        .background {
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(on
                                      ? AnyShapeStyle(LinearGradient(colors: [TWColor.purple, TWColor.violet],
                                                                     startPoint: .top, endPoint: .bottom))
                                      : AnyShapeStyle(TWColor.glass(0.42)))
                        }
                }
                .buttonStyle(.twQuiet)
                .accessibilityLabel("\(Int(kg)) 公斤")
            }
        }
    }

    /// 历史参考：当前动作上次练到的重量、次数与余力。
    @ViewBuilder
    private var historyRefRow: some View {
        if !activeMove.isEmpty, let last = store.lastRecord(move: activeMove) {
            HStack(spacing: 6) {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.tw(10.5, .semibold))
                    .foregroundStyle(TWColor.blue)
                Text("历史参考")
                    .font(.tw(10.5, .semibold))
                    .foregroundStyle(TWColor.ink3)
                Text("上次 \(fmtKg(last.weight))kg × \(last.reps) 次" + (last.rir.map { " · 余力 \($0)" } ?? ""))
                    .font(.tw(11, .semibold))
                    .foregroundStyle(TWColor.ink2)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(TWColor.blue.opacity(0.09))
            }
            .accessibilityIdentifier("historyRefRow")
        }
    }

    /// 下一次要做的重量次数：优先本次练过的上一组，其次历史成绩。
    private func nextSetSuggestion(_ name: String) -> (kg: Double, reps: Int, rir: Int?)? {
        if let r = store.sessionRecords.last(where: { $0.move == name && $0.warmup != true }) {
            return (r.weight, r.reps, r.rir)
        }
        if let kg = effectiveKg(move: name), kg > 0 {
            let last = store.lastRecord(move: name)
            let targetLow = TWProgression.parseReps(planItem(for: name)?.reps ?? "").low
            return (kg, last?.reps ?? targetLow, last?.rir)
        }
        if let r = store.lastRecord(move: name) {
            return (r.weight, r.reps, r.rir)
        }
        return nil
    }

    /// 「再做一组（自动带入 Xkg × Y次）」：一键把建议重量次数填好并记下。
    @ViewBuilder
    private var againRow: some View {
        if !activeMove.isEmpty, let sug = nextSetSuggestion(activeMove) {
            Button {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                withAnimation(.snappy(duration: 0.2)) {
                    setWeight = sug.kg
                    setReps = sug.reps
                    if let r = sug.rir { rir = r }
                    store.addSet(weight: sug.kg, reps: sug.reps, move: activeMove, rir: sug.rir)
                }
                weightNote = "再做一组 · 已带入 \(fmtKg(sug.kg))kg × \(sug.reps) 次"
                TWRestLive.setProgress(store.sessionSets, done: planDoneSets, total: planTotalSets, move: activeMove, kg: sug.kg)
            } label: {
                HStack(spacing: 9) {
                    Image(systemName: "plus.circle.fill")
                        .font(.tw(15, .bold))
                    VStack(alignment: .leading, spacing: 1) {
                        Text("再做一组")
                            .font(.tw(12.5, .bold))
                        Text("自动带入 \(fmtKg(sug.kg))kg × \(sug.reps) 次"
                             + (sug.rir.map { " · 余力 \($0)" } ?? ""))
                            .font(.tw(9.5, .medium))
                            .opacity(0.82)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "arrow.clockwise")
                        .font(.tw(12, .bold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(LinearGradient(colors: [TWColor.purple, TWColor.violet],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                }
            }
            .buttonStyle(TWPress(scale: 0.97, weight: .soft))
            .accessibilityIdentifier("againSetButton")
        }
    }

    /// 本次已完成组：最近 5 组一字排开，热身组单独标色。
    @ViewBuilder
    private var completedSetsRow: some View {
        let recs = store.sessionRecords
        if !recs.isEmpty {
            let start = max(0, recs.count - 5)
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("本次已完成")
                        .font(.tw(10.5, .semibold))
                        .foregroundStyle(TWColor.ink3)
                    Spacer()
                    Text("\(store.sessionSets)/\(planTotalSets) 组")
                        .font(.tw(10.5, .semibold))
                        .foregroundStyle(TWColor.purple)
                        .monospacedDigit()
                }
                ForEach(Array(start..<recs.count), id: \.self) { idx in
                    let r = recs[idx]
                    HStack(spacing: 8) {
                        Text("\(idx + 1)")
                            .font(.tw(10, .heavy))
                            .foregroundStyle(.white)
                            .frame(width: 20, height: 20)
                            .background { Circle().fill(r.warmup == true ? TWColor.amber : TWColor.purple) }
                        Text(r.move.isEmpty ? "自由记录" : r.move)
                            .font(.tw(11.5, .semibold))
                            .foregroundStyle(TWColor.ink)
                            .lineLimit(1)
                        if r.warmup == true {
                            Text("热身")
                                .font(.tw(9.5, .bold))
                                .foregroundStyle(TWColor.amber)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background { Capsule().fill(TWColor.amber.opacity(0.14)) }
                        }
                        Spacer(minLength: 4)
                        Text("\(fmtKg(r.weight))kg × \(r.reps)")
                            .font(.tw(11.5, .bold))
                            .foregroundStyle(TWColor.ink)
                            .monospacedDigit()
                        if let rr = r.rir {
                            Text("余力 \(rr)")
                                .font(.tw(9.5, .medium))
                                .foregroundStyle(TWColor.ink3)
                        }
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(TWColor.glass(0.32))
                    }
                }
            }
        }
    }

    private var sessionCard: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("今日动作")
                        .font(.tw(10.5, .semibold))
                        .tracking(0.8)
                        .foregroundStyle(TWColor.ink3)
                    Text(day.focus)
                        .font(TWFont.title.weight(.heavy))
                        .foregroundStyle(TWColor.ink)
                    Text(plan.summary)
                        .font(.tw(11.5, .regular))
                        .foregroundStyle(TWColor.ink3)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                GlassPill(text: "\(day.items.count) 个动作", tint: TWColor.blue)
            }

            VStack(spacing: 0) {
                ForEach(Array(dayItems.enumerated()), id: \.element.id) { pair in
                    let key = "\(day.title)｜\(pair.element.name)"
                    let done = doneMoves.contains(key)
                    let isSkipped = skipped.contains(key)
                    let isCarry = planFlow?.carryoverMoves.contains(pair.element.name) == true
                    let nm = swapped[pair.element.name] ?? pair.element.name
                    HStack(spacing: 8) {
                        Button {
                            UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
                            withAnimation(.snappy(duration: 0.2)) {
                                toggleDone(nm, key: key,
                                           rest: pair.element.rest,
                                           next: pair.offset + 1 < dayItems.count ? dayItems[pair.offset + 1].name : "")
                            }
                        } label: {
                            ZStack {
                                Circle()
                                    .fill(done
                                          ? AnyShapeStyle(TWColor.mint)
                                          : AnyShapeStyle(LinearGradient(colors: [TWColor.purple.opacity(0.85),
                                                                                  TWColor.violet.opacity(0.85)],
                                                                         startPoint: .top, endPoint: .bottom)))
                                    .frame(width: 24, height: 24)
                                if done {
                                    Image(systemName: "checkmark")
                                        .font(TWFont.micro.weight(.bold))
                                        .foregroundStyle(.white)
                                } else {
                                    Text("\(pair.offset + 1)")
                                        .font(TWFont.caption.weight(.bold))
                                        .foregroundStyle(.white)
                                }
                            }
                            .frame(width: 30, height: 30)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.twQuiet)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(nm)
                                .font(.tw(14.5, .semibold))
                                .foregroundStyle(done || isSkipped ? TWColor.ink3 : TWColor.ink)
                                .strikethrough(done || isSkipped, color: TWColor.ink3)
                                .lineLimit(1)
                            if isCarry && !done && !isSkipped {
                                Text("上次跳过 · 优先补回")
                                    .font(.tw(9, .bold))
                                    .foregroundStyle(TWColor.purple)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background { Capsule().fill(TWColor.purple.opacity(0.12)) }
                                    .accessibilityIdentifier("flowCarryBadge-\(pair.offset)")
                            }
                            let lastRecs = store.lastSets(move: nm)
                            if !lastRecs.isEmpty {
                                Text("上次 " + lastRecs.map { "\(fmtKg($0.weight))×\($0.reps)" }.joined(separator: " · "))
                                    .font(.tw(10.5, .medium))
                                    .foregroundStyle(TWColor.ink3)
                                    .lineLimit(1)
                            }
                        }

                        Spacer(minLength: 4)

                        if !done, let sug = store.suggestFor(move: nm,
                                                             targetReps: firstInt(pair.element.reps)) {
                            Button {
                                UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                                withAnimation(.snappy(duration: 0.2)) {
                                    setWeight = sug.kg
                                    setReps = sug.reps
                                    activeMove = nm
                                    weightNote = sug.note
                                }
                            } label: {
                                Text("建议 \(fmtKg(sug.kg))kg × \(sug.reps)")
                                    .font(.tw(10.5, .bold))
                                    .foregroundStyle(TWColor.mint)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background {
                                        Capsule().fill(TWColor.mint.opacity(0.14))
                                    }
                            }
                            .buttonStyle(.twQuiet)
                        }

                        if !done {
                            Button {
                                UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                                withAnimation(.snappy(duration: 0.2)) { toggleSkip(pair.element, key: key) }
                            } label: {
                                Image(systemName: isSkipped ? "arrow.uturn.backward" : "forward.end")
                                    .font(.tw(9.5, .bold))
                                    .foregroundStyle(isSkipped ? TWColor.mint : TWColor.ink3)
                                    .frame(width: 26, height: 26)
                                    .background {
                                        Circle().fill((isSkipped ? TWColor.mint : TWColor.ink3).opacity(0.09))
                                    }
                                    .frame(width: 44, height: 44)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.twQuiet)
                            .accessibilityLabel(isSkipped ? "恢复这个动作" : "跳过这个动作")
                        }

                        Button {
                            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                            swapTarget = pair.element
                        } label: {
                            Image(systemName: "arrow.triangle.2.circlepath")
                                .font(.tw(9.5, .bold))
                                .foregroundStyle(swapped[pair.element.name] == nil ? TWColor.ink3 : TWColor.mint)
                                .frame(width: 26, height: 26)
                                .background { Circle().fill(TWColor.ink3.opacity(0.09)) }
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.twQuiet)
                        .accessibilityLabel(swapped[pair.element.name] == nil ? "换一个动作" : "已换动作")

                        Text("\(effectiveSets(for: pair.element)) × \(pair.element.reps)")
                            .font(.tw(12.5, .bold))
                            .foregroundStyle(done ? TWColor.ink3 : TWColor.purple)
                            .lineLimit(1)
                            .frame(width: 60, alignment: .trailing)
                    }
                    .opacity(isSkipped ? 0.55 : 1)
                    .padding(.vertical, 3)
                    .contextMenu {
                        Button {
                            withAnimation(.snappy(duration: 0.2)) { toggleSkip(pair.element, key: key) }
                        } label: {
                            Label(isSkipped ? "恢复这个动作" : "这次跳过这个动作",
                                  systemImage: isSkipped ? "arrow.uturn.backward" : "forward.end")
                        }
                    }

                    if pair.offset < day.items.count - 1 {
                        Rectangle()
                            .fill(TWColor.ink3.opacity(0.12))
                            .frame(height: 0.7)
                    }
                }
            }
        }
        .padding(15)
        .twGlass(radius: 18)
    }

    // MARK: - 热身清单

    /// 按今天的动作推热身：练腿就髋膝踝，练胸就肩袖，主项再加一组递增。
    /// 减载周：连着堆量或卡住两个动作时出现，一键把这周标成减载
    @ViewBuilder
    private var deloadCard: some View {
        if store.isDeloadWeek {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 7) {
                    Image(systemName: "arrow.down.right.circle.fill")
                        .font(TWFont.body.weight(.semibold))
                        .foregroundStyle(TWColor.blue)
                    Text("这周是减载周")
                        .font(.tw(14.5, .bold))
                        .foregroundStyle(TWColor.ink)
                    Spacer()
                    Button("取消") {
                        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                        store.toggleDeloadWeek()
                    }
                    .font(TWFont.micro.weight(.bold))
                    .foregroundStyle(TWColor.ink3)
                }
                Text("每个动作组数砍一半，重量保持；练完应该还有余力，下周再爬。")
                    .font(TWFont.caption)
                    .foregroundStyle(TWColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(16)
            .twGlass()
        } else if let advice = store.deloadAdvice {
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 7) {
                    Image(systemName: "arrow.down.right.circle")
                        .font(TWFont.body.weight(.semibold))
                        .foregroundStyle(TWColor.blue)
                    Text("该减载了")
                        .font(.tw(14.5, .bold))
                        .foregroundStyle(TWColor.ink)
                    Spacer()
                }
                Text(advice)
                    .font(TWFont.caption)
                    .foregroundStyle(TWColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    withAnimation(.snappy(duration: 0.2)) { store.toggleDeloadWeek() }
                } label: {
                    Text("把这周标成减载")
                        .font(TWFont.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background {
                            Capsule().fill(LinearGradient(colors: [TWColor.blue, TWColor.purple],
                                                          startPoint: .leading, endPoint: .trailing))
                        }
                }
                .buttonStyle(.twQuiet)
            }
            .padding(16)
            .twGlass()
        }
    }

    /// 今天练到的肌群 → 拉伸清单
    private var stretchGroups: Set<String> {
        var out: Set<String> = []
        for it in day.items {
            let name = swapped[it.name] ?? it.name
            if let m = allMoves.first(where: { $0.name == name }) {
                out.insert(m.group)
            }
        }
        return out
    }

    private var stretchSteps: [StretchStep] { Stretch.steps(groups: stretchGroups) }

    private var stretchCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            Button {
                UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                withAnimation(.snappy(duration: 0.22)) { stretchOpen.toggle() }
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "figure.cooldown")
                        .font(TWFont.body.weight(.semibold))
                        .foregroundStyle(TWColor.violet)
                    Text("练后拉伸")
                        .font(.tw(14.5, .bold))
                        .foregroundStyle(TWColor.ink)
                    Spacer()
                    if stretchLeft > 0 {
                        Text("\(stretchNow) · \(stretchLeft)s")
                            .font(TWFont.micro.weight(.bold))
                            .foregroundStyle(TWColor.violet)
                    } else {
                        Text(stretchOpen ? "收起" : "\(stretchSteps.count) 条 · 各 30 秒")
                            .font(TWFont.micro)
                            .foregroundStyle(TWColor.ink3)
                    }
                    Image(systemName: stretchOpen ? "chevron.up" : "chevron.down")
                        .font(.tw(10, .bold))
                        .foregroundStyle(TWColor.ink3)
                }
            }
            .buttonStyle(.twQuiet)

            if stretchOpen {
                ForEach(stretchSteps) { step in
                    HStack(alignment: .top, spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(step.name)
                                .font(.tw(13, .semibold))
                                .foregroundStyle(TWColor.ink)
                            Text(step.tip)
                                .font(.tw(10.5))
                                .foregroundStyle(TWColor.ink3)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 4)
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            stretchNow = step.name
                            stretchLeft = step.seconds
                            TWVoice.speak("开始 \(step.name)，\(step.seconds) 秒")
                        } label: {
                            Text(stretchLeft > 0 && stretchNow == step.name ? "\(stretchLeft)s" : "\(step.seconds)s")
                                .font(TWFont.micro.weight(.bold))
                                .foregroundStyle(TWColor.violet)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background { Capsule().fill(TWColor.violet.opacity(0.12)) }
                        }
                        .buttonStyle(.twQuiet)
                    }
                }
            }
        }
        .padding(16)
        .twGlass()
    }

    private var warmupCard: some View {
        let steps = Warmup.steps(moveNames: day.items.map { swapped[$0.name] ?? $0.name })
        return VStack(alignment: .leading, spacing: 9) {
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                withAnimation(.snappy(duration: 0.22)) { warmupOpen.toggle() }
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "figure.cooldown")
                        .font(.tw(13, .semibold))
                        .foregroundStyle(TWColor.amber)
                    Text("热身清单")
                        .font(.tw(14.5, .bold))
                        .foregroundStyle(TWColor.ink)
                    Text("\(steps.count) 步 · 约 8 分钟")
                        .font(.tw(10.5))
                        .foregroundStyle(TWColor.ink3)
                    Spacer(minLength: 0)
                    Image(systemName: warmupOpen ? "chevron.up" : "chevron.down")
                        .font(.tw(10, .bold))
                        .foregroundStyle(TWColor.ink3)
                }
            }
            .buttonStyle(.twQuiet)

            if warmupOpen {
                VStack(spacing: 9) {
                    ForEach(steps) { step in
                        HStack(alignment: .top, spacing: 9) {
                            Text(step.tag)
                                .font(.tw(9.5, .semibold))
                                .foregroundStyle(TWColor.amber)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background { Capsule().fill(TWColor.amber.opacity(0.13)) }
                                .frame(width: 44)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(step.name)
                                    .font(TWFont.caption.weight(.semibold))
                                    .foregroundStyle(TWColor.ink)
                                Text(step.detail)
                                    .font(.tw(10.5))
                                    .foregroundStyle(TWColor.ink3)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                        }
                    }
                }
                .padding(.top, 1)
            }
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 12)
        .twGlass(radius: 16)
    }

    // MARK: - 这组计时

    /// 一组大约 4 秒一次（下放 3 秒、推起 1 秒），按次数估个目标时长
    private var setTarget: Int { max(12, setReps * 4) }

    private var setClock: String {
        String(format: "%d:%02d", setElapsed / 60, setElapsed % 60)
    }

    /// 3 秒下放、1 秒停、2 秒推起
    private var tempoPhaseText: String {
        let m = setElapsed % 6
        switch m {
        case 0, 1, 2: return "下放 \(3 - m) 秒"
        case 3:       return "停 1 秒"
        default:      return "推起 \(6 - m) 秒"
        }
    }

    private func tickSet() {
        guard setRun else { return }
        setElapsed += 1
        if tempoOn {
            // 6 秒一个循环：0-2 下放（低音），3 停（不响），4-5 推起（高音）
            let m = setElapsed % 6
            if m != 3 { TWTempo.beat(hi: m >= 4) }
        }
        if setElapsed == setTarget {
            setRun = false
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
            TWVoice.speak("这组到点了，\(setReps) 次做完就可以记一组")
        }
    }

    @ViewBuilder
    private var setCard: some View {
        if setElapsed == 0 && !setRun {
            HStack(spacing: 10) {
                Image(systemName: "timer")
                    .font(TWFont.body.weight(.bold))
                    .foregroundStyle(TWColor.mint)
                    .frame(width: 34, height: 34)
                    .background { Circle().fill(TWColor.mint.opacity(0.12)) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(activeMove.isEmpty ? "这组计时" : "\(activeMove) · 这组")
                        .font(TWFont.body.weight(.semibold))
                        .foregroundStyle(TWColor.ink2)
                        .lineLimit(1)
                    Text("目标 \(setTarget) 秒 · 按 \(setReps) 次估")
                        .font(.tw(10.5))
                        .foregroundStyle(TWColor.ink3)
                }
                Spacer(minLength: 0)
                Button {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    withAnimation(.snappy) { setRun = true }
                } label: {
                    Text("开始")
                        .font(.tw(12.5, .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 15)
                        .padding(.vertical, 9)
                        .background {
                            Capsule().fill(LinearGradient(colors: [TWColor.mint, TWColor.blue],
                                                          startPoint: .leading, endPoint: .trailing))
                        }
                }
                .buttonStyle(.twQuiet)
            }
            .padding(14)
            .twGlass(radius: 18)
        } else {
            setCardFull
        }
    }

    private var setCardFull: some View {
        VStack(spacing: 13) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(activeMove.isEmpty ? "这组计时" : "\(activeMove) · 这组")
                        .font(.tw(14.5, .semibold))
                        .foregroundStyle(TWColor.ink2)
                        .lineLimit(1)
                    Text(setElapsed >= setTarget
                         ? "超时 \(setElapsed - setTarget) 秒 · 该收了"
                         : "目标 \(setTarget) 秒 · 按 \(setReps) 次估")
                        .font(.tw(11.5, .regular))
                        .foregroundStyle(setElapsed >= setTarget ? TWColor.amber : TWColor.ink3)
                    if !weightNote.isEmpty {
                        Text(weightNote)
                            .font(.tw(10.5, .regular))
                            .foregroundStyle(TWColor.mint)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer()
                Button {
                    UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                    tempoOn.toggle()
                    TWTempo.isOn = tempoOn
                } label: {
                    Image(systemName: tempoOn ? "waveform" : "waveform.slash")
                        .font(.tw(13, .bold))
                        .foregroundStyle(tempoOn ? TWColor.blue : TWColor.ink3)
                        .frame(width: 30, height: 30)
                        .background {
                            Circle().fill(tempoOn ? TWColor.blue.opacity(0.13) : TWColor.ink3.opacity(0.08))
                        }
                }
                .buttonStyle(.twQuiet)
                .accessibilityLabel(tempoOn ? "关掉节拍器" : "打开节拍器")
                GlassPill(text: setRun ? "计时中" : (setElapsed >= setTarget ? "到点" : (setElapsed > 0 ? "已 \(setElapsed) 秒" : "待开始")),
                          tint: setRun ? TWColor.mint : (setElapsed >= setTarget ? TWColor.amber : TWColor.ink3))
            }

            HStack(spacing: 14) {
                Text(setClock)
                    .font(.tw(32, .heavy))
                    .foregroundStyle(setElapsed >= setTarget ? TWColor.amber : TWColor.ink)
                    .monospacedDigit()
                    .frame(width: 92, alignment: .leading)

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(TWColor.ink3.opacity(0.12))
                        Capsule()
                            .fill(LinearGradient(colors: setElapsed >= setTarget
                                                 ? [TWColor.amber, TWColor.coral]
                                                 : [TWColor.mint, TWColor.blue],
                                                 startPoint: .leading, endPoint: .trailing))
                            .frame(width: geo.size.width * min(1, Double(setElapsed) / Double(setTarget)))
                    }
                }
                .frame(height: 7)
            }

            if tempoOn && setRun {
                Text(tempoPhaseText)
                    .font(.tw(11.5, .bold))
                    .foregroundStyle(TWColor.blue)
                    .contentTransition(.numericText())
            }

            HStack(spacing: 10) {
                Button {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    if setElapsed >= setTarget { setElapsed = 0 }
                    withAnimation(.snappy) { setRun.toggle() }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: setRun ? "pause.fill" : "play.fill")
                            .font(.tw(13, .bold))
                        Text(setRun ? "暂停" : (setElapsed > 0 ? "继续" : "开始这组"))
                            .font(.tw(15, .bold))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(LinearGradient(colors: [TWColor.mint, TWColor.blue],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing))
                    }
                }
                .buttonStyle(.twQuiet)

                Button {
                    UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                    withAnimation(.snappy) {
                        setRun = false
                        setElapsed = 0
                    }
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(TWFont.body.weight(.bold))
                        .foregroundStyle(TWColor.ink2)
                        .frame(width: 46, height: 44)
                        .background {
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(TWColor.ink3.opacity(0.09))
                        }
                }
                .buttonStyle(.twQuiet)
                .accessibilityLabel("这组计时归零")
            }
        }
        .padding(16)
        .twGlass()
    }

    // MARK: - 组间休息

    private var timerCard: some View {
        VStack(spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(restFrom.isEmpty ? "组间休息" : "\(restFrom) 之后的休息")
                        .font(.tw(14.5, .semibold))
                        .foregroundStyle(TWColor.ink2)
                    if !restNext.isEmpty {
                        Text(nextLineText)
                            .font(.tw(11.5, .regular))
                            .foregroundStyle(TWColor.ink3)
                    }
                    if !restNote.isEmpty {
                        HStack(spacing: 4) {
                            Image(systemName: "bolt.fill")
                                .font(.tw(8.5, .bold))
                            Text(restNote)
                                .font(.tw(10.5, .medium))
                        }
                        .foregroundStyle(TWColor.amber)
                    }
                }
                Spacer()
                GlassPill(text: running ? "计时中" : "已暂停", tint: running ? TWColor.mint : TWColor.ink3)
            }

            ZStack {
                ProgressRing(
                    value: 1 - progress,
                    lineWidth: 13,
                    colors: [TWColor.purple, TWColor.pink, TWColor.violet],
                    size: 176
                )
                .opacity(0.9)

                VStack(spacing: 2) {
                    Text(clock)
                        .font(.tw(48, .heavy))
                        .foregroundStyle(TWColor.ink)
                        .monospacedDigit()
                        .contentTransition(.numericText(countsDown: true))
                    Text("剩余")
                        .font(TWFont.caption.weight(.semibold))
                        .tracking(2)
                        .foregroundStyle(TWColor.ink3)
                }
            }

            HStack(spacing: 10) {
                Button {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    if remain == 0 {
                        remain = total
                        advanceAfterRestIfNeeded()
                    }
                    withAnimation(.snappy) { running.toggle() }
                    // 暂停就撤通知，继续就按剩余秒数重约一条
                    if running {
                        TWRestClock.shared.show(remain: remain, total: total, move: restFrom, next: restNext)
                        TWNotify.scheduleRest(after: remain, move: restFrom)
                        TWRestLive.start(seconds: remain, move: restFrom, next: restNext,
                                         setNo: store.sessionSets + 1,
                                         done: planDoneSets, total: planTotalSets,
                                         nextKg: progressKg(for: restNext))
                    } else {
                        TWRestClock.shared.stop()
                        TWNotify.cancelRest()
                        // 暂停休息不等于结束训练：锁屏切回「训练中 · 第 N 组」
                        TWRestLive.setProgress(store.sessionSets + 1, done: planDoneSets, total: planTotalSets, move: activeMove, kg: setWeight)
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: running ? "pause.fill" : "play.fill")
                            .font(TWFont.body.weight(.bold))
                        Text(running ? "暂停" : (remain == 0 ? (restNext.isEmpty ? "再来一组" : "开始下一组") : "继续"))
                            .font(.tw(15, .bold))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(LinearGradient(colors: [TWColor.purple, TWColor.violet],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing))
                    }
                }
                .buttonStyle(.twQuiet)

                Button {
                    UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                    TWNotify.cancelRest()
                    withAnimation(.snappy) {
                        running = false
                        remain = total
                    }
                    TWRestClock.shared.stop()
                    TWRestLive.setProgress(store.sessionSets + 1, done: planDoneSets, total: planTotalSets, move: activeMove, kg: setWeight)
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.tw(16, .bold))
                        .foregroundStyle(TWColor.ink2)
                        .frame(width: 48)
                        .padding(.vertical, 13)
                        .background {
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(TWColor.glass(0.55))
                        }
                }
                .buttonStyle(.twQuiet)
            }

            HStack(spacing: 7) {
                ForEach([60, 90, 120, 180], id: \.self) { s in
                    Button {
                        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                        TWNotify.cancelRest()
                        withAnimation(.snappy) {
                            total = s
                            remain = s
                            running = false
                        }
                        TWRestClock.shared.stop()
                        TWRestLive.setProgress(store.sessionSets + 1, done: planDoneSets, total: planTotalSets, move: activeMove, kg: setWeight)
                    } label: {
                        Text("\(s)s")
                            .font(.tw(13, total == s ? .bold : .medium))
                            .foregroundStyle(total == s ? TWColor.purple : TWColor.ink3)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background {
                                Capsule().fill(total == s ? TWColor.purple.opacity(0.14) : TWColor.glass(0.4))
                            }
                    }
                    .buttonStyle(.twQuiet)
                }
                Spacer(minLength: 0)
            }
        }
        .padding(18)
        .twGlass()
    }

    // MARK: - 最近 7 天

    private func dayKey(_ d: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: d)
    }

    private func dayBefore(_ n: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: -n, to: Date()) ?? Date()
    }

    private func hasTraining(_ d: Date) -> Bool {
        let key = dayKey(d)
        return store.sessions.contains { $0.date == key }
    }

    private var calendarCard: some View {
        let days: [Date] = (0..<7).map { dayBefore(6 - $0) }
        let count = days.filter { hasTraining($0) }.count
        let weekdayNames = ["日", "一", "二", "三", "四", "五", "六"]

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("最近 7 天")
                    .font(.tw(15.5, .bold))
                    .foregroundStyle(TWColor.ink)
                Spacer()
                GlassPill(text: "练了 \(count) 天", tint: count > 0 ? TWColor.mint : TWColor.ink3)
            }

            HStack(spacing: 6) {
                ForEach(0..<7, id: \.self) { i in
                    let d = days[i]
                    let done = hasTraining(d)
                    let wd = Calendar.current.component(.weekday, from: d) - 1
                    VStack(spacing: 5) {
                        Text(weekdayNames[max(0, min(wd, 6))])
                            .font(.tw(10.5, .medium))
                            .foregroundStyle(TWColor.ink3)
                        ZStack {
                            Circle()
                                .fill(done
                                      ? AnyShapeStyle(LinearGradient(colors: [TWColor.purple, TWColor.violet],
                                                                     startPoint: .top, endPoint: .bottom))
                                      : AnyShapeStyle(TWColor.glass(0.40)))
                                .frame(width: 32, height: 32)
                            if done {
                                Image(systemName: "checkmark")
                                    .font(.tw(13, .bold))
                                    .foregroundStyle(.white)
                            } else {
                                Circle()
                                    .fill(TWColor.ink3.opacity(0.35))
                                    .frame(width: 6, height: 6)
                            }
                        }
                        Text("\(Calendar.current.component(.day, from: d))")
                            .font(.tw(10, .semibold))
                            .foregroundStyle(TWColor.ink3)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(16)
        .twGlass()
    }

    // MARK: - 进阶规则

    private var historyCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("训练记录")
                    .font(.tw(15.5, .bold))
                    .foregroundStyle(TWColor.ink)
                Spacer()
                if !store.sessions.isEmpty {
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        showHistoryAll = true
                    } label: {
                        HStack(spacing: 2) {
                            Text("全部")
                            Image(systemName: "chevron.right")
                                .font(.tw(8, .bold))
                        }
                        .font(.tw(11.5, .bold))
                        .foregroundStyle(TWColor.purple)
                    }
                    .buttonStyle(.twQuiet)
                    .accessibilityIdentifier("trainingHistoryAllButton")
                }
                GlassPill(text: "\(store.sessions.count) 次", tint: TWColor.mint)
            }

            if store.sessions.isEmpty {
                Text("完成一次训练并点「结束」后，记录会出现在这里。")
                    .font(.tw(12.5))
                    .foregroundStyle(TWColor.ink3)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(Array(store.sessions.prefix(5).enumerated()), id: \.element.id) { pair in
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        detailSession = pair.element
                    } label: {
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(pair.element.day.isEmpty
                                     ? pair.element.plan
                                     : "\(pair.element.plan) · \(pair.element.day)")
                                    .font(.tw(13.5, .semibold))
                                    .foregroundStyle(TWColor.ink)
                                    .lineLimit(1)
                                Text("\(pair.element.sets) 组 · \(pair.element.minutes) 分钟 · \(pair.element.moves) 个动作")
                                    .font(.tw(11.5))
                                    .foregroundStyle(TWColor.ink3)
                            }
                            Spacer(minLength: 4)
                            Text(shortDate(pair.element.date))
                                .font(.tw(11.5, .semibold))
                                .foregroundStyle(TWColor.ink3)
                            Image(systemName: "chevron.right")
                                .font(.tw(10, .bold))
                                .foregroundStyle(TWColor.ink3.opacity(0.6))
                        }
                        .padding(.vertical, 7)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.twQuiet)

                    if pair.offset < min(store.sessions.count, 5) - 1 {
                        Rectangle()
                            .fill(TWColor.ink3.opacity(0.12))
                            .frame(height: 0.7)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .twGlass()
    }

    private func shortDate(_ raw: String) -> String {
        let p = raw.split(separator: "-")
        return p.count == 3 ? "\(p[1])/\(p[2])" : raw
    }

    // MARK: - 进阶规则

    private var progressionCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 7) {
                Image(systemName: "chart.line.uptrend.xyaxis")
                    .font(TWFont.body.weight(.semibold))
                    .foregroundStyle(TWColor.mint)
                Text("怎么加重量")
                    .font(.tw(15, .bold))
                    .foregroundStyle(TWColor.ink)
                Spacer()
                GlassPill(text: plan.cycle, tint: TWColor.mint)
            }
            Text(plan.progression)
                .font(.tw(13.5))
                .foregroundStyle(TWColor.ink2)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)

                let adjusted = store.weeklyAdjustmentCount(plan: plan.name)
                if adjusted > 0 {
                    HStack(spacing: 7) {
                        Image(systemName: "calendar.badge.checkmark")
                            .font(.tw(11, .bold))
                            .foregroundStyle(TWColor.mint)
                        Text("下周调整已应用 · \(adjusted) 个动作")
                            .font(.tw(10.5, .semibold))
                            .foregroundStyle(TWColor.ink2)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .accessibilityIdentifier("weeklyAdjustAppliedText")
                        Spacer(minLength: 4)
                        Button("撤销") {
                            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                            store.clearWeeklyAdjustments(plan: plan.name)
                        }
                        .font(.tw(10.5, .bold))
                        .foregroundStyle(TWColor.coral)
                        .buttonStyle(.twQuiet)
                        .accessibilityIdentifier("weeklyUndoButton")
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background {
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(TWColor.mint.opacity(0.09))
                    }
                }

                Button {
                    UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                    showWeeklyAdjust = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "calendar.badge.clock")
                            .font(.tw(11.5, .bold))
                        Text(adjusted > 0 ? "查看或重新调整下周计划" : "按近 6 周节奏调整下周计划")
                            .font(.tw(11.5, .bold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Spacer(minLength: 2)
                        Image(systemName: "chevron.right")
                            .font(.tw(9.5, .bold))
                            .accessibilityHidden(true)
                    }
                    .foregroundStyle(TWColor.purple)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 9)
                    .background {
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(TWColor.purple.opacity(0.10))
                    }
                }
                .buttonStyle(.twQuiet)
                .accessibilityIdentifier("openWeeklyAdjustButton")
                .accessibilityLabel(adjusted > 0 ? "查看或重新调整下周计划" : "按近 6 周节奏调整下周计划")
            }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .twGlass()
    }
}


private struct FlowPlanShareTarget: Identifiable {
    let id = UUID()
    let plan: PlanTemplate
    let code: String
}
