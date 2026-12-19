-- Combat/Skills.lua — 由 Combat.lua 拆分而来（纯搬家，逻辑未改）
-- 依赖由 Combat.lua 的 AttachModules 注入。
local M = {}
local Skills = M -- 模块内自引用（M 在 return 前已填充完）


local Combat, AddBlade, BeginBladeSkill, AddIntent, AddMomentum, AddText, AimAt, BasicAttackNow, BladeActive, CharArt, Config, Core, DashDir, Dist, Enemy, F, Fx, GainMomentum, IsBladeRoute, IsMage, IsRanger, IsSpear, Room, S, Sfx, SpawnAfterimage, SwordFx, UI, WORLD_H, WORLD_W

---@param d table
function M.Attach(d)
    Combat = d.Combat
    AddBlade = d.AddBlade
    BeginBladeSkill = d.BeginBladeSkill
    AddIntent = d.AddIntent
    AddMomentum = d.AddMomentum
    AddText = d.AddText
    AimAt = d.AimAt
    BasicAttackNow = d.BasicAttackNow
    BladeActive = d.BladeActive
    CharArt = d.CharArt
    Config = d.Config
    Core = d.Core
    DashDir = d.DashDir
    Dist = d.Dist
    Enemy = d.Enemy
    F = d.F
    Fx = d.Fx
    GainMomentum = d.GainMomentum
    IsBladeRoute = d.IsBladeRoute
    IsMage = d.IsMage
    IsRanger = d.IsRanger
    IsSpear = d.IsSpear
    Room = d.Room
    S = d.S
    Sfx = d.Sfx
    SpawnAfterimage = d.SpawnAfterimage
    SwordFx = d.SwordFx
    UI = d.UI
    WORLD_H = d.WORLD_H
    WORLD_W = d.WORLD_W
end
local ReplayPhantomSkill, SwordBurst, TraceBurst, SwordWave, ApplyStoredDebuffs, BasicAttack, SpearBasicAttack, RangerBasicAttack, MageBasicAttack, RangerSkillCD, RangerCastSkill, MageSkillCD, MageField, MageCastSkill, ReplayRangedPhantom, ChargeMax, SkillCD, ReplaySpearPhantom, FollowsPlayer, StartDash, SpearStartDash, CastSkill, SpearSkillCD, SpearShock, SpearCastSkill, SkillCooldown, CastSkillNow

ReplayPhantomSkill = function(cs, ph)
    cs.phantomHits = (cs.phantomHits or 0) + 1
    SwordFx.Spawn(cs, "phantom_hunt", ph.x, ph.y, { scale = 0.75, gap = 0.3 })
    SwordFx.Spawn(cs, "phantom_stagger", ph.x, ph.y, { scale = 0.75, gap = 0.3 })
    local factor = ph.coef
    local x, y, facing = ph.x, ph.y, ph.facing
    local col = ph.color or { 180, 225, 255 }
    local src = "skill"
    if ph.skill == 1 then
        Combat.ArcHitAt(cs, x, y, facing, 82, math.rad(120), 1.0 * factor, true, 0,
            { src = src, slashColor = col })
        Combat.ArcHitAt(cs, x, y, facing, 86, math.rad(120), 1.1 * factor, true, 0,
            { src = src, slashColor = col })
        Combat.ArcHitAt(cs, x, y, facing, 92, math.rad(130), 1.3 * factor, true, 0,
            { src = src, slashColor = col })
    elseif ph.skill == 2 then
        Combat.ArcHitAt(cs, x, y, facing, 150, math.rad(60), 1.7 * factor, true, 0,
            { src = src, slashColor = col })
    elseif ph.skill == 4 then
        Combat.ArcHitAt(cs, x, y, facing, 98, math.pi * 2, 1.5 * factor, true, 0,
            { src = src, slashColor = col })
    elseif ph.skill == 6 then
        Combat.ArcHitAt(cs, x, y, facing, 105, math.rad(70), 1.2 * factor, true, 0,
            { src = src, slashColor = col })
        Combat.ArcHitAt(cs, x, y, facing, 105, math.rad(70), 1.2 * factor, true, 0,
            { src = src, slashColor = col })
    else
        Combat.ArcHitAt(cs, x, y, facing, 105, math.pi * 2, factor, false, 0,
            { src = src, slashColor = col })
    end
    if ph.debuff then
        local targets = Core.ArcTargets(cs, x, y, facing, 130, math.rad(170))
        for _, e in ipairs(targets) do
            if math.random() < 0.5 then Fx.AddStagger(cs, e, 1) else Fx.AddHunt(cs, e, 1) end
        end
    end
end

SwordBurst = function(cs)
    local p = cs.player
    Fx.AddParticles(cs, p.x, p.y, S.col.cyan, 16)
    Fx.AddRing(cs, p.x, p.y, 110, { 150, 235, 255 }, 0.35, 8)
    Fx.AddSlash(cs, p.x, p.y, 0, 105, math.pi * 2, { 200, 245, 255 }, 8)
    cs.shake = math.max(cs.shake, 8)
    local targets = Core.ArcTargets(cs, p.x, p.y, 0, 105, math.pi * 2)
    for _, e in ipairs(targets) do
        Combat.HitEnemy(cs, e, p.atk * 1.5 * (1 + p.basicPct), false, true)
        Fx.AddCrack(cs, e, 1)   -- 路线B 下这里会改挂剑痕
    end
    -- 路线B：剑意爆发改为对范围敌人施加剑痕，并给自己 1 层残刃（30% 额外 +1）
    if IsBladeRoute(p) then
        AddBlade(cs, p, 1)
        if math.random() < 0.3 then AddBlade(cs, p, 1) end
        AddText(cs, p.x, p.y - 70, "剑气爆发 · 剑痕", { 150, 235, 255 }, 16)
    end
end

TraceBurst = function(cs)
    local p = cs.player
    if not cs or not IsBladeRoute(p) then return end
    if (cs.traceBurstCd or 0) > 0 then return end
    local total, hits = 0, 0
    for i = #cs.enemies, 1, -1 do
        local e = cs.enemies[i]
        if e and (e.trace or 0) > 0 and Dist(p.x, p.y, e.x, e.y) < 220 then
            local n = math.floor(e.trace)
            total = total + n
            e.trace = 0
            e.traceTimer = 0
            hits = hits + 1
            Combat.HitEnemy(cs, e, p.atk * (0.4 + 0.22 * n), true, true, false, "burst")
            SwordFx.Spawn(cs, "crack_cap", e.x, e.y, { scale = 0.85 })
            Fx.AddRing(cs, e.x, e.y, 30, { 150, 235, 255 }, 0.25, 4)
        end
    end
    if total <= 0 then
        AddText(cs, p.x, p.y - 58, "附近没有剑痕", S.col.dim, 14)
        return
    end
    local rate = 0.6 + F(p, "convertRate")
    p.bladeFrac = (p.bladeFrac or 0) + total * rate
    local gain = math.floor(p.bladeFrac)
    p.bladeFrac = p.bladeFrac - gain
    if gain > 0 then AddBlade(cs, p, gain) end
    local ci = math.floor(F(p, "convertIntent"))
    if ci > 0 then AddIntent(p, ci) end
    cs.traceBurstCd = 1.2
    Fx.AddRing(cs, p.x, p.y, 220, { 150, 235, 255 }, 0.35, 6)
    Fx.AddSlash(cs, p.x, p.y, 0, 200, math.pi * 2, { 200, 245, 255 }, 8)
    Fx.AddParticles(cs, p.x, p.y, S.col.cyan, 14)
    cs.shake = math.max(cs.shake, 7)
    AddText(cs, p.x, p.y - 80, "爆痕 " .. total .. " → 残刃 " .. gain, S.col.cyan, 16)
end

SwordWave = function(cs, coef, crackOnHit)
    local p = cs.player
    cs.windWaves = cs.windWaves or {}
    cs.windWaves[#cs.windWaves + 1] = {
        x = p.x, y = p.y,
        dirx = math.cos(cs.facing), diry = math.sin(cs.facing),
        speed = 980, life = 0.62, r = 44,
        coef = coef, crack = crackOnHit and 1 or 0, hit = {}, trail = 0,
    }
    cs.waveCount = (cs.waveCount or 0) + 1
    SwordFx.Spawn(cs, "windblade", p.x, p.y, { rot = cs.facing, scale = 1.0, gap = 0.15 })
    SwordFx.Spawn(cs, "sk_stab_fly", p.x, p.y, { rot = cs.facing, scale = 0.9, gap = 0.2 })
    SwordFx.Spawn(cs, "area_edge", p.x, p.y, { rot = cs.facing, scale = 0.9, gap = 0.3 })
    SwordFx.Spawn(cs, "oni_area", p.x + math.cos(cs.facing) * 40,
        p.y + math.sin(cs.facing) * 40, { rot = cs.facing, scale = 0.9, gap = 0.4 })
    cs.attackFlash = 0.16
    Fx.AddParticles(cs, p.x + math.cos(cs.facing) * 30, p.y + math.sin(cs.facing) * 30, S.col.cyan, 8)
end

ApplyStoredDebuffs = function(cs, e)
    local p = cs.player
    if (cs.storedHits or 0) <= 0 or (cs.storedDebuffs or 0) <= 0 then return end
    local n = 1
    for _ = 1, n do
        if cs.storedDebuffs <= 0 then break end
        local roll = math.random(1, 3)
        if roll == 1 then Core.ForceCrack(cs, e, 1)
        elseif roll == 2 then Fx.AddStagger(cs, e, 1)
        else Fx.AddHunt(cs, e, 1) end
        cs.storedDebuffs = cs.storedDebuffs - 1
    end
    SwordFx.Spawn(cs, "compensate_fly", e.x, e.y, { scale = 0.8, gap = 0.15 })
    SwordFx.Spawn(cs, "compensate_move", e.x, e.y, { scale = 0.8, gap = 0.15 })
    cs.storedHits = cs.storedHits - 1
    cs.comboWeakTimer = 4.0
    if cs.storedHits <= 0 then
        cs.storedDebuffs = 0
        SwordFx.Spawn(cs, "compensate_clear", cs.player.x, cs.player.y, { scale = 0.8, gap = 0.3 })
    end
end

BasicAttack = function(cs)
    CharArt.Play(cs, "attack")
    BasicAttackNow(cs)
end

SpearBasicAttack = function(cs)
    local p = cs.player
    local class = Config.Class()
    local held = p.intent > 0
    local range = class.basicRange + (p.rangePct or 0) * class.basicRange
    local arc = class.basicArc
    if held then
        -- 枪势加成收敛：原来 +32 距离 / +35° 扇形，视觉上像角色变大了一圈
        range = range + 18
        arc = arc + math.rad(18)
    end
    local seg = (cs.spearCombo or 0) + 1
    if seg > 3 then seg = 1 end
    local base = (seg == 3) and 1.8 or 0.9
    local empowered = (cs.spearBuffHits or 0) > 0
    local extra = 0
    local forceCrit = false
    local isThird = seg == 3

    if seg == 1 then extra = extra + F(p, "a1Pct") end
    if seg == 2 then extra = extra + F(p, "a2Pct") end
    if isThird then
        extra = extra + F(p, "a3Pct") + F(p, "combo3Pct")
        if (cs.next3aTimer or 0) > 0 then extra = extra + F(p, "next3aPct") end
        if F(p, "chargePct") > 0 then
            extra = extra + math.min(10, cs.chargeStacks or 0) * F(p, "chargePct")
        end
        if F(p, "a3Crit") > 0 then forceCrit = true end
    end
    if seg == 2 and F(p, "sweepPct") > 0 then
        range = range * (1 + F(p, "sweepRange"))
        extra = extra + F(p, "sweepPct")
    end
    if empowered and seg == 1 then extra = extra + 0.4 end

    local coef = base * (1 + p.basicPct) * (1 + extra)
    local targets = Core.ArcTargets(cs, p.x, p.y, cs.facing, range, arc)
    local totalDmg = 0
    for _, e in ipairs(targets) do
        local dmg = p.atk * coef
        if isThird and (e.hp / math.max(1, e.maxHp)) < 0.35 and F(p, "executePct") > 0 then
            dmg = dmg * (1 + F(p, "executePct"))
        end
        if (cs.killAtkStacks or 0) > 0 and F(p, "killAtkPct") > 0 then
            dmg = dmg * (1 + cs.killAtkStacks * F(p, "killAtkPct"))
        end
        Combat.HitEnemy(cs, e, dmg, false, true, false, "basic", forceCrit)
        totalDmg = totalDmg + dmg
        if seg == 2 and F(p, "a2True") > 0 then
            -- 嗜血裁决：2A 附加真伤。走 HitEnemy 会被算进物理伤害加成里，
            -- 数字也叠在主伤害上，看着像「没有护甲就不生效」。
            Combat.TrueDamage(cs, e, p.atk * F(p, "a2True"), "真伤")
        end

        -- 失衡：持有枪势、强化普攻、或专属加成
        if (held or empowered) and F(p, "chainSymbiosis") <= 0 then Fx.AddStagger(cs, e, 1) end
        if F(p, "basicStaggerChance") > 0 and math.random() < F(p, "basicStaggerChance") then
            Fx.AddStagger(cs, e, 1)
        end
        if seg == 2 and F(p, "sweepStagger") > 0 then Fx.AddStagger(cs, e, 1) end
        if isThird and F(p, "combo3Stagger") > 0 then Fx.AddStagger(cs, e, 1) end
        ApplyStoredDebuffs(cs, e)
        if F(p, "a3CritMaxStagger") > 0 and forceCrit then
            e.stagger = Core.DebuffCap(p, "stagger")
            e.staggerTimer = 3.0
        end
        -- 负面挂完再判一次连携（错位连携要求两种负面「同时存在」才触发）
        Core.TryCombo(cs, e)

        -- 第三段击退
        if isThird then
            local kb = 48 + F(p, "comboKnock") + (empowered and 24 or 0)
            local d = Dist(p.x, p.y, e.x, e.y)
            if d > 1 then
                e.x = e.x + (e.x - p.x) / d * kb
                e.y = e.y + (e.y - p.y) / d * kb
            end
        end

        -- 吸血
        if seg == 1 and F(p, "a1Lifesteal") > 0 then
            p.hp = math.min(p.maxHp, p.hp + dmg * F(p, "a1Lifesteal"))
        end
        if empowered and seg == 2 then
            p.hp = math.min(p.maxHp, p.hp + dmg * 0.25)
            SwordFx.Spawn(cs, "drain", p.x, p.y - 20, { scale = 0.7, gap = 0.3 })
            AddText(cs, p.x, p.y - 70, "+" .. math.floor(dmg * 0.25), S.col.green, 14)
        end

        -- 三段命中带挫裂 → 震荡
        if isThird and (e.crack or 0) > 0 and (F(p, "a3Combo") > 0 or empowered) then
            Core.TryCombo(cs, e, "震荡")
        end
        -- 印记共振：攻击带失衡目标概率挂猎痕
        if F(p, "huntOnStagger") > 0 and (e.stagger or 0) > 0 and math.random() < F(p, "huntOnStagger") then
            Fx.AddHunt(cs, e, 1)
        end
    end

    -- 强化普攻：每次命中让全部技能冷却 -1 秒
    if empowered and #targets > 0 then
        for id, v in pairs(p.cooldowns) do
            if v > 0 then p.cooldowns[id] = math.max(0, v - 1.0) end
        end
        cs.spearBuffHits = math.max(0, cs.spearBuffHits - 1)
        if cs.spearBuffHits <= 0 then cs.spearBuffTimer = 0 end
    end
    -- 连环挑击：第三段命中减技能 1 冷却
    if isThird and #targets > 0 and F(p, "combo3Cdr") > 0 then
        p.cooldowns[1] = math.max(0, (p.cooldowns[1] or 0) - F(p, "combo3Cdr"))
    end

    -- 2A 枪风领域
    if seg == 2 and F(p, "a2Wind") > 0 then
        cs.spearFields = cs.spearFields or {}
        cs.spearFields[#cs.spearFields + 1] = {
            x = p.x + math.cos(cs.facing) * 40,
            y = p.y + math.sin(cs.facing) * 40,
            r = 70, t = 0, life = 2.0, tick = 0,
            dmg = p.atk * 0.4, stagger = F(p, "windStagger") > 0,
        }
    end

    -- 连击推进与枪势
    -- 三段循环必须真的打中人才推进：空挥也攒层数会让第三段（必定暴击 / 叠满失衡）
    -- 在没打出 1A、2A 的情况下直接被触发。
    if #targets > 0 then
        cs.spearCombo = isThird and 0 or seg
    else
        cs.spearCombo = 0
    end
    -- 猛攻蓄力：重击不再只靠 3A —— 每次普攻命中就叠 1 层（3A 再额外 +1），
    -- 叠层难度大幅下降，也不需要先攒出三段才能吃到减伤/增伤
    if F(p, "chargePct") > 0 and #targets > 0 then
        cs.chargeStacks = math.min(10, (cs.chargeStacks or 0) + 1)
    end
    if isThird then
        GainMomentum(p, 1 + math.floor(F(p, "comboFullMomentum")))
        if F(p, "comboFullRefund") > 0 then p.cooldowns[1] = 0 end
        if F(p, "chargePct") > 0 then
            cs.chargeStacks = math.min(10, (cs.chargeStacks or 0) + 1)
        end
        if (cs.guardNextMomentum or 0) > 0 then
            AddMomentum(p, cs.guardNextMomentum)
            cs.guardNextMomentum = 0
        end
    end

    -- 视觉
    Fx.AddSlash(cs, p.x, p.y, cs.facing, range, arc,
        empowered and { 255, 220, 150 } or { 255, 205, 150 }, isThird and 8 or 5)
    if isThird then
        Fx.AddRing(cs, p.x, p.y, range * 0.8, { 255, 200, 130 }, 0.2, 4)
        cs.shake = math.max(cs.shake, 4)
    end
    cs.attackFlash = 0.12
    p.intentTimer = 5.0
end

RangerBasicAttack = function(cs)
    local p = cs.player
    local class = Config.Class()
    local range = class.basicRange * (1 + p.rangePct)
    local target = Enemy.NearestEnemy(cs, p.x, p.y, range * 1.3)
    local facing = target and math.atan(target.y - p.y, target.x - p.x) or cs.facing
    cs.facing = facing
    local coef = class.basicCoef * (1 + p.basicPct)
    local hunt = 1 + math.floor(F(p, "huntPerHit"))
    local crit = false
    if (cs.rangerCrit or 0) > 0 then
        crit = true
        cs.rangerCrit = cs.rangerCrit - 1
    end
    -- 疾退腾挪之后的下一发普攻必定暴击
    if (cs.rangerDodgeCrit or 0) > 0 then
        crit = true
        cs.rangerDodgeCrit = 0
    end
    if (cs.rangerSwap or 0) > 0 then
        -- 换位后第一发：伤害加成（原来给攻速，手感上体现不出来）
        coef = coef * (1 + 0.25 + F(p, "swapBasicPct") + F(p, "swapAs"))
        hunt = hunt + 1 + math.floor(F(p, "swapHunt"))
        if F(p, "swapCrit") > 0 then crit = true end
        cs.rangerSwap = 0
    end
    Fx.SpawnProj(cs, {
        x = p.x, y = p.y,
        vx = math.cos(facing) * 950, vy = math.sin(facing) * 950,
        r = 7, life = range / 950 + 0.5,
        dmg = p.atk * coef, isSkill = false,
        pierce = math.floor(F(p, "basicPierce")), kind = "arrow",
        hunt = hunt, slow = F(p, "basicSlow"), crit = crit,
        color = { 190, 245, 200 },
        splash = F(p, "basicSplash") > 0, splashPct = F(p, "basicSplashPct"),
        lifesteal = F(p, "basicLifesteal"),
        combo = "追猎",
    })
    cs.attackFlash = 0.10
    Fx.AddSlash(cs, p.x, p.y, facing, range, class.basicArc, { 190, 245, 200 }, 3)
end

MageBasicAttack = function(cs)
    local p = cs.player
    Sfx.Play("basic_cast")
    local class = Config.Class()
    local range = class.basicRange * (1 + p.rangePct)
    local target = Enemy.NearestEnemy(cs, p.x, p.y, range * 1.3)
    local facing = target and math.atan(target.y - p.y, target.x - p.x) or cs.facing
    cs.facing = facing
    Fx.SpawnProj(cs, {
        x = p.x, y = p.y,
        vx = math.cos(facing) * 720, vy = math.sin(facing) * 720,
        r = 9, life = range / 720 + 0.5,
        dmg = p.atk * class.basicCoef * (1 + p.basicPct), isSkill = false,
        kind = "orb", color = { 200, 170, 255 }, combo = nil,
    })
    cs.attackFlash = 0.10
end

RangerSkillCD = function(cs, id, base)
    local p = cs.player
    local cd = base * (1 - p.cdr)
    if id == 2 then cd = cd + F(p, "r2Cd") end
    if id == 4 then cd = cd + F(p, "trapCd") end
    if id == 6 then cd = cd + F(p, "swapCd") end
    if (cs.comboEchoPenalty or 0) > 0 then cd = cd * 1.2 end
    return math.max(0.4, cd)
end

RangerCastSkill = function(slot)
    local cs = S.combat
    if not cs or cs.showBuffs then return end
    local p = cs.player
    local id = cs.run.loadout[slot]
    local sk = id and Config.SkillByID(id)
    if not sk then return end

    local cd = RangerSkillCD(cs, id, sk.cd)
    -- 换位需要目标：没有可换位的敌人时不空放，也不吃冷却
    if id == 6 then
        local has = false
        for _, e in ipairs(cs.enemies) do
            if (e.hunt or 0) > 0 then has = true break end
        end
        if not has and not Enemy.NearestEnemy(cs, p.x, p.y, 500) then
            UI.SetToast("附近没有目标", 0.8)
            return
        end
    end
    if (p.cooldowns[id] or 0) > 0 then
        if (p.freeCharges and p.freeCharges[id] or 0) > 0 then
            p.freeCharges[id] = p.freeCharges[id] - 1
        elseif id == 6 and F(p, "swapCharge") > 0 and (p.charges[id] or 0) > 0 then
            p.charges[id] = p.charges[id] - 1
        elseif id == 4 and (p.charges[id] or 0) > 0 then
            -- 多重罗网：冷却中也能用掉多出来的一层陷阱充能
            p.charges[id] = p.charges[id] - 1
        else
            return
        end
    else
        p.cooldowns[id] = cd
    end

    SpawnAfterimage(cs, 0, F(p, "illusionChance"), id)

    if id == 1 then
        cs.rapidTimer = 5 + F(p, "rapidDur")
        cs.rapidStacks = 0
        AddText(cs, p.x, p.y - 50, "精准速射", S.col.green, 16)
        Fx.AddTelegraph(cs, { kind = "circle", x = p.x, y = p.y, r = 54,
            color = { 150, 240, 170 }, life = 0.36 })
    elseif id == 2 then
        -- 有摇杆/键盘输入时朝输入方向翻滚，没有输入才向后撤
        local back = 80
        local dirx, diry, ang, hasInput = DashDir(cs)
        local bx, by
        if hasInput then
            bx = p.x + dirx * back
            by = p.y + diry * back
        else
            bx = p.x - math.cos(cs.facing) * back
            by = p.y - math.sin(cs.facing) * back
        end
        local rx, ry = Room.ResolveCircleWalls(cs, bx, by, p.radius)
        local fromX, fromY = p.x, p.y
        p.x = Config.Clamp(rx, p.radius, WORLD_W - p.radius)
        p.y = Config.Clamp(ry, p.radius, WORLD_H - p.radius)
        p.invulnTimer = 0.3 + F(p, "dodgeInvuln")
        GainMomentum(p, 1 + math.floor(F(p, "dodgeStacks")))
        -- 翻滚后下一次普攻必定暴击（原来只有陷阱能拿到「狩猎契机」，疾退什么都没有）
        cs.rangerDodgeCrit = 1
        Fx.AddTrail(cs, p.x, p.y, { 140, 230, 170 }, 13)
        Fx.AddTelegraph(cs, { kind = "line", x = fromX, y = fromY, x2 = p.x, y2 = p.y,
            color = { 150, 240, 170 }, life = 0.3 })
    elseif id == 3 then
        local charge = math.max(0, 0.6 + F(p, "snipeCharge"))
        local coef = 2.6 * (1 + F(p, "snipePct"))
        AimAt(cs, 900, math.rad(120))
        -- 手动瞄准的方向要记下来：蓄力结束时 aimLock 已经清掉了，
        -- 之前这里再读 cs.aimLock 永远是 nil，长按选的朝向会被自动索敌顶掉
        local manualFacing = nil
        if cs.aimLock or (cs.facingLock or 0) > 0 then manualFacing = cs.facing end
        -- 蓄力期间角色可能还在跑位：箭要固定从「按下技能的那一刻」的位置射出去
        local castX, castY = p.x, p.y
        -- 方向也在按下的瞬间锁定：蓄力结束前最近敌人换了，箭不能跟着拐弯
        local lockTarget = manualFacing and nil or Enemy.NearestEnemy(cs, castX, castY, 900)
        local lockFacing = manualFacing
            or (lockTarget and math.atan(lockTarget.y - castY, lockTarget.x - castX))
            or cs.facing
        local function shoot()
            local facing = lockFacing
            cs.snipeCharge = nil
            Fx.SpawnProj(cs, {
                x = castX, y = castY,
                vx = math.cos(facing) * 1150, vy = math.sin(facing) * 1150,
                r = 9, life = 1.2, dmg = p.atk * coef * (1 + p.skillPct),
                isSkill = true, pierce = 6, kind = "arrow",
                hunt = 2, crit = false, color = { 255, 230, 150 },
                len = 46,   -- 狙击箭明显更长，一眼能看出是「大箭」
                combo = "追猎", boom = F(p, "snipeBoom"),
            })
            Fx.AddTelegraph(cs, { kind = "corridor", x = castX, y = castY, facing = facing,
                len = 860, width = 34, color = { 255, 230, 150 }, life = 0.3 })
            Fx.AddParticles(cs, castX, castY, { 255, 230, 150 }, 10)
            -- 出膛闪光 + 沿弹道铺一串光点，强化「一箭穿过去」的观感
            Fx.AddRing(cs, castX, castY, 42, { 255, 240, 190 }, 0.22, 4)
            for d = 60, 420, 60 do
                Fx.AddTrail(cs, castX + math.cos(facing) * d, castY + math.sin(facing) * d,
                    { 255, 235, 170 }, 9)
            end
            cs.shake = math.max(cs.shake, 5)
        end
        if charge <= 0.01 then
            shoot()
        else
            AddText(cs, p.x, p.y - 50, "蓄力", S.col.gold, 14)
            cs.snipeCharge = { x = p.x, y = p.y, facing = cs.facing, dur = charge, t = 0 }
            cs.pendingHits[#cs.pendingHits + 1] = { t = charge, fn = shoot }
        end
    elseif id == 4 then
        cs.rangerTraps = cs.rangerTraps or {}
        local maxTraps = 1 + math.floor(F(p, "trapCount"))
        if #cs.rangerTraps >= maxTraps then table.remove(cs.rangerTraps, 1) end
        -- 夹子判定明显小于视觉外框，避免“擦边就触发”的错觉
        local trapR = 46 * (1 + F(p, "trapRadius"))
        local tx, ty = p.x + math.cos(cs.facing) * 90, p.y + math.sin(cs.facing) * 90
        if cs.aimPoint then tx, ty = cs.aimPoint.x, cs.aimPoint.y end
        local rx, ry = Room.ResolveCircleWalls(cs, tx, ty, 10)
        tx = Config.Clamp(rx, 20, WORLD_W - 20)
        ty = Config.Clamp(ry, 20, WORLD_H - 20)
        cs.rangerTraps[#cs.rangerTraps + 1] = {
            x = tx, y = ty, r = trapR,
            t = 3 + F(p, "trapDur"), slow = 0.4 + F(p, "trapSlow"),
            hunt = 1 + math.floor(F(p, "trapHuntStacks")),
            -- 狩猎契机 = 下次普攻必定暴击，可叠 3 层；迟滞罗网多给 1 层
            crit = 1 + math.floor(F(p, "trapCritStacks")) + math.floor(F(p, "trapCrit")),
            root = 1.2 + F(p, "trapRoot"),
            triggered = false,
        }
        Fx.AddTelegraph(cs, { kind = "circle", x = tx, y = ty, r = trapR + 10,
            color = { 150, 240, 170 }, life = 0.5 })
        AddText(cs, tx, ty - 30, "陷阱", S.col.green, 16)
    elseif id == 5 then
        AimAt(cs, 700, math.rad(110))
        local count = 4 + math.floor(F(p, "volleyArrows"))
        local coef = 0.85 * (1 + F(p, "volleyPct"))
        for i = 1, count do
            local spread = (i - (count + 1) / 2) * 0.10
            local ang = cs.facing + spread
            Fx.SpawnProj(cs, {
                x = p.x, y = p.y,
                vx = math.cos(ang) * 900, vy = math.sin(ang) * 900,
                r = 6, life = 1.0, dmg = p.atk * coef * (1 + p.skillPct),
                isSkill = true, kind = "arrow", hunt = 1,
                len = 22,
                color = { 190, 245, 200 }, combo = "追猎",
                execute = F(p, "volleyComboChance"),
            })
        end
        -- 指示器要和真实弹道对齐：箭速 900 × 1.0 秒 ≈ 900 码射程，
        -- 扇面只覆盖最外两支箭的散布（原来 640 太短、扇面比实际宽）
        local halfArc = 0.10 * (count - 1) / 2 + math.atan(6 / 60)
        Fx.AddTelegraph(cs, { kind = "sector", x = p.x, y = p.y, facing = cs.facing,
            range = 900, arc = halfArc * 2,
            color = { 190, 245, 200 }, life = 0.42 })
        -- 连射：起手扇形火花，和单体攻击区分
        Fx.AddParticles(cs, p.x, p.y, { 170, 240, 200 }, 12)
        Fx.AddRing(cs, p.x, p.y, 40, { 170, 240, 200 }, 0.2, 3)
        cs.attackFlash = 0.12
    elseif id == 6 then
        local target = nil
        for _, e in ipairs(cs.enemies) do
            if (e.hunt or 0) > 0 then target = e break end
        end
        target = target or Enemy.NearestEnemy(cs, p.x, p.y, 500)
        if target then
            local ang = math.atan(target.y - p.y, target.x - p.x)
            -- 穿到目标身后落地，回头面对它
            -- 落在目标身后「一段距离」，不是贴着怪站位：留出拉弓的空间，也别一落地就被贴脸
            local behind = (target.radius or 14) + p.radius + 100
            local nx = target.x + math.cos(ang) * behind
            local ny = target.y + math.sin(ang) * behind
            local rx, ry = Room.ResolveCircleWalls(cs, nx, ny, p.radius)
            local fromX, fromY = p.x, p.y
            p.x = Config.Clamp(rx, p.radius, WORLD_W - p.radius)
            p.y = Config.Clamp(ry, p.radius, WORLD_H - p.radius)
            cs.facing = ang + math.pi
            Fx.AddTrail(cs, p.x, p.y, { 190, 245, 200 }, 13)
            Fx.AddTelegraph(cs, { kind = "line", x = fromX, y = fromY, x2 = p.x, y2 = p.y,
                color = { 190, 245, 200 }, life = 0.34 })
            Fx.AddTelegraph(cs, { kind = "circle", x = p.x, y = p.y, r = 130,
                color = { 190, 245, 200 }, life = 0.42 })
            -- 瞬移落地也无敌一小段，避免刚换位就被贴脸打死
            p.invulnTimer = math.max(p.invulnTimer, 0.25)
            cs.rangerSwap = 1
            cs.rangerSwapCombo = F(p, "swapCombo") > 0 and 1 or 0
            cs.rapidTimer = math.max(cs.rapidTimer or 0, 1.0)
            if F(p, "swapAoeHunt") > 0 then
                for _, e in ipairs(cs.enemies) do
                    if Dist(p.x, p.y, e.x, e.y) < 130 then Fx.AddHunt(cs, e, 1) end
                end
            end
            if F(p, "huntCycle") > 0 then
                p.cooldowns[4] = math.max(0, (p.cooldowns[4] or 0) - 2)
            end
        end
    end
end

MageSkillCD = function(cs, id, base)
    local p = cs.player
    local cd = base * (1 - p.cdr)
    if id == 2 then cd = cd + F(p, "m2Cd") end
    local sk = Config.SkillByID(id)
    if sk and sk.element == "bolt" and cs.mageSpec == "bolt" then cd = cd * 0.8 end
    if (cs.comboEchoPenalty or 0) > 0 then cd = cd * 1.2 end
    return math.max(0.3, cd)
end

MageField = function(cs, o)
    cs.mageFields[#cs.mageFields + 1] = o
end

MageCastSkill = function(slot)
    local cs = S.combat
    if not cs or cs.showBuffs then return end
    local p = cs.player
    local id = cs.run.loadout[slot]
    local sk = id and Config.SkillByID(id)
    if not sk then return end

    local cd = MageSkillCD(cs, id, sk.cd)
    if (p.cooldowns[id] or 0) > 0 then return end
    -- 单体技能没有目标时不空放，也不吃冷却
    if id == 3 and not Enemy.NearestEnemy(cs, p.x, p.y, 700) then
        UI.SetToast("附近没有目标", 0.8)
        return
    end
    p.cooldowns[id] = cd
    if sk.element == "bolt" then
        cs.boltCasts = (cs.boltCasts or 0) + 1
        if F(p, "overloadCharge") > 0 and cs.boltCasts >= 3 then
            cs.boltCasts = 0
            p.cooldowns[id] = 0
            AddText(cs, p.x, p.y - 56, "电能暴走", S.col.gold, 15)
        end
    end

    -- 元素亲和 / 时间法师 / 共鸣 / 过载 / 混沌 / 答题
    cs.resonanceStacks = math.min(5, (cs.resonanceStacks or 0) + (F(p, "elemResonance") > 0 and 1 or 0))
    if (cs.resonanceStacks or 0) > 0 then cs.resonanceTimer = 8 end
    if F(p, "timeMage") > 0 then
        for oid, v in pairs(p.cooldowns) do
            if oid ~= id and v > 0 then p.cooldowns[oid] = math.max(0, v - 0.25) end
        end
    end
    if sk.element then
        if cs.quizElement == sk.element then
            cs.quizStacks = math.min(5, (cs.quizStacks or 0) + (F(p, "quiz") > 0 and 1 or 0))
        else
            cs.quizElement = sk.element
            cs.quizStacks = 0
        end
    end
    if F(p, "elemOverload") > 0 and math.random() < 0.2 then
        p.cooldowns[id] = 0
        SwordFx.Spawn(cs, "cd_reset", p.x, p.y, { scale = 0.85, gap = 0.3 })
        cs.overloadTimer = 1.0
    end
    if F(p, "chaos") > 0 and math.random() < 0.2 then cs.chaosTimer = 1.0 end

    local target
    if cs.aimPoint then target = Enemy.NearestEnemyTo(cs, cs.aimPoint.x, cs.aimPoint.y, 280) end
    target = target or Enemy.NearestEnemy(cs, p.x, p.y, 700)
    local facing
    if cs.aimLock then
        facing = cs.facing          -- 手动瞄准：用玩家选的方向
    else
        facing = target and math.atan(target.y - p.y, target.x - p.x) or cs.facing
        cs.facing = facing
    end

    local elemMul = sk.element and Core.ElemMul(cs, sk.element) or 1
    if sk.element == "bolt" and F(p, "staticBolt") > 0 and Core.InBoltField(cs) then
        elemMul = elemMul * (1 + F(p, "staticBolt"))
    end
    local skillMul = 1 + p.skillPct + F(p, "m" .. id .. "Pct")

    if id == 1 then
        Sfx.Play("fireball_cast")
        Fx.SpawnProj(cs, {
            x = p.x, y = p.y,
            vx = math.cos(facing) * 700, vy = math.sin(facing) * 700,
            r = 12, life = 1.2, dmg = p.atk * 2.0 * skillMul * elemMul,
            isSkill = true, kind = "fire", element = "fire", skill = id,
            color = { 255, 150, 90 },
            fx = "fire_proj", fxImpact = "fire_impact", fxImpactRot = true, fxScale = 0.55,
        })
        Fx.AddTelegraph(cs, { kind = "corridor", x = p.x, y = p.y, facing = facing,
            len = 760, width = 40, color = { 255, 150, 90 }, life = 0.4 })
    elseif id == 2 then
        local radius = 240
        Sfx.Play("frost_cast")
        Fx.SpawnFx(cs, "frost", p.x, p.y, { rot = facing, scale = 2.9 })
        Fx.AddRing(cs, p.x, p.y, radius, { 150, 220, 255 }, 0.34, 4)
        Fx.AddRing(cs, p.x, p.y, radius * 0.62, { 200, 240, 255 }, 0.22, 2)
        Sfx.Play("frost_burst")
        local arc = math.rad(60) + F(p, "freezeArc")
        local targets
        if F(p, "iceNova") > 0 then
            targets = Core.ArcTargets(cs, p.x, p.y, facing, radius, math.pi * 2)
            Fx.AddRing(cs, p.x, p.y, radius, { 150, 220, 255 }, 0.3, 6)
            Fx.AddTelegraph(cs, { kind = "circle", x = p.x, y = p.y, r = radius,
                color = { 150, 220, 255 }, life = 0.42 })
        else
            targets = Core.ArcTargets(cs, p.x, p.y, facing, radius, arc)
            Fx.AddSlash(cs, p.x, p.y, facing, radius, arc, { 150, 220, 255 }, 7)
            Fx.AddTelegraph(cs, { kind = "sector", x = p.x, y = p.y, facing = facing,
                range = radius, arc = arc, color = { 150, 220, 255 }, life = 0.42 })
        end
        for _, e in ipairs(targets) do
            local amount = p.atk * 1.0 * skillMul * elemMul
            if F(p, "absoluteZero") > 0 and (e.freezeTimer or 0) > 0 then
                amount = amount + p.atk
            end
            Combat.HitEnemy(cs, e, amount, true, true, false, "skill")
            Core.ApplyElementHit(cs, e, "ice", id)
        end
    elseif id == 3 then
        local e = target
        if e then
            Sfx.Play("thunder_cast")
            local bonus = 1
            if (e.burnTimer or 0) > 0 or (e.freezeTimer or 0) > 0 then bonus = 1.5 end
            if F(p, "thunderCrit") > 0 then bonus = bonus + (F(p, "thunderCrit") - 1.5) end
            Fx.AddBolt(cs, e.x, e.y - 210, e.x, e.y, { 255, 240, 150 }, 0.22)
            Fx.SpawnFx(cs, "thunder", e.x, e.y, { scale = 0.9 })
            Sfx.Play("thunder_hit")
            if (e.burnTimer or 0) > 0 or (e.freezeTimer or 0) > 0 then
                Sfx.Play("thunder_crit")
            end
            Fx.AddTelegraph(cs, { kind = "line", x = p.x, y = p.y, x2 = e.x, y2 = e.y,
                color = { 255, 235, 140 }, life = 0.28 })
            Combat.HitEnemy(cs, e, p.atk * 2.5 * bonus * skillMul * elemMul, true, true, false, "skill")
            Core.ApplyElementHit(cs, e, "bolt", id)
            Fx.AddSlash(cs, p.x, p.y, facing, 420, math.rad(8), { 255, 235, 140 }, 6)
        end
    elseif id == 4 then
        Sfx.Play("ice_cast")
        Fx.SpawnProj(cs, {
            x = p.x, y = p.y,
            vx = math.cos(facing) * 820, vy = math.sin(facing) * 820,
            r = 9, life = 1.1, dmg = p.atk * 1.4 * skillMul * elemMul,
            isSkill = true, kind = "ice", element = "ice", skill = id,
            slow = 0.5 + F(p, "slowBonus"), color = { 150, 220, 255 },
            fx = "ice_proj", fxImpact = "ice_impact", fxImpactRot = true, fxScale = 0.55,
        })
        Fx.AddTelegraph(cs, { kind = "corridor", x = p.x, y = p.y, facing = facing,
            len = 860, width = 30, color = { 150, 220, 255 }, life = 0.38 })
    elseif id == 5 then
        local first = target
        if not first and #cs.enemies > 0 then first = cs.enemies[1] end
        if first then
            Sfx.Play("chain_cast")
            local chain = 3 + math.floor(F(p, "boltChain"))
            local range = 96 + F(p, "boltRange") * 32
            local done = {}
            local current = first
            local count = 0
            local fxFromX, fxFromY = p.x, p.y
            Fx.AddTelegraph(cs, { kind = "line", x = p.x, y = p.y, x2 = first.x, y2 = first.y,
                color = { 255, 235, 140 }, life = 0.3 })
            while current and count < chain do
                done[current] = true
                local amount = p.atk * 1.2 * skillMul * elemMul
                if F(p, "thunderExecute") > 0 and current.hp < current.maxHp * 0.5 then
                    amount = amount * 2
                end
                Combat.HitEnemy(cs, current, amount, true, true, false, "skill")
                Core.ApplyElementHit(cs, current, "bolt", id)
                -- 连锁闪电特效：从上一个被电到的目标指向当前目标
                Fx.SpawnFx(cs, "chain", current.x, current.y,
                    { rot = math.atan(current.y - fxFromY, current.x - fxFromX) })
                Sfx.Play("chain_link")
                fxFromX, fxFromY = current.x, current.y
                if F(p, "boltKillCdr") > 0 then
                    for oid, v in pairs(p.cooldowns) do
                        if v > 0 then p.cooldowns[oid] = math.max(0, v - F(p, "boltKillCdr")) end
                    end
                end
                count = count + 1
                local nextE = nil
                for _, e in ipairs(cs.enemies) do
                    if not done[e] and Dist(current.x, current.y, e.x, e.y) < range then
                        nextE = e
                        break
                    end
                end
                if nextE then
                    Fx.AddBolt(cs, current.x, current.y, nextE.x, nextE.y, { 255, 235, 150 }, 0.2)
                end
                current = nextE
            end
            if F(p, "lightningStorm") > 0 then
                for _, e in ipairs(Core.ArcTargets(cs, first.x, first.y, 0, 128, math.pi * 2)) do
                    Combat.HitEnemy(cs, e, p.atk * 1.0 * skillMul * elemMul, true, true, false, "skill")
                    Core.ApplyElementHit(cs, e, "bolt", id)
                end
                Fx.AddRing(cs, first.x, first.y, 130, { 255, 235, 140 }, 0.3, 5)
                Fx.AddTelegraph(cs, { kind = "circle", x = first.x, y = first.y, r = 128,
                    color = { 255, 235, 140 }, life = 0.42 })
            end
        end
    elseif id == 6 then
        if F(p, "dragonBreath") > 0 then
            -- 龙息（烈焰冲击的强化形态）：2 秒持续火焰喷射，窄扇形、总量略高但秒伤更低
            local radius = 300
            local arc = math.rad(85)
            MageField(cs, {
                x = p.x, y = p.y, r = radius, facing = facing, arc = arc,
                t = 0, life = 2.0, tick = 0, breath = true,
                dmg = 0.24, mul = skillMul * elemMul,
                element = "fire", skill = id, follow = true,
            })
            Sfx.Play("flame_burst")
            Fx.AddTelegraph(cs, { kind = "sector", x = p.x, y = p.y, facing = facing,
                range = radius, arc = arc, color = { 255, 150, 90 }, life = 0.45 })
        else
            Sfx.Play("flame_cast")
            local targets = Core.ArcTargets(cs, p.x, p.y, facing, 220, math.rad(140))
            for _, e in ipairs(targets) do
                local amount = p.atk * 1.5 * skillMul * elemMul
                if (e.burnTimer or 0) > 0 then
                    amount = amount * (1 + 0.5 + F(p, "burnBonus"))
                end
                Combat.HitEnemy(cs, e, amount, true, true, false, "skill")
                Core.ApplyElementHit(cs, e, "fire", id)
            end
            Fx.AddSlash(cs, p.x, p.y, facing, 220, math.rad(140), { 255, 150, 90 }, 7)
            Fx.SpawnFx(cs, "flame", p.x, p.y, { rot = facing, scale = 2.1 })
            Sfx.Play("flame_burst")
            Fx.AddTelegraph(cs, { kind = "sector", x = p.x, y = p.y, facing = facing,
                range = 220, arc = math.rad(140), color = { 255, 150, 90 }, life = 0.42 })
        end
    elseif id == 7 then
        local fieldR = 160 * (1 + F(p, "staticRadius"))
        Sfx.Play("static_cast")
        MageField(cs, {
            x = p.x, y = p.y, r = fieldR,
            t = 0, life = 5, tick = 0, dmg = 0.3 * (1 + F(p, "m7Pct")), slow = 0.2,
            element = "bolt", skill = id, fx = "static",
            follow = true,       -- 力场跟着法师走（原来固定在地上，敌人一跑就空）
            sfxLoop = Sfx.StartLoop("static"),
        })
        Fx.AddTelegraph(cs, { kind = "circle", x = p.x, y = p.y, r = fieldR,
            color = { 255, 235, 140 }, life = 0.55 })
    elseif id == 8 then
        local cx, cy = p.x + math.cos(facing) * 200, p.y + math.sin(facing) * 200
        if cs.aimPoint then cx, cy = cs.aimPoint.x, cs.aimPoint.y
        elseif target then cx, cy = target.x, target.y end
        Sfx.Play("meteor_cast")
        Sfx.Play("meteor_fall")
        Sfx.PlayAfter("meteor_hit", 0.22)
        Fx.AddBolt(cs, cx, cy - 240, cx, cy, { 255, 170, 100 }, 0.26)
        -- 落下的陨石 + 落地冲击（冲击稍微延后，和陨石落点对上）
        Fx.SpawnFx(cs, "meteor", cx, cy - 150, { rot = math.pi / 2, scale = 0.75, life = 0.32 })
        Fx.SpawnFx(cs, "meteor_hit", cx, cy, { scale = 1.05, delay = 0.22 })
        for _, e in ipairs(Core.ArcTargets(cs, cx, cy, 0, 96, math.pi * 2)) do
            Combat.HitEnemy(cs, e, p.atk * 3.0 * skillMul * elemMul, true, true, false, "skill")
            Core.ApplyElementHit(cs, e, "fire", id)
        end
        Fx.AddRing(cs, cx, cy, 100, { 255, 140, 80 }, 0.35, 8)
        Fx.AddTelegraph(cs, { kind = "circle", x = cx, y = cy, r = 100,
            color = { 255, 140, 80 }, life = 0.45 })
        cs.shake = math.max(cs.shake, 8)
    elseif id == 9 then
        Sfx.Play("blizzard_cast")
        -- 暴风雪可以指定落点：拖到哪就下在哪，点按默认砸最近敌人
        local cx, cy = p.x + math.cos(facing) * 200, p.y + math.sin(facing) * 200
        if cs.aimPoint then cx, cy = cs.aimPoint.x, cs.aimPoint.y
        elseif target then cx, cy = target.x, target.y end
        MageField(cs, {
            x = cx, y = cy, r = 128,
            t = 0, life = 4 + F(p, "blizzardDur"), tick = 0, dmg = 0.3,
            slow = 0.3 + F(p, "blizzardSlow"), element = "ice", skill = id, fx = "blizzard",
            eternal = F(p, "eternalWinter") > 0,
            iceBonus = F(p, "blizzardIce"),
            sfxLoop = Sfx.StartLoop("blizzard"),
        })
        Fx.AddTelegraph(cs, { kind = "circle", x = cx, y = cy, r = 128,
            color = { 150, 220, 255 }, life = 0.55 })
    end

    -- 奥术回响：同系技能复读 40%
    if F(p, "arcaneEcho") > 0 and cs.lastSpellElement == sk.element and target then
        local echo = p.atk * 0.4 * 2.0
        for _, e in ipairs(Core.ArcTargets(cs, target.x, target.y, 0, 100, math.pi * 2)) do
            Combat.HitEnemy(cs, e, echo, true, true, false, "skill")
        end
        Fx.AddRing(cs, target.x, target.y, 90, { 200, 170, 255 }, 0.3, 4)
    end
    cs.lastSpellElement = sk.element
end

ReplayRangedPhantom = function(cs, ph)
    local p = cs.player
    cs.phantomHits = (cs.phantomHits or 0) + 1
    local f = ph.coef
    local target = Enemy.NearestEnemy(cs, ph.x, ph.y, 500)
    local facing = target and math.atan(target.y - ph.y, target.x - ph.x) or ph.facing
    -- 按「复刻的是哪个技能」取系数。原来固定 1.0 倍：
    -- 增益/位移类技能会凭空打出一发满伤害箭，而真正的输出技能又打不出应有的强度。
    local coef, pierce = 1.0, 1
    if ph.skill == 3 then coef, pierce = 2.6, 3          -- 穿魂狙击
    elseif ph.skill == 5 then coef = 0.85                -- 箭影连射（一支的量）
    elseif ph.skill == 4 then coef = 0.9                 -- 陷阱：影子补一发
    elseif ph.skill == 6 then coef = 1.2                 -- 掠袭换位
    elseif ph.skill == 1 or ph.skill == 2 then coef = 0.6   -- 增益/位移：影子也有输出，不然只剩空模型
    end
    Fx.SpawnProj(cs, {
        x = ph.x, y = ph.y,
        vx = math.cos(facing) * 900, vy = math.sin(facing) * 900,
        r = 8, life = 1.0, dmg = p.atk * coef * f * (1 + p.skillPct), isSkill = true,
        pierce = pierce, kind = IsRanger() and "arrow" or "orb",
        color = ph.color or { 200, 180, 255 }, combo = "追猎", hunt = 1,
    })
    -- 虚影回响的「随机物理负面」原来被忽略了，残影看着像纯装饰
    if ph.debuff then
        for _, e in ipairs(Core.ArcTargets(cs, ph.x, ph.y, facing, 150, math.rad(180))) do
            if math.random() < 0.5 then Fx.AddStagger(cs, e, 1) else Fx.AddHunt(cs, e, 1) end
        end
    end
end

ChargeMax = function(p, id)
    if IsRanger() then
        -- 多重罗网：陷阱技能多 1 层充能，才能真正「同时存 2 个」
        -- （单靠 maxTraps 不够：陷阱只存在 3 秒，而技能冷却 11 秒）
        if id == 4 then return 1 + math.floor(F(p, "trapCount")) end
        if id == 6 then return 1 + math.floor(F(p, "swapCharge")) end
        return 1
    end
    if IsSpear() then
        if id == 2 then return 1 + math.floor(F(p, "dashCharges")) end
        if id == 5 then return 1 + math.floor(F(p, "backCharges")) end
        return 1
    end
    if id == 2 then return 1 + math.floor(F(p, "dashCharges")) end
    if id == 4 then return 1 + math.floor(F(p, "spinCharges")) end
    return 1
end

SkillCD = function(cs, id, base)
    local p = cs.player
    local cd = base * (1 - p.cdr)
    if id == 2 then cd = cd + F(p, "dashCd") end
    if id == 4 then cd = (cd + F(p, "spinCd")) * (1 + F(p, "spinCdMul")) end
    if id == 5 then cd = cd + F(p, "parryCd") end
    if id == 6 then cd = (cd + F(p, "blinkCd")) * (1 + F(p, "blinkCdMul")) end
    if (cs.comboEchoPenalty or 0) > 0 then cd = cd * 1.2 end
    -- 残刃轻击：每层残刃使技能冷却 -3%（最多 -45%）
    if BladeActive(p) and F(p, "bladeCdPer") > 0 then
        cd = cd * (1 - math.min(0.45, F(p, "bladeCdPer") * p.blade))
    end
    return math.max(0.5, cd)
end

ReplaySpearPhantom = function(cs, ph)
    cs.phantomHits = (cs.phantomHits or 0) + 1
    local p = cs.player
    local f = ph.coef
    local x, y, facing = ph.x, ph.y, ph.facing
    local col = ph.color or { 255, 205, 150 }
    local hits = 0
    if ph.skill == 1 then
        -- 三段枪式本身是给普攻附魔的增益，没有直接伤害。影子照着打三段，
        -- 等于凭空多出 3.4 倍技能伤害（测试反馈的「强化普攻技能伤害异常」）。
        hits = Combat.ArcHitAt(cs, x, y, facing, 92, math.rad(130), 0.8 * f, true, 0, {
            src = "skill", slashColor = col })
    elseif ph.skill == 2 then
        hits = Combat.ArcHitAt(cs, x, y, facing, 150, math.rad(60), 1.6 * f, true, 0,
            { src = "skill", slashColor = col, staggerChance = 1 })
    elseif ph.skill == 4 then
        -- 掷枪：影子也真的把枪扔出去，而不是原地戳一下
        cs.spearShots = cs.spearShots or {}
        cs.spearShots[#cs.spearShots + 1] = {
            x = x, y = y,
            dirx = math.cos(facing), diry = math.sin(facing),
            speed = 980, traveled = 0, maxDist = 560,
            pierce = 3, hit = {},
            dmg = p.atk * 1.7 * f * (1 + p.skillPct),
            usedMomentum = false,
            stagger = 1,
            returning = false,
        }
        hits = 1
    elseif ph.skill == 5 then
        -- 回马枪：往前一格再刺，带失衡
        local tx = x + math.cos(facing) * 60
        local ty = y + math.sin(facing) * 60
        hits = Combat.ArcHitAt(cs, tx, ty, facing, 130, math.rad(70), 1.6 * f, true, 0,
            { src = "skill", slashColor = col, staggerChance = 1 })
    elseif ph.skill == 3 or ph.skill == 6 then
        hits = Combat.ArcHitAt(cs, x, y, facing, 145, math.pi * 2, 1.8 * f, true, 1,
            { src = "skill", slashColor = col, staggerChance = 1 })
    else
        hits = Combat.ArcHitAt(cs, x, y, facing, 86, math.rad(120), 1.0 * f, true, 0,
            { src = "skill", slashColor = col })
    end
    if hits > 0 then
        if F(p, "phantomMomentum") > 0 then GainMomentum(p, 1) end
        if F(p, "phantomStagger") > 0 then
            for _, e in ipairs(Core.ArcTargets(cs, x, y, facing, 150, math.rad(180))) do
                Fx.AddStagger(cs, e, 1)
            end
        end
        if ph.debuff then
            for _, e in ipairs(Core.ArcTargets(cs, x, y, facing, 150, math.rad(180))) do
                if math.random() < 0.5 then Fx.AddStagger(cs, e, 1) else Fx.AddHunt(cs, e, 1) end
            end
        end
    end
end

FollowsPlayer = function(id)
    if IsMage() then return false end
    if IsSpear() then return id == 2 end
    if IsRanger() then return id == 2 or id == 6 end
    return id == 2 or id == 6      -- 剑客：闪影突进 / 瞬影连斩
end

StartDash = function(cs, coef, speed, t, src, dir)
    local dirx, diry, ang, hasInput
    if dir then
        dirx, diry, ang, hasInput = dir[1], dir[2], dir[3], true
        cs.facing = ang
    else
        dirx, diry, ang, hasInput = DashDir(cs)
        if hasInput then cs.facing = ang end   -- 朝输入方向冲，冲完面朝也转过去
    end
    cs.dash = {
        t = t, dirx = dirx, diry = diry,
        speed = speed, coef = coef, hit = {}, src = src, iframe = true,
    }
    local cs2 = S.combat
    if cs2 then
        SwordFx.Spawn(cs2, "sk_dash", cs2.player.x, cs2.player.y, { rot = ang, scale = 1.0, gap = 0.2 })
        SwordFx.Spawn(cs2, "sk_dash_after", cs2.player.x, cs2.player.y, { scale = 0.9, gap = 0.2 })
        SwordFx.Spawn(cs2, "invul", cs2.player.x, cs2.player.y, { scale = 0.8, gap = 0.4 })
    end
end

SpearStartDash = function(cs, coef, speed, t, iframe, dr)
    local dirx, diry, ang, hasInput = DashDir(cs)
    if hasInput then cs.facing = ang end
    cs.dash = {
        t = t, dirx = dirx, diry = diry,
        speed = speed, coef = coef, hit = {}, src = "dash",
        spear = true, iframe = iframe, dr = dr or 0,
    }
end

CastSkill = function(slot)
    local cs = S.combat
    if not cs or cs.showBuffs or cs.paused then return end
    local id = cs.run and cs.run.loadout[slot]
    if not id then return end
    local p = cs.player
    local ready = (p.cooldowns[id] or 0) <= 0
        or ((p.freeCharges and p.freeCharges[id]) or 0) > 0
        or ((p.charges and p.charges[id]) or 0) > 0
    if ready then CharArt.Play(cs, "skill", { skill = id }) end
    -- 立即结算：松手那一刻的瞄准状态（aimLock / aimPoint / facing）仍然有效，
    -- 自动索敌也按当时的位置算，不会因为延迟而用上过期方向
    return CastSkillNow(slot)
end

SpearSkillCD = function(cs, id, base)
    local p = cs.player
    local cd = base * (1 - p.cdr)
    if id == 2 then cd = cd + F(p, "dashCd") end
    if id == 4 then cd = cd + F(p, "throwCd") end
    if id == 5 then cd = cd + F(p, "backCd") end
    if id == 6 then cd = cd + F(p, "shockCd") end
    if (id == 4 or id == 5 or id == 6) and F(p, "skillCdMul") > 0 then
        cd = cd * (1 + F(p, "skillCdMul"))
    end
    if (cs.comboEchoPenalty or 0) > 0 then cd = cd * 1.2 end
    return math.max(0.5, cd)
end

SpearShock = function(cs, usedMomentum, crackCount)
    local p = cs.player
    local radius = 140 * (1 + F(p, "shockRange"))
    local base = p.atk * 1.8 * (1 + F(p, "shockPct")) * (1 + p.skillPct)
    local targets = Core.ArcTargets(cs, p.x, p.y, 0, radius, math.pi * 2)
    local hits = 0
    for _, e in ipairs(targets) do
        local amount = base
        if (e.hp / math.max(1, e.maxHp)) < 0.35 and F(p, "executePct") > 0 then
            amount = amount * (1 + F(p, "executePct"))
        end
        Combat.HitEnemy(cs, e, amount, true, true, false, "skill")
        Fx.AddStagger(cs, e, 1 + math.floor(F(p, "shockStagger"))
            + (F(p, "shockStaggerStack") > 0 and 1 or 0))
        -- 铁枪固守收尾：震地额外挂 1 层挫裂（技能描述里写了，之前漏实现）
        if crackCount and crackCount > 0 then Fx.AddCrack(cs, e, crackCount) end
        if F(p, "heavyStagger") > 0 then Fx.AddStagger(cs, e, 1) end
        if F(p, "shockHunt") > 0 and math.random() < F(p, "shockHunt") then Fx.AddHunt(cs, e, 1) end
        if usedMomentum and (e.crack or 0) > 0 then Core.TryCombo(cs, e, "震荡") end
        local d = Dist(p.x, p.y, e.x, e.y)
        local kb = 40 * (1 + F(p, "shockKnock"))
        if d > 1 then
            e.x = e.x + (e.x - p.x) / d * kb
            e.y = e.y + (e.y - p.y) / d * kb
        end
        hits = hits + 1
    end
    Fx.AddRing(cs, p.x, p.y, radius + 10, { 255, 200, 130 }, 0.32, 7)
    Fx.AddSlash(cs, p.x, p.y, 0, radius, math.pi * 2, { 255, 215, 150 }, 8)
    Fx.AddTelegraph(cs, { kind = "circle", x = p.x, y = p.y, r = radius,
        color = { 255, 205, 145 }, life = 0.4 })
    Fx.AddParticles(cs, p.x, p.y, { 255, 205, 140 }, 12)
    cs.shake = math.max(cs.shake, 8)
    if F(p, "shockRefund") > 0 and hits >= 2 and math.random() < F(p, "shockRefund") then
        GainMomentum(p, 1)
    end
    if F(p, "momentumOnSkill") > 0 and hits > 0 then AddMomentum(p, 1) end
    return hits
end

SpearCastSkill = function(slot)
    local cs = S.combat
    if not cs or cs.showBuffs then return end
    local p = cs.player
    local id = cs.run.loadout[slot]
    local sk = id and Config.SkillByID(id)
    if not sk then return end

    local cd = SpearSkillCD(cs, id, sk.cd)
    local extraCharges = 0
    if id == 2 then extraCharges = math.floor(F(p, "dashCharges"))
    elseif id == 5 then extraCharges = math.floor(F(p, "backCharges")) end
    local free = (p.freeCharges and p.freeCharges[id]) or 0
    if (p.cooldowns[id] or 0) > 0 then
        if free > 0 then
            p.freeCharges[id] = free - 1
        elseif extraCharges > 0 and (p.charges[id] or 0) > 0 then
            p.charges[id] = p.charges[id] - 1
        else
            return
        end
    else
        p.cooldowns[id] = cd
    end

    -- 消耗 1 层枪势换取连携
    local freeNew = F(p, "momentumFreeNew") > 0 and (id == 4 or id == 5 or id == 6)
    local keepBack = (id == 5 and F(p, "momentumKeepBack") > 0)
    local usedMomentum = false
    if p.intent > 0 and not freeNew and not keepBack then
        p.intent = p.intent - 1
        usedMomentum = true
        AddText(cs, p.x, p.y - 72, "枪势 -1", S.col.orange, 14)
        if id ~= 1 and (F(p, "momentumCrack") > 0 or F(p, "momentumHunt") > 0) then
            cs.momentumDebuffTimer = 1.2
        end
    end

    if F(p, "castAs") > 0 then cs.spearCastAsTimer = 3 end
    SpawnAfterimage(cs, F(p, "phantomPct"), F(p, "illusionChance"), id)

    if id == 1 then
        cs.spearBuffTimer = 5 + F(p, "buffDur")
        cs.spearBuffHits = 3 + math.floor(F(p, "buffHits"))
        AddText(cs, p.x, p.y - 50, "三段枪式", S.col.orange, 17)
        Fx.AddRing(cs, p.x, p.y, 60, { 255, 200, 130 }, 0.3, 4)
        -- 三段枪式是增益：加一圈外环 + 上挑火花，和普攻明显区分
        Fx.AddRing(cs, p.x, p.y, 96, { 255, 225, 170 }, 0.42, 3)
        Fx.AddParticles(cs, p.x, p.y - 6, { 255, 220, 150 }, 14)
        Fx.AddTelegraph(cs, { kind = "circle", x = p.x, y = p.y, r = 60,
            color = { 255, 205, 140 }, life = 0.4 })
    elseif id == 2 then
        AimAt(cs, 360, math.rad(90))
        local dashSpeed = 1080 * (1 + F(p, "dashDist"))
        SpearStartDash(cs, 1.6 * (1 + F(p, "dashPct")), dashSpeed, 0.20,
            true, 0.10)   -- 位移类技能默认全程无敌，撞上去不该吃伤害
        cs.dash.usedMomentum = usedMomentum
        Fx.AddTelegraph(cs, { kind = "corridor", x = p.x, y = p.y, facing = cs.facing,
            len = dashSpeed * 0.20 + 40, width = 62, color = { 255, 205, 150 }, life = 0.36 })
        if F(p, "next3aPct") > 0 then cs.next3aTimer = 3 end
        if F(p, "momentumOnSkill") > 0 then GainMomentum(p, 1) end
    elseif id == 3 then
        cs.guardTimer = 2.5 + F(p, "guardDur")
        cs.guardUsedMomentum = usedMomentum
        cs.guardReflect = F(p, "guardReflect")
        AddText(cs, p.x, p.y - 50, "铁枪固守", S.col.orange, 17)
        Fx.AddRing(cs, p.x, p.y, 70, { 255, 205, 140 }, 0.3, 5)
        Fx.AddRing(cs, p.x, p.y, 108, { 255, 230, 180 }, 0.5, 3)
        Fx.AddParticles(cs, p.x, p.y, { 255, 225, 170 }, 16)
        Fx.AddTelegraph(cs, { kind = "circle", x = p.x, y = p.y, r = 90,
            color = { 255, 205, 140 }, life = 0.45 })
    elseif id == 4 then
        AimAt(cs, 640, math.rad(85))
        local maxDist = 620 * (1 + F(p, "throwRange"))
        cs.spearShots[#cs.spearShots + 1] = {
            x = p.x, y = p.y,
            dirx = math.cos(cs.facing), diry = math.sin(cs.facing),
            speed = 980, traveled = 0, maxDist = maxDist,
            pierce = (F(p, "throwInfinite") > 0) and 999
                or (3 + math.floor(F(p, "throwPierce"))), hit = {},
            dmg = p.atk * 1.7 * (1 + F(p, "throwPct")) * (1 + p.skillPct),
            usedMomentum = usedMomentum,
            stagger = 1 + math.floor(F(p, "throwStagger")),
            returning = false,
        }
        Fx.AddTelegraph(cs, { kind = "corridor", x = p.x, y = p.y, facing = cs.facing,
            len = maxDist, width = 46, color = { 255, 205, 150 }, life = 0.5 })
        -- 枪势轮回：枪势改成「命中才给、且不被概率门砍掉」（原来在释放时按 40% 概率给，
        -- 经常整场叠不到，和描述里的「命中也能获得枪势」对不上）
    elseif id == 5 then
        AimAt(cs, 360, math.rad(100))
        -- 回马枪：角色真的先向前冲出去（看得见的位移）→ 刺中后顿一下 → 再向后撤
        local castFacing = cs.facing
        local thrustRange = 170
        local thrustArc = math.rad(85)
        local thrustDist = 120
        local backDist = 140 * (1 + F(p, "backDist"))   -- 撤得比冲得远一点，落地在出手点后方
        local holdSec = 0.14

        local tipX = p.x + math.cos(castFacing) * thrustDist
        local tipY = p.y + math.sin(castFacing) * thrustDist
        Fx.AddTelegraph(cs, { kind = "corridor", x = p.x, y = p.y, facing = castFacing,
            len = thrustDist + 30, width = 58, color = { 255, 205, 150 }, life = 0.2 })
        Fx.AddTelegraph(cs, { kind = "sector", x = tipX, y = tipY, facing = castFacing,
            range = thrustRange, arc = thrustArc, color = { 255, 205, 150 }, life = 0.55 })

        if F(p, "backMs") > 0 then cs.spearMsTimer = 2 end

        cs.facing = castFacing
        -- 回马枪是"刺出去再退回来"，不靠穿过敌人造成伤害，所以位移段不给无敌
        cs.lunge = {
            dirx = math.cos(castFacing), diry = math.sin(castFacing),
            speed = thrustDist / 0.16, t = 0.16, color = { 255, 215, 160 },
            onEnd = function()
                cs.facing = castFacing
                local tx = p.x + math.cos(castFacing) * 20
                local ty = p.y + math.sin(castFacing) * 20
                local backMomentumGiven = false
                Combat.ArcHitAt(cs, tx, ty, castFacing, thrustRange, thrustArc,
                    1.75 * (1 + F(p, "backPct")), true, 0,
                    { src = "skill", slashColor = { 255, 205, 150 }, slashWidth = 9 })
                for _, e in ipairs(Core.ArcTargets(cs, tx, ty, castFacing, thrustRange, thrustArc)) do
                    Fx.AddStagger(cs, e, 1)
                    if usedMomentum and (e.crack or 0) > 0 then Core.TryCombo(cs, e, "震荡") end
                    if F(p, "backMomentum") > 0 and math.random() < F(p, "backMomentum") then
                        GainMomentum(p, 1)
                    end
                    if F(p, "momentumOnSkill") > 0 and not backMomentumGiven then
                        backMomentumGiven = true
                        AddMomentum(p, 1)
                    end
                    if F(p, "backStaggerChance") > 0 and math.random() < F(p, "backStaggerChance") then
                        for _, o in ipairs(cs.enemies) do
                            if o ~= e and Dist(e.x, e.y, o.x, o.y) < 110 then Fx.AddStagger(cs, o, 1) end
                        end
                    end
                end
                cs.shake = math.max(cs.shake, 7)
                Fx.AddRing(cs, p.x, p.y, 72, { 255, 215, 160 }, 0.18, 5)
                Fx.AddParticles(cs, p.x, p.y, { 255, 220, 170 }, 6)

                -- 顿一下（原地不动）之后再向后撤
                cs.pendingHits[#cs.pendingHits + 1] = { t = holdSec, fn = function()
                    local fromX, fromY = p.x, p.y
                    local ex = p.x - math.cos(castFacing) * backDist
                    local ey = p.y - math.sin(castFacing) * backDist
                    Fx.AddTelegraph(cs, { kind = "line", x = fromX, y = fromY, x2 = ex, y2 = ey,
                        color = { 255, 205, 150 }, life = 0.26 })
                    cs.facing = castFacing
                    cs.lunge = {
                        dirx = -math.cos(castFacing), diry = -math.sin(castFacing),
                        speed = backDist / 0.14, t = 0.14, color = { 235, 215, 185 },
                        onEnd = function()
                            Fx.AddParticles(cs, p.x, p.y, { 230, 210, 180 }, 5)
                        end,
                    }
                end }
            end,
        }
    elseif id == 6 then
        SpearShock(cs, usedMomentum)
        if F(p, "shockWaves") > 0 then
            cs.pendingHits[#cs.pendingHits + 1] = { t = 0.26, fn = function()
                SpearShock(cs, usedMomentum)
            end }
        end
        if F(p, "shockSpreadCrack") > 0 and usedMomentum then
            cs.pendingHits[#cs.pendingHits + 1] = { t = 0.30, fn = function()
                for _, e in ipairs(Core.ArcTargets(cs, p.x, p.y, 0, 180, math.pi * 2)) do
                    if (e.crack or 0) == 0 then Fx.AddCrack(cs, e, 1) end
                end
            end }
        end
    end
end

SkillCooldown = function(cs, id)
    local sk = Config.SkillByID(id)
    if not sk then return 0 end
    if IsSpear() then return SpearSkillCD(cs, id, sk.cd) end
    return SkillCD(cs, id, sk.cd)
end

CastSkillNow = function(slot)
    if IsSpear() then return Combat.SpearCastSkill(slot) end
    if IsRanger() then return Combat.RangerCastSkill(slot) end
    if IsMage() then return Combat.MageCastSkill(slot) end
    local cs = S.combat
    if not cs or cs.showBuffs then return end
    local p = cs.player
    local run = cs.run
    local id = run.loadout[slot]
    local sk = id and Config.SkillByID(id)
    if not sk then return end

    local cd = Skills.SkillCD(cs, id, sk.cd)
    local free = (p.freeCharges and p.freeCharges[id]) or 0
    if (p.cooldowns[id] or 0) > 0 then
        if free > 0 then
            p.freeCharges[id] = free - 1
        elseif (p.charges[id] or 0) > 0 then
            p.charges[id] = p.charges[id] - 1
        else
            return
        end
    else
        p.cooldowns[id] = cd
    end

    -- 路线B：锋痕转残刃，并结算这次技能吃几层残刃
    BeginBladeSkill(cs, p, id)

    -- 狂剑士：技能消耗当前生命 10%，但不会把自己扣到 25% 以下
    if F(p, "berserk") > 0 then
        local cost = p.hp * 0.10
        local floorHp = p.maxHp * 0.25
        if p.hp - cost < floorHp then cost = math.max(0, p.hp - floorHp) end
        if cost > 0 then
            p.hp = p.hp - cost
            AddText(cs, p.x, p.y - 52, string.format("-%d", math.floor(cost)), { 255, 120, 120, 255 }, 16)
            SwordFx.Spawn(cs, "hp_cost", p.x, p.y, { scale = 0.8, gap = 0.3 })
        end
    end

    -- 柔化/速斩：技能后下一次普攻的额外剑意
    if F(p, "skillIntent") > 0 then cs.nextBasicIntent = 1 end

    local damaging = (id == 1 or id == 2 or id == 4 or id == 6)
    if damaging then
        SpawnAfterimage(cs, F(p, "phantomPct"), F(p, "illusionChance"), id)
    end

    if id == 1 then
        -- 三段斩
        local tp = F(p, "triplePct")
        local fast = 1 - math.min(0.7, F(p, "tripleFast"))
        local wind = F(p, "tripleWind") > 0
        local extend = F(p, "tripleCrackExtend")
        local knock = F(p, "tripleKnock")
        local intentGain = F(p, "tripleIntentAll")
        cs.tripleSegments = 0

        local function segment(delay, range, deg, coef, crackCount, chance, isLast)
            cs.pendingHits[#cs.pendingHits + 1] = { t = delay * fast, fn = function()
                local n = Combat.ArcHit(cs, range, math.rad(deg), coef, true, crackCount, {
                    crackChance = chance,
                    crackExtend = isLast and extend or 0,
                    knock = isLast and knock or 0,
                    staggerChance = isLast and F(p, "staggerChance") or 0,
                    intentGain = intentGain,
                    src = "skill",
                })
                if n > 0 then cs.tripleSegments = (cs.tripleSegments or 0) + 1 end
                if isLast then
                    cs.shake = math.max(cs.shake, 4)
                    SwordFx.Spawn(cs, "knockback", p.x, p.y, { rot = cs.facing, scale = 0.9, gap = 0.2 })
                else
                    SwordFx.Spawn(cs, "sk_stab_stack", cs.player.x, cs.player.y, { scale = 0.8, gap = 0.2 })
                end
            end }
        end

        segment(0.05, 82, 120, 1.0 * (1 + tp + F(p, "triple1Pct")), math.floor(F(p, "triple1Crack")), nil, false)
        segment(0.20, 86, 120, 1.1 * (1 + tp), 0, nil, false)
        -- 第三段：先走近战判定（贴脸也不会漏），带剑气波强化时再额外放一道剑气
        -- 这样「断势重击」和「小幅震荡」同时带也能一起生效，不会互相顶掉
        segment(0.36, 92, 130, 1.3 * (1 + tp + F(p, "triple3Pct")), 0, F(p, "triple3CrackChance"), true)
        if wind then
            cs.pendingHits[#cs.pendingHits + 1] = { t = 0.36 * fast, fn = function()
                Skills.SwordWave(cs, 1.4 * (1 + tp), true)
                cs.shake = math.max(cs.shake, 4)
            end }
        end

        -- 段数结算 / 空放返还
        cs.pendingHits[#cs.pendingHits + 1] = { t = 0.42 * fast, fn = function()
            if (cs.tripleSegments or 0) >= 3 then
                if F(p, "tripleReset") > 0 then
                    p.cooldowns[1] = 0
                    AddText(cs, p.x, p.y - 70, "瞬斩重置", S.col.gold, 17)
                end
                local bonus = F(p, "tripleFullIntent")
                if bonus > 0 then AddIntent(p, bonus) end
            end
            if (cs.tripleSegments or 0) == 0 and F(p, "missRefund") > 0 then
                p.cooldowns[1] = math.max(0, (p.cooldowns[1] or 0) - cd * F(p, "missRefund"))
            end
        end }
    elseif id == 2 then
        -- 闪影突进：点按自动索敌，拖动则按瞄准方向突进
        -- 路线B：持有残刃时冲刺距离提升
        local bladeDist = IsBladeRoute(p) and (cs.bladeBonus or 0) * 0.06 or 0
        AimAt(cs, 360, math.rad(80))
        Skills.StartDash(cs, 1.7 * (1 + F(p, "dashPct")), 950 * (1 + F(p, "dashDist") + bladeDist), 0.18, "dash")
        p.invulnTimer = 0.22 + F(p, "dashInvuln")
    elseif id == 3 then
        -- 剑心护体
        cs.swordHeartTimer = 1.8 + F(p, "stanceDur")
        cs.stanceAlive = true
        AddText(cs, p.x, p.y - 48, "剑心", S.col.cyan)
    elseif id == 4 then
        -- 旋刃横斩
        local spinRange = 98 * (1 + F(p, "spinRange") + (cs.bladeSpinRange or 0))
        local hits = Combat.ArcHit(cs, spinRange, math.pi * 2, 1.5 * (1 + F(p, "spinPct")), true, 1, {
            crackChance = F(p, "spinCrackChance"),
            staggerChance = F(p, "staggerChance"),
            src = "skill",
        })
        if hits > 0 then
            SwordFx.Spawn(cs, "sk_spin_hit", p.x, p.y, { scale = 1.0, gap = 0.15 })
        end
        -- 剑舞流转：命中直接叠满挫裂，并缩短格挡冷却（路线B 不参与挫裂）
        if F(p, "danceFlow") > 0 then
            if not IsBladeRoute(p) then
                for _, e in ipairs(Core.ArcTargets(cs, p.x, p.y, cs.facing, spinRange, math.pi * 2)) do
                    e.crack = Core.CrackCap(cs)
                    e.crackTimer = 4.0
                end
            end
            if hits > 0 then
                p.cooldowns[5] = math.max(0, (p.cooldowns[5] or 0) - 1.5)
            end
        end
        -- 轮转灭阵：挫裂扩散
        local spread = F(p, "spinSpread")
        if spread > 0 then
            for _, e in ipairs(cs.enemies) do
                if (e.crack or 0) > 0 and Dist(p.x, p.y, e.x, e.y) < spinRange + e.radius
                    and math.random() < spread then
                    for _, o in ipairs(cs.enemies) do
                        if o ~= e and Dist(e.x, e.y, o.x, o.y) < 110 then Fx.AddCrack(cs, o, 1) end
                    end
                end
            end
        end
        if hits == 0 and F(p, "missRefund") > 0 then
            p.cooldowns[4] = math.max(0, (p.cooldowns[4] or 0) - cd * F(p, "missRefund"))
        end
        cs.shake = math.max(cs.shake, 6)
    elseif id == 5 then
        -- 卸势格挡：1 秒内免伤，可连续挡下多次攻击
        p.parryTimer = 1.0 + F(p, "parryDur")
        p.parryLeft = 99
        cs.parryFlash = 0.3
        AddText(cs, p.x, p.y - 48, "格挡姿态", S.col.cyan, 18)
        SwordFx.Spawn(cs, "control_immune", p.x, p.y, { scale = 0.85, gap = 0.3 })
        SwordFx.Spawn(cs, "guard_hold", p.x, p.y, { scale = 0.9, gap = 0.3 })
        Fx.AddRing(cs, p.x, p.y, 66, { 150, 235, 255 }, 0.26, 5)
    elseif id == 6 then
        -- 瞬影连斩：第一段短促、中间停一下、第二段更亮更重，两段区分得开
        -- 点按自动索敌；拖动/长按选方向时，后续段沿用同一方向
        AimAt(cs, 360, math.rad(80))
        local lockDir = nil
        if cs.aimLock or (cs.facingLock or 0) > 0 then
            lockDir = { math.cos(cs.facing), math.sin(cs.facing), cs.facing }
        end
        local stages = 2 + math.floor(F(p, "blinkStages"))
        local coef = 1.2 * (1 + F(p, "blinkPct"))
        local speed = 900 * (1 + F(p, "blinkDist"))
        Skills.StartDash(cs, coef, speed * 1.15, 0.10, "blink", lockDir)
        p.invulnTimer = 0.45
        for i = 2, stages do
            cs.pendingHits[#cs.pendingHits + 1] = { t = 0.30 + 0.22 * (i - 2), fn = function()
                Skills.StartDash(cs, coef * 1.1, speed, 0.16, "blink", lockDir)
                cs.dash.bright = true
                p.invulnTimer = 0.22
                Fx.AddRing(cs, p.x, p.y, 62, { 205, 180, 255 }, 0.2, 5)
                cs.shake = math.max(cs.shake, 4)
            end }
        end
        SwordFx.Spawn(cs, "sk_blink_after", p.x, p.y, { scale = 0.9, gap = 0.2 })
    end

    SwordFx.Spawn(cs, "cast_ready", p.x, p.y, { scale = 0.8, gap = 0.2 })
    -- 剑客技能特效（swordswoman 素材包）：按技能 id 在施法瞬间放一段序列帧
    local swFx = ({ [1] = "sw_stab", [2] = "sw_dash", [3] = "sw_guardaura",
        [4] = "sw_spin", [6] = "sw_shadow" })[id]
    if swFx then
        Fx.SpawnFx(cs, swFx, p.x, p.y, {
            rot = cs.facing,
            scale = swFx == "sw_guardaura" and 0.9 or 1.0,
            life = swFx == "sw_guardaura" and 1.2 or nil,
        })
    end
    -- 剑客素材包的技能细分特效
    if id == 1 then
        SwordFx.Spawn(cs, "sk_stab_spawn", p.x, p.y, { rot = cs.facing, scale = 0.9, gap = 0.1 })
    elseif id == 3 then
        SwordFx.SpawnAll(cs, "sk_guard_start", p.x, p.y, { scale = 0.9 })
    elseif id == 4 then
        SwordFx.Spawn(cs, "sk_spin_orbit", p.x, p.y, { scale = 1.0, gap = 0.2 })
        if (p.charges and (p.charges[4] or 0) > 0) then
            SwordFx.Spawn(cs, "sk_spin_orbit2", p.x, p.y, { scale = 1.1, gap = 0.2 })
        end
        local allReady = true
        for _, v in pairs(p.cooldowns) do if v > 0 then allReady = false end end
        if allReady then
            SwordFx.Spawn(cs, "skills_ready", p.x, p.y, { scale = 0.8, gap = 0.8 })
        end
    elseif id == 6 then
        SwordFx.Spawn(cs, "sk_blink_trail", p.x, p.y, { rot = cs.facing, scale = 0.9, gap = 0.1 })
        local tg = Enemy.NearestEnemy(cs, p.x, p.y, 420)
        if tg then
            SwordFx.Spawn(cs, "sk_blink_hit", tg.x, tg.y, { scale = 0.9, gap = 0.1 })
        end
    end
end

-- 导出
M.ReplayPhantomSkill = ReplayPhantomSkill
M.SwordBurst = SwordBurst
M.TraceBurst = TraceBurst
M.SwordWave = SwordWave
M.ApplyStoredDebuffs = ApplyStoredDebuffs
M.BasicAttack = BasicAttack
M.SpearBasicAttack = SpearBasicAttack
M.RangerBasicAttack = RangerBasicAttack
M.MageBasicAttack = MageBasicAttack
M.RangerSkillCD = RangerSkillCD
M.RangerCastSkill = RangerCastSkill
M.MageSkillCD = MageSkillCD
M.MageField = MageField
M.MageCastSkill = MageCastSkill
M.ReplayRangedPhantom = ReplayRangedPhantom
M.ChargeMax = ChargeMax
M.SkillCD = SkillCD
M.ReplaySpearPhantom = ReplaySpearPhantom
M.FollowsPlayer = FollowsPlayer
M.StartDash = StartDash
M.SpearStartDash = SpearStartDash
M.CastSkill = CastSkill
M.SpearSkillCD = SpearSkillCD
M.SpearShock = SpearShock
M.SpearCastSkill = SpearCastSkill
M.SkillCooldown = SkillCooldown

M.CastSkillNow = CastSkillNow

return M
