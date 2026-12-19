-- CloudGuild.lua — 公会云端存储（纯 clientCloud + 排行榜公告板，不依赖服务端）
--
-- 平台约束：多人服务端脚本没有帧循环、收不到客户端自定义远程事件，
-- 所以 GuildServer / 云变量轮询那套跑不起来（见 docs/云端社交方案-交接-2026-12-06.md）。
-- 这里照 CloudFarm 的做法改成纯客户端云变量：
--   · 每个人把自己的公会成员文档写到自己的 guild_doc
--   · clientCloud:SetInt("guild_board", 1) 把自己挂到公共榜单上，别人拉榜即可看到
--   · 公会文档 = 会长的 guild_doc（含 meta 等级/经验）；成员文档只记 gid / role
--   · 申请加入：申请者在自己文档里写 app = 目标 gid；会长拉榜看到后写 dec[uid]="ok"/"no"
--   · 申请者下次同步读到会长的决定后，把自己的 gid 填上，成为正式成员
--
-- 本文件只做数据搬运，不含任何 UI。

local CloudGuild = {}

CloudGuild.DOC_KEY = "guild_doc"      -- 自己的公会成员文档
CloudGuild.BOARD_KEY = "guild_board"  -- 榜单排序用（iscores 恒为 1）
CloudGuild.SCHEMA = 1

--- 当前环境能不能用云端（未登录 / clientCloud 未注入时为 false）
function CloudGuild.Available()
    return clientCloud ~= nil
        and clientCloud.Set ~= nil
        and clientCloud.Get ~= nil
        and clientCloud.GetRankList ~= nil
end

--- 我的 user_id（字符串）；拿不到返回 nil
function CloudGuild.MyUid()
    local uid = nil
    if GetUserId then
        local ok, v = pcall(GetUserId)
        if ok and v ~= nil then uid = v end
    end
    if uid == nil and clientCloud then
        local ok, v = pcall(function() return clientCloud.userId end)
        if ok then uid = v end
    end
    if uid == nil then return nil end
    if type(uid) == "number" then
        return string.format("%.0f", uid)
    end
    return tostring(uid)
end

local function decodeDoc(raw)
    if type(raw) == "string" then
        local ok, decoded = pcall(function() return cjson.decode(raw) end)
        if ok and type(decoded) == "table" then return decoded end
        return nil
    end
    if type(raw) == "table" then return raw end
    return nil
end

--- 读自己的公会文档
---@param cb fun(doc:table|nil, err:string|nil)
function CloudGuild.FetchMine(cb)
    cb = cb or function() end
    if not CloudGuild.Available() then cb(nil, "云变量未就绪"); return end
    local okCall, errCall = pcall(function()
        clientCloud:Get(CloudGuild.DOC_KEY, {
            ok = function(values)
                cb(decodeDoc(values and values[CloudGuild.DOC_KEY]))
            end,
            error = function(code, reason)
                cb(nil, "读取失败 " .. tostring(code) .. " " .. tostring(reason))
            end,
        })
    end)
    if not okCall then cb(nil, "调用异常 " .. tostring(errCall)) end
end

--- 发布自己的公会文档：先写文档，再把自己挂上榜单
---@param doc table
---@param cb fun(ok:boolean, err:string|nil)
function CloudGuild.Publish(doc, cb)
    cb = cb or function() end
    if not CloudGuild.Available() then cb(false, "云变量未就绪"); return end
    local okCall, errCall = pcall(function()
        clientCloud:Set(CloudGuild.DOC_KEY, doc, {
            ok = function()
                clientCloud:SetInt(CloudGuild.BOARD_KEY, 1, {
                    ok = function()
                        CloudGuild.lastPublishAt = os.time()
                        CloudGuild.lastError = nil
                        CloudGuild.InvalidateBoard()
                        cb(true)
                    end,
                    error = function(code, reason)
                        CloudGuild.lastError = "榜单写入失败 " .. tostring(code) .. " " .. tostring(reason)
                        cb(false, CloudGuild.lastError)
                    end,
                })
            end,
            error = function(code, reason)
                CloudGuild.lastError = "文档写入失败 " .. tostring(code) .. " " .. tostring(reason)
                cb(false, CloudGuild.lastError)
            end,
        })
    end)
    if not okCall then cb(false, "调用异常 " .. tostring(errCall)) end
end

--- 拉榜单：返回 { {userId=, doc=}, ... }
---@param count number
---@param cb fun(list:table[]|nil, err:string|nil)
function CloudGuild.FetchBoard(count, cb)
    cb = cb or function() end
    if not CloudGuild.Available() then cb(nil, "云变量未就绪"); return end
    count = count or 50
    local okCall, errCall = pcall(function()
        clientCloud:GetRankList(CloudGuild.BOARD_KEY, 0, count, {
            ok = function(rankList)
                local out = {}
                for _, item in ipairs(rankList or {}) do
                    local doc = item.score and item.score[CloudGuild.DOC_KEY] or nil
                    out[#out + 1] = { userId = tostring(item.userId), doc = decodeDoc(doc) }
                end
                cb(out)
            end,
            error = function(code, reason)
                cb(nil, "拉榜失败 " .. tostring(code) .. " " .. tostring(reason))
            end,
        }, CloudGuild.DOC_KEY)
    end)
    if not okCall then cb(nil, "调用异常 " .. tostring(errCall)) end
end

--- 带缓存的榜单（短时间重复打开公会界面不用反复拉）
local boardCache_ = { at = 0, list = nil }

---@param force boolean
---@param cb fun(list:table[]|nil, err:string|nil)
function CloudGuild.Board(force, cb)
    cb = cb or function() end
    if not force and boardCache_.list and (os.time() - boardCache_.at) < 10 then
        cb(boardCache_.list)
        return
    end
    CloudGuild.FetchBoard(100, function(list, err)
        if list then
            boardCache_ = { at = os.time(), list = list }
        end
        cb(list, err)
    end)
end

function CloudGuild.InvalidateBoard()
    boardCache_ = { at = 0, list = nil }
end

--- 从榜单里找某个 gid 的公会文档（优先会长文档）
function CloudGuild.FindGuildDoc(list, gid)
    gid = tostring(gid or "")
    if gid == "" then return nil end
    local any = nil
    for _, item in ipairs(list or {}) do
        local d = item.doc
        if type(d) == "table" and tostring(d.gid or "") == gid then
            if d.role == "owner" then return d, item.userId end
            if not any then any = d end
        end
    end
    return any, any and tostring(any.uid or "") or nil
end

return CloudGuild
