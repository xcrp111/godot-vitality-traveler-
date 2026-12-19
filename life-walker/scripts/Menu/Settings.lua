-- Menu/Settings.lua — 由 Menu.lua 拆分而来（纯搬家，逻辑未改）
local M = {}

local Menu, Audio, Config, Economy, KbLayout, S, Save, Sfx, UI

---@param d table
function M.Attach(d)
    Menu = d.Menu
    Audio = d.Audio
    Config = d.Config
    Economy = d.Economy
    KbLayout = d.KbLayout
    S = d.S
    Save = d.Save
    Sfx = d.Sfx
    UI = d.UI
end

local ApplyFps, SetRow, SetToggle, SetSeg, DrawSettings

local SETTINGS_TABS = {
    { id = "visual",  label = "画面与性能" },
    { id = "control", label = "操作手感" },
    { id = "combat",  label = "战斗显示" },
    { id = "data",    label = "数据与帮助" },
}

ApplyFps = function(data)
    data.fpsCap = data.fpsCap or 60
    if engine then engine.maxFps = data.fpsCap end
end

SetRow = function(y, title, hint)
    UI.Text(404, y + 6, 16, title, S.col.text)
    if hint then UI.Text(404, y + 28, 11, hint, S.col.dim) end
end

SetToggle = function(y, id, on, cb, onText, offText)
    UI.Button(id, 790, y, 120, 36, on and (onText or "开启") or (offText or "关闭"), function()
        cb(not on)
        Save.Write(S.data)
    end, {
        fontSize = 14,
        fill = on and { 40, 70, 52, 255 } or { 52, 34, 38, 255 },
        stroke = on and S.col.green or S.col.red,
    })
end

SetSeg = function(y, id, options, cur, cb)
    local x = 790
    for _, o in ipairs(options) do
        local active = (o[1] == cur)
        local val = o[1]
        UI.Button(id .. "_" .. tostring(val), x, y, 92, 36, o[2], function()
            cb(val)
            Save.Write(S.data)
        end, {
            fontSize = 14,
            fill = active and { 40, 70, 52, 255 } or { 36, 32, 48, 255 },
            stroke = active and S.col.green or S.col.line,
        })
        x = x + 98
    end
end

DrawSettings = function()
    local data = S.data
    local tab = S.settingsTab or "control"

    nvgBeginPath(S.ctx)
    nvgRect(S.ctx, 0, 0, Config.DESIGN_W, Config.DESIGN_H)
    nvgFillColor(S.ctx, nvgRGBA(0, 0, 0, 210))
    nvgFill(S.ctx)

    UI.Panel(200, 76, 880, 568, 18, { 28, 24, 38, 252 }, S.col.line, 1)
    UI.Text(232, 96, 26, "设置", S.col.gold)
    UI.Text(232, 128, 12, "本地保存，改动立即生效", S.col.dim)

    -- 左侧分类
    for i, t in ipairs(SETTINGS_TABS) do
        local y = 168 + (i - 1) * 58
        local active = (tab == t.id)
        UI.Button("set_tab_" .. t.id, 224, y, 160, 46, t.label, function()
            S.settingsTab = t.id
        end, {
            fontSize = 15,
            fill = active and { 42, 62, 84, 255 } or { 34, 30, 44, 255 },
            stroke = active and S.col.cyan or S.col.line,
            accent = active and S.col.cyan or nil,
        })
    end

    -- 分隔线
    UI.Panel(400, 150, 2, 462, 1, { 60, 56, 78, 255 })

    local y0 = 158
    local rowH = 62

    if tab == "visual" then
        local r = 1
        SetRow(y0 + (r - 1) * rowH, "帧率上限", "省电就选 30，流畅选 60/120")
        SetSeg(y0 + (r - 1) * rowH, "set_fps", { { 30, "30" }, { 60, "60" }, { 120, "120" } },
            data.fpsCap or 60, function(v)
                data.fpsCap = v
                ApplyFps(data)
            end)
        r = r + 1
        SetRow(y0 + (r - 1) * rowH, "低画质模式", "粒子、拖尾、残影减量，弱机更稳")
        SetToggle(y0 + (r - 1) * rowH, "set_lowq", data.lowQuality == true, function(v)
            data.lowQuality = v
        end)
        r = r + 1
        SetRow(y0 + (r - 1) * rowH, "屏幕震动", "受击/爆发时的镜头抖动")
        SetToggle(y0 + (r - 1) * rowH, "set_shake", data.screenShake ~= false, function(v)
            data.screenShake = v
        end)
        r = r + 1
        SetRow(y0 + (r - 1) * rowH, "伤害数字", "简化 = 更小更淡，减少画面干扰")
        SetSeg(y0 + (r - 1) * rowH, "set_dmg",
            { { "full", "完整" }, { "simple", "简化" }, { "off", "关闭" } },
            data.damageText or "full", function(v)
                data.damageText = v
            end)
        r = r + 1
        SetRow(y0 + (r - 1) * rowH, "背景音乐", "当前版本音频未启用，开关先保留")
        SetToggle(y0 + (r - 1) * rowH, "set_music", data.musicOn ~= false, function(v)
            Audio.SetEnabled(data, v)
        end, "开启", "关闭")
        r = r + 1
        local volume = data.musicVolume or 0.32
        SetRow(y0 + (r - 1) * rowH, "音量", string.format("当前 %d%%（0%% 等同静音）",
            math.floor(volume * 100 + 0.5)))
        UI.Button("vol_minus", 790, y0 + (r - 1) * rowH, 44, 36, "-", function()
            Audio.SetVolume(data, (data.musicVolume or 0.32) - 0.1)
            Save.Write(data)
        end, { fontSize = 20 })
        UI.Button("vol_plus", 842, y0 + (r - 1) * rowH, 44, 36, "+", function()
            Audio.SetVolume(data, (data.musicVolume or 0.32) + 0.1)
            Save.Write(data)
        end, { fontSize = 20 })
        for i = 1, 6 do
            local x = 896 + (i - 1) * 24
            local on = i <= math.floor(volume * 6 + 0.5)
            UI.Panel(x, y0 + (r - 1) * rowH, 20, 36, 5,
                on and { 48, 96, 110, 255 } or { 36, 32, 48, 255 },
                on and S.col.cyan or S.col.line, 1)
            local lv = i
            UI.Region("vol_seg_" .. i, x, y0 + (r - 1) * rowH, 20, 36, function()
                Audio.SetVolume(data, lv / 6)
                Save.Write(data)
            end, true)
        end
        r = r + 1
        SetRow(y0 + (r - 1) * rowH, "音效", "技能 / 命中 / 界面点击")
        SetToggle(y0 + (r - 1) * rowH, "set_sfx", data.sfxOn ~= false, function(v)
            Sfx.SetEnabled(v)
            Save.Write(data)
        end, "开启", "关闭")
        r = r + 1
        local sfxVol = data.sfxVolume or 0.8
        SetRow(y0 + (r - 1) * rowH, "音效音量", string.format("当前 %d%%",
            math.floor(sfxVol * 100 + 0.5)))
        for i = 1, 6 do
            local x = 896 + (i - 1) * 24
            local on = i <= math.floor(sfxVol * 6 + 0.5)
            UI.Panel(x, y0 + (r - 1) * rowH, 20, 36, 5,
                on and { 48, 96, 110, 255 } or { 36, 32, 48, 255 },
                on and S.col.cyan or S.col.line, 1)
            local lv = i
            UI.Region("sfxvol_seg_" .. i, x, y0 + (r - 1) * rowH, 20, 36, function()
                Sfx.SetVolume(lv / 6)
                Save.Write(data)
            end, true)
        end
    elseif tab == "control" then
        local r = 1
        SetRow(y0 + (r - 1) * rowH, "摇杆模式", "浮动 = 按在哪里就在哪里出现")
        SetSeg(y0 + (r - 1) * rowH, "set_joymode",
            { { "float", "浮动" }, { "fixed", "固定" } },
            data.joyMode == "fixed" and "fixed" or "float", function(v)
                data.joyMode = v
            end)
        r = r + 1
        SetRow(y0 + (r - 1) * rowH, "摇杆灵敏度", "高 = 轻推就走，低 = 更稳不容易飘")
        SetSeg(y0 + (r - 1) * rowH, "set_joysens",
            { { "low", "低" }, { "mid", "中" }, { "high", "高" } },
            data.joySensitivity or "mid", function(v)
                data.joySensitivity = v
            end)
        r = r + 1
        SetRow(y0 + (r - 1) * rowH, "拖尾跟随", "手指拖出圈子时摇杆基座跟着走")
        SetToggle(y0 + (r - 1) * rowH, "set_follow", data.joyFollow ~= false, function(v)
            data.joyFollow = v
        end)
        r = r + 1
        SetRow(y0 + (r - 1) * rowH, "长按施法阈值", "按住多久进入瞄准；越短越容易触发")
        SetSeg(y0 + (r - 1) * rowH, "set_aimhold",
            { { 0.15, "0.15s" }, { 0.22, "0.22s" }, { 0.30, "0.30s" } },
            data.aimHold or 0.22, function(v)
                data.aimHold = v
            end)
        r = r + 1
        SetRow(y0 + (r - 1) * rowH, "选位施法", "夹子/流星这类技能怎么定落点")
        SetSeg(y0 + (r - 1) * rowH, "set_aimmode",
            { { "button", "按键摇杆" }, { "screen", "屏幕位置" } },
            data.aimMode == "screen" and "screen" or "button", function(v)
                data.aimMode = v
            end)
        r = r + 1
        SetRow(y0 + (r - 1) * rowH, "瞄准指示", "长按技能时显示按键到手指的指示线")
        SetToggle(y0 + (r - 1) * rowH, "set_aimind", data.aimIndicator ~= false, function(v)
            data.aimIndicator = v
        end)
        r = r + 1
        SetRow(y0 + (r - 1) * rowH, "自动攻击", "进入普攻范围后自动出刀；关掉只能手动点普攻")
        SetToggle(y0 + (r - 1) * rowH, "set_auto", data.autoAttack ~= false, function(v)
            data.autoAttack = v
        end)
        r = r + 1
        SetRow(y0 + (r - 1) * rowH, "按键布局", "摇杆/技能键/取消施法框的位置和大小")
        UI.Button("set_layout", 790, y0 + (r - 1) * rowH, 190, 36, "打开编辑器", function()
            KbLayout.Open()
        end, { fontSize = 15 })
    elseif tab == "combat" then
        local r = 1
        SetRow(y0 + (r - 1) * rowH, "普攻范围预览", "常驻显示普攻的扇形/射线")
        SetToggle(y0 + (r - 1) * rowH, "set_range", data.showSkillRange ~= false, function(v)
            data.showSkillRange = v
        end)
        r = r + 1
        SetRow(y0 + (r - 1) * rowH, "怪物血条", "关掉可以更看清弹幕")
        SetToggle(y0 + (r - 1) * rowH, "set_hpbar", data.enemyHpBar ~= false, function(v)
            data.enemyHpBar = v
        end)
        r = r + 1
        SetRow(y0 + (r - 1) * rowH, "敌方预警加强", "Boss/精英的红圈更亮更粗")
        SetToggle(y0 + (r - 1) * rowH, "set_warn", data.bossWarn ~= false, function(v)
            data.bossWarn = v
        end)
        r = r + 1
        SetRow(y0 + (r - 1) * rowH, "命中反馈", "攻击命中时的闪白与火花（固定开启）")
        UI.Text(790, y0 + (r - 1) * rowH + 10, 14, "已开启", S.col.dim)
        r = r + 1
        SetRow(y0 + (r - 1) * rowH, "战斗内暂停", "屏幕右上角「暂停」按钮 / Esc")
        UI.Text(790, y0 + (r - 1) * rowH + 10, 14, "始终可用", S.col.dim)
    else
        local r = 1
        SetRow(y0 + (r - 1) * rowH, "按键布局", "调整摇杆、技能键、取消施法框")
        UI.Button("set_layout2", 790, y0 + (r - 1) * rowH, 190, 36, "打开编辑器", function()
            KbLayout.Open()
        end, { fontSize = 15 })
        r = r + 1
        SetRow(y0 + (r - 1) * rowH, "图鉴", "怪物 / 强化 / 技能 / 状态与道具 / 宠物")
        UI.Button("set_codex", 790, y0 + (r - 1) * rowH, 190, 36, "打开图鉴", function()
            S.settings = false
            S.compendium = true
        end, { fontSize = 15 })
        r = r + 1
        SetRow(y0 + (r - 1) * rowH, "恢复默认设置", "只重置画面/操作/战斗开关，不动存档")
        UI.Button("set_defaults", 790, y0 + (r - 1) * rowH, 190, 36, "恢复默认", function()
            local def = Save.Defaults()
            for _, k in ipairs({ "fpsCap", "lowQuality", "screenShake", "damageText",
                "joySensitivity", "aimHold", "autoAttack", "aimIndicator",
                "showSkillRange", "enemyHpBar", "bossWarn", "aimMode", "joyMode", "joyFollow" }) do
                data[k] = def[k]
            end
            ApplyFps(data)
            Save.Write(data)
            UI.SetToast("设置已恢复默认", 1.6)
        end, { fontSize = 15 })
        r = r + 1
        SetRow(y0 + (r - 1) * rowH, "清空存档", "等级、精粹、金币、关卡进度全部重置，不可恢复")
        if S.settingsWipeConfirm then
            UI.Button("set_wipe_yes", 790, y0 + (r - 1) * rowH, 92, 36, "确认清空", function()
                S.settingsWipeConfirm = false
                local fresh = Save.Fresh()
                Save.Write(fresh)
                S.data = fresh
                ApplyFps(S.data)
                UI.SetToast("存档已清空", 1.6)
            end, { fontSize = 14, fill = { 96, 34, 40, 255 }, stroke = S.col.red })
            UI.Button("set_wipe_no", 890, y0 + (r - 1) * rowH, 92, 36, "取消", function()
                S.settingsWipeConfirm = false
            end, { fontSize = 14 })
        else
            UI.Button("set_wipe", 790, y0 + (r - 1) * rowH, 190, 36, "清空存档", function()
                S.settingsWipeConfirm = true
            end, { fontSize = 15, fill = { 52, 34, 38, 255 }, stroke = S.col.red })
        end
        r = r + 1
        UI.Text(404, y0 + (r - 1) * rowH + 4, 12,
            string.format("版本 v%s · 职业 %s Lv.%d · 精粹 %s · 账号 Lv.%d · 关卡 1~%d",
                Config.VERSION, Config.Class().name, Save.ClassLevel(data),
                UI.FormatNumber(Economy.Essence(data)), Economy.AccountLevel(data), data.unlocked), S.col.dim)
    end

    -- 底部：说明 + 关闭
    UI.Text(224, 600, 12,
        "Esc / 点「关闭」返回；设置改动会立刻写进本地存档", S.col.dim)
    UI.Button("set_close", 920, 588, 140, 38, "关闭 (Esc)", function()
        S.settings = false
        S.settingsWipeConfirm = false
    end, { fontSize = 15, fill = { 44, 92, 62, 255 } })
end

-- 导出
M.SETTINGS_TABS = SETTINGS_TABS
M.ApplyFps = ApplyFps
M.SetRow = SetRow
M.SetToggle = SetToggle
M.SetSeg = SetSeg
M.DrawSettings = DrawSettings

return M
