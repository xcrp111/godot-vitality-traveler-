-- CloudFarm.lua — 农场云端同步（最小闭环）
--
-- 目的：不依赖服务端，只用客户端云变量完成「存档上云 + 拉榜单读到自己/别人的农场」。
--
-- 机制：
--   1. 把农场快照 clientCloud:Set("farm_doc", {...}) 写进自己的云变量
--   2. clientCloud:SetInt("farm_board", 1) 让自己出现在公共榜单上
--   3. 读榜单 clientCloud:GetRankList("farm_board", ...) 时附带 farm_doc 字段，
--      就能拿到每个人（含好友）的农场快照
--
-- 本文件只做数据搬运，不含任何 UI。

local CloudFarm = {}

CloudFarm.DOC_KEY = "farm_doc"      -- 自己的农场快照（values：任意类型）
CloudFarm.BOARD_KEY = "farm_board"  -- 榜单排序用（iscores：恒为 1）
CloudFarm.SCHEMA = 1                -- 文档版本，以后字段变更时用来兼容
CloudFarm.OUTBOX_CAP = 24           -- 自己信箱最多留多少条动作
CloudFarm.ACTION_TTL = 7 * 24 * 3600 -- 信箱条目有效期（7 天）

--- 当前环境能不能用云端（单机/未登录时为 false）
function CloudFarm.Available()
    return clientCloud ~= nil and clientCloud.Set ~= nil
end

--- 把存档里的农场状态压成云端文档（键名尽量短，云端单条有体积限制）
---@param data table 存档（Save 读出来的）
---@param uid string|nil
---@param name string|nil
---@param now number|nil
function CloudFarm.BuildDoc(data, uid, name, now)
    local f = data and data.farm or {}
    -- 存档里的时间用的是 Farm.Now（含 dayOffset 的虚拟时钟），跨玩家必须换成真实时间，
    -- 否则别人看你的农场会出现「8754 分钟后可浇」这种鬼数字。
    local shift = ((data and data.dayOffset) or 0) * 86400
    local plots = {}
    for i = 1, 9 do
        local p = f.plots and f.plots[i] or nil
        if type(p) == "table" and p.crop and p.crop ~= "" then
            plots[i] = {
                c = tostring(p.crop),
                t = math.floor((tonumber(p.plantedAt) or 0) - shift),
                wb = math.floor(tonumber(p.waterBonus) or 0),
                wa = math.floor((tonumber(p.waterAt) or 0) - shift),
                s = p.stolen == true,
            }
        else
            plots[i] = { c = "" }      -- 空位也占位，避免数组出现空洞
        end
    end
    return {
        v = CloudFarm.SCHEMA,
        u = tostring(uid or ""),
        n = tostring(name or ""),
        at = math.floor(now or os.time()),
        lc = math.floor(tonumber(f.landCount) or 4),
        rep = math.floor(tonumber(f.rep) or 0),
        p = plots,
        sd = f.seeds or {},
        fr = f.fruits or {},
        ob = CloudFarm.OutboxOf(data),      -- 我对别人做过的事（别人读榜时取走）
    }
end

-- ---------------------------------------------------------------- 信箱（异步动作）
-- 你不能改别人的云端数据，所以「我浇了好友的地」写在**我自己的**文档里，
-- 对方下次上线拉榜时读到并结算。

--- 取（并清理过期）自己的信箱
function CloudFarm.OutboxOf(data)
    local c = data and data.farmCloud
    if type(c) ~= "table" or type(c.outbox) ~= "table" then return {} end
    local now = os.time()
    local kept = {}
    for _, e in ipairs(c.outbox) do
        if type(e) == "table" and (now - (tonumber(e.t) or 0)) < CloudFarm.ACTION_TTL then
            kept[#kept + 1] = e
        end
    end
    c.outbox = kept
    return kept
end

--- 往信箱里塞一条动作（给好友浇水 / 偷菜）
---@param data table 自己的存档
---@param toUid string|number 目标玩家
---@param action string "water" | "steal"
---@param plot number 地块序号
---@return table 动作条目
function CloudFarm.PushAction(data, toUid, action, plot, extra)
    data.farmCloud = data.farmCloud or { outbox = {}, applied = {} }
    local c = data.farmCloud
    c.seq = (c.seq or 0) + 1
    local entry = {
        id = c.seq,
        to = tostring(toUid),
        a = tostring(action),
        i = math.floor(tonumber(plot) or 0),
        t = math.floor(os.time()),
    }
    if type(extra) == "table" then
        for k, v in pairs(extra) do entry[k] = v end
    end
    c.outbox = c.outbox or {}
    c.outbox[#c.outbox + 1] = entry
    while #c.outbox > CloudFarm.OUTBOX_CAP do table.remove(c.outbox, 1) end
    return entry
end

--- 把云端文档转成农场界面认识的形状（FriendUI 直接复用）
function CloudFarm.DocToFarm(doc)
    if type(doc) ~= "table" then return nil end
    local farm = {
        landCount = math.floor(tonumber(doc.lc) or 4),
        plots = {},
        rep = math.floor(tonumber(doc.rep) or 0),
        seeds = doc.sd or {},
        fruits = doc.fr or {},
    }
    local plots = doc.p or {}
    for i = 1, 9 do
        local p = plots[i]
        if type(p) == "table" and p.c and tostring(p.c) ~= "" then
            farm.plots[i] = {
                crop = tostring(p.c),
                plantedAt = tonumber(p.t) or 0,
                waterBonus = tonumber(p.wb) or 0,
                waterAt = tonumber(p.wa) or 0,
                stolen = p.s == true,
            }
        else
            farm.plots[i] = { crop = nil, plantedAt = 0, waterBonus = 0, waterAt = 0 }
        end
    end
    return farm
end

--- 发布自己的农场：先写快照，再把自己挂上榜单
---@param doc table
---@param cb fun(ok:boolean, err:string|nil)
function CloudFarm.Publish(doc, cb)
    cb = cb or function() end
    if not CloudFarm.Available() then cb(false, "clientCloud 不可用"); return end
    clientCloud:Set(CloudFarm.DOC_KEY, doc, {
        ok = function()
            clientCloud:SetInt(CloudFarm.BOARD_KEY, 1, {
                ok = function()
                    CloudFarm.lastPublishAt = os.time()
                    CloudFarm.lastError = nil
                    CloudFarm.InvalidateBoard()
                    cb(true)
                end,
                error = function(code, reason)
                    CloudFarm.lastError = "榜单写入失败 " .. tostring(code) .. " " .. tostring(reason)
                    cb(false, CloudFarm.lastError)
                end,
            })
        end,
        error = function(code, reason)
            CloudFarm.lastError = "快照写入失败 " .. tostring(code) .. " " .. tostring(reason)
            cb(false, CloudFarm.lastError)
        end,
    })
end

--- 读回自己的农场快照
---@param cb fun(doc:table|nil, err:string|nil)
function CloudFarm.FetchMine(cb)
    cb = cb or function() end
    if not CloudFarm.Available() then cb(nil, "clientCloud 不可用"); return end
    clientCloud:Get(CloudFarm.DOC_KEY, {
        ok = function(values)
            local doc = values and values[CloudFarm.DOC_KEY] or nil
            if type(doc) == "string" then
                -- 有的实现会把表存成字符串，这里兜一下
                local okDec, decoded = pcall(function() return cjson.decode(doc) end)
                if okDec then doc = decoded end
            end
            cb(doc)
        end,
        error = function(code, reason)
            cb(nil, "读取失败 " .. tostring(code) .. " " .. tostring(reason))
        end,
    })
end

--- 拉榜单：返回 { {userId=, doc=}, ... }
---@param count number 取前多少名
---@param cb fun(list:table[]|nil, err:string|nil)
function CloudFarm.FetchBoard(count, cb)
    cb = cb or function() end
    if not CloudFarm.Available() then cb(nil, "clientCloud 不可用"); return end
    count = count or 30
    local okCall, errCall = pcall(function()
        clientCloud:GetRankList(CloudFarm.BOARD_KEY, 0, count, {
            ok = function(rankList)
                local out = {}
                for _, item in ipairs(rankList or {}) do
                    local doc = item.score and item.score[CloudFarm.DOC_KEY] or nil
                    out[#out + 1] = { userId = tostring(item.userId), doc = doc }
                end
                cb(out)
            end,
            error = function(code, reason)
                cb(nil, "拉榜失败 " .. tostring(code) .. " " .. tostring(reason))
            end,
        }, CloudFarm.DOC_KEY)
    end)
    if not okCall then cb(nil, "调用异常 " .. tostring(errCall)) end
end

--- 精确拉某个玩家的农场文档
--- 优先在榜单里按 userId 找（最稳），找不到再退回「查名次 + 按名次取」的老路。
---@param uid string|number
---@param cb fun(doc:table|nil, err:string|nil)
function CloudFarm.FetchUser(uid, cb)
    cb = cb or function() end
    if not CloudFarm.Available() then cb(nil, "clientCloud 不可用"); return end
    local target = tostring(uid or "")
    if target == "" then cb(nil, "uid 为空"); return end
    CloudFarm.Board(false, function(list, err)
        if not list then cb(nil, err or "拉取榜单失败"); return end
        for _, item in ipairs(list) do
            if tostring(item.userId) == target then
                if type(item.doc) == "table" then cb(item.doc) else cb(nil, "对方没有农场数据") end
                return
            end
        end
        -- 榜单前 N 名没有（人很多时），退回按名次精确取
        CloudFarm.FetchUserByRank(target, cb)
    end)
end

--- 按名次精确取某个玩家的文档（榜单里人很多时用）
function CloudFarm.FetchUserByRank(target, cb)
    local numUid = tonumber(target)
    if not numUid then cb(nil, "uid 必须是数字"); return end
    local okCall, errCall = pcall(function()
        clientCloud:GetUserRank(numUid, CloudFarm.BOARD_KEY, {
            ok = function(rank)
                if not rank or rank <= 0 then cb(nil, "对方没有上传农场"); return end
                -- rank 可能是 1 基也可能是 0 基，两个位置都试一次，取 userId 对得上的那个
                local tries = { rank - 1, rank }
                local function attempt(k)
                    if k > #tries then cb(nil, "榜上没有找到对方"); return end
                    local startIdx = tries[k]
                    if startIdx < 0 then attempt(k + 1); return end
                    clientCloud:GetRankList(CloudFarm.BOARD_KEY, startIdx, 1, {
                        ok = function(list)
                            local item = list and list[1] or nil
                            if item and tostring(item.userId) == target then
                                local doc = item.score and item.score[CloudFarm.DOC_KEY] or nil
                                if type(doc) == "string" then
                                    local okDec, decoded = pcall(function() return cjson.decode(doc) end)
                                    if okDec then doc = decoded end
                                end
                                cb(doc or {}, doc and nil or "对方没有农场数据")
                            else
                                attempt(k + 1)
                            end
                        end,
                        error = function()
                            attempt(k + 1)
                        end,
                    }, CloudFarm.DOC_KEY)
                end
                attempt(1)
            end,
            error = function(code, reason)
                cb(nil, "查名次失败 " .. tostring(code) .. " " .. tostring(reason))
            end,
        })
    end)
    if not okCall then cb(nil, "调用异常 " .. tostring(errCall)) end
end

--- 带缓存的榜单：短时间内重复打开好友界面不用反复拉
local boardCache_ = { at = 0, list = nil }

---@param force boolean 强制重新拉
---@param cb fun(list:table[]|nil, err:string|nil)
function CloudFarm.Board(force, cb)
    cb = cb or function() end
    if not force and boardCache_.list and (os.time() - boardCache_.at) < 30 then
        cb(boardCache_.list)
        return
    end
    CloudFarm.FetchBoard(50, function(list, err)
        if list then
            boardCache_ = { at = os.time(), list = list }
        end
        cb(list, err)
    end)
end

--- 榜单总人数（诊断用：能判断是"他掉了"还是"整个榜单都空了"）
function CloudFarm.RankTotal(cb)
    cb = cb or function() end
    if not CloudFarm.Available() then cb(nil, "clientCloud 不可用"); return end
    pcall(function()
        clientCloud:GetRankTotal(CloudFarm.BOARD_KEY, {
            ok = function(total) cb(total) end,
            error = function(code, reason) cb(nil, tostring(code) .. " " .. tostring(reason)) end,
        })
    end)
end

--- 发布后清掉缓存，保证马上能看到自己的最新数据
function CloudFarm.InvalidateBoard()
    boardCache_ = { at = 0, list = nil }
end
---@param data table 自己的存档
---@param list table[] FetchBoard 的结果
---@param myUid string
---@return table 结算结果 { water=, steal=, msgs={} }
function CloudFarm.ApplyInbound(data, list, myUid)
    local out = { water = 0, steal = 0, msgs = {} }
    data.farmCloud = data.farmCloud or { outbox = {}, applied = {} }
    local c = data.farmCloud
    c.applied = c.applied or {}
    local Farm = require "Farm"
    local f = Farm.Ensure(data)
    if not f then return out end
    local me = tostring(myUid or "")
    if me == "" then return out end
    local now = os.time()

    for _, item in ipairs(list or {}) do
        local fromUid = tostring(item.userId or "")
        local doc = item.doc
        if fromUid ~= "" and fromUid ~= me and type(doc) == "table" and type(doc.ob) == "table" then
            for _, e in ipairs(doc.ob) do
                if type(e) == "table" and tostring(e.to) == me then
                    local key = fromUid .. ":" .. tostring(e.id)
                    if not c.applied[key] and (now - (tonumber(e.t) or 0)) < CloudFarm.ACTION_TTL then
                        local plot = f.plots[tonumber(e.i) or 0]
                        local info = plot and Farm.PlotInfo(data, tonumber(e.i)) or nil
                        if e.a == "water" and info and info.status == "growing" then
                            local reduce = math.min(Farm.WATER_SEC, info.stageRemain or 0)
                            if reduce > 0 then
                                plot.waterBonus = (plot.waterBonus or 0) + reduce
                                plot.waterAt = Farm.Now(data)
                                out.water = out.water + 1
                                out.msgs[#out.msgs + 1] = string.format(
                                    "好友（%s）帮你的%s浇了水（-15 分钟）",
                                    tostring(doc.n or fromUid), info.crop.name)
                            end
                        elseif e.a == "gift" then
                            local cropId = tostring(e.c or "")
                            if cropId ~= "" then
                                f.seeds[cropId] = (f.seeds[cropId] or 0) + 1
                                out.gift = (out.gift or 0) + 1
                                local cropDef = Farm.CropByID(cropId)
                                out.msgs[#out.msgs + 1] = string.format(
                                    "好友（%s）送了你 1 颗%s种子",
                                    tostring(doc.n or fromUid), cropDef and cropDef.name or cropId)
                            end
                        elseif e.a == "steal" and info and info.status == "mature" and not info.stolen then
                            plot.stolen = true
                            plot.stolenAt = Farm.Now(data)
                            out.steal = out.steal + 1
                            out.msgs[#out.msgs + 1] = string.format(
                                "好友（%s）摘走了你 1 个%s！",
                                tostring(doc.n or fromUid), info.crop.fruitName)
                        end
                        c.applied[key] = now
                    end
                end
            end
        end
    end

    -- 清理过老的 applied 记录
    for k, t in pairs(c.applied) do
        if (now - (tonumber(t) or 0)) > CloudFarm.ACTION_TTL then c.applied[k] = nil end
    end
    return out
end
---@param data table 存档
---@param uid string
---@param name string
---@param out table 会被就地填充
function CloudFarm.SelfTest(data, uid, name, out)
    out = out or {}
    out.stage = "发布中"
    out.uid = tostring(uid or "")
    local doc = CloudFarm.BuildDoc(data, uid, name, os.time())
    out.docPlots = 0
    for i = 1, 9 do
        if doc.p[i] and doc.p[i].c ~= "" then out.docPlots = out.docPlots + 1 end
    end
    CloudFarm.Publish(doc, function(ok, err)
        out.publish = ok and "成功" or ("失败：" .. tostring(err))
        if not ok then out.stage = "失败"; out.done = true; return end
        out.stage = "读回中"
        CloudFarm.FetchMine(function(mine, errMine)
            if mine then
                out.fetchMine = string.format("成功（%s 块地，lc=%s，时间=%s）",
                    tostring(#(mine.p or {})), tostring(mine.lc), tostring(mine.at))
                out.fetchMineOk = true
            else
                out.fetchMine = "失败：" .. tostring(errMine)
                out.fetchMineOk = false
            end
            out.stage = "拉榜中"
            CloudFarm.FetchBoard(30, function(list, errBoard)
                if not list then
                    out.board = "失败：" .. tostring(errBoard)
                    out.stage = "失败"; out.done = true; return
                end
                out.boardCount = #list
                local found = nil
                for _, it in ipairs(list) do
                    if it.userId == tostring(uid) then found = it; break end
                end
                if found then
                    local n = found.doc and #(found.doc.p or {}) or 0
                    out.board = string.format("成功：榜上 %d 人，找到自己（%d 块地）", #list, n)
                    out.boardSelfOk = true
                else
                    out.board = string.format("成功：榜上 %d 人，但没找到自己", #list)
                    out.boardSelfOk = false
                end
                out.stage = "完成"
                out.done = true
            end)
        end)
    end)
    return out
end

return CloudFarm
