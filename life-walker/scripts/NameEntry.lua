-- NameEntry.lua — 进入游戏前的昵称登记（类似常见手游的「起个名字」）
--
-- 交互：
--   · 手机端：点输入框尝试唤起系统软键盘（支持中文输入法），同时提供内置字母/数字键盘兜底
--     （TapTap 小程序壳里系统软键盘不一定可用，内置键盘保证任何设备都能改名）
--   · 桌面端直接用键盘打字，退格删除，回车确认
--   · 也可以直接点「随机」拿一个中文名字
local UI = require "UI"
local S = require "State"
local Config = require "Config"

local NameEntry = {}

local MAX_CHARS = 8
local RANDOM_POOL = {
    "夜行者", "晨跑者", "早睡君", "清水", "肺叶旅人", "心跳节拍",
    "内境旅人", "小行者", "光之种", "呼吸练习生", "慢跑の猫", "青苔",
    "晨露", "远山", "微风", "拾光", "松间月", "听雨眠",
    "归途", "行路难", "半盏茶", "云深处", "竹影", "向阳而生",
    "追光者", "踏雪寻梅", "山海", "长夜将明", "白昼", "星河",
}

local st = {
    open = false,
    text = "",
    onDone = nil,
    caretT = 0,
    openT = 0,
    wantKb = false,
}

local PANEL = { x = 300, y = 115, w = 680, h = 490 }

-- 内置键盘布局（4 行）：大写字母 + 数字；row4 尾部的「清空」占两格宽
local KB_ROWS = {
    "1234567890-",
    "QWERTYUIOP",
    "ASDFGHJKL",
    "ZXCVBNM",
}

function NameEntry.IsOpen()
    return st.open
end

local function SetKeyboard(on)
    pcall(function()
        if input and input.SetScreenKeyboardVisible then
            input:SetScreenKeyboardVisible(on and true or false)
        end
    end)
end

local function RandomName()
    return RANDOM_POOL[math.random(#RANDOM_POOL)]
end

--- 打开登记界面；onDone(name) 在确认后调用
function NameEntry.Open(onDone)
    st.open = true
    st.text = (S.data and type(S.data.playerName) == "string") and S.data.playerName or ""
    if st.text == "" then st.text = RandomName() end
    st.onDone = onDone
    st.caretT = 0
    st.openT = 0
    st.wantKb = false
    SetKeyboard(true)
end

function NameEntry.Close(confirm)
    if not st.open then return end
    local name = st.text
    if confirm and name == "" then name = RandomName() end
    st.open = false
    SetKeyboard(false)
    local cb = st.onDone
    st.onDone = nil
    if confirm and cb then cb(name) end
end

--- 引擎 TextInput 事件（全局函数名回调）
function NameEntryOnText(eventType, eventData)
    if not st.open then return end
    local ok, text = pcall(function() return eventData["Text"]:GetString() end)
    if not ok or type(text) ~= "string" then return end
    for ch in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        if ch:byte() >= 32 then
            local n = utf8.len(st.text) or 0
            if n < MAX_CHARS then st.text = st.text .. ch end
        end
    end
end

--- 内置键盘追加一个字符
function NameEntry.Append(ch)
    if type(ch) ~= "string" or ch == "" then return end
    local n = utf8.len(st.text) or 0
    if n < MAX_CHARS then st.text = st.text .. ch end
end

function NameEntry.Backspace()
    if st.text == "" then return end
    local n = utf8.len(st.text) or 0
    if n <= 1 then st.text = ""; return end
    local cut = utf8.offset(st.text, n)
    if cut then st.text = st.text:sub(1, cut - 1) end
end

function NameEntry.Clear()
    st.text = ""
end

function NameEntry.Confirm()
    NameEntry.Close(true)
end

function NameEntry.Text()
    return st.text
end

function NameEntry.Update(dt)
    if not st.open then return end
    st.caretT = (st.caretT + (dt or 0)) % 1
    st.openT = st.openT + (dt or 0)
end

-- 输入框矩形（点击它尝试唤起系统软键盘）
local function InputRect()
    return PANEL.x + 40, PANEL.y + 116, PANEL.w - 80, 56
end

local function ButtonRect(id)
    if id == "ok" then
        return { x = PANEL.x + PANEL.w - 300, y = PANEL.y + 382, w = 130, h = 46 }
    elseif id == "random" then
        return { x = PANEL.x + PANEL.w - 160, y = PANEL.y + 382, w = 120, h = 46 }
    elseif id == "del" then
        return { x = PANEL.x + 40, y = PANEL.y + 382, w = 110, h = 46 }
    elseif id == "clear" then
        return { x = PANEL.x + 40, y = PANEL.y + 382, w = 0, h = 0 }
    end
    return { x = 0, y = 0, w = 0, h = 0 }
end

-- 内置键盘按键矩形
local function KeyRects()
    local out = {}
    local kw, kh, gap = 54, 38, 5
    local x0 = PANEL.x + (PANEL.w - (11 * kw + 10 * gap)) / 2
    local y0 = PANEL.y + 190
    for r, row in ipairs(KB_ROWS) do
        local y = y0 + (r - 1) * (kh + gap)
        local cx = x0
        for i = 1, #row do
            local ch = row:sub(i, i)
            out[#out + 1] = { x = cx, y = y, w = kw, h = kh, ch = ch }
            cx = cx + kw + gap
        end
        if r == 3 then
            -- 第 3 行尾部：退格（两格宽）
            out[#out + 1] = { x = cx, y = y, w = kw * 2 + gap, h = kh, action = "del", label = "退格" }
        elseif r == 4 then
            -- 第 4 行尾部：清空（两格宽）
            out[#out + 1] = { x = cx, y = y, w = kw * 2 + gap, h = kh, action = "clear", label = "清空" }
        end
    end
    return out
end

local function Inside(r, x, y)
    return x >= r.x and x <= r.x + r.w and y >= r.y and y <= r.y + r.h
end

function NameEntry.Pointer(phase, dx, dy)
    if not st.open then return false end
    if phase ~= "down" then return true end
    local ix, iy, iw, ih = InputRect()
    if dx >= ix and dx <= ix + iw and dy >= iy and dy <= iy + ih then
        -- 尝试唤起系统键盘（可输中文）；内置键盘在下方始终可用
        SetKeyboard(true)
        return true
    end
    for _, k in ipairs(KeyRects()) do
        if Inside(k, dx, dy) then
            if k.ch then
                NameEntry.Append(k.ch)
            elseif k.action == "del" then
                NameEntry.Backspace()
            elseif k.action == "clear" then
                NameEntry.Clear()
            end
            return true
        end
    end
    for _, id in ipairs({ "ok", "random", "del" }) do
        local r = ButtonRect(id)
        if Inside(r, dx, dy) then
            if id == "ok" then
                NameEntry.Confirm()
            elseif id == "random" then
                st.text = RandomName()
            elseif id == "del" then
                NameEntry.Backspace()
            end
            return true
        end
    end
    return true
end

function NameEntry.Draw()
    if not st.open then return end
    UI.FillScreen({ 6, 8, 12, 214 })

    UI.Panel(PANEL.x, PANEL.y, PANEL.w, PANEL.h, 18, { 22, 22, 33, 252 }, S.col.line, 1)
    UI.Text(PANEL.x + 40, PANEL.y + 24, 28, "给自己起个名字", S.col.gold)
    UI.Text(PANEL.x + 40, PANEL.y + 64, 13,
        "这是你在内境里的名字，导师和以后遇到的人都会这样称呼你。", S.col.dim)
    UI.Text(PANEL.x + 40, PANEL.y + 84, 12,
        "1～8 个字，可以是中文、英文或数字，之后想改可以在角色面板点「改昵称」。", S.col.dim)

    -- 输入框
    local bx, by, bw, bh = InputRect()
    UI.Panel(bx, by, bw, bh, 12, { 14, 16, 24, 255 }, S.col.cyan, 2)
    local name = st.text ~= "" and st.text or "（点下方键盘输入，或点「随机」）"
    local color = st.text ~= "" and S.col.text or { 130, 130, 145 }
    UI.Text(bx + 22, by + bh / 2, 26, name, color, NVG_ALIGN_LEFT + NVG_ALIGN_MIDDLE)
    -- 光标
    if st.text ~= "" then
        local wok, textW = pcall(function()
            nvgFontFaceId(S.ctx, S.font)
            nvgFontSize(S.ctx, 26)
            return nvgTextBounds(S.ctx, 0, 0, st.text, nil)
        end)
        local cx = bx + 22 + ((wok and textW) or 100) + 4
        if st.caretT < 0.55 then
            UI.Line(cx, by + 14, cx, by + bh - 14, S.col.cyan, 2)
        end
    end
    UI.Text(bx + bw - 16, by + 10, 12,
        string.format("%d/%d", utf8.len(st.text) or 0, MAX_CHARS), S.col.dim,
        NVG_ALIGN_RIGHT + NVG_ALIGN_TOP)

    -- 内置键盘（不依赖系统输入法，手机小程序壳里也能打字）
    for _, k in ipairs(KeyRects()) do
        local label = k.ch or k.label or ""
        UI.Button("name_key_" .. tostring(k.ch or k.action) .. "_" .. math.floor(k.x) .. "_" .. math.floor(k.y),
            k.x, k.y, k.w, k.h, label, function() end,
            { fontSize = (k.action and 13 or 16),
              fill = { 40, 38, 56, 255 }, stroke = S.col.line })
    end

    -- 底部按钮
    local ok = ButtonRect("ok")
    UI.Button("name_ok", ok.x, ok.y, ok.w, ok.h, "就叫这个", function() end,
        { fontSize = 16, accent = S.col.green, fill = { 40, 74, 52, 255 },
            stroke = { 90, 150, 105, 255 } })
    local rnd = ButtonRect("random")
    UI.Button("name_random", rnd.x, rnd.y, rnd.w, rnd.h, "随机", function() end,
        { fontSize = 15, fill = { 42, 40, 58, 255 }, stroke = S.col.line })
    local del = ButtonRect("del")
    UI.Button("name_del", del.x, del.y, del.w, del.h, "← 删字", function() end,
        { fontSize = 14, fill = { 42, 40, 58, 255 }, stroke = S.col.line })

    UI.Text(PANEL.x + 40, PANEL.y + 442, 12,
        "点输入框可弹系统键盘；下方字母键盘 / 随机 始终可用。", S.col.dim)
end

return NameEntry
