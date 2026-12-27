import ClockKit
import WatchKit

/// 表盘复杂功能：不用点开 App，抬腕就能看到今天练了几组 / 是否在独立训练。
/// 用 ClockKit 而不是再加一个 WidgetKit 扩展，免费签名下少一个 target、少一层安装风险。
final class TWComplicationDataSource: NSObject, CLKComplicationDataSource {

    func getCurrentTimelineEntry(for complication: CLKComplication,
                                 withHandler handler: @escaping (CLKComplicationTimelineEntry?) -> Void) {
        let link = WatchLink.shared
        let line1: String
        let line2: String
        if link.localActive {
            line1 = "练"
            line2 = "\(link.localSets) 组"
        } else if link.active {
            line1 = "已练"
            line2 = "\(link.sets) 组"
        } else if link.weekSessions > 0 {
            // 3.114：空闲时用表盘展示本周训练次数，没数据再回落到今日推荐动作
            line1 = "本周"
            line2 = "\(link.weekSessions) 次"
        } else {
            line1 = "Persist"
            line2 = link.picks.first ?? "开练"
        }

        let template: CLKComplicationTemplate?
        switch complication.family {
        case .modularSmall:
            let t = CLKComplicationTemplateModularSmallStackText(
                line1TextProvider: CLKSimpleTextProvider(text: line1),
                line2TextProvider: CLKSimpleTextProvider(text: line2))
            template = t
        case .utilitarianSmall:
            template = CLKComplicationTemplateUtilitarianSmallFlat(
                textProvider: CLKSimpleTextProvider(text: "\(line1) \(line2)"))
        case .circularSmall:
            template = CLKComplicationTemplateCircularSmallStackText(
                line1TextProvider: CLKSimpleTextProvider(text: line1),
                line2TextProvider: CLKSimpleTextProvider(text: line2))
        case .graphicCircular:
            template = CLKComplicationTemplateGraphicCircularStackText(
                line1TextProvider: CLKSimpleTextProvider(text: line2),
                line2TextProvider: CLKSimpleTextProvider(text: link.localActive ? "独立" : "Persist"))
        case .graphicRectangular:
            template = CLKComplicationTemplateGraphicRectangularStandardBody(
                headerTextProvider: CLKSimpleTextProvider(text: link.localActive ? "独立训练" : "Persist"),
                body1TextProvider: CLKSimpleTextProvider(text: "\(line1) · \(line2)"))
        default:
            template = nil
        }

        guard let template else {
            handler(nil)
            return
        }
        handler(CLKComplicationTimelineEntry(date: Date(), complicationTemplate: template))
    }

    func getLocalizableSampleTemplate(for complication: CLKComplication,
                                      withHandler handler: @escaping (CLKComplicationTemplate?) -> Void) {
        let t = CLKComplicationTemplateModularSmallStackText(
            line1TextProvider: CLKSimpleTextProvider(text: "Persist"),
            line2TextProvider: CLKSimpleTextProvider(text: "开练"))
        handler(t)
    }

    func getPrivacyBehavior(for complication: CLKComplication,
                            withHandler handler: @escaping (CLKComplicationPrivacyBehavior) -> Void) {
        handler(.hideOnLockScreen)
    }

    func getSupportedTimeTravelDirections(for complication: CLKComplication,
                                          withHandler handler: @escaping (CLKComplicationTimeTravelDirections) -> Void) {
        handler([])
    }
}
