# Hub-All.luau 使用说明（beta v0.2 Liquid Glass UI）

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

## 三、七个页签

### 游戏（自动检测）

启动时按 `game.PlaceId` 精确匹配，匹配不到再按 `game.Name` 关键词匹配：

| 游戏 | PlaceId | 专属功能 |
|---|---|---|
| 自然灾害生存 | 189707 | 传送制高点、传送最近玩家、无敌、跑图速度 |
| 力量传奇 | 3623096087 | 无限跳、飞行、传送、速度 |
| 忍者传奇 | 3956818381 | 飞行、无敌、速度 |
| Doors / 恐怖类 | 关键词 `doors` | ESP、速度、门洞导航提示 |
| MM2 / 对抗类 | 关键词 `mm2` | ESP、自动瞄准、速度 |

命中后该页显示游戏名与检测依据，下面是专属功能；没命中就显示「未适配」，通用功能照常可用。

「查看支持的游戏列表」打开独立界面：全部条目、PlaceId、标签、说明，当前游戏会高亮标 `当前游戏`，名称命中的标 `名称命中`。这个界面独立于主面板，主面板收起也能看。

### 常用

| 控件 | 范围 | 说明 |
|---|---|---|
| 行走速度 WalkSpeed | 16–400 | 直接改属性，重生后自动恢复该值 |
| 疾跑（TranslateBy） | 开关 | 位移式，不进 WalkSpeed，反作弊看不见 |
| 速度倍率 | 1–10（0.5 步进） | 只放大水平速度，保留重力 |
| 穿墙 Noclip | 开关 | 每 0.1s 重设，重生不失效；关掉时还原碰撞 |
| 无限跳 | 开关 | 挂 `JumpRequest` |
| 无敌 | 开关 | 循环补血，10Hz |
| 防 AFK | 开关 | 处理 Roblox 20 分钟无输入断线（不是游戏反作弊） |
| 夜视 | 开关 | Brightness 2 + 正午 + 全白环境光，关掉还原原值 |
| 去雾 | 开关 | FogEnd = 1e6，关掉还原 |

### 移动

- 两种飞行互斥（开一个会自动关掉另一个，UI 同步回滚）
  - `BodyVelocity + BodyGyro`：兼容性最好
  - `AlignPosition`：更顺，能精确悬停
- 飞行中：`WASD` 平移、`空格` 上升、`左 Ctrl` 下降
- 飞行速度 10–400，改滑条实时生效，不用重开
- 传送：三个滑条定坐标（X/Z ±2048，Y -512–2048）+ 三个按钮
  - 传送到坐标 / 传送到鼠标指向地面 / 传送到最近玩家
- 「分步传送」默认**开**：每步 ≤26 studs、间隔 0.09s，能过大多数位移校验；关掉就是直接写 CFrame

### 视觉

- 玩家轮廓（Highlight，最省性能，穿墙可见）
- 玩家名字 / 距离 / 血量（BillboardGui，0.2s 刷新）
- 瞄准 FOV 圆环（挂在同一 ScreenGui 上，跟着 F1 一起显隐）

### 战斗

| 控件 | 默认 | 说明 |
|---|---|---|
| 开启自动瞄准 | 关 | — |
| 工作模式 | silent | `silent` / `camera` / `mouse` |
| 瞄准部位 | Head | Head / HumanoidRootPart / UpperTorso / Torso |
| FOV 半径 | 220 px | 越小越像人 |
| 最大距离 | 600 studs | — |
| 提前量 | 0.12 s | 打移动目标 |
| 柔和度 | 0.25 | 只影响 camera 模式 |
| 隔墙不锁 | 开 | 射线可见性检查 |
| 不锁队友 | 开 | Team 对象 + Team/TeamId 属性双判 |

三种模式的区别：

- `silent` —— hook `game.__index`，只在 `self == mouse` 时返回假 `Hit` / `UnitRay` / `Target`。视角不动，最隐蔽。**依赖游戏用 mouse.Hit 决定弹道。**
- `camera` —— 直接把相机 lerp 到目标。最直观、最兼容，但画面会甩。
- `mouse` —— `mousemoverel` 把准心滑过去。折中。

游戏用**相机射线**算弹道时（`ScreenPointToRay` / `ViewportPointToRay`），在控制台补一刀：
```lua
getgenv().__HubAim.InstallCameraRayHook()
```

游戏是**服务器算弹道**（你发的是方向向量）时，挂 remote：
```lua
getgenv().__HubAim.InstallRemoteHook(game:GetService("ReplicatedStorage").Weapon.Fire)
```
它会把该 remote 参数里第一个 `Vector3`（长度 <100 当方向量）或 `CFrame` 换成朝向目标的值。

自定义目标过滤：
```lua
getgenv().__HubAim.filter = function(pl)
    return not pl:GetAttribute("Spectating")   -- 返回 false 就跳过这个人
end
```

executor 没有 `hookmetamethod` 时，`silent` 会自动降到 `camera` 并弹通知，不会卡死。

### 穿透

> 自动撞墙已移除：它靠服务端位移回弹，成功率不稳定、容易原地转圈。要穿墙用「常用 → 穿墙 Noclip」。

**门洞导航**
- 目标结构里 `Walls` / `Structures` 有 clip 检测，但 `doorway` 中间那块 `CanCollide=false` 的空洞是合法通行
- 「走到最近门洞并穿过」：先走门洞中心，再沿通道轴多走 8 studs
- 「只扫描」：不移动，只报门洞名、距离、通道方向

### 信息

版本、快捷键说明、保存配置、一键关闭全部、卸载提示。

---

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
1. 基础工具        mk / round / stroke / notify / parts / rayParams
2. UI 层           Hub.new / Hub:Tab / Tab:Section / Toggle / Slider / Button / Dropdown / Label
3. 功能层 F        SetWalkSpeed / Sprint / SpeedMultiplier / Noclip / InfiniteJump
                   Fly / FlyAlign / ESP / Teleport / TeleportSmooth / GodMode
                   NightVision / NoFog / AntiAfk
4. 战斗层 Aim      FindTarget / installSilent / InstallCameraRayHook / InstallRemoteHook
                   Start / Set / Stop / aimStep
5. 穿透层          Tunnel（撞墙）/ DoorNav（门洞）
6. 装配            buildUI：六个页签 + FOV 环 + 状态刷新
7. 快捷键 / Destroy / 收尾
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
- 撞墙穿透是概率事件，不是必过；角度范围开太大容易原地转圈
- 门洞导航按名字含 `doorway` 找模型，改过名的地图要改 `allDoorways()` 的匹配串
- `ESP` 名字档每 0.2s 全量刷新，20 人以上房间建议只开轮廓档
- 配置存档需要 `writefile`，没有该函数的 executor 会提示不支持，功能不受影响
