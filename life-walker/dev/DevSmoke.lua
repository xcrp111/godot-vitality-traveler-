-- DevSmoke.lua — 拆分后的冒烟测试：把平时不容易触发到的路径都跑一遍
-- 技能 / 普攻 / 伤害 / 击杀 / 输入 / 面板 / 瞄准 / 道具
local Config = require "Config"
local Save = require "Save"
local S = require "State"
local UI = require "UI"
local Run = require "Run"
local Combat = require "Combat"

local frame = 0
local fails = 0

local function guard(tag, fn)
    local ok, err = xpcall(fn, function(e)
        return tostring(e) .. "\n" .. debug.traceback("", 2)
    end)
    if not ok then
        fails = fails + 1
        if fails <= 12 then print("SMOKE FAIL [" .. tag .. "]: " .. tostring(err)) end
    end
    return ok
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
    S.ctx = nvgCreate(1)
    S.font = nvgCreateFont(S.ctx, "sans", "Fonts/MiSans-Game.ttf")
    math.randomseed(7)
    S.data = Save.Load()
    Save.SetClassLevel(S.data, 10)
    Run.Start(1)
    local cs = Combat.Start(S.run, "standard", 3)
    S.screen = "combat"
    Combat.SpawnWave(cs, { minion = 3, elite = 1 })
    cs.player.hp = cs.player.maxHp
    SubscribeToEvent(S.ctx, "NanoVGRender", "HandleRender")
    SubscribeToEvent("Update", "HandleUpdate")
end

local step = 0
function HandleUpdate(eventType, eventData)
    local dt = eventData["TimeStep"]:GetFloat()
    frame = frame + 1
    local cs = S.combat
    if not cs then return end
    guard("Update", function() Combat.Update(dt) end)

    -- 每 30 帧做一组动作
    if frame % 30 == 0 then
        step = step + 1
        local p = cs.player
        local target = cs.enemies[1]
        if step % 7 == 1 then
            guard("BasicAttack", function() Combat.BasicAttack(cs) end)
        elseif step % 7 == 2 and target then
            guard("TrueDamage", function() Combat.TrueDamage(cs, target, 5, "smoke") end)
            guard("ArcHitAt", function()
                Combat.ArcHitAt(cs, target.x, target.y, 0, 120, math.rad(120), 1.0, true, 2)
            end)
        elseif step % 7 == 3 then
            -- 清冷却后强制放技能：覆盖四个职业的技能分支
            cs.lastCd = {}
            cs.readyAt = {}
            guard("CastSkill1", function() Combat.CastSkill(1) end)
            guard("CastSkill2", function() Combat.CastSkill(2) end)
            guard("SpearBasic", function() Combat.SpearBasicAttack(cs) end)
            guard("RangerBasic", function() Combat.RangerBasicAttack(cs) end)
            guard("MageBasic", function() Combat.MageBasicAttack(cs) end)
            guard("SpearCast", function() Combat.SpearCastSkill(1) end)
            guard("RangerCast", function() Combat.RangerCastSkill(1) end)
            guard("MageCast", function() Combat.MageCastSkill(1) end)
        elseif step % 7 == 4 and target then
            guard("HitEnemy", function() Combat.HitEnemy(cs, target, 99999, true, false, false, "smoke") end)
        elseif step % 7 == 5 then
            guard("DamagePlayer", function() Combat.DamagePlayer(cs, 4) end)
            guard("JoystickPointer", function()
                Combat.JoystickPointer("down", 140, 578, 1)
                Combat.JoystickPointer("move", 200, 540, 1)
                Combat.JoystickPointer("up", 200, 540, 1)
            end)
            guard("AimPointer", function()
                Combat.AimPointer("down", 40, 0, 2)
                Combat.AimPointer("move", 80, 10, 2)
                Combat.AimPointer("up", 80, 10, 2)
            end)
        elseif step % 7 == 6 then
            guard("UseItem", function() Combat.UseItemAt(1); Combat.UseItem() end)
            guard("BuffPanel", function()
                cs.showBuffs = true
                cs.statusPanel = { page = 1, detail = nil }
            end)
        else
            cs.showBuffs = false
            guard("TraceBurst", function() Combat.TraceBurst(cs) end)
            guard("SpawnWave", function() Combat.SpawnWave(cs, { minion = 1 }) end)
        end
        p.hp = p.maxHp
    end
end

function HandleRender(eventType, eventData)
    if not S.ctx then return end
    nvgBeginFrame(S.ctx, graphics:GetWidth(), graphics:GetHeight(), S.dpr)
    S.regions = {}
    UI.BeginDesign()
    guard("Draw", function() Combat.Draw() end)
    UI.EndDesign()
    nvgEndFrame(S.ctx)
end
