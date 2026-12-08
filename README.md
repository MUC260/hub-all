# Hub-All — Roblox 零依赖脚本中心（beta v0.2）

单文件、无远程 UI 库、注入即用的脚本中心。UI / 功能 / 瞄准 / 穿墙 / 门洞导航 / 游戏适配合成一个 `.luau`。

## 一行用法

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/MUC260/hub-all/main/dist/Hub-All.luau", true))()
```

短链（指向 raw）：

```lua
loadstring(game:HttpGet("https://is.gd/1rsoL0", true))()
```

jsDelivr 镜像（国内更快，走 CDN 缓存）：

```lua
loadstring(game:HttpGet("https://cdn.jsdelivr.net/gh/MUC260/hub-all@main/dist/Hub-All.luau", true))()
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

## 游戏自动检测

启动时按 `game.PlaceId` 精确匹配，匹配不到再按 `game.Name` 关键词匹配：

| 游戏 | PlaceId | 专属功能 |
|---|---|---|
| 自然灾害生存 | 189707 | 传送制高点、传送最近玩家、无敌、跑图速度 |
| 力量传奇 | 3623096087 | 无限跳、飞行、传送、速度 |
| 忍者传奇 | 3956818381 | 飞行、无敌、速度 |
| Doors / 恐怖类 | 关键词 `doors` | ESP、速度、门洞导航 |
| MM2 / 对抗类 | 关键词 `mm2` | ESP、自动瞄准、速度 |

命中后「游戏」页显示该游戏专属功能；没命中就提示未适配，通用功能照常可用。点「查看支持的游戏列表」打开独立列表界面，能看到全部条目、PlaceId、当前命中状态。

## 已移除

自动撞墙（概率穿透）已删除——它靠服务端位移回弹，成功率不稳定且容易原地转圈。穿墙保留，走「常用 → 穿墙 Noclip」。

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

## 功能

- **常用**：WalkSpeed、TranslateBy 疾跑、速度倍率、穿墙、无限跳、无敌、防 AFK、夜视、去雾
- **移动**：BodyVelocity 飞行 / AlignPosition 飞行（互斥）、坐标传送、鼠标点传送、传送到最近玩家、分步传送
- **视觉**：Highlight 轮廓 ESP、名字/距离/血量 ESP、瞄准 FOV 环
- **战斗**：silent / camera / mouse 三模式自动瞄准，部位、FOV、距离、提前量、柔和度、隔墙检查、队友过滤；支持相机射线 hook 与 remote hook
- **穿透**：门洞导航（扫描 / 走过去）；穿墙在「常用」页
- **信息**：配置保存、一键全关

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
