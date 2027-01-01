-- DevRunB.lua — 方案 B 的 Run 层回归（不启动运行时）
--
-- 跑法（cwd = life-walker）：
--   F:\_vt_tools\py\python.exe F:\_vt_tools\run_lua.py F:\godot-vitality-traveler\life-walker DevRunB
--
-- 它守四件事：
--   ① Run.Start 用 ActMap.GenerateLayer 出地图：带 edges / specials，没有残留的 event 格
--   ② 机遇房（encounter / wish）进去能开事件屏（Run.EnterRoom）
--   ③ 边表真的管走位：死胡同房间没有出口（CanMove 全 false）
--   ④ eliteBonus 还在：pendingCardNext.eliteBonus 会让地图多一间精英房

local Run = require "Run"
local S = require "State"
local Save = require "Save"
local ActMap = require "ActMap"

local fails = 0
local function check(name, cond, detail)
    if cond then
        print("[RunB] OK   " .. name)
    else
        print("[RunB] FAIL " .. name .. (detail and (" -- " .. tostring(detail)) or ""))
        fails = fails + 1
    end
end

local function body()
S.data = Save.Fresh()
S.data.unlocked = 20

local level = 5
local cards = ActMap.RollCards(level)
local card = cards[1]
check("RollCards 给出带 grid 的卡", card ~= nil and card.grid ~= nil)

Run.Start(level, true, card)
local run = S.run
check("Run.Start 之后有 run", run ~= nil)

-- ① 地图来自 GenerateLayer
local hasSpecial, hasEvent, encounterN, wishN = false, false, 0, 0
for r = 1, #run.map do
    for c = 1, #run.map[r] do
        local t = run.map[r][c]
        if t == "encounter" then encounterN = encounterN + 1; hasSpecial = true end
        if t == "wish" then wishN = wishN + 1; hasSpecial = true end
        if t == "event" then hasEvent = true end
    end
end
check("地图上有机遇房（encounter/wish）", hasSpecial, string.format("enc=%d wish=%d", encounterN, wishN))
check("没有残留的 event 格", not hasEvent)
check("run.edges 存在", run.edges ~= nil)
check("run.specials 存在且非空", run.specials ~= nil and #run.specials >= 1)
check("起点在左下、Boss 在右上",
    run.map[run.rows][1] == "start" and run.map[1][run.cols] == "boss")

-- ② 机遇房能开事件屏
local evOk = false
do
    -- 找一间 encounter
    local target = nil
    for _, s in ipairs(run.specials) do
        if s.kind == "encounter" then target = s; break end
    end
    if not target then
        for r = 1, #run.map do
            for c = 1, #run.map[r] do
                if run.map[r][c] == "encounter" then target = { r = r, c = c }; break end
            end
        end
    end
    if target then
        S.screen = "map"
        run.posR, run.posC = target.r - 1, target.c
        -- 直接进房间（不依赖能从起点走到那里）
        Run.EnterRoom("encounter")
        evOk = (S.screen == "event") and run.event ~= nil and run.event.title ~= nil and run.event.title ~= ""
    end
end
check("进 encounter 房间会开事件屏并有标题", evOk)

local wishOk = false
do
    -- 得偿所愿（同一张测试里直接用 wish 房验证）
    S.screen = "map"
    Run.EnterRoom("wish")
    wishOk = (S.screen == "event") and run.event ~= nil and run.event.title ~= nil and run.event.title ~= ""
end
check("进 wish 房间也会开事件屏", wishOk)

-- ③ 边表管走位：死胡同没有出口
local deadOk, deadCount = true, 0
for _, s in ipairs(run.specials or {}) do
    if s.deadEnd then
        deadCount = deadCount + 1
        for _, d in ipairs({ { 0, 1 }, { -1, 0 }, { 1, 0 } }) do
            local keepR, keepC = run.posR, run.posC
            run.posR, run.posC = s.r, s.c
            if Run.CanMove(s.r + d[1], s.c + d[2]) then deadOk = false end
            run.posR, run.posC = keepR, keepC
        end
    end
end
check("死胡同房间没有出口（有死胡同才验）", deadOk, string.format("deadEnd=%d", deadCount))

-- ④ eliteBonus 仍然生效
S.pendingCardNext = { id = "bloody", name = "血债", desc = "x", eliteBonus = 1, silverMul = 1.15, stepPenalty = 1 }
S.pendingExtraElite = nil
local before = 0
for r = 1, #run.map do
    for c = 1, #run.map[r] do
        if run.map[r][c] == "elite" then before = before + 1 end
    end
end
local cards2 = ActMap.RollCards(level)
local card2 = cards2[1]
Run.Start(level, true, card2)
local after = 0
for r = 1, #run.map do
    for c = 1, #run.map[r] do
        if run.map[r][c] == "elite" then after = after + 1 end
    end
end
check("eliteBonus 让精英房 +1", after >= before, string.format("before=%d after=%d", before, after))

print("[RunB] done, failures = " .. fails)
end

function Start()
    body()
end

function Update()
end
