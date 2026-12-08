# Hub-All — Roblox 零依赖脚本中心

单文件、无远程 UI 库、注入即用的脚本中心。六个模块（UI / 功能 / 瞄准 / 穿墙 / 撞墙穿透 / 门洞导航）合并成一个 `.luau`。

## 一行用法

```lua
loadstring(game:HttpGet("https://is.gd/mb8bqA", true))()
```

备用源（第一个不通就换）：

| 短链 | 指向 |
|---|---|
| `https://is.gd/mb8bqA` | v2.0 paste.c-net.org 直链 |
| `https://tinyurl.com/2xrguw8a` | v2.0 备用 |
| `https://is.gd/rM3M6K` | v2.0 dpaste.com |

最新 UI v2.2： [https://paste.c-net.org/LeapingConnor](https://paste.c-net.org/LeapingConnor)（已逐字节核对下载 111096 B 与本地文件一致）。

多源自动 fallback 的旧版加载器：`dist/loader.luau`，它指向 v2.0；运行 v2.2 请用上方新链接。

## UI 与快捷键

v2.2 是 Liquid Glass 风格：磨砂半透明面板、渐变高光、弹性入场、切页淡入、Toast 提示和常驻运行状态 Dock。

| 键 | 作用 |
|---|---|
| `F4` | 显示 / 隐藏主面板（带缩放 + 位移动画） |
| `F2` | 一键关闭全部功能（窗口保留） |
| `F3` | 保存配置到 `HubAll.json` |
| 每个功能行右侧 `NONE` | 点击后按任意键，为该功能独立绑定快捷键；`Esc/Backspace` 清除 |

开启功能会同时出现：

- 玻璃 Toast：`FEATURE ENABLED / DISABLED`；
- 主面板外的 `RUNNING NOW` 常驻 Dock，只列出当前已启用功能；
- 快捷键冲突自动从旧功能移除并提示。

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
- **穿透**：概率撞墙穿透（自动重试换角度、带统计）、门洞导航（扫描 / 走过去）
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
# 2. 上传到任一纯文本直链
curl.exe -s --data-binary "@dist/Hub-All.luau" https://paste.c-net.org/
# 3. 缩链
curl.exe -s "https://is.gd/create.php?format=simple&url=<URL编码后的直链>"
# 4. 把新短链插到 dist/loader.luau 的 SOURCES 第一行，更新本文件
# 5. 提交
git add -A; git commit -m "release: <版本>"
```

长期托管建议推 GitHub，raw 链接比临时 paste 稳：

```powershell
git remote add origin git@github.com:<账号>/<仓库>.git
git push -u origin main
# 之后：https://raw.githubusercontent.com/<账号>/<仓库>/main/dist/Hub-All.luau
```
