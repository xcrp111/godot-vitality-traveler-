-- CollEditor.lua — 主城场景的临时编辑器：直接在游戏里画碰撞箱 / 建筑遮挡层的轮廓。
-- 打开：菜单里按 B。
--   形状：矩形（默认）或多边形，顶部按钮 / P 键切换
--   矩形：左键拖一个框
--   多边形：左键逐点加，点回第一个点（或右键）闭合
--   右键：点在图形上就删掉它；正在画多边形时右键 = 取消这一笔
--   Tab 切「碰撞箱 / 遮挡层」，导出写 .tmp/collision_edit.lua
local Config = require "Config"
local UI = require "UI"
local S = require "State"
local SceneUI = require "SceneUI"

local CollEditor = {}

local SNAP = 4          -- 坐标吸附（像素）
local MIN_SIZE = 8      -- 太小的手抖不要
local CLOSE_DIST = 16   -- 多边形点回起点多近算闭合

local MODES = {
    { id = "collision", name = "碰撞箱",   color = { 255, 90, 90 } },
    { id = "occluder",  name = "遮挡层",   color = { 110, 190, 255 } },
    { id = "spot",      name = "高光范围", color = { 255, 215, 90 } },
}

local SHAPES = {
    { name = "矩形",   color = { 240, 220, 120 } },
    { name = "多边形", color = { 150, 240, 180 } },
}

local function st()
    if type(S.collEdit) ~= "table" then
        S.collEdit = { on = false, mode = 1, shape = 1, rects = { {}, {}, {} }, drag = nil, poly = nil }
    end
    local s = S.collEdit
    if type(s.rects) ~= "table" then s.rects = { {}, {}, {} } end
    for i = 1, #MODES do
        if type(s.rects[i]) ~= "table" then s.rects[i] = {} end
    end
    if s.shape == nil then s.shape = 1 end
    return s
end

local function list()
    return st().rects[st().mode]
end

--- 屏幕设计坐标 -> 世界坐标
local function toWorld(dx, dy)
    local camX, camY = SceneUI.Camera()
    local z = SceneUI.ZoomLevel()
    return dx / z + camX, dy / z + camY
end

--- 世界坐标 -> 屏幕设计坐标
local function toScreen(wx, wy)
    local camX, camY = SceneUI.Camera()
    local z = SceneUI.ZoomLevel()
    return (wx - camX) * z, (wy - camY) * z
end

local function snap(v)
    return math.floor(v / SNAP + 0.5) * SNAP
end

--- 形状的包围盒
local function shapeBBox(sh)
    if sh.pts then
        local x0, y0, x1, y1 = math.huge, math.huge, -math.huge, -math.huge
        for i = 1, #sh.pts, 2 do
            local x, y = sh.pts[i], sh.pts[i + 1]
            if x < x0 then x0 = x end
            if x > x1 then x1 = x end
            if y < y0 then y0 = y end
            if y > y1 then y1 = y end
        end
        return x0, y0, x1 - x0, y1 - y0
    end
    return sh.x, sh.y, sh.w, sh.h
end

--- 点是否在形状里
local function hitShape(sh, wx, wy, pad)
    pad = pad or 0
    local x, y, w, h = shapeBBox(sh)
    if wx < x - pad or wx > x + w + pad or wy < y - pad or wy > y + h + pad then
        return false
    end
    if not sh.pts then return true end
    -- 多边形：射线法
    local pts = sh.pts
    local n = #pts / 2
    local inside = false
    local j = n
    for i = 1, n do
        local xi, yi = pts[i * 2 - 1], pts[i * 2]
        local xj, yj = pts[j * 2 - 1], pts[j * 2]
        if ((yi > wy) ~= (yj > wy)) and (wx < (xj - xi) * (wy - yi) / (yj - yi) + xi) then
            inside = not inside
        end
        j = i
    end
    return inside
end

---@return boolean
function CollEditor.Active()
    return st().on == true
end

function CollEditor.Toggle()
    local s = st()
    s.on = not s.on
    s.drag = nil
    s.poly = nil
    if s.on then
        -- 打开时把运行时现有的碰撞箱 / 遮挡层载进来，画完再整体换回去（只加不删）
        local coll, occ = SceneUI.ExportShapes()
        s.rects[1], s.rects[2] = coll, occ
        UI.SetToast("碰撞编辑器：开（载入了现有 " .. #coll .. " 条碰撞 / " .. #occ .. " 条遮挡）", 2.4)
    else
        -- 关掉就直接生效：写回运行时 + 落一份文件（重启后按文件里的数据贴回代码）
        SceneUI.ApplyEditorShapes(s.rects[1], s.rects[2])
        CollEditor.Export()
        UI.SetToast("已写回运行时，并存到 .tmp/collision_edit.lua", 2.6)
    end
end

function CollEditor.Mode()
    return st().mode
end

function CollEditor.SetMode(m)
    local s = st()
    s.mode = math.max(1, math.min(#MODES, m))
    s.drag = nil
    s.poly = nil
end

--- 切到下一层
function CollEditor.NextMode()
    CollEditor.SetMode(st().mode % #MODES + 1)
end

function CollEditor.Shape()
    return st().shape
end

function CollEditor.SetShape(m)
    local s = st()
    s.shape = math.max(1, math.min(#SHAPES, m))
    s.drag = nil
    s.poly = nil
    UI.SetToast("形状：" .. SHAPES[s.shape].name, 1.2)
end

--- 导出到 .tmp/collision_edit.lua
function CollEditor.Export()
    local s = st()
    local lines = { "-- 碰撞编辑器导出（" .. (S.data and S.data.dayKey or "") .. "）" }

    local function dumpShape(sh)
        if sh.pts then
            local t = {}
            for i = 1, #sh.pts do t[i] = tostring(math.floor(sh.pts[i])) end
            return "    { pts = { " .. table.concat(t, ", ") .. " } },"
        end
        return string.format("    { %d, %d, %d, %d },", sh.x, sh.y, sh.w, sh.h)
    end

    local function dumpList(title, idx)
        lines[#lines + 1] = ""
        lines[#lines + 1] = title
        lines[#lines + 1] = "local " .. ({ "COLLISION_BLOCKS", "OCCLUDER_BLOCKS", "SPOT_AREAS" })[idx] .. " = {"
        for _, sh in ipairs(s.rects[idx]) do
            lines[#lines + 1] = dumpShape(sh)
        end
        lines[#lines + 1] = "}"
    end

    dumpList("-- 碰撞箱：矩形 { x, y, w, h }；多边形 { pts = { x1,y1, x2,y2, ... } }", 1)
    dumpList("-- 建筑遮挡层：同上，baseY 取形状最低点", 2)
    dumpList("-- 交互点的高光/悬停范围：矩形或多边形，贴到 SPOTS 的 ground 上", 3)
    lines[#lines + 1] = ""
    lines[#lines + 1] = "return { collision = COLLISION_BLOCKS, occluders = OCCLUDER_BLOCKS, spots = SPOT_AREAS }"

    local text = table.concat(lines, "\n")
    local ok = false
    for _, p in ipairs({ ".tmp/collision_edit.lua", "../.tmp/collision_edit.lua", "collision_edit.lua" }) do
        if not ok then
            pcall(function()
                local f = File(p, FILE_WRITE)
                if f and f:IsOpen() then
                    f:WriteString(text)
                    f:Close()
                    ok = p
                end
            end)
        end
    end
    print(text)
    if ok then
        UI.SetToast("已导出：" .. tostring(ok), 2.6)
    else
        UI.SetToast("写文件失败，内容已打到控制台", 2.6)
    end
end

function CollEditor.Clear()
    local l = list()
    for i = #l, 1, -1 do l[i] = nil end
    local s = st()
    s.drag = nil
    s.poly = nil
    UI.SetToast("已清空当前层", 1.6)
end

-- ---------------------------------------------------------------- 交互
---@param phase string "down" | "move" | "up"
---@return boolean 是否消费了这次指针事件
function CollEditor.Pointer(phase, dx, dy, button)
    if not CollEditor.Active() then return false end
    local s = st()

    -- 顶部工具条上的按钮先交给 UI 系统
    if UI.Hit and UI.Hit(dx, dy) then
        if phase == "down" then
            UI.PointerDown(dx, dy, button or 1)
        elseif phase == "up" then
            UI.PointerUp(dx, dy)
        end
        return true
    end

    local wx, wy = toWorld(dx, dy)
    local isLeft = (button == nil) or (button == (MOUSEB_LEFT or 1))

    if phase == "down" then
        if not isLeft then
            -- 右键：正在画多边形 → 取消；否则删掉点中的形状
            if s.poly then
                s.poly = nil
                UI.SetToast("已取消这一笔", 1.2)
            else
                for i = #list(), 1, -1 do
                    if hitShape(list()[i], wx, wy) then
                        table.remove(list(), i)
                        UI.SetToast("已删掉 1 个", 1.2)
                        break
                    end
                end
            end
            return true
        end

        if s.shape == 2 then
            -- 多边形：点回起点附近就闭合
            if s.poly and #s.poly >= 6 then
                local x0, y0 = s.poly[1], s.poly[2]
                local ddx, ddy = wx - x0, wy - y0
                if ddx * ddx + ddy * ddy <= CLOSE_DIST * CLOSE_DIST then
                    local pts = s.poly
                    s.poly = nil
                    if #pts >= 6 then
                        table.insert(list(), { pts = pts })
                        UI.SetToast("加好一个多边形（" .. (#pts / 2) .. " 个点）", 1.6)
                    end
                    return true
                end
            end
            s.poly = s.poly or {}
            table.insert(s.poly, snap(wx))
            table.insert(s.poly, snap(wy))
            return true
        end

        s.drag = { x0 = snap(wx), y0 = snap(wy), x1 = snap(wx), y1 = snap(wy) }
        return true
    elseif phase == "move" then
        if s.drag then
            s.drag.x1 = snap(wx)
            s.drag.y1 = snap(wy)
            return true
        end
        if s.poly then return true end
        return false
    elseif phase == "up" then
        if s.drag then
            local d = s.drag
            s.drag = nil
            local x = math.min(d.x0, d.x1)
            local y = math.min(d.y0, d.y1)
            local w = math.abs(d.x1 - d.x0)
            local h = math.abs(d.y1 - d.y0)
            if w >= MIN_SIZE and h >= MIN_SIZE then
                table.insert(list(), { x = x, y = y, w = w, h = h })
                UI.SetToast(string.format("加了 1 个矩形：%d,%d %dx%d", x, y, w, h), 1.6)
            end
            return true
        end
        return false
    end
    return false
end

-- ---------------------------------------------------------------- 绘制（屏幕空间）
function CollEditor.Draw()
    if not CollEditor.Active() then return end
    local s = st()
    local ctx = S.ctx
    local z = SceneUI.ZoomLevel()

    nvgBeginPath(ctx)
    nvgRect(ctx, 0, 0, Config.DESIGN_W, Config.DESIGN_H)
    nvgFillColor(ctx, nvgRGBA(6, 8, 14, 60))
    nvgFill(ctx)

    local function drawShape(sh, col, alpha, fillAlpha, label)
        local x, y, w, h = shapeBBox(sh)
        local sx, sy = toScreen(x, y)
        local sw, sh2 = w * z, h * z
        if sh.pts then
            nvgBeginPath(ctx)
            local first = true
            for i = 1, #sh.pts, 2 do
                local px, py = toScreen(sh.pts[i], sh.pts[i + 1])
                if first then nvgMoveTo(ctx, px, py); first = false else nvgLineTo(ctx, px, py) end
            end
            nvgClosePath(ctx)
            nvgFillColor(ctx, nvgRGBA(col[1], col[2], col[3], fillAlpha))
            nvgFill(ctx)
            nvgStrokeColor(ctx, nvgRGBA(col[1], col[2], col[3], alpha))
            nvgStrokeWidth(ctx, 2)
            nvgStroke(ctx)
        else
            nvgBeginPath(ctx)
            nvgRect(ctx, sx, sy, sw, sh2)
            nvgFillColor(ctx, nvgRGBA(col[1], col[2], col[3], fillAlpha))
            nvgFill(ctx)
            nvgStrokeColor(ctx, nvgRGBA(col[1], col[2], col[3], alpha))
            nvgStrokeWidth(ctx, 2)
            nvgStroke(ctx)
        end
        if label then UI.Text(sx + 4, sy + 3, 12, label, { 255, 240, 190 }) end
    end

    -- 两层都画：当前层亮，另一层淡
    for mi, m in ipairs(MODES) do
        local on = (mi == s.mode)
        for i, sh in ipairs(s.rects[mi]) do
            drawShape(sh, m.color, on and 235 or 150, on and 46 or 26, on and tostring(i) or nil)
        end
    end

    -- 正在拖的矩形
    if s.drag then
        local d = s.drag
        local x0, y0 = toScreen(math.min(d.x0, d.x1), math.min(d.y0, d.y1))
        local x1, y1 = toScreen(math.max(d.x0, d.x1), math.max(d.y0, d.y1))
        nvgBeginPath(ctx)
        nvgRect(ctx, x0, y0, x1 - x0, y1 - y0)
        nvgFillColor(ctx, nvgRGBA(255, 255, 255, 40))
        nvgFill(ctx)
        nvgStrokeColor(ctx, nvgRGBA(255, 255, 255, 220))
        nvgStrokeWidth(ctx, 2)
        nvgStroke(ctx)
        UI.Text((x0 + x1) / 2, y0 - 18, 13,
            string.format("%d × %d", math.abs(d.x1 - d.x0), math.abs(d.y1 - d.y0)),
            { 255, 255, 255 }, NVG_ALIGN_CENTER + NVG_ALIGN_TOP)
    end

    -- 正在画的多边形：已有点 + 连线 + 到鼠标的预览线
    if s.poly then
        local pts = s.poly
        nvgBeginPath(ctx)
        local first = true
        for i = 1, #pts, 2 do
            local px, py = toScreen(pts[i], pts[i + 1])
            if first then nvgMoveTo(ctx, px, py); first = false else nvgLineTo(ctx, px, py) end
        end
        if #pts >= 2 then
            local hx = (S.hover and S.hover.x) or 0
            local hy = (S.hover and S.hover.y) or 0
            nvgLineTo(ctx, hx, hy)
        end
        nvgStrokeColor(ctx, nvgRGBA(160, 255, 200, 230))
        nvgStrokeWidth(ctx, 2)
        nvgStroke(ctx)
        for i = 1, #pts, 2 do
            local px, py = toScreen(pts[i], pts[i + 1])
            local firstPt = (i == 1)
            UI.Circle(px, py, firstPt and 6 or 3.5,
                firstPt and { 120, 255, 180, 255 } or { 220, 255, 240, 230 })
        end
        UI.Text(Config.DESIGN_W / 2, 96, 13,
            string.format("多边形：已点 %d 个点，点回起点或按右键闭合", #pts / 2),
            { 170, 255, 210 }, NVG_ALIGN_CENTER + NVG_ALIGN_TOP)
    end

    -- 顶部工具条
    UI.Panel(0, 0, Config.DESIGN_W, 70, 0, { 12, 12, 18, 230 }, nil, 0)
    UI.Text(24, 12, 18, "碰撞编辑器", S.col.gold)
    UI.Text(150, 16, 12, "左键画 · 右键删/取消 · Tab 切层 · P 切形状 · B 关闭", S.col.dim)

    local bx = 24
    local by = 40
    for i, m in ipairs(MODES) do
        local on = (i == s.mode)
        UI.Button("coll_mode_" .. i, bx, by, 106, 24,
            m.name .. " " .. #s.rects[i], function() CollEditor.SetMode(i) end,
            {
                fontSize = 12, radius = 6,
                fill = on and { m.color[1] // 2, m.color[2] // 2, m.color[3] // 2, 255 } or { 30, 28, 40, 255 },
                stroke = on and { m.color[1], m.color[2], m.color[3] } or S.col.line,
            })
        bx = bx + 114
    end
    for i, sh in ipairs(SHAPES) do
        local on = (i == s.shape)
        UI.Button("coll_shape_" .. i, bx, by, 86, 24, sh.name, function() CollEditor.SetShape(i) end,
            {
                fontSize = 12, radius = 6,
                fill = on and { 46, 66, 50, 255 } or { 30, 28, 40, 255 },
                stroke = on and sh.color or S.col.line,
            })
        bx = bx + 94
    end

    UI.Button("coll_export", Config.DESIGN_W - 300, by, 130, 24, "导出 Lua", function()
        CollEditor.Export()
    end, { fontSize = 12, radius = 6, fill = { 40, 70, 46, 255 }, stroke = S.col.green })
    UI.Button("coll_clear", Config.DESIGN_W - 162, by, 70, 24, "清空", function()
        CollEditor.Clear()
    end, { fontSize = 12, radius = 6, fill = { 64, 40, 40, 255 } })
    UI.Button("coll_close", Config.DESIGN_W - 84, by, 60, 24, "关闭", function()
        CollEditor.Toggle()
    end, { fontSize = 12, radius = 6 })

    -- 底部坐标提示
    local hx = (S.hover and S.hover.x) or 0
    local hy = (S.hover and S.hover.y) or 0
    local wx, wy = toWorld(hx, hy)
    UI.Panel(0, Config.DESIGN_H - 30, Config.DESIGN_W, 30, 0, { 12, 12, 18, 220 }, nil, 0)
    UI.Text(24, Config.DESIGN_H - 24, 12,
        string.format("鼠标 %d, %d   层：%s（%d）   形状：%s   缩放 %d%%",
            math.floor(wx), math.floor(wy), MODES[s.mode].name, #list(),
            SHAPES[s.shape].name, math.floor(SceneUI.ZoomLevel() * 100 + 0.5)), S.col.cyan)
end

return CollEditor
