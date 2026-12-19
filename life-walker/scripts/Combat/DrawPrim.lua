-- Combat/DrawPrim.lua — NanoVG 通用绘制原语：相机变换、扇形、圆环带
-- 由 Combat.lua 拆分而来，仅绘制，不含玩法逻辑。
local M = {}

local S, UI, Art, CharArt, EffectArt, Config, Run, Combat, CameraPos, Dist, F, Opt, IsSpear, IsRanger, IsMage, IsRanged, IsBladeRoute, BladeCap, ResourceMax, AimHoldValue, AimCancelRect, InAimCancel, SpawnFxLite, CtrlPos, ItemSlot, MissingHpBonus

---@param deps table
function M.Attach(deps)
    S = deps.S
    UI = deps.UI
    Art = deps.Art
    CharArt = deps.CharArt
    EffectArt = deps.EffectArt
    Config = deps.Config
    Run = deps.Run
    Combat = deps.Combat
    CameraPos = deps.CameraPos
    Dist = deps.Dist
    F = deps.F
    Opt = deps.Opt
    IsSpear = deps.IsSpear
    IsRanger = deps.IsRanger
    IsMage = deps.IsMage
    IsRanged = deps.IsRanged
    IsBladeRoute = deps.IsBladeRoute
    BladeCap = deps.BladeCap
    ResourceMax = deps.ResourceMax
    AimHoldValue = deps.AimHoldValue
    AimCancelRect = deps.AimCancelRect
    InAimCancel = deps.InAimCancel
    SpawnFxLite = deps.SpawnFxLite
    CtrlPos = deps.CtrlPos
    ItemSlot = deps.ItemSlot
    MissingHpBonus = deps.MissingHpBonus
end

local function CameraBegin(cs)
    local camX, camY = CameraPos(cs)
    local sx, sy = 0.0, 0.0
    if Opt("screenShake", true) then
        if cs.shake > 0 then
            sx = (math.random() - 0.5) * cs.shake
            sy = (math.random() - 0.5) * cs.shake
        end
        -- 方向性震动：朝被打中的方向推一下
        sx = sx + (cs.shakeDirX or 0)
        sy = sy + (cs.shakeDirY or 0)
    end
    nvgSave(S.ctx)
    nvgTranslate(S.ctx, -camX + sx, -camY + sy)
    return camX, camY
end

local function CameraEnd()
    nvgRestore(S.ctx)
end

local function DrawSector(cx, cy, r, facing, half, fill, stroke, strokeW)
    local steps = 16
    nvgBeginPath(S.ctx)
    nvgMoveTo(S.ctx, cx, cy)
    for i = 0, steps do
        local a = facing - half + (2 * half) * (i / steps)
        nvgLineTo(S.ctx, cx + math.cos(a) * r, cy + math.sin(a) * r)
    end
    nvgClosePath(S.ctx)
    nvgFillColor(S.ctx, fill)
    nvgFill(S.ctx)

    if stroke then
        nvgBeginPath(S.ctx)
        for i = 0, steps do
            local a = facing - half + (2 * half) * (i / steps)
            local x = cx + math.cos(a) * r
            local y = cy + math.sin(a) * r
            if i == 0 then
                nvgMoveTo(S.ctx, x, y)
            else
                nvgLineTo(S.ctx, x, y)
            end
        end
        nvgStrokeColor(S.ctx, stroke)
        nvgStrokeWidth(S.ctx, math.floor(strokeW or 3))
        nvgStroke(S.ctx)
    end
end

local function DrawArcBand(x, y, r0, r1, a0, a1, fill, stroke, strokeW)
    local span = a1 - a0
    local steps = math.max(8, math.floor(math.abs(span) / (math.pi * 2) * 48))
    local mid = (r0 + r1) / 2
    local bandW = math.max(1, r1 - r0)
    -- 整圆用 UI.Circle 画：首尾重合的多段线在 NanoVG 里可能退化成空路径
    if math.abs(span) >= math.pi * 2 - 0.01 then
        if fill then UI.Circle(x, y, mid, nil, fill, math.floor(bandW)) end
        if stroke then UI.Circle(x, y, r1, nil, stroke, strokeW or 3) end
        return
    end
    if fill then
        nvgBeginPath(S.ctx)
        for i = 0, steps do
            local a = a0 + span * (i / steps)
            local px, py = x + math.cos(a) * mid, y + math.sin(a) * mid
            if i == 0 then nvgMoveTo(S.ctx, px, py) else nvgLineTo(S.ctx, px, py) end
        end
        nvgStrokeColor(S.ctx, fill)
        nvgStrokeWidth(S.ctx, bandW)
        nvgStroke(S.ctx)
    end
    if stroke then
        nvgBeginPath(S.ctx)
        for i = 0, steps do
            local a = a0 + span * (i / steps)
            local px, py = x + math.cos(a) * r1, y + math.sin(a) * r1
            if i == 0 then nvgMoveTo(S.ctx, px, py) else nvgLineTo(S.ctx, px, py) end
        end
        nvgStrokeColor(S.ctx, stroke)
        nvgStrokeWidth(S.ctx, strokeW or 3)
        nvgStroke(S.ctx)
    end
end

-- 导出
M.CameraBegin = CameraBegin
M.CameraEnd = CameraEnd
M.DrawSector = DrawSector
M.DrawArcBand = DrawArcBand

return M
