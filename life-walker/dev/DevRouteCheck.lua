-- DevRouteCheck.lua — 校验职业路线配置：A/B 强化池过滤是否符合预期
local Config = require "Config"
local Save = require "Save"
local S = require "State"

function Start()
    S.data = Save.Load()
    for _, cid in ipairs({ "swordsman", "spearman", "ranger", "mage" }) do
        Config.SetClass(cid)
        local routes = Config.RoutesOf(cid)
        if not routes then
            print("[ROUTE] " .. cid .. " 无路线配置")
        else
            print(string.format("[ROUTE] %s A=%s B=%s", cid, routes.A.name, routes.B.name))
            local inA, inB = 0, 0
            local rbA, rbB = 0, 0
            for _, list in pairs(Config.ClassBuffs[cid]) do
                for _, b in ipairs(list) do
                    local a = Config.BuffInRoute(b, "A")
                    local bb = Config.BuffInRoute(b, "B")
                    if a then inA = inA + 1 end
                    if bb then inB = inB + 1 end
                    if b.id:find("_rb_") then
                        if a then rbA = rbA + 1 end
                        if bb then rbB = rbB + 1 end
                    end
                end
            end
            print(string.format("    A池=%d B池=%d B专属进A=%d B专属进B=%d", inA, inB, rbA, rbB))
            if rbA > 0 then print("    !! A 路线出现了 B 专属") end
            if inB == 0 then print("    !! B 路线池为空") end
        end
    end
    Config.SetClass("swordsman")
end
