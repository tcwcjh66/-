import Foundation

/// 第三批：把动作库从 200 补到 245。
/// 这一批优先补「同一动作的不同握距 / 节奏 / 单侧 / 器械」，不重复已有名字；
/// 3D 姿态由 MovePoseKind 的关键词自动归类，没有实拍图时仍能出程序化双帧。
let extraMoves245: [MoveItem] = [
    // 胸 +7
    MoveItem(name: "暂停上斜卧推", group: "胸", equipment: "杠铃", cue: "上斜 30°，杠触胸停 2 秒再推", pr: "—", error: "停顿时松肩；用胸口弹起", alt: "上斜杠铃卧推", level: "中级"),
    MoveItem(name: "窄距地板卧推", group: "胸", equipment: "杠铃", cue: "窄握，肘触地即停，练三头与内胸", pr: "—", error: "肘砸地；腕折", alt: "地板卧推", level: "中级"),
    MoveItem(name: "单臂绳索夹胸", group: "胸", equipment: "器械", cue: "单臂从外侧向胸前夹，躯干不转", pr: "—", error: "身体旋转借力；耸肩", alt: "绳索夹胸", level: "中级"),
    MoveItem(name: "上斜俯卧撑", group: "胸", equipment: "自重", cue: "手撑高台，身体一条线，胸触台边", pr: "—", error: "塌腰；只做半程", alt: "俯卧撑", level: "初级"),
    MoveItem(name: "击掌俯卧撑", group: "胸", equipment: "自重", cue: "推起瞬间离手击掌，落地缓冲", pr: "—", error: "腰塌；落地肘锁死", alt: "俯卧撑", level: "高级"),
    MoveItem(name: "弹力带下斜推胸", group: "胸", equipment: "弹力带", cue: "带绕背，向下斜前方推，末端夹胸", pr: "—", error: "含胸耸肩；回放过快", alt: "阻力带推胸", level: "初级"),
    MoveItem(name: "哑铃仰卧飞鸟", group: "胸", equipment: "哑铃", cue: "仰卧，肘微屈画弧，下放到胸线", pr: "—", error: "肘伸太直；下放过低", alt: "哑铃平板飞鸟", level: "初级"),

    // 背 +8
    MoveItem(name: "胸支撑哑铃划船", group: "背", equipment: "哑铃", cue: "胸贴斜凳，双铃拉向髋，肩胛后缩", pr: "—", error: "胸部离垫；耸肩", alt: "双臂哑铃俯身划船", level: "初级"),
    MoveItem(name: "单臂绳索直臂下压", group: "背", equipment: "器械", cue: "单臂伸直，从高位划弧压到髋", pr: "—", error: "屈肘变成三头下压", alt: "绳索直臂下压", level: "中级"),
    MoveItem(name: "宽握坐姿绳索划船", group: "背", equipment: "器械", cue: "宽握，拉向胸骨，肘打开约 45°", pr: "—", error: "后仰借力；耸肩", alt: "坐姿绳索划船", level: "初级"),
    MoveItem(name: "反握引体", group: "背", equipment: "自重", cue: "反手握，沉肩，拉到下巴过杠", pr: "—", error: "摆动借力；半程", alt: "引体向上", level: "中级"),
    MoveItem(name: "史密斯划船", group: "背", equipment: "器械", cue: "俯身拉史密斯杠到小腹，背中立", pr: "—", error: "弓背；杠离腿", alt: "杠铃划船", level: "初级"),
    MoveItem(name: "壶铃单臂划船", group: "背", equipment: "哑铃", cue: "单手持壶铃，肘贴身体拉向髋", pr: "—", error: "身体旋转；耸肩", alt: "单臂哑铃划船", level: "中级"),
    MoveItem(name: "绳索耸肩", group: "背", equipment: "器械", cue: "低位绳索，双肩向上耸，顶端停 1 秒", pr: "—", error: "绕肩；用手臂提", alt: "杠铃耸肩", level: "初级"),
    MoveItem(name: "俯身杠铃反向飞鸟", group: "背", equipment: "杠铃", cue: "俯身，宽握空杆或轻杠，向后打开", pr: "—", error: "弓背；耸肩", alt: "俯身反向飞鸟", level: "中级"),

    // 腿 +10
    MoveItem(name: "暂停高脚杯深蹲", group: "腿", equipment: "哑铃", cue: "抱铃蹲底停 2 秒，膝对脚尖", pr: "—", error: "底部放松；膝内扣", alt: "高脚杯深蹲", level: "中级"),
    MoveItem(name: "单腿罗马尼亚硬拉", group: "腿", equipment: "哑铃", cue: "单脚站，屈髋后推，背中立", pr: "—", error: "弓腰；髋外翻", alt: "哑铃罗马尼亚硬拉", level: "中级"),
    MoveItem(name: "窄距腿举", group: "腿", equipment: "器械", cue: "双脚窄站距，蹬到腿伸但不锁死", pr: "—", error: "膝内扣；腰离垫", alt: "腿举", level: "中级"),
    MoveItem(name: "史密斯反向箭步蹲", group: "腿", equipment: "器械", cue: "后脚撤步，前脚掌发力，膝对脚尖", pr: "—", error: "前膝内扣；步距太小", alt: "反向箭步蹲", level: "中级"),
    MoveItem(name: "哑铃侧抬腿", group: "腿", equipment: "哑铃", cue: "侧卧，顶侧腿向上抬，控制下放", pr: "—", error: "身体滚动；用惯性", alt: "髋外展", level: "初级"),
    MoveItem(name: "单腿臀桥", group: "腿", equipment: "自重", cue: "单脚踩地，髋顶起，顶峰夹臀", pr: "—", error: "腰椎过伸；幅度不足", alt: "臀桥", level: "初级"),
    MoveItem(name: "站姿腿弯举", group: "腿", equipment: "器械", cue: "单腿站姿，向后屈膝，控制回放", pr: "—", error: "甩腿；骨盆前倾", alt: "腿弯举", level: "中级"),
    MoveItem(name: "坐姿腿弯举", group: "腿", equipment: "器械", cue: "坐姿，双腿向后屈膝，顶端停 1 秒", pr: "—", error: "臀部离垫；甩腿", alt: "腿弯举", level: "中级"),
    MoveItem(name: "单腿腿举提踵", group: "腿", equipment: "器械", cue: "单脚前掌踩板，蹬到脚尖，慢放", pr: "—", error: "幅度短；膝盖锁死", alt: "腿举提踵", level: "中级"),
    MoveItem(name: "弹力带侧向走", group: "腿", equipment: "弹力带", cue: "带套膝上，半蹲侧向走，膝不内扣", pr: "—", error: "站太直；膝内扣", alt: "髋外展", level: "初级"),

    // 肩 +7
    MoveItem(name: "绳索俯身飞鸟", group: "肩", equipment: "器械", cue: "俯身，低位绳索向两侧打开，肘微屈", pr: "—", error: "耸肩；用惯性", alt: "俯身反向飞鸟", level: "中级"),
    MoveItem(name: "单臂绳索侧平举", group: "肩", equipment: "器械", cue: "单臂低位绳索，抬到肩高，躯干不侧倾", pr: "—", error: "身体侧倾借力；耸肩", alt: "绳索侧平举", level: "中级"),
    MoveItem(name: "器械侧平举", group: "肩", equipment: "器械", cue: "坐姿器械，肘贴垫向两侧抬，停 1 秒", pr: "—", error: "耸肩；甩起", alt: "侧平举", level: "初级"),
    MoveItem(name: "哑铃交替推举", group: "肩", equipment: "哑铃", cue: "坐姿，双铃交替推过头，核心收紧", pr: "—", error: "身体侧倾；肘外张", alt: "哑铃肩上推举", level: "中级"),
    MoveItem(name: "壶铃推举", group: "肩", equipment: "哑铃", cue: "单手持壶铃，推过头，手腕中立", pr: "—", error: "身体侧倾；推偏前", alt: "单臂哑铃推举", level: "中级"),
    MoveItem(name: "单臂器械肩推", group: "肩", equipment: "器械", cue: "单臂推器械把手，背贴垫，不锁死", pr: "—", error: "腰离垫；耸肩", alt: "器械肩推", level: "初级"),
    MoveItem(name: "俯身杠铃耸肩", group: "肩", equipment: "杠铃", cue: "俯身，杠在膝前，只做耸肩", pr: "—", error: "弓背；绕肩", alt: "杠铃耸肩", level: "中级"),

    // 手臂 +7
    MoveItem(name: "哑铃交替弯举", group: "手臂", equipment: "哑铃", cue: "双铃交替弯举，肘固定，顶峰停 1 秒", pr: "—", error: "甩腰；肘前移", alt: "哑铃二头弯举", level: "初级"),
    MoveItem(name: "牧师椅杠铃弯举", group: "手臂", equipment: "杠铃", cue: "上臂贴垫，杠铃弯举，控制下放", pr: "—", error: "肘离垫；下放过快", alt: "牧师椅弯举", level: "中级"),
    MoveItem(name: "直杆绳索弯举", group: "手臂", equipment: "器械", cue: "直杆低位滑轮，肘固定，弯举到胸前", pr: "—", error: "肘前移；身体后仰", alt: "杠铃弯举", level: "初级"),
    MoveItem(name: "仰卧杠铃臂屈伸", group: "手臂", equipment: "杠铃", cue: "仰卧，杠下放到额头，肘固定", pr: "—", error: "肘外张；下放过深", alt: "仰卧臂屈伸", level: "中级"),
    MoveItem(name: "单臂绳索过顶臂屈伸", group: "手臂", equipment: "器械", cue: "背对滑轮，单臂过头伸直，肘固定", pr: "—", error: "肘外张；腰过伸", alt: "绳索过顶臂屈伸", level: "中级"),
    MoveItem(name: "窄距杠铃卧推", group: "手臂", equipment: "杠铃", cue: "窄握，肘贴身体，推起不锁死", pr: "—", error: "握太窄压腕；肘外张", alt: "窄距卧推", level: "中级"),
    MoveItem(name: "反握绳索下压", group: "手臂", equipment: "器械", cue: "反握直杆，肘固定，压到手臂伸直", pr: "—", error: "腕下垂；肘外张", alt: "直杆绳索下压", level: "初级"),

    // 核心 +6
    MoveItem(name: "平板支撑交替抬腿", group: "核心", equipment: "自重", cue: "平板支撑，交替抬腿，骨盆不旋转", pr: "—", error: "塌腰；抬腿过高", alt: "平板支撑", level: "中级"),
    MoveItem(name: "前臂侧支撑", group: "核心", equipment: "自重", cue: "前臂撑地，身体一条线，髋不下沉", pr: "—", error: "下沉；肩前伸", alt: "侧平板", level: "初级"),
    MoveItem(name: "药球砸地", group: "核心", equipment: "自重", cue: "抱药球过顶，屈髋砸地，核心收紧", pr: "—", error: "弓背；只用手臂", alt: "俄罗斯转体", level: "中级"),
    MoveItem(name: "农夫行走", group: "核心", equipment: "哑铃", cue: "双手提铃，躯干直立，走 20 米", pr: "—", error: "含胸；步幅太小", alt: "负重侧屈", level: "初级"),
    MoveItem(name: "绳索站姿卷腹", group: "核心", equipment: "器械", cue: "站姿，绳索在头侧，屈腹向下卷", pr: "—", error: "用手臂拉；髋后坐", alt: "绳索卷腹", level: "中级"),
    MoveItem(name: "单臂农夫行走", group: "核心", equipment: "哑铃", cue: "单手提铃，抗侧屈，走 20 米换手", pr: "—", error: "身体侧倾；耸肩", alt: "农夫行走", level: "中级"),
]
