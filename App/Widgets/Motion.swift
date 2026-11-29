import SwiftUI
import UIKit
import CoreMotion

// MARK: - 动效令牌

/// 全工程的时长与曲线只从这里取。
/// 之前 100 处动画散着 8 种硬编码时长（0.15/0.18/0.2/0.22/0.25/0.26…），
/// 肉眼分不出差别，但谁也调不动整体手感。收敛成 5 档语义之后，改一处全站生效。
enum TWMotion {
    /// 勾选、切换、微反馈：0.14s，几乎无过冲
    static let micro    = Animation.snappy(duration: 0.14, extraBounce: 0.02)
    /// 最常见的「点一下」：0.20s
    static let quick    = Animation.snappy(duration: 0.20, extraBounce: 0.04)
    /// 页面与卡片进出：0.26s
    static let standard = Animation.snappy(duration: 0.26, extraBounce: 0.05)
    /// 弹层落位：临界阻尼偏软，不回弹过头
    static let panel    = Animation.spring(response: 0.42, dampingFraction: 0.86)
    /// 抛出去的手感：卡片上滑、长按浮层
    static let toss     = Animation.spring(response: 0.46, dampingFraction: 0.68)
    /// 结算、破纪录这种「落定」的时刻
    static let settle   = Animation.spring(response: 0.55, dampingFraction: 0.76)
    /// 环与进度填充：高阻尼，防过冲
    static let ring     = Animation.spring(response: 0.78, dampingFraction: 0.94)
    /// 纯淡入淡出
    static let fade     = Animation.easeOut(duration: 0.22)

    /// 减弱动态效果时统一降级：只保留 0.18s 线性过渡，去掉位移、弹跳与视差。
    static func soft(_ base: Animation, reduce: Bool) -> Animation {
        reduce ? .linear(duration: 0.18) : base
    }
}

// MARK: - 触觉

/// 触觉统一入口。
/// 之前 180 处裸调 `UIImpactFeedbackGenerator(style:)`，每次点击新建一个 generator 且从不 prepare，
/// 所以每个按钮的第一次点击都要等 Taptic Engine 唤醒（几十毫秒），手感是「松手之后才震」。
/// 这里常驻四个 generator 并预热，权重也收敛成三档语义。
enum TWHaptic {
    enum Weight {
        /// 轻点：切换、勾选
        case light
        /// 柔和下沉：最常用的确认
        case soft
        /// 硬边：记一组、落库这类必须被感知的动作
        case rigid
    }

    private static let lightGen = UIImpactFeedbackGenerator(style: .light)
    private static let softGen  = UIImpactFeedbackGenerator(style: .soft)
    private static let rigidGen = UIImpactFeedbackGenerator(style: .rigid)
    private static let notifyGen = UINotificationFeedbackGenerator()
    private static var primed = false

    /// App 起来时调一次，把 Taptic Engine 提前叫醒
    static func prepare() {
        guard !primed else { return }
        primed = true
        lightGen.prepare()
        softGen.prepare()
        rigidGen.prepare()
        notifyGen.prepare()
    }

    static func tap(_ weight: Weight = .soft) {
        switch weight {
        case .light: lightGen.impactOccurred(intensity: 0.72)
        case .soft:  softGen.impactOccurred(intensity: 0.85)
        case .rigid: rigidGen.impactOccurred(intensity: 1.0)
        }
        // 立刻为下一次预热，连续操作时不会有第一下「钝」
        switch weight {
        case .light: lightGen.prepare()
        case .soft:  softGen.prepare()
        case .rigid: rigidGen.prepare()
        }
    }

    static func success() { notifyGen.notificationOccurred(.success); notifyGen.prepare() }
    static func warning() { notifyGen.notificationOccurred(.warning); notifyGen.prepare() }
}

// MARK: - 按压态

/// 按下即缩、即震。
/// 现在 219 个按钮都是 `.buttonStyle(.plain)`，按压态完全不存在 —— 手感是「松手才震」。
/// 只做 scaleEffect + 触觉，不加 padding/offset，避免改变命中区域。
///
/// - `haptic: false` 用于「量很大」的普通按钮（列表行、小胶囊）：
///   给了缩放反馈就够，再震会变成噪音。只有主 CTA 才带触觉。
/// - 减弱动态效果下不缩，改成压暗，避免前庭不适。
struct TWPress: ButtonStyle {
    var scale: CGFloat = 0.965
    var weight: TWHaptic.Weight = .soft
    var haptic: Bool = true

    @Environment(\.accessibilityReduceMotion) private var reduce

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(reduce ? 1 : (configuration.isPressed ? scale : 1))
            .opacity(reduce && configuration.isPressed ? 0.72 : 1)
            .animation(reduce ? .linear(duration: 0.10) : TWMotion.micro,
                       value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { _, pressed in
                if pressed && haptic { TWHaptic.tap(weight) }
            }
    }
}

extension ButtonStyle where Self == TWPress {
    /// 替代 `.buttonStyle(.plain)`：保留原样渲染，只补上按下缩放，不震。
    static var twQuiet: TWPress { TWPress(scale: 0.972, haptic: false) }
}

// MARK: - 入场错峰

/// 卡片逐张落位：比整页一起淡入有层次，且不用改父视图的动画事务。
private struct TWStaggerModifier: ViewModifier {
    let index: Int
    var distance: CGFloat = 10
    @State private var on = false
    @Environment(\.accessibilityReduceMotion) private var reduce

    func body(content: Content) -> some View {
        content
            .opacity(on ? 1 : 0)
            .offset(y: on ? 0 : (reduce ? 0 : distance))
            .onAppear {
                let base = TWMotion.soft(TWMotion.settle, reduce: reduce)
                withAnimation(reduce ? base : base.delay(Double(index) * 0.035)) {
                    on = true
                }
            }
    }
}

extension View {
    /// 第 index 张卡片，按 35ms 错峰落位
    func twStagger(_ index: Int, distance: CGFloat = 10) -> some View {
        modifier(TWStaggerModifier(index: index, distance: distance))
    }

    /// 按压态 + 触觉，替代 `.buttonStyle(.plain)`
    func twPress(scale: CGFloat = 0.965, weight: TWHaptic.Weight = .soft) -> some View {
        buttonStyle(TWPress(scale: scale, weight: weight))
    }
}

// MARK: - 背景视差源

/// 只给背景用的轻量倾角源：30Hz、单个 @Published、自带低通。
/// 和立绘那套 Gyro3D（120Hz、三个 @Published）分开，避免背景把主线程喂满。
///
/// 生命周期是引用计数的：背景视图 `acquire()` / 消失时 `release()`。
/// 之前只有 `start()` 没有 `stop()`，单例活到进程结束，切后台、锁屏、低电量时
/// 30Hz 陀螺仪照跑 —— 既费电，也让状态栏一直挂着传感器指示。
/// 现在进后台、低电量、没人用这三种情况都会真的把传感器关掉。
final class TWParallax: ObservableObject {
    static let shared = TWParallax()

    /// -1…1 的归一化倾角，已经过阻尼
    @Published var tilt: CGPoint = .zero

    private let mm = CMMotionManager()
    private let queue = OperationQueue()

    /// 有多少个背景视图正在显示（页面 + 弹层可能同时存在）
    private var users = 0
    private var foreground = true
    private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    private var running = false

    private var shouldRun: Bool {
        users > 0 && foreground && !lowPower && mm.isDeviceMotionAvailable
    }

    private init() {
        queue.maxConcurrentOperationCount = 1
        queue.qualityOfService = .utility

        let nc = NotificationCenter.default
        nc.addObserver(forName: UIApplication.didEnterBackgroundNotification,
                       object: nil, queue: .main) { [weak self] _ in
            self?.foreground = false
            self?.sync()
        }
        nc.addObserver(forName: UIApplication.willEnterForegroundNotification,
                       object: nil, queue: .main) { [weak self] _ in
            self?.foreground = true
            self?.lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
            self?.sync()
        }
        nc.addObserver(forName: .NSProcessInfoPowerStateDidChange,
                       object: nil, queue: .main) { [weak self] _ in
            self?.lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
            self?.sync()
        }
    }

    /// 背景视图出现。同一个页面重复 onAppear 不会重复计数：SwiftUI 的 appear 是配对的。
    func acquire() {
        users += 1
        sync()
    }

    /// 背景视图消失
    func release() {
        users = max(0, users - 1)
        sync()
    }

    /// 兼容旧调用点
    func start() { acquire() }
    func stop() { release() }

    private func sync() {
        if shouldRun {
            guard !running else { return }
            running = true
            // 30Hz 够用：背景只是缓慢漂移，再密是浪费
            mm.deviceMotionUpdateInterval = 1.0 / 30.0
            mm.startDeviceMotionUpdates(using: .xArbitraryZVertical, to: queue) { [weak self] motion, _ in
                guard let self, let m = motion else { return }
                // 软限幅到 ±1，再用一阶低通压住抖动（时间常数约 0.2s）
                let rx = max(-1.0, min(1.0, m.attitude.roll / 0.9))
                let ry = max(-1.0, min(1.0, m.attitude.pitch / 0.9))
                DispatchQueue.main.async {
                    // 关掉之后可能还有一帧在路上，别让它把 tilt 又推起来
                    guard self.running else { return }
                    let eased = CGPoint(x: self.tilt.x * 0.86 + rx * 0.14,
                                        y: self.tilt.y * 0.86 + ry * 0.14)
                    if abs(eased.x - self.tilt.x) > 0.0008 || abs(eased.y - self.tilt.y) > 0.0008 {
                        self.tilt = eased
                    }
                }
            }
        } else if running {
            running = false
            mm.stopDeviceMotionUpdates()
            // 回正，否则冻结在半斜的位置上
            if tilt != .zero { tilt = .zero }
        }
    }

    deinit {
        if mm.isDeviceMotionActive { mm.stopDeviceMotionUpdates() }
    }
}