# 层间地图 / 局内地图 / 机遇系统 · 交付说明（2026-12-03 更新）

> 分支：`dev1(chen)`　作者：chen　最近一轮累计：2026-11-09 ~ 2026-12-03
> 配套文件：设计说明 [`ACT_MAP.md`](ACT_MAP.md)、待办 [`ACT_MAP_TODO.md`](ACT_MAP_TODO.md)
> **代码仍未接进真流程**——没改 `Run.lua` / `Screens.lua`，全部在 `scripts/` 新增模块 + `dev/` 回归与预览里。

## 0. 上会只讲四句话

1. **层卡在高关卡不会退化成「全是轻松」了**——目标强度 30 关封顶，无尽 21–60 关的档位从 71/48/7/0 变成 55/60/11/0，而主线一个数没动。
2. **「每日一卦」的核心逻辑做完了**——64 卦全覆盖、三钱法概率与教材一致、同一天永远同一卦；三条硬规则（不断言未来 / 不涉及具体人 / 零数值产出）由测试守着。
3. **两件都只差一层界面**：接真流程与接每日一卦都要改 `Screens`，属于同一批活，需要 team 定时机。
4. **三张卡第一次「后面接谁」不一样了**（2026-12-03）：每张卡按自己的打斗强度给下一层留一条后果（歇够了 / 照常 / 惊动巢穴 / 血债）。不改拓扑、不动关卡顺序，纯数据 + 卡面一行；真流程接上时调一个函数就行。

---

## 1. 这一轮交付了什么

| 提交 | 内容 |
|---|---|
| `8fc0aab` | 层间地图（幕结构、层卡三选一）+ 局内节点图 + 机遇系统 P0 |
| `bfd1ec8` | `DevActMap` 加分组进度打印 |
| `4b1e713` | `DevActMapView`：层卡 / 节点图可视化预览 |
| `7b94235` | 卡片上的 event 格改叫「机遇占位」 |
| `840c38e` | 重裁字体子集（缺 132 字形 → 0）+ 层卡风险徽标提权 |
| `dc86218` | 归一阶梯补 `mixed→elite`，第 20 关不再三张全「轻松」 |
| `64824fb` | `DevActMap` 补「三张卡风险档不全同名」回归护栏 |
| `833e375` | **M1 帕累托消解** + **M2 收益分档**（支配卡 59 → 0，银币总量 +1.2%） |
| `5b946e0` | **B1 同档拆分**：三张卡同档 22/200 → 0，并给相对档名打小圆点 |
| `0e2f68d` | 机遇池 16 → **22 条 / 35 个选项**，扣银币成为真正的代价 |
| `2e1a32e` | 底栏星级 11→13px 并提亮；`plain` 词条文案改清楚 |
| `43bfdd9` | 徽标下移 4px、纹章 40→36、副标题提亮、说明区右移加宽 |
| `0465641` / `2422673` | 无尽等效关卡诊断（含逐关最低 risk，只打印不断言） |
| `2273123` / `bd3b991` | 文档：TODO 与设计说明对齐代码 |
| `4df5202` | 轴布抽取成纯函数 `ActMap.AxisLayout` + 10 条断言（行为保持的重构） |
| `b727dd2` | **跨层回响**：每张层卡挂一条「下一层影响」，卡面可见 + 23 条断言 |

### 文件清单

```
scripts/ActMap.lua       幕 / 层卡三选一 / 局内节点图生成
scripts/Opportunity.lua  机遇池（2 个地图节点 + 村落掉落 + 命运「搏」）
dev/DevActMap.lua        纯逻辑回归（1600+ 断言，failures 必须 = 0）
dev/DevActMapView.lua    层卡 / 节点图可视化预览（截图用）
docs/ACT_MAP.md          设计说明 + 三步接入指引
docs/ACT_MAP_TODO.md     待办 / 拍板清单（P0/P1/P2）
docs/ACT_MAP_README.md   本文件
```

---

## 2. 三个模块在做什么

- **幕（Act）**：每 5 关一幕，幕末给奖励。`ActMap.ActOfLevel / ActProgress / IsActEnd / ActEndReward`
- **层卡三选一**：进关前给 3 张卡（模板 × 词条），每张卡带 `risk`（相对目标强度的偏移）与「全清期望银币」，并按风险分「轻松 / 常规 / 吃紧 / 险恶」四档
- **局内节点图**：4×4 格子，金框标机遇房 / 死胡同，`GenerateLayer` 出 `grid + edges`
- **机遇系统**：事件房换成机遇池抽取，含「得偿所愿 · 搏」这类带代价的选项，以及战斗房清完 12% 概率的村落掉落

### 层卡生成时做的三次「整体修复」（顺序不能乱）

`ActMap.RollCards` 抽完三张后依次跑：

1. `RepairPareto` —— 消掉「既更难、又给得更少」的支配卡（先拆强度撞车，再补银币，补不起就降一级）
2. `AssignSilverTiers` —— 按三张卡的相对排名打 1~3 星（偏少 / 一般 / 偏多）
3. `BreakLabelCollapse` —— 三张卡落在同一强度档时，把组内最低降一档、最高升一档

> **注意**：B1 会让档名「漂移」（同一张卡在不同三张里可能叫不同名字），所以**卡面上的 `risk` 数字不能省**——它是玩家看到绝对强度的唯一渠道。

---

## 3. 怎么验

### 3.1 纯逻辑回归（0.6 秒，先跑这个）

```bat
F:\_vt_tools\py\python.exe F:\_vt_tools\run_lua.py F:\godot-vitality-traveler\life-walker DevActMap
```

要求最后一行是 `[Act] done, failures = 0`。当前输出：

```
[Act] 层卡：600 张，其中低风险 407 张（68%），最大 |risk|=0.532，银币区间 192~689
[Act] 风险档：0/200 次抽卡三张同名；22 次用到了组内相对档名
[Act] 帕累托：0/200 次抽卡存在被支配的卡
[Act] 收益修复（M1）：54 张卡被补过银币；总量 222619 -> 225228（+1.2%），单张最大 +42%
[Act] 机遇池：31 条，51 个选项
[Act] 记账人节拍平均层数：初见 3.0 / 中段 8.9 / 摊牌 17.0 / 回声 23.0
[Act] 回响档位分布（200 次抽卡）：轻松 有 / 常规 有 / 吃紧 有 / 险恶 有
[Act] 房间期望银币：light=9 standard=12 mixed=47 elite=44 double=75 boss=6
[Act] 无尽等效关卡（21–60，各 3 次）：risk 区间 -1.00 ~ +0.17；三张同档 0/42；
      档位分布 轻松=71 常规=48 吃紧=7 险恶=0
```

### 3.2 引擎内

```bat
cd F:\godot-vitality-traveler\life-walker
.cli\UrhoXRuntime.exe dev\DevActMap.lua -tapcode_dir=. -tool_mode -graphicsheadless
```

print 落在 `.cli\logs\lua\lua-<时间>.log`（每行一个 JSON，正文在 `m` 字段）。

### 3.3 看效果（截图）

```powershell
cd "F:\godot-vitality-traveler\life-walker"
$p = Start-Process -FilePath ".\.cli\UrhoXRuntime.exe" `
  -ArgumentList 'dev\DevActMapView.lua','-tapcode_dir=.','-tool_mode',
                '-screenshot=F:\_vt_notes\shots\v.png','-screenshot-frame=100','-x','1280','-y','720' `
  -NoNewWindow -PassThru -RedirectStandardOutput "$env:TEMP\vt_o.txt" -RedirectStandardError "$env:TEMP\vt_e.txt"
$p.WaitForExit(90000) | Out-Null
```

- **必须**用 `Start-Process` + 重定向，直接 `&` 调用有概率秒退成一张全黑图
- 成功判据：中心像素 `RGB(22,17,30)`
- 换关卡：设 `ACTMAP_LEVEL=1/12/20`；强制种子：`ACTMAP_SEED=<n>`；只想看哪些关卡会出「相对档」：`ACTMAP_SCAN=1`

### 3.4 改过中文之后（**注释也算**）

```powershell
$env:PYTHONPATH="F:\_vt_tools\pylibs"
cd F:\godot-vitality-traveler\life-walker
& F:\_vt_tools\py\python.exe dev\make_font_subset.py
& F:\_vt_tools\py\python.exe dev\check_font.py    # 要「OK 字体覆盖完整」，退出码 0
```

字体是**子集**，缺字在界面上是**空白而不是方框**，肉眼极易漏。本机没有 node / npm，用 `.py` 版本。

---

## 4. 当前状态

- **层卡**：200 次抽卡里，三张同档 0 次、被支配卡 0 次；银币区间 192~689
- **机遇池**：31 条 / 51 个选项，含 5 条「扣银币」型不期而遇 + 4 条村落 + 2 张赌桌（`c_purse` / `c_omen`）+ 1 条跨层的（`e_torch`）；
  其中 **3 条是「记账人」节拍专用**（`beatOnly`，不进随机池），所以随机池实际是 28 条
- **视觉**：11-20 那份六条清单已改掉四条半（星级 13px、词条文案、徽标压纹章、副标题对比度、说明区间距），**只剩「画布最右侧一小片空」**，收益低未动
- **无尽模式若要接层卡**：实测会退化成以「轻松」为主（见下）

### 无尽层卡：目标曲线 30 关封顶（2026-11-28 已实现）

`Config.MapTargetCost` → `1.15 + 0.03 × min(level, 30)`，即目标强度在 2.05 封顶。

**为什么封顶可以放心做**：主线只到第 20 关，所以这个改动**只影响无尽等效关卡**；实测主线 600 张卡的每一个数字都未变。

| | risk 区间 | 轻松 / 常规 / 吃紧 / 险恶 |
|---|---|---|
| 改前 | −1.00 ~ +0.17 | 71 / 48 / 7 / 0 |
| **改后** | **−0.53 ~ +0.17** | **55 / 60 / 11 / 0** |

险恶仍为 0：要到 +0.32 需要平均 2.37，而归一阶梯最高到精英（2.2），只有双精英模板能给——这是设计取舍，不是缺陷。

> 会前那份对照页（`F:\_vt_notes\无尽层卡-对照页.html`）里的数是**改动前**的，上会时以本节的「改后」为准。

### 每日一卦（2026-11-28 新增，零数值产出）
`scripts/Fortune.lua`——纯逻辑，不 require 任何模块，也不调用任何 hook。

- `Fortune.Cast(rand)`　三钱法摇六爻：老阴/老阳各 1/8，少阴/少阳各 3/8
- `Fortune.Read(lines)`　上下卦 → 卦名（**64 卦全覆盖**）
- `Fortune.Changed(lines)`　有动爻才出变卦，老阳变阴、老阴变阳
- `Fortune.DailyText(y,m,d)`　按日期折种子（线性同余，不动全局 `math.random`），**同一天永远同一卦**

**三条硬规则，由测试守着（不是靠自觉）**：

1. 不断言未来（测试扫描「会回来 / 将会 / 某人」等词）
2. 不涉及具体人
3. 零数值产出（测试直接扫源码，出现 `addGold` / `silver` / `exp` 就红）

验证：`dev/DevFortune.lua`——64 卦齐备 + 八卦两两组合无空缺 + 24000 爻分布 + 变卦翻转 + 文案规则 + 30 天轮转，**failures = 0**。

**还没做的**：接界面（需要 `Screens.DrawFortune`，和接真流程是同一批活，都碰 `ui` 地盘）。

---

## 4.1 记账人：给机遇一张能被记住的脸（2026-12-01 新增）

**问题**：22 条机遇每条都在写「这次发生什么、给你什么」，没有一条在写「这个人是谁」。
玩家起不出外号，也就记不住。而对过一遍《世界沙盘的故事》那种长寿系列片就能看出：
观众记住的从来不是年表，是某个角色的名字。

**做法**：不新造角色，把已有的三条相遇认作同一个人——
一个只在路灯下摆摊、右边那半张脸总在暗处的账房。

| 节拍 | 条目 | 位置（30 关时） | 位置（12 关时） | 说什么 |
|---|---|---|---|---|
| 1 初见 | `e_peddler` 半张脸的商人 | 第 3 层 | 第 2 层 | 他不认识你 |
| 2 中段 | `e_toll` 还是那根横杆 | 第 7~12 层随机一次 | 第 4 层 | 他记得你上次付没付 |
| 3 摊牌 | `e_debt` 写着你名字的欠条 | 第 17 层 | 第 7 层 | 「可你没来过这」——是他替你签的 |
| 4 回声 | `beat_echo` 账本 | 第 23 层 | 第 9 层 | 一句话收尾，没有收益 |

### 为什么用「节拍」而不是权重

权重能给的只是「大概会出现」，系列感要的是「**一定在**」。
所以节拍走单独一道通道 `Opportunity.BeatOffer(ctx)`，**不进 31 条的抽取分布**：

```lua
local beat  = Opportunity.BeatOffer(ctx)          -- 命中节拍就返回这一条
local offer = beat or Opportunity.Offer(ctx, kind) -- 否则正常抽
```

三条为此加的字段：`beatOnly = true`（这三条**只能**由节拍指定放，随机池里永远抽不到，测试守着）。

### 位置用比例，不写死层数

主线以后要加关卡，所以节拍表里没有「第 3 层」这种常数：

```lua
Opportunity.BEATS = {
    { id = "meet",     def = "e_peddler", pct = 0.10, minPct = 0.08 },
    { id = "mid",      def = "e_toll",    pct = 0.30, window = 0.12, minPct = 0.15 },
    { id = "showdown", def = "e_debt",    pct = 0.55, minPct = 0.30 },
    { id = "echo",     pct = 0.78, minPct = 0.45 },
}
```

- `ctx.totalLevels`（`MakeContext` 的 `totalLevels` 参数，默认 30）决定全程几层
- 中段那一次在 `pct ± window/2` 区间里随机落点，**掷过就记进 `marks.beatMidLevel`**，不再变
- 第 1 层永远不插节拍（开局先让玩家看层卡）

### 机制成本：一个字符串

```lua
ctx.state.marks = {
    jizhang = "paid" | "refused" | "cheated",  -- 他记得你上次怎么对他
    jizhangPaid = 2,                            -- 付过几回（回声卡按这个分支）
    beat_meet = 3, beat_mid = 9, ...            -- 第几层放的，排查用
    beatMidLevel = 9,                           -- 中段随机落点，掷过就定死
}
```

`marks` 是 **run 级**、随局重置。文案靠 `text = function(ctx)` 分支，**cost / gain 一个字不动**：
60→紫、40→金、70→金，和改动前完全一致（测试逐项断言 `SilverEquivalent` 相等）。

### 三条硬规矩（也是测试项）

1. 同一个人不连着两层出现，节拍之间至少隔 3 层
2. 两个必现夹一次随机；随机只在 24%~40% 这段窗口里
3. **不做任务链 UI、不做收集册、不给额外数值**——一旦出现「进度 1/3」，随机感就变成签到感

### 回声卡为什么不进 `DEFS`

它没有资源产出、也不该被预算表当作一条可抽取的机遇。`BeatOffer` 直接构造一个单选项的卡，
选项带 `result = "你没有回头。"`（`Resolve` 支持 `opt.result`，用于纯氛围选项，避免报「什么也没发生」）。

### 验证

`DevActMap` 新增一组「记账人节拍」（`TestBeat`）：

```
[Act] 记账人节拍平均层数：初见 3.0 / 中段 8.9 / 摊牌 17.0 / 回声 23.0
```

断言包括：第 2 层不出现 / 第 3 层必现 / 同一层不重放 / 200 局四个节拍齐且顺序对且间隔 ≥3 /
12 关与 60 关时位置跟着缩放 / 三条卡都在预算内 / 三条数值与改动前逐项相等 /
`paid` 与 `refused` 真的被记住且第二次价格不变 / 回声卡说人话。

---

## 4.2 跨层回响：让三张卡第一次「后面接谁」不一样（2026-12-03）

**一句话讲法**：以前三张卡只是「这层打起来多紧、给多少钱」；现在每张卡还会给**下一层**留一条后果，玩家选的时候就能看见「我选它，下一步会变难还是变富」。

### 为什么这是问题

20 关是一条直线：选哪张卡，下一关都还是第 N+1 关。也就是说三张卡在**拓扑上没有差别**，能比的只剩数字——这才是层卡长期以来只有「期望银币 / 风险档 / 收益档」的根本原因，不是文案没写好。

真正做分叉要动 `Run.lua` + 存档结构（路由、存档版本、UI 都要改），所以这一轮只做**最轻的一档**：

- 不改拓扑、不改关卡顺序、不加新房间类型
- 只在卡片上多一条数据 + 卡面多两行字
- 真流程接上那天，下一层的生成/结算只需要读 `ActMap.InheritedOf(上一张卡)`

### 四档规则（每档都有得有失，没有纯赚档）

| 本层绝对 risk 档 | 回响名 | 下一层 |
|---|---|---|
| 轻松（≤ -0.20） | **歇够了** | 房间倍率 -1 档，银币 ×0.90 |
| 常规（≤ 0.10） | **照常** | 无额外影响 |
| 吃紧（≤ 0.32） | **惊动巢穴** | 精英 +1，银币 ×1.10 |
| 险恶（> 0.32） | **血债** | 精英 +1、倍率 +1 档，银币 ×1.15 |

设计意图：难度、银币、房间构成是**三把不同的尺子**，每档各动一把（或两把），这样任何一张卡都不会变成「三选一里永远该选」，也就不会退回帕累托消解之前的支配问题。

### 接口（就五个函数）

```lua
ActMap.NEXT_RULES                 -- 四档规则表（改文案/改数值只动这里）
ActMap.NextEffectOf(card)         -- 这张卡给下一层留什么（纯函数，返回副本）
ActMap.NextEffectLine(card)       -- "→ 惊动巢穴：下一层多一间精英房，银币 ×1.10"（日志/提示用）
ActMap.NextEffectShort(card)      -- 卡面窄栏用的短句（不带「下一层」前缀）
ActMap.InheritOfEffect(effect)    -- 把任意一份回响夹到安全区间（旧存档/手调数据也走这里）
ActMap.InheritedOf(card)          -- 真流程要用的那个：NextEffectOf + 夹紧
```

`card.next` 在 `RollCards` 尾部统一挂上，**在所有修复之后**。

### 两个坑（都由断言钉着）

1. **判档不能用 `card.riskLabel`**。`BreakLabelCollapse` 会把它改成组内相对档名，同一张卡在不同三张里会给出不同后果，玩家没法建立预期。正确做法是内部重新调 `RiskLabel(card.risk)`，绝对阈值只写在 `RiskLabel` 一处。
2. **`card.next` 必须在 `RepairPareto` 之后挂**。那个函数会换房间、改 `risk`，早算的话卡面写的「下一层」和玩家真正选到的那张对不上。

### 验证

`DevActMap` 第 11 组「跨层回响」，23 条断言，含：

- 四档各有一条、`id` 不重复、后果互不重叠
- 常规档必须是零影响（它是基准）
- 故意把 `riskLabel` 写成组内相对档 → 仍按绝对 risk 判档
- 返回副本：改返回值不污染 `NEXT_RULES`
- 超界数据（`silverMul=3`）被夹回 `≤1.15`；`nil` 退化成零影响
- 200 次真抽卡：每张卡都有 `next`，且与自身 `risk` 重算结果一致（这一条同时守着「挂得太早」）

```
[Act] 回响档位分布（200 次抽卡）：轻松 有 / 常规 有 / 吃紧 有 / 险恶 有
```

截图：`F:\_vt_notes\shots\next2.png`（第 20 关，三张卡底部「下一层」那一行）。

### 现在还差什么

**没有任何东西消费它**——和 `stepPenalty` / `silverMul` 一样，整张卡目前都是给真流程准备的契约。所以：

- 真流程接上时，下一层生成调 `ActMap.InheritedOf(上一张卡)`，**别在别处再乘一次银币**
- 「精英 +1」这一档落成真的房间，需要 `GenerateLayer` 接受一个 `eliteBonus` 参数（现在只到数据层）

---

## 5. 还没做的两件事（都要拍板）

1. **接进真流程**：`Run.lua` 三处 + `Screens.DrawMap`，会碰 `ui` 分支的地盘——用户说等 `ui` 合并完
2. **「每日一卦」接界面**：`Fortune.lua` / `DevFortune.lua` 已就绪（64 卦 + ≤5% 微 buff）；还需 `Screens.DrawFortune`，并把 buff 写进本局（`Run` 侧）

---

## 6. 踩过的坑（留给接手的人）

- **改中文（含注释）必须重裁字体子集**，否则界面上是空白；`check_font` 会拦，别跳过
- **截图直接用 `&` 调用会全黑**，必须 `Start-Process` + 重定向
- **文档会跟代码漂**：`ACT_MAP.md` 第 7 节曾写着"归一阶梯只到混战"，早已过期——对着代码读文档，别对着文档读代码
- **别拿单一数字当结论**：层卡的风险档曾用绝对阈值，结果三张卡全叫「轻松」；后来才发现问题在"归一阶梯够不到目标"，不在标签

---

## 7. 红线

- 只提交 `dev1(chen)`，永不碰 `master`
- 提交前 `DevActMap` 必须 `failures = 0`；改中文则 `check_font` 必须 exit 0
- 不碰 `life-walker/Play.bat`（别人的未提交改动）
- 改数值前先跑一次诊断打印，别凭印象改

## 13. 层卡接进真流程（2026-12-11，方案 A）

**只做 A，不做 B。** A 的定义：层卡只影响数值与「下一层回响」，地图仍由 `Config.PickMainMap` 出。

接了什么：

| 位置 | 改动 |
|---|---|
| `Run.Start(level, bypassGate, card)` | 多了第三个参数；**不传 card 时行为与以前完全一致** |
| `S.pendingCardNext` | 存本层卡片的 `next`，下一层开局时消费 |
| 回响的消费 | `eliteBonus` 会**真的改地图**：把一间 `standard` 换成 `elite`；`silverMul` / `stepPenalty` 只记录并显示，不动平衡表 |
| `S.screen = "pickCard"` | 新屏幕 `Screens.DrawPickCard`（三张卡、点击选一张） |
| `Menu.StartLevel` | 改为先进三选一，选完才 `Run.Start(level, false, card)` |

截图调试：`PICK_PREVIEW=1 PICK_LEVEL=5`（直接进三选一，不点菜单）。

**踩到的一个真 bug**：`ActMap.NextEffectOf` 用 `RiskLabel(risk)` 判档，实测 `轻松 -0.107` 也回落到「照常」——
判档函数与卡面 `riskLabel` 在那条路径上不同步。先加了回退链（`RiskLabel` → `card.riskLabel` → 照常），
**根因还没查透**，属于已知问题。

## 14. 当前进度与未来想法

**已完成（12-11 状态）**

- 层卡质量：200 次抽卡同档 0、被支配卡 0（断言守）
- 轴视图 + 细刻度 + 右上角切换按钮
- 机遇池 31 条 / 51 选项；记账人节拍 3 条；三张赌桌期望 18.00 / 16.25 / 16.60
- 机遇池预览页 `dev/DevOpportunity.lua`（类型过滤、翻页、CAP 结论、牌桌期望）
- 层卡三选一接进真流程（方案 A），跨层回响 `eliteBonus` 会真的改地图

**每日一卦（逻辑完成，界面未接）**

- `scripts/Fortune.lua`：64 卦全覆盖、三钱法、变卦、按日期可复现
- 微 buff：上卦定方向、动爻数定强度，**封顶 5%**
- `dev/DevFortune.lua`：断言全绿
- **缺的只有 `Screens.DrawFortune`**——卡在 UI 地盘，等团队定时机

**未来想法（按价值排序）**

1. **方案 B：用 `ActMap.GenerateLayer` 替掉 `Config.PickMainMap`** —— 这才是"层间地图"的完整形态；代价是 20 关设计与平衡要全部重对，约 1~2 天
2. 机遇池接进真流程（`Opportunity.Offer/Resolve` 在 `Run` 里没有调用方，所以 `stepRisk` / `nextElite` / `gold` 都还没有真正的消费者）
3. `Screens.DrawFortune`：把每日一卦接进界面
4. 修掉 `RiskLabel` 与卡面 `riskLabel` 不同步的根因
## 15. 双向链路：卡 ↔ 机遇 ↔ 下一层（2026-12-14/15）

**同一张卡的绝对风险档，同时决定两件事**——这是这周把两个系统缝起来的地方：

```
                ┌── 向下：card.next  →  下一层（银币倍率 / 房间倍率 / 精英 +1）
   层卡（风险档）─┤
                └── 向内：BiasOfTier →  本层机遇池权重（重口条目 ×0.6 ~ ×1.8）
```

| 绝对档 | 下一层回响 | 本层机遇偏向（重口条目） |
|---|---|---|
| 轻松 | 歇够了（银币 ×0.90、倍率 −1） | ×0.6 |
| 常规 | 照常 | —（分布不变） |
| 吃紧 | 惊动巢穴（精英 +1、银币 ×1.10） | ×1.5 |
| 险恶 | 血债（精英 +1、倍率 +1、银币 ×1.15） | ×1.8 |

**不同方向的落点（都有断言）**：

- `DevActMap` 组「跨层回响」：下一层回响规则、零影响档、判档只看绝对 risk
- `DevActMap` 组「机遇偏向」：吃紧上升 / 轻松下降 ≥5pp、偏向后没有条目被压死
- `DevActMap` 组「双向链路」：四个档位两个方向同向；**扫 20 关真实卡，没有一张卡两边打架**

**「重口条目」= 要你付身体或难度**（`hpPct` / `stepRisk` / `nextElite`）。
不算银币（九成条目都收银子，没区分度）、不算道具与赌桌（资源型口味，以后另开一条轴）。

**还差的最后一节**：两边都需要人在「创建 ctx / 进入节点」时传进去——
`bias = S.run.bias`、`inherit = S.run.inherit`。机遇系统还没有接进 `Run`，所以规则成立、玩家看不到。
## 16. 方案 B：层卡生成层地图（2027-01-01）

**B 的改动**：`Run` 的层地图从 `Config.PickMainMap`（固定模板随机抽）改为 **`ActMap.GenerateLayer(level, card)`**——层卡决定地形。

| 位置 | 改了什么 |
|---|---|
| `Run.Start` | 有卡（带 grid）→ `ActMap.GenerateLayer(level, card)`；没传卡 → 自己 `RollCards` 抽一张。run 上挂 `actLayer / edges / specials` |
| `Run.CanMove` | 有 `edges` 时按边表走：死胡同没有出口；回走查反向边 |
| `Run.EnterRoom` | `encounter` / `wish` → 开事件屏；`Run.OpenEvent(kind)` 接受 kind；旧的 `event` 兼容 |
| `Config.RoomIcons / RoomNames` | 补 `遇` / `愿` |
| `Screens.DrawMap` | 连线按 `edges` 画 |
| `dev/DevRunB.lua` | 新回归（10 条）：机遇房存在、无残留 event、edges/specials 在、进 encounter / wish 能开事件屏、死胡同无出口、eliteBonus 生效 |

**跑法**：`F:\_vt_tools\py\python.exe F:\_vt_tools\run_lua.py F:\godot-vitality-traveler\life-walker DevRunB`

**还没做的**：`Config.PickMainMap` 仍被别处引用（未删）；无尽模式仍是旧模板；`deadEnd` 只是地图标注（画面上还没标）。