import Foundation
import AVFoundation
import AudioToolbox
import Combine

/// 手机端补录 / 连续录音。
///
/// 手表端负责“抬腕就能录”，手机端负责两件事：
/// 1. 没戴表时补录一段；
/// 2. 把已经录好的音频按片段收进 TWMemoryStore。
///
/// 录音本身用 AAC 单声道 22.05kHz，一分钟约 1.6MB；按 7 天保留，
/// 不把原始 PCM 堆在沙盒里。
final class TWMemoryRecorder: NSObject, ObservableObject {
    static let shared = TWMemoryRecorder()

    @Published private(set) var recording = false
    @Published private(set) var elapsed: TimeInterval = 0
    @Published private(set) var level: Float = 0
    @Published var error: String?

    private var recorder: AVAudioRecorder?
    private var timer: Timer?
    private var startedAt: Date?
    private var currentURL: URL?

    private override init() { super.init() }

    var elapsedText: String {
        let s = Int(elapsed)
        return String(format: "%02d:%02d", s / 60, s % 60)
    }

    func requestPermission() async -> Bool {
        await withCheckedContinuation { cont in
            AVAudioSession.sharedInstance().requestRecordPermission { ok in
                cont.resume(returning: ok)
            }
        }
    }

    func start() async -> Bool {
        guard !recording else { return true }
        let ok = await requestPermission()
        guard ok else {
            error = "没有麦克风权限。到「设置 → Persist → 麦克风」打开后再试。"
            return false
        }

        do {
            let session = AVAudioSession.sharedInstance()
            // mixWithOthers：听歌/播客时也能录，不把别人的声音掐掉。
            try session.setCategory(.playAndRecord, mode: .default,
                                    options: [.mixWithOthers, .allowBluetooth, .defaultToSpeaker])
            try session.setActive(true)

            let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            let dir = docs.appendingPathComponent("twmemory/audio", isDirectory: true)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let name = "mem-phone-\(Int(Date().timeIntervalSince1970))-\(UUID().uuidString.prefix(5)).m4a"
            let url = dir.appendingPathComponent(name)

            let settings: [String: Any] = [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: 22_050,
                AVNumberOfChannelsKey: 1,
                AVEncoderBitRateKey: 64_000,
                AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue
            ]
            let r = try AVAudioRecorder(url: url, settings: settings)
            r.isMeteringEnabled = true
            r.delegate = self
            guard r.record() else {
                error = "录音启动失败，可能是另一个 App 正在占用麦克风。"
                return false
            }
            recorder = r
            currentURL = url
            startedAt = Date()
            elapsed = 0
            level = 0
            recording = true
            error = nil

            timer?.invalidate()
            timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.tick() }
            }
            return true
        } catch {
            self.error = "录音失败：\(error.localizedDescription)"
            return false
        }
    }

    /// 返回 (文件, 时长)。调用方负责写入 TWMemoryStore。
    func stop() -> (URL, TimeInterval)? {
        guard let r = recorder, let url = currentURL, let started = startedAt else {
            reset()
            return nil
        }
        let duration = max(0.5, Date().timeIntervalSince(started))
        r.stop()
        reset()
        return (url, duration)
    }

    func cancel() {
        recorder?.stop()
        if let url = currentURL { try? FileManager.default.removeItem(at: url) }
        reset()
    }

    private func tick() {
        guard let r = recorder, recording else { return }
        r.updateMeters()
        let db = r.averagePower(forChannel: 0)
        // -60dB → 0，0dB → 1；开方让界面上的波形更敏感。
        let linear = max(0, min(1, (db + 60) / 60))
        level = sqrt(linear)
        if let startedAt { elapsed = Date().timeIntervalSince(startedAt) }
    }

    private func reset() {
        timer?.invalidate()
        timer = nil
        recorder = nil
        currentURL = nil
        startedAt = nil
        recording = false
        elapsed = 0
        level = 0
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

extension TWMemoryRecorder: AVAudioRecorderDelegate {
    func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        if !flag {
            Task { @MainActor in self.error = "录音意外结束，片段可能不完整。" }
        }
    }
}
