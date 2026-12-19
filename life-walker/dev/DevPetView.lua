-- DevPetView.lua — 宠物界面截图检查（仓库/图鉴/家园）
local Config = require "Config"
local Save = require "Save"
local S = require "State"
local UI = require "UI"
local PetData = require "PetData"
local Pet = require "Pet"
local PetUI = require "PetUI"
local Art = require "Art"

local frame = 0
local TAB = tonumber(os.getenv("PET_TAB") or "") or 2

function Start()
    local dpr = graphics:GetDPR(); if not dpr or dpr <= 0 then dpr = 1 end
    S.dpr = dpr
    S.W = graphics:GetWidth() / dpr
    S.H = graphics:GetHeight() / dpr
    S.scale = math.min(S.W / Config.DESIGN_W, S.H / Config.DESIGN_H)
    S.offX = (S.W - Config.DESIGN_W * S.scale) / 2
    S.offY = (S.H - Config.DESIGN_H * S.scale) / 2
    S.ctx = nvgCreate(1)
    S.font = nvgCreateFont(S.ctx, "sans", "Fonts/MiSans-Game.ttf")
    S.data = Save.Load()
    local p = Pet.Ensure(S.data)
    if #p.pets == 0 then
        p.pets = { "fire_l1", "ice_l1", "fire_h1", "ice_h1" }
        p.owned = { fire_l1 = true, ice_l1 = true, fire_h1 = true, ice_h1 = true }
    end
    S.pet = true
    if os.getenv("PET_SEEN") == "1" then
        for _, pd in ipairs(PetData.List) do p.seen[pd.id] = true end
        p.seen[PetData.List[1].id] = true
    end
    S.petTab = TAB
    S.petBagTab = 2
    S.petCodexAttr = S.petCodexAttr or "fire"
    S.petHomeSlot = S.petHomeSlot or 1
    print("[PET] imgBase fire_l1=" .. tostring(PetData.Get("fire_l1").imgBase)
        .. " FormImage=" .. tostring(PetData.FormImage(PetData.Get("fire_l1"), 1))
        .. " handle=" .. tostring(Art.Get(PetData.FormImage(PetData.Get("fire_l1"), 1))))
    SubscribeToEvent(S.ctx, "NanoVGRender", "HandleRender")
end

function HandleRender()
    nvgBeginFrame(S.ctx, graphics:GetWidth(), graphics:GetHeight(), S.dpr)
    S.regions = {}
    UI.BeginDesign()
    local ok, err = xpcall(PetUI.Draw, function(e) return tostring(e) .. "\n" .. debug.traceback("", 2) end)
    if not ok then print("PET ERR: " .. tostring(err)) end
    UI.EndDesign()
    nvgEndFrame(S.ctx)
end
