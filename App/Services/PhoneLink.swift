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
    /// 手表完成一组的去重（message 和 applicationContext 会各来一遍）；
    /// 用持久化集合保存最近 200 个 event，重装/重启后补传也不会重复记。
    private var seenSetEvents: [String] = []
    private var seenSetEventSet: Set<String> = []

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
        let stored = UserDefaults.standard.stringArray(forKey: "tw.watch.seenSetEvents.v1") ?? []
        seenSetEvents = stored
        seenSetEventSet = Set(stored)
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
        let dash = store.watchDashboardDigest()

        let payload: [String: Any] = [
            "hr": store.measuredHR,
            "hrv": store.measuredHRV,
            "mood": store.mood,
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
            // 3.114：腕上训练看板（本周进度 / 本月摘要 / 最近训练 / 最佳 PR）
            "weekSessions": dash.weekSessions,
            "weekSets": dash.weekSets,
            "streak": dash.streak,
            "monthSessions": dash.monthSessions,
            "monthTonnage": dash.monthTonnage,
            "recentTitle": dash.recentTitle,
            "recentDate": dash.recentDate,
            "recentSets": dash.recentSets,
            "prMove": dash.prMove,
            "prText": dash.prText,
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

    /// 手表离线补传用带回复的 sendMessage；先入队处理，再把 ACK 回给手表清本地队列。
    func session(_ session: WCSession, didReceiveMessage message: [String: Any],
                 replyHandler: @escaping ([String: Any]) -> Void) {
        let ids = (message["watchSets"] as? [[String: Any]])?
            .compactMap { $0["event"] as? String } ?? []
        apply(message)
        DispatchQueue.main.async {
            replyHandler(ids.isEmpty ? [:] : ["watchSetsAck": ids])
        }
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
            if let raw = d["watchSet"] as? [String: Any] {
                _ = self.consumeWatchSet(raw)
            }
            if let batch = d["watchSets"] as? [[String: Any]], !batch.isEmpty {
                var ids: [String] = []
                for raw in batch {
                    if let id = raw["event"] as? String { ids.append(id) }
                    _ = self.consumeWatchSet(raw)
                }
                if !ids.isEmpty { self.send(["watchSetsAck": ids]) }
                self.pushToWatch()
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

    /// 处理一条手表逐组事件；重复 event 直接忽略，返回是否真的记了一组。
    @discardableResult
    private func consumeWatchSet(_ raw: [String: Any]) -> Bool {
        guard let event = raw["event"] as? String, !event.isEmpty else { return false }
        guard !seenSetEventSet.contains(event) else { return false }
        guard let move = raw["move"] as? String, !move.isEmpty,
              let weight = (raw["weight"] as? NSNumber)?.doubleValue,
              let reps = (raw["reps"] as? NSNumber)?.intValue, reps > 0 else { return false }
        seenSetEventSet.insert(event)
        seenSetEvents.append(event)
        if seenSetEvents.count > 200 {
            let drop = seenSetEvents.prefix(seenSetEvents.count - 200)
            seenSetEvents.removeFirst(drop.count)
            seenSetEventSet.subtract(drop)
        }
        UserDefaults.standard.set(seenSetEvents, forKey: "tw.watch.seenSetEvents.v1")
        let rir = (raw["rir"] as? NSNumber)?.intValue ?? 2
        applyWatchSet(move: move, weight: weight, reps: reps, rir: rir)
        return true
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
