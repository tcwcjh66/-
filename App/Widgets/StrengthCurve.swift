import SwiftUI

/// 单个动作的力量曲线：把每次训练的最高 e1RM 连起来，看是不是真在变强。
struct StrengthCurveCard: View {
    let points: [E1RMPoint]

    private var firstKg: Double { points.first?.kg ?? 0 }
    private var lastKg: Double { points.last?.kg ?? 0 }
    private var delta: Double { lastKg - firstKg }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("力量曲线")
                    .font(.tw(13.5, .bold))
                    .foregroundStyle(TWColor.ink2)
                Spacer(minLength: 0)
                if points.count >= 2 {
                    Text(delta >= 0 ? "+\(fmt(delta)) kg" : "\(fmt(delta)) kg")
                        .font(.tw(11.5, .bold))
                        .foregroundStyle(delta >= 0 ? TWColor.mint : TWColor.coral)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background {
                            Capsule().fill((delta >= 0 ? TWColor.mint : TWColor.coral).opacity(0.12))
                        }
                }
            }

            if points.count < 2 {
                Text("再练 1 次就能画出来了。每记一组都会算一次 e1RM（按重量和次数估的 1RM），攒够两次就成线。")
                    .font(.tw(11.5))
                    .foregroundStyle(TWColor.ink3)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                chart
                    .frame(height: 82)

                HStack {
                    Text(short(points.first?.date ?? ""))
                    Spacer()
                    Text("最新 \(fmt(lastKg)) kg")
                        .foregroundStyle(TWColor.purple)
                    Spacer()
                    Text(short(points.last?.date ?? ""))
                }
                .font(.tw(10))
                .foregroundStyle(TWColor.ink3)
            }
        }
        .padding(14)
        .twGlass(radius: 18)
    }

    private var chart: some View {
        GeometryReader { geo in
            let pts = cgPoints(geo.size)
            ZStack(alignment: .topLeading) {
                // 三条参考基线
                ForEach(0..<3, id: \.self) { i in
                    Rectangle()
                        .fill(TWColor.ink3.opacity(0.10))
                        .frame(height: 0.6)
                        .offset(y: geo.size.height * CGFloat(i) / 2)
                }

                // 上映过来的面积，让线有重量
                Path { p in
                    guard pts.count > 1 else { return }
                    p.move(to: CGPoint(x: pts[0].x, y: geo.size.height))
                    for q in pts { p.addLine(to: CGPoint(x: q.x, y: q.y)) }
                    p.addLine(to: CGPoint(x: pts[pts.count - 1].x, y: geo.size.height))
                }
                .fill(
                    LinearGradient(colors: [TWColor.purple.opacity(0.18), TWColor.purple.opacity(0.0)],
                                   startPoint: .top, endPoint: .bottom)
                )

                Path { p in
                    guard pts.count > 1 else { return }
                    p.move(to: CGPoint(x: pts[0].x, y: pts[0].y))
                    for q in pts.dropFirst() { p.addLine(to: CGPoint(x: q.x, y: q.y)) }
                }
                .stroke(
                    LinearGradient(colors: [TWColor.violet, TWColor.purple],
                                   startPoint: .leading, endPoint: .trailing),
                    style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round)
                )

                ForEach(Array(pts.enumerated()), id: \.offset) { pair in
                    Circle()
                        .fill(pair.offset == pts.count - 1 ? TWColor.purple : TWColor.glass(0.9))
                        .frame(width: pair.offset == pts.count - 1 ? 7 : 5,
                               height: pair.offset == pts.count - 1 ? 7 : 5)
                        .overlay {
                            Circle().strokeBorder(TWColor.purple.opacity(pair.offset == pts.count - 1 ? 0 : 0.55),
                                                  lineWidth: 1)
                        }
                        .position(x: pair.element.x, y: pair.element.y)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(achLabel)
    }

    private var achLabel: String {
        guard points.count >= 2, let f = points.first, let l = points.last else {
            return "力量曲线：还不够两次训练，先练满两次再看"
        }
        return "力量曲线：\(points.count) 次训练，从 \(fmt(f.kg)) 公斤到 \(fmt(l.kg)) 公斤"
    }

    private struct Pt { var x: CGFloat; var y: CGFloat }

    private func cgPoints(_ size: CGSize) -> [Pt] {
        let hi = max(points.map(\.kg).max() ?? 1, 1)
        let lo = min(points.map(\.kg).min() ?? 0, hi)
        let span = max(hi - lo, 0.5)
        let pad: CGFloat = 6
        let usable = max(size.height - pad * 2, 1)
        return points.enumerated().map { i, p in
            let x = points.count <= 1 ? size.width / 2
                : size.width * CGFloat(i) / CGFloat(points.count - 1)
            let y = size.height - pad - CGFloat((p.kg - lo) / span) * usable
            return Pt(x: min(max(x, 2), size.width - 2), y: y)
        }
    }

    private func fmt(_ v: Double) -> String {
        String(format: v == v.rounded() ? "%.0f" : "%.1f", v)
    }

    private func short(_ d: String) -> String {
        // 2026-11-26 → 11/26
        let parts = d.split(separator: "-")
        guard parts.count == 3 else { return d }
        return "\(Int(parts[1]) ?? 0)/\(Int(parts[2]) ?? 0)"
    }
}

/// 两个动作叠在同一张图上比：各自按自己的起点换算成百分比，
/// 这样 20kg 的哑铃和 80kg 的杠铃能放在一起看谁涨得快。
struct StrengthCurveCompareCard: View {
    let primaryName: String
    let primary: [E1RMPoint]
    let secondaryName: String
    let secondary: [E1RMPoint]

    private var ready: Bool { primary.count >= 2 && secondary.count >= 2 }

    private var allDates: [String] {
        Array(Set(primary.map(\.date)).union(secondary.map(\.date))).sorted()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("力量曲线对比")
                    .font(.tw(13.5, .bold))
                    .foregroundStyle(TWColor.ink2)
                Spacer(minLength: 0)
                Text("按各自起点换算 %")
                    .font(.tw(9.5))
                    .foregroundStyle(TWColor.ink3)
            }

            HStack(spacing: 14) {
                legendItem(name: primaryName, pts: primary, tint: TWColor.purple)
                legendItem(name: secondaryName, pts: secondary, tint: TWColor.blue)
                Spacer(minLength: 0)
            }

            if ready {
                chart
                    .frame(height: 96)
                HStack {
                    Text(short(allDates.first ?? ""))
                    Spacer()
                    Text(short(allDates.last ?? ""))
                }
                .font(.tw(10))
                .foregroundStyle(TWColor.ink3)
            } else {
                Text("两个动作都至少练过两次，才能叠在一起比。")
                    .font(.tw(11.5))
                    .foregroundStyle(TWColor.ink3)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .twGlass(radius: 18)
    }

    private func legendItem(name: String, pts: [E1RMPoint], tint: Color) -> some View {
        HStack(spacing: 5) {
            Capsule()
                .fill(tint)
                .frame(width: 13, height: 3)
            Text(name)
                .font(TWFont.micro.weight(.semibold))
                .foregroundStyle(TWColor.ink2)
                .lineLimit(1)
            if let p = pct(pts) {
                Text(p >= 0 ? "+\(fmtPct(p))%" : "\(fmtPct(p))%")
                    .font(.tw(10, .bold))
                    .foregroundStyle(p >= 0 ? TWColor.mint : TWColor.coral)
            }
        }
    }

    private var chart: some View {
        GeometryReader { geo in
            let size = geo.size
            let range = valueRange
            let a = points(primary, size, range)
            let b = points(secondary, size, range)
            ZStack(alignment: .topLeading) {
                ForEach(0..<3, id: \.self) { i in
                    Rectangle()
                        .fill(TWColor.ink3.opacity(0.10))
                        .frame(height: 0.6)
                        .offset(y: size.height * CGFloat(i) / 2)
                }

                line(a, tint: TWColor.purple)
                line(b, tint: TWColor.blue)

                ForEach(Array(a.enumerated()), id: \.offset) { pair in
                    dot(pair.element, tint: TWColor.purple, big: pair.offset == a.count - 1)
                }
                ForEach(Array(b.enumerated()), id: \.offset) { pair in
                    dot(pair.element, tint: TWColor.blue, big: pair.offset == b.count - 1)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(achLabel)
    }

    private func line(_ pts: [Pt], tint: Color) -> some View {
        Path { p in
            guard pts.count > 1 else { return }
            p.move(to: CGPoint(x: pts[0].x, y: pts[0].y))
            for q in pts.dropFirst() { p.addLine(to: CGPoint(x: q.x, y: q.y)) }
        }
        .stroke(tint, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
    }

    private func dot(_ at: Pt, tint: Color, big: Bool) -> some View {
        Circle()
            .fill(big ? tint : TWColor.glass(0.9))
            .frame(width: big ? 6.5 : 4.5, height: big ? 6.5 : 4.5)
            .overlay {
                Circle().strokeBorder(tint.opacity(big ? 0 : 0.55), lineWidth: 1)
            }
            .position(x: at.x, y: at.y)
    }

    private var achLabel: String {
        let a = pct(primary).map { "\(primaryName) \(fmtPct($0))%，" } ?? "\(primaryName) 数据不足，"
        let b = pct(secondary).map { "\(secondaryName) \(fmtPct($0))%" } ?? "\(secondaryName) 数据不足"
        return "力量曲线对比：\(a)\(b)"
    }

    // MARK: - 计算

    private struct Pt { var x: CGFloat; var y: CGFloat }

    private func relValues(_ pts: [E1RMPoint]) -> [Double] {
        guard let f = pts.first, f.kg > 0 else { return [] }
        return pts.map { $0.kg / f.kg * 100 }
    }

    private var valueRange: (lo: Double, hi: Double) {
        let all = relValues(primary) + relValues(secondary)
        guard let lo = all.min(), let hi = all.max(), hi > lo else { return (90, 110) }
        return (lo - 2, hi + 2)
    }

    private func points(_ pts: [E1RMPoint], _ size: CGSize, _ range: (lo: Double, hi: Double)) -> [Pt] {
        let rels = relValues(pts)
        guard rels.count == pts.count, rels.count >= 2, allDates.count >= 2 else { return [] }
        let pad: CGFloat = 5
        let usable = max(size.height - pad * 2, 1)
        let span = max(range.hi - range.lo, 0.5)
        var out: [Pt] = []
        for (i, p) in pts.enumerated() {
            let idx = allDates.firstIndex(of: p.date) ?? i
            let x = size.width * CGFloat(idx) / CGFloat(allDates.count - 1)
            let y = size.height - pad - CGFloat((rels[i] - range.lo) / span) * usable
            out.append(Pt(x: min(max(x, 2), size.width - 2), y: y))
        }
        return out
    }

    private func pct(_ pts: [E1RMPoint]) -> Double? {
        guard let f = pts.first, let l = pts.last, f.kg > 0, pts.count >= 2 else { return nil }
        return (l.kg - f.kg) / f.kg * 100
    }

    private func fmtPct(_ v: Double) -> String {
        String(format: "%.1f", v)
    }

    private func short(_ d: String) -> String {
        let parts = d.split(separator: "-")
        guard parts.count == 3 else { return d }
        return "\(Int(parts[1]) ?? 0)/\(Int(parts[2]) ?? 0)"
    }
}
