-- DevClickFlow.lua — 复现主界面点 选关→开始第N关→选卡 的点击链路
local Config = require "Config"
local Save = require "Save"
local S = require "State"
local UI = require "UI"
local Menu = require "Menu"
local SceneUI = require "SceneUI"
local LevelCards = require "LevelCards"

local frame = 0
local step = 0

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
    math.randomseed(3)
    S.data = Save.Load()
    Save.SetClassLevel(S.data, 10)
    Config.SetClass(Save.ActiveClass(S.data))
    S.screen = "menu"
    S.panelMode = "levels"
    SceneUI.Init()
    SubscribeToEvent(S.ctx, "NanoVGRender", "HandleRender")
    SubscribeToEvent("Update", "HandleUpdate")
end

local function clickId(id)
    for i = #S.regions, 1, -1 do
        local r = S.regions[i]
        if r.id == id then
            local cx, cy = r.x + r.w / 2, r.y + r.h / 2
            local ok, err = xpcall(function()
                UI.PointerDown(cx, cy, 0)
                UI.PointerUp(cx, cy)
            end, function(e) return tostring(e) .. "\n" .. debug.traceback("", 2) end)
            print("[CLK] click " .. id .. " ok=" .. tostring(ok) .. " " .. (ok and "" or tostring(err)))
            return ok
        end
    end
    print("[CLK] region not found: " .. id)
    return false
end

function HandleUpdate(eventType, eventData)
    frame = frame + 1
    if frame == 6 and step == 0 then
        step = 1
        clickId("panel_start")
        print("[CLK] after panel_start: panelMode=" .. tostring(S.panelMode)
            .. " levelCards=" .. tostring(S.levelCards ~= nil))
    elseif frame == 16 and step == 1 then
        step = 2
        local ids = {}
        for _, r in ipairs(S.regions) do ids[#ids + 1] = r.id end
        print("[CLK] regions now: " .. table.concat(ids, ","))
        clickId("levelcard_1")
        print("[CLK] after card: screen=" .. tostring(S.screen)
            .. " run=" .. tostring(S.run ~= nil) .. " levelCards=" .. tostring(S.levelCards ~= nil)
            .. " panelMode=" .. tostring(S.panelMode))
    end
end

function HandleRender()
    nvgBeginFrame(S.ctx, graphics:GetWidth(), graphics:GetHeight(), S.dpr)
    S.regions = {}
    UI.BeginDesign()
    UI.FillScreen(S.col.bg)
    if S.screen == "menu" then
        if S.levelCards then
            LevelCards.Draw()
        elseif S.panelMode then
            SceneUI.DrawPanelBg()
            if S.panelMode == "levels" then Menu.DrawLevels() else Menu.DrawCharacter() end
            SceneUI.DrawPanelBack()
        else
            SceneUI.Draw()
        end
    elseif S.screen == "map" then
        require("Screens").DrawMap()
    end
    UI.EndDesign()
    nvgEndFrame(S.ctx)
end
