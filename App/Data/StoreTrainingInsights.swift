import Foundation

/// 3.113：把 Store 里的训练记录转成纯逻辑分析输入（日历热图、个人纪录榜、月度报告共用）。
extension TWStore {
    /// 一场训练的吨位：优先用已存值，旧记录回退到逐组重算。
    func trainingTonnageValue(of s: SessionLog) -> Double {
        if let t = s.tonnage { return t }
        return (s.records ?? []).filter { $0.warmup != true }
            .reduce(0) { $0 + $1.weight * Double($1.reps) }
    }

    /// 一场训练的动作小结（正式组，热身不计）。
    func trainingMovements(of s: SessionLog) -> [TWMovementDigest] {
        TWTrainingDigest.movements(from: (s.records ?? []).map {
            TWTrainingSetIn(move: $0.move, weight: $0.weight,
                            reps: $0.reps, warmup: $0.warmup == true)
        })
    }

    /// 单场训练的分析输入；筛选/搜索后的比较、月报与进步榜共用。
    func trainingCompareInput(for s: SessionLog) -> TWTrainingCompareInput {
        TWTrainingCompareInput(id: s.id, date: s.date, plan: s.plan, day: s.day,
                               sets: s.sets, minutes: s.minutes,
                               tonnage: trainingTonnageValue(of: s),
                               movements: trainingMovements(of: s))
    }

    func trainingCompareInputs() -> [TWTrainingCompareInput] {
        sessions.map { trainingCompareInput(for: $0) }
    }

    /// 近 12 周日历热图输入（只保留可解析的日期）。
    func trainingCalendarInputs() -> [TWCalendarSessionInput] {
        sessions.compactMap { s in
            guard TWTrainingTrend.parseDate(s.date) != nil else { return nil }
            return TWCalendarSessionInput(date: s.date,
                                          sets: s.sets,
                                          tonnage: trainingTonnageValue(of: s))
        }
    }

    /// 个人纪录榜输入：每场逐组明细展开成带动作 code 的正式/热身集合。
    func prBoardInputs() -> [TWPRBoardSetInput] {
        var out: [TWPRBoardSetInput] = []
        for s in sessions {
            for r in (s.records ?? []) {
                let date = r.date.isEmpty ? s.date : r.date
                let code = r.moveCode ?? moveCode(forName: r.move)
                out.append(TWPRBoardSetInput(code: code,
                                             move: r.move,
                                             weight: r.weight,
                                             reps: r.reps,
                                             date: date,
                                             warmup: r.warmup == true))
            }
        }
        return out
    }
}