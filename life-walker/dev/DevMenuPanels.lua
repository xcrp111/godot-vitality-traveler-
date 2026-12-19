-- DevMenuPanels.lua — 逐个渲染菜单各子界面，验证拆分后的 Menu 模块
local Config = require "Config"
local Save = require "Save"
local S = require "State"
local UI = require "UI"
local Menu = require "Menu"

local order = { "compendium", "settings", "test", "classDetail", "skillPicker", "healthTasks",
    "endlessPanel", "confirmReset" }
local idx = 1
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
    S.data = Save.Load()
    Save.SetClassLevel(S.data, 10)
    S.screen = "menu"
    S.testSkills = {}
    SubscribeToEvent(S.ctx, "NanoVGRender", "HandleRender")
    SubscribeToEvent("Update", "HandleUpdate")
end

function HandleUpdate(eventType, eventData)
    frame = frame + 1
    -- 每 90 帧切换一个面板
    local want = order[(math.floor(frame / 90) % #order) + 1]
    for _, k in ipairs(order) do S[k] = (k == want and (k ~= "skillPicker" and true or 1)) end
    if S.classDetail then S.data.class = "swordsman" end
    if S.skillPicker then S.skillPicker = 1 end
end

function HandleRender(eventType, eventData)
    if not S.ctx then return end
    nvgBeginFrame(S.ctx, graphics:GetWidth(), graphics:GetHeight(), S.dpr)
    S.regions = {}
    UI.BeginDesign()
    local ok, err = xpcall(Menu.Draw, function(e)
        return tostring(e) .. "\n" .. debug.traceback("", 2)
    end)
    if not ok then print("MENU ERR: " .. tostring(err)) end
    UI.EndDesign()
    nvgEndFrame(S.ctx)
end
