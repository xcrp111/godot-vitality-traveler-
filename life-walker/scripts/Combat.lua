-- Combat.lua — 房间战斗：剑客 / 小兵 / 精英 / Boss / 子弹 / 冲击波

local Config = require "Config"
local Run = require "Run"
local Farm = require "Farm"
local UI = require "UI"
local S = require "State"
local Save = require "Save"
local Guild = require "Guild"
local CharArt = require "CharArt"
local EffectArt = require "EffectArt"
local Art = require "Art"
local ForestRooms = require "ForestRooms"
local Biomes = require "Biomes"
local Sfx = require "Sfx"
local SwordFx = require "SwordFx"
-- 绘制模块（世界层 / UI 层 / 通用原语），由 Combat.lua 拆分而来
local Room = require "Combat.Room"
local Fx = require "Combat.Fx"
local Enemy = require "Combat.Enemy"
local Core = require "Combat.Core"
local Skills = require "Combat.Skills"
local Update = require "Combat.Update"
local Input = require "Combat.Input"
local Setup = require "Combat.Setup"
local DrawPrim = require "Combat.DrawPrim"
local DrawWorld = require "Combat.DrawWorld"
local DrawUi = require "Combat.DrawUi"


---@class Enemy
---@field id string
---@field name string
---@field kind string
---@field behavior string
---@field x number
---@field y number
---@field radius number
---@field hp number
---@field maxHp number
---@field atk number
---@field speed number
---@field color number[]
---@field attackCd number
---@field shootCd number
---@field burstCd number
---@field crack integer
---@field crackTimer number
---@field hitFlash number
---@field slowTimer number
---@field enraged boolean
---@field bossSkillCd number
---@field chargeCd number
---@field chargeState string|nil
---@field chargeT number
---@field chargeDirX number
---@field chargeDirY number
---@field chargeHit boolean
---@field summoned1 boolean
---@field summoned2 boolean

---@class Bullet
---@field x number
---@field y number
---@field vx number
---@field vy number
---@field r number
---@field dmg number
---@field life number
---@field color number[]
---@field segments table<number, boolean>|nil
---@field segCount integer|nil
---@field maxR number|nil
---@field speed number|nil
---@field hit boolean|nil
---@field shock boolean|nil

---@class Shockwave
---@field x number
---@field y number
---@field r number
---@field maxR number
---@field speed number
---@field dmg number
---@field hit boolean

---@class FloatText
---@field x number
---@field y number
---@field text string
---@field color number[]
---@field t number
---@field life number
---@field size number

---@class Particle
---@field x number
---@field y number
---@field vx number
---@field vy number
---@field r number
---@field color number[]
---@field t number
---@field life number

---@class CombatState
---@field run RunState
---@field roomType string
---@field step integer
---@field player PlayerState
---@field enemies Enemy[]
---@field bullets Bullet[]
---@field walls table[]
---@field waves table
---@field waveIndex integer
---@field waveDelay number
---@field cleared boolean
---@field clearTimer number
---@field bossKilled boolean
---@field pendingHits table
---@field dash any
---@field effects Particle[]
---@field texts FloatText[]
---@field time number
---@field shake number
---@field facing number
---@field attackFlash number
--- swordHeartTimer number
--- showBuffs boolean
---@field buttons any[]
---@field attackButton any | nil
---@field joystick any | nil

local Combat = {}

-- 拆分到 Combat/*.lua 的 public API 转发（模块函数体里通过注入的 Combat 表互相调用）
Combat.SpawnTestEnemy = Enemy.SpawnTestEnemy
Combat.SpawnWave = Enemy.SpawnWave
Combat.SummonMinions = Enemy.SummonMinions
Combat.UpdateEnemies = Enemy.UpdateEnemies
Combat.HitEnemy = Core.HitEnemy
Combat.TrueDamage = Core.TrueDamage
Combat.KillEnemy = Core.KillEnemy
Combat.FinishRaid = Core.FinishRaid
Combat.DamagePlayer = Core.DamagePlayer
Combat.ReflectThorns = Core.ReflectThorns
Combat.GuardBlockBullet = Core.GuardBlockBullet
Combat.ArcHitAt = Core.ArcHitAt
Combat.ArcHit = Core.ArcHit
Combat.SwordBurst = Skills.SwordBurst
Combat.TraceBurst = Skills.TraceBurst
Combat.BasicAttack = Skills.BasicAttack
Combat.SpearBasicAttack = Skills.SpearBasicAttack
Combat.RangerBasicAttack = Skills.RangerBasicAttack
Combat.MageBasicAttack = Skills.MageBasicAttack
Combat.RangerCastSkill = Skills.RangerCastSkill
Combat.MageCastSkill = Skills.MageCastSkill
Combat.CastSkill = Skills.CastSkill
Combat.SpearCastSkill = Skills.SpearCastSkill
Combat.SkillCooldown = Skills.SkillCooldown
Combat.Update = Update.Update
Combat.UpdatePlayer = Update.UpdatePlayer
Combat.UpdateBullets = Update.UpdateBullets
Combat.UpdateWaves = Update.UpdateWaves
Combat.UpdateEffects = Update.UpdateEffects
Combat.CreateControls = Input.CreateControls
Combat.JoystickPointer = Input.JoystickPointer
Combat.SkillReady = Input.SkillReady
Combat.AimPointer = Input.AimPointer
Combat.AttackCooldown = Input.AttackCooldown
Combat.ManualAttack = Input.ManualAttack
Combat.UseItemAt = Input.UseItemAt
Combat.UseItem = Input.UseItem
Combat.ToggleBuffPanel = Input.ToggleBuffPanel
Combat.RebuildControls = Input.RebuildControls
Combat.Exit = Input.Exit
Combat.Start = Setup.Start

local WORLD_W = Run.WORLD_W
local WORLD_H = Run.WORLD_H

-- 屏幕右下角的动作键（位置可被“按键布局”改写，见 CtrlPos）
local ACTION_BUTTONS = {
    { id = "attack", x = 1186, y = 626, r = 48, key = "SPACE", kind = "attack" },
    { id = "skill1", x = 1080, y = 624, r = 36, key = "J", kind = "skill", slot = 1 },
    { id = "skill2", x = 1110, y = 526, r = 36, key = "K", kind = "skill", slot = 2 },
    { id = "skill3", x = 1202, y = 514, r = 32, key = "L", kind = "skill", slot = 3 },
    -- 路线B 专属：爆痕（消耗剑痕转残刃），非残刃路线不显示
    { id = "trace", x = 990, y = 612, r = 30, key = "R", kind = "sub" },
}

-- 当前镜头偏移（世界 -> 设计坐标）
local function CameraPos(cs)
    local camX = cs.player.x - S.designW / 2
    local camY = cs.player.y - S.designH / 2
    if WORLD_W <= S.designW then
        camX = (WORLD_W - S.designW) / 2
    else
        camX = Config.Clamp(camX, 0, WORLD_W - S.designW)
    end
    if WORLD_H <= S.designH then
        camY = (WORLD_H - S.designH) / 2
    else
        camY = Config.Clamp(camY, 0, WORLD_H - S.designH)
    end
    return camX, camY
end

local function Dist(x1, y1, x2, y2)
    local dx = x2 - x1
    local dy = y2 - y1
    return math.sqrt(dx * dx + dy * dy)
end

local function AngleDiff(a, b)
    local d = (a - b + math.pi) % (math.pi * 2) - math.pi
    return math.abs(d)
end

-- 冲刺/闪避方向：有摇杆或键盘输入时朝输入方向，否则用面朝方向
-- 返回 dirx, diry, angle, hasInput
local function DashDir(cs)
    -- 手动瞄准（长按/拖动技能键）优先：位移方向按瞄准方向走，
    -- 不能被左手摇杆的移动输入顶掉
    if cs.aimLock then
        return math.cos(cs.facing), math.sin(cs.facing), cs.facing, false
    end
    local ix, iy = S.input.x, S.input.y
    local len = math.sqrt(ix * ix + iy * iy)
    if len > 0.25 then
        return ix / len, iy / len, math.atan(iy, ix), true
    end
    return math.cos(cs.facing), math.sin(cs.facing), cs.facing, false
end

-- ---------------------------------------------------------------- 专属强化参数
-- flags 由 Run.GrantBuff 累加，key 不存在时按 0 处理
local function F(p, key)
    return p.flags and p.flags[key] or 0
end

local function IntentMax(p)
    local m = 5 + math.floor(F(p, "intentCapDelta"))
    if m < 1 then m = 1 end
    return m
end

local function AddIntent(p, n)
    local before = p.intent
    local gain = math.floor(n)
    local cs0 = S.combat
    -- 断锋换势的代价：爆发结束后 3 秒剑意获取 -40%
    if cs0 and (cs0.bladePenaltyTimer or 0) > 0 then
        gain = math.floor(gain * 0.6)
    end
    p.intent = math.min(IntentMax(p), p.intent + gain)
    p.intentTimer = 5.0
    local cs = S.combat
    if not cs or p.intent <= before then return end
    SwordFx.Spawn(cs, "intent_gain", p.x, p.y - 30, { scale = 0.7, gap = 0.18 })
    if math.floor(n) >= 2 then
        SwordFx.Spawn(cs, "intent_double", p.x, p.y - 30, { gap = 0.3 })
    end
    local ratio = p.intent / math.max(1, IntentMax(p))
    if ratio >= 1 then
        SwordFx.Spawn(cs, "intent_burst3", p.x, p.y - 30, { gap = 0.5 })
    elseif ratio >= 0.8 then
        SwordFx.Spawn(cs, "intent_burst2", p.x, p.y - 30, { gap = 0.5 })
    elseif ratio >= 0.5 then
        SwordFx.Spawn(cs, "intent_burst1", p.x, p.y - 30, { gap = 0.5 })
    end
end

-- 触发式飘字（定义在下方，这里先占位，供靠前的资源系统使用）
local AddText

-- ================================================================ 路线B·残刃流转
-- 剑痕（挂在敌人身上，替代挫裂）→「爆痕」转化为残刃（玩家资源）→ 强化技能与普攻
local BLADE_BASE_CAP = 5
local BLADE_LIFE = 8.0

local function IsBladeRoute(p)
    return Config.PlayerClass == "swordsman" and p.route == "B"
end

local function BladeCap(p)
    local cap = BLADE_BASE_CAP + math.floor(F(p, "bladeCapUp")) - math.floor(F(p, "bladeCapDown"))
    if cap < 1 then cap = 1 end
    return cap
end

local function BladeActive(p)
    return IsBladeRoute(p) and (p.blade or 0) > 0
end

local function AddBlade(cs, p, n)
    if not IsBladeRoute(p) or n <= 0 then return end
    local cap = BladeCap(p)
    local before = p.blade or 0
    p.blade = math.min(cap, before + n)
    p.bladeTimer = BLADE_LIFE + F(p, "bladeDur")
    if p.blade > before and cs then
        AddText(cs, p.x, p.y - 58, "残刃 " .. p.blade, { 140, 220, 255 }, 15)
        SwordFx.Spawn(cs, "intent_gain", p.x, p.y - 30, { scale = 0.8, gap = 0.2 })
    end
end

-- 施法瞬间结算残刃（各技能的消耗方式不同，见下）
local function BeginBladeSkill(cs, p, id)
    cs.bladeBonus = 0
    cs.bladeConsumed = 0
    cs.bladeKnock = false
    cs.bladeBonusTimer = 0
    cs.bladeSpinRange = 0
    if not IsBladeRoute(p) then return end
    -- 剑心护体：开启瞬间直接获得 2 层残刃
    if id == 3 then
        AddBlade(cs, p, 2)
        return
    end
    -- 旋刃横斩：消耗全部残刃，每层扩大范围并提升伤害
    if id == 4 then
        local all = math.floor(p.blade or 0)
        if all > 0 then
            cs.bladeBonus = all
            cs.bladeConsumed = all
            cs.bladeBonusTimer = 1.2
            cs.bladeSpinRange = all * 0.12
            p.blade = 0
            p.bladeTimer = 0
            AddText(cs, p.x, p.y - 76, "旋刃 · 残刃全清 " .. all, S.col.cyan, 15)
        end
        return
    end
    if not (id == 1 or id == 2 or id == 6) then return end
    local blade = math.floor(p.blade or 0)
    if blade <= 0 then return end
    local cap = BladeCap(p)
    -- 断锋换势：残刃满层时释放技能 → 清空全部残刃，进入爆发窗口
    if F(p, "bladeBreak") > 0 and blade >= cap then
        p.blade = 0
        p.bladeTimer = 0
        cs.bladeBreakTimer = 4.0 + blade * 0.4
        AddText(cs, p.x, p.y - 78, "断锋换势", S.col.gold, 18)
        SwordFx.Spawn(cs, "intent_burst3", p.x, p.y - 30, { gap = 0.6 })
        cs.shake = math.max(cs.shake, 8)
        return
    end
    cs.bladeBonus = blade
    cs.bladeBonusTimer = 1.2
    -- 千刃流转：概率不消耗，并补 1 层剑意
    if F(p, "bladeFree") > 0 and math.random() < F(p, "bladeFree") then
        AddIntent(p, 1)
        return
    end
    -- 余刃回环：概率返还（这里按"本次没消耗"处理）
    if F(p, "bladeRefund") > 0 and math.random() < F(p, "bladeRefund") then
        return
    end
    p.blade = blade - 1
    cs.bladeConsumed = 1
    if F(p, "bladeKnock") > 0 and blade >= cap then cs.bladeKnock = true end
end

-- 职业与资源（剑客=剑意，枪客=枪势；统一存在 p.intent 里）
local function IsSpear()
    return Config.PlayerClass == "spearman"
end
local function IsRanger()
    return Config.PlayerClass == "ranger"
end

local function IsMage()
    return Config.PlayerClass == "mage"
end

local function IsRanged()
    return IsRanger() or IsMage()
end

local SpawnAfterimage -- 前向声明（各职业技能都会调用）

local function ResourceMax(p)
    if IsSpear() then
        return (Config.Class().resourceMax or 3) + math.floor(F(p, "momentumMax"))
    end
    if IsRanger() then
        return (Config.Class().resourceMax or 3) + math.floor(F(p, "dodgeCap"))
    end
    if IsMage() then return 0 end
    return IntentMax(p)
end

local function AddMomentum(p, n)
    p.intent = math.min(ResourceMax(p), p.intent + math.floor(n))
    p.intentTimer = 5.0
end

-- 受“枪势获取速度降低”影响时按概率少给层数
local function GainMomentum(p, n)
    local chance = 1 - math.min(0.9, F(p, "momentumGainMul"))
    local got = 0
    for _ = 1, n do
        if chance >= 0.999 or math.random() < chance then got = got + 1 end
    end
    AddMomentum(p, got)
    return got
end

-- 每损失 10% 生命 +5% 攻击（狂剑士），最多 50%


-- 负面叠层上限：武链共生/三态洞悉会压低异种负面



-- 飘字：同一位置短时间内连续出现时自动往上错开 + 左右微抖，避免持续伤害把数字糊成一团
AddText = function(cs, x, y, text, color, size)
    local stack = 0
    local scan = math.min(#cs.texts, 16)
    for i = #cs.texts, #cs.texts - scan + 1, -1 do
        local t = cs.texts[i]
        if t and t.t < 0.45 and math.abs(t.bx - x) < 46 and math.abs(t.by - y) < 22 then
            stack = stack + 1
        else
            break
        end
    end
    local dx = (stack % 2 == 0) and (stack * 6) or (-stack * 6)
    cs.texts[#cs.texts + 1] = {
        x = x + dx, y = y - stack * 15,
        bx = x, by = y,
        text = text, color = color, t = 0, life = 0.95, size = size or 18,
    }
end

-- 读取设置项（存档里没有就用默认值）
local function Opt(key, default)
    local d = S.data
    if type(d) ~= "table" then return default end
    local v = d[key]
    if v == nil then return default end
    return v
end

-- 伤害数字：完整 / 简化（更小更淡）/ 关闭


-- 挥砍弧线 / 扩散环 / 冲刺残影：用于给“有伤害但看不见”的效果补视觉



-- 技能范围提示：释放瞬间按真实判定范围画一次轮廓，随后淡出。
-- kind = "sector"(扇形) / "circle"(圆形) / "corridor"(直线通道) / "line"(两点连线)

-- 闪电折线（闪电链 / 雷击术）

-- 技能自动瞄准：在 range 内、朝向锥（默认 ±80°）里挑最近的敌人并把朝向转过去，
-- 避免“明明怪在旁边却空挥”。返回锁定的目标。
local function AimAt(cs, range, maxAngle)
    local p = cs.player
    if cs.aimLock then return nil end   -- 玩家长按瞄准过：尊重手动方向，不自动转头
    local limit = maxAngle or math.rad(80)
    local best, bd = nil, range
    for _, e in ipairs(cs.enemies) do
        if (e.hp or 0) > 0 then
            local d = Dist(p.x, p.y, e.x, e.y) - (e.radius or 0)
            if d <= bd then
                local a = math.atan(e.y - p.y, e.x - p.x)
                if math.abs(AngleDiff(a, cs.facing)) <= limit then
                    best, bd = e, d
                end
            end
        end
    end
    if best then
        cs.facing = math.atan(best.y - p.y, best.x - p.x)
    end
    return best
end

local function RectsOverlap(a, b)
    return a.x < b.x + b.w and a.x + a.w > b.x and a.y < b.y + b.h and a.y + a.h > b.y
end

-- ---------------------------------------------------------------- 物理负面 / 连携
-- 轻量特效：不依赖后面才定义的 SpawnFx，并且同一特效有最小间隔（多目标时不刷屏）

-- 路线B·剑痕：挂在敌人身上的独立负面（替代挫裂），用「爆痕」转成残刃





-- ---------------------------------------------------------------- 元素与状态









-- 离“瞄准落点”最近的敌人（长按瞄准时按落点选目标）

-- 远程弹道（箭矢 / 元素弹）
--- 生成一个序列帧特效（技能弹道 / 命中 / 连锁闪电）
---@param cs table
---@param id string 特效 id（EffectArt.Defs 里的键）
---@param x number
---@param y number
---@param opts table|nil { rot=弧度, scale=倍数, alpha= }
Combat.SpawnFx = Fx.SpawnFx


-- 武链共生：攻击时按概率补上另外两类物理负面（含被封禁的原生挫裂）


---@param cs any
---@param e any
---@param pairKind string|nil 指定连携类型（千影碎击：粉碎）
---@return boolean


-- 房间类型 → 原始森林素材包里的房间（素材只有 5 张，同类房间共用）

-- 用素材包给的固定房间替换随机障碍：底图已把地面/树林/物件合成好，
-- 这里只接管碰撞与出生点。返回 false 表示该房间类型没有对应素材，走随机生成。
-- 每个房间随机摆多少个障碍

-- 随机摆一圈场内障碍：位置随机、种类随机，但避开出生点 / 出入口 / 彼此太近


-- 给碰撞块挑一张障碍物贴图（纯视觉，不影响碰撞）


-- 圆 vs 矩形推出



-- 敌人寻路：先看直线能不能走通，走不通就用网格 A* 找一个绕过墙的路径
-- 早期版本是「撞到墙就往垂直方向挪一下」，角色和怪物隔墙正对时会贴墙蹭，
-- 既不灵活、也过不了长墙。



--- 网格只在墙体变化时重建（房间里的墙是静态的）


--- 从 (sx,sy) 到 (tx,ty) 的格子路径（A*），返回格子中心点数组；无解返回 nil

--- 从 (x0,y0) 到 (x1,y1) 的直线是否畅通（按圆半径采样检查）

--- 把网格路径拉直：只保留「站得住、看得见」的关键点，走起来更自然


-- 冲击波圆环是否碰到墙体（碰到就消散，不能穿墙）
-- 从冲击波中心到圆周点的射线是否被墙挡住



-- ---------------------------------------------------------------- 自绘虚拟摇杆
-- 不再依赖 urhox-libs/UI/VirtualControls：那个库会额外创建一个 NanoVG 上下文、
-- 并把同一个字体再加载一次，在手机测试端会让引擎报错（闪一个 Start() failed）。
-- 这里自己实现，逻辑更简单，Y 轴方向也和键盘保持一致。


-- 按键布局（位置/大小可在设置里调整）：按 id 取当前值，没有就用默认值
Combat.CtrlPos = Input.CtrlPos

-- 道具槽位：第一个的位置来自布局，其余向右排开


-- 浮动模式下，按下即定位的激活区域：左半屏、避开顶部 HUD

-- 触屏 / 鼠标 -> 摇杆，x、y 是设计坐标；id 是 TouchID（鼠标为 nil）。
-- 返回 true 表示这次输入被摇杆吃掉。只有"按下时抓住摇杆的那根手指"能控制它，
-- 否则右手点技能会打断左手摇杆的方向。

-- ---------------------------------------------------------------- 技能长按瞄准
-- 按住技能键进入瞄准（显示范围预览），松手释放；轻点仍然是自动瞄准

-- 长按阈值可在设置里改（0.15 / 0.22 / 0.30）
-- 取消施法框：位置和大小在「设置 → 按键布局」里拖（id = aim_cancel），中心 + 半径 = 宽 2r 高 1.2r
Combat.AimCancelRect = Input.AimCancelRect



-- 选位技能最远落点：不超过角色自身的攻击范围


-- 瞄准预览规格：基础值来自 Config.SkillAim，再按海克斯调整，保证「看到的范围 = 实际判定」

-- 返回 true 表示这次触摸被瞄准逻辑吃掉了（不要再走 UI.Click）










-- ---------------------------------------------------------------- 生成怪物

-- 测试模式：按 id 精确生成指定怪物



-- ---------------------------------------------------------------- 伤害
-- 吸血：普攻与技能分开计算（generic lifesteal 两者通吃）
-- 单次回血上限 = 本次伤害的 100%（多目标仍然可以各回各的，续航靠打多个）


--- 真实伤害：无视减伤/暴击/破甲/吸血，也不会触发连携
--- 单独用一个偏上偏移的红色数字，避免和主伤害数字叠在同一像素上（看起来像「没生效」）


-- 公会团本结算：killed = 是否真的打死了 Boss


--- 受击反弹：按「这次实际吃到的伤害 × thorns 倍率」还回去
--- （原来用 p.atk × thorns，等于把系数当成了攻击力，1.6 倍根本体现不出来）

-- 铁枪固守：子弹被弹开，沿原弹道打回去

-- ---------------------------------------------------------------- 剑客攻击



-- 剑影复刻：按刚释放的技能复刻攻击方式与范围


-- 爆痕（路线B 子系统）：消耗范围内所有敌人的剑痕 → 转化残刃 + 范围物理伤害

-- 剑意全满的拔刀剑气（鬼剑术）

-- 代偿流转：把储存的负面打到新目标身上

local BasicAttackNow

-- 普攻：动作先起手，伤害/子弹等到挥击帧（约第 3 帧）再结算，
-- 这样「看到挥出去」和「怪掉血」是同一时刻，动作才有分量
-- 普攻：动作和伤害同时发生（不再等命中帧，避免瞄准/手感被延迟影响）

function BasicAttackNow(cs)
    if IsSpear() then return Combat.SpearBasicAttack(cs) end
    if IsRanger() then return Combat.RangerBasicAttack(cs) end
    if IsMage() then return Combat.MageBasicAttack(cs) end
    local p = cs.player
    local range = Config.Classes.swordsman.basicRange * (1 + p.rangePct)
    local arc = Config.Classes.swordsman.basicArc

    -- 鬼剑术：剑意满时普攻改为远程拔刀剑气（3.4 倍、贯穿、沿路清弹幕），并清空剑意
    -- 注意：这里必须消耗剑意，否则满层时会一直放剑气、永远不回落
    if F(p, "oni") > 0 and p.intent >= IntentMax(p) then
        Skills.SwordWave(cs, 3.4, true)
        p.intent = 0
        SwordFx.Spawn(cs, "intent_fade", p.x, p.y, { scale = 0.85, gap = 0.2 })
        p.intentTimer = 0
        cs.attackFlash = 0.16
        return
    end

    local targets = Core.ArcTargets(cs, p.x, p.y, cs.facing, range, arc)
    if #targets == 0 then
        cs.attackFlash = 0.12
        return
    end

    -- 路线B：每持有 1 层残刃，普攻获得额外伤害（基础 +4%/层，残刃轻击再叠加）
    local bladeBasic = 0
    if IsBladeRoute(p) then
        bladeBasic = F(p, "bladeBasicPct") + 0.04 * (p.blade or 0)
    end
    local coef = Config.Classes.swordsman.basicCoef * (1 + p.intent * 0.06) * (1 + p.basicPct + bladeBasic)
    local applyCrack = p.intent >= 3
    local insight = F(p, "insight") > 0
    local staggerChance = F(p, "staggerChance")
    for _, e in ipairs(targets) do
        Combat.HitEnemy(cs, e, p.atk * coef, false, true, false, "basic")
        if IsBladeRoute(p) then Fx.AddTrace(cs, e, (cs.swordHeartTimer or 0) > 0 and 2 or 1) end
        if applyCrack then Fx.AddCrack(cs, e, 1) end
        if insight and (e.crack or 0) > 0 then
            if math.random() < 0.45 then Fx.AddStagger(cs, e, 1) end
            if math.random() < 0.25 then Fx.AddHunt(cs, e, 1) end
        end
        if staggerChance > 0 and math.random() < staggerChance then Fx.AddStagger(cs, e, 1) end
        Skills.ApplyStoredDebuffs(cs, e)
    end

    local gain = 1 + math.floor(F(p, "skillIntent") > 0 and (cs.nextBasicIntent or 0) or 0)
    if cs.swordHeartTimer > 0 then gain = gain + 1 end
    AddIntent(p, gain)
    -- 路线B：刃不消散（命中额外 +1 残刃） / 残刃回响（概率锁住残刃计时）
    if IsBladeRoute(p) then
        if F(p, "edgeExtraBlade") > 0 then AddBlade(cs, p, 1) end
        if BladeActive(p) and F(p, "bladeEcho") > 0 and math.random() < F(p, "bladeEcho") then
            p.bladeTimer = BLADE_LIFE + F(p, "bladeDur")
        end
    end
    Fx.AddSlash(cs, p.x, p.y, cs.facing, range, arc, { 232, 244, 255 }, 5)
    SwordFx.Spawn(cs, "basic_trail", p.x, p.y, { rot = cs.facing, scale = 0.8, gap = 0.12 })
    if cs.swordHeartTimer > 0 then
        SwordFx.Spawn(cs, "sk_guard_edge", p.x, p.y, { rot = cs.facing, scale = 0.8, gap = 0.3 })
    end
    cs.nextBasicIntent = 0
    cs.attackFlash = 0.12

    if p.intent >= IntentMax(p) then
        Combat.SwordBurst(cs)
        p.intent = 0
        SwordFx.Spawn(cs, "intent_fade", p.x, p.y, { scale = 0.85, gap = 0.2 })
    end
end

-- ---------------------------------------------------------------- 枪客普攻（三段循环）

-- ---------------------------------------------------------------- 游侠 / 法师普攻


-- ---------------------------------------------------------------- 游侠技能


-- ---------------------------------------------------------------- 法师技能



-- 远程/法术剑影复刻



-- 技能释放后留下的剑影 / 虚影
-- 枪客剑影复刻：按技能形态打对应范围

-- 位移类技能：残影需要跟着本体一起走（否则复刻会打在人已经离开的起手点）

SpawnAfterimage = function(cs, phantom, illusion, skillId)
    local p = cs.player
    cs.phantoms = cs.phantoms or {}
    local replay
    if IsSpear() then
        replay = ReplaySpearPhantom
    elseif IsRanged() then
        replay = ReplayRangedPhantom
    else
        replay = ReplayPhantomSkill
    end
    local follow = Skills.FollowsPlayer(skillId)
    if phantom > 0 then
        local ph = {
            x = p.x, y = p.y, facing = cs.facing, radius = 95,
            t = 0.7, total = 0.7, color = { 150, 220, 255 }, kind = "phantom",
            skill = skillId, coef = phantom, follow = follow,
        }
        SwordFx.Spawn(cs, "phantom_spawn", p.x, p.y, { scale = 0.85, gap = 0.2 })
        SwordFx.Spawn(cs, "phantom_fade", p.x, p.y, { scale = 0.85, gap = 0.2, life = 0.35 })
        cs.phantoms[#cs.phantoms + 1] = ph
        cs.phantomCount = (cs.phantomCount or 0) + 1
        cs.pendingHits[#cs.pendingHits + 1] = { t = 0.35, fn = function()
            replay(cs, ph)
        end }
    end
    if illusion > 0 and math.random() < illusion then
        local ph = {
            x = p.x, y = p.y, facing = cs.facing, radius = 130,
            t = 0.75, total = 0.75, color = { 195, 150, 255 }, kind = "illusion",
            skill = skillId, coef = 0.50, debuff = true, follow = follow,
        }
        cs.phantoms[#cs.phantoms + 1] = ph
        cs.phantomCount = (cs.phantomCount or 0) + 1
        cs.pendingHits[#cs.pendingHits + 1] = { t = 0.40, fn = function()
            replay(cs, ph)
        end }
    end
end

-- dir 可选：多段位移（瞬影连斩）在后续段沿用第一段锁定的方向，
-- 避免第二段又被左摇杆改向

-- 枪客突进：不是无敌，而是减伤（部分专属可以改成无敌）


-- 技能：动作先起手，实际效果（伤害 / 弹道 / 位移）等到命中帧再结算


-- ---------------------------------------------------------------- 枪客技能





-- ---------------------------------------------------------------- 更新


-- 新怪物的命中负面 / 地面效果






-- ---------------------------------------------------------------- 渲染



-- 单个场内障碍：落地阴影 + 图片。pr.y 是脚底锚点，正好也是遮挡排序用的基线












-- 技能范围提示：轮廓 + 极淡填充，越到后面越淡






-- 暂停：停掉战斗更新，弹出继续 / 状态 / 退出
function Combat.SetPaused(cs, v)
    cs = cs or S.combat
    if not cs then return end
    cs.paused = v and true or false
    if cs.paused then
        S.input.x = 0
        S.input.y = 0
        if cs.joystick then
            cs.joystick.active = false
            cs.joystick.kx, cs.joystick.ky = cs.joystick.baseX, cs.joystick.baseY
        end
    end
end

function Combat.TogglePause()
    local cs = S.combat
    if not cs then return end
    Combat.SetPaused(cs, not cs.paused)
end



-- 返回 label, color, remaining, total, enabled



-- 瞄准时右上角的「取消施法」区域：手指拖进去，松手就不放技能


-- 状态/强化面板：战斗内 Tab 和选关界面共用同一套
-- p=玩家 run=本局数据 st={page,detail} subtitle=副标题 onClose=关闭回调

-- 给外部（选关界面等）用的状态面板
function Combat.DrawStatusPanel(p, run, st, subtitle, onClose)
    if not p or not run then return end
    DrawUi.DrawBuffPanel(p, run, st, subtitle, onClose)
end

local function RegisterControlRegions(cs)
    if cs.showBuffs or cs.paused then
        return
    end
    for _, b in ipairs(ACTION_BUTTONS) do
        local _, _, _, _, enabled = DrawUi.ActionInfo(cs, b)
        if enabled then
            local bx, by, br = Input.CtrlPos(b.id, b.x, b.y, b.r)
            UI.Region("act_" .. b.id, bx - br - 5, by - br - 5, (br + 5) * 2, (br + 5) * 2,
                function()
                    if b.kind == "attack" then
                        Combat.ManualAttack()
                    elseif b.kind == "skill" then
                        Combat.CastSkill(b.slot)
                    elseif b.kind == "sub" then
                        Combat.TraceBurst(cs)
                    end
                end, true)
        end
    end

    local itemCount = math.min(3, #cs.run.items)
    for i = 1, itemCount do
        local slot = Input.ItemSlot(i)
        if slot then
            UI.Region("item_slot_" .. i, slot.x - slot.r - 4, slot.y - slot.r - 4,
                (slot.r + 4) * 2, (slot.r + 4) * 2, function()
                    Combat.UseItemAt(i)
                end, true)
        end
    end
end

-- 长按瞄准：画出技能的实际作用范围

-- 障碍 / 敌人 / 玩家按脚底 y 统一排序后绘制：y 小的先画（更远），y 大的后画（更近，压在上面）
-- 这样角色走到大树/符文碑后面会被挡住，走到前面则正常盖住障碍

-- 绘制模块：只做搬家，玩法逻辑仍在 Combat.lua

-- 把绘制模块需要读取的局部函数一次性注入（避免它们反向依赖 Combat.lua 内部实现）
-- 所有拆分出去的模块共用同一张依赖表：表里的每个 key 就是模块内可见的 local 名
-- 新增模块需要某函数/常量时，在这里补一行即可（moved 的函数指向对应模块）
local function BuildDeps()
    return {
        -- @deps-begin
        S = S, UI = UI, Art = Art, CharArt = CharArt, EffectArt = EffectArt,
        Config = Config, Run = Run, Combat = Combat, ForestRooms = ForestRooms, Biomes = Biomes,
        CameraPos = CameraPos, Dist = Dist, F = F, Opt = Opt,
        IsSpear = IsSpear, IsRanger = IsRanger, IsMage = IsMage, IsRanged = IsRanged,
        IsBladeRoute = IsBladeRoute, BladeCap = BladeCap, ResourceMax = ResourceMax,
        AimHoldValue = Input.AimHoldValue, AimCancelRect = Input.AimCancelRect, InAimCancel = Input.InAimCancel,
        SpawnFxLite = Fx.SpawnFxLite, CtrlPos = Input.CtrlPos, ItemSlot = Input.ItemSlot,
        MissingHpBonus = Core.MissingHpBonus,
        -- 特效工厂与状态工具
        AddText = AddText, CrackCap = Core.CrackCap, DebuffCap = Core.DebuffCap, SwordFx = SwordFx,
        Guild = Guild, Fx = Fx, Room = Room, Enemy = Enemy, Core = Core,
        Farm = Farm, Save = Save, Sfx = Sfx, AngleDiff = AngleDiff, AddBlade = AddBlade, BeginBladeSkill = BeginBladeSkill,
        AddIntent = AddIntent, BladeActive = BladeActive, IntentMax = IntentMax,
        AddMomentum = AddMomentum, GainMomentum = GainMomentum, AimAt = AimAt, DashDir = DashDir,
        BasicAttackNow = BasicAttackNow, SpawnAfterimage = SpawnAfterimage,
        Skills = Skills, Update = Update, Input = Input, Setup = Setup,
        -- 世界层 / UI 层共用的绘制原语，直接取 DrawPrim 的实现
        CameraBegin = DrawPrim.CameraBegin, CameraEnd = DrawPrim.CameraEnd,
        DrawSector = DrawPrim.DrawSector, DrawArcBand = DrawPrim.DrawArcBand,
        ACTION_BUTTONS = ACTION_BUTTONS,
        WORLD_W = WORLD_W, WORLD_H = WORLD_H,
        -- @deps-end
    }
end

local function AttachModules()
    local deps = BuildDeps()
    Room.Attach(deps)
    Fx.Attach(deps)
    Enemy.Attach(deps)
    Core.Attach(deps)
    Skills.Attach(deps)
    Update.Attach(deps)
    Input.Attach(deps)
    Setup.Attach(deps)
    DrawPrim.Attach(deps)
    DrawWorld.Attach(deps)
    DrawUi.Attach(deps)
end

function Combat.Draw()
    local cs = S.combat
    if not cs then return end
    DrawPrim.CameraBegin(cs)
    DrawWorld.DrawFloor(cs)
    DrawWorld.DrawWalls(cs)
    DrawWorld.DrawTelegraphs(cs)
    DrawWorld.DrawBullets(cs)
    DrawWorld.DrawTrails(cs)
    DrawWorld.DrawDepthSorted(cs)
    DrawWorld.DrawSlashes(cs)
    DrawWorld.DrawRings(cs)
    DrawWorld.DrawBolts(cs)
    DrawWorld.DrawWindWaves(cs)
    DrawWorld.DrawSpearShots(cs)
    DrawWorld.DrawRangedFx(cs)
    DrawWorld.DrawAimPreview(cs)
    DrawWorld.DrawPhantoms(cs)
    DrawWorld.DrawEffects(cs)
    DrawPrim.CameraEnd()
    DrawUi.DrawJoystick(cs)
    DrawUi.DrawHUD(cs)
    DrawUi.DrawActionButtons(cs)
    if cs.showBuffs then
        cs.statusPanel = cs.statusPanel or { page = 1, detail = nil }
        DrawUi.DrawBuffPanel(cs.player, cs.run, cs.statusPanel,
            "战斗已暂停 · 点击强化名字查看效果 · Tab / Esc 关闭",
            function()
                cs.showBuffs = false
                cs.statusPanel.detail = nil
            end)
    end
    if cs.paused then
        DrawUi.DrawPause(cs)
    end
    RegisterControlRegions(cs)
end

AttachModules()

return Combat
