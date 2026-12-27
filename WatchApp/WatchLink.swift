import Foundation
import WatchConnectivity
import ClockKit
import WatchKit
import AVFoundation

/// 手表侧：接收手机推来的心率，回传自己的步数。不依赖 HealthKit。
final class WatchLink: NSObject, ObservableObject, WCSessionDelegate {
    static let shared = WatchLink()

    @Published var hr = 0
    @Published var hrv = 0
    /// 3.112：手机最近一次心情打卡，用于腕上恢复卡
    @Published var mood = "ok"
    @Published var phoneSteps = 0
    @Published var plan = ""
    @Published var day = ""
    @Published var sets = 0
    @Published var active = false
    @Published var water = 0
    @Published var waterTarget = 0
    @Published var picks: [String] = []
    // 3.114：腕上训练看板摘要，随手机 applicationContext 一起同步
    @Published var weekSessions = 0
    @Published var weekSets = 0
    @Published var streak = 0
    @Published var monthSessions = 0
    @Published var monthTonnage: Double = 0
    @Published var recentTitle = ""
    @Published var recentDate = ""
    @Published var recentSets = 0
    @Published var prMove = ""
    @Published var prText = ""
    @Published var activated = false
    @Published var reachable = false

    // 手机训练中逐组卡：当前动作、可调的重量/次数、休息截止时间
    @Published var curMove = ""
    @Published var draftKg: Double = 20
    @Published var draftReps: Int = 8
    @Published var draftRir: Int = 2
    @Published var restEnd: Date?
    @Published var nextMove = ""
    @Published var planDone = 0
    @Published var planTotal = 0
    /// 离线完成但还没被手机确认的组数；重连会自动补传
    @Published var pendingSets = 0
    /// 刚在手表上调过重量/次数，短时间内别被手机推送的旧值覆盖
    private var draftEditedAt: Date = .distantPast

    // 随身记忆：手表本地录音，停止后通过 transferFile 回手机
    @Published var memoryRecording = false
    @Published var memoryElapsed: TimeInterval = 0
    @Published var memorySegments = 0
    @Published var memoryPending = 0
    @Published var memoryError: String?
    @Published var faceID = UserDefaults.standard.string(forKey: "tw.watch.face") ?? "mist"

    private var memoryRecorder: AVAudioRecorder?
    private var memoryStartedAt: Date?
    private var memoryTimer: Timer?

    // 手表本地独立训练：不依赖手机也能开练、记组、计时
    @Published var localActive = false
    @Published var localSets = 0
    @Published var localStartedAt: Date?
    @Published var localRestEnd: Date?
    @Published var localMove = ""
    private var localSessionID = ""

    private static let pendingSetsKey = "tw.watch.pendingSets.v1"

    override init() {
        super.init()
        pendingSets = Self.loadPendingSets().count
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    private static func loadPendingSets() -> [[String: Any]] {
        guard let data = UserDefaults.standard.data(forKey: pendingSetsKey),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return [] }
        return arr
    }

    private static func savePendingSets(_ arr: [[String: Any]]) {
        if let data = try? JSONSerialization.data(withJSONObject: arr) {
            UserDefaults.standard.set(data, forKey: pendingSetsKey)
        }
    }

    // MARK: - 手表独立训练

    var faceStyle: WatchFaceStyle { WatchFaceStyle.style(id: faceID) }

    // MARK: - 随身记忆

    func toggleMemory() {
        if memoryRecording { stopMemory() } else { startMemory() }
    }

    /// 抬腕/打开 App 时自动续录：已经授权就直接开，没授权不偷偷弹窗。
    /// 用户在「随身记忆」里手动打开开关时才允许弹一次权限。
    func autoStartMemory(prompt: Bool = false) {
        guard !memoryRecording else { return }
        let permission = AVAudioSession.sharedInstance().recordPermission
        if permission == .denied { return }
        if permission == .undetermined && !prompt { return }
        startMemory()
    }

    func startMemory() {
        guard !memoryRecording else { return }
        AVAudioSession.sharedInstance().requestRecordPermission { [weak self] ok in
            DispatchQueue.main.async {
                guard let self else { return }
                guard ok else {
                    self.memoryError = "请在手表设置里允许 Persist 使用麦克风"
                    return
                }
                do {
                    let session = AVAudioSession.sharedInstance()
                    try session.setCategory(.playAndRecord, mode: .default,
                                            options: [.mixWithOthers])
                    try session.setActive(true)
                    let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
                        .appendingPathComponent("memory", isDirectory: true)
                    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                    let name = "watch-\(Int(Date().timeIntervalSince1970)).m4a"
                    let url = dir.appendingPathComponent(name)
                    let settings: [String: Any] = [
                        AVFormatIDKey: kAudioFormatMPEG4AAC,
                        AVSampleRateKey: 22_050,
                        AVNumberOfChannelsKey: 1,
                        AVEncoderBitRateKey: 48_000,
                        AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue
                    ]
                    let r = try AVAudioRecorder(url: url, settings: settings)
                    r.isMeteringEnabled = true
                    guard r.record() else {
                        self.memoryError = "录音启动失败，可能麦克风被占用"
                        return
                    }
                    self.memoryRecorder = r
                    self.memoryStartedAt = Date()
                    self.memoryElapsed = 0
                    self.memoryRecording = true
                    self.memoryError = nil
                    WKInterfaceDevice.current().play(.start)
                    self.memoryTimer?.invalidate()
                    self.memoryTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
                        DispatchQueue.main.async {
                            guard let self, let start = self.memoryStartedAt else { return }
                            self.memoryElapsed = Date().timeIntervalSince(start)
                        }
                    }
                    self.pushMemoryState()
                } catch {
                    self.memoryError = "录音失败：\(error.localizedDescription)"
                }
            }
        }
    }

    func stopMemory(upload: Bool = true) {
        guard let r = memoryRecorder, let start = memoryStartedAt else { return }
        let duration = max(0.5, Date().timeIntervalSince(start))
        r.stop()
        memoryTimer?.invalidate()
        memoryTimer = nil
        memoryRecorder = nil
        memoryStartedAt = nil
        memoryRecording = false
        memorySegments += 1
        memoryElapsed = 0
        WKInterfaceDevice.current().play(.success)
        if upload {
            let url = r.url
            let meta: [String: Any] = [
                "start": start.timeIntervalSince1970,
                "duration": duration,
                "source": "watch",
                "segments": memorySegments
            ]
            let transfer = WCSession.default.transferFile(url, metadata: meta)
            memoryPending += 1
            _ = transfer
        }
        pushMemoryState()
        reloadComplications()
    }

    func pushMemoryState() {
        let payload: [String: Any] = [
            "memoryState": [
                "recording": memoryRecording,
                "segments": memorySegments,
                "pending": memoryPending,
                "elapsed": memoryElapsed
            ],
            "at": Date().timeIntervalSince1970
        ]
        let s = WCSession.default
        guard s.activationState == .activated else { return }
        try? s.updateApplicationContext(payload)
        if s.isReachable { s.sendMessage(payload, replyHandler: nil) { _ in } }
    }

    func reloadComplications() {
        #if os(watchOS)
        let server = CLKComplicationServer.sharedInstance()
        for c in server.activeComplications ?? [] { server.reloadTimeline(for: c) }
        #endif
    }

    // MARK: - 手表独立训练

    func startLocal(move: String = "") {
        localActive = true
        localSets = 0
        localStartedAt = Date()
        localRestEnd = nil
        localMove = move.isEmpty ? (picks.first ?? "自由训练") : move
        localSessionID = UUID().uuidString
        WKInterfaceDevice.current().play(.click)
        refreshComplications()
    }

    func addLocalSet() {
        guard localActive else { return }
        localSets += 1
        localRestEnd = Date().addingTimeInterval(60)
        WKInterfaceDevice.current().play(.success)
        refreshComplications()
    }

    func endLocal() {
        guard localActive else { return }
        let minutes = max(1, Int(Date().timeIntervalSince(localStartedAt ?? Date()) / 60))
        let payload: [String: Any] = [
            "watchSessionEnd": [
                "id": localSessionID,
                "sets": localSets,
                "minutes": minutes,
                "moves": localMove.isEmpty ? [] : [localMove],
                "start": (localStartedAt ?? Date()).timeIntervalSince1970
            ]
        ]
        let wc = WCSession.default
        if wc.activationState == .activated {
            if wc.isReachable {
                wc.sendMessage(payload, replyHandler: nil) { _ in }
            }
            try? wc.updateApplicationContext(payload)
        }
        localActive = false
        localRestEnd = nil
        localMove = ""
        refreshComplications()
        WKInterfaceDevice.current().play(.success)
    }

    func refreshComplications() {
        #if os(watchOS)
        let server = CLKComplicationServer.sharedInstance()
        for c in server.activeComplications ?? [] {
            server.reloadTimeline(for: c)
        }
        #endif
    }

    // MARK: - 手机训练逐组卡

    func adjustKg(_ delta: Double) {
        draftEditedAt = Date()
        draftKg = max(0, min(500, ((draftKg + delta) * 2).rounded() / 2))
        WKInterfaceDevice.current().play(.click)
    }

    /// 数码表冠直接设重量，按 0.5 kg 取整。
    func setKg(_ value: Double) {
        let rounded = max(0, min(500, (value * 2).rounded() / 2))
        guard abs(rounded - draftKg) > 0.001 else { return }
        draftEditedAt = Date()
        draftKg = rounded
    }

    func adjustReps(_ delta: Int) {
        draftEditedAt = Date()
        draftReps = max(1, min(50, draftReps + delta))
        WKInterfaceDevice.current().play(.click)
    }

    /// 完成一组：先落到手表本地队列，再尝试发给手机；离线也不丢，重连后补传。
    func sendWatchSet() {
        guard !curMove.isEmpty else { return }
        let event = UUID().uuidString
        let entry: [String: Any] = [
            "event": event,
            "move": curMove,
            "weight": draftKg,
            "reps": draftReps,
            "rir": draftRir,
            "at": Date().timeIntervalSince1970
        ]
        var queue = Self.loadPendingSets()
        queue.append(entry)
        if queue.count > 50 { queue.removeFirst(queue.count - 50) }
        Self.savePendingSets(queue)
        pendingSets = queue.count
        draftEditedAt = .distantPast
        sets += 1
        restEnd = Date().addingTimeInterval(60)
        WKInterfaceDevice.current().play(.success)
        flushPendingWatchSets()
    }

    /// 把手表离线攒下的组批量补传给手机；手机按 event 去重并回 ACK 清队列。
    func flushPendingWatchSets() {
        let queue = Self.loadPendingSets()
        pendingSets = queue.count
        guard !queue.isEmpty else { return }
        let s = WCSession.default
        guard s.activationState == .activated else { return }
        let batch = Array(queue.suffix(20))
        let payload: [String: Any] = [
            "watchSets": batch,
            "at": Date().timeIntervalSince1970
        ]
        if s.isReachable {
            s.sendMessage(payload, replyHandler: { [weak self] reply in
                if let ids = reply["watchSetsAck"] as? [String], !ids.isEmpty {
                    DispatchQueue.main.async { self?.acknowledgeWatchSets(ids) }
                }
            }, errorHandler: { _ in })
        }
        try? s.updateApplicationContext(payload)
    }

    private func acknowledgeWatchSets(_ ids: [String]) {
        let set = Set(ids)
        let remain = Self.loadPendingSets().filter { !set.contains($0["event"] as? String ?? "") }
        Self.savePendingSets(remain)
        pendingSets = remain.count
        if !remain.isEmpty { flushPendingWatchSets() }
    }

    /// 训练中抬手点一下，手机补记一组
    func sendAddSet() {
        let s = WCSession.default
        guard s.activationState == .activated else { return }
        let p: [String: Any] = ["addSet": 1, "at": Date().timeIntervalSince1970]
        if s.isReachable {
            s.sendMessage(p, replyHandler: nil) { _ in }
        }
        try? s.updateApplicationContext(["addSet": 1, "at": Date().timeIntervalSince1970])
    }

    func sendOpenMove(_ name: String) {
        let s = WCSession.default
        guard s.activationState == .activated, !name.isEmpty else { return }
        let p: [String: Any] = ["openMove": name, "at": Date().timeIntervalSince1970]
        if s.isReachable {
            s.sendMessage(p, replyHandler: nil) { _ in }
        }
        try? s.updateApplicationContext(["openMove": name, "at": Date().timeIntervalSince1970])
    }

    /// 手表上直接补 250 / 300 ml；带事件 ID，手机两个通道都收到也只记一次。
    func sendAddWater(_ ml: Int) {
        guard ml > 0 else { return }
        let id = UUID().uuidString
        let p: [String: Any] = [
            "addWaterML": ml,
            "waterEvent": id,
            "at": Date().timeIntervalSince1970
        ]
        let s = WCSession.default
        guard s.activationState == .activated else { return }
        if s.isReachable {
            s.sendMessage(p, replyHandler: nil) { _ in }
        }
        try? s.updateApplicationContext(p)
    }

    func sendSteps(_ steps: Int) {
        let s = WCSession.default
        guard s.activationState == .activated else { return }
        let p: [String: Any] = ["watchSteps": steps, "at": Date().timeIntervalSince1970]
        try? s.updateApplicationContext(p)
        if s.isReachable {
            s.sendMessage(p, replyHandler: nil) { _ in }
        }
    }

    func session(_ session: WCSession,
                 activationDidCompleteWith activationState: WCSessionActivationState,
                 error: Error?) {
        DispatchQueue.main.async {
            self.activated = activationState == .activated
            self.reachable = session.isReachable
            if self.activated { self.flushPendingWatchSets() }
        }
    }

    // 同一个文件会被两个 SDK 各编一遍：watchos 把这两个方法标成 unavailable，
    // iphoneos（嵌入阶段生成 swiftmodule）却要求必须实现。只能按平台分支。
    #if os(watchOS)
    // watchOS 不实现
    #else
    func sessionDidBecomeInactive(_ session: WCSession) {}

    func sessionDidDeactivate(_ session: WCSession) {
        WCSession.default.activate()
    }
    #endif

    func sessionReachabilityDidChange(_ session: WCSession) {
        DispatchQueue.main.async {
            self.reachable = session.isReachable
            if session.isReachable { self.flushPendingWatchSets() }
        }
    }

    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        apply(applicationContext)
    }

    func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        apply(message)
    }

    private func apply(_ d: [String: Any]) {
        DispatchQueue.main.async {
            if let v = d["hr"] as? Int { self.hr = v }
            if let v = d["hrv"] as? Int { self.hrv = v }
            if let v = d["mood"] as? String { self.mood = v }
            if let v = d["steps"] as? Int { self.phoneSteps = v }
            if let v = d["plan"] as? String { self.plan = v }
            if let v = d["day"] as? String { self.day = v }
            if let v = d["sets"] as? Int { self.sets = v }
            if let v = d["active"] as? Int { self.active = v > 0 }
            if let v = d["water"] as? Int { self.water = v }
            if let v = d["waterTarget"] as? Int { self.waterTarget = v }
            if let v = d["picks"] as? [String] {
                self.picks = v
                if self.localMove.isEmpty, self.localActive, let first = v.first { self.localMove = first }
            }
            if let active = d["active"] as? Int, active == 0, self.localActive == false {
                self.localSets = 0
            }
            if let ids = d["watchSetsAck"] as? [String], !ids.isEmpty {
                self.acknowledgeWatchSets(ids)
            }
            if let v = d["liveMove"] as? String { self.curMove = v }
            let editedRecently = Date().timeIntervalSince(self.draftEditedAt) < 8
            if !editedRecently {
                if let v = (d["liveKg"] as? NSNumber)?.doubleValue, v > 0 { self.draftKg = v }
                if let v = (d["liveReps"] as? NSNumber)?.intValue, v > 0 { self.draftReps = v }
                if let v = (d["liveRir"] as? NSNumber)?.intValue { self.draftRir = v }
            }
            if let t = (d["liveRestEnd"] as? NSNumber)?.doubleValue {
                let end = t > 0 ? Date(timeIntervalSince1970: t) : nil
                if let end { if end > Date() { self.restEnd = end } else if self.restEnd != nil, (self.restEnd ?? .distantPast) <= Date() { self.restEnd = nil } }
                else { self.restEnd = nil }
            }
            if let v = d["liveNext"] as? String { self.nextMove = v }
            if let v = d["planDone"] as? Int { self.planDone = v }
            if let v = d["planTotal"] as? Int { self.planTotal = v }
            // 3.114：腕上训练看板
            var dashChanged = false
            if let v = (d["weekSessions"] as? NSNumber)?.intValue, v != self.weekSessions { self.weekSessions = v; dashChanged = true }
            if let v = (d["weekSets"] as? NSNumber)?.intValue, v != self.weekSets { self.weekSets = v; dashChanged = true }
            if let v = (d["streak"] as? NSNumber)?.intValue, v != self.streak { self.streak = v; dashChanged = true }
            if let v = (d["monthSessions"] as? NSNumber)?.intValue, v != self.monthSessions { self.monthSessions = v; dashChanged = true }
            if let v = (d["monthTonnage"] as? NSNumber)?.doubleValue, v != self.monthTonnage { self.monthTonnage = v; dashChanged = true }
            if let v = d["recentTitle"] as? String, v != self.recentTitle { self.recentTitle = v; dashChanged = true }
            if let v = d["recentDate"] as? String, v != self.recentDate { self.recentDate = v; dashChanged = true }
            if let v = (d["recentSets"] as? NSNumber)?.intValue, v != self.recentSets { self.recentSets = v; dashChanged = true }
            if let v = d["prMove"] as? String, v != self.prMove { self.prMove = v; dashChanged = true }
            if let v = d["prText"] as? String, v != self.prText { self.prText = v; dashChanged = true }
            if dashChanged { self.reloadComplications() }
            if let f = d["face"] as? String, !f.isEmpty {
                self.faceID = f
                UserDefaults.standard.set(f, forKey: "tw.watch.face")
                self.reloadComplications()
            }
            if let pull = d["memoryPull"] as? Bool, pull {
                self.pushMemoryState()
            }
            if let wake = d["memoryWake"] as? Bool, wake, !self.memoryRecording {
                self.startMemory()
            }
        }
    }

    func session(_ session: WCSession, didFinish fileTransfer: WCSessionFileTransfer, error: Error?) {
        DispatchQueue.main.async {
            self.memoryPending = max(0, self.memoryPending - 1)
            if error != nil { self.memoryError = "上传失败，等手机靠近再试" }
            self.pushMemoryState()
            self.reloadComplications()
        }
    }
}
