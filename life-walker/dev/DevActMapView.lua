-- DevActMapView.lua — 层卡三选一 + 局内节点图 的可视化预览（不参与正式构建）
--
-- 跑法（cwd = 项目根）：
--   .cli\UrhoXRuntime.exe dev\DevActMapView.lua -tapcode_dir=. -tool_mode
--   截图：加 -screenshot=<绝对路径> -screenshot-frame=120 -x 1280 -y 720
--
-- 说明：只画，不接 Run/Screens，所以可以随便改样式而不影响主干。
-- 点卡片可以切换下面那张节点图（用的是同一个 ActMap.GenerateLayer）。

local Config = require "Config"
local UI = require "UI"
local S = require "State"
local ActMap = require "ActMap"
local Opportunity = require "Opportunity"

-- ---------------------------------------------------------------- 房间配色
local ROOM = {
    start     = { fill = { 58, 53, 80 },  text = { 214, 207, 232 }, ch = "起", name = "起点" },
    light     = { fill = { 43, 57, 68 },  text = { 185, 205, 217 }, ch = "战", name = "轻战房" },
    standard  = { fill = { 47, 74, 110 }, text = { 207, 224, 245 }, ch = "战", name = "标战房" },
    mixed     = { fill = { 58, 92, 140 }, text = { 216, 232, 255 }, ch = "混", name = "混战房" },
    elite     = { fill = { 111, 52, 80 }, text = { 255, 217, 230 }, ch = "精", name = "精英房" },
    double    = { fill = { 140, 51, 69 }, text = { 255, 217, 221 }, ch = "双", name = "双精英" },
    shop      = { fill = { 107, 86, 32 }, text = { 255, 233, 168 }, ch = "商", name = "商店房" },
    boss      = { fill = { 125, 42, 54 }, text = { 255, 208, 214 }, ch = "B",  name = "Boss 房" },
    encounter = { fill = { 122, 101, 38 }, text = { 255, 240, 184 }, ch = "遇", name = "不期而遇" },
    wish      = { fill = { 42, 95, 110 }, text = { 200, 240, 255 }, ch = "愿", name = "得偿所愿" },
    -- 模板里的 event 格 = 老的三个硬编码事件，进层时会被改造成「不期而遇 / 得偿所愿」，
    -- 所以卡片上用「机遇占位」而不是「?」，和右侧「机遇 N」那个数字对得上
    event     = { fill = { 82, 70, 44 },  text = { 255, 238, 190 }, ch = "遇", name = "机遇房（进层时确定）" },
}
local function Room(kind) return ROOM[kind] or ROOM.event end

local ACCENT = {
    gold   = { 255, 209, 102, 255 },
    cyan   = { 76, 201, 240, 255 },
    green  = { 126, 231, 135, 255 },
    red    = { 255, 107, 107, 255 },
    purple = { 190, 140, 255, 255 },
}

-- ---------------------------------------------------------------- 预览状态
local View = {
    level = 12,
    cards = nil,
    layer = nil,
    picked = 1,
}

local function BuildLayer(index)
    View.picked = index
    View.layer = ActMap.GenerateLayer(View.level, View.cards[index])
end

local function LoadLevel(level)
    View.level = level
    -- ACTMAP_SEED：强制指定种子（B1 的组内相对档约 10% 概率，固定种子下 1~20 关凑巧都不出）
    local seed = 20261107 + level
    if os and os.getenv then
        local v = tonumber(os.getenv("ACTMAP_SEED") or "")
        if v then seed = math.floor(v) end
    end
    math.randomseed(seed)
    View.cards = ActMap.RollCards(level)
    BuildLayer(1)
end

-- 截图脚本需要指定关卡：ACTMAP_LEVEL=1/12/20，没传就用 12
local function EnvLevel()
    if os and os.getenv then
        local v = tonumber(os.getenv("ACTMAP_LEVEL") or "")
        if v then return math.max(1, math.min(20, math.floor(v))) end
    end
    return 12
end

-- 排查用：ACTMAP_SCAN=1 时只打印不截图。
local function ScanRelativeLabels()
    -- 按 LoadLevel 的种子先扫一遍（这些就是能用 ACTMAP_LEVEL 直接截到的图）
    local out = {}
    for lv = 1, 20 do
        math.randomseed(20261107 + lv)
        local cards = ActMap.RollCards(lv)
        local n = 0
        for _, c in ipairs(cards) do
            if c.labelRelative then n = n + 1 end
        end
        out[#out + 1] = lv .. "=" .. n
    end
    print("[Scan] 相对档张数（关卡=张数）：" .. table.concat(out, " "))

    -- 再抽样确认机制本身有效：换个种子跑一大堆，看出现率是否接近 DevActMap 的 22/200
    local rolls, hits, firstSeed, firstLevel = 0, 0, nil, nil
    for k = 1, 10 do
        for lv = 1, 20 do
            local seed = 20261107 + lv + k * 37
            math.randomseed(seed)
            local cards = ActMap.RollCards(lv)
            rolls = rolls + 1
            for _, c in ipairs(cards) do
                if c.labelRelative then
                    hits = hits + 1
                    if not firstSeed then firstSeed, firstLevel = seed, lv end
                    break
                end
            end
        end
    end
    print(string.format("[Scan] 抽样 %d 次抽卡，出现组内相对档 %d 次（%.1f%%）",
        rolls, hits, hits / math.max(1, rolls) * 100))
    if firstSeed then
        print(string.format("[Scan] 想截图就用：ACTMAP_LEVEL=%d ACTMAP_SEED=%d", firstLevel, firstSeed))
    end
end

-- ACTMAP_SCAN：只打印排查信息（哪些关卡会出组内相对档），不截图。
-- ACTMAP_AXIS=1：把三张卡改成「一根轴」视图（左省右贵），方便比较哪个方案好读。
local function EnvScan()
    return os and os.getenv and os.getenv("ACTMAP_SCAN") == "1"
end

local function EnvAxis()
    return os and os.getenv and os.getenv("ACTMAP_AXIS") == "1"
end

-- ---------------------------------------------------------------- 绘制
-- 颜色必须跟 RiskLabel 的档位一一对应，不能自己另用一套阈值：
-- 旧版是 risk<=0.02 算绿、<=0.28 算金，而 RiskLabel 是 -0.20 / 0.10 / 0.32，
-- 结果「轻松 -0.22」和「常规 -0.18」都是绿的，三张卡看起来还是一样。
local RISK_COLOR = {
    ["轻松"] = ACCENT.green,
    ["常规"] = { 148, 170, 200 },   -- 软蓝灰：中性档，又和选中框的青区分开
    ["吃紧"] = ACCENT.gold,
    ["险恶"] = ACCENT.red,
}

local function RiskColor(label)
    return RISK_COLOR[label] or ACCENT.red
end

local function DrawMiniGrid(grid, x, y, cell, gap)
    local rows, cols = #grid, #grid[1]
    -- 卡牌上格子只有 17px，字会糊成一点：小于 24px 就只画色块，让它当「地形指纹」用
    local showText = cell >= 24
    for r = 1, rows do
        for c = 1, cols do
            local room = Room(grid[r][c])
            local cx = x + (c - 1) * (cell + gap)
            local cy = y + (r - 1) * (cell + gap)
            UI.Panel(cx, cy, cell, cell, 4, room.fill, { 20, 16, 28, 255 }, 1)
            if showText then
                UI.Text(cx + cell / 2, cy + cell / 2, math.floor(cell * 0.44), room.ch, room.text,
                    NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
            end
        end
    end
    return cols * cell + (cols - 1) * gap, rows * cell + (rows - 1) * gap
end

local function RGBA(c, a) return nvgRGBA(c[1], c[2], c[3], a or 255) end

-- UTF-8 取首字（中文 3 字节，ASCII 1 字节）
local function FirstChar(s)
    if not s or s == "" then return "" end
    local b = string.byte(s, 1) or 65
    if b >= 240 then return string.sub(s, 1, 4) end
    if b >= 224 then return string.sub(s, 1, 3) end
    if b >= 192 then return string.sub(s, 1, 2) end
    return string.sub(s, 1, 1)
end

-- 牌面纹章：同心环 + 放射刻线 + 多边形，参数全从卡片数据推，
-- 所以同一次抽卡里三张天然不一样（锐度/精英数/风险档都不同），不需要美术资源。
local function DrawSigil(cx, cy, r, card, tint)
    local ctx = S.ctx
    local pip = math.max(3, math.min(12, card.preview.combat + card.preview.elite * 2))

    -- 外轮廓按风险档变：轻松 = 圆，常规 = 六边，吃紧 = 四角星，险恶 = 八角星。
    -- 用形状而不是色差来区分档位——徽标颜色再鲜，离得远也看不出来。
    local label = card.riskLabel
    local pts, inner = 48, 1.0
    if label == "常规" then pts, inner = 6, 1.0
    elseif label == "吃紧" then pts, inner = 4, 0.58
    elseif label == "险恶" then pts, inner = 8, 0.62 end

    nvgBeginPath(ctx)
    for k = 0, pts - 1 do
        local a = (k / pts) * math.pi * 2 - math.pi / 2
        local rr = r * ((k % 2 == 0) and 1.0 or inner)
        local px, py = cx + math.cos(a) * rr, cy + math.sin(a) * rr
        if k == 0 then nvgMoveTo(ctx, px, py) else nvgLineTo(ctx, px, py) end
    end
    nvgClosePath(ctx)
    nvgStrokeColor(ctx, RGBA(tint, 190))
    nvgStrokeWidth(ctx, 2)
    nvgStroke(ctx)

    nvgBeginPath(ctx)
    nvgCircle(ctx, cx, cy, r * (inner < 1 and 0.46 or 0.74))
    nvgStrokeColor(ctx, RGBA(tint, 70))
    nvgStrokeWidth(ctx, 1)
    nvgStroke(ctx)

    -- 放射刻线（条数跟着房间数走）
    for k = 0, pip - 1 do
        local a = (k / pip) * math.pi * 2 - math.pi / 2
        local r1 = r * (inner < 1 and 0.50 or 0.80)
        local r2 = r * 0.92
        nvgBeginPath(ctx)
        nvgMoveTo(ctx, cx + math.cos(a) * r1, cy + math.sin(a) * r1)
        nvgLineTo(ctx, cx + math.cos(a) * r2, cy + math.sin(a) * r2)
        nvgStrokeColor(ctx, RGBA(tint, 85))
        nvgStrokeWidth(ctx, 1)
        nvgStroke(ctx)
    end
end

local function DrawCards()
    -- 2026-12-04：340 → 316，把下面那条「相对位置」刻度还给全宽（不缩就摆不开）
    local cardW, cardH, gap = 232, 316, 20
    local totalW = cardW * 3 + gap * 2
    local x0 = (Config.DESIGN_W - totalW) / 2
    local y0 = 76

    for i, card in ipairs(View.cards) do
        local x = x0 + (i - 1) * (cardW + gap)
        local y = y0
        local picked = (i == View.picked)
        local rc = RiskColor(card.riskLabel)

        -- 牌背景：卡片自己的微色偏（按风险档取色），选中时更亮
        local lift = picked and 16 or 0
        local bg = {
            30 + math.floor(rc[1] * 0.06) + lift,
            26 + math.floor(rc[2] * 0.06) + lift,
            40 + math.floor(rc[3] * 0.06) + lift,
            255,
        }
        UI.Panel(x, y, cardW, cardH, 14, bg, picked and ACCENT.cyan or RGBA(rc, 150), picked and 3 or 2)

        -- 内框（真卡都有的一圈压边），让它看起来是印出来的而不是画在一块面板上
        UI.Panel(x + 7, y + 7, cardW - 14, cardH - 14, 10, { 0, 0, 0, 0 },
            picked and RGBA(ACCENT.cyan, 90) or RGBA(rc, 70), 1)

        -- 左上角标：关卡号（对应实体卡的花色/点数位置）
        UI.Text(x + 16, y + 16, 10, "第 " .. View.level .. " 关", { 158, 150, 178, 255 })

        -- 牌面窗：深色内凹 + 纹章 + 大字（词条首字）。卡高缩到 316 后窗高 112→96
        local winX, winY, winW, winH = x + 14, y + 32, cardW - 28, 96
        UI.Panel(winX, winY, winW, winH, 8,
            { 18 + math.floor(rc[1] * 0.05), 15 + math.floor(rc[2] * 0.05), 25 + math.floor(rc[3] * 0.05), 255 },
            RGBA(rc, 60), 1)
        local cx, cy = winX + winW / 2, winY + winH / 2 + 2
        DrawSigil(cx, cy, 32, card, rc)
        local glyph = FirstChar(card.modName)
        if glyph ~= "" then
            UI.Text(cx, cy, 32, glyph, RGBA(rc, 205), NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        end

        -- 牌顶色带：卡片身份的第一眼信号（实体卡的色条/烫边）
        UI.Panel(x + 7, y + 7, cardW - 14, 5, 3, RGBA(rc, 230), nil)

        -- 风险徽标浮在牌面右上角：实心亮底 + 深色字，拉远也能读
        local badgeW, badgeH = 92, 24
        local badgeX, badgeY = winX + winW - badgeW - 8, winY + 12
        UI.Panel(badgeX, badgeY, badgeW, badgeH, 12, rc, { 24, 20, 32, 200 }, 1)
        -- B1：档名是按本组相对位置微调的卡打一个小点（数字仍是绝对强度）。
        -- 两个坑：① 放徽标外侧会被牌面纹章的同心环吞掉（实测根本看不见）；
        -- ② 直接 nvgFillColor 传颜色表无效（那是给 UI.Panel 用的），所以用 UI.Panel 画圆点。
        local relativeDot = card.labelRelative and 8 or 0
        if card.labelRelative then
            UI.Panel(badgeX + 8, badgeY + badgeH / 2 - 3, 6, 6, 3, { 24, 20, 32, 230 })
        end
        UI.Text(badgeX + badgeW / 2 + relativeDot, badgeY + badgeH / 2, 13,
            string.format("%s %+.2f", card.riskLabel, card.risk), { 24, 20, 32, 255 },
            NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)

        -- 牌名条
        UI.Text(x + 16, y + 134, 17, card.templateName, S.col.text)
        UI.Text(x + 16, y + 156, 12, "× " .. card.modName, ACCENT.cyan)
        UI.Line(x + 14, y + 172, x + cardW - 14, y + 172, RGBA(rc, 55), 1)

        -- 左下：迷你地图（4×4），右下：四项房数 + 银币
        DrawMiniGrid(card.grid, x + 16, y + 180, 17, 3)

        local tx = x + 112
        local p = card.preview
        UI.Text(tx, y + 178, 11, "战斗", S.col.dim)
        UI.Text(tx + 30, y + 177, 13, tostring(p.combat), S.col.text)
        UI.Text(tx, y + 195, 11, "精英", S.col.dim)
        UI.Text(tx + 30, y + 194, 13, tostring(p.elite), ACCENT.red)
        UI.Text(tx, y + 212, 11, "商店", S.col.dim)
        UI.Text(tx + 30, y + 211, 13, tostring(p.shop), ACCENT.gold)
        UI.Text(tx, y + 229, 11, "机遇", S.col.dim)
        UI.Text(tx + 30, y + 228, 13, tostring(p.special), ACCENT.purple)

        -- 底部三行：本卡对「下一层」的回响（新）→ 银币 / 相对分档
        -- 为什么放在卡上而不是别处：玩家选卡时唯一能看的地方就是这张牌，
        -- 而「我选它，下一步会变难还是变富」必须和「这一层多贵」同屏才能一起权衡。
        local nx = card.next
        if nx then
            UI.Line(x + 14, y + 260, x + cardW - 14, y + 260, RGBA(rc, 40), 1)
            UI.Text(x + 16, y + 266, 10, "下一层", S.col.dim)
            local nC = (nx.id == "steady") and S.col.dim or rc
            UI.Text(x + 60, y + 265, 11, nx.name, nC)
            UI.Text(x + 16, y + 280, 10, nx.short or nx.desc, { 158, 152, 180, 255 })
        end

        -- 底栏：银币（左）+ 相对分档（右，右对齐到卡片内边）
        -- M2：「轻松」只描述战斗强度，收益必须自己可读，不能靠比较数字。
        local tierColor = (card.silverTier == 3) and ACCENT.gold or { 190, 183, 212, 255 }
        UI.Text(x + 16, y + 297, 11, p.silver .. " 银币", S.col.text)
        UI.Text(x + cardW - 16, y + 296, 13,
            (card.silverStars or "") .. " " .. (card.silverLabel or ""),
            tierColor, NVG_ALIGN_RIGHT)

        UI.Region("card_" .. i, x, y, cardW, cardH, function()
            BuildLayer(i)
        end, true)
    end

    -- 卡片下方一条细刻度（用户 2026-12-01 反馈：更喜欢竖牌版，因为信息更清楚）
    -- 所以不拿轴换卡片，只把「相对位置」压成一条条：三个小三角按银币排开，选中那张提亮
    -- 卡片缩到 316 后，卡片下方又有 48px 空隙：刻度回到全宽（左 120 / 右 1160）
    local stripY = 402
    local sx0, sx1 = 120, 1160
    local lo, hi = 1e18, -1e18
    for _, c in ipairs(View.cards) do
        local v = c.preview.silver
        if v < lo then lo = v end
        if v > hi then hi = v end
    end
    local span = math.max(1, hi - lo)
    -- 布局算术抽到 ActMap.AxisLayout（纯函数，DevActMap 里有断言）：
    -- 保序 + 相邻至少 MIN_GAP + 跨度加下限（否则 353/354/355 会被拉成整屏宽）
    local vals = {}
    for i, c in ipairs(View.cards) do vals[i] = c.preview.silver end
    local positions = ActMap.AxisLayout(vals, sx0, sx1, { minGap = 56, minSpan = 120 })
    local mean = 0
    for _, c in ipairs(View.cards) do mean = mean + c.preview.silver end
    mean = mean / #View.cards

    local spanEff = math.max(span, 120)
    UI.Panel(sx0, stripY, sx1 - sx0, 2, 1, { 62, 56, 84, 255 })
    local mx = sx0 + (mean - lo) / spanEff * (sx1 - sx0)
    local yy = stripY - 7
    while yy < stripY + 9 do
        UI.Panel(mx - 1, yy, 2, 5, 0, { 168, 160, 190, 110 })
        yy = yy + 9
    end

    local nodes = {}
    for i, c in ipairs(View.cards) do
        nodes[#nodes + 1] = { idx = i, v = c.preview.silver, x = positions[i] or sx0 }
    end
    table.sort(nodes, function(a, b) return a.x < b.x end)
    for _, n in ipairs(nodes) do
        local picked = (n.idx == View.picked)
        local rc = RiskColor(View.cards[n.idx].riskLabel)
        local w = picked and 12 or 10
        local h = picked and 12 or 10
        UI.Panel(n.x - w / 2, stripY - h - 2, w, h, 2, rc,
            picked and ACCENT.cyan or nil, picked and 2 or 0)
    end
    -- 两端标清楚它量的是银币（全宽版能摆下两个字）
    UI.Text(sx0 - 12, stripY + 1, 10, "银币少", { 130, 124, 152, 255 },
        NVG_ALIGN_RIGHT + NVG_ALIGN_MIDDLE)
    UI.Text(sx1 + 12, stripY + 1, 10, "银币多", { 130, 124, 152, 255 },
        NVG_ALIGN_LEFT + NVG_ALIGN_MIDDLE)
end

local function DrawAxis()
    -- 把三张卡排到一根轴：左省、右贵，点位上直接读「多贵」，标签上读风险档
    local cards = View.cards
    if not cards or #cards == 0 then return end

    local axisY, x0, x1 = 205, 190, 1100
    local lo, hi = 1e18, -1e18
    for _, c in ipairs(cards) do
        local v = c.preview.silver
        if v < lo then lo = v end
        if v > hi then hi = v end
    end
    local span = math.max(1, hi - lo)
    local mean = 0
    for _, c in ipairs(cards) do mean = mean + c.preview.silver end
    mean = mean / #cards

    -- 先算出「按比例的理想位置」，再按「保序 + 保底间距」撑开
    -- 为什么不能只用比例：231 和 319 会挤在一起、654 逼到右端，反而比三张卡难读
    local MIN_GAP = 190
    local nodes = {}
    for i, c in ipairs(cards) do
        nodes[#nodes + 1] = { idx = i, card = c, v = c.preview.silver }
    end
    table.sort(nodes, function(a, b) return a.v < b.v end)
    for _, n in ipairs(nodes) do
        n.x = x0 + (n.v - lo) / span * (x1 - x0)
    end
    for i = 2, #nodes do
        if nodes[i].x < nodes[i - 1].x + MIN_GAP then
            nodes[i].x = nodes[i - 1].x + MIN_GAP
        end
    end
    -- 整体往左推，保证最后一个点不越界
    local over = nodes[#nodes].x - x1
    if over > 0 then
        for _, n in ipairs(nodes) do n.x = n.x - over end
    end
    if nodes[1].x < x0 then
        local shift = x0 - nodes[1].x
        for _, n in ipairs(nodes) do n.x = n.x + shift end
    end

    -- 轴线
    UI.Panel(x0, axisY - 1, x1 - x0, 2, 1, { 74, 66, 100, 255 })
    -- 两端注释
    UI.Text(x0 - 8, axisY + 22, 12, "省", { 150, 143, 170, 255 }, NVG_ALIGN_RIGHT + NVG_ALIGN_MIDDLE)
    UI.Text(x1 + 8, axisY + 22, 12, "贵", { 150, 143, 170, 255 }, NVG_ALIGN_LEFT + NVG_ALIGN_MIDDLE)

    -- 均值虚线（一段一段画，NanoVG 没有 dash）
    local mx = x0 + (mean - lo) / span * (x1 - x0)
    local yy = axisY - 56
    while yy < axisY + 56 do
        UI.Panel(mx - 1, yy, 2, 7, 0, { 168, 160, 190, 120 })
        yy = yy + 13
    end
    UI.Text(mx, axisY - 66, 12, "本组均值 " .. math.floor(mean + 0.5), { 168, 160, 190, 255 },
        NVG_ALIGN_CENTER + NVG_ALIGN_BOTTOM)

    -- 每张卡一个点
    for _, n in ipairs(nodes) do
        local c, x = n.card, n.x
        local rc = RiskColor(c.riskLabel)
        local picked = (n.idx == View.picked)
        local r = picked and 11 or 9
        UI.Panel(x - r, axisY - r, r * 2, r * 2, r, rc, picked and ACCENT.cyan or nil,
            picked and 3 or 1)
        UI.Text(x, axisY - 34, 13, string.format("%s %+.2f", c.riskLabel, c.risk), rc,
            NVG_ALIGN_CENTER + NVG_ALIGN_BOTTOM)
        UI.Text(x, axisY + 24, 15, c.templateName, S.col.text, NVG_ALIGN_CENTER + NVG_ALIGN_TOP)
        UI.Text(x, axisY + 46, 13, c.preview.silver .. " 银币", S.col.text, NVG_ALIGN_CENTER + NVG_ALIGN_TOP)
        local tierColor = (c.silverTier == 3) and ACCENT.gold or { 190, 183, 212, 255 }
        UI.Text(x, axisY + 66, 12, (c.silverStars or "") .. " " .. (c.silverLabel or ""),
            tierColor, NVG_ALIGN_CENTER + NVG_ALIGN_TOP)
        UI.Text(x, axisY + 84, 11, "→ " .. ((c.next and c.next.name) or "-"),
            { 158, 152, 180, 255 }, NVG_ALIGN_CENTER + NVG_ALIGN_TOP)
        UI.Region("axis_" .. n.idx, x - 60, axisY - 70, 120, 150, function()
            View.picked = n.idx
            View.layer = ActMap.GenerateLayer(View.level, View.cards[n.idx])
        end, true)
    end

    -- 读法提示
    UI.Text(48, 316, 13,
        "顺序 = 银币多少（越右越贵）；相邻两点至少隔 190px，所以不按严格比例；数字以标注为准",
        { 168, 160, 190, 255 })
end

local function DrawLayerGraph(x0, y0, cell, gap)
    local layer = View.layer
    if not layer then return end
    local rows, cols = layer.rows, layer.cols

    local function Center(r, c)
        return x0 + (c - 1) * (cell + gap) + cell / 2,
               y0 + (r - 1) * (cell + gap) + cell / 2
    end

    -- 连线先画，压在格子下面
    for r = 1, rows do
        for c = 1, cols do
            local list = layer.edges[ActMap.EKey(r, c)] or {}
            for _, nb in ipairs(list) do
                local x1, y1 = Center(r, c)
                local x2, y2 = Center(nb[1], nb[2])
                UI.Line(x1, y1, x2, y2, { 74, 66, 100, 255 }, 4)
            end
        end
    end

    -- 死胡同标记
    local dead = {}
    for _, s in ipairs(layer.specials) do
        if s.deadEnd then dead[s.r .. "," .. s.c] = true end
    end

    for r = 1, rows do
        for c = 1, cols do
            local kind = layer.grid[r][c]
            local room = Room(kind)
            local x = x0 + (c - 1) * (cell + gap)
            local y = y0 + (r - 1) * (cell + gap)
            local isSpecial = (kind == "encounter" or kind == "wish")
            local stroke = { 20, 16, 28, 255 }
            local sw = 2
            if isSpecial then stroke = ACCENT.gold; sw = 3 end
            if dead[r .. "," .. c] then stroke = ACCENT.gold; sw = 2 end
            UI.Panel(x, y, cell, cell, 9, room.fill, stroke, sw)
            UI.Text(x + cell / 2, y + cell / 2, math.floor(cell * 0.42), room.ch, room.text,
                NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
            if dead[r .. "," .. c] then
                UI.Text(x + cell / 2, y + cell - 13, 11, "死胡同", ACCENT.gold,
                    NVG_ALIGN_CENTER + NVG_ALIGN_BOTTOM)
            end
        end
    end
end

local function DrawSideInfo(x0, y0, w)
    local card = View.cards[View.picked]
    local layer = View.layer

    UI.Text(x0, y0, 16, "这张卡：" .. card.templateName .. " × " .. card.modName, S.col.text)
    UI.TextBox(x0, y0 + 26, w, 13, card.mod.desc, S.col.dim)
    if card.labelRelative then
        -- B1 的档名是按本组相对位置微调的，数字才是绝对强度；不写清楚会被当成显示 bug
        UI.Text(x0, y0 + 52, 12, "· 档名按本组相对位置微调，真实强度看数字（" .. string.format("%+.2f", card.risk) .. "）",
            { 158, 150, 178, 255 })
    end

    local y = y0 + 70
    UI.Text(x0, y, 14, "本层机遇房", S.col.dim)
    y = y + 20
    if #layer.specials == 0 then
        UI.Text(x0, y, 15, "（没有）", S.col.dim)
        y = y + 22
    end
    for _, s in ipairs(layer.specials) do
        local room = Room(s.kind)
        UI.Panel(x0, y, 24, 24, 6, room.fill, ACCENT.gold, 1)
        UI.Text(x0 + 12, y + 12, 13, room.ch, room.text, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        local label = room.name .. "  (" .. s.r .. "," .. s.c .. ")"
        if s.deadEnd then label = label .. "  · 死胡同" end
        if s.wasEvent then label = label .. "  · 原事件房改造" end
        UI.Text(x0 + 34, y + 5, 14, label, S.col.text)
        y = y + 28
    end

    y = y + 8
    UI.Text(x0, y, 14, "图例", S.col.dim)
    y = y + 18
    local order = { "start", "light", "standard", "mixed", "elite", "double", "shop", "boss", "encounter", "wish" }
    for i, kind in ipairs(order) do
        local col = (i - 1) % 2
        local row = math.floor((i - 1) / 2)
        local rx = x0 + col * (w / 2)
        local ry = y + row * 20
        local room = Room(kind)
        UI.Panel(rx, ry, 18, 18, 4, room.fill, { 20, 16, 28, 255 }, 1)
        UI.Text(rx + 9, ry + 9, 11, room.ch, room.text, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        UI.Text(rx + 26, ry + 2, 13, room.name, S.col.dim)
    end
    UI.Text(x0, y + 5 * 20 + 4, 12, "卡片上的「遇」= 机遇占位（进层后才定具体类型）", S.col.dim)

    local noteY = y + 5 * 20 + 26
    UI.Text(x0, noteY, 12, "每层固定 1 个机遇房；村落改为战斗房 12% 掉落；", S.col.dim)
    UI.Text(x0, noteY + 18, 12, "「命运」收进得偿所愿的第五个方向「搏」。", S.col.dim)
end

function HandleRender()
    nvgBeginFrame(S.ctx, graphics:GetWidth(), graphics:GetHeight(), S.dpr)
    S.regions = {}
    UI.BeginDesign()

    nvgBeginPath(S.ctx)
    nvgRect(S.ctx, 0, 0, Config.DESIGN_W, Config.DESIGN_H)
    nvgFillColor(S.ctx, nvgRGBA(22, 17, 30, 255))
    nvgFill(S.ctx)

    local act = ActMap.ActOfLevel(View.level)
    UI.Text(48, 26, 26, "第 " .. View.level .. " 关", S.col.text)
    UI.Text(190, 32, 15, (act and ("第 " .. act.id .. " 幕 · " .. act.name) or ""), S.col.dim)
    -- 副标题是全屏对比度最低的一行，但它也是唯一告诉人「可以点卡片」的一句，提亮一档
    UI.Text(48, 60, 14, "层卡三选一 · 点卡片切换下方节点图（这是 dev 预览，不进正式流程）",
        { 168, 160, 190, 255 })
    if View.axis then DrawAxis() else DrawCards() end

    -- 视图切换按钮：以前只能靠环境变量 ACTMAP_AXIS，上会现场没法改；
    -- 现在右上角放一个可点按钮，点一下就切（环境变量仍然当初始值）。
    do
        local bx, by, bw, bh = 1000, 54, 232, 26
        local on = View.axis
        UI.Panel(bx, by, bw, bh, 13,
            on and RGBA(ACCENT.cyan, 28) or { 255, 255, 255, 12 },
            on and ACCENT.cyan or { 120, 114, 145, 255 }, 1)
        UI.Text(bx + 14, by + 7, 12,
            on and "轴视图（点此回竖牌）" or "竖牌视图（点此看轴）",
            on and ACCENT.cyan or { 176, 169, 200, 255 })
        UI.Region("toggle_axis", bx, by, bw, bh, function()
            View.axis = not View.axis
        end)
    end

    if View.axis then
        UI.Text(48, 88, 12, "轴版：只比钱和风险，省掉迷你图与房间数（上会解释用）",
            { 130, 124, 152, 255 })
    end

    -- 节点图：卡片高度涨到 340（多了「下一层」那行）+ 它下面还有一条细刻度，
    -- 所以整块下移到 440、格子 58→52，避免卡片/刻度被图盖住
    local gx, gy, cell, gap = 48, 440, 52, 8
    DrawLayerGraph(gx, gy, cell, gap)
    local gw = View.layer.cols * cell + (View.layer.cols - 1) * gap
    UI.Text(gx, gy + View.layer.rows * (cell + gap) + 2, 12,
        "4×4 节点图 · 金框 = 机遇房 / 死胡同", S.col.dim)

    -- 说明区右移、加宽到与三张卡的右边界对齐（1005 vs 卡片 1008），把右侧那片空白吃掉
    DrawSideInfo(gx + gw + 48, 418, 650)

    UI.Text(Config.DESIGN_W - 48, 34, 11, "DevActMapView · 数据来自 ActMap.RollCards / GenerateLayer",
        { 110, 103, 130, 255 }, NVG_ALIGN_RIGHT)

    UI.EndDesign()
    nvgEndFrame(S.ctx)
end

function HandleUpdate(eventType, eventData)
    UI.UpdateToast(eventData["TimeStep"]:GetFloat())
end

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
    S.font = nvgCreateFont(S.ctx, "sans", "Fonts/MiSans-Regular.ttf")
    if S.font == -1 then print("[View] WARNING: font load failed") end

    S.regions = {}
    S.data = { version = 1, gold = 0, exp = 0, levels = { swordsman = 1 }, classExp = {}, unlocked = 20 }

    View.level = EnvLevel()
    View.axis = EnvAxis()
    LoadLevel(View.level)
    if EnvScan() then ScanRelativeLabels() end

    -- 自检：把布局数字打出来，方便在无截图时也能核对
    local cardW, gap = 232, 20
    local totalW = cardW * 3 + gap * 2
    print(string.format("[View] level=%d cards=%d 卡片总宽=%d (画布 %d) 居中左边距=%d",
        View.level, #View.cards, totalW, Config.DESIGN_W, (Config.DESIGN_W - totalW) / 2))
    for i, c in ipairs(View.cards) do
        print(string.format("[View] card%d %s × %s  risk=%+.2f %s%s  silver=%d 战斗%d 精英%d 商店%d 机遇%d",
            i, c.templateName, c.modName, c.risk, c.riskLabel,
            c.labelRelative and "(相对)" or "", c.preview.silver,
            c.preview.combat, c.preview.elite, c.preview.shop, c.preview.special))
    end
    local l = View.layer
    local specials = {}
    for _, s in ipairs(l.specials) do
        specials[#specials + 1] = string.format("%s@(%d,%d)%s", s.kind, s.r, s.c, s.deadEnd and "·死胡同" or "")
    end
    local edgeCount = 0
    for _, list in pairs(l.edges) do edgeCount = edgeCount + #list end
    print(string.format("[View] layer %dx%d 边=%d 机遇房=%s", l.cols, l.rows, edgeCount, table.concat(specials, " ")))

    SubscribeToEvent(S.ctx, "NanoVGRender", "HandleRender")
    SubscribeToEvent("Update", "HandleUpdate")
    print("[View] started")
end
