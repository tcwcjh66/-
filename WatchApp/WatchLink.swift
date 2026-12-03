import Foundation
import WatchConnectivity
import ClockKit
import WatchKit

/// 手表侧：接收手机推来的心率，回传自己的步数。不依赖 HealthKit。
final class WatchLink: NSObject, ObservableObject, WCSessionDelegate {
    static let shared = WatchLink()

    @Published var hr = 0
    @Published var hrv = 0
    @Published var phoneSteps = 0
    @Published var plan = ""
    @Published var day = ""
    @Published var sets = 0
    @Published var active = false
    @Published var water = 0
    @Published var waterTarget = 0
    @Published var picks: [String] = []
    @Published var activated = false
    @Published var reachable = false

    // 手表本地独立训练：不依赖手机也能开练、记组、计时
    @Published var localActive = false
    @Published var localSets = 0
    @Published var localStartedAt: Date?
    @Published var localRestEnd: Date?
    @Published var localMove = ""
    private var localSessionID = ""

    override init() {
        super.init()
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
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
        DispatchQueue.main.async { self.reachable = session.isReachable }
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
        }
    }
}
