# godot-vitality-traveler

一个仓库，两个版本的健康主题游戏原型。

| 目录 | 版本 | 技术栈 | 一句话 |
|---|---|---|---|
| [`game-health/`](game-health/) | 原始原型 | Godot 4.6（Forward Plus） | 《Game Health》Godot 工程 |
| [`life-walker/`](life-walker/) | 《生命行者》 | UrhoX Lua + TapTap Maker | 重做版：健康养成 + 动作 Roguelike |

---

## game-health — Godot 版

- 用 **Godot 4.6** 打开 `game-health/project.godot`，主场景 `场景/main.tscn`
- 仓库里也带了导出版，Windows 可以直接双击 `game-health/Game Health.exe`
- 脚本在 `脚本/`，场景在 `场景/`，美术资源在 `资源/`

## life-walker — 《生命行者》

> 把每一步，走成力量。

现实步数换算成生息与精粹（局外经验），用于养成和职业升级；关卡解锁也由当日步数决定。战斗部分是俯视角动作 Roguelike。

**玩法**

- 4 个职业：剑客（重装）/ 枪客（连击）/ 游侠（远程风筝）/ 法师（元素爆发），各自有等级、A/B 双路线、技能池与专属强化
- 196 条职业专属强化（54 + 44 + 50 + 48），只在对应职业的奖励、商店、事件里出现，且要求携带对应技能
- 连携系统：剑意、枪势、失衡、猎痕、元素亲和（燃烧 / 冰冻 / 过载 / 融化 / 蒸发）
- 层卡三选一 + 机遇事件 + 每日一卦，构成单局 Roguelike 决策
- 6 大环境章节（原始森林 / 冰雪雪原 / 岩浆火山 / 荒芜沙漠 / 剧毒沼泽 / 海岸浅滩）
- 8 种怪物（含 1 精英、2 Boss），第 7 关起进入畸变疫病派系
- 每个战斗房通关后 3 选 1 强化，房间难度越高，高品质概率越大
- 打怪升级（操作/挂机）+模拟经营+抓宠（抽卡）+刷宝（非暗黑画风）+解谜（尖塔）
- 局外：农场（实景 9 块地）、云端好友农场、宠物（42 只 / 78 形态，图鉴收集）、公会（云端同步 + 团本共享血量池）、主城碰撞与探索

**技术**

- 纯 NanoVG 2D 渲染，1280×720 设计画布 + DPR 自适应
- UrhoX Lua（Lua 5.4），TapTap Maker 项目（`.project/` 是工程配置）
- 单机模式 + 纯客户端云变量社交（clientCloud 榜单：排行榜 / 好友农场 / 公会同步）
- 战斗与菜单已模块化拆分（`scripts/Combat/`、`scripts/Menu/`）
- 当前自测版本 v1.0.153，手机测试二维码见 [`life-walker/README.md`](life-walker/README.md) 顶部

**怎么跑**

1. **Windows 本地离线玩（推荐）**：克隆或下载本仓库后，直接双击 **`life-walker/Play.bat`**。
   仓库已内置 Windows 版 UrhoX 运行时（`life-walker/runtime/`，约 118MB），不需要安装 TapTap Maker，也不需要联网。
   游戏存档在 `life-walker/runtime/save.json`，删掉即重置进度。
2. **TapTap Maker 开发构建**：用 TapTap Maker 打开 `life-walker` 目录，可本地预览、远程构建并生成手机测试二维码。
3. **手机测试**：使用 `life-walker/README.md` 里的测试二维码（需在白名单内）。

**开发与回归**

`dev/` 下是回归脚本，逐个验证职业数值、技能机制、专属强化、怪物行为与界面排版，详见 [`life-walker/README.md`](life-walker/README.md)。

完整说明（已实现清单、数值公式、强化列表、更新日志、测试脚本对照表）见 **[`life-walker/README.md`](life-walker/README.md)**。

---

## 分支

- `master` —— 主分支（整合后的可玩版本）
- `dev1` / `dev2` / `dev3`、`test`、`ui` —— 各人开发用的分支

在仓库页面左上角的分支下拉框可以切换查看。只读浏览不需要登录；要直接往仓库推送，需要先被加为 Collaborator。
