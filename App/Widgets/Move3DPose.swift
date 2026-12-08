import Foundation
import SceneKit


/// 同时给起始位和发力位设置同一套基础关节，具体差异在后面单独改 b。
private func configureBoth(_ a: inout MovePoseSpec,
                           _ b: inout MovePoseSpec,
                           _ body: (inout MovePoseSpec) -> Void) {
    body(&a)
    body(&b)
}

/// 200 个动作先归到可数的姿态族，再在族内做起始/发力两帧。
/// 关键词只负责「这是哪一类动作」，具体角度交给 MovePoseSpec。
enum MovePoseKind: String, CaseIterable, Hashable {
    case bench, benchIncline, chestPress, pushup, dip, pullover
    case plank, sidePlank, crunch, situp, legRaise, hipThrust, lunge, calf, calfSingle, calfSeated
    case squat, hinge, legPress, legCurl, legExtension, hipAbduct, stepUp
    case pull, row, rearDelt, lateral, frontRaise, shrug, curl, extensionMove
    case overheadPress, handstand, yRaise
    case deadBug, birdDog, abWheel, russianTwist, mountainClimber, hangingKnee
    case sideBend, backExtension, pallof
    case chest, back, legs, shoulders, arms, core, standing

    init(name n: String, group: String) {
        if n.contains("倒立") { self = .handstand }
        else if n.contains("双杠臂屈伸") || n.contains("凳上反屈伸") { self = .dip }
        else if n.contains("臂屈伸") && (n.contains("仰卧") || n.contains("颈后") || n.contains("哑铃")) { self = .extensionMove }
        else if n.contains("俯卧撑") { self = .pushup }
        else if n.contains("引体") || n.contains("下拉") { self = .pull }
        else if n.contains("悬垂抬膝") || n.contains("悬垂举腿") { self = .hangingKnee }
        else if n.contains("健腹轮") { self = .abWheel }
        else if n.contains("死虫") { self = .deadBug }
        else if n.contains("鸟狗") { self = .birdDog }
        else if n.contains("登山跑") { self = .mountainClimber }
        else if n.contains("Pallof") { self = .pallof }
        else if n.contains("俄罗斯转体") { self = .russianTwist }
        else if n.contains("侧屈") { self = .sideBend }
        else if n.contains("侧平板") || n.contains("侧向平板") { self = .sidePlank }
        else if n.contains("平板") || n.contains("支撑") || n.contains("龙旗") { self = .plank }
        else if n.contains("山羊挺身") { self = .backExtension }
        else if n.contains("臀推") || n.contains("臀桥") { self = .hipThrust }
        else if n.contains("提踵") || n.contains("小腿") {
            if n.contains("坐姿") { self = .calfSeated }
            else if n.contains("单腿") { self = .calfSingle }
            else { self = .calf }
        }
        else if n.contains("腿弯举") { self = .legCurl }
        else if n.contains("腿屈伸") { self = .legExtension }
        else if n.contains("腿举") { self = .legPress }
        else if n.contains("髋外展") || n.contains("髋内收") { self = .hipAbduct }
        else if n.contains("登台阶") { self = .stepUp }
        else if n.contains("前蹲") || n.contains("深蹲") || n.contains("靠墙静蹲") { self = .squat }
        else if n.contains("硬拉") || n.contains("早安式") || n.contains("体前屈") { self = .hinge }
        else if n.contains("推胸") { self = .chestPress }
        else if n.contains("卧推") || n.contains("夹胸") || (n.contains("飞鸟") && group == "胸") { self = .bench }
        else if n.contains("上拉") { self = .pullover }
        else if n.contains("反向飞鸟") || n.contains("俯身飞鸟") { self = .rearDelt }
        else if n.contains("划船") || n.contains("面拉") || (n.contains("下压") && n.contains("直臂")) { self = .row }
        else if n.contains("箭步") || n.contains("分腿") || n.contains("保加利亚") { self = .lunge }
        else if n.contains("单腿") { self = .lunge }
        else if n.contains("侧平举") || (n.contains("飞鸟") && group == "肩") { self = .lateral }
        else if n.contains("前平举") { self = .frontRaise }
        else if n.contains("耸肩") { self = .shrug }
        else if n.contains("弯举") || n.contains("锤式") { self = .curl }
        else if n.contains("臂屈伸") || n.contains("下压") { self = .extensionMove }
        else if n.contains("Y 字举") { self = .yRaise }
        else if n.contains("推举") || n.contains("肩推") { self = .overheadPress }
        else if n.contains("卷腹") { self = .crunch }
        else if n.contains("仰卧起坐") || n.contains("两头起") { self = .situp }
        else if n.contains("举腿") || n.contains("剪刀腿") || n.contains("蹬自行车") { self = .legRaise }
        else if group == "胸" { self = .chest }
        else if group == "背" { self = .back }
        else if group == "腿" { self = .legs }
        else if group == "肩" { self = .shoulders }
        else if group == "手臂" { self = .arms }
        else if group == "核心" { self = .core }
        else { self = .standing }
    }

    var isHorizontal: Bool {
        switch self {
        case .bench, .benchIncline, .pushup, .plank, .sidePlank, .crunch, .situp,
             .legRaise, .hipThrust, .legCurl, .legExtension, .legPress,
             .deadBug, .birdDog, .abWheel:
            return true
        default:
            return false
        }
    }

    var studioYaw: Float {
        switch self {
        case .bench: return 0.72
        case .benchIncline: return 0.66
        case .pushup, .plank, .sidePlank, .mountainClimber: return 1.12
        case .crunch, .situp, .hipThrust: return 0.96
        case .legRaise, .legCurl, .legExtension, .deadBug: return 1.12
        case .legPress: return 0.9
        case .birdDog, .abWheel: return 0.82
        case .lunge: return 0.55
        case .row, .rearDelt, .hinge, .squat: return 0.42
        default: return 0.22
        }
    }

    var isGenericFallback: Bool {
        switch self {
        case .standing, .chest, .back, .legs, .shoulders, .arms, .core: return true
        default: return false
        }
    }

    /// 起始位 / 发力位。很多动作只有一帧，返回同一个 spec 即可。
    func poses() -> (begin: MovePoseSpec, end: MovePoseSpec) {
        var a = MovePoseSpec()
        var b = a
        a.yaw = studioYaw
        b.yaw = studioYaw

        switch self {
        case .bench:
            a.hipY = 0.50; b.hipY = 0.50
            configureBoth(&a, &b) { p in
                p.spine = SCNVector3(-1.42, 0, 0)
                p.chest = SCNVector3(-0.12, 0, 0)
                p.setArms(shoulderX: -1.38, shoulderZ: 0.18, elbowX: -0.28)
                p.setLegs(hipX: -1.25, hipZ: 0.12, kneeX: 1.45)
            }
            b.setArms(shoulderX: -1.18, shoulderZ: 0.18, elbowX: -0.50)

        case .benchIncline:
            a.hipY = 0.56; b.hipY = 0.56
            configureBoth(&a, &b) { p in
                p.spine = SCNVector3(-1.12, 0, 0)
                p.chest = SCNVector3(-0.08, 0, 0)
                p.setArms(shoulderX: -1.32, shoulderZ: 0.18, elbowX: -0.25)
                p.setLegs(hipX: -1.18, hipZ: 0.12, kneeX: 1.36)
            }
            b.setArms(shoulderX: -1.12, shoulderZ: 0.18, elbowX: -0.45)

        case .chestPress:
            a.hipY = 0.80; b.hipY = 0.80
            configureBoth(&a, &b) { p in
                p.spine = SCNVector3(0.05, 0, 0)
                p.setArms(shoulderX: -1.55, shoulderZ: 0.18, elbowX: -0.95)
                p.setLegs(hipX: -0.25, hipZ: 0.08, kneeX: 0.35)
            }
            b.setArms(shoulderX: -1.55, shoulderZ: 0.18, elbowX: -0.15)

        case .pushup:
            a.hipY = 0.47; b.hipY = 0.47
            configureBoth(&a, &b) { p in
                p.spine = SCNVector3(1.34, 0, 0)
                p.chest = SCNVector3(0.10, 0, 0)
                p.setArms(shoulderX: -1.30, shoulderZ: 0.20, elbowX: -0.12)
                p.setLegs(hipX: 0.05, hipZ: 0.08, kneeX: 0.05)
            }
            b.setArms(shoulderX: -1.20, shoulderZ: 0.20, elbowX: -0.42)

        case .dip:
            a.hipY = 0.55; b.hipY = 0.55
            configureBoth(&a, &b) { p in
                p.spine = SCNVector3(0.25, 0, 0)
                p.setArms(shoulderX: 0.18, shoulderZ: 0.12, elbowX: -1.35)
                p.setLegs(hipX: -0.20, hipZ: 0.10, kneeX: 0.35)
            }
            b.setArms(shoulderX: 0.18, shoulderZ: 0.12, elbowX: -0.55)

        case .pullover:
            a.hipY = 0.50; b.hipY = 0.50
            configureBoth(&a, &b) { p in
                p.spine = SCNVector3(-1.42, 0, 0)
                p.chest = SCNVector3(-0.10, 0, 0)
                p.setArms(shoulderX: -2.95, shoulderZ: 0.15, elbowX: -0.12)
                p.setLegs(hipX: -1.25, hipZ: 0.12, kneeX: 1.45)
            }
            b.setArms(shoulderX: -2.55, shoulderZ: 0.15, elbowX: -0.16)

        case .plank:
            a.hipY = 0.47; b.hipY = 0.47
            configureBoth(&a, &b) { p in
                p.spine = SCNVector3(1.42, 0, 0)
                p.chest = SCNVector3(0.08, 0, 0)
                p.setArms(shoulderX: -1.42, shoulderZ: 0.16, elbowX: -0.18)
                p.setLegs(hipX: 0.03, hipZ: 0.08, kneeX: 0.04)
            }

        case .sidePlank:
            a.hipY = 0.47; b.hipY = 0.47
            configureBoth(&a, &b) { p in
                p.spine = SCNVector3(1.30, 0, 0)
                p.chest = SCNVector3(0.08, 0, 0)
                p.shoulderL = SCNVector3(-1.25, 0, -0.10)
                p.shoulderR = SCNVector3(-2.80, 0, 0.20)
                p.elbowL = SCNVector3(-0.12, 0, 0)
                p.elbowR = SCNVector3(-0.25, 0, 0)
                p.setLegs(hipX: 0.03, hipZ: 0.06, kneeX: 0.04)
            }

        case .crunch:
            a.hipY = 0.56; b.hipY = 0.56
            configureBoth(&a, &b) { p in
                p.spine = SCNVector3(0.72, 0, 0)
                p.chest = SCNVector3(-0.18, 0, 0)
                p.setArms(shoulderX: -1.05, shoulderZ: 0.16, elbowX: -0.35)
                p.setLegs(hipX: -1.35, hipZ: 0.10, kneeX: 1.40)
            }
            b.spine = SCNVector3(1.00, 0, 0)
            b.setArms(shoulderX: -1.35, shoulderZ: 0.16, elbowX: -0.40)

        case .situp:
            a.hipY = 0.55; b.hipY = 0.55
            configureBoth(&a, &b) { p in
                p.spine = SCNVector3(0.95, 0, 0)
                p.chest = SCNVector3(-0.15, 0, 0)
                p.setArms(shoulderX: -1.50, shoulderZ: 0.16, elbowX: -0.40)
                p.setLegs(hipX: -1.30, hipZ: 0.10, kneeX: 1.30)
            }
            b.spine = SCNVector3(1.22, 0, 0)

        case .legRaise:
            a.hipY = 0.50; b.hipY = 0.50
            configureBoth(&a, &b) { p in
                p.spine = SCNVector3(-1.45, 0, 0)
                p.chest = SCNVector3(0.05, 0, 0)
                p.setArms(shoulderX: 0.15, shoulderZ: 0.18, elbowX: -0.18)
                p.setLegs(hipX: -1.50, hipZ: 0.10, kneeX: 0.10)
            }
            b.setLegs(hipX: -1.15, hipZ: 0.10, kneeX: 0.55)

        case .hipThrust:
            a.hipY = 0.50; b.hipY = 0.62
            configureBoth(&a, &b) { p in
                p.spine = SCNVector3(-0.10, 0, 0)
                p.setArms(shoulderX: 0.10, shoulderZ: 0.16, elbowX: -0.20)
                p.setLegs(hipX: -1.35, hipZ: 0.12, kneeX: 1.40)
            }
            b.spine = SCNVector3(-0.34, 0, 0)
            b.setLegs(hipX: -1.45, hipZ: 0.12, kneeX: 1.53)

        case .lunge:
            a.hipY = 0.74; b.hipY = 0.74
            configureBoth(&a, &b) { p in
                p.spine = SCNVector3(0.18, 0, 0)
                p.setArms(shoulderX: -0.12, shoulderZ: 0.10, elbowX: -0.30)
                p.hipL = SCNVector3(-1.35, 0, -0.08)
                p.kneeL = SCNVector3(1.50, 0, 0)
                p.hipR = SCNVector3(0.38, 0, 0.08)
                p.kneeR = SCNVector3(0.25, 0, 0)
            }
            b.hipL = SCNVector3(-1.50, 0, -0.08)
            b.kneeL = SCNVector3(1.55, 0, 0)

        case .calf:
            a.hipY = 0.92; b.hipY = 0.92
            configureBoth(&a, &b) { p in
                p.setArms(shoulderX: -0.10, shoulderZ: 0.10, elbowX: -0.20)
                p.setLegs(hipX: 0.02, hipZ: 0.06, kneeX: 0.02)
            }
            b.rootLift = 0.06

        case .calfSingle:
            a.hipY = 0.92; b.hipY = 0.92
            configureBoth(&a, &b) { p in
                p.setArms(shoulderX: -0.10, shoulderZ: 0.10, elbowX: -0.20)
                p.hipL = SCNVector3(0.02, 0, -0.06)
                p.kneeL = SCNVector3(0.02, 0, 0)
                p.hipR = SCNVector3(-0.85, 0, 0.06)
                p.kneeR = SCNVector3(1.25, 0, 0)
            }
            b.rootLift = 0.06

        case .calfSeated:
            a.hipY = 0.58; b.hipY = 0.58
            configureBoth(&a, &b) { p in
                p.spine = SCNVector3(0.08, 0, 0)
                p.setArms(shoulderX: -0.35, shoulderZ: 0.12, elbowX: -0.60)
                p.setLegs(hipX: -1.30, hipZ: 0.10, kneeX: 1.40)
            }
            b.rootLift = 0.05

        case .squat:
            a.hipY = 0.68; b.hipY = 0.68
            configureBoth(&a, &b) { p in
                p.spine = SCNVector3(0.22, 0, 0)
                p.setArms(shoulderX: -0.45, shoulderZ: 0.15, elbowX: -0.70)
                p.setLegs(hipX: -1.05, hipZ: 0.12, kneeX: 1.55)
            }
            b.setLegs(hipX: -1.20, hipZ: 0.12, kneeX: 1.80)

        case .hinge:
            a.hipY = 0.86; b.hipY = 0.86
            configureBoth(&a, &b) { p in
                p.spine = SCNVector3(0.85, 0, 0)
                p.setArms(shoulderX: -0.15, shoulderZ: 0.10, elbowX: -0.20)
                p.setLegs(hipX: -0.18, hipZ: 0.08, kneeX: 0.30)
            }
            b.spine = SCNVector3(1.02, 0, 0)
            b.setLegs(hipX: -0.25, hipZ: 0.08, kneeX: 0.36)

        case .legPress:
            a.hipY = 0.48; b.hipY = 0.48
            configureBoth(&a, &b) { p in
                p.spine = SCNVector3(-1.15, 0, 0)
                p.chest = SCNVector3(-0.08, 0, 0)
                p.setArms(shoulderX: -0.15, shoulderZ: 0.12, elbowX: -0.20)
                p.setLegs(hipX: -1.30, hipZ: 0.12, kneeX: 1.40)
            }
            b.setLegs(hipX: -1.50, hipZ: 0.12, kneeX: 1.60)

        case .legCurl:
            a.hipY = 0.48; b.hipY = 0.48
            configureBoth(&a, &b) { p in
                p.spine = SCNVector3(-1.40, 0, 0)
                p.chest = SCNVector3(0.06, 0, 0)
                p.setArms(shoulderX: 0.20, shoulderZ: 0.16, elbowX: -0.20)
                p.setLegs(hipX: -0.05, hipZ: 0.10, kneeX: 1.50)
            }
            b.setLegs(hipX: -0.05, hipZ: 0.10, kneeX: 0.35)

        case .legExtension:
            a.hipY = 0.56; b.hipY = 0.56
            configureBoth(&a, &b) { p in
                p.spine = SCNVector3(-1.30, 0, 0)
                p.chest = SCNVector3(-0.05, 0, 0)
                p.setArms(shoulderX: 0.20, shoulderZ: 0.16, elbowX: -0.20)
                p.setLegs(hipX: -1.35, hipZ: 0.10, kneeX: 1.20)
            }
            b.setLegs(hipX: -1.35, hipZ: 0.10, kneeX: 0.05)

        case .hipAbduct:
            a.hipY = 0.62; b.hipY = 0.62
            configureBoth(&a, &b) { p in
                p.spine = SCNVector3(-0.05, 0, 0)
                p.setArms(shoulderX: -0.40, shoulderZ: 0.18, elbowX: -0.35)
                p.setLegs(hipX: -0.15, hipZ: 0.25, kneeX: 1.30)
            }
            b.setLegs(hipX: -0.15, hipZ: 0.55, kneeX: 1.30)

        case .stepUp:
            a.hipY = 0.82; b.hipY = 0.82
            configureBoth(&a, &b) { p in
                p.spine = SCNVector3(0.10, 0, 0)
                p.setArms(shoulderX: -0.10, shoulderZ: 0.10, elbowX: -0.25)
                p.hipL = SCNVector3(-1.15, 0, -0.08)
                p.kneeL = SCNVector3(1.35, 0, 0)
                p.hipR = SCNVector3(0.15, 0, 0.08)
                p.kneeR = SCNVector3(0.20, 0, 0)
            }
            b.hipL = SCNVector3(-1.30, 0, -0.08)
            b.kneeL = SCNVector3(1.45, 0, 0)

        case .pull:
            a.hipY = 0.92; b.hipY = 0.92
            configureBoth(&a, &b) { p in
                p.spine = SCNVector3(-0.08, 0, 0)
                p.setArms(shoulderX: -2.72, shoulderZ: 0.18, elbowX: -0.30)
                p.setLegs(hipX: 0.02, hipZ: 0.08, kneeX: 0.10)
            }
            b.setArms(shoulderX: -2.10, shoulderZ: 0.18, elbowX: -1.10)

        case .row:
            a.hipY = 0.88; b.hipY = 0.88
            configureBoth(&a, &b) { p in
                p.spine = SCNVector3(0.68, 0, 0)
                p.chest = SCNVector3(-0.10, 0, 0)
                p.setArms(shoulderX: -0.50, shoulderZ: 0.18, elbowX: -0.20)
                p.setLegs(hipX: -0.12, hipZ: 0.08, kneeX: 0.30)
            }
            b.setArms(shoulderX: -0.60, shoulderZ: 0.18, elbowX: -0.95)

        case .rearDelt:
            a.hipY = 0.86; b.hipY = 0.86
            configureBoth(&a, &b) { p in
                p.spine = SCNVector3(0.48, 0, 0)
                p.chest = SCNVector3(-0.08, 0, 0)
                p.setArms(shoulderX: -0.25, shoulderZ: 1.22, elbowX: -0.28)
                p.setLegs(hipX: -0.12, hipZ: 0.08, kneeX: 0.30)
            }
            b.setArms(shoulderX: -0.28, shoulderZ: 1.35, elbowX: -0.30)

        case .lateral:
            a.hipY = 0.92; b.hipY = 0.92
            configureBoth(&a, &b) { p in
                p.setArms(shoulderX: -0.18, shoulderZ: 0.35, elbowX: -0.18)
                p.setLegs(hipX: 0.02, hipZ: 0.08, kneeX: 0.08)
            }
            b.setArms(shoulderX: -0.18, shoulderZ: 1.18, elbowX: -0.18)

        case .frontRaise:
            a.hipY = 0.92; b.hipY = 0.92
            configureBoth(&a, &b) { p in
                p.setArms(shoulderX: -0.30, shoulderZ: 0.10, elbowX: -0.22)
                p.setLegs(hipX: 0.02, hipZ: 0.08, kneeX: 0.08)
            }
            b.setArms(shoulderX: -1.48, shoulderZ: 0.10, elbowX: -0.22)

        case .shrug:
            a.hipY = 0.92; b.hipY = 0.92
            configureBoth(&a, &b) { p in
                p.setArms(shoulderX: -0.10, shoulderZ: 0.10, elbowX: -0.15)
                p.setLegs(hipX: 0.02, hipZ: 0.08, kneeX: 0.08)
            }
            a.shoulderLift = 0.03; b.shoulderLift = 0.10

        case .curl:
            a.hipY = 0.92; b.hipY = 0.92
            configureBoth(&a, &b) { p in
                p.setArms(shoulderX: -0.10, shoulderZ: 0.08, elbowX: -0.30)
                p.setLegs(hipX: 0.02, hipZ: 0.08, kneeX: 0.08)
            }
            b.setArms(shoulderX: -0.10, shoulderZ: 0.08, elbowX: -1.42)

        case .extensionMove:
            a.hipY = 0.92; b.hipY = 0.92
            configureBoth(&a, &b) { p in
                p.setArms(shoulderX: -2.45, shoulderZ: 0.12, elbowX: -0.85)
                p.setLegs(hipX: 0.02, hipZ: 0.08, kneeX: 0.08)
            }
            b.setArms(shoulderX: -2.45, shoulderZ: 0.12, elbowX: -1.25)

        case .overheadPress:
            a.hipY = 0.92; b.hipY = 0.92
            configureBoth(&a, &b) { p in
                p.spine = SCNVector3(-0.02, 0, 0)
                p.setArms(shoulderX: -2.35, shoulderZ: 0.16, elbowX: -0.90)
                p.setLegs(hipX: 0.02, hipZ: 0.08, kneeX: 0.10)
            }
            b.setArms(shoulderX: -2.90, shoulderZ: 0.16, elbowX: -0.15)

        case .handstand:
            a.hipY = 0.93; b.hipY = 0.93
            configureBoth(&a, &b) { p in
                p.rootPitch = .pi
                p.rootLift = 2.12
                p.spine = SCNVector3(0.02, 0, 0)
                // 身体倒过来后，肩关节再转 180°，手臂才会朝地面撑住。
                p.setArms(shoulderX: .pi, shoulderZ: 0.12, elbowX: -0.05)
                p.setLegs(hipX: 0.03, hipZ: 0.08, kneeX: 0.10)
            }
            b.rootLift = 2.16

        case .yRaise:
            a.hipY = 0.92; b.hipY = 0.92
            configureBoth(&a, &b) { p in
                p.setArms(shoulderX: -0.20, shoulderZ: 0.30, elbowX: -0.15)
                p.setLegs(hipX: 0.02, hipZ: 0.08, kneeX: 0.08)
            }
            b.setArms(shoulderX: -0.85, shoulderZ: 0.75, elbowX: -0.15)

        case .deadBug:
            a.hipY = 0.50; b.hipY = 0.50
            configureBoth(&a, &b) { p in
                p.spine = SCNVector3(-1.45, 0, 0)
                p.chest = SCNVector3(0.05, 0, 0)
                p.shoulderL = SCNVector3(-1.55, 0, -0.20)
                p.shoulderR = SCNVector3(0.15, 0, 0.20)
                p.elbowL = SCNVector3(-0.20, 0, 0)
                p.elbowR = SCNVector3(-0.20, 0, 0)
                p.hipL = SCNVector3(-1.55, 0, -0.10)
                p.kneeL = SCNVector3(1.40, 0, 0)
                p.hipR = SCNVector3(-0.10, 0, 0.10)
                p.kneeR = SCNVector3(0.20, 0, 0)
            }
            b.shoulderL = SCNVector3(0.15, 0, -0.20)
            b.hipR = SCNVector3(-1.55, 0, 0.10); b.kneeR = SCNVector3(1.40, 0, 0)
            b.hipL = SCNVector3(-0.10, 0, -0.10); b.kneeL = SCNVector3(0.20, 0, 0)

        case .birdDog:
            a.hipY = 0.58; b.hipY = 0.58
            configureBoth(&a, &b) { p in
                p.spine = SCNVector3(1.18, 0, 0)
                p.chest = SCNVector3(0.08, 0, 0)
                p.setArms(shoulderX: -0.95, shoulderZ: 0.16, elbowX: -0.15)
                p.hipL = SCNVector3(-1.50, 0, -0.10)
                p.kneeL = SCNVector3(1.50, 0, 0)
                p.hipR = SCNVector3(0.20, 0, 0.10)
                p.kneeR = SCNVector3(0.20, 0, 0)
            }
            b.shoulderL = SCNVector3(-1.90, 0, -0.20)
            b.hipR = SCNVector3(0.65, 0, 0.10)
            b.kneeR = SCNVector3(0.10, 0, 0)

        case .abWheel:
            a.hipY = 0.55; b.hipY = 0.55
            configureBoth(&a, &b) { p in
                p.spine = SCNVector3(1.05, 0, 0)
                p.setArms(shoulderX: -1.15, shoulderZ: 0.14, elbowX: -0.15)
                p.setLegs(hipX: -1.50, hipZ: 0.10, kneeX: 1.50)
            }
            b.spine = SCNVector3(1.35, 0, 0)
            b.setArms(shoulderX: -1.35, shoulderZ: 0.14, elbowX: -0.12)

        case .russianTwist:
            a.hipY = 0.55; b.hipY = 0.55
            configureBoth(&a, &b) { p in
                p.spine = SCNVector3(0.55, 0, 0)
                p.setArms(shoulderX: -1.45, shoulderZ: 0.20, elbowX: -0.35)
                p.setLegs(hipX: -1.25, hipZ: 0.10, kneeX: 1.40)
            }
            a.chest = SCNVector3(0, 0.30, 0)
            b.chest = SCNVector3(0, -0.30, 0)

        case .mountainClimber:
            a.hipY = 0.47; b.hipY = 0.47
            configureBoth(&a, &b) { p in
                p.spine = SCNVector3(1.34, 0, 0)
                p.chest = SCNVector3(0.10, 0, 0)
                p.setArms(shoulderX: -1.25, shoulderZ: 0.18, elbowX: -0.20)
                p.hipL = SCNVector3(-1.50, 0, -0.10)
                p.kneeL = SCNVector3(1.30, 0, 0)
                p.hipR = SCNVector3(0.05, 0, 0.10)
                p.kneeR = SCNVector3(0.05, 0, 0)
            }
            b.hipL = SCNVector3(0.05, 0, -0.10); b.kneeL = SCNVector3(0.05, 0, 0)
            b.hipR = SCNVector3(-1.50, 0, 0.10); b.kneeR = SCNVector3(1.30, 0, 0)

        case .hangingKnee:
            a.hipY = 0.92; b.hipY = 0.92
            configureBoth(&a, &b) { p in
                p.spine = SCNVector3(-0.05, 0, 0)
                p.setArms(shoulderX: -2.85, shoulderZ: 0.16, elbowX: -0.10)
                p.setLegs(hipX: -1.20, hipZ: 0.10, kneeX: 1.50)
            }
            b.setLegs(hipX: -1.55, hipZ: 0.10, kneeX: 1.20)

        case .sideBend:
            a.hipY = 0.90; b.hipY = 0.90
            configureBoth(&a, &b) { p in
                p.spine = SCNVector3(0, 0, 0.35)
                p.shoulderL = SCNVector3(-2.80, 0, -0.12)
                p.shoulderR = SCNVector3(0.10, 0, 0.10)
                p.elbowL = SCNVector3(-0.20, 0, 0)
                p.elbowR = SCNVector3(-0.25, 0, 0)
                p.setLegs(hipX: 0.02, hipZ: 0.08, kneeX: 0.08)
            }
            b.spine = SCNVector3(0, 0, 0.50)

        case .backExtension:
            a.hipY = 0.80; b.hipY = 0.80
            configureBoth(&a, &b) { p in
                p.spine = SCNVector3(0.55, 0, 0)
                p.chest = SCNVector3(0.10, 0, 0)
                p.setArms(shoulderX: -0.15, shoulderZ: 0.12, elbowX: -0.30)
                p.setLegs(hipX: -0.10, hipZ: 0.08, kneeX: 0.20)
            }
            b.spine = SCNVector3(0.35, 0, 0)

        case .pallof:
            a.hipY = 0.58; b.hipY = 0.58
            configureBoth(&a, &b) { p in
                p.spine = SCNVector3(0.05, 0, 0)
                p.setArms(shoulderX: -1.55, shoulderZ: 0.18, elbowX: -0.20)
                p.hipL = SCNVector3(-0.40, 0, -0.10)
                p.kneeL = SCNVector3(0.80, 0, 0)
                p.hipR = SCNVector3(0.10, 0, 0.10)
                p.kneeR = SCNVector3(0.20, 0, 0)
            }
            b.setArms(shoulderX: -1.60, shoulderZ: 0.18, elbowX: -0.15)

        case .chest:
            a.hipY = 0.90; b.hipY = 0.90
            configureBoth(&a, &b) { p in
                p.setArms(shoulderX: -1.20, shoulderZ: 0.18, elbowX: -0.65)
                p.setLegs(hipX: 0.02, hipZ: 0.08, kneeX: 0.08)
            }
            b.setArms(shoulderX: -1.30, shoulderZ: 0.18, elbowX: -0.80)

        case .back:
            a.hipY = 0.88; b.hipY = 0.88
            configureBoth(&a, &b) { p in
                p.spine = SCNVector3(0.62, 0, 0)
                p.chest = SCNVector3(-0.10, 0, 0)
                p.setArms(shoulderX: -0.55, shoulderZ: 0.14, elbowX: -0.55)
                p.setLegs(hipX: -0.12, hipZ: 0.08, kneeX: 0.30)
            }
            b.setArms(shoulderX: -0.58, shoulderZ: 0.14, elbowX: -0.85)

        case .legs:
            a.hipY = 0.82; b.hipY = 0.82
            configureBoth(&a, &b) { p in
                p.spine = SCNVector3(0.30, 0, 0)
                p.setArms(shoulderX: -0.20, shoulderZ: 0.12, elbowX: -0.35)
                p.setLegs(hipX: -1.05, hipZ: 0.10, kneeX: 1.55)
            }
            b.setLegs(hipX: -1.18, hipZ: 0.10, kneeX: 1.70)

        case .shoulders:
            a.hipY = 0.92; b.hipY = 0.92
            configureBoth(&a, &b) { p in
                p.setArms(shoulderX: -2.65, shoulderZ: 0.14, elbowX: -0.25)
                p.setLegs(hipX: 0.02, hipZ: 0.08, kneeX: 0.08)
            }
            b.setArms(shoulderX: -2.85, shoulderZ: 0.16, elbowX: -0.35)

        case .arms:
            a.hipY = 0.92; b.hipY = 0.92
            configureBoth(&a, &b) { p in
                p.setArms(shoulderX: -0.15, shoulderZ: 0.08, elbowX: -0.35)
                p.setLegs(hipX: 0.02, hipZ: 0.08, kneeX: 0.08)
            }
            b.setArms(shoulderX: -0.15, shoulderZ: 0.08, elbowX: -1.35)

        case .core:
            a.hipY = 0.66; b.hipY = 0.66
            configureBoth(&a, &b) { p in
                p.spine = SCNVector3(0.95, 0, 0)
                p.chest = SCNVector3(-0.15, 0, 0)
                p.setArms(shoulderX: -1.35, shoulderZ: 0.12, elbowX: -0.25)
                p.setLegs(hipX: -1.15, hipZ: 0.12, kneeX: 1.35)
            }
            b.spine = SCNVector3(1.25, 0, 0)

        case .standing:
            a.hipY = 0.90; b.hipY = 0.90
            configureBoth(&a, &b) { p in
                p.setArms(shoulderX: 0.08, shoulderZ: 0.10, elbowX: -0.16)
                p.setLegs(hipX: 0.02, hipZ: 0.06, kneeX: 0.02)
            }
        }
        return (a, b)
    }

    func pose(phase: Float) -> MovePoseSpec {
        let pair = poses()
        return MovePoseSpec.mix(pair.begin, pair.end, t: max(0, min(1, phase)))
    }
}

extension MoveItem {
    var poseKind: MovePoseKind { MovePoseKind(name: name, group: group) }
}

/// 给动作库/系统状态页一个可核对的数字：不是「应该都映射了」，而是真的逐条数。
enum Move3DCoverage {
    static var all: [MoveItem] { MoveRepository.all }
    static var total: Int { all.count }
    static var mapped: Int { all.filter { !$0.poseKind.isGenericFallback }.count }
    static var kinds: Int { Set(all.map(\.poseKind)).count }
    static var fallbackNames: [String] {
        all.filter { $0.poseKind.isGenericFallback }.map(\.name)
    }
    static var summary: String {
        "\(mapped) / \(total) 有专属姿态 · \(kinds) 类"
    }
}

/// 一帧人偶的关节角度。用结构体而不是一串 if，起始/发力两帧可以逐关节插值。
struct MovePoseSpec {
    var hipY: Float = 0.90
    var rootLift: Float = 0
    var rootPitch: Float = 0
    var spine = SCNVector3(0.02, 0, 0)
    var chest = SCNVector3(0, 0, 0)
    var head = SCNVector3(0, 0, 0)
    var shoulderL = SCNVector3(0.08, 0, -0.10)
    var shoulderR = SCNVector3(0.08, 0, 0.10)
    var elbowL = SCNVector3(-0.16, 0, 0)
    var elbowR = SCNVector3(-0.16, 0, 0)
    var hipL = SCNVector3(0, 0, -0.02)
    var hipR = SCNVector3(0, 0, 0.02)
    var kneeL = SCNVector3(0, 0, 0)
    var kneeR = SCNVector3(0, 0, 0)
    var ankleL = SCNVector3(0, 0, 0)
    var ankleR = SCNVector3(0, 0, 0)
    var shoulderLift: Float = 0
    var yaw: Float = 0.22

    mutating func setArms(shoulderX: Float, shoulderZ: Float, elbowX: Float) {
        shoulderL = SCNVector3(shoulderX, 0, -shoulderZ)
        shoulderR = SCNVector3(shoulderX, 0, shoulderZ)
        elbowL = SCNVector3(elbowX, 0, 0)
        elbowR = SCNVector3(elbowX, 0, 0)
    }

    mutating func setLegs(hipX: Float, hipZ: Float, kneeX: Float) {
        hipL = SCNVector3(hipX, 0, -hipZ)
        hipR = SCNVector3(hipX, 0, hipZ)
        kneeL = SCNVector3(kneeX, 0, 0)
        kneeR = SCNVector3(kneeX, 0, 0)
    }

    static func mix(_ a: MovePoseSpec, _ b: MovePoseSpec, t: Float) -> MovePoseSpec {
        var r = a
        r.hipY = a.hipY + (b.hipY - a.hipY) * t
        r.rootLift = a.rootLift + (b.rootLift - a.rootLift) * t
        r.rootPitch = a.rootPitch + (b.rootPitch - a.rootPitch) * t
        r.spine = lerp(a.spine, b.spine, t)
        r.chest = lerp(a.chest, b.chest, t)
        r.head = lerp(a.head, b.head, t)
        r.shoulderL = lerp(a.shoulderL, b.shoulderL, t)
        r.shoulderR = lerp(a.shoulderR, b.shoulderR, t)
        r.elbowL = lerp(a.elbowL, b.elbowL, t)
        r.elbowR = lerp(a.elbowR, b.elbowR, t)
        r.hipL = lerp(a.hipL, b.hipL, t)
        r.hipR = lerp(a.hipR, b.hipR, t)
        r.kneeL = lerp(a.kneeL, b.kneeL, t)
        r.kneeR = lerp(a.kneeR, b.kneeR, t)
        r.ankleL = lerp(a.ankleL, b.ankleL, t)
        r.ankleR = lerp(a.ankleR, b.ankleR, t)
        r.shoulderLift = a.shoulderLift + (b.shoulderLift - a.shoulderLift) * t
        r.yaw = a.yaw + (b.yaw - a.yaw) * t
        return r
    }

    private static func lerp(_ a: SCNVector3, _ b: SCNVector3, _ t: Float) -> SCNVector3 {
        SCNVector3(a.x + (b.x - a.x) * t,
                   a.y + (b.y - a.y) * t,
                   a.z + (b.z - a.z) * t)
    }
}
