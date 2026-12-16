import SwiftUI
import UIKit
import AVFoundation

// MARK: - 某一天的详情

struct MemoryDayDetailSheet: View {
    @EnvironmentObject private var store: TWStore
    @Environment(\.dismiss) private var dismiss
    let day: MemoryDay
    @StateObject private var player = MemoryPlayer()
    @StateObject private var memory = TWMemoryStore.shared
    @State private var showDelete = false

    private var segments: [MemorySegment] {
        day.segments.sorted { $0.start < $1.start }
    }

    private var firstAudio: URL? {
        segments.compactMap { memory.fileURL(for: $0) }.first
    }

    var body: some View {
        ZStack {
            AuroraBG()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 13) {
                    header
                    stats
                    waveform
                    summary
                    exportRow
                    timeline
                    privacy
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 34)
            }
        }
        .confirmationDialog("删除这一天的记忆？", isPresented: $showDelete, titleVisibility: .visible) {
            Button("删除音频和文字", role: .destructive) {
                memory.deleteDay(day.date)
                dismiss()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("删除后无法恢复。如果只想省空间，可以只清音频、保留文字。")
        }
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 5) {
                Text(day.shortDateText)
                    .font(.tw(30, .heavy, .rounded))
                    .foregroundStyle(TWColor.ink)
                Text("\(day.weekdayText) · \(day.effectiveText) 有效人声")
                    .font(.tw(12))
                    .foregroundStyle(TWColor.ink3)
            }
            Spacer()
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.tw(13, .bold))
                    .foregroundStyle(TWColor.ink2)
                    .frame(width: 33, height: 33)
                    .background { Circle().fill(TWColor.glass(0.5)) }
            }
            .buttonStyle(.twQuiet)
        }
        .padding(.top, 22)
    }

    private var stats: some View {
        HStack(spacing: 8) {
            stat("有效人声", day.effectiveText, TWColor.mint)
            stat("对话段", "\(segments.count)", TWColor.purple)
            stat("占用", day.storageText, TWColor.blue)
        }
    }

    private func stat(_ label: String, _ value: String, _ tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.tw(9.5, .semibold))
                .foregroundStyle(TWColor.ink3)
            Text(value)
                .font(.tw(14, .heavy, .rounded))
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(11)
        .twGlass(radius: 15)
    }

    private var waveform: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("全天波形")
                    .font(.tw(12, .semibold))
                    .foregroundStyle(TWColor.ink2)
                Spacer()
                if let firstAudio {
                    Button {
                        player.toggle(url: firstAudio, id: UUID())
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: player.playing ? "pause.fill" : "play.fill")
                                .font(.tw(9, .bold))
                            Text(player.playing ? "播放中" : "试听第一段")
                                .font(.tw(10, .semibold))
                        }
                        .foregroundStyle(TWColor.mint)
                    }
                    .buttonStyle(.twQuiet)
                }
            }
            MemoryWaveform(seed: abs(day.date.hashValue), bars: 56, height: 52)
        }
        .padding(13)
        .twGlass(radius: 18)
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 5) {
                Image(systemName: "sparkles")
                    .font(.tw(12, .semibold))
                    .foregroundStyle(TWColor.purple)
                Text("AI 复盘")
                    .font(.tw(13, .bold))
                    .foregroundStyle(TWColor.ink)
                Spacer()
                ForEach(day.keywords.prefix(2), id: \.self) { k in
                    Text(k)
                        .font(.tw(9.5, .semibold))
                        .foregroundStyle(TWColor.purple)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background { Capsule().fill(TWColor.purple.opacity(0.09)) }
                }
            }
            Text(day.summary.isEmpty ? MemoryAI.local(day).summary : day.summary)
                .font(.tw(12.5))
                .foregroundStyle(TWColor.ink2)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .twGlass(radius: 18, tint: TWColor.purple, tintAmount: 0.03)
    }

    private var exportRow: some View {
        VStack(spacing: 8) {
            ShareLink(item: memory.transcriptText(for: day), subject: Text("Persist 记忆 · \(day.shortDateText)")) {
                exportButton(icon: "doc.text", title: "导出这一天的文字", tint: TWColor.ink, filled: true)
            }
            .buttonStyle(.twQuiet)

            if let firstAudio {
                ShareLink(item: firstAudio, subject: Text("Persist 记忆音频")) {
                    exportButton(icon: "waveform", title: "导出第一段音频", tint: TWColor.mint, filled: false)
                }
                .buttonStyle(.twQuiet)
            }
        }
    }

    private func exportButton(icon: String, title: String, tint: Color, filled: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.tw(13, .semibold))
            Text(title)
                .font(.tw(12, .bold))
            Spacer()
            Image(systemName: "square.and.arrow.up")
                .font(.tw(11, .semibold))
        }
        .foregroundStyle(filled ? .white : tint)
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(filled ? AnyShapeStyle(TWColor.solidInk) : AnyShapeStyle(TWColor.glass(0.45)))
        }
        .overlay {
            if !filled {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(TWColor.glass(0.6), lineWidth: 0.7)
            }
        }
    }

    private var timeline: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("对话时间点")
                    .font(.tw(15, .bold))
                    .foregroundStyle(TWColor.ink)
                Spacer()
                Text("\(segments.count) 段")
                    .font(.tw(10.5))
                    .foregroundStyle(TWColor.ink3)
            }
            ForEach(segments) { s in
                HStack(alignment: .top, spacing: 9) {
                    VStack(spacing: 3) {
                        Text(s.timeText)
                            .font(.tw(10.5, .heavy, .rounded))
                            .foregroundStyle(TWColor.mint)
                        if let u = memory.fileURL(for: s) {
                            Button {
                                player.toggle(url: u, id: s.id)
                            } label: {
                                Image(systemName: player.playingID == s.id ? "pause.circle.fill" : "play.circle.fill")
                                    .font(.tw(14))
                                    .foregroundStyle(TWColor.mint)
                            }
                            .buttonStyle(.twQuiet)
                        }
                    }
                    .frame(width: 42)

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 5) {
                            Text(s.tag)
                                .font(.tw(10, .bold))
                                .foregroundStyle(TWColor.purple)
                            Text(s.durationText)
                                .font(.tw(9.5))
                                .foregroundStyle(TWColor.ink3)
                            if s.source == "watch" { Image(systemName: "applewatch").font(.tw(9)).foregroundStyle(TWColor.ink3) }
                        }
                        Text(s.transcript.isEmpty ? "（没有识别到清晰人声）" : s.transcript)
                            .font(.tw(11.5))
                            .foregroundStyle(TWColor.ink2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                if s.id != segments.last?.id { Divider().opacity(0.45) }
            }
        }
        .padding(14)
        .twGlass(radius: 18)
    }

    private var privacy: some View {
        Button(role: .destructive) {
            showDelete = true
        } label: {
            Text("删除这一天的记忆")
                .font(.tw(10.5, .semibold))
                .foregroundStyle(TWColor.coral.opacity(0.85))
        }
        .buttonStyle(.twQuiet)
        .padding(.top, 4)
    }
}

// MARK: - 波形

struct MemoryWaveform: View {
    let seed: Int
    let bars: Int
    var height: CGFloat = 40

    private var values: [CGFloat] {
        var v = seed == 0 ? 17 : seed
        return (0..<bars).map { i in
            v = (v &* 1103515245 &+ 12345) & 0x7fff_ffff
            let base = 0.18 + CGFloat(abs(v) % 100) / 160.0
            let envelope = sin(Double(i) / Double(max(1, bars - 1)) * .pi)
            return min(1, base * CGFloat(0.45 + envelope * 0.75))
        }
    }

    var body: some View {
        HStack(alignment: .center, spacing: 2) {
            ForEach(Array(values.enumerated()), id: \.offset) { i, v in
                Capsule()
                    .fill(LinearGradient(colors: [TWColor.mint.opacity(0.9), TWColor.purple.opacity(0.45)],
                                         startPoint: .bottom, endPoint: .top))
                    .frame(maxWidth: .infinity)
                    .frame(height: max(3, v * height))
            }
        }
        .frame(height: height)
    }
}

// MARK: - 音频播放

final class MemoryPlayer: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published var playingID: UUID?
    @Published var playing = false
    private var player: AVAudioPlayer?
    private var currentID: UUID?

    func toggle(url: URL, id: UUID) {
        if playing, currentID == id {
            player?.pause()
            playing = false
            return
        }
        do {
            if player == nil || currentID != id {
                let p = try AVAudioPlayer(contentsOf: url)
                p.delegate = self
                p.prepareToPlay()
                player = p
                currentID = id
            }
            player?.play()
            playingID = id
            playing = true
        } catch {
            playing = false
            playingID = nil
        }
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            self.playing = false
            self.playingID = nil
        }
    }
}

// MARK: - 记忆设置

struct MemorySettingsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var memory = TWMemoryStore.shared
    @State private var showPurge = false
    @State private var showFaces = false

    var body: some View {
        ZStack {
            AuroraBG()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    header
                    retentionCard
                    storageCard
                    faceCard
                    privacyCard
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 34)
            }
        }
        .confirmationDialog("清掉所有已下载的音频？", isPresented: $showPurge, titleVisibility: .visible) {
            Button("清音频，保留文字", role: .destructive) {
                memory.purgeAudio()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("时间线、AI 复盘和待办都会留下，只释放音频占用的空间。")
        }
        .sheet(isPresented: $showFaces) {
            WatchFaceGallerySheet()
                .presentationDetents([.large])
                .presentationCornerRadius(28)
        }
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("记忆设置")
                    .font(.tw(26, .heavy, .rounded))
                    .foregroundStyle(TWColor.ink)
                Text("音频留在本机，不上传；AI 复盘可选用你自己的 Key")
                    .font(.tw(11))
                    .foregroundStyle(TWColor.ink3)
            }
            Spacer()
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.tw(13, .bold))
                    .foregroundStyle(TWColor.ink2)
                    .frame(width: 33, height: 33)
                    .background { Circle().fill(TWColor.glass(0.5)) }
            }
            .buttonStyle(.twQuiet)
        }
        .padding(.top, 20)
    }

    private var retentionCard: some View {
        VStack(alignment: .leading, spacing: 11) {
            Text("保留时长")
                .font(.tw(14, .bold))
                .foregroundStyle(TWColor.ink)
            HStack(spacing: 6) {
                ForEach([3, 7, 14, 30], id: \.self) { d in
                    Button {
                        TWHaptic.tap(.light)
                        withAnimation(.snappy(duration: 0.2)) { memory.retentionDays = d }
                    } label: {
                        Text("\(d) 天")
                            .font(.tw(12, .bold))
                            .foregroundStyle(memory.retentionDays == d ? .white : TWColor.ink2)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background {
                                Capsule().fill(memory.retentionDays == d
                                               ? AnyShapeStyle(LinearGradient(colors: [TWColor.purple, TWColor.violet], startPoint: .leading, endPoint: .trailing))
                                               : AnyShapeStyle(TWColor.glass(0.45)))
                            }
                    }
                    .buttonStyle(.twQuiet)
                }
            }
            Toggle(isOn: $memory.autoBackup) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("自动收手表录音")
                        .font(.tw(12.5, .semibold))
                        .foregroundStyle(TWColor.ink)
                    Text("手表在附近时，后台把新片段传过来")
                        .font(.tw(10.5))
                        .foregroundStyle(TWColor.ink3)
                }
            }
            .tint(TWColor.mint)
        }
        .padding(14)
        .twGlass(radius: 20)
    }

    private var storageCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("本机占用")
                    .font(.tw(14, .bold))
                    .foregroundStyle(TWColor.ink)
                Spacer()
                Text(memory.allStorageText)
                    .font(.tw(14, .heavy, .rounded))
                    .foregroundStyle(TWColor.blue)
            }
            Text("录音只在本机 Documents/twmemory；导出的 JSON 备份不含音频，重装前请单独导出音频。")
                .font(.tw(10.5))
                .foregroundStyle(TWColor.ink3)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                showPurge = true
            } label: {
                Text("清掉已下载音频，保留文字")
                    .font(.tw(11, .semibold))
                    .foregroundStyle(TWColor.coral)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 7)
                    .background { Capsule().fill(TWColor.coral.opacity(0.09)) }
            }
            .buttonStyle(.twQuiet)
        }
        .padding(14)
        .twGlass(radius: 20)
    }

    private var faceCard: some View {
        Button {
            TWHaptic.tap(.light)
            showFaces = true
        } label: {
            HStack(spacing: 11) {
                Image(systemName: "applewatch.side.right")
                    .font(.tw(16, .semibold))
                    .foregroundStyle(TWColor.purple)
                    .frame(width: 34, height: 34)
                    .background { Circle().fill(TWColor.purple.opacity(0.11)) }
                VStack(alignment: .leading, spacing: 2) {
                    Text("表盘主题")
                        .font(.tw(13.5, .bold))
                        .foregroundStyle(TWColor.ink)
                    Text("9 套 · 抬腕看到的是同一套颜色")
                        .font(.tw(10.5))
                        .foregroundStyle(TWColor.ink3)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.tw(10, .bold))
                    .foregroundStyle(TWColor.ink3)
            }
            .padding(14)
            .twGlass(radius: 20)
        }
        .buttonStyle(.twQuiet)
    }

    private var privacyCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("录音不上传", systemImage: "lock.shield.fill")
                .font(.tw(12, .bold))
                .foregroundStyle(TWColor.mint)
            Text("默认所有音频只在本机；AI 复盘只发送转写文字，且需要你自己在设置里配置 API Key。没有 Key 时用本地规则生成摘要。")
                .font(.tw(10.5))
                .foregroundStyle(TWColor.ink3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .twGlass(radius: 20)
    }
}

// MARK: - 9 套表盘

struct WatchFaceGallerySheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var phone = PhoneLink.shared
    @AppStorage("tw.watch.face") private var selected = "mist"

    var body: some View {
        ZStack {
            AuroraBG()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    header
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                        ForEach(WatchFaceStyle.all) { f in
                            faceCard(f)
                        }
                    }
                    Text("第三方 App 不能直接替换系统表盘。这里改的是 Persist 手表端抬腕看到的界面和复杂功能配色；系统表盘仍需在 Watch App 里手动添加 Persist 复杂功能。")
                        .font(.tw(10))
                        .foregroundStyle(TWColor.ink3)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 2)
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 34)
            }
        }
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("表盘主题")
                    .font(.tw(26, .heavy, .rounded))
                    .foregroundStyle(TWColor.ink)
                Text("9 套 · 选一套同步到手表")
                    .font(.tw(11))
                    .foregroundStyle(TWColor.ink3)
            }
            Spacer()
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.tw(13, .bold))
                    .foregroundStyle(TWColor.ink2)
                    .frame(width: 33, height: 33)
                    .background { Circle().fill(TWColor.glass(0.5)) }
            }
            .buttonStyle(.twQuiet)
        }
        .padding(.top, 20)
    }

    private func faceCard(_ f: WatchFaceStyle) -> some View {
        Button {
            TWHaptic.tap(.soft)
            selected = f.id
            phone.sendFace(f.id)
        } label: {
            VStack(spacing: 8) {
                WatchFacePreview(style: f, selected: selected == f.id)
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(f.name)
                            .font(.tw(12, .bold))
                            .foregroundStyle(TWColor.ink)
                        Text(f.subtitle)
                            .font(.tw(9.5))
                            .foregroundStyle(TWColor.ink3)
                    }
                    Spacer()
                    if selected == f.id {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.tw(14))
                            .foregroundStyle(f.accent)
                    }
                }
                .padding(.horizontal, 2)
            }
            .padding(8)
            .twGlass(radius: 18, tint: f.accent, tintAmount: selected == f.id ? 0.06 : 0)
        }
        .buttonStyle(.twQuiet)
    }
}

struct WatchFacePreview: View {
    let style: WatchFaceStyle
    var selected: Bool = false

    var body: some View {
        ZStack {
            if selected {
                WatchFaceLiveBackground(style: style)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            } else {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(style.gradient)
            }
            // 两团柔光，像表盘上的动态材质
            Circle()
                .fill(style.accent.opacity(0.32))
                .frame(width: 92, height: 92)
                .blur(radius: 24)
                .offset(x: -32, y: -34)
            Circle()
                .fill(style.accent2.opacity(0.22))
                .frame(width: 78, height: 78)
                .blur(radius: 22)
                .offset(x: 38, y: 42)

            VStack(spacing: 4) {
                HStack {
                    Text("10:09")
                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.55))
                    Spacer()
                    Image(systemName: style.symbol)
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(style.accent)
                }
                .padding(.horizontal, 9)
                .padding(.top, 8)

                Spacer(minLength: 0)
                Text("54:57")
                    .font(.system(size: 24, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .monospacedDigit()
                Text("正在记录")
                    .font(.system(size: 7, weight: .bold))
                    .tracking(1)
                    .foregroundStyle(style.accent)
                HStack(spacing: 8) {
                    miniMetric("102", "心率", style.accent2)
                    miniMetric("6.2k", "步数", style.accent)
                }
                .padding(.bottom, 9)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(height: 150)
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(selected ? style.accent.opacity(0.9) : .white.opacity(0.16), lineWidth: selected ? 1.6 : 0.7)
        }
        .shadow(color: style.accent.opacity(0.12), radius: 10, y: 4)
    }

    private func miniMetric(_ value: String, _ label: String, _ tint: Color) -> some View {
        VStack(spacing: 0) {
            Text(value)
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundStyle(tint)
            Text(label)
                .font(.system(size: 6, weight: .semibold))
                .foregroundStyle(.white.opacity(0.45))
        }
    }
}
