import SwiftUI
import UIKit
import AVFoundation

// MARK: - 记忆主页
//
// 一条时间线，三种看法：
// 今天：今天完成了什么、留下了什么；
// 录音：手表/手机录音、7 天存储、导出；
// 复盘：AI 把一天压成几句话、几个关键时刻和待办。

private enum MemoryTab: String, CaseIterable, Hashable {
    case today = "今天"
    case record = "录音"
    case review = "复盘"
}

struct MemoryPage: View {
    @EnvironmentObject private var store: TWStore
    @StateObject private var memory = TWMemoryStore.shared
    @StateObject private var recorder = TWMemoryRecorder.shared
    @ObservedObject private var phone = PhoneLink.shared

    @State private var tab: MemoryTab = .today
    @State private var detailDay: MemoryDay?
    @State private var showRecorder = false
    @State private var showSettings = false
    @State private var showFaces = false
    @State private var showCapsules = false
    @State private var pulling = false
    @State private var transcribing = false
    @State private var toast: String?
    @State private var reviewBusy = false
    @State private var ask = ""
    @State private var answer: String?
    @State private var selectedReviewDate: String = DateFormatter.twDay.string(from: Date())
    @AppStorage("tw.autonomic.score") private var autonomicScore = 0

    private var day: MemoryDay { memory.today }

    private var goalDone: Int {
        var n = 0
        if store.sessionSets > 0 || store.sessionStart != nil { n += 1 }
        if store.waterML >= store.waterTargetML { n += 1 }
        if let s = store.lastSleep, s.durationMinutes >= 420 { n += 1 }
        if day.totalSeconds > 0 { n += 1 }
        return n
    }

    private var goalProgress: Double { Double(goalDone) / 4.0 }

    var body: some View {
        VStack(spacing: 0) {
            header
                .padding(.bottom, 12)

            SegGroup(items: MemoryTab.allCases, label: { $0.rawValue }, selected: $tab)
                .padding(.bottom, 14)

            switch tab {
            case .today: todayView
            case .record: recordView
            case .review: reviewView
            }
        }
        .sheet(item: $detailDay) { d in
            MemoryDayDetailSheet(day: d)
                .environmentObject(store)
                .presentationDetents([.large])
                .presentationCornerRadius(28)
        }
        .sheet(isPresented: $showRecorder) {
            MemoryRecorderSheet()
                .environmentObject(store)
                .presentationDetents([.large])
                .presentationCornerRadius(28)
        }
        .sheet(isPresented: $showSettings) {
            MemorySettingsSheet()
                .presentationDetents([.medium, .large])
                .presentationCornerRadius(28)
        }
        .sheet(isPresented: $showFaces) {
            WatchFaceGallerySheet()
                .presentationDetents([.large])
                .presentationCornerRadius(28)
        }
        .sheet(isPresented: $showCapsules) {
            CapsuleShelfSheet(todayDone: goalDone)
                .environmentObject(store)
                .presentationDetents([.large])
                .presentationCornerRadius(28)
        }
        .overlay(alignment: .top) {
            if let toast {
                Text(toast)
                    .font(.tw(12, .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background { Capsule().fill(TWColor.solidInk.opacity(0.92)) }
                    .padding(.top, 54)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.snappy(duration: 0.24), value: toast)
        .onAppear {
            if let first = memory.recent.first { selectedReviewDate = first.date }
            let args = ProcessInfo.processInfo.arguments
            if let i = args.firstIndex(of: "-twMemoryTab"), i + 1 < args.count {
                switch args[i + 1] {
                case "record": tab = .record
                case "review": tab = .review
                default: tab = .today
                }
            }
            if args.contains("-twOpenMemoryDetail"), let first = memory.recent.first {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { detailDay = first }
            }
            if args.contains("-twOpenMemorySettings") {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { showSettings = true }
            }
            if args.contains("-twOpenMemoryFaces") {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { showFaces = true }
            }
        }
    }

    // MARK: 头部

    private var header: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 7) {
                    Text("洞悉")
                        .font(.tw(34, .heavy, .rounded))
                        .foregroundStyle(TWColor.ink)
                        .accessibilityIdentifier("memoryPageTitle")
                    Circle()
                        .fill(recorder.recording || phone.watchMemoryRecording ? TWColor.coral : TWColor.mint)
                        .frame(width: 7, height: 7)
                        .shadow(color: (recorder.recording ? TWColor.coral : TWColor.mint).opacity(0.5), radius: 4)
                }
                Text(DateFormatter.twDay.string(from: Date()) == day.date ? "今天 · 留一点给以后的自己" : "把一天收进一条时间线 · 胶囊收藏")
                    .font(.tw(12.5))
                    .foregroundStyle(TWColor.ink3)
            }
            Spacer(minLength: 0)

            Button {
                TWHaptic.tap(.light)
                showFaces = true
            } label: {
                Image(systemName: "applewatch.side.right")
                    .font(.tw(16, .semibold))
                    .foregroundStyle(TWColor.purple)
                    .frame(width: 36, height: 36)
                    .background { Circle().fill(TWColor.purple.opacity(0.11)) }
            }
            .buttonStyle(.twQuiet)
            .accessibilityLabel("表盘主题")

            Button {
                TWHaptic.tap(.light)
                showSettings = true
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.tw(15, .semibold))
                    .foregroundStyle(TWColor.ink2)
                    .frame(width: 36, height: 36)
                    .background { Circle().fill(TWColor.glass(0.5)) }
            }
            .buttonStyle(.twQuiet)
            .accessibilityLabel("记忆设置")
        }
        .padding(.top, 2)
    }

    // MARK: 今天

    private var todayView: some View {
        VStack(spacing: 12) {
            capsuleStrip
            dailyHero
            goalGrid
            quickRecorder
            todayTimeline
            aiCard
        }
    }

    /// 参考片「洞悉」那一栏：不抢每日目标的位置，只留一条能点开的胶囊架。
    private var capsuleStrip: some View {
        Button {
            TWHaptic.tap(.soft)
            showCapsules = true
        } label: {
            HStack(spacing: 11) {
                ZStack {
                    Capsule()
                        .fill(LinearGradient(colors: [TWColor.purple.opacity(0.22), TWColor.mint.opacity(0.30)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 42, height: 54)
                        .overlay { Capsule().stroke(.white.opacity(0.8), lineWidth: 1.5) }
                    Image("avatar")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 30, height: 30)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("洞悉 · 本月胶囊")
                        .font(.tw(13, .bold))
                        .foregroundStyle(TWColor.ink)
                    Text(goalDone >= 4 ? "今天 4 件都收进来了" : "今天 \(goalDone)/4 件，还能再收 \(4 - goalDone) 颗")
                        .font(.tw(10.5))
                        .foregroundStyle(TWColor.ink3)
                }
                Spacer(minLength: 0)
                HStack(spacing: -4) {
                    ForEach(0..<3, id: \.self) { i in
                        Circle()
                            .fill(i < goalDone
                                  ? [TWColor.mint, TWColor.purple, TWColor.amber][i]
                                  : TWColor.ink3.opacity(0.13))
                            .frame(width: 18, height: 18)
                            .overlay {
                                Image(systemName: "sparkles")
                                    .font(.system(size: 7, weight: .bold))
                                    .foregroundStyle(i < goalDone ? .white : TWColor.ink3.opacity(0.6))
                            }
                            .overlay { Circle().stroke(.white.opacity(0.8), lineWidth: 1) }
                    }
                }
                Image(systemName: "chevron.right")
                    .font(.tw(9, .bold))
                    .foregroundStyle(TWColor.ink3)
            }
            .padding(12)
            .twGlass(radius: 18)
        }
        .buttonStyle(.twQuiet)
    }

    private var dailyHero: some View {
        HStack(alignment: .center, spacing: 14) {
            ZStack {
                Circle()
                    .stroke(TWColor.ink.opacity(0.07), lineWidth: 10)
                Circle()
                    .trim(from: 0, to: max(0.01, goalProgress))
                    .stroke(
                        AngularGradient(colors: [TWColor.mintSoft, TWColor.mint, TWColor.purple, TWColor.pink, TWColor.mintSoft],
                                        center: .center),
                        style: StrokeStyle(lineWidth: 10, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                Image("avatar-face")
                    .resizable()
                    .scaledToFill()
                    .frame(width: 82, height: 82)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(.white.opacity(0.8), lineWidth: 2))
                VStack {
                    Spacer()
                    Text("\(Int(goalProgress * 100))%")
                        .font(.tw(12, .heavy, .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3)
                        .background { Capsule().fill(TWColor.solidInk.opacity(0.86)) }
                        .offset(y: 6)
                }
            }
            .frame(width: 132, height: 132)

            VStack(alignment: .leading, spacing: 7) {
                Text("每日目标")
                    .accessibilityIdentifier("memoryDailyGoals")
                    .font(.tw(12, .semibold))
                    .foregroundStyle(TWColor.ink3)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("\(goalDone)")
                        .font(.tw(34, .heavy, .rounded))
                        .foregroundStyle(TWColor.ink)
                    Text("/ 4")
                        .font(.tw(14, .bold, .rounded))
                        .foregroundStyle(TWColor.ink3)
                }
                Text(goalDone >= 4 ? "今天都做到了" : "还差 \(4 - goalDone) 件，不用急")
                    .font(.tw(11.5))
                    .foregroundStyle(TWColor.ink2)
                HStack(spacing: 5) {
                    miniDot(done: store.sessionSets > 0 || store.sessionStart != nil, tint: TWColor.coral)
                    miniDot(done: store.waterML >= store.waterTargetML, tint: TWColor.blue)
                    miniDot(done: (store.lastSleep?.durationMinutes ?? 0) >= 420, tint: TWColor.purple)
                    miniDot(done: day.totalSeconds > 0, tint: TWColor.mint)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(15)
        .twGlass(radius: 26)
    }

    private func miniDot(done: Bool, tint: Color) -> some View {
        Circle()
            .fill(done ? tint : TWColor.ink.opacity(0.10))
            .frame(width: 8, height: 8)
            .overlay {
                if done {
                    Image(systemName: "checkmark")
                        .font(.system(size: 5, weight: .black))
                        .foregroundStyle(.white)
                }
            }
    }

    private var goalGrid: some View {
        let items: [(String, String, String, Color, Bool)] = [
            ("训练", store.sessionSets > 0 || store.sessionStart != nil ? "已开练" : "未开始", "figure.strengthtraining.traditional", TWColor.coral, store.sessionSets > 0 || store.sessionStart != nil),
            ("饮水", "\(store.waterML) / \(store.waterTargetML) ml", "drop.fill", TWColor.blue, store.waterML >= store.waterTargetML),
            ("睡眠", store.lastSleep.map { "\($0.durationMinutes / 60)h \($0.durationMinutes % 60)m" } ?? "还没记录", "moon.fill", TWColor.purple, (store.lastSleep?.durationMinutes ?? 0) >= 420),
            ("记忆", day.totalSeconds > 0 ? day.effectiveText : "待开始", "waveform", TWColor.mint, day.totalSeconds > 0)
        ]
        return LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, it in
                HStack(spacing: 8) {
                    Image(systemName: it.2)
                        .font(.tw(13, .semibold))
                        .foregroundStyle(it.3)
                        .frame(width: 29, height: 29)
                        .background { Circle().fill(it.3.opacity(0.12)) }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(it.0)
                            .font(.tw(11, .semibold))
                            .foregroundStyle(TWColor.ink3)
                        Text(it.1)
                            .font(.tw(12.5, .heavy))
                            .foregroundStyle(TWColor.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                    Spacer(minLength: 0)
                    if it.4 { Image(systemName: "checkmark.circle.fill").font(.tw(12)).foregroundStyle(it.3) }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 9)
                .twGlass(radius: 16)
            }
        }
    }

    private var quickRecorder: some View {
        Button {
            TWHaptic.tap(.soft)
            showRecorder = true
        } label: {
            HStack(spacing: 11) {
                ZStack {
                    Circle().fill(TWColor.mint.opacity(0.15)).frame(width: 40, height: 40)
                    Image(systemName: recorder.recording ? "stop.fill" : "mic.fill")
                        .font(.tw(16, .bold))
                        .foregroundStyle(TWColor.mint)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(recorder.recording ? "正在录 · \(recorder.elapsedText)" : "现在录一段")
                        .font(.tw(15, .bold))
                        .foregroundStyle(TWColor.ink)
                    Text(phone.watchConnected ? "手表已连接，抬腕也能录" : "手机补录 · 不依赖手表")
                        .font(.tw(11.5))
                        .foregroundStyle(TWColor.ink3)
                }
                Spacer(minLength: 0)
                Text(recorder.recording ? "打开" : "开始")
                    .font(.tw(12, .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background { Capsule().fill(LinearGradient(colors: [TWColor.mint, TWColor.mintSoft], startPoint: .leading, endPoint: .trailing)) }
            }
            .padding(13)
            .twGlass(radius: 20, tint: TWColor.mint, tintAmount: 0.03)
        }
        .buttonStyle(.twQuiet)
    }

    private var todayTimeline: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                Text("今天的记录")
                    .font(.tw(15, .bold))
                    .foregroundStyle(TWColor.ink)
                Spacer()
                Text(day.totalSeconds > 0 ? "\(day.segments.count) 段" : "还没有")
                    .font(.tw(11, .semibold))
                    .foregroundStyle(TWColor.ink3)
            }
            if day.segments.isEmpty {
                HStack(spacing: 9) {
                    Image(systemName: "waveform.path")
                        .font(.tw(18, .semibold))
                        .foregroundStyle(TWColor.mint)
                    Text("今天还没有声音。开一段录音，晚上就能回看。")
                        .font(.tw(12))
                        .foregroundStyle(TWColor.ink2)
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 8)
            } else {
                ForEach(day.segments.sorted { $0.start < $1.start }.suffix(3)) { s in
                    Button {
                        detailDay = day
                    } label: {
                        HStack(alignment: .top, spacing: 10) {
                            Text(s.timeText)
                                .font(.tw(11, .heavy, .rounded))
                                .foregroundStyle(TWColor.mint)
                                .frame(width: 38, alignment: .leading)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(s.tag)
                                    .font(.tw(12, .bold))
                                    .foregroundStyle(TWColor.ink)
                                Text(s.transcript.isEmpty ? "（没有识别到清晰人声）" : s.transcript)
                                    .font(.tw(11.5))
                                    .foregroundStyle(TWColor.ink2)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right")
                                .font(.tw(9, .bold))
                                .foregroundStyle(TWColor.ink3)
                                .padding(.top, 3)
                        }
                    }
                    .buttonStyle(.twQuiet)
                    if s.id != day.segments.sorted(by: { $0.start < $1.start }).suffix(3).last?.id {
                        Divider().opacity(0.5)
                    }
                }
            }
        }
        .padding(14)
        .twGlass(radius: 20)
    }

    private var dayContextText: String {
        var parts: [String] = []
        if store.sessionSets > 0 { parts.append("训练 \(store.sessionSets) 组") }
        if store.waterML > 0 { parts.append("饮水 \(store.waterML)ml") }
        if let sleep = store.lastSleep {
            parts.append("睡眠 \(sleep.durationMinutes / 60)h\(sleep.durationMinutes % 60)m")
        }
        if autonomicScore > 0 { parts.append("松弛度 \(autonomicScore)") }
        return parts.isEmpty ? "" : "今日上下文 · " + parts.joined(separator: " · ")
    }

    private var aiCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                    .font(.tw(13, .semibold))
                    .foregroundStyle(TWColor.purple)
                Text("AI 今日回顾")
                    .font(.tw(15, .bold))
                    .foregroundStyle(TWColor.ink)
                Spacer()
                GlassPill(text: "本地优先", tint: TWColor.purple)
            }
            Text(day.summary.isEmpty ? MemoryAI.local(day).summary : day.summary)
                .font(.tw(12.5))
                .foregroundStyle(TWColor.ink2)
                .fixedSize(horizontal: false, vertical: true)
                .lineSpacing(3)
            if !dayContextText.isEmpty {
                HStack(spacing: 5) {
                    Image(systemName: "square.stack.3d.up.fill")
                        .font(.tw(9, .semibold))
                        .foregroundStyle(TWColor.mint)
                    Text(dayContextText)
                        .font(.tw(10, .medium))
                        .foregroundStyle(TWColor.ink3)
                        .lineLimit(2)
                }
            }
            HStack(spacing: 6) {
                ForEach(day.keywords.prefix(3), id: \.self) { k in
                    Text(k)
                        .font(.tw(10.5, .semibold))
                        .foregroundStyle(TWColor.purple)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background { Capsule().fill(TWColor.purple.opacity(0.10)) }
                }
                Spacer(minLength: 0)
                Button {
                    withAnimation(.snappy(duration: 0.22)) { tab = .review }
                } label: {
                    Text("看完整复盘")
                        .font(.tw(11.5, .bold))
                        .foregroundStyle(TWColor.purple)
                }
                .buttonStyle(.twQuiet)
            }
        }
        .padding(14)
        .twGlass(radius: 20, tint: TWColor.purple, tintAmount: 0.035)
    }

    // MARK: 录音

    private var recordView: some View {
        VStack(spacing: 12) {
            recordStatus
            recordActions
            sevenDays
            exportAllCard
        }
    }

    private var recordStatus: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 8) {
                Image(systemName: "record.circle")
                    .font(.tw(16, .semibold))
                    .foregroundStyle(TWColor.mint)
                VStack(alignment: .leading, spacing: 2) {
                    Text("每日全天录音")
                        .accessibilityIdentifier("memoryAllDayRecording")
                        .font(.tw(16, .bold))
                        .foregroundStyle(TWColor.ink)
                    Text("自动备份 \(memory.retentionDays) 天 · 超期只留文字")
                        .font(.tw(11))
                        .foregroundStyle(TWColor.ink3)
                }
                Spacer(minLength: 0)
                Circle()
                    .fill(phone.watchMemoryRecording ? TWColor.coral : TWColor.mint)
                    .frame(width: 7, height: 7)
                Text(phone.watchConnected ? (phone.watchMemoryRecording ? "手表录制中" : "手表待机") : "手表未连")
                    .font(.tw(10.5, .semibold))
                    .foregroundStyle(TWColor.ink3)
            }

            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(memory.allStorageText)
                    .font(.tw(30, .heavy, .rounded))
                    .foregroundStyle(TWColor.ink)
                Text("共占")
                    .font(.tw(10.5))
                    .foregroundStyle(TWColor.ink3)
                Spacer()
                Text(recorder.recording ? "手机录制中 \(recorder.elapsedText)" : "有效人声 \(day.effectiveText)")
                    .font(.tw(11, .semibold))
                    .foregroundStyle(recorder.recording ? TWColor.coral : TWColor.ink2)
            }

            HStack(spacing: 5) {
                ForEach(0..<28, id: \.self) { i in
                    Capsule()
                        .fill(i % 7 == 0 ? TWColor.mint.opacity(0.9) : TWColor.mint.opacity(0.28))
                        .frame(height: CGFloat(6 + abs(sin(Double(i) * 0.9)) * 14))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(14)
        .twGlass(radius: 22)
    }

    private var recordActions: some View {
        VStack(spacing: 8) {
            Button {
                TWHaptic.tap(.soft)
                pullWatch()
            } label: {
                actionRow(icon: "arrow.down.circle.fill",
                          title: pulling ? "正在拉取手表录音…" : "拉取手表待传录音",
                          subtitle: phone.watchConnected ? "手机和手表在附近时最快" : "先确认手表已连接",
                          tint: TWColor.blue,
                          primary: true)
            }
            .buttonStyle(.twQuiet)
            .disabled(pulling)

            Button {
                TWHaptic.tap(.soft)
                transcribeMissing()
            } label: {
                actionRow(icon: "text.bubble.fill",
                          title: transcribing ? "正在本机转写…" : "补全没转写的录音",
                          subtitle: "Speech · 50 秒分块",
                          tint: TWColor.amber,
                          primary: false)
            }
            .buttonStyle(.twQuiet)
            .disabled(transcribing)

            HStack(spacing: 8) {
                Button {
                    TWHaptic.tap(.soft)
                    phone.wakeWatchMemory()
                    showToast("已发唤醒指令，手表抬腕即录")
                } label: {
                    actionRow(icon: "applewatch.radiowaves.left.and.right",
                              title: "唤醒手表",
                              subtitle: "全天录",
                              tint: TWColor.purple,
                              primary: false)
                }
                .buttonStyle(.twQuiet)

                Button {
                    TWHaptic.tap(.soft)
                    showRecorder = true
                } label: {
                    actionRow(icon: "iphone.gen3.badge.mic",
                              title: "手机补录",
                              subtitle: "一段",
                              tint: TWColor.mint,
                              primary: false)
                }
                .buttonStyle(.twQuiet)
            }
        }
    }

    private func transcribeMissing() {
        guard !transcribing else { return }
        transcribing = true
        Task { @MainActor in
            let n = await memory.transcribePending(limit: 6)
            transcribing = false
            showToast(n > 0 ? "转写完成 \(n) 段，已写回时间线" : "没有待转写的录音")
            if n > 0 { await memory.regenerateSummary(for: memory.todayKey, useAI: true) }
        }
    }

    private func actionRow(icon: String, title: String, subtitle: String, tint: Color, primary: Bool) -> some View {
        HStack(spacing: 9) {
            Image(systemName: icon)
                .font(.tw(15, .semibold))
                .foregroundStyle(primary ? .white : tint)
                .frame(width: 32, height: 32)
                .background { Circle().fill(primary ? .white.opacity(0.18) : tint.opacity(0.11)) }
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.tw(12.5, .bold))
                    .foregroundStyle(primary ? .white : TWColor.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text(subtitle)
                    .font(.tw(10))
                    .foregroundStyle(primary ? .white.opacity(0.75) : TWColor.ink3)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            if primary { Image(systemName: "chevron.right").font(.tw(9, .bold)).foregroundStyle(.white.opacity(0.8)) }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background {
            RoundedRectangle(cornerRadius: 17, style: .continuous)
                .fill(primary
                      ? AnyShapeStyle(LinearGradient(colors: [TWColor.purple, TWColor.violet], startPoint: .leading, endPoint: .trailing))
                      : AnyShapeStyle(TWColor.glass(0.45)))
        }
        .overlay {
            if !primary {
                RoundedRectangle(cornerRadius: 17, style: .continuous)
                    .strokeBorder(TWColor.glass(0.65), lineWidth: 0.7)
            }
        }
    }

    private var sevenDays: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("最近 \(memory.retentionDays) 天")
                    .font(.tw(15, .bold))
                    .foregroundStyle(TWColor.ink)
                Spacer()
                Text("超过自动清理")
                    .font(.tw(10.5))
                    .foregroundStyle(TWColor.ink3)
            }
            ForEach(memory.recent.prefix(memory.retentionDays)) { d in
                Button {
                    detailDay = d
                } label: {
                    HStack(spacing: 10) {
                        VStack(spacing: 1) {
                            Text(d.shortDateText)
                                .font(.tw(12, .heavy, .rounded))
                                .foregroundStyle(TWColor.ink)
                            Text(d.weekdayText)
                                .font(.tw(9.5))
                                .foregroundStyle(TWColor.ink3)
                        }
                        .frame(width: 50)

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 5) {
                                Text(d.effectiveText)
                                    .font(.tw(13, .bold))
                                    .foregroundStyle(TWColor.ink)
                                Text("· \(d.segments.count) 段")
                                    .font(.tw(10.5))
                                    .foregroundStyle(TWColor.ink3)
                            }
                            Text(d.summary.isEmpty ? "还没有复盘" : d.summary)
                                .font(.tw(10.5))
                                .foregroundStyle(TWColor.ink2)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 0)
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(d.storageText)
                                .font(.tw(10.5, .semibold))
                                .foregroundStyle(TWColor.ink3)
                            Image(systemName: "chevron.right")
                                .font(.tw(9, .bold))
                                .foregroundStyle(TWColor.ink3)
                        }
                    }
                    .padding(.vertical, 7)
                }
                .buttonStyle(.twQuiet)
                if d.id != memory.recent.prefix(memory.retentionDays).last?.id { Divider().opacity(0.45) }
            }
        }
        .padding(14)
        .twGlass(radius: 20)
    }

    private var exportAllCard: some View {
        let text = memory.recent.prefix(memory.retentionDays).map { memory.transcriptText(for: $0) }.joined(separator: "\n\n")
        return ShareLink(item: text, subject: Text("Persist 记忆导出")) {
            HStack(spacing: 8) {
                Image(systemName: "square.and.arrow.up")
                    .font(.tw(13, .semibold))
                Text("导出 \(memory.retentionDays) 天文字备份")
                    .font(.tw(12.5, .bold))
                Spacer(minLength: 0)
                Text("纯文本")
                    .font(.tw(10))
                    .foregroundStyle(.white.opacity(0.7))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background { RoundedRectangle(cornerRadius: 18, style: .continuous).fill(LinearGradient(colors: [TWColor.solidInk, TWColor.solidInk.opacity(0.86)], startPoint: .leading, endPoint: .trailing)) }
        }
        .buttonStyle(.twQuiet)
    }

    private func pullWatch() {
        guard !pulling else { return }
        pulling = true
        phone.requestWatchRecordings()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.35) {
            pulling = false
            showToast(phone.watchConnected ? "已向手表请求待传录音" : "手表没连上，先把手机和手表靠近")
        }
    }

    private func showToast(_ s: String) {
        withAnimation { toast = s }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
            withAnimation { if toast == s { toast = nil } }
        }
    }

    // MARK: 复盘

    private var reviewDay: MemoryDay {
        memory.day(selectedReviewDate) ?? memory.today
    }

    private var reviewView: some View {
        VStack(spacing: 12) {
            reviewHeader
            reviewSummary
            reviewHighlights
            reviewActions
            askCard
        }
    }

    private var reviewHeader: some View {
        HStack(spacing: 8) {
            Menu {
                ForEach(memory.recent.prefix(memory.retentionDays)) { d in
                    Button("\(d.shortDateText) · \(d.weekdayText)") {
                        selectedReviewDate = d.date
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Text(reviewDay.shortDateText)
                        .font(.tw(17, .heavy, .rounded))
                        .foregroundStyle(TWColor.ink)
                    Text(reviewDay.weekdayText)
                        .font(.tw(11))
                        .foregroundStyle(TWColor.ink3)
                    Image(systemName: "chevron.down")
                        .font(.tw(9, .bold))
                        .foregroundStyle(TWColor.ink3)
                }
            }
            Spacer()
            Button {
                TWHaptic.tap(.soft)
                reviewBusy = true
                Task {
                    await memory.regenerateSummary(for: reviewDay.date, useAI: true)
                    await MainActor.run { reviewBusy = false }
                }
            } label: {
                HStack(spacing: 4) {
                    if reviewBusy { ProgressView().controlSize(.mini).tint(TWColor.purple) }
                    else { Image(systemName: "sparkles").font(.tw(11, .bold)) }
                    Text(reviewBusy ? "整理中" : "重新复盘")
                        .font(.tw(10.5, .bold))
                }
                .foregroundStyle(TWColor.purple)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background { Capsule().fill(TWColor.purple.opacity(0.10)) }
            }
            .buttonStyle(.twQuiet)
            .disabled(reviewBusy)
        }
    }

    private var reviewSummary: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(reviewDay.summary.isEmpty ? MemoryAI.local(reviewDay).summary : reviewDay.summary)
                .font(.tw(14.5, .medium))
                .foregroundStyle(TWColor.ink)
                .lineSpacing(5)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 5) {
                ForEach((reviewDay.keywords.isEmpty ? MemoryAI.local(reviewDay).keywords : reviewDay.keywords).prefix(4), id: \.self) { k in
                    Text(k)
                        .font(.tw(10, .semibold))
                        .foregroundStyle(TWColor.purple)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background { Capsule().fill(TWColor.purple.opacity(0.09)) }
                }
                Spacer()
                Text("\(reviewDay.effectiveText) · \(reviewDay.segments.count) 段")
                    .font(.tw(9.5))
                    .foregroundStyle(TWColor.ink3)
            }
        }
        .padding(15)
        .twGlass(radius: 22, tint: TWColor.purple, tintAmount: 0.04)
    }

    private var reviewHighlights: some View {
        let hs = reviewDay.highlights.isEmpty ? MemoryAI.local(reviewDay).highlights : reviewDay.highlights
        return VStack(alignment: .leading, spacing: 11) {
            Text("今天的几个瞬间")
                .font(.tw(15, .bold))
                .foregroundStyle(TWColor.ink)
            ForEach(hs.prefix(4)) { h in
                HStack(alignment: .top, spacing: 10) {
                    VStack(spacing: 2) {
                        Circle().fill(TWColor.mint).frame(width: 7, height: 7)
                        Rectangle().fill(TWColor.mint.opacity(0.18)).frame(width: 1).frame(maxHeight: .infinity)
                    }
                    .frame(width: 10)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 5) {
                            Text(h.time)
                                .font(.tw(10.5, .heavy, .rounded))
                                .foregroundStyle(TWColor.mint)
                            Text(h.title)
                                .font(.tw(12, .bold))
                                .foregroundStyle(TWColor.ink)
                        }
                        Text(h.detail)
                            .font(.tw(11))
                            .foregroundStyle(TWColor.ink2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(14)
        .twGlass(radius: 20)
    }

    private var reviewActions: some View {
        let acts = reviewDay.actions.isEmpty ? MemoryAI.local(reviewDay).actions : reviewDay.actions
        return VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text("留给明天")
                    .font(.tw(15, .bold))
                    .foregroundStyle(TWColor.ink)
                Spacer()
                Text("\(acts.filter(\.done).count)/\(acts.count)")
                    .font(.tw(10.5, .semibold))
                    .foregroundStyle(TWColor.ink3)
            }
            ForEach(acts) { a in
                Button {
                    TWHaptic.tap(.light)
                    toggleAction(a)
                } label: {
                    HStack(spacing: 9) {
                        Image(systemName: a.done ? "checkmark.circle.fill" : "circle")
                            .font(.tw(15, .semibold))
                            .foregroundStyle(a.done ? TWColor.mint : TWColor.ink3.opacity(0.55))
                        Text(a.text)
                            .font(.tw(11.5))
                            .foregroundStyle(a.done ? TWColor.ink3 : TWColor.ink2)
                            .strikethrough(a.done, color: TWColor.ink3)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }
                }
                .buttonStyle(.twQuiet)
            }
        }
        .padding(14)
        .twGlass(radius: 20)
    }

    private func toggleAction(_ a: MemoryAction) {
        memory.toggleAction(date: reviewDay.date, id: a.id)
    }

    private var askCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 5) {
                Image(systemName: "bubble.left.and.text.bubble.right")
                    .font(.tw(12, .semibold))
                    .foregroundStyle(TWColor.blue)
                Text("问问今天")
                    .font(.tw(14, .bold))
                    .foregroundStyle(TWColor.ink)
            }
            HStack(spacing: 7) {
                TextField("我今天答应过什么？", text: $ask)
                    .font(.tw(12))
                    .textFieldStyle(.plain)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 9)
                    .background { Capsule().fill(TWColor.glass(0.45)) }
                Button {
                    answer = localAnswer(ask)
                    ask = ""
                } label: {
                    Image(systemName: "arrow.up")
                        .font(.tw(12, .bold))
                        .foregroundStyle(.white)
                        .frame(width: 34, height: 34)
                        .background { Circle().fill(TWColor.blue) }
                }
                .buttonStyle(.twQuiet)
            }
            if let answer {
                Text(answer)
                    .font(.tw(11.5))
                    .foregroundStyle(TWColor.ink2)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background { RoundedRectangle(cornerRadius: 12).fill(TWColor.blue.opacity(0.07)) }
            }
            HStack(spacing: 6) {
                ForEach(["答应过什么", "今天累吗", "有什么灵感"], id: \.self) { q in
                    Button(q) { answer = localAnswer(q) }
                        .font(.tw(9.5, .semibold))
                        .foregroundStyle(TWColor.blue)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background { Capsule().fill(TWColor.blue.opacity(0.08)) }
                        .buttonStyle(.twQuiet)
                }
            }
        }
        .padding(14)
        .twGlass(radius: 20)
    }

    private func localAnswer(_ q: String) -> String {
        if q.contains("答应") {
            let acts = reviewDay.actions.map(\.text).filter { !$0.isEmpty }
            return acts.isEmpty ? "今天没有识别到明确的承诺。可以补一句「我答应了什么」，下次就会出现在待办里。" : "今天记下的承诺：\n" + acts.joined(separator: "\n")
        }
        if q.contains("累") {
            let low = reviewDay.segments.filter { $0.tag.contains("疲") || $0.transcript.contains("累") }.count
            return low > 0 ? "有 \(low) 段提到累/疲惫。今天更适合早点收尾，别再加高强度训练。" : "今天没有明显提到疲惫，能量看起来比较平稳。"
        }
        if q.contains("灵感") {
            let ideas = reviewDay.segments.filter { $0.tag.contains("灵感") || $0.transcript.contains("想法") }
            return ideas.isEmpty ? "今天没有捕捉到明确的灵感。下次想到什么，抬手就录，不用先组织语言。" : ideas.prefix(2).map(\.transcript).joined(separator: "\n")
        }
        return reviewDay.summary.isEmpty ? MemoryAI.local(reviewDay).summary : reviewDay.summary
    }
}

// MARK: - 补录

struct MemoryRecorderSheet: View {
    @EnvironmentObject private var store: TWStore
    @Environment(\.dismiss) private var dismiss
    @StateObject private var rec = TWMemoryRecorder.shared
    @StateObject private var memory = TWMemoryStore.shared
    @State private var pulse = false
    @State private var saved = false

    var body: some View {
        ZStack {
            AuroraBG()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 18) {
                    header
                    orb
                    if let e = rec.error {
                        Text(e)
                            .font(.tw(11.5))
                            .foregroundStyle(TWColor.coral)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 20)
                    }
                    Text(rec.recording ? "正在录 · 抬手也能看见计时" : "录完会自动切成时间线，不用手动整理")
                        .font(.tw(11.5))
                        .foregroundStyle(TWColor.ink3)
                        .multilineTextAlignment(.center)
                    action
                    Button {
                        TWHaptic.tap(.light)
                        addDemo()
                    } label: {
                        Text("先放一段示例，看看复盘长什么样")
                            .font(.tw(10.5, .semibold))
                            .foregroundStyle(TWColor.ink3)
                    }
                    .buttonStyle(.twQuiet)
                }
                .padding(.horizontal, 22)
                .padding(.top, 24)
                .padding(.bottom, 40)
            }
        }
        .onDisappear { if rec.recording { rec.cancel() } }
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("手机补录")
                    .font(.tw(26, .heavy, .rounded))
                    .foregroundStyle(TWColor.ink)
                Text("录一段现在的声音，和手表录音进同一条时间线")
                    .font(.tw(11.5))
                    .foregroundStyle(TWColor.ink3)
            }
            Spacer()
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.tw(13, .bold))
                    .foregroundStyle(TWColor.ink2)
                    .frame(width: 34, height: 34)
                    .background { Circle().fill(TWColor.glass(0.5)) }
            }
            .buttonStyle(.twQuiet)
        }
    }

    private var orb: some View {
        ZStack {
            ForEach(0..<3, id: \.self) { i in
                orbRing(i)
            }
            orbGlow
            orbContent
        }
        .frame(height: 280)
        .onAppear { pulse = true }
    }

    private func orbRing(_ i: Int) -> some View {
        let opacity = 0.18 - Double(i) * 0.04
        let size = 170 + CGFloat(i) * 52
        let delay = Double(i) * 0.18
        return Circle()
            .stroke(TWColor.mint.opacity(opacity), lineWidth: 1)
            .frame(width: size, height: size)
            .scaleEffect(rec.recording && pulse ? 1.06 : 0.98)
            .animation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true).delay(delay), value: pulse)
    }

    private var orbGlow: some View {
        Circle()
            .fill(RadialGradient(colors: [TWColor.mint.opacity(0.30), TWColor.mint.opacity(0.05)],
                                 center: .center, startRadius: 4, endRadius: 120))
            .frame(width: 190, height: 190)
    }

    private var orbContent: some View {
        VStack(spacing: 6) {
            Text(rec.recording ? rec.elapsedText : "00:00")
                .font(.tw(44, .heavy, .rounded))
                .foregroundStyle(TWColor.ink)
                .monospacedDigit()
                .contentTransition(.numericText())
            Text(rec.recording ? "录音中" : "准备录音")
                .font(.tw(10.5, .semibold))
                .tracking(2)
                .foregroundStyle(TWColor.mint)
            orbBars
        }
    }

    private var orbBars: some View {
        HStack(alignment: .bottom, spacing: 3) {
            ForEach(0..<16, id: \.self) { i in
                let wave: CGFloat = 0.6 + CGFloat(abs(sin(Double(i) * 0.7)))
                let h: CGFloat = max(4, CGFloat(rec.level) * 26 * wave)
                Capsule()
                    .fill(TWColor.mint.opacity(rec.recording ? 0.75 : 0.22))
                    .frame(width: 3, height: h)
            }
        }
        .frame(height: 30)
    }

    private var action: some View {
        Button {
            TWHaptic.tap(.rigid)
            if rec.recording { finish() }
            else {
                Task {
                    if await rec.start() { saved = false }
                }
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: rec.recording ? "stop.fill" : "mic.fill")
                    .font(.tw(16, .bold))
                Text(rec.recording ? "结束并保存" : "开始录音")
                    .font(.tw(15, .bold))
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background {
                Capsule().fill(LinearGradient(colors: rec.recording ? [TWColor.coral, Color(red: 0.95, green: 0.35, blue: 0.42)] : [TWColor.mint, TWColor.mintSoft],
                                              startPoint: .leading, endPoint: .trailing))
            }
            .shadow(color: (rec.recording ? TWColor.coral : TWColor.mint).opacity(0.24), radius: 12, y: 5)
        }
        .buttonStyle(.twQuiet)
    }

    private func finish() {
        guard let (url, duration) = rec.stop() else { return }
        let key = DateFormatter.twDay.string(from: Date())
        let seg = MemorySegment(date: key, start: Date().addingTimeInterval(-duration),
                                duration: duration, source: "phone",
                                file: url.lastPathComponent, transcript: "",
                                tag: "补录", transferred: true)
        memory.addSegment(seg)
        saved = true
        TWHaptic.success()
        Task { @MainActor in
            if let url = memory.fileURL(for: seg),
               let text = await TWMemoryTranscriber.shared.transcribe(url: url), !text.isEmpty {
                memory.updateTranscript(segmentID: seg.id, text: text)
                await memory.regenerateSummary(for: seg.date, useAI: true)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { dismiss() }
    }

    private func addDemo() {
        let now = Date()
        let seg = MemorySegment(date: DateFormatter.twDay.string(from: now),
                                start: now.addingTimeInterval(-420),
                                duration: 420, source: "demo", file: nil,
                                transcript: "这是一段示例补录：先把界面和复盘跑通，真录音接上之后就是同一套流程。",
                                tag: "示例", transferred: true, important: true)
        memory.addSegment(seg)
        Task { await memory.regenerateSummary(for: seg.date, useAI: false) }
        TWHaptic.success()
        dismiss()
    }
}
