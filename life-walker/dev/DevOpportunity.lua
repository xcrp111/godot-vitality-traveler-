-- DevOpportunity.lua — 机遇池预览页（dev 专用，不参与正式构建）
--
-- 为什么要它：30 条机遇现在只活在数据结构和断言里，人和 review 都只能读代码。
-- 这一页把它们画出来，能翻页、能按类型看，文案调性一眼可见。
--
-- 跑法（cwd = 项目根）：
--   .cli\UrhoXRuntime.exe dev\DevOpportunity.lua -tapcode_dir=. -tool_mode
--   截图：加 -screenshot=<绝对路径> -screenshot-frame=100 -x 1280 -y 720
--   环境变量：OPP_KIND=all|village|encounter|wish|chance，OPP_PAGE=0..N（截图用）

local Config = require "Config"
local UI = require "UI"
local S = require "State"
local Opportunity = require "Opportunity"

local View = { kind = "all", page = 0 }
local PER_PAGE = 6

local COL = {
    bg      = { 22, 17, 30, 255 },
    card    = { 26, 21, 36, 255 },
    border  = { 58, 50, 78, 255 },
    text    = { 232, 228, 242, 255 },
    dim     = { 130, 124, 152, 255 },
    faint   = { 96, 90, 116, 255 },
    gain    = { 140, 220, 160, 255 },
    cost    = { 240, 150, 150, 255 },
    accent  = { 76, 201, 240, 255 },
}

local function RGB(r, g, b, a) return { r, g, b, a or 255 } end

local function EnvStr(name)
    local v = os and os.getenv and os.getenv(name)
    if not v or v == "" then return nil end
    return v
end

local function EnvNum(name, default)
    local v = tonumber(EnvStr(name) or "")
    if not v then return default end
    return math.floor(v)
end

-- 把 cost / gain 表转换成一小段中文，界面和 review 都用这套说法
local FIELD_ORDER = { "silver", "gold", "exp", "healPct", "hpPct", "shieldPct",
                      "buff", "item", "intel", "reroll", "stepRisk", "nextElite" }
local FIELD_LABEL = {
    silver = "银币", gold = "局外金币", exp = "可分配经验",
    buff = "强化", item = "道具", intel = "全层情报", reroll = "免费重随",
}
local BUFF_NAME = { white = "白", blue = "蓝", purple = "紫", gold = "金" }

local function FmtEffect(t, sign)
    if not t then return "" end
    local parts = {}
    for _, k in ipairs(FIELD_ORDER) do
        local v = t[k]
        if v ~= nil and v ~= 0 and v ~= false then
            if k == "silver" or k == "gold" or k == "exp" then
                parts[#parts + 1] = string.format("%s%d %s", sign, v, FIELD_LABEL[k])
            elseif k == "healPct" then
                parts[#parts + 1] = string.format("%s回血 %d%%", sign, math.floor(v * 100 + 0.5))
            elseif k == "hpPct" then
                parts[#parts + 1] = string.format("-扣血 %d%%", math.floor(v * 100 + 0.5))
            elseif k == "shieldPct" then
                parts[#parts + 1] = string.format("%s护盾 %d%%", sign, math.floor(v * 100 + 0.5))
            elseif k == "buff" then
                parts[#parts + 1] = string.format("%s%s强化", sign, BUFF_NAME[v] or tostring(v))
            elseif k == "item" then
                parts[#parts + 1] = string.format("%s道具×%d", sign, v)
            elseif k == "intel" then
                parts[#parts + 1] = string.format("%s%s", sign, FIELD_LABEL.intel)
            elseif k == "reroll" then
                parts[#parts + 1] = string.format("%s重随×%d", sign, v)
            elseif k == "stepRisk" then
                parts[#parts + 1] = string.format("本层风险 +%d 档", v)
            elseif k == "nextElite" then
                -- 跟 sign 无关：不管写在代价位还是收益位，「下一层多一间精英」都是坏处
                parts[#parts + 1] = string.format("下一层精英 +%d", v)
            end
        end
    end
    return table.concat(parts, "  ")
end

local function RollExpect(roll)
    local sum = 0
    for _, t in ipairs(roll) do
        local g = t.gain and (t.gain.silver or 0) or 0
        local c = t.cost and (t.cost.silver or 0) or 0
        sum = sum + t.p * (g - c)
    end
    return sum
end

local function Filtered()
    local out = {}
    for _, d in ipairs(Opportunity.DEFS) do
        if View.kind == "all" or d.kind == View.kind then
            out[#out + 1] = d
        end
    end
    return out
end

local function KindCount(kind)
    if kind == "all" then return #Opportunity.DEFS end
    local n = 0
    for _, d in ipairs(Opportunity.DEFS) do
        if d.kind == kind then n = n + 1 end
    end
    return n
end

local function Btn(id, x, y, w, h, label, on, active)
    UI.Panel(x, y, w, h, h / 2,
        active and RGB(76, 201, 240, 30) or RGB(255, 255, 255, 12),
        active and RGB(76, 201, 240, 255) or RGB(96, 90, 116, 255), 1)
    UI.Text(x + w / 2, y + h / 2, 12, label,
        active and RGB(76, 201, 240, 255) or RGB(196, 190, 214, 255),
        NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    UI.Region(id, x, y, w, h, function() on() end)
end

-- ---------------------------------------------------------------- 单张条目卡
local function DrawEntry(x, y, w, h, d)
    local K = Opportunity.KINDS[d.kind]
    local c = K.color
    local cc = RGB(c[1], c[2], c[3], 255)

    UI.Panel(x, y, w, h, 10, COL.card, COL.border, 1)
    UI.Panel(x, y, 4, h, 2, cc, nil, 0)   -- 左侧类型色条

    -- 图标（圆角方块 + 类型首字）
    UI.Panel(x + 14, y + 13, 22, 22, 6,
        RGB(math.floor(c[1] / 4), math.floor(c[2] / 4), math.floor(c[3] / 4), 255),
        RGB(c[1], c[2], c[3], 130), 1)
    UI.Text(x + 25, y + 24, 12, K.icon, cc, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)

    UI.Text(x + 46, y + 16, 11, K.name, RGB(150, 144, 170, 255))
    UI.Text(x + 46, y + 30, 11, d.id or "", COL.faint)

    -- 右上角：权重 / 最低关 / 牌桌期望
    local right = string.format("权重 %d · 第 %d 关起", d.weight or 0, d.minLevel or 1)
    if d.roll then
        right = string.format("牌桌 · 期望 %+.1f 银币", RollExpect(d.roll))
    end
    UI.Text(x + w - 14, y + 18, 11, right, COL.faint, NVG_ALIGN_RIGHT)

    -- 标题 + 正文
    UI.Text(x + 14, y + 46, 15, d.title or "", COL.text)
    UI.TextBox(x + 14, y + 66, w - 28, 11,
        d.text or "", RGB(186, 180, 204, 255))

    -- 选项 / 牌桌档位。代价与收益分两段、分两色，一眼看出“拿什么换什么”
    -- stepRisk 就算写在 gain 里也是坏处，所以单独判一次、用代价色
    local ty = y + 92
    local function WithoutKey(t, key)
        if not (t and t[key]) then return t end
        local c = {}
        for k, v in pairs(t) do if k ~= key then c[k] = v end end
        return c
    end
    local function DrawEffects(yy, cost, gain)
        local cs = FmtEffect(cost, "-")
        local gs = FmtEffect(WithoutKey(gain, "stepRisk"), "+")
        local risk = (gain and gain.stepRisk) or 0
        local gx = x + 132
        if cs ~= "" then
            UI.Text(x + 132, yy, 11, cs, COL.cost)
            gx = x + 316
        end
        if gs ~= "" then
            UI.Text(gx, yy, 11, gs, COL.gain)
            if gx < x + 316 then gx = gx + 150 end
        end
        if risk > 0 then
            UI.Text(gx, yy, 11, string.format("风险 +%d 档", risk), COL.cost)
        end
    end
    if d.roll then
        for i, t in ipairs(d.roll) do
            local yy = ty + (i - 1) * 15
            UI.Text(x + 14, yy, 11, string.format("%d%%", math.floor(t.p * 100 + 0.5)), COL.accent)
            UI.Text(x + 52, yy, 11, t.label or "", RGB(206, 200, 226, 255))
            DrawEffects(yy, t.cost, t.gain)
        end
    else
        for i, opt in ipairs(d.options or {}) do
            local yy = ty + (i - 1) * 15
            UI.Text(x + 14, yy, 11, "· " .. (opt.label or ""), RGB(255, 209, 102, 255))
            DrawEffects(yy, opt.cost, opt.gain)
        end
    end

    -- 底部：CAP 校验（逐选项跑真实断言函数，不另外抄一套规则）
    local bad = nil
    if d.roll then
        for _, t in ipairs(d.roll) do
            local ok, reason = Opportunity.WithinCap("chance", t.gain, t.cost)
            if not ok then bad = reason or "超限" end
        end
    else
        for _, opt in ipairs(d.options or {}) do
            local ok, reason = Opportunity.WithinCap(d.kind, opt.gain, opt.cost)
            if not ok then bad = reason or "超限" end
        end
    end
    UI.Text(x + 14, y + h - 20, 11,
        bad and ("CAP 超限：" .. bad) or "CAP 通过",
        bad and COL.cost or RGB(110, 160, 130, 255))
end

-- ---------------------------------------------------------------- 一帧
function HandleRender()
    nvgBeginFrame(S.ctx, graphics:GetWidth(), graphics:GetHeight(), S.dpr)
    S.regions = {}
    UI.BeginDesign()

    nvgBeginPath(S.ctx)
    nvgRect(S.ctx, 0, 0, Config.DESIGN_W, Config.DESIGN_H)
    nvgFillColor(S.ctx, nvgRGBA(22, 17, 30, 255))
    nvgFill(S.ctx)

    local total = #Opportunity.DEFS
    local totalOpts = 0
    for _, d in ipairs(Opportunity.DEFS) do
        totalOpts = totalOpts + #(d.options or {})
        if d.roll then totalOpts = totalOpts + #d.roll end
    end

    UI.Text(48, 26, 24, "机遇池预览", COL.text)
    UI.Text(210, 32, 13,
        string.format("%d 条 · %d 个可选/档位（dev 预览，不进正式流程）", total, totalOpts),
        RGB(168, 160, 190, 255))

    -- 类型过滤
    local filters = { { id = "all", label = "全部" } }
    for _, k in ipairs(Opportunity.KIND_ORDER) do
        filters[#filters + 1] = { id = k, label = Opportunity.KINDS[k].name }
    end
    local bx = 48
    for _, f in ipairs(filters) do
        local label = string.format("%s %d", f.label, KindCount(f.id))
        local w = 26 + #label * 12
        Btn("kind_" .. f.id, bx, 82, w, 26, label, function()
            View.kind = f.id
            View.page = 0
        end, View.kind == f.id)
        bx = bx + w + 10
    end

    -- 卡片：2 列 × 3 行。卡高按本页最多要几行内容算（命运牌桌有 5 档，固定高度会压到 CAP 那行）
    local list = Filtered()
    local pages = math.max(1, math.ceil(#list / PER_PAGE))
    if View.page > pages - 1 then View.page = pages - 1 end
    if View.page < 0 then View.page = 0 end

    local shown = math.min(PER_PAGE, #list - View.page * PER_PAGE)
    local maxRows = 1
    for i = 1, shown do
        local d = list[View.page * PER_PAGE + i]
        local n = d and ((d.roll and #d.roll) or #(d.options or {})) or 1
        if n > maxRows then maxRows = n end
    end

    local cardW, gapX, gapY = 560, 16, 14
    local cardH = math.max(148, 92 + maxRows * 15 + 24)
    local x0, y0 = 48, 128
    for i = 1, shown do
        local d = list[View.page * PER_PAGE + i]
        local col = (i - 1) % 2
        local row = math.floor((i - 1) / 2)
        DrawEntry(x0 + col * (cardW + gapX), y0 + row * (cardH + gapY), cardW, cardH, d)
    end

    -- 翻页
    local ny = y0 + math.ceil(shown / 2) * (cardH + gapY) + 6
    Btn("prev", 48, ny, 96, 28, "上一页", function()
        if View.page > 0 then View.page = View.page - 1 end
    end, false)
    Btn("next", 154, ny, 96, 28, "下一页", function()
        if View.page < pages - 1 then View.page = View.page + 1 end
    end, false)
    UI.Text(266, ny + 8, 12,
        string.format("第 %d / %d 页 · 本页 %d 条（共 %d 条）",
            View.page + 1, pages, math.min(PER_PAGE, #list - View.page * PER_PAGE), #list),
        COL.dim)
    UI.Text(Config.DESIGN_W - 48, ny + 8, 11,
        "点类型过滤 · 点上一页/下一页翻", COL.faint, NVG_ALIGN_RIGHT)
    UI.Text(48, ny + 40, 11,
        "CAP 上限来自 Opportunity.CAP（village / encounter / wish / chance 各一套）；每张卡底部的「CAP 通过」是逐选项跑同一个 WithinCap 判定的结果，不是手写的标签。",
        COL.faint)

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
    if S.font == -1 then print("[Opp] WARNING: font load failed") end
    S.regions = {}
    S.data = { version = 1, gold = 0, exp = 0, levels = { swordsman = 1 }, classExp = {}, unlocked = 20 }

    View.kind = EnvStr("OPP_KIND") or "all"
    View.page = EnvNum("OPP_PAGE", 0)

    -- 自检：把每条一行打出来，没有截图时也能核对
    for _, d in ipairs(Opportunity.DEFS) do
        print(string.format("[Opp] %-9s %-10s w=%-3d lv=%d %s",
            d.kind, d.id, d.weight or 0, d.minLevel or 1, d.title or ""))
    end
    print(string.format("[Opp] 共 %d 条", #Opportunity.DEFS))

    SubscribeToEvent(S.ctx, "NanoVGRender", "HandleRender")
    SubscribeToEvent("Update", "HandleUpdate")
    print("[Opp] started")
end
