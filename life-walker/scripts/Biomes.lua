-- Biomes.lua — 环境章节（素材包地图）注册表
-- 每个群系一份房间数据：props = 可随机摆放的障碍定义，normal/elite/boss/event/shop = 各房间碰撞与刷怪点
local M = {}

local function load(id, path)
    local ok, data = pcall(require, path)
    if not ok or type(data) ~= "table" then return nil end
    data.dir = data.dir or ("image/map/" .. id)
    return data
end

M.List = {
    { id = "forest", name = "原始森林", data = load("forest", "ForestRooms") },
    { id = "snow",   name = "冰雪雪原", data = load("snow", "Rooms.Snow") },
    { id = "ash",    name = "岩浆火山", data = load("ash", "Rooms.Ash") },
    { id = "desert", name = "荒芜沙漠", data = load("desert", "Rooms.Desert") },
    { id = "swamp",  name = "剧毒沼泽", data = load("swamp", "Rooms.Swamp") },
    { id = "coast",  name = "海岸浅滩", data = load("coast", "Rooms.Coast") },
}

M.Default = "forest"

---@param id string|nil
---@return table|nil 群系数据（带 dir 字段）
function M.Get(id)
    for _, b in ipairs(M.List) do
        if b.id == (id or M.Default) and b.data then return b.data end
    end
    for _, b in ipairs(M.List) do
        if b.data then return b.data end
    end
    return nil
end

---@param id string|nil
---@return string
function M.Name(id)
    for _, b in ipairs(M.List) do
        if b.id == (id or M.Default) then return b.name end
    end
    return "原始森林"
end

return M
