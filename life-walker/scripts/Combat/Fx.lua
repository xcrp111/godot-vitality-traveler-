-- Combat/Fx.lua — 由 Combat.lua 拆分而来（纯搬家，逻辑未改）
-- 依赖由 Combat.lua 的 AttachModules 注入。
local M = {}


local Combat, AddText, CrackCap, DebuffCap, Dist, EffectArt, F, IsBladeRoute, IsSpear, Opt, SwordFx

---@param d table
function M.Attach(d)
    Combat = d.Combat
    AddText = d.AddText
    CrackCap = d.CrackCap
    DebuffCap = d.DebuffCap
    Dist = d.Dist
    EffectArt = d.EffectArt
    F = d.F
    IsBladeRoute = d.IsBladeRoute
    IsSpear = d.IsSpear
    Opt = d.Opt
    SwordFx = d.SwordFx
end

local DmgText, AddParticles, AddSlash, AddRing, AddTrail, AddTelegraph, AddBolt, SpawnFxLite, AddTrace, AddCrack, AddStagger, AddHunt, SpawnFx, SpawnProj

DmgText = function(cs, x, y, text, color, size, crit)
    local mode = Opt("damageText", "full")
    if mode == "off" then return end
    if mode == "simple" then
        local c = color
        if crit then c = color end
        AddText(cs, x, y, text, { c[1], c[2], c[3], 190 }, math.floor((size or 18) * 0.75))
    else
        AddText(cs, x, y, text, color, size)
    end
end

AddParticles = function(cs, x, y, color, count)
    if Opt("lowQuality", false) then count = math.max(1, math.floor(count * 0.35)) end
    for i = 1, count do
        local a = math.random() * math.pi * 2
        local sp = 40 + math.random() * 160
        cs.effects[#cs.effects + 1] = {
            x = x, y = y, vx = math.cos(a) * sp, vy = math.sin(a) * sp,
            r = 2 + math.random() * 4, color = color, t = 0, life = 0.35 + math.random() * 0.35,
        }
    end
end

AddSlash = function(cs, x, y, facing, range, arc, color, width)
    cs.slashes = cs.slashes or {}
    cs.slashes[#cs.slashes + 1] = {
        x = x, y = y, facing = facing, range = range, arc = arc,
        t = 0, life = 0.20, color = color or { 210, 238, 255 }, width = width or 6,
    }
end

AddRing = function(cs, x, y, maxR, color, life, width)
    cs.rings = cs.rings or {}
    cs.rings[#cs.rings + 1] = {
        x = x, y = y, maxR = maxR, t = 0, life = life or 0.32,
        color = color or { 160, 225, 255 }, width = width or 5,
    }
end

AddTrail = function(cs, x, y, color, radius)
    if Opt("lowQuality", false) then return end
    cs.trails = cs.trails or {}
    cs.trails[#cs.trails + 1] = {
        x = x, y = y, t = 0, life = 0.22, color = color or { 120, 200, 255 },
        r = radius or 13,
    }
end

AddTelegraph = function(cs, o)
    cs.telegraphs = cs.telegraphs or {}
    o.t = 0
    o.life = o.life or 0.42
    o.color = o.color or { 170, 225, 255 }
    cs.telegraphs[#cs.telegraphs + 1] = o
end

AddBolt = function(cs, x1, y1, x2, y2, color, life)
    cs.bolts = cs.bolts or {}
    local d = Dist(x1, y1, x2, y2)
    if d < 1 then return end
    local nx, ny = -(y2 - y1) / d, (x2 - x1) / d
    local seg = math.max(3, math.floor(d / 26))
    local pts = {}
    for i = 0, seg do
        local k = i / seg
        local jitter = 0
        if i > 0 and i < seg then jitter = (math.random() - 0.5) * math.min(26, d * 0.28) end
        pts[#pts + 1] = {
            x = x1 + (x2 - x1) * k + nx * jitter,
            y = y1 + (y2 - y1) * k + ny * jitter,
        }
    end
    cs.bolts[#cs.bolts + 1] = {
        pts = pts, t = 0, life = life or 0.2,
        color = color or { 255, 235, 140 },
    }
end

local fxLast_ = {}

SpawnFxLite = function(cs, id, x, y, opts)
    if not cs or not EffectArt.Def(id) then return end
    opts = opts or {}
    local now = cs.time or 0
    local gap = opts.gap or 0.12
    if now - (fxLast_[id] or -999) < gap then return end
    fxLast_[id] = now
    cs.fx = cs.fx or {}
    cs.fx[#cs.fx + 1] = {
        id = id, x = x, y = y, t = 0,
        dur = opts.life or EffectArt.Duration(id),
        delay = 0, rot = opts.rot, scale = opts.scale, alpha = opts.alpha,
    }
end

local TRACE_CAP = 8

AddTrace = function(cs, e, n)
    if n <= 0 then return end
    local before = e.trace or 0
    e.trace = math.min(TRACE_CAP, before + n)
    -- 锋刃留存：剑痕自然衰减更慢
    e.traceTimer = (F(cs.player, "edgeKeep") > 0) and 5.0 or 4.0
    if e.trace > before then
        AddText(cs, e.x, e.y - (e.radius or 14) - 34,
            "剑痕 " .. e.trace, { 150, 235, 255 }, 15)
        SwordFx.Spawn(cs, "crack", e.x, e.y, { scale = 0.6 })
        e.traceFlash = 0.18
    end
end

AddCrack = function(cs, e, n)
    if F(cs.player, "chainSymbiosis") > 0 then return end -- 原生挫裂被封印
    -- 路线B（残刃流转）不产生挫裂：所有"施加挫裂"改挂剑痕
    if IsBladeRoute(cs.player) then AddTrace(cs, e, n) return end
    local before = e.crack or 0
    e.crack = math.min(CrackCap(cs), before + n)
    e.crackTimer = 4.0
    if before > 0 and e.crack > before then
        SwordFx.Spawn(cs, "crack_refresh", e.x, e.y, { scale = 0.7, gap = 0.25 })
    end
    if e.crack > before then
        -- 挫裂：碎片粒子 + 飘字 + 橙色冲击环 + 目标短暂高亮，触发看得见
        AddParticles(cs, e.x, e.y, { 255, 170, 90 }, 4)
        AddText(cs, e.x, e.y - (e.radius or 14) - 34,
            "挫裂 " .. e.crack, { 255, 178, 96 }, 15)
        AddRing(cs, e.x, e.y, (e.radius or 14) + 16, { 255, 170, 90 }, 0.22, 3)
        e.crackFlash = 0.18
        SwordFx.Spawn(cs, "crack", e.x, e.y, { scale = 0.7 })
        if e.crack >= CrackCap(cs) then
            SwordFx.Spawn(cs, "crack_cap", e.x, e.y, { scale = 0.9, gap = 0.4 })
        elseif n >= 2 then
            SwordFx.Spawn(cs, "crack_spread", e.x, e.y, { scale = 0.8, gap = 0.3 })
        end
        -- 剑痕引风：挫裂叠到 4 层 → 移速 / 前摇增益（内置 4 秒冷却）
        local pp = cs.player
        if F(pp, "crackRush") > 0 and e.crack >= 4 and (cs.crackRushCd or 0) <= 0 then
            cs.crackRushTimer = 2.5
            cs.crackRushCd = 4.0
            AddText(cs, pp.x, pp.y - 62, "剑痕引风", { 150, 235, 210 }, 16)
            SwordFx.Spawn(cs, "sk_guard_edge", pp.x, pp.y, { scale = 0.8, gap = 0.3 })
        end
    end
end

AddStagger = function(cs, e, n)
    local p = cs.player
    local before = e.stagger or 0
    e.stagger = math.min(DebuffCap(p, "stagger"), before + n)
    if IsSpear() then
        e.staggerTimer = 3.0 + F(p, "staggerDur")
    else
        e.staggerTimer = F(p, "staggerShort") > 0 and 2.0 or 4.0
    end
    if e.stagger > before then
        AddParticles(cs, e.x, e.y, { 130, 215, 255 }, 2)
        SwordFx.Spawn(cs, "stagger", e.x, e.y, { scale = 0.7 })
        if e.stagger >= DebuffCap(p, "stagger") then
            SwordFx.Spawn(cs, "stagger_cap", e.x, e.y, { scale = 0.85, gap = 0.4 })
        end
    end
end

AddHunt = function(cs, e, n)
    local p = cs.player
    local before = e.hunt or 0
    e.hunt = math.min(DebuffCap(p, "hunt"), before + n)
    e.huntTimer = 6.0 * (1 - math.min(0.5, F(p, "huntDurMul")))
    if before > 0 and e.hunt > before then
        SwordFx.Spawn(cs, "hunt_refresh", e.x, e.y, { scale = 0.7, gap = 0.3 })
    end
    if e.hunt > before then
        AddParticles(cs, e.x, e.y, { 195, 150, 255 }, 2)
        SwordFx.Spawn(cs, "hunt", e.x, e.y, { scale = 0.7 })
        if e.hunt >= 2 then
            SwordFx.Spawn(cs, "hunt_mark", e.x, e.y, { scale = 0.8, gap = 0.4 })
        end
        if (e.crack or 0) > 0 and (e.stagger or 0) > 0 and e.hunt >= 1 then
            SwordFx.Spawn(cs, "debuff_all", e.x, e.y, { scale = 0.8, gap = 0.5 })
        end
    end
end

SpawnFx = function(cs, id, x, y, opts)
    if not id or not EffectArt.Def(id) then return end
    opts = opts or {}
    cs.fx = cs.fx or {}
    cs.fx[#cs.fx + 1] = {
        id = id, x = x, y = y, t = 0,
        dur = opts.life or EffectArt.Duration(id),
        delay = opts.delay or 0,
        rot = opts.rot, scale = opts.scale, alpha = opts.alpha,
    }
end

SpawnProj = function(cs, o)
    cs.projs[#cs.projs + 1] = {
        x = o.x, y = o.y, vx = o.vx, vy = o.vy,
        r = o.r or 9, life = o.life or 2.0,
        dmg = o.dmg, isSkill = o.isSkill,
        pierce = o.pierce or 0, hit = {},
        kind = o.kind or "arrow",
        element = o.element, skill = o.skill,
        hunt = o.hunt or 0, slow = o.slow,
        combo = o.combo, crit = o.crit,
        aoe = o.aoe, aoePct = o.aoePct,
        color = o.color or { 235, 245, 255 },
        len = o.len,
        fx = o.fx, fxImpact = o.fxImpact, fxScale = o.fxScale,
        splash = o.splash, splashPct = o.splashPct,
        lifesteal = o.lifesteal,
        boom = o.boom,
        execute = o.execute,
        stagger = o.stagger,
    }
end

-- 导出
M.DmgText = DmgText
M.AddParticles = AddParticles
M.AddSlash = AddSlash
M.AddRing = AddRing
M.AddTrail = AddTrail
M.AddTelegraph = AddTelegraph
M.AddBolt = AddBolt
M.fxLast_ = fxLast_
M.SpawnFxLite = SpawnFxLite
M.TRACE_CAP = TRACE_CAP
M.AddTrace = AddTrace
M.AddCrack = AddCrack
M.AddStagger = AddStagger
M.AddHunt = AddHunt
M.SpawnFx = SpawnFx
M.SpawnProj = SpawnProj

return M
