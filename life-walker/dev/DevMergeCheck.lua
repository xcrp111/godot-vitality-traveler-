-- DevMergeCheck.lua — 合并后流程检查：层卡三选一 → 开局 → 机遇事件
local Config = require "Config"
local Save = require "Save"
local S = require "State"
local UI = require "UI"
local Run = require "Run"
local Screens = require "Screens"
local LevelCards = require "LevelCards"

local frame = 0
local phase = 0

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
    math.randomseed(5)
    S.data = Save.Load()
    Save.SetClassLevel(S.data, 10)
    Config.SetClass("swordsman")
    S.screen = "menu"
    LevelCards.Open(5)
    SubscribeToEvent(S.ctx, "NanoVGRender", "HandleRender")
    SubscribeToEvent("Update", "HandleUpdate")
end

local function guard(tag, fn)
    local ok, err = xpcall(fn, function(e) return tostring(e) .. "\n" .. debug.traceback("", 2) end)
    if not ok then print("MERGE CHECK FAIL [" .. tag .. "]: " .. tostring(err)) end
    return ok
end

function HandleUpdate(eventType, eventData)
    frame = frame + 1
    if frame == 40 and phase == 0 then
        phase = 1
        guard("Choose", function()
            LevelCards.Choose(1)
        end)
        print("[MERGE] after Choose: run=" .. tostring(S.run ~= nil) .. " screen=" .. tostring(S.screen)
            .. " rows=" .. tostring(S.run and S.run.rows) .. " bias=" .. tostring(S.run and S.run.bias))
    elseif frame == 70 and phase == 1 then
        phase = 2
        guard("OpenEvent", function() Run.OpenEvent() end)
        print("[MERGE] after OpenEvent: screen=" .. tostring(S.screen) .. " title=" .. tostring(S.run and S.run.event and S.run.event.title))
    elseif frame == 100 and phase == 2 then
        phase = 3
        guard("ChooseEvent", function() Run.ChooseEvent(1) end)
        print("[MERGE] after ChooseEvent: result=" .. tostring(S.run and S.run.event and S.run.event.result):sub(1, 40)
            .. " silver=" .. tostring(S.run and S.run.silver))
    end
end

function HandleRender()
    nvgBeginFrame(S.ctx, graphics:GetWidth(), graphics:GetHeight(), S.dpr)
    S.regions = {}
    UI.BeginDesign()
    if phase == 0 then
        guard("DrawCards", function() LevelCards.Draw() end)
    elseif S.screen == "event" then
        guard("DrawEvent", function() Screens.DrawEvent() end)
    elseif S.screen == "map" then
        guard("DrawMap", function() Screens.DrawMap() end)
    end
    UI.EndDesign()
    nvgEndFrame(S.ctx)
end
