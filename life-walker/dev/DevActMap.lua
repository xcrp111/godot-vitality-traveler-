-- DevActMap.lua — 层间地图 / 局内节点图 / 机遇池 的回归测试（不参与正式构建）
--
-- 跑法（和别的 dev 脚本一样）：
--   UrhoXRuntime.exe dev/DevActMap.lua "-tapcode_dir=<项目根>" -tool_mode -graphicsheadless
--
-- 覆盖：
--   ① 幕结构（4 幕 × 5 关，幕边界对齐 Endless.unlockStage = 10）
--   ② 层卡三选一（模板 × 词条）的硬约束 + 难度预算
--   ③ 局内节点图（连通性 / 绕过精英的路线 / 机遇族数量 / 死胡同）
--   ④ 机遇池的预算上限（CAP）逐条断言
--   ⑤ 命运岔口的期望值与「大凶地板」
--   ⑥ 抽取分布与条件过滤
--   ⑦ 结算（代价 / 收益 / 门槛）

local Config = require "Config"
local ActMap = require "ActMap"
local Opportunity = require "Opportunity"

local fails = 0
local function check(name, cond, detail)
    if cond then
        print("[Act] OK   " .. name)
    else
        fails = fails + 1
        print("[Act] FAIL " .. name .. (detail ~= nil and (" — " .. tostring(detail)) or ""))
    end
end

local function near(a, b, eps)
    return math.abs((a or 0) - (b or 0)) <= (eps or 1e-6)
end

-- 固定种子：结果可复现，改坏了能一眼看出来是哪次抽卡坏
math.randomseed(20261107)

-- ---------------------------------------------------------------- ① 幕结构
local function TestActs()
    check("第 1 关在第一幕", ActMap.ActOfLevel(1).id == 1)
    check("第 5 关还在第一幕", ActMap.ActOfLevel(5).id == 1)
    check("第 6 关进第二幕", ActMap.ActOfLevel(6).id == 2)
    check("第 20 关在第四幕", ActMap.ActOfLevel(20).id == 4)

    check("第 5 关是幕末", ActMap.IsActEnd(5) == true)
    check("第 10 关是幕末", ActMap.IsActEnd(10) == true)
    check("第 6 关不是幕末", ActMap.IsActEnd(6) == false)

    -- 幕边界必须和「通关第 10 关解锁无尽」是同一个点，不然玩家会看到两套进度口径
    check("第 10 关 = 无尽解锁点", Config.Endless.unlockStage == 10 and ActMap.ActOfLevel(10).to == 10,
        Config.Endless.unlockStage)

    local p, total = ActMap.ActProgress(7)
    check("幕内进度 7 → 2/5", p == 2 and total == 5, tostring(p) .. "/" .. tostring(total))

    check("幕末有奖励", ActMap.ActEndReward(5) ~= nil)
    check("非幕末没有奖励", ActMap.ActEndReward(6) == nil)
    check("幕末奖励是正数",
        ActMap.ActEndReward(10).gold > 0 and ActMap.ActEndReward(10).exp > 0)
end

-- ---------------------------------------------------------------- ② 层卡
local function TestCards()
    local totalCards, safeCount, maxAbsRisk, totalRolls = 0, 0, 0, 0
    local sameLabelRolls, relativeLabelRolls = 0, 0
    local paretoPairs, paretoWorst, paretoRolls = 0, nil, 0
    local baseSilverSum, nowSilverSum, silverFixCards = 0, 0, 0
    local maxFixRatio = 1
    local minSilver, maxSilver = 1e9, 0
    for level = 1, 20 do
        for _ = 1, 10 do
            local cards = ActMap.RollCards(level)
            totalRolls = totalRolls + 1
            check("第 " .. level .. " 关出 3 张卡", #cards == 3, #cards)
            local tplSeen, modSeen, hasSafe = {}, {}, false
            local allOk = true
            for _, card in ipairs(cards) do
                totalCards = totalCards + 1
                if tplSeen[card.templateId] then
                    check("模板不重复（第 " .. level .. " 关）", false, card.templateId)
                    allOk = false
                end
                if modSeen[card.modId] then
                    check("词条不重复（第 " .. level .. " 关）", false, card.modId)
                    allOk = false
                end
                tplSeen[card.templateId] = true
                modSeen[card.modId] = true

                local ok, reason = Config.CheckMap(card.grid)
                if not ok then
                    check("层卡通过 CheckMap", false, card.id .. ": " .. tostring(reason))
                    allOk = false
                end
                if card.risk <= 0.02 then hasSafe = true; safeCount = safeCount + 1 end
                if math.abs(card.risk) > maxAbsRisk then maxAbsRisk = math.abs(card.risk) end
                if card.risk < -0.45 or card.risk > 0.45 then
                    -- 说明：低强度模板（轻战起步 / 双商补给线）在 15 关以后仍可能拉不到目标强度，
                    -- 格子数有限、每次升降一档的粒度也粗（这部分和 Config.NormalizeMap 一致），
                    -- 所以「偏简单」是允许的，真正不能出现的是「三张卡都偏难」。
                    if card.risk > 0.45 then
                        check("难度偏移不超过 +0.45", false, string.format("%s risk=%.3f", card.id, card.risk))
                        allOk = false
                    end
                end
                if card.risk < -0.60 then
                    check("难度偏移不低于 -0.60", false, string.format("%s risk=%.3f", card.id, card.risk))
                    allOk = false
                end
                if card.preview.silver < minSilver then minSilver = card.preview.silver end
                if card.preview.silver > maxSilver then maxSilver = card.preview.silver end
                if card.preview.combat < 3 then
                    check("战斗房至少 3 间", false, card.id)
                    allOk = false
                end
                if card.silverMul <= 0 then
                    check("银币系数为正", false, card.id)
                    allOk = false
                end
            end
            if allOk then check("第 " .. level .. " 关三张卡结构合法", true) end
            check("至少一张低风险卡（第 " .. level .. " 关）", hasSafe, nil)

            -- 三张卡必须真的不一样：难度都归一之后 risk 会收得很紧（每次只升/降一档，
            -- 所以差异用「收益」和「风险档」两个维度看。
            local loS, hiS = 1e9, -1e9
            for _, card in ipairs(cards) do
                if card.preview.silver < loS then loS = card.preview.silver end
                if card.preview.silver > hiS then hiS = card.preview.silver end
            end
            -- 三张卡必须真的不一样。M1 之后银币会向同强度的那张靠齐（那正是设计意图），
            -- 所以不能再用「收益差 >= 5%」卡——改成「不能有完全同质的两张卡」。
            local function SameCard(a, b)
                return math.abs(a.risk - b.risk) <= 1e-9 and a.preview.silver == b.preview.silver
            end
            check("三张卡不完全同质（第 " .. level .. " 关）",
                not (SameCard(cards[1], cards[2]) or SameCard(cards[1], cards[3]) or SameCard(cards[2], cards[3])),
                string.format("%d/%d/%d 银币", cards[1].preview.silver, cards[2].preview.silver,
                    cards[3].preview.silver))

            -- 回归护栏（2026-11-11 提交 dc86218）：三张卡的风险档不能全是同一个。
            -- 曾经第 20 关三张全「轻松」——归一阶梯最高只到混战，永远够不到
            -- MapTargetCost(20)=1.75，risk 恒为负。玩家在界面上看到的是三张一模一样的卡，
            -- 而当时 DevActMap 只断言结构合法，这种「看起来没问题」的退化它抓不到。
            -- B1（2026-11-11）：三张卡落在同档时，ActMap.BreakLabelCollapse 已按组内相对位置拆开；
            -- 所以这里可以断言「永远不全部同名」。带 labelRelative 的卡显示的档名是相对组内的，
            -- 不是绝对阈值档——所以卡面上的 risk 数字不能省。
            local label0 = cards[1].riskLabel
            local labelSame = true
            local relShift = 0
            for _, card in ipairs(cards) do
                if card.riskLabel ~= label0 then labelSame = false end
                if card.labelRelative then relShift = relShift + 1 end
            end
            if relShift > 0 then relativeLabelRolls = relativeLabelRolls + 1 end
            if labelSame then sameLabelRolls = sameLabelRolls + 1 end
            check("三张卡的风险档不全同名（第 " .. level .. " 关）", not labelSame,
                label0 .. " ×3")

            -- 帕累托（M1 后变成硬断言）：不该存在「既更难、又给得更少」的卡——
            -- 那种卡在三选一里永远没有选它的理由。2026-11-11 第 10 关就是：
            -- 两张都叫「轻松」，-0.30 那张 242 银币，被 -0.22 那张 281 银币完全支配。
            local dominantPairs = 0
            for i = 1, 3 do
                for j = 1, 3 do
                    if i ~= j then
                        local a, b = cards[i], cards[j]
                        if ActMap.IsDominated(a, b) then
                            dominantPairs = dominantPairs + 1
                            paretoWorst = paretoWorst or {
                                level = level,
                                desc = string.format("%s 比 %s 更难(%+.2f vs %+.2f)却少给 %d 银币",
                                    a.templateId, b.templateId, a.risk, b.risk,
                                    b.preview.silver - a.preview.silver),
                            }
                        end
                    end
                end
            end
            if dominantPairs > 0 then
                paretoRolls = paretoRolls + 1
                paretoPairs = paretoPairs + dominantPairs
            end
            check("三张卡都在帕累托前沿（第 " .. level .. " 关）", dominantPairs == 0,
                dominantPairs .. " 对 " .. string.format(
                    "risk=%+.3f/%+.3f/%+.3f silver=%d/%d/%d fix=%d/%d/%d",
                    cards[1].risk, cards[2].risk, cards[3].risk,
                    cards[1].preview.silver, cards[2].preview.silver, cards[3].preview.silver,
                    cards[1].silverFix or 0, cards[2].silverFix or 0, cards[3].silverFix or 0))

            -- M1 的代价：补偿不能把经济抬高太多（对比修前基準）
            for _, card in ipairs(cards) do
                baseSilverSum = baseSilverSum + (card.baseSilver or card.preview.silver)
                nowSilverSum = nowSilverSum + card.preview.silver
                if (card.silverFix or 0) > 0 then
                    silverFixCards = silverFixCards + 1
                    local base = card.baseSilver or card.preview.silver
                    local ratio = card.preview.silver / math.max(1, base)
                    if ratio > maxFixRatio then maxFixRatio = ratio end
                end
                local t = card.silverTier
                if not (t == 1 or t == 2 or t == 3) then
                    check("收益分档在 1~3（第 " .. level .. " 关）", false, tostring(t))
                end
            end
        end
    end
    print(string.format("[Act] 层卡：%d 张，其中低风险 %d 张（%.0f%%），最大 |risk|=%.3f，银币区间 %d~%d",
        totalCards, safeCount, safeCount / math.max(1, totalCards) * 100, maxAbsRisk, minSilver, maxSilver))
    print("[Act] 风险档：" .. sameLabelRolls .. "/" .. totalRolls .. " 次抽卡三张同名（B1 后应为 0）；"
        .. relativeLabelRolls .. " 次用到了组内相对档名")
    print("[Act] 帕累托：" .. paretoRolls .. "/" .. totalRolls .. " 次抽卡存在被支配的卡（共 "
        .. paretoPairs .. " 个卡-卡支配对）"
        .. (paretoWorst and ("；例：第 " .. paretoWorst.level .. " 关 " .. paretoWorst.desc) or ""))
    print(string.format("[Act] 收益修复（M1）：%d 张卡被补过银币；总量 %d -> %d（%+.1f%%），单张最大 %+.0f%%",
        silverFixCards, baseSilverSum, nowSilverSum,
        (nowSilverSum - baseSilverSum) / math.max(1, baseSilverSum) * 100,
        (maxFixRatio - 1) * 100))
    check("低风险卡占比合理（>=30%）", safeCount / math.max(1, totalCards) >= 0.30,
        safeCount .. "/" .. totalCards)

    -- 无尽等效关卡诊断（只打印，不断言）：无尽第 N 层 = 主线第 N+9 关。
    -- 用途：将来如果层卡也要进无尽，先看高关卡会不会退化成「三张全是轻松」。
    local infMin, infMax, infSame, infRolls = 1e9, -1e9, 0, 0
    local bestLevel, bestRisk = 0, -1e9
    local labelCount = {}
    local perLevel = {}
    for lv = 21, 60, 3 do
        local lvLo = 1e9
        for _ = 1, 3 do
            local cards = ActMap.RollCards(lv)
            infRolls = infRolls + 1
            local lo, hi = 1e9, -1e9
            local same = true
            for i, c in ipairs(cards) do
                if c.risk < lo then lo = c.risk end
                if c.risk > hi then hi = c.risk end
                if i > 1 and c.riskLabel ~= cards[1].riskLabel then same = false end
                labelCount[c.riskLabel] = (labelCount[c.riskLabel] or 0) + 1
            end
            if same then infSame = infSame + 1 end
            if lo < infMin then infMin = lo end
            if lo < lvLo then lvLo = lo end
            if hi > infMax then infMax = hi end
            if hi > bestRisk then bestRisk = hi; bestLevel = lv end
        end
        -- 每关取「三张卡里最低的 risk」，代表这一关玩家能选到的最难一张有多难
        perLevel[#perLevel + 1] = string.format("%d:%+.2f", lv, lvLo)
    end
    local parts = {}
    for _, name in ipairs({ "轻松", "常规", "吃紧", "险恶" }) do
        parts[#parts + 1] = name .. "=" .. tostring(labelCount[name] or 0)
    end
    print(string.format("[Act] 无尽等效关卡（21–60，各 3 次）：risk 区间 %+.2f ~ %+.2f；三张同档 %d/%d；档位分布 %s；最乐观的是第 %d 关，最高 risk 才 %+.2f",
        infMin, infMax, infSame, infRolls, table.concat(parts, " "), bestLevel, bestRisk))
    print("[Act] 逐关最低 risk（三张里最难的）：" .. table.concat(perLevel, " "))
end

-- ---------------------------------------------------------------- ③ 局内节点图
local function ReachableTo(grid, edges, tr, tc)
    local rows = #grid
    local function K(r, c) return r .. "," .. c end
    local seen = { [K(rows, 1)] = true }
    local q = { { rows, 1 } }
    local head = 1
    while head <= #q do
        local cur = q[head]; head = head + 1
        if cur[1] == tr and cur[2] == tc then return true end
        local list = edges[K(cur[1], cur[2])] or {}
        for _, nb in ipairs(list) do
            local k = K(nb[1], nb[2])
            if not seen[k] then
                seen[k] = true
                q[#q + 1] = nb
            end
        end
    end
    return false
end

local function TestLayers()
    local layers, deadEnds, withTwoSpecials, offMap, eventLeft = 0, 0, 0, 0, 0
    for level = 1, 20 do
        for _ = 1, 5 do
            local cards = ActMap.RollCards(level)
            local layer = ActMap.GenerateLayer(level, cards[1])
            layers = layers + 1

            local ok, reason = ActMap.CheckLayer(layer)
            check("第 " .. level .. " 关节点图合法", ok, reason)

            check("走得到 Boss", ActMap.HasPath(layer.grid, layer.edges, nil))
            check("有不经过精英房的路线",
                ActMap.HasPath(layer.grid, layer.edges, { elite = true, double = true }))

            local specialCount = 0
            for r = 1, layer.rows do
                for c = 1, layer.cols do
                    local t = layer.grid[r][c]
                    if ActMap.SPECIAL_KINDS[t] then
                        specialCount = specialCount + 1
                        check("机遇房从起点可达 " .. r .. "," .. c, ReachableTo(layer.grid, layer.edges, r, c))
                    end
                    -- 村落和命运牌桌已经不在看地图上了，出现就是漏改
                    if t == "village" or t == "chance" then
                        offMap = offMap + 1
                    end
                    -- 老的 event 房必须全部被改造成机遇房，否则和机遇房重复
                    if t == "event" then eventLeft = eventLeft + 1 end
                end
            end
            check("机遇房数量 = SPECIAL_ROOM_COUNT",
                specialCount == ActMap.SPECIAL_ROOM_COUNT, specialCount)
            if specialCount == 2 then withTwoSpecials = withTwoSpecials + 1 end

            local hasDeadEnd = false
            for _, s in ipairs(layer.specials) do
                if s.deadEnd then hasDeadEnd = true end
            end
            -- 死胡同必须只进不出：出口边空
            if hasDeadEnd then
                deadEnds = deadEnds + 1
                for _, s in ipairs(layer.specials) do
                    if s.deadEnd then
                        local k = s.r .. "," .. s.c
                        check("死胡同没有出口 " .. k, #(layer.edges[k] or {}) == 0)
                    end
                end
            end

            -- 边表不能越界
            local edgeOk = true
            for key, list in pairs(layer.edges) do
                for _, nb in ipairs(list) do
                    if nb[1] < 1 or nb[1] > layer.rows or nb[2] < 1 or nb[2] > layer.cols then
                        edgeOk = false
                    end
                end
            end
            check("边表不越界", edgeOk, key)
        end
    end
    print(string.format("[Act] 节点图：%d 张，死胡同 %d 张（%.0f%%），双机遇 %d 张",
        layers, deadEnds, deadEnds / math.max(1, layers) * 100, withTwoSpecials))
    check("地图上不再出现村落 / 命运岔口", offMap == 0, offMap)
    check("event 房全部改造成机遇房", eventLeft == 0, eventLeft)
    check("死胡同至少出现过", deadEnds >= 1, deadEnds)
end

-- ---------------------------------------------------------------- ④ 机遇池预算
local function TestBudget()
    local defs, options = 0, 0
    for _, def in ipairs(Opportunity.DEFS) do
        defs = defs + 1
        check("条目有 id 和标题（" .. tostring(def.id) .. "）", type(def.id) == "string" and def.title ~= nil)
        check("权重为正（" .. def.id .. "）", (def.weight or 0) > 0, def.weight)

        if def.roll then
            local total = 0
            local expected = 0
            for _, t in ipairs(def.roll) do
                total = total + t.p
                local gain = t.gain or {}
                local cost = t.cost or {}
                expected = expected + t.p * ((gain.silver or 0) - (cost.silver or 0))
                local ok, reason = Opportunity.WithinCap("chance", t.gain, t.cost)
                check("命运档位在预算内（" .. t.id .. "）", ok, reason)
                if t.lossHpPct then
                    check("命运扣血不超上限（" .. t.id .. "）", t.lossHpPct <= Opportunity.LOSS_HP_CAP)
                end            end
            check("命运概率归一（" .. def.id .. "）", near(total, 1.0, 1e-6), total)
            check("命运期望银币在 15~25 之间", expected >= 15 and expected <= 25,
                string.format("%.2f", expected))
            print(string.format("[Act] 命运牌桌：概率和 %.4f，期望银币 %.2f", total, expected))
        end

        if def.options then
            check("选项 >= 1（" .. def.id .. "）", #def.options >= 1, #def.options)
            if def.kind == "encounter" then
                check("不期而遇至少两个选项（" .. def.id .. "）", #def.options >= 2, #def.options)
                local hasCost = false
                for _, opt in ipairs(def.options) do
                    -- 代价可以是「花资源」，也可以是「把本层变难」（stepRisk），
                    -- 还可以藏在掷骰里（rollId 指向的牌桌有输面）
                    if opt.cost then hasCost = true end
                    if opt.gain and opt.gain.stepRisk then hasCost = true end
                    if opt.rollId then
                        local rd = Opportunity.DefByID(opt.rollId)
                        for _, tier in ipairs(rd and rd.roll or {}) do
                            if tier.cost then hasCost = true end
                        end
                    end
                end
                check("不期而遇至少一个选项带代价（" .. def.id .. "）", hasCost)
            end
            if def.kind == "village" or def.kind == "wish" then
                for _, opt in ipairs(def.options) do
                    check("无风险节点不应有代价（" .. def.id .. "）", opt.cost == nil)
                end
            end
            for _, opt in ipairs(def.options) do
                options = options + 1
                local ok, reason = Opportunity.WithinCap(def.kind, opt.gain, opt.cost)
                check("选项在预算内（" .. def.id .. " / " .. opt.label .. "）", ok, reason)
                if opt.rollId then
                    local rd = Opportunity.DefByID(opt.rollId)
                    check("rollId 指向真实牌桌（" .. def.id .. "）", rd ~= nil and rd.roll ~= nil)
                end
            end
        end

        -- 得偿所愿不允许给情报（只给方向）
        if def.kind == "wish" then
            for _, opt in ipairs(def.options) do
                check("得偿所愿不给情报（" .. def.id .. "）", not (opt.gain and opt.gain.intel))
            end
        end
    end
    print(string.format("[Act] 机遇池：%d 条，%d 个选项", defs, options))
    -- 房间期望银币实测：拿去和 docs/ACT_MAP.md 第 3 节手算的汇率对账，避免文档和代码漂移
    local kinds = { "light", "standard", "mixed", "elite", "double", "boss" }
    local parts = {}
    for _, k in ipairs(kinds) do
        parts[#parts + 1] = k .. "=" .. ActMap.RoomSilver(k)
    end
    print("[Act] 房间期望银币：" .. table.concat(parts, " "))
    check("四种节点都有条目",
        #Opportunity.ByKind.village > 0 and #Opportunity.ByKind.encounter > 0
        and #Opportunity.ByKind.wish > 0 and #Opportunity.ByKind.chance > 0)
end

-- ---------------------------------------------------------------- ⑤ 命运地板
local function TestChanceFloor()
    local ctx = Opportunity.MakeContext({
        level = 10,
        state = { silver = 100, hp = 20, maxHp = 100 },
        rand = function() return 0.05 end,   -- 强制掷出「大凶」
    })
    local tier = Opportunity.RollChance(ctx)
    check("残血时大凶降级为小凶", tier and tier.id == "bad", tier and tier.id)

    local ctx2 = Opportunity.MakeContext({
        level = 10,
        state = { silver = 100, hp = 90, maxHp = 100 },
        rand = function() return 0.05 end,
    })
    local tier2 = Opportunity.RollChance(ctx2)
    check("血量健康时仍是大凶", tier2 and tier2.id == "great_bad", tier2 and tier2.id)

    -- 银币不够赔：改成扣血，但扣血有上限
    local ctx3 = Opportunity.MakeContext({
        level = 10,
        state = { silver = 0, hp = 90, maxHp = 100 },
        rand = function() return 0.05 end,
    })
    local lines = Opportunity.Resolve(ctx3, { roll = Opportunity.DefByID("c_fate").roll }, 1)
    check("银币不足时改为扣血", ctx3.state.hp < 90, ctx3.state.hp)
    check("扣血不超过 15%（不能一份惩罚扣两次）", ctx3.state.hp >= 90 - 15 - 1e-6, ctx3.state.hp)
    check("扣血有文案", type(lines) == "table" and #lines > 0)
    check("银币不会被扣成负数", ctx3.state.silver == 0, ctx3.state.silver)
end

-- ---------------------------------------------------------------- ⑥ 抽取分布
local function TestOffers()
    -- 命运岔口前 5 关不出现
    local ctxLow = Opportunity.MakeContext({ level = 5 })
    check("第 5 关抽不到命运岔口", Opportunity.Offer(ctxLow, "chance") == nil)

    -- 满血时抽不到「尚有余温的营火」
    local ctxFull = Opportunity.MakeContext({ level = 10, state = { hp = 100, maxHp = 100 } })
    local sawHeal = false
    for _ = 1, 300 do
        local offer = Opportunity.Offer(ctxFull, "village")
        if offer and offer.id == "v_heal" then sawHeal = true end
    end
    check("满血时不刷营火村落", sawHeal == false)

    -- 得偿所愿：生/力/悟 常驻，「搏」第 6 关起出现，「财」第 8 关起出现
    local w1 = Opportunity.Offer(Opportunity.MakeContext({ level = 1 }), "wish")
    check("第 1 关得偿所愿是 3 个方向", w1 and #w1.options == 3, w1 and #w1.options)
    local w5 = Opportunity.Offer(Opportunity.MakeContext({ level = 5 }), "wish")
    check("第 5 关还没有「搏」", w5 and #w5.options == 3, w5 and #w5.options)
    local w6 = Opportunity.Offer(Opportunity.MakeContext({ level = 6 }), "wish")
    check("第 6 关出现「搏」", w6 and #w6.options == 4, w6 and #w6.options)
    local w8 = Opportunity.Offer(Opportunity.MakeContext({ level = 8 }), "wish")
    check("第 8 关得偿所愿是 5 个方向", w8 and #w8.options == 5, w8 and #w8.options)
    local hasRoll = false
    for _, opt in ipairs((w6 and w6.options) or {}) do
        if opt.rollId then hasRoll = true end
    end
    check("「搏」选项带 rollId", hasRoll)

    -- 分布：权重是否真的生效（±40% 相对误差）
    local counts, total = {}, 0
    local ctx = Opportunity.MakeContext({ level = 10 })
    for _ = 1, 2000 do
        local offer = Opportunity.Offer(ctx, "encounter")
        if offer then
            counts[offer.id] = (counts[offer.id] or 0) + 1
            total = total + 1
        end
    end
    check("不期而遇能抽到", total > 0, total)
    local expectedMap, expectedTotal = {}, 0
    for _, def in ipairs(Opportunity.ByKind.encounter) do
        if not def.beatOnly and (def.minLevel or 1) <= 10 then
            expectedMap[def.id] = def.weight
            expectedTotal = expectedTotal + def.weight
        end
    end
    for id, w in pairs(expectedMap) do
        local expect = w / expectedTotal * total
        local got = counts[id] or 0
        local ok = math.abs(got - expect) <= math.max(6, expect * 0.40)
        check("权重分布合理（" .. id .. "）", ok, string.format("got %d, expect %.1f", got, expect))
    end

    -- 记账人那三条是节拍专用的（beatOnly），绝不能从随机池里冒出来：
    -- 否则「第一次见面」会变成「隔两层又见一次」，系列感直接碎
    local strays = 0
    for _, def in ipairs(Opportunity.ByKind.encounter) do
        if def.beatOnly then strays = strays + (counts[def.id] or 0) end
    end
    check("节拍条目不进随机池", strays == 0, strays)

    -- 未知类型不应该炸
    local okCall = pcall(function() return Opportunity.Offer(ctx, "nope") end)
    check("未知类型安全返回", okCall)
end

-- ---------------------------------------------------------------- ⑦ 结算
local function TestResolve()
    -- 村落：白拿 15 银币
    local ctx = Opportunity.MakeContext({ level = 5, state = { silver = 0, hp = 50, maxHp = 50 } })
    local offer = { id = "v_coin", kind = "village", options = { { label = "开", gain = { silver = 15 }, enabled = true } } }
    local lines, ok = Opportunity.Resolve(ctx, offer, 1)
    check("村落结算成功", ok)
    check("村落 +15 银币", ctx.state.silver == 15, ctx.state.silver)
    check("村落有文案", #lines > 0)

    -- 不期而遇：割手换金
    local ctx2 = Opportunity.MakeContext({ level = 10, state = { silver = 0, hp = 60, maxHp = 100 } })
    local offer2 = {
        id = "e_blood", kind = "encounter",
        options = { { label = "割开手掌", cost = { hpPct = 0.30 }, gain = { buff = "gold" }, enabled = true } },
    }
    local _, ok2 = Opportunity.Resolve(ctx2, offer2, 1)
    check("割手结算成功", ok2)
    check("按最大生命扣血 30%", near(ctx2.state.hp, 30, 1e-6), ctx2.state.hp)
    check("拿到金色强化", #ctx2.log.buffs == 1 and ctx2.log.buffs[1] == "gold", ctx2.log.buffs[1])

    -- 付费选项：银币不够时不能选
    local ctx3 = Opportunity.MakeContext({ level = 10, state = { silver = 10 } })
    local offer3 = Opportunity.Offer(ctx3, "encounter")
    check("抽到不期而遇", offer3 ~= nil)
    local ctx4 = Opportunity.MakeContext({ level = 10, state = { silver = 100 } })
    local offer4 = { id = "e_peddler", kind = "encounter", options = { { label = "付 60 银币", cost = { silver = 60 }, gain = { buff = "purple" }, enabled = true } } }
    local _, ok4 = Opportunity.Resolve(ctx4, offer4, 1)
    check("付费结算成功", ok4)
    check("付费扣掉 60 银币", ctx4.state.silver == 40, ctx4.state.silver)

    local ctx5 = Opportunity.MakeContext({ level = 10, state = { silver = 20 } })
    local offer5 = { id = "e_peddler", kind = "encounter", options = { { label = "付 60 银币", cost = { silver = 60 }, gain = { buff = "purple" }, enabled = false } } }
    local _, ok5 = Opportunity.Resolve(ctx5, offer5, 1)
    check("银币不够时选项不可用", ok5 == false)

    -- 得偿所愿：选悟 → 经验
    local ctx6 = Opportunity.MakeContext({ level = 10, state = { silver = 0 } })
    local offer6 = { id = "w_wish", kind = "wish", options = { { label = "悟", gain = { exp = 25 }, enabled = true } } }
    local _, ok6 = Opportunity.Resolve(ctx6, offer6, 1)
    check("得偿所愿结算成功", ok6)
    check("经验 +25", ctx6.log.exp == 25, ctx6.log.exp)

    -- 回血不会超过上限
    local ctx7 = Opportunity.MakeContext({ level = 10, state = { hp = 95, maxHp = 100 } })
    local offer7 = { id = "w_life", kind = "wish", options = { { label = "生", gain = { healPct = 0.45 }, enabled = true } } }
    Opportunity.Resolve(ctx7, offer7, 1)
    check("回血不溢出", ctx7.state.hp == 100, ctx7.state.hp)

    -- 代价型难度提升必须能传到调用方（Run 要拿这个值叠 step）
    local ctx8 = Opportunity.MakeContext({ level = 10, state = { silver = 0 } })
    local offer8 = {
        id = "e_march", kind = "encounter",
        options = {
            { label = "翻过废墟", gain = { silver = 45, stepRisk = 1 }, enabled = true },
            { label = "排水沟", gain = { silver = 15 }, enabled = true },
        },
    }
    local _, ok8, eff8 = Opportunity.Resolve(ctx8, offer8, 1)
    check("翻废墟结算成功", ok8)
    check("stepRisk 传给调用方", eff8 and eff8.stepRisk == 1, eff8 and eff8.stepRisk)
    local _, _, eff9 = Opportunity.Resolve(ctx8, offer8, 2)
    check("保守选项没有 stepRisk", eff9 and eff9.stepRisk == 0, eff9 and eff9.stepRisk)

    -- 「搏」：这个选项本身就是一次掷骰
    local ctxW = Opportunity.MakeContext({ level = 10, state = { silver = 100 }, rand = function() return 0.95 end })
    local offerW = { id = "w_wish", kind = "wish", options = { { label = "搏", rollId = "c_fate", enabled = true } } }
    local linesW, okW = Opportunity.Resolve(ctxW, offerW, 1)
    check("「搏」结算成功", okW)
    check("「搏」有掷骰文案", type(linesW) == "table" and #linesW > 0)
    check("「搏」掷出大吉 +60", ctxW.state.silver == 160, ctxW.state.silver)

    -- 空 offer 不炸
    local okEmpty = pcall(function() return Opportunity.Resolve(ctx7, nil, 1) end)
    check("空 offer 安全返回", okEmpty)
end

-- ---------------------------------------------------------------- ⑧ 村落掉落（不占地图）
local function TestVillageDrop()
    local total, hits = 2000, 0
    local kinds = {}
    local ctx = Opportunity.MakeContext({ level = 10, state = { hp = 40, maxHp = 100 } })
    for _ = 1, total do
        local offer = Opportunity.RollVillageDrop(ctx)
        if offer then
            hits = hits + 1
            kinds[offer.kind] = true
        end
    end
    local rate = hits / total
    check("村落掉率约 12%", rate > 0.08 and rate < 0.16, string.format("%.3f", rate))
    check("村落只会掉 village 条目", kinds.village == true and kinds.encounter == nil)
    check("村落的 def 不在 MAP_KINDS 里",
        Opportunity.MAP_KIND_SET.village == nil and Opportunity.MAP_KIND_SET.chance == nil)

    local allFree = true
    for _ = 1, 300 do
        local offer = Opportunity.RollVillageDrop(ctx)
        if offer and offer.options then
            for _, opt in ipairs(offer.options) do
                if opt.cost then allFree = false end
            end
        end
    end
    check("村落永远不要代价", allFree)
    print(string.format("[Act] 村落掉落：%.1f%%（目标 12%%）", rate * 100))
end

-- ---------------------------------------------------------------- ⑨ 记账人节拍
-- 验收标准（写设计稿时就定了）：
--   第 3 层、摊牌层出现率 100%；非节拍层 0%；同一人不会连着两层；
--   节拍位置随总关数缩放，不写死；三条机遇的数值一分没动。
local function TestBeat()
    -- 1) 30 关：首现在第 3 层，且不是一开局就塞
    local ctx = Opportunity.MakeContext({ level = 2 })
    check("第 2 层还不到记账人", Opportunity.BeatOffer(ctx) == nil)
    ctx = Opportunity.MakeContext({ level = 3 })
    local first = Opportunity.BeatOffer(ctx)
    check("第 3 层必现半张脸的商人", first ~= nil and first.id == "e_peddler",
        first and first.id or "nil")
    check("首次出场的人还不认识你", first and first.text == Opportunity.DefByID("e_peddler").text)

    -- 2) 节拍不会在同一层反复放
    check("同一层不会重复放节拍", Opportunity.BeatOffer(ctx) == nil)

    -- 3) 200 局整条跑一遍：四个节拍都齐、顺序对、间隔够、不重放
    local N = 200
    local missing, outOfOrder, tooClose, dup = 0, 0, 0, 0
    local levelSum = { meet = 0, mid = 0, showdown = 0, echo = 0 }
    for _ = 1, N do
        local c = Opportunity.MakeContext({ level = 1 })
        local order = {}
        local seen = {}
        for lv = 1, 30 do
            c.level = lv
            local offer = Opportunity.BeatOffer(c)
            if offer then
                if seen[offer.id] then dup = dup + 1 end
                seen[offer.id] = lv
                order[#order + 1] = offer.id
            end
        end
        local want = { "e_peddler", "e_toll", "e_debt", "beat_echo" }
        for i = 1, 4 do
            if not seen[want[i]] then missing = missing + 1 end
        end
        for i = 2, #order do
            local a, b = seen[order[i - 1]], seen[order[i]]
            if b and a and b <= a then outOfOrder = outOfOrder + 1 end
        end
        if seen.e_peddler and seen.e_toll and (seen.e_toll - seen.e_peddler) < 3 then tooClose = tooClose + 1 end
        if seen.e_toll and seen.e_debt and (seen.e_debt - seen.e_toll) < 3 then tooClose = tooClose + 1 end
        levelSum.meet = levelSum.meet + (seen.e_peddler or 0)
        levelSum.mid = levelSum.mid + (seen.e_toll or 0)
        levelSum.showdown = levelSum.showdown + (seen.e_debt or 0)
        levelSum.echo = levelSum.echo + (seen.beat_echo or 0)
    end
    check("四个节拍一局内都会出现", missing == 0, missing)
    check("节拍顺序正确", outOfOrder == 0, outOfOrder)
    check("节拍不重复放", dup == 0, dup)
    check("节拍之间至少隔 3 层", tooClose == 0, tooClose)
    print(string.format("[Act] 记账人节拍平均层数：初见 %.1f / 中段 %.1f / 摊牌 %.1f / 回声 %.1f",
        levelSum.meet / N, levelSum.mid / N, levelSum.showdown / N, levelSum.echo / N))

    -- 4) 总关数变了，节拍跟着缩：主线以后加关卡不用改表
    local c12 = Opportunity.MakeContext({ level = 1, totalLevels = 12 })
    check("12 关时第 1 层不插节拍", Opportunity.BeatOffer(c12) == nil)
    c12.level = 2
    local o12 = Opportunity.BeatOffer(c12)
    check("12 关时首现提前到第 2 层", o12 ~= nil and o12.id == "e_peddler",
        o12 and o12.id or "nil")
    local c60 = Opportunity.MakeContext({ level = 5, totalLevels = 60 })
    check("60 关时第 5 层还不到记账人", Opportunity.BeatOffer(c60) == nil)

    -- 5) 不管哪一关，节拍卡都在预算内（文案改了、数值一个字没动）
    local cAll = Opportunity.MakeContext({ level = 10, state = { silver = 200, hp = 100, maxHp = 100, items = 2 } })
    for _, id in ipairs({ "e_peddler", "e_toll", "e_debt" }) do
        local o = Opportunity.Offer(cAll, "encounter", 0, id)
        check("节拍卡能指定抽出（" .. id .. "）", o ~= nil and #o.options >= 2)
        for _, opt in ipairs(o and o.options or {}) do
            local ok, reason = Opportunity.WithinCap("encounter", opt.gain, opt.cost)
            check("节拍卡选项在预算内（" .. id .. " / " .. tostring(opt.label) .. "）", ok, reason)
        end
    end

    -- 6) 数值没变：三条的银币等价与改动前逐项相等
    local expect = {
        e_peddler = 64 - 60,   -- 紫 64 换 60 银币
        e_toll = 115 - 40,     -- 金 115 换 40 银币（硬闯那条 15-20% 血另算）
        e_debt = 115 - 70,     -- 金 115 换 70 银币
    }
    for id, want in pairs(expect) do
        local def = Opportunity.DefByID(id)
        local got = Opportunity.SilverEquivalent(def.options[1].gain, def.options[1].cost)
        check("节拍卡数值未变（" .. id .. "）", math.abs(got - want) < 1e-6, string.format("got %.2f want %.2f", got, want))
    end

    -- 7) 记账真的被记住：付过 / 拒过，下一次开场白不一样
    local paid = Opportunity.MakeContext({ level = 3, state = { silver = 100, hp = 100, maxHp = 100 } })
    local meet = Opportunity.BeatOffer(paid)
    Opportunity.Resolve(paid, meet, 1)   -- 付钱
    check("付钱后记下 paid", Opportunity.MarkGet(paid, "jizhang") == "paid")
    local second
    for lv = 4, 20 do
        paid.level = lv
        second = Opportunity.BeatOffer(paid)
        if second then break end
    end
    check("第二次见面找到了", second ~= nil, second and second.id or "nil")
    check("第二次见面读到了 paid", Opportunity.MarkGet(paid, "jizhang") == "paid")
    check("第二次见面价格没变", second and second.options[1].cost.silver == 40)
    check("付过钱那次开场白和第一次不同",
        second and second.text ~= Opportunity.DefByID("e_toll").text)
    Opportunity.Resolve(paid, second, 2) -- 硬闯
    check("硬闯记为 refused", Opportunity.MarkGet(paid, "jizhang") == "refused")
    check("付过钱会被数着（回声卡要用）", Opportunity.MarkGet(paid, "jizhangPaid") == 1)

    -- 8) 回声卡是「只有一句人话」的卡，不能报「什么也没发生」
    local echo, beatCtx = nil, Opportunity.MakeContext({ level = 1 })
    for lv = 1, 30 do
        beatCtx.level = lv
        local o = Opportunity.BeatOffer(beatCtx)
        if o and o.id == "beat_echo" then echo = o end
    end
    check("回声卡会出现", echo ~= nil)
    if echo then
        local lines, ok = Opportunity.Resolve(beatCtx, echo, 1)
        check("回声卡选项可用", ok ~= false)
        check("回声卡说人话不说「什么也没发生」", lines and lines[1] ~= "什么也没发生。", lines and lines[1])
    end
end

-- ---------------------------------------------------------------- ⑩ 轴布局（预览用纯函数）
local function TestAxisLayout()
    local x0, x1 = 100, 1100
    local OPT = { minGap = 56, minSpan = 120 }

    -- 1) 差距大：首尾应该落到两端
    local p = ActMap.AxisLayout({ 231, 319, 654 }, x0, x1, OPT)
    check("轴布局：差距大时首尾靠边", math.abs(p[1] - x0) < 1e-6 and math.abs(p[3] - x1) < 1e-6,
        string.format("%.1f / %.1f", p[1], p[3]))
    check("轴布局：保序（小者在左）", p[1] < p[2] and p[2] < p[3],
        string.format("%.1f %.1f %.1f", p[1], p[2], p[3]))

    -- 2) 353/354/355：只差 1~2，必须排开且不能拉到整屏
    local q = ActMap.AxisLayout({ 353, 354, 355 }, x0, x1, OPT)
    local d12, d23 = q[2] - q[1], q[3] - q[2]
    check("轴布局：银币接近时仍然排开", d12 >= 56 - 1e-6 and d23 >= 56 - 1e-6,
        string.format("%.1f %.1f", d12, d23))
    check("轴布局：银币接近时不允许横跨整屏", (q[3] - q[1]) < (x1 - x0) * 0.6,
        string.format("span=%.1f", q[3] - q[1]))

    -- 3) 三张完全相同：不能重叠，也不能越界
    local r = ActMap.AxisLayout({ 300, 300, 300 }, x0, x1, OPT)
    check("轴布局：全相同也能分开", r[2] - r[1] >= 56 - 1e-6 and r[3] - r[2] >= 56 - 1e-6,
        string.format("%.1f %.1f %.1f", r[1], r[2], r[3]))
    check("轴布局：全相同时不越界", r[1] >= x0 - 1e-6 and r[3] <= x1 + 1e-6,
        string.format("%.1f ~ %.1f", r[1], r[3]))

    -- 4) 输入乱序也要按值定位（但返回值与输入同序）
    local s = ActMap.AxisLayout({ 654, 231, 319 }, x0, x1, OPT)
    check("轴布局：乱序输入按值定位", s[2] < s[3] and s[3] < s[1],
        string.format("%.1f %.1f %.1f", s[2], s[3], s[1]))

    -- 5) 长度不一：单张、两张都不炸
    check("轴布局：单张不炸", #ActMap.AxisLayout({ 5 }, x0, x1, OPT) == 1)
    local two = ActMap.AxisLayout({ 5, 6 }, x0, x1, OPT)
    check("轴布局：两张也能分开", two[2] - two[1] >= 56 - 1e-6, string.format("%.1f", two[2] - two[1]))
    check("轴布局：空输入返回空表", #ActMap.AxisLayout({}, x0, x1, OPT) == 0)
end

-- ---------------------------------------------------------------- 11 跨层回响
-- 「这张卡后面接谁」：每张卡必须带一条对下一层的明确后果，且不能有任何一张是纯赚。
-- 判档必须用绝对 risk，不能用组内相对档名（riskLabel 会被 BreakLabelCollapse 改）。
local function TestNextEcho()
    -- 1) 四个档各一条，id 不撞
    local ids = {}
    for label, id in pairs({ ["轻松"] = "rested", ["常规"] = "steady", ["吃紧"] = "stirred", ["险恶"] = "bloody" }) do
        local r = ActMap.NEXT_RULES[id]
        check("回响：" .. label .. " 档有规则", r ~= nil and r.name ~= nil and r.desc ~= nil, id)
        if r then
            check("回响：" .. label .. " 档 id 不重复", ids[r.id] == nil, r.id)
            ids[r.id] = true
            -- 常规是有意的零影响档，不要求它有代价；其余三档必须动到至少一把尺子
            if id ~= "steady" then
                check("回响：" .. label .. " 档有代价或有收益",
                    r.silverMul ~= 1.00 or r.stepPenalty ~= 0 or r.eliteBonus ~= 0, id)
            end
        end
    end

    -- 2) 常规档必须是零影响（它是基准，动了整张表就歪了）
    local s = ActMap.NextEffectOf({ risk = 0.0 })
    check("回响：常规档零影响", s.id == "steady" and s.silverMul == 1.00
        and s.stepPenalty == 0 and s.eliteBonus == 0, s.id)

    -- 3) 用绝对 risk 判档：故意把 riskLabel 写成组内相对档（模拟 BreakLabelCollapse 之后）
    local fake = { risk = -0.25, riskLabel = "吃紧", labelRelative = true }
    check("回响：按绝对 risk 判档，不看组内相对档名",
        ActMap.NextEffectOf(fake).id == "rested", ActMap.NextEffectOf(fake).id)

    -- 4) 稳定性扫描（2026-12-12 补）：回响只由绝对 risk 决定，
    --    带上组内相对档名也不能变，并且与卡上已经算好的 next 完全一致。
    local bad = nil
    for lv = 1, 20 do
        for _, c in ipairs(ActMap.RollCards(lv)) do
            local a = ActMap.NextEffectOf({ risk = c.risk }).id
            local b = ActMap.NextEffectOf({
                risk = c.risk, riskLabel = c.riskLabel, labelRelative = c.labelRelative,
            }).id
            if a ~= b or a ~= c.next.id then
                bad = string.format("lv%d(risk=%.3f label=%s rel=%s next=%s)",
                    lv, c.risk or 0, tostring(c.riskLabel), tostring(c.labelRelative), tostring(c.next.id))
            end
        end
    end
    check("回响只由绝对 risk 决定（扫 20 关）", bad == nil, bad)

    -- 5) 代价统计：三张卡都落在同一绝对档时，回响会全是「照常」。
    --    这不是错，但要知道它多常见——否则会以为这个机制一直没生效。
    local sameTier, totalLv = 0, 0
    for lv = 1, 20 do
        local cards = ActMap.RollCards(lv)
        totalLv = totalLv + 1
        local l0 = ActMap.RiskLabel(cards[1].risk)
        local allSame = true
        for _, c in ipairs(cards) do
            if ActMap.RiskLabel(c.risk) ~= l0 then allSame = false end
        end
        if allSame then sameTier = sameTier + 1 end
    end
    print(string.format("[Act] 回响：%d/%d 关的三张卡同一绝对档（那些关的回响会全是「照常」）",
        sameTier, totalLv))
    local fake2 = { risk = 0.40, riskLabel = "轻松", labelRelative = true }
    check("回响：险恶卡不会被相对档名洗成轻松",
        ActMap.NextEffectOf(fake2).id == "bloody", ActMap.NextEffectOf(fake2).id)

    -- 4) 返回的是新表：改它不污染规则表（否则一次调用就把全局改了）
    local e = ActMap.NextEffectOf({ risk = 0.2 })
    local before = ActMap.NEXT_RULES.stirred.silverMul
    e.silverMul = 99
    check("回响：返回副本，改它不污染规则表", ActMap.NEXT_RULES.stirred.silverMul == before,
        ActMap.NEXT_RULES.stirred.silverMul)

    -- 5) 数值都在区间里，且精英最多 +1（不能一口气把下一层变成巢窟）
    local band = ActMap.INHERIT_BOUNDS
    local bad = 0
    for _, id in ipairs({ "rested", "steady", "stirred", "bloody" }) do
        local inh = ActMap.InheritedOf({ risk = ({ rested = -0.3, steady = 0, stirred = 0.2, bloody = 0.5 })[id] })
        if inh.silverMul < band.silverMul[1] or inh.silverMul > band.silverMul[2]
            or inh.eliteBonus > band.eliteBonus[2] or inh.eliteBonus < band.eliteBonus[1]
            or math.abs(inh.stepPenalty) > band.stepPenalty[2] then
            bad = bad + 1
        end
    end
    check("回响：四档的传承值都在区间内", bad == 0, bad)

    -- 6) 夹紧真的起作用：手捏一份违规回响（旧存档 / 手调数据），仍然要把它夹回来
    local clamped = ActMap.InheritOfEffect({ silverMul = 3.0, stepPenalty = 9, eliteBonus = 4 })
    check("回响：超界的传承值被夹紧",
        clamped.silverMul <= band.silverMul[2] and math.abs(clamped.stepPenalty) <= band.stepPenalty[2]
        and clamped.eliteBonus <= band.eliteBonus[2],
        string.format("%.2f %d %d", clamped.silverMul, clamped.stepPenalty, clamped.eliteBonus))
    local empty = ActMap.InheritOfEffect(nil)
    check("回响：空数据退化成零影响",
        empty.silverMul == 1.00 and empty.stepPenalty == 0 and empty.eliteBonus == 0)

    -- 7) 真抽卡：200 次里每张卡都带 next，且卡面文案能和 risk 对上
    local N, missing, mismatch, seenIdx = 200, 0, 0, {}
    for _ = 1, N do
        local cards = ActMap.RollCards(math.random(1, 20))
        for _, c in ipairs(cards) do
            if not c.next or not c.next.id then
                missing = missing + 1
            else
                seenIdx[c.next.id] = true
                -- 卡面写的后果必须等于「按它现在的 risk 重新算一遍」
                if c.next.id ~= ActMap.NextEffectOf(c).id then mismatch = mismatch + 1 end
            end
        end
    end
    check("回响：200 次抽卡每张卡都有 next", missing == 0, missing)
    check("回响：卡面后果与自身 risk 一致", mismatch == 0, mismatch)

    -- 8) 四档的后果不能重叠：两个名字同一个后果，玩家读不出区别
    local sig, dup = {}, 0
    for _, id in ipairs({ "rested", "steady", "stirred", "bloody" }) do
        local r = ActMap.NEXT_RULES[id]
        local key = string.format("%.2f/%d/%d", r.silverMul, r.stepPenalty, r.eliteBonus)
        if sig[key] then dup = dup + 1 end
        sig[key] = id
    end
    check("回响：四档后果互不重叠", dup == 0, dup)

    -- 9) 文案能直接用：一行、带箭头、不为空
    local line = ActMap.NextEffectLine({ risk = 0.2 })
    check("回响：卡面文案成形", type(line) == "string" and #line > 8 and line:find("→", 1, true) == 1
        and not line:find("nil", 1, true), line)

    -- 10) 观测：200 次抽卡里四档是否都能出（出不了说明阀值和实际 risk 分布脱节了）
    print(string.format("[Act] 回响档位分布（200 次抽卡）：轻松 %s / 常规 %s / 吃紧 %s / 险恶 %s",
        seenIdx.rested and "有" or "无", seenIdx.steady and "有" or "无",
        seenIdx.stirred and "有" or "无", seenIdx.bloody and "有" or "无"))
    check("回响：至少常见三档都出现过",
        (seenIdx.rested and 1 or 0) + (seenIdx.steady and 1 or 0) + (seenIdx.stirred and 1 or 0) >= 3)
end

-- ---------------------------------------------------------------- 入口
-- 引擎里跑的时候日志是逐行落盘的，加一组进度标记，卡住时能一眼看出是哪组
-- ---------------------------------------------------------------- 跳层机遇（effects.nextElite）
-- 机遇系统第一次能改「下一层」。这里只测通道与上限：真正的消费方是 Run（还没接）。
local function TestNextOpportunity()
    local ctx = Opportunity.MakeContext({ level = 8, state = { silver = 100, hp = 100, maxHp = 100 } })

    local _, ok, eff = Opportunity.ApplySpec(ctx, { cost = { nextElite = 1 } })
    check("代价里的 nextElite 能落进 effects", ok and eff.nextElite == 1, eff and tostring(eff.nextElite))

    local _, ok2, eff2 = Opportunity.ApplySpec(ctx, { gain = { nextElite = 1, silver = 10 } })
    check("收益里的 nextElite 也能落进 effects", ok2 and eff2.nextElite == 1, eff2 and tostring(eff2.nextElite))

    -- 上限：只有不期而遇能改下一层，且一次最多 +1
    check("村落不允许改下一层", not Opportunity.WithinCap("village", { nextElite = 1 }))
    check("不期而遇可改下一层 1 档", (Opportunity.WithinCap("encounter", { nextElite = 1 })))
    check("不期而遇不能一次改 2 档", not Opportunity.WithinCap("encounter", { nextElite = 2 }))
    check("代价侧也不能超过 1 档", not Opportunity.WithinCap("encounter", nil, { nextElite = 2 }))

    -- 真条目：e_torch 的「拔走火把」必须同时过 CAP 与代价位
    local torch = Opportunity.DefByID("e_torch")
    check("e_torch 存在", torch ~= nil)
    if torch then
        local opt = torch.options[1]
        check("e_torch 用代价位写 nextElite", opt.cost ~= nil and opt.cost.nextElite == 1)
        local pass, reason = Opportunity.WithinCap(torch.kind, opt.gain, opt.cost)
        check("e_torch 在预算内", pass, reason)
    end
end

-- ---------------------------------------------------------------- 抽取体检（2026-12-13）
-- 目的：31 条里有没有「几乎抽不到」或「过于频繁」的条目。
-- 不算新功能，只把分布打印出来 + 两条护栏；权重一个都不改（改权重是数值决定，要用户拍板）。
local function TestDrawHealth()
    -- 固定种子的 LCG：每次跑出来同一批数字，报告可复现
    local seed = 20261213
    local function rnd()
        seed = (1103515245 * seed + 12345) % 2147483648
        return seed / 2147483648
    end

    local N = 2000
    local counts, beatLeak = {}, nil

    local ctx = Opportunity.MakeContext({
        level = 20, rand = rnd, state = { silver = 100, hp = 80, maxHp = 100 },
    })
    for _ = 1, N do
        local off = Opportunity.Offer(ctx, "encounter")
        if off then
            counts[off.id] = (counts[off.id] or 0) + 1
            if off.beat then beatLeak = off.id end
        end
    end

    -- 理论份额：同样条件（lv20）下的 weight 占比
    local total, usable = 0, {}
    for _, d in ipairs(Opportunity.ByKind.encounter or {}) do
        if not d.beatOnly and (d.minLevel or 1) <= 20 then
            usable[#usable + 1] = d
            total = total + (d.weight or 1)
        end
    end

    local worst, worstId = 0, nil
    for _, d in ipairs(usable) do
        local exp = (d.weight or 1) / total * N
        local got = counts[d.id] or 0
        local dev = (got - exp) / exp
        if math.abs(dev) > math.abs(worst) then worst, worstId = dev, d.id end
        print(string.format("[Act] 体检 %-11s w=%-3d 预期 %6.1f 实际 %4d 偏差 %+5.1f%%",
            d.id, d.weight or 1, exp, got, dev * 100))
    end

    check("体检：随机抽取不会放出节拍条目", beatLeak == nil, beatLeak)
    local missing = nil
    for _, d in ipairs(usable) do
        if (counts[d.id] or 0) == 0 then missing = d.id end
    end
    check("体检：lv20 每条至少出现一次", missing == nil, missing)
    check("体检：最大偏差不超过 30%（样本 2000）", math.abs(worst) <= 0.30,
        string.format("%s %+.1f%%", tostring(worstId), worst * 100))

    -- 村落与得偿所愿也扫一遍（它们不走地图节点，但同样是抽取）
    for _, kind in ipairs({ "village", "wish" }) do
        local seen, n = {}, 0
        local c2 = Opportunity.MakeContext({
            level = 20, rand = rnd, state = { silver = 100, hp = 80, maxHp = 100 },
        })
        for _ = 1, N do
            local off = Opportunity.Offer(c2, kind)
            if off then seen[off.id] = (seen[off.id] or 0) + 1; n = n + 1 end
        end
        local un, cnt = nil, 0
        local pool = Opportunity.ByKind[kind] or {}
        for _, d in ipairs(pool) do
            -- 带 cond 的条目是条件触发的（例：v_heal 只在血量 ≤70% 才出），
            -- 当前 ctx 不满足就不出——不算缺陷，不参与「每条至少出现一次」
            if not d.beatOnly and not d.cond and (d.minLevel or 1) <= 20 then
                cnt = cnt + 1
                if not seen[d.id] then un = d.id end
            end
        end
        check(string.format("体检：%s 每条无条件的至少出现一次（共 %d 条）", kind, cnt), un == nil, un)
        check(string.format("体检：%s 每次都能抽到条目", kind), n == N, tostring(n))
    end

    -- 前期可用条目数：数字低不低，看每层能用几条（太少就是「前四层只能反复碰到同样两张」）
    local parts = {}
    for lv = 1, 20 do
        local ne, nv = 0, 0
        for _, d in ipairs(Opportunity.ByKind.encounter or {}) do
            if not d.beatOnly and (d.minLevel or 1) <= lv then ne = ne + 1 end
        end
        for _, d in ipairs(Opportunity.ByKind.village or {}) do
            if (d.minLevel or 1) <= lv then nv = nv + 1 end
        end
        parts[#parts + 1] = string.format("%d:%d/%d", lv, ne, nv)
    end
    print("[Act] 可用条目（层:不适而遇/村落） " .. table.concat(parts, "  "))
end

-- ---------------------------------------------------------------- 机遇偏向（层卡 → 本层池子，2026-12-14）
-- 只测三件事：无 bias 时分布不变、有 bias 时「有代价的条目」占比上升、
-- 且偏向后**没有条目被压死**（每条仍会出现）。
local function TestBias()
    local function draw(n, bias)
        local seed = 777
        local function rnd()
            seed = (1103515245 * seed + 12345) % 2147483648
            return seed / 2147483648
        end
        local ctx = Opportunity.MakeContext({
            level = 20, rand = rnd, bias = bias,
            state = { silver = 100, hp = 80, maxHp = 100 },
        })
        local severe, mild, total = 0, 0, 0
        local seen = {}
        for _ = 1, n do
            local off = Opportunity.Offer(ctx, "encounter")
            if off then
                total = total + 1
                seen[off.id] = true
                local d = Opportunity.DefByID(off.id)
                if d and Opportunity.IsSevereEntry(d) then severe = severe + 1 else mild = mild + 1 end
            end
        end
        return severe / total, seen
    end

    local baseSevere = draw(2000, nil)
    local stirredSevere = draw(2000, Opportunity.BiasOfTier("吃紧"))
    local restedSevere = draw(2000, Opportunity.BiasOfTier("轻松"))

    check("偏向：常规档不给 bias", Opportunity.BiasOfTier("常规") == nil)
    check("偏向：险恶比吃紧更偏",
        Opportunity.BiasOfTier("险恶").severe > Opportunity.BiasOfTier("吃紧").severe)
    check(string.format("偏向：吃紧档「重口条目」占比上升（%0.1f%% → %0.1f%%）",
        baseSevere * 100, stirredSevere * 100), stirredSevere - baseSevere >= 0.05)
    check(string.format("偏向：轻松档「重口条目」占比下降（%0.1f%% → %0.1f%%）",
        baseSevere * 100, restedSevere * 100), baseSevere - restedSevere >= 0.05)

    -- 偏向后仍然每条都能出现（不能把「温和」的那半边压死）
    local _, seenStirred = draw(2000, Opportunity.BiasOfTier("吃紧"))
    local missing = nil
    for _, d in ipairs(Opportunity.ByKind.encounter or {}) do
        if not d.beatOnly and not d.cond and (d.minLevel or 1) <= 20 and not seenStirred[d.id] then
            missing = d.id
        end
    end
    check("偏向：吃紧档下仍无条目被压死", missing == nil, missing)
end

-- ---------------------------------------------------------------- 双向链路（2026-12-15）
-- 两个方向必须共用同一把尺（绝对风险档）：
--   向下：卡 → 下一层的回响（银币倍率 / 倍率 / 精英房）
--   向内：卡 → 本层的机遇池偏向（重口条目权重）
-- 这里只断言「两边对同一张卡永远说一致的话」，不重新实现任何规则。
local function TestTwoWayLink()
    local riskOf = { ["轻松"] = -0.30, ["常规"] = 0.00, ["吃紧"] = 0.20, ["险恶"] = 0.40 }
    local nextOf = { ["轻松"] = "rested", ["常规"] = "steady", ["吃紧"] = "stirred", ["险恶"] = "bloody" }

    for _, label in ipairs({ "轻松", "常规", "吃紧", "险恶" }) do
        local risk = riskOf[label]
        local nx = ActMap.NextEffectOf({ risk = risk })
        local bias = Opportunity.BiasOfTier(ActMap.RiskLabel(risk))
        check("双向：" .. label .. " 对应回响正确", nx.id == nextOf[label], nx.id)
        if label == "常规" then
            check("双向：常规档两边都不动", bias == nil and nx.eliteBonus == 0 and nx.silverMul == 1.00)
        else
            local severe = bias and bias.severe or 1
            local harsher = (label == "吃紧" or label == "险恶")
            check("双向：" .. label .. " 两个方向同向",
                (harsher and severe > 1 and nx.eliteBonus >= 1)
                or (not harsher and severe < 1 and nx.silverMul < 1.00),
                string.format("severe=%.2f elite=%s mul=%.2f", severe, tostring(nx.eliteBonus), nx.silverMul))
        end
    end

    -- 扫 20 关的真实卡：每张卡的 bias 与 next 必须同时存在，且方向不打架
    local clash = nil
    for lv = 1, 20 do
        for _, c in ipairs(ActMap.RollCards(lv)) do
            local label = ActMap.RiskLabel(c.risk or 0)
            local bias = Opportunity.BiasOfTier(label)
            local nx = c.next
            if not nx then clash = string.format("lv%d %s 无 next", lv, tostring(c.id)) end
            if bias and nx then
                local harsher = (label == "吃紧" or label == "险恶")
                if harsher and nx.eliteBonus < 1 then clash = string.format("lv%d %s 偏向更重但下一层没变重", lv, tostring(c.id)) end
                if label == "轻松" and nx.silverMul >= 1 then clash = string.format("lv%d %s 偏向更轻但下一层没变轻", lv, tostring(c.id)) end
            end
        end
    end
    check("双向：20 关扫描无冲突（同档两边同向）", clash == nil, clash)
end

-- ---------------------------------------------------------------- 精英落点（2026-12-28）
-- 层卡回响把 standard 换成 elite 时现在随机挑格；以前从右下往左上扫描，常挨着起点。
local function TestEliteDrop()
    local grid = {}
    for r = 1, 4 do
        grid[r] = {}
        for c = 1, 4 do grid[r][c] = "standard" end
    end
    grid[4][1] = "start"
    local exclude = { [4] = { [1] = true } }

    local p1 = ActMap.PickRandomCells(grid, "standard", 1, exclude)
    check("落点：取 1 格", #p1 == 1)
    check("落点：不选起点", not (p1[1] and p1[1].r == 4 and p1[1].c == 1))

    local p2 = ActMap.PickRandomCells(grid, "standard", 2, exclude)
    check("落点：取 2 格且不重复", #p2 == 2 and not (p2[1].r == p2[2].r and p2[1].c == p2[2].c))

    local pBig = ActMap.PickRandomCells(grid, "standard", 99, exclude)
    check("落点：要得比候选多就全拿（16 格去起点 = 15）", #pBig == 15, tostring(#pBig))

    -- 真的随机：不同种子应该落在不同格（不是永远同一格）
    local seen, kinds = {}, 0
    for i = 1, 40 do
        local s = i * 7919
        local rnd = function() s = (s * 16807) % 2147483647; return s / 2147483647 end
        local p = ActMap.PickRandomCells(grid, "standard", 1, exclude, rnd)
        local k = p[1].r * 10 + p[1].c
        if not seen[k] then seen[k] = true; kinds = kinds + 1 end
    end
    check("落点：不同种子会落在不同格（40 次至少 5 个不同格）", kinds >= 5, tostring(kinds))
end

-- ---------------------------------------------------------------- 记账人第三选项（2026-12-30）
-- 红线：第三选项只给节拍三条；普通条目仍严格 ≤2（w_wish 是设计好的五个方向）。
local function TestThirdOption()
    local defs = { e_peddler = 3, e_toll = 3, e_debt = 3 }
    for id, n in pairs(defs) do
        local d = Opportunity.DefByID(id)
        check("第三选项：" .. id .. " 有三个选项", d ~= nil and #d.options == n, d and tostring(#d.options))
    end

    -- 普通条目（非节拍）除了 w_wish 都不超过 2 个选项
    local bad = nil
    for _, d in ipairs(Opportunity.DEFS) do
        if not d.beatOnly and d.id ~= "w_wish" and d.options and #d.options > 2 then bad = d.id end
    end
    check("第三选项：普通条目仍 ≤2 选项（除 w_wish）", bad == nil, bad)

    local function optCount(id, marks)
        local ctx = Opportunity.MakeContext({
            level = 20,
            state = { silver = 100, hp = 80, maxHp = 100, marks = marks or {} },
        })
        local off = Opportunity.Offer(ctx, "encounter", 0, id)
        return off and #off.options or -1
    end

    check("第三选项：e_toll 没记过时只有 2 个", optCount("e_toll", {}) == 2, tostring(optCount("e_toll", {})))
    check("第三选项：e_toll 记过时 3 个", optCount("e_toll", { jizhang = "paid" }) == 3,
        tostring(optCount("e_toll", { jizhang = "paid" })))
    check("第三选项：e_debt 上次拒绝时 2 个", optCount("e_debt", { jizhang = "refused" }) == 2)
    check("第三选项：e_debt 上次付过时 3 个", optCount("e_debt", { jizhang = "paid" }) == 3)
    check("第三选项：e_debt 上次赊账时 3 个", optCount("e_debt", { jizhang = "owed" }) == 3)
    check("第三选项：e_peddler 首次也有 3 个（问名字）", optCount("e_peddler", {}) == 3)
end

local GROUPS = {
    { "幕结构", TestActs },
    { "层卡", TestCards },
    { "节点图", TestLayers },
    { "机遇池预算", TestBudget },
    { "命运地板", TestChanceFloor },
    { "抽取分布", TestOffers },
    { "结算", TestResolve },
    { "村落掉落", TestVillageDrop },
    { "记账人节拍", TestBeat },
    { "轴布局", TestAxisLayout },
    { "跨层回响", TestNextEcho },
    { "跳层机遇", TestNextOpportunity },
    { "抽取体检", TestDrawHealth },
    { "机遇偏向", TestBias },
    { "双向链路", TestTwoWayLink },
    { "精英落点", TestEliteDrop },
    { "第三选项", TestThirdOption },
}

function Start()
    print("========== DevActMap ==========")
    for _, g in ipairs(GROUPS) do
        local t0 = os.clock and os.clock() or 0
        print("[Act] ---- " .. g[1] .. " 开始 ----")
        g[2]()
        local t1 = os.clock and os.clock() or 0
        print(string.format("[Act] ---- %s 结束 (%.2fs) ----", g[1], t1 - t0))
    end
    print(string.format("[Act] done, failures = %d", fails))
end

function Update()
end
