-- Menu/Overlays.lua — 由 Menu.lua 拆分而来（纯搬家，逻辑未改）
local M = {}

-- 叠层计时器（原 Menu.lua 顶部状态，只被本模块使用）
local healthDayTimer = 0
local farmMatureTimer = 0
local farmMatureSeen = nil

local Menu, Audio, Cloud, Config, Farm, FarmWalk, S, Save, UI

---@param d table
function M.Attach(d)
    Menu = d.Menu
    Audio = d.Audio
    Cloud = d.Cloud
    Config = d.Config
    Farm = d.Farm
    FarmWalk = d.FarmWalk
    S = d.S
    Save = d.Save
    UI = d.UI
end

local Inside, OverlayActive, UpdateOverlays, OverlayPointer, DrawOverlays, DrawHealth

local HEALTH_PANEL = { x = 240, y = 96, w = 800, h = 528 }

local REST_PANEL = { x = 340, y = 190, w = 600, h = 320 }

local MED_PANEL = { x = 340, y = 150, w = 600, h = 420 }

Inside = function(r, x, y)
    return x >= r.x and x <= r.x + r.w and y >= r.y and y <= r.y + r.h
end

OverlayActive = function()
    local okN, NameEntry = pcall(require, "NameEntry")
    if okN and NameEntry and NameEntry.IsOpen() then return true end
    local ok, Story = pcall(require, "Story")
    if ok and Story and Story.IsOpen() then return true end
    return S.restPrompt ~= nil or S.meditate ~= nil
end

UpdateOverlays = function(dt)
    local d = S.data
    if not d then return end
    -- 首次进入：还没有昵称就先登记
    if (type(d.playerName) ~= "string" or d.playerName == "")
        and S.screen == "menu" and not S.panelMode then
        local okN, NameEntry = pcall(require, "NameEntry")
        if okN and NameEntry and not NameEntry.IsOpen() then
            NameEntry.Open(function(name)
                d.playerName = name
                pcall(Save.Write, d)
                UI.SetToast("欢迎，" .. name, 2.4)
            end)
        end
    end
    -- 跨天检查：游戏一直开着挂到第二天时，之前只有「点一下喝水/领步数」才会触发
    -- RollDay，健康任务和每日数据会一直显示昨天的状态。这里每秒检查一次。
    healthDayTimer = healthDayTimer - dt
    if healthDayTimer <= 0 then
        healthDayTimer = 1.0
        if d.dayKey ~= Save.TodayKey(d) then
            local lostSteps = (not d.claimed) and (d.todaySteps or 0) or 0
            Save.RollDay(d)
            if lostSteps > 0 then
                -- 跨天会清空当日步数：不提示的话玩家会以为「任务点了没效果」
                UI.SetToast("已进入新的一天：昨天的步数未领取已清零", 3.0)
            else
                UI.SetToast("已进入新的一天，健康任务已刷新", 2.2)
            end
        end
    end
    -- 农场作物按现实时间自然成长；成熟时给一次提示，而不是只在打开农场时才算
    farmMatureTimer = farmMatureTimer - dt
    if farmMatureTimer <= 0 then
        farmMatureTimer = 5.0
        -- 云端排行榜：有变化才上传，Cloud 内部有 30 秒节流
        Cloud.MaybeSubmit(d)
        if Farm.Unlocked(d) then
            local mature = Farm.MatureCount(d)
            if farmMatureSeen and mature > farmMatureSeen then
                UI.SetToast(string.format("农场：%d 块作物成熟了", mature - farmMatureSeen), 2.4)
            end
            farmMatureSeen = mature
        else
            farmMatureSeen = nil
        end
    end
    if not Menu.OverlayActive() then
        -- 只有真的在玩（战斗 / 选关）才累计，挂菜单不催
        if S.screen == "combat" or S.screen == "map" then
            d.playSeconds = (d.playSeconds or 0) + dt
            if d.playSeconds >= Config.Health.playReminder then
                d.playSeconds = 0
                S.restPrompt = { t = 0 }
                Save.Write(d)
            end
        end
    end
    if S.restPrompt then S.restPrompt.t = (S.restPrompt.t or 0) + dt end
    if S.farm and (S.farmTab or 1) == 1 then
        FarmWalk.Update(dt)
    end
    if S.meditate then S.meditate.t = (S.meditate.t or 0) + dt end
    -- 冥想时切到冥想音乐（主 BGM 自动压低），结束再淡出
    Audio.SetMeditate(S.meditate ~= nil)
end

OverlayPointer = function(phase, dx, dy)
    local okN, NameEntry = pcall(require, "NameEntry")
    if okN and NameEntry and NameEntry.IsOpen() then
        return NameEntry.Pointer(phase, dx, dy)
    end
    local okS, Story = pcall(require, "Story")
    if okS and Story and Story.IsOpen() then
        if phase == "down" then
            if Story.HitSkip(dx, dy) then Story.Skip() else Story.Advance() end
        end
        return true
    end
    if S.restPrompt then
        if phase ~= "down" then return true end
        local okBtn = { x = REST_PANEL.x + 60, y = REST_PANEL.y + 210, w = 220, h = 56 }
        local skipBtn = { x = REST_PANEL.x + 320, y = REST_PANEL.y + 210, w = 220, h = 56 }
        if Inside(okBtn, dx, dy) then
            S.data.moveBuffUntil = os.time() + Config.Health.restMoveBuffSec
            Save.Write(S.data)
            S.restPrompt = nil
            UI.SetToast("活动完成：移速 +10%（10 分钟）", 2.6)
        elseif Inside(skipBtn, dx, dy) then
            S.restPrompt = nil
            UI.SetToast("已跳过，本次没有移速加成", 1.8)
        end
        return true
    end
    if S.meditate then
        if phase ~= "down" then return true end
        local med = S.meditate
        local doneBtn = { x = MED_PANEL.x + 60, y = MED_PANEL.y + 300, w = 220, h = 56 }
        local quitBtn = { x = MED_PANEL.x + 320, y = MED_PANEL.y + 300, w = 220, h = 56 }
        if Inside(doneBtn, dx, dy) then
            if med.t >= med.dur then
                S.data.cdrBuffUntil = os.time() + Config.Health.meditateBuffSec
                Save.Write(S.data)
                S.meditate = nil
                UI.SetToast("冥想完成：技能冷却 -10%（30 分钟）", 2.6)
            else
                UI.SetToast("还没到时间，再静一会儿", 1.4)
            end
        elseif Inside(quitBtn, dx, dy) then
            S.meditate = nil
            UI.SetToast("已结束冥想，没有获得加成", 1.8)
        end
        return true
    end
    return false
end

DrawOverlays = function()
    local d = S.data
    if not d then return end
    local okN, NameEntry = pcall(require, "NameEntry")
    if okN and NameEntry and NameEntry.IsOpen() then
        NameEntry.Draw()
        return
    end
    local okS, Story = pcall(require, "Story")
    if okS and Story and Story.IsOpen() then
        Story.Draw()
        return
    end
    if S.restPrompt then
        local p = REST_PANEL
        local left = math.max(0, Config.Health.restPromptDur - (S.restPrompt.t or 0))
        nvgBeginPath(S.ctx)
        nvgRect(S.ctx, 0, 0, Config.DESIGN_W, Config.DESIGN_H)
        nvgFillColor(S.ctx, nvgRGBA(0, 0, 0, 215))
        nvgFill(S.ctx)
        UI.Panel(p.x, p.y, p.w, p.h, 18, { 26, 30, 26, 252 }, { 120, 200, 150, 220 }, 2)
        UI.Text(p.x + 40, p.y + 34, 26, "起来活动一下", { 170, 240, 190 })
        UI.Text(p.x + 40, p.y + 78, 15, "你已经连续玩了 30 分钟。站起来走两步、看看远处，让眼睛和腰歇一下。", S.col.text)
        UI.Text(p.x + 40, p.y + 106, 13, "文字有点多？就站起来伸个懒腰、眨眨眼，30 秒就好。", S.col.dim)
        UI.Text(p.x + p.w / 2, p.y + 150, 40, string.format("%d", math.ceil(left)),
            { 190, 245, 210 }, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        UI.Text(p.x + p.w / 2, p.y + 186, 12, "倒计时结束前先别急着继续", S.col.dim,
            NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        UI.Button("rest_ok", p.x + 60, p.y + 210, 220, 56, "我起来活动了", function() end,
            { fontSize = 18, fill = { 42, 84, 58, 255 }, stroke = { 120, 210, 150, 255 } })
        UI.Button("rest_skip", p.x + 320, p.y + 210, 220, 56, "继续游戏", function() end,
            { fontSize = 16, fill = { 46, 42, 58, 255 }, stroke = S.col.line })
        UI.Text(p.x + p.w / 2, p.y + 284, 12, "点「我起来活动了」→ 移速 +10%（10 分钟）；点「继续游戏」没有加成",
            S.col.dim, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    end
    if S.meditate then
        local p = MED_PANEL
        local med = S.meditate
        local left = math.max(0, med.dur - (med.t or 0))
        nvgBeginPath(S.ctx)
        nvgRect(S.ctx, 0, 0, Config.DESIGN_W, Config.DESIGN_H)
        nvgFillColor(S.ctx, nvgRGBA(0, 0, 0, 225))
        nvgFill(S.ctx)
        UI.Panel(p.x, p.y, p.w, p.h, 18, { 24, 26, 38, 252 }, { 140, 170, 240, 220 }, 2)
        UI.Text(p.x + 40, p.y + 30, 26, "深呼吸 · 冥想", { 190, 210, 255 })
        UI.Text(p.x + 40, p.y + 70, 14, "把手机放下，闭上眼睛，慢慢吸气 4 秒、屏息 2 秒、呼气 6 秒。", S.col.text)
        UI.Text(p.x + 40, p.y + 94, 13, "这段时间不用做任何操作，游戏会等你。", S.col.dim)
        -- 呼吸环
        local cx, cy = p.x + p.w / 2, p.y + 190
        local phase = (math.sin((med.t or 0) * 0.9) + 1) * 0.5
        UI.Circle(cx, cy, 62 + phase * 16, { 120, 160, 240, 40 }, { 170, 200, 255, 200 }, 3)
        UI.Circle(cx, cy, 30, { 150, 190, 255, 30 }, nil, 0)
        UI.Text(cx, cy - 4, 30, string.format("%d", math.ceil(left)), { 220, 235, 255 },
            NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        UI.Text(cx, cy + 26, 12, "秒", S.col.dim, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        local ready = (med.t or 0) >= med.dur
        UI.Button("med_done", p.x + 60, p.y + 300, 220, 56,
            ready and "完成冥想" or "还需要静一会儿", function() end,
            { fontSize = 17, enabled = ready,
              fill = { 42, 62, 96, 255 }, stroke = { 130, 170, 240, 255 } })
        UI.Button("med_quit", p.x + 320, p.y + 300, 220, 56, "结束（无加成）", function() end,
            { fontSize = 15, fill = { 46, 42, 58, 255 }, stroke = S.col.line })
        UI.Text(p.x + p.w / 2, p.y + 374, 12, ready and "完成 → 技能冷却 -10%（30 分钟，跨局保留）"
            or "时间到了才能领取加成", S.col.dim, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    end
end

DrawHealth = function()
    local d = S.data
    local p = HEALTH_PANEL
    nvgBeginPath(S.ctx)
    nvgRect(S.ctx, 0, 0, Config.DESIGN_W, Config.DESIGN_H)
    nvgFillColor(S.ctx, nvgRGBA(0, 0, 0, 210))
    nvgFill(S.ctx)
    UI.Panel(p.x, p.y, p.w, p.h, 18, { 28, 24, 38, 252 }, S.col.line, 1)
    UI.Text(p.x + 32, p.y + 24, 26, "健康任务", S.col.gold)
    UI.Text(p.x + 32, p.y + 58, 12, "现实里做的小事，换成游戏里的实打实收益；每天 0 点刷新", S.col.dim)

    local water = Save.WaterMl(d)
    local goal = Save.WaterGoal()
    local met = water >= goal
    local y = p.y + 96
    UI.Text(p.x + 32, y, 18, "① 今日饮水", met and S.col.green or S.col.text)
    UI.Text(p.x + 32, y + 26, 13,
        met and string.format("已喝 %d / %d ml · 达标：全局基础生命 +%d%%（所有关卡生效）",
            water, goal, math.floor(Config.Health.waterHpPct * 100))
        or string.format("已喝 %d / %d ml · 喝满后全局基础生命 +%d%%", water, goal,
            math.floor(Config.Health.waterHpPct * 100)),
        met and S.col.green or S.col.dim)
    UI.Bar(p.x + 32, y + 52, 520, 14, math.min(1, water / goal), S.col.cyan)
    UI.Button("water_add", p.x + 584, y + 40, 180, 44,
        string.format("喝水 +%dml", Config.Health.waterStepMl), function()
            Save.AddWater(d)
            UI.SetToast("已记录饮水", 1.2)
        end, { fontSize = 15, enabled = not met,
              fill = met and { 40, 70, 52, 255 } or { 40, 60, 84, 255 } })
    if met then
        UI.Text(p.x + 584, y + 14, 12, "今日已达标", S.col.green)
    end

    y = y + 96
    UI.Text(p.x + 32, y, 18, "② 早睡", d.sleptEarly and S.col.green or S.col.text)
    UI.Text(p.x + 32, y + 26, 13,
        d.sleptEarly and string.format("今天已打卡：明天领取步数时精粹 +%d%%",
            math.floor(Config.Health.earlySleepExpPct * 100))
        or string.format("今晚早点睡，点一下记录；明天领取步数时精粹 +%d%%",
            math.floor(Config.Health.earlySleepExpPct * 100)), S.col.dim)
    UI.Button("sleep_btn", p.x + 584, y + 6, 180, 44,
        d.sleptEarly and "已记录" or "记录今天早睡", function()
            if Save.CheckSleep(d) then
                UI.SetToast("已记录早睡，明天领步数时精粹加成生效", 2.4)
            end
        end, { fontSize = 15, enabled = not d.sleptEarly })

    y = y + 96
    UI.Text(p.x + 32, y, 18, "③ 深呼吸 / 冥想", S.col.text)
    local cdrLeft = Save.BuffLeft(d, "cdrBuffUntil")
    UI.Text(p.x + 32, y + 26, 13, string.format("静下来呼吸 %d 秒，完成后技能冷却 -%d%%（30 分钟，跨局生效）",
        Config.Health.meditateDur, math.floor(Config.Health.meditateCdrPct * 100)), S.col.dim)
    if cdrLeft > 0 then
        UI.Text(p.x + 32, y + 46, 12, string.format("当前加成剩余 %d 分 %d 秒",
            math.floor(cdrLeft / 60), math.floor(cdrLeft % 60)), S.col.green)
    end
    local mx = p.x + 496
    for _, dur in ipairs(Config.Health.meditateChoices) do
        local d2 = dur
        UI.Button("med_" .. dur, mx, y + 44, 84, 40, string.format("%d 秒", dur), function()
            S.meditate = { t = 0, dur = d2 }
        end, { fontSize = 14, fill = { 40, 48, 74, 255 }, stroke = { 110, 140, 210, 220 } })
        mx = mx + 90
    end

    y = y + 110
    local moveLeft = Save.BuffLeft(d, "moveBuffUntil")
    UI.Text(p.x + 32, y, 18, "④ 起身活动", S.col.text)
    UI.Text(p.x + 32, y + 26, 13,
        string.format("连续玩 %d 分钟会弹一次 30 秒的小提醒；站起来活动完，移速 +%d%%（10 分钟）",
            math.floor(Config.Health.playReminder / 60), math.floor(Config.Health.restMovePct * 100)),
        S.col.dim)
    UI.Text(p.x + 32, y + 46, 12, string.format("本局已累计游玩 %d 分钟 · 移速加成%s",
        math.floor((d.playSeconds or 0) / 60),
        moveLeft > 0 and string.format("剩余 %d 分 %d 秒", math.floor(moveLeft / 60), math.floor(moveLeft % 60))
            or "未激活"), moveLeft > 0 and S.col.green or S.col.dim)

    UI.Button("health_close", p.x + p.w - 180, p.y + p.h - 62, 148, 44, "关闭 (Esc)", function()
        S.healthTasks = false
    end, { fontSize = 15, fill = { 44, 92, 62, 255 } })
end

-- 导出
M.HEALTH_PANEL = HEALTH_PANEL
M.REST_PANEL = REST_PANEL
M.MED_PANEL = MED_PANEL
M.Inside = Inside
M.OverlayActive = OverlayActive
M.UpdateOverlays = UpdateOverlays
M.OverlayPointer = OverlayPointer
M.DrawOverlays = DrawOverlays
M.DrawHealth = DrawHealth

return M
