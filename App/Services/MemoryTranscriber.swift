import Foundation
import Speech
import AVFoundation

/// 本机语音转写：把记忆片段里的 m4a 切成 50 秒小块，逐块走系统 Speech，
/// 再拼回一段带标点的文字。音频不上传自己的服务器，只走 Apple 的识别通道。
final class TWMemoryTranscriber {
    static let shared = TWMemoryTranscriber()

    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "zh-CN"))
    private var authorized = false
    private let chunkSeconds: Double = 50

    private init() {}

    func requestPermission() async -> Bool {
        if authorized { return true }
        let status = await withCheckedContinuation { (cont: CheckedContinuation<SFSpeechRecognizerAuthorizationStatus, Never>) in
            SFSpeechRecognizer.requestAuthorization { cont.resume(returning: $0) }
        }
        authorized = (status == .authorized)
        return authorized
    }

    /// 返回整段文字；任何一块失败会跳过，但只要有一块成功就返回已识别部分。
    func transcribe(url: URL) async -> String? {
        guard await requestPermission(), let recognizer, recognizer.isAvailable else { return nil }
        let asset = AVURLAsset(url: url)
        let duration: Double
        do {
            duration = try await asset.load(.duration).seconds
        } catch {
            return nil
        }
        guard duration.isFinite, duration > 0.3 else { return nil }

        var pieces: [String] = []
        var cursor: Double = 0
        var guardCount = 0
        while cursor < duration && guardCount < 40 {
            guardCount += 1
            let length = min(chunkSeconds, duration - cursor)
            if length < 1.2 { break }
            guard let chunkURL = await export(asset: asset, start: cursor, length: length) else {
                cursor += length
                continue
            }
            defer { try? FileManager.default.removeItem(at: chunkURL) }
            if let text = await recognize(url: chunkURL, recognizer: recognizer), !text.isEmpty {
                pieces.append(text)
            }
            cursor += length
        }

        let joined = pieces.joined(separator: "，")
            .replacingOccurrences(of: "，，", with: "，")
            .trimmingCharacters(in: CharacterSet(charactersIn: "，, 。"))
        return joined.isEmpty ? nil : joined
    }

    private func export(asset: AVURLAsset, start: Double, length: Double) async -> URL? {
        guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else { return nil }
        let out = FileManager.default.temporaryDirectory
            .appendingPathComponent("tw-stt-\(UUID().uuidString.prefix(8)).m4a")
        session.outputURL = out
        session.outputFileType = .m4a
        session.timeRange = CMTimeRange(start: CMTime(seconds: start, preferredTimescale: 600),
                                        duration: CMTime(seconds: length, preferredTimescale: 600))
        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            session.exportAsynchronously { cont.resume() }
        }
        guard session.status == .completed else {
            try? FileManager.default.removeItem(at: out)
            return nil
        }
        return out
    }

    private func recognize(url: URL, recognizer: SFSpeechRecognizer) async -> String? {
        let request = SFSpeechURLRecognitionRequest(url: url)
        request.shouldReportPartialResults = false
        request.addsPunctuation = true
        request.taskHint = .dictation
        if recognizer.supportsOnDeviceRecognition {
            request.requiresOnDeviceRecognition = true
        }

        return await withCheckedContinuation { (cont: CheckedContinuation<String?, Never>) in
            var finished = false
            recognizer.recognitionTask(with: request) { result, error in
                guard !finished else { return }
                if let result, result.isFinal {
                    finished = true
                    cont.resume(returning: result.bestTranscription.formattedString)
                } else if error != nil {
                    finished = true
                    cont.resume(returning: nil)
                }
            }
        }
    }
}
