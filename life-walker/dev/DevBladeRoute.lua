-- DevBladeRoute.lua — 剑客「路线B·残刃流转」回归
-- 剑痕（敌人负面）→ 爆痕 → 残刃（玩家资源）→ 强化技能与普攻
local Config = require "Config"
local Save = require "Save"
local S = require "State"
local Run = require "Run"
local Combat = require "Combat"
local VirtualControls = require "urhox-libs.UI.VirtualControls"

local fails = 0
local function check(name, cond, detail)
    if cond then
        print("[Blade] OK   " .. name)
    else
        fails = fails + 1
        print("[Blade] FAIL " .. name .. (detail and (" — " .. tostring(detail)) or ""))
    end
end

local cs, p, foe

local function SpawnFoe(x, y)
    Combat.SpawnWave(cs, { minion = 1 })
    local e = cs.enemies[#cs.enemies]
    e.x, e.y = x or (p.x + 40), y or p.y
    e.hp, e.maxHp = 99999, 99999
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
    math.randomseed(7)

    S.data = Save.Load()
    Save.SetClass(S.data, "swordsman")
    Save.SetClassLevel(S.data, 10)
    check("存档写入路线B", Save.SetRoute(S.data, "B") == true)
    check("读回路线B", Save.Route(S.data) == "B", Save.Route(S.data))

    -- 路线过滤（配置层）
    check("B池含残刃轻击", Config.BuffInRoute({ id = "sw_rb_basic" }, "B") == true)
    check("A池排除残刃轻击", Config.BuffInRoute({ id = "sw_rb_basic" }, "A") == false)
    check("A池含利刃打磨", Config.BuffInRoute({ id = "sw_w_sharpen" }, "A") == true)
    check("B池排除利刃打磨", Config.BuffInRoute({ id = "sw_w_sharpen" }, "B") == false)
    check("B池含通用疾行突袭", Config.BuffInRoute({ id = "sw_w_dashcd" }, "B") == true)
    check("B池含B可用无尽剑舞", Config.BuffInRoute({ id = "sw_g_endless" }, "B") == true)

    Run.Start(1, true)
    local run = S.run
    p = run.player
    check("玩家路线 = B", p.route == "B", p.route)

    cs = Combat.Start(run, "standard", 1)
    run.loadout = { 1, 2, 3, 4, 5, 6 }
    cs.enemies = {}
    cs.walls = {}
    cs.waves = { {} }
    cs.waveIndex = 1
    S.screen = "combat"
    p.maxHp = 99999
    p.hp = 99999

    -- 1) 普攻打上剑痕，且不产生挫裂
    foe = SpawnFoe(p.x + 40, p.y)
    Combat.ManualAttack()
    Combat.Update(0.016)
    check("普攻挂剑痕", (foe.trace or 0) >= 1, foe.trace)
    check("路线B 不施加挫裂", (foe.crack or 0) == 0, foe.crack)

    -- 2) 技能（旋刃横斩自带 1 层负面）在路线B 变成剑痕
    p.cooldowns = {}
    Combat.CastSkill(4)
    Combat.Update(0.016)
    check("技能施加剑痕而非挫裂", (foe.trace or 0) >= 2 and (foe.crack or 0) == 0,
        tostring(foe.trace) .. "/" .. tostring(foe.crack))

    -- 3) 爆痕：消耗剑痕 → 残刃（6 层 × 0.6 = 3）
    foe.trace = 6
    foe.traceTimer = 4
    p.blade = 0
    p.bladeFrac = 0
    cs.traceBurstCd = 0
    Combat.TraceBurst(cs)
    check("爆痕清空剑痕", (foe.trace or 0) == 0, foe.trace)
    check("爆痕转出 3 层残刃", (p.blade or 0) == 3, p.blade)

    -- 4) 三段斩消耗 1 层残刃，本次技能吃 3 层加成
    p.cooldowns = {}
    Combat.CastSkill(1)
    check("技能吃到 3 层残刃加成", (cs.bladeBonus or 0) == 3, cs.bladeBonus)
    check("消耗 1 层残刃", (p.blade or 0) == 2, p.blade)

    -- 5) 旋刃横斩：消耗全部残刃，范围随层数扩大
    p.blade = 4
    p.cooldowns = {}
    Combat.CastSkill(4)
    check("旋刃清空残刃", (p.blade or 0) == 0, p.blade)
    check("旋刃范围加成", (cs.bladeSpinRange or 0) > 0, cs.bladeSpinRange)

    -- 6) 剑心护体：开启瞬间 +2 残刃
    p.blade = 1
    p.cooldowns = {}
    Combat.CastSkill(3)
    check("剑心护体 +2 残刃", (p.blade or 0) == 3, p.blade)

    -- 7) 断锋换势：满层释放技能 → 清空并进入爆发窗口
    p.flags.bladeBreak = 1
    p.blade = 5
    p.cooldowns = {}
    Combat.CastSkill(2)
    check("断锋换势触发", (cs.bladeBreakTimer or 0) > 0, cs.bladeBreakTimer)
    check("断锋清空残刃", (p.blade or 0) == 0, p.blade)

    -- 8) 转刃高效：爆痕转化 1:0.8 且额外 +1 剑意
    p.flags.bladeBreak = 0
    p.flags.convertRate = 0.2
    p.flags.convertIntent = 1
    foe.trace = 5
    foe.traceTimer = 4
    p.blade = 0
    p.bladeFrac = 0
    p.intent = 0
    cs.traceBurstCd = 0
    Combat.TraceBurst(cs)
    check("转刃高效转出 4 层", (p.blade or 0) == 4, p.blade)
    check("转化额外 +1 剑意", (p.intent or 0) == 1, p.intent)

    -- 9) 残刃轻击：每层 -3% 冷却
    p.flags.bladeCdPer = 0.03
    p.blade = 5
    local base = Config.SkillByID(1).cd
    local cd = Combat.SkillCooldown(cs, 1)
    check("残刃减冷却", cd < base, string.format("cd=%.2f base=%.2f", cd, base))

    print(string.format("[Blade] done, fails=%d", fails))
end

local frame = 0

function Update(dt)
    frame = frame + 1
    if not cs then return end
    if #cs.enemies == 0 or (frame % 25 == 0 and #cs.enemies < 6) then
        Combat.SpawnWave(cs, { minion = 3 })
        for _, e in ipairs(cs.enemies) do
            if e.hp > 40 then e.hp = 30 e.maxHp = 30 end
        end
    end
    if frame % 8 == 0 then Combat.ManualAttack() end
    Combat.Update(dt)
    if cs.player then cs.player.hp = cs.player.maxHp end
end
