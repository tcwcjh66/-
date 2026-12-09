import SwiftUI
import UIKit
import SceneKit
import Metal

/// 动作库的 3D 调色盘：胸红、背蓝、腿绿、肩紫、手臂粉、核心金。
/// 同一套颜色同时用于 3D 人偶、静态缩略图和加载占位，换主题不影响动作识别。
enum Move3DPalette {
    static func suit(for group: String) -> UIColor {
        switch group {
        case "胸":
            return UIColor(red: 0.94, green: 0.37, blue: 0.30, alpha: 1)
        case "背":
            return UIColor(red: 0.18, green: 0.42, blue: 0.91, alpha: 1)
        case "腿":
            return UIColor(red: 0.18, green: 0.62, blue: 0.39, alpha: 1)
        case "肩":
            return UIColor(red: 0.49, green: 0.30, blue: 0.88, alpha: 1)
        case "手臂":
            return UIColor(red: 0.91, green: 0.29, blue: 0.45, alpha: 1)
        case "核心":
            return UIColor(red: 0.89, green: 0.60, blue: 0.18, alpha: 1)
        default:
            return UIColor(red: 0.16, green: 0.69, blue: 0.65, alpha: 1)
        }
    }

    static func accent(for group: String) -> UIColor {
        switch group {
        case "胸":  return UIColor(red: 1.00, green: 0.70, blue: 0.58, alpha: 1)
        case "背":  return UIColor(red: 0.45, green: 0.82, blue: 0.95, alpha: 1)
        case "腿":  return UIColor(red: 0.72, green: 0.91, blue: 0.52, alpha: 1)
        case "肩":  return UIColor(red: 0.79, green: 0.71, blue: 1.00, alpha: 1)
        case "手臂": return UIColor(red: 1.00, green: 0.70, blue: 0.78, alpha: 1)
        case "核心": return UIColor(red: 1.00, green: 0.82, blue: 0.42, alpha: 1)
        default:    return UIColor(red: 0.55, green: 0.94, blue: 0.86, alpha: 1)
        }
    }

    static func soft(for group: String) -> UIColor {
        suit(for: group).withAlphaComponent(0.18)
    }
}

/// 3D 静态图的奶油纸底 + 肌群彩色光晕。
enum Move3DStudioBackground {
    private static let cache = NSCache<NSString, UIImage>()

    static func image(group: String, size: CGSize) -> UIImage {
        let key = "\(group)-\(Int(size.width))x\(Int(size.height))" as NSString
        if let image = cache.object(forKey: key) { return image }

        let renderer = UIGraphicsImageRenderer(size: size)
        let image = renderer.image { ctx in
            let cg = ctx.cgContext
            let top = UIColor(red: 0.98, green: 0.96, blue: 0.92, alpha: 1)
            let bottom = UIColor(red: 0.89, green: 0.95, blue: 0.96, alpha: 1)
            let colors = [top.cgColor, bottom.cgColor] as CFArray
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                         colors: colors,
                                         locations: [0, 1]) {
                cg.drawLinearGradient(gradient,
                                      start: CGPoint(x: size.width * 0.15, y: 0),
                                      end: CGPoint(x: size.width * 0.88, y: size.height),
                                      options: [])
            }

            let accent = Move3DPalette.accent(for: group).withAlphaComponent(0.22)
            let glow = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                  colors: [accent.cgColor, accent.withAlphaComponent(0).cgColor] as CFArray,
                                  locations: [0, 1])
            if let glow {
                cg.drawRadialGradient(glow,
                                      startCenter: CGPoint(x: size.width * 0.50, y: size.height * 0.40),
                                      startRadius: 0,
                                      endCenter: CGPoint(x: size.width * 0.50, y: size.height * 0.40),
                                      endRadius: size.width * 0.48,
                                      options: [])
            }

            let floor = Move3DPalette.suit(for: group).withAlphaComponent(0.08)
            cg.setFillColor(floor.cgColor)
            cg.fillEllipse(in: CGRect(x: size.width * 0.16,
                                      y: size.height * 0.76,
                                      width: size.width * 0.68,
                                      height: size.height * 0.14))
        }
        cache.setObject(image, forKey: key)
        return image
    }
}

/// 列表 / 详情 / Duo 共用的 3D 图。先读内存和磁盘缓存，未命中时在后台渲染。
struct Move3DImage: View {
    let move: MoveItem
    var phase: CGFloat = 0
    var renderSize: CGFloat = 720

    @State private var image: UIImage?

    private var taskKey: String {
        "\(move.code)-\(Int((phase * 100).rounded()))-\(Int(renderSize))"
    }

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                placeholder
            }
        }
        .clipped()
        .task(id: taskKey) {
            if let cached = Move3DRenderer.shared.cachedImage(for: move,
                                                              phase: phase,
                                                              size: renderSize) {
                image = cached
                return
            }
            image = await Move3DRenderer.shared.image(for: move,
                                                      phase: phase,
                                                      size: renderSize)
        }
    }

    private var placeholder: some View {
        let color = Move3DPalette.suit(for: move.group)
        return ZStack {
            LinearGradient(colors: [
                Color(uiColor: Move3DPalette.accent(for: move.group)).opacity(0.34),
                Color(uiColor: color).opacity(0.18)
            ], startPoint: .topLeading, endPoint: .bottomTrailing)
            Image(systemName: "figure.strengthtraining.traditional")
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(Color(uiColor: color).opacity(0.55))
                .symbolRenderingMode(.hierarchical)
        }
    }
}

/// 海报里用的同步版本：ImageRenderer 不会等异步任务，所以直接从缓存取或当场渲染。
struct Move3DStill: View {
    let move: MoveItem
    var phase: CGFloat = 0
    var renderSize: CGFloat = 720

    var body: some View {
        Group {
            if let image = Move3DRenderer.shared.renderSync(for: move, phase: phase, size: renderSize) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Color(uiColor: Move3DPalette.accent(for: move.group)).opacity(0.25)
            }
        }
        .clipped()
    }
}

/// 动作 3D 图渲染器：Metal 离屏渲染 + 内存/磁盘缓存，同一动作同一帧只算一次。
final class Move3DRenderer {
    static let shared = Move3DRenderer()

    private let cache = NSCache<NSString, UIImage>()
    private let queue = DispatchQueue(label: "com.tiancaiwei.move3d.render",
                                      qos: .userInitiated,
                                      attributes: .concurrent)
    private let gate = DispatchSemaphore(value: 2)
    private let directory: URL

    private init() {
        cache.countLimit = 520
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        directory = base.appendingPathComponent("Move3D", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    private func key(for move: MoveItem, phase: CGFloat, size: CGFloat) -> String {
        "move3d-v11-\(move.code)-\(Int((phase * 100).rounded()))-\(Int(size))"
    }

    private func fileURL(for key: String) -> URL {
        directory.appendingPathComponent(key.replacingOccurrences(of: "/", with: "_") + ".png")
    }

    func cachedImage(for move: MoveItem, phase: CGFloat, size: CGFloat = 720) -> UIImage? {
        let k = key(for: move, phase: phase, size: size) as NSString
        if let image = cache.object(forKey: k) { return image }
        guard let data = try? Data(contentsOf: fileURL(for: k as String)),
              let image = UIImage(data: data) else { return nil }
        cache.setObject(image, forKey: k)
        return image
    }

    func image(for move: MoveItem, phase: CGFloat, size: CGFloat = 720) async -> UIImage? {
        if let cached = cachedImage(for: move, phase: phase, size: size) { return cached }
        return await withCheckedContinuation { continuation in
            queue.async { [weak self] in
                guard let self else { continuation.resume(returning: nil); return }
                self.gate.wait()
                defer { self.gate.signal() }
                if let cached = self.cachedImage(for: move, phase: phase, size: size) {
                    continuation.resume(returning: cached)
                    return
                }
                let image = self.render(for: move, phase: phase, size: size)
                if let image {
                    self.cache.setObject(image, forKey: self.key(for: move, phase: phase, size: size) as NSString)
                    if let data = image.pngData() {
                        try? data.write(to: self.fileURL(for: self.key(for: move, phase: phase, size: size)),
                                        options: .atomic)
                    }
                }
                continuation.resume(returning: image)
            }
        }
    }

    /// 海报导出使用：主线程直接取缓存或渲染一张，最多几十毫秒。
    func renderSync(for move: MoveItem, phase: CGFloat, size: CGFloat = 720) -> UIImage? {
        if let cached = cachedImage(for: move, phase: phase, size: size) { return cached }
        let image = render(for: move, phase: phase, size: size)
        if let image {
            cache.setObject(image, forKey: key(for: move, phase: phase, size: size) as NSString)
        }
        return image
    }

    private func render(for move: MoveItem, phase: CGFloat, size: CGFloat) -> UIImage? {
        let built = Move3DView.makeScene(move: move, studio: true, phase: phase,
                                         quality: size >= 700 ? .full : .thumbnail)
        let renderer = SCNRenderer(device: MTLCreateSystemDefaultDevice(), options: nil)
        renderer.scene = built.scene
        renderer.pointOfView = built.camera
        renderer.autoenablesDefaultLighting = false
        return renderer.snapshot(atTime: 0,
                                 with: CGSize(width: size, height: size),
                                 antialiasingMode: .multisampling2X)
    }
}
