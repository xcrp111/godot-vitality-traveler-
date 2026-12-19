-- Menu.lua — 主菜单 / 运动结算 / 角色升级 / 技能配置

local Config = require "Config"
local Save = require "Save"
local UI = require "UI"
local S = require "State"
local Run = require "Run"
local Combat = require "Combat"
local Audio = require "Audio"
local Sfx = require "Sfx"
local KbLayout = require "KbLayout"
local Guild = require "Guild"
local GuildUI = require "GuildUI"
local Economy = require "Economy"
local Camp = require "Camp"
local CampUI = require "CampUI"
local BagUI = require "BagUI"
local PetUI = require "PetUI"
local FarmUI = require "FarmUI"
local RankUI = require "RankUI"
local FarmWalk = require "FarmWalk"
local CharArt = require "CharArt"
local Farm = require "Farm"
local Cloud = require "Cloud"
local PetData = require "PetData"
local Pet = require "Pet"
local Biomes = require "Biomes"
local Characters = require "Menu.Characters"
local Overlays = require "Menu.Overlays"
local Settings = require "Menu.Settings"
local TestLab = require "Menu.TestLab"
local Compendium = require "Menu.Compendium"

local Menu = {}

-- 拆分到 Menu/*.lua 的 public API 转发
Menu.DrawEndless = Characters.DrawEndless
Menu.DrawCharacter = Characters.DrawCharacter
Menu.DrawClassDetail = Characters.DrawClassDetail
Menu.DrawSports = Characters.DrawSports
Menu.DrawLevels = Characters.DrawLevels

-- 拆分到 Menu/*.lua 的 public API 转发
Menu.OverlayActive = Overlays.OverlayActive
Menu.UpdateOverlays = Overlays.UpdateOverlays
Menu.OverlayPointer = Overlays.OverlayPointer
Menu.DrawOverlays = Overlays.DrawOverlays
Menu.DrawHealth = Overlays.DrawHealth

-- 拆分到 Menu/*.lua 的 public API 转发
Menu.DrawSettings = Settings.DrawSettings

-- 拆分到 Menu/*.lua 的 public API 转发
Menu.DrawTestLab = TestLab.DrawTestLab
Menu.DrawResetConfirm = TestLab.DrawResetConfirm



-- 拆分到 Menu/*.lua 的 public API 转发
Menu.DrawCompendium = Compendium.DrawCompendium

local function DrawStat(x, y, label, value)
    UI.Text(x, y, 18, label, S.col.dim)
    UI.Text(x + 150, y, 22, value, S.col.text)
end

local function FixLoadout()
    local data = S.data
    Config.SetClass(Save.ActiveClass(data))
    local loadout = Save.Loadout(data)
    local classLevel = Save.ClassLevel(data)
    local unlocked = Save.UnlockedSkills(classLevel)
    local used = {}
    local changed = false
    for i = 1, 3 do
        local id = loadout[i]
        if not Save.IsSkillUnlocked(classLevel, id) then
            if loadout[i] ~= 0 then changed = true end
            loadout[i] = 0
        else
            used[id] = true
        end
    end
    for i = 1, 3 do
        if loadout[i] == 0 then
            for _, id in ipairs(unlocked) do
                if not used[id] then
                    loadout[i] = id
                    used[id] = true
                    changed = true
                    break
                end
            end
        end
    end
    if changed then
        Save.Write(data)
    end
end
Menu.FixLoadout = FixLoadout

local LevelCards = require "LevelCards"

local function StartLevel()
    LevelCards.Open(S.selectedLevel)
end

local function ClassStatusLines()
    local class = Config.PlayerClass
    if class == "spearman" then
        return {
            "枪势：打满一套三段普攻获得 1 层（最多 3 层）；持有枪势时普攻范围 +1 格并施加失衡。",
            "失衡：最多 2 层、3 秒，敌人移速 -12%；消耗枪势的技能命中带挫裂目标触发震荡。",
            "三段枪式：5 秒内强化 3 次普攻，1A +40% 攻击、2A 吸血 25%、3A 强制击飞。",
        }
    elseif class == "ranger" then
        return {
            "猎痕：普攻命中施加，每层使目标受到的普攻伤害 +14%，最多 5 层。",
            "狩猎冲动：疾退腾挪获得 1 层（最多 3 层），每层攻速 +8%。",
            "追猎：失衡 + 猎痕触发，短时间提升自身攻速与移速。",
        }
    elseif class == "mage" then
        return {
            "元素亲和：出战 3 个同系技能触发专精（火：伤害 +25%；冰：控制 +50%；电：冷却 -20%），1 火 1 冰 1 电触发元素共鸣（全元素 +10%）。",
            "燃烧 / 冰冻：火技能挂燃烧，冰技能挂冰冻；火打冰冻触发融化，冰打燃烧触发蒸发。",
            "过载：电系技能命中燃烧/冰冻目标时，每个状态额外 +30% 伤害。",
        }
    end
    return {
        "剑意：普攻命中叠 1 层（最多 5 层），每层普攻伤害 +6%；5 层触发剑气爆发（1.5 倍范围伤害 + 1 层挫裂）。",
        "挫裂：每层使目标受到的全部物理伤害 +12%，最多 5 层，持续 4 秒、每秒掉 1 层；剑意 ≥3 层时普攻叠加挫裂。",
        "无敌：突进期间免疫伤害。格挡：1 秒内完全免伤（可连挡多次），格挡成功反击剑气、获得剑意并返还冷却。",
    }
end

function Menu.DrawSkillPicker()
    local slot = S.skillPicker or 1
    local data = S.data
    Config.SetClass(Save.ActiveClass(data))
    local loadout = Save.Loadout(data)
    local classLevel = Save.ClassLevel(data)

    nvgBeginPath(S.ctx)
    nvgRect(S.ctx, 0, 0, Config.DESIGN_W, Config.DESIGN_H)
    nvgFillColor(S.ctx, nvgRGBA(0, 0, 0, 195))
    nvgFill(S.ctx)

    UI.Panel(220, 36, 840, 648, 18, { 28, 24, 38, 250 }, S.col.line, 1)
    UI.Text(260, 62, 28, "选择出战技能 · 第 " .. slot .. " 格", S.col.text)
    UI.Text(260, 100, 15, "已解锁的技能可以自由搭配，同一技能不能重复装备", S.col.dim)

    for idx, sk in ipairs(Config.Skills) do
        local col = (idx - 1) % 3
        local row = math.floor((idx - 1) / 3)
        local x = 240 + col * 260
        local y = 132 + row * 150
        local w, h = 245, 132

        local unlocked = Save.IsSkillUnlocked(classLevel, sk.id)
        local equippedSlot = 0
        for j = 1, 3 do
            if loadout[j] == sk.id then equippedSlot = j end
        end
        local isCurrent = equippedSlot == slot

        local fill = { 40, 36, 52, 255 }
        local stroke = S.col.line
        local nameColor = S.col.text
        if not unlocked then
            fill = { 32, 30, 40, 255 }
            nameColor = { 110, 106, 120, 255 }
        elseif isCurrent then
            fill = { 38, 62, 72, 255 }
            stroke = S.col.cyan
        elseif equippedSlot > 0 then
            stroke = { 90, 120, 150, 255 }
        end

        UI.Panel(x, y, w, h, 12, fill, stroke, isCurrent and 3 or 1)
        UI.Text(x + 14, y + 10, 17, sk.name, nameColor)
        UI.TextBox(x + 14, y + 34, w - 28, 10.5, sk.desc or "", S.col.dim)
        UI.Text(x + 14, y + 112, 10, string.format("冷却 %.1f 秒", sk.cd), S.col.dim)

        if not unlocked then
            UI.Text(x + w - 14, y + 10, 12, "Lv." .. sk.unlockLevel .. " 解锁",
                { 120, 110, 130, 255 }, NVG_ALIGN_RIGHT + NVG_ALIGN_TOP)
        elseif isCurrent then
            UI.Text(x + w - 14, y + 10, 12, "当前装备", S.col.cyan,
                NVG_ALIGN_RIGHT + NVG_ALIGN_TOP)
        elseif equippedSlot > 0 then
            UI.Text(x + w - 14, y + 10, 11, "第 " .. equippedSlot .. " 格 · 交换", S.col.dim,
                NVG_ALIGN_RIGHT + NVG_ALIGN_TOP)
        end

        if unlocked and not isCurrent then
            UI.Region("pick_" .. idx, x, y, w, h, function()
                local prev = loadout[slot]
                loadout[slot] = sk.id
                if equippedSlot > 0 then
                    loadout[equippedSlot] = prev
                end
                Save.Write(S.data)
                S.skillPicker = false
            end, true)
        end
    end

    UI.Text(260, 580, 14, "状态说明", S.col.gold)
    local lines = ClassStatusLines()
    for i, line in ipairs(lines) do
        UI.Text(260, 602 + (i - 1) * 18, 10.5, line, S.col.dim)
    end

    UI.Button("picker_close", 850, 612, 170, 40, "关闭", function()
        S.skillPicker = false
    end, { fontSize = 16 })
end










-- ---------------------------------------------------------------- 图鉴：宠物（按《宠物系统（最新）》的 42 只）


-- ---------------------------------------------------------------- 测试模式



Menu.StartTestRun = TestLab.StartTestRun



-- ---------------------------------------------------------------- 设置（左侧分类 + 右侧列表）

Menu.ApplyFps = Settings.ApplyFps

-- 单行：左标题（可带说明），右侧控件区从 x=790 开始




function Menu.Draw()
    local data = S.data
    FixLoadout()
    if S.compendium then
        Menu.DrawCompendium()
        return
    end
    if S.settings then
        Menu.DrawSettings()
        return
    end
    if S.healthTasks then
        Menu.DrawHealth()
        return
    end
    if S.endlessPanel then
        Menu.DrawEndless()
        return
    end
    if S.pet then
        PetUI.Draw()
        return
    end
    if S.bag then
        BagUI.Draw()
        return
    end
    if S.camp then
        CampUI.Draw()
        return
    end
    if S.guild then
        GuildUI.Draw()
        return
    end
    if S.test then
        Menu.DrawTestLab()
        return
    end
    if S.classDetail then
        Menu.DrawClassDetail()
        return
    end
    if S.skillPicker then
        Menu.DrawSkillPicker()
        return
    end
    if S.farm then
        FarmUI.Draw()
        return
    end
    if S.rank then
        RankUI.Draw()
        return
    end

    -- 标题
    UI.Text(64, 42, 46, Config.GAME_TITLE, S.col.text)
    UI.Text(66, 100, 18, "把每一步，走成力量。", S.col.dim)
    UI.Text(1216, 88, 14, "v" .. Config.VERSION, S.col.dim, NVG_ALIGN_RIGHT + NVG_ALIGN_TOP)
    UI.Button("codex", 1076, 34, 108, 40, "图鉴", function()
        S.compendium = true
        S.compendiumTab = 1
        S.codexPage = 1
    end, { fontSize = 15 })
    UI.Button("bag", 496, 34, 108, 40, "背包", function()
        S.bag = true
        S.bagPage = 1
    end, { fontSize = 15, accent = S.col.orange })
    UI.Button("pet", 612, 34, 108, 40, "宠物", function()
        S.pet = true
        S.petTab = S.petTab or 1
        S.petPickLow = false
    end, { fontSize = 15, accent = S.col.purple })
    UI.Button("camp", 728, 34, 108, 40, "营地", function()
        S.camp = true
        S.campTab = S.campTab or 1
    end, { fontSize = 15, accent = S.col.gold })
    UI.Button("guild", 844, 34, 108, 40, "公会", function()
        S.guild = true
        S.guildTab = S.guildTab or 1
    end, { fontSize = 16, accent = S.col.cyan })
    UI.Button("settings", 960, 34, 108, 40, "设置", function()
        S.settings = true
    end, { fontSize = 15 })

    -- 左：角色
    UI.Panel(64, 138, 560, 402, 16, S.col.panel, S.col.line, 1)
    UI.Text(88, 160, 22, "角色", S.col.gold)
    local classBtnX = 296
    for _, cid in ipairs({ "swordsman", "spearman", "ranger", "mage" }) do
        local c = Config.Classes[cid]
        if c then
            local active = Save.ActiveClass(data) == cid
            UI.Button("class_" .. cid, classBtnX, 154, 76, 34, c.name, function()
                if Save.ActiveClass(data) == cid then return end
                Save.SetClass(data, cid)
                FixLoadout()
                S.testBuffs = {}
                S.testSkills = {}
                S.testSkillOrder = {}
        S.testSkillOrder = {}
                S.testDetail = nil
                S.selectedLevel = math.min(Save.MaxPlayable(data), math.max(1, S.selectedLevel))
                UI.SetToast("已切换到 " .. c.name, 2.0)
            end, {
                fontSize = 14,
                fill = active and { 48, 70, 92, 255 } or { 36, 32, 48, 255 },
                stroke = active and S.col.cyan or S.col.line,
            })
            classBtnX = classBtnX + 80
        end
    end
    local classLevel = Save.ClassLevel(data)
    local cost = Save.NextCost(data)
    local accountLv = Economy.AccountLevel(data)
    local accNeed, accRemain = Economy.AccountNext(data)
    -- 金币只在关卡内看（右上角），主菜单不再显示
    DrawStat(88, 196, "精粹（局外）", UI.FormatNumber(Economy.Essence(data)))
    DrawStat(88, 224, Config.Class().name .. "等级", "Lv." .. classLevel)
    DrawStat(88, 252, "升级需要", cost and UI.FormatNumber(cost) or "已满级")
    DrawStat(88, 280, "账号等级", "Lv." .. accountLv)
    -- 进度条只衬在「累计 a / b」这段文字下面，不把标题和 Lv.a 包进去
    do
        local barX, barY, barW, barH = 358, 274, 246, 26
        local base = Economy.AccountBase(accountLv)
        local earned = math.floor(data.essenceEarned or 0)
        local ratio = (earned - base) / math.max(1, accNeed - base)
        ratio = math.max(0, math.min(1, ratio))
        UI.Panel(barX, barY, barW, barH, 7, { 26, 22, 42, 255 }, S.col.line, 1)
        if ratio > 0 then
            UI.Panel(barX + 1, barY + 1, math.max(8, math.floor((barW - 2) * ratio)), barH - 2, 6,
                { 108, 68, 180, 255 })
        end
        UI.Text(barX + 10, barY + 4, 16,
            string.format("累计 %s / %s", UI.FormatNumber(earned), UI.FormatNumber(accNeed)), S.col.text)
    end
    DrawStat(88, 308, "连续健康", data.streak .. " 天 · " .. Economy.StreakName(data.streak, Config.ActivityPercent(data.todaySteps)))
    DrawStat(88, 336, "技能点", tostring(data.skillPoints))

    local costText
    local canLevel = false
    if cost then
        local needGate, gateName = Config.LevelGate(classLevel + 1)
        if needGate > 0 and data.streak < needGate then
            costText = "需连续 " .. needGate .. " 天（" .. gateName .. "）"
        elseif Economy.Essence(data) < cost then
            costText = string.format("升级到 Lv.%d · 需 %d 精粹（还差 %d）",
                classLevel + 1, cost, math.ceil(cost - Economy.Essence(data)))
        else
            costText = string.format("升级到 Lv.%d · 消耗 %d 精粹", classLevel + 1, cost)
            canLevel = true
        end
    else
        costText = Config.Class().name .. "已满级"
    end
    UI.Button("levelup", 88, 392, 512, 42, costText, function()
        local ok, msg = Save.LevelUp(S.data)
        UI.SetToast(msg, 2.4)
        if ok then FixLoadout() end
    end, { enabled = canLevel, accent = S.col.green, fontSize = 15 })

    UI.Text(88, 440, 12, "点上面的职业按钮决定给谁升级；升级直接从「精粹」里扣，精粹只来自每日运动结算", S.col.dim)

    UI.Text(88, 462, 18, "出战技能（点一下切换）", S.col.dim)
    local loadout = Save.Loadout(data)
    for i = 1, 3 do
        local x = 88 + (i - 1) * 168
        local id = loadout[i]
        local sk = Config.SkillByID(id)
        local label
        local enabled = true
        if sk and Save.IsSkillUnlocked(classLevel, id) then
            label = sk.short .. " · " .. sk.name
        else
            label = "空位"
        end
        UI.Button("slot" .. i, x, 492, 152, 44, label, function()
            S.skillPicker = i
        end, { fontSize = 16, enabled = enabled, accent = S.col.cyan })
    end

    -- 右：今日运动
    UI.Panel(656, 138, 560, 402, 16, S.col.panel, S.col.line, 1)
    UI.Text(680, 160, 22, "今日运动", S.col.gold)

    local steps = data.todaySteps
    UI.Text(680, 200, 54, UI.FormatNumber(steps), S.col.text)
    UI.Text(680 + 220, 228, 18, "步", S.col.dim)

    -- 精粹预估（2 表口径：档位累加 × 连击倍率 + 固定项）
    local pct = Config.ActivityPercent(steps)
    local nextStreak = data.streak
    if pct >= Config.Economy.streakGatePercent then
        local dayNum = math.floor(os.time() / 86400) + (data.dayOffset or 0)
        if data.lastActiveDay == dayNum - 1 then
            nextStreak = data.streak + 1
        elseif data.lastActiveDay ~= dayNum then
            nextStreak = 1
        end
    else
        nextStreak = 0
    end
    local gain, detail = Economy.PreviewDaily(data, steps, nextStreak)
    local stateName = Economy.BodyStateName(data)
    UI.Text(680, 264, 18, string.format("超静息消耗 %.1f%%  ·  %s", pct, stateName),
        S.col.cyan)
    UI.Text(680, 290, 17, string.format("预计 +%d 精粹 = 阶梯 %d×%d + 固定 %d",
        gain, detail.tiered, detail.mult, detail.fixed), S.col.gold)

    local bf = Economy.BodyFat(data)
    UI.Text(680, 320, 15, string.format("体脂率 %d%%（≥%d%% 算超重肥胖，走另一条单价阶梯）",
        bf, Config.Economy.overweightFat), S.col.dim)
    UI.Button("bf_minus", 1006, 314, 44, 26, "-", function()
        Economy.AddBodyFat(S.data, -1)
        Save.Write(S.data)
    end, { fontSize = 18 })
    UI.Button("bf_plus", 1056, 314, 44, 26, "+", function()
        Economy.AddBodyFat(S.data, 1)
        Save.Write(S.data)
    end, { fontSize = 18 })
    UI.Button("bf_25", 1106, 314, 56, 26, "25%", function()
        S.data.bodyFat = Config.Economy.overweightFat
        Save.Write(S.data)
        UI.SetToast("体脂率设为 " .. Config.Economy.overweightFat .. "%（超重肥胖档）", 2.0)
    end, { fontSize = 13 })

    UI.Button("step_minus", 680, 352, 120, 44, "-1000", function()
        if S.data.claimed then return end
        S.data.todaySteps = math.max(0, S.data.todaySteps - 1000)
        Save.Write(S.data)
    end, { fontSize = 18, enabled = not data.claimed })
    UI.Button("step_plus", 812, 352, 120, 44, "+1000", function()
        if S.data.claimed then return end
        S.data.todaySteps = math.min(50000, S.data.todaySteps + 1000)
        Save.Write(S.data)
    end, { fontSize = 18, enabled = not data.claimed })

    local claimLabel = data.claimed and "今日已领取" or "记录步数并领取"
    UI.Button("health_tasks", 1110, 404, 100, 50, "健康任务", function()
        S.healthTasks = true
    end, { fontSize = 15, fill = { 40, 52, 74, 255 }, stroke = S.col.cyan })
    UI.Button("claim", 680, 404, 420, 50, claimLabel, function()
        local total, unlocks, streak, rEss, rSp, extraEss, lvUp = Save.Claim(S.data, S.data.todaySteps)
        S.selectedLevel = S.data.unlocked
        if total > 0 or unlocks > 0 or rEss > 0 then
            local msg = string.format("获得 %d 精粹，解锁 %d 关，连续 %d 天",
                total + (extraEss or 0), unlocks, streak)
            if (extraEss or 0) > 0 then
                msg = msg .. string.format("（早睡奖励精粹 +%d）", extraEss)
            end
            if rEss > 0 then msg = msg .. string.format("；连续奖励 +%d 精粹 +%d 技能点", rEss, rSp) end
            if (lvUp or 0) > 0 then msg = msg .. string.format("；账号升到 Lv.%d（+%d 技能点）",
                Economy.AccountLevel(S.data), lvUp) end
            UI.SetToast(msg, 3.4)
        else
            UI.SetToast("今天已经领取过了", 2.0)
        end
    end, { fontSize = 19, enabled = not data.claimed, accent = S.col.gold })

    local unlockCount = 0
    for _, need in ipairs(Config.StepUnlockThresholds) do
        if steps >= need then unlockCount = unlockCount + 1 end
    end
    -- 步数解锁进度条：距离下一档还差多少步
    local tiers = Config.StepUnlockThresholds
    local nextNeed, prevNeed = nil, 0
    for _, need in ipairs(tiers) do
        if steps < need then
            nextNeed = need
            break
        end
        prevNeed = need
    end
    local tierRatio = nextNeed and ((steps - prevNeed) / math.max(1, nextNeed - prevNeed)) or 1
    UI.Text(680, 462, 15, nextNeed
        and string.format("步数解锁 %s / %s（下一档第 %d/%d 档）", UI.FormatNumber(steps),
            UI.FormatNumber(nextNeed), unlockCount + 1, #tiers)
        or string.format("步数解锁全部完成（%d 档）", #tiers), S.col.cyan)
    UI.Bar(680, 484, 420, 12, tierRatio, nextNeed and S.col.cyan or S.col.green,
        { 26, 22, 36, 255 }, S.col.line)
    -- 档位刻度（2000 / 8000 / 12000 在进度条上的位置）
    if nextNeed then
        for _, need in ipairs(tiers) do
            if need > prevNeed and need <= nextNeed then
                local px = 680 + math.floor(420 * (need - prevNeed) / math.max(1, nextNeed - prevNeed)) - 1
                UI.Line(px, 480, px, 500, S.col.text, 2)
            end
        end
    end
    local maxPlayable = Save.MaxPlayable(data)
    local clearedCount = math.min(20, data.stageCleared or 0)
    UI.Text(680, 504, 15,
        string.format("关卡进度：已通关 %d 关 · 可挑战 1 ~ %d", clearedCount, maxPlayable), S.col.dim)
    if maxPlayable < data.unlocked then
        UI.Text(680, 524, 13,
            string.format("通关第 %d 关后才会开放新关卡（步数已够 %d 关）", maxPlayable, data.unlocked), S.col.orange)
    end

    -- 底部：关卡选择 + 开始
    local maxLv = Save.MaxPlayable(data)
    UI.Button("lv_minus", 318, 580, 56, 56, "-", function()
        S.selectedLevel = math.max(1, S.selectedLevel - 1)
    end, { fontSize = 26 })
    UI.Panel(384, 580, 260, 56, 10, S.col.panel2, S.col.line, 1)
    UI.Text(514, 608, 24, "第 " .. S.selectedLevel .. " 关", S.col.text,
        NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    UI.Button("lv_plus", 654, 580, 56, 56, "+", function()
        S.selectedLevel = math.min(maxLv, S.selectedLevel + 1)
    end, { fontSize = 26 })

    UI.Button("start", 724, 574, 248, 68, "开始第 " .. S.selectedLevel .. " 关",
        StartLevel, { fontSize = 24, accent = S.col.green, fill = { 40, 74, 52, 255 } })

    -- 无尽模式：主线通关第 10 关后解锁
    local endlessOpen = Save.EndlessUnlocked(data)
    local erec = Save.EndlessRecords(data)
    UI.Button("endless", 984, 574, 232, 68,
        endlessOpen and "无尽模式" or ("通关第 " .. Config.Endless.unlockStage .. " 关解锁"),
        function()
            S.endlessPanel = true
        end, {
            fontSize = endlessOpen and 22 or 14,
            enabled = endlessOpen,
            fill = endlessOpen and { 46, 42, 72, 255 } or { 34, 32, 42, 255 },
            stroke = endlessOpen and S.col.purple or S.col.line,
        })
    if endlessOpen then
        UI.Text(1100, 648, 13, "最高 第 " .. erec.best .. " 层 · 勋章 Lv." .. erec.medal,
            S.col.dim, NVG_ALIGN_CENTER + NVG_ALIGN_TOP)
    end

    -- 开发模式（正式发布时把 State.lua 里的 S.dev 改成 false 即可整块隐藏）
    if S.dev then
        local dvx, dvy, dvw, dvh = 64, 648, 118, 32
        local function DevX(i) return dvx + (i - 1) * (dvw + 10) end
        UI.Button("devnextday", DevX(1), dvy, dvw, dvh, "下一天", function()
            Save.NextDay(S.data)
            UI.SetToast("已进入下一天，记得重新记录步数并领取", 2.4)
        end, { fontSize = 14, fill = { 40, 58, 48, 255 }, stroke = { 80, 130, 96, 255 } })
        UI.Button("devtest", DevX(2), dvy, dvw, dvh, "测试模式", function()
            S.test = true
            S.testPage = 1
        end, { fontSize = 14, fill = { 40, 52, 74, 255 }, stroke = { 80, 110, 160, 255 } })
        UI.Button("devunlock", DevX(3), dvy, dvw, dvh, "解锁关卡", function()
            Save.DebugUnlockAll(S.data)
            S.selectedLevel = Save.MaxPlayable(S.data)
            UI.SetToast("已解锁到第 20 关", 2.0)
        end, { fontSize = 14, fill = { 44, 56, 44, 255 }, stroke = { 96, 140, 96, 255 } })
        UI.Button("devexp", DevX(4), dvy, dvw, dvh, "精粹 +1000", function()
            Economy.AddEssence(S.data, 1000)
            Save.Write(S.data)
            UI.SetToast("精粹 +1000", 1.8)
        end, { fontSize = 14, fill = { 44, 52, 70, 255 }, stroke = { 90, 110, 150, 255 } })
        UI.Button("devgold", DevX(5), dvy, dvw, dvh, "金币 +1000", function()
            local got = Economy.AddGold(S.data, 1000)
            Save.Write(S.data)
            UI.SetToast("金币 +" .. got .. "（上限 " .. Economy.GoldCap(S.data) .. "）", 1.8)
        end, { fontSize = 14, fill = { 58, 52, 36, 255 }, stroke = { 140, 120, 70, 255 } })
        UI.Button("devreset", DevX(6), dvy, dvw, dvh, "重置存档", function()
            S.confirmReset = true
        end, { fontSize = 14, fill = { 66, 40, 44, 255 }, stroke = { 130, 76, 82, 255 } })
        UI.Text(64, 686, 12,
            "开发模式：推进日期 / 自选强化与怪物测试 / 解锁关卡 / 加精粹金币 / 清空存档（发布前把 State.lua 的 dev 改成 false）",
            S.col.dim)
    end

    UI.Text(64, 703, 12, "手机：左下摇杆 + 右下技能键　桌面：WASD 移动 / J K L 技能 / SPACE 平A / E 道具 / Tab 强化面板　普攻自动锁敌", S.col.dim)

    if S.confirmReset then
        Menu.DrawResetConfirm()
    end
end

-- ---------------------------------------------------------------- 健康任务（维度二：喝水 / 早睡 / 冥想 / 久坐提醒）


-- 弹层是否占据输入


-- 返回 true = 这次输入被弹层吃掉了（外面不要再处理）

-- 久坐提醒 / 冥想 弹层（画在所有界面最上层）


-- ---------------------------------------------------------------- 无尽模式
-- 设计文档：无尽模式.docx
--   解锁：主线通关第 10 关
--   单层 3×3 共 9 个房间，清掉本层 Boss 房就进下一层
--   强度：等效主线关卡 = 层数 + 9（每层 +1 关）
--   强化上限 10 个，满了以后每过一次结算改成「拿 1 个换掉 1 个」


-- ================================================================ 主界面子面板
-- 场景里的三个入口分别只打开对应模块：
--   生命之书 → DrawCharacter（只看角色）
--   运动之泉 → DrawSports（只看今日运动）
--   右下选关 → DrawLevels（只选关）
-- 背景统一用一层遮罩 + 居中面板，右上角「← 返回场景」由 SceneUI.DrawPanelBack 画。


-- ---------------------------------------------------------------- 角色

-- ---------------------------------------------------------------- 角色数值 / 形象
-- 选角色时的详细面板：左边看形象，右边看真实数值（不含局内强化）




-- ---------------------------------------------------------------- 今日运动

-- ---------------------------------------------------------------- 选关


-- 拆分模块依赖注入（模块内可见的 local 名由此提供）
local function BuildDeps()
    return {
        -- @deps-begin
        Menu = Menu, Config = Config, S = S, UI = UI, Run = Run, Save = Save, Sfx = Sfx,
        Pet = Pet, PetData = PetData, CharArt = CharArt, Combat = Combat, Biomes = Biomes,
        Audio = Audio, Cloud = Cloud, Farm = Farm, FarmWalk = FarmWalk, Economy = Economy,
        KbLayout = KbLayout, LevelCards = LevelCards, DrawStat = DrawStat, FixLoadout = FixLoadout,
        -- @deps-end
    }
end

local function AttachModules()
    local d = BuildDeps()
    Characters.Attach(d)
    Overlays.Attach(d)
    Settings.Attach(d)
    TestLab.Attach(d)
    Compendium.Attach(d)
end

AttachModules()

return Menu
