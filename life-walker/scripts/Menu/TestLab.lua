-- Menu/TestLab.lua — 由 Menu.lua 拆分而来（纯搬家，逻辑未改）
local M = {}

local Menu, Combat, Config, Run, S, Save, UI, Biomes

---@param d table
function M.Attach(d)
    Menu = d.Menu
    Combat = d.Combat
    Config = d.Config
    Run = d.Run
    S = d.S
    Save = d.Save
    UI = d.UI
    Biomes = d.Biomes
end

local TestToggle, StartTestRun, DrawTestLab, DrawResetConfirm

local TEST_GENERAL = {
    { "w_atk", "攻击 +15%" },
    { "w_as", "攻速 +12%" },
    { "b_crit", "暴击 +10%" },
    { "b_cdr", "冷却 -12%" },
    { "p_ls", "吸血 +18%" },
    { "w_sh", "护盾 +15%" },
}

local TEST_MONSTERS = {
    { "germ", "病菌" },
    { "spore", "孢子" },
    { "worm", "沙蠕" },
    { "mycel", "菌丝怪" },
    { "plague", "疫魔" },
    { "abscess", "脓肿" },
    { "golem", "石魔" },
    { "colossus", "巨像" },
}

TestToggle = function(id, x, y, w, h, label, active, fn, fontSize)
    UI.Button(id, x, y, w, h, label, fn, {
        fontSize = fontSize or 14,
        fill = active and { 48, 82, 70, 255 } or { 38, 34, 50, 255 },
        stroke = active and S.col.green or S.col.line,
    })
end

StartTestRun = function()
    local data = S.data
    local savedLevel = Save.ClassLevel(data)
    local loadout = Save.Loadout(data)
    local savedLoadout = { loadout[1], loadout[2], loadout[3] }
    Save.SetClassLevel(data, math.max(10, savedLevel))

    local skills = {}
    for _, sk in ipairs(Config.Skills) do
        if S.testSkills[sk.id] then skills[#skills + 1] = sk.id end
    end
    if #skills > 0 then
        for i = 1, 3 do loadout[i] = skills[i] or 0 end
    end

    Run.Start(math.max(1, math.min(20, S.testLevel or 1)), true)
    Save.SetClassLevel(data, savedLevel)
    for i = 1, 3 do loadout[i] = savedLoadout[i] end

    local p = S.run.player
    for id in pairs(S.testBuffs) do
        local b = Config.ClassBuffByID(id)
        local rarity = Config.ClassBuffRarity(id)
        if b and rarity then
            Run.GrantBuff(p, {
                id = b.id, name = b.name, desc = b.desc,
                mod = b.mod or {}, flag = b.flag or {},
                rarity = rarity, classBuff = true,
                price = Config.Rarity[rarity].price, color = Config.Rarity[rarity].color,
            })
        end
    end
    for id in pairs(S.testGeneral) do
        local b, rarity = Config.GeneralBuffByID(id)
        if b and rarity then
            Run.GrantBuff(p, {
                id = b.id, name = b.name, desc = b.desc, mod = b.mod,
                rarity = rarity, price = Config.Rarity[rarity].price,
                color = Config.Rarity[rarity].color,
            })
        end
    end

    local cs = Combat.Start(S.run, "standard", 1, S.testBiome or "forest")
    cs.testMode = true
    cs.waves = {}
    cs.waveIndex = 0
    cs.enemies = {}

    local spawned = 0
    for id, n in pairs(S.testMonsterCount) do
        if n and n > 0 then
            local kind = "minion"
            if id == "mycel" or id == "golem" then kind = "elite"
            elseif id == "plague" or id == "colossus" then kind = "boss" end
            for _ = 1, n do
                Combat.SpawnTestEnemy(cs, kind, id)
                spawned = spawned + 1
            end
        end
    end
    if spawned == 0 then
        for _ = 1, 3 do Combat.SpawnTestEnemy(cs, "minion", "germ") end
        spawned = 3
    end

    S.screen = "combat"
    S.test = false
    UI.SetToast(string.format("测试战斗：%d 条专属 / %d 条通用 / %d 只怪",
        (function() local n = 0 for _ in pairs(S.testBuffs) do n = n + 1 end return n end)(),
        (function() local n = 0 for _ in pairs(S.testGeneral) do n = n + 1 end return n end)(),
        spawned), 2.4)
end

DrawTestLab = function()
    local group = Config.ClassBuffs[Config.PlayerClass] or {}
    local rarities = { "white", "blue", "purple", "gold", "color" }
    ---@type table[]
    local list = {}
    for _, r in ipairs(rarities) do
        for _, b in ipairs(group[r] or {}) do
            list[#list + 1] = { b = b, rarity = r }
        end
    end
    local perPage = 28
    local pages = math.max(1, math.ceil(#list / perPage))
    S.testPage = math.min(pages, math.max(1, S.testPage))

    nvgBeginPath(S.ctx)
    nvgRect(S.ctx, 0, 0, Config.DESIGN_W, Config.DESIGN_H)
    nvgFillColor(S.ctx, nvgRGBA(0, 0, 0, 200))
    nvgFill(S.ctx)

    UI.Panel(90, 48, 1100, 624, 18, { 28, 24, 38, 252 }, S.col.line, 1)
    UI.Text(120, 66, 28, "测试模式", S.col.gold)
    UI.Text(120, 104, 13, "仅本地开发用：自选专属 / 通用强化、携带技能和怪物，直接进战斗。选择不会被存档记录。", S.col.dim)
    UI.Button("test_close", 1040, 74, 120, 40, "关闭", function()
        S.test = false
    end, { fontSize = 16 })

    -- 无尽模式：测试用强制解锁 + 直接进一层看地图
    local realUnlocked = (S.data.stageCleared or 0) >= Config.Endless.unlockStage
    local forced = S.data.devUnlockEndless == true
    TestToggle("test_endless_unlock", 250, 70, 210, 34,
        forced and "无尽：已解锁（测试）" or (realUnlocked and "无尽：已解锁" or "解锁无尽（测试）"),
        forced or realUnlocked, function()
            if realUnlocked then
                UI.SetToast("主线已通关第 " .. Config.Endless.unlockStage .. " 关，无尽模式已解锁", 2.0)
                return
            end
            local now = Save.SetDevEndlessUnlock(S.data, not forced)
            UI.SetToast(now and "已强制解锁无尽模式（测试）" or "已取消强制解锁", 1.8)
        end, 13)
    UI.Button("test_endless_go", 470, 70, 180, 34, "进入无尽（测试）", function()
        S.test = false
        Run.StartEndless()
    end, { fontSize = 13, fill = { 46, 42, 72, 255 }, stroke = S.col.purple })

    -- 测试路线：切换后立即写进存档，下次「开始测试」按该路线进局
    local testRoutes = Config.RoutesOf(Config.PlayerClass)
    if testRoutes then
        local cur = Save.Route(S.data)
        local rx = 660
        for _, rid in ipairs({ "A", "B" }) do
            local r = testRoutes[rid]
            if r then
                local on = (cur == rid)
                UI.Button("test_route_" .. rid, rx, 70, 78, 34, r.name, function()
                    if Save.Route(S.data) == rid then return end
                    Save.SetRoute(S.data, rid)
                    UI.SetToast("测试路线：" .. r.name, 1.8)
                end, {
                    fontSize = 13,
                    fill = on and { 40, 84, 96, 255 } or { 36, 32, 48, 255 },
                    stroke = on and S.col.cyan or S.col.line,
                })
                rx = rx + 82
            end
        end
    end

    -- 分页
    local page = S.testPage
    UI.Button("test_prev", 830, 70, 40, 32, "<", function()
        S.testPage = math.max(1, S.testPage - 1)
    end, { fontSize = 16 })
    UI.Text(880, 86, 14, page .. " / " .. pages, S.col.text,
        NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    UI.Button("test_next", 930, 70, 40, 32, ">", function()
        S.testPage = math.min(pages, S.testPage + 1)
    end, { fontSize = 16 })

    -- 专属强化 4 列 x 7 行（右侧留出详情面板）
    local start = (page - 1) * perPage + 1
    for i = start, math.min(#list, start + perPage - 1) do
        local entry = list[i]
        local idx = i - start
        local col = idx % 4
        local row = math.floor(idx / 4)
        local x = 120 + col * 162
        local y = 140 + row * 30
        local active = S.testBuffs[entry.b.id] == true
        -- 路线B 专属条目加个 B· 前缀，避免和路线A 的强化混在一起
        local tag = (type(entry.b.id) == "string" and entry.b.id:sub(1, 6) == "sw_rb_") and "B·" or ""
        TestToggle("tb_" .. entry.b.id, x, y, 152, 26,
            (active and "[x] " or "") .. tag .. entry.b.name, active, function()
                S.testBuffs[entry.b.id] = (not active) or nil
                S.testDetail = { kind = "class", id = entry.b.id }
            end, 13)
    end

    -- 右侧：效果详情
    UI.Panel(800, 140, 360, 400, 14, { 26, 22, 34, 255 }, S.col.line, 1)
    UI.Text(820, 156, 17, "效果详情", S.col.gold)
    local det = S.testDetail
    local detailShown = false
    if det and det.kind == "class" then
        local b = Config.ClassBuffByID(det.id)
        local rarityKey = Config.ClassBuffRarity(det.id)
        if b and rarityKey then
            local rc = Config.Rarity[rarityKey]
            UI.Text(820, 192, 20, b.name, rc.color)
            local routeTag = (type(b.id) == "string" and b.id:sub(1, 6) == "sw_rb_")
                and "　·　路线B 专属" or ""
            UI.Text(820, 222, 12, rc.name .. " · " .. Config.Class().name .. "专属" .. routeTag, S.col.dim)
            local need = Config.ClassBuffNeedText(b)
            UI.TextBox(820, 246, 320, 11,
                need and ("需要携带：" .. need) or "通用效果，不受携带技能限制",
                need and S.col.orange or S.col.dim)
            UI.TextBox(820, 276, 320, 12.5, b.desc or "", S.col.text)
            UI.Text(820, 366, 12,
                S.testBuffs[b.id] and "已勾选（再点一次取消）" or "未勾选",
                S.testBuffs[b.id] and S.col.green or S.col.dim)
            detailShown = true
        end
    elseif det and det.kind == "general" then
        local b, rarityKey = Config.GeneralBuffByID(det.id)
        if b and rarityKey then
            local rc = Config.Rarity[rarityKey]
            UI.Text(820, 192, 20, b.name, rc.color)
            UI.Text(820, 222, 12, rc.name .. " · 通用强化", S.col.dim)
            UI.TextBox(820, 252, 320, 12.5, b.desc or "", S.col.text)
            UI.Text(820, 366, 12,
                S.testGeneral[b.id] and "已勾选（再点一次取消）" or "未勾选",
                S.testGeneral[b.id] and S.col.green or S.col.dim)
            detailShown = true
        end
    end
    if not detailShown then
        UI.Text(820, 192, 13, "点击任意强化查看完整效果。", S.col.dim)
        UI.TextBox(820, 218, 320, 12,
            "状态：强化会立即写进角色属性；专属强化里的技能类条目需要携带对应技能才会生效。",
            S.col.dim)
    end
    local classN, generalN, monsterN = 0, 0, 0
    for _ in pairs(S.testBuffs) do classN = classN + 1 end
    for _ in pairs(S.testGeneral) do generalN = generalN + 1 end
    for _, n in pairs(S.testMonsterCount) do
        if n and n > 0 then monsterN = monsterN + n end
    end
    UI.Text(820, 478, 12, string.format("已选：专属 %d · 通用 %d · 怪物 %d", classN, generalN, monsterN),
        S.col.cyan)

    -- 通用强化
    UI.Text(120, 372, 15, "通用强化", S.col.cyan)
    for i, g in ipairs(TEST_GENERAL) do
        local x = 120 + (i - 1) * 112
        local active = S.testGeneral[g[1]] == true
        TestToggle("tg_" .. g[1], x, 366, 106, 30,
            (active and "[x] " or "") .. g[2]:gsub(" ", ""), active, function()
                S.testGeneral[g[1]] = (not active) or nil
                S.testDetail = { kind = "general", id = g[1] }
            end, 12)
    end

    -- 怪物：名称开关 + 数量步进
    UI.Text(120, 392, 15, "怪物（点名称开关，- / + 调数量）", S.col.cyan)
    for i, m in ipairs(TEST_MONSTERS) do
        local col = (i - 1) % 4
        local row = math.floor((i - 1) / 4)
        local x = 120 + col * 165
        local y = 410 + row * 62
        local count = S.testMonsterCount[m[1]] or 0
        local active = count > 0
        TestToggle("tm_" .. m[1], x, y, 150, 28,
            (active and "[x] " or "") .. m[2], active, function()
                if active then
                    S.testMonsterCount[m[1]] = 0
                else
                    S.testMonsterCount[m[1]] =
                        (m[1] == "mycel" or m[1] == "plague" or m[1] == "golem" or m[1] == "colossus") and 1 or 3
                end
            end, 13)
        UI.Button("tmm_" .. m[1], x, y + 32, 34, 26, "-", function()
            local v = S.testMonsterCount[m[1]] or 0
            S.testMonsterCount[m[1]] = math.max(0, v - 1)
        end, { fontSize = 16 })
        UI.Text(x + 75, y + 45, 15, tostring(count), active and S.col.text or S.col.dim,
            NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        UI.Button("tmp_" .. m[1], x + 116, y + 32, 34, 26, "+", function()
            local v = S.testMonsterCount[m[1]] or 0
            S.testMonsterCount[m[1]] = math.min(10, v + 1)
        end, { fontSize = 16 })
    end

    -- 携带技能（最多 3 个）
    UI.Text(120, 532, 15, "携带技能（最多 3 个，不选则用当前配置）", S.col.cyan)
    local selectedSkills = 0
    for _ in pairs(S.testSkills) do selectedSkills = selectedSkills + 1 end
    for i, sk in ipairs(Config.Skills) do
        local col = (i - 1) % 5
        local row = math.floor((i - 1) / 5)
        local x = 120 + col * 132
        local y = 552 + row * 32
        local active = S.testSkills[sk.id] == true
        TestToggle("ts_" .. sk.id, x, y, 124, 30,
            (active and "[x] " or "") .. sk.short, active, function()
                S.testSkillOrder = S.testSkillOrder or {}
                if active then
                    S.testSkills[sk.id] = nil
                    for k = #S.testSkillOrder, 1, -1 do
                        if S.testSkillOrder[k] == sk.id then table.remove(S.testSkillOrder, k) end
                    end
                else
                    -- 满 3 个时顶掉最早选的，保证每一次点击都有反馈
                    while selectedSkills >= 3 do
                        local oldest = table.remove(S.testSkillOrder, 1)
                        if not oldest then break end
                        S.testSkills[oldest] = nil
                        selectedSkills = selectedSkills - 1
                    end
                    S.testSkills[sk.id] = true
                    S.testSkillOrder[#S.testSkillOrder + 1] = sk.id
                    selectedSkills = selectedSkills + 1
                    UI.SetToast("已选中" .. sk.name .. string.format("（%d/3）", selectedSkills), 1.2)
                end
            end, 13)
    end

    -- 右下：批量操作 / 关卡等级 / 进入
    UI.Button("test_allpage", 800, 552, 170, 34, "全选本页", function()
        local last = math.min(#list, start + perPage - 1)
        for i = start, last do S.testBuffs[list[i].b.id] = true end
    end, { fontSize = 13 })
    UI.Button("test_clear", 980, 552, 170, 34, "清空选择", function()
        S.testBuffs = {}
        S.testGeneral = {}
        S.testSkills = {}
        S.testSkillOrder = {}
        S.testMonsterCount = {
            germ = 0, spore = 0, worm = 0, mycel = 0, plague = 0,
            abscess = 0, golem = 0, colossus = 0,
        }
        S.testDetail = nil
    end, { fontSize = 13 })
    -- 章节（环境地图）选择：点 ◂ ▸ 切换
    local biomeList = Biomes.List
    local bi = 1
    for i, b in ipairs(biomeList) do if b.id == (S.testBiome or "forest") then bi = i end end
    local function cycleBiome(delta)
        bi = ((bi - 1 + delta) % #biomeList) + 1
        S.testBiome = biomeList[bi].id
    end
    UI.Text(800, 562, 13, "章节", S.col.dim)
    UI.Button("test_biome_prev", 840, 552, 30, 30, "<", function() cycleBiome(-1) end, { fontSize = 16 })
    UI.Panel(874, 552, 190, 30, 8, S.col.panel2, S.col.line, 1)
    UI.Text(969, 567, 14, biomeList[bi].name, S.col.text, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    UI.Button("test_biome_next", 1068, 552, 30, 30, ">", function() cycleBiome(1) end, { fontSize = 16 })

    UI.Text(800, 604, 13, "怪物等级", S.col.dim)
    UI.Button("test_lv_minus", 880, 594, 36, 34, "-", function()
        S.testLevel = math.max(1, (S.testLevel or 1) - 1)
    end, { fontSize = 16 })
    UI.Panel(922, 594, 64, 34, 8, S.col.panel2, S.col.line, 1)
    UI.Text(954, 611, 15, "Lv." .. (S.testLevel or 1), S.col.text,
        NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    UI.Button("test_lv_plus", 990, 594, 36, 34, "+", function()
        S.testLevel = math.min(20, (S.testLevel or 1) + 1)
    end, { fontSize = 16 })
    local tl = math.max(1, math.min(20, S.testLevel or 1))
    local mhp, matk = Config.MonsterStats(tl, 1, "minion")
    UI.Text(1036, 594, 11, string.format("第 %d 关数值", tl), S.col.dim)
    UI.Text(1036, 610, 11, string.format("小兵 %d血/%d攻", mhp, matk), S.col.cyan)
    UI.Button("test_start", 800, 632, 350, 34, "进入测试战斗", StartTestRun, {
        fontSize = 16, accent = S.col.green,
        fill = { 40, 74, 52, 255 }, stroke = { 90, 150, 105, 255 },
    })
end

DrawResetConfirm = function()
    nvgBeginPath(S.ctx)
    nvgRect(S.ctx, 0, 0, Config.DESIGN_W, Config.DESIGN_H)
    nvgFillColor(S.ctx, nvgRGBA(0, 0, 0, 205))
    nvgFill(S.ctx)
    UI.Panel(420, 250, 440, 210, 16, { 32, 26, 36, 255 }, S.col.red, 2)
    UI.Text(640, 274, 24, "重置存档？", S.col.red, NVG_ALIGN_CENTER + NVG_ALIGN_TOP)
    UI.Text(640, 314, 13, "职业等级、精粹、金币、解锁关卡、", S.col.dim,
        NVG_ALIGN_CENTER + NVG_ALIGN_TOP)
    UI.Text(640, 334, 13, "连续健康天数和技能配置都会恢复到初始状态。", S.col.dim,
        NVG_ALIGN_CENTER + NVG_ALIGN_TOP)
    UI.Text(640, 372, 13, "此操作不可撤销。", S.col.dim, NVG_ALIGN_CENTER + NVG_ALIGN_TOP)
    UI.Button("reset_yes", 460, 394, 170, 44, "确认重置", function()
        Save.Reset(S.data)
        S.selectedLevel = 1
        S.confirmReset = false
        UI.SetToast("存档已重置：等级 1 / 金币 0 / 关卡 1", 2.6)
    end, { fontSize = 16, fill = { 76, 38, 42, 255 }, stroke = { 150, 80, 86, 255 } })
    UI.Button("reset_no", 650, 394, 170, 44, "取消", function()
        S.confirmReset = false
    end, { fontSize = 16 })
end

-- 导出
M.TEST_GENERAL = TEST_GENERAL
M.TEST_MONSTERS = TEST_MONSTERS
M.TestToggle = TestToggle
M.StartTestRun = StartTestRun
M.DrawTestLab = DrawTestLab
M.DrawResetConfirm = DrawResetConfirm

return M
