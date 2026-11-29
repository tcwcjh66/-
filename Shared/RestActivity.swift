import Foundation

#if canImport(ActivityKit)
import ActivityKit

/// 组间休息的灵动岛数据。主 App 起活动，Widget 扩展负责渲染。
/// 这份文件同时被主 App 和 Widget 两个 target 编译，所以只放纯数据，不引用 App 里的主题。
struct TWRestAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        /// 休息结束的绝对时间，锁屏用 Text(..., style: .timer) 自己走秒
        var endAt: Date
        /// 本轮总秒数，用来画进度
        var total: Int
        /// rest = 组间休息，training = 训练进行中
        var phase: String = "rest"
        /// 当前第几组，训练全程卡上用
        var setNo: Int = 0
        /// 刚做完的动作
        var move: String = ""
        /// 下一个要做的
        var next: String = ""
        /// 下一个动作上次的重量（kg）；nil = 没有数据，卡上不显示。
        /// 用可选：跨版本升级时旧实况卡里没有这个 key，非可选会解码失败。
        var nextKg: Double? = nil
        /// 这次计划完成了几组 / 一共几组（0 表示老状态，不显示）
        var planDone: Int = 0
        var planTotal: Int = 0
        /// 训练态：当前在做的动作与上一组重量。
        /// 可选是为了跨版本升级 —— 旧卡里没有这两个 key，非可选会解码失败、整张卡消失。
        var moveNow: String? = nil
        var kgNow: Double? = nil
    }

    /// 这次训练用的是哪个方案
    var plan: String = ""
}
#endif
