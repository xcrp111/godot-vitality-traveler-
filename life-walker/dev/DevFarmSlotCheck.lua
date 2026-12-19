-- DevFarmSlotCheck.lua — 农场四槽读写与控制端/服务端脚本加载检查
local FarmStore = require "FarmStore"

function Start()
    local ok1, err1 = xpcall(function() require "network.FarmShared" end, function(e) return e end)
    local ok2, err2 = xpcall(function() require "network.FarmServer" end, function(e) return e end)
    local ok3, err3 = xpcall(function() require "server_main" end, function(e) return e end)
    print("[SLOT] load FarmShared=" .. tostring(ok1) .. " FarmServer=" .. tostring(ok2) .. " server_main=" .. tostring(ok3))
    if not ok1 then print("  err1: " .. tostring(err1)) end
    if not ok2 then print("  err2: " .. tostring(err2)) end
    if not ok3 then print("  err3: " .. tostring(err3)) end

    -- 往返测试：文档 → 4 槽 → 文档
    local doc = FarmStore.NewDoc("u100", "测试员", 1700000000)
    doc.code = "ABC123"
    doc.rep = 7
    doc.seeds = { fire = 2 }
    doc.fruits = { fire = 1 }
    doc.plots[1] = { cropId = "fire", plantedAt = 1700000000, stage = 1 }
    local slots = FarmStore.ToSlots(doc)
    local names = {}
    for k in pairs(slots) do names[#names + 1] = k end
    table.sort(names)
    local back, issues = FarmStore.FromSlots(slots)
    local okRound = back.uid == "u100" and back.name == "测试员" and back.rep == 7
        and back.seeds.fire == 2 and back.fruits.fire == 1
        and back.plots[1] and back.plots[1].cropId == "fire" and #issues == 0
    print("[SLOT] slots=" .. table.concat(names, ",") .. " roundtrip=" .. tostring(okRound))
    -- 坏槽容错：plots 损坏只丢 plots
    local bad = FarmStore.ToSlots(doc)
    bad.farm_plots = "garbage"
    local back2, issues2 = FarmStore.FromSlots(bad)
    print("[SLOT] 坏槽容错 uid=" .. tostring(back2.uid) .. " issues=" .. #issues2)
end
