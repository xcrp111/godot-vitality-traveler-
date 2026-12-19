-- Menu/Compendium.lua — 由 Menu.lua 拆分而来（纯搬家，逻辑未改）
local M = {}

local Menu, Config, Pet, PetData, S, UI

---@param d table
function M.Attach(d)
    Menu = d.Menu
    Config = d.Config
    Pet = d.Pet
    PetData = d.PetData
    S = d.S
    UI = d.UI
end

local CompendiumMonsters, CompendiumBuffs, CompendiumSkills, CompendiumStatusSpear, CompendiumStatusRanger, CompendiumStatusMage, CompendiumStatus, CompendiumClassBuffs, CompendiumPets, DrawCompendium

local KIND_NAMES = { minion = "小兵", elite = "精英", boss = "Boss" }

CompendiumMonsters = function()
    UI.Text(130, 196, 12,
        "小兵 HP = 25 × (1 + (N - 1) × 0.2)^1.4，ATK = 5 + (N - 1) × 0.9；精英 ×3.5 HP / ×1.8 ATK；Boss ×8 HP / ×2.5 ATK。带「第 7 关起」标记的怪物从第 7 关开始进入正常房间，也可以在测试模式直接选择。",
        S.col.dim)
    for i, m in ipairs(Config.Monsters) do
        local col = (i - 1) % 2
        local row = math.floor((i - 1) / 2)
        local x = 130 + col * 520
        local y = 224 + row * 110
        UI.Circle(x + 12, y + 12, 8, m.color)
        UI.Text(x + 32, y, 18, m.name, S.col.text)
        local kindText = KIND_NAMES[m.kind] or m.kind
        if m.lateGame then kindText = kindText .. " · 第 7 关起" end
        UI.Text(x + 180, y + 3, 13, kindText, m.lateGame and S.col.orange or S.col.dim)
        UI.TextBox(x + 32, y + 28, 450, 12, m.codex or m.desc, S.col.dim)
    end
end

CompendiumBuffs = function()
    UI.Text(130, 196, 12,
        "通用强化池。出现权重：白 35% / 蓝 30% / 紫 22% / 金 10%；" ..
        Config.Class().name .. "专属强化见「" .. Config.Class().name .. "专属」页。",
        S.col.dim)

    ---@type string[][]
    local columns = {
        { "white", "blue" },
        { "purple", "gold" },
    }
    ---@type number[]
    local colX = { 140, 670 }
    for ci = 1, 2 do
        local x = colX[ci] or 140
        local y = 228
        for _, rarity in ipairs(columns[ci] or {}) do
            local rc = Config.Rarity[rarity]
            UI.Text(x, y, 14, rc.name .. " · " .. rc.price .. " 金币", rc.color)
            y = y + 26
            for _, b in ipairs(Config.Buffs[rarity]) do
                UI.Text(x + 8, y, 12, b.name, rc.color)
                UI.Text(x + 138, y, 12, b.desc, S.col.dim)
                y = y + 22
            end
            y = y + 6
        end
    end
end

CompendiumSkills = function()
    local class = Config.Class()
    UI.Text(130, 196, 12,
        class.name .. " · " .. #Config.Skills .. " 个技能，出战携带 3 个；按等级解锁，10 级前全部解锁。",
        S.col.dim)
    for i, sk in ipairs(Config.Skills) do
        local col = (i - 1) % 3
        local row = math.floor((i - 1) / 3)
        local x = 130 + col * 330
        local y = 226 + row * 146
        local w, h = 320, 132
        UI.Panel(x, y, w, h, 12, { 38, 34, 50, 255 }, S.col.line, 1)
        UI.Text(x + 16, y + 12, 17, sk.name, S.col.text)
        UI.Text(x + w - 16, y + 14, 11, "Lv." .. sk.unlockLevel .. " 解锁", S.col.dim,
            NVG_ALIGN_RIGHT + NVG_ALIGN_TOP)
        UI.TextBox(x + 16, y + 38, w - 32, 10.5, sk.desc or "", S.col.dim)
        UI.Text(x + 16, y + 108, 10, string.format("冷却 %.1f 秒", sk.cd), S.col.cyan)
    end
end

CompendiumStatusSpear = function()
    UI.Text(130, 196, 14, "状态与机制", S.col.gold)
    local statuses = {
        { "枪势", "打满一套三段普攻获得 1 层，最多 3 层；持有枪势时普攻范围 +1 格并施加失衡。" },
        { "失衡", "最多 2 层、持续 3 秒；敌人移速 -12%，与挫裂 / 猎痕组成物理连携。" },
        { "挫裂", "每层使目标受到的物理伤害 +12%，最多 5 层，持续 4 秒、每秒掉 1 层。" },
        { "猎痕", "每层使目标受到的普攻伤害 +14%，最多 5 层；只加成普攻。" },
        { "震荡", "挫裂 + 猎痕触发，扩散挫裂到周围敌人；消耗枪势的技能命中带挫裂目标可直接触发。" },
        { "粉碎 / 追猎", "失衡 + 挫裂 / 失衡 + 猎痕触发，分别造成爆发伤害与攻速移速增益，由专属强化解锁。" },
        { "三段枪式", "5 秒内强化接下来 3 次普攻：1A +40% 攻击、2A 吸血 25%、3A 强制击飞；每次命中全技能 -1 秒。" },
        { "铁枪固守", "架枪 2.5 秒弹开子弹并减伤，收尾震地造成范围伤害并施加挫裂。" },
    }
    local y = 224
    for _, st in ipairs(statuses) do
        UI.Text(130, y, 15, st[1], S.col.orange)
        UI.TextBox(130, y + 19, 480, 11, st[2], S.col.dim)
        y = y + 50
    end

    UI.Text(680, 196, 14, "道具", S.col.gold)
    local items = {
        { "小型生命药剂", "恢复 33% 生命，战斗中使用。" },
        { "大型生命药剂", "恢复 66% 生命，战斗中使用。" },
        { "护盾发生器", "获得护盾上限 50% 的护盾，可暂时超过上限（最多 150%）。" },
        { "狂暴药剂", "10 秒内攻速 +30%、移速 +20%。" },
    }
    local iy = 226
    for _, it in ipairs(items) do
        UI.Text(680, iy, 15, it[1], S.col.green)
        UI.TextBox(680, iy + 20, 440, 12, it[2], S.col.dim)
        iy = iy + 48
    end

    UI.Text(680, 430, 14, "专属强化", S.col.gold)
    UI.TextBox(680, 454, 440, 12,
        "枪客专属强化只会出现在枪客的奖励、商店与事件里，同名限一次；彩色品质只存在于专属池。完整清单见「枪客专属」页。",
        S.col.dim)
end

CompendiumStatusRanger = function()
    UI.Text(130, 196, 14, "状态与机制", S.col.gold)
    local statuses = {
        { "猎痕", "普攻命中施加，每层使目标受到的普攻伤害 +14%，最多 5 层、持续 4 秒。" },
        { "狩猎冲动", "疾退腾挪获得 1 层（最多 3 层），每层攻速 +8%；5 秒不刷新会清空。" },
        { "追猎", "失衡 + 猎痕触发，短时间提升自身攻速与移速，并返还部分技能冷却。" },
        { "精准速射", "5 秒内普攻命中叠层，每层攻速 +6%（最多 5 层）。" },
        { "猎影诱捕", "长按拖放夹子，敌人踩中被束缚 1.2 秒、减速 40%、叠 1 层猎痕，触发后下一次普攻必定暴击。" },
        { "掠袭换位", "瞬移到带猎痕的敌人身后，下一次普攻伤害 +25% 并额外叠 2 层猎痕。" },
    }
    local y = 224
    for _, st in ipairs(statuses) do
        UI.Text(130, y, 15, st[1], S.col.green)
        UI.TextBox(130, y + 19, 480, 11, st[2], S.col.dim)
        y = y + 50
    end
    UI.Text(680, 196, 14, "道具", S.col.gold)
    local items = {
        { "小型生命药剂", "恢复 33% 生命。" },
        { "大型生命药剂", "恢复 66% 生命。" },
        { "护盾发生器", "获得护盾上限 50% 的护盾，可暂时超过上限。" },
        { "狂暴药剂", "10 秒内攻速 +30%、移速 +20%。" },
    }
    local iy = 226
    for _, it in ipairs(items) do
        UI.Text(680, iy, 15, it[1], S.col.green)
        UI.TextBox(680, iy + 20, 440, 12, it[2], S.col.dim)
        iy = iy + 48
    end
    UI.Text(680, 430, 14, "专属强化", S.col.gold)
    UI.TextBox(680, 454, 440, 12,
        "游侠专属强化只会出现在游侠的奖励、商店与事件里，同名限一次；完整清单见「游侠专属」页。",
        S.col.dim)
end

CompendiumStatusMage = function()
    UI.Text(130, 196, 14, "元素与机制", S.col.gold)
    local statuses = {
        { "元素亲和", "按出战技能配比：3 火=火系伤害 +25%；3 冰=控制 +50%；3 电=冷却 -20%；火冰电各 1=全元素 +10%。" },
        { "燃烧", "火系技能施加，持续掉血；被冰系命中触发蒸发。" },
        { "冰冻", "冰系技能施加，目标几乎无法移动；被火系命中触发融化。" },
        { "融化", "火系命中冰冻目标：额外 1.2 倍攻击伤害，并转为燃烧。" },
        { "蒸发", "冰系命中燃烧目标：冰冻 3 秒并把燃烧扩散到周围。" },
        { "过载", "电系命中燃烧/冰冻目标：每个状态额外 +30% 伤害。" },
    }
    local y = 224
    for _, st in ipairs(statuses) do
        UI.Text(130, y, 15, st[1], S.col.purple)
        UI.TextBox(130, y + 19, 480, 11, st[2], S.col.dim)
        y = y + 50
    end
    UI.Text(680, 196, 14, "道具", S.col.gold)
    local items = {
        { "小型生命药剂", "恢复 33% 生命。" },
        { "大型生命药剂", "恢复 66% 生命。" },
        { "护盾发生器", "获得护盾上限 50% 的护盾，可暂时超过上限。" },
        { "狂暴药剂", "10 秒内攻速 +30%、移速 +20%。" },
    }
    local iy = 226
    for _, it in ipairs(items) do
        UI.Text(680, iy, 15, it[1], S.col.green)
        UI.TextBox(680, iy + 20, 440, 12, it[2], S.col.dim)
        iy = iy + 48
    end
    UI.Text(680, 430, 14, "专属强化", S.col.gold)
    UI.TextBox(680, 454, 440, 12,
        "法师专属强化只会出现在法师的奖励、商店与事件里，同名限一次；完整清单见「法师专属」页。",
        S.col.dim)
end

CompendiumStatus = function()
    if Config.PlayerClass == "spearman" then
        return CompendiumStatusSpear()
    elseif Config.PlayerClass == "ranger" then
        return CompendiumStatusRanger()
    elseif Config.PlayerClass == "mage" then
        return CompendiumStatusMage()
    end
    UI.Text(130, 196, 14, "状态与机制", S.col.gold)
    local statuses = {
        { "剑意", "普攻命中叠 1 层，默认上限 5 层；每层普攻伤害 +6%；满层触发剑气爆发并清空。" },
        { "挫裂", "每层使目标受到的物理伤害 +12%，最多 5 层，持续 4 秒、每秒掉 1 层；剑意 ≥3 层时普攻叠加。" },
        { "失衡", "仅由专属强化产出的物理负面，与挫裂同时存在时触发粉碎连携。" },
        { "猎痕", "仅由专属强化产出的物理负面，与挫裂同时存在时触发震荡连携。" },
        { "物理连携", "粉碎：额外爆发伤害；震荡：对周围敌人溅射；追猎：返还技能冷却。专属强化可解锁。" },
        { "剑气爆发", "剑意满层触发，对周围造成 1.5 倍攻击伤害，并施加 1 层挫裂。" },
        { "无敌", "闪影突进 0.22 秒、瞬影连斩约 0.45 秒，期间免疫全部伤害。" },
        { "格挡", "卸势格挡 1 秒内完全免伤，可连挡多次；格挡成功反击剑气、获得剑意并返还 0.8 秒冷却。" },
        { "护盾", "每房开局满盾；战斗中脱战 5 秒后每秒回复 10% 护盾上限。" },
    }
    local y = 224
    for _, st in ipairs(statuses) do
        UI.Text(130, y, 15, st[1], S.col.cyan)
        UI.TextBox(130, y + 19, 480, 11, st[2], S.col.dim)
        y = y + 50
    end

    UI.Text(680, 196, 14, "道具", S.col.gold)
    local items = {
        { "小型生命药剂", "恢复 33% 生命，战斗中使用。" },
        { "大型生命药剂", "恢复 66% 生命，战斗中使用。" },
        { "护盾发生器", "获得护盾上限 50% 的护盾，可暂时超过上限（最多 150%）。" },
        { "狂暴药剂", "10 秒内攻速 +30%、移速 +20%。" },
    }
    local iy = 226
    for _, it in ipairs(items) do
        UI.Text(680, iy, 15, it[1], S.col.green)
        UI.TextBox(680, iy + 20, 440, 12, it[2], S.col.dim)
        iy = iy + 48
    end

    UI.Text(680, 430, 14, "专属强化", S.col.gold)
    UI.TextBox(680, 454, 440, 12,
        Config.Class().name .. "专属强化只会出现在" .. Config.Class().name ..
        "的奖励、商店与事件里，同名限一次；彩色品质只存在于专属池。完整清单见「" ..
        Config.Class().name .. "专属」页。",
        S.col.dim)
end

CompendiumClassBuffs = function()
    local order = { "white", "blue", "purple", "gold", "color" }
    ---@type table[]
    local list = {}
    local classGroup = Config.ClassBuffs[Config.PlayerClass] or {}
    for _, rarity in ipairs(order) do
        for _, b in ipairs(classGroup[rarity] or {}) do
            list[#list + 1] = { base = b, rarity = rarity }
        end
    end

    local perPage = 15
    local pages = math.max(1, math.ceil(#list / perPage))
    if S.codexPage > pages then S.codexPage = pages end
    if S.codexPage < 1 then S.codexPage = 1 end
    local page = S.codexPage

    local className = Config.Class().name
    UI.Text(130, 196, 12,
        string.format("%s专属强化（共 %d 条）：只会出现在%s的奖励 / 商店 / 事件中，同名只能拿一次。每页 15 条。",
            className, #list, className),
        S.col.dim)

    UI.Button("codex_prev", 760, 76, 44, 40, "<", function()
        S.codexPage = math.max(1, S.codexPage - 1)
    end, { fontSize = 18 })
    UI.Text(848, 96, 16, string.format("%d / %d", page, pages), S.col.text,
        NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    UI.Button("codex_next", 892, 76, 44, 40, ">", function()
        S.codexPage = math.min(pages, S.codexPage + 1)
    end, { fontSize = 18 })

    local start = (page - 1) * perPage + 1
    for i = start, math.min(#list, start + perPage - 1) do
        local entry = list[i]
        local idx = i - start
        local col = idx % 3
        local row = math.floor(idx / 3)
        local x = 130 + col * 335
        local y = 214 + row * 92
        local w, h = 325, 84
        local rc = Config.Rarity[entry.rarity]
        UI.Panel(x, y, w, h, 10, { 38, 34, 50, 255 }, rc.color, 2)
        UI.Text(x + 14, y + 8, 16, entry.base.name, rc.color)
        UI.Text(x + w - 14, y + 10, 11, rc.name, S.col.dim,
            NVG_ALIGN_RIGHT + NVG_ALIGN_TOP)
        UI.TextBox(x + 14, y + 32, w - 28, 10.5, entry.base.desc, S.col.dim)
        local need = Config.ClassBuffNeedText(entry.base)
        if need then
            UI.Text(x + 14, y + h - 17, 10, "需要携带：" .. need, S.col.orange)
        end
    end
end

CompendiumPets = function()
    local data = S.data
    UI.Text(130, 196, 13, string.format("共 42 只（低阶 10 / 高阶 15 / 究极 17），已点亮 %d 只；详细收集、孵蛋、家园在「宠物」界面",
        Pet.Unlocked(data)), S.col.dim)

    local columns = {
        { attrs = { "fire", "ice" }, x = 130 },
        { attrs = { "poison", "thunder" }, x = 520 },
        { attrs = { "light", "dark", "wind" }, x = 910 },
    }
    for _, col in ipairs(columns) do
        local y = 228
        for _, attrId in ipairs(col.attrs) do
            local a = PetData.AttrInfo(attrId)
            UI.Text(col.x, y, 15, a.name .. "属性", a.color)
            UI.Text(col.x + 330, y + 2, 11,
                string.format("已点亮 %d", Pet.AttrUnlocked(data, attrId)), S.col.dim,
                NVG_ALIGN_RIGHT + NVG_ALIGN_TOP)
            y = y + 24
            for _, pet in ipairs(PetData.List) do
                if pet.attr == attrId then
                    local seen = Pet.IsSeen(data, pet.id)
                    local tier = PetData.TierInfo(pet.tier)
                    UI.Text(col.x, y, 11, "●", seen and tier.color or S.col.line)
                    UI.Text(col.x + 16, y, 11, seen and PetData.Name(pet) or "？？？",
                        seen and tier.color or S.col.dim)
                    UI.Text(col.x + 120, y, 10, PetData.ChainText(pet),
                        seen and S.col.dim or { 120, 112, 140, 255 })
                    y = y + 17
                end
            end
            y = y + 10
        end
    end
end

DrawCompendium = function()
    nvgBeginPath(S.ctx)
    nvgRect(S.ctx, 0, 0, Config.DESIGN_W, Config.DESIGN_H)
    nvgFillColor(S.ctx, nvgRGBA(0, 0, 0, 200))
    nvgFill(S.ctx)

    UI.Panel(90, 48, 1100, 624, 18, { 28, 24, 38, 252 }, S.col.line, 1)
    UI.Text(130, 68, 30, "生命行者 · 图鉴", S.col.gold)
    UI.Text(130, 108, 14, "怪物 / 强化 / " .. Config.Class().name .. "专属 / 技能 / 状态与道具 / 宠物", S.col.dim)

    UI.Button("codex_close", 1010, 76, 150, 40, "关闭", function()
        S.compendium = false
    end, { fontSize = 16 })

    local tabs = { "怪物", "通用强化", Config.Class().name .. "专属", "技能", "状态 / 道具", "宠物" }
    for i, label in ipairs(tabs) do
        local active = S.compendiumTab == i
        UI.Button("codex_tab_" .. i, 130 + (i - 1) * 148, 140, 136, 40, label, function()
            S.compendiumTab = i
            S.codexPage = 1
        end, {
            fontSize = 15,
            fill = active and { 48, 70, 92, 255 } or { 36, 32, 48, 255 },
            stroke = active and S.col.cyan or S.col.line,
        })
    end

    if S.compendiumTab == 1 then
        CompendiumMonsters()
    elseif S.compendiumTab == 2 then
        CompendiumBuffs()
    elseif S.compendiumTab == 3 then
        CompendiumClassBuffs()
    elseif S.compendiumTab == 4 then
        CompendiumSkills()
    elseif S.compendiumTab == 5 then
        CompendiumStatus()
    else
        CompendiumPets()
    end
end

-- 导出
M.KIND_NAMES = KIND_NAMES
M.CompendiumMonsters = CompendiumMonsters
M.CompendiumBuffs = CompendiumBuffs
M.CompendiumSkills = CompendiumSkills
M.CompendiumStatusSpear = CompendiumStatusSpear
M.CompendiumStatusRanger = CompendiumStatusRanger
M.CompendiumStatusMage = CompendiumStatusMage
M.CompendiumStatus = CompendiumStatus
M.CompendiumClassBuffs = CompendiumClassBuffs
M.CompendiumPets = CompendiumPets
M.DrawCompendium = DrawCompendium

return M
