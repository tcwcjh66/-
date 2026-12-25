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