# Hub-All.luau 使用说明（beta v0.4 Liquid Glass UI）

> 成品位置：`D:\ds4.1\gh\dist\Hub-All.luau`（2254 行 / 77 KB / 单文件）
> 来源：`D:\ds4.1\gh\template\` 六个模板合并重构
> 校验：Luau 0.749 官方编译器 `luau-compile` 零错误；`luau-analyze` 无实质警告

---

## 一、怎么跑起来

**方式 A：本地文件（推荐，不依赖网络）**

```lua
loadstring(readfile("Hub-All.luau"))()
```

**方式 B：直接整段执行**
把 `Hub-All.luau` 全文粘进 executor 执行窗口，回车。

**方式 C：远程**
```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/<你>/<仓库>/main/Hub-All.luau", true))()
```
`raw.githubusercontent.com` 国内常超时，能走 A 就走 A。

**卸载**（会关功能、断连接、还原 hook、删窗口）：
```lua
getgenv().__Hub:Destroy()
```

**重复注入**是安全的：新实例会先 `Destroy` 掉 `getgenv().__Hub` 里的旧实例，不会叠窗。

---

## 二、Liquid Glass UI 与快捷键

v2.1 面板改成 Liquid Glass 视觉：深色磨砂层、青绿/紫色渐变、玻璃描边、标题扫光、弹性入场、切页淡入、场景 Blur，以及独立运行状态 Dock。

| 键 / 控件 | 作用 |
|---|---|
| `F` | 显示 / 隐藏主面板，带缩放 + 位移过渡（单个 F 键） |
| `F2` | 一键关闭全部功能（窗口保留） |
| `F3` | 保存配置到 `HubAll.json`（需要 executor 支持 `writefile`） |
| 功能行右侧 `NONE` | 点击后按任意键绑定该功能；`Esc` 或 `Backspace` 清除 |

每个功能开关 / 操作按钮都有独立快捷键入口；快捷键冲突会自动解除旧绑定并弹出提示。

开启功能时会显示玻璃 Toast；至少一个功能开启时，面板旁显示 `RUNNING NOW` 常驻 Dock，只列当前开启功能。全部关闭后 Dock 退场。窗口标题栏可拖动；右上角 `×` 只隐藏不卸载。

---

## 三、八个页签（156 个控件）

### 角色

| 控件 | 范围 | 说明 |
|---|---|---|
| 行走速度 WalkSpeed | 16–500 | 直接改属性，重生后恢复该值 |
| 跳跃力 JumpPower | 50–600 | 同时开 `UseJumpPower` |
| 疾跑（TranslateBy） | 开关 | 位移式，不进 WalkSpeed |
| 速度倍率 | 1–10 | 只放大水平速度，保留重力 |
| 穿墙 Noclip | 开关 | 每 0.1s 重设，关掉还原碰撞 |
| 无限跳 | 开关 | 挂 `JumpRequest` |
| 无敌 | 开关 | 10Hz 补血 |
| 防摔 | 开关 | 下坠速度压到 −55 |
| 冻结 | 开关 | 锚定 HumanoidRootPart |
| 防 AFK | 开关 | 处理 Roblox 20 分钟断线 |
| 体型缩放 + 倍率 | 0.5–3 | 改 Humanoid 的 Body/Head Scale，关掉还原 |
| 重生 | 按钮 | `Humanoid.Health = 0` |
| 夜视 / 去雾 | 开关 | 改 Lighting，关掉还原原值 |

**隐身与稳定**：隐身（角色全透明）、防虚空（Y < -20 拉回）、防甩飞（清角速度 + 限速 500）、漂浮（锁高度）、去帽子、清速度。

**动画**：动画速度 0–5（应用后调所有 AnimationTrack）、冻结动画（定格姿势）。

**尺寸**：头部大小 0.5–5、髋高 0–10。

### 游戏（自动检测）

先按 `game.PlaceId` 精确匹配，再按 `game.Name` 关键词，最后落到通用包：

| 游戏 | 匹配 | 专属功能 |
|---|---|---|
| 自然灾害生存 | 189707 | 传送制高点、传送最近玩家、无敌、跑图速度 |
| 力量传奇 | 3623096087 | 无限跳、飞行、传送、速度 |
| 忍者传奇 | 3956818381 | 飞行、无敌、速度 |
| Doors / 恐怖 | `doors` | ESP、速度 |
| MM2 / 对抗 | `mm2` | ESP、瞄准、速度 |
| 亡命速递 | `jailbreak` | 飞行、方框 ESP、传送、速度 |
| 超市生活一周 | `supermarket` | 无敌、防摔、速度 |
| 巨剑骑士 / 近战 | `sword` | 命中盒、自动挥砍、速度 |
| 找到按钮 / 解谜 | `find the button` | 全亮、穿墙、ESP |
| 速度传奇 / 跑酷 | `speed` | 速度倍率、无限跳、防摔 |
| 战争大亨 | `tycoon` | 飞行、无敌、速度 |
| 其他游戏 | 通用包 | ESP、飞行、速度 |

命中哪个只 build 哪个。「查看支持的游戏列表」打开独立窗口（DisplayOrder 102），主面板收起也能看。

### 移动

- 两种飞行互斥（开一个自动关另一个，UI 同步回滚）
  - `BodyVelocity + BodyGyro`：兼容性最好
  - `AlignPosition`：更顺，可精确悬停
- 飞行中：`WASD` 平移、`空格` 上升、`左 Ctrl` 下降
- 飞行速度 10–500，实时生效
- 传送：X/Y/Z 滑条（±4096）+ 六个按钮
  - 坐标 / 鼠标地面 / 最近玩家 / 随机玩家 / 出生点 / 垂直升降 50
- 「分步传送」默认开：每步 ≤26 studs、0.09s，能过大多数位移校验
- 穿墙传送：临时关碰撞，沿视角推 30 studs，再恢复
- 相机：FOV 30–140、最大缩放 0–400、自由相机（WASD + 空格/Ctrl，Shift ×3）、观战指定玩家
- 姿态：自转（BodyAngularVelocity，1–60）

### 视觉

| 控件 | 说明 |
|---|---|
| 轮廓（Highlight） | 最省性能，穿墙可见 |
| 名字 / 距离 / 血量 | BillboardGui，0.2s 刷新 |
| 屏幕方框（Box） | 每帧按 `WorldToViewportPoint` 重算 |
| 追踪线（Tracer） | 屏幕底部中心 → 目标，Frame 旋转绘制 |
| 全亮 Fullbright | Brightness 3 + 白环境光 + 关阴影 |
| 去阴影 | `GlobalShadows = false` |
| 清除天空盒 | 摘掉 `Sky`，关掉还原 |
| 清除粒子 | 关掉所有 ParticleEmitter / Smoke / Fire / Sparkles |
| 锁定第一人称 | `CameraMode = LockFirstPerson` |
| FOV 圆环 | 跟着瞄准 FOV 变 |
| X 光 | 地图部件 LocalTransparencyModifier 0.85，角色不受影响 |
| 部件 ESP | 按名字高亮（chest/button/door/coin/gem/orb/spawn 可选） |
| 隐藏 BillboardGui | 关掉所有 BillboardGui |
| 关闭光源 | 关掉 PointLight/SpotLight/SurfaceLight |
| 恢复默认光照 | 一键还原 Brightness/ClockTime/Ambient/FogEnd |

### 战斗

| 控件 | 默认 | 说明 |
|---|---|---|
| 开启自动瞄准 | 关 | — |
| 工作模式 | silent | `silent` / `camera` / `mouse` |
| 瞄准部位 | Head | Head / HumanoidRootPart / UpperTorso / Torso |
| FOV 半径 | 220 | 20–800 |
| 最大距离 | 600 | 50–3000 |
| 提前量 | 0.12 s | 打移动目标 |
| 柔和度 | 0.25 | 只影响 camera 模式 |
| 隔墙不锁 / 不锁队友 | 开 | 射线可见 + Team 双判 |
| 命中盒放大 | 关 | 目标所有 BasePart ×2，关掉还原 |
| 视角锁定 | 关 | 把相机朝向钉死，配合 silent 用 |
| 无扩散 | 关 | 把手上工具 Spread/Recoil 类属性压 0 |
| 自动连点 | 关 | 屏幕中心左键连点，间隔可调 0.01–0.5 |

三种瞄准模式：

- `silent` —— hook `game.__index`，只在 `self == mouse` 时返回假 `Hit`/`UnitRay`/`Target`。视角不动。
- `camera` —— 相机 lerp 到目标。最直观，但画面会甩。
- `mouse` —— `mousemoverel` 滑准心。折中。

相机射线弹道：`getgenv().__HubAim.InstallCameraRayHook()`
服务器弹道：`getgenv().__HubAim.InstallRemoteHook(remote)`

### 世界

- 时间（0–24）、重力（0–500）、亮度（0–5）三个滑条，实时写 Lighting / Workspace
- 服务器信息：地图名、PlaceId、在线人数、JobId，可刷新
- 复制 JobId 到剪贴板

### 工具

- 聊天快捷发送（gg / hello），兼容 TextChatService 与旧聊天
- 玩家列表：刷新 → 下拉选中 → 传送到该玩家
- 重新加入当前服务器 / 跳转到同游戏其他服务器
- 一键全关、保存配置
- 交互触发：附近 ClickDetector（60 studs）、ProximityPrompt
- 工具：丢下所有工具、装备背包工具、隐藏游戏内其他 GUI
- 监控：聊天/进出记录（最近 12 条）、管理员监控（名字含 admin/mod/staff 就提示）
- 刷屏：消息预设 + 次数 + 间隔，可随时停

### 信息

版本、快捷键、当前游戏与检测依据、打开游戏列表、卸载提示。


## 四、合并时修掉的模板缺陷

原六个模板单独能用，合在一起会互相踩。以下是实际改掉的问题：

| # | 问题 | 原表现 | 处理 |
|---|---|---|---|
| 1 | `walltunnel` 用 `local ok = pcall(tryOnce)` 判成功 | `pcall` 第一返回值只是「没报错」，`tryOnce` 返回 `false` 也被当成穿过去了，成功率虚高 | 改成 `local ok, passed = pcall(...)`，只有 `passed` 才计成功 |
| 2 | 三个独立 HUD（noclip / tunnel / doornav）都抢 `F1` | 注入两个就互相打架，开一个关另一个 | 统一进一个窗口，`F1` 只归窗口，功能在页面里点 |
| 3 | `hub-skeleton` 的 `CFG = setmetatable(cfg, ...)` | 把模块级 `CFG` 换掉，第二次 `Hub.new` 时 `Size` / `Theme` 可能丢 | 改成局部 `cfg` + 局部变量 |
| 4 | hook 闭包里引用 `old` 却写在 `local ok, old = pcall(...)` 的初始化表达式内 | **`old` 被解析成全局 `nil`，一调用就炸**（`luau-analyze` 抓到） | 先 `local old` 再赋值，三处 hook 全改 |
| 5 | `分步传送` Toggle 默认 `true`，但变量初值写 `false` | 面板显示「开」，实际走直传 | 变量初值改成 `true`，并注明「Toggle 创建时不回调」 |
| 6 | 速度倍率滑条回调是空的 `function() end` | 滑条能拖，没有任何效果 | 补 `F.SpeedMultiplier` 的启停与热更新 |
| 7 | 飞行互斥用 `if live.flyAlign then return end` | 点另一个飞行时静默返回，UI 已显示「开」但没飞 | 改成先关另一种再开自己，失败时回滚开关 |
| 8 | `aimbot.luau` 自己建 `ScreenGui` 放 FOV 环 | 和主窗口两套显隐，`F1` 管不到 | 环挂到主窗口的 `ScreenGui` 上 |

---

## 五、代码结构（改的时候按这个找）

```
0. 服务 / 常量 / RT 运行期配置
1. 基础工具        mk / round / stroke / pointOver / notify / parts / rayParams
2. UI 层           Hub.new / Hub:Tab / Tab:Section / Toggle / Slider / Button / Dropdown / Label
                   Hub:Notify / Hub:UpdateActive / Hub:SetOpen / Hub:StartKeyBind / Hub:BindKey
3. 功能层 F（37）  SetWalkSpeed / SetJumpPower / Sprint / SpeedMultiplier / Noclip / InfiniteJump
                   Fly / FlyAlign / Teleport / TeleportSmooth / TeleportSpawn / TeleportRandomPlayer
                   Vertical / GodMode / AntiFall / Freeze / ScaleBody / Respawn / AntiAfk
                   Fullbright / NoShadow / ClearSky / ClearParticles / FirstPerson
                   NightVision / NoFog / Hitbox / LockView / NoSpread / AutoClick
                   SetTime / SetGravity / SetBrightness / Chat / Rejoin / ServerHop / ServerInfo
4. ESP             espTick（Highlight/名字）+ espScreenTick（方框/追踪线，每帧）
5. 战斗层 Aim      FindTarget / installSilent / InstallCameraRayHook / InstallRemoteHook
                   Start / Set / Stop / aimStep
6. 游戏适配        highestPoint / nearestPlayerPoint / jumpTo / GAMES（9 套）/ detectGame
7. 装配            8 个页签 + buildGameList + FOV 环 + 状态刷新
8. 快捷键 / Destroy / 收尾
```

**加一个功能**：在 `F` 里写一个返回 `{ Stop = ... }` 的函数，用 `addStop(handle.Stop)` 登记，然后在页签里 `Section:Toggle` 调它。

**清理约定**：
- `addConn(conn)` —— 所有连接都过一遍，`Destroy` 统一断开
- `addStop(fn)` —— 所有「关闭动作」都登记，`Destroy` 逆序执行
- 开关型功能必须能被 `Stop()` 还原：BodyMover 要 `Destroy`，`CanCollide` 要还原，hook 要装回原函数

---

## 六、验证方法（改完自己跑一遍）

```powershell
# 1. 结构粗检（括号 / 块深度）
python D:\ds4.1\gh\tools\lua_check.py D:\ds4.1\gh\dist\Hub-All.luau

# 2. 真 Luau 编译器（语法 100% 权威）
luau-compile --binary D:\ds4.1\gh\dist\Hub-All.luau > $null

# 3. 静态分析（抓未定义上值 / 类型错误 / 未用变量）
luau-analyze D:\ds4.1\gh\dist\Hub-All.luau
```

`luau-analyze` 会报一堆 `Unknown global 'game'` 之类的噪音 —— 那是没装 Roblox 类型定义，属正常。要盯的是 `TypeError` / `Unknown global` 里**你自己定义的名字**（第 4 条缺陷就是这么抓出来的）。

---

## 七、已知限制

- `BodyVelocity` / `BodyGyro` 是旧版约束，新游戏若禁用 legacy body mover，用 `AlignPosition` 那档
- `silent` 只对「客户端决定弹道」的游戏有效；服务器权威弹道必须用 `InstallRemoteHook`
- 命中盒放大改的是客户端看到的部件 Size，服务器权威判定的游戏可能无效
- 视角锁定会完全冻结相机朝向，只建议配合 silent 瞄准临时开
- 无扩散依赖工具上有 `Spread` / `Recoil` 类数字属性，没有就什么都不做
- 自动连点走 `VirtualInputManager`，部分 executor 不支持会静默失败
- 跳服 `GetPublicServersAsync` 需要 executor 支持 `request`，不支持时退回普通重进
- 方框 / 追踪线每帧重算，20 人以上房间建议只开轮廓档
- 游戏档案的关键词匹配可能误命中（比如名字含 `speed` 的地图），属预期
- 隐身只改本机透明度，别人是否看不见取决于游戏是否服务器同步角色外观
- X 光扫全图 `GetDescendants`，大地图首次开启会卡 1–2 秒
- 部件 ESP 每帧全图扫描，地图很复杂时建议只开一会儿
- 聊天记录依赖旧版 `DefaultChatSystemChatEvents`；纯 TextChatService 的游戏只能记进出
- 管理员监控是名字关键词启发式，会误报（名字里带 mod 的普通玩家）
- 刷屏间隔最低 0.5s，太激进会被游戏限流
- 配置存档需要 `writefile`，没有该函数的 executor 会提示不支持，功能不受影响
