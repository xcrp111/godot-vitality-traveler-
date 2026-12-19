-- DevRouteABuffs.lua — 剑客路线A 补充强化回归：剑痕引风 / 慢蚀锋骨 / 血痕寻隙
local Config = require "Config"
local Save = require "Save"
local S = require "State"
local Run = require "Run"
local Combat = require "Combat"
local VirtualControls = require "urhox-libs.UI.VirtualControls"

local fails = 0
local function check(name, cond, detail)
    if cond then
        print("[RouteA] OK   " .. name)
    else
        fails = fails + 1
        print("[RouteA] FAIL " .. name .. (detail and (" — " .. tostring(detail)) or ""))
    end
end

local cs, p

local function AddFoe(x, y, hp)
    Combat.SpawnWave(cs, { minion = 1 })
    local e = cs.enemies[#cs.enemies]
    e.x, e.y = x, y
    e.hp = hp or 9999
    e.maxHp = e.hp
    return e
end

function Start()
    local dpr = graphics:GetDPR()
    if not dpr or dpr <= 0 then dpr = 1 end
    S.dpr = dpr
    S.W = graphics:GetWidth() / dpr
    S.H = graphics:GetHeight() / dpr
    S.scale = math.min(S.W / Config.DESIGN_W, S.H / Config.DESIGN_H)
    S.offX = (S.W - Config.DESIGN_W * S.scale) / 2
    S.offY = (S.H - Config.DESIGN_H * S.scale) / 2
    VirtualControls.Initialize(Config.DESIGN_W, Config.DESIGN_H)
    math.randomseed(13)

    S.data = Save.Load()
    Save.SetClass(S.data, "swordsman")
    Save.SetClassLevel(S.data, 10)
    Save.SetRoute(S.data, "A")

    -- 池：三条新强化只在路线A出现
    check("A池含剑痕引风", Config.BuffInRoute({ id = "sw_ra_wind" }, "A") == true)
    check("A池含慢蚀锋骨", Config.BuffInRoute({ id = "sw_ra_slow" }, "A") == true)
    check("A池含血痕寻隙", Config.BuffInRoute({ id = "sw_ra_splash" }, "A") == true)
    check("B池排除剑痕引风", Config.BuffInRoute({ id = "sw_ra_wind" }, "B") == false)
    check("B池排除血痕寻隙", Config.BuffInRoute({ id = "sw_ra_splash" }, "B") == false)

    Run.Start(1, true)
    local run = S.run
    p = run.player
    check("玩家路线 = A", p.route == "A", p.route)

    cs = Combat.Start(run, "standard", 1)
    run.loadout = { 1, 2, 3, 4, 5, 6 }
    cs.enemies = {}
    cs.walls = {}
    cs.waves = { {} }
    cs.waveIndex = 1
    S.screen = "combat"
    p.maxHp = 99999
    p.hp = 99999

    -- ---- 剑痕引风：挫裂叠到 4 层触发 ----
    p.flags.crackRush = 1
    local foe = AddFoe(p.x + 40, p.y, 99999)
    cs.crackRushCd = 0
    cs.crackRushTimer = 0
    for _ = 1, 4 do
        p.cooldowns = {}
        Combat.CastSkill(4)
        -- 旋刃横斩是即时结算，这里等一帧由 Update 推进
        Combat.Update(0.016)
    end
    check("挫裂叠到 4 层", (foe.crack or 0) >= 4, foe.crack)
    check("剑痕引风触发", (cs.crackRushTimer or 0) > 0, cs.crackRushTimer)

    -- ---- 慢蚀锋骨：上限 -1 + 计时结束保底 1 层 ----
    p.flags.crackSlow = 1
    p.flags.crackCapDown = 1
    local f2 = AddFoe(p.x + 60, p.y, 99999)
    p.cooldowns = {}
    Combat.CastSkill(4)
    Combat.Update(0.016)
    for _ = 1, 8 do
        p.cooldowns = {}
        Combat.CastSkill(4)
        Combat.Update(0.016)
    end
    check("挫裂上限压到 4", (f2.crack or 0) <= 4, f2.crack)
    f2.crack = 3
    f2.crackTimer = 0.05
    Combat.Update(0.2)
    check("计时结束只掉 1 层", (f2.crack or 0) == 2, f2.crack)
    f2.crack = 1
    f2.crackTimer = 0.05
    Combat.Update(0.2)
    check("保底 1 层不清空", (f2.crack or 0) == 1, f2.crack)

    -- ---- 血痕寻隙：击杀溅射 ----
    p.flags.crackSplash = 1
    local victim = AddFoe(p.x + 200, p.y, 10)
    local neighbour = AddFoe(p.x + 260, p.y, 99999)
    victim.crack = 4
    neighbour.crack = 0
    neighbour.crackTimer = 0
    Combat.KillEnemy(cs, victim)
    check("击杀溅射挫裂", (neighbour.crack or 0) >= 2, neighbour.crack)

    print(string.format("[RouteA] done, fails=%d", fails))
end

function Update(dt)
    if not cs then return end
    Combat.Update(dt)
    if cs.player then cs.player.hp = cs.player.maxHp end
end
