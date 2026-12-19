-- NetDiag.lua — 联机状态自检（排查「联机进入后仍是单机」用）
--
-- 只读：不发送任何请求，只把当前连接/同步状态汇总成一行，方便截图或贴回来。
local S = require "State"

local NetDiag = {}

local function safe(fn, fallback)
    local ok, v = pcall(fn)
    if ok and v ~= nil then return v end
    return fallback
end

---@return table
function NetDiag.Collect()
    local out = {}
    -- 1) 引擎侧连接
    local hasNetwork = network ~= nil
    out.hasNetwork = hasNetwork
    local conn = nil
    if hasNetwork and network.GetServerConnection then
        conn = safe(function() return network:GetServerConnection() end, nil)
    end
    out.conn = conn ~= nil
    out.serverMode = safe(IsServerMode, false) == true

    -- 2) 云端可用性
    out.clientCloud = clientCloud ~= nil
    out.serverCloud = serverCloud ~= nil

    -- 3) 农场同步层
    local okF, FarmClient = pcall(require, "network.FarmClient")
    if okF and FarmClient then
        out.farmOnline = FarmClient.online == true
        out.farmCloudMode = FarmClient.cloudMode == true
        out.farmUid = FarmClient.uid
        out.farmCode = FarmClient.code
        out.farmError = FarmClient.lastError
        out.farmRespSeq = FarmClient.lastRespSeq
        out.farmDiagErr = FarmClient.serverDiagErr
        local diag = FarmClient.serverDiag
        if type(diag) == "table" then
            out.serverDiag = string.format("boot=%s online=%s poll=%s",
                tostring(diag.boot), tostring(diag.online), tostring(diag.polls))
        elseif diag ~= nil then
            out.serverDiag = tostring(diag)
        end
    end
    out.farmTries = S.farmNetTries
    out.reqSeq = FarmClient.lastReq and FarmClient.lastReq.seq
    out.reqEcho = FarmClient.lastReq and FarmClient.lastReq.echo
    out.pongAt = FarmClient.lastPongAt
    out.pingAt = FarmClient.lastPingAt
    out.pongOnline = FarmClient.lastPong and FarmClient.lastPong.online
    out.pingOk = FarmClient.lastPingOk

    -- 4) 公会同步层
    local okG, GuildClient = pcall(require, "network.GuildClient")
    if okG and GuildClient then
        out.guildStatus = GuildClient.status
        out.guildOnline = GuildClient.online == true
        out.guildSynced = GuildClient.synced == true
        out.guildError = GuildClient.lastError
        out.guildBoot = GuildClient.serverBoot
    end

    -- 5) 身份
    out.userId = safe(GetUserId, nil)
    return out
end

--- 一行文本（给 Toast / 日志用）
function NetDiag.Text()
    local d = NetDiag.Collect()
    return string.format(
        "连接=%s 服务端模式=%s | 农场: 在线=%s 云端=%s tries=%s err=%s | 公会: %s 在线=%s 同步=%s | uid=%s",
        tostring(d.conn), tostring(d.serverMode),
        tostring(d.farmOnline), tostring(d.farmCloudMode), tostring(d.farmTries),
        tostring(d.farmError or "-"),
        tostring(d.guildStatus), tostring(d.guildOnline), tostring(d.guildSynced),
        tostring(d.userId or "-"))
end

return NetDiag
