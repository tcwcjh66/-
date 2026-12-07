import SwiftUI
import SceneKit

/// 程序化 3D 动作预览：一套可旋转的低模人体 + 按肌群/器械生成的姿态。
/// 不是原版 195 套扫描模型，但每个动作都有独立的角度、节奏和器械组合。
struct Move3DSheet: View {
    let move: MoveItem
    let media: MoveMedia?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            LinearGradient(colors: [
                Color(red: 0.04, green: 0.05, blue: 0.09),
                Color(red: 0.09, green: 0.08, blue: 0.15),
                Color(red: 0.04, green: 0.12, blue: 0.13)
            ], startPoint: .topLeading, endPoint: .bottomTrailing)
            .ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    header

                    Move3DView(move: move)
                        .frame(height: 390)
                        .background {
                            RoundedRectangle(cornerRadius: 26, style: .continuous)
                                .fill(
                                    RadialGradient(colors: [
                                        Color(red: 0.46, green: 0.92, blue: 0.76).opacity(0.12),
                                        Color.clear
                                    ], center: .center, startRadius: 10, endRadius: 220)
                                )
                        }
                        .overlay(alignment: .bottomLeading) {
                            HStack(spacing: 6) {
                                Circle().fill(Color(red: 0.46, green: 0.92, blue: 0.76)).frame(width: 5, height: 5)
                                Text("LIVE 3D · 拖拽旋转")
                                    .font(.tw(9.5, .semibold))
                                    .tracking(1)
                                    .foregroundStyle(TWColor.glass(0.45))
                            }
                            .padding(14)
                        }

                    HStack(spacing: 8) {
                        GlassPill(text: move.group, tint: TWColor.purple)
                        GlassPill(text: move.equipment, tint: TWColor.blue)
                        GlassPill(text: move.level, tint: TWColor.amber)
                    }

                    if let media {
                        VStack(alignment: .leading, spacing: 9) {
                            Text("靶向肌群")
                                .font(.tw(14, .bold))
                                .foregroundStyle(.white)
                            HStack(spacing: 6) {
                                ForEach(media.primary, id: \.self) { m in
                                    Text(m)
                                        .font(.tw(10.5, .semibold))
                                        .foregroundStyle(Color(red: 0.46, green: 0.92, blue: 0.76))
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 5)
                                        .background { Capsule().fill(Color(red: 0.46, green: 0.92, blue: 0.76).opacity(0.12)) }
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("动作提示")
                            .font(.tw(13, .bold))
                            .foregroundStyle(.white)
                        Text(move.cue)
                            .font(.tw(12.5, .regular))
                            .foregroundStyle(TWColor.glass(0.55))
                            .lineSpacing(3)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .background { RoundedRectangle(cornerRadius: 16, style: .continuous).fill(TWColor.glass(0.05)) }

                    Text("程序化 3D 预览：按肌群与器械生成姿态，不是原版扫描模型。")
                        .font(.tw(10))
                        .foregroundStyle(TWColor.glass(0.28))
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 26)
            }
        }
    }

    private var header: some View {
        HStack {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.tw(15, .bold))
                    .foregroundStyle(TWColor.glass(0.8))
                    .frame(width: 38, height: 38)
                    .background { Circle().fill(TWColor.glass(0.1)) }
            }
            .buttonStyle(.twQuiet)

            Spacer()

            VStack(spacing: 1) {
                Text(move.name)
                    .font(.tw(15, .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text("3D 动作预览")
                    .font(.tw(9.5))
                    .foregroundStyle(TWColor.glass(0.4))
            }

            Spacer()

            Color.clear.frame(width: 38, height: 38)
        }
        .padding(.top, 8)
    }
}

// MARK: - SceneKit

struct Move3DView: UIViewRepresentable {
    let move: MoveItem

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.backgroundColor = .clear
        view.scene = buildScene()
        view.allowsCameraControl = true
        view.autoenablesDefaultLighting = false
        view.antialiasingMode = .multisampling4X
        view.preferredFramesPerSecond = 60
        view.rendersContinuously = true
        view.isPlaying = true
        return view
    }

    func updateUIView(_ uiView: SCNView, context: Context) {}

    private func buildScene() -> SCNScene {
        let scene = SCNScene()
        scene.background.contents = UIColor.clear

        let camera = SCNNode()
        camera.camera = SCNCamera()
        camera.camera?.fieldOfView = 42
        camera.camera?.zNear = 0.1
        camera.camera?.zFar = 100
        camera.position = SCNVector3(0, 1.45, 4.6)
        camera.look(at: SCNVector3(0, 1.05, 0), up: SCNVector3(0, 1, 0), localFront: SCNVector3(0, 0, -1))
        scene.rootNode.addChildNode(camera)

        let key = SCNNode()
        key.light = SCNLight()
        key.light?.type = .directional
        key.light?.intensity = 950
        key.light?.color = UIColor(white: 1.0, alpha: 1)
        key.eulerAngles = SCNVector3(-0.7, 0.5, 0)
        scene.rootNode.addChildNode(key)

        let rim = SCNNode()
        rim.light = SCNLight()
        rim.light?.type = .omni
        rim.light?.intensity = 700
        rim.light?.color = UIColor(red: 0.45, green: 0.95, blue: 0.80, alpha: 1)
        rim.position = SCNVector3(-2.2, 1.8, 1.5)
        scene.rootNode.addChildNode(rim)

        let fill = SCNNode()
        fill.light = SCNLight()
        fill.light?.type = .omni
        fill.light?.intensity = 420
        fill.light?.color = UIColor(red: 0.55, green: 0.50, blue: 1.0, alpha: 1)
        fill.position = SCNVector3(2.0, 1.2, 2.0)
        scene.rootNode.addChildNode(fill)

        let floor = SCNCylinder(radius: 1.55, height: 0.02)
        floor.firstMaterial?.diffuse.contents = UIColor(white: 0.12, alpha: 1)
        floor.firstMaterial?.roughness.contents = 0.85
        let floorNode = SCNNode(geometry: floor)
        floorNode.position = SCNVector3(0, 0, 0)
        scene.rootNode.addChildNode(floorNode)

        let rig = MannequinRig(name: move.name, group: move.group, equipment: move.equipment, seed: stableSeed(move.name))
        scene.rootNode.addChildNode(rig.root)
        rig.animate()
        return scene
    }

    private func stableSeed(_ text: String) -> Int {
        text.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0x7fffffff }
    }
}

private final class MannequinRig {
    let root = SCNNode()
    private var joints: [String: SCNNode] = [:]
    private var equipmentNode: SCNNode?

    private let skin = UIColor(red: 0.82, green: 0.72, blue: 0.66, alpha: 1)
    private let suit = UIColor(red: 0.18, green: 0.22, blue: 0.28, alpha: 1)
    private let accent = UIColor(red: 0.34, green: 0.86, blue: 0.72, alpha: 1)
    private let metal = UIColor(red: 0.52, green: 0.56, blue: 0.62, alpha: 1)
    private let name: String
    private let group: String
    private let equipment: String
    private let seed: Int
    private var phase: CGFloat = 0

    init(name: String, group: String, equipment: String, seed: Int) {
        self.name = name
        self.group = group
        self.equipment = equipment
        self.seed = seed
        build()
        applyBasePose()
        buildEquipment()
    }

    private func material(_ color: UIColor, rough: CGFloat = 0.42) -> SCNMaterial {
        let m = SCNMaterial()
        m.diffuse.contents = color
        m.roughness.contents = rough
        m.metalness.contents = 0.05
        return m
    }

    private func sphere(_ r: CGFloat, _ color: UIColor) -> SCNNode {
        let g = SCNSphere(radius: r)
        g.segmentCount = 24
        g.firstMaterial = material(color)
        return SCNNode(geometry: g)
    }

    private func capsule(_ r: CGFloat, _ h: CGFloat, _ color: UIColor) -> SCNNode {
        let g = SCNCapsule(capRadius: r, height: h)
        g.firstMaterial = material(color)
        return SCNNode(geometry: g)
    }

    private func addJoint(_ name: String, _ node: SCNNode, parent: SCNNode, at p: SCNVector3) {
        node.position = p
        parent.addChildNode(node)
        joints[name] = node
    }

    private func build() {
        root.position = SCNVector3(0, 0.04, 0)

        let hips = SCNNode()
        addJoint("hips", hips, parent: root, at: SCNVector3(0, 0.96, 0))
        let pelvis = sphere(0.16, suit)
        pelvis.scale = SCNVector3(1.35, 0.72, 0.9)
        hips.addChildNode(pelvis)

        let spine = SCNNode()
        addJoint("spine", spine, parent: hips, at: SCNVector3(0, 0.10, 0))
        let belly = capsule(0.145, 0.30, suit)
        belly.position = SCNVector3(0, 0.15, 0)
        spine.addChildNode(belly)

        let chest = SCNNode()
        addJoint("chest", chest, parent: spine, at: SCNVector3(0, 0.30, 0))
        let torso = capsule(0.19, 0.38, suit)
        torso.position = SCNVector3(0, 0.10, 0)
        torso.scale = SCNVector3(1.12, 1.0, 0.74)
        chest.addChildNode(torso)

        let neck = sphere(0.065, skin)
        neck.position = SCNVector3(0, 0.29, 0)
        chest.addChildNode(neck)

        let head = SCNNode()
        addJoint("head", head, parent: chest, at: SCNVector3(0, 0.37, 0))
        let skull = sphere(0.125, skin)
        skull.scale = SCNVector3(0.94, 1.06, 0.92)
        head.addChildNode(skull)
        let hair = sphere(0.126, UIColor(red: 0.10, green: 0.10, blue: 0.13, alpha: 1))
        hair.position = SCNVector3(0, 0.025, -0.012)
        hair.scale = SCNVector3(0.96, 0.78, 0.94)
        head.addChildNode(hair)

        // 一双简单的眼睛，让低模人偶更像角色而不是解剖模型
        let eyeWhite = UIColor(white: 0.98, alpha: 1)
        let eyeDark = UIColor(white: 0.08, alpha: 1)
        for side in [-1.0, 1.0] {
            let s = CGFloat(side)
            let eye = sphere(0.024, eyeWhite)
            eye.position = SCNVector3(Float(0.046 * s), 0.020, 0.103)
            eye.scale = SCNVector3(1.0, 1.12, 0.62)
            head.addChildNode(eye)
            let pupil = sphere(0.012, eyeDark)
            pupil.position = SCNVector3(Float(0.048 * s), 0.018, 0.121)
            head.addChildNode(pupil)
        }
        let mouth = SCNCapsule(capRadius: 0.008, height: 0.045)
        mouth.firstMaterial = material(UIColor(red: 0.55, green: 0.28, blue: 0.26, alpha: 1))
        let mouthNode = SCNNode(geometry: mouth)
        mouthNode.eulerAngles.z = .pi / 2
        mouthNode.position = SCNVector3(0, -0.044, 0.112)
        head.addChildNode(mouthNode)

        for side in [-1.0, 1.0] {
            let s = CGFloat(side)
            let shoulder = SCNNode()
            addJoint("shoulder\(side > 0 ? "R" : "L")", shoulder, parent: chest, at: SCNVector3(Float(0.225 * s), 0.20, 0))
            let delt = sphere(0.075, suit)
            shoulder.addChildNode(delt)

            let upper = capsule(0.055, 0.28, skin)
            upper.position = SCNVector3(0, -0.14, 0)
            shoulder.addChildNode(upper)

            let elbow = SCNNode()
            addJoint("elbow\(side > 0 ? "R" : "L")", elbow, parent: shoulder, at: SCNVector3(0, -0.28, 0))
            let joint = sphere(0.052, skin)
            elbow.addChildNode(joint)

            let fore = capsule(0.047, 0.25, skin)
            fore.position = SCNVector3(0, -0.125, 0)
            elbow.addChildNode(fore)

            let hand = sphere(0.058, skin)
            hand.position = SCNVector3(0, -0.26, 0)
            hand.scale = SCNVector3(0.9, 1.15, 0.8)
            elbow.addChildNode(hand)

            let hip = SCNNode()
            addJoint("hip\(side > 0 ? "R" : "L")", hip, parent: hips, at: SCNVector3(Float(0.105 * s), -0.04, 0))
            let thigh = capsule(0.078, 0.38, suit)
            thigh.position = SCNVector3(0, -0.19, 0)
            hip.addChildNode(thigh)

            let knee = SCNNode()
            addJoint("knee\(side > 0 ? "R" : "L")", knee, parent: hip, at: SCNVector3(0, -0.38, 0))
            knee.addChildNode(sphere(0.064, suit))

            let shin = capsule(0.06, 0.36, skin)
            shin.position = SCNVector3(0, -0.18, 0)
            knee.addChildNode(shin)

            let foot = SCNNode(geometry: SCNBox(width: 0.105, height: 0.07, length: 0.24, chamferRadius: 0.035))
            foot.geometry?.firstMaterial = material(UIColor(white: 0.14, alpha: 1))
            foot.position = SCNVector3(0, -0.385, 0.055)
            knee.addChildNode(foot)
        }
    }

    private func applyBasePose() {
        // 自然站姿
        joints["shoulderL"]?.eulerAngles = SCNVector3(0.08, 0, -0.10)
        joints["shoulderR"]?.eulerAngles = SCNVector3(0.08, 0, 0.10)
        joints["elbowL"]?.eulerAngles = SCNVector3(-0.16, 0, 0)
        joints["elbowR"]?.eulerAngles = SCNVector3(-0.16, 0, 0)

        let n = name
        let isBench = n.contains("卧推") || n.contains("飞鸟") || n.contains("夹胸") || n.contains("臂屈伸") && n.contains("双杠")
        let isPushup = n.contains("俯卧撑")
        let isRow = n.contains("划船") || n.contains("面拉") || n.contains("下压") && n.contains("直臂")
        let isPull = n.contains("引体") || n.contains("下拉")
        let isLunge = n.contains("箭步") || n.contains("分腿") || n.contains("保加利亚") || n.contains("单腿")
        let isCalf = n.contains("提踵") || n.contains("小腿")
        let isHipThrust = n.contains("臀推") || n.contains("臀桥")
        let isPlank = n.contains("平板") || n.contains("支撑") || n.contains("龙旗")
        let isCrunch = n.contains("卷腹") || n.contains("举腿") || n.contains("两头起")
        let isLateral = n.contains("侧平举") || n.contains("飞鸟") && n.contains("肩")
        let isFrontRaise = n.contains("前平举")
        let isShrug = n.contains("耸肩")
        let isCurl = n.contains("弯举") || n.contains("锤式")
        let isExtension = n.contains("臂屈伸") || n.contains("下压") && !n.contains("直臂")

        if isBench {
            joints["hips"]?.position.y = 0.56
            joints["spine"]?.eulerAngles = SCNVector3(-1.42, 0, 0)
            joints["chest"]?.eulerAngles = SCNVector3(-0.12, 0, 0)
            for side in ["L", "R"] {
                joints["shoulder\(side)"]?.eulerAngles = SCNVector3(-1.35, 0, side == "L" ? -0.16 : 0.16)
                joints["elbow\(side)"]?.eulerAngles = SCNVector3(-0.28, 0, 0)
                joints["hip\(side)"]?.eulerAngles = SCNVector3(-1.25, 0, side == "L" ? -0.12 : 0.12)
                joints["knee\(side)"]?.eulerAngles = SCNVector3(1.45, 0, 0)
            }
        } else if isPushup {
            joints["hips"]?.position.y = 0.56
            joints["spine"]?.eulerAngles = SCNVector3(1.34, 0, 0)
            joints["chest"]?.eulerAngles = SCNVector3(0.10, 0, 0)
            for side in ["L", "R"] {
                joints["shoulder\(side)"]?.eulerAngles = SCNVector3(-1.30, 0, side == "L" ? -0.20 : 0.20)
                joints["elbow\(side)"]?.eulerAngles = SCNVector3(-0.12, 0, 0)
                joints["hip\(side)"]?.eulerAngles = SCNVector3(0.05, 0, side == "L" ? -0.08 : 0.08)
                joints["knee\(side)"]?.eulerAngles = SCNVector3(0.05, 0, 0)
            }
        } else if isPlank {
            joints["hips"]?.position.y = 0.54
            joints["spine"]?.eulerAngles = SCNVector3(1.42, 0, 0)
            joints["chest"]?.eulerAngles = SCNVector3(0.08, 0, 0)
            for side in ["L", "R"] {
                joints["shoulder\(side)"]?.eulerAngles = SCNVector3(-1.42, 0, side == "L" ? -0.16 : 0.16)
                joints["elbow\(side)"]?.eulerAngles = SCNVector3(-0.18, 0, 0)
                joints["hip\(side)"]?.eulerAngles = SCNVector3(0.03, 0, side == "L" ? -0.08 : 0.08)
                joints["knee\(side)"]?.eulerAngles = SCNVector3(0.04, 0, 0)
            }
        } else if isCrunch {
            joints["hips"]?.position.y = 0.62
            joints["spine"]?.eulerAngles = SCNVector3(0.72, 0, 0)
            joints["chest"]?.eulerAngles = SCNVector3(-0.18, 0, 0)
            for side in ["L", "R"] {
                joints["hip\(side)"]?.eulerAngles = SCNVector3(-1.35, 0, side == "L" ? -0.10 : 0.10)
                joints["knee\(side)"]?.eulerAngles = SCNVector3(1.40, 0, 0)
                joints["shoulder\(side)"]?.eulerAngles = SCNVector3(-1.05, 0, side == "L" ? -0.12 : 0.12)
                joints["elbow\(side)"]?.eulerAngles = SCNVector3(-0.35, 0, 0)
            }
        } else if isHipThrust {
            joints["hips"]?.position.y = 0.58
            joints["spine"]?.eulerAngles = SCNVector3(-0.32, 0, 0)
            for side in ["L", "R"] {
                joints["hip\(side)"]?.eulerAngles = SCNVector3(-1.45, 0, side == "L" ? -0.12 : 0.12)
                joints["knee\(side)"]?.eulerAngles = SCNVector3(1.55, 0, 0)
            }
        } else if isLunge {
            joints["hips"]?.position.y = 0.80
            joints["spine"]?.eulerAngles = SCNVector3(0.18, 0, 0)
            joints["hipL"]?.eulerAngles = SCNVector3(-1.35, 0, -0.08)
            joints["kneeL"]?.eulerAngles = SCNVector3(1.50, 0, 0)
            joints["hipR"]?.eulerAngles = SCNVector3(0.38, 0, 0.08)
            joints["kneeR"]?.eulerAngles = SCNVector3(0.25, 0, 0)
        } else if isCalf {
            joints["hips"]?.position.y = 1.04
            for side in ["L", "R"] {
                joints["hip\(side)"]?.eulerAngles = SCNVector3(0.02, 0, side == "L" ? -0.06 : 0.06)
                joints["knee\(side)"]?.eulerAngles = SCNVector3(0.02, 0, 0)
            }
        } else if isPull {
            joints["spine"]?.eulerAngles = SCNVector3(-0.10, 0, 0)
            for side in ["L", "R"] {
                joints["shoulder\(side)"]?.eulerAngles = SCNVector3(-2.70, 0, side == "L" ? -0.20 : 0.20)
                joints["elbow\(side)"]?.eulerAngles = SCNVector3(-0.35, 0, 0)
            }
        } else if isRow {
            joints["spine"]?.eulerAngles = SCNVector3(0.68, 0, 0)
            joints["chest"]?.eulerAngles = SCNVector3(-0.10, 0, 0)
            for side in ["L", "R"] {
                joints["shoulder\(side)"]?.eulerAngles = SCNVector3(-0.52, 0, side == "L" ? -0.14 : 0.14)
                joints["elbow\(side)"]?.eulerAngles = SCNVector3(-0.72, 0, 0)
            }
        } else if isLateral {
            for side in ["L", "R"] {
                joints["shoulder\(side)"]?.eulerAngles = SCNVector3(-0.18, 0, side == "L" ? -1.18 : 1.18)
                joints["elbow\(side)"]?.eulerAngles = SCNVector3(-0.18, 0, 0)
            }
        } else if isFrontRaise {
            for side in ["L", "R"] {
                joints["shoulder\(side)"]?.eulerAngles = SCNVector3(-1.48, 0, side == "L" ? -0.16 : 0.16)
                joints["elbow\(side)"]?.eulerAngles = SCNVector3(-0.22, 0, 0)
            }
        } else if isShrug {
            joints["shoulderL"]?.position.y = 0.26
            joints["shoulderR"]?.position.y = 0.26
            joints["elbowL"]?.eulerAngles = SCNVector3(-0.12, 0, 0)
            joints["elbowR"]?.eulerAngles = SCNVector3(-0.12, 0, 0)
        } else if isCurl {
            for side in ["L", "R"] {
                joints["shoulder\(side)"]?.eulerAngles = SCNVector3(-0.10, 0, side == "L" ? -0.08 : 0.08)
                joints["elbow\(side)"]?.eulerAngles = SCNVector3(-1.42, 0, 0)
            }
        } else if isExtension {
            for side in ["L", "R"] {
                joints["shoulder\(side)"]?.eulerAngles = SCNVector3(-2.45, 0, side == "L" ? -0.12 : 0.12)
                joints["elbow\(side)"]?.eulerAngles = SCNVector3(-1.20, 0, 0)
            }
        } else if group.contains("胸") {
            for side in ["L", "R"] {
                joints["shoulder\(side)"]?.eulerAngles = SCNVector3(-1.15, 0, side == "L" ? -0.18 : 0.18)
                joints["elbow\(side)"]?.eulerAngles = SCNVector3(-0.65, 0, 0)
            }
        } else if group.contains("背") {
            joints["spine"]?.eulerAngles = SCNVector3(0.62, 0, 0)
            joints["chest"]?.eulerAngles = SCNVector3(-0.10, 0, 0)
            for side in ["L", "R"] {
                joints["shoulder\(side)"]?.eulerAngles = SCNVector3(-0.55, 0, side == "L" ? -0.14 : 0.14)
                joints["elbow\(side)"]?.eulerAngles = SCNVector3(-0.55, 0, 0)
            }
        } else if group.contains("腿") || group.contains("臀") {
            joints["hips"]?.position.y = 0.82
            for side in ["L", "R"] {
                joints["hip\(side)"]?.eulerAngles = SCNVector3(-1.05, 0, side == "L" ? -0.10 : 0.10)
                joints["knee\(side)"]?.eulerAngles = SCNVector3(1.55, 0, 0)
            }
            joints["spine"]?.eulerAngles = SCNVector3(0.30, 0, 0)
        } else if group.contains("肩") {
            for side in ["L", "R"] {
                joints["shoulder\(side)"]?.eulerAngles = SCNVector3(-2.65, 0, side == "L" ? -0.14 : 0.14)
                joints["elbow\(side)"]?.eulerAngles = SCNVector3(-0.25, 0, 0)
            }
        } else if group.contains("臂") {
            for side in ["L", "R"] {
                joints["shoulder\(side)"]?.eulerAngles = SCNVector3(-0.15, 0, side == "L" ? -0.08 : 0.08)
                joints["elbow\(side)"]?.eulerAngles = SCNVector3(-1.35, 0, 0)
            }
        } else if group.contains("核心") {
            joints["hips"]?.position.y = 0.70
            joints["spine"]?.eulerAngles = SCNVector3(0.95, 0, 0)
            joints["chest"]?.eulerAngles = SCNVector3(-0.15, 0, 0)
            for side in ["L", "R"] {
                joints["hip\(side)"]?.eulerAngles = SCNVector3(-1.15, 0, side == "L" ? -0.12 : 0.12)
                joints["knee\(side)"]?.eulerAngles = SCNVector3(1.35, 0, 0)
                joints["shoulder\(side)"]?.eulerAngles = SCNVector3(-1.35, 0, side == "L" ? -0.12 : 0.12)
                joints["elbow\(side)"]?.eulerAngles = SCNVector3(-0.12, 0, 0)
            }
        }

        // 每个动作给一点点只属于它的角度差，避免 200 条预览完全一样
        let jitter = CGFloat((seed % 17) - 8) * 0.012
        joints["chest"]?.eulerAngles.y += Float(jitter)
        joints["head"]?.eulerAngles.y = Float(-jitter * 0.6)
    }

    private func buildEquipment() {
        let eq = equipment
        if eq.contains("杠铃") {
            let bar = SCNCylinder(radius: 0.016, height: 1.55)
            bar.firstMaterial = material(metal, rough: 0.25)
            let barNode = SCNNode(geometry: bar)
            barNode.eulerAngles.z = .pi / 2
            if let left = joints["elbowL"] {
                barNode.position = SCNVector3(0, -0.28, 0.10)
                left.addChildNode(barNode)
                equipmentNode = barNode
                addPlate(to: barNode, x: -0.66)
                addPlate(to: barNode, x: 0.66)
            }
        } else if eq.contains("哑铃") {
            for side in ["L", "R"] {
                guard let elbow = joints["elbow\(side)"] else { continue }
                let handle = SCNCylinder(radius: 0.022, height: 0.24)
                handle.firstMaterial = material(metal, rough: 0.3)
                let node = SCNNode(geometry: handle)
                node.eulerAngles.z = .pi / 2
                node.position = SCNVector3(0, -0.28, 0.02)
                elbow.addChildNode(node)
                for x in [-0.14, 0.14] {
                    let ball = sphere(0.065, UIColor(white: 0.12, alpha: 1))
                    ball.position = SCNVector3(Float(x), 0, 0)
                    node.addChildNode(ball)
                }
                equipmentNode = node
            }
        } else if eq.contains("壶铃") {
            if let elbow = joints["elbowR"] {
                let bell = sphere(0.11, UIColor(white: 0.12, alpha: 1))
                bell.position = SCNVector3(0, -0.31, 0.04)
                elbow.addChildNode(bell)
                equipmentNode = bell
            }
        } else if eq.contains("弹力带") || eq.contains("绳索") {
            let band = SCNCylinder(radius: 0.008, height: 1.2)
            band.firstMaterial = material(accent, rough: 0.7)
            let node = SCNNode(geometry: band)
            node.position = SCNVector3(0, 0.95, 0.42)
            node.eulerAngles.z = .pi / 2
            root.addChildNode(node)
            equipmentNode = node
        }
    }

    private func addPlate(to bar: SCNNode, x: CGFloat) {
        for (i, r) in [0.15, 0.12].enumerated() {
            let plate = SCNCylinder(radius: r, height: 0.035)
            plate.firstMaterial = material(UIColor(white: i == 0 ? 0.10 : 0.18, alpha: 1), rough: 0.5)
            let node = SCNNode(geometry: plate)
            node.position = SCNVector3(Float(x + CGFloat(i) * 0.04), 0, 0)
            bar.addChildNode(node)
        }
    }

    func animate() {
        root.runAction(.repeatForever(.rotateBy(x: 0, y: 0.32, z: 0, duration: 8)))

        let bob = SCNAction.sequence([
            .moveBy(x: 0, y: 0.025, z: 0, duration: 1.1),
            .moveBy(x: 0, y: -0.025, z: 0, duration: 1.1)
        ])
        root.runAction(.repeatForever(bob))

        guard let chest = joints["chest"] else { return }
        let breathe = SCNAction.sequence([
            .scale(to: 1.025, duration: 1.2),
            .scale(to: 1.0, duration: 1.2)
        ])
        chest.runAction(.repeatForever(breathe))

        if let elbow = joints["elbowR"] {
            let curl = SCNAction.sequence([
                .rotateBy(x: -0.55, y: 0, z: 0, duration: 0.75),
                .rotateBy(x: 0.55, y: 0, z: 0, duration: 0.75)
            ])
            elbow.runAction(.repeatForever(curl))
        }
        if let elbow = joints["elbowL"] {
            let curl = SCNAction.sequence([
                .rotateBy(x: -0.42, y: 0, z: 0, duration: 0.85),
                .rotateBy(x: 0.42, y: 0, z: 0, duration: 0.85)
            ])
            elbow.runAction(.repeatForever(curl))
        }
    }
}
