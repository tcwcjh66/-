import Foundation
import WatchConnectivity
import UIKit

/// iPhone 侧：与手表双向对讲。不依赖 HealthKit。
final class PhoneLink: NSObject, ObservableObject, WCSessionDelegate {
    static let shared = PhoneLink()

    @Published var paired = false
    @Published var installed = false
    @Published var reachable = false
    @Published var activated = false
    /// 手表是否正在全天录音；手表通过 applicationContext / message 回传。
    @Published var watchMemoryRecording = false
    @Published var watchPendingFiles = 0
    @Published var watchMemorySegments = 0

    var watchConnected: Bool { activated && paired && installed }

    weak var store: TWStore?
    /// 手表补水的 message / applicationContext 双通道去重
    private var lastWaterEvent: String?
    /// 手表完成一组的去重（message 和 applicationContext 会各来一遍）
    private var lastSetEvent: String?

    // 训练中逐组卡同步给手表：当前动作 / 重量 / 次数 / 余力 / 休息截止时间
    var liveMove = ""
    var liveKg: Double = 20
    var liveReps: Int = 8
    var liveRir: Int = 2
    var liveRestEnd: Date?
    var liveNext = ""
    var livePlanDone = 0
    var livePlanTotal = 0

    override init() {
        super.init()
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    func refresh() {
        let s = WCSession.default
        DispatchQueue.main.async {
            self.activated = s.activationState == .activated
            self.paired = s.isPaired
            self.installed = s.isWatchAppInstalled
            self.reachable = s.isReachable
        }
    }

    /// 把手机测到的心率推给手表
    func pushToWatch() {
        guard let store else { return }
        let s = WCSession.default
        guard s.activationState == .activated else { return }

        let plans = store.allPlans
        let pi = min(max(store.planPick, 0), max(plans.count - 1, 0))
        let tpl = plans[pi]
        let di = min(max(store.dayPick, 0), max(tpl.days.count - 1, 0))
        let day = tpl.days[di]

        let payload: [String: Any] = [
            "hr": store.measuredHR,
            "hrv": store.measuredHRV,
            "steps": store.pedometerSteps,
            "plan": tpl.name,
            "day": day.title,
            "sets": store.sessionSets,
            "active": store.sessionStart == nil ? 0 : 1,
            "water": store.waterCups,
            "waterTarget": store.waterTarget,
            "picks": TrainingEcosystem.todayPicks(store: store).map(\.move.name),
            "liveMove": liveMove,
            "liveKg": liveKg,
            "liveReps": liveReps,
            "liveRir": liveRir,
            "liveRestEnd": liveRestEnd?.timeIntervalSince1970 ?? 0,
            "liveNext": liveNext,
            "planDone": livePlanDone,
            "planTotal": livePlanTotal,
            "at": Date().timeIntervalSince1970
        ]

        try? s.updateApplicationContext(payload)
        if s.isReachable {
            s.sendMessage(payload, replyHandler: nil) { _ in }
        }
    }

    // MARK: - 随身记忆

    func requestWatchRecordings() {
        send(["memoryPull": true, "at": Date().timeIntervalSince1970])
    }

    func wakeWatchMemory() {
        send(["memoryWake": true, "at": Date().timeIntervalSince1970])
    }

    func sendFace(_ id: String) {
        UserDefaults.standard.set(id, forKey: "tw.watch.face")
        send(["face": id, "at": Date().timeIntervalSince1970])
    }

    /// 训练页把「逐组卡」当前状态同步给手表，然后立刻推一次。
    func syncLive(move: String, kg: Double, reps: Int, rir: Int,
                  restEnd: Date?, next: String, done: Int, total: Int) {
        liveMove = move
        liveKg = kg
        liveReps = reps
        liveRir = rir
        liveRestEnd = restEnd
        liveNext = next
        livePlanDone = done
        livePlanTotal = total
        pushToWatch()
    }

    private func send(_ payload: [String: Any]) {
        let s = WCSession.default
        guard s.activationState == .activated else { return }
        if s.isReachable {
            s.sendMessage(payload, replyHandler: nil) { _ in }
        }
        try? s.updateApplicationContext(payload)
    }

    func session(_ session: WCSession,
                 activationDidCompleteWith activationState: WCSessionActivationState,
                 error: Error?) {
        refresh()
    }

    func sessionDidBecomeInactive(_ session: WCSession) {}

    func sessionDidDeactivate(_ session: WCSession) {
        WCSession.default.activate()
    }

    func sessionReachabilityDidChange(_ session: WCSession) {
        refresh()
    }

    func sessionWatchStateDidChange(_ session: WCSession) {
        refresh()
    }

    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        apply(applicationContext)
    }

    func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        apply(message)
    }

    private func apply(_ d: [String: Any]) {
        DispatchQueue.main.async {
            if let v = d["watchSteps"] as? Int, v > 0 {
                self.store?.watchSteps = v
            }
            if let add = d["addSet"] as? Int, add > 0 {
                self.addSetFromWatch()
            }
            if let ml = d["addWaterML"] as? Int, ml > 0 {
                let event = d["waterEvent"] as? String ?? ""
                if event.isEmpty || event != self.lastWaterEvent {
                    self.lastWaterEvent = event
                    self.store?.addWaterML(ml)
                }
            }
            if let move = d["openMove"] as? String, !move.isEmpty {
                NotificationCenter.default.post(name: .twDeepLink, object: "lib:move:\(move)")
            }
            if let raw = d["watchSessionEnd"] as? [String: Any],
               let id = raw["id"] as? String,
               let sets = raw["sets"] as? Int,
               sets > 0 {
                let minutes = raw["minutes"] as? Int ?? 1
                let moves = raw["moves"] as? [String] ?? []
                let ts = raw["start"] as? Double ?? Date().timeIntervalSince1970
                self.store?.importWatchSession(id: id, sets: sets, minutes: minutes,
                                               moves: moves, start: Date(timeIntervalSince1970: ts))
                self.pushToWatch()
            }
            if let raw = d["watchSet"] as? [String: Any],
               let event = raw["event"] as? String, !event.isEmpty,
               event != self.lastSetEvent,
               let move = raw["move"] as? String, !move.isEmpty,
               let weight = (raw["weight"] as? NSNumber)?.doubleValue,
               let reps = (raw["reps"] as? NSNumber)?.intValue, reps > 0 {
                self.lastSetEvent = event
                let rir = (raw["rir"] as? NSNumber)?.intValue ?? 2
                self.applyWatchSet(move: move, weight: weight, reps: reps, rir: rir)
            }
            if let state = d["memoryState"] as? [String: Any] {
                self.watchMemoryRecording = state["recording"] as? Bool ?? false
                self.watchPendingFiles = state["pending"] as? Int ?? 0
                self.watchMemorySegments = state["segments"] as? Int ?? 0
            }
            if let face = d["face"] as? String, !face.isEmpty {
                UserDefaults.standard.set(face, forKey: "tw.watch.face")
            }
        }
    }

    // MARK: - 手表录音文件

    func session(_ session: WCSession, didReceive file: WCSessionFile) {
        let meta = file.metadata ?? [:]
        DispatchQueue.main.async {
            _ = TWMemoryStore.shared.importAudio(from: file.fileURL, metadata: meta)
            self.watchPendingFiles = max(0, self.watchPendingFiles - 1)
        }
    }

    func session(_ session: WCSession, didFinish fileTransfer: WCSessionFileTransfer, error: Error?) {
        DispatchQueue.main.async {
            if error == nil {
                self.watchPendingFiles = max(0, self.watchPendingFiles - 1)
            }
        }
    }

    /// 手表点「+1 组」：按当前动作的上一次重量/次数补一组，没开练就直接开
    private func addSetFromWatch() {
        guard let s = store else { return }
        let plans = s.allPlans
        let pi = min(max(s.planPick, 0), max(plans.count - 1, 0))
        let tpl = plans[pi]
        let di = min(max(s.dayPick, 0), max(tpl.days.count - 1, 0))
        let moves = tpl.days[di].items.map(\.name)
        if s.sessionStart == nil { s.startSession(moves: moves) }
        let name = s.sessionMoves.first ?? moves.first ?? "训练"
        let last = s.lastRecord(move: name)
        s.addSet(weight: last?.weight ?? 20, reps: last?.reps ?? 8,
                 move: name, rir: last?.rir ?? 2)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        pushToWatch()
    }

    /// 手表点「完成一组」：按手表上调过的重量/次数记进当前训练，再把新状态推回去。
    private func applyWatchSet(move: String, weight: Double, reps: Int, rir: Int) {
        guard let s = store else { return }
        if s.sessionStart == nil { s.startSession(moves: [move]) }
        liveMove = move
        liveKg = weight
        liveReps = reps
        liveRir = rir
        liveRestEnd = Date().addingTimeInterval(60)
        if let i = s.sessionMoves.firstIndex(of: move), i + 1 < s.sessionMoves.count {
            liveNext = s.sessionMoves[i + 1]
        } else {
            liveNext = ""
        }
        s.addSet(weight: weight, reps: reps, move: move, rir: rir)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        NotificationCenter.default.post(name: .twWatchSetDone, object: nil)
    }
}
