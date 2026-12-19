-- DevWallPropsView.lua — 障碍物贴图对齐检查：把每种道具各放一个，看落点和缩放
local Config = require "Config"
local Save = require "Save"
local S = require "State"
local UI = require "UI"
local Run = require "Run"
local Combat = require "Combat"
local VirtualControls = require "urhox-libs.UI.VirtualControls"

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
    VirtualControls.Initialize(Config.DESIGN_W, Config.DESIGN_H)
    S.ctx = nvgCreate(1)
    S.font = nvgCreateFont(S.ctx, "sans", "Fonts/MiSans-Game.ttf")
    math.randomseed(3)
    S.data = Save.Load()
    Save.SetClassLevel(S.data, 10)
    Run.Start(2)
    local cs = Combat.Start(S.run, "standard", 5)
    S.screen = "combat"
    cs.enemies = {}
    cs.bullets = {}
    cs.waves = { {} }
    cs.waveIndex = 1
    cs.player.hp = cs.player.maxHp

    -- 每种道具一个，按 4 列排开；碰撞块统一 90×70，方便看缩放差异
    cs.walls = {}
    local defs = Config.PropDefs or {}
    for i, d in ipairs(defs) do
        local col = (i - 1) % 4
        local row = math.floor((i - 1) / 4)
        local cx = cs.player.x - 300 + col * 200
        local cy = cs.player.y - 120 + row * 170
        cs.walls[#cs.walls + 1] = {
            x = cx - 45, y = cy - 35, w = 90, h = 70,
            prop = { path = d.path, iw = d.iw, ih = d.ih, tall = d.tall, jitter = 1 },
        }
    end

    SubscribeToEvent(S.ctx, "NanoVGRender", "HandleRender")
    SubscribeToEvent("Update", "HandleUpdate")
end

function HandleUpdate(eventType, eventData)
    local dt = eventData["TimeStep"]:GetFloat()
    frame = frame + 1
    local cs = S.combat
    if not cs then return end
    Combat.Update(dt)
end

function HandleRender(eventType, eventData)
    if not S.ctx then return end
    if not _printed then _printed = true; print("[WallProps] render fired ctx=" .. tostring(S.ctx)) end
    nvgBeginFrame(S.ctx, graphics:GetWidth(), graphics:GetHeight(), S.dpr)
    S.regions = {}
    UI.BeginDesign()
    Combat.Draw()
    UI.EndDesign()
    nvgEndFrame(S.ctx)
end
