-- Story.lua — 序章与关卡节点的剧情演出
--
-- 表现参考常见 JRPG / 视觉小说：
--   ① 章节标题卡（黑场 → 标题淡入 → 淡出）
--   ② 对话框：角色名条 + 逐字显示 + 继续箭头闪烁
--   ③ 角色站位：主角在左、导师在右，说话的人亮、旁听的人暗
--   ④ 立绘暂用「方块剪影」占位（有素材后只换 DrawFigure 里的画法）
--
-- 只在指定关卡首次进入时触发，记录写进存档 storySeen。
local UI = require "UI"
local S = require "State"
local Config = require "Config"

local Story = {}

local function P(speaker, text)
    return { speaker = speaker, text = text }
end

Story.CAST = {
    hero = { name = "主角", color = { 150, 220, 255 }, side = "left" },
    mentor = { name = "导师", color = { 255, 205, 140 }, side = "right" },
    unknown = { name = "？？？", color = { 200, 160, 255 }, side = "right" },
}

-- 关卡节点 → { title, subtitle, pages }
-- 测试期：一段剧情对应一关（第 1 关序章、第 2 关第一章 …），
-- 正式版再决定放在哪些 Boss 关之后。
Story.Levels = {
    [1] = {
        title = "序章 · 坠入内境",
        subtitle = "又是一个熬到凌晨的夜",
        pages = {
            P("none", "凌晨三点十七分。手机屏幕的光打在天花板上，像一小块发烫的月亮。"),
            P("hero", "……第三周了。眼睛明明酸得睁不开，可一闭眼，脑子就开始吵。"),
            P("hero", "桌上还堆着昨天的外卖盒，水杯是空的——今天好像一口水都没喝。"),
            P("none", "体检报告压在键盘下面，你还没拆。医生说「注意作息」的时候，你笑着点头。"),
            P("hero", "「明天一定早睡。」这句话我说了三年。"),
            P("none", "你终于放下手机，闭上眼。世界翻了个面。"),
            P("hero", "……这不是梦。有风，有冷意，脚下的地面在……颤？"),
            P("none", "你蹲下身，把手按在地上。它钝钝地跳着，一下、一下，像某种心跳。"),
            P("unknown", "别怕。你不是掉进了梦。你是掉进了「内境」——每个生命体内的镜像世界。"),
            P("hero", "谁？谁在那？"),
            P("mentor", "前任生命行者。你可以叫我导师——虽然我更希望你叫我「前任」，因为「行者」这两个字，你以后是要背起来的。"),
            P("hero", "等等，我的内境？这里明明……这么乱。"),
            P("none", "远处的天幕裂着缝，缝里漏出灰白的雾。塌了一半的墙，地上有水渍，也有别的、说不上来的东西在缓慢地爬。"),
            P("mentor", "因为你的生活乱了。熬夜、久坐、忘记喝水、把情绪往下压——这些在内境里不会消失，它们会长大，长成「病魔」。"),
            P("hero", "所以……我身体里有怪物？"),
            P("mentor", "不是「怪物」，是「走了样的一部分」。它们本来该是你的免疫、你的修复、你的节律。失衡把它们推歪了。"),
            P("mentor", "记住这一点，{name}：我们不是屠夫，是医者。打倒是手段，看懂才是目的。"),
            P("hero", "为什么是我？"),
            P("mentor", "因为你有「意识投射」体质——罕见，但不是独一无二。这样的人能走进自己的内境，也能替别人走进去。"),
            P("mentor", "更重要的是：你是自己的第一个病人。"),
            P("hero", "……我？"),
            P("mentor", "让这里恢复秩序，现实里的你，也会跟着好起来。这不是励志话术，是这条路的规矩。"),
            P("none", "雾里忽然闪过一点黄。很细，像眼睛，又像火苗，一闪就没了。"),
            P("hero", "刚才那是什么？"),
            P("mentor", "你欠下的债，来打招呼了。别急，现在还打不过它。"),
            P("mentor", "跟我来。从脉动神殿开始，我教你怎么走路、怎么看见、怎么还债。"),
            P("mentor", "第一步：把你的名字告诉我。走进内境的人，得先认得自己。"),
        },
    },
    [2] = {
        title = "第一章 · 脉动神殿",
        subtitle = "现实与内境的交界",
        pages = {
            P("none", "路很长。你踩着发光的石阶往上，两侧是望不到底的暗。石阶的每一步都轻轻震一下，和你的脉搏同频。"),
            P("hero", "这些台阶……好像跟着我的心跳在亮。"),
            P("mentor", "因为它就是你的心跳。脉动神殿不建在什么地方，它建在「你还活着」这件事上。"),
            P("none", "尽头是一座不高的殿。柱子是半透明的，里面能看见缓慢流动的光；悬着几盏灯，不烧火，只是悬着。"),
            P("none", "殿中央有一口井。水面很静，静得像一块玻璃。"),
            P("mentor", "欢迎来到脉动神殿。现实与内境的交界，所有生命行者的归宿。"),
            P("hero", "「所有」……还有别人？"),
            P("mentor", "有过。现在大概还有几个，散在各自的深处，忙着自己的病。"),
            P("hero", "他们最后都怎么样了？"),
            P("mentor", "有的治好了自己，回现实里好好过日子去了——这是最好的结局，也是唯一的好结局。"),
            P("mentor", "……有的修好了内境，却不肯改生活。三个月后，我在这儿看见了他们新的病魔，比原来更凶。"),
            P("hero", "修好内境还不够？"),
            P("mentor", "内境是你的镜子，不是你的药。你能把镜子擦干净，但脸还是那张脸。"),
            P("mentor", "所以这里的规矩只有一条：内境里赢一次，现实里改一点。两条腿走路。"),
            P("hero", "……听起来比打怪难。"),
            P("mentor", "难得多。打怪有血条，改习惯没有。"),
            P("none", "导师走到井边，指给你看。井水并不清澈，浮着一层细灰，偶尔有气泡从底下冒上来。"),
            P("mentor", "这口井叫「现实之井」。你在现实里做的每件小事，都会滴进来一滴水。"),
            P("mentor", "今天走的路、喝的水、睡的觉——井水会记住。"),
            P("hero", "那现在这么脏，是因为我……"),
            P("mentor", "因为你很久没往里滴水了。"),
            P("mentor", "内境分三层：最外面是「回廊」，走记忆和情绪；中间是各个「领域」，管着你的器官和节律；最深的地方，我一会儿再告诉你。"),
            P("hero", "病魔住在哪？"),
            P("mentor", "住在领域里。哪块失衡，就长在哪块。"),
            P("mentor", "第一站——体温调节领域。那里现在被一对双生子占着：寒与热。"),
            P("hero", "它们……很强吗？"),
            P("mentor", "不算强，但很难缠。一个让你发冷，一个让你出汗，交替着来。"),
            P("mentor", "别硬扛。冷热交替的时候，先退开，等节律回来再上。这是行者的第一条保命经验。"),
            P("hero", "我记住了。"),
            P("mentor", "还有——{name}，进去之后你会想「只是游戏罢了」。"),
            P("mentor", "别这么想。你在这儿受的每一分疼，都是真实发生过的。"),
            P("mentor", "准备好了，就推开那扇门。"),
        },
    },
    [3] = {
        title = "第二章 · 失衡之影",
        subtitle = "你第一次看清病魔的来处",
        pages = {
            P("none", "体温调节领域的门在身后合上。你的手还在抖，一半是累，一半是冷。"),
            P("hero", "……它们散了。散的时候，好像还有点不甘心。"),
            P("mentor", "不甘心是对的。它们不是被打败的敌人，是被劝回正轨的孩子。"),
            P("hero", "我刚才看清了一件事——寒热魔的招式，我全都熟。"),
            P("mentor", "哦？"),
            P("hero", "它先冻我，再猛地烤我。那种感觉，跟我半夜踢被子、又被空调吹醒，一模一样。"),
            P("mentor", "继续说。"),
            P("hero", "还有它身上那层白霜……像冰可乐罐子外面的水汽。我上个月几乎每天一杯，配着通宵。"),
            P("none", "导师没有立刻接话。他抬手，在半空中拨了一下，雾里浮起几帧画面：一个趴在桌上睡着的人，一盏没关的灯，一台一直转的空调。"),
            P("mentor", "内境不会凭空造敌人。它只会把你做过的事，改个样子还给你。"),
            P("hero", "所以我打它，其实是在打我自己。"),
            P("mentor", "是打你自己的「结果」。这两件事，差别很大。"),
            P("mentor", "打自己会恨自己。打结果，你才会想去改过程。"),
            P("hero", "……那它们是不是本来想帮我？"),
            P("mentor", "对。寒是想收住你的热量，热是想把寒气赶出去。它们做得都对，只是做得太用力。"),
            P("mentor", "失衡不是「坏了」，是「过了」。记住这个词——以后你遇到的每一个病魔，都能用它解释。"),
            P("none", "右侧的墙忽然浮出一道光。光里有个模糊的轮廓，像个背对着你的人影，很快又散了。"),
            P("hero", "那个是什么？"),
            P("mentor", "回廊里的影子。你还没走到那儿，先别管。"),
            P("hero", "……导师，我问个问题。"),
            P("hero", "你为什么还留在这里？你不是已经治好了吗？"),
            P("none", "雾慢了下来。导师的影子在原地站了很久。"),
            P("mentor", "因为我治好的是我自己。而这里每多一个走进来的孩子，我就多一分……走不掉的理由。"),
            P("mentor", "走吧。下一站是能量代谢领域。那里会教你别的东西——关于「你明知道该停，却停不下来」。"),
        },
    },
    [4] = {
        title = "第三章 · 现实之井",
        subtitle = "虚拟的战斗，现实的力量",
        pages = {
            P("none", "回到神殿时，井边多了一圈淡淡的刻度，像是谁用指尖在水面上划出来的。"),
            P("hero", "这又是什么？"),
            P("mentor", "契约。内境不会白给你力量——你从这儿拿走的，得用现实里的行动换。"),
            P("hero", "具体怎么做？"),
            P("mentor", "三步：走够路、喝够水、按时睡。做到哪一步，井水就清哪一步。"),
            P("hero", "就这么简单？"),
            P("mentor", "简单，但不容易。简单的事做一百天，比难的事做一天难得多。"),
            P("none", "你低头看井。水面下浮着一层很薄的、缓慢下沉的灰。"),
            P("hero", "如果我不做呢？"),
            P("mentor", "那你在内境里拿到的力量会慢慢褪掉。打过的关还在，但你身上的东西会一点点被收回去。"),
            P("hero", "听起来很亏。"),
            P("mentor", "是很亏。可你有没有想过——为什么游戏里的角色越打越强，现实里的你却越熬越虚？"),
            P("mentor", "因为大部分游戏，把你从生活里抽出来。这条路相反：它把你送回去。"),
            P("none", "导师蹲下，把手伸进井水，捞起一捧。水从他指缝里漏下去，落回井里，声音很轻。"),
            P("mentor", "我以前有个学生。他很能打，进度比我快得多。"),
            P("hero", "后来呢？"),
            P("mentor", "他从不做契约。他说「我在里面练就够了」。三个月后，他的内境亮得像座宫殿，人瘦得走不动路。"),
            P("mentor", "他走的那天跟我说：早知道，我宁愿一开始就慢一点。"),
            P("hero", "……"),
            P("mentor", "所以我从不夸你们打得快。我只问：你今天喝水了吗？"),
            P("none", "你忽然想起桌上那个空水杯。奇怪的是，它此刻清晰得不像记忆。"),
            P("hero", "……我回去就喝。"),
            P("mentor", "很好。这句话，比打赢一场架值钱。"),
            P("mentor", "对了，殿后有一小片地——我们叫它「生命之种」。种下去的东西，要等时间，也等你去照顾。"),
            P("mentor", "会种地的人，通常也更容易学会照顾自己。这话不是我说的，是历代行者说的。"),
        },
    },
    [5] = {
        title = "第四章 · 自己的影子",
        subtitle = "每一只病魔，都是你生活的一部分",
        pages = {
            P("none", "越往深处走，地面越像皮肤。踩上去有回弹，能看见极细的、光一样的河流在下面走——那是血。"),
            P("hero", "这里……安静得有点吓人。"),
            P("mentor", "越深的地方越安静。真正危险的东西不吵。"),
            P("none", "前方的暗里站起身一个轮廓。它没有脸，只有一双很熟悉的、疲惫的眼睛。"),
            P("hero", "等等——它的动作，我认得。"),
            P("none", "它抬起手，摸了一下自己的后颈；然后低头，盯着手心看了很久。"),
            P("hero", "那是我。凌晨四点盯着手机的样子。"),
            P("mentor", "不对。那是你凌晨四点的样子，被这里记住之后长出来的形状。"),
            P("hero", "我们……要对它动手吗？"),
            P("mentor", "你想动手吗？"),
            P("hero", "我不知道。看着它，我只觉得……有点想哭。"),
            P("mentor", "那就先别动。看清它，比打倒它重要——这句话我第一晚就跟你说过，现在你才真的听懂。"),
            P("none", "影子慢慢转过身。它背后的地上拖着一条很长的、拖沓的痕迹，像一条被反复踩过的路。"),
            P("mentor", "那是你的习惯。它的长度，等于你重复同一件事的次数。"),
            P("hero", "这么长……"),
            P("mentor", "重复一年，就这么长。它不会因为你今天早睡一次就变短。"),
            P("hero", "那我做什么才有用？"),
            P("mentor", "让它不再变长。然后，一天一天，让它慢慢退回去。"),
            P("none", "你站直了。很奇怪，你没有举武器。你只是往前走了两步，看着那双疲惫的眼睛。"),
            P("hero", "……对不起。"),
            P("mentor", "很好。这声对不起，你说的不是对它，是对你自己。"),
            P("mentor", "再往里，就是最深的地方了。那里有一个东西，谁也没赢过。"),
            P("hero", "你也没赢过？"),
            P("mentor", "没人赢过。但很多人学会了怎么跟它共处一辈子。"),
        },
    },
    [6] = {
        title = "终章 · 熵增",
        subtitle = "在无序里创造有序",
        pages = {
            P("none", "最深处没有地面，也没有天。脚下浮着无数细小的、正在散开的光点，像一场缓慢的雪。"),
            P("mentor", "到了。这里叫「熵增」。"),
            P("hero", "……它好像什么都不是。"),
            P("mentor", "它本来什么都不是。它只是「东西会散」这件事本身。"),
            P("mentor", "房间会乱，身体会老，热情会凉。不需要理由，只要时间。"),
            P("hero", "那我们来这儿干嘛？"),
            P("mentor", "因为你有另一件事：你可以把散开的东西，重新聚起来。"),
            P("none", "导师抬起手，那些飘散的光点在他掌心附近慢了下来，绕成一个很慢的、很稳的圈。"),
            P("mentor", "整理房间、按点睡觉、记得喝水、在难过的时候把自己拉回来——这些事，全都逆着熵。"),
            P("mentor", "它们微小、重复、没人喝彩。但它们合起来，就叫「生命脉冲」。"),
            P("hero", "……所以你们叫生命行者。"),
            P("mentor", "对。不是因为我们能消灭混乱，是因为我们每天都在重新创造秩序。"),
            P("hero", "那我赢不了它？"),
            P("mentor", "赢不了。但它也赢不了你——只要你还愿意一天一天地来。"),
            P("none", "光点开始加速，视野被撑开。导师的影子在变淡，像被水洗过。"),
            P("hero", "导师！"),
            P("mentor", "别找我。我只是前任。"),
            P("mentor", "后面的路没有我，也走得下去——你已经有名字了，{name}。"),
            P("mentor", "记得两件事：赢一次就改一点；看不明白的敌人，先别急着打。"),
            P("none", "光散去的时候，我听见了久违的闹钟。"),
            P("hero", "……天亮了。"),
            P("none", "房间还是乱的那间房。窗外有光，桌上那个空水杯，还摆在原来的位置。"),
            P("none", "你走过去，把它拿起来，去接了第一杯水。"),
            P("none", "——生命行者的征途，就从这一杯水开始。"),
        },
        ending = "生命行者的征途，从今天的这一步开始",
    },
}
local st = {
    pages = nil,       -- 当前整段（含 title）
    phase = "dialog",  -- "title" | "dialog"
    titleT = 0,
    index = 1,
    chars = 0,
    onDone = nil,
    blipT = 0,
}

local SPEED = 32          -- 每秒显示字数
local TITLE_TIME = 2.2    -- 标题卡停留时长

function Story.IsOpen()
    return st.pages ~= nil
end

function Story.Phase()
    return st.pages and st.phase or nil
end

--- 播放一组剧情（可以只给 pages 数组，兼容旧调用）
function Story.Play(segment, onDone)
    if type(segment) == "table" and segment.pages then
        st.pages = segment.pages
        st.title = segment.title
        st.subtitle = segment.subtitle
        st.ending = segment.ending
    else
        st.pages = segment
        st.title = nil
        st.subtitle = nil
        st.ending = nil
    end
    if not st.pages or #st.pages == 0 then
        st.pages = nil
        if onDone then onDone() end
        return
    end
    st.phase = st.title and "title" or "dialog"
    st.titleT = 0
    st.index = 1
    st.chars = 0
    st.onDone = onDone
    st.blipT = 0
end

--- 点一下：标题卡 → 进入对白；对白 → 补全 / 翻页
function Story.Advance()
    if not st.pages then return end
    if st.phase == "title" then
        st.phase = "dialog"
        st.titleT = TITLE_TIME
        return
    end
    local page = st.pages[st.index]
    local total = utf8.len(page.text) or #page.text
    if math.floor(st.chars) < total then
        st.chars = total
        return
    end
    st.index = st.index + 1
    st.chars = 0
    if st.index > #st.pages then
        local cb = st.onDone
        st.pages = nil
        st.onDone = nil
        if cb then cb() end
    end
end

--- 直接跳过整段
function Story.Skip()
    local cb = st.onDone
    st.pages = nil
    st.onDone = nil
    if cb then cb() end
end

function Story.Update(dt)
    if not st.pages then return end
    dt = dt or 0
    if st.phase == "title" then
        st.titleT = st.titleT + dt
        if st.titleT >= TITLE_TIME + 0.8 then
            -- 标题卡自然结束
            st.phase = "dialog"
        end
        return
    end
    local page = st.pages[st.index]
    local total = utf8.len(page.text) or #page.text
    local before = math.floor(st.chars)
    st.chars = math.min(total, st.chars + SPEED * dt)
    -- 打字音效：每 4 个字轻响一下
    if math.floor(st.chars) > before then
        st.blipT = st.blipT - dt
        if st.blipT <= 0 and math.floor(st.chars) < total then
            st.blipT = 0.09
            pcall(function()
                require("Sfx").Play("ui_click", { gain = 0.18 })
            end)
        end
    end
end

local function PlayerName()
    local d = S.data
    if d and type(d.playerName) == "string" and d.playerName ~= "" then return d.playerName end
    return "主角"
end

Story.FormatText = function(text)
    if not text then return "" end
    return (text:gsub("{name}", PlayerName()))
end

local function VisibleText(text, n)
    n = math.floor(n)
    if n <= 0 then return "" end
    local total = utf8.len(text) or #text
    if n >= total then return text end
    local cut = utf8.offset(text, n + 1)
    return cut and text:sub(1, cut - 1) or text
end

--- 占位立绘：有正式立绘后只改这一个函数
local function DrawFigure(cx, feetY, color, active)
    local w, h = 132, 196
    local a = active and 255 or 96
    local fa = math.floor(a * 0.30)
    local sa = math.floor(a * 0.85)
    -- 身体
    UI.Panel(cx - w / 2, feetY - h, w, h, 14,
        { color[1], color[2], color[3], fa },
        { color[1], color[2], color[3], sa }, 2)
    -- 头
    UI.Circle(cx, feetY - h - 28, 30,
        { color[1], color[2], color[3], fa },
        { color[1], color[2], color[3], sa }, 2)
    -- 眼睛两个点（占位也能看出朝向）
    UI.Circle(cx - 10, feetY - h - 32, 3.5, { 250, 250, 255, a })
    UI.Circle(cx + 10, feetY - h - 32, 3.5, { 250, 250, 255, a })
    -- 脚下投影
    nvgBeginPath(S.ctx)
    nvgEllipse(S.ctx, cx, feetY + 6, 62, 10)
    nvgFillColor(S.ctx, nvgRGBA(0, 0, 0, math.floor(a * 0.35)))
    nvgFill(S.ctx)
end

local function DrawTitleCard(W, H)
    local k = math.min(1, st.titleT / 0.5)                 -- 淡入
    local out = st.titleT > TITLE_TIME and 1 or 0
    local fade = out == 1 and math.max(0, 1 - (st.titleT - TITLE_TIME) / 0.8) or k
    local a = math.floor(255 * fade)
    UI.FillScreen({ 4, 6, 10, 255 })
    if a <= 0 then return end
    UI.Text(W / 2, H / 2 - 30, 46, st.title or "", { 235, 240, 250, a },
        NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    if st.subtitle then
        local la = math.max(0, math.floor(a * 0.62))
        UI.Text(W / 2, H / 2 + 40, 16, st.subtitle, { 200, 210, 225, la },
            NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    end
    UI.Text(W / 2, H - 90, 12, "点击继续", { 200, 200, 215, math.floor(a * 0.5) },
        NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
end

local function DrawDialog(W, H)
    local page = st.pages[st.index]
    page = { speaker = page.speaker, text = Story.FormatText(page.text) }
    local speaker = Story.CAST[page.speaker]
    local narration = page.speaker == "none"

    -- 电影黑边 + 压暗
    UI.FillScreen({ 4, 6, 10, 170 })
    UI.Panel(0, 0, W, 56, 0, { 0, 0, 0, 200 })
    UI.Panel(0, H - 56, W, 56, 0, { 0, 0, 0, 200 })

    -- 占位立绘：主角左、导师右；说话的亮
    local heroActive = page.speaker == "hero"
    local mentorActive = page.speaker == "mentor" or page.speaker == "unknown"
    if not narration then
        DrawFigure(300, 470, Story.CAST.hero.color, heroActive)
        DrawFigure(980, 470, Story.CAST.mentor.color, mentorActive)
    end

    -- 对话框
    local boxW, boxH = 980, 200
    local x = (W - boxW) / 2
    local y = H - boxH - 78
    UI.Panel(x, y, boxW, boxH, 16, { 18, 18, 28, 244 }, S.col.line, 1)

    -- 角色名条（旁白不显示名字）
    local text
    if narration then
        text = VisibleText(page.text, st.chars)
        UI.TextBox(x + 44, y + 54, boxW - 88, 21, text, { 214, 220, 232 })
    else
        local name = speaker and speaker.name or ""
        if page.speaker == "hero" then name = PlayerName() end
        local color = speaker and speaker.color or S.col.gold
        local nameChars = utf8.len(name) or #name
        UI.Panel(x + 40, y - 24, 34 + nameChars * 20, 42, 10,
            { color[1], color[2], color[3], 46 }, { color[1], color[2], color[3], 200 }, 1)
        UI.Text(x + 40 + (17 + nameChars * 10), y - 3, 20, name, color,
            NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        text = VisibleText(page.text, st.chars)
        UI.TextBox(x + 44, y + 52, boxW - 88, 21, text, S.col.text)
    end

    -- 页码
    UI.Text(x + boxW - 40, y + 16, 12,
        string.format("%d / %d", st.index, #st.pages), { 150, 155, 170 },
        NVG_ALIGN_RIGHT + NVG_ALIGN_TOP)

    -- 继续箭头（闪烁）
    local total = utf8.len(page.text) or #page.text
    local done = math.floor(st.chars) >= total
    if done then
        local blink = 0.55 + 0.45 * math.sin((S.time or 0) * 6)
        local ay = y + boxH - 30 + math.floor(math.sin((S.time or 0) * 6) * 2)
        UI.Text(x + boxW - 44, ay, 16, st.index == #st.pages and "结束 ▼" or "继续 ▼",
            { 220, 226, 240, math.floor(200 * blink) },
            NVG_ALIGN_RIGHT + NVG_ALIGN_MIDDLE)
    end

    -- 跳过
    local skip = Story.SkipRect()
    UI.Panel(skip.x, skip.y, skip.w, skip.h, 8, { 40, 36, 50, 225 }, S.col.line, 1)
    UI.Text(skip.x + skip.w / 2, skip.y + skip.h / 2, 13, "跳过剧情", S.col.dim,
        NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
end

function Story.SkipRect()
    return { x = 640 + 490 - 150, y = 60, w = 110, h = 34 }
end

function Story.HitSkip(dx, dy)
    local r = Story.SkipRect()
    return dx >= r.x and dx <= r.x + r.w and dy >= r.y and dy <= r.y + r.h
end

function Story.Draw()
    if not st.pages then return end
    local W, H = Config.DESIGN_W, Config.DESIGN_H
    if st.phase == "title" then
        DrawTitleCard(W, H)
    else
        DrawDialog(W, H)
    end
    UI.Region("story_click", 0, 0, W, H, function()
        Story.Advance()
    end, true)
end

--- 进入关卡时调用：首次到达指定节点就播对应剧情
function Story.MaybeShowLevel(level, data)
    local seg = Story.Levels[level]
    if not seg or not data then return false end
    data.storySeen = data.storySeen or {}
    local key = tostring(level)
    if data.storySeen[key] then return false end
    Story.Play(seg, function()
        data.storySeen[key] = true
        local ok, Save = pcall(require, "Save")
        if ok and Save and Save.Write then pcall(Save.Write, data) end
    end)
    return true
end

return Story
