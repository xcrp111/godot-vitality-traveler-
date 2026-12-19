-- Combat/Room.lua — 由 Combat.lua 拆分而来（纯搬家，逻辑未改）
-- 依赖由 Combat.lua 的 AttachModules 注入。
local M = {}


local Combat, Dist, WORLD_H, WORLD_W, Config, ForestRooms

---@param d table
function M.Attach(d)
    Combat = d.Combat
    Dist = d.Dist
    WORLD_H = d.WORLD_H
    WORLD_W = d.WORLD_W
    Config = d.Config
    ForestRooms = d.ForestRooms
end

local GenerateForestProps, ApplyForestRoom, PickProp, GenerateWalls, ResolveCircleWalls, PointInWalls, CircleHitsWalls, NavHeapPush, NavHeapPop, NavEnsure, NavFindPath, LineClear, SmoothPath, EnemyMoveToward, LineHitsWall, MakeRingSegments

local FOREST_ROOM_OF = {
    standard = "normal", mixed = "normal", start = "normal", double = "normal",
    elite = "elite", boss = "boss", raid = "boss",
    shop = "shop", event = "event",
}

local FOREST_PROP_COUNT = {
    normal = { 7, 10 }, elite = { 7, 10 }, boss = { 3, 4 },
    event = { 4, 6 }, shop = { 4, 6 },
}

GenerateForestProps = function(cs, room)
    cs.props = {}
    local pool = {}
    for _, id in ipairs(room.pool or {}) do pool[#pool + 1] = id end
    -- Boss 房设计上中间留空，池子太小时补一批普通障碍
    local data = cs.biomeData or ForestRooms
    if #pool < 4 and data.normal then
        for _, id in ipairs(data.normal.pool or {}) do
            local dup = false
            for _, x in ipairs(pool) do if x == id then dup = true break end end
            if not dup then pool[#pool + 1] = id end
        end
    end
    local defs = data.props or {}
    if #pool == 0 then return end

    local range = FOREST_PROP_COUNT[cs.roomType] or { 6, 9 }
    local count = math.random(range[1], range[2])
    local spawnX, spawnY = cs.player.x, cs.player.y

    local function farFromOther(bx, by, bw, bh)
        for _, pr in ipairs(cs.props) do
            local b = pr.box
            local dx = math.max(0, math.max(bx - (b.x + b.w), b.x - (bx + bw)))
            local dy = math.max(0, math.max(by - (b.y + b.h), b.y - (by + bh)))
            if dx * dx + dy * dy < 96 * 96 then return false end
        end
        return true
    end

    for _ = 1, count do
        for _ = 1, 60 do
            local id = pool[math.random(1, #pool)]
            local d = defs[id]
            if d then
                -- 脚底锚点落在可走区域内
                local fx = math.random(90, WORLD_W - 90)
                local fy = math.random(190, WORLD_H - 90)
                local bx, by = fx + d.dx, fy + d.dy
                local ok = bx >= 56 and by >= 80 and bx + d.bw <= WORLD_W - 56 and by + d.bh <= WORLD_H - 72
                -- 别糊在出生点脸上
                if ok and Dist(fx, fy, spawnX, spawnY) < 170 then ok = false end
                -- 南北两个出口不要堵
                if ok and fx > 500 and fx < 780 and (fy < 210 or fy > 585) then ok = false end
                if ok and not farFromOther(bx, by, d.bw, d.bh) then ok = false end
                if ok then
                    local box = { x = bx, y = by, w = d.bw, h = d.bh }
                    cs.props[#cs.props + 1] = { id = id, x = fx, y = fy, def = d, box = box }
                    cs.walls[#cs.walls + 1] = { x = box.x, y = box.y, w = box.w, h = box.h }
                    break
                end
            end
        end
    end
    table.sort(cs.props, function(a, b) return a.y < b.y end)
end

ApplyForestRoom = function(cs)
    local data = cs.biomeData or ForestRooms
    local key = FOREST_ROOM_OF[cs.roomType]
    local room = key and data[key] or nil
    if not room then return false end
    cs.forestRoom = room
    cs.propDir = (data.dir or "image/map/forest") .. "/props/"
    cs.walls = {}
    -- 只保留外围边界碰撞；场内障碍后面随机生成
    for _, w in ipairs(room.walls or {}) do
        cs.walls[#cs.walls + 1] = { x = w[1], y = w[2], w = w[3], h = w[4] }
    end
    if room.spawn then
        cs.player.x = room.spawn[1]
        cs.player.y = room.spawn[2]
    end
    cs.forestSpotUsed = 0
    GenerateForestProps(cs, room)
    return true
end

PickProp = function(w, h)
    local aspect = w / math.max(1, h)
    local pool = {}
    for _, d in ipairs(Config.PropDefs or {}) do
        local propAspect = d.iw / d.ih
        local okAspect
        if aspect >= 1.7 then
            okAspect = propAspect >= 1.5          -- 又宽又矮的碰撞块：木头 / 灌木 / 废墟
        elseif aspect <= 1.0 then
            okAspect = propAspect <= 1.35         -- 瘦高的碰撞块：石头 / 蘑菇 / 树干
        else
            okAspect = propAspect <= 1.75
        end
        if okAspect and (not d.tall or h >= 55) then pool[#pool + 1] = d end
    end
    if #pool == 0 then
        for _, d in ipairs(Config.PropDefs or {}) do
            if not d.tall then pool[#pool + 1] = d end
        end
    end
    if #pool == 0 then return nil end
    local d = pool[math.random(1, #pool)]
    return {
        path = d.path, iw = d.iw, ih = d.ih, tall = d.tall,
        jitter = 0.94 + math.random() * 0.12,
    }
end

GenerateWalls = function(cs)
    local walls = {}
    local count = math.random(8, 10)
    local gap = 105
    for _ = 1, count do
        for _ = 1, 120 do
            local w = math.random(50, 95)
            local h = math.random(35, 70)
            local x = math.random(60, WORLD_W - 60 - w)
            local y = math.random(150, WORLD_H - 80 - h)
            local rect = { x = x, y = y, w = w, h = h, prop = PickProp(w, h) }
            local cx = x + w / 2
            local cy = y + h / 2
            local ok = Dist(cx, cy, WORLD_W / 2, WORLD_H / 2) > 170
            if ok then
                for _, o in ipairs(walls) do
                    local dx = math.max(0, math.max(rect.x - (o.x + o.w), o.x - (rect.x + rect.w)))
                    local dy = math.max(0, math.max(rect.y - (o.y + o.h), o.y - (rect.y + rect.h)))
                    if dx * dx + dy * dy < gap * gap then
                        ok = false
                        break
                    end
                end
            end
            if ok then
                walls[#walls + 1] = rect
                break
            end
        end
    end
    cs.walls = walls
end

ResolveCircleWalls = function(cs, x, y, r)
    for _ = 1, 2 do
        for _, w in ipairs(cs.walls) do
            local cx = Config.Clamp(x, w.x, w.x + w.w)
            local cy = Config.Clamp(y, w.y, w.y + w.h)
            local dx = x - cx
            local dy = y - cy
            local d2 = dx * dx + dy * dy
            if d2 < r * r then
                if d2 > 0.0001 then
                    local d = math.sqrt(d2)
                    local push = r - d
                    x = x + dx / d * push
                    y = y + dy / d * push
                else
                                        local dLeft = x - w.x
                    local dRight = w.x + w.w - x
                    local dTop = y - w.y
                    local dBottom = w.y + w.h - y
                    local m = math.min(dLeft, dRight, dTop, dBottom)
                    if m == dLeft then
                        x = w.x - r
                    elseif m == dRight then
                        x = w.x + w.w + r
                    elseif m == dTop then
                        y = w.y - r
                    else
                        y = w.y + w.h + r
                    end
                end
            end
        end
    end
    return x, y
end

PointInWalls = function(cs, x, y)
    for _, w in ipairs(cs.walls) do
        if x > w.x and x < w.x + w.w and y > w.y and y < w.y + w.h then
            return true
        end
    end
    return false
end

CircleHitsWalls = function(cs, x, y, r)
    for _, w in ipairs(cs.walls) do
        local cx = Config.Clamp(x, w.x, w.x + w.w)
        local cy = Config.Clamp(y, w.y, w.y + w.h)
        local dx = x - cx
        local dy = y - cy
        if dx * dx + dy * dy < r * r then
            return true
        end
    end
    return false
end

local NAV_CELL = 24          -- 寻路网格边长（世界像素）

local NAV_REPATH = 0.45      -- 每个敌人重算路径的间隔（秒）

local NAV_GOAL_MOVE = 48     -- 目标移动超过这个距离才重算

local ENEMY_DETOUR = { 55, 90, 125, 150 }

NavHeapPush = function(h, node, pri)
    local i = #h + 1
    h[i] = { node = node, pri = pri }
    while i > 1 do
        local parent = i // 2
        if h[parent].pri <= h[i].pri then break end
        h[parent], h[i] = h[i], h[parent]
        i = parent
    end
end

NavHeapPop = function(h)
    local top = h[1]
    local last = table.remove(h)
    if #h > 0 then
        h[1] = last
        local i = 1
        while true do
            local l, r, m = i * 2, i * 2 + 1, i
            if l <= #h and h[l].pri < h[m].pri then m = l end
            if r <= #h and h[r].pri < h[m].pri then m = r end
            if m == i then break end
            h[i], h[m] = h[m], h[i]
            i = m
        end
    end
    return top
end

NavEnsure = function(cs)
    local nav = cs.nav
    if nav and nav.wallCount == #cs.walls and nav.worldW == WORLD_W and nav.worldH == WORLD_H then
        return nav
    end
    local cols = math.ceil(WORLD_W / NAV_CELL) + 1
    local rows = math.ceil(WORLD_H / NAV_CELL) + 1
    local grid = {}
    for gy = 0, rows - 1 do
        for gx = 0, cols - 1 do
            local cx = (gx + 0.5) * NAV_CELL
            local cy = (gy + 0.5) * NAV_CELL
            -- 用略小于最小敌人的半径判阻挡，避免把窄通道整个封死
            grid[gy * cols + gx] = CircleHitsWalls(cs, cx, cy, 12) and 1 or 0
        end
    end
    nav = { cols = cols, rows = rows, grid = grid, wallCount = #cs.walls,
            worldW = WORLD_W, worldH = WORLD_H }
    cs.nav = nav
    return nav
end

local NAV_DIRS = {
    { 1, 0, 1.0 }, { -1, 0, 1.0 }, { 0, 1, 1.0 }, { 0, -1, 1.0 },
    { 1, 1, 1.4142 }, { 1, -1, 1.4142 }, { -1, 1, 1.4142 }, { -1, -1, 1.4142 },
}

NavFindPath = function(cs, sx, sy, tx, ty)
    local nav = NavEnsure(cs)
    local cols, rows, grid = nav.cols, nav.rows, nav.grid

    local function cellOf(x, y)
        return Config.Clamp(math.floor(x / NAV_CELL) + 1, 1, cols),
               Config.Clamp(math.floor(y / NAV_CELL) + 1, 1, rows)
    end
    local startX, startY = cellOf(sx, sy)
    local goalX, goalY = cellOf(tx, ty)

    -- 目标格被墙占：就近找一个空格当终点
    if grid[(goalY - 1) * cols + (goalX - 1)] == 1 then
        local bestD, bx, by
        for dy = -2, 2 do
            for dx = -2, 2 do
                local nx, ny = goalX + dx, goalY + dy
                if nx >= 1 and nx <= cols and ny >= 1 and ny <= rows
                    and grid[(ny - 1) * cols + (nx - 1)] == 0 then
                    local d = dx * dx + dy * dy
                    if not bestD or d < bestD then
                        bestD, bx, by = d, nx, ny
                    end
                end
            end
        end
        if bx then goalX, goalY = bx, by end
    end
    if grid[(startY - 1) * cols + (startX - 1)] == 1 then return nil end
    if startX == goalX and startY == goalY then return {} end

    local function idx(x, y) return (y - 1) * cols + (x - 1) end
    local gScore, cameFrom, closed = {}, {}, {}
    local open = {}
    local startI = idx(startX, startY)
    gScore[startI] = 0
    NavHeapPush(open, { startX, startY }, 0)

    local goalI = idx(goalX, goalY)
    local bestI, bestH = startI, math.abs(startX - goalX) + math.abs(startY - goalY)
    local guard = 0

    while #open > 0 do
        guard = guard + 1
        if guard > 4000 then break end
        local top = NavHeapPop(open)
        local cx, cy = top.node[1], top.node[2]
        local ci = idx(cx, cy)
        if closed[ci] then goto continue end
        closed[ci] = true
        if ci == goalI then break end

        local h = math.abs(cx - goalX) + math.abs(cy - goalY)
        if h < bestH then bestH, bestI = h, ci end

        local g = gScore[ci] or 0
        for _, d in ipairs(NAV_DIRS) do
            local nx, ny = cx + d[1], cy + d[2]
            if nx >= 1 and nx <= cols and ny >= 1 and ny <= rows then
                local ni = idx(nx, ny)
                if grid[ni] == 0 and not closed[ni] then
                    -- 斜着走时不允许“切墙角”
                    local ok = true
                    if d[1] ~= 0 and d[2] ~= 0 then
                        if grid[idx(nx, cy)] == 1 or grid[idx(cx, ny)] == 1 then ok = false end
                    end
                    if ok then
                        local ng = g + d[3]
                        if not gScore[ni] or ng < gScore[ni] then
                            gScore[ni] = ng
                            cameFrom[ni] = ci
                            NavHeapPush(open, { nx, ny }, ng + math.abs(nx - goalX) + math.abs(ny - goalY))
                        end
                    end
                end
            end
        end
        ::continue::
    end

    if not cameFrom[goalI] and goalI ~= startI then
        -- 目标没走到：退而求其次，走到离目标最近的可达格
        if bestI == startI then return nil end
        goalI = bestI
    end

    local cells = {}
    local cur = goalI
    local safety = 0
    while cur and cur ~= startI do
        safety = safety + 1
        if safety > 2000 then break end
        local y = math.floor(cur / cols) + 1
        local x = cur % cols + 1
        table.insert(cells, 1, {
            x = (x - 0.5) * NAV_CELL,
            y = (y - 0.5) * NAV_CELL,
        })
        cur = cameFrom[cur]
    end
    return cells
end

LineClear = function(cs, x0, y0, x1, y1, r)
    local dx, dy = x1 - x0, y1 - y0
    local dist = math.sqrt(dx * dx + dy * dy)
    if dist < 1 then return true end
    local steps = math.ceil(dist / 16)
    for i = 1, steps - 1 do
        local t = i / steps
        if CircleHitsWalls(cs, x0 + dx * t, y0 + dy * t, r or 12) then
            return false
        end
    end
    return true
end

SmoothPath = function(cs, sx, sy, cells, r)
    if not cells or #cells == 0 then return nil end
    local out = {}
    local cx, cy = sx, sy
    local i = 1
    while i <= #cells do
        local far = i
        for j = #cells, i, -1 do
            if LineClear(cs, cx, cy, cells[j].x, cells[j].y, r) then
                far = j
                break
            end
        end
        out[#out + 1] = cells[far]
        cx, cy = cells[far].x, cells[far].y
        i = far + 1
    end
    return out
end

EnemyMoveToward = function(cs, e, tx, ty, spd, dt)
    local step = spd * dt
    if step <= 0 then return end
    local ox, oy = e.x, e.y
    local dist = Dist(ox, oy, tx, ty)
    if dist < 0.001 then return end
    local r = e.radius or 14


    -- 2) 被墙挡住：走 A* 路径（间隔重算，目标明显移动也重算）
    local now = cs.time or 0
    local stale = (now - (e.pathT or -999)) > NAV_REPATH
        or not e.path
        or (e.pathGX and Dist(e.pathGX, e.pathGY, tx, ty) > NAV_GOAL_MOVE)
    if stale then
        local raw = NavFindPath(cs, ox, oy, tx, ty)
        e.path = SmoothPath(cs, ox, oy, raw, r)
        e.pathT = now
        e.pathGX, e.pathGY = tx, ty
    end

    local gx, gy = tx, ty
    if e.path and #e.path > 0 then
        -- 顺序跟点：走到一个就丢一个，不会在墙角两个点之间来回摆
        while #e.path > 0 and Dist(ox, oy, e.path[1].x, e.path[1].y) < 12 do
            table.remove(e.path, 1)
        end
        if #e.path > 0 then
            gx, gy = e.path[1].x, e.path[1].y
        end
    end

    local ang = math.atan(gy - oy, gx - ox)
    local rx, ry = ResolveCircleWalls(cs, ox + math.cos(ang) * step,
        oy + math.sin(ang) * step, r)
    if Dist(rx, ry, ox, oy) > step * 0.2 then
        e.x, e.y = rx, ry
        return
    end

    -- 3) 兜底：路径也走不动（被挤进死角）时沿墙滑动脱困
    local side = e.wallSide or 1
    local bestX, bestY, bestMoved
    local function trySide(s)
        local bx, by, bm
        for _, deg in ipairs(ENEMY_DETOUR) do
            local a2 = ang + math.rad(deg) * s
            local x2 = ox + math.cos(a2) * step
            local y2 = oy + math.sin(a2) * step
            local rx2, ry2 = ResolveCircleWalls(cs, x2, y2, r)
            local m2 = Dist(rx2, ry2, ox, oy)
            if m2 > step * 0.45 and (not bm or m2 > bm) then
                bx, by, bm = rx2, ry2, m2
            end
        end
        return bx, by, bm
    end
    bestX, bestY, bestMoved = trySide(side)
    if not bestX then
        side = -side
        bestX, bestY, bestMoved = trySide(side)
    end
    if bestX then
        e.x, e.y = bestX, bestY
        e.wallSide = side
        e.wallT = (e.wallT or 0) + dt
        if e.wallT > 3.0 then
            e.wallSide = -side
            e.wallT = 0
        end
    else
        e.wallSide = nil
        e.wallT = 0
    end
end

LineHitsWall = function(cs, x0, y0, x1, y1)
    local steps = 6
    for s = 1, steps do
        local t = s / steps
        if PointInWalls(cs, x0 + (x1 - x0) * t, y0 + (y1 - y0) * t) then
            return true
        end
    end
    return false
end

MakeRingSegments = function(n)
    local segs = {}
    for i = 1, n do segs[i] = true end
    return segs
end

-- 导出
M.FOREST_ROOM_OF = FOREST_ROOM_OF
M.FOREST_PROP_COUNT = FOREST_PROP_COUNT
M.GenerateForestProps = GenerateForestProps
M.ApplyForestRoom = ApplyForestRoom
M.PickProp = PickProp
M.GenerateWalls = GenerateWalls
M.ResolveCircleWalls = ResolveCircleWalls
M.PointInWalls = PointInWalls
M.CircleHitsWalls = CircleHitsWalls
M.NAV_CELL = NAV_CELL
M.NAV_REPATH = NAV_REPATH
M.NAV_GOAL_MOVE = NAV_GOAL_MOVE
M.ENEMY_DETOUR = ENEMY_DETOUR
M.NavHeapPush = NavHeapPush
M.NavHeapPop = NavHeapPop
M.NavEnsure = NavEnsure
M.NAV_DIRS = NAV_DIRS
M.NavFindPath = NavFindPath
M.LineClear = LineClear
M.SmoothPath = SmoothPath
M.EnemyMoveToward = EnemyMoveToward
M.LineHitsWall = LineHitsWall
M.MakeRingSegments = MakeRingSegments

return M
