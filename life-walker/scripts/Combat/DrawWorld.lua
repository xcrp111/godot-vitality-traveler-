-- Combat/DrawWorld.lua — 战斗世界层绘制：地面、障碍、敌人、玩家、特效、深度排序
-- 由 Combat.lua 拆分而来，仅读取战斗状态。
local M = {}

local S, UI, Art, CharArt, EffectArt, Config, Run, Combat, CameraPos, Dist, F, Opt, IsSpear, IsRanger, IsMage, IsRanged, IsBladeRoute, BladeCap, ResourceMax, AimHoldValue, AimCancelRect, InAimCancel, SpawnFxLite, CtrlPos, ItemSlot, MissingHpBonus, CameraBegin, CameraEnd, DrawSector, DrawArcBand, ACTION_BUTTONS, WORLD_W, WORLD_H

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
    ACTION_BUTTONS = deps.ACTION_BUTTONS
    WORLD_W = deps.WORLD_W
    WORLD_H = deps.WORLD_H
    CameraBegin = deps.CameraBegin
    CameraEnd = deps.CameraEnd
    DrawSector = deps.DrawSector
    DrawArcBand = deps.DrawArcBand
end

local function DrawFloor(cs)
    -- 素材包房间：整张 1280×720 底图已经画好地面 / 树林 / 场内物件
    if cs and cs.forestRoom then
        if Art.Draw(cs.forestRoom.bg, 0, 0, WORLD_W, WORLD_H) then return end
    end
    nvgBeginPath(S.ctx)
    nvgRect(S.ctx, 0, 0, WORLD_W, WORLD_H)
    nvgFillColor(S.ctx, nvgRGBA(30, 20, 34, 255))
    nvgFill(S.ctx)

    for x = 0, WORLD_W, 80 do
        nvgBeginPath(S.ctx)
        nvgMoveTo(S.ctx, x, 0)
        nvgLineTo(S.ctx, x, WORLD_H)
        nvgStrokeColor(S.ctx, nvgRGBA(70, 40, 62, 70))
        nvgStrokeWidth(S.ctx, 1)
        nvgStroke(S.ctx)
    end
    for y = 0, WORLD_H, 80 do
        nvgBeginPath(S.ctx)
        nvgMoveTo(S.ctx, 0, y)
        nvgLineTo(S.ctx, WORLD_W, y)
        nvgStrokeColor(S.ctx, nvgRGBA(70, 40, 62, 70))
        nvgStrokeWidth(S.ctx, 1)
        nvgStroke(S.ctx)
    end

    nvgBeginPath(S.ctx)
    nvgRect(S.ctx, 2, 2, WORLD_W - 4, WORLD_H - 4)
    nvgStrokeColor(S.ctx, nvgRGBA(120, 60, 90, 120))
    nvgStrokeWidth(S.ctx, 4)
    nvgStroke(S.ctx)
end

local function DrawProp(cs, pr)
    local d = pr.def
    nvgBeginPath(S.ctx)
    nvgEllipse(S.ctx, pr.x, pr.y - 2, d.bw * 0.55, 5)
    nvgFillColor(S.ctx, nvgRGBA(0, 0, 0, 46))
    nvgFill(S.ctx)
    Art.Draw((cs.propDir or "image/map/forest/props/") .. pr.id .. ".png",
        pr.x - d.ax, pr.y - d.ay, d.w, d.h)
end

local function DrawWalls(cs)
    -- 素材包房间：底图已经烘焙好树林边框；场内障碍改为和角色一起按脚底 y 排序绘制（见 DrawDepthSorted）
    if cs.forestRoom then
        return
    end
    for _, w in ipairs(cs.walls) do
        local pr = w.prop
        local drawn = false
        if pr and pr.iw and pr.iw > 0 then
            local dw = w.w * 1.18 * (pr.jitter or 1)
            local dh = dw * (pr.ih / pr.iw)
            local cx = w.x + w.w / 2
            local bottom = w.y + w.h
            -- 落地阴影：既显得立体，也顺手标出碰撞范围
            nvgBeginPath(S.ctx)
            nvgEllipse(S.ctx, cx, bottom - 3, dw * 0.40, math.max(6, dh * 0.10))
            nvgFillColor(S.ctx, nvgRGBA(0, 0, 0, 64))
            nvgFill(S.ctx)
            drawn = Art.Draw(pr.path, cx - dw / 2, bottom - dh, dw, dh)
        end
        if not drawn then
            UI.Panel(w.x, w.y, w.w, w.h, 8, { 58, 40, 62, 255 }, { 132, 88, 120, 255 }, 3)
            UI.Panel(w.x + 6, w.y + 6, w.w - 12, w.h - 12, 6, { 46, 32, 52, 255 }, { 92, 64, 96, 255 }, 1)
            local x1 = w.x + 16 + (w.w * 0.27) % 24
            local y1 = w.y + 16 + (w.h * 0.33) % 18
            UI.Line(x1, y1, x1 + 18, y1 + 10, { 124, 82, 116, 130 }, 2)
            UI.Line(w.x + w.w - 20, w.y + w.h * 0.6, w.x + w.w - 36, w.y + w.h * 0.6 + 12,
                { 124, 82, 116, 130 }, 2)
        end
    end
end

--- 有像素图的敌人：按状态挑帧（idle / move / attack / hurt）
local function EnemySpriteFrame(cs, e)
    local state = "idle"
    if (e.hitFlash or 0) > 0 then
        state = "hurt"
    elseif (e.attackAnim or 0) > 0 then
        state = "attack"
    elseif (e.moving or 0) > 0 then
        state = "move"
    end
    local idx = math.floor(cs.time * 7 + (e.animSeed or 0)) % 4
    return string.format("%s_%s_%d.png", e.sprite, state, idx)
end

local function DrawEnemy(cs, e)
    local r = e.radius
    -- 瘟衰巨像的衰竭疫域：开着的时候画一圈紫色范围，关掉就没有
    if e.behavior == "colossus" and (e.auraOn or 0) > 0 then
        local auraR = e.enraged and 220 or 180
        local pulse = 0.5 + 0.5 * math.sin(cs.time * 7)
        UI.Circle(e.x, e.y, auraR, { 150, 100, 200, math.floor(26 + 16 * pulse) },
            { 190, 140, 245, math.floor(150 + 70 * pulse) }, 3)
        UI.Circle(e.x, e.y, auraR * 0.62, nil, { 170, 120, 225, 70 }, 2)
    end
    -- 光晕
    nvgBeginPath(S.ctx)
    nvgCircle(S.ctx, e.x, e.y, r + 8)
    nvgFillColor(S.ctx, nvgRGBA(e.color[1], e.color[2], e.color[3], 28))
    nvgFill(S.ctx)

    -- 本体
    if e.sprite then
        -- 有设计稿动作帧的怪：画像素图（比圆更贴设计），受击时叠白闪
        local sz = r * 3.2
        Art.Draw(EnemySpriteFrame(cs, e), e.x - sz / 2, e.y - sz / 2, sz, sz, 1)
        if e.hitFlash > 0 then
            local a = math.min(0.75, e.hitFlash * 1.6)
            nvgBeginPath(S.ctx)
            nvgCircle(S.ctx, e.x, e.y, r)
            nvgFillColor(S.ctx, nvgRGBA(255, 255, 255, math.floor(a * 255)))
            nvgFill(S.ctx)
        end
    else
        nvgBeginPath(S.ctx)
        nvgCircle(S.ctx, e.x, e.y, r)
        local flash = e.hitFlash > 0
        if flash then
            nvgFillColor(S.ctx, nvgRGBA(255, 255, 255, 240))
        else
            nvgFillColor(S.ctx, nvgRGBA(e.color[1], e.color[2], e.color[3], 235))
        end
        nvgFill(S.ctx)
    end

    -- 状态特效：灼烧 / 冰冻 / 减速（跟着敌人缩放，循环播放）
    local stScale = math.max(0.35, r / 40)
    if (e.burnTimer or 0) > 0 then
        EffectArt.Draw("burn", cs.time, e.x, e.y - r * 0.2, { scale = stScale })
    end
    if (e.freezeTimer or 0) > 0 then
        EffectArt.Draw("freeze", cs.time, e.x, e.y, { scale = stScale })
    elseif (e.slowTimer or 0) > 0 then
        EffectArt.Draw("slow", cs.time, e.x, e.y + r * 0.3, { scale = stScale })
    end

    -- 纤毛 / 尖刺（有像素图的怪不画，图上已经有了）
    local spikes = e.kind == "boss" and 14 or (e.kind == "elite" and 10 or 6)
    for i = 1, (e.sprite and 0 or spikes) do
        local a = i / spikes * math.pi * 2 + cs.time * 0.7
        local x1 = e.x + math.cos(a) * (r - 2)
        local y1 = e.y + math.sin(a) * (r - 2)
        local x2 = e.x + math.cos(a) * (r + 8)
        local y2 = e.y + math.sin(a) * (r + 8)
        nvgBeginPath(S.ctx)
        nvgMoveTo(S.ctx, x1, y1)
        nvgLineTo(S.ctx, x2, y2)
        nvgStrokeColor(S.ctx, nvgRGBA(e.color[1], e.color[2], e.color[3], 200))
        nvgStrokeWidth(S.ctx, 3)
        nvgStroke(S.ctx)
    end

    -- 眼睛（有像素图的怪不画）
    if not e.sprite then
    nvgBeginPath(S.ctx)
    nvgCircle(S.ctx, e.x - r * 0.3, e.y - r * 0.2, r * 0.16)
    nvgCircle(S.ctx, e.x + r * 0.3, e.y - r * 0.2, r * 0.16)
    nvgFillColor(S.ctx, nvgRGBA(20, 10, 22, 230))
    nvgFill(S.ctx)
    end

    -- 血条
    local bw = r * 2.4
    local bx = e.x - bw / 2
    local by = e.y - r - 16
    UI.Panel(bx, by, bw, 6, 3, { 20, 14, 20, 220 })
    if Opt("enemyHpBar", true) then
        UI.Bar(bx, by, bw, 6, e.hp / e.maxHp, e.kind == "boss" and S.col.orange or S.col.red)
    end
    if e.kind ~= "minion" then
        UI.Text(e.x, by - 18, 14, e.name, S.col.text, NVG_ALIGN_CENTER + NVG_ALIGN_TOP)
    end
    if e.crack > 0 then
        -- 挫裂：目标套一圈橙边，右侧显示层数，层数越高边越亮
        local ca = math.floor(90 + 30 * e.crack + ((e.crackFlash or 0) > 0 and 110 or 0))
        UI.Circle(e.x, e.y, r + 3, nil, { 255, 170, 90, math.min(255, ca) },
            (e.crackFlash or 0) > 0 and 3 or 2)
        -- 裂片小图标（三道斜线），比纯文字更直观
        local gx, gy = e.x + r + 10, e.y - 8
        for k = 0, 2 do
            UI.Line(gx + k * 4, gy - 5, gx + k * 4 + 3, gy + 5,
                { 255, 180, 100, 230 }, 1)
        end
        UI.Text(gx + 16, gy, 13, tostring(e.crack), S.col.orange,
            NVG_ALIGN_LEFT + NVG_ALIGN_MIDDLE)
    end
    if (e.stagger or 0) > 0 then
        UI.Text(e.x + r + 10, e.y + 10, 13, "衡" .. e.stagger, S.col.cyan,
            NVG_ALIGN_LEFT + NVG_ALIGN_MIDDLE)
    end
    if (e.hunt or 0) > 0 then
        UI.Text(e.x + r + 10, e.y + 26, 13, "痕" .. e.hunt, S.col.purple,
            NVG_ALIGN_LEFT + NVG_ALIGN_MIDDLE)
    end
    if (e.bleedTimer or 0) > 0 then
        UI.Text(e.x + r + 10, e.y - 26, 12, "血", S.col.red,
            NVG_ALIGN_LEFT + NVG_ALIGN_MIDDLE)
    end
    if (e.freezeTimer or 0) > 0 then
        UI.Circle(e.x, e.y, r + 5, { 140, 210, 255, 45 }, { 160, 225, 255, 210 }, 2)
    end
    if (e.burnTimer or 0) > 0 then
        UI.Circle(e.x, e.y, r + 7, nil, { 255, 140, 70, 190 }, 2)
        UI.Text(e.x + r + 10, e.y - 42, 12, "燃", { 255, 150, 80, 255 },
            NVG_ALIGN_LEFT + NVG_ALIGN_MIDDLE)
    end

    -- Boss 冲锋预警
    if e.behavior == "boss" and e.chargeState == "telegraph" then
        local pulse = 0.5 + 0.5 * math.sin(cs.time * 22)
        local len = 320
        UI.Line(e.x, e.y, e.x + e.chargeDirX * len, e.y + e.chargeDirY * len,
            { 255, 70, 60, math.floor(70 + 130 * pulse) }, 10)
    elseif e.behavior == "boss" and e.chargeState == "dash" then
        UI.Circle(e.x, e.y, e.radius + 10, nil, { 255, 80, 60, 220 }, 4)
    end
end

local function DrawPlayer(cs)
    local p = cs.player
    local r = p.radius
    -- 辅助显示（角色光圈 / 普攻范围 / 瞄准线）可以整体关掉，方便看动作本身
    local assist = S.showAssist ~= false

    if assist then
        nvgBeginPath(S.ctx)
        nvgCircle(S.ctx, p.x, p.y, r + 12)
        nvgFillColor(S.ctx, nvgRGBA(120, 200, 255, 26))
        nvgFill(S.ctx)
    end

    -- 普攻范围与方向（与实际判定一致）
    local class = Config.Class()
    local baseRange = class.basicRange * (1 + p.rangePct)
    local atkRange = baseRange
    if IsSpear() and p.intent > 0 then atkRange = atkRange + 18 end
    local halfArc = class.basicArc / 2
    if assist and Opt("showSkillRange", true) then
        if IsRanged() then
            -- 远程职业只画一条瞄准线，避免大扇形挡住画面
            UI.Line(p.x, p.y, p.x + math.cos(cs.facing) * atkRange,
                p.y + math.sin(cs.facing) * atkRange,
                { 150, 210, 255, 55 }, 2)
        else
            DrawSector(p.x, p.y, atkRange, cs.facing, halfArc, nvgRGBA(130, 200, 255, 18), nil)
        end
    end

    if assist and cs.attackFlash > 0 then
        local alpha = math.floor(cs.attackFlash / 0.16 * 190)
        if IsRanged() then
            UI.Line(p.x, p.y, p.x + math.cos(cs.facing) * atkRange,
                p.y + math.sin(cs.facing) * atkRange,
                { 220, 240, 255, alpha }, 3)
        else
            DrawSector(p.x, p.y, atkRange, cs.facing, halfArc,
                nvgRGBA(200, 232, 255, math.floor(alpha * 0.35)),
                nvgRGBA(230, 245, 255, alpha), 4)
        end
    end

    -- 身体：优先用像素角色序列帧；没有图时回退到原来的圆
    -- 影子：角色是侧视站立，脚下给一层椭圆阴影，和俯视地面衔接
    nvgBeginPath(S.ctx)
    nvgEllipse(S.ctx, p.x, p.y + r * 0.9, r * 1.15, r * 0.5)
    nvgFillColor(S.ctx, nvgRGBA(0, 0, 0, 90))
    nvgFill(S.ctx)
    local drew = CharArt.DrawPlayer(cs)
    -- 朝向指示：角色图只有左右朝向，朝上/下时容易和技能范围对不上，用脚下箭头补足
    do
        local fa = math.cos(cs.facing or 0)
        local col = { 210, 235, 255, 190 }
        if Config.Class().id == "mage" then col = { 200, 170, 255, 190 } end
        local cx, cy = p.x, p.y + (p.radius or 14) + 12
        local ang = cs.facing or 0
        local ax, ay = cx + math.cos(ang) * 18, cy + math.sin(ang) * 18
        local bx, by = cx + math.cos(ang + 2.5) * 10, cy + math.sin(ang + 2.5) * 10
        local dx2, dy2 = cx + math.cos(ang - 2.5) * 10, cy + math.sin(ang - 2.5) * 10
        nvgBeginPath(S.ctx)
        nvgMoveTo(S.ctx, ax, ay)
        nvgLineTo(S.ctx, bx, by)
        nvgLineTo(S.ctx, dx2, dy2)
        nvgClosePath(S.ctx)
        nvgFillColor(S.ctx, nvgRGBA(col[1], col[2], col[3], col[4]))
        nvgFill(S.ctx)
    end
    if not drew then
        nvgBeginPath(S.ctx)
        nvgCircle(S.ctx, p.x, p.y, r)
        nvgFillColor(S.ctx, nvgRGBA(110, 180, 240, 255))
        nvgFill(S.ctx)
        nvgBeginPath(S.ctx)
        nvgCircle(S.ctx, p.x, p.y, r)
        nvgStrokeColor(S.ctx, nvgRGBA(210, 235, 255, 220))
        nvgStrokeWidth(S.ctx, 2)
        nvgStroke(S.ctx)
    end

    -- 剑心护体：持续光晕
    if cs.swordHeartTimer > 0 then
        local pulse = 0.5 + 0.5 * math.sin(cs.time * 12)
        UI.Circle(p.x, p.y, r + 12 + pulse * 3, nil,
            { 110, 225, 255, math.floor(90 + 80 * pulse) }, 3)
    end

    -- 无敌（闪影突进 / 瞬影连斩 / 瞬身无敌的额外时间）：金色护罩
    local invLeft = math.max(p.invulnTimer or 0, (cs.dash and cs.dash.iframe and cs.dash.t) or 0)
    if invLeft > 0 then
        local pulse = 0.5 + 0.5 * math.sin(cs.time * 16)
        UI.Circle(p.x, p.y, r + 10 + pulse * 4,
            { 255, 220, 120, math.floor(24 + 18 * pulse) },
            { 255, 232, 150, math.floor(200 + 45 * pulse) }, 3)
    end

    -- 卸势格挡：横剑架势 + 正面盾弧 + 剩余时间呼吸
    if p.parryTimer > 0 then
        local half = math.rad(70)
        local pulse = 0.5 + 0.5 * math.sin(cs.time * 16)
        DrawArcBand(p.x, p.y, r + 10, r + 22, cs.facing - half, cs.facing + half,
            { 120, 225, 255, math.floor(60 + 45 * pulse) }, { 200, 248, 255, 240 }, 5)
        DrawArcBand(p.x, p.y, r + 26, r + 32, cs.facing - half * 0.8, cs.facing + half * 0.8,
            { 140, 230, 255, 26 }, { 190, 245, 255, 150 }, 2)
        -- 横剑：剑身垂直于面朝方向横在胸前
        local px = math.cos(cs.facing + math.pi / 2)
        local py = math.sin(cs.facing + math.pi / 2)
        local cx2 = p.x + math.cos(cs.facing) * (r + 12)
        local cy2 = p.y + math.sin(cs.facing) * (r + 12)
        local halfLen = r + 26
        nvgBeginPath(S.ctx)
        nvgMoveTo(S.ctx, cx2 - px * halfLen, cy2 - py * halfLen)
        nvgLineTo(S.ctx, cx2 + px * halfLen, cy2 + py * halfLen)
        nvgStrokeColor(S.ctx, nvgRGBA(225, 245, 255, 250))
        nvgStrokeWidth(S.ctx, 6)
        nvgStroke(S.ctx)
        nvgBeginPath(S.ctx)
        nvgMoveTo(S.ctx, cx2 - px * (halfLen + 3), cy2 - py * (halfLen + 3))
        nvgLineTo(S.ctx, cx2 + px * (halfLen + 3), cy2 + py * (halfLen + 3))
        nvgStrokeColor(S.ctx, nvgRGBA(150, 230, 255, 120))
        nvgStrokeWidth(S.ctx, 2)
        nvgStroke(S.ctx)
    end

    -- 格挡成功：强闪光环，一眼看得见
    if (cs.parryFlash or 0) > 0 then
        local k = math.min(1, cs.parryFlash / 0.32)
        UI.Circle(p.x, p.y, r + 20 + (1 - k) * 48, { 190, 245, 255, math.floor(70 * k) },
            { 235, 252, 255, math.floor(255 * k) }, 6)
    end

    -- 受击闪红
    if (cs.playerHitFlash or 0) > 0 then
        local a = math.floor(220 * math.min(1, cs.playerHitFlash / 0.18))
        UI.Circle(p.x, p.y, r + 4, { 255, 70, 70, math.floor(a * 0.25) },
            { 255, 90, 90, a }, 3)
    end

    -- 护盾环：有盾时一直显示，受击吸收时更亮
    if p.shield > 0 then
        local ratio = math.min(1, p.shield / math.max(1, p.maxShield))
        local a = math.floor(60 + ratio * 90)
        if (cs.shieldFlash or 0) > 0 then a = a + 110 end
        UI.Circle(p.x, p.y, r + 7, nil, { 90, 210, 255, math.min(255, a) }, 3)
    end

    -- 突进无敌高亮
    if p.invulnTimer > 0 then
        local a = math.floor(130 + 90 * math.sin(cs.time * 32))
        UI.Circle(p.x, p.y, r + 10, nil, { 120, 230, 255, a }, 3)
    end

    if assist then
    -- 武器：剑客是剑，枪客是长枪
    local sx = p.x + math.cos(cs.facing) * (r + 4)
    local sy = p.y + math.sin(cs.facing) * (r + 4)
    local ex, ey
    if IsSpear() then
        -- 枪身长度贴合实际判定：命中范围是从角色中心算到怪物中心 + 怪物半径，
        -- 所以枪尖画到 basicRange 附近即可，画太长会让人误以为能打到更远
        local len = baseRange - 4
        ex = p.x + math.cos(cs.facing) * len
        ey = p.y + math.sin(cs.facing) * len
        nvgBeginPath(S.ctx)
        nvgMoveTo(S.ctx, sx, sy)
        nvgLineTo(S.ctx, ex, ey)
        nvgStrokeColor(S.ctx, nvgRGBA(255, 205, 140, 245))
        nvgStrokeWidth(S.ctx, 6)
        nvgStroke(S.ctx)
        -- 枪头
        nvgBeginPath(S.ctx)
        local hx = ex + math.cos(cs.facing) * 8
        local hy = ey + math.sin(cs.facing) * 8
        nvgMoveTo(S.ctx, hx, hy)
        nvgLineTo(S.ctx, ex + math.cos(cs.facing + 0.5) * 5, ey + math.sin(cs.facing + 0.5) * 5)
        nvgLineTo(S.ctx, ex + math.cos(cs.facing - 0.5) * 5, ey + math.sin(cs.facing - 0.5) * 5)
        nvgClosePath(S.ctx)
        nvgFillColor(S.ctx, nvgRGBA(255, 235, 190, 255))
        nvgFill(S.ctx)
    elseif IsRanger() then
        -- 弓：面向方向的一段圆弧 + 弦
        DrawArcBand(p.x, p.y, r + 12, r + 18,
            cs.facing - math.rad(55), cs.facing + math.rad(55),
            nil, { 160, 235, 175, 240 }, 4)
        nvgBeginPath(S.ctx)
        local bx1 = p.x + math.cos(cs.facing - math.rad(55)) * (r + 15)
        local by1 = p.y + math.sin(cs.facing - math.rad(55)) * (r + 15)
        local bx2 = p.x + math.cos(cs.facing + math.rad(55)) * (r + 15)
        local by2 = p.y + math.sin(cs.facing + math.rad(55)) * (r + 15)
        nvgMoveTo(S.ctx, bx1, by1)
        nvgLineTo(S.ctx, p.x + math.cos(cs.facing) * (r + 2), p.y + math.sin(cs.facing) * (r + 2))
        nvgLineTo(S.ctx, bx2, by2)
        nvgStrokeColor(S.ctx, nvgRGBA(210, 250, 220, 200))
        nvgStrokeWidth(S.ctx, 1.5)
        nvgStroke(S.ctx)
    elseif IsMage() then
        -- 法杖：必须和弹道同向，否则瞄准和实际弹道会错位
        local ax = cs.facing + 0.28
        local tx = p.x + math.cos(ax) * (r + 30)
        local ty = p.y + math.sin(ax) * (r + 30)
        nvgBeginPath(S.ctx)
        nvgMoveTo(S.ctx, p.x + math.cos(ax) * 8, p.y + math.sin(ax) * 8)
        nvgLineTo(S.ctx, tx, ty)
        nvgStrokeColor(S.ctx, nvgRGBA(200, 180, 255, 235))
        nvgStrokeWidth(S.ctx, 4)
        nvgStroke(S.ctx)
        -- 杖头光球放在正前方（弹道起点方向上），而不是偏 34 度
        local ox = p.x + math.cos(cs.facing) * (r + 26)
        local oy = p.y + math.sin(cs.facing) * (r + 26)
        local pulse = 0.5 + 0.5 * math.sin(cs.time * 8)
        UI.Circle(ox, oy, 6 + pulse * 2, { 190, 160, 255, 120 }, { 220, 200, 255, 240 }, 2)
    elseif not (p.parryTimer > 0) then
        -- 剑：格挡时改画横剑（见上），平时正常指向面朝方向
        ex = p.x + math.cos(cs.facing) * (atkRange + 4)
        ey = p.y + math.sin(cs.facing) * (atkRange + 4)
        nvgBeginPath(S.ctx)
        nvgMoveTo(S.ctx, sx, sy)
        nvgLineTo(S.ctx, ex, ey)
        nvgStrokeColor(S.ctx, nvgRGBA(235, 245, 255, 240))
        nvgStrokeWidth(S.ctx, 5)
        nvgStroke(S.ctx)
    end

    end   -- assist（武器绘制）

    -- 铁枪固守：整圈护盾
    if (cs.guardTimer or 0) > 0 then
        local pulse = 0.5 + 0.5 * math.sin(cs.time * 10)
        UI.Circle(p.x, p.y, r + 16 + pulse * 2, { 255, 210, 140, 20 },
            { 255, 220, 160, math.floor(150 + 80 * pulse) }, 4)
    end

    -- 资源点：剑意 / 枪势 / 狩猎冲动
    local class = Config.Class()
    if class.showResource ~= false then
        local imax = ResourceMax(p)
        local resColor = { 120, 230, 255 }
        if IsSpear() then resColor = { 255, 200, 130 }
        elseif IsRanger() then resColor = { 150, 240, 175 } end
        for i = 1, imax do
            local x = p.x - (imax - 1) * 6.5 + (i - 1) * 13
            local y = p.y - r - 20
            nvgBeginPath(S.ctx)
            nvgCircle(S.ctx, x, y, 4)
            if i <= p.intent then
                nvgFillColor(S.ctx, nvgRGBA(resColor[1], resColor[2], resColor[3], 255))
                nvgFill(S.ctx)
            else
                nvgStrokeColor(S.ctx, nvgRGBA(resColor[1], resColor[2], resColor[3], 120))
                nvgStrokeWidth(S.ctx, 1)
                nvgStroke(S.ctx)
            end
        end
    end

    -- 路线B：残刃（青色方条，剑意上方一层）
    if IsBladeRoute(p) then
        local blade = math.floor(p.blade or 0)
        local bcap = BladeCap(p)
        if blade > 0 then
            local by = p.y - r - 33
            for i = 1, bcap do
                local x = p.x - (bcap - 1) * 5 + (i - 1) * 10
                nvgBeginPath(S.ctx)
                nvgRect(S.ctx, x - 3, by - 5, 6, 10)
                if i <= blade then
                    nvgFillColor(S.ctx, nvgRGBA(120, 235, 255, 240))
                    nvgFill(S.ctx)
                else
                    nvgStrokeColor(S.ctx, nvgRGBA(120, 235, 255, 80))
                    nvgStrokeWidth(S.ctx, 1)
                    nvgStroke(S.ctx)
                end
            end
        end
    end
end

local function DrawBullets(cs)
    for _, b in ipairs(cs.bullets) do
        if b.shock then
            local alpha = math.floor(200 * (1 - b.r / b.maxR))
            local n = b.segCount or 72
            local segs = b.segments
            nvgBeginPath(S.ctx)
            for k = 1, n do
                if not segs or segs[k] then
                    local a0 = (k - 1) / n * math.pi * 2 - math.pi
                    local a1 = k / n * math.pi * 2 - math.pi
                    local x0 = b.x + math.cos(a0) * b.r
                    local y0 = b.y + math.sin(a0) * b.r
                    local x1 = b.x + math.cos(a1) * b.r
                    local y1 = b.y + math.sin(a1) * b.r
                    nvgMoveTo(S.ctx, x0, y0)
                    nvgLineTo(S.ctx, x1, y1)
                end
            end
            nvgStrokeColor(S.ctx, nvgRGBA(255, 90, 70, math.max(20, alpha)))
            nvgStrokeWidth(S.ctx, 14)
            nvgStroke(S.ctx)
        else
            nvgBeginPath(S.ctx)
            nvgCircle(S.ctx, b.x, b.y, b.r)
            nvgFillColor(S.ctx, nvgRGBA(b.color[1], b.color[2], b.color[3], 255))
            nvgFill(S.ctx)
            nvgBeginPath(S.ctx)
            nvgCircle(S.ctx, b.x, b.y, b.r + 4)
            nvgFillColor(S.ctx, nvgRGBA(b.color[1], b.color[2], b.color[3], 60))
            nvgFill(S.ctx)
        end
    end
end

local function DrawWindWaves(cs)
    for _, w in ipairs(cs.windWaves or {}) do
        local ang = math.atan(w.diry, w.dirx)
        local rOut = w.r
        local rIn = w.r * 0.5
        nvgBeginPath(S.ctx)
        for i = 0, 14 do
            local a = ang - 1.0 + 2.0 * (i / 14)
            local x = w.x + math.cos(a) * rOut
            local y = w.y + math.sin(a) * rOut
            if i == 0 then nvgMoveTo(S.ctx, x, y) else nvgLineTo(S.ctx, x, y) end
        end
        for i = 14, 0, -1 do
            local a = ang - 0.7 + 1.4 * (i / 14)
            nvgLineTo(S.ctx, w.x + math.cos(a) * rIn, w.y + math.sin(a) * rIn)
        end
        nvgClosePath(S.ctx)
        nvgFillColor(S.ctx, nvgRGBA(120, 220, 255, 165))
        nvgFill(S.ctx)

        nvgBeginPath(S.ctx)
        for i = 0, 14 do
            local a = ang - 1.0 + 2.0 * (i / 14)
            local x = w.x + math.cos(a) * rOut
            local y = w.y + math.sin(a) * rOut
            if i == 0 then nvgMoveTo(S.ctx, x, y) else nvgLineTo(S.ctx, x, y) end
        end
        nvgStrokeColor(S.ctx, nvgRGBA(220, 245, 255, 230))
        nvgStrokeWidth(S.ctx, 4)
        nvgStroke(S.ctx)
    end
end

local function DrawPhantoms(cs)
    for _, ph in ipairs(cs.phantoms or {}) do
        local ratio = math.max(0, math.min(1, ph.t / math.max(0.01, ph.total)))
        local alpha = math.floor(150 * ratio)
        local c = ph.color
        -- 剑影本体
        nvgBeginPath(S.ctx)
        nvgCircle(S.ctx, ph.x, ph.y, 15)
        nvgFillColor(S.ctx, nvgRGBA(c[1], c[2], c[3], math.floor(alpha * 0.45)))
        nvgFill(S.ctx)
        nvgBeginPath(S.ctx)
        nvgCircle(S.ctx, ph.x, ph.y, 15)
        nvgStrokeColor(S.ctx, nvgRGBA(c[1], c[2], c[3], alpha))
        nvgStrokeWidth(S.ctx, 2)
        nvgStroke(S.ctx)
        -- 剑影斩击（按复刻的技能画对应的攻击方式）
        local swing = 1 - ratio
        local half = math.rad(55)
        local base = ph.facing - half + half * 2 * swing
        if ph.skill == 4 then
            UI.Circle(ph.x, ph.y, ph.radius, nil,
                { c[1], c[2], c[3], math.min(255, alpha + 70) }, 5)
        elseif ph.skill == 2 or ph.skill == 6 then
            UI.Line(ph.x, ph.y, ph.x + math.cos(ph.facing) * ph.radius,
                ph.y + math.sin(ph.facing) * ph.radius,
                { c[1], c[2], c[3], math.min(255, alpha + 70) }, 6)
        else
            DrawSector(ph.x, ph.y, ph.radius, base, half * 0.55,
                nvgRGBA(c[1], c[2], c[3], math.floor(alpha * 0.22)),
                nvgRGBA(c[1], c[2], c[3], math.min(255, alpha + 60)), 3)
        end
    end
end

local function DrawTrails(cs)
    for _, tr in ipairs(cs.trails or {}) do
        local k = math.min(1, tr.t / tr.life)
        local a = math.floor(120 * (1 - k))
        local c = tr.color
        UI.Circle(tr.x, tr.y, tr.r * (1 - k * 0.3),
            { c[1], c[2], c[3], math.floor(a * 0.45) },
            { c[1], c[2], c[3], a }, 2)
    end
end

local function DrawSlashes(cs)
    for _, s in ipairs(cs.slashes or {}) do
        local k = math.min(1, s.t / s.life)
        local a = math.floor(235 * (1 - k))
        local r1 = s.range * (1 + 0.10 * k)
        local r0 = math.max(8, r1 * 0.72)
        local half = s.arc / 2
        DrawArcBand(s.x, s.y, r0, r1, s.facing - half, s.facing + half,
            { s.color[1], s.color[2], s.color[3], math.floor(a * 0.22) },
            { s.color[1], s.color[2], s.color[3], a }, s.width)
    end
end

local function DrawRings(cs)
    for _, r in ipairs(cs.rings or {}) do
        local k = math.min(1, r.t / r.life)
        local rad = r.maxR * (0.35 + 0.65 * k)
        local a = math.floor(230 * (1 - k))
        UI.Circle(r.x, r.y, rad, nil, { r.color[1], r.color[2], r.color[3], a }, r.width)
    end
end

local function DrawTelegraphs(cs)
    for _, g in ipairs(cs.telegraphs or {}) do
        local k = math.min(1, g.t / g.life)
        local a = math.floor(165 * (1 - k) * (1 - k))
        local c = g.color
        -- 敌方预警加强（偏红的预警更亮更明显）
        local warnW = 2
        if Opt("bossWarn", true) and c[1] >= c[2] and c[1] >= c[3] then
            a = math.min(255, math.floor(a * 1.55))
            warnW = 3
        end
        local fillA = math.floor(a * 0.14)
        if g.kind == "sector" then
            local half = g.arc / 2
            DrawSector(g.x, g.y, g.range, g.facing, half,
                nvgRGBA(c[1], c[2], c[3], fillA), nil)
            DrawArcBand(g.x, g.y, g.range - 2, g.range, g.facing - half, g.facing + half,
                nil, { c[1], c[2], c[3], a }, warnW)
            UI.Line(g.x, g.y, g.x + math.cos(g.facing - half) * g.range,
                g.y + math.sin(g.facing - half) * g.range, { c[1], c[2], c[3], math.floor(a * 0.55) }, 1)
            UI.Line(g.x, g.y, g.x + math.cos(g.facing + half) * g.range,
                g.y + math.sin(g.facing + half) * g.range, { c[1], c[2], c[3], math.floor(a * 0.55) }, 1)
        elseif g.kind == "circle" then
            UI.Circle(g.x, g.y, g.r, { c[1], c[2], c[3], fillA },
                { c[1], c[2], c[3], a }, warnW)
            UI.Circle(g.x, g.y, g.r * 0.55, nil, { c[1], c[2], c[3], math.floor(a * 0.30) }, 1)
        elseif g.kind == "corridor" then
            local dx, dy = math.cos(g.facing), math.sin(g.facing)
            local nx, ny = -dy * g.width / 2, dx * g.width / 2
            local x1, y1 = g.x + nx, g.y + ny
            local x2, y2 = g.x - nx, g.y - ny
            local x3, y3 = g.x + dx * g.len - nx, g.y + dy * g.len - ny
            local x4, y4 = g.x + dx * g.len + nx, g.y + dy * g.len + ny
            nvgBeginPath(S.ctx)
            nvgMoveTo(S.ctx, x1, y1)
            nvgLineTo(S.ctx, x2, y2)
            nvgLineTo(S.ctx, x3, y3)
            nvgLineTo(S.ctx, x4, y4)
            nvgClosePath(S.ctx)
            nvgFillColor(S.ctx, nvgRGBA(c[1], c[2], c[3], math.floor(fillA * 0.55)))
            nvgFill(S.ctx)
            nvgBeginPath(S.ctx)
            nvgMoveTo(S.ctx, x1, y1)
            nvgLineTo(S.ctx, x2, y2)
            nvgLineTo(S.ctx, x3, y3)
            nvgLineTo(S.ctx, x4, y4)
            nvgClosePath(S.ctx)
            nvgStrokeColor(S.ctx, nvgRGBA(c[1], c[2], c[3], a))
            nvgStrokeWidth(S.ctx, 2)
            nvgStroke(S.ctx)
            UI.Line(g.x, g.y, g.x + dx * g.len, g.y + dy * g.len,
                { c[1], c[2], c[3], math.floor(a * 0.45) }, 1)
        elseif g.kind == "line" then
            UI.Line(g.x, g.y, g.x2, g.y2, { c[1], c[2], c[3], a }, 3)
            UI.Circle(g.x2, g.y2, 5, nil, { c[1], c[2], c[3], a }, warnW)
        end
    end
    -- 蓄力中的狙击：随蓄力增长的前方指示
    local ch = cs.snipeCharge
    if ch then
        local prog = math.min(1, ch.t / math.max(0.05, ch.dur))
        local len = 120 + (900 - 120) * prog
        local pulse = 0.55 + 0.45 * math.sin(cs.time * 16)
        local a = math.floor(70 + 110 * pulse * prog)
        local c = { 255, 230, 150 }
        UI.Line(ch.x, ch.y, ch.x + math.cos(ch.facing) * len, ch.y + math.sin(ch.facing) * len,
            { c[1], c[2], c[3], a }, 3)
        UI.Circle(ch.x, ch.y, 26 + 10 * prog, nil, { c[1], c[2], c[3], a }, 3)
    end
end

local function DrawBolts(cs)
    for _, b in ipairs(cs.bolts or {}) do
        local k = math.min(1, b.t / b.life)
        local a = math.floor(240 * (1 - k))
        local c = b.color
        -- 外层辉光
        nvgBeginPath(S.ctx)
        for i, p in ipairs(b.pts) do
            if i == 1 then nvgMoveTo(S.ctx, p.x, p.y) else nvgLineTo(S.ctx, p.x, p.y) end
        end
        nvgStrokeColor(S.ctx, nvgRGBA(c[1], c[2], c[3], math.floor(a * 0.30)))
        nvgStrokeWidth(S.ctx, 7)
        nvgStroke(S.ctx)
        -- 内层亮线
        nvgBeginPath(S.ctx)
        for i, p in ipairs(b.pts) do
            if i == 1 then nvgMoveTo(S.ctx, p.x, p.y) else nvgLineTo(S.ctx, p.x, p.y) end
        end
        nvgStrokeColor(S.ctx, nvgRGBA(255, 255, 240, a))
        nvgStrokeWidth(S.ctx, 2)
        nvgStroke(S.ctx)
    end
end

local function DrawSpearShots(cs)
    for _, s in ipairs(cs.spearShots or {}) do
        local ang = math.atan(s.diry, s.dirx)
        local bx = s.x - math.cos(ang) * 26
        local by = s.y - math.sin(ang) * 26
        local tx = s.x + math.cos(ang) * 26
        local ty = s.y + math.sin(ang) * 26
        nvgBeginPath(S.ctx)
        nvgMoveTo(S.ctx, bx, by)
        nvgLineTo(S.ctx, tx, ty)
        nvgStrokeColor(S.ctx, nvgRGBA(255, 210, 150, 235))
        nvgStrokeWidth(S.ctx, 5)
        nvgStroke(S.ctx)
        nvgBeginPath(S.ctx)
        nvgCircle(S.ctx, s.x, s.y, 16)
        nvgFillColor(S.ctx, nvgRGBA(255, 220, 160, 45))
        nvgFill(S.ctx)
    end
    for _, f in ipairs(cs.spearFields or {}) do
        local k = math.min(1, f.t / f.life)
        local a = math.floor(120 * (1 - k))
        UI.Circle(f.x, f.y, f.r, { 255, 200, 120, math.floor(a * 0.12) },
            { 255, 205, 135, a }, 2)
        for i = 1, 4 do
            local ang = cs.time * 2 + i * math.pi / 2
            local px = f.x + math.cos(ang) * f.r * 0.7
            local py = f.y + math.sin(ang) * f.r * 0.7
            UI.Line(f.x, f.y, px, py, { 255, 220, 160, math.floor(a * 0.5) }, 2)
        end
    end
end

local function DrawRangedFx(cs)
    for _, h in ipairs(cs.hazardFields or {}) do
        -- 怪物地面：按类型上色 + 呼吸脉动 + 内圈 + 冒泡，站进去一眼能看出来
        local k = math.min(1, h.t / h.life)
        local fade = 1 - k
        local col = { 196, 152, 96 }                       -- 脓水（脓肿岩行者）
        if h.kind == "rot" then
            col = { 152, 182, 96 }                          -- 腐液（疫蚀石魔）
        elseif h.kind == "decay" then
            col = { 178, 122, 218 }                         -- 衰竭疫域（瘟衰巨像）
        end
        local pulse = 0.5 + 0.5 * math.sin(cs.time * 6 + (h.x + h.y) * 0.01)
        local a = math.floor((150 + 70 * pulse) * fade)
        UI.Circle(h.x, h.y, h.r, { col[1], col[2], col[3], math.floor(a * 0.32) },
            { col[1], col[2], col[3], a }, 3)
        UI.Circle(h.x, h.y, h.r * 0.6, nil, { col[1], col[2], col[3], math.floor(a * 0.5) }, 2)
        for i = 1, 5 do
            local ang = cs.time * 1.7 + i * (math.pi * 2 / 5)
            local rr = h.r * (0.28 + 0.5 * ((i % 3) / 3))
            UI.Circle(h.x + math.cos(ang) * rr, h.y + math.sin(ang) * rr, 3,
                { col[1], col[2], col[3], math.floor(a * 0.85) })
        end
    end
    for _, tr in ipairs(cs.rangerTraps or {}) do
        -- 夹子外形：底座 + 上下两片锯齿夹颚 + 中心触发板
        local glow = 150 + math.floor(80 * (0.5 + 0.5 * math.sin(cs.time * 10)))
        UI.Circle(tr.x, tr.y, tr.r + 9, { 40, 70, 52, 90 }, { 90, 170, 115, 120 }, 2)
        DrawArcBand(tr.x, tr.y, tr.r - 7, tr.r, -math.pi + 0.22, -0.22,
            { 70, 130, 95, 55 }, { 170, 240, 190, glow }, 4)
        DrawArcBand(tr.x, tr.y, tr.r - 7, tr.r, 0.22, math.pi - 0.22,
            { 70, 130, 95, 55 }, { 170, 240, 190, glow }, 4)
        for i = 1, 8 do
            local ang = (i - 0.5) / 8 * math.pi * 2
            UI.Line(tr.x + math.cos(ang) * (tr.r - 9), tr.y + math.sin(ang) * (tr.r - 9),
                tr.x + math.cos(ang) * (tr.r + 4), tr.y + math.sin(ang) * (tr.r + 4),
                { 190, 245, 200, 190 }, 2)
        end
        UI.Circle(tr.x, tr.y, 7, { 150, 240, 170, 60 }, { 200, 250, 210, 200 }, 2)
    end
    for _, f in ipairs(cs.mageFields or {}) do
        local c = { 255, 235, 140 }
        if f.element == "fire" then c = { 255, 150, 90 }
        elseif f.element == "ice" then c = { 150, 220, 255 } end
        local k = math.min(1, f.t / f.life)
        local a = math.floor(110 * (1 - k))
        if f.breath then
            -- 龙息：扇形火幕 + 火焰序列帧跟着朝向走
            local facing = f.facing or 0
            local half = (f.arc or 0) / 2
            DrawSector(f.x, f.y, f.r, facing, half,
                nvgRGBA(255, 145, 70, math.floor(a * 0.30)), nil)
            DrawArcBand(f.x, f.y, f.r - 4, f.r, facing - half, facing + half,
                nil, { 255, 175, 100, a }, 2)
            -- 龙息：沿锥形铺三层错位的火焰，看起来是「持续喷」而不是一次爆开
            local breathe = cs.time * 6
            for k = 1, 3 do
                local d = f.r * (0.22 + 0.26 * (k - 1))
                local wob = math.sin(breathe + k * 1.7) * 0.12
                EffectArt.Draw("flame", cs.time * 2 + k, f.x + math.cos(facing + wob) * d,
                    f.y + math.sin(facing + wob) * d,
                    { rot = facing + wob, scale = 0.9 + 0.35 * k, alpha = 0.55 + 0.12 * k })
            end
        else
            if f.fx then
                -- 范围类特效按半径缩放，循环播放，贴着地面圈
                EffectArt.Draw(f.fx, cs.time, f.x, f.y, { scale = f.r / 70 })
            end
            if f.ember then
                -- 余烬：跳动的炭火 + 地面热圈
                local fl = 0.75 + 0.25 * math.sin(cs.time * 11 + f.x)
                EffectArt.Draw("burn", cs.time * 1.5, f.x, f.y, { scale = f.r / 90, alpha = 0.9 * fl })
            end
            UI.Circle(f.x, f.y, f.r, { c[1], c[2], c[3], math.floor(a * 0.18) },
                { c[1], c[2], c[3], a }, 2)
        end
    end
    for _, pr in ipairs(cs.projs or {}) do
        local c = pr.color
        local ang = math.atan(pr.vy, pr.vx)
        if pr.kind == "arrow" then
            local alen = pr.len or 16
            local x1 = pr.x - math.cos(ang) * alen
            local y1 = pr.y - math.sin(ang) * alen
            local x2 = pr.x + math.cos(ang) * alen
            local y2 = pr.y + math.sin(ang) * alen
            UI.Line(x1, y1, x2, y2, { c[1], c[2], c[3], 240 }, 3)
            UI.Circle(x2, y2, 3, { 255, 255, 255, 230 })
        elseif pr.fx and EffectArt.Draw(pr.fx, cs.time, pr.x, pr.y, { rot = ang }) then
            -- 用序列帧画（素材朝右，按速度方向旋转）
        else
            UI.Circle(pr.x, pr.y, pr.r, { c[1], c[2], c[3], 200 },
                { c[1], c[2], c[3], 255 }, 2)
            UI.Circle(pr.x, pr.y, pr.r + 5, { c[1], c[2], c[3], 45 })
        end
    end
    for _, fx in ipairs(cs.fx or {}) do
        if (fx.delay or 0) <= 0 then
            EffectArt.Draw(fx.id, fx.t, fx.x, fx.y,
                { rot = fx.rot, scale = fx.scale, alpha = fx.alpha })
        end
    end
end

local function DrawEffects(cs)
    for _, e in ipairs(cs.effects) do
        local a = math.floor(255 * (1 - e.t / e.life))
        nvgBeginPath(S.ctx)
        nvgCircle(S.ctx, e.x, e.y, e.r)
        nvgFillColor(S.ctx, nvgRGBA(e.color[1], e.color[2], e.color[3], a))
        nvgFill(S.ctx)
    end
    for _, t in ipairs(cs.texts) do
        local a = math.floor(255 * (1 - t.t / t.life))
        UI.Text(t.x + 2, t.y + 2, t.size, t.text, { 0, 0, 0, math.floor(a * 0.65) },
            NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        UI.Text(t.x, t.y, t.size, t.text, { t.color[1], t.color[2], t.color[3], a },
            NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    end
end

local function DrawDepthSorted(cs)
    local list = cs._depthList
    if not list then
        list = {}
        cs._depthList = list
    end
    local n = 0
    local function push(y, kind, ref)
        n = n + 1
        local it = list[n]
        if not it then
            it = {}
            list[n] = it
        end
        it.y = y
        it.kind = kind
        it.ref = ref
    end
    for _, pr in ipairs(cs.props or {}) do
        push(pr.y, 1, pr)
    end
    for _, e in ipairs(cs.enemies) do
        push(e.y + (e.radius or 14), 2, e)
    end
    if cs.player then
        push(cs.player.y + (cs.player.radius or 14), 3, cs.player)
    end
    for i = n + 1, #list do
        list[i] = nil
    end
    table.sort(list, function(a, b)
        if a.y ~= b.y then return a.y < b.y end
        return a.kind < b.kind -- 同一基线时：障碍 < 敌人 < 玩家
    end)
    for i = 1, n do
        local it = list[i]
        if it.kind == 1 then
            DrawProp(cs, it.ref)
        elseif it.kind == 2 then
            DrawEnemy(cs, it.ref)
        else
            DrawPlayer(cs)
        end
    end
end

local function DrawAimPreview(cs)
    local aim = cs.aim
    if not aim then return end
    local p = cs.player
    local spec = aim.spec
    local ready = aim.t >= AimHoldValue() or aim.moved
    local k = ready and 1 or 0.45
    local function a(v) return math.floor(v * k) end
    if spec.selfCentered then
        UI.Circle(p.x, p.y, spec.r, { 150, 240, 190, a(30) },
            { 190, 250, 210, a(200) }, 3)
        return
    end
    if spec.mode == "point" then
        UI.Circle(aim.point.x, aim.point.y, spec.r, { 150, 240, 170, a(40) },
            { 200, 252, 215, a(225) }, 3)
        UI.Line(p.x, p.y, aim.point.x, aim.point.y, { 200, 252, 215, a(120) }, 2)
        UI.Circle(aim.point.x, aim.point.y, 7, nil, { 235, 255, 240, a(240) }, 2)
        for i = 1, 4 do
            local ang = i * math.pi / 2
            UI.Line(aim.point.x + math.cos(ang) * (spec.r - 10), aim.point.y + math.sin(ang) * (spec.r - 10),
                aim.point.x + math.cos(ang) * (spec.r + 6), aim.point.y + math.sin(ang) * (spec.r + 6),
                { 200, 252, 215, a(180) }, 2)
        end
    else
        DrawSector(p.x, p.y, spec.range, aim.angle, spec.arc / 2,
            nvgRGBA(130, 210, 255, a(30)), nvgRGBA(205, 240, 255, a(180)), 3)
        UI.Line(p.x, p.y, p.x + math.cos(aim.angle) * spec.range,
            p.y + math.sin(aim.angle) * spec.range, { 215, 242, 255, a(130) }, 2)
    end
    if ready then
        UI.Text(p.x, p.y - p.radius - 54, 13, "松手释放",
            { 210, 240, 255, 220 }, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    end
end

-- 导出
M.DrawFloor = DrawFloor
M.DrawProp = DrawProp
M.DrawWalls = DrawWalls
M.DrawEnemy = DrawEnemy
M.DrawPlayer = DrawPlayer
M.DrawBullets = DrawBullets
M.DrawWindWaves = DrawWindWaves
M.DrawPhantoms = DrawPhantoms
M.DrawTrails = DrawTrails
M.DrawSlashes = DrawSlashes
M.DrawRings = DrawRings
M.DrawTelegraphs = DrawTelegraphs
M.DrawBolts = DrawBolts
M.DrawSpearShots = DrawSpearShots
M.DrawRangedFx = DrawRangedFx
M.DrawEffects = DrawEffects
M.DrawDepthSorted = DrawDepthSorted
M.DrawAimPreview = DrawAimPreview

return M
