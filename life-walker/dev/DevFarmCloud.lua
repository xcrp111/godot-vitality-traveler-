-- DevFarmCloud.lua — 服务端云变量轮询回归：请求 → 回包（含 seq 配对）
-- 这个测试覆盖「客户端写 farm_req、服务端 Poll 读出来并写 farm_resp」的完整链路。
local FarmShared = require "network.FarmShared"
local FarmServer = require "network.FarmServer"

local fails = 0
local function check(name, cond, detail)
    if cond then
        print("[Cloud] OK   " .. name)
    else
        fails = fails + 1
        print("[Cloud] FAIL " .. name .. (detail and (" — " .. tostring(detail)) or ""))
    end
end

local UID = "123456"
local req = FarmShared.Encode({
    seq = 7,
    event = FarmShared.EVENTS.SYNC,
    payload = { name = "测试" },
})

local respRaw = nil
local docWrites = 0

_G.serverCloud = {
    Get = function(_, uid, key, cb)
        local values = {}
        if key == "farm_req" then values[key] = req end
        -- farm_doc 之类返回空，模拟首次登录
        if cb and cb.ok then cb.ok(values) end
    end,
    Set = function(_, uid, key, value)
        if key == "farm_resp" then respRaw = value end
        if key == "farm_doc" then docWrites = docWrites + 1 end
    end,
}
_G.SERVER_PLAYER_AUTH_INFOS = { [UID] = true }

FarmServer.Reset()
-- Poll 每 30 次 tick 真正轮询一次；多跑几轮确保触发
for _ = 1, 65 do FarmServer.Poll() end

check("服务端写出了 farm_resp", respRaw ~= nil)

local resp = respRaw and FarmShared.Decode(respRaw) or nil
check("回包能解码", type(resp) == "table", type(resp))
if type(resp) == "table" then
    check("seq 与请求配对", resp.seq == 7, resp.seq)
    check("event 是 FarmSync", resp.event == FarmShared.EVENTS.SYNC, resp.event)
    check("payload 带 ok", type(resp.payload) == "table" and resp.payload.ok == true,
        resp.payload and tostring(resp.payload.ok))
    check("payload 带 uid", type(resp.payload) == "table" and tostring(resp.payload.uid) == UID,
        resp.payload and tostring(resp.payload.uid))
    check("payload 带好友码", type(resp.payload) == "table" and type(resp.payload.code) == "string"
        and #resp.payload.code > 0, resp.payload and tostring(resp.payload.code))
end

-- 同一个 seq 不重复处理（避免重复回包刷屏）
respRaw = nil
for _ = 1, 35 do FarmServer.Poll() end
check("重复请求不会重复回包", respRaw == nil)

-- 新 seq 能继续处理
req = FarmShared.Encode({ seq = 8, event = FarmShared.EVENTS.SYNC, payload = {} })
for _ = 1, 35 do FarmServer.Poll() end
check("新序号可以继续同步", respRaw ~= nil)

print(string.format("[Cloud] done, failures = %d", fails))
