import UIKit

struct FoodHit: Identifiable {
    let id = UUID()
    var name: String
    var grams: Double
    var kcal: Double
    var protein: Double
    var carb: Double
    var fat: Double
    var veg: Double
    var confidence: Double
    /// 这条结果是哪来的：读包装上的字，还是按颜色猜的
    var source: String = "按颜色猜"
    /// 命中的那个词，用户确认后拿去记进学习表
    var keyword: String = ""
}

/// 本机食物识别，两步走：
/// 1. 先用 Vision 读包装上印的字（零食、饮料、连锁品牌全靠这个），读到就去库里对名字；
/// 2. 读不到字才退回颜色分析（白/绿/红/黄的像素比例估米饭、青菜、肉）。
/// 包装袋颜色又艳又杂，这种情况宁可不给结果，也不硬猜成米饭。
enum FoodVision {

    static func analyze(_ image: UIImage) -> [FoodHit] {
        analyzeDetailed(image).hits
    }

    /// 除了结果，还把这回读到的字一并带回去：认不出时把它们摆给用户看，
    /// 比只说一句「没认出来」有用得多，用户会更正拍法或报个准名字。
    static func analyzeDetailed(_ image: UIImage,
                                boost: [String: Double] = [:],
                                slot: String = "") -> (hits: [FoodHit], words: [String], diag: [String]) {
        let scanned = FoodOCR.read(image)
        let words = FoodOCR.readable(scanned)
        // 常吃加权 + 时段加权合并后再送进匹配
        let merged = mergeBoost(boost, slot: slot)
        let matched = FoodOCR.match(scanned, boost: merged)
        // 调试台留一份过程：读了多少字、分了几组、每组认成什么、多少分
        var diag: [String] = []
        let dg = FoodOCR.diagnostics(scanned, boost: merged)
        diag.append("读到 \(scanned.count) 个字块 · 竖排 \(dg.vertical) · 分成 \(dg.groups.count) 组")
        for g in dg.groups {
            let head = g.name.isEmpty ? "没认出来" : "\(g.name)（\(Int(g.score)) 分）"
            let net = g.net.map { " · 净含量 \(String(format: "%g", $0))g" } ?? ""
            diag.append("组\(g.id) x≈\(String(format: "%.2f", g.centerX)) → \(head)\(net) · "
                        + g.words.joined(separator: " "))
        }
        if !matched.isEmpty {
            let hits: [FoodHit] = matched.map { m -> FoodHit in
                let g = max(1, m.grams) * Double(max(1, m.portions))
                let r = g / 100
                // 复合菜按成分折算；成分查不全就退回库里的常数
                let comp = FoodComposite.macros(name: m.food.name, grams: g)
                let kcal = comp.map { $0.kcal } ?? m.food.kcal * r
                let pro = comp.map { $0.protein } ?? m.food.protein * r
                let carb = comp.map { $0.carb } ?? m.food.carb * r
                let fat = comp.map { $0.fat } ?? m.food.fat * r
                let baseNote = m.portions > 1 ? "\(m.note) · ×\(m.portions) 袋" : m.note
                let note = FoodComposite.recipeNote(m.food.name).map { baseNote + " · " + $0 } ?? baseNote
                return FoodHit(name: m.food.name,
                               grams: g,
                               kcal: kcal,
                               protein: pro,
                               carb: carb,
                               fat: fat,
                               veg: 0,
                               confidence: min(0.99, max(0.4, m.score / 100)),
                               source: note,
                               keyword: m.keyword)
            }
            return (hits.sorted { $0.confidence > $1.confidence }, words, diag)
        }

        guard let cg = image.cgImage else { return ([], words, diag) }
        let w = 40
        let h = 40
        guard let ctx = CGContext(
            data: nil,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: w * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return ([], words, diag) }

        ctx.interpolationQuality = .medium
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let raw = ctx.data else { return ([], words, diag) }
        let buf = raw.assumingMemoryBound(to: UInt8.self)

        var white = 0
        var green = 0
        var meat = 0
        var yellow = 0
        var orange = 0
        var brown = 0
        var total = 0
        var satSum = 0.0

        for y in 3..<(h - 3) {
            for x in 3..<(w - 3) {
                let i = (y * w + x) * 4
                let r = Double(buf[i]) / 255.0
                let g = Double(buf[i + 1]) / 255.0
                let b = Double(buf[i + 2]) / 255.0
                let v = max(r, max(g, b))
                let mn = min(r, min(g, b))
                let s = v > 0.001 ? (v - mn) / v : 0

                total += 1
                satSum += s

                if v > 0.80 && s < 0.15 {
                    white += 1
                } else if g >= r && g >= b && s > 0.20 && v > 0.18 {
                    green += 1
                } else if r > 0.26 && r >= g && g >= b && (r - b) > 0.10 {
                    meat += 1
                } else if r > 0.62 && g > 0.52 && b < 0.52 && s > 0.22 {
                    yellow += 1
                } else if r > 0.70 && g > 0.38 && g < 0.68 && b < 0.40 && (r - b) > 0.35 {
                    orange += 1
                } else if r > 0.30 && r < 0.58 && g > 0.16 && g < 0.44 && b < 0.30 && s > 0.24 {
                    brown += 1
                }
            }
        }

        guard total > 0 else { return ([], words, diag) }

        // 一堆彩色包装袋：平均饱和度很高，这时候按颜色猜只会猜出「白米饭 + 青菜」这种废话
        let avgSat = satSum / Double(total)
        if avgSat > 0.42 { return ([], words, diag) }

        let pw = Double(white) / Double(total)
        let pg = Double(green) / Double(total)
        let pm = Double(meat) / Double(total)
        let py = Double(yellow) / Double(total)
        let po = Double(orange) / Double(total)
        let pb = Double(brown) / Double(total)

        var hits: [FoodHit] = []

        if pw > 0.10 {
            let grams = clamp(roundTo5(pw * 420 + 55), 60, 320)
            hits.append(FoodHit(
                name: "白米饭 / 主食",
                grams: grams,
                kcal: grams * 1.16,
                protein: grams * 0.026,
                carb: grams * 0.259,
                fat: grams * 0.003,
                veg: 0,
                confidence: min(0.55, 0.34 + pw * 0.35)
            ))
        }

        if pg > 0.07 {
            let grams = clamp(roundTo5(pg * 900 + 35), 40, 260)
            hits.append(FoodHit(
                name: "深色绿叶菜",
                grams: grams,
                kcal: grams * 0.30,
                protein: grams * 0.025,
                carb: grams * 0.055,
                fat: grams * 0.004,
                veg: grams,
                confidence: min(0.55, 0.32 + pg * 0.4)
            ))
        }

        if pm > 0.08 {
            let grams = clamp(roundTo5(pm * 620 + 40), 45, 260)
            hits.append(FoodHit(
                name: "肉类（猪/牛/鸡）",
                grams: grams,
                kcal: grams * 1.55,
                protein: grams * 0.194,
                carb: grams * 0.005,
                fat: grams * 0.085,
                veg: 0,
                confidence: min(0.55, 0.30 + pm * 0.4)
            ))
        }

        if py > 0.08 && hits.count < 3 {
            let grams = clamp(roundTo5(py * 520 + 30), 30, 200)
            hits.append(FoodHit(
                name: "蛋 / 玉米 / 面点",
                grams: grams,
                kcal: grams * 1.60,
                protein: grams * 0.085,
                carb: grams * 0.180,
                fat: grams * 0.060,
                veg: 0,
                confidence: min(0.52, 0.28 + py * 0.35)
            ))
        }

        if po > 0.09 && hits.count < 3 {
            let grams = clamp(roundTo5(po * 420 + 40), 40, 200)
            hits.append(FoodHit(
                name: "胡萝卜 / 番茄 / 南瓜",
                grams: grams,
                kcal: grams * 0.32,
                protein: grams * 0.011,
                carb: grams * 0.065,
                fat: grams * 0.004,
                veg: grams,
                confidence: min(0.50, 0.26 + po * 0.35)
            ))
        }

        if pb > 0.08 && hits.count < 3 {
            let grams = clamp(roundTo5(pb * 500 + 45), 45, 220)
            hits.append(FoodHit(
                name: "酱汁 / 红烧肉",
                grams: grams,
                kcal: grams * 1.90,
                protein: grams * 0.13,
                carb: grams * 0.06,
                fat: grams * 0.13,
                veg: 0,
                confidence: min(0.50, 0.26 + pb * 0.35)
            ))
        }

        return (hits.sorted { $0.confidence > $1.confidence }, words, diag)
    }

    /// 时段加权：早上先推早餐/主食/奶，正餐推家常菜，加餐推零食饮品。
    /// 这是「它怎么知道我现在想吃这个」的来源，成本极低、体感最明显。
    private static func slotBoost(_ slot: String) -> [String: Double] {
        let prefer: Set<String>
        switch slot {
        case "早餐": prefer = ["早餐", "主食", "蛋类", "乳品", "乳制品"]
        case "午餐", "晚餐": prefer = ["家常", "家常菜", "快餐", "主食", "肉类", "蛋白", "水产"]
        case "加餐": prefer = ["零食", "饮品", "饮料", "水果", "坚果", "冰品"]
        default: return [:]
        }
        var out: [String: Double] = [:]
        for f in FoodBase.items where prefer.contains(f.group) { out[f.name] = 4 }
        return out
    }

    /// 常吃加权与时段加权合并，单项封顶 6 分，避免把不确定的结果顶成确定
    private static func mergeBoost(_ base: [String: Double], slot: String) -> [String: Double] {
        let bySlot = slotBoost(slot)
        guard !bySlot.isEmpty else { return base }
        var out = base
        for (k, v) in bySlot { out[k] = min(6, (base[k] ?? 0) + v) }
        return out
    }

    private static func clamp(_ v: Double, _ lo: Double, _ hi: Double) -> Double {
        min(max(v, lo), hi)
    }

    private static func roundTo5(_ v: Double) -> Double {
        (v / 5).rounded() * 5
    }
}
