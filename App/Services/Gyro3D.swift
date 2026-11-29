import Foundation
import CoreMotion

/// 陀螺仪倾角源：给立绘做真实视差。
/// 设备倾斜 → 立绘绕 Y/X 轴微转 + 位移，形成"有厚度"的立体感。
///
/// 这一版补了三件物理上的事：
/// 1) 角速度改成「每秒变化量」，120Hz 和 60Hz 观感一致（原来逐帧差分，换刷新率就变味）；
/// 2) 静止 0.8 秒后把当前姿态记成新基准，手机放平立绘会自己回正，而不是永久歪着；
/// 3) 大幅倾斜时基准缓慢衰减，避免一路累积出永久偏置。
final class Gyro3D: ObservableObject {
    @Published var roll: Double = 0      // 左右倾斜 -1…1（弧度归一化）
    @Published var pitch: Double = 0     // 前后倾斜
    @Published var active = false
    /// 倾斜角速度（归一化后放大），用于运动拖影
    @Published var rollSpeed: Double = 0

    private let mm = CMMotionManager()
    private let queue = OperationQueue()

    /// 只在传感器回调线程上用
    private var lastTS: TimeInterval = 0
    private var steadySince: TimeInterval = 0
    private var baseRoll: Double = 0
    private var basePitch: Double = 0

    func start() {
        guard mm.isDeviceMotionAvailable, !mm.isDeviceMotionActive else { return }
        // 陀螺仪物理上限一般 100Hz，设 120 让它跑满
        mm.deviceMotionUpdateInterval = 1.0 / 120.0
        queue.maxConcurrentOperationCount = 1
        queue.qualityOfService = .userInteractive

        mm.startDeviceMotionUpdates(using: .xArbitraryZVertical, to: queue) { [weak self] motion, _ in
            guard let self, let m = motion else { return }

            let ts = m.timestamp
            let dt = self.lastTS > 0 ? min(max(ts - self.lastTS, 1.0 / 240.0), 1.0 / 20.0) : 1.0 / 120.0
            self.lastTS = ts

            // roll 范围约 ±π/2，pitch ±π/2；做软限幅
            let rawRoll = max(-1.0, min(1.0, m.attitude.roll / 1.2))
            let rawPitch = max(-1.0, min(1.0, m.attitude.pitch / 1.2))

            // 静止判定：几乎不动就慢慢把基准拉过去（0.8s 后开始，时间常数 1.2s）
            let mag = max(abs(rawRoll), abs(rawPitch))
            if mag < 0.06 { self.steadySince += dt } else { self.steadySince = 0 }

            if self.steadySince > 0.8 {
                let k = min(1.0, dt / 1.2)
                self.baseRoll += (rawRoll - self.baseRoll) * k
                self.basePitch += (rawPitch - self.basePitch) * k
            } else if mag > 0.5 {
                // 大幅倾斜时基准缓慢衰减，避免累积成永久偏置
                let decay = 1 - min(1.0, dt / 6.0)
                self.baseRoll *= decay
                self.basePitch *= decay
            }

            let outRoll = max(-1.0, min(1.0, rawRoll - self.baseRoll))
            let outPitch = max(-1.0, min(1.0, rawPitch - self.basePitch))

            DispatchQueue.main.async {
                // 一阶低通：0.18 系数，稳但不迟钝
                let prev = self.roll
                self.roll = self.roll * 0.82 + outRoll * 0.18
                self.pitch = self.pitch * 0.82 + outPitch * 0.18
                // 每秒变化量 × 系数：帧率无关，60Hz 与 120Hz 拖影强度一致
                let speed = (self.roll - prev) / dt * 0.05
                self.rollSpeed = min(1.6, max(-1.6, speed))
                if !self.active { self.active = true }
            }
        }
    }

    func stop() {
        guard mm.isDeviceMotionActive else { return }
        mm.stopDeviceMotionUpdates()
        active = false
        lastTS = 0
        steadySince = 0
    }

    deinit {
        if mm.isDeviceMotionActive { mm.stopDeviceMotionUpdates() }
    }
}