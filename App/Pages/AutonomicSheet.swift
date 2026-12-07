import SwiftUI
import UIKit

/// 60 秒自主神经测试：摄像头 PPG 同时解析 SDNN 与 RMSSD。
/// 这不是医疗诊断，只是把“紧绷 / 平衡 / 松弛”做成可看见的趋势。
struct AutonomicSheet: View {
    @StateObject private var meter = PulseMeter()
    @Environment(\.dismiss) private var dismiss

    @AppStorage("tw.autonomic.score") private var savedScore = 0
    @AppStorage("tw.autonomic.sdnn") private var savedSDNN = 0
    @AppStorage("tw.autonomic.rmssd") private var savedRMSSD = 0
    @AppStorage("tw.autonomic.bpm") private var savedBPM = 0
    @AppStorage("tw.autonomic.date") private var savedDate = ""

    @State private var saved = false

    private var progress: Double {
        meter.duration > 0 ? min(meter.elapsed / meter.duration, 1) : 0
    }

    private var score: Int {
        guard meter.hrv > 0 else { return 0 }
        // RMSSD 15–80ms 映射到 0–100，再用 SDNN 做轻微校正
        let base = min(max((Double(meter.hrv) - 15) / 65, 0), 1) * 100
        let sdnnBonus = min(max((Double(meter.sdnn) - 20) / 100, 0), 0.18) * 100
        return Int(min(max(base + sdnnBonus, 0), 100))
    }

    private var stateText: String {
        switch score {
        case 0..<35: return "偏紧绷"
        case 35..<65: return "基本平衡"
        default: return "比较松弛"
        }
    }

    private var stateColor: Color {
        switch score {
        case 0..<35: return Color(red: 1.0, green: 0.55, blue: 0.48)
        case 35..<65: return Color(red: 0.98, green: 0.76, blue: 0.38)
        default: return Color(red: 0.46, green: 0.92, blue: 0.76)
        }
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.04, green: 0.05, blue: 0.10),
                    Color(red: 0.10, green: 0.09, blue: 0.19),
                    Color(red: 0.05, green: 0.14, blue: 0.16)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 18) {
                    topBar

                    if meter.finished {
                        resultView
                    } else if meter.running {
                        measuringView
                    } else {
                        introView
                    }
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 28)
            }
        }
        .onDisappear { meter.stop() }
        .onChange(of: meter.finished) { _, done in
            if done && !saved { saveResult() }
        }
    }

    private var topBar: some View {
        HStack {
            Button {
                meter.stop()
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.tw(15, .bold))
                    .foregroundStyle(TWColor.glass(0.85))
                    .frame(width: 38, height: 38)
                    .background { Circle().fill(TWColor.glass(0.12)) }
            }
            .buttonStyle(.twQuiet)

            Spacer()

            Text("自主神经")
                .font(.tw(15, .semibold))
                .foregroundStyle(TWColor.glass(0.8))

            Spacer()

            Color.clear.frame(width: 38, height: 38)
        }
        .padding(.top, 8)
    }

    private var introView: some View {
        VStack(spacing: 20) {
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(colors: [
                            Color(red: 0.46, green: 0.92, blue: 0.76).opacity(0.28),
                            Color.clear
                        ], center: .center, startRadius: 2, endRadius: 140)
                    )
                    .frame(width: 270, height: 270)
                    .blur(radius: 8)

                Circle()
                    .stroke(TWColor.glass(0.12), lineWidth: 1)
                    .frame(width: 210, height: 210)

                VStack(spacing: 6) {
                    Text("60")
                        .font(.tw(78, .heavy))
                        .foregroundStyle(.white)
                    Text("SECONDS")
                        .font(TWFont.caption.weight(.semibold))
                        .tracking(3)
                        .foregroundStyle(TWColor.glass(0.45))
                }
            }
            .padding(.top, 10)

            VStack(spacing: 8) {
                Text("把一天的压力，测成一条曲线")
                    .font(.tw(23, .heavy))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)

                Text("食指盖住后置镜头和闪光灯，坐稳、别说话。\n同时解析 SDNN 与 RMSSD，给出 0–100 松弛度。")
                    .font(.tw(13.5, .regular))
                    .foregroundStyle(TWColor.glass(0.55))
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
            }

            HStack(spacing: 10) {
                metricHint("SDNN", "整体变异")
                metricHint("RMSSD", "逐拍差异")
                metricHint("HRV", "压力趋势")
            }

            if savedScore > 0 {
                HStack(spacing: 10) {
                    Image(systemName: "clock.arrow.circlepath")
                        .foregroundStyle(stateColorFor(savedScore))
                    Text("上次 \(savedScore) / 100 · \(savedDate)")
                        .font(TWFont.caption)
                        .foregroundStyle(TWColor.glass(0.55))
                    Spacer()
                }
                .padding(12)
                .background { RoundedRectangle(cornerRadius: 14, style: .continuous).fill(TWColor.glass(0.06)) }
            }

            Button {
                saved = false
                meter.start(seconds: 60)
            } label: {
                Text("开始 60 秒测试")
                    .font(.tw(16, .bold))
                    .foregroundStyle(Color(red: 0.04, green: 0.10, blue: 0.09))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background {
                        Capsule().fill(
                            LinearGradient(colors: [
                                Color(red: 0.55, green: 0.96, blue: 0.80),
                                Color(red: 0.38, green: 0.82, blue: 0.72)
                            ], startPoint: .leading, endPoint: .trailing)
                        )
                    }
            }
            .buttonStyle(.twQuiet)
            .padding(.top, 2)
        }
    }

    private var measuringView: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .stroke(TWColor.glass(0.10), lineWidth: 10)
                    .frame(width: 244, height: 244)

                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(
                        AngularGradient(colors: [
                            Color(red: 0.46, green: 0.92, blue: 0.76),
                            Color(red: 0.55, green: 0.60, blue: 0.98),
                            Color(red: 0.96, green: 0.62, blue: 0.80)
                        ], center: .center),
                        style: StrokeStyle(lineWidth: 10, lineCap: .round)
                    )
                    .frame(width: 244, height: 244)
                    .rotationEffect(.degrees(-90))

                Circle()
                    .fill(Color(red: 0.46, green: 0.92, blue: 0.76).opacity(0.10))
                    .frame(width: 180, height: 180)
                    .scaleEffect(breatheScale)
                    .animation(.easeInOut(duration: 4).repeatForever(autoreverses: true), value: breatheScale)

                VStack(spacing: 3) {
                    Text("\(Int(ceil(meter.duration - meter.elapsed)))")
                        .font(.tw(70, .heavy))
                        .foregroundStyle(.white)
                        .monospacedDigit()
                        .contentTransition(.numericText())

                    Text("秒")
                        .font(TWFont.caption)
                        .foregroundStyle(TWColor.glass(0.5))
                }
            }
            .padding(.top, 14)

            Text(breatheText)
                .font(.tw(15, .semibold))
                .foregroundStyle(TWColor.glass(0.75))

            HStack(spacing: 10) {
                liveMetric("BPM", meter.bpm > 0 ? "\(meter.bpm)" : "--")
                liveMetric("RMSSD", meter.hrv > 0 ? "\(meter.hrv)" : "--")
                liveMetric("SDNN", meter.sdnn > 0 ? "\(meter.sdnn)" : "--")
            }

            waveView
                .frame(height: 92)
                .padding(.top, 4)

            Text(meter.errorText ?? meter.quality)
                .font(.tw(12.5, .medium))
                .foregroundStyle(meter.errorText == nil ? TWColor.glass(0.5) : Color(red: 1, green: 0.55, blue: 0.55))
                .multilineTextAlignment(.center)

            Button {
                meter.stop()
            } label: {
                Text("提前结束")
                    .font(.tw(13, .semibold))
                    .foregroundStyle(TWColor.glass(0.55))
                    .padding(.horizontal, 20)
                    .padding(.vertical, 9)
                    .background { Capsule().stroke(TWColor.glass(0.16), lineWidth: 1) }
            }
            .buttonStyle(.twQuiet)
            .padding(.top, 4)
        }
    }

    private var resultView: some View {
        VStack(spacing: 18) {
            VStack(spacing: 4) {
                Text("\(score)")
                    .font(.tw(92, .heavy))
                    .foregroundStyle(stateColor)
                    .monospacedDigit()
                Text("松弛度 / 100")
                    .font(TWFont.caption.weight(.semibold))
                    .tracking(1.5)
                    .foregroundStyle(TWColor.glass(0.45))
                Text(stateText)
                    .font(.tw(20, .heavy))
                    .foregroundStyle(.white)
                    .padding(.top, 4)
            }
            .padding(.top, 8)

            Text(scoreAdvice)
                .font(.tw(13.5, .regular))
                .foregroundStyle(TWColor.glass(0.6))
                .multilineTextAlignment(.center)
                .lineSpacing(4)
                .padding(.horizontal, 8)

            HStack(spacing: 10) {
                resultMetric("SDNN", "\(meter.sdnn)", "ms", Color(red: 0.55, green: 0.62, blue: 0.98))
                resultMetric("RMSSD", "\(meter.hrv)", "ms", Color(red: 0.46, green: 0.92, blue: 0.76))
                resultMetric("心率", "\(meter.bpm)", "BPM", Color(red: 0.96, green: 0.62, blue: 0.80))
            }

            waveView
                .frame(height: 100)
                .padding(10)
                .background {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(TWColor.glass(0.05))
                }

            VStack(alignment: .leading, spacing: 8) {
                Text("这次测到了什么")
                    .font(.tw(14, .bold))
                    .foregroundStyle(.white)
                Text("SDNN 反映整段 60 秒内所有 RR 间期的总波动；RMSSD 反映相邻两拍的快速变化。两者一起看，比单看一个 HRV 数字更稳。")
                    .font(.tw(12.5, .regular))
                    .foregroundStyle(TWColor.glass(0.52))
                    .lineSpacing(3)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(TWColor.glass(0.05))
            }

            HStack(spacing: 10) {
                Button {
                    saved = false
                    meter.start(seconds: 60)
                } label: {
                    Text("再测一次")
                        .font(.tw(14, .bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background { Capsule().fill(TWColor.glass(0.10)) }
                }
                .buttonStyle(.twQuiet)

                Button {
                    dismiss()
                } label: {
                    Text("收下这次")
                        .font(.tw(14, .bold))
                        .foregroundStyle(Color(red: 0.04, green: 0.10, blue: 0.09))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background { Capsule().fill(stateColor) }
                }
                .buttonStyle(.twQuiet)
            }
            .padding(.top, 4)

            Text("不是医疗诊断，只用于观察自己的趋势。")
                .font(.tw(10.5, .regular))
                .foregroundStyle(TWColor.glass(0.3))
        }
    }

    private var waveView: some View {
        GeometryReader { geo in
            let points = meter.wave
            ZStack {
                if points.count > 2 {
                    Path { p in
                        let w = geo.size.width
                        let h = geo.size.height
                        let stepX = w / CGFloat(max(points.count - 1, 1))
                        for (i, v) in points.enumerated() {
                            let x = CGFloat(i) * stepX
                            let y = h * 0.5 - CGFloat(v) * h * 0.40
                            if i == 0 { p.move(to: CGPoint(x: x, y: y)) }
                            else { p.addLine(to: CGPoint(x: x, y: y)) }
                        }
                    }
                    .stroke(
                        LinearGradient(colors: [
                            Color(red: 0.46, green: 0.92, blue: 0.76).opacity(0.9),
                            Color(red: 0.55, green: 0.62, blue: 0.98).opacity(0.9)
                        ], startPoint: .leading, endPoint: .trailing),
                        style: StrokeStyle(lineWidth: 1.6, lineCap: .round)
                    )
                } else {
                    Capsule()
                        .fill(TWColor.glass(0.08))
                        .frame(width: 150, height: 2)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
    }

    private var breatheScale: CGFloat { meter.running ? 1.12 : 0.92 }

    private var breatheText: String {
        guard meter.running else { return "" }
        let cycle = Int(meter.elapsed) % 10
        return cycle < 4 ? "吸气 · 4 秒" : "呼气 · 6 秒"
    }

    private var scoreAdvice: String {
        switch score {
        case 0..<35: return "今天偏紧。先做 10 次慢呼气，或去走 5 分钟，再回来测一次。"
        case 35..<65: return "恢复在正常区间。今晚把睡眠和训练量一起看，别只盯一个数字。"
        default: return "今天比较松。适合做技术训练或复盘，不建议再堆高强度。"
        }
    }

    private func saveResult() {
        saved = true
        savedScore = score
        savedSDNN = meter.sdnn
        savedRMSSD = meter.hrv
        savedBPM = meter.bpm
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日 HH:mm"
        savedDate = f.string(from: Date())
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    private func metricHint(_ title: String, _ sub: String) -> some View {
        VStack(spacing: 3) {
            Text(title)
                .font(.tw(13, .heavy))
                .foregroundStyle(TWColor.glass(0.8))
            Text(sub)
                .font(.tw(10, .regular))
                .foregroundStyle(TWColor.glass(0.38))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background { RoundedRectangle(cornerRadius: 12, style: .continuous).fill(TWColor.glass(0.05)) }
    }

    private func liveMetric(_ title: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.tw(19, .heavy))
                .foregroundStyle(.white)
                .monospacedDigit()
            Text(title)
                .font(.tw(9.5, .semibold))
                .tracking(1)
                .foregroundStyle(TWColor.glass(0.4))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 9)
        .background { RoundedRectangle(cornerRadius: 12, style: .continuous).fill(TWColor.glass(0.06)) }
    }

    private func resultMetric(_ title: String, _ value: String, _ unit: String, _ tint: Color) -> some View {
        VStack(spacing: 3) {
            Text(value)
                .font(.tw(22, .heavy))
                .foregroundStyle(tint)
                .monospacedDigit()
            Text("\(title) · \(unit)")
                .font(.tw(9.5, .semibold))
                .foregroundStyle(TWColor.glass(0.42))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(tint.opacity(0.08))
                .overlay {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(tint.opacity(0.16), lineWidth: 1)
                }
        }
    }

    private func stateColorFor(_ score: Int) -> Color {
        if score < 35 { return Color(red: 1.0, green: 0.55, blue: 0.48) }
        if score < 65 { return Color(red: 0.98, green: 0.76, blue: 0.38) }
        return Color(red: 0.46, green: 0.92, blue: 0.76)
    }
}
