-- FriendUI.lua — 好友农场界面：好友列表 / 访问好友农场（浇水 · 偷菜）/ 消息
-- 数值与规则见 Friend.lua，设计依据 docs 农场系统设计（友好度 / 偷菜 / 浇水）

local Config = require "Config"
local UI = require "UI"
local S = require "State"
local Farm = require "Farm"
local Friend = require "Friend"
local Save = require "Save"
local FarmClient = require "network.FarmClient"

local FriendUI = {}

--- 联机状态：offline / connecting / online
local function NetState()
    if FarmClient.online then return "online" end
    if IsNetworkMode and IsNetworkMode() then return "connecting" end
    return "offline"
end



local PANEL = { x = 60, y = 66, w = 1160, h = 588 }

local function FmtTime(sec)
    sec = math.max(0, math.floor(sec or 0))
    if sec <= 0 then return "好了" end
    local h = math.floor(sec / 3600)
    local m = math.floor((sec % 3600) / 60)
    if h > 0 then return string.format("%d 小时 %d 分", h, m) end
    if m > 0 then return string.format("%d 分", m) end
    return string.format("%d 秒", sec)
end

local function StageColor(info)
    if info.status == "mature" then return { 140, 235, 150 } end
    if info.stolen then return { 200, 150, 110 } end
    if info.stage == 3 then return { 200, 220, 140 } end
    if info.stage == 2 then return { 150, 205, 160 } end
    return { 130, 165, 140 }
end

local function Backdrop()
    nvgBeginPath(S.ctx)
    nvgRect(S.ctx, 0, 0, Config.DESIGN_W, Config.DESIGN_H)
    nvgFillColor(S.ctx, nvgRGBA(8, 11, 9, 235))
    nvgFill(S.ctx)
    UI.Panel(PANEL.x, PANEL.y, PANEL.w, PANEL.h, 16, { 18, 22, 19, 250 }, { 70, 110, 82, 255 }, 1)
end

local function Header(title, sub)
    UI.Text(PANEL.x + 24, PANEL.y + 16, 24, title, { 185, 230, 175 })
    if sub then
        UI.Text(PANEL.x + 24, PANEL.y + 48, 12, sub, S.col.dim)
    end
    UI.Button("friend_back", PANEL.x + PANEL.w - 110, PANEL.y + 14, 90, 32, "返回", function()
        if S.friendView and (S.friendView.id or S.friendView.view == "search" or S.friendView.view == "requests" or S.friendView.view == "add") then
            S.friendView = nil            -- 从好友农场回到列表
        else
            S.friendOpen = false          -- 好友界面独立：返回主菜单
        end
    end, { fontSize = 14 })
end

-- ---------------------------------------------------------------- 好友列表
local function DrawList(data)
    local fr = Friend.Ensure(data)
    local list = Friend.List(data)
    Header("好友农场", string.format("%s：%s　·　好友 %d / %d　·　今日 浇水 %d/%d　偷菜 %d/%d　赠送 %d/%d",
        FarmClient.online and "我的玩家ID" or (NetState() == "connecting" and "我的玩家ID" or "离线模拟码"),
        FarmClient.online and tostring(FarmClient.uid or "?") or fr.myCode,
        #list, Friend.MAX_FRIENDS,
        fr.day.water or 0, Friend.DAILY_WATER,
        fr.day.steal or 0, Friend.DAILY_STEAL,
        fr.day.gift or 0, Friend.DAILY_GIFT))

    UI.Button("friend_add", PANEL.x + PANEL.w - 220, PANEL.y + 14, 100, 32, "添加好友", function()
        S.friendView = { view = "add" }
        S.friendUid = ""
    end, { fontSize = 13, fill = { 40, 96, 60, 255 }, stroke = { 120, 200, 140 } })

    -- 在线 / 离线状态
    local netState = NetState()
    local online = netState == "online"
    local cloudOK = (function()
        local ok, CloudFarm = pcall(require, "CloudFarm")
        return ok and CloudFarm and CloudFarm.Available()
    end)()
    local stateText = netState == "online" and ("● 已连服务器　" .. tostring(FarmClient.uid or ""))
        or (netState == "connecting" and "◐ 正在连接服务器…"
            or (cloudOK and "● 云端可用（好友农场走榜单同步）" or "○ 离线（本地模拟）"))
    if netState == "connecting" then
        stateText = string.format("◐ 正在连接服务器…（第 %d 次同步）", (S.farmNetTries or 0))
        -- 服务端自检：读服务端写进本人云变量的状态（能直接看出服务端到底跑没跑）
        S.diagClock = (S.diagClock or 0) + 1
        if S.diagClock % 60 == 1 then FarmClient.ReadServerDiag() end
        local sd = FarmClient.serverDiag
        if sd and sd.boot then
            UI.Text(PANEL.x + 24, PANEL.y + 74, 11,
                string.format("服务端自检：已启动（%s）· 收到同步 %s 次",
                    os.date("%H:%M:%S", sd.boot or 0), tostring(sd.syncCount or 0)),
                { 140, 220, 170 })
        elseif FarmClient.serverDiagErr then
            UI.Text(PANEL.x + 24, PANEL.y + 58, 11,
                "服务端自检：读不到（" .. tostring(FarmClient.serverDiagErr) .. "）", { 200, 170, 130 })
        else
            UI.Text(PANEL.x + 24, PANEL.y + 58, 11, "服务端自检：读取中…", S.col.dim)
        end
        if (S.farmNetTries or 0) >= 10 then
            UI.Text(PANEL.x + 24, PANEL.y + 58, 11,
                "服务端没有回包：可能服务端脚本没启动或事件没注册，请把这一屏反馈给开发",
                { 230, 160, 120 })
        end
    end
    UI.Text(PANEL.x + 24, PANEL.y + 74, 11, stateText,
        (netState == "online" or (netState ~= "connecting" and cloudOK)) and { 120, 220, 150 }
        or (netState == "connecting" and { 230, 200, 120 } or S.col.dim))

    local unread = Friend.Unread(data)
    UI.Button("friend_cloud", PANEL.x + PANEL.w - 440, PANEL.y + 14, 100, 32, "云端玩家", function()
        S.friendView = { view = "cloud" }
        S.friendBoard = nil
    end, { fontSize = 13, fill = { 40, 62, 96, 255 }, stroke = { 120, 170, 230 } })

    UI.Button("friend_msg", PANEL.x + PANEL.w - 320, PANEL.y + 14, 92, 32,
        unread > 0 and string.format("消息 %d", unread) or "消息", function()
            S.friendView = { view = "notify" }
            Friend.MarkRead(data)
        end, { fontSize = 13 })

    UI.Button("friend_search_btn", PANEL.x + 24, PANEL.y + 92, 130, 30, "搜索玩家", function()
        if not cloudOK then
            UI.SetToast("云变量未就绪：请登录 TapTap 并联网后重试", 2.4)
            return
        end
        S.friendView = { view = "search" }
        S.friendSearch = ""
        S.friendSearchRes = nil
    end, { fontSize = 13, fill = { 40, 62, 96, 255 }, stroke = { 120, 170, 230 } })

    if #list == 0 then
        UI.Text(PANEL.x + PANEL.w / 2, PANEL.y + 240, 16,
            "还没有好友　·　点右上角「添加好友」先加几个", S.col.dim,
            NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        return
    end

    local w, h, gap = 540, 108, 16
    for i, f in ipairs(list) do
        local col = (i - 1) % 2
        local row = math.floor((i - 1) / 2)
        local x = PANEL.x + 24 + col * (w + gap)
        local y = PANEL.y + 84 + row * (h + 12)
        if y + h > PANEL.y + PANEL.h - 12 then break end

        local lv = Friend.LevelOf(f)
        local nextNeed = Friend.NextNeed(f)
        local levelName = Friend.LevelName(f)

        UI.Panel(x, y, w, h, 12, { 26, 32, 27, 240 }, { 74, 110, 86, 255 }, 1)
        UI.Text(x + 16, y + 12, 17, f.name, { 220, 235, 215 })
        UI.Text(x + 16, y + 36, 12, string.format("Lv.%d %s　·　友好度 %d%s",
            lv, levelName, f.friendship or 0,
            nextNeed and string.format(" / %d", nextNeed) or "（满级）"), S.col.dim)

        -- 进度条
        local from = Friend.LEVELS[lv + 1] and Friend.LEVELS[lv + 1].need or 0
        local prog = nextNeed and math.min(1, ((f.friendship or 0) - from) / math.max(1, nextNeed - from)) or 1
        nvgBeginPath(S.ctx)
        nvgRect(S.ctx, x + 16, y + 56, w - 32, 6)
        nvgFillColor(S.ctx, nvgRGBA(52, 60, 52, 255))
        nvgFill(S.ctx)
        nvgBeginPath(S.ctx)
        nvgRect(S.ctx, x + 16, y + 56, (w - 32) * prog, 6)
        nvgFillColor(S.ctx, nvgRGBA(120, 200, 140, 255))
        nvgFill(S.ctx)

        local growing, mature = 0, 0
        local land = f.farm and f.farm.landCount or 4
        for i2 = 1, land do
            local info = Friend.PlotInfo(f, i2)
            if info.status == "mature" then mature = mature + 1
            elseif info.status == "growing" then growing = growing + 1 end
        end
        UI.Text(x + 16, y + 72, 11, string.format("土地 %d 块　·　生长 %d　·　待收 %d%s",
            land, growing, mature,
            (f.dayGain or 0) >= Friend.DAY_GAIN_CAP and "　·　今日友好度已满" or ""), S.col.dim)

        UI.Button("friend_visit_" .. f.id, x + w - 206, y + 66, 96, 30, "访问农场",
            function() S.friendView = { view = "farm", id = f.id } end,
            { fontSize = 13, fill = { 40, 96, 60, 255 }, stroke = { 120, 200, 140 } })
        UI.Button("friend_gift_" .. f.id, x + w - 102, y + 66, 86, 30, "赠送种子",
            function()
                local ok, msg = Friend.Gift(data, f.id)
                UI.SetToast(msg, 2.4)
            end, { fontSize = 12, enabled = (Friend.Ensure(data).day.gift or 0) < Friend.DAILY_GIFT })
    end
end

-- ---------------------------------------------------------------- 好友农场
local function DrawFarm(data)
    local f = Friend.Get(data, S.friendView.id)
    if not f then
        S.friendView = nil
        return
    end
    if f.real and not f.farm then
        if not S.friendLoading or S.friendLoading ~= f.uid then
            S.friendLoading = f.uid
            Friend.RefreshReal(data, f, function(ok, err)
                S.friendLoading = nil
                if not ok then UI.SetToast("拉取农场失败：" .. tostring(err), 3.0) end
            end)
        end
        Header(f.name .. " 的农场", f.loadErr and ("读取失败：" .. tostring(f.loadErr)) or "正在从云端读取…")
        if f.loadErr then
            UI.Button("friend_retry", PANEL.x + PANEL.w / 2 - 60, PANEL.y + PANEL.h / 2, 120, 40, "重试",
                function()
                    f.loadErr = nil
                    Friend.RefreshReal(data, f, function(ok, err)
                        if not ok then UI.SetToast("拉取农场失败：" .. tostring(err), 3.0) end
                    end)
                end, { fontSize = 15 })
        else
            UI.Text(PANEL.x + PANEL.w / 2, PANEL.y + PANEL.h / 2, 16, "正在从云端读取好友农场…",
                S.col.dim, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        end
        return
    end
    local info0 = Friend.Plots(f)
    local land = f.farm.landCount or 4
    Header(string.format("%s 的农场", f.name),
        string.format("友好度 %d（Lv.%d %s）　·　我的今日浇水 %d/%d　偷菜 %d/%d",
            f.friendship or 0, Friend.LevelOf(f), Friend.LevelName(f),
            Friend.Ensure(data).day.water or 0, Friend.DAILY_WATER,
            Friend.Ensure(data).day.steal or 0, Friend.DAILY_STEAL))

    if f.real then
        UI.Button("friend_refresh_farm", PANEL.x + PANEL.w - 360, PANEL.y + 14, 100, 32, "刷新",
            function()
                Friend.RefreshReal(data, f, function(ok, err)
                    if not ok then UI.SetToast("拉取失败：" .. tostring(err), 3.0) end
                end)
            end, { fontSize = 13 })
        if f.loadedAt then
            UI.Text(PANEL.x + 24, PANEL.y + 60, 11,
                string.format("云端数据 · 更新于 %s", os.date("%m-%d %H:%M", f.loadedAt)), S.col.dim)
        end
    end

    -- 一键三连
    local canAll = Friend.LevelOf(f) >= 2
    UI.Button("friend_waterall", PANEL.x + PANEL.w - 230, PANEL.y + 14, 110, 32,
        canAll and "一键三连" or "三连(Lv.2)", function()
            local ok, msg = Friend.WaterAll(data, f.id)
            UI.SetToast(msg, 2.4)
        end, { fontSize = 13, enabled = canAll })

    local cols = 3
    local cw, ch, gap = 300, 146, 16
    for i = 1, 9 do
        local info = info0[i] or { status = "locked" }
        local col = (i - 1) % cols
        local row = math.floor((i - 1) / cols)
        local x = PANEL.x + 24 + col * (cw + gap)
        local y = PANEL.y + 84 + row * (ch + 10)

        if info.status == "locked" then
            UI.Panel(x, y, cw, ch, 10, { 18, 20, 18, 200 }, { 50, 56, 50, 255 }, 1)
            UI.Text(x + cw / 2, y + ch / 2, 13, "未开垦", { 130, 135, 125 },
                NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        elseif info.status == "empty" then
            UI.Panel(x, y, cw, ch, 10, { 22, 26, 22, 230 }, { 62, 74, 62, 255 }, 1)
            UI.Text(x + cw / 2, y + ch / 2, 13, "空地", { 130, 140, 130 },
                NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        else
            local col2 = StageColor(info)
            UI.Panel(x, y, cw, ch, 10, { 26, 32, 27, 240 }, col2, 1)
            UI.Text(x + 14, y + 10, 16, info.crop.name, col2)
            UI.Text(x + 14, y + 34, 12, info.stageName, S.col.dim)
            if info.status == "mature" then
                if info.stolen then
                    UI.Text(x + 14, y + 56, 12, "已被偷过一次（收获 -1）", { 220, 170, 120 })
                else
                    UI.Text(x + 14, y + 56, 12,
                        info.canSteal and "已过保护期，可以偷" or
                        string.format("保护期还剩 %s", FmtTime(info.protectLeft)), S.col.dim)
                end
            else
                UI.Text(x + 14, y + 56, 12, string.format("阶段剩余 %s", FmtTime(info.stageRemain)), S.col.dim)
            end

            if info.status == "growing" then
                UI.Button("friend_water_" .. i, x + 14, y + ch - 44, cw - 28, 32,
                    info.waterReady and "浇水（-15 分钟 · 友好度 +1）" or
                    string.format("%d 分钟后可浇", math.ceil(info.waterCd / 60)),
                    function()
                        local ok, msg = Friend.Water(data, f.id, i)
                        UI.SetToast(msg, 2.4)
                    end, { fontSize = 12, enabled = info.waterReady,
                        fill = { 36, 92, 128, 255 }, stroke = { 120, 190, 230 } })
            else
                local label = info.stolen and "已被偷过"
                    or (info.canSteal and "偷菜（拿走 1 个果实）" or "还在保护期")
                if info.localWatered then
                UI.Text(x + 14, y + 52, 11, "已浇水 · 对方上线后生效", { 150, 220, 170 })
            end
            UI.Button("friend_steal_" .. i, x + 14, y + ch - 44, cw - 28, 32, label,
                    function()
                        local ok, msg = Friend.Steal(data, f.id, i)
                        UI.SetToast(msg, 2.4)
                    end, { fontSize = 12, enabled = info.canSteal,
                        fill = { 120, 86, 40, 255 }, stroke = { 230, 190, 120 } })
            end
        end
    end
end



-- ---------------------------------------------------------------- 加好友（输入对方 ID）
--- 我的 TapTap user_id（云端榜单用的就是这个数字）
local function GetMyUid()
    local uid = nil
    if GetUserId then
        local ok, v = pcall(GetUserId)
        if ok then uid = v end
    end
    if uid == nil and clientCloud then uid = clientCloud.userId end
    if uid == nil then return nil end
    if type(uid) == "number" then
        return string.format("%.0f", uid)
    end
    return tostring(uid)
end

local function MyCode()
    if FarmClient.online and FarmClient.code then return FarmClient.code end
    return Friend.MyCode(S.data)
end
local function DrawAddFriend(data)
    Header("添加好友", "把下面这串「我的 ID」发给朋友；对方在输入框里填你的 ID 就能加你")

    -- 我的 ID（念给对方 / 抄给对方）
    local myUid = GetMyUid()
    UI.Panel(PANEL.x + 24, PANEL.y + 92, 420, 62, 10, { 24, 32, 26, 240 }, S.col.cyan, 1)
    UI.Text(PANEL.x + 40, PANEL.y + 102, 12, "我的 ID", S.col.dim)
    UI.Text(PANEL.x + 40, PANEL.y + 120, 24, myUid or "未获取到", { 150, 240, 180 })
    UI.Button("copy_my_uid", PANEL.x + 300, PANEL.y + 105, 128, 36, "复制我的 ID", function()
        if myUid then UI.CopyText(myUid) end
    end, { fontSize = 12, enabled = myUid ~= nil,
        fill = { 36, 92, 60, 255 }, stroke = { 120, 200, 140 } })

    -- 输入对方 ID
    local q = S.friendUid or ""
    UI.Panel(PANEL.x + 24, PANEL.y + 168, 420, 54, 10, { 22, 26, 32, 240 }, S.col.line, 1)
    UI.Text(PANEL.x + 40, PANEL.y + 182, 22, q ~= "" and q or "输入对方的 ID…",
        q ~= "" and S.col.text or S.col.dim)

    -- 数字键盘
    local x0, y0 = PANEL.x + 24, PANEL.y + 240
    local kw, kh, gap = 40, 40, 5
    for i = 1, 10 do
        local ch = tostring((i % 10))
        local col = (i - 1) % 5
        local row = math.floor((i - 1) / 5)
        UI.Button("au_" .. ch, x0 + col * (kw + gap), y0 + row * (kh + gap), kw, kh, ch,
            function()
                if #(S.friendUid or "") < 12 then
                    S.friendUid = (S.friendUid or "") .. ch
                end
            end, { fontSize = 15 })
    end
    local rx = x0 + 5 * (kw + gap) + 10
    UI.Button("au_back", rx, y0, 110, kh, "退格", function()
        local t = S.friendUid or ""
        S.friendUid = t:sub(1, math.max(0, #t - 1))
    end, { fontSize = 14 })
    UI.Button("au_clear", rx, y0 + (kh + gap), 110, kh, "清空", function()
        S.friendUid = ""
    end, { fontSize = 14 })
    UI.Button("au_go", rx, y0 + (kh + gap) * 2, 110, kh, "添加好友", function()
        local uid = (S.friendUid or ""):gsub("%s", "")
        if not tonumber(uid) then
            UI.SetToast("请输入对方的数字 ID", 1.8)
            return
        end
        local ok, msg = Friend.AddReal(data, uid)
        UI.SetToast(msg or (ok and "已添加好友" or "添加失败"), 2.4)
        if ok then
            S.friendUid = ""
            S.friendView = nil
        end
    end, { fontSize = 13, fill = { 40, 96, 60, 255 }, stroke = { 120, 200, 140 } })

    -- 右侧说明
    UI.Text(PANEL.x + 500, PANEL.y + 92, 14, "怎么找对方的 ID？", S.col.cyan)
    UI.TextBox(PANEL.x + 500, PANEL.y + 122, 420, 12,
        "1. 让对方在「好友农场 → 添加好友」里看「我的 ID」，把那串数字发给你\n"
        .. "2. 或者直接点「云端玩家」，从榜上找人一键添加\n\n"
        .. "注意：对方也要至少进过一次农场，他的农场才会出现在榜上。", S.col.dim)

    UI.Button("add_cloud", PANEL.x + 500, PANEL.y + 250, 180, 38, "打开云端玩家列表",
        function()
            S.friendView = { view = "cloud" }
            S.friendBoard = nil
        end, { fontSize = 13, fill = { 40, 62, 96, 255 }, stroke = { 120, 170, 230 } })
end



-- ---------------------------------------------------------------- 搜索好友（带软键盘）
local KEY_CHARS = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"

local function DrawKeyboard()
    local x0, y0 = PANEL.x + 24, PANEL.y + 210
    local kw, kh, gap = 74, 40, 6
    for i = 1, #KEY_CHARS do
        local ch = KEY_CHARS:sub(i, i)
        local col = (i - 1) % 10
        local row = math.floor((i - 1) / 10)
        UI.Button("fk_" .. ch, x0 + col * (kw + gap), y0 + row * (kh + gap), kw, kh, ch,
            function()
                if #(S.friendSearch or "") < 16 then
                    S.friendSearch = (S.friendSearch or "") .. ch
                end
            end, { fontSize = 16 })
    end
    local rx = x0 + 10 * (kw + gap) + 8
    UI.Button("fk_back", rx, y0, 92, kh, "退格", function()
        local t = S.friendSearch or ""
        S.friendSearch = t:sub(1, math.max(0, #t - 1))
    end, { fontSize = 14 })
    UI.Button("fk_clear", rx, y0 + (kh + gap), 92, kh, "清空", function()
        S.friendSearch = ""
    end, { fontSize = 14 })
    UI.Button("fk_go", rx, y0 + (kh + gap) * 2, 92, kh, "搜索", function()
        local q = (S.friendSearch or ""):gsub("%s", "")
        if q == "" then
            UI.SetToast("先输入玩家 ID 或名字", 1.6)
            return
        end
        local CloudFarm = require "CloudFarm"
        if not CloudFarm.Available() then
            UI.SetToast("云变量未就绪：请登录 TapTap 并联网后重试", 2.4)
            return
        end
        local ql = q:lower()
        S.friendSearchLoading = true
        CloudFarm.FetchBoard(100, function(list)
            S.friendSearchLoading = false
            local out = {}
            for _, item in ipairs(list or {}) do
                local doc = item.doc or {}
                local uid = tostring(item.userId or "")
                local name = tostring(doc.n or "")
                if uid == q or (name ~= "" and name:lower():find(ql, 1, true) == 1) then
                    out[#out + 1] = { uid = uid, name = name ~= "" and name or ("玩家 " .. uid) }
                end
            end
            S.friendSearchRes = out
        end)
    end, { fontSize = 14, fill = { 40, 96, 60, 255 }, stroke = { 120, 200, 140 } })
end

local function DrawSearch()
    Header("搜索好友", "输入玩家 ID（精确）或名字（前缀）——在线时才能搜到真实玩家")
    local q = S.friendSearch or ""
    UI.Panel(PANEL.x + 24, PANEL.y + 130, 620, 56, 10, { 22, 26, 32, 240 }, S.col.cyan, 1)
    UI.Text(PANEL.x + 40, PANEL.y + 146, 22, q ~= "" and q or "点下面键盘输入…",
        q ~= "" and S.col.text or S.col.dim)

    DrawKeyboard()

    -- 搜索结果（来自云端公告板）
    local res = S.friendSearchRes or {}
    UI.Text(PANEL.x + 680, PANEL.y + 130, 14, string.format("搜索结果（%d）", #res), S.col.cyan)
    for i, r in ipairs(res) do
        local y = PANEL.y + 162 + (i - 1) * 52
        if y > PANEL.y + PANEL.h - 60 then break end
        UI.Panel(PANEL.x + 680, y, 380, 44, 8, { 26, 30, 28, 240 }, S.col.line, 1)
        UI.Text(PANEL.x + 694, y + 6, 15, r.name or r.uid, S.col.text)
        UI.Text(PANEL.x + 694, y + 26, 10, "ID " .. tostring(r.uid), S.col.dim)
        UI.Button("fx_add_" .. tostring(r.uid), PANEL.x + 940, y + 8, 106, 28, "加好友",
            function()
                local ok, msg = Friend.AddReal(S.data, r.uid, r.name)
                UI.SetToast(msg or (ok and "已添加好友" or "添加失败"), 2.4)
            end, { fontSize = 12, fill = { 40, 96, 60, 255 }, stroke = { 120, 200, 140 } })
    end
end

-- ---------------------------------------------------------------- 好友请求
local function DrawRequests()
    Header("好友请求", "同意后就能互相访问农场、浇水、偷菜")
    local list = {}
    for uid, info in pairs(FarmClient.requestsIn or {}) do
        list[#list + 1] = { uid = uid, name = (type(info) == "table" and info.name) or uid }
    end
    table.sort(list, function(a, b) return a.uid < b.uid end)
    if #list == 0 then
        UI.Text(PANEL.x + PANEL.w / 2, PANEL.y + 240, 15, "暂时没有新的好友请求", S.col.dim,
            NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        return
    end
    for i, r in ipairs(list) do
        local y = PANEL.y + 100 + (i - 1) * 60
        if y > PANEL.y + PANEL.h - 60 then break end
        UI.Panel(PANEL.x + 24, y, 620, 52, 8, { 26, 30, 28, 240 }, S.col.line, 1)
        UI.Text(PANEL.x + 40, y + 8, 16, r.name, S.col.text)
        UI.Text(PANEL.x + 40, y + 30, 10, "ID " .. r.uid, S.col.dim)
        UI.Button("freq_ok_" .. r.uid, PANEL.x + 470, y + 10, 80, 32, "同意", function()
            FarmClient.AcceptFriend(r.uid)
            UI.SetToast("已同意", 1.6)
        end, { fontSize = 13, fill = { 40, 96, 60, 255 }, stroke = { 120, 200, 140 } })
        UI.Button("freq_no_" .. r.uid, PANEL.x + 558, y + 10, 80, 32, "拒绝", function()
            FarmClient.RemoveFriend(r.uid)
            UI.SetToast("已拒绝", 1.6)
        end, { fontSize = 13, fill = { 70, 40, 44, 255 }, stroke = S.col.red })
    end
end

-- ---------------------------------------------------------------- 消息
local function DrawNotify(data)
    local fr = Friend.Ensure(data)
    Header("农场消息", "好友帮你浇水、偷菜、来串门的记录")
    local list = fr.notify or {}
    if #list == 0 then
        UI.Text(PANEL.x + PANEL.w / 2, PANEL.y + 240, 15, "暂时没有新消息", S.col.dim,
            NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        return
    end
    local y = PANEL.y + 84
    for i = #list, math.max(1, #list - 11), -1 do
        local m = list[i]
        UI.Text(PANEL.x + 24, y, 13,
            os.date("%m-%d %H:%M", m.t or 0) .. "　" .. tostring(m.text), S.col.text)
        y = y + 34
    end
end

-- ---------------------------------------------------------------- 主绘制
function FriendUI.Draw()
    local data = S.data
    if not data then return end
    local v = S.friendView or {}
    -- 打开界面时做一次"好友回访"结算（真联机后换成服务端事件）
    if not S.friendTicked then
        S.friendTicked = true
        Friend.Bootstrap(data)
        Friend.Tick(data)
        Friend.RotateAll(data)
        -- 好友有动静就在进界面时提示一下，不然种子的到账完全看不见
        local un = Friend.Unread(data)
        if un > 0 then
            local fr = Friend.Ensure(data)
            local lastMsg = fr and fr.notify and fr.notify[#fr.notify]
            UI.SetToast(string.format("好友给你留了 %d 条消息 · %s", un,
                lastMsg and lastMsg.text or ""), 4.0)
        end
    end
    FriendUI.SyncCloud(data)
    Backdrop()
    if v.view == "add" then
        DrawAddFriend(S.data)
    elseif v.view == "search" then
        DrawSearch()
    elseif v.view == "requests" then
        DrawRequests()
    elseif v.view == "cloud" then
        DrawCloud(data)
    elseif v.view == "farm" and v.id then
        DrawFarm(data)
    elseif v.view == "notify" then
        DrawNotify(data)
    else
        DrawList(data)
    end
end

function FriendUI.Open()
    S.friendOpen = true
    S.friendView = nil
    S.friendTicked = nil
    S.friendCloudSynced = nil   -- 每次打开都重新同步一次云端信箱
    S.friendBoard = nil
end

function FriendUI.Close()
    S.friendOpen = false
    S.friendView = nil
end

-- ---------------------------------------------------------------- 云端玩家
-- 列出现在挂在公告板上的人（除自己），可以一键加为好友、直接看他的农场
function DrawCloud(data)
    Header("云端玩家", "这些都是把农场传上云端的玩家。加为好友后就能去他们农场浇水 / 偷菜")
    UI.Button("cloud_back", PANEL.x + 24, PANEL.y + 14, 90, 32, "返回", function()
        S.friendView = nil
    end, { fontSize = 13 })
    UI.Button("cloud_refresh", PANEL.x + 124, PANEL.y + 14, 110, 32, "刷新列表", function()
        S.friendBoard = nil
        S.friendCloudErr = nil
    end, { fontSize = 13 })

    local CloudFarm = require "CloudFarm"
    if not CloudFarm.Available() then
        UI.Text(PANEL.x + 24, PANEL.y + 90, 14, "当前不可用：云变量未就绪（请登录 TapTap 并联网后重试）",
            { 230, 170, 130 })
        return
    end
    if not S.friendBoard and not S.friendCloudLoading then
        S.friendCloudLoading = true
        CloudFarm.RankTotal(function(total) S.friendBoardTotal = total end)
        CloudFarm.FetchBoard(30, function(list, err)
            S.friendCloudLoading = false
            S.friendBoard = list or {}
            S.friendCloudErr = err
        end)
    end

    local myUid = nil
    if GetUserId then
        local okUid, v = pcall(GetUserId)
        if okUid then myUid = v end
    end
    local list = S.friendBoard
    if not list then
        UI.Text(PANEL.x + 24, PANEL.y + 90, 14, "正在拉取云端榜单…", S.col.dim)
        return
    end
    if #list == 0 then
        UI.Text(PANEL.x + 24, PANEL.y + 90, 14,
            "榜上还没有别人。" .. tostring(S.friendCloudErr or ""), S.col.dim)
        return
    end

    UI.Text(PANEL.x + 250, PANEL.y + 25, 12,
        string.format("榜单总人数 %s　·　本页 %d 人",
            tostring(S.friendBoardTotal or "?"), #list), S.col.dim)

    local y = PANEL.y + 64
    for i, item in ipairs(list) do
        local uid = tostring(item.userId)
        local doc = item.doc
        local isMe = (myUid ~= nil and uid == tostring(myUid))
        local rx, rw = PANEL.x + PANEL.w - 460, 436
        UI.Panel(rx, y, rw, 52, 8, isMe and { 30, 40, 30, 230 } or { 26, 30, 34, 230 },
            S.col.line, 1)
        local title = (doc and doc.n and doc.n ~= "") and tostring(doc.n) or ("玩家 " .. uid)
        local plots = 0
        if doc and type(doc.p) == "table" then
            for _, p in ipairs(doc.p) do
                if type(p) == "table" and p.c and tostring(p.c) ~= "" then plots = plots + 1 end
            end
        end
        UI.Text(rx + 14, y + 8, 14, title .. (isMe and "（我）" or ""), S.col.text)
        UI.Text(rx + 14, y + 28, 11,
            string.format("ID %s　土地 %s　作物 %d 块　更新 %s", uid,
                tostring(doc and doc.lc or "-"), plots,
                doc and os.date("%m-%d %H:%M", math.floor(tonumber(doc.at) or 0)) or "-"),
            S.col.dim)
        if isMe then
            UI.Text(PANEL.x + PANEL.w - 60, y + 18, 11, "自己", S.col.dim)
        else
            UI.Button("cloud_add_" .. uid, PANEL.x + PANEL.w - 120, y + 10, 100, 32, "加为好友",
                function()
                    local name = (doc and doc.n and doc.n ~= "") and tostring(doc.n) or nil
                    local ok, msg = Friend.AddReal(data, uid, name)
                    UI.SetToast(msg, 2.4)
                end, { fontSize = 12, fill = { 40, 96, 60, 255 }, stroke = { 120, 200, 140 } })
        end
        y = y + 58
        if y > PANEL.y + PANEL.h - 70 then break end
    end
end

--- 打开好友界面时同步一次云端：结算别人对我做的动作 + 把自己的农场推上去
function FriendUI.SyncCloud(data)
    if S.friendCloudSynced or not data then return end
    local okRun = pcall(function()
        local CloudFarm = require "CloudFarm"
        if not CloudFarm.Available() then return end
        S.friendCloudSynced = true
        local myUid = nil
        if GetUserId then
            local okUid, v = pcall(GetUserId)
            if okUid then myUid = v end
        end
        if not myUid and clientCloud then myUid = clientCloud.userId end
        if not myUid then return end
        CloudFarm.FetchBoard(30, function(list)
            if not list then return end
            local res = CloudFarm.ApplyInbound(data, list, tostring(myUid))
            if (res.water or 0) + (res.steal or 0) + (res.gift or 0) > 0 then
                for _, m in ipairs(res.msgs or {}) do Friend.Notify(data, m) end
                Save.Write(data)
                -- 到账就当场提醒，不用等打开好友界面
                if res.msgs and res.msgs[1] then
                    UI.SetToast("好友来信 · " .. res.msgs[1], 4.5)
                end
            end
            Friend.PublishMine(data)
        end)
    end)
    if not okRun then S.friendCloudSynced = false end
end

return FriendUI
