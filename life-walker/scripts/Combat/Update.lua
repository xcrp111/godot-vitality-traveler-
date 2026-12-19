-- Combat/Update.lua — 由 Combat.lua 拆分而来（纯搬家，逻辑未改）
-- 依赖由 Combat.lua 的 AttachModules 注入。
local M = {}


local Combat, AddBlade, AddIntent, AddMomentum, AddText, CharArt, Config, Core, Dist, Enemy, F, Fx, IntentMax, IsBladeRoute, IsSpear, Opt, ResourceMax, Room, Run, S, Save, Sfx, Skills, SwordFx, WORLD_H, WORLD_W

---@param d table
function M.Attach(d)
    Combat = d.Combat
    AddBlade = d.AddBlade
    AddIntent = d.AddIntent
    AddMomentum = d.AddMomentum
    AddText = d.AddText
    CharArt = d.CharArt
    Config = d.Config
    Core = d.Core
    Dist = d.Dist
    Enemy = d.Enemy
    F = d.F
    Fx = d.Fx
    IntentMax = d.IntentMax
    IsBladeRoute = d.IsBladeRoute
    IsSpear = d.IsSpear
    Opt = d.Opt
    ResourceMax = d.ResourceMax
    Room = d.Room
    Run = d.Run
    S = d.S
    Save = d.Save
    Sfx = d.Sfx
    Skills = d.Skills
    SwordFx = d.SwordFx
    WORLD_H = d.WORLD_H
    WORLD_W = d.WORLD_W
end

local Update, UpdatePlayer, UpdateBullets, UpdateWaves, UpdateEffects

Update = function(dt)
    local cs = S.combat
    if not cs then return end

    -- 慢放：只影响战斗内的时间，界面 / 弹层不受影响
    local k = S.timeScale or 1
    if k ~= 1 then dt = dt * k end
    cs.time = cs.time + dt
    -- 长按瞄准：计时；技能不再可用时自动取消
    if cs.aim then
        cs.aim.t = cs.aim.t + dt
        if cs.aim.t > 0.25 then
            SwordFx.Spawn(cs, "charge", cs.player.x, cs.player.y, { scale = 0.8, gap = 0.35 })
        end
        if not Combat.SkillReady(cs, cs.aim.id) then cs.aim = nil end
    end
    -- 手动瞄准后的朝向锁定计时（覆盖技能的延迟结算）
    if (cs.facingLock or 0) > 0 then
        cs.facingLock = math.max(0, cs.facingLock - dt)
    end
    -- 冥想 / 起身活动的加成按现实时间到期：状态变化时重算面板，
    -- 否则 buff 到期后冷却缩减 / 移速还会一直挂着
    local cdrOn = Save.BuffLeft(S.data, "cdrBuffUntil") > 0
    local moveOn = Save.BuffLeft(S.data, "moveBuffUntil") > 0
    if cdrOn ~= cs.healthCdrOn or moveOn ~= cs.healthMoveOn then
        cs.healthCdrOn, cs.healthMoveOn = cdrOn, moveOn
        Run.Recompute(cs.player)
    end
    if cs.joystick then cs.joystick.visible = not cs.showBuffs end
    if cs.shake > 0 then cs.shake = math.max(0, cs.shake - dt * 30) end
    if cs.attackFlash > 0 then cs.attackFlash = cs.attackFlash - dt end
    if (cs.shieldFlash or 0) > 0 then cs.shieldFlash = math.max(0, cs.shieldFlash - dt) end
    local stanceBefore = cs.swordHeartTimer
    if cs.swordHeartTimer > 0 then cs.swordHeartTimer = cs.swordHeartTimer - dt end
    if stanceBefore > 0 and cs.swordHeartTimer <= 0 then
        -- 剑心护体结束：震波反击
        SwordFx.Spawn(cs, "sk_guard_end", cs.player.x, cs.player.y, { scale = 0.9, gap = 0.2 })
        SwordFx.Spawn(cs, "guard_break", cs.player.x, cs.player.y, { scale = 1.0, gap = 0.2 })
        local shock = F(cs.player, "stanceShock")
        if shock > 0 then
            local p = cs.player
            Fx.AddParticles(cs, p.x, p.y, S.col.cyan, 14)
            Fx.AddRing(cs, p.x, p.y, 130, { 140, 230, 255 }, 0.35, 7)
            cs.shake = math.max(cs.shake, 6)
            for _, e in ipairs(Core.ArcTargets(cs, p.x, p.y, 0, 125, math.pi * 2)) do
                Combat.HitEnemy(cs, e, p.atk * shock, true, true, false, "skill")
                Fx.AddCrack(cs, e, 1)
            end
            AddText(cs, p.x, p.y - 44, "震波", S.col.cyan, 18)
        end
        cs.stanceAlive = false
    end

    -- 面板打开时暂停战斗
    if cs.showBuffs then return end

    Combat.UpdatePlayer(cs, dt)
    if S.screen ~= "combat" then return end
    Combat.UpdateEnemies(cs, dt)
    if S.screen ~= "combat" then return end
    Combat.UpdateBullets(cs, dt)
    Combat.UpdateWaves(cs, dt)
    Combat.UpdateEffects(cs, dt)

    -- 自定义按钮在 Combat.Draw 中直接读玩家状态绘制，无需同步
end

UpdatePlayer = function(cs, dt)
    local p = cs.player
    CharArt.Update(cs, dt)

    p.noDamageTimer = p.noDamageTimer + dt
    if p.rageTimer > 0 then p.rageTimer = p.rageTimer - dt end
    if p.parryTimer > 0 then p.parryTimer = p.parryTimer - dt end
    if (cs.parryFlash or 0) > 0 then cs.parryFlash = math.max(0, cs.parryFlash - dt) end
    if p.invulnTimer > 0 then p.invulnTimer = p.invulnTimer - dt end
    if IsSpear() then
        -- 枪势不会自然衰减
        if p.intent > ResourceMax(p) then p.intent = ResourceMax(p) end
    else
        if p.intentTimer > 0 then
            p.intentTimer = p.intentTimer - dt
            if p.intentTimer <= 0 then p.intent = 0 end
        end
        if p.intent > IntentMax(p) then p.intent = IntentMax(p) end
    end
    -- 路线B·残刃流转：残刃到时清零
    if IsBladeRoute(p) then
        if (p.blade or 0) > 0 then
            -- 剑心护体期间残刃自然衰减速度降低
            local decay = (cs.swordHeartTimer or 0) > 0 and 0.5 or 1
            p.bladeTimer = (p.bladeTimer or 0) - dt * decay
            if p.bladeTimer <= 0 then
                p.blade = 0
                p.bladeTimer = 0
                p.bladeFrac = 0
            end
        end
    end
    if (cs.bladeBreakTimer or 0) > 0 then
        cs.bladeBreakTimer = cs.bladeBreakTimer - dt
        if cs.bladeBreakTimer <= 0 then
            cs.bladeBreakTimer = 0
            cs.bladePenaltyTimer = 3.0
            AddText(cs, p.x, p.y - 58, "断锋余势", S.col.dim, 14)
        end
    end
    if (cs.bladePenaltyTimer or 0) > 0 then cs.bladePenaltyTimer = cs.bladePenaltyTimer - dt end
    if (cs.bladeBonusTimer or 0) > 0 then
        cs.bladeBonusTimer = cs.bladeBonusTimer - dt
        if cs.bladeBonusTimer <= 0 then
            cs.bladeBonus = 0
            cs.bladeConsumed = 0
            cs.bladeKnock = false
        end
    end
    if (cs.spearBuffTimer or 0) > 0 then
        cs.spearBuffTimer = cs.spearBuffTimer - dt
        if cs.spearBuffTimer <= 0 then cs.spearBuffHits = 0 end
    end
    if (cs.spearCastAsTimer or 0) > 0 then cs.spearCastAsTimer = cs.spearCastAsTimer - dt end
    if (cs.spearMsTimer or 0) > 0 then cs.spearMsTimer = cs.spearMsTimer - dt end
    if (cs.next3aTimer or 0) > 0 then cs.next3aTimer = cs.next3aTimer - dt end
    if (cs.momentumDebuffTimer or 0) > 0 then cs.momentumDebuffTimer = cs.momentumDebuffTimer - dt end
    if (cs.guardTimer or 0) > 0 then
        cs.guardTimer = cs.guardTimer - dt
        if cs.guardTimer <= 0 then
            cs.guardTimer = 0
            Skills.SpearShock(cs, cs.guardUsedMomentum, 1)   -- 收尾震地：额外 1 层挫裂
            if F(p, "guardSlam") > 0 then
                -- 重劈不再在固守结束的瞬间结算（身边没怪就等于白丢），
                -- 改成存一次「下一次命中加倍」的增益，打中第一个怪时一起结算
                cs.pendingSlam = {
                    pct = F(p, "guardSlam"),
                    combo = cs.guardUsedMomentum and F(p, "guardSlamCombo") > 0,
                }
                AddText(cs, p.x, p.y - 76, "重劈·蓄势", S.col.orange, 16)
                Fx.AddRing(cs, p.x, p.y, 120, { 255, 220, 150 }, 0.35, 6)
                cs.shake = math.max(cs.shake, 8)
            end
        end
    end
    if cs.comboEchoPenalty > 0 then cs.comboEchoPenalty = cs.comboEchoPenalty - dt end
    if cs.parryDmgTimer > 0 then cs.parryDmgTimer = cs.parryDmgTimer - dt end
    if cs.parryLifestealTimer > 0 then cs.parryLifestealTimer = cs.parryLifestealTimer - dt end
    if cs.crackCapTimer > 0 then cs.crackCapTimer = cs.crackCapTimer - dt end
    if (cs.crackRushTimer or 0) > 0 then cs.crackRushTimer = cs.crackRushTimer - dt end
    if (cs.crackRushCd or 0) > 0 then cs.crackRushCd = cs.crackRushCd - dt end
    if (cs.traceBurstCd or 0) > 0 then cs.traceBurstCd = cs.traceBurstCd - dt end
    if cs.comboWeakTimer and cs.comboWeakTimer > 0 then cs.comboWeakTimer = cs.comboWeakTimer - dt end
    if (cs.healTextTimer or 0) > 0 then cs.healTextTimer = cs.healTextTimer - dt end

    for id, v in pairs(p.cooldowns) do
        if v > 0 then
            p.cooldowns[id] = math.max(0, v - dt)
        else
            -- 冷却结束后补满充能（双重闪击 / 轮转灭阵）
            local maxc = Skills.ChargeMax(p, id) - 1
            if maxc > 0 and (p.charges[id] or 0) < maxc then p.charges[id] = maxc end
        end
    end

    if p.regen > 0 then
        p.hp = math.min(p.maxHp, p.hp + p.regen * dt)
    end
    if p.hurtHealTimer > 0 then
        p.hurtHealTimer = p.hurtHealTimer - dt
        local heal = p.hurtHealAmount * dt / 2
        p.hp = math.min(p.maxHp, p.hp + heal)
        if p.hurtHealTimer <= 0 then p.hurtHealAmount = 0 end
    end
    if p.noDamageTimer > 5 and p.shield < p.maxShield then
        p.shield = math.min(p.maxShield, p.shield + p.maxShield * 0.10 * dt)
    end

    -- 突刺位移（回马枪这种：先真的冲出去，刺完再退回来）
    if cs.lunge then
        local L = cs.lunge
        L.t = L.t - dt
        local step = L.speed * dt
        local nx = p.x + L.dirx * step
        local ny = p.y + L.diry * step
        local rx, ry = Room.ResolveCircleWalls(cs, nx, ny, p.radius)
        p.x = Config.Clamp(rx, p.radius, WORLD_W - p.radius)
        p.y = Config.Clamp(ry, p.radius, WORLD_H - p.radius)
        L.trailTimer = (L.trailTimer or 0) - dt
        if L.trailTimer <= 0 then
            L.trailTimer = 0.02
            Fx.AddTrail(cs, p.x, p.y, L.color or { 255, 205, 150 }, 13)
        end
        if L.t <= 0 then
            cs.lunge = nil
            if L.onEnd then L.onEnd() end
        end
    end

    -- 移动
    local ix, iy = S.input.x, S.input.y
    local mag = math.sqrt(ix * ix + iy * iy)
    local speed = p.moveSpeed
    if p.rageTimer > 0 then speed = speed * 1.2 end
    if cs.swordHeartTimer > 0 then speed = speed * 1.25 end
    if (cs.crackRushTimer or 0) > 0 then speed = speed * 1.12 end   -- 剑痕引风
    if (cs.spearMsTimer or 0) > 0 then speed = speed * (1 + F(p, "backMs")) end
    if (p.hazardSlowTimer or 0) > 0 then speed = speed * 0.7 end
    -- 狂剑士：攻速随缺血提升，移速不变；追击本能：场上有残血敌人时加速
    local execMs = F(p, "executeMs")
    if execMs > 0 then
        for _, e in ipairs(cs.enemies) do
            if e.hp < e.maxHp * 0.3 and Dist(p.x, p.y, e.x, e.y) < 260 then
                speed = speed * (1 + execMs)
                break
            end
        end
    end

    if mag > 0.12 and not cs.lunge then
        local nx, ny = ix / mag, iy / mag
        p.x = p.x + nx * speed * mag * dt
        p.y = p.y + ny * speed * mag * dt
        -- 手动瞄准刚结算时先别被摇杆改朝向（技能延迟段还要用这个方向）
        if mag > 0.2 and not ((cs.facingLock or 0) > 0) then cs.facing = math.atan(ny, nx) end
    end

    -- 冲刺
    if cs.dash then
        local d = cs.dash
        d.t = d.t - dt
        d.trailTimer = (d.trailTimer or 0) - dt
        if d.trailTimer <= 0 then
            d.trailTimer = 0.025
            Fx.AddTrail(cs, p.x, p.y,
                (d.src == "blink"
                    and (d.bright and { 225, 200, 255 } or { 190, 160, 255 })
                    or { 130, 205, 255 }), 12)
        end
        p.x = p.x + d.dirx * d.speed * dt
        p.y = p.y + d.diry * d.speed * dt
        for i = #cs.enemies, 1, -1 do
            local e = cs.enemies[i]
            local already = e == nil
            if e then
                for _, hit in ipairs(d.hit) do
                    if hit == e then already = true end
                end
            end
            if e and not already and Dist(p.x, p.y, e.x, e.y) < e.radius + 34 then
                d.hit[#d.hit + 1] = e
                SwordFx.Spawn(cs, "sk_dash_hit", e.x, e.y, { scale = 0.9, gap = 0.1 })
                local idx = #d.hit
                if d.spear then
                    local extra = (idx > 1) and F(p, "dashPierce") or 0
                    Combat.HitEnemy(cs, e, p.atk * d.coef * (1 + p.skillPct) * (1 + extra),
                        true, true, false, "dash")
                    Fx.AddCrack(cs, e, 1)
                    if F(p, "dashStagger") > 0 then Fx.AddStagger(cs, e, 1) end
                    if F(p, "huntOnStagger") > 0 and math.random() < F(p, "huntOnStagger") then
                        Fx.AddHunt(cs, e, 1)
                    end
                    if F(p, "dashHeal") > 0 then
                        p.hp = math.min(p.maxHp, p.hp + p.maxHp * F(p, "dashHeal"))
                        AddText(cs, p.x, p.y - 70, "+" .. math.floor(p.maxHp * F(p, "dashHeal")),
                            S.col.green, 14)
                    end
                    if d.usedMomentum and (e.crack or 0) > 0 then
                        Core.TryCombo(cs, e, "震荡")
                    end
                    Fx.AddRing(cs, e.x, e.y, e.radius + 22, { 255, 205, 140 }, 0.22, 4)
                    Fx.AddParticles(cs, e.x, e.y, { 255, 215, 160 }, 4)
                else
                    local extra = (idx > 1) and F(p, "dashPierce") or 0
                    Combat.HitEnemy(cs, e, p.atk * d.coef * (1 + p.skillPct) * (1 + extra),
                        true, true, false, d.src)
                    Fx.AddRing(cs, e.x, e.y, e.radius + 22,
                        d.src == "blink" and { 195, 160, 255 } or { 150, 225, 255 }, 0.22, 4)
                    Fx.AddParticles(cs, e.x, e.y, { 210, 235, 255 }, 4)
                    AddIntent(p, 1)
                    -- 路线B：突进 / 瞬影命中都挂剑痕（瞬影第二段额外叠更多）
                    if IsBladeRoute(p) then
                        if d.src == "blink" then
                            Fx.AddTrace(cs, e, d.bright and 4 or 1)
                        else
                            Fx.AddTrace(cs, e, 1)
                        end
                    end
                    if d.src == "dash" and F(p, "dashCrack") > 0 then Fx.AddCrack(cs, e, 1) end
                    if d.src == "dash" and F(p, "dashHeal") > 0 then
                        p.hp = math.min(p.maxHp, p.hp + p.maxHp * F(p, "dashHeal"))
                    end
                    if d.src == "blink" then
                        if F(p, "blinkCrackExtend") > 0 then Core.ExtendCrack(e, F(p, "blinkCrackExtend")) end
                        if F(p, "danceFlow") > 0 and not IsBladeRoute(p) then
                            e.crack, e.crackTimer = Core.CrackCap(cs), 4.0
                            p.cooldowns[5] = math.max(0, (p.cooldowns[5] or 0) - 1.5)
                        end
                        if F(p, "blinkCombo") > 0 then Core.TryCombo(cs, e, "粉碎") end
                    end
                end
            end
        end
        if d.t <= 0 then
            if d.src == "dash" and not d.spear then
                if #d.hit > 0 then
                    p.cooldowns[2] = math.max(0, (p.cooldowns[2] or 0) - 0.8)
                elseif F(p, "missRefund") > 0 then
                    local sk2 = Config.SkillByID(2)
                    local base = (sk2 and sk2.cd or 6.0) * (1 - p.cdr)
                    p.cooldowns[2] = math.max(0, (p.cooldowns[2] or 0) - base * F(p, "missRefund"))
                end
            elseif d.spear then
                -- 突刺收尾：无论冲没冲到人，落地都会震一下并给范围内敌人叠失衡
                -- （以前只在命中过敌人时才结算，空放或从敌人身边滑过时收尾完全没效果）
                cs.shake = math.max(cs.shake, 6)
                Fx.AddRing(cs, p.x, p.y, 86, { 255, 205, 140 }, 0.24, 4)
                Fx.AddParticles(cs, p.x, p.y, { 255, 215, 160 }, 5)
                local finishN = 1 + math.floor(F(p, "dashFinishStagger"))
                for _, e in ipairs(cs.enemies) do
                    if Dist(p.x, p.y, e.x, e.y) < 110 then Fx.AddStagger(cs, e, finishN) end
                end
            elseif d.src == "blink" and #d.hit == 0 and F(p, "missRefund") > 0 then
                local sk6 = Config.SkillByID(6)
                local base = (sk6 and sk6.cd or 7.0) * (1 - p.cdr)
                p.cooldowns[6] = math.max(0, (p.cooldowns[6] or 0) - base * F(p, "missRefund"))
            end
            -- 枪客冲刺收尾：破空突袭之类的词条在这里补一段无敌尾巴
            if d.spear then
                local tail = F(p, "dashInvuln")
                if tail > 0 then p.invulnTimer = math.max(p.invulnTimer, tail) end
            end
            cs.dash = nil
        end
    end

    -- 剑气波
    if cs.windWaves then
        for i = #cs.windWaves, 1, -1 do
            local w = cs.windWaves[i]
            w.x = w.x + w.dirx * w.speed * dt
            w.y = w.y + w.diry * w.speed * dt
            w.life = w.life - dt
            w.trail = (w.trail or 0) - dt
            if w.trail <= 0 then
                w.trail = 0.04
                Fx.AddParticles(cs, w.x, w.y, { 150, 230, 255 }, 2)
            end

            for b = #cs.bullets, 1, -1 do
                local bu = cs.bullets[b]
                if not bu.shock and Dist(w.x, w.y, bu.x, bu.y) < w.r + (bu.r or 6) then
                    table.remove(cs.bullets, b)
                end
            end
            for _, e in ipairs(cs.enemies) do
                local already = false
                for _, h in ipairs(w.hit) do if h == e then already = true end end
                if not already and Dist(w.x, w.y, e.x, e.y) < e.radius + w.r * 0.5 then
                    w.hit[#w.hit + 1] = e
                    SwordFx.Spawn(cs, "sk_stab_hit", e.x, e.y, { scale = 0.9, gap = 0.08 })
                    if #w.hit >= 2 then
                        SwordFx.Spawn(cs, "pierce", e.x, e.y, { scale = 0.8, gap = 0.2 })
                    end
                    Combat.HitEnemy(cs, e, p.atk * w.coef * (1 + p.skillPct), true, true, false, "skill")
                    if w.crack > 0 then Fx.AddCrack(cs, e, w.crack) end
                    -- 路线B：旋风命中施加剑痕，并有概率返还 1 层残刃
                    if IsBladeRoute(p) then
                        Fx.AddTrace(cs, e, 1)
                        if math.random() < 0.35 then AddBlade(cs, p, 1) end
                    end
                end
            end
            if w.life <= 0 or Room.PointInWalls(cs, w.x, w.y) then
                SwordFx.Spawn(cs, "sk_stab_end", w.x, w.y, { scale = 0.8, gap = 0.1 })
                table.remove(cs.windWaves, i)
            end
        end
    end

    -- 掷枪（可折返）
    if cs.spearShots then
        for i = #cs.spearShots, 1, -1 do
            local s = cs.spearShots[i]
            local step = s.speed * dt
            s.x = s.x + s.dirx * step
            s.y = s.y + s.diry * step
            s.traveled = s.traveled + step
            Fx.AddParticles(cs, s.x, s.y, { 255, 210, 150 }, 1)
            for _, e in ipairs(cs.enemies) do
                local already = false
                for _, h in ipairs(s.hit) do if h == e then already = true end end
                if not already and #s.hit < s.pierce and Dist(s.x, s.y, e.x, e.y) < e.radius + 14 then
                    s.hit[#s.hit + 1] = e
                    Combat.HitEnemy(cs, e, s.dmg, true, true, false, "skill", false)
                    Fx.AddStagger(cs, e, s.stagger)
                    if F(p, "throwStaggerChance") > 0 and math.random() < F(p, "throwStaggerChance") then
                        Fx.AddStagger(cs, e, 1)
                    end
                    if s.usedMomentum and (e.crack or 0) > 0 then Core.TryCombo(cs, e, "震荡") end
                    if F(p, "huntOnStagger") > 0 and math.random() < F(p, "huntOnStagger") then
                        Fx.AddHunt(cs, e, 1)
                    end
                    Fx.AddRing(cs, e.x, e.y, e.radius + 18, { 255, 210, 150 }, 0.2, 3)
                    -- 枪势轮回：掷枪命中给 1 层枪势（每次掷枪只给一次，不被概率门打折）
                    if F(p, "momentumOnSkill") > 0 and not s.momentumGiven then
                        s.momentumGiven = true
                        AddMomentum(p, 1)
                    end
                end
            end
            local remove = s.traveled >= s.maxDist or Room.PointInWalls(cs, s.x, s.y)
            if s.traveled >= s.maxDist and F(p, "throwReturn") > 0 and not s.returning then
                s.returning = true
                s.traveled = 0
                s.hit = {}
                s.homeTime = 0
                remove = false
            end
            if s.returning and not remove then
                -- 折返段：枪会追着角色飞回来，接住即返还掷枪冷却（飞枪轮回原本偏弱，
                -- 加上「接枪 -2s」之后往返两段才值得多等那 2 秒冷却）
                local dx, dy = p.x - s.x, p.y - s.y
                local d = math.sqrt(dx * dx + dy * dy)
                if d > 1 then
                    s.dirx, s.diry = dx / d, dy / d
                end
                s.homeTime = (s.homeTime or 0) + dt
                if d < p.radius + 30 then
                    local tid = 4
                    if (p.cooldowns[tid] or 0) > 0 then
                        p.cooldowns[tid] = math.max(0, p.cooldowns[tid] - 2)
                    end
                    Fx.AddRing(cs, p.x, p.y, 48, { 255, 215, 150 }, 0.3, 4)
                    AddText(cs, p.x, p.y - 62, "接枪 · 冷却 -2s", S.col.cyan, 15)
                    remove = true
                elseif s.homeTime > 3 then
                    remove = true   -- 被墙挡住回不来，别留一发永远飞不回的枪
                end
            end
            if remove then table.remove(cs.spearShots, i) end
        end
    end

    -- 枪风领域
    if cs.spearFields then
        for i = #cs.spearFields, 1, -1 do
            local f = cs.spearFields[i]
            f.t = f.t + dt
            f.tick = (f.tick or 0) - dt
            if f.tick <= 0 then
                f.tick = 0.5
                for _, e in ipairs(cs.enemies) do
                    if Dist(f.x, f.y, e.x, e.y) < f.r + e.radius then
                        Combat.HitEnemy(cs, e, f.dmg, false, true, false, "skill")
                        if f.stagger then Fx.AddStagger(cs, e, 1) end
                    end
                end
            end
            if f.t >= f.life then table.remove(cs.spearFields, i) end
        end
    end

    -- 玩家异常状态
    if (p.infectTimer or 0) > 0 then
        p.infectTimer = p.infectTimer - dt
        if p.infectTimer <= 0 then
            SwordFx.Spawn(cs, "freed", p.x, p.y, { scale = 0.75, gap = 0.4 })
        end
        p.infectTick = (p.infectTick or 0) - dt
        if p.infectTick <= 0 then
            p.infectTick = 0.5
            -- 同样累积小数伤害，避免低攻击时的感染 tick 被抹平成 0
            p.infectAcc = (p.infectAcc or 0) + (p.infectDps or 0) * 0.5
            local hit = math.floor(p.infectAcc)
            if hit > 0 then
                p.infectAcc = p.infectAcc - hit
                Combat.DamagePlayer(cs, hit)
            end
        end
    end
    if (p.necrosisTimer or 0) > 0 then p.necrosisTimer = p.necrosisTimer - dt end
    if (p.weakenTimer or 0) > 0 then p.weakenTimer = p.weakenTimer - dt end
    if (p.hazardSlowTimer or 0) > 0 then p.hazardSlowTimer = p.hazardSlowTimer - dt end
    if (cs.rapidTimer or 0) > 0 then
        cs.rapidTimer = cs.rapidTimer - dt
        if cs.rapidTimer <= 0 then cs.rapidStacks = 0 end
    end
    if (cs.resonanceTimer or 0) > 0 then
        cs.resonanceTimer = cs.resonanceTimer - dt
        if cs.resonanceTimer <= 0 then cs.resonanceStacks = 0 end
    end
    if (cs.overloadTimer or 0) > 0 then cs.overloadTimer = cs.overloadTimer - dt end
    if (cs.chaosTimer or 0) > 0 then cs.chaosTimer = cs.chaosTimer - dt end
    if (cs.phoenixCd or 0) > 0 then cs.phoenixCd = cs.phoenixCd - dt end

    -- 远程弹道
    if cs.fx then
        for i = #cs.fx, 1, -1 do
            local fx = cs.fx[i]
            if (fx.delay or 0) > 0 then
                fx.delay = fx.delay - dt
            else
                fx.t = fx.t + dt
                if fx.t >= (fx.dur or 0) then table.remove(cs.fx, i) end
            end
        end
    end

    if cs.projs then
        for i = #cs.projs, 1, -1 do
            local pr = cs.projs[i]
            pr.x = pr.x + pr.vx * dt
            pr.y = pr.y + pr.vy * dt
            pr.life = pr.life - dt
            local remove = pr.life <= 0 or Room.PointInWalls(cs, pr.x, pr.y)
            if not remove then
                for _, e in ipairs(cs.enemies) do
                    local already = false
                    for _, h in ipairs(pr.hit) do if h == e then already = true end end
                    if not already and Dist(pr.x, pr.y, e.x, e.y) < e.radius + pr.r then
                        pr.hit[#pr.hit + 1] = e
                        local amount = pr.dmg
                        if pr.execute and (e.hp / math.max(1, e.maxHp)) < 0.5
                            and math.random() < pr.execute then
                            amount = amount * 1.5
                        end
                        Combat.HitEnemy(cs, e, amount, pr.isSkill, true, false,
                            pr.isSkill and "skill" or "basic", pr.crit)
                        if pr.hunt > 0 then Fx.AddHunt(cs, e, pr.hunt) end
                        if (pr.stagger or 0) > 0 then Fx.AddStagger(cs, e, pr.stagger) end
                        if pr.slow and pr.slow > 0 then Enemy.SlowEnemy(e, 2, pr.slow) end
                        if pr.element then Core.ApplyElementHit(cs, e, pr.element, pr.skill) end
                        if pr.splash and pr.splashPct then
                            local n = 0
                            for _, o in ipairs(cs.enemies) do
                                if o ~= e and n < 1 and Dist(e.x, e.y, o.x, o.y) < 80 then
                                    Combat.HitEnemy(cs, o, amount * pr.splashPct, pr.isSkill, true, false, "skill")
                                    Fx.AddHunt(cs, o, 1)
                                    n = n + 1
                                end
                            end
                        end
                        if pr.lifesteal and pr.lifesteal > 0 then
                            Core.HealPlayer(p, math.min(amount * pr.lifesteal, amount))
                        end
                        if pr.boom and pr.boom > 0 then
                            for _, o in ipairs(Core.ArcTargets(cs, e.x, e.y, 0, 80, math.pi * 2)) do
                                if o ~= e then
                                    Combat.HitEnemy(cs, o, p.atk * pr.boom * (1 + p.skillPct), true, true, false, "skill")
                                    Fx.AddHunt(cs, o, 1)
                                end
                            end
                            Fx.AddRing(cs, e.x, e.y, 80, { 255, 225, 150 }, 0.25, 4)
                        end
                        if pr.combo and (e.stagger or 0) > 0 and (e.hunt or 0) > 0 then
                            Core.TryCombo(cs, e, pr.combo)
                        end
                        -- 残响硬直：对带猎痕目标的失衡判定，普攻和技能弹道都要吃
                        -- （原来写在 `if not pr.isSkill` 里，技能命中永远不触发）
                        if F(p, "staggerOnHunt") > 0 and (e.hunt or 0) > 0
                            and math.random() < F(p, "staggerOnHunt") then Fx.AddStagger(cs, e, 1) end
                        if F(p, "huntTargetStagger") > 0 and (e.hunt or 0) > 0
                            and math.random() < F(p, "huntTargetStagger") then Fx.AddStagger(cs, e, 1) end
                        if not pr.isSkill and (cs.rangerSwapCombo or 0) > 0 then
                            if (e.stagger or 0) > 0 then Core.TryCombo(cs, e, "追猎") end
                            cs.rangerSwapCombo = 0
                        end
                        if not pr.isSkill then
                            -- 游侠普攻相关的专属
                            if (cs.rapidTimer or 0) > 0 and (cs.rapidStacks or 0) < 5 then
                                cs.rapidStacks = (cs.rapidStacks or 0) + 1
                            end
                            if F(p, "huntCdr") > 0 and (e.hunt or 0) > 0 then
                                for oid, v in pairs(p.cooldowns) do
                                    if v > 0 then p.cooldowns[oid] = math.max(0, v - F(p, "huntCdr")) end
                                end
                            end
                            if F(p, "huntBasicPct") > 0 and (e.hunt or 0) > 0 then
                                Combat.HitEnemy(cs, e, amount * F(p, "huntBasicPct") * (e.hunt or 0),
                                    false, true, true, "basic")
                            end
                            if F(p, "huntTargetCrack") > 0 and (e.hunt or 0) > 0
                                and math.random() < F(p, "huntTargetCrack") then Fx.AddCrack(cs, e, 1) end
                            if F(p, "critHunt") > 0 and pr.crit then Fx.AddHunt(cs, e, 1) end
                            if F(p, "critSlow") > 0 and pr.crit then Enemy.SlowEnemy(e, 2, 0.6) end
                            if F(p, "fateArrow") > 0 then
                                local roll = math.random(1, 3)
                                if roll == 1 then
                                    for _, o in ipairs(Core.ArcTargets(cs, e.x, e.y, 0, 70, math.pi * 2)) do
                                        if o ~= e then Combat.HitEnemy(cs, o, amount * 0.5, false, true, false, "basic") end
                                    end
                                elseif roll == 2 then
                                    Core.HealPlayer(p, amount * 0.12)
                                else
                                    Combat.HitEnemy(cs, e, amount * 0.4, false, true, true, "basic")
                                end
                            end
                        end
                        if #pr.hit > pr.pierce then
                            remove = true
                            break
                        end
                    end
                end
            end
            if remove then
                if pr.fxImpact then
                    Fx.SpawnFx(cs, pr.fxImpact, pr.x, pr.y,
                        { rot = pr.fxImpactRot and math.atan(pr.vy, pr.vx) or nil })
                end
                if pr.isSkill then
                    if pr.kind == "fire" then Sfx.Play("fireball_hit")
                    elseif pr.kind == "ice" then Sfx.Play("ice_hit") end
                end
                table.remove(cs.projs, i)
            end
        end
    end

    -- 法师地面（暴风雪 / 静电力场 / 余烬）
    if cs.mageFields then
        for i = #cs.mageFields, 1, -1 do
            local f = cs.mageFields[i]
            f.t = f.t + dt
            -- 跟随型力场（静电力场 / 龙息）：位置每帧同步到玩家脚下
            if f.follow then f.x, f.y = p.x, p.y end
            if f.breath then f.facing = cs.facing end
            f.tick = (f.tick or 0) - dt
            if f.breath then
                -- 龙息：扇形持续喷射，每 0.15 秒结算一批，跟着法师转向
                if f.tick <= 0 then
                    f.tick = 0.15
                    for _, e in ipairs(Core.ArcTargets(cs, f.x, f.y, f.facing, f.r, f.arc)) do
                        Combat.HitEnemy(cs, e, p.atk * (f.dmg or 0.35) * (f.mul or 1)
                            * (1 + p.skillPct), true, true, false, "skill")
                        Core.ApplyElementHit(cs, e, "fire", f.skill)
                    end
                end
            elseif f.tick <= 0 then
                f.tick = 0.5
                for _, e in ipairs(cs.enemies) do
                    if Dist(f.x, f.y, e.x, e.y) < f.r + e.radius then
                        local mul = f.element and Core.ElemMul(cs, f.element) or 1
                        if f.iceBonus and f.iceBonus > 0 and f.element == "ice" then
                            mul = mul * (1 + f.iceBonus)
                        end
                        Combat.HitEnemy(cs, e, p.atk * (f.dmg or 0.2) * mul * (1 + p.skillPct),
                            true, true, false, "skill")
                        if f.slow and f.slow > 0 then Enemy.SlowEnemy(e, 1.2, f.slow) end
                        if f.ember then
                            -- 余烬只是地面灼烧：不再触发"火系命中"，否则会不断生成新余烬（指数级叠层）
                            Enemy.SlowEnemy(e, 1.2, 0.15 + F(p, "emberSlow"))
                        elseif f.element then
                            Core.ApplyElementHit(cs, e, f.element, f.skill)
                        end
                        if f.eternal then
                            Enemy.SlowEnemy(e, 1.2, 0.5)
                            Combat.HitEnemy(cs, e, p.atk * 0.125, true, true, true, "skill")
                        end
                    end
                end
            end
            if f.t >= f.life then
                if f.sfxLoop then f.sfxLoop:Stop() end
                table.remove(cs.mageFields, i)
            end
        end
    end

    -- 游侠陷阱
    if cs.rangerTraps then
        for i = #cs.rangerTraps, 1, -1 do
            local tr = cs.rangerTraps[i]
            tr.t = tr.t - dt
            local triggered = false
            for _, e in ipairs(cs.enemies) do
                if Dist(tr.x, tr.y, e.x, e.y) < tr.r + e.radius then
                    Enemy.SlowEnemy(e, 2, tr.slow)
                    e.rootTimer = math.max(e.rootTimer or 0, tr.root or 1.2)   -- 夹住：短时间不能移动
                    SwordFx.Spawn(cs, "lock", e.x, e.y, { scale = 0.7, gap = 0.3 })
                    Fx.AddHunt(cs, e, tr.hunt)
                    if F(p, "trapHuntAoe") > 0 then
                        for _, o in ipairs(cs.enemies) do
                            if o ~= e and Dist(e.x, e.y, o.x, o.y) < 100 then Fx.AddHunt(cs, o, 1) end
                        end
                    end
                    cs.rangerCrit = math.min(3, (cs.rangerCrit or 0) + tr.crit)
                    if F(p, "huntCycle") > 0 then
                        p.cooldowns[5] = 0
                        p.cooldowns[6] = 0
                    end
                    Fx.AddRing(cs, tr.x, tr.y, tr.r, { 190, 245, 200 }, 0.3, 4)
                    triggered = true
                    break
                end
            end
            if triggered or tr.t <= 0 then table.remove(cs.rangerTraps, i) end
        end
    end

    -- 怪物地面（脓水 / 腐液 / 衰竭疫域）
    if cs.hazardFields then
        for i = #cs.hazardFields, 1, -1 do
            local hz = cs.hazardFields[i]
            hz.t = hz.t + dt
            hz.tick = (hz.tick or 0) - dt
            if hz.tick <= 0 then
                hz.tick = 0.5
                if Dist(p.x, p.y, hz.x, hz.y) < hz.r + p.radius then
                    -- 累积小数伤害：低倍率地面（如腐蚀浓水）每 0.5 秒不足 1 点，
                    -- 直接结算会被 DamagePlayer 的 <0.5 抹平，表现为「间歇性 0 伤害」
                    hz.acc = (hz.acc or 0) + (hz.dps or 0) * 0.5
                    local hit = math.floor(hz.acc)
                    if hit > 0 then
                        hz.acc = hz.acc - hit
                        Combat.DamagePlayer(cs, hit)
                    end
                    if hz.slow then p.hazardSlowTimer = 0.6 end
                end
            end
            if hz.t >= hz.life then table.remove(cs.hazardFields, i) end
        end
    end

    local px, py = Room.ResolveCircleWalls(cs, p.x, p.y, p.radius)
    p.x = Config.Clamp(px, p.radius, WORLD_W - p.radius)
    p.y = Config.Clamp(py, p.radius, WORLD_H - p.radius)

    -- 朝向最近敌人
    ---@type Enemy|nil
    local nearest = nil
    local nearestD = 340.0
    for _, e in ipairs(cs.enemies) do
        local d = Dist(p.x, p.y, e.x, e.y)
        if d < nearestD then nearest, nearestD = e, d end
    end
    if nearest then
        cs.facing = math.atan(nearest.y - p.y, nearest.x - p.x)
    end

    -- 普攻
    p.attackTimer = p.attackTimer - dt
    if p.attackQueued and p.attackTimer <= 0 then
        p.attackQueued = false
        Combat.BasicAttack(cs)
        p.attackTimer = Combat.AttackCooldown(cs)
    end
    if p.attackTimer <= 0 and nearest and Opt("autoAttack", true) then
        local class = Config.Class()
        local range = class.basicRange * (1 + p.rangePct) + nearest.radius
        if IsSpear() and p.intent > 0 then range = range + 32 end
        -- 鬼剑术：剑气满时普攻变远程剑气，自动锁敌距离同步拉长
        if F(p, "oni") > 0 and p.intent >= IntentMax(p) then range = 560 end
        if nearestD <= range then
            Combat.BasicAttack(cs)
            p.attackTimer = Combat.AttackCooldown(cs)
        end
    end

    -- 延迟攻击
    for i = #cs.pendingHits, 1, -1 do
        local ph = cs.pendingHits[i]
        ph.t = ph.t - dt
        if ph.t <= 0 then
            table.remove(cs.pendingHits, i)
            ph.fn()
        end
    end

    -- 剑影淡出
    if cs.phantoms then
        for i = #cs.phantoms, 1, -1 do
            local ph = cs.phantoms[i]
            ph.t = ph.t - dt
            -- 位移类技能：残影跟着本体一起走。否则影子留在起手点，
            -- 人已经冲出去五六米，复刻却打在原地（测试反馈的「残影不跟随」）。
            if ph.follow and ph.t > 0 then
                ph.x, ph.y = p.x, p.y
                ph.facing = cs.facing
            end
            if ph.t <= 0 then table.remove(cs.phantoms, i) end
        end
    end
end

UpdateBullets = function(cs, dt)
    local p = cs.player
    for i = #cs.bullets, 1, -1 do
        local b = cs.bullets[i]
        if b.shock then
            b.r = b.r + (b.speed or 0) * dt
            local n = b.segCount or 72
            local segs = b.segments
            if segs then
                for k = 1, n do
                    if segs[k] then
                        local a = (k - 1) / n * math.pi * 2 - math.pi
                        local px = b.x + math.cos(a) * b.r
                        local py = b.y + math.sin(a) * b.r
                        if Room.LineHitsWall(cs, b.x, b.y, px, py) then
                            segs[k] = false
                        end
                    end
                end
            end

            local d = Dist(b.x, b.y, p.x, p.y)
            if not b.hit and math.abs(d - b.r) < 24 then
                local a = math.atan(p.y - b.y, p.x - b.x)
                local idx = math.floor(((a + math.pi) / (math.pi * 2)) * n) + 1
                if idx < 1 then idx = 1 elseif idx > n then idx = n end
                if not segs or segs[idx] then
                    b.hit = true
                    if (cs.guardTimer or 0) > 0 then
                        -- 固守也能挡冲击波：不掉血，只吃一次特效
                        Fx.AddRing(cs, p.x, p.y, 70, { 255, 220, 150 }, 0.25, 4)
                        AddText(cs, p.x, p.y - 58, "固守", S.col.orange, 15)
                    else
                        Combat.DamagePlayer(cs, b.dmg)
                    end
                end
            end
            if b.r >= b.maxR then table.remove(cs.bullets, i) end
        else
            b.x = b.x + b.vx * dt
            b.y = b.y + b.vy * dt
            b.life = b.life - dt
            local blocked = Room.PointInWalls(cs, b.x, b.y)
            local hit = (not blocked) and Dist(b.x, b.y, p.x, p.y) < b.r + p.radius
            if hit then
                if (cs.guardTimer or 0) > 0 then
                    Combat.GuardBlockBullet(cs, b.x, b.y, b.color, b.vx, b.vy)
                elseif F(p, "reflectBullet") > 0 and math.random() < F(p, "reflectBullet") then
                    -- 镜面反射：把这一发打回去，本次免伤
                    local target = Enemy.NearestEnemy(cs, p.x, p.y, 700)
                    local ang = target and math.atan(target.y - p.y, target.x - p.x)
                        or math.atan(-b.vy, -b.vx)
                    Fx.SpawnProj(cs, {
                        x = p.x, y = p.y,
                        vx = math.cos(ang) * 900, vy = math.sin(ang) * 900,
                        r = 8, life = 1.3,
                        dmg = p.atk * 1.5 * (1 + p.skillPct),
                        isSkill = true, kind = "orb", color = { 150, 235, 255 },
                    })
                    AddText(cs, p.x, p.y - 44, "反弹", S.col.cyan, 16)
                    Fx.AddRing(cs, p.x, p.y, 62, { 150, 235, 255 }, 0.26, 4)
                else
                    Combat.DamagePlayer(cs, b.dmg)
                    Fx.AddParticles(cs, b.x, b.y, b.color, 4)
                end
                table.remove(cs.bullets, i)
            elseif blocked then
                Fx.AddParticles(cs, b.x, b.y, b.color, 3)
                table.remove(cs.bullets, i)
            elseif b.life <= 0 or b.x < -40 or b.x > WORLD_W + 40 or b.y < -40 or b.y > WORLD_H + 40 then
                table.remove(cs.bullets, i)
            end
        end
    end
end

UpdateWaves = function(cs, dt)
    if cs.testMode then return end
    if cs.cleared then
        cs.clearTimer = cs.clearTimer - dt
        if cs.clearTimer <= 0 then
            Combat.Exit(true)
        end
        return
    end

    if #cs.enemies == 0 then
        if cs.waveIndex < #cs.waves then
            cs.waveDelay = cs.waveDelay - dt
            if cs.waveDelay <= 0 then
                cs.waveIndex = cs.waveIndex + 1
                Combat.SpawnWave(cs, cs.waves[cs.waveIndex])
                cs.waveDelay = 1.2
            end
        else
            cs.cleared = true
            CharArt.Play(cs, "victory", { dur = 1.4 })
            cs.clearTimer = 1.3
            S.toast.text = "房间已清空"
            S.toast.t = 1.3
        end
    end
end

UpdateEffects = function(cs, dt)
    for i = #cs.texts, 1, -1 do
        local t = cs.texts[i]
        t.t = t.t + dt
        t.y = t.y - 34 * dt
        if t.t >= t.life then table.remove(cs.texts, i) end
    end
    for i = #cs.effects, 1, -1 do
        local e = cs.effects[i]
        e.t = e.t + dt
        e.x = e.x + e.vx * dt
        e.y = e.y + e.vy * dt
        e.vx = e.vx * 0.94
        e.vy = e.vy * 0.94
        if e.t >= e.life then table.remove(cs.effects, i) end
    end
    if cs.slashes then
        for i = #cs.slashes, 1, -1 do
            local s = cs.slashes[i]
            s.t = s.t + dt
            if s.t >= s.life then table.remove(cs.slashes, i) end
        end
    end
    if cs.rings then
        for i = #cs.rings, 1, -1 do
            local r = cs.rings[i]
            r.t = r.t + dt
            if r.t >= r.life then table.remove(cs.rings, i) end
        end
    end
    if cs.trails then
        for i = #cs.trails, 1, -1 do
            local tr = cs.trails[i]
            tr.t = tr.t + dt
            if tr.t >= tr.life then table.remove(cs.trails, i) end
        end
    end
    if cs.telegraphs then
        for i = #cs.telegraphs, 1, -1 do
            local g = cs.telegraphs[i]
            g.t = g.t + dt
            if g.t >= g.life then table.remove(cs.telegraphs, i) end
        end
    end
    if cs.bolts then
        for i = #cs.bolts, 1, -1 do
            local b = cs.bolts[i]
            b.t = b.t + dt
            if b.t >= b.life then table.remove(cs.bolts, i) end
        end
    end
    if cs.snipeCharge then
        cs.snipeCharge.t = cs.snipeCharge.t + dt
        if cs.snipeCharge.t >= cs.snipeCharge.dur + 0.25 then cs.snipeCharge = nil end
    end
    if (cs.playerHitFlash or 0) > 0 then
        cs.playerHitFlash = math.max(0, cs.playerHitFlash - dt)
    end
end

-- 导出
M.Update = Update
M.UpdatePlayer = UpdatePlayer
M.UpdateBullets = UpdateBullets
M.UpdateWaves = UpdateWaves
M.UpdateEffects = UpdateEffects

return M
