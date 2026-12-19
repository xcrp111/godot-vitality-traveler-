-- DevBiomeView.lua — 逐群系截图：验证环境章节的底图 / 碰撞 / 障碍
local Config = require "Config"
local Save = require "Save"
local S = require "State"
local UI = require "UI"
local Run = require "Run"
local Combat = require "Combat"

local frame = 0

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
    math.randomseed(11)
    S.data = Save.Load()
    Save.SetClassLevel(S.data, 10)
    Run.Start(1)
    local biome = "forest" -- 由临时脚本替换
    local cs = Combat.Start(S.run, "standard", 1, biome)
    S.screen = "combat"
    Combat.SpawnWave(cs, { minion = 3, elite = 1 })
    cs.player.hp = cs.player.maxHp
    SubscribeToEvent(S.ctx, "NanoVGRender", "HandleRender")
    SubscribeToEvent("Update", "HandleUpdate")
end

function HandleUpdate(eventType, eventData)
    local dt = eventData["TimeStep"]:GetFloat()
    frame = frame + 1
    local cs = S.combat
    if not cs then return end
    local ok, err = xpcall(function() Combat.Update(dt) end, function(e) return e .. "\n" .. debug.traceback("", 2) end)
    if not ok then print("UPDATE ERR: " .. tostring(err)) end
end

function HandleRender()
    nvgBeginFrame(S.ctx, graphics:GetWidth(), graphics:GetHeight(), S.dpr)
    S.regions = {}
    UI.BeginDesign()
    local ok, err = xpcall(Combat.Draw, function(e) return tostring(e) .. "\n" .. debug.traceback("", 2) end)
    if not ok then print("DRAW ERR: " .. tostring(err)) end
    UI.EndDesign()
    nvgEndFrame(S.ctx)
end
