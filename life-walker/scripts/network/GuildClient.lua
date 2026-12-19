-- GuildClient.lua — 公会联机客户端（纯 clientCloud 版）
--
-- 历史：早期版本走「多人服务端 GuildServer + 云变量轮询」，
-- 但平台的服务端脚本没有帧循环、收不到远程事件，那条路在真机上跑不起来
-- （见 docs/云端社交方案-交接-2026-12-06.md）。
-- 现在改成和 CloudFarm 一样的纯客户端云变量方案：
--   · 不需要多人模式 / 大厅 / 服务器，单机模式下只要登录 TapTap 且联网即可用
--   · 自己的公会成员文档存在 clientCloud["guild_doc"]，并挂到 guild_board 榜单
--   · 会长文档带 meta（公会名 / 等级 / 经验）与入会审批决定 dec[uid]
--   · 申请者文档写 app = 目标 gid；读到会长的 dec[uid] == "ok" 后自动入会
--
-- 保持 GuildUI 使用的接口不变：Sync / Create / Apply / Approve / Reject / Leave /
-- Donate / LevelUp / RaidReport / Search / StatusText / Available / CanManage / RaidPool。

local CloudGuild = require "CloudGuild"
local NetCore = require "network.NetCore"
local State = require "State"

local GuildClient = {}

GuildClient.online = false       -- 云变量是否可用
GuildClient.synced = false       -- 是否已经同步到一份公会数据
GuildClient.guild = nil          -- 公会快照（nil = 没有公会）
GuildClient.myDoc = nil          -- 自己的云端文档
GuildClient.lastError = nil
GuildClient.lastSyncAt = nil
GuildClient.nickname = nil
GuildClient.serverBoot = nil     -- 没有独立服务端了，保持字段兼容（nil）
GuildClient.status = "idle"      -- idle / syncing / ready / error / offline
GuildClient.search = nil         -- 最近一次搜索结果
GuildClient.busy = false         -- 有请求在飞
GuildClient.cloudMode = true

local function now()
    return os.time()
end

local function fail(msg, code)
    GuildClient.lastError = msg
    GuildClient.busy = false
    GuildClient.status = "error"
    return false, msg, code
end

local function trim(s)
    s = tostring(s or "")
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function myName()
    if type(GuildClient.nickname) == "string" and GuildClient.nickname ~= "" then
        return GuildClient.nickname
    end
    local d = State and State.data
    if type(d) == "table" and type(d.playerName) == "string" and d.playerName ~= "" then
        return d.playerName
    end
    return ""
end

-- ---------------------------------------------------------------- 兼容旧接口
function GuildClient.UseConnection(connection)
    GuildClient.online = CloudGuild.Available()
end

function GuildClient.SetIdentity(uid, nickname)
    GuildClient.uid = uid and tostring(uid) or nil
    if nickname and nickname ~= "" then GuildClient.nickname = nickname end
end

function GuildClient.EnableCloudTransport()
    GuildClient.cloudMode = true
    GuildClient.online = CloudGuild.Available()
    if GuildClient.status == "idle" or GuildClient.status == "offline" then
        GuildClient.status = GuildClient.online and "idle" or "offline"
    end
end

function GuildClient.NickName()
    return myName()
end

function GuildClient.Available()
    return CloudGuild.Available()
end

function GuildClient.StatusText()
    if not CloudGuild.Available() then
        return "○ 云变量未就绪（请登录 TapTap 并联网）"
    end
    if GuildClient.busy or GuildClient.status == "syncing" then
        return "◎ 正在同步公会…"
    end
    if GuildClient.status == "error" and GuildClient.lastError then
        return "◍ 公会同步失败：" .. tostring(GuildClient.lastError)
    end
    if GuildClient.guild then
        local txt = "● " .. tostring(GuildClient.guild.name or "公会")
            .. "  Lv." .. tostring(GuildClient.guild.level or 1)
        if GuildClient.myDoc and GuildClient.myDoc.app and GuildClient.myDoc.app ~= "" then
            txt = txt .. "（已申请：" .. tostring(GuildClient.myDoc.app) .. "）"
        end
        return txt
    end
    if GuildClient.myDoc and GuildClient.myDoc.app and GuildClient.myDoc.app ~= "" then
        return "● 已申请加入 " .. tostring(GuildClient.myDoc.app) .. "，等会长同意"
    end
    return "● 云端已连接（还没有公会）"
end

-- ---------------------------------------------------------------- 同步
local function buildGuild(mine, list, uid)
    local gid = tostring(mine.gid or "")
    if gid == "" then return nil end

    local members = {}
    local ownerDoc = nil
    for _, item in ipairs(list or {}) do
        local d = item.doc
        if type(d) == "table" and tostring(d.gid or "") == gid then
            members[#members + 1] = { uid = tostring(d.uid or item.userId), name = tostring(d.n or "") }
            if d.role == "owner" then ownerDoc = d end
        end
    end
    if not ownerDoc and mine.role == "owner" then ownerDoc = mine end
    local meta = ownerDoc and type(ownerDoc.meta) == "table" and ownerDoc.meta or {}
    local name = tostring((ownerDoc and ownerDoc.gname) or mine.gname
        or meta.name or "公会")

    -- 入会申请：榜单里 app == 我的 gid、且我还没做过决定的玩家
    local applies = {}
    if mine.role == "owner" then
        local dec = type(mine.dec) == "table" and mine.dec or {}
        local seen = {}
        for _, item in ipairs(list or {}) do
            local d = item.doc
            local dUid = tostring((type(d) == "table" and d.uid) or item.userId)
            if type(d) == "table" and tostring(d.app or "") == gid and dUid ~= uid
                and tostring(d.gid or "") == "" and not dec[dUid] and not seen[dUid] then
                seen[dUid] = true
                applies[#applies + 1] = { uid = dUid, name = tostring(d.n or ("行者" .. dUid:sub(-4))) }
            end
        end
        table.sort(applies, function(a, b) return a.uid < b.uid end)
    end

    return {
        id = gid,
        name = name,
        level = math.max(1, math.floor(tonumber(meta.level) or 1)),
        exp = math.floor(tonumber(meta.exp) or 0),
        notice = tostring(meta.notice or ""),
        ownerUid = tostring((ownerDoc and ownerDoc.uid) or mine.ownerUid or ""),
        myRole = mine.role or "member",
        memberCount = math.max(#members, 1),
        members = members,
        applies = applies,
    }
end

--- 用自己文档 + 榜单里的成员文档拼出快照
local function finishSync(mine, list, uid, cb, pendingMsg)
    GuildClient.myDoc = mine
    GuildClient.guild = buildGuild(mine, list, uid)
    GuildClient.synced = true
    GuildClient.busy = false
    GuildClient.status = "ready"
    GuildClient.lastError = pendingMsg
    GuildClient.lastSyncAt = now()
    GuildClient.online = true
    if cb then cb({ ok = true, guild = GuildClient.guild, pending = pendingMsg }) end
end

--- 拉取云端并把「会长的审批决定」结算到自己的文档
local function doSync(cb)
    if not CloudGuild.Available() then
        fail("云变量未就绪（请登录 TapTap 并联网）", "offline")
        GuildClient.status = "offline"
        if cb then cb({ ok = false, code = "offline", msg = GuildClient.lastError }) end
        return false
    end
    local uid = CloudGuild.MyUid()
    if not uid then
        fail("拿不到玩家 ID（未登录 TapTap？）", "no_uid")
        if cb then cb({ ok = false, code = "no_uid", msg = GuildClient.lastError }) end
        return false
    end
    GuildClient.online = true
    GuildClient.status = "syncing"
    GuildClient.busy = true
    CloudGuild.FetchMine(function(mine)
        CloudGuild.Board(true, function(list, err)
            if not list then
                fail(err or "拉取公会榜单失败")
                if cb then cb({ ok = false, code = "cloud", msg = GuildClient.lastError }) end
                return
            end
            if not mine then mine = { v = CloudGuild.SCHEMA, uid = uid, at = now() } end
            mine.uid = mine.uid or uid
            local pendingMsg = nil

            -- 1) 我申请了某会：看会长有没有审批
            if tostring(mine.app or "") ~= "" and tostring(mine.gid or "") == "" then
                local ownerDoc = CloudGuild.FindGuildDoc(list, mine.app)
                local bossUid = ownerDoc and tostring(ownerDoc.uid or "") or nil
                local dec = ownerDoc and type(ownerDoc.dec) == "table" and ownerDoc.dec or {}
                -- 优先读会长文档里针对我的决定；兼容会长 uid 可能不同（文档列表顺序）
                if not dec[uid] then
                    for _, item in ipairs(list) do
                        local d = item.doc
                        if type(d) == "table" and tostring(d.gid or "") == tostring(mine.app)
                            and d.role == "owner" and type(d.dec) == "table" and d.dec[uid] then
                            dec = d.dec
                            break
                        end
                    end
                end
                local d = dec[uid]
                if d == "ok" then
                    mine.gid = mine.app
                    mine.gname = (ownerDoc and ownerDoc.gname) or ""
                    mine.role = "member"
                    mine.app = ""
                    mine.appAt = 0
                    mine.joinedAt = now()
                    mine.ownerUid = bossUid
                    CloudGuild.Publish(mine, function(ok)
                        finishSync(mine, list, uid, cb)
                    end)
                    return
                elseif d == "no" then
                    mine.app = ""
                    mine.appAt = 0
                    pendingMsg = "你的入会申请被拒绝了"
                    CloudGuild.Publish(mine, function()
                        finishSync(mine, list, uid, cb, pendingMsg)
                    end)
                    return
                end
            end

            -- 2) 已经在公会里：如果公会文档没了（会长退出/解散），成员退回无公会
            if tostring(mine.gid or "") ~= "" then
                local has = false
                for _, item in ipairs(list) do
                    local d = item.doc
                    if type(d) == "table" and tostring(d.gid or "") == tostring(mine.gid) then
                        has = true
                        break
                    end
                end
                if not has and mine.role ~= "owner" then
                    mine.gid = ""
                    mine.role = ""
                    mine.gname = ""
                    CloudGuild.Publish(mine, function()
                        finishSync(mine, list, uid, cb, "原来的公会已解散")
                    end)
                    return
                end
            end

            finishSync(mine, list, uid, cb, pendingMsg)
        end)
    end)
    return true
end

function GuildClient.Sync(cb)
    if GuildClient.busy then
        if cb then cb({ ok = false, code = "busy", msg = "正在同步中，稍等一下" }) end
        return false
    end
    return doSync(cb)
end

--- 每帧调用：云变量可用时自动启用；打开公会界面或有待审批申请时定时静默同步
function GuildClient.Poll(nowT)
    if GuildClient.busy then return end
    local okAvail = CloudGuild.Available()
    GuildClient.online = okAvail
    if not okAvail then return end
    if not GuildClient.cloudMode then GuildClient.EnableCloudTransport() end
    nowT = nowT or now()
    local open = State and State.guild
    local pending = GuildClient.myDoc and tostring(GuildClient.myDoc.app or "") ~= ""
    if not GuildClient.synced then pending = true end
    if not open and not pending then return end
    local interval = open and 3 or 8
    if nowT - (GuildClient._lastAutoSync or -100) < interval then return end
    GuildClient._lastAutoSync = nowT
    doSync(nil)
end

-- ---------------------------------------------------------------- 业务接口
function GuildClient.Create(name, nickname, cb)
    cb = cb or function() end
    if GuildClient.busy then cb({ ok = false, msg = "正在处理中，稍等" }); return false end
    if not CloudGuild.Available() then
        fail("云变量未就绪（请登录 TapTap 并联网）", "offline")
        cb({ ok = false, code = "offline", msg = GuildClient.lastError })
        return false
    end
    local uid = CloudGuild.MyUid()
    if not uid then
        fail("拿不到玩家 ID（未登录 TapTap？）", "no_uid")
        cb({ ok = false, code = "no_uid", msg = GuildClient.lastError })
        return false
    end
    name = trim(name)
    if name == "" then
        cb({ ok = false, msg = "公会名字不能为空" })
        return false
    end
    GuildClient.busy = true
    GuildClient.status = "syncing"
    CloudGuild.FetchMine(function(mine)
        if mine and tostring(mine.gid or "") ~= "" then
            fail("你已经在一个公会里了", "already")
            cb({ ok = false, code = "already", msg = GuildClient.lastError })
            return
        end
        local gid = NetCore.PlayerCode(uid) .. "-" .. tostring(now())
        local nick = (nickname and nickname ~= "") and nickname or myName()
        local doc = {
            v = CloudGuild.SCHEMA,
            uid = uid,
            n = nick,
            gid = gid,
            gname = name,
            role = "owner",
            at = now(),
            dec = {},
            meta = { level = 1, exp = 0, created = now(), notice = "" },
        }
        CloudGuild.Publish(doc, function(ok, err)
            if not ok then
                fail(err or "写入云端失败")
                cb({ ok = false, msg = GuildClient.lastError })
                return
            end
            GuildClient.myDoc = doc
            GuildClient.guild = {
                id = gid, name = name, level = 1, exp = 0, notice = "",
                ownerUid = uid, myRole = "owner", memberCount = 1,
                members = { { uid = uid, name = nick } }, applies = {},
            }
            GuildClient.synced = true
            GuildClient.busy = false
            GuildClient.status = "ready"
            GuildClient.lastError = nil
            GuildClient.lastSyncAt = now()
            cb({ ok = true, guild = GuildClient.guild })
        end)
    end)
    return true
end

function GuildClient.Apply(gid, nickname, cb)
    cb = cb or function() end
    gid = trim(gid)
    if GuildClient.busy then cb({ ok = false, msg = "正在处理中，稍等" }); return false end
    if gid == "" then
        cb({ ok = false, msg = "请输入公会 ID" })
        return false
    end
    if not CloudGuild.Available() then
        fail("云变量未就绪（请登录 TapTap 并联网）", "offline")
        cb({ ok = false, code = "offline", msg = GuildClient.lastError })
        return false
    end
    local uid = CloudGuild.MyUid()
    if not uid then
        fail("拿不到玩家 ID（未登录 TapTap？）", "no_uid")
        cb({ ok = false, code = "no_uid", msg = GuildClient.lastError })
        return false
    end
    GuildClient.busy = true
    GuildClient.status = "syncing"
    CloudGuild.FetchMine(function(mine)
        if mine and tostring(mine.gid or "") ~= "" then
            fail("你已经在一个公会里了，先退出才能申请", "already")
            cb({ ok = false, code = "already", msg = GuildClient.lastError })
            return
        end
        CloudGuild.Board(true, function(list, err)
            if not list then
                fail(err or "拉取公会榜单失败")
                cb({ ok = false, msg = GuildClient.lastError })
                return
            end
            local ownerDoc = CloudGuild.FindGuildDoc(list, gid)
            if not ownerDoc then
                fail("没有找到这个公会（请核对公会 ID）", "not_found")
                cb({ ok = false, code = "not_found", msg = GuildClient.lastError })
                return
            end
            local doc = mine or { v = CloudGuild.SCHEMA, uid = uid, at = now() }
            doc.uid = uid
            doc.n = (nickname and nickname ~= "") and nickname or myName()
            doc.app = gid
            doc.appAt = now()
            CloudGuild.Publish(doc, function(ok, err)
                if not ok then
                    fail(err or "写入云端失败")
                    cb({ ok = false, msg = GuildClient.lastError })
                    return
                end
                GuildClient.myDoc = doc
                GuildClient.guild = nil
                GuildClient.synced = true
                GuildClient.busy = false
                GuildClient.status = "ready"
                GuildClient.lastError = nil
                GuildClient.lastSyncAt = now()
                cb({ ok = true, msg = "申请已提交，等会长同意后自动入会" })
            end)
        end)
    end)
    return true
end

local function Decide(targetUid, decision, cb)
    cb = cb or function() end
    if GuildClient.busy then cb({ ok = false, msg = "正在处理中，稍等" }); return false end
    if not CloudGuild.Available() then
        fail("云变量未就绪（请登录 TapTap 并联网）", "offline")
        cb({ ok = false, code = "offline", msg = GuildClient.lastError })
        return false
    end
    targetUid = trim(targetUid)
    GuildClient.busy = true
    CloudGuild.FetchMine(function(mine)
        if not mine or tostring(mine.gid or "") == "" or mine.role ~= "owner" then
            fail("只有会长可以审批入会申请", "forbidden")
            cb({ ok = false, code = "forbidden", msg = GuildClient.lastError })
            return
        end
        mine.dec = type(mine.dec) == "table" and mine.dec or {}
        mine.dec[targetUid] = decision
        mine.decAt = now()
        CloudGuild.Publish(mine, function(ok, err)
            if not ok then
                fail(err or "写入云端失败")
                cb({ ok = false, msg = GuildClient.lastError })
                return
            end
            GuildClient.myDoc = mine
            if GuildClient.guild and type(GuildClient.guild.applies) == "table" then
                local kept = {}
                for _, a in ipairs(GuildClient.guild.applies) do
                    if tostring(a.uid) ~= targetUid then kept[#kept + 1] = a end
                end
                GuildClient.guild.applies = kept
            end
            GuildClient.busy = false
            GuildClient.status = "ready"
            GuildClient.lastError = nil
            cb({ ok = true, msg = decision == "ok" and "已同意，对方下次同步会自动入会" or "已拒绝" })
        end)
    end)
    return true
end

function GuildClient.Approve(targetUid, cb)
    return Decide(targetUid, "ok", cb)
end

function GuildClient.Reject(targetUid, cb)
    return Decide(targetUid, "no", cb)
end

function GuildClient.Leave(nickname, cb)
    cb = cb or function() end
    if GuildClient.busy then cb({ ok = false, msg = "正在处理中，稍等" }); return false end
    if not CloudGuild.Available() then
        fail("云变量未就绪（请登录 TapTap 并联网）", "offline")
        cb({ ok = false, code = "offline", msg = GuildClient.lastError })
        return false
    end
    local uid = CloudGuild.MyUid()
    GuildClient.busy = true
    CloudGuild.FetchMine(function(mine)
        mine = mine or { v = CloudGuild.SCHEMA, uid = uid, at = now() }
        mine.uid = mine.uid or uid
        mine.n = (nickname and nickname ~= "") and nickname or mine.n or myName()
        mine.gid = ""
        mine.gname = ""
        mine.role = ""
        mine.app = ""
        mine.dec = {}
        mine.meta = nil
        mine.at = now()
        CloudGuild.Publish(mine, function(ok, err)
            if not ok then
                fail(err or "写入云端失败")
                cb({ ok = false, msg = GuildClient.lastError })
                return
            end
            GuildClient.myDoc = mine
            GuildClient.guild = nil
            GuildClient.synced = true
            GuildClient.busy = false
            GuildClient.status = "ready"
            GuildClient.lastError = nil
            GuildClient.lastSyncAt = now()
            cb({ ok = true, msg = "已退出公会" })
        end)
    end)
    return true
end

function GuildClient.Donate(coins, cb)
    cb = cb or function() end
    coins = math.max(0, math.floor(tonumber(coins) or 0))
    if not CloudGuild.Available() then
        if cb then cb({ ok = false, msg = "云变量未就绪" }) end
        return false
    end
    local uid = CloudGuild.MyUid()
    CloudGuild.FetchMine(function(mine)
        mine = mine or { v = CloudGuild.SCHEMA, uid = uid, at = now() }
        mine.contrib = math.floor(tonumber(mine.contrib) or 0) + coins
        mine.at = now()
        CloudGuild.Publish(mine, function(ok, err)
            GuildClient.myDoc = mine
            if cb then cb(ok and { ok = true } or { ok = false, msg = err }) end
        end)
    end)
    return true
end

function GuildClient.LevelUp(cb)
    if cb then cb({ ok = true }) end
    return true
end

--- 团本上报：共享血量池现在由 RaidCloud（clientCloud 排行榜）负责，这里保留兼容
function GuildClient.RaidReport(dmg, week, hpMax, cb)
    if cb then cb({ ok = true }) end
    return true
end

function GuildClient.Search(gid, cb)
    gid = trim(gid)
    if not CloudGuild.Available() then
        if cb then cb({ ok = false, msg = "云变量未就绪" }) end
        return false
    end
    CloudGuild.Board(true, function(list, err)
        if not list then
            if cb then cb({ ok = false, msg = err }) end
            return
        end
        local gidTarget = gid
        local ownerDoc, ownerUid = CloudGuild.FindGuildDoc(list, gidTarget)
        if not ownerDoc then
            GuildClient.search = nil
            if cb then cb({ ok = false, code = "not_found", msg = "没有找到这个公会" }) end
            return
        end
        local n = 0
        for _, item in ipairs(list) do
            local d = item.doc
            if type(d) == "table" and tostring(d.gid or "") == gidTarget then n = n + 1 end
        end
        local meta = type(ownerDoc.meta) == "table" and ownerDoc.meta or {}
        GuildClient.search = {
            id = gidTarget,
            name = tostring(ownerDoc.gname or meta.name or "公会"),
            level = math.max(1, math.floor(tonumber(meta.level) or 1)),
            ownerUid = ownerUid,
            memberCount = math.max(n, 1),
        }
        if cb then cb({ ok = true, guild = GuildClient.search }) end
    end)
    return true
end

-- ---------------------------------------------------------------- UI 便利
function GuildClient.RaidPool()
    -- 共享血量池走 RaidCloud（本身已经是 clientCloud 排行榜方案），这里不再覆盖
    return nil
end

function GuildClient.MyRole()
    return GuildClient.guild and GuildClient.guild.myRole or nil
end

function GuildClient.CanManage()
    local role = GuildClient.MyRole()
    return role == "owner" or role == "admin"
end

function GuildClient.ResetForTest()
    GuildClient.online = false
    GuildClient.synced = false
    GuildClient.guild = nil
    GuildClient.myDoc = nil
    GuildClient.status = "idle"
    GuildClient.lastError = nil
    GuildClient.search = nil
    GuildClient.busy = false
    GuildClient._lastAutoSync = nil
end

return GuildClient
