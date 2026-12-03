import Foundation

struct FoodScore {
    let food: LocalFood
    let score: Double
    let reason: String
}

/// 用户嘴里说的和库里写的不一样：
/// 「乐事原味薯片 70g」库里叫「乐事薯片原味」，「蜜雪柠檬水」库里叫「蜜雪冰城柠檬水」。
/// 这里先剥掉规格数量，再按「字覆盖 + 包含 + 别名 + 品牌 + 拼音 + 错字」综合打分，而不是要求一字不差。
enum FoodRank {
    struct Query {
        var name: String
        var grams: Double?
        var packs: Int
    }

    private static let unitMap: [String: Double] = [
        "kg": 1000, "千克": 1000, "公斤": 1000,
        "g": 1, "克": 1,
        "ml": 1, "毫升": 1,
        "l": 1000, "升": 1000,
        "斤": 500, "两": 50
    ]

    private static let cnNum: [Character: Double] = [
        "半": 0.5, "一": 1, "两": 2, "二": 2, "三": 3, "四": 4, "五": 5,
        "六": 6, "七": 7, "八": 8, "九": 9, "十": 10, "几": 2
    ]

    /// 常见容器与手部的份量，按家常做法估
    private static let measureGram: [String: Double] = [
        "碗": 150, "杯": 250, "勺": 15, "把": 30, "口": 20,
        "块": 50, "片": 30, "根": 80, "个": 100, "份": 200
    ]

    static func clean(_ raw: String) -> String {
        var s = raw
        for ch in [" ", "　", "：", ":", "·", "\n", "、", "，", ",", "；", ";",
                   "（", "）", "(", ")", "【", "】", "\t"] {
            s = s.replacingOccurrences(of: ch, with: "")
        }
        return s
    }

    /// 从一句人话里剥出「名字 + 克数 + 几袋」
    static func parse(_ raw: String) -> Query {
        let c = clean(raw)
        guard !c.isEmpty else { return Query(name: "", grams: nil, packs: 1) }

        var name = c
        var grams: Double?
        var packs = 1

        // 「半碗」「一小把」「两勺」这类口语份量，先折成克数
        if let re = try? NSRegularExpression(pattern: "([半一二两三四五六七八九十几])(小)?(碗|杯|勺|把|口|块|片|根|个|份)") {
            let ns = c as NSString
            for m in re.matches(in: c, range: NSRange(location: 0, length: ns.length)) {
                let ch = ns.substring(with: m.range(at: 1)).first ?? "一"
                let qty = cnNum[ch] ?? 1
                let unit = ns.substring(with: m.range(at: 3))
                let small = !ns.substring(with: m.range(at: 2)).isEmpty
                var g = (measureGram[unit] ?? 0) * qty
                if small { g *= 0.7 }
                if grams == nil, g > 0 { grams = g }
                name = name.replacingOccurrences(of: ns.substring(with: m.range), with: "")
            }
        }

        if let re = try? NSRegularExpression(
            pattern: "(\\d+(?:\\.\\d+)?)(kg|千克|公斤|ml|毫升|g|克|升|l|斤|两)",
            options: [.caseInsensitive]) {
            let ns = c as NSString
            for m in re.matches(in: c, range: NSRange(location: 0, length: ns.length)) {
                let num = Double(ns.substring(with: m.range(at: 1))) ?? 0
                let unit = ns.substring(with: m.range(at: 2)).lowercased()
                if grams == nil, num > 0 { grams = num * (unitMap[unit] ?? 1) }
                name = name.replacingOccurrences(of: ns.substring(with: m.range), with: "")
            }
        }

        if let re = try? NSRegularExpression(
            pattern: "(\\d+)(袋|包|瓶|盒|杯|根|片|块|个|份|条|罐|桶)") {
            let ns = c as NSString
            for m in re.matches(in: c, range: NSRange(location: 0, length: ns.length)) {
                if let n = Int(ns.substring(with: m.range(at: 1))), n > 0, n < 20 { packs = n }
                name = name.replacingOccurrences(of: ns.substring(with: m.range), with: "")
            }
        }

        for w in ["净含量", "净重", "规格", "大约", "大概"] {
            name = name.replacingOccurrences(of: w, with: "")
        }
        while name.hasPrefix("的") || name.hasPrefix("约") || name.hasPrefix("一") {
            name.removeFirst()
        }
        while name.hasSuffix("的") || name.hasSuffix("装") {
            name.removeLast()
        }

        if name.count < 2 { name = c }
        return Query(name: name, grams: grams, packs: packs)
    }

    // MARK: - 别名热度

    /// 一个别名被多少条食物共享。
    /// 「杨枝甘露」被 5 条共享、「可乐」被 2 条共享 —— 命中的是这类泛别名时要降权，
    /// 否则同一杯奶茶会有五个品牌并列同分，取第一条经常不是手里那杯。
    private static let aliasDocFreq: [String: Int] = {
        var m: [String: Int] = [:]
        for f in FoodBase.items {
            for a in f.aliases {
                let k = FoodLex.normalize(a)
                guard !k.isEmpty else { continue }
                m[k, default: 0] += 1
            }
        }
        return m
    }()

    private static func aliasPenalty(_ alias: String) -> Double {
        let df = aliasDocFreq[FoodLex.normalize(alias)] ?? 1
        return df <= 1 ? 0 : min(20, 8 * Double(df - 1))
    }

    // MARK: - 打分

    /// 按「用户会怎么说」排序，不要求库里有一模一样的名字。
    /// boost：常吃/时段加权（name → 额外分，上限 6），要在「够不够门槛」之前加上，
    /// 否则常吃的东西永远卡在 66–72 那道门外进不来。
    static func rank(_ raw: String, limit: Int = 8, boost: [String: Double] = [:]) -> [FoodScore] {
        let q = parse(raw)
        let key = (q.name.isEmpty ? clean(raw) : q.name).lowercased()
        guard key.count >= 2 else { return [] }

        let keyChars = Set(key)
        let keyIsLatin = key.unicodeScalars.allSatisfy { $0.isASCII }
        var out: [FoodScore] = []

        for f in FoodBase.items {
            let name = f.name.lowercased()
            let nameChars = Set(name)
            let inter = nameChars.intersection(keyChars).count
            let cover = Double(inter) / Double(max(1, nameChars.count))
            let prec = Double(inter) / Double(max(1, keyChars.count))
            var s = 0.0
            var why = ""

            if name == key {
                s = 100
                why = "名字对得上"
            } else if let al = f.aliases.first(where: { FoodLex.normalize($0) == key }) {
                // 命中别名：共享度越高越不可信
                s = max(58, 94 - aliasPenalty(al))
                why = "命中别名「\(al)」"
            } else if let al = f.aliases.first(where: {
                let a = FoodLex.normalize($0)
                return a.count >= 2 && (key.contains(a) || a.contains(key))
            }) {
                // 别名是弱线索（只说了品牌），靠「用户说的字被这一条覆盖多少」区分具体款
                s = (key.count <= 2 ? 60 : 66) + 26 * prec - aliasPenalty(al) * 0.5
                why = "命中别名「\(al)」"
            } else if name.contains(key) {
                s = 80 + 8 * prec
                why = "库里名字含这句"
            } else if key.contains(name) {
                s = 50 + 24 * cover + 14 * prec
                why = "这句里有这一条"
            } else if keyIsLatin && key.count >= 2 {
                // 拼音：手打或语音进来「leshi」「lssp」
                let py = FoodLex.pinyin(f.name)
                let ini = FoodLex.initials(f.name)
                if !py.isEmpty, py == key {
                    s = 88
                    why = "拼音全拼完全对得上"
                } else if !py.isEmpty, py.hasPrefix(key) || py.contains(key) {
                    s = 74
                    why = "拼音对得上"
                } else if !ini.isEmpty, ini == key {
                    s = 80
                    why = "首字母完全对得上"
                } else if !ini.isEmpty, ini.hasPrefix(key) {
                    s = 66
                    why = "首字母对得上"
                } else {
                    continue
                }
            } else if cover >= 0.75, prec >= 0.5 {
                s = 44 + 26 * cover + 12 * prec
                why = "字基本对得上"
            } else if cover >= 0.55, abs(name.count - key.count) <= 2,
                      FoodLex.editDistance(name, key, cap: 2) <= 2 {
                // 差一两个字：OCR 把「薯片」认成「薯一」、把「爽」认成「夾」
                s = 56 + 20 * cover
                why = "差一两个字"
            } else {
                continue
            }

            if !f.brand.isEmpty, key.contains(f.brand.lowercased()) { s += 6 }
            // 名字长度越接近越可能是用户要的那一款
            s += max(0, 6 - Double(abs(name.count - key.count)) * 1.5)
            // 常吃/时段加权在门槛之前就要算进去
            if let b = boost[f.name], b > 0 { s += min(6, b) }

            out.append(FoodScore(food: f, score: min(100, s), reason: why))
        }

        out.sort { a, b in
            if abs(a.score - b.score) < 0.5 {
                // 同分时更具体的那一条（名字更长）优先：
                // 「乐事薯片原味」应该压过泛名「乐事薯片」
                return a.food.name.count > b.food.name.count
            }
            return a.score > b.score
        }
        return Array(out.prefix(limit))
    }

    // MARK: - 份量

    /// 常见容器的克数，给「按份量记」的界面用；默认值按家常做法估
    static func portionGrams(unit: String, qty: Double = 1) -> Double? {
        guard let g = measureGram[unit], qty > 0 else { return nil }
        return g * qty
    }

    /// 这个单位在这个食物上大概是多少克：优先用食物库自带的「一份」
    static func portionGrams(unit: String, qty: Double = 1, food: LocalFood?) -> Double? {
        if unit == "份", let f = food, f.portion > 0 { return f.portion * qty }
        return portionGrams(unit: unit, qty: qty)
    }
}

// MARK: - 字面相似度

/// 中文没有空格，OCR 会读错字，用户会打拼音。
/// 这里补三样纯计算：归一化、拼音（含首字母）、有上限的编辑距离。
enum FoodLex {
    /// 只留中英文数字，去标点、去空白、转小写
    static func normalize(_ s: String) -> String {
        var out = ""
        for ch in s.lowercased() {
            if ch.isLetter || ch.isNumber { out.append(ch) }
        }
        return out
    }

    /// ICU 对多音字会挑一个默认读音：食物里的「茄」要 qié，不是 jiā。
    private static func foodPhonetics(_ s: String) -> String {
        String(s.map { $0 == "茄" ? "且" : $0 })
    }

    /// 全拼（无声调、小写）；已经是英文的会原样返回
    static func pinyin(_ s: String) -> String {
        let source = foodPhonetics(s)
        guard let latin = source.applyingTransform(.toLatin, reverse: false) else { return "" }
        let plain = latin.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
        return plain.filter { $0.isASCII && $0.isLetter }.lowercased()
    }

    /// 首字母：乐事薯片 → lssp
    static func initials(_ s: String) -> String {
        let source = foodPhonetics(s)
        guard let latin = source.applyingTransform(.toLatin, reverse: false) else { return "" }
        let plain = latin.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
        let parts = plain.split { $0 == " " || $0 == "-" || $0 == "'" }
        var out = ""
        for p in parts {
            if let c = p.first, c.isASCII, c.isLetter { out.append(c) }
        }
        return out.lowercased()
    }

    /// 有上限的编辑距离：超过 cap 立刻返回 cap+1，避免在 900 多条上做全量 DP
    static func editDistance(_ a: String, _ b: String, cap: Int = 2) -> Int {
        let x = Array(a), y = Array(b)
        if abs(x.count - y.count) > cap { return cap + 1 }
        if x.isEmpty { return y.count }
        if y.isEmpty { return x.count }

        var prev = Array(0...y.count)
        var cur = [Int](repeating: 0, count: y.count + 1)
        for i in 1...x.count {
            cur[0] = i
            var rowMin = cur[0]
            for j in 1...y.count {
                let cost = x[i - 1] == y[j - 1] ? 0 : 1
                cur[j] = min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + cost)
                rowMin = min(rowMin, cur[j])
            }
            if rowMin > cap { return cap + 1 }
            swap(&prev, &cur)
        }
        return min(prev[y.count], cap + 1)
    }

    /// 0…1 的相似度，给 UI 显示「像不像」
    static func similarity(_ a: String, _ b: String) -> Double {
        let x = normalize(a), y = normalize(b)
        guard !x.isEmpty, !y.isEmpty else { return 0 }
        if x == y { return 1 }
        let d = editDistance(x, y, cap: max(x.count, y.count))
        return max(0, 1 - Double(d) / Double(max(x.count, y.count)))
    }
}