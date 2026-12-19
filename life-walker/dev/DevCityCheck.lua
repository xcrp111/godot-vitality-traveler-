-- DevCityCheck.lua — 主界面场景（新碰撞/遮挡/轮廓）渲染检查
local Config = require "Config"
local Save = require "Save"
local S = require "State"
local UI = require "UI"
local SceneUI = require "SceneUI"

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
    S.data = Save.Load()
    Save.SetClassLevel(S.data, 10)
    Config.SetClass(Save.ActiveClass(S.data))
    S.screen = "menu"
    S.panelMode = nil
    SceneUI.Init()
    SubscribeToEvent(S.ctx, "NanoVGRender", "HandleRender")
    SubscribeToEvent("Update", "HandleUpdate")
end

function HandleUpdate(eventType, eventData)
    local dt = eventData["TimeStep"]:GetFloat()
    local ok, err = xpcall(function() SceneUI.Update(dt) end, function(e) return e .. "\n" .. debug.traceback("", 2) end)
    if not ok then print("CITY UPDATE ERR: " .. tostring(err)) end
end

function HandleRender()
    nvgBeginFrame(S.ctx, graphics:GetWidth(), graphics:GetHeight(), S.dpr)
    S.regions = {}
    UI.BeginDesign()
    local ok, err = xpcall(function() SceneUI.Draw() end, function(e) return tostring(e) .. "\n" .. debug.traceback("", 2) end)
    if not ok then print("CITY DRAW ERR: " .. tostring(err)) end
    UI.EndDesign()
    nvgEndFrame(S.ctx)
end
