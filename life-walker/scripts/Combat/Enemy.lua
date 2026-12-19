-- Combat/Enemy.lua — 由 Combat.lua 拆分而来（纯搬家，逻辑未改）
-- 依赖由 Combat.lua 的 AttachModules 注入。
local M = {}


local Combat, AddText, Config, CrackCap, Dist, F, Fx, Guild, Room, S, SwordFx, WORLD_H, WORLD_W

---@param d table
function M.Attach(d)
    Combat = d.Combat
    AddText = d.AddText
    Config = d.Config
    CrackCap = d.CrackCap
    Dist = d.Dist
    F = d.F
    Fx = d.Fx
    Guild = d.Guild
    Room = d.Room
    S = d.S
    SwordFx = d.SwordFx
    WORLD_H = d.WORLD_H
    WORLD_W = d.WORLD_W
end

local SlowEnemy, NearestEnemy, NearestEnemyTo, SpawnEnemy, SpawnTestEnemy, SpawnWave, SummonMinions, ApplyEnemyDebuff, AddHazard, UpdateEnemies

SlowEnemy = function(e, seconds, pct)
    e.slowTimer = math.max(e.slowTimer or 0, seconds)
    e.slowPct = math.max(e.slowPct or 0, pct or 0.4)
end

NearestEnemy = function(cs, x, y, maxDist)
    local best, bd = nil, maxDist or 99999
    for _, e in ipairs(cs.enemies) do
        local d = Dist(x, y, e.x, e.y)
        if d < bd then best, bd = e, d end
    end
    return best, bd
end

NearestEnemyTo = function(cs, x, y, maxDist)
    local best, bd = nil, maxDist or 99999
    for _, e in ipairs(cs.enemies) do
        local d = Dist(x, y, e.x, e.y) - (e.radius or 0)
        if d < bd then best, bd = e, d end
    end
    return best, bd
end

SpawnEnemy = function(cs, kind, defId)
    local def
    if defId then
        for _, m in ipairs(Config.Monsters) do
            if m.id == defId then def = m end
        end
    else
        def = Config.Monsters[1]
    end
    if not def then return end

    local hpm, atk = Config.MonsterStats(cs.run.level, cs.step, kind)
    -- 公会团本：难度档位直接放大 Boss 伤害
    if cs.guildRaid and kind == "boss" then
        atk = atk * Guild.RaidAtkMul(cs.run.raidTier or 1)
    end
    local x, y = 0, 0
    local placed = false
    -- 素材包房间：优先用设计师摆好的刷怪点，轮流取
    local spots = cs.forestRoom and cs.forestRoom.enemies or nil
    if spots and #spots > 0 then
        local used = (cs.forestSpotUsed or 0) % #spots
        cs.forestSpotUsed = used + 1
        local s = spots[used + 1]
        if s and Dist(s[1], s[2], cs.player.x, cs.player.y) > 200
            and not Room.CircleHitsWalls(cs, s[1], s[2], def.radius + 8) then
            x, y = s[1], s[2]
            placed = true
        end
    end
    if not placed then
        for _ = 1, 40 do
            local side = math.random(1, 4)
            if side == 1 then
                x, y = math.random(70, WORLD_W - 70), 140
            elseif side == 2 then
                x, y = math.random(70, WORLD_W - 70), WORLD_H - 70
            elseif side == 3 then
                x, y = 70, math.random(140, WORLD_H - 70)
            else
                x, y = WORLD_W - 70, math.random(140, WORLD_H - 70)
            end
            if Dist(x, y, cs.player.x, cs.player.y) > 280 and not Room.CircleHitsWalls(cs, x, y, def.radius + 8) then break end
        end
    end
    local rx, ry = Room.ResolveCircleWalls(cs, x, y, def.radius)
    x, y = rx, ry

    ---@type Enemy
    local e = {
        id = def.id,
        name = def.name,
        kind = kind,
        behavior = def.behavior,
        x = x, y = y,
        radius = def.radius,
        sprite = def.sprite,
        hp = hpm, maxHp = hpm,
        atk = atk,
        speed = def.speed,
        color = def.color,
        attackCd = 0,
        shootCd = 1.2 + math.random() * 1.2,
        burstCd = 3.0,
        crack = 0,
        crackTimer = 0,
        trace = 0,
        traceTimer = 0,
        stagger = 0,
        staggerTimer = 0,
        hunt = 0,
        huntTimer = 0,
        bleedDps = 0,
        bleedTimer = 0,
        hitFlash = 0,
        slowTimer = 0,
        enraged = false,
        bossSkillCd = 3.0,
        chargeCd = 6.0,
        chargeState = nil,
        chargeT = 0,
        chargeDirX = 0,
        chargeDirY = 0,
        chargeHit = false,
        summoned1 = false,
        summoned2 = false,
    }
    cs.enemies[#cs.enemies + 1] = e
end

SpawnTestEnemy = function(cs, kind, id)
    SpawnEnemy(cs, kind, id)
end

SpawnWave = function(cs, wave)
    if not wave then return end
    local level = (cs.run and cs.run.level) or 1
    local late = level >= 7
    for _ = 1, wave.minion or 0 do
        if late and math.random() < 0.35 then
            SpawnEnemy(cs, "minion", "abscess")
        else
            local pool = Config.MinionPool
            local id = pool[math.random(1, #pool)]
            SpawnEnemy(cs, "minion", id)
        end
    end
    for _ = 1, wave.elite or 0 do
        local id = "mycel"
        if late and math.random() < 0.5 then id = "golem" end
        SpawnEnemy(cs, "elite", id)
    end
    for _ = 1, wave.boss or 0 do
        local bossId = cs.guildRaid and Guild.RAID_BOSS_ID or (late and "colossus" or "plague")
        SpawnEnemy(cs, "boss", bossId)
    end
end

SummonMinions = function(cs, boss, count)
    if #cs.enemies >= 12 then return end
    local pool = Config.MinionPool
    for _ = 1, count do
        local before = #cs.enemies
        SpawnEnemy(cs, "minion", pool[math.random(1, #pool)])
        local e = cs.enemies[before + 1]
        if e then
            local a = math.random() * math.pi * 2
            e.x = boss.x + math.cos(a) * 90
            e.y = boss.y + math.sin(a) * 90
            local ex, ey = Room.ResolveCircleWalls(cs, e.x, e.y, e.radius)
            e.x = Config.Clamp(ex, e.radius, WORLD_W - e.radius)
            e.y = Config.Clamp(ey, e.radius, WORLD_H - e.radius)
            e.attackCd = 1.0
        end
    end
    S.toast.text = "疫魔召唤了病菌"
    S.toast.t = 1.6
end

ApplyEnemyDebuff = function(cs, e)
    local p = cs.player
    if e.id == "abscess" then
        p.infectTimer = 4
        p.infectDps = e.atk * 0.45
        p.infectTick = 0.5
        p.infectAcc = 0
        AddText(cs, p.x, p.y - 86, "感染", S.col.red, 14)
    elseif e.id == "golem" then
        p.necrosisTimer = 4
        AddText(cs, p.x, p.y - 86, "坏死", S.col.purple, 14)
    elseif e.id == "colossus" then
        p.weakenTimer = 4
        AddText(cs, p.x, p.y - 86, "衰弱", S.col.purple, 14)
    end
end

AddHazard = function(cs, x, y, r, life, dps, slow, kind)
    cs.hazardFields[#cs.hazardFields + 1] = {
        x = x, y = y, r = r, t = 0, life = life, dps = dps, slow = slow, tick = 0,
        acc = 0, kind = kind or "pus",
    }
end

UpdateEnemies = function(cs, dt)
    local p = cs.player

    -- 流血结算
    for i = #cs.enemies, 1, -1 do
        local e = cs.enemies[i]
        if e and (e.bleedTimer or 0) > 0 then
            e.bleedTimer = e.bleedTimer - dt
            e.bleedTick = (e.bleedTick or 0.5) - dt
            if e.bleedTick <= 0 then
                e.bleedTick = 0.5
                Combat.HitEnemy(cs, e, (e.bleedDps or 0) * 0.5, false, true, true, "bleed")
                if F(p, "bleedRefresh") > 0 and (e.crack or 0) > 0 then e.crackTimer = 4.0 end
            end
            if e.bleedTimer <= 0 then e.bleedDps = 0 end
        end
    end
    -- 燃烧结算
    for i = #cs.enemies, 1, -1 do
        local e = cs.enemies[i]
        if e and (e.burnTimer or 0) > 0 then
            e.burnTimer = e.burnTimer - dt
            e.burnTick = (e.burnTick or 0.5) - dt
            if e.burnTick <= 0 then
                e.burnTick = 0.5
                Combat.HitEnemy(cs, e, (e.burnDps or 0) * 0.5, false, false, true, "burn")
            end
            if e.burnTimer <= 0 then
                e.burnDps = 0
                e.burnStacks = 0
            end
        end
    end
    if S.screen ~= "combat" then return end

    for _, e in ipairs(cs.enemies) do
        if e.hitFlash > 0 then e.hitFlash = e.hitFlash - dt end
        if (e.attackAnim or 0) > 0 then e.attackAnim = e.attackAnim - dt end
        if (e.freezeTimer or 0) > 0 then e.freezeTimer = e.freezeTimer - dt end
        if (e.crack or 0) > 0 and F(p, "crackNoDecay") <= 0 then
            if (e.crackFlash or 0) > 0 then
                e.crackFlash = math.max(0, e.crackFlash - dt)
            end
            if e.crackTimer > 0 then
                if F(p, "crackSlow") > 0 then
                    -- 慢蚀锋骨：每 2 秒衰减 1 层，最低保留 1 层（不会被清空）
                    e.crackTimer = e.crackTimer - dt
                    if e.crackTimer <= 0 then
                        e.crack = math.max(1, math.min((e.crack or 1) - 1, CrackCap(cs)))
                        e.crackTimer = 2.0
                        SwordFx.Spawn(cs, "crack_refresh", e.x, e.y, { scale = 0.6, gap = 0.4 })
                    end
                else
                    e.crackTimer = e.crackTimer - dt
                    if e.crackTimer <= 0 then
                        e.crack = 0
                        SwordFx.Spawn(cs, "crack_decay", e.x, e.y, { scale = 0.7, gap = 0.4 })
                        SwordFx.Spawn(cs, "crack_clear", e.x, e.y, { scale = 0.7, gap = 0.4 })
                    end
                end
            end
        end
        if e.staggerTimer and e.staggerTimer > 0 then
            e.staggerTimer = e.staggerTimer - dt
            if e.staggerTimer <= 0 then
                e.stagger = 0
                SwordFx.Spawn(cs, "stagger_clear", e.x, e.y, { scale = 0.7, gap = 0.4 })
            end
        end
        -- 路线B·剑痕：计时结束整体清零（被「爆痕」消耗时立刻清）
        if (e.trace or 0) > 0 then
            if (e.traceFlash or 0) > 0 then e.traceFlash = math.max(0, e.traceFlash - dt) end
            e.traceTimer = (e.traceTimer or 0) - dt
            if e.traceTimer <= 0 then
                e.trace = 0
                SwordFx.Spawn(cs, "crack_clear", e.x, e.y, { scale = 0.6, gap = 0.4 })
            end
        end
        if e.huntTimer and e.huntTimer > 0 then
            e.huntTimer = e.huntTimer - dt
            if e.huntTimer <= 0 then
                e.hunt = 0
                SwordFx.Spawn(cs, "hunt_decay", e.x, e.y, { scale = 0.7, gap = 0.4 })
                SwordFx.Spawn(cs, "hunt_clear", e.x, e.y, { scale = 0.7, gap = 0.4 })
                SwordFx.Spawn(cs, "combo_hunt_end", e.x, e.y, { scale = 0.8, gap = 0.4 })
            end
        end
        if e.slowTimer > 0 then
            e.slowTimer = e.slowTimer - dt
            -- 到期要把减速强度一起清掉：之前 slowPct 只升不降，
            -- 计时结束后残留的高减速会让「减速箭矢」看起来持续到目标死亡
            if e.slowTimer <= 0 then e.slowTimer = 0; e.slowPct = 0 end
        end
        if (e.rootTimer or 0) > 0 then
            e.rootTimer = e.rootTimer - dt
            if e.rootTimer <= 0 then e.rootTimer = nil end
        end
        if (e.penVulnTimer or 0) > 0 then
            e.penVulnTimer = e.penVulnTimer - dt
            if e.penVulnTimer <= 0 then e.penVulnTimer = nil end
        end

        local d = Dist(e.x, e.y, p.x, p.y)
        -- 视线检测（带缓存）：被墙挡住时先绕位，不隔墙输出。
        -- 之前射手会对着墙开炮、近战会贴着墙"隔空挥拳"，看起来就是发呆。
        local los = e.losOK
        if (cs.time or 0) - (e.losAt or -999) > 0.12 then
            los = Room.LineClear(cs, e.x, e.y, p.x, p.y,
                math.max(6, math.min(12, (e.radius or 14) * 0.7)))
            e.losOK = los
            e.losAt = cs.time or 0
        end
        if los == nil then los = true end
        local spd = e.speed
        if (e.rootTimer or 0) > 0 then spd = 0 end   -- 被夹子束缚
        if e.enraged then spd = spd * 1.3 end
        if e.slowTimer > 0 then spd = spd * (1 - (e.slowPct or 0.45)) end
        if (e.freezeTimer or 0) > 0 then spd = spd * 0.15 end
        if (e.stagger or 0) > 0 then spd = spd * 0.88 end

        local oldX, oldY = e.x, e.y
        local bossCharging = e.behavior == "boss" and e.chargeState ~= nil

        if e.behavior == "shooter" then
            if not los then
                -- 视线被挡：先绕到能看见玩家的位置（走 A*），不在墙后空放
                Room.EnemyMoveToward(cs, e, p.x, p.y, spd, dt)
                -- 露头就能打：别让绕位的几秒全耗在冷却上
                e.shootCd = math.min(e.shootCd, 0.3)
            elseif d > 320 then
                Room.EnemyMoveToward(cs, e, p.x, p.y, spd, dt)
            elseif d < 190 and d > 1 then
                -- 后退点：把玩家位置关于自己镜像，等于「往远离玩家的方向走」
                Room.EnemyMoveToward(cs, e, e.x - (p.x - e.x), e.y - (p.y - e.y), spd, dt)
            end
            e.shootCd = e.shootCd - dt
            if e.shootCd <= 0 and d < 560 and los then
                e.shootCd = 2.2

                e.attackAnim = 0.35   -- 播放「喷射」帧
                local a = math.atan(p.y - e.y, p.x - e.x)
                cs.bullets[#cs.bullets + 1] = {
                    x = e.x, y = e.y,
                    vx = math.cos(a) * 210, vy = math.sin(a) * 210,
                    r = 7, dmg = e.atk, life = 4.0, color = { 140, 230, 170 },
                }
            end
        elseif not bossCharging then
            -- 近战：隔着墙不算"到位"，继续绕路；只有看得见玩家才挥击
            if d > e.radius + p.radius + 2 or not los then
                Room.EnemyMoveToward(cs, e, p.x, p.y, spd, dt)
            end
            e.attackCd = e.attackCd - dt
            if d <= e.radius + p.radius + 6 and e.attackCd <= 0 and los then
                e.attackCd = 0.9
                Combat.DamagePlayer(cs, e.atk)
                ApplyEnemyDebuff(cs, e)
            end
            if e.id == "abscess" and not e.pusDone and e.hp < e.maxHp * 0.4 then
                e.pusDone = true
                AddHazard(cs, e.x, e.y, 54, 5, e.atk * 0.22, true, "pus")
                Fx.AddParticles(cs, e.x, e.y, { 190, 150, 100 }, 10)
            end
        end

        local ex, ey = Room.ResolveCircleWalls(cs, e.x, e.y, e.radius)
        e.x = Config.Clamp(ex, e.radius, WORLD_W - e.radius)
        e.y = Config.Clamp(ey, e.radius, WORLD_H - e.radius)

        if e.behavior == "golem" then
            e.stompCd = (e.stompCd or 4.0) - dt
            if e.stompCd <= 0 then
                e.stompCd = 5.0
                AddHazard(cs, e.x, e.y, 85, 4.0, e.atk * 0.42, true, "rot")
                Fx.AddRing(cs, e.x, e.y, 90, { 180, 130, 80 }, 0.3, 5)
                Fx.AddParticles(cs, e.x, e.y, { 160, 120, 80 }, 10)
            end
        elseif e.behavior == "colossus" then
            -- 衰竭疫域改成“技能”：开 3 秒 → 关 5~7 秒（狂暴后间隔更短、范围更大）
            -- 原来常驻，近战根本贴不上去；现在有明确的输出窗口
            local auraR = e.enraged and 220 or 180
            if (e.auraOn or 0) > 0 then
                e.auraOn = e.auraOn - dt
                e.decayCd = (e.decayCd or 0) - dt
                if e.decayCd <= 0 then
                    e.decayCd = 0.5
                    if Dist(e.x, e.y, p.x, p.y) < auraR then
                        Combat.DamagePlayer(cs, e.atk * 0.3)
                        p.hazardSlowTimer = 0.6
                    end
                end
            else
                -- 冷却只在疫域关闭期间走：之前开着的时候也在倒计时，
                -- 3 秒结束后只剩 2 秒间隔，看起来就像无缝覆盖
                e.auraCd = (e.auraCd or 4.0) - dt
                if e.auraCd <= 0 then
                    e.auraOn = 3.0
                    e.auraCd = e.enraged and 5.0 or 7.0
                    e.decayCd = 0
                    Fx.AddRing(cs, e.x, e.y, auraR, { 175, 115, 215 }, 0.45, 7)
                    AddText(cs, e.x, e.y - e.radius - 34, "衰竭疫域", { 205, 160, 255 }, 18)
                end
            end
            e.bossSkillCd = (e.bossSkillCd or 4.0) - dt
            if e.bossSkillCd <= 0 then
                e.bossSkillCd = e.enraged and 4.0 or 5.0
                cs.bullets[#cs.bullets + 1] = {
                    x = e.x, y = e.y, r = 0, maxR = 360, speed = 230,
                    dmg = e.atk * 1.2, hit = false, shock = true,
                    segCount = 72, segments = Room.MakeRingSegments(72),
                }
                -- 疫域开启期间不再额外铺一层地面腐液，避免两块地面叠成「无缝覆盖」
                if (e.auraOn or 0) <= 0 then
                    AddHazard(cs, e.x, e.y, 150, 3.0, e.atk * 0.3, true, "decay")
                end
            end
            if not e.enraged and e.hp < e.maxHp * 0.5 then
                e.enraged = true
                Fx.AddRing(cs, e.x, e.y, 200, { 160, 90, 200 }, 0.5, 10)
                S.toast.text = "瘟衰巨像进入狂暴"
                S.toast.t = 2.0
            end
            if not e.exploded and e.hp < e.maxHp * 0.3 then
                e.exploded = true
                AddHazard(cs, e.x, e.y, 200, 5.0, e.atk * 0.5, true, "decay")
                Fx.AddRing(cs, e.x, e.y, 220, { 200, 100, 200 }, 0.5, 10)
            end
        elseif e.behavior == "elite" then
            e.burstCd = e.burstCd - dt
            if e.burstCd <= 0 then
                e.burstCd = 4.5
                for k = 1, 8 do
                    local a = k / 8 * math.pi * 2
                    cs.bullets[#cs.bullets + 1] = {
                        x = e.x, y = e.y,
                        vx = math.cos(a) * 170, vy = math.sin(a) * 170,
                        r = 7, dmg = e.atk * 0.8, life = 3.0, color = { 180, 220, 110 },
                    }
                end
            end
        elseif e.behavior == "boss" then
            if not e.enraged and e.hp < e.maxHp * 0.5 then
                e.enraged = true
                S.toast.text = "高热疫魔进入狂暴"
                S.toast.t = 2.0
            end

            if e.chargeState == "telegraph" then
                e.chargeT = e.chargeT - dt
                if e.chargeT <= 0 then
                    e.chargeState = "dash"
                    e.chargeT = 0.32
                    e.chargeHit = false
                end
            elseif e.chargeState == "dash" then
                e.x = e.x + e.chargeDirX * 520 * dt
                e.y = e.y + e.chargeDirY * 520 * dt
                local cx2, cy2 = Room.ResolveCircleWalls(cs, e.x, e.y, e.radius)
                e.x = Config.Clamp(cx2, e.radius, WORLD_W - e.radius)
                e.y = Config.Clamp(cy2, e.radius, WORLD_H - e.radius)
                if not e.chargeHit and Dist(e.x, e.y, p.x, p.y) < e.radius + p.radius + 12 then
                    e.chargeHit = true
                    Combat.DamagePlayer(cs, e.atk * 2)
                    cs.shake = math.max(cs.shake, 10)
                end
                e.chargeT = e.chargeT - dt
                if e.chargeT <= 0 then
                    e.chargeState = nil
                    e.chargeCd = 7.0
                end
            else
                e.chargeCd = e.chargeCd - dt
                if e.chargeCd <= 0 and d > 120 then
                    e.chargeState = "telegraph"
                    e.chargeT = 0.7
                    e.chargeDirX = (p.x - e.x) / math.max(1, d)
                    e.chargeDirY = (p.y - e.y) / math.max(1, d)
                end

                e.bossSkillCd = e.bossSkillCd - dt
                if e.bossSkillCd <= 0 and los then
                    e.bossSkillCd = 4.2
                    local baseAngle = math.atan(p.y - e.y, p.x - e.x)
                    for k = -2, 2 do
                        local ang = baseAngle + k * 0.18
                        cs.bullets[#cs.bullets + 1] = {
                            x = e.x, y = e.y,
                            vx = math.cos(ang) * 230, vy = math.sin(ang) * 230,
                            r = 8, dmg = e.atk * 0.7, life = 4.0,
                            color = { 255, 120, 90 },
                        }
                    end
                end

                if not e.summoned1 and e.hp < e.maxHp * 0.66 then
                    e.summoned1 = true
                    Combat.SummonMinions(cs, e, 2)
                end
                if not e.summoned2 and e.hp < e.maxHp * 0.33 then
                    e.summoned2 = true
                    Combat.SummonMinions(cs, e, 2)
                end
            end

            e.burstCd = e.burstCd - dt
            if e.burstCd <= 0 then
                e.burstCd = e.enraged and 3.6 or 5.2
                cs.bullets[#cs.bullets + 1] = {
                    x = e.x, y = e.y, r = 0, maxR = 420, speed = 240,
                    dmg = e.atk * 1.5, hit = false, shock = true,
                    segCount = 72, segments = Room.MakeRingSegments(72),
                }
            end
        end
    end

    -- 简单分离，避免完全重叠
    for i = 1, #cs.enemies do
        local a = cs.enemies[i]
        for j = i + 1, #cs.enemies do
            local b = cs.enemies[j]
            local d = Dist(a.x, a.y, b.x, b.y)
            local minD = a.radius + b.radius
            if d > 0 and d < minD then
                local push = (minD - d) / 2
                local nx = (b.x - a.x) / d
                local ny = (b.y - a.y) / d
                a.x = a.x - nx * push
                a.y = a.y - ny * push
                b.x = b.x + nx * push
                b.y = b.y + ny * push
            end
        end
    end
end

-- 导出
M.SlowEnemy = SlowEnemy
M.NearestEnemy = NearestEnemy
M.NearestEnemyTo = NearestEnemyTo
M.SpawnEnemy = SpawnEnemy
M.SpawnTestEnemy = SpawnTestEnemy
M.SpawnWave = SpawnWave
M.SummonMinions = SummonMinions
M.ApplyEnemyDebuff = ApplyEnemyDebuff
M.AddHazard = AddHazard
M.UpdateEnemies = UpdateEnemies

return M
