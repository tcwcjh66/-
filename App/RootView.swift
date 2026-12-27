import SwiftUI
import UIKit
import Combine

struct RootView: View {
    @EnvironmentObject var store: TWStore
    @StateObject private var restClock = TWRestClock.shared
    @StateObject private var theme = TWThemeManager.shared
    @State private var tab: TWTab = .today
    @AppStorage("tw.onboarded.v3") private var onboarded = false
    /// 训练进行中保持屏幕常亮，默认开；设置里可关
    @AppStorage("tw.keepAwakeWorkout.v1") private var keepAwakeWorkout = true
    /// 手指在拖 / 惯性未停，逐帧动画据此暂停
    @State private var isScrolling = false
    @State private var scrollWork: DispatchWorkItem?
    @Environment(\.scenePhase) private var scenePhase
    /// 应用锁：开启后切后台就上锁，回来先过 Face ID
    @State private var locked = false
    @State private var unlocking = false
    /// 换主题时暂存纵向位置；content 重建后由 TWScrollKeeper 恢复
    @State private var restoreY: CGFloat?
    /// 模拟器视觉验收用：`-twSkipOnboarding` 直接进主界面，不污染用户默认值
    private var skipsOnboarding: Bool {
        ProcessInfo.processInfo.arguments.contains("-twSkipOnboarding")
    }

    var body: some View {
        Group {
            if onboarded || skipsOnboarding {
                content.id(theme.current.id)
            } else {
                OnboardingView {
                    withAnimation(.easeInOut(duration: 0.35)) { onboarded = true }
                }
            }
        }
        // 夜琉璃是「暗夜紫黑」主题，不能因为系统是浅色就退成浅紫。
        // 只强制这一套；其余八套仍跟随系统深浅。
        .preferredColorScheme(theme.current.id == "nightglass" ? .dark : nil)
        // 组件格子、长按图标、系统深链都从这里进来
        .onReceive(NotificationCenter.default.publisher(for: .twShortcut)) { note in
            go(to: (note.object as? String) ?? "")
        }
        .onReceive(NotificationCenter.default.publisher(for: .twRestFinished)) { _ in
            TWNotify.playRestAlert()
            TWRestLive.endAll()
        }
        .overlay {
            if store.lockEnabled && locked { lockScreen }
        }
        .animation(.easeInOut(duration: 0.22), value: locked)
        .onChange(of: scenePhase) { _, phase in
            // 系统挂起 Timer 后，回前台按真实时间一次补齐，避免休息条停在旧秒数
            restClock.scenePhase(active: phase == .active)
            if phase == .active {
                TWDayLive.start(store: store)
                consumeControlRoute()
            }
            if phase == .background, store.lockEnabled { locked = true }
            refreshIdleTimer()
        }
        .onChange(of: store.sessionStart) { _, _ in
            refreshIdleTimer()
        }
        .onChange(of: keepAwakeWorkout) { _, _ in
            refreshIdleTimer()
        }
        .onChange(of: locked) { _, _ in
            refreshIdleTimer()
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("tw.control.route"))) { note in
            if let route = note.object as? String, !route.isEmpty {
                UserDefaults.standard.set(route, forKey: "tw.control.pendingRoute.v1")
            }
            consumeControlRoute()
        }
        .onChange(of: theme.current.id) { _, _ in
            restoreY = theme.consumePendingRestore()
        }
        .onAppear {
            if store.lockEnabled { locked = true; askUnlock() }
            applyLaunchDestination()
            consumeControlRoute()
            TWDayLive.start(store: store)
            refreshIdleTimer()
        }
    }

    /// 训练时屏幕常亮：只在本 App 前台、未锁屏且训练进行中生效；结束训练/回后台立即恢复系统自动锁屏。
    private func refreshIdleTimer() {
        let on = keepAwakeWorkout && store.sessionStart != nil
            && scenePhase == .active && !locked && !unlocking
        if UIApplication.shared.isIdleTimerDisabled != on {
            UIApplication.shared.isIdleTimerDisabled = on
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

    /// 控制中心「记水 / 开练」：意图写入待执行路由，回前台后按 twfit:// 深链处理。
    private func consumeControlRoute() {
        let key = "tw.control.pendingRoute.v1"
        guard let route = UserDefaults.standard.string(forKey: key), !route.isEmpty else { return }
        UserDefaults.standard.removeObject(forKey: key)
        if let url = URL(string: "twfit://" + route) {
            _ = handleIncoming(url)
        }
    }

    /// 模拟器截图专用：用启动参数直接落到指定页，绕开自定义 URL 的系统确认框。
    /// 正常用户不会带这些参数，行为不变。
    private func applyLaunchDestination() {
        let args = ProcessInfo.processInfo.arguments
        // 模拟器验收：-twTheme ocean 直接以指定主题启动，正常用户不带这个参数。
        if let i = args.firstIndex(of: "-twTheme"), args.count > i + 1 {
            TWThemeManager.shared.apply(args[i + 1])
        }
        let destination: String?
        if let i = args.firstIndex(of: "-twMoveCode"), args.count > i + 1,
           let move = MoveRepository.all.first(where: { $0.code == args[i + 1] }) {
            destination = "lib:move:\(move.name)"
        } else if let i = args.firstIndex(of: "-twMove"), args.count > i + 1 {
            destination = "lib:move:\(args[i + 1])"
        } else if let i = args.firstIndex(of: "-twTab"), args.count > i + 1 {
            destination = args[i + 1]
        } else if args.contains("-twVideoFilter") {
            destination = "lib:video"
        } else {
            destination = nil
        }
        guard let destination else { return }
        // 深链直达的页面先同步切过去，避免首页先加载一遍重卡片再跳页；
        // 截图和用户点通知都走这里，少一次无谓的首屏渲染。
        if destination == "lib" || destination.hasPrefix("lib:") {
            tab = .lib
        } else if destination == "train" {
            tab = .flow
        } else if destination == "meal" {
            tab = .diet
        } else if destination == "weight" {
            tab = .bio
        } else if destination == "memory" || destination == "record" {
            tab = .memory
        }
        // 等首帧落稳再切页，避免在 onAppear 里改 tab 触发黑屏/布局竞态
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            go(to: destination)
        }
    }

    /// 一处收口：深链、快捷动作都走这里，省得每个入口各写一遍
    private func go(to key: String) {
        switch key {
        case "today":
            withAnimation(TWMotion.standard) { tab = .today }
        case "memory", "record":
            withAnimation(.snappy(duration: 0.26)) { tab = .memory }
        case "water":
            store.addWater(1)
            withAnimation(TWMotion.standard) { tab = .diet }
        case "meal":
            withAnimation(.snappy(duration: 0.26)) { tab = .diet }
        case "train":
            withAnimation(.snappy(duration: 0.26)) { tab = .flow }
        case "weight":
            withAnimation(.snappy(duration: 0.26)) { tab = .bio }
        case "weekly", "bio:weekly":
            withAnimation(.snappy(duration: 0.26)) { tab = .bio }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                NotificationCenter.default.post(name: .twDeepLink, object: "bio:weekly")
            }
        case "tw.shortcut.water":
            store.addWater(1)
            withAnimation(.snappy(duration: 0.26)) { tab = .diet }
        case "tw.shortcut.train":
            withAnimation(.snappy(duration: 0.26)) { tab = .flow }
        case "tw.shortcut.weight":
            withAnimation(.snappy(duration: 0.26)) { tab = .bio }
        case "tw.shortcut.photo":
            withAnimation(.snappy(duration: 0.26)) { tab = .diet }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                NotificationCenter.default.post(name: .twDeepLink, object: "diet:photo")
            }
        case "tw.shortcut.set":
            withAnimation(.snappy(duration: 0.26)) { tab = .flow }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                NotificationCenter.default.post(name: .twDeepLink, object: "train:log")
            }
        case "lib":
            withAnimation(.snappy(duration: 0.26)) { tab = .lib }
        case "lib:video":
            withAnimation(.snappy(duration: 0.26)) { tab = .lib }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                NotificationCenter.default.post(name: .twDeepLink, object: "lib:video")
            }
        default:
            if key.hasPrefix("lib:move:") {
                let name = String(key.dropFirst("lib:move:".count))
                withAnimation(.snappy(duration: 0.26)) { tab = .lib }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    NotificationCenter.default.post(name: .twDeepLink, object: "lib:move:\(name)")
                }
                return
            }
            // 未知 host（比如快捷指令回传）不抢导航，留在当前页
            break
        }
    }

    /// 底部标签栏下面垫一层渐隐的磨砂 + 底色，避免页面文字从玻璃里透出来
    private var bottomScrim: some View {
        ZStack {
            Rectangle()
                .fill(.bar)
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0.0),
                    .init(color: Color(UIColor.systemBackground).opacity(0.10), location: 0.55),
                    .init(color: Color(UIColor.systemBackground).opacity(0.50), location: 1.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .mask {
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0.0),
                    .init(color: .black.opacity(0.55), location: 0.45),
                    .init(color: .black, location: 1.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .frame(maxWidth: .infinity)
        .frame(height: 148)
        .allowsHitTesting(false)
    }

    /// 组间休息时浮在标签栏上方的迷你计时条，滚多远都能看见
    private var compactRestBar: some View {
        HStack(spacing: 10) {
            Button {
                if tab == .flow {
                    NotificationCenter.default.post(name: .twRestScroll, object: nil)
                } else {
                    withAnimation(.snappy(duration: 0.26)) { tab = .flow }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                        NotificationCenter.default.post(name: .twRestScroll, object: nil)
                    }
                }
            } label: {
                HStack(spacing: 9) {
                    Image(systemName: "timer")
                        .font(.tw(13, .bold))
                        .foregroundStyle(TWColor.purple)
                    Text("组间休息")
                        .font(TWFont.micro.weight(.semibold))
                        .foregroundStyle(TWColor.ink3)
                    Text(restClock.clock)
                        .font(.tw(15, .heavy, .rounded))
                        .foregroundStyle(TWColor.ink)
                        .monospacedDigit()
                        .contentTransition(.numericText(countsDown: true))
                    if !restClock.next.isEmpty {
                        Text("下一个 \(restClock.next)")
                            .font(.tw(10.5, .medium))
                            .foregroundStyle(TWColor.ink3)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.twQuiet)

            Button {
                UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                if tab == .flow {
                    NotificationCenter.default.post(name: .twRestSkip, object: nil)
                } else {
                    restClock.stop()
                    TWNotify.cancelRest()
                    TWRestLive.endAll()
                }
            } label: {
                Text("跳过")
                    .font(TWFont.micro.weight(.bold))
                    .foregroundStyle(TWColor.purple)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 7)
                    .background { Capsule().fill(TWColor.purple.opacity(0.12)) }
            }
            .buttonStyle(.twQuiet)
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 8)
        .background {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(.regularMaterial)
        }
        .twGlass(radius: 18, tintAmount: 0.04)
    }

    private var duoWide: Bool {
        UIScreen.main.bounds.width >= 500
    }

    private var content: some View {
        ZStack(alignment: .bottom) {
            AuroraBG()
                .ignoresSafeArea()

            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 0) {
                        switch tab {
                        case .today: TodayPage(onOpenFlow: {
                            withAnimation(.snappy(duration: 0.26)) { tab = .flow }
                        }, onOpenMove: { name in
                            withAnimation(.snappy(duration: 0.26)) { tab = .lib }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                                NotificationCenter.default.post(name: .twDeepLink, object: "lib:move:\(name)")
                            }
                        })
                        case .memory: MemoryPage()
                        case .bio:   BioPage()
                        case .lib:   LibPage()
                        case .flow:  FlowPage()
                        case .diet:  DietPage()
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 34)
                    .padding(.bottom, 116)
                    .background {
                        TWScrollKeeper(restoreY: restoreY, restoreKey: theme.current.id) { y in
                            theme.scrollOffset = y
                        }
                        .frame(width: 1, height: 1)
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
                .onAppear {
                    // 3.114 截图验收：带 -twScrollToBioLifestyle 时把身体×训练联动卡滚到顶部。
                    if ProcessInfo.processInfo.arguments.contains("-twScrollToBioLifestyle") {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
                            withAnimation(.snappy(duration: 0.3)) {
                                proxy.scrollTo("bioLifestyleAnchor", anchor: .top)
                            }
                        }
                    }
                }
                .simultaneousGesture(
                    DragGesture(minimumDistance: 8)
                        .onChanged { _ in markScrolling() }
                )
                .onReceive(NotificationCenter.default.publisher(for: .twRestScroll)) { _ in
                    withAnimation(.snappy(duration: 0.3)) {
                        proxy.scrollTo("flowRestTimer", anchor: .center)
                    }
                }
            }

            if duoWide && (tab == .lib || tab == .today || tab == .flow) {
                Group {
                    if tab == .flow {
                        DuoFlowPage()
                            .padding(.top, 34)
                    } else if tab == .today {
                        DuoHomePage(onOpenFlow: {
                            withAnimation(.snappy(duration: 0.26)) { tab = .flow }
                        }, onOpenMove: { name in
                            withAnimation(.snappy(duration: 0.26)) { tab = .lib }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                                NotificationCenter.default.post(name: .twDeepLink, object: "lib:move:\(name)")
                            }
                        })
                    } else {
                        DuoLibraryPage()
                            .padding(.top, 34)
                    }
                }
                .padding(.bottom, 116)
                .background(AuroraBG())
                .transition(.opacity)
                .zIndex(2)
            }

            bottomScrim
                .ignoresSafeArea(edges: .bottom)

            VStack(spacing: 8) {
                if restClock.active {
                    compactRestBar
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                GlassTabBar(selected: $tab)
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 6)
            .animation(.snappy(duration: 0.25), value: restClock.active)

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
                else if cmd.hasPrefix("lib") { tab = .lib }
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
            // 先让快捷指令回传（心率、睡眠）吃掉自己的参数；
            // 它没认领的才交给页面路由，否则同一个 URL 会被处理两遍
            if !handleIncoming(url) { go(to: url.host ?? "") }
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

    /// 快捷指令回传入口：twfit://hr?bpm=72&hrv=45
    /// 返回 true 表示这个 URL 已经被认领，外层不用再走一遍 tab 路由
    @discardableResult
    private func handleIncoming(_ url: URL) -> Bool {
        guard url.scheme == "twfit" else { return false }
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        var dict: [String: String] = [:]
        for item in items {
            if let v = item.value, !v.isEmpty { dict[item.name.lowercased()] = v }
        }

        // 统一深链：twfit://train?start=1 / diet?photo=1 / bio?weight=1 / plan?name=...
        func post(_ s: String) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                NotificationCenter.default.post(name: .twDeepLink, object: s)
            }
        }
        let host = url.host ?? (url.path.hasPrefix("/") ? String(url.path.dropFirst()) : url.path)

        if host == "today" {
            withAnimation(TWMotion.standard) { tab = .today }
            return true
        }
        if host == "lib" {
            withAnimation(TWMotion.standard) { tab = .lib }
            if let move = dict["move"], !move.isEmpty {
                post("lib:move:\(move)")
            }
            if dict["video"] == "1" { post("lib:video") }
            return true
        }
        if host == "water" {
            // 小组件「+1 杯」带 ?add=1；息屏岛带 ?ml=300，按毫升精确记
            if let ml = Int(dict["ml"] ?? ""), ml != 0 {
                store.addWaterML(ml)
            } else if dict["add"] != "0" {
                store.addWater(1)
            }
            withAnimation(TWMotion.standard) { tab = .diet }
            return true
        }
        if host == "train" || dict["open"] == "train" {
            TWHaptic.tap(.soft)
            withAnimation(TWMotion.standard) { tab = .flow }
            if dict["start"] == "1" { post("train:start") }
            if let m = dict["move"], !m.isEmpty { post("train:move:\(m)") }
            if dict["next"] == "1" { post("train:next") }
            return true
        }
        if host == "diet" || host == "meal" || dict["open"] == "diet" {
            TWHaptic.tap(.light)
            withAnimation(TWMotion.standard) { tab = .diet }
            // 小组件的「拍餐」格子用的是 twfit://meal，进来就该直接开相机
            if dict["photo"] == "1" || host == "meal" { post("diet:photo") }
            return true
        }
        if host == "bio" || host == "weight" || dict["open"] == "bio" {
            TWHaptic.tap(.light)
            withAnimation(TWMotion.standard) { tab = .bio }
            if dict["weight"] == "1" || host == "weight" { post("bio:weight") }
            return true
        }
        if host == "plan" {
            if let name = dict["name"],
               let i = store.allPlans.firstIndex(where: { $0.name == name }) {
                store.setPlan(i)
            }
            withAnimation(TWMotion.standard) { tab = .flow }
            return true
        }

        func val(_ keys: String...) -> Double? {
            for k in keys {
                if let s = dict[k], let d = Double(s) { return d }
            }
            return nil
        }

        var changed = false

        if let bpm = val("hr", "bpm"), bpm >= 25, bpm <= 230 {
            store.hr = Int(bpm)
            store.measuredHR = Int(bpm)
            store.measuredAt = Date()
            store.hrSource = "快捷指令"
            changed = true
        }
        if let hrv = val("hrv"), hrv >= 0, hrv <= 400 {
            store.hrv = Int(hrv)
            store.measuredHRV = Int(hrv)
            changed = true
        }
        if var o = val("spo2", "oxygen", "o2") {
            // 健康里的血氧是 0.98 这种小数，快捷指令有时直接给 0.98、有时给 98
            if o <= 1.5 { o = o * 100 }
            if o >= 60, o <= 100 {
                store.watchSpO2 = Int(o.rounded())
                store.watchSpO2At = Date()
                changed = true
            }
        }
        if let rhr = val("rhr", "restinghr"), rhr >= 25, rhr <= 200 {
            store.restingHR = Int(rhr)
            changed = true
        }
        if let s = val("steps"), s >= 0 {
            store.watchSteps = Int(s)
            changed = true
        }
        if let d = val("dist", "distance"), d >= 0 {
            store.pedometerDistance = d
            changed = true
        }
        if let k = val("kcal", "energy"), k >= 0 {
            store.moveKcal = k
            changed = true
        }
        if let e = val("exercise", "exerciseMin"), e >= 0 {
            store.exerciseMin = e
            changed = true
        }
        if let st = val("stand"), st >= 0 {
            store.standHours = st
            changed = true
        }
        if let sl = val("sleep"), sl > 0 {
            store.watchSleepMin = Int(sl)
            changed = true
        }
        if let dp = val("deep"), dp > 0 {
            store.watchDeepMin = Int(dp)
            changed = true
        }
        if let md = val("mind", "mindful"), md > 0 {
            store.mindfulMin = Int(md)
            store.mindfulAt = Date()
            store.mood = "calm"
            changed = true
        }

        if changed {
            store.watchSyncAt = Date()
            store.watchSyncCount += 1
            store.persist()
        }

        // 一个参数都没认出来（例如小组件的 twfit://today 旧链接）：留在原地，
        // 既不要震动，也不要把人拽到「身体」页
        guard changed else { return false }
        TWHaptic.success()
        withAnimation(TWMotion.standard) { tab = .bio }
        return true
    }
}

extension RootView {
    /// 删除后的 6 秒反悔条，浮在底栏上方
    fileprivate func undoBar(_ u: TWUndoAction) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "trash")
                .font(TWFont.caption.weight(.bold))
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
        .padding(.bottom, restClock.active ? 170 : 116)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}

struct GlassTabBar: View {
    @Binding var selected: TWTab

    var body: some View {
        bar
            // 所有主题共用岩团的白底黑线 tab：不再出现彩色漂浮胶囊。
            // 颜色差异交给全局背景与内容卡片，tab 本身结构完全一致。
            .twGlass(radius: 29, tintAmount: 0)
    }

    private var bar: some View {
        HStack(spacing: 0) {
            ForEach(TWTab.barCases) { t in
                Button {
                    TWHaptic.tap(.light)
                    withAnimation(.snappy(duration: 0.26, extraBounce: 0.08)) {
                        selected = t
                    }
                } label: {
                    VStack(spacing: 2) {
                        Image(systemName: t.symbol)
                            .font(.tw(18, .semibold))
                            .symbolVariant(t == selected ? .fill : .none)
                            .frame(height: 22)
                            .scaleEffect(t == selected ? 1.06 : 1.0)
                            .animation(TWMotion.panel, value: selected)
                        Text(t.title)
                            .font(.tw(10, .semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .foregroundStyle(t == selected ? TWColor.ink : TWColor.ink3)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 42)
                    .padding(.vertical, 5)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.twQuiet)
            }
        }
        .padding(5)
        .contentShape(Rectangle())
    }
}
