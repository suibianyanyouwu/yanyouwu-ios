//
//  GameCatalog.swift
//  八个游戏分区 + 《毛泽东选集》的静态资料：名称、简介、示例问题、主题色、首页随机语句。
//  文案与 Android 版 web/index.html 的 GAME_META / LIB_DESC / MAO_QUOTES 保持一致。
//

import SwiftUI

struct GameInfo: Identifiable, Hashable, Sendable {
    let key: String
    let label: String       // 完整名，如「崩坏：星穹铁道」
    let short: String       // 标签 / 抽屉用短名，如「星穹铁道」
    let desc: String
    let examples: [String]
    let accentLight: UInt32
    let accentDark: UInt32

    var id: String { key }
    var iconName: String { "game-\(key)" }

    /// 跟随明暗模式的主题色（浅色下取深色保证文字对比度，深色下取亮色）
    var accent: Color { Color(light: accentLight, dark: accentDark) }
}

enum GameCatalog {
    /// 八款游戏（抽屉分区顺序）
    static let order: [String] = ["warframe", "genshin", "hsr", "wuthering", "isaac", "lobotomy", "ruina", "limbus"]

    /// 图书馆分区顺序：八款游戏 + 毛泽东选集
    static let libraryOrder: [String] = order + ["maoxuan"]

    private static let libraryDesc: [String: String] = [
        "warframe": "战甲、武器、MOD、任务与资源",
        "genshin": "角色、武器、圣遗物与培养材料",
        "hsr": "角色、光锥、遗器与模拟宇宙",
        "wuthering": "共鸣者、武器与声骸搭配",
        "isaac": "道具、饰品、卡牌与解锁条件",
        "lobotomy": "异想体、E.G.O 与部门管理",
        "ruina": "司书、书页与楼层接待",
        "limbus": "罪人、人格与 E.G.O",
        "maoxuan": "第一至五卷 · 229 篇文章、讲话与书信 · 每篇可按节阅读"
    ]

    /// 九大分区（八款游戏 + 毛选）
    static let library: [GameInfo] = [
        GameInfo(key: "warframe", label: "星际战甲", short: "星际战甲",
                 desc: "战甲、武器、MOD、任务与资源——《星际战甲》图书馆里能查到的，都可以在这个分区直接问。",
                 examples: ["星际战甲：Excalibur 怎么获得？", "星际战甲：钢铁之路怎么解锁？", "星际战甲：赤毒玄骸怎么处理？", "星际战甲：Saryn Prime 的护甲和能量是多少？"],
                 accentLight: 0x8A5A12, accentDark: 0xEAC584),
        GameInfo(key: "genshin", label: "原神", short: "原神",
                 desc: "角色、武器、圣遗物与培养材料——《原神》图书馆，示例问题都来自提瓦特。",
                 examples: ["原神：芙宁娜怎么配队？", "原神：雷电将军的圣遗物怎么搭配？", "原神：胡桃用什么武器？", "原神：钟离的护盾怎么算？"],
                 accentLight: 0x14738F, accentDark: 0x6FD1E3),
        GameInfo(key: "hsr", label: "崩坏：星穹铁道", short: "星穹铁道",
                 desc: "角色、光锥、遗器与模拟宇宙——《崩坏：星穹铁道》图书馆，星海列车上的问题都在这。",
                 examples: ["星穹铁道：流萤怎么培养？", "星穹铁道：黄泉的技能是什么？", "星穹铁道：知更鸟的遗器怎么选？", "星穹铁道：命途有哪些？"],
                 accentLight: 0x5B45B8, accentDark: 0xB9A4FF),
        GameInfo(key: "wuthering", label: "鸣潮", short: "鸣潮",
                 desc: "共鸣者、武器与声骸搭配——《鸣潮》图书馆，漂泊者旅途中的问题都在这。",
                 examples: ["鸣潮：今汐的声骸怎么搭配？", "鸣潮：长离怎么培养？", "鸣潮：声骸系统怎么玩？"],
                 accentLight: 0x2B62C4, accentDark: 0x8AB6FF),
        GameInfo(key: "isaac", label: "以撒的结合", short: "以撒的结合",
                 desc: "道具、饰品、卡牌与解锁条件——《以撒的结合》图书馆，地下室里的问题都在这。",
                 examples: ["以撒的结合：妈刀怎么解锁？", "以撒的结合：圣心有什么效果？", "以撒的结合：硫磺火怎么获得？", "以撒的结合：抹大拉怎么解锁？"],
                 accentLight: 0xB23A4A, accentDark: 0xF39AA3),
        GameInfo(key: "lobotomy", label: "脑叶公司", short: "脑叶公司",
                 desc: "异想体、E.G.O 与部门管理——《脑叶公司》图书馆，主管的问题都在这。",
                 examples: ["脑叶公司：一无所有怎么管理？", "脑叶公司：白夜的出逃条件是什么？", "脑叶公司：E.G.O 武器怎么获得？", "脑叶公司：考验怎么应对？"],
                 accentLight: 0x1E8A54, accentDark: 0x63C98F),
        GameInfo(key: "ruina", label: "废墟图书馆", short: "废墟图书馆",
                 desc: "司书、书页与楼层接待——《废墟图书馆》图书馆，图书馆里的问题都在这。",
                 examples: ["废墟图书馆：司书怎么配卡组？", "废墟图书馆：异想体书页怎么用？", "废墟图书馆：接待战怎么打？", "废墟图书馆：情感等级怎么提升？"],
                 accentLight: 0x157F76, accentDark: 0x4FC6B8),
        GameInfo(key: "limbus", label: "边狱巴士", short: "边狱巴士",
                 desc: "罪人、人格与 E.G.O——《边狱巴士》（Limbus Company）图书馆，巴士上的问题都在这。",
                 examples: ["边狱巴士：辛克莱怎么培养？", "边狱巴士：人格怎么获取？", "边狱巴士：镜像迷宫怎么打？", "边狱巴士：E.G.O 怎么搭配？"],
                 accentLight: 0xB84A36, accentDark: 0xE2705F),
        GameInfo(key: "maoxuan", label: "毛泽东选集", short: "毛泽东选集",
                 desc: "《毛泽东选集》第一至第五卷全文——收录 229 篇文章、讲话与书信，按篇名或正文关键词提问。",
                 examples: ["毛选：实践论讲了什么？", "毛选：论持久战的核心观点是什么？", "毛选：为人民服务的中心思想是什么？", "毛选：星星之火，可以燎原的主题是什么？"],
                 accentLight: 0xB03127, accentDark: 0xF08A7A),
    ]

    /// 八款游戏（不含毛选）
    static let all: [GameInfo] = Array(library.prefix(order.count))

    private static let index: [String: GameInfo] = Dictionary(uniqueKeysWithValues: library.map { ($0.key, $0) })

    static func info(_ key: String?) -> GameInfo? {
        guard let key else { return nil }
        return index[key]
    }

    static func label(_ key: String) -> String {
        index[key]?.label ?? key
    }

    static func libraryDescription(_ key: String) -> String? {
        libraryDesc[key]
    }

    static let defaultExamples: [String] = [
        "原神：芙宁娜怎么配队？",
        "星穹铁道：流萤怎么培养？",
        "鸣潮：今汐的声骸怎么搭配？",
        "以撒的结合：妈刀怎么解锁？",
        "星际战甲：Excalibur 怎么获得？",
        "脑叶公司：一无所有怎么管理？",
        "废墟图书馆：异想体书页怎么用？",
        "边狱巴士：人格怎么获取？",
        "毛选：实践论讲了什么？"
    ]

    static let talkExamples: [String] = [
        "今天有点累，陪我聊聊？",
        "给我讲个冷笑话",
        "推荐一款适合放松的游戏？",
        "你觉得玩游戏最重要的是什么？"
    ]

    /// 首页随机语句（与 Web 端 MAO_QUOTES 相同 31 句）
    static let quotes: [MaoQuote] = [
        MaoQuote(text: "星星之火，可以燎原。", source: "星星之火，可以燎原"),
        MaoQuote(text: "没有调查，没有发言权。", source: "反对本本主义"),
        MaoQuote(text: "枪杆子里面出政权。", source: "战争和战略问题"),
        MaoQuote(text: "一切反动派都是纸老虎。", source: "和美国记者安娜·路易斯·斯特朗的谈话"),
        MaoQuote(text: "人固有一死，或重于泰山，或轻于鸿毛。", source: "为人民服务"),
        MaoQuote(text: "下定决心，不怕牺牲，排除万难，去争取胜利。", source: "愚公移山"),
        MaoQuote(text: "政策和策略是党的生命。", source: "关于情况的通报"),
        MaoQuote(text: "前途是光明的，道路是曲折的。", source: "关于重庆谈判"),
        MaoQuote(text: "群众是真正的英雄。", source: "《农村调查》的序言和跋"),
        MaoQuote(text: "人民，只有人民，才是创造世界历史的动力。", source: "论联合政府"),
        MaoQuote(text: "全心全意地为人民服务。", source: "论联合政府"),
        MaoQuote(text: "夺取全国胜利，这只是万里长征走完了第一步。", source: "在中国共产党第七届中央委员会第二次全体会议上的报告"),
        MaoQuote(text: "务必使同志们继续地保持谦虚、谨慎、不骄、不躁的作风。", source: "在中国共产党第七届中央委员会第二次全体会议上的报告"),
        MaoQuote(text: "我们不但善于破坏一个旧世界，我们还将善于建设一个新世界。", source: "在中国共产党第七届中央委员会第二次全体会议上的报告"),
        MaoQuote(text: "凡是反动的东西，你不打，他就不倒。", source: "抗日战争胜利后的时局和我们的方针"),
        MaoQuote(text: "决定战争胜败的是人民，而不是一两件新式武器。", source: "和美国记者安娜·路易斯·斯特朗的谈话"),
        MaoQuote(text: "真正的铜墙铁壁是什么？是群众，是千百万真心实意地拥护革命的群众。", source: "关心群众生活，注意工作方法"),
        MaoQuote(text: "在战略上我们要藐视一切敌人，在战术上我们要重视一切敌人。", source: "一切反动派都是纸老虎"),
        MaoQuote(text: "长期共存，互相监督。", source: "论十大关系"),
        MaoQuote(text: "百花齐放，百家争鸣。", source: "关于正确处理人民内部矛盾的问题"),
        MaoQuote(text: "中国人从此站立起来了。", source: "中国人民站起来了"),
        MaoQuote(text: "从群众中来，到群众中去。", source: "关于领导方法的若干问题"),
        MaoQuote(text: "我们都是来自五湖四海，为了一个共同的革命目标，走到一起来了。", source: "为人民服务"),
        MaoQuote(text: "长征是宣言书，长征是宣传队，长征是播种机。", source: "论反对日本帝国主义的策略"),
        MaoQuote(text: "中国共产党是全中国人民的领导核心。", source: "中国共产党是全中国人民的领导核心"),
        MaoQuote(text: "领导我们事业的核心力量是中国共产党，指导我们思想的理论基础是马克思列宁主义。", source: "为建设一个伟大的社会主义国家而奋斗"),
        MaoQuote(text: "伤其十指不如断其一指。", source: "中国革命战争的战略问题"),
        MaoQuote(text: "兵民是胜利之本。", source: "论持久战"),
        MaoQuote(text: "惩前毖后，治病救人。", source: "关于正确处理人民内部矛盾的问题"),
        MaoQuote(text: "团结——批评——团结。", source: "关于正确处理人民内部矛盾的问题"),
        MaoQuote(text: "没有文化的军队是愚蠢的军队，而愚蠢的军队是不能战胜敌人的。", source: "文化工作中的统一战线")
    ]
}
