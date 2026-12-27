import SwiftUI
import Combine
import CoreMotion
import WatchKit

@main
struct TianCaiWeiWatchApp: App {
    var body: some Scene {
        WindowGroup {
            WatchHome()
        }
    }
}

struct WatchHome: View {
    @StateObject private var link = WatchLink.shared
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.isLuminanceReduced) private var luminanceReduced
    @State private var now = Date()
    @State private var steps = 0
    @State private var showMemory = false
    @State private var crownKg: Double = 20

    private let pedometer = CMPedometer()
    private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var clock: String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: now)
    }

    var body: some View {
        ZStack {
            WatchFaceLiveBackground(style: link.faceStyle)
                .ignoresSafeArea()

            ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 5) {
                Text(clock)
                    .font(.system(size: 30, weight: .heavy))
                    .foregroundStyle(.white)
                    .monospacedDigit()
                    .opacity(luminanceReduced ? 0 : 1)

                HStack(spacing: 6) {
                    tile(value: link.hr > 0 ? "\(link.hr)" : "--",
                         unit: "心率",
                         tint: Color(red: 1.0, green: 0.42, blue: 0.52))
                    tile(value: "\(steps)",
                         unit: "步数",
                         tint: Color(red: 0.35, green: 0.62, blue: 1.0))
                }
                .padding(.horizontal, 6)

                HStack(spacing: 6) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(link.day.isEmpty ? "今天还没排" : link.day)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.75))
                            .lineLimit(1)
                        Text(link.active ? "已 \(link.sets) 组" : "未开练")
                            .font(.system(size: 12, weight: .heavy))
                            .foregroundStyle(link.active ? Color(red: 1.0, green: 0.55, blue: 0.35) : .white.opacity(0.5))
                    }
                    Spacer(minLength: 0)
                    Button {
                        link.sendAddSet()
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 14, weight: .heavy))
                            .frame(width: 34, height: 28)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color(red: 1.0, green: 0.42, blue: 0.36))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.white.opacity(0.08))
                }
                .padding(.horizontal, 6)

                // 3.112：腕上恢复卡 —— 手机 60 秒测的 HRV + 最近心情打卡
                recoveryCard

                // 3.114：腕上训练看板 —— 本周进度 / 本月摘要 / 最近训练 / 最佳 PR
                watchDashboardCard

                if link.active {
                    phoneTrainingCard
                }

                if link.waterTarget > 0 {
                    waterCard
                }

                memoryCard

                localTrainingCard

                if !link.picks.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 4) {
                            ForEach(link.picks.prefix(3), id: \.self) { name in
                                Button {
                                    link.sendOpenMove(name)
                                } label: {
                                    Text(name)
                                        .font(.system(size: 8.5, weight: .bold))
                                        .foregroundStyle(.white.opacity(0.9))
                                        .lineLimit(1)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 3)
                                        .background {
                                            Capsule().fill(Color.white.opacity(0.12))
                                        }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 6)
                    }
                    .frame(height: 22)
                }

                HStack(spacing: 4) {
                    Circle()
                        .fill(link.reachable ? Color(red: 0.20, green: 0.83, blue: 0.60) : Color.white.opacity(0.3))
                        .frame(width: 5, height: 5)
                    Text(link.reachable ? "手机已连" : (link.activated ? "等手机" : "未激活"))
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.55))
                }
                .padding(.top, 2)
            }
            .padding(.vertical, 2)
            }
        }
        .onReceive(tick) { now = $0 }
        .overlay(alignment: .top) {
            if luminanceReduced { aodIsland }
        }
        .onAppear {
            loadSteps()
            autoStartMemory()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { autoStartMemory() }
        }
        .sheet(isPresented: $showMemory) {
            WatchMemoryView()
        }
    }

    /// 3.112：暗夜紫琉璃 1Hz 息屏岛，抬腕常亮时也能一眼看时间/心率/组数。
    private var aodIsland: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            HStack(spacing: 6) {
                Circle()
                    .fill(link.faceStyle.accent2)
                    .frame(width: 5, height: 5)
                Text(timeText(ctx.date))
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                if link.hr > 0 {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(Color(red: 1.0, green: 0.42, blue: 0.52))
                    Text("\(link.hr)")
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                }
                Spacer(minLength: 0)
                Text(link.active ? "\(link.sets) 组" : "待机")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(link.active ? Color(red: 1.0, green: 0.62, blue: 0.36) : .white.opacity(0.55))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color(red: 0.030, green: 0.022, blue: 0.085).opacity(0.97))
                    .overlay {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(link.faceStyle.accent2.opacity(0.42), lineWidth: 0.7)
                    }
            }
            .padding(.horizontal, 6)
            .padding(.top, 2)
            .accessibilityIdentifier("watchAODIsland")
        }
    }

    private func timeText(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: date)
    }

    /// 3.112：腕上恢复卡。HRV 来自手机实测，心情来自首页最近一次打卡。
    @ViewBuilder
    private var recoveryCard: some View {
        if link.hrv > 0 || !link.mood.isEmpty {
            let m = moodInfo(link.mood)
            HStack(spacing: 6) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("恢复")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(.white.opacity(0.58))
                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                        Text(link.hrv > 0 ? "\(link.hrv)" : "--")
                            .font(.system(size: 15, weight: .heavy, design: .rounded))
                            .foregroundStyle(Color(red: 0.40, green: 0.95, blue: 0.90))
                            .monospacedDigit()
                        Text("ms")
                            .font(.system(size: 8, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.5))
                    }
                }
                Rectangle()
                    .fill(Color.white.opacity(0.12))
                    .frame(width: 0.8, height: 28)
                VStack(alignment: .leading, spacing: 1) {
                    Text("心情")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(.white.opacity(0.58))
                    Text("\(m.emoji) \(m.name)")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                Spacer(minLength: 0)
                Text("HRV")
                    .font(.system(size: 8, weight: .heavy))
                    .foregroundStyle(link.faceStyle.accent2.opacity(0.9))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background { Capsule().fill(link.faceStyle.accent2.opacity(0.13)) }
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 5)
            .background {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.white.opacity(0.075))
                    .overlay {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.6)
                    }
            }
            .padding(.horizontal, 6)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("恢复，HRV \(link.hrv > 0 ? "\(link.hrv)" : "未测") 毫秒，心情 \(m.name)")
            .accessibilityIdentifier("watchRecoveryCard")
        }
    }

    /// 3.114：腕上训练看板。没数据时整卡隐藏，避免空卡占满小屏。
    @ViewBuilder
    private var watchDashboardCard: some View {
        if link.weekSessions > 0 || link.monthSessions > 0 || link.streak > 0 || !link.prText.isEmpty {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 4) {
                    Image(systemName: "chart.bar.fill")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(Color(red: 0.72, green: 0.60, blue: 1.0))
                    Text("训练看板")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white.opacity(0.8))
                    Spacer(minLength: 0)
                    if link.streak > 0 {
                        Text("连续 \(link.streak) 天")
                            .font(.system(size: 8.5, weight: .heavy))
                            .foregroundStyle(Color(red: 1.0, green: 0.72, blue: 0.32))
                    }
                }

                HStack(spacing: 0) {
                    dashCell("本周", "\(link.weekSessions) 次", "\(link.weekSets) 组")
                    Rectangle()
                        .fill(Color.white.opacity(0.12))
                        .frame(width: 0.8, height: 24)
                    dashCell("本月", "\(link.monthSessions) 次", monthTonnageText)
                }

                if !link.recentTitle.isEmpty {
                    HStack(spacing: 4) {
                        Text("最近")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(.white.opacity(0.52))
                        Text(link.recentTitle)
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.92))
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)
                        Spacer(minLength: 0)
                        Text("\(link.recentDate) · \(link.recentSets) 组")
                            .font(.system(size: 8, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.55))
                            .lineLimit(1)
                    }
                }

                if !link.prMove.isEmpty {
                    HStack(spacing: 4) {
                        Image(systemName: "trophy.fill")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(Color(red: 1.0, green: 0.75, blue: 0.35))
                        Text("\(link.prMove) \(link.prText)")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(Color(red: 1.0, green: 0.86, blue: 0.58))
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)
                        Spacer(minLength: 0)
                    }
                }
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 6)
            .background {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.white.opacity(0.075))
                    .overlay {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.6)
                    }
            }
            .padding(.horizontal, 6)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("训练看板，本周 \(link.weekSessions) 次 \(link.weekSets) 组，本月 \(link.monthSessions) 次，连续 \(link.streak) 天")
            .accessibilityIdentifier("watchDashboardCard")
        }
    }

    private var monthTonnageText: String {
        if link.monthTonnage >= 10000 {
            return String(format: "%.1f t", link.monthTonnage / 1000)
        }
        return "\(Int(link.monthTonnage)) kg"
    }

    private func dashCell(_ title: String, _ value: String, _ sub: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title)
                .font(.system(size: 8, weight: .bold))
                .foregroundStyle(.white.opacity(0.52))
            Text(value)
                .font(.system(size: 12.5, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(sub)
                .font(.system(size: 8, weight: .semibold))
                .foregroundStyle(.white.opacity(0.55))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 6)
    }

    private func moodInfo(_ id: String) -> (emoji: String, name: String) {
        switch id {
        case "win": return ("😄", "充沛")
        case "calm": return ("😌", "平静")
        case "tired": return ("🥲", "疲惫")
        case "sleep": return ("😴", "缺觉")
        case "train": return ("💪", "训练中")
        default: return ("🙂", "还行")
        }
    }

    /// 手机训练中逐组卡：腕上看当前动作、重量×次数，直接微调片重、完成一组、跟着休息倒计时。
    private var phoneTrainingCard: some View {
        VStack(spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: "dumbbell.fill")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(Color(red: 1.0, green: 0.55, blue: 0.35))
                Text("逐组卡")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.white.opacity(0.8))
                Spacer(minLength: 0)
                Text(planHeaderText)
                    .font(.system(size: 8.5, weight: .heavy))
                    .foregroundStyle(link.pendingSets > 0 ? Color(red: 1.0, green: 0.72, blue: 0.32) : .white.opacity(0.6))
            }

            Text(link.curMove.isEmpty ? "等手机选动作" : link.curMove)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.75)

            HStack(spacing: 4) {
                stepButton("−2.5", label: "减 2.5 公斤") { link.adjustKg(-2.5) }
                VStack(spacing: 0) {
                    Text(fmtKg(link.draftKg))
                        .font(.system(size: 17, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .monospacedDigit()
                    Text("kg × \(link.draftReps) 次 · 余力 \(link.draftRir)")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.58))
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity)
                .focusable(true)
                .digitalCrownRotation($crownKg, from: 0, through: 500, by: 0.5,
                                      sensitivity: .low, isContinuous: true, isHapticFeedbackEnabled: true)
                .onAppear { crownKg = link.draftKg }
                .onChange(of: link.draftKg) { _, v in
                    if abs(crownKg - v) > 0.01 { crownKg = v }
                }
                .onChange(of: crownKg) { _, v in
                    if abs(v - link.draftKg) > 0.01 { link.setKg(v) }
                }
                .accessibilityLabel("重量 \(fmtKg(link.draftKg)) 公斤，转动数码表冠调节")
                .accessibilityHint("每次转动 0.5 公斤")
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment: link.adjustKg(0.5)
                    case .decrement: link.adjustKg(-0.5)
                    @unknown default: break
                    }
                }
                stepButton("+2.5", label: "加 2.5 公斤") { link.adjustKg(2.5) }
            }

            HStack(spacing: 4) {
                stepButton("−1 次", label: "减一次") { link.adjustReps(-1) }
                stepButton("+1 次", label: "加一次") { link.adjustReps(1) }
            }

            if let end = link.restEnd, end > Date() {
                HStack(spacing: 5) {
                    Image(systemName: "timer")
                        .font(.system(size: 10, weight: .bold))
                    Text("休息")
                        .font(.system(size: 10, weight: .bold))
                    Spacer(minLength: 0)
                    Text(timerInterval: Date.now...end, countsDown: true)
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .frame(width: 46, alignment: .trailing)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .background { RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.08)) }
            } else {
                Button {
                    link.sendWatchSet()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "checkmark")
                            .font(.system(size: 9, weight: .heavy))
                        Text("完成一组")
                            .font(.system(size: 10, weight: .bold))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 5)
                }
                .buttonStyle(.plain)
                .background {
                    RoundedRectangle(cornerRadius: 9)
                        .fill(LinearGradient(colors: [Color(red: 1.0, green: 0.42, blue: 0.36),
                                                      Color(red: 0.95, green: 0.35, blue: 0.65)],
                                             startPoint: .leading, endPoint: .trailing))
                }
                .accessibilityLabel("完成一组 \(fmtKg(link.draftKg)) 公斤 \(link.draftReps) 次")
            }

            if !link.nextMove.isEmpty {
                Text("下一个：\(link.nextMove)")
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.45))
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 6)
        .background {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.white.opacity(0.085))
                .overlay {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.6)
                }
        }
        .padding(.horizontal, 6)
    }

    private var planHeaderText: String {
        var t = link.planTotal > 0
            ? "\(link.sets) 组 · 计划 \(min(link.planDone, link.planTotal))/\(link.planTotal)"
            : "\(link.sets) 组"
        if link.pendingSets > 0 { t += " · 待同步 \(link.pendingSets)" }
        return t
    }

    private func stepButton(_ title: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 38, height: 26)
                .background { RoundedRectangle(cornerRadius: 7).fill(Color.white.opacity(0.14)) }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func fmtKg(_ v: Double) -> String {
        String(format: v == v.rounded() ? "%.0f" : "%.1f", v)
    }

    /// 抬腕直接补水：不用掏手机，和锁屏组件一样是 250 / 300 双档。
    private var waterCard: some View {
        VStack(spacing: 3) {
            HStack(spacing: 4) {
                Image(systemName: "drop.fill")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(Color(red: 0.35, green: 0.66, blue: 1.0))
                Text("水 \(link.water)/\(link.waterTarget) 杯")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.62))
                Spacer(minLength: 0)
            }
            HStack(spacing: 5) {
                waterButton(250)
                waterButton(300)
            }
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 6)
        .background {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.white.opacity(0.075))
        }
        .padding(.horizontal, 6)
    }

    private func waterButton(_ ml: Int) -> some View {
        Button {
            WKInterfaceDevice.current().play(.click)
            link.sendAddWater(ml)
        } label: {
            Text("+\(ml) ml")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
                .background {
                    Capsule().fill(Color(red: 0.30, green: 0.52, blue: 1.0).opacity(0.42))
                }
        }
        .buttonStyle(.plain)
    }

    /// 抬腕第一眼：今天录了多久、手表在不在录。
    private var memoryCard: some View {
        Button {
            WKInterfaceDevice.current().play(.click)
            showMemory = true
        } label: {
            HStack(spacing: 6) {
                ZStack {
                    Circle()
                        .fill(link.faceStyle.accent.opacity(0.18))
                        .frame(width: 26, height: 26)
                    Image(systemName: link.memoryRecording ? "waveform" : "mic.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(link.faceStyle.accent)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text("随身记忆")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white)
                    Text(link.memoryRecording
                         ? "录制中 \(clockText(link.memoryElapsed)) · \(link.memorySegments) 段"
                         : "待机 · 抬腕即录")
                        .font(.system(size: 8.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.55))
                }
                Spacer(minLength: 0)
                Circle()
                    .fill(link.memoryRecording ? Color(red: 1.0, green: 0.42, blue: 0.45) : link.faceStyle.accent)
                    .frame(width: 5, height: 5)
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 6)
            .background {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.white.opacity(0.08))
            }
            .padding(.horizontal, 6)
        }
        .buttonStyle(.plain)
    }

    private func clockText(_ t: TimeInterval) -> String {
        let s = Int(t)
        return String(format: "%02d:%02d", s / 60, s % 60)
    }

    /// 手机不在身边也能开练：本地记组、60 秒休息、结束后把摘要回传手机。
    @ViewBuilder
    private var localTrainingCard: some View {
        if link.localActive {
            VStack(spacing: 3) {
                HStack(spacing: 4) {
                    Image(systemName: "figure.strengthtraining.traditional")
                        .font(.system(size: 10, weight: .bold))
                    Text("独立训练")
                        .font(.system(size: 9, weight: .bold))
                    Spacer(minLength: 0)
                    Text("\(link.localSets) 组")
                        .font(.system(size: 9, weight: .heavy))
                        .foregroundStyle(Color(red: 1.0, green: 0.55, blue: 0.35))
                }
                .foregroundStyle(.white.opacity(0.8))

                HStack(spacing: 4) {
                    Text(link.localMove)
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.7))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    if let end = link.localRestEnd, end > Date() {
                        Text(timerInterval: Date.now...end, countsDown: true)
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                    }
                }

                HStack(spacing: 5) {
                    Button {
                        link.addLocalSet()
                    } label: {
                        Text("+1 组")
                            .font(.system(size: 10, weight: .bold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color(red: 1.0, green: 0.42, blue: 0.36))

                    Button {
                        link.endLocal()
                    } label: {
                        Text("结束")
                            .font(.system(size: 10, weight: .bold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .tint(.white.opacity(0.5))
                }
            }
            .padding(6)
            .background { RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.09)) }
            .padding(.horizontal, 6)
        } else {
            Button {
                link.startLocal()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "play.fill")
                        .font(.system(size: 9, weight: .bold))
                    Text("手表独立开练")
                        .font(.system(size: 10, weight: .bold))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .background {
                    RoundedRectangle(cornerRadius: 9)
                        .fill(LinearGradient(colors: [Color(red: 0.56, green: 0.34, blue: 0.95),
                                                      Color(red: 0.95, green: 0.35, blue: 0.48)],
                                             startPoint: .leading, endPoint: .trailing))
                }
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 6)
        }
    }

    private func tile(value: String, unit: String, tint: Color) -> some View {
        VStack(spacing: 1) {
            Text(value)
                .font(.system(size: 19, weight: .bold))
                .foregroundStyle(tint)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(unit)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.white.opacity(0.5))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.white.opacity(0.08))
                .overlay {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.16), lineWidth: 0.6)
                }
        }
    }

    private func autoStartMemory() {
        let auto = UserDefaults.standard.object(forKey: "tw.watch.autoRecord") as? Bool ?? true
        guard auto else { return }
        link.autoStartMemory()
    }

    private func loadSteps() {
        guard CMPedometer.isStepCountingAvailable() else { return }
        let start = Calendar.current.startOfDay(for: Date())
        pedometer.queryPedometerData(from: start, to: Date()) { data, _ in
            DispatchQueue.main.async {
                if let d = data {
                    steps = d.numberOfSteps.intValue
                    WatchLink.shared.sendSteps(steps)
                }
            }
        }
    }
}

// MARK: - 手表随身记忆

struct WatchMemoryView: View {
    @ObservedObject private var link = WatchLink.shared
    @Environment(\.dismiss) private var dismiss
    @State private var pulse = false
    @AppStorage("tw.watch.autoRecord") private var autoRecord = true

    private var style: WatchFaceStyle { link.faceStyle }

    var body: some View {
        ZStack {
            WatchFaceLiveBackground(style: style, speed: 1.15)
                .ignoresSafeArea()

            ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 8) {
                HStack {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.white.opacity(0.7))
                            .frame(width: 28, height: 24)
                    }
                    .buttonStyle(.plain)
                    Spacer()
                    Text("随身记忆")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.75))
                    Spacer()
                    Circle()
                        .fill(link.memoryRecording ? Color(red: 1.0, green: 0.42, blue: 0.45) : style.accent)
                        .frame(width: 6, height: 6)
                        .frame(width: 28, height: 24)
                }
                .padding(.horizontal, 4)

                Text(link.memoryRecording ? "监听中" : "待机")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(2)
                    .foregroundStyle(link.memoryRecording ? Color(red: 1.0, green: 0.55, blue: 0.55) : style.accent)

                ZStack {
                    ForEach(0..<3, id: \.self) { i in
                        Circle()
                            .stroke(style.accent.opacity(0.22 - Double(i) * 0.05), lineWidth: 1)
                            .frame(width: 112 + CGFloat(i) * 26)
                            .scaleEffect(link.memoryRecording && pulse ? 1.06 : 0.98)
                            .animation(.easeInOut(duration: 1.5).repeatForever(autoreverses: true).delay(Double(i) * 0.16), value: pulse)
                    }
                    Circle()
                        .fill(style.accent.opacity(0.16))
                        .frame(width: 118, height: 118)
                    VStack(spacing: 2) {
                        Image(systemName: link.memoryRecording ? "waveform" : "mic.fill")
                            .font(.system(size: 24, weight: .bold))
                            .foregroundStyle(style.accent)
                        Text(link.memoryRecording ? clock(link.memoryElapsed) : "00:00")
                            .font(.system(size: 18, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .monospacedDigit()
                        Text("\(link.memorySegments) 段已保存")
                            .font(.system(size: 8, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.45))
                    }
                }
                .frame(height: 156)

                if let e = link.memoryError {
                    Text(e)
                        .font(.system(size: 8.5))
                        .foregroundStyle(Color(red: 1.0, green: 0.55, blue: 0.55))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 10)
                }

                Button {
                    link.toggleMemory()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: link.memoryRecording ? "stop.fill" : "mic.fill")
                            .font(.system(size: 11, weight: .bold))
                        Text(link.memoryRecording ? "结束并上传" : "开始全天录")
                            .font(.system(size: 11, weight: .bold))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(link.memoryRecording
                                  ? Color(red: 0.92, green: 0.28, blue: 0.34)
                                  : style.accent.opacity(0.85))
                    }
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 8)

                Toggle("抬腕自动录", isOn: $autoRecord)
                    .font(.system(size: 10, weight: .semibold))
                    .tint(style.accent)
                    .padding(.horizontal, 8)
                    .onChange(of: autoRecord) { _, on in
                        if on { link.autoStartMemory(prompt: true) }
                    }

                HStack(spacing: 8) {
                    Text(link.reachable ? "手机已连接" : "手机不在附近")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.45))
                    if link.memoryPending > 0 {
                        Text("· \(link.memoryPending) 段待传")
                            .font(.system(size: 8, weight: .semibold))
                            .foregroundStyle(style.accent)
                    }
                }
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 4)
            }
        }
        .onAppear { pulse = true }
    }

    private func clock(_ t: TimeInterval) -> String {
        let s = Int(t)
        return String(format: "%02d:%02d", s / 60, s % 60)
    }
}
