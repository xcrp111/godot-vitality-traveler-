-- Menu/Characters.lua — 由 Menu.lua 拆分而来（纯搬家，逻辑未改）
local M = {}

local Menu, CharArt, Config, DrawStat, Economy, FixLoadout, LevelCards, Run, S, Save, UI

---@param d table
function M.Attach(d)
    Menu = d.Menu
    CharArt = d.CharArt
    Config = d.Config
    DrawStat = d.DrawStat
    Economy = d.Economy
    FixLoadout = d.FixLoadout
    LevelCards = d.LevelCards
    Run = d.Run
    S = d.S
    Save = d.Save
    UI = d.UI
end

local DrawEndless, PanelBackdrop, DrawCharacter, ClipText, StatCard, DrawPortrait, DrawClassDetail, DrawSports, DrawLevels

local ENDLESS_PANEL = { x = 240, y = 86, w = 800, h = 548 }

DrawEndless = function()
    local d = S.data
    local p = ENDLESS_PANEL
    local rec = Save.EndlessRecords(d)
    local e = Config.Endless

    UI.Panel(p.x, p.y, p.w, p.h, 18, { 28, 24, 38, 250 }, S.col.purple, 2)
    UI.Text(p.x + 32, p.y + 22, 34, "无尽模式", S.col.gold)
    UI.Text(p.x + 32, p.y + 70, 15,
        "无限爬塔：每层 3×3 共 9 个房间，走到 Boss 房就进下一层，层数没有上限。", S.col.dim)

    local lines = {
        "① 解锁：主线通关第 10 关（已通关 " .. math.min(20, d.stageCleared or 0) .. " 关）",
        "② 强度：第 1 层相当于主线第 10 关，之后每层 +1 关，数值按主线曲线外推",
        "③ 强化：身上最多 " .. e.buffCap .. " 个，满了以后每次战斗结算改成「选 1 个新的，换掉 1 个旧的」",
        "④ 推进：生命、金币、强化都带进下一层；每层开场回 20% 生命并补满护盾",
    }
    local ly = p.y + 100
    for _, line in ipairs(lines) do
        UI.Text(p.x + 32, ly, 15, line, S.col.text)
        ly = ly + 26
    end

    -- 记录
    local ry = p.y + 216
    UI.Panel(p.x + 32, ry, p.w - 64, 96, 12, { 34, 30, 46, 255 }, S.col.line, 1)
    local cols = {
        { "历史最高", "第 " .. rec.best .. " 层", S.col.gold },
        { "今日", "第 " .. rec.day .. " 层", S.col.cyan },
        { "本周", "第 " .. rec.week .. " 层", S.col.cyan },
        { "本月", "第 " .. rec.month .. " 层", S.col.cyan },
        { "记录勋章", "Lv." .. rec.medal, S.col.purple },
    }
    local cw = (p.w - 64) / #cols
    for i, c in ipairs(cols) do
        local cx = p.x + 32 + (i - 1) * cw
        UI.Text(cx + cw / 2, ry + 18, 13, c[1], S.col.dim, NVG_ALIGN_CENTER + NVG_ALIGN_TOP)
        UI.Text(cx + cw / 2, ry + 50, 20, c[2], c[3], NVG_ALIGN_CENTER + NVG_ALIGN_TOP)
    end

    UI.Text(p.x + 32, ry + 110, 13,
        "记录勋章：每突破一次自己的历史纪录升 1 级（最高 Lv." .. e.medalMax .. "）；破纪录另给精粹。", S.col.dim)
    UI.Text(p.x + 32, ry + 132, 13,
        "排行榜目前只记本机成绩（日 / 周 / 月 / 历史），联网榜单等服务器就绪后再接。", S.col.dim)

    local unlocked = Save.EndlessUnlocked(d)
    UI.Button("endless_start", p.x + 32, p.y + p.h - 92, 460, 64,
        unlocked and "开始挑战" or ("需先通关第 " .. e.unlockStage .. " 关"),
        function()
            Run.StartEndless()
        end, {
            fontSize = 22, enabled = unlocked,
            fill = { 46, 42, 72, 255 }, stroke = S.col.purple,
        })
    UI.Button("endless_close", p.x + p.w - 232, p.y + p.h - 92, 200, 64, "返回 (Esc)", function()
        S.endlessPanel = false
    end, { fontSize = 20 })
end

PanelBackdrop = function(w, h)
    -- 遮罩铺满整个物理屏幕（含 letterbox），背景是压暗的场景
    UI.FillScreen({ 8, 6, 14, 202 })
    local x, y = (Config.DESIGN_W - w) / 2, (Config.DESIGN_H - h) / 2
    UI.Panel(x, y, w, h, 18, { 26, 22, 38, 252 }, S.col.line, 1)
    return x, y
end

DrawCharacter = function()
    local data = S.data
    local x, y = PanelBackdrop(680, 500)
    UI.Text(x + 32, y + 26, 26, "角色", S.col.gold)
    UI.Text(x + 120, y + 34, 13, "职业切换 · 升级 · 出战技能", S.col.dim)

    -- 我的身份：云端好友靠这个 ID 互相添加
    do
        local uid = nil
        if GetUserId then
            local okU, v = pcall(GetUserId)
            if okU then uid = v end
        end
        if uid == nil and clientCloud then uid = clientCloud.userId end
        local uidText = nil
        if uid ~= nil then
            uidText = (type(uid) == "number") and string.format("%.0f", uid) or tostring(uid)
        end
        UI.Panel(x + 336, y + 14, 212, 44, 8, { 22, 26, 30, 220 }, S.col.line, 1)
        UI.Text(x + 346, y + 20, 11, "我的 ID（加好友用）", S.col.dim)
        UI.Text(x + 346, y + 36, 13, uidText or "未获取到", { 150, 240, 180 })
        UI.Button("panel_copy_uid", x + 484, y + 21, 56, 30, "复制", function()
            if uidText then
                UI.CopyText(uidText)
            else
                UI.SetToast("还没拿到玩家 ID（需要登录 TapTap）", 2.0)
            end
        end, { fontSize = 11, enabled = uidText ~= nil,
            fill = { 34, 48, 42, 255 }, stroke = { 90, 150, 110, 255 } })
        UI.Button("panel_rename", x + 556, y + 14, 92, 44, "改昵称", function()
            local okN, NameEntry = pcall(require, "NameEntry")
            if not okN or not NameEntry then return end
            NameEntry.Open(function(name)
                data.playerName = name
                Save.Write(data)
                UI.SetToast("昵称已改为「" .. name .. "」", 2.4)
            end)
        end, { fontSize = 13, fill = { 42, 40, 58, 255 }, stroke = S.col.line })
    end

    -- 职业
    local bx = x + 32
    for _, cid in ipairs({ "swordsman", "spearman", "ranger", "mage" }) do
        local c = Config.Classes[cid]
        if c then
            local active = Save.ActiveClass(data) == cid
            UI.Button("panel_class_" .. cid, bx, y + 62, 92, 34, c.name, function()
                if Save.ActiveClass(data) == cid then return end
                Save.SetClass(data, cid)
                FixLoadout()
                S.testBuffs = {}
                S.testSkills = {}
                S.testSkillOrder = {}
        S.testSkillOrder = {}
                S.testDetail = nil
                UI.SetToast("已切换到 " .. c.name, 1.8)
            end, { fontSize = 14,
                fill = active and { 48, 70, 92, 255 } or { 74, 60, 106, 255 },
                stroke = active and S.col.cyan or S.col.line })
            bx = bx + 100
        end
    end

    -- 数值详情入口：形象 + 完整数值面板
    UI.Button("panel_class_detail", x + 432, y + 62, 216, 34, "查看角色数值 / 形象", function()
        S.classDetail = true
        S.classDetailView = Save.ActiveClass(data)
        S.classDetailSkill = 1
    end, { fontSize = 13, accent = S.col.gold })

    local classLevel = Save.ClassLevel(data)
    local cost = Save.NextCost(data)
    local accountLv = Economy.AccountLevel(data)
    local accNeed = Economy.AccountNext(data)

    DrawStat(x + 32, y + 118, "精粹（局外）", UI.FormatNumber(Economy.Essence(data)))
    DrawStat(x + 32, y + 148, Config.Class().name .. "等级", "Lv." .. classLevel)
    DrawStat(x + 32, y + 178, "升级需要", cost and UI.FormatNumber(cost) or "已满级")
    DrawStat(x + 32, y + 208, "连续健康", data.streak .. " 天 · "
        .. Economy.StreakName(data.streak, Config.ActivityPercent(data.todaySteps)))
    DrawStat(x + 32, y + 238, "技能点", tostring(data.skillPoints))

    -- 账号等级（累计获得精粹的里程碑）
    UI.Text(x + 32, y + 268, 16, "账号等级", S.col.dim)
    UI.Text(x + 182, y + 268, 18, "Lv." .. accountLv, S.col.text)
    do
        local barX, barY, barW, barH = x + 300, y + 262, 340, 26
        local base = Economy.AccountBase(accountLv)
        local earned = math.floor(data.essenceEarned or 0)
        local ratio = math.max(0, math.min(1, (earned - base) / math.max(1, accNeed - base)))
        UI.Panel(barX, barY, barW, barH, 7, { 26, 22, 42, 255 }, S.col.line, 1)
        if ratio > 0 then
            UI.Panel(barX + 1, barY + 1, math.max(8, math.floor((barW - 2) * ratio)), barH - 2, 6,
                { 108, 68, 180, 255 })
        end
        UI.Text(barX + 10, barY + 4, 15, string.format("累计 %s / %s",
            UI.FormatNumber(earned), UI.FormatNumber(accNeed)), S.col.text)
    end

    -- 升级
    local canLevel, costText = false, ""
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
    UI.Button("panel_levelup", x + 32, y + 302, 616, 42, costText, function()
        local ok, msg = Save.LevelUp(S.data)
        UI.SetToast(msg, 2.4)
        if ok then FixLoadout() end
    end, { enabled = canLevel, accent = S.col.green, fontSize = 15 })

    -- 出战技能
    UI.Text(x + 32, y + 362, 14, "出战技能（点一下切换）", S.col.dim)
    local loadout = Save.Loadout(data)
    for i = 1, 3 do
        local sx = x + 32 + (i - 1) * 212
        local id = loadout[i]
        local sk = Config.SkillByID(id)
        local label = "空位"
        if sk and Save.IsSkillUnlocked(classLevel, id) then
            label = sk.short .. " · " .. sk.name
        end
        UI.Button("panel_slot" .. i, sx, y + 386, 196, 44, label, function()
            S.skillPicker = i
        end, { fontSize = 15, accent = S.col.cyan })
    end

    UI.Text(x + 32, y + 446, 12, "升级消耗的是「精粹」（来自每日运动结算），金币只用于局内商店。", S.col.dim)
end

ClipText = function(text, maxChars)
    local n = utf8.len(text) or 0
    if n <= maxChars then return text end
    local cut = utf8.offset(text, maxChars + 1)
    return text:sub(1, cut - 1) .. "…"
end

StatCard = function(x, y, w, h, label, value, color)
    UI.Panel(x, y, w, h, 10, { 34, 30, 46, 255 }, S.col.line, 1)
    UI.Text(x + 14, y + 7, 11, label, S.col.dim)
    UI.Text(x + 14, y + 25, 21, value, color or S.col.text)
end

DrawPortrait = function(cid, cx, feetY, k)
    local row = CharArt.RowOf(cid, "idle")
    local fps = (CharArt.ACTIONS.idle or {}).fps or 8
    local frame = math.floor((S.time or 0) * fps) % 8 + 1
    -- 脚底投影
    nvgBeginPath(S.ctx)
    nvgEllipse(S.ctx, cx, feetY + 2, 52 * k / 2.3, 10 * k / 2.3)
    nvgFillColor(S.ctx, nvgRGBA(0, 0, 0, 70))
    nvgFill(S.ctx)
    nvgSave(S.ctx)
    nvgTranslate(S.ctx, cx, feetY)
    nvgScale(S.ctx, k, k)
    nvgTranslate(S.ctx, -cx, -feetY)
    CharArt.Draw(cid, row, frame, cx, feetY, false, 1, 1)
    nvgRestore(S.ctx)
end

DrawClassDetail = function()
    local data = S.data
    local viewId = S.classDetailView or Save.ActiveClass(data)
    if not Config.Classes[viewId] then viewId = Save.ActiveClass(data) end
    local c = Config.Classes[viewId]
    local activeClass = Config.PlayerClass
    -- 临时切到正在查看的职业算数值，算完切回来（不改存档）
    Config.SetClass(viewId)
    local lv = math.max(1, tonumber(data.levels and data.levels[viewId]) or 1)
    local hp1, sh1, atk1 = Config.ClassStats(1)
    local hp, sh, atk = Config.ClassStats(lv)
    local hp20, sh20, atk20 = Config.ClassStats(20)
    Config.SetClass(activeClass)

    nvgBeginPath(S.ctx)
    nvgRect(S.ctx, 0, 0, Config.DESIGN_W, Config.DESIGN_H)
    nvgFillColor(S.ctx, nvgRGBA(0, 0, 0, 200))
    nvgFill(S.ctx)

    local w, h = 1180, 656
    local x, y = (Config.DESIGN_W - w) / 2, (Config.DESIGN_H - h) / 2
    UI.Panel(x, y, w, h, 18, { 26, 22, 38, 252 }, S.col.line, 1)

    UI.Text(x + 28, y + 18, 26, "角色数值 · " .. c.name, S.col.gold)
    UI.Text(x + 28, y + 52, 12, "这里只显示职业基础数值，不含局内强化", S.col.dim)

    -- 职业切换（只看不切存档）
    local tx = x + 28
    for _, cid in ipairs({ "swordsman", "spearman", "ranger", "mage" }) do
        local cc = Config.Classes[cid]
        if cc then
            local on = viewId == cid
            UI.Button("cdetail_class_" .. cid, tx, y + 74, 138, 34, cc.name, function()
                S.classDetailView = cid
                S.classDetailSkill = 1
            end, {
                fontSize = 14,
                fill = on and { 52, 74, 96, 255 } or { 36, 32, 48, 255 },
                stroke = on and S.col.cyan or S.col.line,
                accent = on and S.col.cyan or nil,
            })
            tx = tx + 146
        end
    end

    -- 左：形象
    local cardX, cardY, cardW, cardH = x + 28, y + 122, 360, 510
    UI.Panel(cardX, cardY, cardW, cardH, 14, { 30, 26, 42, 255 }, S.col.line, 1)
    UI.Text(cardX + 20, cardY + 16, 22, c.name, S.col.text)
    UI.Text(cardX + 20, cardY + 46, 12, c.role or "", S.col.dim)
    DrawPortrait(viewId, cardX + cardW / 2, cardY + 380, 2.35)

    UI.Text(cardX + 20, cardY + 400, 12, "等级", S.col.dim)
    UI.Text(cardX + 20, cardY + 418, 20, "Lv." .. lv, S.col.text)
    if Save.ActiveClass(data) == viewId then
        UI.Text(cardX + cardW - 20, cardY + 404, 11, "当前出战", S.col.cyan,
            NVG_ALIGN_RIGHT + NVG_ALIGN_TOP)
    end
    UI.Text(cardX + 20, cardY + 450, 11, string.format(
        "成长（Lv.1 → Lv.20）：生命 %d→%d · 护盾 %d→%d · 攻击 %d→%d",
        hp1, hp20, sh1, sh20, atk1, atk20), S.col.dim)
    UI.Text(cardX + 20, cardY + 470, 11, "资源：" ..
        ((c.showResource == false) and "无（纯技能职业）" or
            string.format("%s（上限 %d）", c.resourceName or "—", c.resourceMax or 0)), S.col.dim)

    -- 右：数值
    local rx = x + 408
    UI.Text(rx, y + 122, 15, "基础属性 · Lv." .. lv, S.col.gold)
    local cells = {
        { "生命上限", tostring(hp), { 130, 220, 150 } },
        { "护盾上限", tostring(sh), { 140, 210, 240 } },
        { "攻击力", tostring(atk), { 255, 200, 140 } },
        { "攻击速度", string.format("%.1f 次/秒", c.attackSpeed or 1), S.col.text },
        { "移动速度", string.format("%.1f 米/秒", (c.speed or 0) / 32), S.col.text },
        { "普攻系数", string.format("×%.2f", c.basicCoef or 1), { 255, 180, 150 } },
        { "普攻射程", string.format("%d px", c.basicRange or 0), S.col.text },
        { "普攻扇形", string.format("%d°", math.floor(math.deg(c.basicArc or 0) + 0.5)), S.col.text },
        { "暴伤", "×1.50", S.col.text },
    }
    for i, cell in ipairs(cells) do
        local col = (i - 1) % 3
        local row = math.floor((i - 1) / 3)
        StatCard(rx + col * 248, y + 148 + row * 70, 236, 62, cell[1], cell[2], cell[3])
    end

    -- 技能表
    local skY = y + 372
    UI.Text(rx, skY, 15, "技能 · 冷却与效果", S.col.gold)
    local list = Config.ClassSkills[viewId] or {}
    local sel = S.classDetailSkill or 1
    if sel > #list then sel = 1 end
    for i, sk in ipairs(list) do
        local ry = skY + 26 + (i - 1) * 26
        local unlocked = lv >= (sk.unlockLevel or 1)
        if sel == i then
            UI.Panel(rx - 6, ry - 3, 744, 25, 6, { 44, 56, 78, 255 }, S.col.cyan, 1)
        end
        UI.Text(rx + 2, ry, 12, sk.short or "·",
            unlocked and S.col.cyan or { 110, 106, 120 }, NVG_ALIGN_LEFT + NVG_ALIGN_TOP)
        UI.Text(rx + 26, ry, 13, sk.name, unlocked and S.col.text or { 120, 116, 130 })
        UI.Text(rx + 170, ry + 1, 11, string.format("%.1f 秒", sk.cd or 0), S.col.dim)
        UI.Text(rx + 240, ry + 1, 11,
            unlocked and "已解锁" or ("Lv." .. tostring(sk.unlockLevel or 1) .. " 解锁"),
            unlocked and S.col.dim or { 120, 110, 130 })
        UI.Text(rx + 320, ry + 1, 10.5, ClipText(sk.desc or "", 46), S.col.dim)
        UI.Region("cdetail_skill_" .. i, rx - 6, ry - 3, 744, 25, function()
            S.classDetailSkill = i
        end, true)
    end

    -- 选中技能完整说明
    local cur = list[sel]
    if cur then
        UI.Text(rx, y + 636, 10.5, ClipText(cur.name .. "：" .. (cur.desc or ""), 88), S.col.text)
    end

    UI.Button("cdetail_close", x + w - 190, y + 16, 160, 40, "关闭", function()
        S.classDetail = false
    end, { fontSize = 15 })
end

DrawSports = function()
    local data = S.data
    local x, y = PanelBackdrop(680, 500)
    local steps = data.todaySteps
    UI.Text(x + 32, y + 26, 26, "今日运动", S.col.gold)
    UI.Text(x + 180, y + 34, 13, "记录步数 → 结算精粹 → 解锁关卡", S.col.dim)

    UI.Text(x + 32, y + 74, 46, UI.FormatNumber(steps), S.col.text)
    UI.Text(x + 240, y + 96, 16, "步", S.col.dim)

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
    UI.Text(x + 32, y + 130, 17, string.format("超静息消耗 %.1f%%　·　%s", pct,
        Economy.BodyStateName(data)), S.col.cyan)
    UI.Text(x + 32, y + 154, 16, string.format("预计 +%d 精粹 = 阶梯 %d×%d + 固定 %d",
        gain, detail.tiered, detail.mult, detail.fixed), S.col.gold)

    -- 体脂率
    UI.Text(x + 32, y + 184, 13, string.format("体脂率 %d%%（≥%d%% 算超重肥胖，走另一条单价阶梯）",
        Economy.BodyFat(data), Config.Economy.overweightFat), S.col.dim)
    UI.Button("panel_bf_minus", x + 500, y + 178, 40, 24, "-", function()
        Economy.AddBodyFat(S.data, -1)
        Save.Write(S.data)
    end, { fontSize = 16 })
    UI.Button("panel_bf_plus", x + 544, y + 178, 40, 24, "+", function()
        Economy.AddBodyFat(S.data, 1)
        Save.Write(S.data)
    end, { fontSize = 16 })
    UI.Button("panel_bf_25", x + 588, y + 178, 60, 24, "25%", function()
        S.data.bodyFat = Config.Economy.overweightFat
        Save.Write(S.data)
        UI.SetToast("体脂率设为 " .. Config.Economy.overweightFat .. "%") 
    end, { fontSize = 12 })

    UI.Button("panel_step_minus", x + 32, y + 214, 110, 40, "-1000", function()
        if S.data.claimed then return end
        S.data.todaySteps = math.max(0, S.data.todaySteps - 1000)
        Save.Write(S.data)
    end, { fontSize = 17, enabled = not data.claimed })
    UI.Button("panel_step_plus", x + 152, y + 214, 110, 40, "+1000", function()
        if S.data.claimed then return end
        S.data.todaySteps = math.min(50000, S.data.todaySteps + 1000)
        Save.Write(S.data)
    end, { fontSize = 17, enabled = not data.claimed })
    UI.Button("panel_health", x + 548, y + 214, 132, 40, "健康任务", function()
        S.healthTasks = true
    end, { fontSize = 14, fill = { 40, 52, 74, 255 }, stroke = S.col.cyan })

    local claimLabel = data.claimed and "今日已领取" or "记录步数并领取"
    UI.Button("panel_claim", x + 32, y + 264, 648, 50, claimLabel, function()
        local total, unlocks, streak, rEss, rSp, extraEss, lvUp = Save.Claim(S.data, S.data.todaySteps)
        S.selectedLevel = S.data.unlocked
        if total > 0 or unlocks > 0 or rEss > 0 then
            local msg = string.format("获得 %d 精粹，解锁 %d 关，连续 %d 天",
                total + (extraEss or 0), unlocks, streak)
            if rEss > 0 then msg = msg .. string.format("；周期奖励 +%d 精粹 +%d 技能点", rEss, rSp) end
            if (lvUp or 0) > 0 then msg = msg .. string.format("；账号升到 Lv.%d",
                Economy.AccountLevel(S.data)) end
            UI.SetToast(msg, 3.4)
        else
            UI.SetToast("今天已经领取过了", 2.0)
        end
    end, { enabled = not data.claimed, accent = S.col.gold, fontSize = 18 })

    -- 步数解锁进度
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
    UI.Text(x + 32, y + 330, 14, nextNeed
        and string.format("步数解锁 %s / %s", UI.FormatNumber(steps), UI.FormatNumber(nextNeed))
        or "步数解锁全部完成", S.col.cyan)
    UI.Bar(x + 32, y + 352, 648, 12, tierRatio, nextNeed and S.col.cyan or S.col.green,
        { 26, 22, 36, 255 }, S.col.line)

    local maxPlayable = Save.MaxPlayable(data)
    UI.Text(x + 32, y + 378, 14, string.format("关卡进度：已通关 %d 关 · 可挑战 1 ~ %d",
        math.min(20, data.stageCleared or 0), maxPlayable), S.col.dim)
    UI.Text(x + 32, y + 402, 12, "达标门槛 10%：低于此值不计连击，只拿每日固定项；连续 3 天 ×2、连续 8 天 ×3。",
        S.col.dim)
end

DrawLevels = function()
    local data = S.data
    local x, y = PanelBackdrop(620, 420)
    UI.Text(x + 32, y + 26, 26, "选关", S.col.gold)

    local maxLv = Save.MaxPlayable(data)
    S.selectedLevel = math.max(1, math.min(maxLv, S.selectedLevel or 1))
    UI.Button("panel_lv_minus", x + 32, y + 86, 64, 64, "-", function()
        S.selectedLevel = math.max(1, S.selectedLevel - 1)
    end, { fontSize = 26 })
    UI.Panel(x + 108, y + 86, 300, 64, 10, S.col.panel2, S.col.line, 1)
    UI.Text(x + 258, y + 118, 26, "第 " .. S.selectedLevel .. " 关", S.col.text,
        NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    UI.Button("panel_lv_plus", x + 420, y + 86, 64, 64, "+", function()
        S.selectedLevel = math.min(maxLv, S.selectedLevel + 1)
    end, { fontSize = 26 })

    UI.Button("panel_start", x + 32, y + 170, 556, 62, "开始第 " .. S.selectedLevel .. " 关",
        function()
            S.panelMode = nil
            LevelCards.Open(S.selectedLevel)
        end, { fontSize = 22, accent = S.col.green, fill = { 40, 74, 52, 255 } })

    local endlessOpen = Save.EndlessUnlocked(data)
    local erec = Save.EndlessRecords(data)
    UI.Button("panel_endless", x + 32, y + 246, 340, 52,
        endlessOpen and ("无尽模式（最高 " .. erec.best .. " 层）")
            or ("通关第 " .. Config.Endless.unlockStage .. " 关解锁无尽"),
        function()
            S.panelMode = nil
            Run.StartEndless()
        end, { fontSize = 15, enabled = endlessOpen,
            fill = endlessOpen and { 46, 42, 72, 255 } or { 40, 38, 48, 255 },
            stroke = endlessOpen and S.col.purple or S.col.line })

    -- 职业路线（只有分路线的职业才显示）：与无尽按钮同一行
    local routes = Config.RoutesOf(Save.ActiveClass(data))
    if routes then
        local curRoute = Save.Route(data)
        local rx = x + 376
        for _, rid in ipairs({ "A", "B" }) do
            local r = routes[rid]
            if r then
                local on = (curRoute == rid)
                UI.Button("route_" .. rid, rx, y + 246, 104, 52, r.name, function()
                    if Save.Route(S.data) == rid then return end
                    Save.SetRoute(S.data, rid)
                    UI.SetToast("已选择路线：" .. r.name, 2.0)
                end, {
                    fontSize = 14,
                    fill = on and { 40, 74, 92, 255 } or { 36, 32, 48, 255 },
                    stroke = on and S.col.cyan or S.col.line,
                })
                rx = rx + 108
            end
        end
    end

    UI.Text(x + 32, y + 316, 13, string.format("已通关 %d 关　·　可挑战 1 ~ %d 关（步数解锁 %d 关）",
        math.min(20, data.stageCleared or 0), maxLv, data.unlocked or 1), S.col.dim)
    local keyHint = Save.ClassLevel(data)
    UI.Text(x + 32, y + 340, 12, string.format("当前 %s Lv.%d　·　需要调整步数/体脂率请去「运动之泉」",
        Config.Class().name, keyHint), S.col.dim)
end

-- 导出
M.ENDLESS_PANEL = ENDLESS_PANEL
M.DrawEndless = DrawEndless
M.PanelBackdrop = PanelBackdrop
M.DrawCharacter = DrawCharacter
M.ClipText = ClipText
M.StatCard = StatCard
M.DrawPortrait = DrawPortrait
M.DrawClassDetail = DrawClassDetail
M.DrawSports = DrawSports
M.DrawLevels = DrawLevels

return M
