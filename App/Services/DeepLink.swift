import Foundation

/// 一条深链拆出来的「要做什么」。纯数据，不碰 SwiftUI、不碰 store，
/// 所以能在单元测试里直接断言（见 Tests/DeepLinkTests.swift）。
///
/// 以前这套判断全塞在 RootView.handleIncoming 里，一个 URL 要过二十个 if，
/// 加一条路由就得回去改那个函数，也没法测。现在解析归 TWDeepLink，
/// 落地（换 tab、弹面板、写数据）归 RootView。
struct TWRoute: Equatable {
    enum Tab: Equatable { case today, flow, diet, bio }

    var tab: Tab = .today

    /// 进来顺手加一杯水：小组件的「+1 杯」带 add=1
    var addWater = false

    /// 切到训练页之后要做的下一件事
    var trainStart = false
    var trainNext = false
    var logSet = false
    var move: String?

    /// 切到饮食页之后要做的下一件事
    var photo = false
    var searchFood = false
    var scanFood = false

    /// 切到身体页之后要做的下一件事
    var weight = false
    var sleep = false
    var weekly = false

    /// twfit://plan?name=推拉腿
    var planName: String?

    /// twfit://settings / twfit://search 这类落在「今天」页的入口
    var settings = false
    var search = false
}

/// 快捷指令回传的健康数据。只装数字，不动 store —— 写进 store 那一步留在 RootView。
struct TWHealthPayload: Equatable {
    var hr: Int?
    var hrv: Int?
    var spo2: Int?
    var restingHR: Int?
    var steps: Int?
    var distance: Double?
    var kcal: Double?
    var exercise: Double?
    var stand: Double?
    var sleepMin: Int?
    var deepMin: Int?
    var mindfulMin: Int?

    var isEmpty: Bool {
        hr == nil && hrv == nil && spo2 == nil && restingHR == nil && steps == nil
            && distance == nil && kcal == nil && exercise == nil && stand == nil
            && sleepMin == nil && deepMin == nil && mindfulMin == nil
    }
}

enum TWDeepLinkEvent: Equatable {
    case navigate(TWRoute)
    case health(TWHealthPayload)
}

/// `twfit://` 的唯一解析口。
enum TWDeepLink {
    static let scheme = "twfit"

    /// 长按图标的快捷动作、页面里的「去练」按钮都从这里进来。
    /// 老代码还在用 "today"/"water"/"meal"/"train"/"weight" 这几个短键，
    /// 一并认下来，免得改一处漏一处。
    static func route(forShortcut type: String) -> TWRoute? {
        switch type {
        case "tw.shortcut.water", "water": return TWRoute(tab: .diet, addWater: true)
        case "tw.shortcut.train", "train": return TWRoute(tab: .flow)
        case "tw.shortcut.set":            return TWRoute(tab: .flow, logSet: true)
        case "tw.shortcut.weight", "weight": return TWRoute(tab: .bio, weight: true)
        case "tw.shortcut.photo", "meal":  return TWRoute(tab: .diet, photo: true)
        case "today":                      return TWRoute(tab: .today)
        default: return nil
        }
    }

    /// 认不出、也不像健康回传的 URL 返回 nil，调用方就什么都不做
    static func parse(_ url: URL) -> TWDeepLinkEvent? {
        guard url.scheme?.lowercased() == scheme else { return nil }

        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        var q: [String: String] = [:]
        for item in items {
            guard let v = item.value, !v.isEmpty else { continue }
            q[item.name.lowercased()] = v
        }

        let rawHost = url.host ?? url.path
        let host = rawHost.trimmingCharacters(in: CharacterSet(charactersIn: "/")).lowercased()
        let open = (q["open"] ?? "").lowercased()

        if host == "today" {
            return .navigate(TWRoute(tab: .today))
        }

        if host == "water" {
            // 小组件「+1 杯」明确带 add=1；手动敲链接默认也加一杯，
            // 要只看不记就写 ?add=0
            return .navigate(TWRoute(tab: .diet, addWater: q["add"] != "0"))
        }

        if host == "train" || open == "train" {
            var r = TWRoute(tab: .flow)
            r.trainStart = q["start"] == "1"
            r.trainNext = q["next"] == "1"
            r.logSet = q["log"] == "1"
            if let m = q["move"]?.trimmingCharacters(in: .whitespaces), !m.isEmpty { r.move = m }
            return .navigate(r)
        }

        if host == "diet" || host == "meal" || open == "diet" {
            var r = TWRoute(tab: .diet)
            // 小组件的「拍餐」格子用的是 twfit://meal，进来就该直接开相机
            r.photo = q["photo"] == "1" || host == "meal"
            r.searchFood = q["search"] == "1"
            r.scanFood = q["scan"] == "1"
            return .navigate(r)
        }

        if host == "bio" || host == "weight" || open == "bio" {
            var r = TWRoute(tab: .bio)
            r.weight = q["weight"] == "1" || host == "weight"
            r.sleep = q["sleep"] == "1" || host == "sleep"
            r.weekly = q["weekly"] == "1" || host == "weekly"
            return .navigate(r)
        }

        if host == "plan" {
            var r = TWRoute(tab: .flow)
            if let name = q["name"]?.trimmingCharacters(in: .whitespaces), !name.isEmpty {
                r.planName = name
            }
            return .navigate(r)
        }

        if host == "settings" {
            return .navigate(TWRoute(tab: .today, settings: true))
        }

        if host == "search" {
            return .navigate(TWRoute(tab: .today, search: true))
        }

        // 剩下的只可能是快捷指令回传：twfit://hr?bpm=72&hrv=45&steps=8000
        func num(_ keys: String...) -> Double? {
            for k in keys {
                if let s = q[k], let d = Double(s) { return d }
            }
            return nil
        }

        var h = TWHealthPayload()
        if let v = num("hr", "bpm"), v >= 25, v <= 230 { h.hr = Int(v) }
        if let v = num("hrv"), v >= 0, v <= 400 { h.hrv = Int(v) }
        if var v = num("spo2", "oxygen", "o2") {
            // 健康里的血氧是 0.98 这种小数，快捷指令有时直接给 0.98、有时给 98
            if v <= 1.5 { v = v * 100 }
            if v >= 60, v <= 100 { h.spo2 = Int(v.rounded()) }
        }
        if let v = num("rhr", "restinghr"), v >= 25, v <= 200 { h.restingHR = Int(v) }
        if let v = num("steps"), v >= 0 { h.steps = Int(v) }
        if let v = num("dist", "distance"), v >= 0 { h.distance = v }
        if let v = num("kcal", "energy"), v >= 0 { h.kcal = v }
        if let v = num("exercise", "exercisemin"), v >= 0 { h.exercise = v }
        if let v = num("stand"), v >= 0 { h.stand = v }
        if let v = num("sleep"), v > 0 { h.sleepMin = Int(v) }
        if let v = num("deep"), v > 0 { h.deepMin = Int(v) }
        if let v = num("mind", "mindful"), v > 0 { h.mindfulMin = Int(v) }

        return h.isEmpty ? nil : .health(h)
    }
}