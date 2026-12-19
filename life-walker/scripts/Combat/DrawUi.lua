-- Combat/DrawUi.lua — 战斗 UI 绘制：HUD、技能按钮、暂停、强化面板
-- 由 Combat.lua 拆分而来，仅读取战斗状态。
local M = {}

local S, UI, Art, CharArt, EffectArt, Config, Run, Combat, CameraPos, Dist, F, Opt, IsSpear, IsRanger, IsMage, IsRanged, IsBladeRoute, BladeCap, ResourceMax, AimHoldValue, AimCancelRect, InAimCancel, SpawnFxLite, CtrlPos, ItemSlot, MissingHpBonus, CameraBegin, CameraEnd, DrawSector, DrawArcBand, ACTION_BUTTONS

---@param deps table
function M.Attach(deps)
    S = deps.S
    UI = deps.UI
    Art = deps.Art
    CharArt = deps.CharArt
    EffectArt = deps.EffectArt
    Config = deps.Config
    Run = deps.Run
    Combat = deps.Combat
    CameraPos = deps.CameraPos
    Dist = deps.Dist
    F = deps.F
    Opt = deps.Opt
    IsSpear = deps.IsSpear
    IsRanger = deps.IsRanger
    IsMage = deps.IsMage
    IsRanged = deps.IsRanged
    IsBladeRoute = deps.IsBladeRoute
    BladeCap = deps.BladeCap
    ResourceMax = deps.ResourceMax
    AimHoldValue = deps.AimHoldValue
    AimCancelRect = deps.AimCancelRect
    InAimCancel = deps.InAimCancel
    SpawnFxLite = deps.SpawnFxLite
    CtrlPos = deps.CtrlPos
    ItemSlot = deps.ItemSlot
    MissingHpBonus = deps.MissingHpBonus
    ACTION_BUTTONS = deps.ACTION_BUTTONS
    CameraBegin = deps.CameraBegin
    CameraEnd = deps.CameraEnd
    DrawSector = deps.DrawSector
    DrawArcBand = deps.DrawArcBand
end

-- 技能按钮文案/冷却（被 DrawActionButtons / 外部复用）
local function AttackInterval(cs)
    local p = cs.player
    local as = p.attackSpeed
    if p.rageTimer > 0 then as = as * 1.3 end
    if cs.swordHeartTimer > 0 then as = as * 1.2 end
    as = as * (1 + MissingHpBonus(p))
    local cd = 1 / math.max(0.2, as)
    return cd * (1 - math.min(0.4, F(p, "basicNoRecovery")))
end

-- 单个技能按钮的状态：label / 颜色 / 冷却剩余 / 可用
local function ActionInfo(cs, b)
    local run = cs.run
    local p = cs.player
    if b.kind == "attack" then
        return "攻", { 255, 226, 170 }, p.attackTimer, AttackInterval(cs), true
    elseif b.kind == "skill" then
        local id = run.loadout[b.slot]
        local sk = id and Config.SkillByID(id)
        if not sk then
            return "—", { 120, 120, 130 }, 0, 0, false
        end
        return sk.short, { 150, 200, 255 }, p.cooldowns[id] or 0,
            Combat.SkillCooldown(cs, id), true
    elseif b.kind == "sub" then
        -- 爆痕：范围内有剑痕才可点
        local any = false
        for _, e in ipairs(cs.enemies) do
            if (e.trace or 0) > 0 and Dist(p.x, p.y, e.x, e.y) < 220 then
                any = true
                break
            end
        end
        return "痕", { 150, 235, 255 }, (cs.traceBurstCd or 0), 1.2, any
    else
        local it = run.items[1]
        if not it then
            return "无", { 120, 120, 130 }, 0, 0, false
        end
        local info = Run.ItemInfo(it.id)
        local label = (info and info.short or "?") .. "x" .. it.count
        return label, { 150, 230, 170 }, 0, 0, true
    end
end

local function DrawJoystick(cs)
    local js = cs.joystick
    if not js then return end
    if not js.active then
        -- 待机：浮动模式只画一个很淡的提示圈，固定模式画完整摇杆
        local faint = js.mode == "float" and 38 or 85
        UI.Circle(js.anchorX, js.anchorY, js.radius,
            { 20, 18, 28, math.floor(faint * 0.30) }, { 150, 160, 190, faint }, 3)
        if js.mode ~= "float" then
            UI.Circle(js.anchorX, js.anchorY, 26,
                { 90, 130, 200, math.floor(faint * 0.65) },
                { 190, 215, 255, math.min(255, faint + 60) }, 3)
        end
        return
    end
    UI.Circle(js.baseX, js.baseY, js.radius,
        { 20, 18, 28, math.floor(160 * 0.30) }, { 150, 160, 190, 160 }, 3)
    UI.Circle(js.kx, js.ky, 26,
        { 90, 130, 200, math.floor(160 * 0.65) }, { 190, 215, 255, 220 }, 3)
end

local function DrawHUD(cs)
    local p = cs.player
    local run = cs.run

    UI.Panel(24, 20, 330, 108, 12, { 18, 16, 26, 220 }, S.col.line, 1)
    UI.Text(40, 32, 15, Config.Class().name .. " Lv." .. p.classLevel, S.col.dim)
    UI.Bar(40, 56, 298, 14, p.hp / p.maxHp, S.col.red)
    UI.Text(338, 34, 13, string.format("%d / %d", math.floor(p.hp), math.floor(p.maxHp)), S.col.text,
        NVG_ALIGN_RIGHT + NVG_ALIGN_TOP)
    UI.Bar(40, 78, 298, 8, p.shield / math.max(1, p.maxShield), S.col.cyan)
    if Config.Class().showResource ~= false then
        UI.Text(40, 98, 14, Config.Class().resourceName .. " " .. p.intent .. " / " .. ResourceMax(p),
            IsSpear() and S.col.orange or (IsRanger() and S.col.green or S.col.cyan))
    end
    UI.Text(338, 96, 12, string.format("护盾 %d / %d", math.floor(p.shield), p.maxShield),
        S.col.cyan, NVG_ALIGN_RIGHT + NVG_ALIGN_TOP)

    -- 持续状态图标条：剩余时长一眼看得到（先玩家负面，再自己身上的增益）
    local chips = {}
    if (p.infectTimer or 0) > 0 then
        chips[#chips + 1] = { "感染", p.infectTimer, { 214, 120, 92 } }
    end
    if (p.weakenTimer or 0) > 0 then
        chips[#chips + 1] = { "衰弱", p.weakenTimer, { 200, 150, 240 } }
    end
    if (p.necrosisTimer or 0) > 0 then
        chips[#chips + 1] = { "坏死", p.necrosisTimer, { 176, 132, 210 } }
    end
    if (cs.swordHeartTimer or 0) > 0 then
        chips[#chips + 1] = { "剑心护体", cs.swordHeartTimer, { 110, 225, 255 } }
    end
    if (p.parryTimer or 0) > 0 then
        chips[#chips + 1] = { "格挡", p.parryTimer, { 150, 235, 255 } }
    end
    if (cs.guardTimer or 0) > 0 then
        chips[#chips + 1] = { "铁枪固守", cs.guardTimer, { 255, 220, 160 } }
    end
    if (cs.spearBuffTimer or 0) > 0 then
        chips[#chips + 1] = { "枪式 x" .. math.floor(cs.spearBuffHits or 0), cs.spearBuffTimer, { 255, 200, 130 } }
    end
    -- 破军追猎：突刺后的普攻加成（有时限）+ 击杀累计攻击（永久，标「常驻」）
    if (cs.next3aTimer or 0) > 0 then
        chips[#chips + 1] = { "追猎 · 普攻+55%", cs.next3aTimer, { 255, 170, 120 } }
    end
    if (cs.killAtkStacks or 0) > 0 and F(p, "killAtkPct") > 0 then
        chips[#chips + 1] = { string.format("击杀 x%d · 攻+%d%%", cs.killAtkStacks,
            math.floor(cs.killAtkStacks * F(p, "killAtkPct") * 100)), 0, { 255, 140, 140 } }
    end
    if (cs.rapidTimer or 0) > 0 then
        chips[#chips + 1] = { "速射 x" .. math.floor(cs.rapidStacks or 0), cs.rapidTimer, { 150, 240, 175 } }
    end
    if (p.rageTimer or 0) > 0 then
        chips[#chips + 1] = { "狂暴", p.rageTimer, { 255, 160, 120 } }
    end
    -- 无敌时段（闪影突进 / 瞬影连斩 / 瞬身无敌额外时间）
    local invLeft = math.max(p.invulnTimer or 0, (cs.dash and cs.dash.iframe and cs.dash.t) or 0)
    if invLeft > 0 then
        chips[#chips + 1] = { "无敌", invLeft, { 255, 236, 140 } }
    end
    -- 铁壁卸锋：格挡后 4 秒的挫裂上限 +1
    if (cs.crackCapTimer or 0) > 0 then
        chips[#chips + 1] = { "挫裂+1", cs.crackCapTimer, { 255, 175, 100 } }
    end
    -- 地面持续区（暴风雪 / 静电力场 / 龙息 / 余烬）：剩余时长直接列在状态条上
    for _, f in ipairs(cs.mageFields or {}) do
        local left = (f.life or 0) - (f.t or 0)
        if left > 0.05 then
            local name, col
            if f.breath then name, col = "龙息", { 255, 160, 100 }
            elseif f.ember then name, col = "余烬", { 255, 190, 120 }
            elseif f.element == "ice" then name, col = "暴风雪", { 150, 220, 255 }
            elseif f.element == "bolt" then name, col = "静电力场", { 255, 235, 140 }
            else name, col = "力场", { 200, 200, 200 } end
            chips[#chips + 1] = { string.format("%s %.1fs", name, left), left, col }
        end
    end
    local chipX = 24
    for _, c in ipairs(chips) do
        local col = c[3]
        -- 宽度按字数估算：中文按 13px、数字/字母更窄，够用且不会互相压字
        local n = 0
        for _ in utf8.codes(c[1]) do n = n + 1 end
        local w = math.max(96, math.floor(n * 12.5) + 26)
        UI.Panel(chipX, 136, w, 26, 8, { 18, 16, 26, 220 },
            { col[1], col[2], col[3], 200 }, 1)
        UI.Text(chipX + 8, 149, 13, c[1], col, NVG_ALIGN_LEFT + NVG_ALIGN_MIDDLE)
        local right = ((c[2] or 0) > 0) and string.format("%.1f", c[2]) or "常驻"
        UI.Text(chipX + w - 8, 149, 12, right, S.col.text,
            NVG_ALIGN_RIGHT + NVG_ALIGN_MIDDLE)
        chipX = chipX + w + 6
    end

    UI.Text(640, 24, 22, Config.RoomNames[cs.roomType] or cs.roomType, S.col.text,
        NVG_ALIGN_CENTER + NVG_ALIGN_TOP)
    UI.Text(640, 54, 14, "第 " .. cs.waveIndex .. " / " .. #cs.waves .. " 波", S.col.dim,
        NVG_ALIGN_CENTER + NVG_ALIGN_TOP)

    UI.Panel(990, 20, 266, 64, 10, { 18, 16, 26, 220 }, S.col.line, 1)
    UI.Text(1006, 36, 16, "血尘", S.col.dim)
    UI.Text(1064, 32, 22, tostring(run.silver), S.col.gold)
    UI.Text(1006, 62, 16, "关卡", S.col.dim)
    local where
    if run.endless then
        where = "第 " .. run.layer .. " 层 · 房 " .. cs.step
    else
        where = "第 " .. run.level .. " 关 · 房 " .. cs.step
    end
    UI.Text(1064, 58, 18, where, S.col.text)

    if p.rageTimer > 0 then
        UI.Text(640, 80, 16, string.format("狂暴 %.1fs", p.rageTimer), S.col.orange,
            NVG_ALIGN_CENTER + NVG_ALIGN_TOP)
    end

    if not cs.showBuffs and not cs.paused then
        -- 辅助显示开关 + 慢放（看动作协调性用；H / T 也能切）
        local assistOn = S.showAssist ~= false
        UI.Button("assist_toggle", 840, 96, 86, 36,
            assistOn and "范围 开" or "范围 关", function()
                S.showAssist = not assistOn
                UI.SetToast(assistOn and "已隐藏角色光圈 / 普攻范围" or "已显示角色辅助范围", 1.6)
            end, { fontSize = 13,
                  fill = assistOn and { 40, 62, 48, 235 } or { 44, 40, 46, 235 },
                  stroke = assistOn and { 110, 190, 130, 220 } or S.col.line })
        local ts = S.timeScale or 1
        local tsLabel = ts == 1 and "1.0×" or (ts == 0.5 and "0.5×" or "0.25×")
        UI.Button("timescale_toggle", 932, 96, 92, 36, tsLabel, function()
            local cur = S.timeScale or 1
            S.timeScale = (cur == 1) and 0.5 or ((cur == 0.5) and 0.25 or 1)
            UI.SetToast(string.format("战斗速度 %s", (S.timeScale == 1) and "1.0×"
                or ((S.timeScale == 0.5) and "0.5×" or "0.25×")), 1.4)
        end, { fontSize = 13, fill = { 40, 46, 62, 235 },
              stroke = (ts ~= 1) and { 200, 170, 90, 235 } or S.col.line })
        UI.Button("pause_btn", 1030, 96, 60, 36, "暂停", function()
            Combat.SetPaused(cs, true)
        end, { fontSize = 14, fill = { 40, 46, 62, 235 } })
        UI.Button("buff_toggle", 1100, 96, 156, 36, "强化面板 Tab", function()
            Combat.ToggleBuffPanel()
        end, { fontSize = 14, fill = { 40, 46, 62, 235 } })
    end
end

local function DrawCooldownWedge(x, y, r, progress)
    -- progress = 剩余比例（1 满冷却 -> 0 就绪）
    local steps = 20
    nvgBeginPath(S.ctx)
    nvgMoveTo(S.ctx, x, y)
    for i = 0, steps do
        local a = -math.pi / 2 + progress * math.pi * 2 * (i / steps)
        nvgLineTo(S.ctx, x + math.cos(a) * (r - 1), y + math.sin(a) * (r - 1))
    end
    nvgClosePath(S.ctx)
    nvgFillColor(S.ctx, nvgRGBA(0, 0, 0, 170))
    nvgFill(S.ctx)

    -- 外圈：走完整圈的高亮弧，粗细随按钮大小走，远处也能看清还剩多少
    nvgBeginPath(S.ctx)
    for i = 0, steps do
        local a = -math.pi / 2 + progress * math.pi * 2 * (i / steps)
        local px = x + math.cos(a) * (r - 2)
        local py = y + math.sin(a) * (r - 2)
        if i == 0 then
            nvgMoveTo(S.ctx, px, py)
        else
            nvgLineTo(S.ctx, px, py)
        end
    end
    nvgStrokeColor(S.ctx, nvgRGBA(255, 168, 66, 255))
    nvgStrokeWidth(S.ctx, math.max(4, math.floor(r * 0.16)))
    nvgStroke(S.ctx)
end

local function DrawActionButton(b, label, color, remaining, total, enabled, charges, flashK)
    local x, y, r = b.x, b.y, b.r
    local key = b.key or ""
    local hasKey = key ~= ""
    local cd = (enabled and remaining and remaining > 0) and remaining or 0

    UI.Circle(x, y, r, { 18, 16, 26, 230 },
        { color[1], color[2], color[3], enabled and 235 or 80 }, 2)

    if charges and charges > 0 then
        -- 角标 = 还能放几次。基础那 1 次只有冷却结束才算可用，
        -- 否则回马枪冷却中会一直显示「2 层」，看着像还能连放两下。
        local shown = charges + ((cd > 0) and 0 or 1)
        if shown > 0 then
            UI.Circle(x + r * 0.78, y - r * 0.78, 10, { 255, 170, 70, 255 }, { 40, 32, 20, 255 }, 1)
            UI.Text(x + r * 0.78, y - r * 0.78, 12, tostring(shown), { 30, 22, 12, 255 },
                NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        end
    end

    if cd > 0 and total and total > 0 then
        DrawCooldownWedge(x, y, r, math.min(1, cd / total))
    end

    -- 刚就绪：绿色扩散环，明确告诉玩家能按了
    if flashK and flashK > 0 then
        local k = math.min(1, flashK)
        UI.Circle(x, y, r + 3 + 8 * (1 - k), nil,
            { 120, 255, 160, math.floor(235 * k) }, 4)
    end

    if cd > 0 then
        -- 冷却中：大号倒计时盖在按钮中央，一眼能看出还要等多久
        UI.Text(x, y, math.max(15, math.floor(r * 0.60)), string.format("%.1f", cd),
            { 255, 196, 120, 250 }, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    else
        UI.Text(x, hasKey and (y - 5) or y, r * 0.48,
            enabled and label or label, enabled and color or { 110, 106, 120, 255 },
            NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    end
    if hasKey then
        UI.Text(x, y + r * 0.40, math.max(10, r * 0.26), "[" .. key .. "]",
            { 205, 205, 215, 170 }, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    end
end

local function DrawAimCancel(cs)
    local aim = cs.aim
    if not aim then return end
    local z = AimCancelRect()
    local active = aim.cancel

    -- 技能键摇杆指示：从按键圆心连到手指，手指处画一个小圆（设置里可关）
    if aim.fx and aim.bx and Opt("aimIndicator", true) then
        local readyK = (aim.t >= AimHoldValue() or aim.moved) and 1 or 0.5
        UI.Circle(aim.bx, aim.by, 26, nil, { 170, 215, 255, math.floor(70 * readyK) }, 2)
        UI.Line(aim.bx, aim.by, aim.fx, aim.fy,
            { 180, 225, 255, math.floor(120 * readyK) }, 2)
        UI.Circle(aim.fx, aim.fy, 12,
            { 180, 225, 255, math.floor(45 * readyK) },
            { 220, 240, 255, math.floor(220 * readyK) }, 2)
    end
    local fill = active and { 128, 38, 52, 238 } or { 26, 24, 38, 170 }
    local stroke = active and { 255, 120, 120, 245 } or { 150, 150, 180, 175 }
    UI.Panel(z.x, z.y, z.w, z.h, 12, fill, stroke, active and 3 or 2)
    local cx, cy = z.x + z.w / 2, z.y + z.h / 2 - 12
    local r = 15
    UI.Line(cx - r, cy - r, cx + r, cy + r, stroke, 3)
    UI.Line(cx - r, cy + r, cx + r, cy - r, stroke, 3)
    UI.Text(z.x + z.w / 2, z.y + z.h - 24, 14,
        active and "松手取消" or "取消施法",
        active and { 255, 205, 205, 255 } or { 190, 190, 210, 220 },
        NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
end

local function DrawActionButtons(cs)
    local p = cs.player
    cs.lastCd = cs.lastCd or {}
    cs.readyAt = cs.readyAt or {}
    for _, b in ipairs(ACTION_BUTTONS) do
        local show = not (b.kind == "sub" and not IsBladeRoute(p))
        if show then
        local label, color, remaining, total, enabled = ActionInfo(cs, b)
        local charges = nil
        if b.kind == "skill" then
            local id = cs.run.loadout[b.slot]
            if id then
                -- 额外充能 + 免费施放次数都显示在技能键右上角（瞬影卸锋等）
                local extra = (p.charges[id] or 0)
                    + ((p.freeCharges and p.freeCharges[id]) or 0)
                if extra > 0 then charges = extra end
            end
        end
        local bx, by, br = CtrlPos(b.id, b.x, b.y, b.r)
        -- 由冷却中变成就绪时记一个时间点，用来放就绪提示
        local cd = (enabled and remaining and remaining > 0) and remaining or 0
        local last = cs.lastCd[b.id] or 0
        if last > 0.001 and cd <= 0.001 then cs.readyAt[b.id] = cs.time end
        cs.lastCd[b.id] = cd
        local flashK = 0
        local since = cs.time - (cs.readyAt[b.id] or -99)
        if since >= 0 and since < 0.45 then flashK = 1 - since / 0.45 end
        DrawActionButton({ x = bx, y = by, r = br, key = b.key, id = b.id },
            label, color, remaining, total, enabled, charges, flashK)
        end
    end

    local itemCount = #cs.run.items
    for i = 1, 3 do
        local slot = ItemSlot(i)
        local it = cs.run.items[i]
        if it then
            local info = Run.ItemInfo(it.id)
            local label = (info and info.short or "?") .. "x" .. it.count
            DrawActionButton(
                { x = slot.x, y = slot.y, r = slot.r, key = (i == 1 and "E" or "") },
                label, { 150, 230, 170 }, 0, 0, true)
        elseif i == 1 and itemCount == 0 then
            DrawActionButton({ x = slot.x, y = slot.y, r = slot.r, key = "E" },
                "无", { 120, 120, 130 }, 0, 0, false)
        end
    end
    DrawAimCancel(cs)
end

local function DrawBuffPanel(p, run, st, subtitle, onClose)

    nvgBeginPath(S.ctx)
    nvgRect(S.ctx, 0, 0, Config.DESIGN_W, Config.DESIGN_H)
    nvgFillColor(S.ctx, nvgRGBA(0, 0, 0, 185))
    nvgFill(S.ctx)

    UI.Panel(300, 64, 680, 592, 18, { 28, 24, 38, 252 }, S.col.line, 1)
    UI.Text(340, 90, 30, "强化面板", S.col.gold)
    UI.Text(340, 130, 14, subtitle or "点击强化名字查看效果", S.col.dim)

    local summary = {
        { "血尘", tostring(run.silver) },
        { "生命", string.format("%d / %d", math.floor(p.hp), p.maxHp) },
        { "护盾", string.format("%d / %d", math.floor(p.shield), p.maxShield) },
        { "攻击", string.format("%.1f", p.atk) },
        { "攻速", string.format("%.2f / 秒", p.attackSpeed) },
        { "移速", string.format("%.0f", p.moveSpeed) },
        { "暴击率", string.format("%.0f%%", p.crit * 100) },
        { "暴击伤害", string.format("%.0f%%", p.critDmg * 100) },
        { "吸血", string.format("%.0f%%", p.lifesteal * 100) },
        { "冷却缩减", string.format("%.0f%%", p.cdr * 100) },
        { "普攻伤害", string.format("+%.0f%%", p.basicPct * 100) },
        { "技能伤害", string.format("+%.0f%%", p.skillPct * 100) },
    }
    for i, row in ipairs(summary) do
        local col = (i - 1) % 2
        local line = math.floor((i - 1) / 2)
        local x = 340 + col * 300
        local y = 166 + line * 26
        UI.Text(x, y, 15, row[1], S.col.dim)
        UI.Text(x + 110, y, 15, row[2], S.col.text)
    end

    local y0 = 166 + 6 * 26 + 12
    UI.Text(340, y0, 18, "已获得强化", S.col.cyan)
    UI.Text(470, y0 + 4, 12, "（名字颜色代表品质）", S.col.dim)

    ---@class BuffGroup
    ---@field buff table
    ---@field count integer
    ---@type BuffGroup[]
    local order = {}
    for _, bf in ipairs(p.buffs) do
        ---@type BuffGroup|nil
        local found = nil
        for _, entry in ipairs(order) do
            if entry.buff.id == bf.id then
                found = entry
                break
            end
        end
        if not found then
            found = { buff = bf, count = 0 }
            order[#order + 1] = found
        end
        found.count = found.count + 1
    end

    if #order == 0 then
        UI.Text(340, y0 + 36, 16, "还没有获得任何强化", S.col.dim)
    else
        local cols, rowsPerPage = 4, 6
        local perPage = cols * rowsPerPage
        local pages = math.max(1, math.ceil(#order / perPage))
        local page = math.min(pages, math.max(1, st.page or 1))
        st.page = page
        local start = (page - 1) * perPage + 1
        local gridY = y0 + 34
        for i = start, math.min(#order, start + perPage - 1) do
            local entry = order[i]
            local idx = i - start
            local col = idx % cols
            local row = math.floor(idx / cols)
            local x = 330 + col * 160
            local y = gridY + row * 34
            local rarity = Config.Rarity[entry.buff.rarity]
            local rc = rarity and rarity.color or S.col.text
            local label = entry.buff.name
            if entry.count > 1 then label = label .. " x" .. entry.count end
            if entry.buff.classBuff then
                UI.Circle(x + 3, y + 8, 3, rc)
                UI.Text(x + 12, y, 14, label, rc)
            else
                UI.Text(x, y, 14, label, rc)
            end
            UI.Region("buff_item_" .. entry.buff.id, x - 4, y - 4, 152, 26, function()
                st.detail = entry.buff.id
            end, true)
        end

        UI.Button("buff_prev", 340, 594, 52, 44, "<", function()
            local c = S.combat
            if c then c.buffPage = math.max(1, (c.buffPage or 1) - 1) end
        end, { fontSize = 18 })
        UI.Text(452, 616, 15, string.format("%d / %d（共 %d 种）", page, pages, #order),
            S.col.dim, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        UI.Button("buff_next", 620, 594, 52, 44, ">", function()
            local c = S.combat
            if c then c.buffPage = math.min(pages, (c.buffPage or 1) + 1) end
        end, { fontSize = 18 })

        -- 点击强化名字后的详情弹窗
        if st.detail then
            ---@type BuffGroup|nil
            local detail = nil
            for _, entry in ipairs(order) do
                if entry.buff.id == st.detail then detail = entry break end
            end
            if not detail then
                st.detail = nil
            else
                local bf = detail.buff
                local rarity = Config.Rarity[bf.rarity]
                local rc = rarity and rarity.color or S.col.text
                UI.Region("buff_detail_bg", 0, 0, Config.DESIGN_W, Config.DESIGN_H, function()
                    st.detail = nil
                end, true)
                UI.Panel(428, 188, 424, 278, 16, { 24, 21, 34, 255 }, rc, 2)
                UI.Text(456, 210, 24, bf.name, rc)
                local tag = (rarity and rarity.name or "") .. (bf.classBuff and (" · " .. Config.Class().name .. "专属") or "")
                UI.Text(456, 246, 14, tag, S.col.dim)
                local needText = Config.ClassBuffNeedText(bf)
                if needText then
                    UI.Text(456, 270, 13, "需要携带：" .. needText, S.col.orange)
                else
                    UI.Text(456, 270, 13, "通用效果，不受携带技能限制", S.col.dim)
                end
                UI.Text(456, 292, 13, "已获得 x" .. detail.count, S.col.dim)
                UI.TextBox(456, 320, 368, 14, bf.desc or "", S.col.text)
                UI.Button("buff_detail_close", 560, 414, 160, 40, "关闭", function()
                    st.detail = nil
                end, { fontSize = 16 })
            end
        end
    end

    UI.Button("buff_close_btn", 760, 594, 180, 44, "关闭 (Esc)", function()
        if onClose then onClose() end
    end, { fontSize = 18 })
end



local function DrawPause(cs)
    nvgBeginPath(S.ctx)
    nvgRect(S.ctx, 0, 0, Config.DESIGN_W, Config.DESIGN_H)
    nvgFillColor(S.ctx, nvgRGBA(0, 0, 0, 190))
    nvgFill(S.ctx)

    UI.Panel(430, 210, 420, 300, 18, { 28, 24, 38, 252 }, S.col.line, 1)
    UI.Text(640, 244, 32, "已暂停", S.col.gold, NVG_ALIGN_CENTER + NVG_ALIGN_TOP)
    UI.Text(640, 288, 13, "战斗已停止，随时可以回来", S.col.dim,
        NVG_ALIGN_CENTER + NVG_ALIGN_TOP)

    UI.Button("pause_resume", 470, 330, 340, 46, "继续游戏", function()
        Combat.SetPaused(cs, false)
    end, { fontSize = 17, accent = S.col.green, fill = { 40, 74, 52, 255 },
        stroke = { 90, 150, 105, 255 } })

    UI.Button("pause_status", 470, 388, 340, 42, "状态面板", function()
        cs.statusPanel = cs.statusPanel or { page = 1, detail = nil }
        Combat.SetPaused(cs, false)
        cs.showBuffs = true
    end, { fontSize = 16 })

    local quitLabel = cs.testMode and "退出测试，返回主菜单" or "退出关卡"
    UI.Button("pause_quit", 470, 440, 340, 42, quitLabel, function()
        Combat.SetPaused(cs, false)
        Run.ReturnToMenu()
    end, { fontSize = 16, fill = { 62, 34, 38, 255 }, stroke = { 130, 70, 76, 255 } })
end

-- 导出
M.DrawJoystick = DrawJoystick
M.DrawHUD = DrawHUD
M.DrawCooldownWedge = DrawCooldownWedge
M.DrawActionButton = DrawActionButton
M.DrawAimCancel = DrawAimCancel
M.DrawActionButtons = DrawActionButtons
M.DrawBuffPanel = DrawBuffPanel
M.AttackInterval = AttackInterval
M.ActionInfo = ActionInfo
M.DrawPause = DrawPause

return M
