-- Combat/Input.lua — 由 Combat.lua 拆分而来（纯搬家，逻辑未改）
-- 依赖由 Combat.lua 的 AttachModules 注入。
local M = {}


local Combat, ACTION_BUTTONS, AddText, CameraPos, Config, Core, Dist, F, Farm, Fx, IsMage, IsRanger, IsSpear, Opt, Run, S, Save, UI

---@param d table
function M.Attach(d)
    Combat = d.Combat
    ACTION_BUTTONS = d.ACTION_BUTTONS
    AddText = d.AddText
    CameraPos = d.CameraPos
    Config = d.Config
    Core = d.Core
    Dist = d.Dist
    F = d.F
    Farm = d.Farm
    Fx = d.Fx
    IsMage = d.IsMage
    IsRanger = d.IsRanger
    IsSpear = d.IsSpear
    Opt = d.Opt
    Run = d.Run
    S = d.S
    Save = d.Save
    UI = d.UI
end

local JoystickApply, CtrlPos, ItemSlot, CreateControls, JoystickPointer, AimHoldValue, AimCancelRect, InAimCancel, SkillReady, AimMaxRange, AimUpdateTarget, AimSpecFor, AimPointer, AttackCooldown, ManualAttack, ApplyItem, UseItemAt, UseItem, ToggleBuffPanel, RebuildControls, Exit

local JOY_BASE_X = 140

local JOY_BASE_Y = 578

local JOY_R = 74

JoystickApply = function(js, x, y)
    local dx, dy = x - js.baseX, y - js.baseY
    local len = math.sqrt(dx * dx + dy * dy)
    if len > js.radius and len > 0 then
        local over = len - js.radius
        if js.follow then
            -- 拖尾跟随：基座只朝手指方向挪一小部分（0.18），并且相对"按下点"最多漂半径的 0.5
            -- 原来 1:1 跟随，手指一拖基座就飞走，方向手感就飘了
            local k = 0.18
            js.baseX = js.baseX + dx / len * over * k
            js.baseY = js.baseY + dy / len * over * k
            local px = js.pressX or js.anchorX
            local py = js.pressY or js.anchorY
            local ax, ay = js.baseX - px, js.baseY - py
            local ad = math.sqrt(ax * ax + ay * ay)
            local maxDrift = js.radius * 0.5
            if ad > maxDrift and ad > 0 then
                js.baseX = px + ax / ad * maxDrift
                js.baseY = py + ay / ad * maxDrift
            end
            js.baseX = math.max(js.radius, math.min(Config.DESIGN_W - js.radius, js.baseX))
            js.baseY = math.max(js.radius, math.min(Config.DESIGN_H - js.radius, js.baseY))
            dx, dy = x - js.baseX, y - js.baseY
            local l2 = math.sqrt(dx * dx + dy * dy)
            if l2 > js.radius and l2 > 0 then
                dx, dy = dx / l2 * js.radius, dy / l2 * js.radius
            end
        else
            dx, dy = dx / len * js.radius, dy / len * js.radius
        end
    end
    js.kx, js.ky = js.baseX + dx, js.baseY + dy
    local nx, ny = dx / js.radius, dy / js.radius
    -- 死区 + 次幂曲线，灵敏度在设置里可选：高=轻推就走 / 低=更稳
    local sens = Opt("joySensitivity", "mid")
    local dead = 0.06
    local curve = 0.65
    if sens == "high" then dead, curve = 0.035, 0.55
    elseif sens == "low" then dead, curve = 0.105, 0.78 end
    local mag = math.sqrt(nx * nx + ny * ny)
    if mag < dead then
        S.input.x = 0
        S.input.y = 0
        return
    end
    local shaped = mag ^ curve
    local k = shaped / mag
    S.input.x = nx * k
    S.input.y = ny * k
    if math.abs(S.input.x) < 0.04 then S.input.x = 0 end
    if math.abs(S.input.y) < 0.04 then S.input.y = 0 end
end

CtrlPos = function(id, dx, dy, dr)
    local L = S.data and S.data.layout
    local e = type(L) == "table" and L[id] or nil
    if type(e) == "table" then
        return e.x or dx, e.y or dy, e.r or dr
    end
    return dx, dy, dr
end

ItemSlot = function(i)
    local ix, iy, ir = CtrlPos("items", 1080, 420, 27)
    local gap = ir * 2 + 12
    return { x = ix + (i - 1) * gap, y = iy, r = ir }
end

CreateControls = function(cs)
    local jx, jy, jr = CtrlPos("joy", JOY_BASE_X, JOY_BASE_Y, JOY_R)
    local data = S.data or {}
    cs.joystick = {
        anchorX = jx, anchorY = jy,      -- 固定位置 / 浮动模式的待机提示位置
        pressX = jx, pressY = jy,        -- 本次按下的原点（拖尾跟随的漂移上限以它为基准）
        baseX = jx, baseY = jy,          -- 当前基座（浮动/拖尾时会移动）
        kx = jx, ky = jy,
        radius = jr,
        active = false,
        touchId = nil,                   -- 正在控制摇杆的那根手指（多指隔离）
        mode = (data.joyMode == "fixed") and "fixed" or "float",
        follow = data.joyFollow ~= false,
    }
    S.input.x = 0
    S.input.y = 0
end

local FLOAT_ZONE_MIN_Y = 170

JoystickPointer = function(phase, x, y, id)
    local cs = S.combat
    if not cs or not cs.joystick then return false end
    if cs.showBuffs then return false end
    local js = cs.joystick
    if phase == "down" then
        if js.active then return false end   -- 已经有一根手指在控制摇杆
        if js.mode == "float" then
            -- 软追踪：按在哪里，摇杆就出现在哪里
            if x <= Config.DESIGN_W * 0.5 and y >= FLOAT_ZONE_MIN_Y then
                js.active = true
                js.touchId = id
                js.baseX = math.max(js.radius, math.min(Config.DESIGN_W - js.radius, x))
                js.baseY = math.max(js.radius, math.min(Config.DESIGN_H - js.radius, y))
                js.pressX, js.pressY = js.baseX, js.baseY
                js.kx, js.ky = js.baseX, js.baseY
                S.input.x = 0
                S.input.y = 0
                return true
            end
            return false
        end
        local dx, dy = x - js.baseX, y - js.baseY
        -- 抓取范围放宽到 2.4 倍半径，手指稍微偏一点也能抓到
        local grab = js.radius * 2.4
        if dx * dx + dy * dy <= grab * grab then
            js.active = true
            js.touchId = id
            js.pressX, js.pressY = js.baseX, js.baseY
            JoystickApply(js, x, y)
            return true
        end
    elseif phase == "move" then
        if js.active and js.touchId == id then
            JoystickApply(js, x, y)
            return true
        end
    elseif phase == "up" then
        if js.active and js.touchId == id then
            js.active = false
            js.touchId = nil
            -- 松手后回到待机位置（浮动模式回到锚点，拖尾偏移也一并复位）
            js.baseX = js.anchorX
            js.baseY = js.anchorY
            js.kx, js.ky = js.baseX, js.baseY
            S.input.x = 0
            S.input.y = 0
            return true
        end
    end
    return false
end

local AIM_HOLD = 0.22

AimHoldValue = function()
    local v = Opt("aimHold", AIM_HOLD)
    if type(v) ~= "number" then return AIM_HOLD end
    return v
end

local AIM_MOVE_EPS = 14

local AIM_DIR_DEADZONE = 10    -- 手指几乎没离开按键时，方向保持不变（避免抖）

local AIM_FULL_PULL = 120      -- 摇杆式选位：拖满 120px 到达最远落点

local AIM_CANCEL_DEFAULT = { 1170, 300, 80 }

AimCancelRect = function()
    local cx, cy, r = CtrlPos("aim_cancel",
        AIM_CANCEL_DEFAULT[1], AIM_CANCEL_DEFAULT[2], AIM_CANCEL_DEFAULT[3])
    return { x = cx - r, y = cy - r * 0.6, w = r * 2, h = r * 1.2 }
end

InAimCancel = function(x, y)
    local z = AimCancelRect()
    return x >= z.x and x <= z.x + z.w and y >= z.y and y <= z.y + z.h
end

SkillReady = function(cs, id)
    local p = cs.player
    if (p.cooldowns[id] or 0) <= 0 then return true end
    if p.freeCharges and (p.freeCharges[id] or 0) > 0 then return true end
    if p.charges and (p.charges[id] or 0) > 0 then return true end
    return false
end

AimMaxRange = function(cs)
    local class = Config.Class()
    return class.basicRange * (1 + (cs.player.rangePct or 0))
end

AimUpdateTarget = function(cs, dx, dy)
    local aim = cs.aim
    if not aim then return end
    local p = cs.player
    local spec = aim.spec
    local ox, oy = dx - aim.bx, dy - aim.by
    local len = math.sqrt(ox * ox + oy * oy)
    -- “有没有真的拖动”一律相对按下的落点算：手指按在按键边缘时不会被误判成瞄准，
    -- 这样轻点仍然走智能施法（自动瞄准）
    local dragged = Dist(dx, dy, aim.sx, aim.sy) > AIM_DIR_DEADZONE

    if spec.mode == "dir" then
        -- 方向技能：以技能键为摇杆圆心 —— 手指从按键往上，技能就朝上
        if len > AIM_DIR_DEADZONE then
            aim.angle = math.atan(oy, ox)
        end
    else
        -- 选位技能：两种手感，设置里切换
        local maxR = math.min(spec.range or 9999, AimMaxRange(cs))
        local byButton = not (S.data and S.data.aimMode == "screen")
        local wx, wy
        if byButton then
            -- 技能键当摇杆：方向从按键算，拖动距离决定放多远
            if dragged and len > AIM_DIR_DEADZONE then
                local ang = math.atan(oy, ox)
                local pull = math.min(1, len / AIM_FULL_PULL)
                wx = p.x + math.cos(ang) * pull * maxR
                wy = p.y + math.sin(ang) * pull * maxR
            else
                wx, wy = p.x, p.y
            end
        else
            -- 屏幕落点：手指指哪放哪
            local camX, camY = CameraPos(cs)
            wx, wy = dx + camX, dy + camY
            local d = Dist(p.x, p.y, wx, wy)
            if d > maxR and d > 1 then
                local k = maxR / d
                wx = p.x + (wx - p.x) * k
                wy = p.y + (wy - p.y) * k
            end
        end
        aim.point = { x = wx, y = wy }
        aim.angle = math.atan(wy - p.y, wx - p.x)
    end

    if Dist(dx, dy, aim.sx, aim.sy) > AIM_MOVE_EPS then aim.moved = true end
    aim.fx, aim.fy = dx, dy
    aim.cancel = InAimCancel(dx, dy)
end

AimSpecFor = function(cs, sid)
    local spec = Config.SkillAimOf(sid)
    if not spec then return nil end
    if not IsMage() then return spec end
    local p = cs.player
    local out = { mode = spec.mode, range = spec.range, arc = spec.arc, r = spec.r,
                  tapInstant = spec.tapInstant }
    if sid == 2 then
        if F(p, "iceNova") > 0 then
            out.mode = "point"
            out.selfCentered = true
            out.r = 240
        else
            out.arc = math.rad(60) + F(p, "freezeArc")   -- 和施法时完全同一套角度
        end
    elseif sid == 5 then
        out.r = 96 + F(p, "boltRange") * 32              -- 闪电链起跳半径
    elseif sid == 6 then
        if F(p, "dragonBreath") > 0 then
            out.range = 300
            out.arc = math.rad(85)
        else
            out.range = 220
            out.arc = math.rad(140)
        end
    end
    return out
end

AimPointer = function(phase, dx, dy, id)
    local cs = S.combat
    if S.screen ~= "combat" or not cs then return false end
    if cs.showBuffs or cs.paused then
        if phase == "up" and cs.aim then
            cs.aim = nil
            return true
        end
        return false
    end
    local aim = cs.aim
    if phase == "down" then
        -- 瞄准期间只认“按下技能键的那根手指”，别的手指（比如左手摇杆）必须放行，
        -- 否则一边瞄准一边就走不动了
        if aim then return aim.tid ~= nil and aim.tid == id end
        for _, b in ipairs(ACTION_BUTTONS) do
            if b.kind == "skill" then
                local sid = cs.run.loadout[b.slot]
                local spec = sid and AimSpecFor(cs, sid)
                if spec and Combat.SkillReady(cs, sid) then
                    local bx, by, br = CtrlPos(b.id, b.x, b.y, b.r)
                    local ddx, ddy = dx - bx, dy - by
                    if ddx * ddx + ddy * ddy <= (br + 16) * (br + 16) then
                        cs.aim = {
                            slot = b.slot, id = sid, spec = spec, tid = id,
                            t = 0, sx = dx, sy = dy, moved = false,
                            bx = bx, by = by,        -- 技能键圆心：摇杆式瞄准的原点
                            angle = cs.facing,
                            point = { x = cs.player.x, y = cs.player.y },
                            cancel = false,
                        }
                        AimUpdateTarget(cs, dx, dy)
                        return true
                    end
                end
            end
        end
        return false
    elseif phase == "move" then
        if not aim then return false end
        if id and aim.tid and id ~= aim.tid then return false end
        AimUpdateTarget(cs, dx, dy)
        return true
    elseif phase == "up" then
        if not aim then return false end
        if id and aim.tid and id ~= aim.tid then return false end
        cs.aim = nil
        if aim.cancel then
            -- 拖进取消区域松手：不放技能、也不吃冷却
            UI.SetToast("已取消施法", 0.8)
            return true
        end
        -- tapInstant 技能（闪影突进）：点按就瞬发自动索敌，只有真的拖动了才锁方向
        -- 方向类技能：只有真的拖动才锁手动方向；按住不动松手仍然走自动索敌
        -- （选位类技能仍保留「长按即进入摆放」的手感）
        local manual = aim.moved
            or (aim.spec.mode == "point" and not aim.spec.tapInstant
                and aim.t >= AimHoldValue())
        if manual then
            cs.facing = aim.angle
            cs.aimLock = true
            -- 锁一小段时间：技能有延迟段（三段斩、瞬影连斩、蓄力箭）时，
            -- 结算那一刻 cs.facing 不能被摇杆覆盖，否则还是朝左摇杆方向打
            cs.facingLock = 0.45
            if aim.spec.mode == "point" then cs.aimPoint = aim.point end
        end
        Combat.CastSkill(aim.slot)
        cs.aimLock = nil
        cs.aimPoint = nil
        return true
    end
    return false
end

AttackCooldown = function(cs)
    local p = cs.player
    local as = p.attackSpeed
    if p.rageTimer > 0 then as = as * 1.3 end
    if cs.swordHeartTimer > 0 then as = as * 1.2 end
    if (cs.spearCastAsTimer or 0) > 0 then as = as * (1 + F(p, "castAs")) end
    if IsRanger() then
        as = as * (1 + (p.intent or 0) * 0.08)
        as = as * (1 + (cs.rapidStacks or 0) * (0.06 + F(p, "rapidPct")))
    end
    as = as * (1 + Core.MissingHpBonus(p))
    local cd = 1 / math.max(0.2, as)
    cd = cd * (1 - math.min(0.4, F(p, "basicNoRecovery")))
    -- 剑痕引风：攻击前摇 -15%
    if (cs.crackRushTimer or 0) > 0 then cd = cd * 0.85 end
    if IsSpear() then cd = cd * (Config.Class().attackCdMul or 1) end
    return cd
end

ManualAttack = function()
    local cs = S.combat
    if not cs or cs.showBuffs or cs.paused then return end
    local p = cs.player
    if p.attackTimer > 0 then
        -- 冷却中点击：缓存一次，冷却结束立刻打出
        p.attackQueued = true
        return
    end
    p.attackQueued = false
    Combat.BasicAttack(cs)
    p.attackTimer = Combat.AttackCooldown(cs)
end

ApplyItem = function(cs, id, info)
    local p = cs.player
    if id == "potion_small" then
        Run.Heal(p, Config.Shop.PotionSmall.heal)
    elseif id == "potion_large" then
        Run.Heal(p, Config.Shop.PotionLarge.heal)
    elseif id == "shield" then
        local gain = p.maxShield * 0.5
        p.shield = math.min(p.maxShield * 1.5, p.shield + gain)
        AddText(cs, p.x, p.y - 46, string.format("+%d 护盾", math.floor(gain)), S.col.cyan, 20)
        Fx.AddParticles(cs, p.x, p.y, S.col.cyan, 12)
    elseif id == "rage" then
        p.rageTimer = 10
    end
    UI.SetToast("使用 " .. info.name, 1.4)
end

UseItemAt = function(index)
    local cs = S.combat
    if not cs or cs.showBuffs then return end
    local id, info = Run.UseItemAt(index)
    if not id or not info then
        UI.SetToast("没有可用道具")
        return
    end
    ApplyItem(cs, id, info)
end

UseItem = function()
    Combat.UseItemAt(1)
end

ToggleBuffPanel = function()
    local cs = S.combat
    if not cs then return end
    cs.showBuffs = not cs.showBuffs
    cs.buffDetail = nil
end

RebuildControls = function(cs)
    if not cs then return end
    Combat.CreateControls(cs)
end

Exit = function(success)
    local roomType = S.combat and S.combat.roomType or "standard"
    if S.combat and S.combat.joystick then
        local js = S.combat.joystick
        js.active = false
        js.kx, js.ky = js.baseX, js.baseY
    end
    S.input.x = 0
    S.input.y = 0
    if success then
        -- 农场日常任务：每完成 1 场战斗计数，3 场奖励基础种子
        if Farm.Unlocked(S.data) then
            local seedId = Farm.OnBattleFinished(S.data)
            if seedId then
                local crop = Farm.CropByID(seedId)
                UI.SetToast("日常任务完成：获得" .. (crop and crop.name or "") .. "种子 ×1", 2.4)
            end
            Save.Write(S.data)
        end
        Run.OnCombatCleared(roomType)
    end
end

-- 导出
M.JOY_BASE_X = JOY_BASE_X
M.JOY_BASE_Y = JOY_BASE_Y
M.JOY_R = JOY_R
M.JoystickApply = JoystickApply
M.CtrlPos = CtrlPos
M.ItemSlot = ItemSlot
M.CreateControls = CreateControls
M.FLOAT_ZONE_MIN_Y = FLOAT_ZONE_MIN_Y
M.JoystickPointer = JoystickPointer
M.AIM_HOLD = AIM_HOLD
M.AimHoldValue = AimHoldValue
M.AIM_MOVE_EPS = AIM_MOVE_EPS
M.AIM_DIR_DEADZONE = AIM_DIR_DEADZONE
M.AIM_FULL_PULL = AIM_FULL_PULL
M.AIM_CANCEL_DEFAULT = AIM_CANCEL_DEFAULT
M.AimCancelRect = AimCancelRect
M.InAimCancel = InAimCancel
M.SkillReady = SkillReady
M.AimMaxRange = AimMaxRange
M.AimUpdateTarget = AimUpdateTarget
M.AimSpecFor = AimSpecFor
M.AimPointer = AimPointer
M.AttackCooldown = AttackCooldown
M.ManualAttack = ManualAttack
M.ApplyItem = ApplyItem
M.UseItemAt = UseItemAt
M.UseItem = UseItem
M.ToggleBuffPanel = ToggleBuffPanel
M.RebuildControls = RebuildControls
M.Exit = Exit

return M
