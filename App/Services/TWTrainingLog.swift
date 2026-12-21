import Foundation

/// 训练历史页、详情页与专项 CSV 共用的纯逻辑。
/// 不依赖 Store / SwiftUI，方便单测直接编译。

struct TWTrainingSetIn: Hashable {
    var move: String
    var weight: Double
    var reps: Int
    var warmup: Bool = false
}

struct TWMovementDigest: Identifiable, Hashable {
    var id: String { move }
    let move: String
    let sets: Int
    let bestWeight: Double
    let bestReps: Int
    let tonnage: Double

    /// 例如 "40 kg × 8"
    var bestText: String {
        "\(TWTrainingDigest.fmtKg(bestWeight)) kg × \(bestReps)"
    }
}

enum TWTrainingDigest {
    static func fmtKg(_ v: Double) -> String {
        String(format: v == v.rounded() ? "%.0f" : "%.1f", v)
    }

    /// 把一次训练的逐组记录聚合成按动作的小结：正式组数、最佳组（重量优先、同重量取次数多）、总吨位。
    /// 热身组不参与；只做过热身（或没有正式组）的动作不出现。按动作第一次出现的顺序返回。
    static func movements(from sets: [TWTrainingSetIn]) -> [TWMovementDigest] {
        var order: [String] = []
        var bucket: [String: [TWTrainingSetIn]] = [:]

        for s in sets where !s.warmup && s.reps > 0 {
            if bucket[s.move] == nil {
                order.append(s.move)
                bucket[s.move] = []
            }
            bucket[s.move, default: []].append(s)
        }

        return order.compactMap { move in
            guard let list = bucket[move], !list.isEmpty else { return nil }
            let totalSets = list.count
            let tonnage = list.reduce(0) { $0 + $1.weight * Double($1.reps) }
            var best = list[0]
            for s in list.dropFirst() {
                if s.weight > best.weight
                    || (s.weight == best.weight && s.reps > best.reps) {
                    best = s
                }
            }
            return TWMovementDigest(move: move,
                                    sets: totalSets,
                                    bestWeight: best.weight,
                                    bestReps: best.reps,
                                    tonnage: tonnage)
        }
    }

    /// 按方案 / 训练日 / 动作名 / 备注模糊过滤。空查询等于全匹配。
    static func matches(query: String,
                        plan: String,
                        day: String,
                        moves: [String],
                        note: String?) -> Bool {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return true }
        if plan.lowercased().contains(q) || day.lowercased().contains(q) { return true }
        if moves.contains(where: { $0.lowercased().contains(q) }) { return true }
        if let note, note.lowercased().contains(q) { return true }
        return false
    }

    /// "2026-12-20" → "2026-12"；无法解析时原样返回。
    static func monthKey(_ date: String) -> String {
        let p = date.split(separator: "-")
        guard p.count >= 2 else { return date }
        return "\(p[0])-\(p[1])"
    }

    /// "2026-12-20" → "2026 年 12 月"；无法解析时原样返回。
    static func monthTitle(_ date: String) -> String {
        let p = date.split(separator: "-")
        guard p.count >= 2, let m = Int(p[1]) else { return date }
        return "\(p[0]) 年 \(m) 月"
    }
}

/// 训练记录专项 CSV：训练汇总 + 每组明细。带 UTF-8 BOM，Excel 打开中文不乱码。
struct TWTrainingCSVSet: Hashable {
    var date: String
    var move: String
    var weight: Double
    var reps: Int
    var rir: Int?
    var warmup: Bool
}

enum TWTrainingCSV {
    struct Row {
        var date: String
        var plan: String
        var day: String
        var moves: Int
        var sets: Int
        var plannedSets: Int?
        var minutes: Int
        var tonnage: Double
        var warmupSets: Int
        var moveNames: [String]
        var note: String
        var setRows: [TWTrainingCSVSet]
    }

    /// RFC 4180：含逗号 / 双引号 / 换行时整体加引号，内部引号翻倍。
    static func escape(_ raw: String) -> String {
        if raw.contains(",") || raw.contains("\"") || raw.contains("\n") || raw.contains("\r") {
            return "\"" + raw.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return raw
    }

    static func completion(sets: Int, planned: Int?) -> String {
        guard let planned, planned > 0 else { return "" }
        let pct = min(100, Int((Double(sets) / Double(planned) * 100).rounded()))
        return "\(pct)%"
    }

    static func table(rows: [Row]) -> String {
        var lines: [String] = []
        lines.append("Persist 训练记录 CSV")
        lines.append("")
        lines.append("【训练汇总】")
        lines.append("日期,方案,训练日,动作数,正式组数,计划组数,完成率,时长分,总容量kg,热身组,动作,备注")
        for r in rows {
            lines.append([
                r.date,
                escape(r.plan),
                escape(r.day),
                "\(r.moves)",
                "\(r.sets)",
                r.plannedSets.map(String.init) ?? "",
                completion(sets: r.sets, planned: r.plannedSets),
                "\(r.minutes)",
                String(format: "%.0f", r.tonnage),
                "\(r.warmupSets)",
                escape(r.moveNames.joined(separator: " / ")),
                escape(r.note)
            ].joined(separator: ","))
        }
        lines.append("")

        lines.append("【每组明细】")
        lines.append("日期,动作,重量kg,次数,RIR,类型")
        for r in rows {
            for s in r.setRows {
                lines.append([
                    s.date,
                    escape(s.move),
                    String(format: "%.1f", s.weight),
                    "\(s.reps)",
                    s.rir.map(String.init) ?? "",
                    s.warmup ? "热身" : "正式"
                ].joined(separator: ","))
            }
        }
        return lines.joined(separator: "\n")
    }

    static func fileData(rows: [Row]) -> Data? {
        ("\u{FEFF}" + table(rows: rows)).data(using: .utf8)
    }
}