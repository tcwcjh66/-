import Foundation
import SwiftUI

/// 3D 姿态审计：把 200 个动作按姿态族折叠成 69 张代表图。
/// 这不是给用户日常用的页面，而是验收/排查时能一眼看出哪一族还是通用站姿。
struct PoseAuditSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var page: Int

    private let perPage = 12
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 9), count: 3)

    init(page: Int = 0) {
        _page = State(initialValue: max(0, page))
    }

    private var families: [PoseFamily] { PoseFamily.all }

    private var pageCount: Int {
        max(1, Int(ceil(Double(families.count) / Double(perPage))))
    }

    private var visible: [PoseFamily] {
        let start = min(page * perPage, max(0, families.count - 1))
        let end = min(start + perPage, families.count)
        guard start < end else { return [] }
        return Array(families[start..<end])
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("3D 姿态审计")
                        .font(.tw(24, .heavy))
                        .foregroundStyle(TWColor.ink)
                    Text("\(Move3DCoverage.total) 个动作 · \(Move3DCoverage.kinds) 类姿态 · \(Move3DCoverage.mapped) 个有专属姿态")
                        .font(.tw(11, .medium))
                        .foregroundStyle(TWColor.ink3)
                }
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.tw(13, .bold))
                        .foregroundStyle(TWColor.ink2)
                        .frame(width: 32, height: 32)
                        .background(Circle().fill(TWColor.glass(0.6)))
                }
                .buttonStyle(.twQuiet)
            }
            .padding(.horizontal, 18)
            .padding(.top, 18)
            .padding(.bottom, 10)

            HStack(spacing: 8) {
                Text("第 \(page + 1) / \(pageCount) 页")
                    .font(.tw(11, .bold))
                    .foregroundStyle(TWColor.ink2)
                Spacer()
                if page > 0 {
                    Button("上一页") { page -= 1 }
                        .font(.tw(11, .bold))
                        .buttonStyle(.twQuiet)
                }
                if page + 1 < pageCount {
                    Button("下一页") { page += 1 }
                        .font(.tw(11, .bold))
                        .buttonStyle(.twQuiet)
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 8)

            ScrollView {
                LazyVGrid(columns: columns, spacing: 9) {
                    ForEach(visible) { family in
                        VStack(spacing: 3) {
                            Move3DImage(move: family.representative, phase: 0.28, renderSize: 220)
                                .frame(height: 102)
                                .frame(maxWidth: .infinity)
                                .background(TWColor.glass(0.55))
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            Text(family.label)
                                .font(.tw(10.5, .bold))
                                .foregroundStyle(TWColor.ink)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                            Text("\(family.moves.count) 个")
                                .font(.tw(9, .medium))
                                .foregroundStyle(TWColor.ink3)
                        }
                        .padding(5)
                        .background(TWColor.glass(0.35))
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 24)
            }
        }
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
    }
}

private struct PoseFamily: Identifiable {
    let kind: MovePoseKind
    let label: String
    let moves: [MoveItem]
    var id: String { kind.rawValue }
    var representative: MoveItem { moves[0] }

    static var all: [PoseFamily] {
        let grouped = Dictionary(grouping: MoveRepository.all, by: { $0.poseKind })
        let labels = PoseAuditLabel.labels
        let order = PoseAuditLabel.order
        return grouped.compactMap { kind, moves in
            guard !kind.isGenericFallback, !moves.isEmpty else { return nil }
            return PoseFamily(kind: kind, label: labels[kind] ?? kind.rawValue, moves: moves)
        }
        .sorted {
            let a = order.firstIndex(of: $0.kind) ?? 999
            let b = order.firstIndex(of: $1.kind) ?? 999
            if a == b { return $0.moves.count > $1.moves.count }
            return a < b
        }
    }
}

private enum PoseAuditLabel {
    static let labels: [MovePoseKind: String] = [
        .bench: "平板卧推", .benchSingle: "单臂卧推", .benchIncline: "上斜卧推", .benchDecline: "下斜卧推", .floorPress: "地板卧推",
        .chestPress: "站姿推胸", .chestPressSeated: "坐姿推胸", .cableFly: "绳索夹胸", .pecDeck: "蝴蝶机夹胸", .pushup: "俯卧撑",
        .dip: "双杠臂屈伸", .pullover: "仰卧上拉",
        .plank: "平板支撑", .sidePlank: "侧平板", .dragonFlag: "龙旗",
        .crunch: "卷腹", .kneelCrunch: "跪姿绳索卷腹", .kneelCrunchSingle: "单臂跪姿卷腹", .situp: "仰卧起坐", .legRaise: "仰卧举腿",
        .bicycle: "空中蹬车", .scissor: "剪刀腿", .hipThrust: "臀推",
        .hipThrustSingle: "单腿臀推", .lunge: "弓步/分腿",
        .calf: "站姿提踵", .calfSingle: "单腿提踵", .calfSeated: "坐姿提踵",
        .calfSeatedSingle: "单腿坐姿提踵",
        .squat: "深蹲", .hinge: "硬拉/铰链", .legPress: "腿举",
        .legPressSingle: "单腿腿举", .legCurl: "腿弯举", .legCurlSingle: "单腿腿弯举",
        .legExtension: "腿屈伸", .legExtensionSingle: "单腿腿屈伸",
        .hipAbduct: "髋外展", .hipAbductSeated: "坐姿髋外展", .stepUp: "登台阶",
        .pull: "引体/下拉", .row: "划船", .rowSingle: "单臂划船", .seatedRow: "坐姿划船",
        .straightArmPulldown: "直臂下压", .rearDelt: "反向飞鸟",
        .lateral: "侧平举", .lateralSeated: "坐姿侧平举", .frontRaise: "前平举",
        .shrug: "耸肩", .uprightRow: "直立划船", .curl: "弯举", .curlSingle: "单臂弯举", .curlSeated: "坐姿弯举", .skullCrusher: "仰卧臂屈伸", .extensionMove: "臂屈伸",
        .overheadPress: "推举", .overheadPressSingle: "单臂推举", .overheadPressSeated: "坐姿推举", .handstand: "倒立撑", .yRaise: "Y 字举",
        .deadBug: "死虫", .birdDog: "鸟狗", .abWheel: "健腹轮",
        .russianTwist: "俄罗斯转体", .mountainClimber: "登山跑",
        .hangingKnee: "悬垂抬膝", .hangingLeg: "悬垂举腿",
        .sideBend: "侧屈", .backExtension: "山羊挺身", .pallof: "Pallof 推"
    ]

    static let order: [MovePoseKind] = [
        .bench, .benchSingle, .benchIncline, .benchDecline, .floorPress, .pecDeck, .chestPress, .chestPressSeated, .cableFly, .pullover, .pushup, .dip,
        .plank, .sidePlank, .dragonFlag, .crunch, .kneelCrunch, .kneelCrunchSingle, .situp, .legRaise, .bicycle, .scissor,
        .hipThrust, .hipThrustSingle, .lunge, .squat, .hinge, .legPress, .legPressSingle,
        .legCurl, .legCurlSingle, .legExtension, .legExtensionSingle, .hipAbduct, .hipAbductSeated,
        .calf, .calfSingle, .calfSeated, .calfSeatedSingle, .stepUp,
        .pull, .row, .rowSingle, .seatedRow, .straightArmPulldown, .rearDelt, .lateral, .lateralSeated,
        .frontRaise, .shrug, .uprightRow, .curl, .curlSingle, .curlSeated, .skullCrusher, .extensionMove, .overheadPress, .overheadPressSingle, .overheadPressSeated, .handstand,
        .yRaise, .deadBug, .birdDog, .abWheel, .russianTwist, .mountainClimber,
        .hangingKnee, .hangingLeg, .sideBend, .backExtension, .pallof
    ]
}
