-- Combat/Core.lua — 由 Combat.lua 拆分而来（纯搬家，逻辑未改）
-- 依赖由 Combat.lua 的 AttachModules 注入。
local M = {}


local Combat, AddBlade, AddIntent, AddText, AngleDiff, BladeActive, CharArt, Config, Dist, Enemy, F, Farm, Fx, Guild, IntentMax, IsBladeRoute, IsMage, IsRanger, IsSpear, S, Save, Sfx, SwordFx, UI

---@param d table
function M.Attach(d)
    Combat = d.Combat
    AddBlade = d.AddBlade
    AddIntent = d.AddIntent
    AddText = d.AddText
    AngleDiff = d.AngleDiff
    BladeActive = d.BladeActive
    CharArt = d.CharArt
    Config = d.Config
    Dist = d.Dist
    Enemy = d.Enemy
    F = d.F
    Farm = d.Farm
    Fx = d.Fx
    Guild = d.Guild
    IntentMax = d.IntentMax
    IsBladeRoute = d.IsBladeRoute
    IsMage = d.IsMage
    IsRanger = d.IsRanger
    IsSpear = d.IsSpear
    S = d.S
    Save = d.Save
    Sfx = d.Sfx
    SwordFx = d.SwordFx
    UI = d.UI
end

local MissingHpBonus, DamageMul, DebuffCap, CrackCap, ExtendCrack, FreezeMul, ApplyBurn, ApplyFreeze, ElemMul, ApplyElementHit, HealPlayer, InBoltField, ForceCrack, SymbiosisRoll, TryCombo, Lifesteal, HitEnemy, TrueDamage, KillEnemy, FinishRaid, DamagePlayer, ReflectThorns, GuardBlockBullet, ArcTargets, ArcHitAt, ArcHit

MissingHpBonus = function(p)
    if F(p, "berserk") <= 0 then return 0 end
    local missing = 1 - p.hp / math.max(1, p.maxHp)
    return math.min(0.5, math.floor(missing * 10 + 1e-4) * 0.05)
end

DamageMul = function(cs, isSkill)
    local p = cs.player
    local mul = 1 + F(p, "allDmgPct") + MissingHpBonus(p)
    if isSkill and cs.parryDmgTimer and cs.parryDmgTimer > 0 then
        mul = mul + F(p, "parryDmgBuff")
    end
    -- 路线B：残刃强化本次技能（每层 +8%），断刃爆发再按消耗层数追加
    if isSkill and (cs.bladeBonus or 0) > 0 then
        mul = mul + cs.bladeBonus * 0.08
        local burst = math.floor(F(p, "bladeBurst"))
        if burst > 0 then mul = mul + (cs.bladeConsumed or 0) * burst end
    end
    if (p.weakenTimer or 0) > 0 then mul = mul * 0.8 end
    return mul
end

DebuffCap = function(p, kind)
    local cap = 3
    if kind == "crack" or kind == "hunt" then cap = 5 end
    -- 慢蚀锋骨：挫裂叠加上限 -1
    if kind == "crack" then cap = cap - math.floor(F(p, "crackCapDown")) end
    if F(p, "chainSymbiosis") > 0 then cap = math.floor(cap / 2) end
    if F(p, "insight") > 0 and kind ~= "crack" then cap = math.min(cap, 2) end
    if F(p, "debuffCap2") > 0 and kind ~= "crack" then cap = math.min(cap, 2) end
    if IsSpear() and kind == "stagger" then
        -- 枪客失衡基础 2 层；不动如山可以 +1
        cap = math.min(cap, 2) + math.floor(F(p, "staggerCapUp"))
    end
    return math.max(1, cap)
end

CrackCap = function(cs)
    local p = cs.player
    local cap = DebuffCap(p, "crack")
    if (cs.crackCapTimer or 0) > 0 then cap = cap + math.floor(F(p, "parryCrackCap")) end
    if cs.swordHeartTimer > 0 then cap = cap + math.floor(F(p, "stanceCrackCap")) end
    return cap
end

ExtendCrack = function(e, secs)
    if e.crack and e.crack > 0 then
        e.crackTimer = math.max(e.crackTimer or 0, 0) + secs
    end
end

FreezeMul = function(cs)
    local p = cs.player
    local mul = 1 + F(p, "freezeDur")
    if cs.mageSpec == "ice" then mul = mul + 0.5 end
    return mul
end

ApplyBurn = function(cs, e, dur, dps)
    local p = cs.player
    if F(p, "bakeMaster") > 0 then
        e.burnStacks = math.min(5, (e.burnStacks or 0) + 1)
    end
    e.burnTimer = math.max(e.burnTimer or 0, dur)
    e.burnDps = math.max(e.burnDps or 0, dps + (e.burnStacks or 0) * p.atk * 0.05)
end

ApplyFreeze = function(cs, e, dur)
    e.freezeTimer = math.max(e.freezeTimer or 0, dur * FreezeMul(cs))
end

ElemMul = function(cs, element)
    local p = cs.player
    local mul = 1 + F(p, "elemPct")
    if element == "fire" then
        mul = mul + F(p, "firePct")
    elseif element == "ice" then
        mul = mul + F(p, "icePct")
    elseif element == "bolt" then
        mul = mul + F(p, "boltPct")
    end
    if cs.mageSpec == "resonance" then
        mul = mul + 0.10
    elseif cs.mageSpec == element and element == "fire" then
        mul = mul + 0.25
    end
    if F(p, "iceArmor") > 0 and element == "ice" and p.shield > 0 then
        mul = mul + F(p, "iceArmor")
    end
    if (cs.resonanceTimer or 0) > 0 then
        mul = mul + (cs.resonanceStacks or 0) * 0.05
    end
    if cs.quizElement == element then
        mul = mul + (cs.quizStacks or 0) * 0.2
    end
    if (cs.overloadTimer or 0) > 0 then mul = mul + 0.4 end
    if (cs.chaosTimer or 0) > 0 then mul = mul + 0.3 end
    if element == "fire" and F(p, "bakeMaster") > 0 then mul = mul * 0.5 end
    return mul
end

ApplyElementHit = function(cs, e, element, skillId)
    local p = cs.player
    if element == "fire" then
        cs.lastElement = "fire"
        if (e.freezeTimer or 0) > 0 then
            local melt = 1.2 * ((F(p, "meltDouble") > 0) and 2 or 1)
            local comboMul = 1 + (F(p, "elemComboPct") > 0 and F(p, "elemComboPct") or 0)
            Combat.HitEnemy(cs, e, p.atk * melt * ElemMul(cs, "fire") * comboMul,
                false, true, false, "combo")
            AddText(cs, e.x, e.y - e.radius - 24, "融化", { 255, 170, 90 }, 18)
            e.freezeTimer = 0
        end
        local burnDur = 3 + F(p, "burnDur")
        if skillId == 6 then burnDur = burnDur + F(p, "m6Burn") end
        ApplyBurn(cs, e, burnDur, p.atk * 0.2)
        if F(p, "burnShield") > 0 then
            p.shield = math.min(p.maxShield * 1.5, p.shield + p.atk * F(p, "burnShield"))
        end
        if F(p, "emberOnFire") > 0 then
            -- 余烬最多同时存在 6 片：火系多段命中时不再无限叠
            local emberCount = 0
            for _, f in ipairs(cs.mageFields) do
                if f.ember then emberCount = emberCount + 1 end
            end
            if emberCount >= 6 then
                for i = 1, #cs.mageFields do
                    if cs.mageFields[i].ember then
                        table.remove(cs.mageFields, i)
                        break
                    end
                end
            end
            cs.mageFields[#cs.mageFields + 1] = {
                x = e.x, y = e.y, r = 60 * (1 + F(p, "emberRadius")),
                t = 0, life = 2, tick = 0, dmg = 0.12, slow = 0,
                element = "fire", ember = true,
            }
        end
        if F(p, "burnSpread") > 0 then
            local r = 24 + F(p, "burnSpread") * 32
            for _, o in ipairs(cs.enemies) do
                if o ~= e and Dist(e.x, e.y, o.x, o.y) < r then
                    ApplyBurn(cs, o, 2, p.atk * 0.1)
                end
            end
        end
    elseif element == "ice" then
        if (e.burnTimer or 0) > 0 then
            ApplyFreeze(cs, e, 3)
            -- 蒸发：冰系反应要有实际伤害，并且吃冰系加成/元素协调
            local vaporMul = 1 + (F(p, "elemComboPct") > 0 and F(p, "elemComboPct") or 0)
            Combat.HitEnemy(cs, e, p.atk * 1.0 * ElemMul(cs, "ice") * vaporMul,
                false, true, false, "combo")
            AddText(cs, e.x, e.y - e.radius - 24, "蒸发", { 150, 220, 255 }, 18)
            for _, o in ipairs(cs.enemies) do
                if o ~= e and Dist(e.x, e.y, o.x, o.y) < 100 then
                    ApplyBurn(cs, o, 2, p.atk * 0.1)
                end
            end
        else
            if F(p, "absoluteZero") > 0 and (e.freezeTimer or 0) > 0 then
                Combat.HitEnemy(cs, e, p.atk, false, true, true, "combo")
            end
            ApplyFreeze(cs, e, 1.5)
            Enemy.SlowEnemy(e, 1.5, 0.5 + F(p, "slowBonus"))
        end
        if F(p, "blizzardIce") > 0 then
            e.iceVuln = 1 + F(p, "blizzardIce")
        end
    elseif element == "bolt" then
        local states = 0
        if (e.burnTimer or 0) > 0 then states = states + 1 end
        if (e.freezeTimer or 0) > 0 then states = states + 1 end
        if states > 0 then
            local bonus = 0.35 * states
            bonus = bonus + F(p, "elemComboPct")            -- 元素协调对过载也生效
            Combat.HitEnemy(cs, e, p.atk * bonus * ElemMul(cs, "bolt"), true, true, false, "combo")
            AddText(cs, e.x, e.y - e.radius - 24, "过载", { 255, 230, 120 }, 18)
        end
    end
end

HealPlayer = function(p, amount)
    if (p.necrosisTimer or 0) > 0 then amount = amount * 0.5 end
    p.hp = math.min(p.maxHp, p.hp + amount)
    if amount > 0 then
        SwordFx.Spawn(S.combat, "heal", p.x, p.y - 18, { scale = 0.7, gap = 0.25 })
    end
    return amount
end

InBoltField = function(cs)
    for _, f in ipairs(cs.mageFields or {}) do
        if f.element == "bolt" and Dist(cs.player.x, cs.player.y, f.x, f.y) < f.r then
            return true
        end
    end
    return false
end

ForceCrack = function(cs, e, n)
    local p = cs.player
    if IsBladeRoute(p) then return end   -- 路线B 不参与挫裂体系
    e.crack = math.min(DebuffCap(p, "crack"), (e.crack or 0) + n)
    e.crackTimer = 4.0
end

SymbiosisRoll = function(cs, e)
    local p = cs.player
    local chance = F(p, "debuffChance")
    if chance <= 0 then return end
    if math.random() >= chance then return end
    local kinds = { "crack", "stagger", "hunt" }
    local a = math.random(1, 3)
    local b = a % 3 + 1
    for _, k in ipairs({ kinds[a], kinds[b] }) do
        if k == "crack" then
            ForceCrack(cs, e, 1)
        elseif k == "stagger" then
            Fx.AddStagger(cs, e, 1)
        else
            Fx.AddHunt(cs, e, 1)
        end
    end
end

TryCombo = function(cs, e, pairKind)
    local p = cs.player
    if F(p, "comboMaster") <= 0 and pairKind == nil then return false end
    local crack = e.crack or 0
    local stag = e.stagger or 0
    local hunt = e.hunt or 0
    local mis = F(p, "misalign") > 0
    local kind = pairKind

    if not kind then
        if F(p, "comboAll") > 0 then
            if stag > 0 and crack > 0 then
                kind = "震荡"
            elseif stag > 0 and hunt > 0 then
                kind = "追猎"
            elseif crack > 0 and hunt > 0 then
                kind = "震荡"
            end
        elseif crack > 0 and stag > 0 then
            kind = mis and "追猎" or "粉碎"
        elseif crack > 0 and hunt > 0 then
            kind = mis and "粉碎" or "震荡"
        elseif stag > 0 and hunt > 0 then
            kind = mis and "震荡" or "追猎"
        end
    end
    if not kind then return false end
    -- 触发连携时只消耗「这次真正用到的两种负面」。
    -- 原来无论哪一组都把三种负面全清空，导致两种负面很难稳定共存，
    -- 错位连携就变成几乎打不出来的摆设。
    local used
    if kind == "粉碎" then
        used = mis and { "crack", "hunt" } or { "crack", "stagger" }
    elseif kind == "震荡" then
        if mis then
            used = { "stagger", "hunt" }
        elseif F(p, "comboAll") > 0 and crack > 0 and stag > 0 then
            used = { "crack", "stagger" }
        else
            used = { "crack", "hunt" }
        end
    else
        used = mis and { "crack", "stagger" } or { "stagger", "hunt" }
    end
    for _, key in ipairs(used) do
        if key == "crack" and crack <= 0 then return false end
        if key == "stagger" and stag <= 0 then return false end
        if key == "hunt" and hunt <= 0 then return false end
    end
    cs.comboCount = (cs.comboCount or 0) + 1

    local mult = 1.0 + F(p, "comboDmg")
    if mis and pairKind == nil then mult = mult * 0.6 end
    if cs.comboWeakTimer and cs.comboWeakTimer > 0 then mult = mult * 0.65 end

    local dmg = p.atk * mult
    local col = { 255, 214, 120 }
    if kind == "粉碎" then
        dmg = dmg * 1.2
        AddText(cs, e.x, e.y - e.radius - 26, "粉碎", col, 20)
        Fx.AddRing(cs, e.x, e.y, e.radius + 42, { 255, 205, 120 }, 0.3, 7)
        Fx.AddParticles(cs, e.x, e.y, { 255, 210, 130 }, 10)
        local burst = F(p, "comboBurst")
        if burst > 0 then
            for i = #cs.enemies, 1, -1 do
                local other = cs.enemies[i]
                if other and other ~= e and Dist(e.x, e.y, other.x, other.y) < 100 then
                    Combat.HitEnemy(cs, other, p.atk * burst, false, true, false, "combo")
                end
            end
        end
    elseif kind == "震荡" then
        dmg = dmg * 0.9
        col = { 150, 220, 255 }
        AddText(cs, e.x, e.y - e.radius - 26, "震荡", col, 20)
        local spreadR = 90 + F(p, "spreadAdd") * 32
        Fx.AddRing(cs, e.x, e.y, spreadR, { 150, 220, 255 }, 0.3, 6)
        for i = #cs.enemies, 1, -1 do
            local other = cs.enemies[i]
            if other and other ~= e and Dist(e.x, e.y, other.x, other.y) < spreadR then
                Combat.HitEnemy(cs, other, p.atk * 0.6, false, true, false, "combo")
                if F(p, "spreadMul") <= 0 then Fx.AddCrack(cs, other, 1) end
                if F(p, "comboHuntChance") > 0 and math.random() < F(p, "comboHuntChance") then
                    Fx.AddHunt(cs, other, 1)
                end
            end
        end
    else
        dmg = dmg * 0.8
        col = { 190, 255, 200 }
        AddText(cs, e.x, e.y - e.radius - 26, "追猎", col, 20)
        Fx.AddRing(cs, p.x, p.y, 55, { 190, 255, 200 }, 0.26, 5)
        Fx.AddParticles(cs, p.x, p.y, { 190, 255, 200 }, 6)
        for id, v in pairs(p.cooldowns) do
            if v > 0 then p.cooldowns[id] = math.max(0, v - 1.0) end
        end
    end

    if kind == "粉碎" then
        SwordFx.SpawnAll(cs, "combo_crush", e.x, e.y, { scale = 0.9 })
    elseif kind == "震荡" then
        SwordFx.Spawn(cs, "combo_shock_source", p.x, p.y, { scale = 0.8 })
        SwordFx.SpawnAll(cs, "combo_shock", e.x, e.y, { scale = 0.9 })
        SwordFx.Spawn(cs, "combo_shock_wave", e.x, e.y, { scale = 0.9 })
        if F(p, "spreadMul") > 0 then
            SwordFx.Spawn(cs, "combo_shock_slow", e.x, e.y, { scale = 0.9 })
        end
    else
        SwordFx.Spawn(cs, "combo_hunt", e.x, e.y, { scale = 0.85 })
        SwordFx.Spawn(cs, "combo_hunt_hold", e.x, e.y, { scale = 0.85, gap = 0.3 })
        SwordFx.Spawn(cs, "combo_hunt_pair", e.x, e.y, { gap = 0.2 })
    end
    if pairKind == nil and F(p, "misalign") > 0 then
        SwordFx.Spawn(cs, "combo_misalign", e.x, e.y, { scale = 0.85 })
    end

    Combat.HitEnemy(cs, e, dmg, false, true, false, "combo")

    -- 消耗触发的负面：只减这次用到的两种
    for _, key in ipairs(used) do
        if key == "crack" then
            e.crack = math.max(0, (e.crack or 0) - 1)
        elseif key == "stagger" then
            e.stagger = 0
            e.staggerTimer = 0
        elseif key == "hunt" then
            e.hunt = 0
            e.huntTimer = 0
        end
    end

    -- Debuff 回响：向周围扩散负面，并让接下来 5 秒技能冷却变长
    if F(p, "comboEcho") > 0 then
        for _, other in ipairs(cs.enemies) do
            if other ~= e and Dist(e.x, e.y, other.x, other.y) < 120 then
                if math.random() < 0.5 then Fx.AddStagger(cs, other, 1) else Fx.AddHunt(cs, other, 1) end
            end
        end
        cs.comboEchoPenalty = 5.0
    end
    return true
end

Lifesteal = function(cs, dmg, isSkill)
    local p = cs.player
    local ls = p.lifesteal
    if isSkill then
        ls = ls + F(p, "skillLifesteal")
    else
        ls = ls + F(p, "basicLifesteal")
    end
    if cs.swordHeartTimer > 0 then ls = ls + 0.06 + F(p, "stanceLifesteal") end
    if cs.parryLifestealTimer and cs.parryLifestealTimer > 0 then ls = ls + F(p, "parryLifesteal") end
    if p.hp < p.maxHp * 0.4 then ls = ls + F(p, "lowLifesteal") end
    if ls > 0 then
        local heal = math.min(dmg * ls, dmg)
        if heal > 0 then
            HealPlayer(p, heal)
            if heal >= 1 and (cs.healTextTimer or 0) <= 0 then
                AddText(cs, p.x, p.y - 74, "+" .. math.floor(heal), S.col.green, 15)
                cs.healTextTimer = 0.45
            end
        end
    end
end

HitEnemy = function(cs, e, amount, isSkill, physical, noCrit, src, forceCrit)
    local p = cs.player
    local dmg = amount * DamageMul(cs, isSkill)
    if physical and e.crack > 0 then
        dmg = dmg * (1 + e.crack * 0.12)
    end
    -- 破甲：普攻命中后目标受到的物理伤害提高（可被后续普攻/技能吃到）
    if physical and (e.penVulnTimer or 0) > 0 then
        dmg = dmg * (1 + F(p, "penVuln"))
    end
    if physical and not isSkill and (e.hunt or 0) > 0 then
        dmg = dmg * (1 + e.hunt * 0.14) -- 猎痕只加成普攻
    end
    -- 路线B·断锋换势：爆发窗口内每次命中额外附加攻击×0.32
    if (cs.bladeBreakTimer or 0) > 0 and src ~= "combo" and src ~= "thorn" and src ~= "bleed" then
        dmg = dmg + p.atk * 0.32
    end
    -- 断刃爆发：残刃满层时技能命中带小范围击退
    if isSkill and cs.bladeKnock then
        local kdx, kdy = e.x - p.x, e.y - p.y
        local kd = math.max(1, math.sqrt(kdx * kdx + kdy * kdy))
        e.x = e.x + kdx / kd * 12
        e.y = e.y + kdy / kd * 12
    end
    local crit = false
    if forceCrit then
        dmg = dmg * p.critDmg
        crit = true
    elseif not noCrit and p.crit > 0 and math.random() < p.crit then
        dmg = dmg * p.critDmg
        crit = true
    end

    e.hp = e.hp - dmg
    -- 法师普攻命中：只给法师配这个音，别把剑客的攻击也变成法杖声
    if not isSkill and (src == "basic" or src == nil) and IsMage() then Sfx.Play("basic_hit") end
    if not isSkill and (src == "basic" or src == nil) then
        SwordFx.Spawn(cs, "basic_hit", e.x, e.y, { scale = 0.65, gap = 0.1 })
        if F(p, "oni") > 0 and p.intent >= IntentMax(p) then
            SwordFx.Spawn(cs, "extra_hit", e.x, e.y, { scale = 0.8, gap = 0.15 })
        end
    end
    -- 命中反馈：只保留朝命中方向的震屏（顿帧已按需求移除，不再冻结时间）
    if src ~= "combo" and src ~= "bleed" then
        local dx, dy = e.x - p.x, e.y - p.y
        local d = math.max(1, math.sqrt(dx * dx + dy * dy))
        cs.shakeDirX = dx / d * 3.2
        cs.shakeDirY = dy / d * 3.2
    end
    -- 猛攻蓄力·重劈：固守结束后存着的那一下，命中第一个目标时一起结算
    if cs.pendingSlam and cs.pendingSlam.pct and cs.pendingSlam.pct > 0
        and src ~= "combo" and src ~= "thorn" then
        local slam = cs.pendingSlam
        cs.pendingSlam = nil
        local extra = p.atk * slam.pct * (1 + p.skillPct)
        e.hp = e.hp - extra
        Fx.DmgText(cs, e.x + 10, e.y - e.radius - 40,
            string.format("%d", math.floor(extra)), { 255, 190, 110, 255 }, 30, false)
        AddText(cs, e.x, e.y - e.radius - 62, "重劈", { 255, 210, 130 }, 14)
        Fx.AddRing(cs, e.x, e.y, e.radius + 60, { 255, 220, 150 }, 0.3, 7)
        if slam.combo and (e.crack or 0) > 0 then TryCombo(cs, e, "震荡") end
        cs.shake = math.max(cs.shake, 8)
    end
    if cs.guildRaid and e.kind == "boss" then
        cs.raidDamage = (cs.raidDamage or 0) + dmg
        if (e.maxHp or 0) > (cs.raidBossMax or 0) then cs.raidBossMax = e.maxHp end
    end
    e.hitFlash = 0.12
    Fx.AddParticles(cs, e.x, e.y, { 255, 236, 190 }, 3)
    -- 伤害来源标注：持续伤害 / 连锁反应 / 反伤这类需要能一眼看出「这是哪来的伤害」
    local tag, tagColor, tagSize = nil, nil, nil
    if src == "bleed" then
        tag, tagColor, tagSize = "流血", { 240, 130, 120, 255 }, 17
    elseif src == "burn" then
        tag, tagColor, tagSize = "灼烧", { 255, 160, 90, 255 }, 17
    elseif src == "combo" then
        tag, tagColor, tagSize = "连锁", { 150, 205, 255, 255 }, 21
    elseif src == "thorn" then
        tag, tagColor, tagSize = "反伤", { 200, 225, 140, 255 }, 17
    elseif src == "pus" or src == "acid" then
        tag, tagColor, tagSize = "腐蚀", { 175, 235, 120, 255 }, 17
    end
    local dmgText = tag
        and string.format("%s %d", tag, math.floor(dmg))
        or string.format("%d", math.floor(dmg))
    Fx.DmgText(cs, e.x, e.y - e.radius - 16, dmgText,
        tagColor or (crit and S.col.gold or S.col.text),
        tagSize or (crit and 34 or 28), crit)
    Lifesteal(cs, dmg, isSkill)
    if crit and p.critHeal > 0 then
        p.hp = math.min(p.maxHp, p.hp + p.critHeal)
    end

    -- 破甲：普攻给目标挂 4 秒易伤
    if physical and not isSkill and F(p, "penVuln") > 0 and e.hp > 0 then
        if (e.penVulnTimer or 0) <= 0 then
            AddText(cs, e.x, e.y - (e.radius or 14) - 50, "破甲", { 255, 196, 120 }, 14)
        end
        e.penVulnTimer = 4.0
    end

    -- 流血（噬魂侵蚀 / 持续蚀伤）
    local bleed = F(p, "bleedDps")
    if physical and bleed > 0 and e.hp > 0 then
        e.bleedDps = p.atk * bleed
        e.bleedTimer = 3.0
        e.bleedTick = e.bleedTick or 0.5
        SwordFx.Spawn(cs, "bleed", e.x, e.y, { scale = 0.7, gap = 0.4 })
    end

    -- 物理负面补挂（武链共生）
    if physical and src ~= "combo" and src ~= "bleed" then
        SymbiosisRoll(cs, e)
    end
    -- 万象枪势：消耗枪势后的技能命中挂异种负面
    if physical and src == "skill" and (cs.momentumDebuffTimer or 0) > 0 then
        if F(p, "momentumCrack") > 0 and math.random() < F(p, "momentumCrack") then
            Fx.AddCrack(cs, e, 1)
        end
        if F(p, "momentumHunt") > 0 and math.random() < F(p, "momentumHunt") then
            Fx.AddHunt(cs, e, 1)
        end
    end

    if (src == nil or src == "combo") then
        cs.lastHitSrc = isSkill and "skill" or "basic"
    else
        cs.lastHitSrc = src
    end

    if e.hp <= 0 then
        Combat.KillEnemy(cs, e)
    elseif physical and src ~= "bleed" and src ~= "thorn" and src ~= "combo" then
        TryCombo(cs, e)
    end
end

TrueDamage = function(cs, e, amount, label)
    if not e or (e.hp or 0) <= 0 then return end
    local dmg = math.max(1, amount or 0)
    e.hp = e.hp - dmg
    e.hitFlash = 0.12
    Fx.DmgText(cs, e.x + 12, e.y - (e.radius or 14) - 38,
        string.format("%d", math.floor(dmg)), { 255, 130, 130, 255 }, 26, false)
    if label then
        AddText(cs, e.x + 12, e.y - (e.radius or 14) - 58, label, { 255, 150, 150 }, 12)
    end
    if e.hp <= 0 then Combat.KillEnemy(cs, e) end
end

KillEnemy = function(cs, e)
    local idx = nil
    for i, other in ipairs(cs.enemies) do
        if other == e then idx = i break end
    end
    if not idx then return end
    table.remove(cs.enemies, idx)

    -- 瘟衰巨像死亡后清掉衰竭疫域 / 腐液留下的地面，避免 Boss 倒下后还在持续伤害
    if e.id == "colossus" then
        for i = #cs.hazardFields, 1, -1 do
            if cs.hazardFields[i].kind == "decay" then
                table.remove(cs.hazardFields, i)
            end
        end
    end

    -- 农场种子掉落：精英 8% 基础种子，Boss 5% 稀有种子（测试模式不掉落）
    if (e.kind == "elite" or e.kind == "boss") and not cs.testMode then
        local cropId = Farm.CombatDrop(S.data, e.kind)
        if cropId then
            local crop = Farm.CropByID(cropId)
            UI.SetToast("获得种子：" .. (crop and crop.name or "?") .. " ×1", 1.8)
            Save.Write(S.data)
        end
    end

    local p = cs.player

    -- 血痕寻隙：击杀带挫裂的敌人 → 按层数 50% 溅射给周围（最多 3 层）
    if F(p, "crackSplash") > 0 and (e.crack or 0) > 0 then
        local splash = math.min(3, math.floor((e.crack or 0) * 0.5))
        if splash > 0 then
            local hit = 0
            for _, o in ipairs(cs.enemies) do
                if Dist(e.x, e.y, o.x, o.y) < 150 then
                    Fx.AddCrack(cs, o, splash)
                    o.crackTimer = math.max(0.5, (o.crackTimer or 0) - 1.5)
                    hit = hit + 1
                end
            end
            if hit > 0 then
                AddText(cs, e.x, e.y - (e.radius or 14) - 40, "血痕溅射 " .. splash, { 255, 150, 120 }, 15)
                Fx.AddRing(cs, e.x, e.y, 150, { 255, 140, 110 }, 0.3, 4)
            end
        end
    end

    -- 收割增益 / 瞬杀剑意 / 千影碎击
    local killCdr = F(p, "killCdr")
    if killCdr > 0 then
        for id, v in pairs(p.cooldowns) do
            if v > 0 then p.cooldowns[id] = math.max(0, v - killCdr) end
        end
        AddText(cs, e.x, e.y - e.radius - 54, "收割", S.col.gold, 16)
        SwordFx.Spawn(cs, "kill_reset", p.x, p.y, { scale = 0.8, gap = 0.2 })
    end
    local killIntent = F(p, "killIntent")
    if killIntent > 0 then AddIntent(p, killIntent) end
    -- 疾退腾挪：强化普攻（精准速射）期间的击杀，立刻刷新疾退腾挪冷却
    if IsRanger() and (cs.rapidTimer or 0) > 0 then
        p.cooldowns[2] = 0
        AddText(cs, e.x, e.y - e.radius - 72, "疾退 · 刷新", S.col.green, 14)
    end
    if F(p, "killAtkPct") > 0 then
        cs.killAtkStacks = math.min(30, (cs.killAtkStacks or 0) + 1)
        AddText(cs, e.x, e.y - e.radius - 54, "攻击 +" .. math.floor(F(p, "killAtkPct") * 100) .. "%",
            S.col.gold, 14)
    end

    if cs.lastHitSrc == "dash" and F(p, "dashKillReset") > 0 then
        p.cooldowns[2] = 0
        AddText(cs, e.x, e.y - e.radius - 72, "瞬杀·重置", S.col.gold, 16)
        if F(p, "dashKillBurst") > 0 then Combat.SwordBurst(cs) end
    end
    if cs.lastHitSrc == "blink" and F(p, "blinkKillReset") > 0 then
        p.cooldowns[6] = 0
        AddText(cs, e.x, e.y - e.radius - 72, "千影·重置", S.col.gold, 16)
    end

    -- 代偿流转：抽取目标身上全部负面
    if F(p, "compensate") > 0 then
        local stored = cs.storedDebuffs or 0
        stored = stored + math.min(9, (e.crack or 0) + (e.stagger or 0) + (e.hunt or 0))
        cs.storedDebuffs = math.min(9, stored)
        cs.storedHits = 5
        AddText(cs, e.x, e.y - e.radius - 90, "代偿 " .. cs.storedDebuffs, S.col.purple, 16)
        SwordFx.Spawn(cs, "compensate_store", e.x, e.y, { scale = 0.85, gap = 0.2 })
        SwordFx.Spawn(cs, "compensate_extract", e.x, e.y, { scale = 0.85, gap = 0.2 })
    end

    -- 凤凰余烬：火系击杀自动放一次火球
    if F(p, "phoenix") > 0 and cs.lastElement == "fire" and (cs.phoenixCd or 0) <= 0 then
        cs.phoenixCd = 1.0
        local tgt = Enemy.NearestEnemy(cs, e.x, e.y, 600)
        local ang = tgt and math.atan(tgt.y - e.y, tgt.x - e.x) or cs.facing
        Fx.SpawnProj(cs, {
            x = e.x, y = e.y,
            vx = math.cos(ang) * 700, vy = math.sin(ang) * 700,
            r = 12, life = 1.2,
            dmg = p.atk * 2.0 * (1 + p.skillPct), isSkill = true,
            kind = "fire", element = "fire", color = { 255, 150, 90 },
        })
        AddText(cs, e.x, e.y - e.radius - 60, "凤凰余烬", S.col.orange, 14)
    end

    Fx.AddParticles(cs, e.x, e.y, e.color, e.kind == "boss" and 30 or 10)
    if e.kind == "minion" then
        local drop = Config.SilverDrop.minion
        local n = math.random(drop[1], drop[2])
        n = math.max(1, math.floor(n * Guild.SilverMul(S.data) + 0.5))
        cs.run.silver = cs.run.silver + n
        AddText(cs, e.x, e.y - e.radius - 34, "+" .. n, S.col.gold)
    elseif e.kind == "elite" then
        local drop = Config.SilverDrop.elite
        local n = math.random(drop[1], drop[2])
        n = math.max(1, math.floor(n * Guild.SilverMul(S.data) + 0.5))
        cs.run.silver = cs.run.silver + n
        AddText(cs, e.x, e.y - e.radius - 34, "+" .. n, S.col.gold)
        cs.shake = math.max(cs.shake, 6)
    else
        cs.bossKilled = true
        cs.shake = 18
        S.toast.text = "Boss 已击败"
        S.toast.t = 2.0
        if cs.guildRaid then
            Combat.FinishRaid(cs, true)
            return
        end
    end
end

FinishRaid = function(cs, killed)
    if not cs or cs.raidFinished then return end
    cs.raidFinished = true
    local percent = 0
    local maxHp = cs.raidBossMax or 0
    if maxHp > 0 then
        percent = math.floor((cs.raidDamage or 0) / maxHp * 100 + 0.5)
    end
    if killed and percent < 100 then percent = 100 end
    if percent > 120 then percent = 120 end
    local grade, coins, msg = Guild.CompleteRaid(S.data, percent, S.dev == true, cs.raidDamage)
    local tierName = Guild.RaidTierInfo(cs.run and cs.run.raidTier or 1).name
    Save.Write(S.data)
    S.input.x = 0
    S.input.y = 0
    if cs.joystick then
        cs.joystick.active = false
        cs.joystick.kx, cs.joystick.ky = cs.joystick.baseX, cs.joystick.baseY
    end
    S.run = nil
    S.combat = nil
    S.reward = false
    S.screen = "menu"
    S.guild = true
    S.guildTab = 4
    S.toast.text = "团本结算（" .. tierName .. "）· " .. tostring(grade) .. " 级：" .. tostring(msg)
    S.toast.t = 4.5
    print("[Raid] finish " .. tostring(grade) .. " tier=" .. tierName .. " percent=" .. percent
        .. " damage=" .. tostring(cs.raidDamage) .. " coins=" .. tostring(coins))
end

DamagePlayer = function(cs, amount)
    local p = cs.player

    -- 突进：剑客无敌帧，枪客突进是减伤
    if p.invulnTimer > 0 then
        return
    end
    if cs.dash and cs.dash.iframe then
        return
    end

    -- 卸势格挡：窗口内完全免伤（反复被砸也全挡），成功格挡给足反馈 + 剑气反打 + 技能冷却返还
    if p.parryTimer > 0 then
        p.parryLeft = math.max(0, (p.parryLeft or 0) - 1)
        cs.parryFlash = 0.32
        cs.parryCombo = (cs.parryCombo or 0) + 1
        cs.shake = math.max(cs.shake, 7)

        AddIntent(p, 1 + math.floor(F(p, "parryIntent")))
        AddText(cs, p.x, p.y - 46, "格挡!", { 150, 235, 255 }, 22)
        Fx.AddRing(cs, p.x, p.y, 76, { 150, 235, 255 }, 0.34, 7)
        Fx.AddRing(cs, p.x, p.y, 52, { 235, 250, 255 }, 0.2, 4)
        Fx.AddParticles(cs, p.x, p.y, S.col.cyan, 16)
        SwordFx.SpawnAll(cs, "guard_contact", p.x, p.y, { rot = cs.facing, scale = 0.9 })
        SwordFx.Spawn(cs, "guard_aoe", p.x, p.y, { scale = 0.9, gap = 0.4 })
        SwordFx.Spawn(cs, "deflect", p.x, p.y, { rot = cs.facing, scale = 0.9, gap = 0.2 })

        -- 弹反剑气：正面 170 范围横扫，附带伤害
        local riposte = 0.9 * (1 + F(p, "parryRiposte"))
        Combat.ArcHitAt(cs, p.x, p.y, cs.facing, 170, math.rad(110), riposte, true, 0,
            { src = "skill", slashColor = { 190, 245, 255 }, slashWidth = 7 })

        -- 降低其他技能冷却
        local refund = 0.8 + F(p, "parryCdr")
        for oid, v in pairs(p.cooldowns) do
            if oid ~= 5 and v > 0 then p.cooldowns[oid] = math.max(0, v - refund) end
        end
        SwordFx.Spawn(cs, "mana_return", p.x, p.y - 20, { scale = 0.7, gap = 0.2 })
        SwordFx.Spawn(cs, "freed", p.x, p.y, { scale = 0.8, gap = 0.3 })
        if (cs.parryCombo or 0) >= 2 then
            SwordFx.Spawn(cs, "guard_second", p.x, p.y, { scale = 0.9, gap = 0.2 })
        end

        local heal = F(p, "parryHeal")
        if heal > 0 then
            local amount = p.maxHp * heal
            p.hp = math.min(p.maxHp, p.hp + amount)
            AddText(cs, p.x, p.y - 82, "+" .. math.floor(amount), S.col.green, 15)
        end
        if F(p, "parrySpinCd") > 0 then
            p.cooldowns[4] = math.max(0, (p.cooldowns[4] or 0) - F(p, "parrySpinCd"))
        end
        if F(p, "parryBlinkCharge") > 0 then
            p.freeCharges = p.freeCharges or {}
            p.freeCharges[6] = (p.freeCharges[6] or 0) + 1
            SwordFx.Spawn(cs, "free_charge", p.x, p.y, { scale = 0.8, gap = 0.3 })
        end
        if F(p, "parryLifesteal") > 0 then cs.parryLifestealTimer = 3.0 end
        if F(p, "parryDmgBuff") > 0 then cs.parryDmgTimer = 4.0 end
        if F(p, "parryCrackCap") > 0 then cs.crackCapTimer = 4.0 end
        if F(p, "parryCrackAoE") > 0 then
            for _, e in ipairs(cs.enemies) do
                if Dist(p.x, p.y, e.x, e.y) < 140 then Fx.AddCrack(cs, e, 1) end
            end
        end
        -- 路线B：格挡成功对范围内敌人施加剑痕，并给自己 1 层残刃
        if IsBladeRoute(p) then
            for _, e in ipairs(cs.enemies) do
                if Dist(p.x, p.y, e.x, e.y) < 160 then Fx.AddTrace(cs, e, 1) end
            end
            AddBlade(cs, p, 1)
        end
        if F(p, "danceFlow") > 0 then
            p.cooldowns[4] = 0
            p.cooldowns[6] = 0
            AddText(cs, p.x, p.y - 100, "剑舞流转·刷新", S.col.purple, 15)
        end
        if F(p, "thorns") > 0 then
            Combat.ReflectThorns(cs, amount)
        end
        return
    end
    if p.dodge > 0 and math.random() < p.dodge then
        AddText(cs, p.x, p.y - 40, "闪避", S.col.green)
        SwordFx.Spawn(cs, "dodge", p.x, p.y, { scale = 0.85, gap = 0.2 })
        return
    end

    p.noDamageTimer = 0
    local dmg = amount
    if cs.dash and (cs.dash.dr or 0) > 0 then
        dmg = dmg * (1 - cs.dash.dr)
    end
    if (cs.guardTimer or 0) > 0 then
        dmg = dmg * (1 - (0.12 + math.min(0.4, F(p, "guardDR"))))
    end
    if F(p, "heavyDR") > 0 and (cs.chargeStacks or 0) > 0 then
        dmg = dmg * (1 - F(p, "heavyDR"))
    end
    -- 减伤：稳固心神 / 剑心护体 / 狂剑士
    dmg = dmg * (1 - math.min(0.6, F(p, "hurtReduction")))
    if cs.swordHeartTimer > 0 then
        dmg = dmg * (1 - math.min(0.5, F(p, "stanceDR")))
    end
    -- 残刃护体：持有残刃时减伤 12%，层数越高最多再 +8%
    if BladeActive(p) and F(p, "bladeDR") > 0 then
        local extra = math.min(F(p, "bladeDRMax"), (p.blade or 0) * 0.016)
        dmg = dmg * (1 - (F(p, "bladeDR") + extra))
    end
    if F(p, "berserk") > 0 then
        dmg = dmg * (1 - MissingHpBonus(p))
    end

    local before = dmg
    if p.shield > 0 then
        local absorbed = math.min(p.shield, dmg)
        p.shield = p.shield - absorbed
        dmg = dmg - absorbed
        if absorbed > 0 then
            AddText(cs, p.x, p.y - 64, string.format("护盾 -%d", math.floor(absorbed)),
                S.col.cyan, 17)
            Fx.AddParticles(cs, p.x, p.y, S.col.cyan, 6)
            cs.shieldFlash = 0.22
            SwordFx.Spawn(cs, "shield_hit", p.x, p.y, { scale = 0.8, gap = 0.15 })
            if p.shield <= 0.5 then
                SwordFx.Spawn(cs, "shield_break", p.x, p.y, { scale = 0.9, gap = 0.3 })
            end
        end
    end
    -- 狂剑士低血：进入 / 离开狂暴视觉
    if F(cs.player, "berserk") > 0 then
        local ratio = cs.player.hp / math.max(1, cs.player.maxHp)
        if ratio < 0.35 and not cs.rageFxOn then
            cs.rageFxOn = true
            SwordFx.Spawn(cs, "rage_on", cs.player.x, cs.player.y, { scale = 0.95, gap = 0 })
        elseif ratio > 0.6 and cs.rageFxOn then
            cs.rageFxOn = false
            SwordFx.Spawn(cs, "rage_end", cs.player.x, cs.player.y, { scale = 0.9, gap = 0 })
        end
    end
    -- 护盾吸收 / 减伤会留下 1e-16 级小数残值，血量显示成 0 却永远不死：直接抹平
    if dmg < 0.5 then dmg = 0 end
    if dmg > 0 then
        p.hp = p.hp - dmg
        CharArt.Play(cs, "hurt", { dur = 0.35 })
        Sfx.Play("player_hit")
        cs.playerHitFlash = 0.18
        Fx.DmgText(cs, p.x, p.y - 46, string.format("-%d", math.floor(dmg)), S.col.red, 18)
        cs.shake = math.max(cs.shake, 5)
        if p.hurtHeal > 0 then
            p.hurtHealAmount = p.hurtHealAmount + dmg * p.hurtHeal
            p.hurtHealTimer = 2.0
        end
        if cs.swordHeartTimer > 0 and F(p, "stanceShieldOnHit") > 0 then
            local gain = dmg * F(p, "stanceShieldOnHit")
            p.shield = math.min(p.maxShield * 1.5, p.shield + gain)
            AddText(cs, p.x, p.y - 82, string.format("+%d 护盾", math.floor(gain)),
                S.col.cyan, 16)
            SwordFx.Spawn(cs, "armor_shield", p.x, p.y, { scale = 0.8, gap = 0.3 })
            SwordFx.Spawn(cs, "shield_restore", p.x, p.y, { scale = 0.75, gap = 0.3 })
        end
        if F(p, "thorns") > 0 then
            Combat.ReflectThorns(cs, before)
        end
    end
    -- 被动反伤也让攻击者吃到挫裂
    if F(p, "thornsCrack") > 0 and math.random() < F(p, "thornsCrack") then
        for _, e in ipairs(cs.enemies) do
            if Dist(p.x, p.y, e.x, e.y) < 80 then Fx.AddCrack(cs, e, 1) end
        end
    end

    -- 血量不足 1 点直接判死：避免浮点残血显示成 0 却“锁血”
    if p.hp < 0.5 then
        if p.guildInsurance and not p.guildInsuranceUsed then
            p.guildInsuranceUsed = true
            p.hp = 1
            S.toast.text = "公会保险：致命伤保留 1 血"
            S.toast.t = 2.0
        elseif p.revive > 0 and not p.reviveUsed then
            p.reviveUsed = true
            p.hp = p.maxHp * (p.revivePct or 0.3)
            p.shield = 0
            SwordFx.Spawn(cs, "revive", p.x, p.y, { scale = 1.0, gap = 0 })
            S.toast.text = string.format("复活：以 %d%% 生命站起",
                math.floor((p.revivePct or 0.3) * 100))
            S.toast.t = 2.0
        elseif cs.guildRaid then
            p.hp = 0
            Sfx.Play("player_death")
            Combat.FinishRaid(cs, false)
            return
        else
            p.hp = 0
            Sfx.Play("player_death")
            S.input.x = 0
            S.input.y = 0
            S.screen = "gameover"
        end
    end
    if before <= 0 then return end
end

ReflectThorns = function(cs, takenDmg)
    local p = cs.player
    local mul = F(p, "thorns")
    if mul <= 0 then return end
    local base = tonumber(takenDmg) or 0
    local amount = math.max(p.atk * 0.2, base * mul)
    local hunt = math.floor(F(p, "thornsHunt") + 0.5)
    local hit = false
    for i = #cs.enemies, 1, -1 do
        local e = cs.enemies[i]
        if e and Dist(p.x, p.y, e.x, e.y) < 70 then
            Combat.HitEnemy(cs, e, amount, false, true, true, "thorn")
            if hunt > 0 then Fx.AddHunt(cs, e, hunt) end
            hit = true
        end
    end
    if hit then
        SwordFx.Spawn(cs, "reflect", p.x, p.y, { scale = 0.9, gap = 0.2 })
        AddText(cs, p.x, p.y - 60, "反击", S.col.orange, 16)
        Fx.AddRing(cs, p.x, p.y, 78, { 255, 170, 110 }, 0.3, 6)
        Fx.AddParticles(cs, p.x, p.y, S.col.orange, 6)
    end
end

GuardBlockBullet = function(cs, bx, by, color, vx, vy)
    local p = cs.player
    Fx.AddParticles(cs, bx, by, { 255, 220, 150 }, 6)
    Fx.AddRing(cs, bx, by, 26, { 255, 210, 140 }, 0.2, 3)
    if F(p, "guardShieldOnBlock") > 0 then
        p.shield = math.min(p.maxShield * 1.5, p.shield + p.maxShield * F(p, "guardShieldOnBlock"))
    end
    if F(p, "guardNextMomentum") > 0 then
        cs.guardNextMomentum = (cs.guardNextMomentum or 0) + 1
    end
    -- 固阵壁垒：不是隔空给最近的怪一刀，而是把这发子弹沿原弹道原样打回去。
    -- 反弹出去的是玩家自己的弹体，只打敌人，永远不会结算到自己身上。
    local reflect = F(p, "guardReflect")
    if reflect > 0 and vx and vy then
        local len = math.sqrt(vx * vx + vy * vy)
        if len < 1 then len = 1 end
        Fx.SpawnProj(cs, {
            x = bx, y = by,
            vx = -vx / len * 900, vy = -vy / len * 900,
            r = 10, life = 1.6,
            dmg = p.atk * reflect * (1 + p.skillPct),
            isSkill = true, kind = "spear", pierce = 3,
            skill = 1, color = { 255, 220, 150 },
            stagger = math.floor(F(p, "reflectStagger") + 0.5),
        })
        AddText(cs, p.x, p.y - 58,
            F(p, "reflectStagger") > 0 and "弹反 · 失衡" or "弹反",
            S.col.orange, 15)
    end
end

ArcTargets = function(cs, cx, cy, facing, range, arc)
    local list = {}
    for _, e in ipairs(cs.enemies) do
        local d = Dist(cx, cy, e.x, e.y)
        if d <= range + e.radius then
            local a = math.atan(e.y - cy, e.x - cx)
            -- 用怪物半径折算角度容差，避免大体型怪中心在扇形外但身体已经贴到剑上却打不到
            local extra = math.atan(e.radius / math.max(1, d))
            if arc >= math.pi * 2 - 0.01 or AngleDiff(a, facing) <= arc / 2 + extra then
                list[#list + 1] = e
            end
        end
    end
    return list
end

ArcHitAt = function(cs, x, y, facing, range, arc, coef, isSkill, crackCount, opts)
    opts = opts or {}
    local p = cs.player
    local targets = ArcTargets(cs, x, y, facing, range, arc)
    for _, e in ipairs(targets) do
        Combat.HitEnemy(cs, e, p.atk * coef * (isSkill and (1 + p.skillPct) or (1 + p.basicPct)),
            isSkill, true, false, opts.src)
        if crackCount and crackCount > 0 then Fx.AddCrack(cs, e, crackCount) end
        if opts.crackChance and math.random() < opts.crackChance then Fx.AddCrack(cs, e, 1) end
        if opts.staggerChance and math.random() < opts.staggerChance then Fx.AddStagger(cs, e, 1) end
        -- 负面挂上之后再判一次连携：否则「这一击刚好补满两种负面」要等下一击才触发
        TryCombo(cs, e)
        if opts.crackExtend and opts.crackExtend > 0 then ExtendCrack(e, opts.crackExtend) end
        if opts.knock and opts.knock > 0 then
            local d = Dist(x, y, e.x, e.y)
            if d > 1 then
                e.x = e.x + (e.x - x) / d * 42
                e.y = e.y + (e.y - y) / d * 42
            end
        end
        AddIntent(p, 1 + (opts.intentGain or 0))
    end
    p.intentTimer = 5.0
    cs.attackFlash = 0.16
    Fx.AddSlash(cs, x, y, facing, range, arc,
        opts.slashColor or (isSkill and { 190, 235, 255 } or { 230, 245, 255 }), opts.slashWidth or (isSkill and 7 or 6))
    return #targets
end

ArcHit = function(cs, range, arc, coef, isSkill, crackCount, opts)
    local p = cs.player
    return Combat.ArcHitAt(cs, p.x, p.y, cs.facing, range, arc, coef, isSkill, crackCount, opts)
end

-- 导出
M.MissingHpBonus = MissingHpBonus
M.DamageMul = DamageMul
M.DebuffCap = DebuffCap
M.CrackCap = CrackCap
M.ExtendCrack = ExtendCrack
M.FreezeMul = FreezeMul
M.ApplyBurn = ApplyBurn
M.ApplyFreeze = ApplyFreeze
M.ElemMul = ElemMul
M.ApplyElementHit = ApplyElementHit
M.HealPlayer = HealPlayer
M.InBoltField = InBoltField
M.ForceCrack = ForceCrack
M.SymbiosisRoll = SymbiosisRoll
M.TryCombo = TryCombo
M.Lifesteal = Lifesteal
M.HitEnemy = HitEnemy
M.TrueDamage = TrueDamage
M.KillEnemy = KillEnemy
M.FinishRaid = FinishRaid
M.DamagePlayer = DamagePlayer
M.ReflectThorns = ReflectThorns
M.GuardBlockBullet = GuardBlockBullet
M.ArcTargets = ArcTargets
M.ArcHitAt = ArcHitAt
M.ArcHit = ArcHit

return M
