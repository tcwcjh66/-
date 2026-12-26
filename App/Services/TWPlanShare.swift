import Foundation

/// 3.112：训练方案分享口令。纯 Codable 载荷 + Base64URL 文本，不依赖 Store。
struct TWSharedItem: Codable, Equatable {
    var name: String
    var sets: Int
    var reps: String
    var restSec: Int
    var weight: String = ""
}

struct TWSharedDay: Codable, Equatable {
    var title: String
    var items: [TWSharedItem]
}

struct TWSharedPlan: Codable, Equatable {
    var formatVersion: Int = 1
    var name: String
    var tag: String
    var level: String
    var daysPerWeek: Int
    var cycle: String
    var summary: String
    var progression: String
    var days: [TWSharedDay]
}

enum TWPlanShareError: LocalizedError, Equatable {
    case empty
    case invalidPrefix
    case corrupted
    case noDays
    case unsupportedVersion(Int)

    var errorDescription: String? {
        switch self {
        case .empty: return "先粘贴一条方案口令"
        case .invalidPrefix: return "口令格式不对，需要以 PST1. 开头"
        case .corrupted: return "口令内容损坏或不完整"
        case .noDays: return "这个方案没有任何训练日"
        case .unsupportedVersion(let v): return "口令版本 \(v) 太新，请升级 Persist"
        }
    }
}

enum TWPlanShare {
    static let prefix = "PST1."

    static func setsNumber(_ raw: String, fallback: Int = 3) -> Int {
        var digits = ""
        for ch in raw where ch.isNumber {
            digits.append(ch)
            if digits.count >= 2 { break }
        }
        return min(12, max(1, Int(digits) ?? fallback))
    }

    static func restSeconds(_ raw: String, fallback: Int = 60) -> Int {
        if let n = Int(raw.trimmingCharacters(in: .whitespacesAndNewlines)) { return clampRest(n) }
        var digits = ""
        for ch in raw {
            if ch.isNumber { digits.append(ch) }
            else if !digits.isEmpty { break }
        }
        return clampRest(Int(digits) ?? fallback)
    }

    private static func clampRest(_ n: Int) -> Int {
        min(300, max(10, n))
    }

    static func payload(from plan: PlanTemplate, weights: [[String]]? = nil) -> TWSharedPlan {
        let days = plan.days.enumerated().map { di, d in
            TWSharedDay(title: d.title.isEmpty ? "第 \(di + 1) 天" : d.title,
                        items: d.items.enumerated().map { ii, item in
                            var w = ""
                            if let rows = weights, rows.indices.contains(di),
                               rows[di].indices.contains(ii) {
                                w = rows[di][ii]
                            }
                            let sets = setsNumber(item.sets)
                            let rest = item.restSec > 0 ? clampRest(item.restSec) : restSeconds(item.rest)
                            return TWSharedItem(name: item.name,
                                                sets: sets,
                                                reps: item.reps.isEmpty ? "10" : item.reps,
                                                restSec: rest,
                                                weight: w)
                        })
        }
        return TWSharedPlan(name: plan.name, tag: plan.tag, level: plan.level,
                            daysPerWeek: plan.daysPerWeek, cycle: plan.cycle,
                            summary: plan.summary, progression: plan.progression, days: days)
    }

    static func encode(_ payload: TWSharedPlan) -> String {
        let enc = JSONEncoder()
        enc.outputFormatting = [.sortedKeys]
        guard let data = try? enc.encode(payload) else { return prefix }
        var b64 = data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        b64 = prefix + b64
        return b64
    }

    static func encode(_ plan: PlanTemplate) -> String {
        encode(payload(from: plan))
    }

    static func normalize(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "\n", with: "")
            .replacingOccurrences(of: "\r", with: "")
            .replacingOccurrences(of: "\t", with: "")
    }

    static func decode(_ raw: String) throws -> TWSharedPlan {
        let text = normalize(raw)
        guard !text.isEmpty else { throw TWPlanShareError.empty }
        let body: String
        if text.hasPrefix(prefix) {
            body = String(text.dropFirst(prefix.count))
        } else if text.hasPrefix("persist-plan://") {
            var s = String(text.dropFirst("persist-plan://".count))
            if s.hasPrefix("PST1.") { s = String(s.dropFirst(prefix.count)) }
            body = s
        } else {
            throw TWPlanShareError.invalidPrefix
        }
        guard !body.isEmpty else { throw TWPlanShareError.corrupted }
        var b64 = body
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let pad = (4 - b64.count % 4) % 4
        if pad > 0 { b64 += String(repeating: "=", count: pad) }
        guard let data = Data(base64Encoded: b64),
              let decoded = try? JSONDecoder().decode(TWSharedPlan.self, from: data) else {
            throw TWPlanShareError.corrupted
        }
        guard decoded.formatVersion <= 1 else {
            throw TWPlanShareError.unsupportedVersion(decoded.formatVersion)
        }
        return try sanitize(decoded)
    }

    static func sanitize(_ input: TWSharedPlan) throws -> TWSharedPlan {
        let name = String(input.name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(28))
        let cleanDays: [TWSharedDay] = input.days.prefix(7).compactMap { day in
            let items: [TWSharedItem] = day.items.prefix(30).compactMap { item in
                let n = String(item.name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))
                guard !n.isEmpty else { return nil }
                return TWSharedItem(name: n,
                                    sets: min(12, max(1, item.sets)),
                                    reps: item.reps.isEmpty ? "10" : String(item.reps.prefix(12)),
                                    restSec: clampRest(item.restSec),
                                    weight: String(item.weight.prefix(12)))
            }
            guard !items.isEmpty else { return nil }
            let t = day.title.trimmingCharacters(in: .whitespacesAndNewlines)
            return TWSharedDay(title: String((t.isEmpty ? "训练日" : t).prefix(20)), items: items)
        }
        guard !cleanDays.isEmpty else { throw TWPlanShareError.noDays }
        return TWSharedPlan(formatVersion: 1,
                            name: name.isEmpty ? "分享方案" : name,
                            tag: input.tag.isEmpty ? "导入" : String(input.tag.prefix(8)),
                            level: input.level.isEmpty ? "自定义" : String(input.level.prefix(8)),
                            daysPerWeek: min(7, max(1, input.daysPerWeek > 0 ? input.daysPerWeek : cleanDays.count)),
                            cycle: input.cycle.isEmpty ? "每周 \(cleanDays.count) 次" : String(input.cycle.prefix(16)),
                            summary: input.summary.isEmpty ? "从口令导入的方案，动作、组数、次数都可改。" : String(input.summary.prefix(80)),
                            progression: input.progression.isEmpty ? "按感觉调整重量，做不满次数就减 5%。" : String(input.progression.prefix(80)),
                            days: cleanDays)
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
