-- Combat/Setup.lua — 由 Combat.lua 拆分而来（纯搬家，逻辑未改）
-- 依赖由 Combat.lua 的 AttachModules 注入。
local M = {}


local Combat, Config, IsMage, IsRanger, IsSpear, Room, S, SwordFx, WORLD_H, WORLD_W, Biomes

---@param d table
function M.Attach(d)
    Combat = d.Combat
    Config = d.Config
    IsMage = d.IsMage
    IsRanger = d.IsRanger
    IsSpear = d.IsSpear
    Room = d.Room
    S = d.S
    SwordFx = d.SwordFx
    WORLD_H = d.WORLD_H
    WORLD_W = d.WORLD_W
    Biomes = d.Biomes
end

local Start

Start = function(run, roomType, step, biome)
    local p = run.player
    local biomeData = Biomes and Biomes.Get(biome) or nil
    p.x = WORLD_W / 2
    p.y = WORLD_H / 2
    p.attackTimer = 0
    p.attackQueued = false
    p.intent = 0
    p.intentTimer = 0
    p.parryTimer = 0
    p.parryLeft = 0
    p.noDamageTimer = 0
    p.infectTimer = 0
    p.infectDps = 0
    p.necrosisTimer = 0
    p.weakenTimer = 0
    p.decayTimer = 0
    p.charges = {}
    p.freeCharges = {}
    -- 脱战回盾：每个房间开局满盾
    p.shield = p.maxShield
    p.cooldowns = {}
    for i = 1, 3 do
        local id = run.loadout[i]
        if id then p.cooldowns[id] = 0 end
    end

    ---@type CombatState
    local cs = {
        run = run,
        biomeData = biomeData,
        biome = biome or "forest",
        roomType = roomType,
        step = step,
        player = p,
        enemies = {},
        bullets = {},
        walls = {},
        waves = Config.RoomWaves[roomType] or Config.RoomWaves.standard,
        waveIndex = 0,
        waveDelay = 0.5,
        cleared = false,
        clearTimer = 0,
        bossKilled = false,
        pendingHits = {},
        dash = nil,
        effects = {},
        texts = {},
        time = 0,
        shake = 0,
        facing = 0,
        attackFlash = 0,
        swordHeartTimer = 0,
        showBuffs = false,
        paused = false,
        buttons = {},
        joystick = nil,
        windWaves = {},
        phantoms = {},
        slashes = {},
        rings = {},
        trails = {},
        spearShots = {},
        spearFields = {},
        spearCombo = 0,
        spearBuffTimer = 0,
        spearBuffHits = 0,
        spearCastAsTimer = 0,
        spearMsTimer = 0,
        next3aTimer = 0,
        guardTimer = 0,
        guardUsedMomentum = false,
        guardReflect = 0,
        guardNextMomentum = 0,
        momentumDebuffTimer = 0,
        chargeStacks = 0,
        killAtkStacks = 0,
        playerHitFlash = 0,
        phantomCount = 0,
        waveCount = 0,
        healTextTimer = 0,
        comboEchoPenalty = 0,
        shieldFlash = 0,
        buffPage = 1,
        buffDetail = nil,
        parryDmgTimer = 0,
        parryLifestealTimer = 0,
        crackCapTimer = 0,
        storedDebuffs = 0,
        storedHits = 0,
        lastHitSrc = nil,
        tripleSegments = 0,
        nextBasicIntent = 0,
        stanceAlive = false,
        projs = {},
        mageFields = {},
        rangerTraps = {},
        hazardFields = {},
        telegraphs = {},
        bolts = {},
        snipeCharge = nil,
        rapidTimer = 0,
        rapidStacks = 0,
        rangerCrit = 0,
        rangerSwap = 0,
        mageSpec = nil,
        resonanceStacks = 0,
        resonanceTimer = 0,
        overloadTimer = 0,
        chaosTimer = 0,
        quizElement = nil,
        quizStacks = 0,
        lastSpellElement = nil,
        spreadMul = 1,
    }
    -- 法师元素亲和：按出战技能配比决定专精
    if IsMage() then
        local fire, ice, bolt = 0, 0, 0
        for _, sid in ipairs(run.loadout or {}) do
            local sk = Config.SkillByID(sid)
            if sk and sk.element == "fire" then fire = fire + 1
            elseif sk and sk.element == "ice" then ice = ice + 1
            elseif sk and sk.element == "bolt" then bolt = bolt + 1 end
        end
        if fire == 3 then cs.mageSpec = "fire"
        elseif ice == 3 then cs.mageSpec = "ice"
        elseif bolt == 3 then cs.mageSpec = "bolt"
        elseif fire >= 1 and ice >= 1 and bolt >= 1 then cs.mageSpec = "resonance" end
    end
    S.combat = cs
    -- 公会团本：记录输出量用于评级
    if roomType == "raid" then
        cs.guildRaid = true
        cs.raidDamage = 0
        cs.raidBossMax = 0
        cs.raidFinished = false
    end
    if not Room.ApplyForestRoom(cs) then Room.GenerateWalls(cs) end
    Combat.CreateControls(cs)
    Combat.SpawnWave(cs, cs.waves[1])
    cs.waveIndex = 1
    -- 剑客出场聚光（剑客素材包）
    if not IsMage() and not IsSpear() and not IsRanger() then
        SwordFx.Spawn(cs, "spawn", p.x, p.y, { scale = 1.0, gap = 0 })
    end
    return cs
end

-- 导出
M.Start = Start

return M
