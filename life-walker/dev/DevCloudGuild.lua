-- DevCloudGuild.lua — 公会云端（clientCloud 公告板）回归
local CloudGuild = require "CloudGuild"
local GuildClient = require "network.GuildClient"

local fails = 0
local function check(name, cond, detail)
    if cond then
        print("[CloudGuild] OK   " .. name)
    else
        fails = fails + 1
        print("[CloudGuild] FAIL " .. name .. (detail and (" — " .. tostring(detail)) or ""))
    end
end

-- 假 clientCloud：每个 uid 一份自己的云变量 + 一个公共排行榜
local users = {}
local currentUid = nil
local function U(uid)
    users[uid] = users[uid] or { kv = {}, board = {} }
    return users[uid]
end
local function As(uid) currentUid = uid end

local mock = {}
function mock:Set(key, value, events)
    U(currentUid).kv[key] = value
    if events and events.ok then events.ok() end
end
function mock:SetInt(key, value, events)
    U(currentUid).board[key] = value
    if events and events.ok then events.ok() end
end
function mock:Get(key, events)
    local v = U(currentUid).kv[key]
    local values = {}
    if v ~= nil then values[key] = v end
    if events and events.ok then events.ok(values) end
end
function mock:GetRankList(key, start, count, events, fieldKey)
    local list = {}
    local uids = {}
    for uid, u in pairs(users) do
        if u.board[key] then uids[#uids + 1] = uid end
    end
    table.sort(uids)
    for _, uid in ipairs(uids) do
        local u = users[uid]
        local item = { userId = uid, score = {}, iscore = {} }
        item.iscore[key] = u.board[key]
        if fieldKey then item.score[fieldKey] = u.kv[fieldKey] end
        list[#list + 1] = item
    end
    local s = (start or 0) + 1
    local e = math.min(#list, s + (count or 10) - 1)
    local out = {}
    for i = s, e do out[#out + 1] = list[i] end
    if events and events.ok then events.ok(out) end
end
mock.userId = nil

clientCloud = nil
function GetUserId() return tonumber(currentUid) end

function Start()
    GuildClient.ResetForTest()
    -- 没注入 clientCloud 前：不可用
    check("未注入 clientCloud 时不可用", GuildClient.Available() == false)
    local resp = nil
    GuildClient.Sync(function(r) resp = r end)
    check("不可用时 Sync 返回 offline", resp and resp.ok == false)

    clientCloud = mock

    -- 1) A 同步：还没有公会
    As("1000001")
    GuildClient.ResetForTest()
    resp = nil
    GuildClient.Sync(function(r) resp = r end)
    check("A 首次同步成功", resp and resp.ok == true, resp and resp.msg)
    check("A 还没有公会", GuildClient.guild == nil)

    -- 2) A 创建公会
    resp = nil
    GuildClient.Create("测试公会", "阿茶", function(r) resp = r end)
    check("A 创建公会成功", resp and resp.ok == true, resp and resp.msg)
    local gid = GuildClient.guild and GuildClient.guild.id
    check("拿到公会 ID", type(gid) == "string" and gid ~= "", gid)
    check("A 是会长", GuildClient.MyRole() == "owner" and GuildClient.CanManage())

    -- 3) A 重复创建被拒
    resp = nil
    GuildClient.Create("第二个", "阿茶", function(r) resp = r end)
    check("已有公会时不能再创建", resp and resp.ok == false, resp and resp.msg)

    -- 4) B 同步 → 申请加入
    As("2000002")
    GuildClient.ResetForTest()
    resp = nil
    GuildClient.Sync(function(r) resp = r end)
    check("B 首次同步成功", resp and resp.ok == true)
    resp = nil
    GuildClient.Search(gid, function(r) resp = r end)
    check("按公会 ID 搜到公会", resp and resp.ok == true and GuildClient.search ~= nil
        and GuildClient.search.name == "测试公会", resp and resp.msg)
    resp = nil
    GuildClient.Apply(gid, "白露", function(r) resp = r end)
    check("B 提交入会申请", resp and resp.ok == true, resp and resp.msg)

    -- 5) A 同步 → 看到申请 → 同意
    As("1000001")
    resp = nil
    GuildClient.Sync(function(r) resp = r end)
    check("A 同步成功", resp and resp.ok == true)
    local g = GuildClient.guild
    check("A 看到 1 条入会申请", g and g.applies and #g.applies == 1,
        g and g.applies and #g.applies)
    local applicant = g and g.applies and g.applies[1]
    check("申请人是 B", applicant and applicant.uid == "2000002", applicant and applicant.uid)
    resp = nil
    GuildClient.Approve("2000002", function(r) resp = r end)
    check("A 同意申请", resp and resp.ok == true, resp and resp.msg)
    check("审批后申请列表清空", #GuildClient.guild.applies == 0)

    -- 6) B 再次同步 → 自动入会
    As("2000002")
    resp = nil
    GuildClient.Sync(function(r) resp = r end)
    check("B 同步后已入会", resp and resp.ok == true and GuildClient.guild ~= nil)
    check("B 看到公会名", GuildClient.guild and GuildClient.guild.name == "测试公会",
        GuildClient.guild and GuildClient.guild.name)
    check("B 是普通成员", GuildClient.MyRole() == "member" and not GuildClient.CanManage())

    -- 7) A 同步 → 成员数 2
    As("1000001")
    resp = nil
    GuildClient.Sync(function(r) resp = r end)
    check("A 看到成员数 2", GuildClient.guild and GuildClient.guild.memberCount == 2,
        GuildClient.guild and GuildClient.guild.memberCount)

    -- 8) B 退出 → A 同步后成员数 1
    As("2000002")
    resp = nil
    GuildClient.Leave("白露", function(r) resp = r end)
    check("B 退出公会", resp and resp.ok == true)
    check("B 本地公会已清空", GuildClient.guild == nil)
    As("1000001")
    resp = nil
    GuildClient.Sync(function(r) resp = r end)
    check("A 同步后成员数变回 1", GuildClient.guild and GuildClient.guild.memberCount == 1,
        GuildClient.guild and GuildClient.guild.memberCount)

    -- 9) 申请不存在的公会
    As("2000002")
    resp = nil
    GuildClient.Sync(function(r) resp = r end)
    resp = nil
    GuildClient.Apply("000000-0", "白露", function(r) resp = r end)
    check("申请不存在的公会失败", resp and resp.ok == false, resp and resp.msg)

    -- 10) 拒绝申请流程
    As("3000003")
    GuildClient.ResetForTest()
    GuildClient.Sync()
    GuildClient.Apply(gid, "青岚", function() end)
    As("1000001")
    GuildClient.Sync()
    GuildClient.Reject("3000003", function() end)
    As("3000003")
    resp = nil
    GuildClient.Sync(function(r) resp = r end)
    check("被拒绝后回到无公会且有提示", GuildClient.guild == nil and GuildClient.lastError ~= nil,
        GuildClient.lastError)

    print(string.format("[CloudGuild] 完成，失败 %d 项", fails))
    -- 退出
    pcall(function() engine:Exit() end)
end
