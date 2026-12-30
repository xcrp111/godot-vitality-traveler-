-- Opportunity.lua — 机遇系统：遗弃村落 / 不期而遇 / 得偿所愿 / 命运岔口
--
-- 纯逻辑模块：不 require 任何其它脚本，所有对外部世界的改动都通过 ctx.hooks 回调注入，
-- 这样 dev/DevActMap.lua 可以用桩函数把整张表跑一遍，不需要启动运行时。
--
-- ---------------------------------------------------------------- 数值依据
-- 全部换算都从 Config.lua 的现有价格表反推，不拍脑袋（详见 dev/ACT_MAP.md）：
--   1 单位 = 一次标准战斗房 ≈ 12 银币 + 1 次三选一
--   1% 最大生命 ≈ 0.36 银币        （小药 12 银币/33%，大药 24 银币/66%）
--   1 个强化品质档 ≈ 22 银币        （白 24 / 蓝 40 / 紫 64 / 金 115）
--   局外 1 金币 ≈ 1 经验            （12000 步 = 533 金币 + 533 经验）
--
-- ---------------------------------------------------------------- 地图上只放两个节点
-- 原来四种机遇房（村 / 遇 / 愿 / 机）挤在 4×4 的地图上太占格子，也把「选择」稀释了。
-- 现在地图上只留两种，各自承担一种明确的决策：
--   不期而遇 有选择 有代价 → 决策
--   得偿所愿 有选择 无风险 → 保底
-- 另外两种不再占地图格子，但玩法一点没丢：
--   遗弃村落 → 清完战斗房后 12% 概率「路过」，白拿一份小惊喜（RollVillageDrop）
--   命运岔口 → 得偿所愿的第五个方向「搏」，把赌局收进玩家自己按下的按钮里
--
-- 预算上限（CAP）仍按四种分开记：村落和命运虽然不占地图，但产出量级不一样，
-- dev/DevActMap.lua 会逐条断言，改数值时改这里就够。

local Opportunity = {}

-- ---------------------------------------------------------------- 节点类型
Opportunity.KINDS = {
    encounter = {
        name = "不期而遇", icon = "遇", color = { 255, 209, 102, 255 }, mapNode = true,
        desc = "二选一：一边先付代价，一边稳当收下。",
    },
    wish = {
        name = "得偿所愿", icon = "愿", color = { 76, 201, 240, 255 }, mapNode = true,
        desc = "选方向，不选具体：永远拿得到你想要的类别；也可以赌一把。",
    },
    village = {
        name = "遗弃村落", icon = "村", color = { 126, 231, 135, 255 }, mapNode = false,
        desc = "清完战斗房后路过，白拿一份，不占地图格子。",
    },
    chance = {
        name = "命运岔口", icon = "机", color = { 190, 140, 255, 255 }, mapNode = false,
        desc = "得偿所愿里那个「搏」背后的牌桌。",
    },
}

Opportunity.KIND_ORDER = { "encounter", "wish", "village", "chance" }
-- 会出现在地图上的节点类型（ActMap.CheckLayer 与渲染以此为准）
Opportunity.MAP_KINDS = { "encounter", "wish" }
Opportunity.MAP_KIND_SET = { encounter = true, wish = true }

-- ---------------------------------------------------------------- 预算上限
-- 每条都是「单次结算」的上限，不是总和。
Opportunity.CAP = {
    village = {
        silver = 20, buff = 0, gold = 20, exp = 10,
        healPct = 0.25, shieldPct = 0.30, item = 1, intel = 1, nextElite = 0,
    },
    encounter = {
        silver = 50, buff = 1, gold = 25, exp = 15,
        healPct = 0.45, shieldPct = 0.30, item = 1, intel = 1, nextElite = 1,
    },
    wish = {
        silver = 40, buff = 1, gold = 30, exp = 30,
        healPct = 0.50, shieldPct = 0.30, item = 1, intel = 0, nextElite = 0,
    },
    chance = {
        silver = 60, buff = 1, gold = 30, exp = 20,
        healPct = 0.35, shieldPct = 0.30, item = 1, intel = 0, nextElite = 0,
    },
}

-- 代价上限：不管哪个节点，单次最多让你吐这么多
Opportunity.CAP_COST = {
    silver = 80,
    hpPct = 0.35,
    item = 1,
    stepRisk = 1,
    -- 跳层代价：单次最多把下一层的精英数推 +1（与 ActMap.NEXT_RULES 的 eliteBonus 同一把尺子）
    nextElite = 1,
}

-- 命运岔口的「大凶」地板：生命低于这个比例时，大凶自动降级成小凶
Opportunity.LOSS_HP_FLOOR = 0.25
-- 银币不够赔时改成扣血，但扣血上限就是这个比例
Opportunity.LOSS_HP_CAP = 0.15
-- 前几关不刷命运岔口（新手期不给赌）
Opportunity.CHANCE_MIN_LEVEL = 6

-- ---------------------------------------------------------------- 机遇池
-- 每条：{ id, kind, weight, minLevel?, cond?, title, text, options = { {label, desc?, cost?, gain?, minLevel?, enabled?} } }
--   cost / gain 的字段：silver 银币、gold 局外金币、exp 局外经验、healPct 回血、
--   hpPct 按最大生命扣血、shieldPct 按护盾上限加盾、buff 品质（"white"/"blue"/"purple"/"gold"）、
--   item 道具数、intel 揭示地图、reroll 免费重随次数、stepRisk 本层后续强度 +1 档
Opportunity.DEFS = {
    -- ============================================================ 遗弃村落（无代价）
    {
        id = "v_purse", kind = "village", weight = 16, minLevel = 1,
        title = "被摸过的钱袋",
        text = "袋口翻着，大的都被人拿走了，剩下的一把碎银还在。",
        options = {
            { label = "倒进自己袋里", gain = { silver = 8, exp = 5 } },
        },
    },
    {
        id = "v_echo", kind = "village", weight = 12, minLevel = 1,
        title = "会回声的走廊",
        text = "你每走一步，前面都先响一声——像有人在替你探路。",
        options = {
            { label = "跟着回声走", gain = { intel = 1, silver = 3 } },
        },
    },
    {
        id = "v_coin", kind = "village", weight = 28, minLevel = 1,
        title = "遗弃的补给箱",
        text = "路边的箱子上还挂着褪色的标签，一直没人来取。",
        options = {
            { label = "打开箱子", gain = { silver = 15 } },
        },
    },
    {
        id = "v_heal", kind = "village", weight = 24, minLevel = 1,
        title = "尚有余温的营火",
        text = "有人刚走，灰烬底下还压着炭火。",
        cond = function(ctx) return ctx.state.hp <= ctx.state.maxHp * 0.70 end,
        options = {
            { label = "坐下来烤一会", gain = { healPct = 0.20 } },
        },
    },
    {
        id = "v_shield", kind = "village", weight = 16, minLevel = 1,
        title = "墙缝里的菌丝",
        text = "菌丝在墙缝里织成一层膜，摸上去像冷的皮革。",
        options = {
            { label = "撕一层裹在身上", gain = { shieldPct = 0.30 } },
        },
    },
    {
        id = "v_exp", kind = "village", weight = 14, minLevel = 1,
        title = "旅行者的笔记",
        text = "十几页潦草的字，最后一行只写了半句。",
        options = {
            { label = "收进背包", gain = { exp = 8 } },
        },
    },
    {
        id = "v_item", kind = "village", weight = 10, minLevel = 1,
        title = "没锁的药柜",
        text = "柜门半开，里面还剩一支没摔碎的针剂。",
        cond = function(ctx) return ctx.hooks.addItem ~= nil end,
        options = {
            { label = "拿走它", gain = { item = 1 } },
        },
    },
    {
        id = "v_intel", kind = "village", weight = 10, minLevel = 1,
        title = "看门人的登记册",
        text = "纸页上记着每个房间什么时候熄灯。",
        options = {
            { label = "抄下来", gain = { intel = 1, silver = 5 } },
        },
    },

    -- ============================================================ 不期而遇（有选择、有代价）
    {
        id = "e_blood", kind = "encounter", weight = 18, minLevel = 1,
        title = "血与利的岔路",
        text = "一株会说话的菌丝缠在断剑上：「给我点热的，我给你点好的。」",
        options = {
            {
                label = "割开手掌", desc = "失去 30% 生命，换一个金色强化",
                cost = { hpPct = 0.30 }, gain = { buff = "gold" },
                enabled = function(ctx) return ctx.state.hp > ctx.state.maxHp * 0.50 end,
            },
            {
                label = "绕开它", desc = "恢复 40% 生命",
                gain = { healPct = 0.40 },
            },
        },
    },
    {
        id = "e_march", kind = "encounter", weight = 16, minLevel = 1,
        title = "绕远的路",
        text = "前面塌了半边，两边各有一条能走的路。",
        options = {
            {
                label = "翻过废墟", desc = "+45 银币，但本层后面所有房间更硬",
                gain = { silver = 45, stepRisk = 1 },
            },
            {
                label = "沿着排水沟走", desc = "+15 银币",
                gain = { silver = 15 },
            },
        },
    },
    -- ★ 记账人 · 第一次（节拍 1/4，第 ~10% 层必现，不进随机池）
    -- 三条相遇（e_peddler / e_toll / e_debt）是同一个人，靠 ctx.state.marks.jizhang 串起来。
    -- 数值一个字没改：60→紫、40→金、70→金，只是文案里的人认识你。
    {
        id = "e_peddler", kind = "encounter", weight = 16, minLevel = 3, beatOnly = true,
        title = "半张脸的商人",
        text = "他把货摊开在路灯下，价签是用血写的。能看清他脸的人不多——右边那半张，一直在暗处。",
        options = {
            {
                label = "付 60 银币", desc = "换一个保底紫色的强化",
                cost = { silver = 60 }, gain = { buff = "purple" },
                enabled = function(ctx) return ctx.state.silver >= 60 end,
                mark = { key = "jizhang", value = "paid" },
            },
            {
                label = "只要他递来的碎银", desc = "+12 银币",
                gain = { silver = 12 },
                mark = { key = "jizhang", value = "refused" },
            },
            -- 2026-12-30 记账人第三选项（第一次）：只问一句，不拿东西
            {
                label = "问他：账记给谁看", desc = "不收东西，只问一句（+3 可分配经验）",
                gain = { exp = 3 },
                mark = { key = "jizhangAsked", value = "yes" },
            },
        },
    },
    {
        id = "e_rumor", kind = "encounter", weight = 14, minLevel = 1,
        title = "墙上的刻痕",
        text = "有人在这里数过房间，一道刻痕一间。刻痕尽头的暗巷里似乎还反着光。",
        options = {
            {
                label = "循着刻痕走进暗巷", desc = "+30 银币，但失去 15% 生命",
                gain = { silver = 30 }, cost = { hpPct = 0.15 },
                enabled = function(ctx) return ctx.state.hp > ctx.state.maxHp * 0.30 end,
            },
            {
                label = "把刻痕抄下来", desc = "揭示本层所有房间 + 1 次免费重随",
                gain = { intel = 1, reroll = 1 },
            },
        },
    },
    {
        id = "e_potion", kind = "encounter", weight = 14, minLevel = 2,
        title = "摔碎的药箱",
        text = "药水淌了一地，只有底下一层还是好的。",
        options = {
            {
                label = "交出 1 个道具", desc = "换一个蓝色强化",
                cost = { item = 1 }, gain = { buff = "blue" },
                enabled = function(ctx) return ctx.state.items > 0 end,
            },
            {
                label = "把剩下的刮起来", desc = "+18 银币",
                gain = { silver = 18 },
            },
        },
    },
    -- ★ 记账人 · 第三次（节拍 3/4，第 ~55% 层必现）：摊牌
    -- 那句「可你没来过这」本来就是「有人一直记着你」的钩子，现在它真的指向前两次。
    {
        id = "e_debt", kind = "encounter", weight = 12, minLevel = 4, beatOnly = true,
        title = "写着你名字的欠条",
        text = function(ctx)
            local m = Opportunity.MarkGet(ctx, "jizhang")
            if m == "paid" then
                return "借据上的笔迹和你一模一样，可你没来过这。记数的那一行已经划掉了——是他替你划的。"
            elseif m == "refused" then
                return "借据上的笔迹和你一模一样，可你没来过这。底下多了一行小字：「利息按他自己的规矩算」。"
            elseif m == "cheated" then
                return "借据上的笔迹和你一模一样，可你没来过这。纸角是裂的——你撕过一张，这是第二张。"
            end
            return "借据上的笔迹和你一模一样，可你没来过这。"
        end,
        options = {
            {
                label = "还债", desc = "付 70 银币，换一个金色强化",
                cost = { silver = 70 }, gain = { buff = "gold" },
                enabled = function(ctx) return ctx.state.silver >= 70 end,
                mark = { key = "jizhang", value = "paid" },
            },
            {
                label = "撕掉它", desc = "+10 银币",
                gain = { silver = 10 },
                mark = { key = "jizhang", value = "cheated" },
            },
            -- 2026-12-30 记账人第三选项：前两次付过/赊过（记着你的人情）才出现
            {
                label = "翻到第一页", desc = "付 35 银币，换一个紫色强化",
                cost = { silver = 35 }, gain = { buff = "purple" },
                enabled = function(ctx) return ctx.state.silver >= 35 end,
                cond = function(ctx)
                    local m = Opportunity.MarkGet(ctx, "jizhang")
                    return m == "paid" or m == "owed"
                end,
                mark = { key = "jizhang", value = "paid" },
            },
        },
    },

    -- 2026-11-11 补的几条：把「扣银币」当成真正的代价来用。
    -- 原来不期而遇的代价只有扣血 / 交道具 / 本层变难，银币只是收益，从不心疼。
    -- 现在玩家可以主动亏钱换强化或保命，「钱该花在哪」才成了一个决策。
    -- ★ 记账人 · 第二次（节拍 2/4，第 24%~40% 层之间随机一次必现）
    -- 价钱没变（还是 40），变的是他记不记得你。
    {
        id = "e_toll", kind = "encounter", weight = 12, minLevel = 5, beatOnly = true,
        title = "还是那根横杆",
        text = function(ctx)
            local m = Opportunity.MarkGet(ctx, "jizhang")
            if m == "paid" then
                return "横杆放了下来。他认出你了，冲你点了下头，价目牌没换——还是上次那个数。"
            elseif m == "refused" then
                return "横杆放了下来。他认出你了，把价目牌翻了个面，背面还有一行小字。"
            elseif m == "cheated" then
                return "横杆还立着。他没抬头，只是把凳子往路中间挪了半尺。"
            end
            return "两个人和一根横杆，价钱写在木板上，风吹得它一晃一晃。"
        end,
        options = {
            {
                label = "交 40 银币", desc = "买个平安，换一个金色强化",
                cost = { silver = 40 }, gain = { buff = "gold" },
                enabled = function(ctx) return ctx.state.silver >= 40 end,
                mark = { key = "jizhang", value = "paid" },
            },
            {
                label = "硬闯过去", desc = "+15 银币，但失去 20% 生命",
                gain = { silver = 15 }, cost = { hpPct = 0.20 },
                enabled = function(ctx) return ctx.state.hp > ctx.state.maxHp * 0.35 end,
                mark = { key = "jizhang", value = "refused" },
            },
            -- 2026-12-30 记账人第三选项：他记得你时才出现——赊一次账
            {
                label = "赊一次账", desc = "先拿一个蓝色强化，本层后面会更凶",
                cost = { stepRisk = 1 }, gain = { buff = "blue" },
                cond = function(ctx) return Opportunity.MarkGet(ctx, "jizhang") ~= nil end,
                mark = { key = "jizhang", value = "owed" },
            },
        },
    },
    {
        id = "e_broker", kind = "encounter", weight = 12, minLevel = 4,
        title = "只收实物",
        text = "柜台后面的人不看银币，只指了指你腰上的东西。",
        options = {
            {
                label = "当掉 1 个道具", desc = "换 45 银币",
                cost = { item = 1 }, gain = { silver = 45 },
                enabled = function(ctx) return ctx.state.items > 0 end,
            },
            {
                label = "问他能不能赊账", desc = "+10 银币",
                gain = { silver = 10 },
            },
        },
    },
    {
        id = "e_purse", kind = "encounter", weight = 12, minLevel = 6,
        title = "押上你的钱袋",
        text = "「猜硬币，猜中就翻倍。」他自己先笑了。",
        options = {
            {
                label = "押上", desc = "一半翻倍（+58），一半落空（-22）",
                rollId = "c_purse",
                enabled = function(ctx) return ctx.state.silver >= 25 end,
            },
            {
                label = "不押", desc = "+10 银币（他给的封口费）",
                gain = { silver = 10 },
            },
        },
    },
    {
        id = "e_hounds", kind = "encounter", weight = 12, minLevel = 3,
        title = "循着味道来的",
        text = "它们不叫，只是低着身子一点点围过来。",
        options = {
            {
                label = "丢下 25 银币引开", desc = "换出本层所有房间",
                cost = { silver = 25 }, gain = { intel = 1, silver = 5 },
                enabled = function(ctx) return ctx.state.silver >= 25 end,
            },
            {
                label = "从它们中间冲过去", desc = "+40 银币，但失去 15% 生命",
                gain = { silver = 40 }, cost = { hpPct = 0.15 },
                enabled = function(ctx) return ctx.state.hp > ctx.state.maxHp * 0.30 end,
            },
        },
    },
    {
        id = "e_altar", kind = "encounter", weight = 10, minLevel = 4,
        title = "血偿的祭坛",
        text = "石槽里的东西早干了，磨盘却还在等。",
        options = {
            {
                label = "献 15% 生命", desc = "+35 银币 和一个蓝色强化",
                cost = { hpPct = 0.15 }, gain = { silver = 35, buff = "blue" },
                enabled = function(ctx) return ctx.state.hp > ctx.state.maxHp * 0.40 end,
            },
            {
                label = "塞 50 银币进去", desc = "回复 45% 生命",
                cost = { silver = 50 }, gain = { healPct = 0.45 },
                enabled = function(ctx) return ctx.state.silver >= 50 end,
            },
        },
    },

    -- ============================================================ 得偿所愿（选方向）
    -- 只给「方向」不给「具体物品」：所以不会出现「抽到没用的金色」这种挫败
    {
        id = "w_wish", kind = "wish", weight = 100, minLevel = 1,
        title = "得偿所愿",
        text = "井底浮起一枚旧钱币，水面上映出你想要的东西。",
        options = {
            {
                label = "财", desc = "+35 银币",
                gain = { silver = 35 }, minLevel = 8,
            },
            {
                label = "生", desc = "恢复 45% 生命，并 +5 银币",
                gain = { healPct = 0.45, silver = 5 },
            },
            {
                label = "力", desc = "一次保底蓝色的三选一",
                gain = { buff = "blue" },
            },
            {
                label = "悟", desc = "+25 可分配经验",
                gain = { exp = 25 },
            },
            {
                -- 原来独立的「命运岔口」节点压缩成了这一项：想赌的人自己按，不想赌的人看不见它
                label = "搏", desc = "赌一把：掷一次命运牌桌（期望约 20 银币，最高 +60 还送一次紫保底）",
                rollId = "c_fate", minLevel = Opportunity.CHANCE_MIN_LEVEL,
            },
        },
    },

    -- ============================================================ 命运牌桌（不再是地图节点）
    -- 期望银币 = -2.5 -2 +2.5 +6.25 +12 = +16.25，再加约 3.8 的紫保底期望 ≈ 20
    -- 比「财」的稳定 35 低是故意的：赌买的是方差和爽点，不是收益。
    -- 「赌钱包」用的另一张牌桌（挂在不期而遇的 e_purse 上）。
    -- 期望 = 0.5×58 - 0.5×22 = +18：比稳定的「不押 +10」强一点，但方差大得多。
    {
        id = "c_purse", kind = "chance", weight = 100, minLevel = Opportunity.CHANCE_MIN_LEVEL,
        title = "押上你的钱袋",
        text = "硬币落进杯子，他用一只手盖住了。",
        roll = {
            { id = "clang", p = 0.50, label = "猜中", gain = { silver = 58 } },
            { id = "empty", p = 0.50, label = "猜错", cost = { silver = 22 } },
        },
    },

    {
        id = "c_fate", kind = "chance", weight = 100, minLevel = Opportunity.CHANCE_MIN_LEVEL,
        title = "命运岔口",
        text = "三张牌在风里翻了个面，牌背上的图案全都一样。",
        roll = {
            -- 大凶只写一个银币代价：银币不够时 ApplySilverLoss 会自动改成扣血（最多 15%），
            -- 所以不需要再写 lossHpPct，否则会一份惩罚扣两次
            { id = "great_bad", p = 0.10, label = "大凶", cost = { silver = 25 } },
            { id = "bad", p = 0.20, label = "小凶", cost = { silver = 10 } },
            { id = "calm", p = 0.25, label = "平静", gain = { silver = 10 } },
            { id = "good", p = 0.25, label = "小吉", gain = { silver = 25 } },
            { id = "great_good", p = 0.20, label = "大吉", gain = { silver = 60 }, bonusBuffChance = 0.30, bonusBuff = "purple" },
        },
    },

    -- ============================================================ 2026-12-06 扩池（22 → 26）
    -- 只加新条目，前面 22 条的数值与文案一个字没动。

    -- 村落第 9 条：村落本来就只能「白拿」，所以这里的两条都在「拿了什么」上分，不在「付不付」上分。
    {
        id = "v_spring", kind = "village", weight = 14, minLevel = 1,
        title = "石头缝里的水",
        text = "水是温的，从石缝里一点点渗出来，没人知道它从哪儿来。",
        options = {
            { label = "捧起来喝", desc = "现在就用掉：回复 18% 生命", gain = { healPct = 0.18 } },
            { label = "灌满水囊", desc = "留给后面：+15% 护盾", gain = { shieldPct = 0.15 } },
        },
    },

    -- 不期而遇第 12、13 条。两条都把「代价」写成代价而不是数字：
    -- 一条用本层难度换钱（stepRisk），一条用血换局外钱（hpPct），都不跟前 11 条重复。
    {
        id = "e_fog", kind = "encounter", weight = 10, minLevel = 2,
        title = "雾里的近道",
        text = "雾从两侧同时漫上来。左边的路更短，雪面上没有一个脚印。",
        options = {
            {
                label = "摸黑走左边", desc = "本层后面会更凶：+35 银币",
                cost = { stepRisk = 1 }, gain = { silver = 35 },
            },
            {
                label = "顺着脚印绕远", desc = "多走半里，喘匀了：回血 10%、+6 经验",
                gain = { healPct = 0.10, exp = 6 },
            },
        },
    },

    {
        id = "e_bones", kind = "encounter", weight = 10, minLevel = 5,
        title = "三根骨箸",
        text = "老头把三根骨箸摊在布上；布角压着一张小纸条，数字是记账人的字。",
        options = {
            {
                label = "押一把", desc = "掷一次骨箸（期望约 +17 银币，赔也只赔 18）",
                rollId = "c_omen", minLevel = Opportunity.CHANCE_MIN_LEVEL,
            },
            { label = "只问不押", desc = "+12 银币", gain = { silver = 12 } },
        },
    },

    -- 命运牌桌第 3 张（不新增入口，挂在上面 e_bones 的「押一把」上）：
    -- 期望 = 0.3×60 + 0.4×10 - 0.3×18 = +16.6，落在测试要求的 15~25 内；
    -- 比「命运岔口」(≈+16.25) 略高但赔得少（18 对 25），定位是「新手也敢按」的那张。
    {
        id = "c_omen", kind = "chance", weight = 100, minLevel = Opportunity.CHANCE_MIN_LEVEL,
        title = "骨箸",
        text = "三根骨箸落在布上，两长一短。",
        roll = {
            { id = "all_up", p = 0.30, label = "三面朝天", gain = { silver = 60 } },
            { id = "two_up", p = 0.40, label = "两面朝天", gain = { silver = 10 } },
            { id = "all_down", p = 0.30, label = "三面朝地", cost = { silver = 18 } },
        },
    },

    -- ============================================================ 2026-12-08 再扩（26 → 30）
    -- 仍然只加新条目。这一批刻意错开形状：
    --   村落只能白拿 → 两个选项都是「拿什么」，不是「付不付」
    --   不期而遇：付银币换情报 / 付血换钱 / 付血换盾 / 风险换钱，四条四种代价
    {
        id = "v_grave", kind = "village", weight = 10, minLevel = 3,
        title = "路边的坟",
        text = "土是新翻的，碑上没有名字，只用人用炭在上面画了个圈。",
        options = {
            { label = "跪下来拜", desc = "心里安稳些：回复 25% 生命", gain = { healPct = 0.25 } },
            { label = "挖开看看", desc = "坟里没什么值钱的，只有 20 银币", gain = { silver = 20 } },
        },
    },

    {
        id = "e_lantern", kind = "encounter", weight = 10, minLevel = 3,
        title = "提灯的人",
        text = "雾里有盏灯在走，不快也不慢，像是知道路。",
        options = {
            {
                label = "跟着灯走", desc = "花 20 银币换一张全层地图",
                cost = { silver = 20 }, gain = { intel = 1 },
            },
            {
                label = "照原路走", desc = "自己摸：扣 8% 血、+10 经验",
                cost = { hpPct = 0.08 }, gain = { exp = 10 },
            },
        },
    },

    {
        id = "e_flood", kind = "encounter", weight = 12, minLevel = 6,
        title = "河涨了",
        text = "水漫过石阶，上游传来闷响——还会再涨。",
        options = {
            {
                label = "游过去", desc = "冻得发紧：扣 15% 血，对岸有 48 银币",
                cost = { hpPct = 0.15 }, gain = { silver = 48 },
            },
            {
                label = "往上游绕", desc = "多爬一段山路：本层风险 +1 档，+25% 护盾",
                cost = { stepRisk = 1 }, gain = { shieldPct = 0.25 },
            },
        },
    },

    {
        id = "e_mark", kind = "encounter", weight = 10, minLevel = 4,
        title = "树皮上的记号",
        text = "树皮上刻着一道数字，笔画跟记账人写在纸上的那种一样。",
        options = {
            { label = "摸一下", desc = "记下了你的名字：+20% 护盾", gain = { shieldPct = 0.20 } },
            {
                label = "刮掉卖钱", desc = "他会记住这事：+22 银币，本层风险 +1 档",
                cost = { stepRisk = 1 }, gain = { silver = 22 },
            },
        },
    },

    -- ============================================================ 2026-12-10：机遇 → 下一层（跨层回响）
    -- 第一条跳层的机遇：不改本层，只改下一层的精英数（effects.nextElite）。
    -- 写在 cost 位而不是 gain 位——「多一间精英房」是坏处，放 cost 里才能被 CAP_COST 管住。
    -- 尺子与层卡的「惊动巢穴 / 血债」是同一条（ActMap 的 eliteBonus）。
    {
        id = "e_torch", kind = "encounter", weight = 10, minLevel = 5,
        title = "岔路口的火把",
        text = "火把插在雪里，烧到一半。拔走它，黑暗就记住这条路了。",
        options = {
            {
                label = "拔走火把", desc = "下一层多一间精英房：+25 银币",
                cost = { nextElite = 1 }, gain = { silver = 25 },
            },
            {
                label = "留它在原地", desc = "让它继续亮着：回血 15%",
                gain = { healPct = 0.15 },
            },
        },
    },

    -- ============================================================ 2026-12-16：旧事件改写进池子
    -- 旧事件「遗忘的藏宝洞」→ e_cave：折成两选项（翻一张牌 = 蓝强化；拿走钱袋 = 30 银币）。
    -- 旧事件「振骰赌局」的动态注额（押三成银币）机遇框架里表达不了，没加进来。
    {
        id = "e_cave", kind = "encounter", weight = 12, minLevel = 3,
        title = "被遗忘的藏宝洞",
        text = "洞里摆着三张背面朝上的卡牌，最里面还压着一小袋银币。",
        options = {
            { label = "翻开一张牌", desc = "付 10 银币抽一张：蓝强化", gain = { buff = "blue" }, cost = { silver = 10 } },
            { label = "拿走钱袋", desc = "不翻牌，拿 30 银币走人", gain = { silver = 30 } },
        },
    },
}

-- ---------------------------------------------------------------- 记账人（节拍）
-- 设计要点（2026-12-01，详见 F:\_vt_notes\草案-记账人.md）：
--   玩家记不住「第几层发生了什么」，只会记住人。所以把 e_peddler / e_toll / e_debt
--   认作同一个人：一个只有半张脸、一直在替你记账的账房。
--
-- 为什么用「节拍」而不是权重：
--   权重能给的只是「大概会出现」，系列感要的是「一定在」。节拍单独一道通道，
--   不进 22 条的抽取分布，所以既不会把普通机遇冲稀，也不会出现「三次变两次」。
--
-- 位置用「占全程的比例」表达，不写死层数：主线以后加关卡也不用改这张表。
-- 30 关时对应第 3 / 7~12 / 17 / 24 层；12 关时对应第 1 / 3~5 / 7 / 9 层。
Opportunity.RUN_LEVELS_DEFAULT = 30

Opportunity.BEATS = {
    { id = "meet",     def = "e_peddler", pct = 0.10, minPct = 0.08 },
    { id = "mid",      def = "e_toll",    pct = 0.30, window = 0.12, minPct = 0.15 },
    { id = "showdown", def = "e_debt",    pct = 0.55, minPct = 0.30 },
    { id = "echo",     pct = 0.78, minPct = 0.45 },
}

-- marks 是 run 级的：随局重置，只活一局。一个字符串就能表达分歧，不做存档兼容。
function Opportunity.MarkGet(ctx, key)
    local marks = ctx and ctx.state and ctx.state.marks
    return marks and marks[key] or nil
end

function Opportunity.MarkSet(ctx, key, value)
    if not (ctx and ctx.state) then return end
    ctx.state.marks = ctx.state.marks or {}
    ctx.state.marks[key] = value
end

-- 把「占全程比例」换算成具体层数（四舍五入，并夹在 1..total 内）
function Opportunity.BeatLevel(pct, ctx)
    local total = (ctx and (ctx.totalLevels or (ctx.state and ctx.state.totalLevels))) or Opportunity.RUN_LEVELS_DEFAULT
    if total < 1 then total = 1 end
    local lv = math.floor(total * pct + 0.5)
    if lv < 1 then lv = 1 end
    if lv > total then lv = total end
    return lv
end

-- 中段那一次在窗口里随机落点，但一旦掷过就记下来：
-- 否则同一个层里反复调用会得到不同阈值，节拍就变成「薛定谔的必现」。
local function MidBeatLevel(ctx, beat)
    local marks = ctx.state.marks or {}
    if marks.beatMidLevel then return marks.beatMidLevel end
    local rand = ctx.rand or math.random
    local lo = beat.pct - (beat.window or 0) * 0.5
    local hi = beat.pct + (beat.window or 0) * 0.5
    local lv = Opportunity.BeatLevel(lo + rand() * (hi - lo), ctx)
    marks.beatMidLevel = lv
    return lv
end

-- 回声卡：摊牌之后的一句收尾。没有选项收益，只改一个选项的结果文案。
-- 不进 DEFS：它不是可抽取的机遇，也不参与预算断言。
local function EchoText(ctx)
    local paid = (Opportunity.MarkGet(ctx, "jizhangPaid") or 0)
    local m = Opportunity.MarkGet(ctx, "jizhang")
    if paid >= 3 then
        return "他又把摊子架在路灯下了。这次价签是墨写的，不是血。「你从不欠我。」他说，「这行字我写了三回，第一回是想记恨你。」",
            "收下那半张脸留给你的东西"
    elseif m == "cheated" then
        return "账本摊在膝上，风翻到写着你名字的那一页，又翻回去。「撕得掉纸。」他说，「记性不靠纸。」",
            "什么也不说，走过去"
    elseif m == "refused" or paid == 0 then
        return "他把账本合上了，用那半张在光里的脸看着你。「你一次也没给过我钱。」他顿了顿，「所以你是唯一一个，我没法往上添利钱的人。」",
            "什么也不说，走过去"
    end
    return "账本很薄，只写了三行。他把它收进袖子里，起身让开了路。",
        "什么也不说，走过去"
end

---@return table|nil offer
function Opportunity.BeatOffer(ctx)
    if not ctx then return nil end
    local level = ctx.level or 1
    local marks = ctx.state and ctx.state.marks
    marks = marks or {}
    for _, beat in ipairs(Opportunity.BEATS) do
        if not marks["beat_" .. beat.id] then
            local lv
            if beat.window then
                lv = MidBeatLevel(ctx, beat)
            else
                lv = Opportunity.BeatLevel(beat.pct, ctx)
            end
            if lv < (beat.minPct and Opportunity.BeatLevel(beat.minPct, ctx) or 1) then
                lv = Opportunity.BeatLevel(beat.minPct or 0, ctx)
            end
            if lv < 2 then lv = 2 end   -- 第 1 层不插节拍：开局先让玩家看层卡
            if level >= lv then
                marks["beat_" .. beat.id] = level   -- 记下第几层放的，方便排查与复查
                if ctx.state then ctx.state.marks = marks end
                if beat.def then
                    local offer = Opportunity.Offer(ctx, "encounter", 0, beat.def)
                    if offer then return offer end
                    -- 这条已被条件挡掉（例如选项全不满足）时，别把节拍吞了，往前推一位
                else
                    local text, label = EchoText(ctx)
                    return {
                        id = "beat_echo", kind = "encounter", beat = true,
                        title = "账本", text = text,
                        options = { { label = label, result = "你没有回头。" } },
                    }
                end
            else
                break   -- 节拍严格按顺序，前一个还没放就不考虑后面的
            end
        end
    end
    return nil
end

-- ---------------------------------------------------------------- 索引
local function BuildIndex()
    local byKind = {}
    for _, kind in ipairs(Opportunity.KIND_ORDER) do byKind[kind] = {} end
    for _, def in ipairs(Opportunity.DEFS) do
        local list = byKind[def.kind]
        assert(list, "未知的机遇类型: " .. tostring(def.kind) .. " (" .. tostring(def.id) .. ")")
        list[#list + 1] = def
    end
    Opportunity.ByKind = byKind
end
BuildIndex()

function Opportunity.DefByID(id)
    for _, def in ipairs(Opportunity.DEFS) do
        if def.id == id then return def end
    end
    return nil
end

-- ---------------------------------------------------------------- 上下文
-- ctx = {
--   level = 7,                  -- 当前关卡（或无尽模式的等效关卡）
--   rand  = function(a, b) end, -- 可注入，默认 math.random
--   state = { silver, hp, maxHp, shield, maxShield, items },
--   hooks = {
--     grantBuff = function(rarity) -> { name, desc } end
--     addGold   = function(n) end
--     addExp    = function(n) end
--     addItem   = function(amount) end
--     useItem   = function(n) -> boolean end
--     reveal    = function() end
--     reroll    = function(n) end
--   }
-- }
function Opportunity.MakeContext(opts)
    opts = opts or {}
    local state = opts.state or {}
    local hooks = opts.hooks or {}
    local gainLog = { silver = 0, gold = 0, exp = 0, buffs = {}, items = 0, intel = 0, reroll = 0, stepRisk = 0 }
    local stubHooks = {
        grantBuff = hooks.grantBuff or function(rarity)
            gainLog.buffs[#gainLog.buffs + 1] = rarity
            return { name = "强化(" .. tostring(rarity) .. ")", desc = "测试桩" }
        end,
        addGold = hooks.addGold or function(n) gainLog.gold = gainLog.gold + n end,
        addExp = hooks.addExp or function(n) gainLog.exp = gainLog.exp + n end,
        addItem = hooks.addItem or function(n) gainLog.items = gainLog.items + (n or 1) end,
        useItem = hooks.useItem or function(n)
            if (state.items or 0) < (n or 1) then return false end
            state.items = (state.items or 0) - (n or 1)
            return true
        end,
        reveal = hooks.reveal or function() gainLog.intel = gainLog.intel + 1 end,
        reroll = hooks.reroll or function(n) gainLog.reroll = gainLog.reroll + (n or 1) end,
    }
    return {
        level = opts.level or 1,
        -- 全程共几层：节拍按比例换算位置。主线以后加关卡，只改传进来的这个数
        totalLevels = opts.totalLevels or Opportunity.RUN_LEVELS_DEFAULT,
        rand = opts.rand or math.random,
        state = {
            silver = state.silver or 0,
            hp = state.hp or 50,
            maxHp = state.maxHp or 50,
            shield = state.shield or 0,
            maxShield = state.maxShield or 0,
            items = state.items or 0,
            -- run 级副木：节拍进度、记账人记得你干过什么。随局重置
            marks = state.marks or {},
        },
        hooks = stubHooks,
        log = gainLog,
        -- 层卡偏向（nil = 不改分布）。由调用方用 Opportunity.BiasOfTier(卡的风险档) 算好传进来
        bias = opts.bias,
    }
end

-- ---------------------------------------------------------------- 预算核算
local GAIN_AXES = { "silver", "gold", "exp", "healPct", "shieldPct", "buff", "item", "intel", "nextElite" }

-- 把 gain 折算成可比较的预算表（buff / item 记成「次数」，不看品质，品质另算）
---@return table
function Opportunity.ValueOf(gain)
    local v = {
        silver = 0, gold = 0, exp = 0, healPct = 0, shieldPct = 0,
        buff = 0, item = 0, intel = 0, reroll = 0, stepRisk = 0, hpPct = 0, nextElite = 0,
    }
    if not gain then return v end
    v.hpPct = (gain.hpPct or 0)
    v.silver = (gain.silver or 0)
    v.gold = (gain.gold or 0)
    v.exp = (gain.exp or 0)
    v.healPct = (gain.healPct or 0)
    v.shieldPct = (gain.shieldPct or 0)
    v.item = (gain.item or 0)
    v.intel = (gain.intel or 0)
    v.reroll = (gain.reroll or 0)
    v.stepRisk = (gain.stepRisk or 0)
    v.nextElite = (gain.nextElite or 0)
    if gain.buff then v.buff = 1 end
    return v
end

-- 折算成「银币等值」，只用于跨类比较和界面上的收益预告，不参与判定
function Opportunity.SilverEquivalent(gain, cost)
    local v = Opportunity.ValueOf(gain)
    local c = Opportunity.ValueOf(cost)
    local BUFF_PRICE = { white = 24, blue = 40, purple = 64, gold = 115, color = 200 }
    local eq = (v.silver - c.silver)
        + (v.gold - c.gold) * 0.4          -- 局外资源跨局、但额度小，折价算
        + (v.exp - c.exp) * 1.0
        + (v.healPct - c.healPct) * 36     -- 1% 生命 = 0.36 银币
        + (v.shieldPct - c.shieldPct) * 20
        + (v.item - c.item) * 12
        + (v.intel) * 8
        + (v.reroll) * 12
        + (v.stepRisk) * 0
    if gain and gain.buff then eq = eq + (BUFF_PRICE[gain.buff] or 24) end
    return eq
end

-- 单条目项是否在预算内
---@return boolean, string|nil
function Opportunity.WithinCap(kind, gain, cost)
    local cap = Opportunity.CAP[kind]
    if not cap then return false, "未知类型 " .. tostring(kind) end
    local v = Opportunity.ValueOf(gain)
    for _, axis in ipairs(GAIN_AXES) do
        local limit = cap[axis]
        if limit and v[axis] > limit + 1e-9 then
            return false, string.format("%s 超出上限：%s=%s > %s", kind, axis, tostring(v[axis]), tostring(limit))
        end
    end
    -- 得偿所愿不允许揭示地图（它只给「方向」）
    if v.intel > (cap.intel or 0) + 1e-9 then
        return false, string.format("%s 不允许给情报", kind)
    end
    local c = Opportunity.ValueOf(cost)
    for axis, limit in pairs(Opportunity.CAP_COST) do
        if c[axis] > limit + 1e-9 then
            return false, string.format("%s 代价超出上限：%s=%s > %s", kind, axis, tostring(c[axis]), tostring(limit))
        end
    end
    return true, nil
end

-- ---------------------------------------------------------------- 抽取
local function WeightedPick(list, rand, weightOf)
    local total = 0
    for i, item in ipairs(list) do total = total + (weightOf(item, i) or 0) end
    if total <= 0 then return nil end
    local x = rand() * total
    for i, item in ipairs(list) do
        x = x - (weightOf(item, i) or 0)
        if x <= 0 then return item end
    end
    return list[#list]
end
Opportunity.WeightedPick = WeightedPick

local function DefUsable(def, ctx)
    if (def.minLevel or 1) > (ctx.level or 1) then return false end
    if def.cond and not def.cond(ctx) then return false end
    return true
end

-- ---------------------------------------------------------------- 层卡 → 本层机遇偏向（2026-12-14）
-- 为什么需要：层卡决定「下一层」，机遇池却跟当前层无关。两边本来是两个平行系统。
-- 现在把它们缝起来：卡面绝险（吃紧/险恶）时，这一层的机遇池向「有代价的 / 带赌桌的」偏一点，
-- 「有没有风险」成为两边共用的一套词，玩家不用学两套语言。
--
-- 注意：偏向只改**权重**，不改 CAP、不改任何数值。并且 bias = nil 时分布必须跟以前完全一样。
function Opportunity.IsRiskyEntry(d)
    return Opportunity.IsSevereEntry(d)
end

-- 「重口」条目的定义：要你付**身体或难度**（血 / 本层风险 / 下一层精英）。
-- 为什么不算银子、道具、赌桌：① 现在 91% 的条目都收银子，拿它做指标等于没区分；
-- ② 道具与赌桌是另一种口味（「资源型」），以后要单独做一条轴，不挤在这里。
function Opportunity.IsSevereEntry(d)
    for _, opt in ipairs(d.options or {}) do
        local c = opt.cost
        if c and (c.hpPct or c.stepRisk or c.nextElite) then return true end
    end
    return false
end

-- 卡的风险档（绝对档）→ 偏向系数。常规档返回 nil（不改分布）。
function Opportunity.BiasOfTier(label)
    if label == "吃紧" then return { severe = 1.5, mild = 0.85 } end
    if label == "险恶" then return { severe = 1.8, mild = 0.75 } end
    if label == "轻松" then return { severe = 0.6, mild = 1.2 } end
    return nil
end

local function WeightOf(d, ctx)
    local w = d.weight or 1
    local b = ctx and ctx.bias
    if not b then return w end
    if Opportunity.IsSevereEntry(d) then
        if b.severe then w = w * b.severe end
    elseif b.mild then
        w = w * b.mild
    end
    return w
end

-- text / title 允许写成 function(ctx)：同一张卡在不同 mark 下说不同的话，
-- 但 cost / gain 一个字不变（数值口径不跟着文案跑）。
local function ResolveField(v, ctx)
    if type(v) == "function" then
        local ok, res = pcall(v, ctx)
        if ok then return res end
        return nil
    end
    return v
end
Opportunity.ResolveField = ResolveField

---@param kind string
---@param forceId string|nil 指定条目 id（节拍用），跳过加权抽取
---@return table|nil  offer = { id, kind, title, text, options = { {label, desc, enabled, cost, gain} }, roll = {...} }
function Opportunity.Offer(ctx, kind, depth, forceId)
    depth = depth or 0
    if depth > 8 then return nil end   -- 极端情况（所有条目都被条件挡掉）时不要递归到天荒地老
    local def
    if forceId then
        def = Opportunity.DefByID(forceId)
        -- 节拍已经定好了层数，就不再拿条目自己的 minLevel 挡它；
        -- 但 cond（例如「钱不够就别摆摊」）还得守
        if not def then return nil end
        if def.cond then
            local ok, res = pcall(def.cond, ctx)
            if not (ok and res) then return nil end
        end
    else
        local pool = Opportunity.ByKind[kind] or {}
        local usable = {}
        for _, d in ipairs(pool) do
            -- beatOnly 的条目只能由 BeatOffer 指定放，不进随机池：
            -- 否则同一个人的第一次相遇可能在第 3 层之前或之前已经放过了的层又冒一次
            if not d.beatOnly and DefUsable(d, ctx) then usable[#usable + 1] = d end
        end
        if #usable == 0 then return nil end
        def = WeightedPick(usable, ctx.rand or math.random, function(d) return WeightOf(d, ctx) end)
        if not def then return nil end
    end

    local offer = {
        id = def.id, kind = def.kind,
        title = ResolveField(def.title, ctx), text = ResolveField(def.text, ctx),
        options = {}, roll = def.roll, beat = def.beatOnly or nil,
    }
    if def.options then
        for _, opt in ipairs(def.options) do
            -- 2026-12-30：选项可以带 cond——不满足就**不显示**（用于记账人的第三选项）
            local shown = true
            if opt.cond then
                local cok, cres = pcall(opt.cond, ctx)
                shown = (cok and cres) and true or false
            end
            if shown and (opt.minLevel or 1) <= (ctx.level or 1) then
                local enabled = true
                if opt.enabled then
                    local ok, res = pcall(opt.enabled, ctx)
                    enabled = ok and res or false
                end
                offer.options[#offer.options + 1] = {
                    label = ResolveField(opt.label, ctx), desc = ResolveField(opt.desc, ctx),
                    cost = opt.cost, gain = opt.gain, rollId = opt.rollId, enabled = enabled,
                    mark = opt.mark, result = opt.result,
                }
            end
        end
        if #offer.options == 0 then
            if forceId then return nil end   -- 节拍不能无限回退成别的卡
            return Opportunity.Offer(ctx, kind, depth + 1)
        end
    end
    return offer
end

-- ---------------------------------------------------------------- 结算
local function ApplyHeal(ctx, pct)
    if not pct or pct <= 0 then return 0 end
    local before = ctx.state.hp
    ctx.state.hp = math.min(ctx.state.maxHp, ctx.state.hp + ctx.state.maxHp * pct)
    return ctx.state.hp - before
end

local function ApplyShield(ctx, pct)
    if not pct or pct <= 0 then return 0 end
    local add = ctx.state.maxShield * pct
    ctx.state.shield = math.min(ctx.state.maxShield * 1.5, ctx.state.shield + add)
    return add
end

-- 扣银币；不够就改成扣血（有地板，避免一次赌输直接结束本局）
local function ApplySilverLoss(ctx, amount)
    local have = ctx.state.silver or 0
    if have >= amount then
        ctx.state.silver = have - amount
        return string.format("失去 %d 银币。", amount)
    end
    ctx.state.silver = 0
    local short = amount - have
    local hpLoss = math.min(ctx.state.hp * 0.9, math.max(short, 1) * 0.6)
    local cap = ctx.state.maxHp * Opportunity.LOSS_HP_CAP
    hpLoss = math.min(hpLoss, cap)
    ctx.state.hp = math.max(1, ctx.state.hp - hpLoss)
    return string.format("银币不够，失去 %d 点生命。", math.floor(hpLoss + 0.5))
end

-- 应用一份 cost / gain，返回若干行文案
---@return table lines, boolean ok, table effects
function Opportunity.ApplySpec(ctx, spec, label)
    local lines = {}
    local effects = { stepRisk = 0, nextElite = 0 }
    local prefix = label and (label .. "：") or ""

    -- 先付代价
    if spec and spec.cost then
        local c = spec.cost
        if c.silver and c.silver > 0 then
            local have = ctx.state.silver or 0
            if have < c.silver then return { prefix .. "银币不足，什么也没发生。" }, false, effects end
            ctx.state.silver = have - c.silver
            lines[#lines + 1] = string.format("%s支付 %d 银币。", prefix, c.silver)
        end
        if c.hpPct and c.hpPct > 0 then
            local loss = ctx.state.maxHp * c.hpPct
            ctx.state.hp = math.max(1, ctx.state.hp - loss)
            lines[#lines + 1] = string.format("%s失去 %d 点生命。", prefix, math.floor(loss + 0.5))
        end
        if c.item and c.item > 0 then
            local ok = ctx.hooks.useItem and ctx.hooks.useItem(c.item)
            if not ok then return { prefix .. "没有可交出的道具。" }, false, effects end
            lines[#lines + 1] = string.format("%s交出 %d 个道具。", prefix, c.item)
        end
        if c.stepRisk and c.stepRisk > 0 then
            -- 代价型难度提升：由调用方（Run）读 effects.stepRisk 叠进本层 step
            effects.stepRisk = effects.stepRisk + c.stepRisk
            lines[#lines + 1] = prefix .. "这条路更难走（本层后续强度上升）。"
        end
        if c.nextElite and c.nextElite > 0 then
            -- 跳层代价：由调用方（Run）读 effects.nextElite，叠进下一层的 eliteBonus
            effects.nextElite = effects.nextElite + c.nextElite
            lines[#lines + 1] = prefix .. "下一层会多出一间精英房。"
        end
    end

    -- 再拿收益
    local g = spec and spec.gain
    if g then
        if g.silver and g.silver ~= 0 then
            ctx.state.silver = (ctx.state.silver or 0) + g.silver
            lines[#lines + 1] = string.format("%s+%d 银币。", prefix, g.silver)
        end
        if g.gold and g.gold ~= 0 and ctx.hooks.addGold then
            ctx.hooks.addGold(g.gold)
            lines[#lines + 1] = string.format("%s+%d 金币（局外）。", prefix, g.gold)
        end
        if g.exp and g.exp ~= 0 and ctx.hooks.addExp then
            ctx.hooks.addExp(g.exp)
            lines[#lines + 1] = string.format("%s+%d 可分配经验。", prefix, g.exp)
        end
        if g.healPct and g.healPct > 0 then
            local healed = ApplyHeal(ctx, g.healPct)
            lines[#lines + 1] = string.format("%s回复 %d 点生命。", prefix, math.floor(healed + 0.5))
        end
        if g.shieldPct and g.shieldPct > 0 then
            local add = ApplyShield(ctx, g.shieldPct)
            lines[#lines + 1] = string.format("%s护盾 +%d。", prefix, math.floor(add + 0.5))
        end
        if g.buff and ctx.hooks.grantBuff then
            local bf = ctx.hooks.grantBuff(g.buff)
            if bf then
                lines[#lines + 1] = string.format("%s获得「%s」：%s", prefix, tostring(bf.name), tostring(bf.desc))
            end
        end
        if g.item and g.item > 0 and ctx.hooks.addItem then
            ctx.hooks.addItem(g.item)
            lines[#lines + 1] = string.format("%s获得 %d 个道具。", prefix, g.item)
        end
        if g.intel and g.intel > 0 and ctx.hooks.reveal then
            ctx.hooks.reveal()
            lines[#lines + 1] = prefix .. "本层所有房间已标记。"
        end
        if g.reroll and g.reroll > 0 and ctx.hooks.reroll then
            ctx.hooks.reroll(g.reroll)
            lines[#lines + 1] = string.format("%s获得 %d 次免费重随。", prefix, g.reroll)
        end
        if g.stepRisk and g.stepRisk > 0 then
            effects.stepRisk = effects.stepRisk + g.stepRisk
            lines[#lines + 1] = prefix .. "这条路更难走（本层后续强度上升）。"
        end
        if g.nextElite and g.nextElite ~= 0 then
            effects.nextElite = effects.nextElite + g.nextElite
            lines[#lines + 1] = prefix .. "下一层的精英会变多。"
        end
    end

    if #lines == 0 then lines[#lines + 1] = prefix .. "什么也没发生。" end
    return lines, true, effects
end

-- 命运牌桌：按概率掷一次，含「大凶地板」规则
---@param ctx table
---@param roll table|nil  不传就默认 c_fate 那张表
---@return table|nil tier
function Opportunity.RollChance(ctx, roll)
    local def = roll
    if not def then
        local d = Opportunity.DefByID("c_fate")
        def = d and d.roll
    end
    if not def then return nil end
    local rand = ctx.rand or math.random
    local total = 0
    for _, t in ipairs(def) do total = total + t.p end
    local x = rand() * total
    local tier = def[#def]
    for _, t in ipairs(def) do
        x = x - t.p
        if x <= 0 then tier = t; break end
    end
    -- 大凶地板：血太少时降级成小凶，避免「赌一把直接结束本局」
    if tier.id == "great_bad" and ctx.state.hp <= ctx.state.maxHp * Opportunity.LOSS_HP_FLOOR then
        for _, t in ipairs(def) do
            if t.id == "bad" then tier = t; break end
        end
    end
    return tier
end

-- 掷一次命运牌桌并结算
---@return table lines, boolean ok, table effects
function Opportunity.ResolveRoll(ctx, roll)
    local tier = Opportunity.RollChance(ctx, roll)
    if not tier then return { "命运没有回应。" }, false, { stepRisk = 0, nextElite = 0 } end
    local lines = { "掷出「" .. tier.label .. "」。" }
    local effects = { stepRisk = 0, nextElite = 0 }
    if tier.cost then
        if tier.cost.silver and (ctx.state.silver or 0) < tier.cost.silver then
            lines[#lines + 1] = ApplySilverLoss(ctx, tier.cost.silver)
        else
            local sub, ok, subEffects = Opportunity.ApplySpec(ctx, { cost = tier.cost })
            for _, l in ipairs(sub) do lines[#lines + 1] = l end
            if not ok then return lines, false, effects end
            effects.stepRisk = effects.stepRisk + (subEffects and subEffects.stepRisk or 0)
            effects.nextElite = effects.nextElite + (subEffects and subEffects.nextElite or 0)
        end
    end
    if tier.gain then
        local sub, _, subEffects = Opportunity.ApplySpec(ctx, { gain = tier.gain })
        for _, l in ipairs(sub) do lines[#lines + 1] = l end
        effects.stepRisk = effects.stepRisk + (subEffects and subEffects.stepRisk or 0)
        effects.nextElite = effects.nextElite + (subEffects and subEffects.nextElite or 0)
    end
    if tier.bonusBuff and tier.bonusBuffChance then
        local rand = ctx.rand or math.random
        if rand() < tier.bonusBuffChance and ctx.hooks.grantBuff then
            local bf = ctx.hooks.grantBuff(tier.bonusBuff)
            if bf then
                lines[#lines + 1] = string.format("牌面又亮了一下，获得「%s」：%s", bf.name, bf.desc)
            end
        end
    end
    return lines, true, effects
end

-- 结算一个 offer 的第 index 个选项
---@return table lines, boolean ok, table effects
function Opportunity.Resolve(ctx, offer, index)
    if not offer then return { "没有可结算的机遇。" }, false, { stepRisk = 0 } end
    if offer.roll then return Opportunity.ResolveRoll(ctx, offer.roll) end

    local opt = offer.options and offer.options[index]
    if not opt then return { "这个选项不存在。" }, false, { stepRisk = 0 } end
    if opt.enabled == false then return { "现在还不能选这个。" }, false, { stepRisk = 0 } end
    -- 「搏」：这个选项本身就是一次掷骰，不读 gain
    if opt.rollId then
        local def = Opportunity.DefByID(opt.rollId)
        if not def or not def.roll then return { "牌桌上什么也没有。" }, false, { stepRisk = 0 } end
        return Opportunity.ResolveRoll(ctx, def.roll)
    end
    local lines, ok, effects = Opportunity.ApplySpec(ctx, opt)
    -- 记账：把「这次你怎么对他」写进 marks，下一次同一人出场时读它。
    -- 顺便数一数付过几回，回声卡要按这个分支。
    if ok and opt.mark then
        Opportunity.MarkSet(ctx, opt.mark.key, opt.mark.value)
        if opt.mark.value == "paid" then
            local n = Opportunity.MarkGet(ctx, opt.mark.key .. "Paid") or 0
            Opportunity.MarkSet(ctx, opt.mark.key .. "Paid", n + 1)
        end
    end
    -- 纯氛围选项（例如回声卡）：不产生任何资源，但要说人话，不能报「什么也没发生」
    if opt.result then return { opt.result }, ok, effects end
    return lines, ok, effects
end

-- ---------------------------------------------------------------- 战斗后随机村落
-- 村落不再占地图节点：清完一间战斗房后有机会「路过」，白拿一份，纯惊喜
Opportunity.VILLAGE_DROP_CHANCE = 0.12

---@return table|nil offer
function Opportunity.RollVillageDrop(ctx)
    if not ctx then return nil end
    local rand = ctx.rand or math.random
    if rand() > Opportunity.VILLAGE_DROP_CHANCE then return nil end
    return Opportunity.Offer(ctx, "village")
end

return Opportunity
