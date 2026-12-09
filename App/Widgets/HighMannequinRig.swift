import UIKit
import SceneKit

/// 高模程序化人偶：不是低模球棍，而是分段人体 + 肌肉体块 + 手指/鞋/面部。
/// 仍然完全由代码生成，所以 200 个动作都能在同一套骨架上摆姿，不需要 200 套扫描模型。
enum MannequinQuality {
    case thumbnail
    case full
}

final class MannequinRig {
    let root = SCNNode()
    private var joints: [String: SCNNode] = [:]
    private var equipmentNode: SCNNode?
    private var fingerNodes: [String: [(proximal: SCNNode, distal: SCNNode)]] = [:]
    private var thumbNodes: [String: SCNNode] = [:]

    private let skin = UIColor(red: 0.86, green: 0.66, blue: 0.51, alpha: 1)
    private let skinShadow = UIColor(red: 0.74, green: 0.52, blue: 0.39, alpha: 1)
    /// 训练服主色直接用肌群色，保证 38pt 缩略图也能一眼分组。
    private var shirt: UIColor { Move3DPalette.suit(for: group) }
    private let shorts = UIColor(red: 0.12, green: 0.14, blue: 0.17, alpha: 1)
    private let shoe = UIColor(red: 0.075, green: 0.085, blue: 0.10, alpha: 1)
    private let metal = UIColor(red: 0.76, green: 0.79, blue: 0.84, alpha: 1)
    private let darkMetal = UIColor(red: 0.28, green: 0.31, blue: 0.36, alpha: 1)
    private let hair = UIColor(red: 0.08, green: 0.07, blue: 0.07, alpha: 1)
    private let eyeWhite = UIColor(red: 0.98, green: 0.97, blue: 0.95, alpha: 1)
    private let iris = UIColor(red: 0.16, green: 0.12, blue: 0.09, alpha: 1)

    private var accent: UIColor { Move3DPalette.suit(for: group) }
    private var accentLight: UIColor { Move3DPalette.accent(for: group) }
    private let name: String
    private let group: String
    private let equipment: String
    private let kind: MovePoseKind
    private let quality: MannequinQuality
    private var sphereSegments: Int { quality == .full ? 48 : 24 }
    private var profileSegments: Int { quality == .full ? 64 : 28 }

    init(name: String, group: String, equipment: String, seed: Int, quality: MannequinQuality = .full) {
        self.name = name
        self.group = group
        self.equipment = equipment
        self.kind = MovePoseKind(name: name, group: group)
        self.quality = quality
        build()
        apply(kind.pose(phase: 0.28))
        buildEquipment()
    }

    // MARK: - Materials / primitives

    private func material(_ color: UIColor, rough: CGFloat = 0.55, metalness: CGFloat = 0.0) -> SCNMaterial {
        let m = SCNMaterial()
        // 这个场景的光很强，PBR 很容易把肤色和训练服冲成白色；用 Blinn 保留饱和色。
        m.lightingModel = .blinn
        m.diffuse.contents = color
        m.specular.contents = metalness > 0.2
            ? UIColor(white: 0.55, alpha: 1)
            : UIColor(white: 0.16, alpha: 1)
        m.shininess = metalness > 0.2 ? 0.75 : 0.18
        m.isDoubleSided = false
        return m
    }

    private func ellipsoid(_ rx: CGFloat, _ ry: CGFloat, _ rz: CGFloat, _ color: UIColor,
                           rough: CGFloat = 0.55) -> SCNNode {
        let g = SCNSphere(radius: 1)
        g.segmentCount = sphereSegments
        g.firstMaterial = material(color, rough: rough)
        let n = SCNNode(geometry: g)
        n.scale = SCNVector3(Float(rx), Float(ry), Float(rz))
        return n
    }

    private func capsule(_ r: CGFloat, _ h: CGFloat, _ color: UIColor, rough: CGFloat = 0.55) -> SCNNode {
        let g = SCNCapsule(capRadius: r, height: h)
        g.firstMaterial = material(color, rough: rough)
        return SCNNode(geometry: g)
    }

    private func cylinder(_ r: CGFloat, _ h: CGFloat, _ color: UIColor, rough: CGFloat = 0.4) -> SCNNode {
        let g = SCNCylinder(radius: r, height: h)
        g.firstMaterial = material(color, rough: rough)
        return SCNNode(geometry: g)
    }

    private func box(_ w: CGFloat, _ h: CGFloat, _ l: CGFloat, _ r: CGFloat, _ color: UIColor) -> SCNNode {
        let g = SCNBox(width: w, height: h, length: l, chamferRadius: r)
        g.chamferSegmentCount = 8
        g.firstMaterial = material(color, rough: 0.58)
        return SCNNode(geometry: g)
    }

    /// 椭圆截面放样：躯干、大腿、小腿、上臂都用它，避免一截一截的胶囊接缝。
    private func profileMesh(_ rings: [(y: CGFloat, rx: CGFloat, rz: CGFloat)],
                             segments: Int? = nil,
                             color: UIColor,
                             rough: CGFloat = 0.55) -> SCNNode {
        guard rings.count > 1 else { return SCNNode() }
        let segmentCount = segments ?? profileSegments
        var verts: [SCNVector3] = []
        var norms: [SCNVector3] = []
        var indices: [Int32] = []

        for ring in rings {
            for i in 0..<segmentCount {
                let a = CGFloat(i) / CGFloat(segmentCount) * .pi * 2
                let x = ring.rx * cos(a)
                let z = ring.rz * sin(a)
                verts.append(SCNVector3(Float(x), Float(ring.y), Float(z)))
                var n = SCNVector3(Float(cos(a) / max(ring.rx, 0.001)),
                                   0,
                                   Float(sin(a) / max(ring.rz, 0.001)))
                let len = max(0.0001, sqrt(n.x * n.x + n.y * n.y + n.z * n.z))
                n = SCNVector3(n.x / len, 0, n.z / len)
                norms.append(n)
            }
        }

        // 放样环可能从下往上（躯干）或从上往下（四肢），两种绕序都要保证法线朝外。
        let ascending = (rings.last?.y ?? 0) > (rings.first?.y ?? 0)
        for r in 0..<(rings.count - 1) {
            for i in 0..<segmentCount {
                let a = Int32(r * segmentCount + i)
                let b = Int32(r * segmentCount + (i + 1) % segmentCount)
                let c = Int32((r + 1) * segmentCount + i)
                let d = Int32((r + 1) * segmentCount + (i + 1) % segmentCount)
                if ascending {
                    indices += [a, c, b, b, c, d]
                } else {
                    indices += [a, b, c, b, d, c]
                }
            }
        }

        let geo = SCNGeometry(sources: [SCNGeometrySource(vertices: verts),
                                         SCNGeometrySource(normals: norms)],
                              elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)])
        geo.firstMaterial = material(color, rough: rough)
        return SCNNode(geometry: geo)
    }

    private func addJoint(_ key: String, _ node: SCNNode, parent: SCNNode, at p: SCNVector3) {
        node.position = p
        parent.addChildNode(node)
        joints[key] = node
    }

    // MARK: - Body

    private func build() {
        root.position = SCNVector3(0, 0.02, 0)

        let hips = SCNNode()
        addJoint("hips", hips, parent: root, at: SCNVector3(0, 0.90, 0))

        // 骨盆 / 臀 / 腰带：高模的第一层体积
        let pelvis = ellipsoid(0.158, 0.118, 0.112, shorts)
        pelvis.position = SCNVector3(0, -0.005, 0)
        hips.addChildNode(pelvis)
        for x in [-1.0, 1.0] {
            let glute = ellipsoid(0.095, 0.095, 0.085, shorts)
            glute.position = SCNVector3(Float(0.072 * x), -0.035, -0.060)
            hips.addChildNode(glute)
        }
        let belt = SCNTorus(ringRadius: 0.145, pipeRadius: 0.016)
        belt.ringSegmentCount = 64
        belt.pipeSegmentCount = 16
        belt.firstMaterial = material(accent, rough: 0.45)
        let beltNode = SCNNode(geometry: belt)
        beltNode.position = SCNVector3(0, 0.068, 0)
        hips.addChildNode(beltNode)

        let spine = SCNNode()
        addJoint("spine", spine, parent: hips, at: SCNVector3(0, 0.09, 0))

        let torsoRings: [(y: CGFloat, rx: CGFloat, rz: CGFloat)] = [
            (0.00, 0.145, 0.104),
            (0.06, 0.154, 0.110),
            (0.12, 0.148, 0.105),
            (0.18, 0.142, 0.100),
            (0.24, 0.158, 0.108),
            (0.30, 0.184, 0.120),
            (0.35, 0.203, 0.127),
            (0.40, 0.190, 0.120),
            (0.44, 0.145, 0.098)
        ]
        spine.addChildNode(profileMesh(torsoRings, color: shirt, rough: 0.72))

        // 腹直肌：六块小体块，核心日高亮
        let abColor = group == "核心" ? accentLight : shirt
        for row in 0..<3 {
            for col in [-1.0, 1.0] {
                let ab = ellipsoid(0.031, 0.038, 0.014, abColor, rough: 0.62)
                ab.position = SCNVector3(Float(0.046 * col), Float(0.095 + Double(row) * 0.058), 0.100)
                spine.addChildNode(ab)
            }
        }
        // 腹外斜肌
        for x in [-1.0, 1.0] {
            let oblique = ellipsoid(0.030, 0.075, 0.024,
                                    group == "核心" ? accentLight : shirt,
                                    rough: 0.65)
            oblique.position = SCNVector3(Float(0.116 * x), 0.16, 0.060)
            oblique.eulerAngles.z = Float(0.20 * x)
            spine.addChildNode(oblique)
        }

        let chest = SCNNode()
        addJoint("chest", chest, parent: spine, at: SCNVector3(0, 0.30, 0))

        // 胸大肌 / 背阔肌 / 斜方肌：按训练部位上色
        let chestColor = group == "胸" ? accentLight : shirt
        for x in [-1.0, 1.0] {
            let pec = ellipsoid(0.112, 0.078, 0.036, chestColor, rough: 0.62)
            pec.position = SCNVector3(Float(0.076 * x), 0.072, 0.086)
            pec.eulerAngles.z = Float(-0.12 * x)
            chest.addChildNode(pec)

            let lat = ellipsoid(0.052, 0.125, 0.070,
                                group == "背" ? accentLight : shirt,
                                rough: 0.68)
            lat.position = SCNVector3(Float(0.160 * x), 0.015, -0.042)
            lat.eulerAngles.z = Float(0.16 * x)
            chest.addChildNode(lat)

            let trap = ellipsoid(0.110, 0.040, 0.070, group == "背" ? accentLight : shirt,
                                 rough: 0.7)
            trap.position = SCNVector3(Float(0.065 * x), 0.185, -0.035)
            chest.addChildNode(trap)
        }
        if group == "背" {
            let backPanel = ellipsoid(0.165, 0.155, 0.030, accentLight, rough: 0.6)
            backPanel.position = SCNVector3(0, 0.075, -0.105)
            chest.addChildNode(backPanel)
        }

        // 领口
        let collar = SCNTorus(ringRadius: 0.072, pipeRadius: 0.014)
        collar.ringSegmentCount = 48
        collar.pipeSegmentCount = 12
        collar.firstMaterial = material(accentLight, rough: 0.5)
        let collarNode = SCNNode(geometry: collar)
        collarNode.position = SCNVector3(0, 0.215, 0.005)
        chest.addChildNode(collarNode)

        let neck = capsule(0.054, 0.135, skin)
        neck.position = SCNVector3(0, 0.235, 0)
        chest.addChildNode(neck)

        let head = SCNNode()
        addJoint("head", head, parent: chest, at: SCNVector3(0, 0.37, 0))
        buildHead(head)

        for side in [-1.0, 1.0] {
            let s = CGFloat(side)
            let suffix = side > 0 ? "R" : "L"
            let shoulder = SCNNode()
            addJoint("shoulder\(suffix)", shoulder, parent: chest,
                     at: SCNVector3(Float(0.222 * s), 0.195, 0))
            buildShoulder(shoulder, side: s)
        }

        finishLegs(hips)
    }

    private func buildHead(_ head: SCNNode) {
        let skull = ellipsoid(0.108, 0.122, 0.105, skin, rough: 0.5)
        head.addChildNode(skull)

        let jaw = ellipsoid(0.086, 0.070, 0.080, skin, rough: 0.52)
        jaw.position = SCNVector3(0, -0.058, 0.018)
        head.addChildNode(jaw)

        let nose = ellipsoid(0.020, 0.026, 0.030, skinShadow, rough: 0.5)
        nose.position = SCNVector3(0, -0.012, 0.101)
        head.addChildNode(nose)

        for x in [-1.0, 1.0] {
            let ear = ellipsoid(0.017, 0.032, 0.014, skinShadow, rough: 0.55)
            ear.position = SCNVector3(Float(0.108 * x), 0.002, 0.0)
            head.addChildNode(ear)

            let eye = ellipsoid(0.019, 0.021, 0.012, eyeWhite, rough: 0.35)
            eye.position = SCNVector3(Float(0.043 * x), 0.020, 0.096)
            head.addChildNode(eye)

            let pupil = ellipsoid(0.0095, 0.0105, 0.006, iris, rough: 0.24)
            pupil.position = SCNVector3(Float(0.044 * x), 0.019, 0.107)
            head.addChildNode(pupil)

            let brow = box(0.048, 0.009, 0.012, 0.004, hair)
            brow.position = SCNVector3(Float(0.046 * x), 0.047, 0.099)
            brow.eulerAngles.z = Float(-0.10 * x)
            head.addChildNode(brow)
        }

        let mouth = capsule(0.0065, 0.040, UIColor(red: 0.48, green: 0.23, blue: 0.22, alpha: 1))
        mouth.eulerAngles.z = .pi / 2
        mouth.position = SCNVector3(0, -0.052, 0.095)
        head.addChildNode(mouth)

        // 头发：后脑 + 顶盖 + 鬓角，比一个球更像头发
        let hairBack = ellipsoid(0.111, 0.104, 0.105, hair, rough: 0.82)
        hairBack.position = SCNVector3(0, 0.034, -0.020)
        head.addChildNode(hairBack)
        let hairTop = ellipsoid(0.104, 0.070, 0.096, hair, rough: 0.82)
        hairTop.position = SCNVector3(0, 0.082, -0.006)
        head.addChildNode(hairTop)
        for x in [-1.0, 1.0] {
            let sideburn = ellipsoid(0.018, 0.055, 0.028, hair, rough: 0.82)
            sideburn.position = SCNVector3(Float(0.098 * x), 0.012, -0.005)
            head.addChildNode(sideburn)
        }
    }

    private func buildShoulder(_ shoulder: SCNNode, side: CGFloat) {
        let suffix = side > 0 ? "R" : "L"
        let capColor = group == "肩" ? accentLight : shirt

        let delt = ellipsoid(0.076, 0.080, 0.074, capColor, rough: 0.62)
        shoulder.addChildNode(delt)
        let frontDelt = ellipsoid(0.042, 0.058, 0.044, capColor, rough: 0.62)
        frontDelt.position = SCNVector3(Float(0.014 * side), -0.006, 0.045)
        shoulder.addChildNode(frontDelt)
        let rearDelt = ellipsoid(0.038, 0.052, 0.040, capColor, rough: 0.62)
        rearDelt.position = SCNVector3(Float(0.010 * side), -0.008, -0.043)
        shoulder.addChildNode(rearDelt)

        // 上臂：放样 + 肱二头肌/肱三头肌
        let upperRings: [(y: CGFloat, rx: CGFloat, rz: CGFloat)] = [
            (0.00, 0.058, 0.056),
            (-0.07, 0.056, 0.055),
            (-0.15, 0.050, 0.050),
            (-0.24, 0.045, 0.045),
            (-0.28, 0.042, 0.042)
        ]
        shoulder.addChildNode(profileMesh(upperRings, color: skin, rough: 0.56))
        let bicep = ellipsoid(0.044, 0.082, 0.040, skin, rough: 0.5)
        bicep.position = SCNVector3(Float(0.008 * side), -0.125, 0.022)
        shoulder.addChildNode(bicep)
        let tricep = ellipsoid(0.038, 0.075, 0.036, skinShadow, rough: 0.55)
        tricep.position = SCNVector3(Float(0.004 * side), -0.120, -0.024)
        shoulder.addChildNode(tricep)

        let elbow = SCNNode()
        addJoint("elbow\(suffix)", elbow, parent: shoulder, at: SCNVector3(0, -0.28, 0))
        elbow.addChildNode(ellipsoid(0.047, 0.050, 0.047, skin, rough: 0.52))

        let foreRings: [(y: CGFloat, rx: CGFloat, rz: CGFloat)] = [
            (0.00, 0.048, 0.046),
            (-0.05, 0.050, 0.048),
            (-0.13, 0.043, 0.041),
            (-0.21, 0.034, 0.033),
            (-0.26, 0.030, 0.029)
        ]
        elbow.addChildNode(profileMesh(foreRings, color: skin, rough: 0.55))
        let forearmMuscle = ellipsoid(0.042, 0.075, 0.038, skin, rough: 0.5)
        forearmMuscle.position = SCNVector3(0, -0.070, 0.010)
        elbow.addChildNode(forearmMuscle)

        if group == "手臂" {
            let sleeve = capsule(0.048, 0.090, accentLight, rough: 0.65)
            sleeve.position = SCNVector3(0, -0.145, 0)
            elbow.addChildNode(sleeve)
        }

        let hand = SCNNode()
        addJoint("hand\(suffix)", hand, parent: elbow, at: SCNVector3(0, -0.265, 0))
        buildHand(hand, side: side)
    }

    private func buildHand(_ hand: SCNNode, side: CGFloat) {
        let palm = box(0.062, 0.072, 0.032, 0.014, skin)
        palm.position = SCNVector3(0, -0.035, 0.004)
        hand.addChildNode(palm)

        // 四指 + 拇指：缩略图用 38pt 时看不见手指，只在全尺寸模型里生成。
        guard quality == .full else { return }
        let suffix = side > 0 ? "R" : "L"
        var fingers: [(proximal: SCNNode, distal: SCNNode)] = []
        for i in 0..<4 {
            let total = 0.050 - CGFloat(abs(i - 1)) * 0.004
            let proximalLength = total * 0.56
            let distalLength = total * 0.44
            let x = Float(-0.022 + CGFloat(i) * 0.0147)

            let proximal = capsule(0.0075, proximalLength, skin, rough: 0.5)
            proximal.pivot = SCNMatrix4MakeTranslation(0, Float(proximalLength / 2), 0)
            proximal.position = SCNVector3(x, -0.061, 0.008)
            proximal.eulerAngles.x = 0.08
            hand.addChildNode(proximal)

            // 两节指骨：握铃时近节先压向手柄，远节再向内包住，避免一整根手指直接穿进握把。
            let distal = capsule(0.0071, distalLength, skin, rough: 0.5)
            distal.pivot = SCNMatrix4MakeTranslation(0, Float(distalLength / 2), 0)
            distal.position = SCNVector3(0, Float(-proximalLength), 0)
            distal.eulerAngles.x = 0.12
            proximal.addChildNode(distal)

            fingers.append((proximal, distal))
        }
        fingerNodes[suffix] = fingers

        let thumb = capsule(0.009, 0.045, skin, rough: 0.5)
        thumb.pivot = SCNMatrix4MakeTranslation(0, 0.0225, 0)
        thumb.position = SCNVector3(Float(0.037 * side), -0.0225, 0.016)
        thumb.eulerAngles.z = Float(0.55 * side)
        hand.addChildNode(thumb)
        thumbNodes[suffix] = thumb
    }

    /// 手握器械时把张开的手指收成握拳，避免哑铃/杠铃像粘在手掌外面。
    private func setGrip(_ suffix: String, amount: CGFloat = 1) {
        guard let fingers = fingerNodes[suffix] else { return }
        let proximalCurl = Float(0.28 + 0.46 * amount)
        let distalCurl = Float(0.38 + 0.56 * amount)
        for finger in fingers {
            finger.proximal.eulerAngles.x = proximalCurl
            finger.distal.eulerAngles.x = distalCurl
            finger.proximal.position.z = Float(0.008 + 0.003 * amount)
        }
        guard let thumb = thumbNodes[suffix] else { return }
        let side: Float = suffix == "R" ? 1 : -1
        thumb.eulerAngles.z = (0.55 + 0.34 * Float(amount)) * side
        thumb.eulerAngles.x = 0.28 * Float(amount)
        thumb.position.x = 0.037 * side - 0.005 * Float(amount) * side
        thumb.position.z = Float(0.016 + 0.003 * amount)
    }

    private func buildLeg(_ hips: SCNNode, side: CGFloat) {
        let suffix = side > 0 ? "R" : "L"
        let hip = SCNNode()
        addJoint("hip\(suffix)", hip, parent: hips, at: SCNVector3(Float(0.104 * side), -0.052, 0))

        let thighRings: [(y: CGFloat, rx: CGFloat, rz: CGFloat)] = [
            (0.00, 0.092, 0.090),
            (-0.07, 0.096, 0.094),
            (-0.16, 0.086, 0.084),
            (-0.27, 0.074, 0.072),
            (-0.36, 0.064, 0.062),
            (-0.40, 0.058, 0.057)
        ]
        hip.addChildNode(profileMesh(thighRings, color: skin, rough: 0.56))

        let quad = ellipsoid(0.078, 0.145, 0.070, skin, rough: 0.5)
        quad.position = SCNVector3(0, -0.15, 0.018)
        hip.addChildNode(quad)
        let ham = ellipsoid(0.070, 0.135, 0.065, skinShadow, rough: 0.55)
        ham.position = SCNVector3(0, -0.17, -0.026)
        hip.addChildNode(ham)

        // 短裤裤腿：腿日高亮
        let shortRings: [(y: CGFloat, rx: CGFloat, rz: CGFloat)] = [
            (0.00, 0.100, 0.098),
            (-0.06, 0.103, 0.100),
            (-0.13, 0.097, 0.095),
            (-0.19, 0.090, 0.088)
        ]
        hip.addChildNode(profileMesh(shortRings,
                                     color: group == "腿" ? accent : shorts,
                                     rough: 0.7))

        let knee = SCNNode()
        addJoint("knee\(suffix)", knee, parent: hip, at: SCNVector3(0, -0.40, 0))
        knee.addChildNode(ellipsoid(0.058, 0.060, 0.057, skin, rough: 0.52))

        let shinRings: [(y: CGFloat, rx: CGFloat, rz: CGFloat)] = [
            (0.00, 0.055, 0.054),
            (-0.06, 0.058, 0.058),
            (-0.14, 0.050, 0.050),
            (-0.23, 0.040, 0.039),
            (-0.31, 0.032, 0.031),
            (-0.36, 0.028, 0.027)
        ]
        knee.addChildNode(profileMesh(shinRings, color: skin, rough: 0.56))
        let calf = ellipsoid(0.052, 0.095, 0.048, skin, rough: 0.5)
        calf.position = SCNVector3(0, -0.105, -0.023)
        knee.addChildNode(calf)

        if group == "腿" {
            let calfBand = capsule(0.052, 0.075, accentLight, rough: 0.65)
            calfBand.position = SCNVector3(0, -0.29, 0)
            knee.addChildNode(calfBand)
        }

        let ankle = SCNNode()
        addJoint("ankle\(suffix)", ankle, parent: knee, at: SCNVector3(0, -0.36, 0))
        ankle.addChildNode(ellipsoid(0.036, 0.035, 0.036, skinShadow, rough: 0.55))

        let sole = box(0.098, 0.030, 0.235, 0.012, shoe)
        sole.position = SCNVector3(0, -0.047, 0.038)
        ankle.addChildNode(sole)

        let upper = box(0.092, 0.070, 0.190, 0.031, shoe)
        upper.position = SCNVector3(0, -0.008, 0.022)
        ankle.addChildNode(upper)

        let toe = ellipsoid(0.047, 0.032, 0.050, shoe, rough: 0.48)
        toe.position = SCNVector3(0, -0.030, 0.105)
        ankle.addChildNode(toe)

        let soleStripe = box(0.100, 0.010, 0.170, 0.005, group == "腿" ? accent : accentLight)
        soleStripe.position = SCNVector3(0, -0.057, 0.030)
        ankle.addChildNode(soleStripe)

        // 鞋带：三条细横条，近看有细节
        for i in 0..<3 {
            let lace = box(0.052, 0.006, 0.010, 0.002, UIColor(white: 0.86, alpha: 1))
            lace.position = SCNVector3(0, 0.020, Float(0.010 + Double(i) * 0.032))
            ankle.addChildNode(lace)
        }
    }

    private func finishLegs(_ hips: SCNNode) {
        for side in [-1.0, 1.0] {
            buildLeg(hips, side: CGFloat(side))
        }
    }

    // MARK: - Pose

    private func apply(_ pose: MovePoseSpec) {
        root.position = SCNVector3(0, 0.02 + pose.rootLift, 0)
        root.eulerAngles = SCNVector3(pose.rootPitch, pose.yaw, pose.rootRoll)

        joints["hips"]?.position = SCNVector3(0, pose.hipY, 0)
        joints["spine"]?.eulerAngles = pose.spine
        joints["chest"]?.eulerAngles = pose.chest
        joints["head"]?.eulerAngles = pose.head

        joints["shoulderL"]?.position = SCNVector3(-0.222, 0.195 + pose.shoulderLift, 0)
        joints["shoulderR"]?.position = SCNVector3(0.222, 0.195 + pose.shoulderLift, 0)
        joints["shoulderL"]?.eulerAngles = pose.shoulderL
        joints["shoulderR"]?.eulerAngles = pose.shoulderR
        joints["elbowL"]?.eulerAngles = pose.elbowL
        joints["elbowR"]?.eulerAngles = pose.elbowR

        joints["hipL"]?.position = SCNVector3(-0.104, -0.052, 0)
        joints["hipR"]?.position = SCNVector3(0.104, -0.052, 0)
        joints["hipL"]?.eulerAngles = pose.hipL
        joints["hipR"]?.eulerAngles = pose.hipR
        joints["kneeL"]?.eulerAngles = pose.kneeL
        joints["kneeR"]?.eulerAngles = pose.kneeR
        joints["ankleL"]?.eulerAngles = pose.ankleL
        joints["ankleR"]?.eulerAngles = pose.ankleR
    }

    func setPhase(_ phase: CGFloat) {
        apply(kind.pose(phase: Float(max(0, min(1, phase)))))
    }

    // MARK: - Equipment

    private func buildEquipment() {
        let eq = equipment
        let benchAction = (name.contains("卧推") || name.contains("飞鸟") || name.contains("夹胸") || name.contains("上拉"))
            && group != "肩" && !name.contains("地板")
            && !name.contains("绳索夹胸") && !name.contains("器械夹胸")
            && !name.contains("弹力带夹胸") && !name.contains("站姿夹胸")
        if benchAction || name.contains("仰卧臂屈伸") || name.contains("龙旗") {
            let tilt: CGFloat
            if name.contains("上斜") { tilt = 0.42 }
            else if name.contains("下斜") { tilt = -0.30 }
            else { tilt = 0 }
            addBench(tilt: tilt)
        }
        if name.contains("双杠臂屈伸") {
            addDipBars()
        }
        if name.contains("凳上反屈伸") {
            addBench(tilt: 0)
        }
        if name.contains("引体") || name.contains("悬垂") {
            addPullupBar()
        }
        if name.contains("健腹轮") {
            addAbWheel()
        }
        if (name.contains("绳索") || name.contains("Pallof") || name.contains("下拉")
            || name.contains("夹胸") || name.contains("面拉")) && eq == "器械" {
            addCableColumn()
        }
        if name.contains("腿弯举") {
            addProneBench()
        }
        if name.contains("腿屈伸") || name.contains("髋外展") || name.contains("髋内收")
            || name.contains("坐姿") || (name.contains("夹胸") && name.contains("器械")) {
            addSeat()
        }
        if name.contains("臀推") || name.contains("臀桥") {
            addHipThrustBench()
        }
        if name.contains("腿举") {
            addLegPressMachine()
        }
        if name.contains("保加利亚") {
            addBulgarianBench()
        }

        if eq.contains("杠铃") {
            addBarbell()
        } else if eq.contains("哑铃") {
            addDumbbells()
        } else if eq.contains("壶铃") {
            addKettlebell()
        } else if eq.contains("弹力带") || eq.contains("绳索") {
            addBand()
        }
    }

    private func addBarbell() {
        guard let leftHand = joints["handL"] else { return }
        let bar = cylinder(0.016, 1.55, metal, rough: 0.22)
        let node = SCNNode(geometry: bar.geometry)
        node.geometry?.firstMaterial = material(metal, rough: 0.22, metalness: 0.65)
        node.eulerAngles.z = .pi / 2
        node.position = SCNVector3(0, -0.045, 0.018)
        leftHand.addChildNode(node)
        equipmentNode = node
        setGrip("L")
        setGrip("R")
        addPlate(to: node, x: -0.66)
        addPlate(to: node, x: 0.66)
    }

    private func addDumbbells() {
        // 单臂动作只让发力手握铃，另一只手保持支撑/扶凳，避免“双手各一只”穿帮。
        // 仰卧上拉、仰卧臂屈伸、颈后臂屈伸是双手共握一只，也只挂一只。
        let shared = name.contains("仰卧上拉") || name.contains("仰卧臂屈伸") || name.contains("颈后臂屈伸") || name.contains("过顶臂屈伸")
        let oneHand = shared || name.contains("单臂")
        let hands = oneHand ? ["L"] : ["L", "R"]
        // 站立/俯身类动作把持铃手臂稍微外展，让配重头从大腿和髋外侧过去。
        // 双手共握一只铃的动作不能动肩，否则两只手会分开；卧推则改为握外半段手柄。
        let needsClearance = !shared && (name.contains("弯举") || name.contains("划船") || name.contains("硬拉") || name.contains("深蹲") || name.contains("分腿蹲") || name.contains("弓步") || name.contains("耸肩") || name.contains("农夫") || name.contains("行走"))
        let bench = name.contains("卧推")
        for side in hands {
            guard let hand = joints["hand\(side)"] else { continue }
            let node = makeDumbbell()
            node.position = SCNVector3(bench ? (side == "L" ? 0.020 : -0.020) : 0, -0.058, 0.026)
            hand.addChildNode(node)
            if needsClearance, let shoulder = joints["shoulder\(side)"] {
                var e = shoulder.eulerAngles
                e.z += (side == "L" ? -0.09 : 0.09)
                shoulder.eulerAngles = e
            }
            equipmentNode = node
            setGrip(side)
            // 仰卧上拉 / 臂屈伸是双手共握同一只铃，另一只手也要握紧，不能摊开。
            if shared { setGrip("R") }
        }
    }

    /// 一只橡胶包胶六角哑铃：短镀铬手柄 + 中央橡胶握套 + 六角配重头 + 金属轮毂。
    /// 所有零件沿局部 x 轴排布，挂到手掌后随手腕一起转。
    private func makeDumbbell() -> SCNNode {
        let node = SCNNode()
        let rubber = UIColor(red: 0.095, green: 0.105, blue: 0.125, alpha: 1)
        let rubberFace = UIColor(red: 0.155, green: 0.165, blue: 0.190, alpha: 1)
        let steel = UIColor(red: 0.58, green: 0.60, blue: 0.64, alpha: 1)

        let handle = cylinder(0.018, 0.200, steel, rough: 0.26)
        handle.eulerAngles.z = .pi / 2
        node.addChildNode(handle)

        // 中间橡胶握套比金属杆粗，手掌能真正压进握把里。
        let grip = cylinder(0.0235, 0.120, rubber, rough: 0.80)
        grip.eulerAngles.z = .pi / 2
        node.addChildNode(grip)
        for x in stride(from: -0.042, through: 0.042, by: 0.014) {
            let ring = SCNTorus(ringRadius: 0.0248, pipeRadius: 0.0021)
            ring.ringSegmentCount = 28
            ring.pipeSegmentCount = 8
            ring.firstMaterial = material(steel, rough: 0.32, metalness: 0.55)
            let rn = SCNNode(geometry: ring)
            rn.eulerAngles.z = .pi / 2
            rn.position = SCNVector3(Float(x), 0, 0)
            node.addChildNode(rn)
        }

        for side in [-1.0, 1.0] {
            // 手柄末端卡箍，压住橡胶握套。
            let collar = cylinder(0.029, 0.014, steel, rough: 0.24)
            collar.eulerAngles.z = .pi / 2
            collar.position = SCNVector3(Float(side * 0.094), 0, 0)
            node.addChildNode(collar)

            // 六角包胶配重头。配重头与手之间留出一段裸露手柄，避免侧视角下压进手腕。
            let head = hexPlate(radius: 0.062, thickness: 0.040, color: rubber)
            head.position = SCNVector3(Float(side * 0.130), 0, 0)
            node.addChildNode(head)

            // 外侧面做一层深一号的内凹面，侧面看有橡胶模具的层次。
            let face = hexPlate(radius: 0.048, thickness: 0.006, color: rubberFace)
            face.position = SCNVector3(Float(side * 0.152), 0, 0)
            node.addChildNode(face)

            // 最外侧金属轮毂与内六角孔。
            let hub = cylinder(0.0150, 0.012, steel, rough: 0.22)
            hub.eulerAngles.z = .pi / 2
            hub.position = SCNVector3(Float(side * 0.158), 0, 0)
            node.addChildNode(hub)

            let socket = cylinder(0.0085, 0.003, UIColor(red: 0.17, green: 0.18, blue: 0.20, alpha: 1), rough: 0.5)
            socket.eulerAngles.z = .pi / 2
            socket.position = SCNVector3(Float(side * 0.165), 0, 0)
            node.addChildNode(socket)
        }
        return node
    }

    private func hexPlate(radius: CGFloat, thickness: CGFloat, color: UIColor) -> SCNNode {
        let g = SCNCylinder(radius: radius, height: thickness)
        g.radialSegmentCount = 6
        g.firstMaterial = material(color, rough: 0.78)
        let node = SCNNode(geometry: g)
        node.eulerAngles.z = .pi / 2
        return node
    }

    private func addKettlebell() {
        guard let hand = joints["handR"] else { return }
        let bell = ellipsoid(0.105, 0.100, 0.100, accent, rough: 0.4)
        bell.position = SCNVector3(0, -0.135, 0.015)
        hand.addChildNode(bell)
        let handle = SCNTorus(ringRadius: 0.052, pipeRadius: 0.015)
        handle.ringSegmentCount = 40
        handle.pipeSegmentCount = 12
        handle.firstMaterial = material(darkMetal, rough: 0.3, metalness: 0.6)
        let h = SCNNode(geometry: handle)
        h.position = SCNVector3(0, -0.045, 0.010)
        h.eulerAngles.x = .pi / 2
        hand.addChildNode(h)
        equipmentNode = bell
        setGrip("R")
    }

    private func addBand() {
        let band = cylinder(0.009, 1.05, accentLight, rough: 0.7)
        let node = SCNNode(geometry: band.geometry)
        node.geometry?.firstMaterial = material(accentLight, rough: 0.72)
        node.position = SCNVector3(0, 1.02, 0.38)
        node.eulerAngles.z = .pi / 2
        root.addChildNode(node)
        equipmentNode = node
    }

    private func addBench(tilt: CGFloat = 0) {
        let padNode = SCNNode()
        let pad = box(0.56, 0.095, 1.22, 0.045, UIColor(red: 0.14, green: 0.16, blue: 0.20, alpha: 1))
        padNode.addChildNode(pad)
        padNode.position = SCNVector3(0, tilt == 0 ? 0.43 : 0.47, 0.32)
        padNode.eulerAngles.x = Float(tilt)
        root.addChildNode(padNode)
        for z in [0.02, 0.62] {
            for x in [-0.22, 0.22] {
                let leg = cylinder(0.024, 0.40, darkMetal, rough: 0.35)
                let node = SCNNode(geometry: leg.geometry)
                node.geometry?.firstMaterial = material(darkMetal, rough: 0.35, metalness: 0.35)
                node.position = SCNVector3(Float(x), 0.21, Float(z))
                root.addChildNode(node)
            }
        }
    }

    /// 坐姿器械的共用座椅：坐垫 + 靠背，避免坐姿动作悬空。
    private func addSeat() {
        let seat = box(0.50, 0.085, 0.44, 0.035, UIColor(red: 0.14, green: 0.16, blue: 0.20, alpha: 1))
        seat.position = SCNVector3(0, 0.50, -0.04)
        root.addChildNode(seat)
        let back = box(0.50, 0.56, 0.085, 0.035, UIColor(red: 0.14, green: 0.16, blue: 0.20, alpha: 1))
        back.position = SCNVector3(0, 0.76, -0.27)
        back.eulerAngles.x = -0.12
        root.addChildNode(back)
        for x in [-0.20, 0.20] {
            let leg = cylinder(0.022, 0.48, darkMetal, rough: 0.35)
            let node = SCNNode(geometry: leg.geometry)
            node.position = SCNVector3(Float(x), 0.24, -0.02)
            root.addChildNode(node)
        }
    }

    private func addProneBench() {
        let pad = box(0.48, 0.075, 1.20, 0.035, UIColor(red: 0.14, green: 0.16, blue: 0.20, alpha: 1))
        pad.position = SCNVector3(0, 0.40, 0.18)
        root.addChildNode(pad)
        for z in [-0.12, 0.50] {
            for x in [-0.20, 0.20] {
                let leg = cylinder(0.022, 0.38, darkMetal, rough: 0.35)
                let node = SCNNode(geometry: leg.geometry)
                node.position = SCNVector3(Float(x), 0.19, Float(z))
                root.addChildNode(node)
            }
        }
    }

    private func addHipThrustBench() {
        let pad = box(0.52, 0.10, 0.34, 0.035, UIColor(red: 0.14, green: 0.16, blue: 0.20, alpha: 1))
        pad.position = SCNVector3(0, 0.45, -0.40)
        root.addChildNode(pad)
        for x in [-0.20, 0.20] {
            let leg = cylinder(0.022, 0.43, darkMetal, rough: 0.35)
            let node = SCNNode(geometry: leg.geometry)
            node.position = SCNVector3(Float(x), 0.215, -0.40)
            root.addChildNode(node)
        }
    }

    private func addLegPressMachine() {
        let seat = box(0.48, 0.09, 0.42, 0.03, UIColor(red: 0.14, green: 0.16, blue: 0.20, alpha: 1))
        seat.position = SCNVector3(0, 0.42, -0.14)
        root.addChildNode(seat)
        let back = box(0.50, 0.62, 0.09, 0.03, UIColor(red: 0.14, green: 0.16, blue: 0.20, alpha: 1))
        back.position = SCNVector3(0, 0.66, -0.42)
        back.eulerAngles.x = -0.55
        root.addChildNode(back)
        let sled = box(0.68, 0.55, 0.06, 0.03, darkMetal)
        sled.position = SCNVector3(0, 0.76, 0.78)
        sled.eulerAngles.x = -0.45
        root.addChildNode(sled)
        for x in [-0.32, 0.32] {
            let rail = cylinder(0.018, 1.10, metal, rough: 0.30)
            let node = SCNNode(geometry: rail.geometry)
            node.position = SCNVector3(Float(x), 0.55, 0.34)
            node.eulerAngles.x = 0.55
            root.addChildNode(node)
        }
    }

    private func addBulgarianBench() {
        let pad = box(0.46, 0.075, 0.40, 0.03, UIColor(red: 0.14, green: 0.16, blue: 0.20, alpha: 1))
        pad.position = SCNVector3(0, 0.34, -0.52)
        root.addChildNode(pad)
        for z in [-0.68, -0.36] {
            for x in [-0.18, 0.18] {
                let leg = cylinder(0.020, 0.32, darkMetal, rough: 0.35)
                let node = SCNNode(geometry: leg.geometry)
                node.position = SCNVector3(Float(x), 0.16, Float(z))
                root.addChildNode(node)
            }
        }
    }

    private func addPullupBar() {
        let bar = cylinder(0.016, 1.40, metal, rough: 0.25)
        let node = SCNNode(geometry: bar.geometry)
        node.geometry?.firstMaterial = material(metal, rough: 0.25, metalness: 0.65)
        node.eulerAngles.z = .pi / 2
        node.position = SCNVector3(0, 2.12, 0.02)
        root.addChildNode(node)
        for x in [-0.68, 0.68] {
            let post = cylinder(0.024, 2.10, darkMetal, rough: 0.4)
            let p = SCNNode(geometry: post.geometry)
            p.geometry?.firstMaterial = material(darkMetal, rough: 0.4, metalness: 0.35)
            p.position = SCNVector3(Float(x), 1.05, 0.02)
            root.addChildNode(p)
        }
    }

    private func addDipBars() {
        for x in [-1.0, 1.0] {
            let bar = cylinder(0.018, 0.95, metal, rough: 0.3)
            let node = SCNNode(geometry: bar.geometry)
            node.geometry?.firstMaterial = material(metal, rough: 0.3, metalness: 0.6)
            node.eulerAngles.x = .pi / 2
            node.position = SCNVector3(Float(0.22 * x), 0.72, 0.10)
            root.addChildNode(node)
            let post = cylinder(0.022, 0.70, darkMetal, rough: 0.4)
            let p = SCNNode(geometry: post.geometry)
            p.position = SCNVector3(Float(0.22 * x), 0.35, -0.28)
            root.addChildNode(p)
        }
    }

    private func addAbWheel() {
        let wheel = SCNTorus(ringRadius: 0.100, pipeRadius: 0.025)
        wheel.ringSegmentCount = 48
        wheel.pipeSegmentCount = 16
        wheel.firstMaterial = material(UIColor(red: 0.12, green: 0.14, blue: 0.17, alpha: 1), rough: 0.45)
        let node = SCNNode(geometry: wheel)
        node.position = SCNVector3(0, 0.72, 0.42)
        node.eulerAngles.x = .pi / 2
        root.addChildNode(node)
    }

    private func addCableColumn() {
        let post = box(0.10, 2.25, 0.10, 0.025, darkMetal)
        post.position = SCNVector3(0.96, 1.12, 0.0)
        root.addChildNode(post)
        let pulley = cylinder(0.055, 0.055, metal, rough: 0.3)
        let p = SCNNode(geometry: pulley.geometry)
        p.position = SCNVector3(0.96, 1.95, 0.0)
        p.eulerAngles.x = .pi / 2
        root.addChildNode(p)
    }

    private func addPlate(to bar: SCNNode, x: CGFloat) {
        for (i, r) in [0.145, 0.110].enumerated() {
            let plate = cylinder(r, 0.032, darkMetal, rough: 0.34)
            let node = SCNNode(geometry: plate.geometry)
            node.geometry?.firstMaterial = material(darkMetal, rough: 0.34, metalness: 0.35)
            node.position = SCNVector3(Float(x + CGFloat(i) * 0.038), 0, 0)
            bar.addChildNode(node)
        }
    }

    // MARK: - Animation

    func animate() {
        root.runAction(.repeatForever(.rotateBy(x: 0, y: 0.28, z: 0, duration: 9)))
        let bob = SCNAction.sequence([
            .moveBy(x: 0, y: 0.018, z: 0, duration: 1.3),
            .moveBy(x: 0, y: -0.018, z: 0, duration: 1.3)
        ])
        root.runAction(.repeatForever(bob))
        if let chest = joints["chest"] {
            let breathe = SCNAction.sequence([
                .scale(to: 1.018, duration: 1.4),
                .scale(to: 1.0, duration: 1.4)
            ])
            chest.runAction(.repeatForever(breathe))
        }
    }
}
