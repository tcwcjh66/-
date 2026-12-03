import SwiftUI
import UIKit
import Combine

struct RootView: View {
    @EnvironmentObject var store: TWStore
    @State private var tab: TWTab = .today
    @AppStorage("tw.onboarded.v3") private var onboarded = false
    /// 手指在拖 / 惯性未停，逐帧动画据此暂停
    @State private var isScrolling = false
    @State private var scrollWork: DispatchWorkItem?
    @Environment(\.scenePhase) private var scenePhase
    /// 应用锁：开启后切后台就上锁，回来先过 Face ID
    @State private var locked = false
    @State private var unlocking = false

    var body: some View {
        Group {
            if onboarded {
                content
            } else {
                OnboardingView {
                    withAnimation(.easeInOut(duration: 0.35)) { onboarded = true }
                }
            }
        }
        // 组件格子、长按图标、系统深链都从这里进来
        .onReceive(NotificationCenter.default.publisher(for: .twShortcut)) { note in
            go(to: (note.object as? String) ?? "")
        }
        .overlay {
            if store.lockEnabled && locked { lockScreen }
        }
        .animation(.easeInOut(duration: 0.22), value: locked)
        .onChange(of: scenePhase) { _, phase in
            if phase == .background, store.lockEnabled { locked = true }
        }
        .onAppear {
            if store.lockEnabled { locked = true; askUnlock() }
        }
    }

    /// 隐私锁：只挡界面，不动数据
    private var lockScreen: some View {
        ZStack {
            AuroraBG().ignoresSafeArea()
            VStack(spacing: 16) {
                Image(systemName: "lock.fill")
                    .font(.tw(30, .bold))
                    .foregroundStyle(TWColor.purple)
                    .frame(width: 76, height: 76)
                    .background { Circle().fill(TWColor.purple.opacity(0.12)) }
                Text("Persist 已锁")
                    .font(.tw(20, .heavy))
                    .foregroundStyle(TWColor.ink)
                Text(store.lockEnabled ? "训练、饮食、身体数据都在这儿，先验证一下" : "")
                    .font(.tw(12.5))
                    .foregroundStyle(TWColor.ink3)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 30)
                Button {
                    askUnlock()
                } label: {
                    Text(unlocking ? "验证中…" : "用 Face ID 解锁")
                        .font(.tw(15, .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 26)
                        .padding(.vertical, 13)
                        .background {
                            Capsule().fill(LinearGradient(colors: [TWColor.purple, TWColor.violet],
                                                          startPoint: .leading, endPoint: .trailing))
                        }
                }
                .buttonStyle(.twQuiet)
                .disabled(unlocking)
            }
        }
        .transition(.opacity)
        .zIndex(10)
    }

    private func askUnlock() {
        guard !unlocking else { return }
        unlocking = true
        TWLock.unlock { ok in
            unlocking = false
            if ok { locked = false }
        }
    }

    /// 一处收口：深链、快捷动作、Spotlight 都走这里，省得每个入口各写一遍。
    /// 解析全在 TWDeepLink 里，是纯函数，所以能被单元测试盖住——
    /// 以前这段逻辑长在视图里，谁都测不到，改一行就得靠手点。
    private func go(to key: String) {
        guard let r = TWDeepLink.route(forShortcut: key) else { return }
        apply(r)
    }

    /// 执行层：路由只回答「去哪、干什么」，动静都在这里出
    private func apply(_ r: TWRoute) {
        switch r.tab {
        case .today: withAnimation(TWMotion.standard) { tab = .today }
        case .flow:  withAnimation(TWMotion.standard) { tab = .flow }
        case .diet:  withAnimation(TWMotion.standard) { tab = .diet }
        case .bio:   withAnimation(TWMotion.standard) { tab = .bio }
        }

        if r.addWater { store.addWater(1) }
        if let name = r.planName,
           let i = store.allPlans.firstIndex(where: { $0.name == name }) {
            store.setPlan(i)
        }

        // 页面自己的 sheet 只能等它先出现，所以统一错开一拍再发
        var cmds: [String] = []
        if r.trainStart { cmds.append("train:start") }
        if r.trainNext { cmds.append("train:next") }
        if r.logSet { cmds.append("train:log") }
        if let m = r.move { cmds.append("train:move:\(m)") }
        if r.photo { cmds.append("diet:photo") }
        if r.searchFood { cmds.append("diet:search") }
        if r.scanFood { cmds.append("diet:scan") }
        if r.weight { cmds.append("bio:weight") }
        if r.sleep { cmds.append("bio:sleep") }
        if r.weekly { cmds.append("bio:weekly") }
        if r.settings { cmds.append("app:settings") }
        if r.search { cmds.append("app:search") }
        guard !cmds.isEmpty else { return }

        TWHaptic.tap(.soft)
        for (i, c) in cmds.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35 + Double(i) * 0.05) {
                NotificationCenter.default.post(name: .twDeepLink, object: c)
            }
        }
    }

    private var content: some View {
        ZStack(alignment: .bottom) {
            AuroraBG()
                .ignoresSafeArea()

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    switch tab {
                    case .today: TodayPage(onOpenFlow: {
                        withAnimation(.snappy(duration: 0.26)) { tab = .flow }
                    })
                    case .bio:   BioPage()
                    case .lib:   LibPage()
                    case .flow:  FlowPage()
                    case .diet:  DietPage()
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 58)
                .padding(.bottom, 118)
            }
            .scrollBounceBehavior(.basedOnSize)
            .simultaneousGesture(
                DragGesture(minimumDistance: 8)
                    .onChanged { _ in markScrolling() }
            )

            GlassTabBar(selected: $tab)
                .padding(.horizontal, 18)
                .padding(.bottom, 6)

            if let u = store.undo {
                undoBar(u)
            }
        }
        .environment(\.twScrollPause, isScrolling)
        .ignoresSafeArea(edges: .bottom)
        .onReceive(NotificationCenter.default.publisher(for: .twDeepLink)) { note in
            guard let cmd = note.object as? String else { return }
            withAnimation(.snappy(duration: 0.24)) {
                if cmd.hasPrefix("train") { tab = .flow }
                else if cmd.hasPrefix("diet") { tab = .diet }
                else if cmd.hasPrefix("bio") { tab = .bio }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .twSpotlight)) { note in
            guard let id = note.object as? String else { return }
            if id.hasPrefix("plan:") {
                let name = String(id.dropFirst("plan:".count))
                if let i = store.allPlans.firstIndex(where: { $0.name == name }) {
                    store.setPlan(i)
                }
            }
            if id.hasPrefix("move:") {
                // 搜到动作就把它设成这次训练的动作，而不是只把训练页翻出来
                store.pendingMovePick = String(id.dropFirst("move:".count))
            }
            withAnimation(TWMotion.standard) {
                tab = id.hasPrefix("food:") ? .diet : .flow
            }
        }
        .onOpenURL { url in
            guard let event = TWDeepLink.parse(url) else { return }
            switch event {
            case .navigate(let r): apply(r)
            case .health(let h):   applyHealth(h)
            }
        }
    }

    /// 拖动时暂停逐帧动画，手停下 0.45 秒后恢复（覆盖惯性减速阶段）
    private func markScrolling() {
        if !isScrolling { isScrolling = true }
        scrollWork?.cancel()
        let w = DispatchWorkItem { isScrolling = false }
        scrollWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45, execute: w)
    }

    /// 快捷指令回传（心率、睡眠…）在 TWDeepLink 里已经解析成结构体并做完合法性检查，
    /// 这里只负责落盘。一个数字都没给的链接不会把人拽到「身体」页。
    private func applyHealth(_ h: TWHealthPayload) {
        if let v = h.hr {
            store.hr = v
            store.measuredHR = v
            store.measuredAt = Date()
            store.hrSource = "快捷指令"
        }
        if let v = h.hrv {
            store.hrv = v
            store.measuredHRV = v
        }
        if let v = h.spo2 {
            store.watchSpO2 = v
            store.watchSpO2At = Date()
        }
        if let v = h.restingHR { store.restingHR = v }
        if let v = h.steps { store.watchSteps = v }
        if let v = h.distance { store.pedometerDistance = v }
        if let v = h.kcal { store.moveKcal = v }
        if let v = h.exercise { store.exerciseMin = v }
        if let v = h.stand { store.standHours = v }
        if let v = h.sleepMin { store.watchSleepMin = v }
        if let v = h.deepMin { store.watchDeepMin = v }
        if let v = h.mindfulMin {
            store.mindfulMin = v
            store.mindfulAt = Date()
            // 正念练过通常意味着人缓下来了，心率变异性那页读的就是这个
            store.mood = "calm"
        }

        store.watchSyncAt = Date()
        store.watchSyncCount += 1
        store.persist()

        TWHaptic.success()
        withAnimation(TWMotion.standard) { tab = .bio }
    }
}

extension RootView {
    /// 删除后的 6 秒反悔条，浮在底栏上方
    fileprivate func undoBar(_ u: TWUndoAction) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "trash")
                .font(.tw(12, .bold))
                .foregroundStyle(.white.opacity(0.8))
            Text(u.text)
                .font(.tw(12.5, .medium))
                .foregroundStyle(.white)
                .lineLimit(1)
            Spacer(minLength: 0)
            Button {
                store.runUndo()
            } label: {
                Text("撤销")
                    .font(.tw(12.5, .heavy))
                    .foregroundStyle(TWColor.mint)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 5)
                    .background { Capsule().fill(.white.opacity(0.16)) }
            }
            .buttonStyle(.twQuiet)
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 10)
        .background { Capsule().fill(.black.opacity(0.68)) }
        .padding(.horizontal, 20)
        .padding(.bottom, 88)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}

struct GlassTabBar: View {
    @Binding var selected: TWTab
    /// 选中胶囊在 tab 之间滑动，而不是每格各画一个
    @Namespace private var pill

    var body: some View {
        if #available(iOS 26.0, *) {
            bar.glassEffect(.regular, in: .rect(cornerRadius: 29))
        } else {
            bar.twGlass(radius: 29, tintAmount: 0.04)
        }
    }

    private var bar: some View {
        HStack(spacing: 0) {
            ForEach(TWTab.allCases) { t in
                Button {
                    TWHaptic.tap(.light)
                    withAnimation(.snappy(duration: 0.26, extraBounce: 0.08)) {
                        selected = t
                    }
                } label: {
                    VStack(spacing: 3) {
                        Text(t.emoji)
                            .font(.tw(23))
                            .frame(height: 25)
                            .scaleEffect(t == selected ? 1.08 : 1.0)
                            .animation(TWMotion.panel, value: selected)
                        Text(t.title)
                            .font(.tw(12.5, .semibold))
                    }
                    .foregroundStyle(t == selected ? TWColor.ink : TWColor.ink3)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 48)
                    .padding(.vertical, 8)
                    .background {
                        if t == selected {
                            Capsule(style: .continuous)
                                .fill(TWColor.glass(0.82))
                                .shadow(color: TWColor.cardShadow, radius: 4, y: 2)
                                .matchedGeometryEffect(id: "tabPill", in: pill)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.twQuiet)
            }
        }
        .padding(5)
        .contentShape(Rectangle())
    }
}
