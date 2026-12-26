import Foundation

/// 3.111：删除 / 撤销训练记录后重算受影响动作的个人纪录。
/// 只吃纯数据，不碰 Store 和界面，方便单测。
struct TWPRSetInput: Equatable {
    let code: String
    let weight: Double
    let reps: Int
    let warmup: Bool
}

struct TWPRBest: Equatable {
    let e1rm: Double
    let weight: Double
    let reps: Int
}

enum TWTrainingPR {
    /// 在给定组记录里按动作 code 找 e1RM 最高的一组。
    /// 规则和训练中实时破 PR 一致：热身、0 重量、次数非法或超过 30 次都不参与。
    static func best(in sets: [TWPRSetInput], codes: Set<String>? = nil) -> [String: TWPRBest] {
        var out: [String: TWPRBest] = [:]
        for s in sets {
            guard !s.warmup, s.weight > 0, s.reps > 0, s.reps <= 30 else { continue }
            if let codes, !codes.contains(s.code) { continue }
            let e = s.weight * (1 + Double(s.reps) / 30.0)
            let candidate = TWPRBest(e1rm: e, weight: s.weight, reps: s.reps)
            if let old = out[s.code] {
                if e > old.e1rm + 0.0001 {
                    out[s.code] = candidate
                } else if abs(e - old.e1rm) <= 0.0001,
                          s.weight > old.weight || (s.weight == old.weight && s.reps > old.reps) {
                    // 估算 1RM 相同时，优先留下更重、次数更多的那组，展示更直观。
                    out[s.code] = candidate
                }
            } else {
                out[s.code] = candidate
            }
        }
        return out
    }

    /// 与 Store.setPR 完全一致的文案：整数不带小数，非整数保留一位，0 重量写自重。
    static func text(weight: Double, reps: Int) -> String {
        if weight <= 0 {
            return "自重 × \(reps)"
        } else if weight.truncatingRemainder(dividingBy: 1) == 0 {
            return "\(Int(weight))kg × \(reps)"
        }
        return String(format: "%.1fkg × %d", weight, reps)
    }
}

/// 3.112：历史训练逐组编辑后的派生统计，纯数据便于单测。
struct TWSessionSetInput: Equatable {
    let move: String
    let weight: Double
    let reps: Int
    let warmup: Bool
}

struct TWSessionDerived: Equatable {
    let sets: Int
    let warmupSets: Int
    let tonnage: Double
    let moves: Int
    let moveNames: [String]
}

enum TWSessionMath {
    static func derived(from sets: [TWSessionSetInput]) -> TWSessionDerived {
        let formal = sets.filter { !$0.warmup && $0.weight > 0 && $0.reps > 0 }
        let warm = sets.filter { $0.warmup }.count
        let volume = formal.reduce(0.0) { $0 + $1.weight * Double($1.reps) }
        var names: [String] = []
        for s in formal where !s.move.isEmpty && !names.contains(s.move) {
            names.append(s.move)
        }
        return TWSessionDerived(sets: formal.count,
                                warmupSets: warm,
                                tonnage: volume,
                                moves: names.count,
                                moveNames: names)
    }
}

/// 3.112：单动作 PR 突破时间线。一天取当日最佳组，只有超过此前最好 e1RM 才记一次突破。
struct TWPRTimelineInput: Equatable {
    let date: String
    let weight: Double
    let reps: Int
    let warmup: Bool
}

struct TWPRTimelineEvent: Identifiable, Equatable {
    let date: String
    let weight: Double
    let reps: Int
    let e1rm: Double
    let previous: Double
    let isFirst: Bool
    var delta: Double { isFirst ? 0 : max(0, e1rm - previous) }
    var id: String { "\(date)-\(weight)-\(reps)" }
}

enum TWPRTimeline {
    static func events(in inputs: [TWPRTimelineInput]) -> [TWPRTimelineEvent] {
        struct DayBest {
            var weight: Double
            var reps: Int
            var e1rm: Double
        }
        var byDate: [String: DayBest] = [:]
        for s in inputs {
            guard !s.warmup, s.weight > 0, s.reps > 0, s.reps <= 30, !s.date.isEmpty else { continue }
            let e = s.weight * (1 + Double(s.reps) / 30.0)
            if let old = byDate[s.date] {
                if e > old.e1rm + 0.0001
                    || (abs(e - old.e1rm) <= 0.0001
                        && (s.weight > old.weight || (s.weight == old.weight && s.reps > old.reps))) {
                    byDate[s.date] = DayBest(weight: s.weight, reps: s.reps, e1rm: e)
                }
            } else {
                byDate[s.date] = DayBest(weight: s.weight, reps: s.reps, e1rm: e)
            }
        }
        var events: [TWPRTimelineEvent] = []
        var runningBest = 0.0
        for date in byDate.keys.sorted() {
            guard let d = byDate[date] else { continue }
            if events.isEmpty {
                events.append(TWPRTimelineEvent(date: date, weight: d.weight, reps: d.reps,
                                                e1rm: d.e1rm, previous: 0, isFirst: true))
                runningBest = d.e1rm
            } else if d.e1rm > runningBest + 0.0001 {
                events.append(TWPRTimelineEvent(date: date, weight: d.weight, reps: d.reps,
                                                e1rm: d.e1rm, previous: runningBest, isFirst: false))
                runningBest = d.e1rm
            }
        }
        return events
    }
}
