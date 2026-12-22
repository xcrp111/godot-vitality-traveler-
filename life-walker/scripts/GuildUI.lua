-- GuildUI.lua — 公会界面（主菜单覆盖层）
-- 5 个页签：主页 / 商店 / 科技 / 团本 / 互助

local Config = require "Config"
local Save = require "Save"
local UI = require "UI"
local S = require "State"
local Guild = require "Guild"
local Run = require "Run"
local RaidCloud = require "RaidCloud"
local GuildClient = require "network.GuildClient"

local GuildUI = {}

local TABS = { "主页", "商店", "科技", "团本", "互助" }

local function toast(msg, sec)
    UI.SetToast(msg, sec or 2.2)
end

-- 落盘 + 提示
local function commit(ok, msg)
    Save.Write(S.data)
    toast(msg)
    return ok
end

local function drawHeader()
    local g = Guild.Roll(S.data)
    UI.Text(130, 66, 28, "生命行者公会", S.col.text)
    UI.Text(130, 100, 13,
        "公会 Lv." .. Guild.Level(S.data) .. "/" .. Guild.MAX_LEVEL
        .. (GuildClient.guild and (" · 联机公会「" .. tostring(GuildClient.guild.name) .. "」") or " · 离线公会：成员与战报由本地模拟，贡献币 / 经验 / 科技真实生效"), S.col.dim)

    UI.Panel(880, 62, 270, 56, 12, S.col.panel2, S.col.line, 1)
    UI.Text(898, 74, 13, "贡献币", S.col.dim)
    UI.Text(1010, 70, 24, UI.FormatNumber(g.coins), S.col.gold)
    UI.Text(898, 96, 12, "本周 " .. g.weekEarned .. " / " .. Guild.COIN_CAP, S.col.dim)

    -- 页签
    for i, name in ipairs(TABS) do
        local x = 130 + (i - 1) * 152
        local active = (S.guildTab or 1) == i
        UI.Button("guild_tab_" .. i, x, 118, 140, 38, name, function()
            S.guildTab = i
        end, {
            fontSize = 16,
            fill = active and { 46, 76, 92, 255 } or { 34, 31, 46, 255 },
            stroke = active and S.col.cyan or S.col.line,
            accent = active and S.col.cyan or nil,
        })
    end

    UI.Button("guild_close", 1000, 118, 150, 38, "关闭 Esc", function()
        S.guild = false
    end, { fontSize = 15 })
end

-- ---------------------------------------------------------------- 主页
local function drawHome()
    local g = Guild.Roll(S.data)
    local lv = Guild.Level(S.data)
    local total = Guild.TotalExp(S.data)
    local need = Guild.LevelNeed(S.data)
    local prog = Guild.LevelProgress(S.data)
    local canUp = Guild.CanLevelUp(S.data)

    UI.Panel(130, 168, 520, 452, 14, S.col.panel, S.col.line, 1)
    UI.Text(154, 186, 20, "公会等级 Lv." .. lv .. " / " .. Guild.MAX_LEVEL, S.col.cyan)

    if need then
        UI.Bar(154, 216, 472, 14, prog, S.col.cyan, { 40, 36, 52, 255 }, S.col.line)
        UI.Text(154, 238, 12,
            "公会总经验 " .. UI.FormatNumber(total) .. " / " .. UI.FormatNumber(need) .. "（升 Lv." .. (lv + 1) .. "）",
            S.col.dim)
    else
        UI.Bar(154, 216, 472, 14, 1, S.col.gold, { 40, 36, 52, 255 }, S.col.line)
        UI.Text(154, 238, 12, "公会总经验 " .. UI.FormatNumber(total) .. "（已满级）", S.col.dim)
    end

    -- 升级按钮
    UI.Button("guild_levelup", 154, 262, 240, 40,
        (need and canUp) and ("提升到 Lv." .. (lv + 1)) or (need and "经验不足" or "已满级"),
        function()
            local ok, msg = Guild.LevelUpGuild(S.data)
            commit(ok, msg)
        end, { fontSize = 15, enabled = canUp,
               fill = canUp and { 44, 66, 50, 255 } or nil,
               stroke = canUp and { 90, 150, 105, 255 } or nil })

    UI.Text(410, 272, 12, "个人经验 " .. (g.exp or 0) .. "  ·  全员合计 ×" .. #Guild.Members, S.col.dim)
    UI.Text(154, 310, 12,
        "每获得 1 贡献币，个人公会经验 +1；全员合计经验决定是否可以升级", S.col.dim)

    UI.Text(154, 344, 15, "贡献币余额", S.col.dim)
    UI.Text(154, 364, 28, UI.FormatNumber(g.coins), S.col.gold)
    if S.dev then
        UI.Button("guild_add_coins", 400, 356, 226, 40, "+1000 贡献币（测试）", function()
            local g2 = Guild.Roll(S.data)
            g2.coins = g2.coins + 1000
            g2.exp = (g2.exp or 0) + 1000
            -- 累计贡献也要加：排行榜取的是 g.total，只加余额的话榜上看不到变化
            g2.total = (g2.total or 0) + 1000
            Save.Write(S.data)
            toast("测试按钮：贡献币 +1000，个人公会经验 +1000")
        end, { fontSize = 13, fill = { 40, 52, 70, 255 }, stroke = { 76, 110, 150, 255 } })
    end

    local capRatio, earned = Guild.CapProgress(S.data)
    UI.Text(154, 410, 15, "本周产出 " .. earned .. " / " .. Guild.COIN_CAP .. "（软上限）", S.col.dim)
    UI.Bar(154, 434, 472, 14, capRatio, S.col.gold, { 40, 36, 52, 255 }, S.col.line)
    UI.Text(154, 456, 12,
        "达到上限后产出停止，溢出按 100:1 折算感谢信；社交行为仍可进行", S.col.dim)

    UI.Text(154, 486, 14, "累计贡献 " .. UI.FormatNumber(g.total or 0) .. " 币", S.col.text)
    UI.Text(154, 510, 14, "感谢信 " .. (g.thanks or 0) .. " 封", S.col.text)
    UI.Button("guild_thanks", 154, 536, 200, 36, "上交感谢信 +10 经验", function()
        local ok, msg = Guild.SubmitThanks(S.data)
        commit(ok, msg)
    end, { fontSize = 13, enabled = (g.thanks or 0) > 0 })

    UI.Text(154, 578, 12, "每周一 00:00 刷新：周产出上限 / 周限购商店 / 团本次数与评级", S.col.dim)

    -- 联机公会（NetCore + GuildServer）
    local bootTag = ""
    if GuildClient.serverBoot and GuildClient.serverBoot > 0 then
        bootTag = "　·　服务端 " .. os.date("%H:%M:%S", GuildClient.serverBoot) .. " 已启动"
    end
    UI.Text(698, 536, 12, "联机：" .. GuildClient.StatusText() .. bootTag, S.col.cyan)
    if GuildClient.guild then
        UI.Text(698, 552, 11, "公会 ID：" .. tostring(GuildClient.guild.id)
            .. "（发给队友即可申请加入）", S.col.dim)
    else
        UI.Text(698, 552, 11, "创建公会后把「公会 ID」发给队友，他们点「申请加入」输入即可；会长在「互助」页审批", S.col.dim)
    end

    local online = GuildClient.Available()
    local inGuild = GuildClient.guild ~= nil

    UI.Button("guild_net_sync", 698, 568, 86, 30, "同步", function()
        if not online then
            toast("云变量未就绪：请登录 TapTap 并联网后重试")
            return
        end
        GuildClient.Sync(function(resp)
            toast(resp.ok and "公会数据已同步" or (resp.msg or "同步失败"))
        end)
    end, { fontSize = 11, enabled = online })

    UI.Button("guild_net_create", 790, 568, 86, 30, "创建公会", function()
        if not online then
            toast("云变量未就绪：请登录 TapTap 并联网后再创建")
            return
        end
        if inGuild then
            toast("你已经在「" .. tostring(GuildClient.guild.name) .. "」里了")
            return
        end
        local nick = GuildClient.NickName()
        local name = (nick ~= "" and (nick .. "的公会")) or "行者公会"
        if utf8 and utf8.len then
            while (utf8.len(name) or 0) > 12 do name = name:sub(1, -4) end
        end
        GuildClient.Create(name, nick, function(resp)
            toast(resp.ok and ("已创建「" .. name .. "」") or (resp.msg or "创建失败"))
        end)
    end, { fontSize = 11, enabled = online and not inGuild })

    UI.Button("guild_net_join", 882, 568, 86, 30, "申请加入", function()
        if not online then
            toast("云变量未就绪：请登录 TapTap 并联网后再申请")
            return
        end
        if inGuild then
            toast("你已经在一个公会里了，先退出才能申请")
            return
        end
        S.guildInput = {
            active = true, value = "", maxLen = 40,
            title = "申请加入公会",
            hint = "输入会长给你的公会 ID（形如 123456-1730000000）",
            onDone = function(value)
                if not value or value == "" then return end
                GuildClient.Apply(value, GuildClient.NickName(), function(resp)
                    toast(resp.ok and "申请已提交，等会长审批" or (resp.msg or "申请失败"))
                end)
            end,
        }
    end, { fontSize = 11, enabled = online and not inGuild })

    UI.Button("guild_net_copy", 974, 568, 86, 30, "复制 ID", function()
        if GuildClient.guild and GuildClient.guild.id then
            UI.CopyText(GuildClient.guild.id)
        else
            toast("还没有公会 ID 可复制")
        end
    end, { fontSize = 11, enabled = inGuild,
        fill = { 34, 48, 42, 255 }, stroke = { 90, 150, 110, 255 } })

    UI.Button("guild_net_leave", 1066, 568, 86, 30,
        (online and inGuild) and "退出公会" or "重置本地公会", function()
        if online and inGuild then
            GuildClient.Leave(GuildClient.NickName(), function(resp)
                toast(resp.ok and "已退出公会" or (resp.msg or "退出失败"))
            end)
            return
        end
        -- 离线：本地模拟公会重置成初始状态
        S.data.guild = nil
        Guild.Ensure(S.data)
        Save.Write(S.data)
        toast("已重置本地模拟公会（贡献币 / 等级 / 科技全部清空）")
    end, { fontSize = 11, enabled = (online and inGuild) or (not online) })

end

-- ---------------------------------------------------------------- 商店
local function drawShop()
    local g = Guild.Roll(S.data)
    local lv = Guild.Level(S.data)

    UI.Panel(130, 168, 546, 452, 14, S.col.panel, S.col.line, 1)
    UI.Text(154, 186, 19, "每周限购 · 硬通货（公会 Lv." .. lv .. "）", S.col.gold)
    for i, item in ipairs(Guild.WeeklyItems) do
        local y = 214 + (i - 1) * 66
        local bought = g.shop.bought[item.id] or 0
        local locked = lv < (item.minLevel or 1)
        local soldOut = bought >= item.limit
        UI.Panel(154, y, 500, 60, 10, locked and { 30, 28, 40, 255 } or S.col.panel2, S.col.line, 1)
        UI.Text(168, y + 6, 15, "[" .. item.rarity .. "] " .. item.name,
            locked and S.col.dim or S.col.text)
        UI.Text(168, y + 26, 11, item.desc, S.col.dim)
        UI.Text(168, y + 44, 11, "已购 " .. bought .. "/" .. item.limit, S.col.dim)

        if locked then
            UI.Button("guild_buy_" .. item.id, 510, y + 12, 128, 36,
                "Lv." .. item.minLevel .. " 解锁", function()
                    toast("公会等级不足：需要 Lv." .. item.minLevel)
                end, { fontSize = 12, enabled = false })
        else
            UI.Button("guild_buy_" .. item.id, 510, y + 12, 128, 36,
                soldOut and "本周已满" or (item.price .. " 币"), function()
                    local ok, msg = Guild.BuyWeekly(S.data, item.id)
                    commit(ok, msg)
                end, { fontSize = 13, enabled = (not soldOut) and g.coins >= item.price })
        end
    end

    UI.Panel(690, 168, 460, 452, 14, S.col.panel, S.col.line, 1)
    UI.Text(714, 186, 19, "局内特权（下次开局生效）", S.col.cyan)
    for i, perk in ipairs(Guild.Perks) do
        local y = 216 + (i - 1) * 78
        local owned = g.perks[perk.id] or 0
        local locked = lv < (perk.minLevel or 1)
        UI.Panel(714, y, 412, 68, 10, locked and { 30, 28, 40, 255 } or S.col.panel2, S.col.line, 1)
        UI.Text(728, y + 8, 15,
            "[" .. perk.rarity .. "] " .. perk.name .. (owned > 0 and ("  x" .. owned) or ""),
            locked and S.col.dim or S.col.text)
        UI.Text(728, y + 30, 11, perk.desc, S.col.dim)
        if locked then
            UI.Button("guild_perk_" .. perk.id, 1030, y + 18, 88, 32,
                "Lv." .. perk.minLevel .. " 解锁", function()
                    toast("公会等级不足：需要 Lv." .. perk.minLevel)
                end, { fontSize = 11, enabled = false })
        else
            UI.Button("guild_perk_" .. perk.id, 1030, y + 18, 88, 32,
                perk.price .. " 币", function()
                    local ok, msg = Guild.BuyPerk(S.data, perk.id)
                    commit(ok, msg)
                end, { fontSize = 13, enabled = g.coins >= perk.price })
        end
    end

    UI.Button("guild_convert", 714, 546, 200, 38, "币转生息 10:1", function()
        local ok, msg = Guild.ConvertToGold(S.data)
        commit(ok, msg)
    end, { fontSize = 13, enabled = g.coins >= 10 })

    UI.Button("guild_cosmetic", 930, 546, 196, 38, "纪念物 / 外观（二期）", function()
        toast("纪念物与外观素材尚未接入，本期先不开放购买", 2.6)
    end, { fontSize = 12, enabled = false })
end

-- ---------------------------------------------------------------- 科技
local function drawTech()
    local g = Guild.Roll(S.data)
    local cap = Guild.TechCap(S.data)
    local lv = Guild.Level(S.data)
    UI.Text(130, 176, 15,
        "科技上限随公会等级提升：当前 Lv." .. lv .. " 公会 → 每条支线最高 " .. cap
        .. " 级（满级公会 10 级）", S.col.dim)
    for i, b in ipairs(Guild.Tech) do
        local y = 204 + (i - 1) * 138
        local tl = g.tech[b.id] or 0
        local c = S.col[b.color] or S.col.cyan
        UI.Panel(130, y, 1000, 124, 14, S.col.panel, S.col.line, 1)
        UI.Text(154, y + 12, 19, b.name .. "  Lv." .. tl .. "/" .. Guild.TECH_MAX, c)
        UI.Text(154, y + 40, 12, b.effectText, S.col.dim)
        UI.Text(154, y + 60, 12, b.maxText, S.col.dim)
        UI.Text(154, y + 84, 12,
            "已投入 " .. UI.FormatNumber(Guild.TechSpent(b.id, tl)) .. " 币", S.col.dim)

        -- 等级格子（超出公会等级上限的部分压暗）
        for k = 1, Guild.TECH_MAX do
            local px = 470 + (k - 1) * 26
            local filled = k <= tl
            local unlocked = k <= cap
            UI.Panel(px, y + 16, 20, 20, 5,
                filled and c or (unlocked and { 44, 40, 58, 255 } or { 28, 26, 36, 255 }),
                unlocked and S.col.line or { 40, 38, 50, 255 }, 1)
        end

        if tl >= cap then
            if cap >= Guild.TECH_MAX then
                UI.Text(850, y + 80, 15, "已满级", S.col.green)
            else
                UI.Text(850, y + 72, 13,
                    "公会 Lv." .. lv .. " 上限 " .. cap .. " 级", S.col.dim)
                UI.Text(850, y + 92, 12,
                    "升到 Lv." .. (lv + 1) .. " 解锁到 " .. (cap + 2) .. " 级", S.col.orange)
            end
        else
            local cost = Guild.TechCost(b.id, tl + 1)
            UI.Button("guild_tech_" .. b.id, 862, y + 48, 240, 44,
                "升级 → Lv." .. (tl + 1) .. "（" .. cost .. " 币）", function()
                    local ok, msg = Guild.UpgradeTech(S.data, b.id)
                    commit(ok, msg)
                end, { fontSize = 14, enabled = g.coins >= cost,
                       fill = { 40, 52, 70, 255 }, stroke = { 76, 110, 150, 255 } })
        end
    end
    UI.Text(130, 618, 12,
        "满级后多余的贡献币可走「币转生息」通道兜底（10:1）", S.col.dim)
end

-- ---------------------------------------------------------------- 团本
local function raidBossName()
    for _, m in ipairs(Config.Monsters) do
        if m.id == Guild.RAID_BOSS_ID then return m.name end
    end
    return Guild.RAID_BOSS_ID
end

local function drawRaid()
    local g = Guild.Roll(S.data)
    local lv = Guild.Level(S.data)
    local tier = Guild.RaidTier(S.data)
    local info = Guild.RaidTierInfo(tier)
    local maxTier = Guild.RaidTierMax(S.data)
    local bossName = raidBossName()

    -- 异步共斗：先把本地输出补传，再按 TTL 拉一次共享血量池
    RaidCloud.Sync(S.data)
    -- 联机公会：服务端权威血量池优先；离线/未进会时退回本地 + 排行榜快照
    local netPool = GuildClient.RaidPool()
    local pool
    if netPool then
        pool = {
            available = true, server = true,
            bossMax = netPool.bossMax, dealt = netPool.dealt, remaining = netPool.remain,
            ratio = netPool.ratio, participants = math.max(1, netPool.participants),
            mine = netPool.myDamage, week = netPool.week, top = netPool.top,
        }
    else
        pool = RaidCloud.Pool(S.data)
    end

    UI.Panel(130, 168, 520, 452, 14, S.col.panel, S.col.line, 1)
    UI.Text(154, 184, 20, "公会团本 · " .. bossName, S.col.orange)
    UI.TextBox(154, 206, 472, 12,
        "每周一次（周一重置）。Boss 使用关底模型，数值按第 1 关关底计算；"
        .. "出场技能跟随主界面配置，个人贡献按输出量评 D~S。", S.col.dim)

    -- 档位 + BOSS
    UI.Panel(154, 244, 472, 52, 10, S.col.panel2, S.col.line, 1)
    UI.Text(168, 250, 13, "难度：" .. info.name .. "  ·  BOSS：" .. bossName, S.col.cyan)
    UI.Text(168, 270, 11,
        "Boss 伤害 x" .. info.atkMul .. "  ·  贡献币 x" .. info.coinMul
        .. "  ·  已解锁 " .. maxTier .. "/" .. #Guild.RAID_TIERS .. " 档", S.col.text)

    -- 共享血量池（异步共斗）
    local remainPct = math.floor((1 - pool.ratio) * 100 + 0.5)
    local dealtPct = math.floor(pool.ratio * 100 + 0.5)
    UI.Panel(154, 302, 472, 72, 10,
        pool.available and { 46, 34, 34, 255 } or { 32, 30, 40, 255 },
        pool.available and { 150, 90, 80, 255 } or S.col.line, 1)
    if pool.available then
        UI.Text(168, 308, 13,
            "公会共享血量池" .. (pool.server and "（服务端）" or "") .. " · 剩余 " .. remainPct .. "%",
            S.col.red)
        UI.Bar(168, 330, 300, 10, math.max(0, 1 - pool.ratio), S.col.red,
            { 60, 34, 34, 255 }, { 140, 80, 78, 255 })
        UI.Text(476, 326, 12, "已打掉 " .. dealtPct .. "%", S.col.gold)
        UI.Text(168, 348, 11,
            "参与 " .. pool.participants .. " 人  ·  我已输出 " .. UI.FormatNumber(pool.mine)
            .. (pool.remaining <= 0 and "  ·  Boss 已被推倒！" or ""), S.col.dim)
    else
        UI.Text(168, 308, 13, "共享血量池：当前离线", S.col.dim)
        UI.Text(168, 330, 11, "联网（TapTap 客户端）后自动同步全公会输出；本地仍可单独打", S.col.dim)
        UI.Text(168, 348, 11, "本地本周已输出 " .. UI.FormatNumber(pool.mine), S.col.dim)
    end

    UI.Text(154, 384, 12, "切换难度（公会 Lv." .. lv .. " 已解锁 " .. maxTier .. " 档）", S.col.dim)
    for i = 1, #Guild.RAID_TIERS do
        local ti = Guild.RAID_TIERS[i]
        local x = 154 + (i - 1) * 98
        local unlocked = i <= maxTier
        local active = (tier == i)
        UI.Button("guild_tier_" .. i, x, 402, 90, 32,
            unlocked and ti.name or (ti.name .. "·锁"), function()
                if not unlocked then
                    toast("公会 Lv." .. i .. " 解锁" .. ti.name .. "难度")
                    return
                end
                local ok, msg = Guild.SetRaidTier(S.data, i)
                commit(ok, msg)
            end, { fontSize = 13, enabled = unlocked,
                   fill = active and { 62, 44, 36, 255 }
                       or (unlocked and { 36, 34, 48, 255 } or { 28, 26, 36, 255 }),
                   stroke = active and S.col.orange or S.col.line })
    end

    local canRaid = Guild.RaidReady(S.data, S.dev)
    UI.Text(154, 444, 13, "我的本周状态：" ..
        (g.raid.done and ("已结算 · " .. (g.raid.tier and Guild.RaidTierInfo(g.raid.tier).name or "")
            .. " · 评级 " .. g.raid.grade .. "（输出 " .. g.raid.percent .. "%）")
            or "可挑战"), g.raid.done and S.col.dim or S.col.green)

    UI.Button("guild_raid_start", 154, 464, 300, 46,
        (g.raid.done and S.dev) and "再次挑战（测试）" or (g.raid.done and "本周已完成" or "挑战团本"),
        function()
            if not Guild.RaidReady(S.data, S.dev) then
                toast("本周团本已经结算过了")
                return
            end
            S.guild = false
            Run.StartRaid()
        end, { fontSize = 18, enabled = canRaid,
               fill = { 64, 40, 34, 255 }, stroke = { 150, 90, 60, 255 } })

    UI.Button("guild_pool_refresh", 470, 464, 156, 46, "刷新血量池", function()
        RaidCloud.Submit(S.data, true)
        RaidCloud.Refresh(true)
        toast("已刷新公会血量池")
    end, { fontSize = 13, enabled = pool.available })

    UI.Text(154, 516, 11, "团本里死亡不掉进度，按输出量结算；共享血量池按全公会累计输出计算。", S.col.dim)

    if S.dev then
        UI.Button("guild_reset_week", 154, 532, 380, 32,
            "一键重置（测试）：周限购 + 团本次数", function()
                local ok, msg = Guild.ResetWeeklyForTest(S.data)
                commit(ok, msg)
            end, { fontSize = 12, fill = { 56, 40, 36, 255 }, stroke = { 130, 80, 60, 255 } })
    end

    UI.Panel(690, 168, 460, 452, 14, S.col.panel, S.col.line, 1)
    UI.Text(714, 186, 20, "评级与奖励", S.col.gold)
    for i, row in ipairs(Guild.RAID_GRADES) do
        local y = 222 + (i - 1) * 52
        UI.Panel(714, y, 412, 44, 10, S.col.panel2, S.col.line, 1)
        UI.Text(730, y + 10, 20, row.grade,
            row.grade == "S" and S.col.gold or (row.grade == "A" and S.col.orange or S.col.text))
        UI.Text(790, y + 8, 12, "输出 ≥ Boss 血量 " .. row.min .. "%", S.col.dim)
        UI.Text(1090, y + 8, 17,
            math.floor(row.coins * info.coinMul + 0.5) .. " 币", S.col.gold,
            NVG_ALIGN_RIGHT + NVG_ALIGN_TOP)
    end

    UI.Text(714, 496, 12, "本周已获得团本贡献：" .. (g.raid.coins or 0) .. " 币", S.col.dim)
    UI.Text(714, 518, 12, "难度越高 Boss 伤害越高，贡献币也越多", S.col.dim)
    UI.Text(714, 540, 12, "BOSS 数值来源：第 1 关关底（瘟衰巨像模型）", S.col.dim)

    -- 公会输出前三（异步共斗）
    if pool.available and #RaidCloud.State().list > 0 then
        local parts = {}
        for i = 1, math.min(3, #RaidCloud.State().list) do
            local e = RaidCloud.State().list[i]
            local nm = e.nickname or ("行者#" .. tostring(e.userId))
            parts[#parts + 1] = nm .. " " .. UI.FormatNumber(e.dmg)
        end
        UI.Text(714, 566, 12, "输出前三：" .. table.concat(parts, "  ·  "), S.col.cyan)
    end
    UI.Text(714, 588, 11, "本周已上报：" .. UI.FormatNumber(pool.mine) .. " / 全公会 "
        .. UI.FormatNumber(pool.dealt), S.col.dim)
end

-- ---------------------------------------------------------------- 互助（战报）
local function drawSocial()
    local g = Guild.Roll(S.data)
    local offset = 0

    -- 联机会长/管理员：审批入会申请
    local gnet = GuildClient.guild
    if GuildClient.CanManage() and gnet and #(gnet.applies or {}) > 0 then
        UI.Text(130, 172, 15, "入会申请（同意后对方即可进会）", S.col.orange)
        for i, a in ipairs(gnet.applies) do
            if i > 3 then break end
            local y = 196 + (i - 1) * 44
            UI.Panel(130, y, 1000, 38, 10, S.col.panel2, S.col.line, 1)
            UI.Text(150, y + 10, 14, tostring(a.name or "行者") .. "  ·  ID " .. tostring(a.uid), S.col.text)
            UI.Button("guild_approve_" .. i, 930, y + 5, 90, 28, "同意", function()
                GuildClient.Approve(a.uid, function(resp)
                    toast(resp.ok and ("已同意 " .. tostring(a.name)) or (resp.msg or "操作失败"))
                end)
            end, { fontSize = 12, fill = { 42, 62, 46, 255 }, stroke = { 86, 140, 100, 255 } })
            UI.Button("guild_reject_" .. i, 1026, y + 5, 90, 28, "拒绝", function()
                GuildClient.Reject(a.uid, function(resp)
                    toast(resp.ok and "已拒绝" or (resp.msg or "操作失败"))
                end)
            end, { fontSize = 12, fill = { 56, 40, 40, 255 }, stroke = { 120, 76, 76, 255 } })
            offset = offset + 44
        end
        offset = offset + 8
    end

    UI.Text(130, 176 + offset, 15, "公会战报 · 点赞每次 +5 贡献币（今日 " .. g.likes .. "/5）", S.col.dim)
    local feed = Guild.Feed(S.data)
    for i, post in ipairs(feed) do
        local y = 204 + offset + (i - 1) * 84
        UI.Panel(130, y, 1000, 74, 12, S.col.panel, S.col.line, 1)
        UI.Text(152, y + 10, 14, post.author .. " · " .. post.title, S.col.cyan)
        UI.TextBox(152, y + 32, 700, 12, post.text, S.col.text)
        UI.Button("guild_like_" .. i, 1022, y + 20, 88, 34,
            post.liked and "已赞" or "点赞 +5", function()
                local ok, msg = Guild.Like(S.data, i)
                commit(ok, msg)
            end, { fontSize = 13, enabled = (not post.liked) and g.likes < 5 })
    end
    UI.Text(130, 620, 12,
        "战报由本地模拟生成，每天刷新；达到周上限后点赞不产出贡献币，但仍可互动。", S.col.dim)
end

-- ---------------------------------------------------------------- 入口
function GuildUI.Draw()
    -- 打开公会界面时自动同步一次（内部有频率限制，单独打开界面不会被云请求刷屏）
    if GuildClient.Poll then GuildClient.Poll(S.time or os.time()) end
    nvgBeginPath(S.ctx)
    nvgRect(S.ctx, 0, 0, Config.DESIGN_W, Config.DESIGN_H)
    nvgFillColor(S.ctx, nvgRGBA(0, 0, 0, 200))
    nvgFill(S.ctx)

    UI.Panel(90, 48, 1100, 624, 18, { 28, 24, 38, 252 }, S.col.line, 1)
    drawHeader()

    local tab = S.guildTab or 1
    if tab == 1 then drawHome()
    elseif tab == 2 then drawShop()
    elseif tab == 3 then drawTech()
    elseif tab == 4 then drawRaid()
    else drawSocial() end

    -- 文本输入框（申请加入公会用；Enter 提交 / Esc 取消由 main.lua 处理）
    local gi = S.guildInput
    if gi and gi.active then
        nvgBeginPath(S.ctx)
        nvgRect(S.ctx, 0, 0, Config.DESIGN_W, Config.DESIGN_H)
        nvgFillColor(S.ctx, nvgRGBA(0, 0, 0, 210))
        nvgFill(S.ctx)

        local px, py, pw, ph = 290, 150, 700, 410
        UI.Panel(px, py, pw, ph, 14, { 30, 34, 30, 252 }, S.col.line, 1)
        UI.Text(px + 24, py + 16, 18, gi.title or "输入", S.col.text)
        UI.Text(px + 24, py + 44, 12, gi.hint or "", S.col.dim)

        local bx, by, bw, bh = px + 24, py + 64, pw - 48, 44
        UI.Panel(bx, by, bw, bh, 8, { 22, 24, 22, 255 }, S.col.cyan, 1)
        local shown = (gi.value and gi.value ~= "") and gi.value or "点这里输入 / 点下方键盘"
        UI.Text(bx + 14, by + bh / 2, 16, shown,
            (gi.value and gi.value ~= "") and S.col.text or S.col.dim,
            NVG_ALIGN_LEFT + NVG_ALIGN_MIDDLE)

        -- 输入辅助：只接受字母 / 数字 / - / _
        local function giAppend(ch)
            if not ch:match("^[%w%-_]$") then return end
            local v = gi.value or ""
            if utf8.len(v) >= (gi.maxLen or 40) then return end
            gi.value = v .. ch
        end
        local function giBack()
            local v = gi.value or ""
            if v == "" then return end
            local n = utf8.len(v) or 0
            if n <= 1 then gi.value = ""; return end
            local cut = utf8.offset(v, n)
            gi.value = cut and v:sub(1, cut - 1) or ""
        end
        local function ShowKb()
            pcall(function()
                if input and input.SetScreenKeyboardVisible then
                    input:SetScreenKeyboardVisible(true)
                end
            end)
        end

        -- 点输入框：尝试唤起系统软键盘（可粘贴 / 输入法）；内置键盘始终可用
        UI.Region("guild_input_box", bx, by, bw, bh, function() ShowKb() end)

        -- 内置键盘（公会用字母数字 ID，不依赖系统输入法）
        local KB_ROWS = { "1234567890-", "QWERTYUIOP_", "ASDFGHJKL", "ZXCVBNM" }
        local kw, kh, gap = 54, 38, 5
        local x0 = px + (pw - (11 * kw + 10 * gap)) / 2
        local y0 = py + 122
        for r, row in ipairs(KB_ROWS) do
            local y = y0 + (r - 1) * (kh + gap)
            local cx = x0
            for i = 1, #row do
                local ch = row:sub(i, i)
                UI.Button("gk_" .. ch, cx, y, kw, kh, ch, function() giAppend(ch) end,
                    { fontSize = 16, fill = { 40, 44, 42, 255 }, stroke = S.col.line,
                      press = true })
                cx = cx + kw + gap
            end
            if r == 3 then
                UI.Button("gk_del", cx, y, kw * 2 + gap, kh, "退格", function() giBack() end,
                    { fontSize = 13, fill = { 52, 42, 42, 255 }, stroke = S.col.line,
                      press = true })
            elseif r == 4 then
                UI.Button("gk_clear", cx, y, kw * 2 + gap, kh, "清空", function()
                    gi.value = ""
                end, { fontSize = 13, fill = { 52, 42, 42, 255 }, stroke = S.col.line,
                      press = true })
            end
        end

        local byBot = py + 314
        UI.Button("guild_input_cancel", px + 24, byBot, 96, 40, "取消", function()
            gi.active = false
            pcall(function()
                if input and input.SetScreenKeyboardVisible then
                    input:SetScreenKeyboardVisible(false)
                end
            end)
        end, { fontSize = 13 })
        UI.Button("guild_input_ok", px + pw - 120, byBot, 96, 40, "提交", function()
            gi.active = false
            pcall(function()
                if input and input.SetScreenKeyboardVisible then
                    input:SetScreenKeyboardVisible(false)
                end
            end)
            local cb = gi.onDone
            gi.onDone = nil
            if cb then cb(gi.value) end
        end, { fontSize = 14, accent = S.col.green, fill = { 40, 74, 52, 255 },
          stroke = { 90, 150, 105, 255 } })

        UI.Text(px + 136, byBot + 12, 11,
            "只接受字母 / 数字 / - / _　·　Enter 提交 · Esc 取消　·　也可以直接点输入框用系统键盘",
            S.col.dim)
    end
end

return GuildUI
