import SwiftUI

/// 这一版改了什么：按版本倒序，只写用户能看见的变化。
/// 真机上验功能时对着点，省得凭记忆猜哪条在哪个版本。
struct ChangeLogSheet: View {
    @Environment(\.dismiss) private var dismiss

    private struct Release: Identifiable {
        var id: String { version }
        let version: String
        let date: String
        let title: String
        let items: [String]
    }

    private let releases: [Release] = [
        Release(version: "3.74", date: "12 月 3 日", title: "动作库有图了，也开始记住你练过什么", items: [
            "88 个动作全部配上起始位 + 发力位双帧图，列表缩略图和详情大图都换成真实动作照片",
            "动作库新增「今天练什么」：按周容量缺口、恢复度、最近训练、手头器械和收藏推荐 3 个动作，可换一批、可少推荐",
            "动作详情新增训练轨迹：上次练、近 30 天组数、总容量、累计组数；曲线、PR、替代动作和肌群标签都在同一页",
            "首页和 Watch 都能看到今天的 3 个推荐动作，点一下直达动作详情",
            "新增动作图鉴长图：收藏版 / PR 版，最多 8 个动作，存相册或直接分享",
            "动作加稳定 ID（mv_XX）：训练记录按 ID 归档，以后改动作名不会把历史弄丢；旧记录启动时自动回填",
            "图片资产从 12MB 压到 7.8MB，包体明显变小；公开库里没有完全对应素材的 5 个动作会标「近似示意」"
        ]),
        Release(version: "3.72", date: "12 月 2 日", title: "练得更顺，也看得更远", items: [
            "训练中可以直接「跳过」某个动作：点动作右边的跳过，或长按整行；跳过的动作在结算里单独记一笔，计划本身不动",
            "开练超过 2 小时还没点结束，会收到一条提醒，免得记录和锁屏卡一直挂着",
            "组间休息按动作记住：这次把某个动作调成 60 秒，下次练它还是 60 秒，换动作不受影响",
            "方案长按可以复制、删除、设为当前；内置模板也能复制成自己的方案再改",
            "编辑方案时新增「按下阶段生成重量」：每个动作按最近一次实际重量 +2.5kg，没练过的保持原样",
            "首页卡片可以关：停滞提醒、本周打卡、趋势、今日建议，在设置里单独开关，数据不受影响",
            "饮水目标可以按体重推荐：体重 × 35ml 再换算成当前杯量，点一下就用",
            "新增年度回顾：全年训练天数、总组数、总容量、最长连练、练得最多的动作，生成一张长图存相册",
            "新增周一 9:00 周报提醒：点通知直接打开本周报告，不想收可以在设置里关"
        ]),
        Release(version: "3.71", date: "12 月 2 日", title: "训练清单住进系统提醒", items: [
            "新增「训练写进提醒事项」：开练时把今天的动作建成「Persist 训练」清单，晚上 19:00 到期，练完自动全部勾掉",
            "设置 → 提醒里单独一个开关，默认关；关着不会申请权限、也不会往里写东西",
            "每次开练按当天动作重建清单，换计划重开也不会堆重复条目；最多写 8 个动作",
            "只动自己建的那几条（id 存在本地），你自己在提醒事项里加的东西不会被碰"
        ]),
        Release(version: "3.70", date: "11 月 29 日", title: "新图标，和一双更轻的手", items: [
            "换掉图标：一条走完 282° 的进度环，浅色/深色/单色三套，跟着系统模式自己换",
            "全 App 重做了按下的手感：217 处按钮从「点了没反应」变成「按下去会回弹一下、还带一下轻震」",
            "按压回弹可以单个关掉（少量图标按钮保持原样），开「减弱动态效果」时只留淡入、不缩放不震",
            "进度环改成矢量弧：填充是按帧插值的，不再整层重绘；首页四环逐环落位",
            "背景随手机倾角偏移改成分条件：只在前台跟手，退到后台或开低电量模式就自己停，回来重新接上",
            "锁屏实况训练态直接显示「动作 · Nkg」，休息时不用再翻记录想下一组上多少",
            "识别配方从 9 道扩到 80 道：宫保鸡丁、红烧肉、水煮鱼、地三鲜、螺蛳粉、热干面……都按成分折算，不再是一条常数",
            "识别引擎补上护栏测试：拼音、首字母、错字容错、份量换算、每条配方能不能算出来，全部进 CI",
            "手表：记一组、喝水、开练、收工都会立刻推到表上，不用再等打开身体页才同步；手表也有了正经图标",
            "手表不用装 App 也能用：新增「再来一组」「结束训练」两条快捷指令，放到表盘复杂功能上，抬手点一下就记一组",
            "出包链路修好了：以前打出来的 ipa 里根本没有 Watch/ 目录，手表的 Watch App 一直装不到手机上"
        ]),
        Release(version: "3.69", date: "11 月 29 日", title: "休息会自己调，世界会跟着手动", items: [
            "组间休息自适应：上一组练到力竭就多歇 20%，还很轻松就少歇 20%（30–180 秒）",
            "热身组单独标记：记成热身的组不进组数、吨位和 PR，结算页单独列出来",
            "卡住的动作在「进度提醒」里直接换变式，不用退出去翻动作库",
            "动作详情新增曲线叠加：两个动作放一张图比涨幅",
            "平台期检测：连续三周吨位没创新高，首页提示减载或换计划，一键标这周减载",
            "锁屏实况显示「下一个动作 + 上次重量」，休息完不用再想该上多少",
            "常吃 TOP10 一键复录：点一下按上次那份的分量记进当前餐次",
            "动效统一：按压即缩即震、卡片错峰落位、四环逐环填充、底栏胶囊滑过去",
            "背景随手机倾角轻微偏移，手机放平立绘会自己回正；系统开「减弱动态效果」时全部降级",
            "生态收口：结束训练自动收锁屏卡、进训练页不再凭空挂卡、冷启动能接管残留实况",
            "通知不再漏收尾：喝水「20 分钟后」、休息「再歇 30 秒」都会自动清掉，前台不再双响",
            "小组件点了落对页：今天/记水/拍餐/体重都能直达对应动作，不再一律跳到「身体」",
            "识别引擎：子串切词、拼音与首字母、错字容错、别名降权、时段加权、复合菜按成分折算",
            "识别结果给出「确定 / 大概率 / 待确认」，不确定的默认不勾选，避免一次把错的记进去",
            "自学词典带次数与时间，认准三次的东西才会压过精确匹配，设置里能逐条删"
        ]),
        Release(version: "3.68", date: "11 月 29 日", title: "系统入口铺满", items: [
            "锁屏两个新小组件：+1 杯水、开练，一点就到位",
            "待机模式小组件：横放充电显示大字时间和训练入口",
            "长按图标新增「拍餐识别」「记一组」，一共五个快捷动作",
            "Siri 换动作：「用 Persist 练胸」直接切到对应动作",
            "休息倒计时还剩 10 秒会提醒一句，可在设置关掉",
            "训练中自动挂起喝水/称重提醒，练完恢复",
            "练完自动写进系统日历，可在设置打开",
            "结算页可以直接把成绩单发出去，不用先存相册",
            "桌面图标角标显示今天还差几杯水",
            "快捷指令指南补齐全部 Siri 口令"
        ]),
        Release(version: "3.67", date: "11 月 28 日", title: "首页分区", items: [
            "首页从一整块玻璃拆成独立卡片：今日状态、今日训练、本周训练、身体数据、饮水、趋势、建议、心情",
            "「今日训练」不再重复摆七天，周视图交给「本周训练」，标题层级更清楚",
            "卡片圆角、间距统一，滚动时一块一块看得更分明"
        ]),
        Release(version: "3.66", date: "11 月 28 日", title: "生态系统接通", items: [
            "通知按钮：休息到点可「再歇 30 秒」或「开始下一组」，训练提醒直接「现在开始」",
            "统一深链：训练直接开练、饮食直接拍照、身体直接记体重、按名字切计划",
            "锁屏实况显示「第 N 组 · 完成 x/y」，训练中也能看到计划进度",
            "Siri 新增「今天练了几组」「这周练了几次」",
            "系统搜索收录训练计划，搜到就切到那套方案",
            "手表看今天练什么、已记几组，抬手点 +1 组直接补记",
            "运行状态页新增系统搜索 / 手表 / 深链三项自检"
        ]),
        Release(version: "3.65", date: "11 月 28 日", title: "语音、备注与减载", items: [
            "Siri 记一组、开始训练、今天练什么",
            "训练备注与计划组数，结算页可写、详情页可看",
            "固定训练日、目标体重 ETA、计划完成率",
            "减载周、动作库器械筛选、练后拉伸"
        ]),
        Release(version: "3.63", date: "11 月 27 日", title: "安全与整理", items: [
            "应用锁：Face ID / 密码才能进",
            "强度百分比表、停滞与过载预警、自适应热量",
            "数据体检一键修复、饮食批量整理、备份提醒"
        ]),
        Release(version: "3.62", date: "11 月 28 日", title: "八条优化一次做完", items: [
            "训练现场快照：中途退出，重开能接着记，超 12 小时作废",
            "PR 自动比对：每组按估算 1RM 比历史最好，破了弹奖杯",
            "按器械筛计划：设置里勾你有的器械，候选只留能做的",
            "口语份量：半碗、两勺、一小把直接折算克数",
            "食物库 +183 条，总数约 965，整串说法命中更稳",
            "图标切换：疾速 P 原色 / 单色线两套，设置里换",
            "照昨天吃：一键把昨天三餐复制到今天",
            "Spotlight 索引：桌面下拉搜动作和食物，直达对应页"
        ]),
        Release(version: "3.60", date: "11 月 27 日", title: "食物识别对上了", items: [
            "新增 FoodRank 匹配：剥掉 70g、500ml、2 袋再比",
            "整串说法也能命中：乐事原味薯片、蜜雪柠檬水",
            "结果行补碳水、脂肪；认不出就给候选和同类估算",
            "读到但没对上号的字单独列出，点一下填进补充框"
        ]),
        Release(version: "3.58", date: "11 月 26 日", title: "补课与收尾", items: [
            "按动作推荐的热身清单补齐",
            "通知锁屏快捷按钮、全局搜索、补录训练",
            "每周每部位组数、蛋白分布"
        ]),
        Release(version: "3.57", date: "11 月 26 日", title: "八条一起上", items: [
            "深色 / 着色图标、体脂估算、每周每部位组数",
            "全局搜索、补录训练、蛋白分布"
        ]),
        Release(version: "3.56", date: "11 月 25 日", title: "换图标、改名字", items: [
            "软件名从「天才威」改成 Persist",
            "新图标「疾速 P」：玫红到黄、右倾、三道速度线"
        ])
    ]

    var body: some View {
        ZStack {
            AuroraBG()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("更新日志")
                                .font(.tw(24, .heavy))
                                .foregroundStyle(TWColor.ink)
                            Text("从 3.56 到现在，只列看得见的变化")
                                .font(.tw(11.5))
                                .foregroundStyle(TWColor.ink3)
                        }
                        Spacer()
                        Button { dismiss() } label: {
                            Image(systemName: "xmark")
                                .font(.tw(12, .bold))
                                .foregroundStyle(TWColor.ink2)
                                .frame(width: 34, height: 34)
                                .background { Circle().fill(TWColor.glass(0.6)) }
                        }
                        .buttonStyle(.twQuiet)
                    }
                    .padding(.top, 10)

                    ForEach(releases) { r in
                        VStack(alignment: .leading, spacing: 9) {
                            HStack(spacing: 8) {
                                Text(r.version)
                                    .font(.tw(13, .heavy))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4)
                                    .background {
                                        Capsule().fill(LinearGradient(colors: [TWColor.purple, TWColor.violet],
                                                                      startPoint: .leading, endPoint: .trailing))
                                    }
                                Text(r.title)
                                    .font(.tw(14, .bold))
                                    .foregroundStyle(TWColor.ink)
                                Spacer(minLength: 0)
                                Text(r.date)
                                    .font(.tw(10.5))
                                    .foregroundStyle(TWColor.ink3)
                            }

                            VStack(alignment: .leading, spacing: 6) {
                                ForEach(Array(r.items.enumerated()), id: \.offset) { pair in
                                    HStack(alignment: .top, spacing: 7) {
                                        Circle()
                                            .fill(TWColor.purple.opacity(0.5))
                                            .frame(width: 4, height: 4)
                                            .padding(.top, 7)
                                        Text(pair.element)
                                            .font(.tw(12.5))
                                            .foregroundStyle(TWColor.ink2)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                            }
                        }
                        .padding(16)
                        .twGlass()
                    }

                    Text("更早的版本（3.0–3.55）是打地基：饮食识别、训练流程、恢复建议、成就、周报、分享卡、Widget、Live Activity、快捷指令、备份、体检页都是那段时间加的。")
                        .font(.tw(11))
                        .foregroundStyle(TWColor.ink3)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 4)
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 30)
            }
        }
    }
}
