-- SceneUI.lua — 主界面场景（相机跟随的可移动小人）
-- 素材来自 game-health（assets/art/）
--   art/home_bg.jpg     场景背景（2282x1280，世界坐标 = 背景像素坐标）
--   art/hero_idle.png   法师待机 6 帧（2081x561，每帧约 346.8x561）
--   art/hero_walk.png   法师走路 10 帧（6000x1000，每帧 600x1000）
-- 操作：WASD / 方向键移动，点击地面走过去，走近物件按 E（或点气泡）交互
--
-- 坐标系约定：世界坐标 = 背景图像素坐标（左上角 0,0，右下角 2282,1280）
-- 相机永远把人物放在屏幕正中；人物不会走出 GROUND 范围

local Config = require "Config"
local Save = require "Save"
local UI = require "UI"
local S = require "State"
local Art = require "Art"
local CharArt = require "CharArt"
local Economy = require "Economy"
local Pet = require "Pet"
local FarmWalk = require "FarmWalk"
local Cloud = require "Cloud"
local Collision = require "Collision"

local SceneUI = {}

-- ---------------------------------------------------------------- 世界与相机
SceneUI.WORLD_W = 2282
SceneUI.WORLD_H = 1280
local VIEW_W, VIEW_H = 1280, 720          -- 设计画布大小

local SPEED = 245                          -- 世界像素 / 秒
local GROUND = { minX = 70, maxX = 2212, minY = 100, maxY = 1316 }

-- ---------------------------------------------------------------- 人物精灵
-- 两张精灵表里角色本体的位置/大小都不一样：
--   idle：6 帧，帧宽 2081/6 ≈ 346.8，本体约 415px 高，脚底在 y≈497
--   walk：9 帧，帧宽 6000/9 ≈ 666.7，本体约 468px 高，脚底在 y≈701
--   注意 walk 是 9 帧不是 10 帧（6000 宽 ÷ 9 = 666.7，按 600 切会把相邻帧切进来）
-- 所以每帧都给一个「本体中心 x + 脚底 y」锚点：按 unitH 统一缩放，
-- 再把锚点钉在人物的世界坐标上 —— 待机和走路的高度、站位完全对得上，
-- 走路时也不会因为残影把角色推歪（源图每帧本体中心 x 在 327~332 之间小漂移）。
local HERO = {
    charH = 82,                            -- 角色本体在屏幕上的高度（设计像素）
    idle = {
        path = "art/hero_idle.png", frames = 6, fw = 2081 / 6, fh = 561,
        unitH = 414.8, fps = 5,
        anchors = {
            { 187.9, 497 }, { 196.8, 498 }, { 191.1, 490 },
            { 180.9, 498 }, { 176.5, 499 }, { 160.6, 496 },
        },
    },
    walk = {
        path = "art/hero_walk.png", frames = 9, fw = 6000 / 9, fh = 1000,
        unitH = 468.1, fps = 13,
        -- 锚点是扫描出来的：每帧本体重心 x + 统一脚底 y（F5 的 712 是脚后残影，不收进来，免得上下一跳）
        anchors = {
            { 330.7, 701 }, { 330.0, 701 }, { 328.6, 701 }, { 331.6, 701 },
            { 327.5, 701 }, { 330.1, 701 }, { 330.8, 701 }, { 327.0, 701 },
            { 332.4, 701 },
        },
    },
}
SceneUI.HERO = HERO

-- ---------------------------------------------------------------- 建筑碰撞盒
-- 全部按背景图像素量的（x, y, w, h），人物脚底不会踩进这些矩形
-- 2026-11-28 用「碰撞编辑器」画完导出的（.tmp/collision_edit.lua）；多边形用 pts = { x1,y1, ... }
-- 规则（Y 定的）：编辑器导出的数据只在原有基础上**追加**，不替换、不删减；
-- 要删哪条他会明确说。
local OBSTACLES = {
    -- 营地（2026-11-28 第一批）
    { name = "营地·上墙",   x = 632,  y = 280, w = 576, h = 12  },
    { name = "营地·下墙左", x = 632,  y = 524, w = 180, h = 12  },
    { name = "营地·下墙右", x = 1000, y = 524, w = 208, h = 12  },
    { name = "营地·右墙",   x = 1192, y = 292, w = 16,  h = 232 },
    { name = "营地·左墙",   x = 632,  y = 292, w = 16,  h = 232 },
    { name = "营地·房身",   x = 708,  y = 324, w = 424, h = 112 },
    { name = "营地·房角左", x = 708,  y = 436, w = 36,  h = 20  },
    { name = "营地·房角右", x = 1000, y = 436, w = 36,  h = 20  },
    { name = "营地·门阶",   x = 940,  y = 460, w = 48,  h = 24  },
    -- 石门 + 祭坛院子（2026-11-28 第二批）
    { name = "石门·上栏",   x = 1144, y = 916,  w = 396, h = 16  },
    { name = "祭坛院·左墙", x = 1692, y = 804,  w = 20,  h = 208 },
    { name = "祭坛院·下左", x = 1708, y = 988,  w = 144, h = 24  },
    { name = "祭坛院·下右", x = 1912, y = 988,  w = 160, h = 24  },
    { name = "祭坛院·右墙", x = 2044, y = 708,  w = 28,  h = 284 },
    { name = "祭坛院·上墙", x = 1712, y = 800,  w = 340, h = 28  },
    { name = "祭坛·台身",   x = 1788, y = 820,  w = 184, h = 72  },
    { name = "祭坛院·角",   x = 1692, y = 772,  w = 24,  h = 32  },
    -- 第三批（2026-11-28）
    { name = "箱·1",        x = 1512, y = 572,  w = 64,  h = 40  },
    { name = "公会·右柱",   x = 2004, y = 280,  w = 24,  h = 160 },
    { name = "公会·上墙",   x = 1596, y = 280,  w = 408, h = 20  },
    { name = "公会·房身",   x = 1656, y = 340,  w = 312, h = 236 },
    { name = "箱·2",        x = 1184, y = 576,  w = 48,  h = 48  },
    { name = "箱·3",        x = 1248, y = 576,  w = 48,  h = 48  },
    { name = "石·1",        pts = { 1320, 564, 1320, 584, 1328, 596, 1356, 596, 1364, 588, 1368, 580, 1368, 564, 1356, 552, 1340, 548 } },
    -- 第四批（2026-11-30）
    { name = "石门·外形",   pts = { 1100, 1044, 1100, 1268, 1116, 1268, 1116, 1260, 1156, 1260, 1156, 1240, 1124, 1240, 1124, 1068, 1536, 1064, 1536, 1132, 1528, 1132, 1528, 1156, 1576, 1156, 1576, 1132, 1564, 1132, 1564, 1028, 1536, 1028, 1536, 1040, 1128, 1040, 1124, 1024, 1096, 1024 } },
    { name = "石门·房身",   x = 1164, y = 1088, w = 332, h = 136 },
    { name = "石门·门阶",   x = 1284, y = 1224, w = 92,  h = 16  },
    { name = "石门·右侧",   pts = { 1616, 932, 1636, 932, 1648, 944, 1652, 956, 1652, 968, 1644, 976, 1636, 984, 1608, 980, 1592, 968, 1592, 952, 1600, 940 } },
    { name = "水晶台·轮廓", pts = { 772, 1028, 772, 1068, 764, 1072, 756, 1080, 748, 1084, 752, 1108, 764, 1120, 788, 1116, 796, 1100, 804, 1100, 808, 1108, 828, 1108, 828, 1112, 848, 1112, 848, 1116, 892, 1116, 892, 1108, 916, 1108, 916, 1100, 928, 1100, 928, 1096, 936, 1096, 940, 1088, 948, 1084, 952, 1080, 952, 1024, 920, 1000, 800, 1000, 800, 1004, 792, 1004, 792, 1008, 784, 1012 } },
    { name = "喷泉·轮廓",   pts = { 868, 884, 912, 916, 956, 916, 1004, 896, 1008, 832, 956, 812, 916, 812, 872, 840 } },
    { name = "木箱·右2",    x = 1016, y = 844,  w = 80,  h = 60  },
    { name = "木箱·左2",    x = 780,  y = 840,  w = 76,  h = 68  },
}

-- 白块那批也不再加载了（数据留在 scripts/Collision.lua，要用就把下面的循环放回来）
local SKIP_ZONES = {}

local function inSkip(x, y, w, h)
    for _, z in ipairs(SKIP_ZONES) do
        if x >= z[1] and y >= z[2] and x + w <= z[1] + z[3] and y + h <= z[2] + z[4] then
            return true
        end
    end
    return false
end

-- 需要恢复白块碰撞时，把这段的注释去掉：
-- for _, b in ipairs(Collision) do
--     if not inSkip(b[1], b[2], b[3], b[4]) then
--         OBSTACLES[#OBSTACLES + 1] = {
--             name = "白块" .. b[5], x = b[1], y = b[2], w = b[3], h = b[4], tag = "W" .. b[5],
--         }
--     end
-- end

-- 给每个碰撞箱一个固定编号：G 键打开时画在框的左上角，删除时按这个号说就行。
for i, o in ipairs(OBSTACLES) do
    o.tag = o.tag or tostring(i)
end

-- ---------------------------------------------------------------- 交互点
-- ground = 地图上那个物件自己的范围（矩形 { x,y,w,h } 或 多边形 { pts = {...} }）。
-- hover 时直接用这个范围描边高亮（不再盖一层提亮贴图）。
local SPOTS = {
    -- 试炼之门：整栋石门建筑都是热区（2026-11-30 换成多边形轮廓）
    { id = "gate",   name = "试炼之门", icon = "门", x = 1350, y = 1215, r = 64,
      ground = { pts = { 1164, 1000, 1164, 1220, 1244, 1224, 1248, 1240, 1260, 1240, 1268, 1224, 1284, 1224, 1292, 1224, 1292, 1236, 1300, 1240, 1376, 1240, 1380, 1228, 1388, 1228, 1388, 1220, 1400, 1224, 1396, 1228, 1408, 1228, 1408, 1240, 1416, 1240, 1416, 1220, 1424, 1220, 1428, 1228, 1452, 1224, 1456, 1220, 1460, 1216, 1464, 1224, 1496, 1224, 1496, 1000, 1400, 952, 1256, 952 } },
      panel = "levels", hint = "进入关卡挑战", color = { 120, 200, 255 } },
    { id = "book",   name = "生命之书", icon = "书", x = 264,  y = 576,  r = 56,
      ground = { pts = { 212, 576, 212, 608, 248, 628, 300, 592, 300, 580, 304, 576, 304, 552, 272, 536 } },
      panel = "char",   hint = "查看角色",     color = { 255, 200, 120 } },
    { id = "sports", name = "运动之泉", icon = "泉", x = 853, y = 988, r = 92,
      ground = { pts = { 864, 884, 900, 912, 900, 980, 888, 988, 924, 1008, 924, 1036, 896, 1056, 828, 1056, 804, 1040, 804, 1004, 832, 984, 820, 968, 824, 912 } },
      panel = "sports", hint = "今日运动与步数结算", color = { 120, 240, 170 } },
    -- 营地：左上那栋大屋（走 S.camp，和顶部「营地」按钮同一条路径）
    { id = "camp",   name = "营地", icon = "营", x = 920, y = 420, r = 88,
      ground = { pts = { 704, 84, 716, 72, 736, 72, 748, 84, 748, 96, 764, 96, 768, 92, 836, 92, 836, 96, 996, 100, 996, 88, 1004, 76, 1028, 76, 1036, 88, 1036, 144, 1044, 144, 1044, 120, 1048, 116, 1116, 112, 1116, 148, 1140, 164, 1140, 220, 1132, 220, 1136, 316, 1140, 316, 1140, 348, 1136, 348, 1136, 436, 1128, 440, 1036, 440, 1036, 456, 1032, 456, 1000, 456, 1000, 436, 940, 436, 940, 456, 916, 460, 916, 448, 840, 448, 840, 460, 824, 460, 820, 452, 820, 436, 808, 436, 808, 428, 800, 428, 784, 424, 772, 432, 756, 432, 756, 444, 744, 444, 748, 456, 740, 456, 740, 460, 708, 460 } },
      open = function() S.camp = true; S.campTab = S.campTab or 1 end,
      hint = "进入营地", color = { 255, 170, 110 } },
    -- 公会：右上那栋大屋（走 S.guild）
    { id = "guild",  name = "公会", icon = "会", x = 1800, y = 545, r = 86,
      ground = { pts = { 1632, 204, 1656, 204, 1744, 164, 1824, 120, 1828, 116, 1828, 104, 1856, 104, 1856, 124, 1968, 184, 1972, 448, 1984, 456, 1984, 516, 1976, 516, 1968, 512, 1968, 576, 1964, 576, 1964, 564, 1956, 556, 1952, 560, 1940, 548, 1936, 548, 1936, 556, 1928, 556, 1928, 548, 1912, 548, 1908, 552, 1908, 560, 1900, 560, 1900, 572, 1896, 576, 1784, 576, 1784, 560, 1744, 560, 1744, 568, 1740, 572, 1740, 564, 1724, 564, 1720, 552, 1712, 548, 1704, 532, 1696, 532, 1692, 540, 1688, 548, 1676, 548, 1672, 556, 1680, 564, 1676, 568, 1676, 576, 1652, 576, 1652, 440, 1644, 440, 1644, 428, 1636, 428, 1636, 404, 1628, 396 } },
      open = function() S.guild = true; S.guildTab = S.guildTab or 1 end,
      hint = "进入公会", color = { 255, 205, 120 } },
}

local START_X, START_Y = 1141, 640

--- 点是否在多边形内（射线法）；pts 是 { x1, y1, x2, y2, ... } 平铺的顶点表
local function pointInPoly(px, py, pts)
    local n = #pts / 2
    local inside = false
    local j = n
    for i = 1, n do
        local xi, yi = pts[i * 2 - 1], pts[i * 2]
        local xj, yj = pts[j * 2 - 1], pts[j * 2]
        if ((yi > py) ~= (yj > py)) and (px < (xj - xi) * (py - yi) / (yj - yi) + xi) then
            inside = not inside
        end
        j = i
    end
    return inside
end

--- 形状（矩形或多边形）的包围盒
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

local function scene()
    if type(S.scene) ~= "table" then
        S.scene = { wx = START_X, wy = START_Y, facing = 1, frame = 0, animT = 0,
            moving = false, grid = true }
    end
    return S.scene
end

function SceneUI.Init()
    local sc = scene()
    if not sc.inited then
        sc.wx, sc.wy = START_X, START_Y
        sc.facing = 1
        sc.frame, sc.animT = 0, 0
        sc.moving = false
        sc.path = nil
        if sc.grid == nil then sc.grid = true end
        sc.inited = true
    end
end

--- 相机（世界坐标左上角）：人物永远在屏幕正中，不做边界夹取，世界外由画树林补齐
function SceneUI.Camera()
    local sc = scene()
    local z = sc.zoom or 1
    return sc.wx - VIEW_W / (2 * z), sc.wy - VIEW_H / (2 * z)
end

-- 视野缩放（鼠标滚轮）
local ZOOM_MIN, ZOOM_MAX, ZOOM_STEP = 0.55, 2.5, 0.1

---@param delta number 滚轮格数（正=拉近）
function SceneUI.Zoom(delta)
    local sc = scene()
    local z = (sc.zoom or 1) + delta * ZOOM_STEP
    sc.zoom = math.max(ZOOM_MIN, math.min(ZOOM_MAX, z))
    UI.SetToast(string.format("视角 %d%%", math.floor(sc.zoom * 100 + 0.5)), 0.7)
end

--- 当前视野缩放
function SceneUI.ZoomLevel()
    return scene().zoom or 1
end

-- ---------------------------------------------------------------- 碰撞
local FOOT_HW, FOOT_HH = 10, 12            -- 脚底碰撞盒半宽 / 高（缩小过：原来的 15×17 太胖）

local function blockedAt(wx, wy)
    local x1, y1 = wx - FOOT_HW, wy - FOOT_HH
    local x2, y2 = wx + FOOT_HW, wy
    for _, o in ipairs(OBSTACLES) do
        if o.pts then
            -- 多边形：脚底盒的中心 + 四角都判，贴着边走也会被挡（不是只判中心一个点）
            if pointInPoly(wx, wy, o.pts)
                or pointInPoly(x1, y1, o.pts) or pointInPoly(x2, y1, o.pts)
                or pointInPoly(x1, y2, o.pts) or pointInPoly(x2, y2, o.pts) then
                return true
            end
        elseif x1 < o.x + o.w and x2 > o.x and y1 < o.y + o.h and y2 > o.y then
            return true
        end
    end
    return false
end

--- 某个世界坐标能不能站（调试 / 回归用）
---@param wx number
---@param wy number
---@return boolean
function SceneUI.Blocked(wx, wy)
    return blockedAt(wx, wy)
end

--- 从 (x, y) 往外找一个不被建筑挡住、且在可行走区域内的落点
---@return number|nil, number|nil
local function nearestFree(x, y, maxR)
    local function inGround(px, py)
        return px >= GROUND.minX and px <= GROUND.maxX
            and py >= GROUND.minY and py <= GROUND.maxY
    end
    if inGround(x, y) and not blockedAt(x, y) then return x, y end
    for r = 12, maxR or 160, 12 do
        for i = 0, 15 do
            local a = i / 16 * math.pi * 2
            local px = x + math.cos(a) * r
            local py = y + math.sin(a) * r
            if inGround(px, py) and not blockedAt(px, py) then
                return px, py
            end
        end
    end
    return nil, nil
end

-- ---------------------------------------------------------------- 寻路
-- 场景里是「点地面走过去」，但障碍物是一堆矩形：直线走会顶在墙上（旧版走 0.35 秒就放弃，
-- 看起来就是「点了不动」）。这里用 32px 网格做一次 BFS，再做视线平滑，沿路点走。
local PATH_STEP = 32

local function lineClear(x0, y0, x1, y1)
    local dx, dy = x1 - x0, y1 - y0
    local dist = math.sqrt(dx * dx + dy * dy)
    local steps = math.max(1, math.ceil(dist / 12))
    for i = 1, steps - 1 do
        local t = i / steps
        if blockedAt(x0 + dx * t, y0 + dy * t) then return false end
    end
    return true
end

--- 从 (sx,sy) 到 (tx,ty) 的路点列表（最后一个就是终点）；走不过去返回 nil
---@return table[]|nil
local function findPath(sx, sy, tx, ty)
    local step = PATH_STEP
    local minCX, maxCX = math.floor(GROUND.minX / step), math.floor(GROUND.maxX / step)
    local minCY, maxCY = math.floor(GROUND.minY / step), math.floor(GROUND.maxY / step)
    local W = maxCX - minCX + 1

    local function idx(cx, cy) return (cy - minCY) * W + (cx - minCX) + 1 end
    local function freeCell(cx, cy)
        if cx < minCX or cx > maxCX or cy < minCY or cy > maxCY then return false end
        return not blockedAt(cx * step + step * 0.5, cy * step + step * 0.5)
    end
    local function snap(cx, cy)
        if freeCell(cx, cy) then return cx, cy end
        for r = 1, 4 do
            for dx = -r, r do
                for dy = -r, r do
                    if math.max(math.abs(dx), math.abs(dy)) == r and freeCell(cx + dx, cy + dy) then
                        return cx + dx, cy + dy
                    end
                end
            end
        end
        return nil
    end

    local ax, ay = snap(math.floor(sx / step), math.floor(sy / step))
    local bx, by = snap(math.floor(tx / step), math.floor(ty / step))
    if not ax or not bx then return nil end

    local start, goal = idx(ax, ay), idx(bx, by)
    local prev = { [start] = -1 }
    local q, head = { start }, 1
    local dirs = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 },
        { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }
    local found = start == goal
    while head <= #q and not found do
        local cur = q[head]
        head = head + 1
        local cx = (cur - 1) % W + minCX
        local cy = math.floor((cur - 1) / W) + minCY
        for _, d in ipairs(dirs) do
            local nx, ny = cx + d[1], cy + d[2]
            if freeCell(nx, ny) then
                -- 斜向不允许贴墙角穿过去
                local ok = d[1] == 0 or d[2] == 0
                    or (freeCell(cx + d[1], cy) and freeCell(cx, cy + d[2]))
                if ok then
                    local ni = idx(nx, ny)
                    if prev[ni] == nil then
                        prev[ni] = cur
                        if ni == goal then found = true break end
                        q[#q + 1] = ni
                    end
                end
            end
        end
    end
    if not found then return nil end

    local cells = {}
    local cur = goal
    while cur ~= nil and cur ~= -1 do
        local cx = (cur - 1) % W + minCX
        local cy = math.floor((cur - 1) / W) + minCY
        table.insert(cells, 1, { cx * step + step * 0.5, cy * step + step * 0.5 })
        cur = prev[cur]
    end
    cells[#cells + 1] = { tx, ty }

    -- 视线平滑：能直达的中间点全部跳过，不然会走成锯齿
    local out = {}
    local fromX, fromY = sx, sy
    local i = 1
    while i <= #cells do
        local j = #cells
        while j > i and not lineClear(fromX, fromY, cells[j][1], cells[j][2]) do
            j = j - 1
        end
        out[#out + 1] = cells[j]
        fromX, fromY = cells[j][1], cells[j][2]
        i = j + 1
    end
    return out
end

--- 朝某个世界坐标走过去（自动绕障碍）；走不过去返回 false
---@param wx number
---@param wy number
---@param approach string|nil 走到后自动打开的交互点 id
---@return boolean
function SceneUI.WalkTo(wx, wy, approach)
    if S.screen ~= "menu" or S.panelMode then return false end
    local sc = scene()
    local tx, ty = nearestFree(wx, wy, 180)
    if not tx then return false end
    tx = math.max(GROUND.minX, math.min(GROUND.maxX, tx))
    ty = math.max(GROUND.minY, math.min(GROUND.maxY, ty))
    local path = findPath(sc.wx, sc.wy, tx, ty)
    if not path or #path == 0 then return false end
    sc.path = path
    sc.approach = approach
    sc.stuck = 0
    return true
end

-- ---------------------------------------------------------------- 触屏方向摇杆
-- 手机端没有键盘，靠点地面走太别扭：左下角常驻一个八向摇杆。
-- 摇杆只写 S.input.x / S.input.y，和键盘走同一套移动逻辑（农场界面也吃这套输入）
local JOY_X, JOY_Y, JOY_R = 150, 592, 62
local JOY_KNOB = 26
SceneUI.JOY = { x = JOY_X, y = JOY_Y, r = JOY_R }
local joy = { active = false, tid = nil, kx = JOY_X, ky = JOY_Y }

--- 摇杆中心偏移 → 归一化输入（带死区，拖多远就是多快）
local function JoyVector()
    if not joy.active then return 0, 0 end
    local ox, oy = joy.kx - JOY_X, joy.ky - JOY_Y
    local len = math.sqrt(ox * ox + oy * oy)
    local dead = 9
    if len <= dead then return 0, 0 end
    local k = math.min(1, (len - dead) / (JOY_R - dead))
    return ox / len * k, oy / len * k
end

--- 触屏摇杆是否显示：用过触屏就显示（PC 上不挡视野），也可以在设置里强开/关掉
function SceneUI.JoyVisible()
    if S.data and S.data.sceneJoyDisabled then return false end
    return S.touchMode == true or (S.data and S.data.sceneJoy == true) or false
end

--- 指针分发（down/move/up），命中摇杆返回 true 表示这次输入被吞掉
---@return boolean
function SceneUI.Pointer(phase, dx, dy, tid)
    if S.screen ~= "menu" or S.panelMode then return false end
    if phase == "down" then
        if joy.active then return joy.tid == tid end
        if not SceneUI.JoyVisible() then return false end
        local ox, oy = dx - JOY_X, dy - JOY_Y
        local reach = JOY_R + 30               -- 按压范围比视觉半径略大，好按
        if ox * ox + oy * oy <= reach * reach then
            joy.active = true
            joy.tid = tid
            joy.kx, joy.ky = dx, dy
            return true
        end
        return false
    elseif phase == "move" then
        if not joy.active then return false end
        if tid and joy.tid and tid ~= joy.tid then return false end
        joy.kx, joy.ky = dx, dy
        return true
    elseif phase == "up" then
        if not joy.active then return false end
        if tid and joy.tid and tid ~= joy.tid then return false end
        joy.active = false
        joy.tid = nil
        S.input.x, S.input.y = 0, 0
        S.keys.active = false
        return true
    end
    return false
end

--- 摇杆外观：外圈轨道 + 位置四向箭头 + 跟随手指的手柄
local function DrawJoystick()
    if not SceneUI.JoyVisible() then return end
    local vg = S.ctx
    local pressed = joy.active
    local alpha = pressed and 1 or 0.55

    -- 轨道
    nvgBeginPath(vg)
    nvgCircle(vg, JOY_X, JOY_Y, JOY_R)
    nvgFillColor(vg, nvgRGBA(18, 16, 26, math.floor(96 * alpha)))
    nvgFill(vg)
    nvgStrokeColor(vg, nvgRGBA(150, 200, 255, math.floor(120 * alpha)))
    nvgStrokeWidth(vg, 2)
    nvgStroke(vg)

    -- 四向小箭头（提示可以上下左右走）
    for i = 0, 3 do
        local a = i * math.pi / 2
        local ax, ay = JOY_X + math.cos(a) * (JOY_R - 13), JOY_Y + math.sin(a) * (JOY_R - 13)
        local tx, ty = JOY_X + math.cos(a) * (JOY_R - 25), JOY_Y + math.sin(a) * (JOY_R - 25)
        nvgBeginPath(vg)
        nvgMoveTo(vg, ax, ay)
        nvgLineTo(vg, tx + math.cos(a + 0.9) * 5, ty + math.sin(a + 0.9) * 5)
        nvgLineTo(vg, tx + math.cos(a - 0.9) * 5, ty + math.sin(a - 0.9) * 5)
        nvgClosePath(vg)
        nvgFillColor(vg, nvgRGBA(170, 205, 255, math.floor(120 * alpha)))
        nvgFill(vg)
    end

    -- 手柄（跟手，超出半径就贴边）
    local kx, ky = joy.kx, joy.ky
    if pressed then
        local ox, oy = kx - JOY_X, ky - JOY_Y
        local len = math.sqrt(ox * ox + oy * oy)
        if len > JOY_R then
            kx = JOY_X + ox / len * JOY_R
            ky = JOY_Y + oy / len * JOY_R
        end
    else
        kx, ky = JOY_X, JOY_Y
    end
    nvgBeginPath(vg)
    nvgCircle(vg, kx, ky, JOY_KNOB)
    nvgFillColor(vg, nvgRGBA(90, 130, 200, pressed and 235 or 170))
    nvgFill(vg)
    nvgStrokeColor(vg, nvgRGBA(200, 225, 255, pressed and 240 or 180))
    nvgStrokeWidth(vg, 2)
    nvgStroke(vg)
end

-- ---------------------------------------------------------------- 更新
function SceneUI.Update(dt)
    if S.screen ~= "menu" or S.panelMode then
        -- 弹面板 / 离开场景时别让摇杆卡在按下状态，否则人物会一直走
        if joy.active then
            joy.active = false
            joy.tid = nil
            S.input.x, S.input.y = 0, 0
            S.keys.active = false
        end
        return
    end
    local sc = scene()

    -- 触屏摇杆优先：写进 S.input，和键盘共用同一套移动逻辑（农场界面也吃这套输入）
    if joy.active then
        local jx, jy = JoyVector()
        S.input.x, S.input.y = jx, jy
        S.keys.active = false            -- 别让键盘逻辑把摇杆值清掉
    end

    local ix, iy = S.input.x or 0, S.input.y or 0
    local moving = false
    local dx, dy = 0, 0

    if ix ~= 0 or iy ~= 0 then
        sc.path = nil                         -- 有输入就取消寻路
        local len = math.sqrt(ix * ix + iy * iy)
        if len > 0 then
            dx = ix / len * SPEED * dt
            dy = iy / len * SPEED * dt
            if math.abs(ix) > 0.15 then sc.facing = (ix > 0) and 1 or -1 end
            moving = true
        end
    elseif sc.path and #sc.path > 0 then
        local wp = sc.path[1]
        local tx, ty = wp[1] - sc.wx, wp[2] - sc.wy
        local dist = math.sqrt(tx * tx + ty * ty)
        if dist < 7 then
            table.remove(sc.path, 1)
            if #sc.path == 0 then
                sc.path = nil
                SceneUI.AutoInteract()
            end
        else
            local step = math.min(SPEED * dt, dist)
            dx = tx / dist * step
            dy = ty / dist * step
            if math.abs(tx) > 1 then sc.facing = (tx > 0) and 1 or -1 end
            moving = true
        end
    end

    if moving then
        -- 分轴移动：撞到建筑只停那一条轴，可以顺着墙滑
        local moved = false
        if dx ~= 0 then
            local nx = sc.wx + dx
            if not blockedAt(nx, sc.wy) then sc.wx = nx; moved = true end
        end
        if dy ~= 0 then
            local ny = sc.wy + dy
            if not blockedAt(sc.wx, ny) then sc.wy = ny; moved = true end
        end
        sc.wx = math.max(GROUND.minX, math.min(GROUND.maxX, sc.wx))
        sc.wy = math.max(GROUND.minY, math.min(GROUND.maxY, sc.wy))
        -- 被卡住（点到了墙里）就别一直原地踏步
        if not moved then
            sc.stuck = (sc.stuck or 0) + dt
            if sc.stuck > 0.35 then
                sc.path = nil
                sc.stuck = 0
            end
            moving = false                      -- 顶着墙走不动就不出走路动画
        else
            sc.stuck = 0
        end
    end

    -- 没有移动指令时保持静止：回到待机第 0 帧
    if moving ~= sc.moving then
        sc.frame = 0
        sc.animT = 0
    end
    sc.moving = moving
    if moving then
        sc.animT = sc.animT + dt
        local frameTime = 1 / HERO.walk.fps
        while sc.animT >= frameTime do
            sc.animT = sc.animT - frameTime
            sc.frame = (sc.frame + 1) % HERO.walk.frames
        end
    end
end

--- 点击地面：走过去（设计坐标 → 世界坐标）
---@return boolean 是否消费了这次点击
function SceneUI.GroundClick(dx, dy)    if S.screen ~= "menu" or S.panelMode then return false end
    if dy < 92 then return false end
    local camX, camY = SceneUI.Camera()
    local z = SceneUI.ZoomLevel()
    local wx, wy = dx / z + camX, dy / z + camY
    if wy < GROUND.minY - 60 or wy > GROUND.maxY + 30 then return false end
    if not SceneUI.WalkTo(wx, wy) then
        UI.SetToast("那边走不过去", 1.2)
        return false
    end
    return true
end

local function nearSpot()
    local sc = scene()
    for _, sp in ipairs(SPOTS) do
        local dx, dy = sc.wx - sp.x, sc.wy - sp.y
        local reach = sp.r + 86
        if dx * dx + dy * dy <= reach * reach then
            return sp
        end
    end
    return nil
end

--- 走到交互点后自动打开面板
function SceneUI.AutoInteract()
    local sc = scene()
    local want = sc.approach
    sc.approach = nil
    if want then
        for _, sp in ipairs(SPOTS) do
            if sp.id == want then
                local dx, dy = sc.wx - sp.x, sc.wy - sp.y
                if dx * dx + dy * dy <= (sp.r + 150) * (sp.r + 150) then
                    if sp.open then sp.open() else S.panelMode = sp.panel end
                    return true
                end
            end
        end
    end
    local sp = nearSpot()
    if not sp then return false end
    if sp.open then sp.open() else S.panelMode = sp.panel end
    return true
end

--- 与最近的物件交互
---@return boolean
function SceneUI.Interact()
    if S.screen ~= "menu" or S.panelMode then return false end
    local sp = nearSpot()
    if not sp then
        UI.SetToast("走近物件后再互动", 1.5)
        return false
    end
    if sp.open then sp.open() else S.panelMode = sp.panel end
    return true
end

-- ---------------------------------------------------------------- 绘制工具
--- 画背景的一块（支持水平/垂直翻转）：既用来画世界本体，也用来把图里的一块树丛裁出来当 tile
local function DrawBgPiece(img, sx, sy, sw, sh, dx, dy, dw, dh, flipX, flipY)
    local ctx = S.ctx
    local iw, ih = Art.Size(img)
    if iw <= 0 or ih <= 0 then return end
    local kx, ky = dw / sw, dh / sh
    nvgSave(ctx)
    nvgTranslate(ctx, flipX and (dx + dw) or dx, flipY and (dy + dh) or dy)
    nvgScale(ctx, flipX and -1 or 1, flipY and -1 or 1)
    nvgScissor(ctx, 0, 0, dw, dh)
    local paint = nvgImagePattern(ctx, -sx * kx, -sy * ky, iw * kx, ih * ky, 0, img, 1)
    nvgBeginPath(ctx)
    nvgRect(ctx, -sx * kx, -sy * ky, iw * kx, ih * ky)
    nvgFillPaint(ctx, paint)
    nvgFill(ctx)
    nvgRestore(ctx)
end

--- 世界外的填充：连续树林
-- 原来是「把整张图镜像铺到世界外」，走到边界能看见整座小镇的倒影，很穿帮。
-- 现在改成铺树林：从 home_bg.jpg 左上角裁一块纯树丛当 tile，按 384 一格循环。
-- 隔行错开半格 + 坐标哈希决定水平/垂直翻转，相邻格再重叠 40px，接缝和重复感都压掉了；
-- 整体叠一层暗色，再往外接 DrawEdgeFade 的渐黑，看起来就是「小镇在林中空地」。
local FOREST_TILE = 384
local FOREST_DRAW = 424                     -- 实际画得比格子大一圈，相邻格重叠 40px 盖掉接缝
local FOREST_SX, FOREST_SY = 0, 0          -- 源图左上角这块是整张图里最密的树林（不含房子/酒桶）
local function DrawForestTiles(img, vx, vy, vw, vh)
    local TS = FOREST_TILE
    local i0 = math.floor(vx / TS) - 2
    local i1 = math.floor((vx + vw) / TS) + 1
    local j0 = math.floor(vy / TS) - 1
    local j1 = math.floor((vy + vh) / TS) + 1
    for i = i0, i1 do
        for j = j0, j1 do
            -- 只铺「有一部分在世界外」的格子；完全落在世界里的交给主图，
            -- 跨界的格子照画（世界内那半随后被主图盖掉），边界上就不会留缺口。
            -- 隔行错开半格 + 坐标哈希翻转：比正对齐平铺少很多「同一棵树重复」的感觉
            local x = i * TS + ((j % 2) * math.floor(TS / 2))
            local y = j * TS
            local inside = x >= 0 and x + TS <= SceneUI.WORLD_W
                and y >= 0 and y + TS <= SceneUI.WORLD_H
            if not inside then
                local h = (i * 73856093 + j * 19349663) % 1024
                local fx = (h % 2) == 1
                local fy = (math.floor(h / 2) % 2) == 1
                DrawBgPiece(img, FOREST_SX, FOREST_SY, FOREST_TILE, FOREST_TILE,
                    x, y, FOREST_DRAW, FOREST_DRAW, fx, fy)
            end
        end
    end
    -- 整体压暗：世界外是「看到的密林」而不是主角站的地方，压低对比度后
    -- 接缝和重复都不显眼，再往外接 DrawEdgeFade 的渐黑。
    nvgBeginPath(S.ctx)
    nvgRect(S.ctx, vx, vy, vw, vh)
    nvgFillColor(S.ctx, nvgRGBA(10, 24, 15, 96))
    nvgFill(S.ctx)
end

--- 世界外的过渡：跨过边界的柔和雾幕
-- 渐变从「世界内侧 INNER」一直延伸到「世界外 reach」，两侧同一个斜率，
-- 所以世界边界上没有亮度突变，不会出现一道竖线/横线（也不会出现灰色框）。
local function DrawEdgeFade(vx, vy, vw, vh, left, right, top, bottom)
    local ctx = S.ctx
    local R, G, B = 10, 22, 14
    local CLEAR, DARK = 0, 255
    local W, H = SceneUI.WORLD_W, SceneUI.WORLD_H
    -- reach 必须大于「视野能越出世界的最大距离」（横向约 610、纵向约 350），
    -- 否则渐变会在视野中间就停住，外面又亮回来 —— 那就是一道断层。
    local reach, inner = 700, 240

    local function fadeRect(x, y, w, h, gx1, gy1, gx2, gy2, a1, a2)
        if w <= 0 or h <= 0 then return end
        local paint = nvgLinearGradient(ctx, gx1, gy1, gx2, gy2,
            nvgRGBA(R, G, B, a1), nvgRGBA(R, G, B, a2))
        nvgBeginPath(ctx)
        nvgRect(ctx, x, y, w, h)
        nvgFillPaint(ctx, paint)
        nvgFill(ctx)
    end

    if left then
        local x0 = math.max(vx, -reach)
        fadeRect(x0, vy, inner - x0, vh, x0, 0, inner, 0, DARK, CLEAR)
    end
    if right then
        local x1 = math.min(vx + vw, W + reach)
        fadeRect(W - inner, vy, x1 - (W - inner), vh, W - inner, 0, x1, 0, CLEAR, DARK)
    end
    if top then
        local y0 = math.max(vy, -reach)
        fadeRect(vx, y0, vw, inner - y0, 0, y0, 0, inner, DARK, CLEAR)
    end
    if bottom then
        local y1 = math.min(vy + vh, H + reach)
        fadeRect(vx, H - inner, vw, y1 - (H - inner), 0, H - inner, 0, y1, CLEAR, DARK)
    end
end

--- 把整张背景铺满可视区域：世界内 1:1，世界外是连续树林（不再镜像整张图）
local function DrawBackdrop(vx, vy, vw, vh)
    local img = Art.Get("art/home_bg.jpg")
    local W, H = SceneUI.WORLD_W, SceneUI.WORLD_H
    if not img then
        nvgBeginPath(S.ctx)
        nvgRect(S.ctx, vx, vy, vw, vh)
        nvgFillColor(S.ctx, nvgRGBA(42, 64, 38, 255))
        nvgFill(S.ctx)
        return
    end

    -- 先铺外圈树林（会盖到世界内，下一步被主图盖回来，跨界就不会有缝）
    DrawForestTiles(img, vx, vy, vw, vh)
    -- 世界本体 1:1
    DrawBgPiece(img, 0, 0, W, H, 0, 0, W, H, false, false)

    local left = vx < 0
    local right = vx + vw > W
    local top = vy < 0
    local bottom = vy + vh > H

    if left or right or top or bottom then
        DrawEdgeFade(vx, vy, vw, vh, left, right, top, bottom)
    end
end

-- ---------------------------------------------------------------- 绘制：网格 + 直角坐标系（辅助）
-- 世界坐标 = 背景图像素坐标：原点在图片左上角，X 向右、Y 向下。
-- G 键开关。打开后画：细网格（50px）/ 粗网格（250px）、X/Y 轴与原点、
-- 顶部与左侧标尺（世界坐标数字）、寻路终点标记、角色脚底十字准星与实时坐标。
local GRID_MINOR = 50
local GRID_MAJOR = 250
local RULER_STEP = 50        -- 刻度线每 50 一格
local RULER_LABEL = 250      -- 数字每 250 标一次（50 一格全标会糊成一片）
local RULER_TOP_H = 18
local RULER_LEFT_W = 56

local function GridOn()
    return scene().grid ~= false
end

--- 世界空间：网格线
local function DrawGrid(vx, vy, vw, vh)
    local ctx = S.ctx
    local x1, y1 = vx + vw, vy + vh

    for x = math.floor(vx / GRID_MINOR) * GRID_MINOR, x1, GRID_MINOR do
        if x >= 0 and x <= SceneUI.WORLD_W then
            local major = (x % GRID_MAJOR == 0)
            nvgBeginPath(ctx)
            nvgMoveTo(ctx, x + 0.5, vy)
            nvgLineTo(ctx, x + 0.5, y1)
            nvgStrokeColor(ctx, nvgRGBA(226, 240, 255, major and 58 or 24))
            nvgStrokeWidth(ctx, major and 1.6 or 1)
            nvgStroke(ctx)
        end
    end
    for y = math.floor(vy / GRID_MINOR) * GRID_MINOR, y1, GRID_MINOR do
        if y >= 0 and y <= SceneUI.WORLD_H then
            local major = (y % GRID_MAJOR == 0)
            nvgBeginPath(ctx)
            nvgMoveTo(ctx, vx, y + 0.5)
            nvgLineTo(ctx, x1, y + 0.5)
            nvgStrokeColor(ctx, nvgRGBA(226, 240, 255, major and 58 or 24))
            nvgStrokeWidth(ctx, major and 1.6 or 1)
            nvgStroke(ctx)
        end
    end
end

--- 世界空间：X / Y 轴（世界 x=0、y=0）与原点 O
local function DrawAxes(vx, vy, vw, vh)
    local ctx = S.ctx
    local col = nvgRGBA(120, 226, 255, 165)
    if vx <= 1 and vx + vw >= 0 then          -- Y 轴：x = 0
        nvgBeginPath(ctx)
        nvgMoveTo(ctx, 0.5, vy)
        nvgLineTo(ctx, 0.5, vy + vh)
        nvgStrokeColor(ctx, col)
        nvgStrokeWidth(ctx, 2.4)
        nvgStroke(ctx)
    end
    if vy <= 1 and vy + vh >= 0 then          -- X 轴：y = 0
        nvgBeginPath(ctx)
        nvgMoveTo(ctx, vx, 0.5)
        nvgLineTo(ctx, vx + vw, 0.5)
        nvgStrokeColor(ctx, col)
        nvgStrokeWidth(ctx, 2.4)
        nvgStroke(ctx)
    end
    if vx <= 0 and vy <= 0 and vx + vw >= 0 and vy + vh >= 0 then
        UI.Circle(0, 0, 4, { 120, 226, 255, 220 })
        UI.Text(7, 5, 11, "O(0,0)", S.col.cyan)
    end
end

--- 世界空间：寻路终点标记（右键点地面后显示）
local function DrawWalkTarget()
    local sc = scene()
    if not sc.path or #sc.path == 0 then return end
    local wp = sc.path[#sc.path]
    local pulse = 0.5 + 0.5 * math.sin(S.time * 6)
    UI.Circle(wp[1], wp[2], 9 + pulse * 5, { 120, 226, 255, 26 }, { 120, 226, 255, 190 }, 2)
    UI.Circle(wp[1], wp[2], 2.5, { 200, 245, 255, 220 })
end

--- 屏幕空间：顶部 / 左侧标尺（贴边，不跟相机走）
local function DrawRulers(vx, vy, vw, vh, camX, camY)
    local ctx = S.ctx

    nvgBeginPath(ctx)
    nvgRect(ctx, vx, vy, vw, RULER_TOP_H)
    nvgFillColor(ctx, nvgRGBA(8, 12, 20, 185))
    nvgFill(ctx)
    nvgBeginPath(ctx)
    nvgRect(ctx, vx, vy, RULER_LEFT_W, vh)
    nvgFillColor(ctx, nvgRGBA(8, 12, 20, 185))
    nvgFill(ctx)

    local tickCol = nvgRGBA(150, 226, 255, 190)
    local tickColHot = nvgRGBA(190, 240, 255, 235)

    -- 顶部：世界 X（刻度 50 一格；每 250 标数字，1000 的倍数加长）
    local z = SceneUI.ZoomLevel()
    for wx = math.floor(camX / RULER_STEP) * RULER_STEP, camX + vw / z, RULER_STEP do
        if wx >= 0 and wx <= SceneUI.WORLD_W then
            local sx = (wx - camX) * z
            if sx >= vx + RULER_LEFT_W + 12 then
                local hot = (wx % 1000 == 0)
                local major = (wx % RULER_LABEL == 0)
                local len = hot and 15 or (major and 10 or 6)
                nvgBeginPath(ctx)
                nvgMoveTo(ctx, sx + 0.5, vy + RULER_TOP_H - len)
                nvgLineTo(ctx, sx + 0.5, vy + RULER_TOP_H)
                nvgStrokeColor(ctx, hot and tickColHot or tickCol)
                nvgStrokeWidth(ctx, 1)
                nvgStroke(ctx)
                if major then
                    UI.Text(sx + 3, vy + 3, 10, tostring(wx), { 178, 232, 255, 225 })
                end
            end
        end
    end

    -- 左侧：世界 Y
    for wy = math.floor(camY / RULER_STEP) * RULER_STEP, camY + vh / z, RULER_STEP do
        if wy >= 0 and wy <= SceneUI.WORLD_H then
            local sy = (wy - camY) * z
            if sy >= vy + RULER_TOP_H + 10 then
                local hot = (wy % 1000 == 0)
                local major = (wy % RULER_LABEL == 0)
                local len = hot and 15 or (major and 10 or 6)
                nvgBeginPath(ctx)
                nvgMoveTo(ctx, vx + RULER_LEFT_W - len, sy + 0.5)
                nvgLineTo(ctx, vx + RULER_LEFT_W, sy + 0.5)
                nvgStrokeColor(ctx, hot and tickColHot or tickCol)
                nvgStrokeWidth(ctx, 1)
                nvgStroke(ctx)
                if major then
                    UI.Text(vx + 5, sy - 5, 10, tostring(wy), { 178, 232, 255, 205 })
                end
            end
        end
    end

    UI.Text(vx + 5, vy + 3, 10, "X", S.col.cyan)
    UI.Text(vx + 5, vy + RULER_TOP_H + 3, 10, "Y", S.col.cyan)
end

--- 屏幕空间：鼠标十字准星 + 左上角鼠标实时世界坐标
local function DrawHeroCoords(camX, camY, vx, vy)
    local ctx = S.ctx
    local hx = (S.hover and S.hover.x) or 0
    local hy = (S.hover and S.hover.y) or 0
    local z = SceneUI.ZoomLevel()
    local mx, my = hx / z + camX, hy / z + camY   -- 屏幕坐标 / 缩放 + 相机 = 世界坐标
    local sx, sy = hx, hy                       -- 准星画在屏幕设计坐标上

    if mx >= 0 and mx <= SceneUI.WORLD_W and my >= 0 and my <= SceneUI.WORLD_H then
        nvgBeginPath(ctx)
        nvgMoveTo(ctx, sx - 14, sy + 0.5)
        nvgLineTo(ctx, sx + 14, sy + 0.5)
        nvgMoveTo(ctx, sx + 0.5, sy - 14)
        nvgLineTo(ctx, sx + 0.5, sy + 14)
        nvgStrokeColor(ctx, nvgRGBA(120, 226, 255, 150))
        nvgStrokeWidth(ctx, 1.4)
        nvgStroke(ctx)
    end

    -- 读数放左上角、压到顶部 HUD 按钮下面（放在按钮那一排会被盖住）
    local label = string.format("鼠标  x %d   y %d", math.floor(mx), math.floor(my))
    local w = 172
    local bx = vx + RULER_LEFT_W + 8
    local by = vy + 58
    UI.Panel(bx, by, w, 22, 7, { 8, 14, 22, 210 }, S.col.cyan, 1)
    UI.Text(bx + w / 2, by + 11, 11, label, S.col.cyan, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
end

-- ---------------------------------------------------------------- 绘制：角色
--- 主城小人：直接用关卡里的职业图集（idle / walk 两行）。
--- 形象跟着当前职业走（角色面板切职业就换），也可以用 S.heroClass 单独指定。
local function DrawHero()
    local sc = scene()
    local classId = S.heroClass
    if not classId then
        local ok, id = pcall(Save.ActiveClass, S.data)
        classId = ok and id or nil
    end
    classId = classId or Config.PlayerClass or "swordsman"
    if classId ~= "swordsman" and classId ~= "spearman"
        and classId ~= "ranger" and classId ~= "mage" then
        classId = "swordsman"
    end
    local action = sc.moving and "walk" or "idle"
    local row = CharArt.RowOf(classId, action)
    local fps = sc.moving and 10 or 8
    local frame = math.floor(S.time * fps) % CharArt.FRAMES + 1

    -- 影子
    nvgBeginPath(S.ctx)
    nvgEllipse(S.ctx, sc.wx, sc.wy + 1, 17, 6)
    nvgFillColor(S.ctx, nvgRGBA(0, 0, 0, 85))
    nvgFill(S.ctx)

    local ok = CharArt.Draw(classId, row, frame, sc.wx, sc.wy, sc.facing < 0, 1)
    if not ok then
        UI.Circle(sc.wx, sc.wy - HERO.charH / 2, 18, S.col.cyan)
    end
end

-- ---------------------------------------------------------------- 绘制：交互点
--- 直接拿地图上的图形当按钮的物件（比如运动之泉的蓝水晶）：
--- 不另做圆形图标，鼠标移上去让晶体自己发光，点图形本体就能交互。
local function DrawGroundSpot(sp, camX, camY, withInput, pulse, inRange)
    local g = sp.ground
    local c = sp.color
    local z = SceneUI.ZoomLevel()
    local bx, by, bw, bh = shapeBBox(g)
    local sx, sy = (bx - camX) * z, (by - camY) * z
    local hovered = withInput and S.hover
    if hovered then
        if g.pts then
            -- 多边形范围：把鼠标换算回世界坐标再判
            hovered = pointInPoly(S.hover.x / z + camX, S.hover.y / z + camY, g.pts)
        else
            hovered = S.hover.x >= sx and S.hover.x <= sx + bw * z
                and S.hover.y >= sy and S.hover.y <= sy + bh * z
        end
    end

    -- 鼠标移上去：高亮由 DrawSpotHighlight 统一画（描 ground 轮廓，在遮挡层之后）

    -- 名字平时不挂（免得压角色/顶 HUD），悬停或走近时才出现在物件上方
    if hovered or inRange then
        local cx = bx + bw / 2
        local nameW = 84
        UI.Panel(cx - nameW / 2, by - 26, nameW, 20, 7, { 20, 17, 30, 210 }, nil, 0)
        UI.Text(cx, by - 23, 12, sp.name, hovered and c or S.col.text,
            NVG_ALIGN_CENTER + NVG_ALIGN_TOP)
    end

    if withInput then
        UI.Region("scene_spot_body_" .. sp.id, sx, sy, bw * z, bh * z, function()
            local ddx, ddy = scene().wx - sp.x, scene().wy - sp.y
            if ddx * ddx + ddy * ddy <= (sp.r + 86) * (sp.r + 86) then
                SceneUI.Interact()
            else
                local ax, ay = nearestFree(sp.x, sp.y + sp.r + 60, 220)
                if ax and SceneUI.WalkTo(ax, ay, sp.id) then
                    -- 走过去后由 AutoInteract 打开面板
                else
                    UI.SetToast("那边走不过去", 1.2)
                end
            end
        end, true, { press = true, selfHover = true })

        if inRange then
            -- 操作提示固定钉在屏幕底部中央（世界坐标按 1/z 换算，屏幕上大小不变）
            local tx = camX + (VIEW_W / 2) / z
            local ty = camY + (VIEW_H - 148) / z
            UI.Panel(tx - 112 / z, ty, 224 / z, 32 / z, 9 / z, { 24, 20, 36, 238 }, c, 1)
            UI.Text(tx, ty + 16 / z, 12 / z, "按 E / 点这里：" .. sp.hint, S.col.text,
                NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
            UI.Region("scene_spot_" .. sp.id, VIEW_W / 2 - 112, VIEW_H - 148, 224, 32,
                function() SceneUI.Interact() end, true, { selfHover = true })
        end
    end
end

local function DrawSpots(camX, camY, withInput)
    local sc = scene()
    for _, sp in ipairs(SPOTS) do
        local dx, dy = sc.wx - sp.x, sc.wy - sp.y
        local inRange = dx * dx + dy * dy <= (sp.r + 86) * (sp.r + 86)
        local pulse = 0.5 + 0.5 * math.sin(S.time * 2.2)

        if sp.ground then
            DrawGroundSpot(sp, camX, camY, withInput, pulse, inRange)
        else

        -- 屏幕坐标（悬停判定与点击区域都用屏幕坐标，按缩放换算）
        local z = SceneUI.ZoomLevel()
        local sx, sy = (sp.x - camX) * z, (sp.y - camY) * z
        local rr = sp.r * z
        local hovered = withInput and S.hover and S.hover.x >= sx - rr and S.hover.x <= sx + rr
            and S.hover.y >= sy - rr and S.hover.y <= sy + rr
        local grow = hovered and 1.08 or 1
        local r = sp.r * grow
        local alpha = hovered and 255 or 232

        UI.Circle(sp.x, sp.y, r + 10 + pulse * 6, { sp.color[1], sp.color[2], sp.color[3], 40 })
        UI.Circle(sp.x, sp.y, r, { 66, 56, 96, alpha }, sp.color, hovered and 3 or 2)
        UI.Circle(sp.x, sp.y, r - 6, { 44, 38, 66, 200 })
        -- 有贴图就用贴图当入口图标；缺贴图退回单字
        local drewArt = false
        if sp.art then
            local sz = (r - 6) * 2
            drewArt = Art.Draw(sp.art, sp.x - sz / 2, sp.y - sz / 2, sz, sz, 1)
        end
        if not drewArt then
            UI.Text(sp.x, sp.y - 1, 22 * grow, sp.icon, sp.color, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        end

        local nameW = 84
        UI.Panel(sp.x - nameW / 2, sp.y + r + 5, nameW, 20, 7, { 20, 17, 30, 200 }, nil, 0)
        UI.Text(sp.x, sp.y + r + 8, 12, sp.name, S.col.text, NVG_ALIGN_CENTER + NVG_ALIGN_TOP)

        if withInput then
            UI.Region("scene_spot_body_" .. sp.id, sx - rr, sy - rr, rr * 2, rr * 2, function()
                local ddx, ddy = sc.wx - sp.x, sc.wy - sp.y
                if ddx * ddx + ddy * ddy <= (sp.r + 86) * (sp.r + 86) then
                    SceneUI.Interact()
                else
                    local ax, ay = nearestFree(sp.x, sp.y + sp.r + 48, 200)
                    if ax and SceneUI.WalkTo(ax, ay, sp.id) then
                        -- 走过去后由 AutoInteract 打开面板
                    else
                        UI.SetToast("那边走不过去", 1.2)
                    end
                end
            end, true, { press = true, selfHover = true })

            if inRange then
                UI.Panel(sp.x - 112, sp.y - sp.r - 58, 224, 32, 9, { 24, 20, 36, 238 }, sp.color, 1)
                UI.Text(sp.x, sp.y - sp.r - 42, 12, "按 E / 点这里：" .. sp.hint, S.col.text,
                    NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
                UI.Region("scene_spot_" .. sp.id, sx - 112, sy - rr - 58, 224, 32,
                    function() SceneUI.Interact() end, true, { selfHover = true })
            end
        end
        end
    end
end

-- ---------------------------------------------------------------- 绘制：HUD
local ENTRIES = {
    { id = "farm",     name = "农场", open = function()
        S.farm = true; S.farmTab = 1; S.farmPlot = nil; FarmWalk.Reset() end },
    { id = "friends",  name = "好友", open = function()
        S.farm = true; S.farmTab = 1; S.farmPlot = nil; FarmWalk.Reset()
        local FriendUI = require "FriendUI"; FriendUI.Open() end },
    { id = "rank",     name = "排行", open = function()
        S.rank = true; S.rankTab = S.rankTab or 1
        Cloud.Refresh((Cloud.Boards[S.rankTab] or Cloud.Boards[1]).id, true) end },
    { id = "sports",   name = "运动", open = function() S.panelMode = "sports" end },
    { id = "bag",      name = "背包", open = function() S.bag = true; S.bagPage = 1 end },
    { id = "pet",      name = "宠物", open = function()
        S.pet = true; S.petTab = S.petTab or 1; S.petPickLow = false end },
    { id = "camp",     name = "营地", open = function() S.camp = true; S.campTab = S.campTab or 1 end },
    { id = "guild",    name = "公会", open = function() S.guild = true; S.guildTab = S.guildTab or 1 end },
    { id = "settings", name = "设置", open = function() S.settings = true end },
    { id = "codex",    name = "图鉴", open = function()
        S.compendium = true; S.compendiumTab = 1; S.codexPage = 1 end },
}

local function DrawHUD()
    local data = S.data

    -- 右上：货币
    UI.Panel(1056, 14, 208, 50, 9, { 20, 17, 30, 200 }, S.col.line, 1)
    UI.Text(1068, 21, 11, "精粹", S.col.dim)
    UI.Text(1252, 18, 14, UI.FormatNumber(Economy.Essence(data)), S.col.gold,
        NVG_ALIGN_RIGHT + NVG_ALIGN_TOP)
    UI.Text(1068, 41, 11, "宠物代币", S.col.dim)
    UI.Text(1252, 39, 12, UI.FormatNumber(Pet.Coins(data)), S.col.purple,
        NVG_ALIGN_RIGHT + NVG_ALIGN_TOP)

    -- 顶部功能入口（缩小）
    local w, h, gap = 72, 26, 6
    -- 开发模式：左上角一个入口，把测试工具都收进去
    if S.dev then
        UI.Button("scene_devpanel", 24, 26, 72, 26, "测试", function()
            local DevPanel = require "DevPanel"
            DevPanel.Open()
        end, { fontSize = 12, radius = 8, fill = { 88, 56, 40, 255 }, stroke = S.col.orange })
    end
    local total = #ENTRIES * w + (#ENTRIES - 1) * gap
    local startX = (VIEW_W - total) / 2
    for i, e in ipairs(ENTRIES) do
        local x = startX + (i - 1) * (w + gap)
        UI.Button("scene_" .. e.id, x, 26, w, h, e.name, e.open,
            { fontSize = 12, radius = 8, fill = { 74, 60, 106, 255 }, stroke = S.col.line })
    end

    -- 底部提示
    if SceneUI.JoyVisible() then
        UI.Text(640, 700, 10, "左下摇杆四向移动　·　点地面自动走过去　·　E 与身旁物件互动",
            S.col.dim, NVG_ALIGN_CENTER + NVG_ALIGN_TOP)
    else
        UI.Text(640, 700, 10, "WASD / 方向键移动　·　右键点地面走过去　·　E 与身旁物件互动　·　G 网格/坐标",
            S.col.dim, NVG_ALIGN_CENTER + NVG_ALIGN_TOP)
    end

    -- 右下：今日运动（独立主入口，带今日步数）+ 选关
    UI.Button("scene_sports_entry", 1016, 620, 236, 34,
        "今日运动 · " .. UI.FormatNumber(S.data.todaySteps or 0) .. " 步", function()
            S.panelMode = "sports"
        end, { fontSize = 13, radius = 8, accent = S.col.gold,
            fill = { 62, 50, 28, 255 }, stroke = S.col.gold })

    UI.Button("scene_levels", 1128, 662, 124, 30, "选关", function()
        S.panelMode = "levels"
    end, { fontSize = 13, radius = 8, accent = S.col.cyan,
        fill = { 40, 116, 74, 255 }, stroke = S.col.green })
end

-- ---------------------------------------------------------------- 调试：碰撞盒
-- 和网格一起由 G 键切换（见 ToggleGrid），默认跟网格一样开着
SceneUI.debugBoxes = true

--- 调试：把碰撞箱逐条打出来（编号 / 名称 / 坐标），删的时候对照用
function SceneUI.DumpObstacles()
    print("[box] total " .. #OBSTACLES)
    for _, o in ipairs(OBSTACLES) do
        local x, y, w, h = shapeBBox(o)
        print(string.format("[box] %-3s %-10s %s x %4d y %4d w %4d h %4d",
            o.tag or "?", o.name or "", o.pts and "poly" or "rect", x, y, w, h))
    end
end

--- 建筑遮挡层（数据）：房子/石门的贴图单独画在人物之后。
--- 人物脚底走到墙基（baseY）上方时就算「在建筑后面」，被这层挡住；站在前面则正常显示。
--- 规则（Y 定的）：只追加，不替换、不删减。
local OCCLUDERS = {
    -- 营地房子（第一批画的那块矩形）
    { x = 708, y = 172, w = 424, h = 260, baseY = 432 },
    -- 第二批：多边形轮廓
    { baseY = 316, pts = { 704, 180, 704, 84, 712, 76, 736, 76, 748, 84, 748, 96, 768, 96, 768, 92, 836, 92, 836, 96, 996, 96, 996, 84, 1008, 76, 1028, 76, 1036, 84, 1036, 144, 1048, 144, 1048, 116, 1116, 116, 1116, 148, 1140, 164, 1140, 220, 1132, 220, 1132, 316, 708, 308 } },
    { baseY = 516, pts = { 1632, 204, 1656, 204, 1756, 160, 1828, 120, 1828, 104, 1856, 104, 1856, 120, 1968, 184, 1968, 448, 1984, 456, 1984, 516, 1656, 516, 1652, 428, 1636, 428, 1636, 400, 1624, 392 } },
    { baseY = 584, pts = { 1512, 536, 1512, 584, 1572, 584, 1572, 536 } },
    { baseY = 932, pts = { 1144, 888, 1144, 932, 1540, 932, 1540, 884 } },
    { baseY = 1180, pts = { 1164, 1000, 1164, 1176, 1496, 1180, 1496, 1000, 1400, 952, 1260, 952 } },
    { baseY = 800, pts = { 1788, 796, 1788, 752, 1820, 752, 1820, 712, 1944, 712, 1944, 752, 1972, 752, 1972, 800 } },
    -- 第三批
    { baseY = 464, pts = { 1236, 416, 1236, 436, 1256, 452, 1272, 460, 1296, 464, 1316, 452, 1336, 448, 1352, 440, 1348, 416, 1356, 400, 1352, 380, 1336, 380, 1332, 368, 1320, 368, 1320, 348, 1304, 348, 1300, 356, 1284, 356, 1272, 344, 1264, 352, 1256, 368, 1248, 372, 1248, 388, 1232, 388 } },
    { baseY = 864, pts = { 1448, 776, 1464, 768, 1472, 768, 1476, 780, 1488, 784, 1496, 788, 1496, 804, 1492, 808, 1500, 812, 1500, 824, 1492, 828, 1500, 832, 1500, 844, 1492, 852, 1480, 852, 1476, 860, 1460, 860, 1448, 852, 1440, 860, 1428, 864, 1416, 860, 1400, 836, 1400, 828, 1396, 824, 1396, 816, 1388, 812, 1392, 800, 1396, 800, 1404, 788, 1420, 784, 1420, 772 } },
    { baseY = 852, pts = { 1564, 772, 1548, 780, 1548, 792, 1564, 804, 1560, 820, 1568, 824, 1568, 832, 1580, 828, 1584, 836, 1596, 832, 1596, 828, 1604, 828, 1604, 832, 1616, 836, 1616, 824, 1632, 832, 1640, 816, 1652, 816, 1656, 808, 1656, 792, 1664, 780, 1644, 764, 1644, 752, 1632, 744, 1620, 748, 1608, 740, 1600, 740, 1600, 748, 1592, 740, 1584, 744, 1584, 752, 1568, 752, 1564, 756 } },
    -- 第四批
    { baseY = 1156, pts = { 1544, 1064, 1560, 1068, 1568, 1080, 1572, 1084, 1572, 1104, 1576, 1100, 1576, 1152, 1524, 1156, 1524, 1100, 1528, 1100, 1528, 1084, 1536, 1084 } },
    { x = 1016, y = 800, w = 80, h = 104, baseY = 904 },
    { x = 780,  y = 804, w = 80, h = 104, baseY = 908 },
}

--- 编辑器用：把当前运行时的碰撞箱 / 遮挡层导出成形状列表（打开编辑器时载入）
---@return table, table
function SceneUI.ExportShapes()
    local function copy(list)
        local out = {}
        for _, o in ipairs(list) do
            if o.pts then
                local pts = {}
                for i = 1, #o.pts do pts[i] = o.pts[i] end
                out[#out + 1] = { pts = pts }
            else
                out[#out + 1] = { x = o.x, y = o.y, w = o.w, h = o.h }
            end
        end
        return out
    end
    return copy(OBSTACLES), copy(OCCLUDERS)
end

--- 编辑器用：关掉编辑器时把画好的形状直接换回运行时（立即生效，不用重启、不用手动贴代码）
---@param collisionList table
---@param occluderList table
function SceneUI.ApplyEditorShapes(collisionList, occluderList)
    local function rebuild(src)
        local out = {}
        for i, sh in ipairs(src) do
            if sh.pts then
                out[#out + 1] = {
                    name = string.format("编辑%02d", i), pts = sh.pts,
                    baseY = (function()
                        local y1 = -math.huge
                        for k = 2, #sh.pts, 2 do if sh.pts[k] > y1 then y1 = sh.pts[k] end end
                        return y1
                    end)(),
                }
            else
                out[#out + 1] = {
                    name = string.format("编辑%02d", i), x = sh.x, y = sh.y, w = sh.w, h = sh.h,
                    baseY = sh.y + sh.h,
                }
            end
        end
        return out
    end
    for i = #OBSTACLES, 1, -1 do OBSTACLES[i] = nil end
    for _, o in ipairs(rebuild(collisionList)) do OBSTACLES[#OBSTACLES + 1] = o end
    for i = 1, #OBSTACLES do OBSTACLES[i].tag = tostring(i) end

    for i = #OCCLUDERS, 1, -1 do OCCLUDERS[i] = nil end
    for _, o in ipairs(rebuild(occluderList)) do OCCLUDERS[#OCCLUDERS + 1] = o end
end

--- 画一个形状的轮廓（矩形或多边形），debug 用
local function debugShapePath(o, x, y, w, h)
    if o.pts then
        nvgBeginPath(S.ctx)
        nvgMoveTo(S.ctx, o.pts[1], o.pts[2])
        for i = 3, #o.pts, 2 do nvgLineTo(S.ctx, o.pts[i], o.pts[i + 1]) end
        nvgClosePath(S.ctx)
    else
        nvgBeginPath(S.ctx)
        nvgRect(S.ctx, x, y, w, h)
    end
end

--- 编号小牌
local function debugTag(bx, by, label, col)
    local bw, bh = 26, 15
    nvgBeginPath(S.ctx)
    nvgRect(S.ctx, bx, by, bw, bh)
    nvgFillColor(S.ctx, nvgRGBA(12, 10, 18, 210))
    nvgFill(S.ctx)
    nvgStrokeColor(S.ctx, nvgRGBA(col[1], col[2], col[3], 210))
    nvgStrokeWidth(S.ctx, 1)
    nvgStroke(S.ctx)
    UI.Text(bx + bw / 2, by + bh / 2 + 1, 10, label, { col[1], col[2], col[3] },
        NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
end

function SceneUI.DrawDebug()
    -- 碰撞箱（红）
    local seen = {}
    for _, o in ipairs(OBSTACLES) do
        local x, y, w, h = shapeBBox(o)
        debugShapePath(o, x, y, w, h)
        nvgFillColor(S.ctx, nvgRGBA(255, 60, 60, 42))
        nvgFill(S.ctx)
        nvgStrokeColor(S.ctx, nvgRGBA(255, 90, 90, 200))
        nvgStrokeWidth(S.ctx, 2)
        nvgStroke(S.ctx)
        if o.tag and not seen[o.tag] then
            seen[o.tag] = true
            debugTag(x + 2, y + 2, o.tag, { 255, 228, 150 })
        end
    end

    -- 遮挡层（蓝，编号 O1..O7）
    for i, o in ipairs(OCCLUDERS) do
        local x, y, w, h = shapeBBox(o)
        debugShapePath(o, x, y, w, h)
        nvgFillColor(S.ctx, nvgRGBA(90, 170, 255, 30))
        nvgFill(S.ctx)
        nvgStrokeColor(S.ctx, nvgRGBA(110, 190, 255, 210))
        nvgStrokeWidth(S.ctx, 2)
        nvgStroke(S.ctx)
        -- baseY 画一条横线，标出「脚底到这条线以上就会被遮住」
        local baseY = o.baseY or (y + h)
        nvgBeginPath(S.ctx)
        nvgMoveTo(S.ctx, x, baseY)
        nvgLineTo(S.ctx, x + w, baseY)
        nvgStrokeColor(S.ctx, nvgRGBA(110, 190, 255, 140))
        nvgStrokeWidth(S.ctx, 1)
        nvgStroke(S.ctx)
        debugTag(x + 2, y + 2, "O" .. i, { 170, 215, 255 })
    end

    local sc = scene()
    nvgBeginPath(S.ctx)
    nvgRect(S.ctx, sc.wx - FOOT_HW, sc.wy - FOOT_HH, FOOT_HW * 2, FOOT_HH)
    nvgFillColor(S.ctx, nvgRGBA(60, 255, 120, 120))
    nvgFill(S.ctx)
end

--- 建筑遮挡层：房子/石门的贴图单独画在人物之后。
--- 人物脚底走到墙基（baseY）上方时就算「在建筑后面」，被这层挡住；站在前面则正常显示。
--- 2026-11-28 这批是「碰撞编辑器」里画完导出的（.tmp/collision_edit.lua 的 OCCLUDER_BLOCKS），
--- baseY = y + h。要改就按 B 打开编辑器重画。
-- 规则同上：只追加，不替换、不删减。
-- （定义放在 DrawDebug 之前，G 键才能连遮挡层一起画出来）

local function DrawOccluders()
    local sc = scene()
    local img = Art.Get("art/home_bg.jpg")
    if not img then return end
    local iw, ih = Art.Size(img)
    for _, o in ipairs(OCCLUDERS) do
        local x, y, w, h = shapeBBox(o)
        local baseY = o.baseY or (y + h)
        -- 判定留 8px 缓冲：人物脚底还要算上脚下那圈影子，否则影子会露一截在墙外
        if sc.wx >= x - 20 and sc.wx <= x + w + 20 and sc.wy <= baseY + 8 then
            if o.pts then
                -- 多边形：拿同一张底图当 pattern 填进多边形路径
                local pts = o.pts
                nvgBeginPath(S.ctx)
                nvgMoveTo(S.ctx, pts[1], pts[2])
                for i = 3, #pts, 2 do nvgLineTo(S.ctx, pts[i], pts[i + 1]) end
                nvgClosePath(S.ctx)
                local paint = nvgImagePattern(S.ctx, 0, 0, iw, ih, 0, img, 1)
                nvgFillPaint(S.ctx, paint)
                nvgFill(S.ctx)
            else
                DrawBgPiece(img, x, y, w, h, x, y, w, h, false, false)
            end
        end
    end
end

--- 调试：给一个世界坐标，返回命中的交互点 id（没有就 nil）
function SceneUI.HitSpot(wx, wy)
    for _, sp in ipairs(SPOTS) do
        local g = sp.ground
        if g then
            if g.pts then
                if pointInPoly(wx, wy, g.pts) then return sp.id end
            elseif wx >= g.x and wx <= g.x + g.w and wy >= g.y and wy <= g.y + g.h then
                return sp.id
            end
        end
    end
    return nil
end

--- hover 高亮：把 ground 的整个形状染亮（只填充、不描边），画在遮挡层之后。
local function DrawSpotHighlight(camX, camY)
    if not S.hover then return end
    local z = SceneUI.ZoomLevel()
    for _, sp in ipairs(SPOTS) do
        local g = sp.ground
        if g then
            local hovered
            if g.pts then
                hovered = pointInPoly(S.hover.x / z + camX, S.hover.y / z + camY, g.pts)
            else
                local bx, by, bw, bh = shapeBBox(g)
                local sx, sy = (bx - camX) * z, (by - camY) * z
                hovered = S.hover.x >= sx and S.hover.x <= sx + bw * z
                    and S.hover.y >= sy and S.hover.y <= sy + bh * z
            end
            if hovered then
                local c = sp.color
                nvgBeginPath(S.ctx)
                if g.pts then
                    for i = 1, #g.pts, 2 do
                        if i == 1 then nvgMoveTo(S.ctx, g.pts[i], g.pts[i + 1])
                        else nvgLineTo(S.ctx, g.pts[i], g.pts[i + 1]) end
                    end
                    nvgClosePath(S.ctx)
                else
                    nvgRect(S.ctx, g.x, g.y, g.w, g.h)
                end
                nvgFillColor(S.ctx, nvgRGBA(c[1], c[2], c[3], 135))
                nvgFill(S.ctx)
            end
        end
    end
end

-- ---------------------------------------------------------------- 绘制：主体
--- 只画世界（背景 / 网格 / 交互点 / 人物），不画 HUD；铺满整个物理屏幕
---@param opts table|nil { dim = 暗幕透明度, input = 是否注册点击区域 }
function SceneUI.DrawWorld(opts)
    opts = opts or {}
    local camX, camY = SceneUI.Camera()
    local z = SceneUI.ZoomLevel()

    -- 物理屏幕在设计坐标里的范围（letterbox 也算进来，杜绝灰边）
    local vl, vt, vw, vh = UI.ViewRect()
    -- 换成世界尺度的可视矩形
    local wl, wt, ww, wh = camX + vl / z, camY + vt / z, vw / z, vh / z

    nvgSave(S.ctx)
    nvgScale(S.ctx, z, z)
    nvgTranslate(S.ctx, -camX, -camY)
    nvgScissor(S.ctx, wl, wt, ww, wh)

    DrawBackdrop(wl, wt, ww, wh)
    local gridOn = GridOn()
    if gridOn then
        DrawGrid(wl, wt, ww, wh)
        DrawAxes(wl, wt, ww, wh)
    end
    DrawWalkTarget()
    DrawSpots(camX, camY, opts.input ~= false)
    DrawHero()
    DrawOccluders()
    DrawSpotHighlight(camX, camY)
    -- 碰撞编辑器打开时把调试红框让开，免得和正在画的框糊在一起
    local editing = S.collEdit and S.collEdit.on
    if SceneUI.debugBoxes and not editing then SceneUI.DrawDebug() end

    nvgRestore(S.ctx)

    if gridOn then
        DrawRulers(vl, vt, vw, vh, camX, camY)
        DrawHeroCoords(camX, camY, vl, vt)
    end

    if opts.dim and opts.dim > 0 then
        UI.FillScreen({ 8, 6, 16, opts.dim })
    end
end

--- 面板模式的背景：场景铺满 + 不注册点击区域（面板自己接管输入）
function SceneUI.DrawPanelBg()
    SceneUI.DrawWorld({ input = false })
end

function SceneUI.Draw()
    SceneUI.DrawWorld()

    local vl, vt, vw, vh = UI.ViewRect()

    -- 顶部 / 底部轻微压暗，保证 HUD 可读
    nvgBeginPath(S.ctx)
    nvgRect(S.ctx, vl, vt, vw, 62)
    nvgFillColor(S.ctx, nvgRGBA(10, 8, 18, 105))
    nvgFill(S.ctx)
    nvgBeginPath(S.ctx)
    nvgRect(S.ctx, vl, vt + vh - 42, vw, 42)
    nvgFillColor(S.ctx, nvgRGBA(10, 8, 18, 88))
    nvgFill(S.ctx)

    DrawHUD()
    DrawJoystick()
end

--- 面板模式下的返回按钮
function SceneUI.DrawPanelBack()
    UI.Button("scene_back", 1108, 20, 136, 30, "← 返回场景", function()
        S.panelMode = nil
    end, { fontSize = 13, radius = 8, fill = { 40, 116, 74, 255 }, stroke = S.col.green })
end

--- 网格 / 坐标 / 碰撞箱开关（G 键）：三个一起切
function SceneUI.ToggleGrid()
    local sc = scene()
    sc.grid = not sc.grid
    SceneUI.debugBoxes = sc.grid
    UI.SetToast(sc.grid and "网格 / 坐标 / 碰撞箱：开" or "网格 / 坐标 / 碰撞箱：关", 1.2)
end

return SceneUI
