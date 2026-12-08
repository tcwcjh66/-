import SwiftUI
import SceneKit

/// 高模 3D 动作预览：可旋转的分段人体 + 按 40 类姿态族生成的起始/发力两帧。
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

                    Text("高模 3D 人偶：分段躯干、肌肉体块、手指与鞋；列表图、详情双帧和海报共用同一套模型。")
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
                Text("高模 3D 预览")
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
        let built = Self.makeScene(move: move, studio: false, phase: nil)
        view.scene = built.scene
        view.pointOfView = built.camera
        view.allowsCameraControl = true
        view.autoenablesDefaultLighting = false
        view.antialiasingMode = .multisampling4X
        view.preferredFramesPerSecond = 60
        view.rendersContinuously = true
        view.isPlaying = true
        return view
    }

    func updateUIView(_ uiView: SCNView, context: Context) {}

    /// 同一个场景同时服务详情里的可旋转预览和动作库的 3D 缩略图。
    /// studio = true 时换成奶油纸底、彩色光晕和投影，适合当静态图。
    static func makeScene(move: MoveItem,
                          studio: Bool,
                          phase: CGFloat?,
                          quality: MannequinQuality = .full) -> (scene: SCNScene, camera: SCNNode) {
        let scene = SCNScene()
        if studio {
            scene.background.contents = Move3DStudioBackground.image(group: move.group,
                                                                     size: CGSize(width: 720, height: 720))
        } else {
            scene.background.contents = UIColor.clear
        }

        let poseKind = MovePoseKind(name: move.name, group: move.group)
        let camera = SCNNode()
        camera.camera = SCNCamera()
        camera.camera?.fieldOfView = studio ? 38 : 42
        camera.camera?.zNear = 0.1
        camera.camera?.zFar = 100
        if studio {
            // 卧推 / 平板这类横躺动作从 3/4 侧面看，站姿则更近一点，别让主体缩成小点。
            let horizontal = poseKind.isHorizontal
            let inverted = poseKind == .handstand
            camera.position = SCNVector3(0,
                                         inverted ? 1.10 : (horizontal ? 1.16 : 1.34),
                                         inverted ? 4.85 : (horizontal ? 4.10 : 3.55))
            camera.look(at: SCNVector3(0,
                                       inverted ? 1.05 : (horizontal ? 0.62 : 0.95), 0),
                        up: SCNVector3(0, 1, 0),
                        localFront: SCNVector3(0, 0, -1))
        } else {
            camera.position = SCNVector3(0, 1.45, 4.6)
            camera.look(at: SCNVector3(0, 1.05, 0),
                        up: SCNVector3(0, 1, 0),
                        localFront: SCNVector3(0, 0, -1))
        }
        scene.rootNode.addChildNode(camera)

        let key = SCNNode()
        key.light = SCNLight()
        key.light?.type = .directional
        key.light?.intensity = studio ? 1050 : 950
        key.light?.color = UIColor(white: 1.0, alpha: 1)
        key.eulerAngles = SCNVector3(-0.7, 0.5, 0)
        if studio {
            key.light?.castsShadow = true
            key.light?.shadowMode = .deferred
            key.light?.shadowMapSize = CGSize(width: 1024, height: 1024)
            key.light?.shadowSampleCount = 8
            key.light?.maximumShadowDistance = 12
            key.light?.orthographicScale = 6
            key.light?.shadowRadius = 7
            key.light?.shadowColor = UIColor.black.withAlphaComponent(0.32)
        }
        scene.rootNode.addChildNode(key)

        let rim = SCNNode()
        rim.light = SCNLight()
        rim.light?.type = .omni
        rim.light?.intensity = studio ? 620 : 700
        rim.light?.color = UIColor(red: 0.45, green: 0.95, blue: 0.80, alpha: 1)
        rim.position = SCNVector3(-2.2, 1.8, 1.5)
        scene.rootNode.addChildNode(rim)

        let fill = SCNNode()
        fill.light = SCNLight()
        fill.light?.type = .omni
        fill.light?.intensity = studio ? 500 : 420
        fill.light?.color = studio
            ? Move3DPalette.accent(for: move.group).withAlphaComponent(0.80)
            : UIColor(red: 0.55, green: 0.50, blue: 1.0, alpha: 1)
        fill.position = SCNVector3(2.0, 1.2, 2.0)
        scene.rootNode.addChildNode(fill)

        let floor = SCNCylinder(radius: studio ? 2.1 : 1.55, height: 0.02)
        floor.firstMaterial?.diffuse.contents = studio
            ? UIColor(red: 0.84, green: 0.81, blue: 0.76, alpha: 1)
            : UIColor(white: 0.12, alpha: 1)
        floor.firstMaterial?.roughness.contents = 0.9
        let floorNode = SCNNode(geometry: floor)
        floorNode.position = SCNVector3(0, -0.02, 0)
        scene.rootNode.addChildNode(floorNode)

        let seed = stableSeed(move.name)
        let rig = MannequinRig(name: move.name, group: move.group,
                               equipment: move.equipment, seed: seed, quality: quality)
        if let phase {
            rig.setPhase(phase)
        } else {
            rig.animate()
        }
        scene.rootNode.addChildNode(rig.root)
        return (scene, camera)
    }

    private static func stableSeed(_ text: String) -> Int {
        text.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0x7fffffff }
    }
}
