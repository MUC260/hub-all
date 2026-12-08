# Hub-All — Roblox 零依赖脚本中心（beta v0.5）

单文件、无远程 UI 库、注入即用的脚本中心。**8 个页签 / 166 个控件 / 69 个功能函数 / 9 套游戏档案**，全部塞进一个 `.luau`。

功能清单参考了 [Infinite Yield](https://github.com/EdgeIY/infiniteyield)（405 条命令）、Nameless Admin、AimLock 等开源脚本，实现全部自己重写，不依赖任何外部库。

## 一行用法

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/MUC260/hub-all/main/dist/Hub-All.luau", true))()
```

短链（指向 raw）：

```lua
loadstring(game:HttpGet("https://is.gd/1rsoL0", true))()
```

jsDelivr 镜像（国内更快）。注意 `@main` 有最长 12 小时缓存，要拿最新版请用 commit 号钉住：

```lua
loadstring(game:HttpGet("https://cdn.jsdelivr.net/gh/MUC260/hub-all@51edf74/dist/Hub-All.luau", true))()
```

多源 fallback：`dist/loader.luau`（raw → jsDelivr → 短链，依次尝试）。

## UI 与快捷键

Liquid Glass 风格：磨砂半透明面板、渐变高光、弹性入场、切页淡入、Toast 提示、常驻运行状态 Dock。

| 键 | 作用 |
|---|---|
| `F` | 显示 / 隐藏主面板（单个 F 键） |
| `F2` | 一键关闭全部功能（窗口保留） |
| `F3` | 保存配置到 `HubAll.json` |
| 每个功能行右侧 `NONE` | 点击后按任意键，为该功能独立绑定快捷键；`Esc/Backspace` 清除 |

开启功能会同时出现：

- 玻璃 Toast：`FEATURE ENABLED / DISABLED`；
- 主面板外的 `RUNNING NOW` 常驻 Dock，只列出当前已启用功能；
- 快捷键冲突自动从旧功能移除并提示。

## 八个页签

| 页签 | 内容 |
|---|---|
| 角色 | WalkSpeed、JumpPower、疾跑、速度倍率、穿墙、无限跳、无敌、防摔、冻结、防 AFK、体型缩放、重生、夜视、去雾、**隐身、防虚空、防甩飞、漂浮、去帽子、清速度、动画速度、冻结动画、头部大小、髋高** |
| 游戏 | 按 PlaceId / 名称自动出对应档案（见下） |
| 移动 | 两种飞行、坐标/鼠标/最近/随机/出生点传送、垂直升降、**穿墙传送**、**自由相机、相机 FOV/缩放、观战、自转** |
| 视觉 | 轮廓 / 名字 / 方框 / 追踪线四档 ESP、全亮、去阴影、清天空、清粒子、第一人称、FOV 环、**X 光、部件 ESP、隐藏 Billboard、关光源、恢复光照** |
| 战斗 | 三模式瞄准全套参数、命中盒放大、视角锁定、无扩散、自动连点 |
| 世界 | 时间、重力、亮度、服务器信息、复制 JobId |
| 工具 | 聊天、玩家列表传送、重进、跳服、全关、存配置、**触发点击器/接近提示、丢/拾工具、隐藏 GUI、聊天记录、管理员监控、刷屏** |
| 信息 | 版本、快捷键、当前游戏检测结果、卸载、**界面设置（窗口尺寸/缩放/Dock/Toast/强制鼠标）** |

### 界面可调项

- **窗口大小**：右下角拖拽把手，或「信息 → 界面」里的宽/高滑条（460–1400 × 340–1000）
- **界面缩放**：UIScale 0.7–1.4
- **已开启功能 Dock**：可整体开关、最多显示条数 1–20、宽度 160–420；每条右侧 `✕` 直接关掉该功能
- **Toast 提示**：可开关
- **强制鼠标**：打开面板时自动放开光标、解除第一人称锁定，收起后还原

## 游戏自动检测

先按 `game.PlaceId` 精确匹配，再按 `game.Name` 关键词，最后落到通用包：

| 游戏 | 匹配方式 | 专属功能 |
|---|---|---|
| 自然灾害生存 | 189707 | 传送制高点、传送最近玩家、无敌、跑图速度 |
| 力量传奇 | 3623096087 | 无限跳、飞行、传送、速度 |
| 忍者传奇 | 3956818381 | 飞行、无敌、速度 |
| Doors / 恐怖类 | `doors` | ESP、速度 |
| MM2 / 对抗类 | `mm2` | ESP、瞄准、速度 |
| 亡命速递 | `jailbreak` | 飞行、方框 ESP、传送、速度 |
| 超市生活一周 | `supermarket` | 无敌、防摔、速度 |
| 巨剑骑士 / 近战 | `sword` | 命中盒、自动挥砍、速度 |
| 找到按钮 / 解谜 | `find the button` | 全亮、穿墙、ESP |
| 速度传奇 / 跑酷 | `speed` | 速度倍率、无限跳、防摔 |
| 战争大亨 | `tycoon` | 飞行、无敌、速度 |
| 其他游戏 | 通用包 | ESP、飞行、速度 |

点「查看支持的游戏列表」打开独立窗口，列出全部档案、PlaceId、标签，当前命中的会高亮。

## 已移除

「穿透」页整块删掉了——自动撞墙靠服务端位移回弹，成功率不稳定；门洞导航又只对特定地图结构有效。穿墙保留在「角色 → 穿墙 Noclip」。

卸载：`getgenv().__Hub:Destroy()` —— 关功能、断连接、还原 hook 与约束。

## 目录

```
dist/Hub-All.luau      成品（UI Refresh）
dist/loader.luau       多源加载器
template/              六个原始模板（合并前的碎片）
docs/Hub-All-使用说明.md   功能表、接口、修复记录
docs/教程-脚本中心源码解析.md  那批源码怎么读
tools/lua_check.py     结构粗检
```

`Scirpt-Source/` 是第三方源码收集，体积 5MB+，不入库（见 `.gitignore`）。

## 规模

```
页签 8  ·  控件 166（Toggle 74 / Slider 36 / Button 47 / Dropdown 6）
F 功能函数 69  ·  游戏档案 9  ·  单文件 5732 行 / 195 KB
```

每个开关都能单独绑快捷键（点行右侧 `NONE`），有玻璃 Toast 和 `RUNNING NOW` 常驻 Dock。

## 自检

```powershell
python tools/lua_check.py dist/Hub-All.luau          # 括号 / 块深度
luau-compile --binary dist/Hub-All.luau              # 语法（权威）
luau-analyze dist/Hub-All.luau                       # 静态分析
```

当前状态：`luau-compile` exit 0，`luau-analyze` 实质警告 0。

## 发布新版本

```powershell
# 1. 改 dist/Hub-All.luau，跑一遍上面的自检
# 2. 提交并推送
git add -A; git commit -m "release: <版本>"; git push
# 3. raw 链接立即生效（jsDelivr 有缓存，需要刷新时用 @版本号 或 @commit）
```

raw：`https://raw.githubusercontent.com/MUC260/hub-all/main/dist/Hub-All.luau`

jsDelivr：`https://cdn.jsdelivr.net/gh/MUC260/hub-all@main/dist/Hub-All.luau`

`dist/loader.luau` 里的多源 fallback 保留，指向旧 paste 源；日常直接用上面的 raw 链接即可。
