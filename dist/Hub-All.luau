--[[
    Hub-All.luau  —  零依赖一体化脚本中心  v0.5 (beta) Liquid Glass UI
    ══════════════════════════════════════════════════════════════════════
    由 D:\ds4.1\gh\template\ 下六个模板合并而成（不是简单拼接，是重构）：

      hub-skeleton.luau  →  UI 层：Hub / Tab / Section，纯 Instance 搭建
      features.luau      →  功能层：速度三流派 / 穿墙 / 跳 / 飞 / ESP / 传送 / 无敌 / 环境 / AFK
      aimbot.luau        →  战斗层：silent / camera / mouse 三模式 + FOV 环 + RemoteHook
      noclip.luau        →  并入「常用」页的穿墙开关，不再单独开 HUD
      walltunnel.luau    →  自动撞墙已移除（概率穿墙不稳定，穿墙用 Noclip）
      doorwaynav.luau    →  并入「穿透」页，同上

    ── 合并时修掉的四个模板缺陷 ──────────────────────────────────────
      1. walltunnel 用 `local ok = pcall(tryOnce)` 判成功 —— pcall 的第一个
         返回值是"没报错"，tryOnce 返回 false 也会被当成穿过去了。
         这里改成 `local ok, passed = pcall(...)`，只有 passed 才计成功。
      2. 三个独立 HUD（noclip / tunnel / doornav）都抢 F1，注入两个就互相打架。
         现在统一一个窗口，F1 只归窗口，功能键改在页面里点。
      3. hub-skeleton 的 `CFG = setmetatable(cfg, ...)` 会把模块级 CFG 换掉，
         第二次 new 时 Size/Theme 可能丢。改成局部 cfg + 局部变量。
      4. 各模板的 Stop 只管自己，重载后残留 BodyVelocity / Highlight / hook。
         现在统一 Cleanup 登记表，Destroy 时逆序还原。

    ── 用法 ─────────────────────────────────────────────────────────
      1) 整段注入（executor 里 loadstring 或直接执行）
      2) 改 UI 文字：搜 CFG.Title / CFG.Subtitle / CFG.Footer
      3) 加功能：在 buildUI() 里照 Section:Toggle / Slider / Button 的写法写
      4) 卸载：getgenv().__Hub:Destroy()   —— 会关功能、断连接、还原 hook

    ── 快捷键 ───────────────────────────────────────────────────────
      F   显示 / 隐藏窗口（单个 F 键）
      F2  一键关闭全部功能（窗口保留）
      F3  保存当前配置（executor 支持 writefile 时）
      每个功能开关和操作按钮都可独立绑定键位

    ── 依赖 ─────────────────────────────────────────────────────────
      必需：无
      可选：hookmetamethod / hookfunction（silent 瞄准）
            mousemoverel（mouse 瞄准）
            writefile / readfile / isfile（F3 存档）
      缺哪个就降级哪个，不会中断加载。
]]

-- ══════════════════════════════════════════════════════════════════════
-- 0. 服务 / 常量
-- ══════════════════════════════════════════════════════════════════════
local Players      = game:GetService("Players")
local UIS          = game:GetService("UserInputService")
local RunService   = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Lighting     = game:GetService("Lighting")
local StarterGui   = game:GetService("StarterGui")
local GuiService   = game:GetService("GuiService")
local HttpService  = game:GetService("HttpService")
local Workspace    = workspace

local LP = Players.LocalPlayer
local PG = LP:WaitForChild("PlayerGui")

local VERSION  = "0.5"
local SAVE_FILE = "HubAll.json"

local function cam()
    return Workspace.CurrentCamera
end

local CFG = {
    Title    = "一体化脚本中心",
    Subtitle = "zero-dependency · v" .. VERSION,
    Footer   = "F 面板  ·  F2 全部关闭  ·  F3 保存配置  ·  每个开关可绑定快捷键",
    Theme = {
        Bg      = Color3.fromRGB(11, 15, 23),
        Panel   = Color3.fromRGB(15, 21, 32),
        Card    = Color3.fromRGB(20, 29, 43),
        Row     = Color3.fromRGB(17, 25, 38),
        Accent  = Color3.fromRGB(93, 226, 192),
        Accent2 = Color3.fromRGB(133, 126, 255),
        Ok      = Color3.fromRGB(93, 226, 192),
        Warn    = Color3.fromRGB(255, 190, 105),
        Bad     = Color3.fromRGB(255, 116, 135),
        Text    = Color3.fromRGB(235, 242, 250),
        Dim     = Color3.fromRGB(137, 153, 174),
        Line    = Color3.fromRGB(37, 51, 70),
    },
    Size = UDim2.fromOffset(660, 480),
}

local T = CFG.Theme

-- 运行期配置（会被 F3 存档）
local RT = {
    walkspeed = 16,
    jumpPower = 50,
    flySpeed  = 60,
    aimMode   = "silent",
    aimPart   = "Head",
    aimFov    = 220,
    gravity   = 196.2,
    clockTime = 14,
}

-- 统一清理登记
local Cleanup = { conns = {}, stops = {} }

local function addConn(c)
    table.insert(Cleanup.conns, c)
    return c
end

local function addStop(fn)
    table.insert(Cleanup.stops, fn)
    return fn
end

-- 可绑定热键的条目：开关放进 Switches（也供 F2 全关），按钮只放进 Bindings。
local Switches = {}
local Bindings = {}

local function prettyKey(keyCode)
    if not keyCode then return "KEY" end
    local name = keyCode.Name
    local aliases = {
        LeftControl = "LCTRL", RightControl = "RCTRL",
        LeftShift = "LSHIFT", RightShift = "RSHIFT",
        LeftAlt = "LALT", RightAlt = "RALT",
        Backspace = "BKSP", Return = "ENTER",
        PageUp = "PGUP", PageDown = "PGDN",
    }
    return aliases[name] or name:upper()
end

local function regSwitch(ctl, name)
    local entry = { ctl = ctl, name = name, keyCode = nil, kind = "toggle" }
    table.insert(Switches, entry)
    table.insert(Bindings, entry)
    return entry
end

local function regAction(name, action)
    local entry = { name = name, action = action, keyCode = nil, kind = "action" }
    table.insert(Bindings, entry)
    return entry
end

-- ══════════════════════════════════════════════════════════════════════
-- 1. 基础工具
-- ══════════════════════════════════════════════════════════════════════
local function mk(class, props, parent)
    local o = Instance.new(class)
    for k, v in pairs(props or {}) do o[k] = v end
    if parent then
        o.Parent = parent
        if parent:IsA("GuiObject") and o:IsA("GuiObject") then
            o.ZIndex = math.max(o.ZIndex, parent.ZIndex)
        end
    end
    return o
end

local function round(inst, r)
    mk("UICorner", { CornerRadius = UDim.new(0, r) }, inst)
end

local function stroke(inst, color, thickness, alpha)
    mk("UIStroke", {
        Color = color or T.Line,
        Thickness = thickness or 1,
        Transparency = alpha or 0.35,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
    }, inst)
end

local function pointOver(guiObject, point)
    local p = guiObject.AbsolutePosition
    local s = guiObject.AbsoluteSize
    return point.X >= p.X and point.X <= p.X + s.X
        and point.Y >= p.Y and point.Y <= p.Y + s.Y
end

local function notify(text, dur)
    pcall(function()
        StarterGui:SetCore("SendNotification", {
            Title = CFG.Title, Text = tostring(text), Duration = dur or 3,
        })
    end)
end

local function parts()
    local c = LP.Character
    if not c then return end
    return c, c:FindFirstChild("HumanoidRootPart"), c:FindFirstChildOfClass("Humanoid")
end

local function rayParams(exclude)
    local p = RaycastParams.new()
    p.FilterType = Enum.RaycastFilterType.Exclude
    local list = {}
    if LP.Character then table.insert(list, LP.Character) end
    if exclude then table.insert(list, exclude) end
    p.FilterDescendantsInstances = list
    return p
end

-- ══════════════════════════════════════════════════════════════════════
-- 2. UI 层：Hub / Tab / Section
-- ══════════════════════════════════════════════════════════════════════
local Hub = {}
Hub.__index = Hub
local Tab = {}
Tab.__index = Tab
local Section = {}
Section.__index = Section

-- 卸载上一次注入，避免窗口叠加
do
    local old = getgenv().__Hub
    if typeof(old) == "table" and typeof(old.Destroy) == "function" then
        pcall(old.Destroy, old)
    end
end

function Hub.new(cfg)
    local self = setmetatable({
        tabs = {}, switches = Switches, _open = false, _animToken = 0,
        settings = { dock = true, toast = true, forceMouse = true, dockMax = 8, dockWidth = 224 },
    }, Hub)
    cfg = cfg or {}
    local title    = cfg.Title    or CFG.Title
    local subtitle = cfg.Subtitle or CFG.Subtitle
    local footer   = cfg.Footer   or CFG.Footer
    local size     = cfg.Size     or CFG.Size

    local gui = mk("ScreenGui", {
        Name = "HubAll",
        ResetOnSpawn = false,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        DisplayOrder = 100,
        IgnoreGuiInset = true,
    }, PG)

    local root = mk("Frame", {
        Name = "Root",
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        ZIndex = 1,
    }, gui)

    -- Overlay 是独立层：面板收起时，常驻状态栈与 Toast 仍然可见。
    local overlayGui = mk("ScreenGui", {
        Name = "HubAllOverlay",
        ResetOnSpawn = false,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        DisplayOrder = 101,
        IgnoreGuiInset = true,
    }, PG)

    -- 用 IgnoreGuiInset + 纯 Offset，面板与屏幕坐标一一对应。
    local vp0 = (cam() and cam().ViewportSize) or Vector2.new(1920, 1080)
    local initX = math.max(0, vp0.X - size.X.Offset - 24)
    local initY = 70

    local shadow = mk("Frame", {
        Name = "WindowShadow",
        Size = size,
        Position = UDim2.fromOffset(initX + 7, initY + 8),
        BackgroundColor3 = Color3.fromRGB(0, 0, 0),
        BackgroundTransparency = 0.38,
        BorderSizePixel = 0,
        ZIndex = 0,
    }, root)
    round(shadow, 18)

    local win = mk("Frame", {
        Name = "Window",
        Size = size,
        -- 默认贴右上：面板居中/贴左上时，游戏里左键点击会误触开关和滑块
        Position = UDim2.fromOffset(initX, initY),
        BackgroundColor3 = T.Bg,
        BackgroundTransparency = 0.12,
        BorderSizePixel = 0,
        ClipsDescendants = true,
        ZIndex = 1,
    }, root)
    local winScale = mk("UIScale", { Scale = 1 }, win)
    round(win, 16)
    stroke(win, T.Line, 1, 0.18)

    -- 右下角缩放把手：拖拽改窗口尺寸
    local grip = mk("TextButton", {
        Name = "ResizeGrip",
        AnchorPoint = Vector2.new(1, 1),
        Position = UDim2.new(1, -4, 1, -4),
        Size = UDim2.fromOffset(20, 20),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        AutoButtonColor = false,
        Text = "",
        ZIndex = 20,
    }, win)
    local gripMark = mk("Frame", {
        Size = UDim2.fromOffset(10, 10),
        Position = UDim2.fromOffset(8, 8),
        BackgroundTransparency = 1,
        ZIndex = 21,
    }, grip)
    for _, off in ipairs({ { 0, 0 }, { 4, 0 }, { 0, 4 }, { 8, 0 }, { 0, 8 }, { 4, 4 } }) do
        mk("Frame", {
            Size = UDim2.fromOffset(2, 2),
            Position = UDim2.fromOffset(off[1], off[2]),
            BackgroundColor3 = T.Dim,
            BackgroundTransparency = 0.35,
            BorderSizePixel = 0,
            ZIndex = 22,
        }, gripMark)
    end

    -- 标题栏：品牌块 + 标题 + 状态胶囊
    local bar = mk("Frame", {
        Name = "Bar",
        Size = UDim2.new(1, 0, 0, 64),
        BackgroundColor3 = T.Panel,
        BorderSizePixel = 0,
        ZIndex = 2,
    }, win)
    mk("UIGradient", {
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.fromRGB(19, 32, 46)),
            ColorSequenceKeypoint.new(1, Color3.fromRGB(15, 21, 32)),
        }),
        Rotation = 0,
    }, bar)

    local logo = mk("Frame", {
        Name = "BrandMark",
        Size = UDim2.fromOffset(38, 38),
        Position = UDim2.fromOffset(16, 13),
        BackgroundColor3 = T.Accent,
        BorderSizePixel = 0,
        ZIndex = 3,
    }, bar)
    round(logo, 12)
    mk("UIGradient", {
        Color = ColorSequence.new(T.Accent, T.Accent2),
        Rotation = 35,
    }, logo)
    mk("TextLabel", {
        BackgroundTransparency = 1,
        Size = UDim2.fromScale(1, 1),
        Font = Enum.Font.GothamBlack,
        TextSize = 17,
        TextColor3 = T.Bg,
        Text = "H",
        ZIndex = 4,
    }, logo)

    mk("TextLabel", {
        Name = "Title",
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(66, 11),
        Size = UDim2.new(1, -210, 0, 23),
        Font = Enum.Font.GothamBold,
        TextSize = 16,
        TextColor3 = T.Text,
        TextXAlignment = Enum.TextXAlignment.Left,
        Text = title,
        ZIndex = 3,
    }, bar)

    mk("TextLabel", {
        Name = "Subtitle",
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(67, 36),
        Size = UDim2.new(1, -215, 0, 15),
        Font = Enum.Font.Gotham,
        TextSize = 10,
        TextColor3 = T.Dim,
        TextXAlignment = Enum.TextXAlignment.Left,
        Text = subtitle,
        ZIndex = 3,
    }, bar)

    local titleSheen = mk("Frame", {
        Name = "TitleSheen",
        Position = UDim2.fromOffset(-180, 0),
        Size = UDim2.new(0, 150, 1, 0),
        BackgroundColor3 = Color3.fromRGB(255, 255, 255),
        BackgroundTransparency = 0.9,
        BorderSizePixel = 0,
        ZIndex = 2,
        ClipsDescendants = true,
    }, bar)
    mk("UIGradient", {
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 1),
            NumberSequenceKeypoint.new(0.5, 0.55),
            NumberSequenceKeypoint.new(1, 1),
        }),
        Rotation = 15,
    }, titleSheen)

    local ready = mk("Frame", {
        Name = "ReadyBadge",
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -54, 0, 19),
        Size = UDim2.fromOffset(76, 26),
        BackgroundColor3 = Color3.fromRGB(22, 51, 53),
        BorderSizePixel = 0,
        ZIndex = 3,
    }, bar)
    round(ready, 13)
    local readyDot = mk("Frame", {
        Size = UDim2.fromOffset(6, 6),
        Position = UDim2.fromOffset(10, 10),
        BackgroundColor3 = T.Accent,
        BorderSizePixel = 0,
        ZIndex = 4,
    }, ready)
    round(readyDot, 3)
    mk("TextLabel", {
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(22, 0),
        Size = UDim2.new(1, -25, 1, 0),
        Font = Enum.Font.GothamBold,
        TextSize = 9,
        TextColor3 = T.Accent,
        TextXAlignment = Enum.TextXAlignment.Left,
        Text = "READY",
        ZIndex = 4,
    }, ready)

    mk("Frame", {
        Size = UDim2.new(1, 0, 0, 2),
        Position = UDim2.new(0, 0, 1, -2),
        BackgroundColor3 = T.Accent,
        BorderSizePixel = 0,
        ZIndex = 4,
    }, bar)

    local close = mk("TextButton", {
        Name = "Close",
        Size = UDim2.fromOffset(28, 28),
        Position = UDim2.new(1, -40, 0, 18),
        BackgroundColor3 = Color3.fromRGB(44, 31, 44),
        BorderSizePixel = 0,
        Font = Enum.Font.GothamBold,
        Text = "×",
        TextSize = 17,
        TextColor3 = Color3.fromRGB(255, 157, 173),
        AutoButtonColor = false,
        ZIndex = 5,
    }, bar)
    round(close, 9)
    close.MouseEnter:Connect(function()
        TweenService:Create(close, TweenInfo.new(0.12), { BackgroundColor3 = Color3.fromRGB(83, 40, 55) }):Play()
    end)
    close.MouseLeave:Connect(function()
        TweenService:Create(close, TweenInfo.new(0.12), { BackgroundColor3 = Color3.fromRGB(44, 31, 44) }):Play()
    end)
    close.MouseButton1Click:Connect(function() self:SetOpen(false) end)

    -- 左侧导航
    local side = mk("Frame", {
        Name = "Side",
        Size = UDim2.new(0, 158, 1, -90),
        Position = UDim2.fromOffset(0, 64),
        BackgroundColor3 = T.Panel,
        BorderSizePixel = 0,
    }, win)
    mk("TextLabel", {
        Name = "NavCaption",
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(17, 13),
        Size = UDim2.new(1, -28, 0, 15),
        Font = Enum.Font.GothamBold,
        TextSize = 9,
        TextColor3 = T.Dim,
        TextXAlignment = Enum.TextXAlignment.Left,
        Text = "WORKSPACE",
    }, side)

    local sideList = mk("ScrollingFrame", {
        Size = UDim2.new(1, 0, 1, -39),
        Position = UDim2.fromOffset(0, 34),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 2,
        ScrollBarImageColor3 = T.Line,
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
    }, side)
    mk("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, sideList)
    mk("UIPadding", {
        PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10),
        PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 8),
    }, sideList)

    -- 右侧内容区
    local content = mk("Frame", {
        Name = "Content",
        Size = UDim2.new(1, -158, 1, -90),
        Position = UDim2.fromOffset(158, 64),
        BackgroundTransparency = 1,
    }, win)

    -- 底栏
    local footerBar = mk("Frame", {
        Name = "Footer",
        Size = UDim2.new(1, 0, 0, 26),
        Position = UDim2.new(0, 0, 1, -26),
        BackgroundColor3 = T.Panel,
        BorderSizePixel = 0,
    }, win)
    mk("Frame", {
        Size = UDim2.new(1, 0, 0, 1),
        BackgroundColor3 = T.Line,
        BorderSizePixel = 0,
    }, footerBar)
    mk("TextLabel", {
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(14, 1),
        Size = UDim2.new(1, -28, 1, -1),
        Font = Enum.Font.GothamMedium,
        TextSize = 10,
        TextColor3 = T.Dim,
        Text = footer,
        TextXAlignment = Enum.TextXAlignment.Center,
    }, footerBar)

    self.gui, self.overlayGui, self.win, self.winScale, self.shadow, self.sideList, self.content = gui, overlayGui, win, winScale, shadow, sideList, content
    self._restPosition = win.Position
    self._restShadowPosition = shadow.Position

    -- 拖动（带屏幕边界钳制，防止拖出视口后标题栏找不回来）
    local dragging, dragStart, startAbs = false, nil, nil

    local function clampToViewport(x, y)
        local vp = (cam() and cam().ViewportSize) or Vector2.new(1920, 1080)
        local inset = GuiService:GetGuiInset()
        x = math.clamp(x, 0, math.max(0, vp.X - size.X.Offset))
        y = math.clamp(y, 0, math.max(0, vp.Y - inset.Y - size.Y.Offset))
        return x, y
    end

    bar.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = UIS:GetMouseLocation()
            startAbs = Vector2.new(win.Position.X.Offset, win.Position.Y.Offset)
        end
    end)
    UIS.InputChanged:Connect(function(input)
        if not dragging then return end
        if input.UserInputType ~= Enum.UserInputType.MouseMovement
        and input.UserInputType ~= Enum.UserInputType.Touch then return end
        local mouseNow = UIS:GetMouseLocation()
        local d = mouseNow - dragStart
        local nx, ny = clampToViewport(startAbs.X + d.X, startAbs.Y + d.Y)
        win.Position = UDim2.fromOffset(nx, ny)
        shadow.Position = UDim2.fromOffset(nx + 7, ny + 8)
        self._restPosition = win.Position
        self._restShadowPosition = shadow.Position
        self.dockPosition = UDim2.fromOffset(math.max(236, nx - 14), ny + 6)
        self.dockHiddenPosition = self.dockPosition + UDim2.fromOffset(18, 0)
        if self.activeDockVisible then self.ActiveDock.Position = self.dockPosition end
    end)
    UIS.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end)

    -- 缩放：拖右下角把手改 Size，带上下限
    local resizing, resizeStart, sizeStart = false, nil, nil
    local MIN_W, MIN_H, MAX_W, MAX_H = 460, 340, 1400, 1000

    local function applySize(w, h)
        w = math.clamp(w, MIN_W, MAX_W)
        h = math.clamp(h, MIN_H, MAX_H)
        win.Size = UDim2.fromOffset(w, h)
        shadow.Size = UDim2.fromOffset(w, h)
        self.size = Vector2.new(w, h)
    end

    grip.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
            resizing = true
            resizeStart = UIS:GetMouseLocation()
            sizeStart = Vector2.new(win.Size.X.Offset, win.Size.Y.Offset)
        end
    end)
    UIS.InputChanged:Connect(function(input)
        if not resizing then return end
        if input.UserInputType ~= Enum.UserInputType.MouseMovement
        and input.UserInputType ~= Enum.UserInputType.Touch then return end
        local d = UIS:GetMouseLocation() - resizeStart
        applySize(sizeStart.X + d.X, sizeStart.Y + d.Y)
    end)
    UIS.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
            resizing = false
        end
    end)

    self.applySize = applySize
    self.MIN_SIZE = Vector2.new(MIN_W, MIN_H)
    self.MAX_SIZE = Vector2.new(MAX_W, MAX_H)

    -- Toast 栈：动画提示永远独立于主面板的显隐状态。
    local notes = mk("Frame", {
        Name = "Notes",
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -18, 0, 18),
        Size = UDim2.fromOffset(310, 360),
        BackgroundTransparency = 1,
        ZIndex = 50,
    }, overlayGui)
    mk("UIListLayout", {
        Padding = UDim.new(0, 8),
        HorizontalAlignment = Enum.HorizontalAlignment.Right,
        VerticalAlignment = Enum.VerticalAlignment.Top,
        SortOrder = Enum.SortOrder.LayoutOrder,
    }, notes)
    self.notes = notes

    -- 面板打开时才使用场景模糊，常驻 dock 和 toast 放在独立 overlay。
    local blur = Instance.new("BlurEffect")
    blur.Name = "HubAllGlassBlur"
    blur.Size = 0
    blur.Parent = Lighting
    self.blur = blur

    -- 常驻运行状态 dock：关闭主面板时仍显示当前启用功能。
    local dockWidth = 224
    -- AnchorPoint.X=1，Dock 的 X 是右边缘：紧贴窗口左侧留 14px 间距。
    local dockX = math.max(dockWidth + 12, initX - 14)
    self._dockBaseX = dockX
    self.dockPosition = UDim2.fromOffset(dockX, initY + 6)
    self.dockHiddenPosition = UDim2.fromOffset(dockX + 18, initY + 6)
    local dock = mk("Frame", {
        Name = "ActiveDock",
        AnchorPoint = Vector2.new(1, 0),
        Position = self.dockHiddenPosition,
        Size = UDim2.fromOffset(dockWidth, 190),
        BackgroundColor3 = T.Panel,
        BackgroundTransparency = 0.14,
        BorderSizePixel = 0,
        Visible = false,
        ClipsDescendants = true,
        ZIndex = 20,
    }, overlayGui)
    round(dock, 15)
    stroke(dock, Color3.fromRGB(112, 186, 190), 1, 0.48)
    mk("UIGradient", {
        Color = ColorSequence.new(Color3.fromRGB(22, 43, 52), T.Panel),
        Rotation = 90,
    }, dock)
    mk("TextLabel", {
        Name = "ActiveTitle",
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(14, 10),
        Size = UDim2.new(1, -86, 0, 16),
        Font = Enum.Font.GothamBold,
        TextSize = 9,
        TextColor3 = T.Dim,
        TextXAlignment = Enum.TextXAlignment.Left,
        Text = "RUNNING NOW",
        ZIndex = 22,
    }, dock)
    local count = mk("TextLabel", {
        Name = "ActiveCount",
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -12, 0, 9),
        Size = UDim2.fromOffset(54, 18),
        BackgroundColor3 = Color3.fromRGB(22, 51, 53),
        BorderSizePixel = 0,
        Font = Enum.Font.GothamBold,
        TextSize = 8,
        TextColor3 = T.Accent,
        Text = "ACTIVE  00",
        ZIndex = 22,
    }, dock)
    round(count, 8)
    mk("Frame", {
        Name = "DockRule",
        Position = UDim2.fromOffset(13, 34),
        Size = UDim2.new(1, -26, 0, 1),
        BackgroundColor3 = T.Line,
        BorderSizePixel = 0,
        ZIndex = 22,
    }, dock)
    local empty = mk("TextLabel", {
        Name = "ActiveEmpty",
        BackgroundTransparency = 1,
        Visible = true,
        Position = UDim2.fromOffset(13, 44),
        Size = UDim2.new(1, -26, 0, 38),
        Font = Enum.Font.Gotham,
        TextSize = 9,
        TextColor3 = T.Dim,
        TextWrapped = true,
        Text = "Nothing active.\nEnabled features stay pinned here.",
        ZIndex = 22,
    }, dock)
    local activeList = mk("ScrollingFrame", {
        Name = "ActiveList",
        Position = UDim2.fromOffset(10, 42),
        Size = UDim2.new(1, -20, 1, -52),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 2,
        ScrollBarImageColor3 = T.Accent,
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ZIndex = 22,
    }, dock)
    mk("UIListLayout", {
        Padding = UDim.new(0, 5),
        SortOrder = Enum.SortOrder.LayoutOrder,
    }, activeList)
    mk("UIPadding", {
        PaddingLeft = UDim.new(0, 2), PaddingRight = UDim.new(0, 2),
        PaddingTop = UDim.new(0, 2), PaddingBottom = UDim.new(0, 5),
    }, activeList)
    self.ActiveDock, self.activeList = dock, activeList
    self.activeCount, self.activeEmpty = count, empty

    local shineTween = TweenService:Create(titleSheen, TweenInfo.new(3.8, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1), {
        Position = UDim2.new(1, 180, 0, 0),
    })
    shineTween:Play()
    self.shineTween = shineTween

    return self
end

function Hub:Notify(text, dur, enabled)
    if self.settings and self.settings.toast == false then return end
    local positive = enabled ~= false
    if positive and self._positiveToast then
        pcall(task.cancel, self._positiveToast)
        self._positiveToast = nil
    end
    if positive then self._positiveToast = task.delay(dur or 2.8, function() self._positiveToast = nil end) end
    local accent = positive and T.Accent or T.Bad
    local tint = positive and Color3.fromRGB(19, 47, 46) or Color3.fromRGB(49, 27, 39)
    local card = mk("Frame", {
        Name = "GlassToast",
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, 30, 0, 0),
        Size = UDim2.fromOffset(290, 58),
        BackgroundColor3 = T.Panel,
        BackgroundTransparency = 0.12,
        BorderSizePixel = 0,
        ClipsDescendants = true,
        ZIndex = 50,
    }, self.notes)
    round(card, 15)
    stroke(card, accent, 1, 0.32)
    mk("UIGradient", {
        Color = ColorSequence.new(tint, T.Card),
        Rotation = 0,
    }, card)

    local rail = mk("Frame", {
        Name = "AccentRail",
        Size = UDim2.new(0, 3, 1, -20),
        Position = UDim2.fromOffset(9, 10),
        BackgroundColor3 = accent,
        BorderSizePixel = 0,
        ZIndex = 52,
    }, card)
    round(rail, 2)

    local icon = mk("Frame", {
        Size = UDim2.fromOffset(28, 28),
        Position = UDim2.fromOffset(21, 15),
        BackgroundColor3 = tint,
        BorderSizePixel = 0,
        ZIndex = 51,
    }, card)
    round(icon, 10)
    mk("TextLabel", {
        BackgroundTransparency = 1,
        Size = UDim2.fromScale(1, 1),
        Font = Enum.Font.GothamBold,
        TextSize = 14,
        TextColor3 = accent,
        Text = positive and "✓" or "×",
        ZIndex = 53,
    }, icon)

    mk("TextLabel", {
        Name = "ToastTitle",
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(59, 10),
        Size = UDim2.new(1, -72, 0, 16),
        Font = Enum.Font.GothamBold,
        TextSize = 10,
        TextColor3 = accent,
        TextXAlignment = Enum.TextXAlignment.Left,
        Text = positive and "FEATURE ENABLED" or "FEATURE DISABLED",
        ZIndex = 52,
    }, card)
    mk("TextLabel", {
        Name = "ToastMessage",
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(59, 29),
        Size = UDim2.new(1, -72, 0, 18),
        Font = Enum.Font.GothamMedium,
        TextSize = 10,
        TextColor3 = T.Text,
        TextTruncate = Enum.TextTruncate.AtEnd,
        TextXAlignment = Enum.TextXAlignment.Left,
        Text = tostring(text),
        ZIndex = 52,
    }, card)

    card.BackgroundTransparency = 1
    card.Size = UDim2.fromOffset(270, 54)
    TweenService:Create(card, TweenInfo.new(0.38, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
        Position = UDim2.new(1, 0, 0, 0),
        Size = UDim2.fromOffset(290, 58),
        BackgroundTransparency = 0.12,
    }):Play()

    task.delay(dur or 2.8, function()
        if not (card and card.Parent) then return end
        local out = TweenService:Create(card, TweenInfo.new(0.28, Enum.EasingStyle.Quint, Enum.EasingDirection.In), {
            Position = UDim2.new(1, 28, 0, 0),
            BackgroundTransparency = 1,
        })
        out:Play()
        out.Completed:Wait()
        if card and card.Parent then card:Destroy() end
    end)
end

function Hub:UpdateActive()
    if not self.activeList then return end
    for _, child in ipairs(self.activeList:GetChildren()) do
        if child:IsA("Frame") and child.Name == "ActiveItem" then child:Destroy() end
    end

    local active = {}
    for _, entry in ipairs(Bindings) do
        if entry.kind == "toggle" and entry.showInDock ~= false and entry.ctl and entry.ctl.Get() then
            table.insert(active, entry)
        end
    end

    local total = #active
    local limit = (self.settings and self.settings.dockMax) or 8
    while #active > limit do table.remove(active) end

    self.activeCount.Text = string.format("ACTIVE  %02d", total)
    self.activeEmpty.Visible = total == 0

    -- Dock 显示开关：关掉就整块隐藏，但计数仍然维护
    if self.settings and self.settings.dock == false then
        self.activeDockVisible = false
        self.ActiveDock.Visible = false
        return
    end

    if #active > 0 and not self.activeDockVisible then
        self.activeDockVisible = true
        self.ActiveDock.Visible = true
        self.ActiveDock.BackgroundTransparency = 1
        self.ActiveDock.Position = self.dockHiddenPosition
        TweenService:Create(self.ActiveDock, TweenInfo.new(0.42, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
            Position = self.dockPosition,
            BackgroundTransparency = 0.14,
        }):Play()
    elseif #active == 0 and self.activeDockVisible then
        self.activeDockVisible = false
        local dockTween = TweenService:Create(self.ActiveDock, TweenInfo.new(0.25, Enum.EasingStyle.Quint, Enum.EasingDirection.In), {
            Position = self.dockHiddenPosition,
            BackgroundTransparency = 1,
        })
        dockTween:Play()
        dockTween.Completed:Connect(function()
            if not self.activeDockVisible then self.ActiveDock.Visible = false end
        end)
    end
    for i, entry in ipairs(active) do
        local item = mk("Frame", {
            Name = "ActiveItem",
            Size = UDim2.new(1, 0, 0, 34),
            BackgroundColor3 = Color3.fromRGB(19, 37, 43),
            BorderSizePixel = 0,
            LayoutOrder = i,
        }, self.activeList)
        round(item, 9)
        local dot = mk("Frame", {
            Size = UDim2.fromOffset(6, 6),
            Position = UDim2.fromOffset(9, 14),
            BackgroundColor3 = T.Accent,
            BorderSizePixel = 0,
        }, item)
        round(dot, 3)
        mk("TextLabel", {
            BackgroundTransparency = 1,
            Position = UDim2.fromOffset(22, 0),
            Size = UDim2.new(1, -72, 1, 0),
            Font = Enum.Font.GothamMedium,
            TextSize = 9,
            TextColor3 = T.Text,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
            Text = entry.name,
        }, item)
        mk("TextLabel", {
            BackgroundTransparency = 1,
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, -30, 0.5, 0),
            Size = UDim2.fromOffset(44, 20),
            Font = Enum.Font.GothamBold,
            TextSize = 8,
            TextColor3 = T.Accent,
            TextXAlignment = Enum.TextXAlignment.Right,
            Text = entry.keyCode and prettyKey(entry.keyCode) or "ON",
        }, item)

        -- 点 ✕ 直接关掉这个功能
        local off = mk("TextButton", {
            Name = "DockOff",
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, -6, 0.5, 0),
            Size = UDim2.fromOffset(20, 20),
            BackgroundColor3 = Color3.fromRGB(40, 28, 38),
            BorderSizePixel = 0,
            AutoButtonColor = false,
            Font = Enum.Font.GothamBold,
            TextSize = 11,
            TextColor3 = Color3.fromRGB(255, 157, 173),
            Text = "×",
        }, item)
        round(off, 6)
        off.MouseEnter:Connect(function()
            TweenService:Create(off, TweenInfo.new(0.12), {
                BackgroundColor3 = Color3.fromRGB(78, 38, 52),
            }):Play()
        end)
        off.MouseLeave:Connect(function()
            TweenService:Create(off, TweenInfo.new(0.12), {
                BackgroundColor3 = Color3.fromRGB(40, 28, 38),
            }):Play()
        end)
        off.MouseButton1Click:Connect(function()
            pcall(function() entry.ctl.Set(false) end)
        end)
    end
end

function Hub:SetOpen(open)
    if not (self.gui and self.win) then return end
    if open == nil then open = not self._open end
    if self._open == open and self._initialized then return end
    self._open = open
    self._initialized = true
    if not self._open and self._bindingEntry then
        self:BindKey(Enum.KeyCode.Escape)
    end
    self._animToken += 1
    local token = self._animToken

    if self._open then
        self.gui.Enabled = true
        self.overlayGui.Enabled = true

        -- 强制鼠标可用：面板一打开就把光标放出来、解除锁定
        if self.settings and self.settings.forceMouse ~= false then
            if not self._mouseSaved then
                self._mouseSaved = {
                    icon = UIS.MouseIconEnabled,
                    behavior = UIS.MouseBehavior,
                }
            end
            pcall(function() UIS.MouseIconEnabled = true end)
            pcall(function() UIS.MouseBehavior = Enum.MouseBehavior.Default end)
            pcall(function() UIS.ModalEnabled = false end)
            pcall(function()
                if LP.CameraMode == Enum.CameraMode.LockFirstPerson then
                    LP.CameraMode = Enum.CameraMode.Classic
                    self._restoreFpCam = true
                end
            end)
        end

        self.win.Visible = true
        self.win.BackgroundTransparency = 0.12
        self.win.Position = self._restPosition + UDim2.fromOffset(0, 14)
        if self.winScale then self.winScale.Scale = 0.965 end
        if self.shadow then
            self.shadow.Visible = true
            self.shadow.BackgroundTransparency = 1
            self.shadow.Position = self._restShadowPosition or (self._restPosition + UDim2.fromOffset(7, 8))
        end
        if self.blur then
            TweenService:Create(self.blur, TweenInfo.new(0.36, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Size = 8 }):Play()
        end
        TweenService:Create(self.win, TweenInfo.new(0.48, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
            Position = self._restPosition,
            BackgroundTransparency = 0,
        }):Play()
        if self.shadow then
            TweenService:Create(self.shadow, TweenInfo.new(0.48, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
                Position = self._restShadowPosition or (self._restPosition + UDim2.fromOffset(7, 8)),
            }):Play()
        end
        if self.winScale then
            TweenService:Create(self.winScale, TweenInfo.new(0.52, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
                Scale = 1,
            }):Play()
        end
        if self.shadow then
            TweenService:Create(self.shadow, TweenInfo.new(0.42, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
                BackgroundTransparency = 0.38,
            }):Play()
        end
        if self.activeDockVisible then
            TweenService:Create(self.ActiveDock, TweenInfo.new(0.32, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
                Position = self.dockPosition,
            }):Play()
        end
    else
        self.win.Visible = true
        if self.blur then
            TweenService:Create(self.blur, TweenInfo.new(0.24, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Size = 0 }):Play()
        end
        local closeTween = TweenService:Create(self.win, TweenInfo.new(0.27, Enum.EasingStyle.Quint, Enum.EasingDirection.In), {
            Position = self._restPosition + UDim2.fromOffset(0, 12),
            BackgroundTransparency = 1,
        })
        closeTween:Play()
        if self.shadow then
            TweenService:Create(self.shadow, TweenInfo.new(0.27, Enum.EasingStyle.Quint, Enum.EasingDirection.In), {
                Position = (self._restShadowPosition or self._restPosition) + UDim2.fromOffset(0, 12),
            }):Play()
        end
        if self.shadow then
            TweenService:Create(self.shadow, TweenInfo.new(0.22), { BackgroundTransparency = 1 }):Play()
        end
        if self.activeDockVisible then
            TweenService:Create(self.ActiveDock, TweenInfo.new(0.28, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
                Position = self.dockHiddenPosition,
            }):Play()
        end
        closeTween.Completed:Connect(function()
            if token == self._animToken and not self._open then
                self.gui.Enabled = false
                self.win.Visible = false
                if self.shadow then self.shadow.Visible = false end
                -- 收起面板后把鼠标状态还回去
                if self._mouseSaved then
                    pcall(function() UIS.MouseIconEnabled = self._mouseSaved.icon end)
                    pcall(function() UIS.MouseBehavior = self._mouseSaved.behavior end)
                    self._mouseSaved = nil
                end
                if self._restoreFpCam then
                    pcall(function() LP.CameraMode = Enum.CameraMode.LockFirstPerson end)
                    self._restoreFpCam = nil
                end
            end
        end)
    end
end

function Hub:StartKeyBind(entry)
    if self._bindingEntry then
        self._bindingEntry.waiting = false
        if self._bindingEntry.keyLabel then
            self._bindingEntry.keyLabel.Text = self._bindingEntry.keyCode and prettyKey(self._bindingEntry.keyCode) or "NONE"
            self._bindingEntry.keyLabel.TextColor3 = self._bindingEntry.keyCode and T.Accent or T.Dim
        end
    end
    self._bindingEntry = entry
    entry.waiting = true
    if entry.keyLabel then
        entry.keyLabel.Text = "PRESS KEY"
        entry.keyLabel.TextColor3 = T.Warn
    end
    self:Notify("按任意键绑定「" .. entry.name .. "」；Esc 取消", 2.2, true)
end

function Hub:BindKey(keyCode)
    local entry = self._bindingEntry
    if not entry then return false end
    self._bindingEntry = nil
    entry.waiting = false

    if keyCode == Enum.KeyCode.Escape or keyCode == Enum.KeyCode.Backspace then
        entry.keyCode = nil
        if entry.keyLabel then
            entry.keyLabel.Text = "NONE"
            entry.keyLabel.TextColor3 = T.Dim
        end
        self:Notify("已清除「" .. entry.name .. "」快捷键", 2, false)
        return true
    end

    local conflict = nil
    for _, other in ipairs(Bindings) do
        if other ~= entry and other.keyCode == keyCode then conflict = other; break end
    end
    if conflict then
        conflict.keyCode = nil
        if conflict.keyLabel then
            conflict.keyLabel.Text = "NONE"
            conflict.keyLabel.TextColor3 = T.Dim
        end
        self:Notify("快捷键冲突，已从「" .. conflict.name .. "」移除", 2.4, false)
    end

    if keyCode == Enum.KeyCode.F or keyCode == Enum.KeyCode.F2 or keyCode == Enum.KeyCode.F3 then
        self:Notify("F / F2 / F3 是面板系统键，换一个按键", 2.2, false)
        return true
    end

    entry.keyCode = keyCode
    if entry.keyLabel then
        entry.keyLabel.Text = prettyKey(keyCode)
        entry.keyLabel.TextColor3 = T.Accent
    end
    if entry.kind == "toggle" and entry.ctl and entry.ctl.Get() then
        self:UpdateActive()
    end
    self:Notify("「" .. entry.name .. "」绑定到 " .. prettyKey(keyCode), 2, true)
    return true
end

function Hub:Tab(name, icon)
    local t = setmetatable({ hub = self, name = name, order = #self.tabs + 1, secCount = 0 }, Tab)

    local page = mk("ScrollingFrame", {
        Name = "Page_" .. tostring(t.order),
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 3,
        ScrollBarImageColor3 = T.Accent,
        ScrollBarImageTransparency = 0.25,
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        Visible = false,
    }, self.content)

    local pageHead = mk("Frame", {
        Name = "PageHeader",
        Size = UDim2.new(1, 0, 0, 52),
        BackgroundTransparency = 1,
        LayoutOrder = 0,
    }, page)
    mk("TextLabel", {
        Name = "PageTitle",
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(16, 5),
        Size = UDim2.new(1, -32, 0, 24),
        Font = Enum.Font.GothamBold,
        TextSize = 18,
        TextColor3 = T.Text,
        TextXAlignment = Enum.TextXAlignment.Left,
        Text = name,
    }, pageHead)
    mk("TextLabel", {
        Name = "PageSubtitle",
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(17, 30),
        Size = UDim2.new(1, -34, 0, 14),
        Font = Enum.Font.Gotham,
        TextSize = 9,
        TextColor3 = T.Dim,
        TextXAlignment = Enum.TextXAlignment.Left,
        Text = string.upper(name) .. "  /  HUB CONTROL PANEL",
    }, pageHead)

    local pageLayout = mk("UIListLayout", {
        Padding = UDim.new(0, 10),
        SortOrder = Enum.SortOrder.LayoutOrder,
    }, page)
    pageLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
        page.CanvasSize = UDim2.new(0, 0, 0, pageLayout.AbsoluteContentSize.Y + 18)
    end)
    task.defer(function()
        if page.Parent then
            page.CanvasSize = UDim2.new(0, 0, 0, pageLayout.AbsoluteContentSize.Y + 18)
        end
    end)
    mk("UIPadding", {
        PaddingLeft = UDim.new(0, 14), PaddingRight = UDim.new(0, 14),
        PaddingTop = UDim.new(0, 10), PaddingBottom = UDim.new(0, 14),
    }, page)

    -- Active marker + separate icon badge; button text stays readable at any scale
    local btn = mk("TextButton", {
        Name = "Tab_" .. tostring(t.order),
        Size = UDim2.new(1, 0, 0, 42),
        BackgroundColor3 = T.Panel,
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        AutoButtonColor = false,
        Text = "",
        LayoutOrder = t.order,
        ZIndex = 2,
    }, self.sideList)
    round(btn, 10)
    local iconBadge = mk("Frame", {
        Name = "IconBadge",
        Size = UDim2.fromOffset(28, 28),
        Position = UDim2.fromOffset(7, 7),
        BackgroundColor3 = T.Card,
        BorderSizePixel = 0,
        ZIndex = 3,
    }, btn)
    round(iconBadge, 8)

    local marker = mk("Frame", {
        Name = "ActiveMarker",
        Size = UDim2.fromOffset(3, 22),
        Position = UDim2.fromOffset(0, 10),
        BackgroundColor3 = T.Accent,
        BorderSizePixel = 0,
        Visible = false,
        ZIndex = 4,
    }, btn)
    round(marker, 2)

    local iconText = mk("TextLabel", {
        BackgroundTransparency = 1,
        Size = UDim2.fromScale(1, 1),
        Font = Enum.Font.GothamBold,
        TextSize = 14,
        TextColor3 = T.Dim,
        Text = icon or "·",
        ZIndex = 4,
    }, iconBadge)

    local tabLabel = mk("TextLabel", {
        Name = "TabLabel",
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(44, 0),
        Size = UDim2.new(1, -54, 1, 0),
        Font = Enum.Font.GothamSemibold,
        TextSize = 11,
        TextColor3 = T.Dim,
        TextXAlignment = Enum.TextXAlignment.Left,
        Text = name,
        ZIndex = 3,
    }, btn)

    t.btn, t.page, t.marker, t.iconBadge, t.iconLabel, t.tabLabel = btn, page, marker, iconBadge, iconText, tabLabel
    table.insert(self.tabs, t)

    local function selectTab(selected)
        for _, other in ipairs(self.tabs) do
            local active = other == selected
            other.page.Visible = active
            other.marker.Visible = active
            other.tabLabel.TextColor3 = active and T.Text or T.Dim
            other.iconLabel.TextColor3 = active and T.Accent or T.Dim
            other.btn.BackgroundColor3 = active and T.Card or T.Panel
            other.btn.Size = UDim2.new(1, 0, 0, active and 44 or 42)
            TweenService:Create(other.btn, TweenInfo.new(0.22, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
                BackgroundTransparency = active and 0.08 or 1,
            }):Play()
            TweenService:Create(other.marker, TweenInfo.new(0.2, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
                Size = UDim2.fromOffset(active and 3 or 1, active and 22 or 0),
            }):Play()
            TweenService:Create(other.iconBadge, TweenInfo.new(0.22, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
                BackgroundColor3 = active and Color3.fromRGB(24, 48, 53) or T.Card,
            }):Play()
        end
        selected.page.CanvasPosition = Vector2.zero
        selected.page.ScrollBarImageTransparency = 1
        TweenService:Create(selected.page, TweenInfo.new(0.24, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
            ScrollBarImageTransparency = 0.25,
        }):Play()
    end

    btn.MouseEnter:Connect(function()
        if not page.Visible then
            TweenService:Create(btn, TweenInfo.new(0.12), { BackgroundTransparency = 0.35 }):Play()
        end
    end)
    btn.MouseLeave:Connect(function()
        if not page.Visible then
            TweenService:Create(btn, TweenInfo.new(0.12), { BackgroundTransparency = 1 }):Play()
        end
    end)
    btn.MouseButton1Click:Connect(function() selectTab(t) end)

    if #self.tabs == 1 then
        selectTab(t)
    end

    return t
end

function Tab:Section(title)
    local s = setmetatable({ tab = self, count = 0 }, Section)
    self.secCount = self.secCount + 1

    local holder = mk("Frame", {
        Name = "Section_" .. tostring(self.secCount),
        Size = UDim2.new(1, 0, 0, 30),
        BackgroundColor3 = T.Panel,
        BackgroundTransparency = 0.08,
        BorderSizePixel = 0,
        LayoutOrder = self.secCount,
        AutomaticSize = Enum.AutomaticSize.Y,
    }, self.page)
    round(holder, 12)
    stroke(holder, T.Line, 1, 0.5)

    local head = mk("Frame", {
        Name = "SectionHeader",
        Size = UDim2.new(1, 0, 0, 35),
        BackgroundTransparency = 1,
    }, holder)
    local accentBar = mk("Frame", {
        Size = UDim2.fromOffset(3, 16),
        Position = UDim2.fromOffset(12, 9),
        BackgroundColor3 = T.Accent,
        BorderSizePixel = 0,
    }, head)
    round(accentBar, 2)
    mk("TextLabel", {
        Name = "SectionTitle",
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(22, 0),
        Size = UDim2.new(1, -34, 1, 0),
        Font = Enum.Font.GothamBold,
        TextSize = 11,
        TextColor3 = T.Text,
        TextXAlignment = Enum.TextXAlignment.Left,
        Text = string.upper(title),
    }, head)

    local list = mk("Frame", {
        Name = "Rows",
        Size = UDim2.new(1, -20, 0, 0),
        Position = UDim2.fromOffset(10, 39),
        BackgroundTransparency = 1,
        AutomaticSize = Enum.AutomaticSize.Y,
    }, holder)
    mk("UIListLayout", {
        Padding = UDim.new(0, 6),
        SortOrder = Enum.SortOrder.LayoutOrder,
    }, list)
    mk("UIPadding", {
        PaddingBottom = UDim.new(0, 10),
    }, list)

    s.list = list
    return s
end

function Section:_next()
    self.count = self.count + 1
    return self.count
end

function Section:Label(text)
    local label = mk("TextLabel", {
        Name = "InfoLabel",
        Size = UDim2.new(1, 0, 0, 26),
        BackgroundColor3 = T.Row,
        BorderSizePixel = 0,
        Font = Enum.Font.Gotham,
        TextSize = 10,
        TextColor3 = T.Dim,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Center,
        TextWrapped = true,
        AutomaticSize = Enum.AutomaticSize.Y,
        Text = text,
        LayoutOrder = self:_next(),
    }, self.list)
    round(label, 8)
    mk("UIPadding", {
        PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10),
        PaddingTop = UDim.new(0, 5), PaddingBottom = UDim.new(0, 5),
    }, label)
    return label
end

function Section:Toggle(opt)
    local row = mk("Frame", {
        Name = "ToggleRow",
        Active = true,
        Size = UDim2.new(1, 0, 0, 36),
        BackgroundColor3 = T.Row,
        BorderSizePixel = 0,
        LayoutOrder = self:_next(),
        ZIndex = 4,
    }, self.list)
    round(row, 9)
    stroke(row, T.Line, 1, 0.72)

    mk("TextLabel", {
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(12, 0),
        Size = UDim2.new(1, -160, 1, 0),
        ZIndex = 5,
        Font = Enum.Font.GothamMedium,
        TextSize = 10,
        TextColor3 = T.Text,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Text = opt.Text or "Toggle",
    }, row)

    local dot = mk("TextButton", {
        Name = "Switch",
        Size = UDim2.fromOffset(38, 21),
        Position = UDim2.new(1, -50, 0.5, -10),
        BackgroundColor3 = Color3.fromRGB(45, 57, 71),
        BorderSizePixel = 0,
        AutoButtonColor = false,
        Text = "",
        ZIndex = 6,
    }, row)
    round(dot, 11)

    local knob = mk("Frame", {
        Size = UDim2.fromOffset(15, 15),
        Position = UDim2.fromOffset(3, 3),
        BackgroundColor3 = T.Text,
        BorderSizePixel = 0,
        ZIndex = 7,
    }, dot)
    round(knob, 8)

    local state = opt.Default == true
    local hub = self.tab.hub
    local function render()
        local targetColor = state and T.Accent or Color3.fromRGB(45, 57, 71)
        local knobX = state and 20 or 3
        TweenService:Create(dot, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
            BackgroundColor3 = targetColor,
        }):Play()
        TweenService:Create(knob, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
            Position = UDim2.fromOffset(knobX, 3),
            BackgroundColor3 = state and T.Bg or T.Dim,
        }):Play()
        TweenService:Create(row, TweenInfo.new(0.16), {
            BackgroundColor3 = state and Color3.fromRGB(19, 37, 43) or T.Row,
        }):Play()
    end
    render()

    local bindEntry
    local bindButton = mk("TextButton", {
        Name = "BindButton",
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -96, 0.5, 0),
        Size = UDim2.fromOffset(48, 22),
        BackgroundColor3 = Color3.fromRGB(25, 36, 49),
        BorderSizePixel = 0,
        AutoButtonColor = false,
        Font = Enum.Font.GothamBold,
        TextSize = 8,
        TextColor3 = T.Dim,
        Text = "NONE",
        ZIndex = 6,
    }, row)
    round(bindButton, 7)

    local ctl = {}
    local function set(v, silent)
        v = not not v
        if state == v then
            render()
            return
        end
        state = v
        render()
        if opt.Callback and not silent then
            local ok, err = pcall(opt.Callback, state)
            if not ok then warn("[Hub] toggle " .. tostring(opt.Text) .. ": " .. tostring(err)) end
        end
        if not silent then
            hub:Notify((state and "已开启 · " or "已关闭 · ") .. (opt.Text or "功能"), 2.4, state)
        end
        hub:UpdateActive()
    end

    ctl.Set = function(v) set(v) end
    ctl.Get = function() return state end
    ctl.Name = opt.Text

    dot.Position = UDim2.new(1, -50, 0.5, -10)
    dot.MouseButton1Click:Connect(function() set(not state) end)
    row.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
        and not pointOver(bindButton, UIS:GetMouseLocation()) then
            set(not state)
        end
    end)
    bindEntry = regSwitch(ctl, opt.Text or "toggle")
    bindEntry.keyButton = bindButton
    bindEntry.keyLabel = bindButton
    bindButton.MouseButton1Click:Connect(function() hub:StartKeyBind(bindEntry) end)
    row.MouseEnter:Connect(function()
        if not state then
            TweenService:Create(row, TweenInfo.new(0.12), { BackgroundColor3 = T.Card }):Play()
        end
    end)
    row.MouseLeave:Connect(function()
        if not state then
            TweenService:Create(row, TweenInfo.new(0.12), { BackgroundColor3 = T.Row }):Play()
        end
    end)

    return ctl
end

function Section:Slider(opt)
    local min = opt.Min or 0
    local max = opt.Max or 100
    local val = math.clamp(opt.Default or min, min, max)

    local row = mk("Frame", {
        Name = "SliderRow",
        Active = true,
        Size = UDim2.new(1, 0, 0, 54),
        BackgroundColor3 = T.Row,
        BorderSizePixel = 0,
        LayoutOrder = self:_next(),
    }, self.list)
    round(row, 9)
    stroke(row, T.Line, 1, 0.72)

    mk("TextLabel", {
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(12, 5),
        Size = UDim2.new(1, -92, 0, 17),
        Font = Enum.Font.GothamMedium,
        TextSize = 10,
        TextColor3 = T.Text,
        TextXAlignment = Enum.TextXAlignment.Left,
        Text = opt.Text or "Slider",
    }, row)

    local valuePill = mk("Frame", {
        Name = "ValuePill",
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -9, 0, 5),
        Size = UDim2.fromOffset(72, 19),
        BackgroundColor3 = Color3.fromRGB(24, 45, 51),
        BorderSizePixel = 0,
    }, row)
    round(valuePill, 7)
    local valueLabel = mk("TextLabel", {
        BackgroundTransparency = 1,
        Size = UDim2.fromScale(1, 1),
        Font = Enum.Font.GothamBold,
        TextSize = 10,
        TextColor3 = T.Accent,
        TextXAlignment = Enum.TextXAlignment.Right,
        Text = tostring(val),
    }, row)

    local track = mk("TextButton", {
        Name = "Track",
        Position = UDim2.fromOffset(12, 34),
        Size = UDim2.new(1, -24, 0, 7),
        BackgroundColor3 = Color3.fromRGB(39, 51, 66),
        BorderSizePixel = 0,
        AutoButtonColor = false,
        Text = "",
    }, row)
    round(track, 4)

    local fill = mk("Frame", {
        Name = "Fill",
        Size = UDim2.new((val - min) / (max - min), 0, 1, 0),
        BackgroundColor3 = T.Accent,
        BorderSizePixel = 0,
        ZIndex = 2,
    }, track)
    round(fill, 4)
    mk("UIGradient", {
        Color = ColorSequence.new(T.Accent, T.Accent2),
        Rotation = 0,
    }, fill)

    local thumb = mk("Frame", {
        Name = "Thumb",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new((val - min) / (max - min), 0, 0.5, 0),
        Size = UDim2.fromOffset(13, 13),
        BackgroundColor3 = T.Text,
        BorderSizePixel = 0,
        ZIndex = 3,
    }, track)
    round(thumb, 7)
    stroke(thumb, T.Accent, 1, 0.15)

    local function quantize(x)
        if opt.Round then
            return math.floor(x / opt.Round + 0.5) * opt.Round
        elseif max <= 5 then
            return math.floor(x * 100 + 0.5) / 100
        else
            return math.floor(x + 0.5)
        end
    end

    local function apply(alpha, silent)
        alpha = math.clamp(alpha, 0, 1)
        val = quantize(min + (max - min) * alpha)
        local ratio = (val - min) / (max - min)
        fill.Size = UDim2.new(ratio, 0, 1, 0)
        thumb.Position = UDim2.new(ratio, 0, 0.5, 0)
        valueLabel.Text = opt.Format and opt.Format(val) or tostring(val)
        if opt.Callback and not silent then
            local ok, err = pcall(opt.Callback, val)
            if not ok then warn("[Hub] slider " .. tostring(opt.Text) .. ": " .. tostring(err)) end
        end
    end

    local dragging = false
    local function setFromScreenX(x)
        local left = track.AbsolutePosition.X
        local width = math.max(1, track.AbsoluteSize.X)
        apply((x - left) / width)
    end
    track.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            setFromScreenX(input.Position.X)
        end
    end)
    UIS.InputChanged:Connect(function(input)
        if not dragging then return end
        if input.UserInputType ~= Enum.UserInputType.MouseMovement
        and input.UserInputType ~= Enum.UserInputType.Touch then return end
        setFromScreenX(input.Position.X)
    end)
    UIS.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end)

    apply((val - min) / (max - min), true)
    -- NoInit：创建时不回调。用于「不要主动改游戏状态」的滑块（如 WalkSpeed）
    if opt.Callback and not opt.NoInit then pcall(opt.Callback, val) end

    return {
        Set = function(v) apply((math.clamp(v, min, max) - min) / (max - min)) end,
        Get = function() return val end,
    }
end

function Section:Button(opt)
    local btn = mk("TextButton", {
        Name = "ActionButton",
        Size = UDim2.new(1, 0, 0, 36),
        BackgroundColor3 = Color3.fromRGB(24, 45, 51),
        BorderSizePixel = 0,
        AutoButtonColor = false,
        Font = Enum.Font.GothamBold,
        TextSize = 10,
        TextColor3 = T.Accent,
        Text = "›   " .. (opt.Text or "Button"),
        TextXAlignment = Enum.TextXAlignment.Left,
        LayoutOrder = self:_next(),
    }, self.list)
    round(btn, 9)
    stroke(btn, Color3.fromRGB(52, 100, 96), 1, 0.38)
    mk("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 10) }, btn)

    btn.MouseEnter:Connect(function()
        TweenService:Create(btn, TweenInfo.new(0.12), {
            BackgroundColor3 = Color3.fromRGB(29, 61, 65),
        }):Play()
    end)
    btn.MouseLeave:Connect(function()
        TweenService:Create(btn, TweenInfo.new(0.12), {
            BackgroundColor3 = Color3.fromRGB(24, 45, 51),
        }):Play()
    end)
    local hub = self.tab.hub
    local actionEntry = regAction(opt.Text or "操作", function()
        if opt.Callback then
            local ok, err = pcall(opt.Callback)
            if not ok then warn("[Hub] button " .. tostring(opt.Text) .. ": " .. tostring(err)) end
        end
    end)
    btn.ZIndex = btn.ZIndex + 1
    local bindButton = mk("TextButton", {
        Name = "BindButton",
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -8, 0.5, 0),
        Size = UDim2.fromOffset(48, 22),
        BackgroundColor3 = Color3.fromRGB(20, 42, 47),
        BorderSizePixel = 0,
        AutoButtonColor = false,
        Font = Enum.Font.GothamBold,
        TextSize = 8,
        TextColor3 = T.Accent,
        Text = "NONE",
        ZIndex = 3,
    }, btn)
    round(bindButton, 7)
    btn.Text = "›   " .. (opt.Text or "Button")
    btn.Size = UDim2.new(1, 0, 0, 36)
    bindButton.MouseButton1Click:Connect(function() hub:StartKeyBind(actionEntry) end)
    actionEntry.keyLabel = bindButton
    actionEntry.keyButton = bindButton
    return btn
end

function Section:Dropdown(opt)
    local values = opt.Values or {}
    local current = opt.Default or values[1] or "—"
    local idx = 1
    for i, v in ipairs(values) do if v == current then idx = i end end

    local row = mk("Frame", {
        Name = "DropdownRow",
        Size = UDim2.new(1, 0, 0, 36),
        BackgroundColor3 = T.Row,
        BorderSizePixel = 0,
        LayoutOrder = self:_next(),
    }, self.list)
    round(row, 9)
    stroke(row, T.Line, 1, 0.72)

    mk("TextLabel", {
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(12, 0),
        Size = UDim2.new(0.5, -12, 1, 0),
        Font = Enum.Font.GothamMedium,
        TextSize = 10,
        TextColor3 = T.Text,
        TextXAlignment = Enum.TextXAlignment.Left,
        Text = opt.Text or "Select",
    }, row)

    local valueChip = mk("Frame", {
        Name = "ValueChip",
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -8, 0.5, 0),
        Size = UDim2.new(0.5, -8, 0, 24),
        BackgroundColor3 = Color3.fromRGB(25, 43, 54),
        BorderSizePixel = 0,
    }, row)
    round(valueChip, 7)
    local valueLabel = mk("TextLabel", {
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(8, 0),
        Size = UDim2.new(1, -22, 1, 0),
        Font = Enum.Font.GothamSemibold,
        TextSize = 9,
        TextColor3 = T.Accent,
        TextXAlignment = Enum.TextXAlignment.Right,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Text = tostring(current),
    }, valueChip)
    mk("TextLabel", {
        BackgroundTransparency = 1,
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -5, 0.5, 0),
        Size = UDim2.fromOffset(12, 16),
        Font = Enum.Font.GothamBold,
        TextSize = 10,
        TextColor3 = T.Dim,
        Text = "⌄",
        ZIndex = 2,
    }, valueChip)

    local ctl = {}
    ctl.Get = function() return current end
    ctl.Set = function(v)
        for i, x in ipairs(values) do
            if x == v then
                idx = i
                current = v
                valueLabel.Text = tostring(v)
                if opt.Callback then pcall(opt.Callback, v) end
                return
            end
        end
    end
    ctl.Refresh = function(newValues, keep)
        values = newValues or {}
        idx = 1
        current = keep and current or (values[1] or "—")
        for i, x in ipairs(values) do if x == current then idx = i end end
        valueLabel.Text = tostring(current)
        return current
    end

    row.InputBegan:Connect(function(input)
        if input.UserInputType ~= Enum.UserInputType.MouseButton1 then return end
        if #values == 0 then return end
        idx = idx % #values + 1
        current = values[idx]
        valueLabel.Text = tostring(current)
        if opt.Callback then
            local ok, err = pcall(opt.Callback, current)
            if not ok then warn("[Hub] dropdown " .. tostring(opt.Text) .. ": " .. tostring(err)) end
        end
    end)

    return ctl
end

-- ══════════════════════════════════════════════════════════════════════
-- 3. 功能层：速度 / 穿墙 / 跳 / 飞 / ESP / 传送 / 无敌 / 环境
-- ══════════════════════════════════════════════════════════════════════
local F = {}

-- 速度：直接改 WalkSpeed
function F.SetWalkSpeed(v)
    RT.walkspeed = v
    local _, _, hum = parts()
    if hum then hum.WalkSpeed = v end
end

-- 速度：TranslateBy 位移式疾跑（不进 WalkSpeed）
function F.Sprint(speed)
    local on = true
    local conn = addConn(RunService.Heartbeat:Connect(function()
        if not on then return end
        local char, _, hum = parts()
        if char and hum and hum.MoveDirection.Magnitude > 0.05 then
            char:TranslateBy(hum.MoveDirection * (speed / 0.5))
        end
    end))
    local handle = { Stop = function()
        on = false
        if conn then conn:Disconnect() end
    end }
    addStop(handle.Stop)
    return handle
end

-- 速度：只放大水平速度，保留重力
function F.SpeedMultiplier(mult)
    local on = true
    local conn = addConn(RunService.Heartbeat:Connect(function()
        if not on then return end
        local _, hrp = parts()
        if not hrp then return end
        local v = hrp.AssemblyLinearVelocity
        if Vector3.new(v.X, 0, v.Z).Magnitude > 0.1 then
            hrp.AssemblyLinearVelocity = Vector3.new(v.X * mult, v.Y, v.Z * mult)
        end
    end))
    local handle = { Stop = function()
        on = false
        if conn then conn:Disconnect() end
    end }
    addStop(handle.Stop)
    return handle
end

-- 穿墙：循环兜底（角色每帧重建碰撞）
function F.Noclip()
    local on = true
    local function apply(state)
        local c = LP.Character
        if not c then return end
        for _, p in ipairs(c:GetDescendants()) do
            if p:IsA("BasePart") then
                if state then
                    p.CanCollide = false
                elseif p.Name ~= "HumanoidRootPart" then
                    p.CanCollide = true
                end
            end
        end
    end
    task.spawn(function()
        while on do
            apply(true)
            task.wait(0.1)
        end
    end)
    local handle = { Stop = function()
        on = false
        apply(false)
    end }
    addStop(handle.Stop)
    return handle
end

-- 无限跳
function F.InfiniteJump()
    local on = true
    local conn = addConn(UIS.JumpRequest:Connect(function()
        if not on then return end
        local _, _, hum = parts()
        if hum then hum:ChangeState(Enum.HumanoidStateType.Jumping) end
    end))
    local handle = { Stop = function()
        on = false
        if conn then conn:Disconnect() end
    end }
    addStop(handle.Stop)
    return handle
end

-- 飞行：BodyVelocity + BodyGyro
function F.Fly(speed)
    local _, hrp, hum = parts()
    if not hrp then
        notify("没有角色，飞行未启动")
        return nil
    end
    speed = speed or RT.flySpeed
    local on = true
    if hum then hum.PlatformStand = true end

    local bv = mk("BodyVelocity", {
        Name = "HubFlyBV",
        MaxForce = Vector3.new(1e6, 1e6, 1e6),
        P = 1250,
        Velocity = Vector3.zero,
    }, hrp)

    local bg = mk("BodyGyro", {
        Name = "HubFlyBG",
        MaxTorque = Vector3.new(1e6, 1e6, 1e6),
        P = 3000, D = 400,
        CFrame = hrp.CFrame,
    }, hrp)

    local conn = addConn(RunService.RenderStepped:Connect(function()
        if not on or not bv.Parent then return end
        local c = cam()
        if not c then return end
        local look = c.CFrame.LookVector
        local right = c.CFrame.RightVector
        local flat = Vector3.new(look.X, 0, look.Z)
        flat = flat.Magnitude > 1e-3 and flat.Unit or Vector3.zero
        local rflat = Vector3.new(right.X, 0, right.Z)
        rflat = rflat.Magnitude > 1e-3 and rflat.Unit or Vector3.zero

        local dir = Vector3.zero
        if UIS:IsKeyDown(Enum.KeyCode.W) then dir += flat end
        if UIS:IsKeyDown(Enum.KeyCode.S) then dir -= flat end
        if UIS:IsKeyDown(Enum.KeyCode.D) then dir += rflat end
        if UIS:IsKeyDown(Enum.KeyCode.A) then dir -= rflat end
        if UIS:IsKeyDown(Enum.KeyCode.Space) then dir += Vector3.yAxis end
        if UIS:IsKeyDown(Enum.KeyCode.LeftControl) then dir -= Vector3.yAxis end

        bv.Velocity = dir.Magnitude > 1e-3 and dir.Unit * speed or Vector3.zero
        bg.CFrame = flat.Magnitude > 1e-3
            and CFrame.lookAt(hrp.Position, hrp.Position + flat)
            or hrp.CFrame
    end))

    local handle = {}
    handle.SetSpeed = function(v) speed = v end
    handle.Stop = function()
        on = false
        if conn then conn:Disconnect() end
        if bv and bv.Parent then bv:Destroy() end
        if bg and bg.Parent then bg:Destroy() end
        local _, _, h = parts()
        if h then
            h.PlatformStand = false
            pcall(function() h:ChangeState(Enum.HumanoidStateType.Freefall) end)
        end
    end
    addStop(handle.Stop)
    return handle
end

-- 飞行：AlignPosition（更顺，可悬停）
function F.FlyAlign(speed)
    local _, hrp, hum = parts()
    if not hrp then
        notify("没有角色，飞行未启动")
        return nil
    end
    speed = speed or RT.flySpeed
    local on = true
    if hum then hum.PlatformStand = true end

    local att = mk("Attachment", { Name = "HubFlyAtt" }, hrp)
    local align = mk("AlignPosition", {
        Name = "HubFlyAlign",
        Mode = Enum.PositionAlignmentMode.OneAttachment,
        Attachment0 = att,
        MaxForce = 1e6,
        MaxVelocity = speed,
        Responsiveness = 200,
        Position = hrp.Position,
    }, hrp)

    local conn = addConn(RunService.RenderStepped:Connect(function()
        if not on then return end
        local c = cam()
        if not c then return end
        local look = c.CFrame.LookVector
        local flat = Vector3.new(look.X, 0, look.Z)
        flat = flat.Magnitude > 1e-3 and flat.Unit or Vector3.zero
        local dir = Vector3.zero
        if UIS:IsKeyDown(Enum.KeyCode.W) then dir += flat end
        if UIS:IsKeyDown(Enum.KeyCode.S) then dir -= flat end
        if UIS:IsKeyDown(Enum.KeyCode.Space) then dir += Vector3.yAxis end
        if UIS:IsKeyDown(Enum.KeyCode.LeftControl) then dir -= Vector3.yAxis end
        if dir.Magnitude > 1e-3 then
            align.Position = align.Position + dir.Unit * speed * (1 / 60)
        end
    end))

    local handle = {}
    handle.SetSpeed = function(v) speed = v; align.MaxVelocity = v end
    handle.Stop = function()
        on = false
        if conn then conn:Disconnect() end
        if align and align.Parent then align:Destroy() end
        if att and att.Parent then att:Destroy() end
        local _, _, h = parts()
        if h then h.PlatformStand = false end
    end
    addStop(handle.Stop)
    return handle
end

-- ESP：Highlight 轮廓 + BillboardGui 名字 + 屏幕方框 + 追踪线
local ESP = {
    hl = {}, bb = {}, box = {}, tracer = {},
    outline = false, nameTag = false, boxOn = false, tracerOn = false,
    _at = 0,
}

local espOverlay = mk("ScreenGui", {
    Name = "HubAllESP",
    ResetOnSpawn = false,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    DisplayOrder = 90,
    IgnoreGuiInset = true,
    Enabled = true,
}, PG)

local function espClear()
    for c, inst in pairs(ESP.hl) do
        if inst then pcall(function() inst:Destroy() end) end
        ESP.hl[c] = nil
    end
    for c, inst in pairs(ESP.bb) do
        if inst then pcall(function() inst:Destroy() end) end
        ESP.bb[c] = nil
    end
    for c, inst in pairs(ESP.box) do
        if inst then pcall(function() inst:Destroy() end) end
        ESP.box[c] = nil
    end
    for c, inst in pairs(ESP.tracer) do
        if inst then pcall(function() inst:Destroy() end) end
        ESP.tracer[c] = nil
    end
end

-- 屏幕方框 + 追踪线：每帧按 WorldToViewportPoint 重算
local function espScreenTick()
    if not (ESP.boxOn or ESP.tracerOn) then
        for c, inst in pairs(ESP.box) do
            if inst then inst.Visible = false end
        end
        for c, inst in pairs(ESP.tracer) do
            if inst then inst.Visible = false end
        end
        return
    end
    local c = cam()
    if not c then return end
    local vp = c.ViewportSize
    local bottom = Vector2.new(vp.X / 2, vp.Y)

    for _, pl in ipairs(Players:GetPlayers()) do
        if pl ~= LP and pl.Character then
            local char = pl.Character
            local hum = char:FindFirstChildOfClass("Humanoid")
            local head = char:FindFirstChild("Head")
            local root = char:FindFirstChild("HumanoidRootPart")
            if hum and hum.Health > 0 and head and root then
                local topPos = head.Position + Vector3.new(0, 0.7, 0)
                local botPos = root.Position - Vector3.new(0, 2.8, 0)
                local spTop, onTop = c:WorldToViewportPoint(topPos)
                local spBot, onBot = c:WorldToViewportPoint(botPos)

                if onTop and onBot and spBot.Y > spTop.Y then
                    local h = spBot.Y - spTop.Y
                    local w = h * 0.55

                    if ESP.boxOn then
                        local box = ESP.box[char]
                        if not box then
                            box = mk("Frame", {
                                Name = "ESBox",
                                BackgroundTransparency = 1,
                                BorderSizePixel = 0,
                                ZIndex = 2,
                            }, espOverlay)
                            mk("UIStroke", {
                                Color = Color3.fromRGB(255, 90, 90),
                                Thickness = 1.5,
                                Transparency = 0.1,
                            }, box)
                            ESP.box[char] = box
                        end
                        box.Visible = true
                        box.Position = UDim2.fromOffset(spTop.X - w / 2, spTop.Y)
                        box.Size = UDim2.fromOffset(w, h)
                    elseif ESP.box[char] then
                        ESP.box[char].Visible = false
                    end

                    if ESP.tracerOn then
                        local tr = ESP.tracer[char]
                        if not tr then
                            tr = mk("Frame", {
                                Name = "ESTracer",
                                BackgroundColor3 = Color3.fromRGB(255, 90, 90),
                                BackgroundTransparency = 0.25,
                                BorderSizePixel = 0,
                                AnchorPoint = Vector2.new(0, 0.5),
                                ZIndex = 1,
                            }, espOverlay)
                            ESP.tracer[char] = tr
                        end
                        local target = Vector2.new(spTop.X, spTop.Y + h / 2)
                        local delta = target - bottom
                        tr.Visible = true
                        tr.Position = UDim2.fromOffset(bottom.X, bottom.Y)
                        tr.Size = UDim2.fromOffset(delta.Magnitude, 1.5)
                        tr.Rotation = math.deg(math.atan2(delta.Y, delta.X))
                    elseif ESP.tracer[char] then
                        ESP.tracer[char].Visible = false
                    end
                else
                    if ESP.box[char] then ESP.box[char].Visible = false end
                    if ESP.tracer[char] then ESP.tracer[char].Visible = false end
                end
            end
        end
    end
end

local function espTick()
    if not (ESP.outline or ESP.nameTag) then
        if next(ESP.hl) or next(ESP.bb) then espClear() end
        return
    end
    local now = os.clock()
    if now - ESP._at < 0.2 then return end
    ESP._at = now

    local _, myRoot = parts()
    local seen = {}

    for _, pl in ipairs(Players:GetPlayers()) do
        if pl ~= LP and pl.Character then
            local char = pl.Character
            local hum = char:FindFirstChildOfClass("Humanoid")
            if hum and hum.Health > 0 then
                seen[char] = true

                if ESP.outline and not ESP.hl[char] then
                    local hl = mk("Highlight", {
                        Name = "HubESP",
                        FillColor = Color3.fromRGB(255, 82, 82),
                        FillTransparency = 0.65,
                        OutlineColor = Color3.fromRGB(255, 235, 235),
                        DepthMode = Enum.HighlightDepthMode.AlwaysOnTop,
                    }, char)
                    ESP.hl[char] = hl
                elseif not ESP.outline and ESP.hl[char] then
                    ESP.hl[char]:Destroy()
                    ESP.hl[char] = nil
                end

                if ESP.nameTag then
                    local head = char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart")
                    if head then
                        local bb = ESP.bb[char]
                        if not bb then
                            bb = mk("BillboardGui", {
                                Name = "HubESPName",
                                Adornee = head,
                                AlwaysOnTop = true,
                                Size = UDim2.fromOffset(190, 34),
                                StudsOffset = Vector3.new(0, 2.4, 0),
                            }, head)
                            mk("TextLabel", {
                                Name = "Txt",
                                Size = UDim2.fromScale(1, 1),
                                BackgroundTransparency = 1,
                                Font = Enum.Font.GothamBold,
                                TextSize = 13,
                                TextColor3 = Color3.fromRGB(255, 235, 235),
                                TextStrokeTransparency = 0.35,
                                Text = pl.Name,
                            }, bb)
                            ESP.bb[char] = bb
                        end
                        local txt = bb:FindFirstChild("Txt")
                        if txt then
                            local dist = 0
                            local root = char:FindFirstChild("HumanoidRootPart")
                            if myRoot and root then
                                dist = (root.Position - myRoot.Position).Magnitude
                            end
                            txt.Text = string.format("%s  %dm  %d/%d", pl.Name,
                                math.floor(dist), math.ceil(hum.Health), math.ceil(hum.MaxHealth))
                        end
                    end
                elseif ESP.bb[char] then
                    ESP.bb[char]:Destroy()
                    ESP.bb[char] = nil
                end
            end
        end
    end

    for c, inst in pairs(ESP.hl) do
        if not seen[c] then
            if inst then inst:Destroy() end
            ESP.hl[c] = nil
        end
    end
    for c, inst in pairs(ESP.bb) do
        if not seen[c] then
            if inst then inst:Destroy() end
            ESP.bb[c] = nil
        end
    end
end

addConn(RunService.Heartbeat:Connect(function()
    local ok, err = pcall(espTick)
    if not ok then warn("[Hub] esp: " .. tostring(err)) end
end))

addConn(RunService.RenderStepped:Connect(function()
    local ok, err = pcall(espScreenTick)
    if not ok then warn("[Hub] esp screen: " .. tostring(err)) end
end))

-- 传送：直接写 CFrame
function F.Teleport(pos)
    local _, hrp = parts()
    if hrp then hrp.CFrame = CFrame.new(pos) end
end

-- 传送：分步（每步 ≤26 studs，穿位移校验）
function F.TeleportSmooth(pos)
    local char, hrp, hum = parts()
    if not (hrp and char) then return end
    local goal = Vector3.new(pos.X, pos.Y, pos.Z)
    if hum then pcall(function() hum:ChangeState(Enum.HumanoidStateType.Physics) end) end
    for _ = 1, 160 do
        local cur = hrp.Position
        local d = goal - cur
        if d.Magnitude < 4 then break end
        char:PivotTo(CFrame.new(cur + d.Unit * math.min(26, d.Magnitude)))
        task.wait(0.09)
    end
    if hum then pcall(function() hum:ChangeState(Enum.HumanoidStateType.GettingUp) end) end
end

-- 无敌：循环补血
function F.GodMode()
    local on = true
    task.spawn(function()
        while on do
            local _, _, hum = parts()
            if hum then hum.Health = hum.MaxHealth end
            task.wait(0.1)
        end
    end)
    local handle = { Stop = function() on = false end }
    addStop(handle.Stop)
    return handle
end

-- 环境：夜视
function F.NightVision()
    local old = {
        Brightness = Lighting.Brightness,
        ClockTime = Lighting.ClockTime,
        OutdoorAmbient = Lighting.OutdoorAmbient,
    }
    Lighting.Brightness = 2
    Lighting.ClockTime = 14
    Lighting.OutdoorAmbient = Color3.fromRGB(255, 255, 255)
    local handle = { Stop = function()
        Lighting.Brightness = old.Brightness
        Lighting.ClockTime = old.ClockTime
        Lighting.OutdoorAmbient = old.OutdoorAmbient
    end }
    addStop(handle.Stop)
    return handle
end

-- 环境：去雾
function F.NoFog()
    local old = Lighting.FogEnd
    Lighting.FogEnd = 1e6
    local handle = { Stop = function() Lighting.FogEnd = old end }
    addStop(handle.Stop)
    return handle
end

-- 防 AFK（Roblox 20 分钟无输入会断线）
function F.AntiAfk()
    local on = true
    local idleConn = addConn(LP.Idled:Connect(function()
        pcall(function()
            local VU = game:GetService("VirtualUser")
            VU:CaptureController()
            VU:Button2Down(Vector2.new(0, 0), cam().CFrame)
            task.wait(0.1)
            VU:Button2Up(Vector2.new(0, 0), cam().CFrame)
        end)
    end))
    task.spawn(function()
        while on do
            task.wait(240)
            pcall(function()
                local VIM = game:GetService("VirtualInputManager")
                VIM:SendKeyEvent(true, Enum.KeyCode.RightShift, false, game)
                task.wait(0.08)
                VIM:SendKeyEvent(false, Enum.KeyCode.RightShift, false, game)
            end)
        end
    end)
    local handle = { Stop = function()
        on = false
        if idleConn then idleConn:Disconnect() end
    end }
    addStop(handle.Stop)
    return handle
end

-- ───────────────────────── 角色 ─────────────────────────
function F.SetJumpPower(v)
    RT.jumpPower = v
    local _, _, hum = parts()
    if hum then
        pcall(function() hum.JumpPower = v end)
        pcall(function() hum.UseJumpPower = true end)
    end
end

function F.Freeze()
    local _, hrp = parts()
    if not hrp then return nil end
    local wasAnchored = hrp.Anchored
    hrp.Anchored = true
    local handle = { Stop = function()
        local _, r = parts()
        if r then r.Anchored = wasAnchored end
    end }
    addStop(handle.Stop)
    return handle
end

-- 落地缓冲：检测到即将落地时把下坠速度压掉
function F.AntiFall()
    local on = true
    local conn = addConn(RunService.Heartbeat:Connect(function()
        if not on then return end
        local _, hrp, hum = parts()
        if not (hrp and hum) then return end
        local v = hrp.AssemblyLinearVelocity
        if v.Y < -55 then
            hrp.AssemblyLinearVelocity = Vector3.new(v.X, -55, v.Z)
        end
    end))
    local handle = { Stop = function()
        on = false
        if conn then conn:Disconnect() end
    end }
    addStop(handle.Stop)
    return handle
end

function F.ScaleBody(scale)
    local char = LP.Character
    if not char then return nil end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hum then return nil end
    local old = {
        BodyDepthScale = hum.BodyDepthScale,
        BodyWidthScale = hum.BodyWidthScale,
        BodyHeightScale = hum.BodyHeightScale,
        HeadScale = hum.HeadScale,
    }
    pcall(function()
        hum.BodyDepthScale = old.BodyDepthScale * scale
        hum.BodyWidthScale = old.BodyWidthScale * scale
        hum.BodyHeightScale = old.BodyHeightScale * scale
        hum.HeadScale = old.HeadScale * scale
    end)
    local handle = { Stop = function()
        local c = LP.Character
        local h = c and c:FindFirstChildOfClass("Humanoid")
        if h then
            pcall(function()
                h.BodyDepthScale = old.BodyDepthScale
                h.BodyWidthScale = old.BodyWidthScale
                h.BodyHeightScale = old.BodyHeightScale
                h.HeadScale = old.HeadScale
            end)
        end
    end }
    addStop(handle.Stop)
    return handle
end

function F.Respawn()
    local _, _, hum = parts()
    if hum then pcall(function() hum.Health = 0 end) end
end

-- ───────────────────────── 移动 ─────────────────────────
function F.TeleportSpawn()
    local c = Workspace:FindFirstChildOfClass("SpawnLocation")
    if c then
        F.TeleportSmooth(c.Position + Vector3.new(0, 4, 0))
        return true
    end
    return false
end

function F.TeleportRandomPlayer()
    local list = {}
    for _, pl in ipairs(Players:GetPlayers()) do
        if pl ~= LP and pl.Character then
            local root = pl.Character:FindFirstChild("HumanoidRootPart")
            local hum = pl.Character:FindFirstChildOfClass("Humanoid")
            if root and hum and hum.Health > 0 then table.insert(list, root.Position) end
        end
    end
    if #list == 0 then return nil end
    local pos = list[math.random(1, #list)] + Vector3.new(0, 4, 0)
    F.TeleportSmooth(pos)
    return pos
end

function F.Vertical(dy)
    local _, hrp = parts()
    if hrp then
        F.TeleportSmooth(hrp.Position + Vector3.new(0, dy, 0))
    end
end

-- 自转：挂 BodyAngularVelocity
function F.Spin(speed)
    local _, hrp = parts()
    if not hrp then return nil end
    local bav = mk("BodyAngularVelocity", {
        Name = "HubSpin",
        AngularVelocity = Vector3.new(0, speed or 10, 0),
        MaxTorque = Vector3.new(0, 1e6, 0),
        P = 1250,
    }, hrp)
    local handle = { Stop = function()
        if bav and bav.Parent then bav:Destroy() end
    end }
    addStop(handle.Stop)
    return handle
end

-- 绕转：绕着目标玩家转圈
function F.Orbit(target, radius, speed)
    if not target or not target.Character then return nil end
    local on = true
    local angle = 0
    radius = radius or 12
    speed = speed or 1.5
    local conn = addConn(RunService.Heartbeat:Connect(function(dt)
        if not on then return end
        local char, hrp = parts()
        local tChar = target.Character
        local tRoot = tChar and tChar:FindFirstChild("HumanoidRootPart")
        if not (char and hrp and tRoot) then return end
        angle += dt * speed
        local offset = Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
        char:PivotTo(CFrame.new(tRoot.Position + offset + Vector3.new(0, 3, 0)))
    end))
    local handle = { Stop = function()
        on = false
        if conn then conn:Disconnect() end
    end }
    addStop(handle.Stop)
    return handle
end

-- 走到坐标：用 Humanoid:MoveTo，最安全
function F.WalkTo(pos)
    local _, _, hum = parts()
    if hum and pos then
        hum:MoveTo(Vector3.new(pos.X, pos.Y, pos.Z))
        return true
    end
    return false
end

-- 穿墙传送：临时关碰撞，沿视角方向推一段，再恢复
function F.WallTp(distance)
    local char, hrp = parts()
    if not (char and hrp) then return false end
    local c = cam()
    if not c then return false end
    local dir = c.CFrame.LookVector
    dir = Vector3.new(dir.X, 0, dir.Z)
    if dir.Magnitude < 0.1 then return false end
    dir = dir.Unit
    local dist = distance or 30

    local saved = {}
    for _, p in ipairs(char:GetDescendants()) do
        if p:IsA("BasePart") then
            saved[p] = p.CanCollide
            p.CanCollide = false
        end
    end

    local goal = hrp.Position + dir * dist + Vector3.new(0, 2, 0)
    local steps = math.ceil(dist / 8)
    for i = 1, steps do
        local cur = hrp.Position
        local d = goal - cur
        if d.Magnitude < 2 then break end
        char:PivotTo(CFrame.new(cur + d.Unit * math.min(8, d.Magnitude)))
        task.wait(0.03)
    end

    for p, v in pairs(saved) do
        if p and p.Parent then pcall(function() p.CanCollide = v end) end
    end
    return true
end

-- 相机 FOV
function F.SetFov(f)
    local c = cam()
    if c then pcall(function() c.FieldOfView = f end) end
end

-- ───────────────────────── 视觉 ─────────────────────────
function F.Fullbright()
    local old = {
        Brightness = Lighting.Brightness,
        Ambient = Lighting.Ambient,
        OutdoorAmbient = Lighting.OutdoorAmbient,
        GlobalShadows = Lighting.GlobalShadows,
    }
    Lighting.Brightness = 3
    Lighting.Ambient = Color3.fromRGB(178, 178, 178)
    Lighting.OutdoorAmbient = Color3.fromRGB(178, 178, 178)
    Lighting.GlobalShadows = false
    local handle = { Stop = function()
        Lighting.Brightness = old.Brightness
        Lighting.Ambient = old.Ambient
        Lighting.OutdoorAmbient = old.OutdoorAmbient
        Lighting.GlobalShadows = old.GlobalShadows
    end }
    addStop(handle.Stop)
    return handle
end

function F.NoShadow()
    local old = Lighting.GlobalShadows
    Lighting.GlobalShadows = false
    local handle = { Stop = function() Lighting.GlobalShadows = old end }
    addStop(handle.Stop)
    return handle
end

function F.ClearSky()
    local old = Lighting:FindFirstChildOfClass("Sky")
    if old then old.Parent = nil end
    local handle = { Stop = function()
        if old and old.Parent == nil then old.Parent = Lighting end
    end }
    addStop(handle.Stop)
    return handle
end

function F.ClearParticles()
    local removed = {}
    for _, d in ipairs(Workspace:GetDescendants()) do
        if d:IsA("ParticleEmitter") or d:IsA("Smoke") or d:IsA("Fire") or d:IsA("Sparkles") then
            removed[d] = d.Enabled
            d.Enabled = false
        end
    end
    local handle = { Stop = function()
        for inst, was in pairs(removed) do
            if inst and inst.Parent then pcall(function() inst.Enabled = was end) end
        end
    end }
    addStop(handle.Stop)
    return handle
end

function F.FirstPerson()
    local c = cam()
    if not c then return nil end
    local oldMax = LP.CameraMaxZoomDistance
    local oldMin = LP.CameraMinZoomDistance
    pcall(function()
        LP.CameraMode = Enum.CameraMode.LockFirstPerson
        LP.CameraMaxZoomDistance = 0.5
        LP.CameraMinZoomDistance = 0.5
    end)
    local handle = { Stop = function()
        pcall(function()
            LP.CameraMode = Enum.CameraMode.Classic
            LP.CameraMaxZoomDistance = oldMax
            LP.CameraMinZoomDistance = oldMin
        end)
    end }
    addStop(handle.Stop)
    return handle
end

-- ───────────────────────── 战斗 ─────────────────────────
-- 命中盒：把目标角色的碰撞体放大，子弹更容易打中
function F.Hitbox(scale)
    local changed = {}
    local function apply()
        for _, pl in ipairs(Players:GetPlayers()) do
            if pl ~= LP and pl.Character then
                local hum = pl.Character:FindFirstChildOfClass("Humanoid")
                if hum and hum.Health > 0 then
                    for _, part in ipairs(pl.Character:GetDescendants()) do
                        if part:IsA("BasePart") and not changed[part] then
                            changed[part] = part.Size
                            part.Size = part.Size * scale
                        end
                    end
                end
            end
        end
    end
    apply()
    local conn = addConn(Players.PlayerAdded:Connect(function()
        task.wait(1)
        apply()
    end))
    local handle = { Stop = function()
        if conn then conn:Disconnect() end
        for part, size in pairs(changed) do
            if part and part.Parent then pcall(function() part.Size = size end) end
        end
    end }
    addStop(handle.Stop)
    return handle
end

-- 视角锁定：把相机朝向钉死（配合 silent 瞄准时，开火不会甩视角）
function F.LockView()
    local c = cam()
    if not c then return nil end
    local on = true
    local locked = c.CFrame
    local conn = addConn(RunService.RenderStepped:Connect(function()
        if not on then return end
        local now = cam()
        if not now then return end
        now.CFrame = CFrame.new(now.CFrame.Position) * (locked - locked.Position)
    end))
    local handle = { Stop = function()
        on = false
        if conn then conn:Disconnect() end
    end }
    addStop(handle.Stop)
    return handle
end

-- 无扩散：把手上工具的 Spread/Recoil 类属性压成 0
function F.NoSpread()
    local char = LP.Character
    if not char then return nil end
    local tool = char:FindFirstChildOfClass("Tool")
    if not tool then return nil end
    local changed = {}
    for _, d in ipairs(tool:GetDescendants()) do
        for _, prop in ipairs({ "Spread", "Recoil", "BulletSpread", "Accuracy" }) do
            local ok, val = pcall(function() return d[prop] end)
            if ok and type(val) == "number" then
                changed[d] = changed[d] or {}
                changed[d][prop] = val
                pcall(function() d[prop] = 0 end)
            end
        end
    end
    local handle = { Stop = function()
        for inst, props in pairs(changed) do
            if inst and inst.Parent then
                for prop, v in pairs(props) do pcall(function() inst[prop] = v end) end
            end
        end
    end }
    addStop(handle.Stop)
    return handle
end

-- 自动点击：固定间隔左键
function F.AutoClick(interval)
    interval = interval or 0.05
    local on = true
    local VIM = game:GetService("VirtualInputManager")
    task.spawn(function()
        while on do
            pcall(function()
                local c = cam()
                local vp = c and c.ViewportSize or Vector2.new(960, 540)
                local x, y = math.floor(vp.X / 2), math.floor(vp.Y / 2)
                VIM:SendMouseButtonEvent(x, y, 0, true, game, 0)
                task.wait(0.01)
                VIM:SendMouseButtonEvent(x, y, 0, false, game, 0)
            end)
            task.wait(interval)
        end
    end)
    local handle = { Stop = function() on = false end }
    addStop(handle.Stop)
    return handle
end

-- ───────────────────────── 世界 ─────────────────────────
function F.SetTime(h)
    Lighting.ClockTime = h
end

function F.SetGravity(g)
    Workspace.Gravity = g
end

function F.SetBrightness(b)
    Lighting.Brightness = b
end

-- ───────────────────────── 工具 ─────────────────────────
function F.Chat(msg)
    pcall(function()
        local ts = game:GetService("TextChatService")
        if ts.ChatVersion == Enum.ChatVersion.TextChatService then
            local ch = ts:FindFirstChild("TextChannels")
            local general = ch and ch:FindFirstChild("RBXGeneral")
            if general then
                general:SendAsync(msg)
                return
            end
        end
        local ev = game:GetService("ReplicatedStorage"):FindFirstChild("DefaultChatSystemChatEvents")
        local say = ev and ev:FindFirstChild("SayMessageRequest")
        if say then say:FireServer(msg, "All") end
    end)
end

function F.Rejoin()
    pcall(function()
        game:GetService("TeleportService"):Teleport(game.PlaceId, LP)
    end)
end

function F.ServerHop()
    pcall(function()
        local ts = game:GetService("TeleportService")
        local ok, servers = pcall(function()
            return ts:GetPublicServersAsync(game.PlaceId)
        end)
        if ok and servers and #servers > 0 then
            local pick = servers[math.random(1, #servers)]
            if pick and pick.id ~= game.JobId then
                ts:TeleportToPlaceInstance(game.PlaceId, pick.id, LP)
                return
            end
        end
        ts:Teleport(game.PlaceId, LP)
    end)
end

function F.ServerInfo()
    local alive = 0
    for _, pl in ipairs(Players:GetPlayers()) do
        if pl.Character and pl.Character:FindFirstChildOfClass("Humanoid") then alive += 1 end
    end
    return string.format("%s | Place %d | %d 人在线 | Job %s",
        tostring(game.Name), game.PlaceId, alive, tostring(game.JobId))
end

-- ───────────────────────── 角色增强 ─────────────────────────
-- 隐身：把所有 BasePart 的透明度拉到 1，关掉还原
function F.Invisible()
    local changed = {}
    local function apply()
        local char = LP.Character
        if not char then return end
        for _, p in ipairs(char:GetDescendants()) do
            if p:IsA("BasePart") and changed[p] == nil then
                changed[p] = p.Transparency
                p.Transparency = 1
            end
        end
    end
    apply()
    local conn = addConn(LP.CharacterAdded:Connect(function()
        task.wait(1)
        apply()
    end))
    local handle = { Stop = function()
        if conn then conn:Disconnect() end
        for part, t in pairs(changed) do
            if part and part.Parent then pcall(function() part.Transparency = t end) end
        end
    end }
    addStop(handle.Stop)
    return handle
end

-- 防虚空：Y 低于阈值就拉回安全点
function F.AntiVoid()
    local on = true
    local safe = nil
    local conn = addConn(RunService.Heartbeat:Connect(function()
        if not on then return end
        local _, hrp = parts()
        if not hrp then return end
        if hrp.Position.Y > -20 then
            safe = hrp.Position
        elseif safe then
            hrp.CFrame = CFrame.new(safe + Vector3.new(0, 5, 0))
        end
    end))
    local handle = { Stop = function()
        on = false
        if conn then conn:Disconnect() end
    end }
    addStop(handle.Stop)
    return handle
end

-- 防甩飞：把角速度清零，限制线速度上限
function F.AntiFling()
    local on = true
    local conn = addConn(RunService.Heartbeat:Connect(function()
        if not on then return end
        local _, hrp = parts()
        if not hrp then return end
        if hrp.AssemblyAngularVelocity.Magnitude > 1 then
            hrp.AssemblyAngularVelocity = Vector3.zero
        end
        local v = hrp.AssemblyLinearVelocity
        if v.Magnitude > 500 then
            hrp.AssemblyLinearVelocity = v.Unit * 500
        end
    end))
    local handle = { Stop = function()
        on = false
        if conn then conn:Disconnect() end
    end }
    addStop(handle.Stop)
    return handle
end

-- 清速度：一次性把线速度/角速度归零
function F.BreakVelocity()
    local _, hrp = parts()
    if not hrp then return false end
    hrp.AssemblyLinearVelocity = Vector3.zero
    hrp.AssemblyAngularVelocity = Vector3.zero
    return true
end

-- 漂浮：锁住当前高度
function F.Float()
    local _, hrp, hum = parts()
    if not hrp then return nil end
    local on = true
    local y = hrp.Position.Y
    if hum then hum.PlatformStand = true end
    local conn = addConn(RunService.Heartbeat:Connect(function()
        if not on then return end
        local _, r = parts()
        if not r then return end
        local v = r.AssemblyLinearVelocity
        r.AssemblyLinearVelocity = Vector3.new(v.X, (y - r.Position.Y) * 6, v.Z)
    end))
    local handle = { Stop = function()
        on = false
        if conn then conn:Disconnect() end
        local _, _, h = parts()
        if h then h.PlatformStand = false end
    end }
    addStop(handle.Stop)
    return handle
end

-- 头部大小
function F.HeadSize(scale)
    local char = LP.Character
    local head = char and char:FindFirstChild("Head")
    if not head then return nil end
    local old = head.Size
    pcall(function() head.Size = old * scale end)
    local handle = { Stop = function()
        if head and head.Parent then pcall(function() head.Size = old end) end
    end }
    addStop(handle.Stop)
    return handle
end

-- 髋部高度
function F.HipHeight(h)
    local _, _, hum = parts()
    if hum then pcall(function() hum.HipHeight = h end) end
end

-- 去帽子 / 配饰
function F.NoHats()
    local char = LP.Character
    if not char then return nil end
    local removed = {}
    for _, a in ipairs(char:GetChildren()) do
        if a:IsA("Accessory") then
            removed[a] = a.Parent
            a.Parent = nil
        end
    end
    local handle = { Stop = function()
        local c = LP.Character
        for acc in pairs(removed) do
            if c and acc then pcall(function() acc.Parent = c end) end
        end
    end }
    addStop(handle.Stop)
    return handle
end

-- 动画速度
function F.AnimSpeed(speed)
    local char = LP.Character
    if not char then return nil end
    local hum = char:FindFirstChildOfClass("Humanoid")
    local animator = hum and hum:FindFirstChildOfClass("Animator")
    if not animator then return nil end
    local changed = {}
    for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
        changed[track] = track.Speed
        pcall(function() track:AdjustSpeed(speed) end)
    end
    local handle = { Stop = function()
        for track, old in pairs(changed) do
            pcall(function() track:AdjustSpeed(old) end)
        end
    end }
    addStop(handle.Stop)
    return handle
end

-- 冻结动画
function F.FreezeAnims()
    local char = LP.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local animator = hum and hum:FindFirstChildOfClass("Animator")
    if not animator then return nil end
    local tracks = animator:GetPlayingAnimationTracks()
    for _, t in ipairs(tracks) do pcall(function() t:Stop() end) end
    local handle = { Stop = function() end }
    addStop(handle.Stop)
    return handle
end

-- ───────────────────────── 相机 ─────────────────────────
-- 自由相机：WASD + 空格/Ctrl 移动，Shift 加速
function F.Freecam(speed)
    speed = speed or 60
    local c = cam()
    if not c then return nil end
    local on = true
    local camPos = c.CFrame
    local oldType = c.CameraType

    c.CameraType = Enum.CameraType.Scriptable
    local conn = addConn(RunService.RenderStepped:Connect(function()
        if not on then return end
        local now = cam()
        if not now then return end
        local look = camPos.LookVector
        local right = camPos.RightVector
        local up = camPos.UpVector
        local dir = Vector3.zero
        if UIS:IsKeyDown(Enum.KeyCode.W) then dir += look end
        if UIS:IsKeyDown(Enum.KeyCode.S) then dir -= look end
        if UIS:IsKeyDown(Enum.KeyCode.D) then dir += right end
        if UIS:IsKeyDown(Enum.KeyCode.A) then dir -= right end
        if UIS:IsKeyDown(Enum.KeyCode.Space) then dir += up end
        if UIS:IsKeyDown(Enum.KeyCode.LeftControl) then dir -= up end
        local mult = UIS:IsKeyDown(Enum.KeyCode.LeftShift) and 3 or 1
        if dir.Magnitude > 0 then
            camPos = camPos + dir.Unit * speed * mult * (1 / 60)
        end
        now.CFrame = camPos
    end))
    local handle = { Stop = function()
        on = false
        if conn then conn:Disconnect() end
        local now = cam()
        if now then now.CameraType = oldType end
    end }
    addStop(handle.Stop)
    return handle
end

-- 相机最大距离
function F.CamDistance(d)
    pcall(function() LP.CameraMaxZoomDistance = d end)
end

-- 观战：相机跟随目标玩家
function F.Spectate(target)
    if not target or not target.Character then return nil end
    local c = cam()
    if not c then return nil end
    local oldType = c.CameraType
    c.CameraType = Enum.CameraType.Scriptable
    local conn = addConn(RunService.RenderStepped:Connect(function()
        local char = target.Character
        local head = char and (char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart"))
        if head then
            c.CFrame = CFrame.lookAt(head.Position + Vector3.new(0, 3, 8), head.Position)
        end
    end))
    local handle = { Stop = function()
        if conn then conn:Disconnect() end
        local now = cam()
        if now then now.CameraType = oldType end
    end }
    addStop(handle.Stop)
    return handle
end

-- ───────────────────────── 视觉增强 ─────────────────────────
-- X 光：把地图部件调透明（保留角色和地形）
function F.XRay()
    local changed = {}
    local function apply()
        for _, d in ipairs(Workspace:GetDescendants()) do
            if d:IsA("BasePart") and not d:IsA("Terrain") and changed[d] == nil then
                local char = LP.Character
                if not (char and d:IsDescendantOf(char)) then
                    changed[d] = d.LocalTransparencyModifier
                    d.LocalTransparencyModifier = 0.85
                end
            end
        end
    end
    apply()
    local conn = addConn(Workspace.DescendantAdded:Connect(function(d)
        if d:IsA("BasePart") then
            changed[d] = 0
            d.LocalTransparencyModifier = 0.85
        end
    end))
    local handle = { Stop = function()
        if conn then conn:Disconnect() end
        for part, v in pairs(changed) do
            if part and part.Parent then pcall(function() part.LocalTransparencyModifier = v end) end
        end
    end }
    addStop(handle.Stop)
    return handle
end

-- 部件 ESP：按名字高亮地图里的部件
function F.PartESP(keyword)
    if not keyword or keyword == "" then return nil end
    local hl = {}
    local conn = addConn(RunService.Heartbeat:Connect(function()
        for _, d in ipairs(Workspace:GetDescendants()) do
            if d:IsA("BasePart") and d.Name:lower():find(keyword:lower(), 1, true) and not hl[d] then
                local h = mk("Highlight", {
                    Name = "HubPartESP",
                    FillColor = Color3.fromRGB(255, 200, 80),
                    FillTransparency = 0.6,
                    OutlineColor = Color3.fromRGB(255, 240, 180),
                    DepthMode = Enum.HighlightDepthMode.AlwaysOnTop,
                }, d)
                hl[d] = h
            end
        end
    end))
    local handle = { Stop = function()
        if conn then conn:Disconnect() end
        for part, h in pairs(hl) do
            if h then pcall(function() h:Destroy() end) end
        end
    end }
    addStop(handle.Stop)
    return handle
end

-- 隐藏所有 BillboardGui
function F.NoBillboard()
    local changed = {}
    for _, d in ipairs(Workspace:GetDescendants()) do
        if d:IsA("BillboardGui") then
            changed[d] = d.Enabled
            d.Enabled = false
        end
    end
    local handle = { Stop = function()
        for inst, v in pairs(changed) do
            if inst and inst.Parent then pcall(function() inst.Enabled = v end) end
        end
    end }
    addStop(handle.Stop)
    return handle
end

-- 关掉所有光源
function F.NoLight()
    local changed = {}
    for _, d in ipairs(Workspace:GetDescendants()) do
        if d:IsA("Light") then
            changed[d] = d.Enabled
            d.Enabled = false
        end
    end
    local handle = { Stop = function()
        for inst, v in pairs(changed) do
            if inst and inst.Parent then pcall(function() inst.Enabled = v end) end
        end
    end }
    addStop(handle.Stop)
    return handle
end

-- 恢复默认光照
function F.RestoreLighting()
    Lighting.Brightness = 2
    Lighting.ClockTime = 14
    Lighting.Ambient = Color3.fromRGB(70, 70, 70)
    Lighting.OutdoorAmbient = Color3.fromRGB(128, 128, 128)
    Lighting.GlobalShadows = true
    Lighting.FogEnd = 100000
end

-- ───────────────────────── 交互触发 ─────────────────────────
-- 触发附近的 ClickDetector
function F.FireClickDetectors()
    local _, hrp = parts()
    if not hrp then return 0 end
    local n = 0
    for _, d in ipairs(Workspace:GetDescendants()) do
        if d:IsA("ClickDetector") and d.Parent then
            local ok, dist = pcall(function()
                return (d.Parent.Position - hrp.Position).Magnitude
            end)
            if ok and dist and dist < 60 then
                pcall(function() fireclickdetector(d) end)
                n += 1
            end
        end
    end
    return n
end

-- 触发附近的 ProximityPrompt
function F.FireProximityPrompts()
    local _, hrp = parts()
    if not hrp then return 0 end
    local n = 0
    for _, d in ipairs(Workspace:GetDescendants()) do
        if d:IsA("ProximityPrompt") and d.Enabled then
            pcall(function() d:InputHoldBegin(); d:InputHoldEnd() end)
            n += 1
            if n > 40 then break end
        end
    end
    return n
end

-- ───────────────────────── 工具 / GUI ─────────────────────────
function F.DropTools()
    local char = LP.Character
    if not char then return 0 end
    local n = 0
    for _, t in ipairs(char:GetChildren()) do
        if t:IsA("Tool") then
            pcall(function() t.Parent = Workspace end)
            n += 1
        end
    end
    return n
end

function F.EquipTools()
    local bp = LP:FindFirstChildOfClass("Backpack")
    if not bp then return 0 end
    local n = 0
    for _, t in ipairs(bp:GetChildren()) do
        if t:IsA("Tool") then
            pcall(function() t.Parent = LP.Character end)
            n += 1
            if n >= 5 then break end
        end
    end
    return n
end

function F.HideGuis()
    local hidden = {}
    local pg = LP:FindFirstChild("PlayerGui")
    if not pg then return nil end
    for _, g in ipairs(pg:GetChildren()) do
        if g:IsA("ScreenGui") and g.Name ~= "HubAll" and g.Name ~= "HubAllOverlay"
        and g.Name ~= "HubAllGames" and g.Name ~= "HubAllESP" then
            hidden[g] = g.Enabled
            g.Enabled = false
        end
    end
    local handle = { Stop = function()
        for g, v in pairs(hidden) do
            if g and g.Parent then pcall(function() g.Enabled = v end) end
        end
    end }
    addStop(handle.Stop)
    return handle
end

-- ───────────────────────── 聊天 ─────────────────────────
-- 刷屏：固定间隔重复发消息
function F.Spam(msg, interval, times)
    interval = interval or 1
    times = times or 10
    local on = true
    local sent = 0
    task.spawn(function()
        while on and sent < times do
            F.Chat(msg)
            sent += 1
            task.wait(interval)
        end
    end)
    local handle = { Stop = function() on = false end, Count = function() return sent end }
    addStop(handle.Stop)
    return handle
end

-- 聊天记录
local ChatLog = { lines = {} }
function F.WatchChat()
    local conn = addConn(Players.PlayerAdded:Connect(function(pl)
        table.insert(ChatLog.lines, string.format("[加入] %s", pl.Name))
    end))
    local conn2 = addConn(Players.PlayerRemoving:Connect(function(pl)
        table.insert(ChatLog.lines, string.format("[离开] %s", pl.Name))
    end))
    pcall(function()
        local ev = game:GetService("ReplicatedStorage"):FindFirstChild("DefaultChatSystemChatEvents")
        local onMessage = ev and ev:FindFirstChild("OnMessageDoneFiltering")
        if onMessage then
            addConn(onMessage.OnClientEvent:Connect(function(data)
                if data and data.Message then
                    table.insert(ChatLog.lines, string.format("[聊天] %s: %s",
                        tostring(data.FromSpeaker or "?"), tostring(data.Message)))
                    if #ChatLog.lines > 200 then table.remove(ChatLog.lines, 1) end
                end
            end))
        end
    end)
    local handle = { Stop = function()
        if conn then conn:Disconnect() end
        if conn2 then conn2:Disconnect() end
    end }
    addStop(handle.Stop)
    return handle
end

function F.ChatLogText(n)
    n = n or 10
    local out = {}
    local start = math.max(1, #ChatLog.lines - n + 1)
    for i = start, #ChatLog.lines do table.insert(out, ChatLog.lines[i]) end
    if #out == 0 then return "（暂无记录）" end
    return table.concat(out, "\n")
end

-- 管理员监控：名字/群组命中就提示
function F.StaffWatch()
    local on = true
    local known = {}
    local function check(pl)
        local n = pl.Name:lower()
        local hit = n:find("admin", 1, true) or n:find("mod", 1, true) or n:find("staff", 1, true)
        if hit and not known[pl] then
            known[pl] = true
            notify(string.format("发现疑似管理员：%s", pl.Name))
        end
    end
    for _, pl in ipairs(Players:GetPlayers()) do check(pl) end
    local conn = addConn(Players.PlayerAdded:Connect(function(pl)
        task.wait(1)
        if on then check(pl) end
    end))
    local handle = { Stop = function()
        on = false
        if conn then conn:Disconnect() end
    end }
    addStop(handle.Stop)
    return handle
end

-- ══════════════════════════════════════════════════════════════════════
-- 4. 战斗层：自动瞄准
-- ══════════════════════════════════════════════════════════════════════
local Aim = {
    cfg = {
        mode = "silent", fov = 220, part = "Head",
        wallCheck = true, teamCheck = true, visibleOnly = true,
        prediction = 0.12, maxDist = 600, smooth = 0.25, showFov = true,
    },
    enabled = false,
    running = false,
    target = nil,
    targetPl = nil,
    targetPos = nil,
    filter = nil,
    hooks = {},
    conns = {},
    fovRing = nil,
    _degraded = nil,
}

local MOUSE = LP:GetMouse()

local function aimTrack(c)
    table.insert(Aim.conns, c)
    return c
end

local function isTeammate(pl)
    if not Aim.cfg.teamCheck then return false end
    if LP.Team and pl.Team and LP.Team == pl.Team then return true end
    local a = LP:GetAttribute("Team") or LP:GetAttribute("TeamId")
    local b = pl:GetAttribute("Team") or pl:GetAttribute("TeamId")
    if a ~= nil and b ~= nil and a == b then return true end
    return false
end

local function aimPoint(char)
    local part = char:FindFirstChild(Aim.cfg.part)
        or char:FindFirstChild("Head")
        or char:FindFirstChild("HumanoidRootPart")
    if not part then return end
    local pos = part.Position
    if Aim.cfg.prediction > 0 then
        local vel = part.AssemblyLinearVelocity
        if vel.Magnitude > 1 then
            pos = pos + vel * Aim.cfg.prediction
        end
    end
    return pos, part
end

local function aimVisible(pos, char)
    if not Aim.cfg.wallCheck then return true end
    local c = cam()
    if not c then return true end
    local origin = c.CFrame.Position
    local hit = Workspace:Raycast(origin, pos - origin, rayParams(char))
    if not hit then return true end
    return hit.Instance:IsDescendantOf(char)
end

function Aim.FindTarget()
    local c = cam()
    if not c then return end
    local center = Vector2.new(c.ViewportSize.X / 2, c.ViewportSize.Y / 2)
    local best, bestScore, bestPl, bestPos = nil, math.huge, nil, nil

    for _, pl in ipairs(Players:GetPlayers()) do
        if pl ~= LP then
            local char = pl.Character
            local hum = char and char:FindFirstChildOfClass("Humanoid")
            local skip = false

            if not (char and hum) then skip = true
            elseif hum.Health <= 0 then skip = true
            elseif isTeammate(pl) then skip = true
            elseif Aim.filter and Aim.filter(pl) == false then skip = true
            end

            if not skip then
                local pos, part = aimPoint(char)
                if pos and (c.CFrame.Position - pos).Magnitude <= Aim.cfg.maxDist then
                    local sp, onScreen = c:WorldToViewportPoint(pos)
                    if onScreen then
                        local d = (Vector2.new(sp.X, sp.Y) - center).Magnitude
                        if d <= Aim.cfg.fov and (not Aim.cfg.visibleOnly or aimVisible(pos, char)) then
                            if d < bestScore then
                                bestScore, best, bestPl, bestPos = d, part, pl, pos
                            end
                        end
                    end
                end
            end
        end
    end

    Aim.target, Aim.targetPl, Aim.targetPos = best, bestPl, bestPos
    return best, bestPos
end

local function installSilent()
    if Aim.hooks.silent then return true end
    if typeof(hookmetamethod) ~= "function" then
        Aim._degraded = "executor 无 hookmetamethod，已降到 camera 模式"
        return false
    end

    -- 注意：old 必须先声明再在闭包里引用。
    -- 写成 `local ok, old = pcall(function() ... old(...) ... end)` 的话，
    -- 初始化表达式里的 old 还不属于局部作用域，会被解析成全局 nil，一调就炸。
    local old
    local ok = pcall(function()
        old = hookmetamethod(game, "__index", function(self, key)
            if Aim.enabled and Aim.cfg.mode == "silent" and self == MOUSE and Aim.targetPos then
                if key == "Hit" then
                    return CFrame.new(Aim.targetPos)
                elseif key == "Target" then
                    return Aim.target
                elseif key == "UnitRay" then
                    local c = cam()
                    local origin = c and c.CFrame.Position or Aim.targetPos
                    return Ray.new(origin, (Aim.targetPos - origin).Unit)
                end
            end
            return old(self, key)
        end)
    end)

    if not ok or not old then
        Aim._degraded = "silent hook 失败，已降到 camera 模式"
        return false
    end
    Aim.hooks.silent = old
    return true
end

function Aim.InstallCameraRayHook()
    if typeof(hookfunction) ~= "function" then return false end
    local c = cam()
    if not c then return false end

    local oldScreen
    local ok1 = pcall(function()
        oldScreen = hookfunction(c.ScreenPointToRay, function(self, x, y)
            if Aim.enabled and Aim.cfg.mode == "silent" and Aim.targetPos then
                return Ray.new(self.CFrame.Position, (Aim.targetPos - self.CFrame.Position).Unit)
            end
            return oldScreen(self, x, y)
        end)
    end)

    local oldView
    local ok2 = pcall(function()
        oldView = hookfunction(c.ViewportPointToRay, function(self, x, y)
            if Aim.enabled and Aim.cfg.mode == "silent" and Aim.targetPos then
                return Ray.new(self.CFrame.Position, (Aim.targetPos - self.CFrame.Position).Unit)
            end
            return oldView(self, x, y)
        end)
    end)

    if ok1 and ok2 and oldScreen and oldView then
        Aim.hooks.screenRay = { oldScreen, oldView, c }
        return true
    end
    return false
end

function Aim.InstallRemoteHook(remote)
    if typeof(remote) ~= "Instance" or not (remote:IsA("RemoteEvent") or remote:IsA("UnreliableRemoteEvent")) then
        notify("RemoteHook 需要传 RemoteEvent 实例")
        return
    end
    if typeof(hookfunction) ~= "function" then
        notify("executor 不支持 hookfunction")
        return
    end

    local old
    local ok = pcall(function()
        old = hookfunction(remote.FireServer, function(self, ...)
            local args = { ... }
            if Aim.enabled and Aim.targetPos then
                local c = cam()
                local origin = c and c.CFrame.Position or Aim.targetPos
                local dir = Aim.targetPos - origin
                for i = 1, #args do
                    local v = args[i]
                    if typeof(v) == "Vector3" then
                        if v.Magnitude < 100 then
                            args[i] = dir.Unit * v.Magnitude
                        else
                            args[i] = Aim.targetPos
                        end
                    elseif typeof(v) == "CFrame" then
                        args[i] = CFrame.lookAt(origin, Aim.targetPos)
                    end
                end
            end
            return old(self, table.unpack(args))
        end)
    end)

    if ok and old then
        Aim.hooks.remote = old
        Aim.remoteRef = remote
        notify("Remote hook 已挂上：" .. remote.Name)
    else
        notify("Remote hook 挂载失败")
    end
end

local function updateFovRing()
    local ring = Aim.fovRing
    if not ring then return end
    ring.Visible = Aim.cfg.showFov and Aim.enabled
    ring.Size = UDim2.fromOffset(Aim.cfg.fov * 2, Aim.cfg.fov * 2)
end

local function aimStep()
    if not Aim.enabled then return end
    local _, _, hum = parts()
    if not hum then return end

    Aim.FindTarget()
    updateFovRing()

    local pos = Aim.targetPos
    if not pos then return end

    if Aim.cfg.mode == "camera" then
        local c = cam()
        if not c then return end
        local goal = CFrame.lookAt(c.CFrame.Position, pos)
        local k = math.clamp(1 - Aim.cfg.smooth, 0.01, 1)
        c.CFrame = c.CFrame:Lerp(goal, k)

    elseif Aim.cfg.mode == "mouse" then
        local c = cam()
        if not c then return end
        local sp = c:WorldToViewportPoint(pos)
        local center = Vector2.new(c.ViewportSize.X / 2, c.ViewportSize.Y / 2)
        local delta = Vector2.new(sp.X, sp.Y) - center
        if delta.Magnitude > 1 and typeof(mousemoverel) == "function" then
            local k = math.clamp(1 - Aim.cfg.smooth, 0.01, 1)
            pcall(mousemoverel, delta.X * k, delta.Y * k)
        end
    end
end

function Aim.Start(cfg)
    if cfg then
        for k, v in pairs(cfg) do Aim.cfg[k] = v end
    end

    if Aim.cfg.mode == "silent" and not installSilent() then
        Aim.cfg.mode = "camera"
        if Aim._degraded then notify(Aim._degraded, 4) end
    end

    if not Aim.running then
        Aim.running = true
        aimTrack(RunService.RenderStepped:Connect(function()
            local ok, err = pcall(aimStep)
            if not ok then warn("[Hub] aim: " .. tostring(err)) end
        end))
    end

    Aim.enabled = true
    updateFovRing()
    return Aim
end

function Aim.Set(cfg)
    for k, v in pairs(cfg or {}) do Aim.cfg[k] = v end
    if Aim.enabled and Aim.cfg.mode == "silent" then installSilent() end
    updateFovRing()
    return Aim
end

function Aim.Stop()
    Aim.enabled = false
    Aim.target, Aim.targetPl, Aim.targetPos = nil, nil, nil

    for _, c in ipairs(Aim.conns) do pcall(function() c:Disconnect() end) end
    table.clear(Aim.conns)
    Aim.running = false

    if Aim.hooks.silent then
        pcall(function() hookmetamethod(game, "__index", Aim.hooks.silent) end)
        Aim.hooks.silent = nil
    end
    if Aim.hooks.screenRay then
        local h = Aim.hooks.screenRay
        pcall(function() hookfunction(h[3].ScreenPointToRay, h[1]) end)
        pcall(function() hookfunction(h[3].ViewportPointToRay, h[2]) end)
        Aim.hooks.screenRay = nil
    end
    if Aim.hooks.remote and Aim.remoteRef then
        pcall(function() hookfunction(Aim.remoteRef.FireServer, Aim.hooks.remote) end)
        Aim.hooks.remote = nil
    end

    updateFovRing()
end


-- ══════════════════════════════════════════════════════════════════════
-- 5.5 游戏适配层：PlaceId / 名称自动检测 + 每个游戏的专属功能
-- ══════════════════════════════════════════════════════════════════════

-- 找地图最高的一块 Anchored 部件，用来躲灾害
local function highestPoint()
    local bestPos, bestY, n = nil, nil, 0
    for _, d in ipairs(Workspace:GetDescendants()) do
        n += 1
        if n > 40000 then break end
        if d:IsA("BasePart") and d.Anchored then
            local y = d.Position.Y + d.Size.Y * 0.5
            if not bestY or y > bestY then
                bestY, bestPos = y, d.Position + Vector3.new(0, 4, 0)
            end
        end
    end
    return bestPos
end

local function nearestPlayerPoint()
    local _, myRoot = parts()
    if not myRoot then return nil end
    local best, bestD
    for _, pl in ipairs(Players:GetPlayers()) do
        if pl ~= LP and pl.Character then
            local root = pl.Character:FindFirstChild("HumanoidRootPart")
            local hum = pl.Character:FindFirstChildOfClass("Humanoid")
            if root and hum and hum.Health > 0 then
                local d = (root.Position - myRoot.Position).Magnitude
                if not bestD or d < bestD then bestD, best = d, root.Position end
            end
        end
    end
    return best and (best + Vector3.new(0, 4, 0)) or nil
end

local function jumpTo(pos, label)
    if not pos then
        notify("没找到可用落点")
        return
    end
    F.TeleportSmooth(pos)
    notify(string.format("%s → %d, %d, %d", label or "已传送",
        math.floor(pos.X), math.floor(pos.Y), math.floor(pos.Z)))
end

-- 每个游戏一套「专属功能」，全部由现有能力组合而成，不依赖 remote 名
local GAMES = {
    {
        id = 189707,
        name = "自然灾害生存",
        en = "Natural Disaster Survival",
        keyword = "natural disaster",
        tag = "生存",
        note = "躲灾为主：传送制高点、保命、快速跑图",
        build = function(sec, liveRef)
            sec:Button({
                Text = "传送到地图最高点（避灾）",
                Callback = function() jumpTo(highestPoint(), "制高点") end,
            })
            sec:Button({
                Text = "传送到最近玩家",
                Callback = function() jumpTo(nearestPlayerPoint(), "最近玩家") end,
            })
            sec:Toggle({
                Text = "无敌（灾害免疫）",
                Default = false,
                Callback = function(on)
                    if on then
                        liveRef.god = F.GodMode()
                    elseif liveRef.god then
                        liveRef.god.Stop()
                        liveRef.god = nil
                    end
                end,
            })
            sec:Slider({
                Text = "跑图速度", Min = 16, Max = 200, Default = 60,
                Callback = function(v) F.SetWalkSpeed(v) end,
            })
        end,
    },
    {
        id = 3623096087,
        name = "力量传奇",
        en = "Legend of Power",
        keyword = "legend of power",
        tag = "刷力",
        note = "刷力量/刷钱场景：加速、飞行、自动跳",
        build = function(sec, liveRef)
            sec:Toggle({
                Text = "无限跳（爬塔）",
                Default = false,
                Callback = function(on)
                    if on then
                        liveRef.infJump = F.InfiniteJump()
                    elseif liveRef.infJump then
                        liveRef.infJump.Stop()
                        liveRef.infJump = nil
                    end
                end,
            })
            sec:Toggle({
                Text = "飞行（BodyVelocity）",
                Default = false,
                Callback = function(on)
                    if on then
                        liveRef.fly = F.Fly(RT.flySpeed)
                    elseif liveRef.fly then
                        liveRef.fly.Stop()
                        liveRef.fly = nil
                    end
                end,
            })
            sec:Button({
                Text = "传送到最近玩家",
                Callback = function() jumpTo(nearestPlayerPoint(), "最近玩家") end,
            })
            sec:Slider({
                Text = "速度", Min = 16, Max = 300, Default = 80,
                Callback = function(v) F.SetWalkSpeed(v) end,
            })
        end,
    },
    {
        id = 3956818381,
        name = "忍者传奇",
        en = "Ninja Legend",
        keyword = "ninja legend",
        tag = "刷级",
        note = "跑图刷级：加速、飞行、无敌",
        build = function(sec, liveRef)
            sec:Toggle({
                Text = "飞行（BodyVelocity）",
                Default = false,
                Callback = function(on)
                    if on then
                        liveRef.fly = F.Fly(RT.flySpeed)
                    elseif liveRef.fly then
                        liveRef.fly.Stop()
                        liveRef.fly = nil
                    end
                end,
            })
            sec:Toggle({
                Text = "无敌",
                Default = false,
                Callback = function(on)
                    if on then
                        liveRef.god = F.GodMode()
                    elseif liveRef.god then
                        liveRef.god.Stop()
                        liveRef.god = nil
                    end
                end,
            })
            sec:Slider({
                Text = "速度", Min = 16, Max = 300, Default = 80,
                Callback = function(v) F.SetWalkSpeed(v) end,
            })
        end,
    },
    {
        id = nil,
        name = "Doors / 恐怖类",
        en = "Doors & horror maps",
        keyword = "doors",
        tag = "恐怖",
        note = "关键词匹配：加速、ESP、门洞导航",
        build = function(sec, liveRef)
            sec:Toggle({
                Text = "玩家轮廓 ESP",
                Default = false,
                Callback = function(on) ESP.outline = on end,
            })
            sec:Slider({
                Text = "速度", Min = 16, Max = 200, Default = 40,
                Callback = function(v) F.SetWalkSpeed(v) end,
            })
            sec:Label("门洞导航在「穿透」页；这页只做通用组合。")
        end,
    },
    {
        id = nil,
        name = "MM2 / 亡命速递 等 PvP",
        en = "MM2 & action maps",
        keyword = "mm2",
        tag = "对抗",
        note = "关键词匹配：ESP、瞄准、加速",
        build = function(sec, liveRef)
            sec:Toggle({
                Text = "玩家轮廓 ESP",
                Default = false,
                Callback = function(on) ESP.outline = on end,
            })
            sec:Toggle({
                Text = "自动瞄准（silent）",
                Default = false,
                Callback = function(on)
                    if on then
                        Aim.Start({ mode = RT.aimMode, part = RT.aimPart, fov = RT.aimFov })
                    else
                        Aim.Stop()
                    end
                end,
            })
            sec:Slider({
                Text = "速度", Min = 16, Max = 200, Default = 40,
                Callback = function(v) F.SetWalkSpeed(v) end,
            })
        end,
    },
    {
        id = nil,
        name = "亡命速递 / Jailbreak",
        en = "Jailbreak & crime maps",
        keyword = "jailbreak",
        tag = "对抗",
        note = "跑图 + 传送 + ESP，适合抢点/逃脱",
        build = function(sec, liveRef)
            sec:Toggle({
                Text = "飞行（AlignPosition）",
                Default = false,
                Callback = function(on)
                    if on then
                        liveRef.fly = F.FlyAlign(RT.flySpeed)
                    elseif liveRef.fly then
                        liveRef.fly.Stop()
                        liveRef.fly = nil
                    end
                end,
            })
            sec:Toggle({
                Text = "玩家方框 ESP",
                Default = false,
                Callback = function(on) ESP.boxOn = on end,
            })
            sec:Button({
                Text = "传送到最近玩家",
                Callback = function() jumpTo(nearestPlayerPoint(), "最近玩家") end,
            })
            sec:Slider({
                Text = "速度", Min = 16, Max = 300, Default = 60,
                Callback = function(v) F.SetWalkSpeed(v) end,
            })
        end,
    },
    {
        id = nil,
        name = "超市生活一周",
        en = "Supermarket survival",
        keyword = "supermarket",
        tag = "生存",
        note = "生存类：无敌 + 加速 + 防摔",
        build = function(sec, liveRef)
            sec:Toggle({
                Text = "无敌",
                Default = false,
                Callback = function(on)
                    if on then
                        liveRef.god = F.GodMode()
                    elseif liveRef.god then
                        liveRef.god.Stop()
                        liveRef.god = nil
                    end
                end,
            })
            sec:Toggle({
                Text = "防摔",
                Default = false,
                Callback = function(on)
                    if on then
                        liveRef.antiFall = F.AntiFall()
                    elseif liveRef.antiFall then
                        liveRef.antiFall.Stop()
                        liveRef.antiFall = nil
                    end
                end,
            })
            sec:Slider({
                Text = "速度", Min = 16, Max = 200, Default = 40,
                Callback = function(v) F.SetWalkSpeed(v) end,
            })
        end,
    },
    {
        id = nil,
        name = "巨剑骑士 / 近战",
        en = "Sword fighting maps",
        keyword = "sword",
        tag = "近战",
        note = "近战对抗：命中盒 + 加速 + 无敌",
        build = function(sec, liveRef)
            sec:Toggle({
                Text = "命中盒放大 ×2",
                Default = false,
                Callback = function(on)
                    if on then
                        liveRef.hitbox = F.Hitbox(2)
                    elseif liveRef.hitbox then
                        liveRef.hitbox.Stop()
                        liveRef.hitbox = nil
                    end
                end,
            })
            sec:Toggle({
                Text = "自动点击（挥砍）",
                Default = false,
                Callback = function(on)
                    if on then
                        liveRef.autoClick = F.AutoClick(0.08)
                    elseif liveRef.autoClick then
                        liveRef.autoClick.Stop()
                        liveRef.autoClick = nil
                    end
                end,
            })
            sec:Slider({
                Text = "速度", Min = 16, Max = 250, Default = 50,
                Callback = function(v) F.SetWalkSpeed(v) end,
            })
        end,
    },
    {
        id = nil,
        name = "找到按钮 / 解谜类",
        en = "Find the button & puzzle",
        keyword = "find the button",
        tag = "解谜",
        note = "解谜类：全亮 + ESP + 穿墙",
        build = function(sec, liveRef)
            sec:Toggle({
                Text = "全亮 Fullbright",
                Default = false,
                Callback = function(on)
                    if on then
                        liveRef.fullbright = F.Fullbright()
                    elseif liveRef.fullbright then
                        liveRef.fullbright.Stop()
                        liveRef.fullbright = nil
                    end
                end,
            })
            sec:Toggle({
                Text = "穿墙 Noclip",
                Default = false,
                Callback = function(on)
                    if on then
                        liveRef.noclip = F.Noclip()
                    elseif liveRef.noclip then
                        liveRef.noclip.Stop()
                        liveRef.noclip = nil
                    end
                end,
            })
            sec:Toggle({
                Text = "玩家轮廓 ESP",
                Default = false,
                Callback = function(on) ESP.outline = on end,
            })
        end,
    },
    {
        id = nil,
        name = "速度传奇 / 跑酷",
        en = "Speed run maps",
        keyword = "speed",
        tag = "跑酷",
        note = "跑酷类：极速 + 无限跳 + 防摔",
        build = function(sec, liveRef)
            sec:Toggle({
                Text = "速度倍率 ×3",
                Default = false,
                Callback = function(on)
                    if on then
                        liveRef.mult = F.SpeedMultiplier(3)
                    elseif liveRef.mult then
                        liveRef.mult.Stop()
                        liveRef.mult = nil
                    end
                end,
            })
            sec:Toggle({
                Text = "无限跳",
                Default = false,
                Callback = function(on)
                    if on then
                        liveRef.infJump = F.InfiniteJump()
                    elseif liveRef.infJump then
                        liveRef.infJump.Stop()
                        liveRef.infJump = nil
                    end
                end,
            })
            sec:Toggle({
                Text = "防摔",
                Default = false,
                Callback = function(on)
                    if on then
                        liveRef.antiFall = F.AntiFall()
                    elseif liveRef.antiFall then
                        liveRef.antiFall.Stop()
                        liveRef.antiFall = nil
                    end
                end,
            })
        end,
    },
    {
        id = nil,
        name = "战争大亨 / Tycoon",
        en = "War tycoon maps",
        keyword = "tycoon",
        tag = "经营",
        note = "经营类：加速刷资源 + 飞行 + 无敌",
        build = function(sec, liveRef)
            sec:Toggle({
                Text = "飞行（BodyVelocity）",
                Default = false,
                Callback = function(on)
                    if on then
                        liveRef.fly = F.Fly(RT.flySpeed)
                    elseif liveRef.fly then
                        liveRef.fly.Stop()
                        liveRef.fly = nil
                    end
                end,
            })
            sec:Toggle({
                Text = "无敌",
                Default = false,
                Callback = function(on)
                    if on then
                        liveRef.god = F.GodMode()
                    elseif liveRef.god then
                        liveRef.god.Stop()
                        liveRef.god = nil
                    end
                end,
            })
            sec:Slider({
                Text = "速度", Min = 16, Max = 300, Default = 80,
                Callback = function(v) F.SetWalkSpeed(v) end,
            })
        end,
    },
    {
        id = nil,
        name = "其他游戏（通用包）",
        en = "Generic fallback",
        keyword = nil,
        tag = "通用",
        note = "没命中任何档案时用这套：加速、ESP、飞行",
        build = function(sec, liveRef)
            sec:Label("当前游戏没有专属档案，这是通用组合。")
            sec:Toggle({
                Text = "玩家轮廓 ESP",
                Default = false,
                Callback = function(on) ESP.outline = on end,
            })
            sec:Toggle({
                Text = "飞行（BodyVelocity）",
                Default = false,
                Callback = function(on)
                    if on then
                        liveRef.fly = F.Fly(RT.flySpeed)
                    elseif liveRef.fly then
                        liveRef.fly.Stop()
                        liveRef.fly = nil
                    end
                end,
            })
            sec:Slider({
                Text = "速度", Min = 16, Max = 300, Default = 60,
                Callback = function(v) F.SetWalkSpeed(v) end,
            })
        end,
    },
}

local function detectGame()
    local placeId = game.PlaceId
    for _, g in ipairs(GAMES) do
        if g.id and g.id == placeId then
            return g, "PlaceId " .. tostring(placeId)
        end
    end
    local placeName = tostring(game.Name):lower()
    for _, g in ipairs(GAMES) do
        if g.keyword and placeName:find(g.keyword, 1, true) then
            return g, "名称匹配"
        end
    end
    -- 兜底：最后一个既没有 PlaceId 也没有关键词的档案就是通用包
    for _, g in ipairs(GAMES) do
        if not g.id and not g.keyword then
            return g, "通用包"
        end
    end
    return nil, "未适配"
end


-- ══════════════════════════════════════════════════════════════════════
-- 6. 装配：窗口 + 六个页签
-- ══════════════════════════════════════════════════════════════════════

-- 用角色当前速度当初始值。
-- 否则滑块一创建就会把 WalkSpeed 写成 16，把游戏本来给的速度（自然灾害生存是 58）压掉。
do
    local _, _, hum = parts()
    if hum and hum.WalkSpeed > 0 then
        RT.walkspeed = hum.WalkSpeed
    end
end

local hub = Hub.new(CFG)
getgenv().__Hub = hub
getgenv().__HubAim = Aim
getgenv().__HubCfg = RT

-- FOV 圆环：挂在本窗口的 ScreenGui 上，跟着 F1 一起显隐（aimbot 模板里原本自建一个 gui）
do
    local ring = mk("Frame", {
        Name = "FovRing",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(Aim.cfg.fov * 2, Aim.cfg.fov * 2),
        BackgroundTransparency = 1,
        Visible = false,
        ZIndex = 5,
    }, hub.gui)
    mk("UICorner", { CornerRadius = UDim.new(1, 0) }, ring)
    mk("UIStroke", {
        Color = Color3.fromRGB(120, 200, 255),
        Thickness = 1,
        Transparency = 0.45,
    }, ring)
    Aim.fovRing = ring
end

-- 运行中的功能句柄
local saveCfgRef = nil

local live = {
    sprint = nil,
    mult = nil,
    noclip = nil,
    infJump = nil,
    fly = nil,
    flyAlign = nil,
    god = nil,
    night = nil,
    fog = nil,
    afk = nil,
    antiFall = nil,
    freeze = nil,
    fullbright = nil,
    noShadow = nil,
    clearSky = nil,
    clearParticles = nil,
    firstPerson = nil,
    hitbox = nil,
    noRecoil = nil,
    noSpread = nil,
    autoClick = nil,
    invisible = nil,
    antiVoid = nil,
    antiFling = nil,
    float = nil,
    noHats = nil,
    animSpeed = nil,
    freezeAnims = nil,
    headSize = nil,
    xray = nil,
    partEsp = nil,
    noBillboard = nil,
    noLight = nil,
    hideGuis = nil,
    watchChat = nil,
    staffWatch = nil,
    spam = nil,
    freecam = nil,
    spectate = nil,
    spin = nil,
}

-- ── 角色 ────────────────────────────────────────────────────────────
local tabChar = hub:Tab("角色", "🧍")
local secSpeed = tabChar:Section("速度")

secSpeed:Slider({
    Text = "行走速度 WalkSpeed", Min = 16, Max = 500, Default = RT.walkspeed, NoInit = true,
    Callback = function(v) F.SetWalkSpeed(v) end,
})

secSpeed:Slider({
    Text = "跳跃力 JumpPower", Min = 50, Max = 600, Default = RT.jumpPower,
    Callback = function(v) F.SetJumpPower(v) end,
})

secSpeed:Toggle({
    Text = "疾跑（TranslateBy，不进 WalkSpeed）", Default = false,
    Callback = function(on)
        if on then
            live.sprint = F.Sprint(RT.walkspeed * 1.8)
        elseif live.sprint then
            live.sprint.Stop()
            live.sprint = nil
        end
    end,
})

local multOn = false
local multVal = 2

secSpeed:Toggle({
    Text = "速度倍率（只放大水平速度，保留重力）", Default = false,
    Callback = function(on)
        multOn = on
        if live.mult then
            live.mult.Stop()
            live.mult = nil
        end
        if on then live.mult = F.SpeedMultiplier(multVal) end
    end,
})

secSpeed:Slider({
    Text = "倍率", Min = 1, Max = 10, Default = 2, Round = 0.5,
    Callback = function(v)
        multVal = v
        if multOn then
            if live.mult then live.mult.Stop() end
            live.mult = F.SpeedMultiplier(v)
        end
    end,
})

local secBody = tabChar:Section("身体")

secBody:Toggle({
    Text = "穿墙 Noclip", Default = false,
    Callback = function(on)
        if on then
            live.noclip = F.Noclip()
        elseif live.noclip then
            live.noclip.Stop()
            live.noclip = nil
        end
    end,
})

secBody:Toggle({
    Text = "无限跳", Default = false,
    Callback = function(on)
        if on then
            live.infJump = F.InfiniteJump()
        elseif live.infJump then
            live.infJump.Stop()
            live.infJump = nil
        end
    end,
})

secBody:Toggle({
    Text = "无敌（循环补血）", Default = false,
    Callback = function(on)
        if on then
            live.god = F.GodMode()
        elseif live.god then
            live.god.Stop()
            live.god = nil
        end
    end,
})

secBody:Toggle({
    Text = "防摔（下坠速度限制）", Default = false,
    Callback = function(on)
        if on then
            live.antiFall = F.AntiFall()
        elseif live.antiFall then
            live.antiFall.Stop()
            live.antiFall = nil
        end
    end,
})

secBody:Toggle({
    Text = "冻结（锚定位置）", Default = false,
    Callback = function(on)
        if on then
            live.freeze = F.Freeze()
        elseif live.freeze then
            live.freeze.Stop()
            live.freeze = nil
        end
    end,
})

secBody:Toggle({
    Text = "防 AFK 掉线", Default = false,
    Callback = function(on)
        if on then
            live.afk = F.AntiAfk()
        elseif live.afk then
            live.afk.Stop()
            live.afk = nil
        end
    end,
})

local bodyOn = false
local bodyScale = 1
local bodyHandle = nil

secBody:Toggle({
    Text = "应用体型缩放", Default = false,
    Callback = function(on)
        bodyOn = on
        if bodyHandle then
            bodyHandle.Stop()
            bodyHandle = nil
        end
        if on then bodyHandle = F.ScaleBody(bodyScale) end
    end,
})

secBody:Slider({
    Text = "体型倍率", Min = 0.5, Max = 3, Default = 1, Round = 0.1,
    Callback = function(v)
        bodyScale = v
        if bodyOn then
            if bodyHandle then bodyHandle.Stop() end
            bodyHandle = F.ScaleBody(v)
        end
    end,
})

secBody:Button({
    Text = "重生（清空角色）",
    Callback = function()
        F.Respawn()
        hub:Notify("已请求重生", 2, false)
    end,
})

local secEnv = tabChar:Section("环境")

secEnv:Toggle({
    Text = "夜视（提亮 + 正午）", Default = false,
    Callback = function(on)
        if on then
            live.night = F.NightVision()
        elseif live.night then
            live.night.Stop()
            live.night = nil
        end
    end,
})

secEnv:Toggle({
    Text = "去雾", Default = false,
    Callback = function(on)
        if on then
            live.fog = F.NoFog()
        elseif live.fog then
            live.fog.Stop()
            live.fog = nil
        end
    end,
})

local secStealth = tabChar:Section("隐身与稳定")

secStealth:Toggle({
    Text = "隐身（角色透明）", Default = false,
    Callback = function(on)
        if on then
            live.invisible = F.Invisible()
        elseif live.invisible then
            live.invisible.Stop()
            live.invisible = nil
        end
    end,
})

secStealth:Toggle({
    Text = "防虚空（掉下去自动拉回）", Default = false,
    Callback = function(on)
        if on then
            live.antiVoid = F.AntiVoid()
        elseif live.antiVoid then
            live.antiVoid.Stop()
            live.antiVoid = nil
        end
    end,
})

secStealth:Toggle({
    Text = "防甩飞（清角速度 + 限速）", Default = false,
    Callback = function(on)
        if on then
            live.antiFling = F.AntiFling()
        elseif live.antiFling then
            live.antiFling.Stop()
            live.antiFling = nil
        end
    end,
})

secStealth:Toggle({
    Text = "漂浮（锁当前高度）", Default = false,
    Callback = function(on)
        if on then
            live.float = F.Float()
        elseif live.float then
            live.float.Stop()
            live.float = nil
        end
    end,
})

secStealth:Toggle({
    Text = "去帽子 / 配饰", Default = false,
    Callback = function(on)
        if on then
            live.noHats = F.NoHats()
        elseif live.noHats then
            live.noHats.Stop()
            live.noHats = nil
        end
    end,
})

secStealth:Button({
    Text = "清空速度（脱困）",
    Callback = function()
        if F.BreakVelocity() then
            hub:Notify("速度已清零", 1.8, true)
        end
    end,
})

local secAnim = tabChar:Section("动画")

local animSpeedVal = 1

secAnim:Slider({
    Text = "动画速度", Min = 0, Max = 5, Default = 1, Round = 0.1,
    Callback = function(v) animSpeedVal = v end,
})

secAnim:Toggle({
    Text = "应用动画速度", Default = false,
    Callback = function(on)
        if on then
            live.animSpeed = F.AnimSpeed(animSpeedVal)
        elseif live.animSpeed then
            live.animSpeed.Stop()
            live.animSpeed = nil
        end
    end,
})

secAnim:Toggle({
    Text = "冻结动画（定格姿势）", Default = false,
    Callback = function(on)
        if on then
            live.freezeAnims = F.FreezeAnims()
        elseif live.freezeAnims then
            live.freezeAnims.Stop()
            live.freezeAnims = nil
        end
    end,
})

local secSize = tabChar:Section("尺寸")

local headScaleVal = 1

secSize:Slider({
    Text = "头部大小倍率", Min = 0.5, Max = 5, Default = 1, Round = 0.1,
    Callback = function(v) headScaleVal = v end,
})

secSize:Toggle({
    Text = "应用头部大小", Default = false,
    Callback = function(on)
        if on then
            live.headSize = F.HeadSize(headScaleVal)
        elseif live.headSize then
            live.headSize.Stop()
            live.headSize = nil
        end
    end,
})

secSize:Slider({
    Text = "髋部高度 HipHeight", Min = 0, Max = 10, Default = 2, Round = 0.1,
    Callback = function(v) F.HipHeight(v) end,
})

-- ── 游戏（自动检测）──────────────────────────────────────────────────
local gameListGui = mk("ScreenGui", {
    Name = "HubAllGames",
    ResetOnSpawn = false,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    DisplayOrder = 102,
    IgnoreGuiInset = true,
    Enabled = false,
}, PG)

local function buildGameList()
    local vp = (cam() and cam().ViewportSize) or Vector2.new(1920, 1080)
    local w, h = 520, math.min(560, vp.Y - 120)

    local panel = mk("Frame", {
        Name = "GamePanel",
        Size = UDim2.fromOffset(w, h),
        Position = UDim2.fromOffset(math.floor((vp.X - w) / 2), math.floor((vp.Y - h) / 2)),
        BackgroundColor3 = T.Panel,
        BackgroundTransparency = 0.08,
        BorderSizePixel = 0,
        ClipsDescendants = true,
    }, gameListGui)
    round(panel, 16)
    stroke(panel, T.Accent, 1, 0.35)
    mk("UIGradient", {
        Color = ColorSequence.new(Color3.fromRGB(20, 36, 48), T.Panel),
        Rotation = 90,
    }, panel)

    mk("TextLabel", {
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(18, 14),
        Size = UDim2.new(1, -80, 0, 22),
        Font = Enum.Font.GothamBold,
        TextSize = 15,
        TextColor3 = T.Text,
        TextXAlignment = Enum.TextXAlignment.Left,
        Text = "支持的游戏",
        ZIndex = 3,
    }, panel)
    mk("TextLabel", {
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(19, 38),
        Size = UDim2.new(1, -90, 0, 16),
        Font = Enum.Font.Gotham,
        TextSize = 9,
        TextColor3 = T.Dim,
        TextXAlignment = Enum.TextXAlignment.Left,
        Text = string.format("当前 PlaceId %d · %s", game.PlaceId, tostring(game.Name)),
        ZIndex = 3,
    }, panel)

    local closeBtn = mk("TextButton", {
        Size = UDim2.fromOffset(28, 28),
        Position = UDim2.new(1, -40, 0, 14),
        BackgroundColor3 = Color3.fromRGB(44, 31, 44),
        BorderSizePixel = 0,
        AutoButtonColor = false,
        Font = Enum.Font.GothamBold,
        Text = "×",
        TextSize = 16,
        TextColor3 = Color3.fromRGB(255, 157, 173),
        ZIndex = 4,
    }, panel)
    round(closeBtn, 9)
    closeBtn.MouseButton1Click:Connect(function() gameListGui.Enabled = false end)

    local list = mk("ScrollingFrame", {
        Position = UDim2.fromOffset(14, 66),
        Size = UDim2.new(1, -28, 1, -80),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 3,
        ScrollBarImageColor3 = T.Accent,
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ZIndex = 3,
    }, panel)
    mk("UIListLayout", {
        Padding = UDim.new(0, 7),
        SortOrder = Enum.SortOrder.LayoutOrder,
    }, list)

    for i, g in ipairs(GAMES) do
        local isCurrent = g.id and g.id == game.PlaceId
        local byName = false
        if not isCurrent and g.keyword then
            byName = tostring(game.Name):lower():find(g.keyword, 1, true) ~= nil
        end

        local card = mk("Frame", {
            Size = UDim2.new(1, -6, 0, 74),
            BackgroundColor3 = (isCurrent or byName) and Color3.fromRGB(19, 42, 45) or T.Row,
            BorderSizePixel = 0,
            LayoutOrder = i,
            ZIndex = 4,
        }, list)
        round(card, 11)
        stroke(card, (isCurrent or byName) and T.Accent or T.Line, 1, (isCurrent or byName) and 0.35 or 0.7)

        mk("TextLabel", {
            BackgroundTransparency = 1,
            Position = UDim2.fromOffset(12, 9),
            Size = UDim2.new(1, -110, 0, 17),
            Font = Enum.Font.GothamBold,
            TextSize = 11,
            TextColor3 = T.Text,
            TextXAlignment = Enum.TextXAlignment.Left,
            Text = g.name,
            ZIndex = 5,
        }, card)
        mk("TextLabel", {
            BackgroundTransparency = 1,
            Position = UDim2.fromOffset(12, 28),
            Size = UDim2.new(1, -110, 0, 14),
            Font = Enum.Font.Gotham,
            TextSize = 8,
            TextColor3 = T.Dim,
            TextXAlignment = Enum.TextXAlignment.Left,
            Text = (g.id and ("PlaceId " .. g.id) or "按名称匹配") .. " · " .. g.en,
            ZIndex = 5,
        }, card)
        mk("TextLabel", {
            BackgroundTransparency = 1,
            Position = UDim2.fromOffset(12, 46),
            Size = UDim2.new(1, -110, 0, 20),
            Font = Enum.Font.Gotham,
            TextSize = 8,
            TextColor3 = T.Dim,
            TextWrapped = true,
            TextXAlignment = Enum.TextXAlignment.Left,
            Text = g.note,
            ZIndex = 5,
        }, card)

        local badgeText = isCurrent and "当前游戏" or (byName and "名称命中" or g.tag)
        local badgeColor = (isCurrent or byName) and T.Accent or T.Dim
        local badge = mk("TextLabel", {
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.new(1, -10, 0, 10),
            Size = UDim2.fromOffset(80, 20),
            BackgroundColor3 = (isCurrent or byName) and Color3.fromRGB(23, 52, 53) or T.Card,
            BorderSizePixel = 0,
            Font = Enum.Font.GothamBold,
            TextSize = 8,
            TextColor3 = badgeColor,
            Text = badgeText,
            ZIndex = 5,
        }, card)
        round(badge, 7)
    end
end

buildGameList()

local detectedGame, detectReason = detectGame()

local tabGame = hub:Tab("游戏", "🎮")
local secGame = tabGame:Section(detectedGame and (detectedGame.name .. " · 已适配") or "未检测到已适配游戏")

if detectedGame then
    secGame:Label(string.format("检测依据：%s　｜　%s", detectReason, detectedGame.note))
    local gameLive = {}
    detectedGame.build(tabGame:Section("专属功能"), gameLive)
else
    secGame:Label(string.format("当前 PlaceId %d（%s）不在适配表里，通用功能照常可用。",
        game.PlaceId, tostring(game.Name)))
    secGame:Label("想找别的游戏？点下面的按钮看支持列表，或在列表里核对 PlaceId。")
end

secGame:Button({
    Text = "查看支持的游戏列表",
    Callback = function()
        gameListGui.Enabled = true
        hub:Notify("已打开游戏列表", 2, true)
    end,
})

-- ── 移动 ────────────────────────────────────────────────────────────
local tabMove = hub:Tab("移动", "✈")
local secFly = tabMove:Section("飞行")

secFly:Toggle({
    Text = "飞行（BodyVelocity 老派）", Default = false,
    Callback = function(on)
        if on then
            if live.flyAlign then
                live.flyAlign.Stop()
                live.flyAlign = nil
                for _, s in ipairs(Switches) do
                    if s.name == "飞行（AlignPosition 顺滑）" then s.ctl.Set(false) end
                end
            end
            if live.fly then return end
            live.fly = F.Fly(RT.flySpeed)
            if not live.fly then
                for _, s in ipairs(Switches) do
                    if s.name == "飞行（BodyVelocity 老派）" then s.ctl.Set(false) end
                end
            end
        elseif live.fly then
            live.fly.Stop()
            live.fly = nil
        end
    end,
})

secFly:Toggle({
    Text = "飞行（AlignPosition 顺滑）", Default = false,
    Callback = function(on)
        if on then
            if live.fly then
                live.fly.Stop()
                live.fly = nil
                for _, s in ipairs(Switches) do
                    if s.name == "飞行（BodyVelocity 老派）" then s.ctl.Set(false) end
                end
            end
            if live.flyAlign then return end
            live.flyAlign = F.FlyAlign(RT.flySpeed)
            if not live.flyAlign then
                for _, s in ipairs(Switches) do
                    if s.name == "飞行（AlignPosition 顺滑）" then s.ctl.Set(false) end
                end
            end
        elseif live.flyAlign then
            live.flyAlign.Stop()
            live.flyAlign = nil
        end
    end,
})

secFly:Slider({
    Text = "飞行速度", Min = 10, Max = 500, Default = RT.flySpeed,
    Callback = function(v)
        RT.flySpeed = v
        if live.fly then live.fly.SetSpeed(v) end
        if live.flyAlign then live.flyAlign.SetSpeed(v) end
    end,
})

secFly:Label("飞行中：WASD 平移，空格上升，左 Ctrl 下降")

local secTp = tabMove:Section("传送")
local tpPos = { x = 0, y = 0, z = 0 }

secTp:Slider({
    Text = "目标 X", Min = -4096, Max = 4096, Default = 0,
    Callback = function(v) tpPos.x = v end,
})
secTp:Slider({
    Text = "目标 Y", Min = -1024, Max = 4096, Default = 0,
    Callback = function(v) tpPos.y = v end,
})
secTp:Slider({
    Text = "目标 Z", Min = -4096, Max = 4096, Default = 0,
    Callback = function(v) tpPos.z = v end,
})

local tpSmooth = true
secTp:Toggle({
    Text = "分步传送（每步 26 studs，穿位移校验）", Default = true,
    Callback = function(on) tpSmooth = on end,
})

local function doTeleport(pos, label)
    if not pos then
        hub:Notify("没找到可用落点", 2, false)
        return
    end
    if tpSmooth then
        F.TeleportSmooth(pos)
    else
        F.Teleport(pos)
    end
    hub:Notify(string.format("%s → %d, %d, %d", label or "已传送",
        math.floor(pos.X), math.floor(pos.Y), math.floor(pos.Z)), 2.2, true)
end

secTp:Button({
    Text = "传送到上面三个坐标",
    Callback = function()
        doTeleport(Vector3.new(tpPos.x, tpPos.y, tpPos.z), "坐标传送")
    end,
})

secTp:Button({
    Text = "传送到鼠标指向的地面",
    Callback = function()
        local c = cam()
        if not c then return end
        local m = UIS:GetMouseLocation()
        local ray = c:ViewportPointToRay(m.X, m.Y)
        local hit = Workspace:Raycast(ray.Origin, ray.Direction * 5000, rayParams())
        local pos = hit and hit.Position or (ray.Origin + ray.Direction * 200)
        doTeleport(pos + Vector3.new(0, 3, 0), "鼠标传送")
    end,
})

secTp:Button({
    Text = "传送到最近玩家",
    Callback = function() doTeleport(nearestPlayerPoint(), "最近玩家") end,
})

secTp:Button({
    Text = "传送到随机玩家",
    Callback = function() doTeleport(F.TeleportRandomPlayer(), "随机玩家") end,
})

secTp:Button({
    Text = "传送回出生点",
    Callback = function()
        if not F.TeleportSpawn() then hub:Notify("没找到 SpawnLocation", 2, false) end
    end,
})

secTp:Button({
    Text = "垂直上升 50 studs",
    Callback = function() F.Vertical(50) end,
})

secTp:Button({
    Text = "垂直下降 50 studs",
    Callback = function() F.Vertical(-50) end,
})

local wallTpDistance = 30

secTp:Slider({
    Text = "穿墙传送距离（studs）", Min = 5, Max = 300, Default = 30,
    Callback = function(v) wallTpDistance = v end,
})

secTp:Button({
    Text = "穿墙传送（沿视角）",
    Callback = function()
        if F.WallTp(wallTpDistance) then
            hub:Notify(string.format("已穿墙 %d studs", wallTpDistance), 1.8, true)
        else
            hub:Notify("没有角色或视角无效", 2, false)
        end
    end,
})

local secCam = tabMove:Section("相机")

secCam:Slider({
    Text = "相机 FOV", Min = 30, Max = 140, Default = 70,
    Callback = function(v) F.SetFov(v) end,
})

secCam:Slider({
    Text = "最大缩放距离", Min = 0, Max = 400, Default = 128,
    Callback = function(v) F.CamDistance(v) end,
})

secCam:Toggle({
    Text = "自由相机（WASD + 空格/Ctrl，Shift 加速）", Default = false,
    Callback = function(on)
        if on then
            live.freecam = F.Freecam(60)
        elseif live.freecam then
            live.freecam.Stop()
            live.freecam = nil
        end
    end,
})

local spectateTarget = nil

local spectateDropdown = secCam:Dropdown({
    Text = "观战目标", Values = { "—" }, Default = "—",
    Callback = function(v) spectateTarget = v end,
})

secCam:Button({
    Text = "刷新观战列表",
    Callback = function()
        local names = { "—" }
        for _, pl in ipairs(Players:GetPlayers()) do
            if pl ~= LP then table.insert(names, pl.Name) end
        end
        spectateDropdown.Refresh(names, true)
        hub:Notify(string.format("共 %d 名可观战玩家", #names - 1), 2, true)
    end,
})

secCam:Button({
    Text = "开始观战选中玩家",
    Callback = function()
        local target = spectateTarget and Players:FindFirstChild(spectateTarget)
        if not target then
            hub:Notify("先选一个玩家（观战列表）", 2.2, false)
            return
        end
        if live.spectate then live.spectate.Stop() end
        live.spectate = F.Spectate(target)
        hub:Notify("正在观战 " .. target.Name, 2, true)
    end,
})

secCam:Button({
    Text = "停止观战",
    Callback = function()
        if live.spectate then
            live.spectate.Stop()
            live.spectate = nil
            hub:Notify("已停止观战", 1.6, false)
        end
    end,
})

local secBody2 = tabMove:Section("姿态")

local spinSpeed = 10

secBody2:Toggle({
    Text = "自转（BodyAngularVelocity）", Default = false,
    Callback = function(on)
        if on then
            live.spin = F.Spin(spinSpeed)
        elseif live.spin then
            live.spin.Stop()
            live.spin = nil
        end
    end,
})

secBody2:Slider({
    Text = "自转速度", Min = 1, Max = 60, Default = 10,
    Callback = function(v)
        spinSpeed = v
        if live.spin then
            live.spin.Stop()
            live.spin = F.Spin(v)
        end
    end,
})

-- ── 视觉 ────────────────────────────────────────────────────────────
local tabVisual = hub:Tab("视觉", "◉")
local secEsp = tabVisual:Section("玩家 ESP")

secEsp:Toggle({
    Text = "轮廓（Highlight）", Default = false,
    Callback = function(on) ESP.outline = on end,
})

secEsp:Toggle({
    Text = "名字 / 距离 / 血量", Default = false,
    Callback = function(on) ESP.nameTag = on end,
})

secEsp:Toggle({
    Text = "屏幕方框（Box）", Default = false,
    Callback = function(on) ESP.boxOn = on end,
})

secEsp:Toggle({
    Text = "追踪线（Tracer）", Default = false,
    Callback = function(on) ESP.tracerOn = on end,
})

secEsp:Label("四档可同时开：轮廓最省性能，方框/追踪线每帧重算。")

local secLook = tabVisual:Section("画面")

secLook:Toggle({
    Text = "全亮 Fullbright", Default = false,
    Callback = function(on)
        if on then
            live.fullbright = F.Fullbright()
        elseif live.fullbright then
            live.fullbright.Stop()
            live.fullbright = nil
        end
    end,
})

secLook:Toggle({
    Text = "去阴影", Default = false,
    Callback = function(on)
        if on then
            live.noShadow = F.NoShadow()
        elseif live.noShadow then
            live.noShadow.Stop()
            live.noShadow = nil
        end
    end,
})

secLook:Toggle({
    Text = "清除天空盒", Default = false,
    Callback = function(on)
        if on then
            live.clearSky = F.ClearSky()
        elseif live.clearSky then
            live.clearSky.Stop()
            live.clearSky = nil
        end
    end,
})

secLook:Toggle({
    Text = "清除粒子 / 烟雾 / 火焰", Default = false,
    Callback = function(on)
        if on then
            live.clearParticles = F.ClearParticles()
        elseif live.clearParticles then
            live.clearParticles.Stop()
            live.clearParticles = nil
        end
    end,
})

secLook:Toggle({
    Text = "锁定第一人称", Default = false,
    Callback = function(on)
        if on then
            live.firstPerson = F.FirstPerson()
        elseif live.firstPerson then
            live.firstPerson.Stop()
            live.firstPerson = nil
        end
    end,
})

local secCross = tabVisual:Section("准心")

secCross:Toggle({
    Text = "显示瞄准 FOV 圆环", Default = true,
    Callback = function(on)
        Aim.cfg.showFov = on
        updateFovRing()
    end,
})

local secXray = tabVisual:Section("穿透视野")

secXray:Toggle({
    Text = "X 光（地图部件半透明）", Default = false,
    Callback = function(on)
        if on then
            live.xray = F.XRay()
        elseif live.xray then
            live.xray.Stop()
            live.xray = nil
        end
    end,
})

local partEspKeyword = "chest"

secXray:Toggle({
    Text = "部件 ESP（按名字高亮）", Default = false,
    Callback = function(on)
        if on then
            live.partEsp = F.PartESP(partEspKeyword)
        elseif live.partEsp then
            live.partEsp.Stop()
            live.partEsp = nil
        end
    end,
})

secXray:Dropdown({
    Text = "高亮目标", Values = { "chest", "button", "door", "coin", "gem", "orb", "spawn" },
    Default = "chest",
    Callback = function(v) partEspKeyword = v end,
})

local secClean = tabVisual:Section("去干扰")

secClean:Toggle({
    Text = "隐藏所有 BillboardGui", Default = false,
    Callback = function(on)
        if on then
            live.noBillboard = F.NoBillboard()
        elseif live.noBillboard then
            live.noBillboard.Stop()
            live.noBillboard = nil
        end
    end,
})

secClean:Toggle({
    Text = "关闭所有光源", Default = false,
    Callback = function(on)
        if on then
            live.noLight = F.NoLight()
        elseif live.noLight then
            live.noLight.Stop()
            live.noLight = nil
        end
    end,
})

secClean:Button({
    Text = "恢复默认光照",
    Callback = function()
        F.RestoreLighting()
        hub:Notify("光照已恢复", 1.8, true)
    end,
})

-- ── 战斗 ────────────────────────────────────────────────────────────
local tabCombat = hub:Tab("战斗", "◎")
local secAim = tabCombat:Section("自动瞄准")

secAim:Toggle({
    Text = "开启自动瞄准", Default = false,
    Callback = function(on)
        if on then
            Aim.Start({ mode = RT.aimMode, part = RT.aimPart, fov = RT.aimFov })
        else
            Aim.Stop()
        end
    end,
})

secAim:Dropdown({
    Text = "工作模式", Values = { "silent", "camera", "mouse" }, Default = RT.aimMode,
    Callback = function(v)
        RT.aimMode = v
        Aim.Set({ mode = v })
        if v == "silent" and Aim.enabled then
            local ok = installSilent()
            if not ok then
                Aim.Set({ mode = "camera" })
                hub:Notify(Aim._degraded or "silent 不可用，已切 camera", 4, false)
            end
        end
    end,
})

secAim:Dropdown({
    Text = "瞄准部位", Values = { "Head", "HumanoidRootPart", "UpperTorso", "Torso" }, Default = RT.aimPart,
    Callback = function(v) RT.aimPart = v; Aim.Set({ part = v }) end,
})

secAim:Slider({
    Text = "FOV 半径（像素）", Min = 20, Max = 800, Default = RT.aimFov,
    Callback = function(v) RT.aimFov = v; Aim.Set({ fov = v }) end,
})

secAim:Slider({
    Text = "最大距离（studs）", Min = 50, Max = 3000, Default = 600,
    Callback = function(v) Aim.Set({ maxDist = v }) end,
})

secAim:Slider({
    Text = "提前量（秒）", Min = 0, Max = 0.5, Default = 0.12, Round = 0.01,
    Callback = function(v) Aim.Set({ prediction = v }) end,
})

secAim:Slider({
    Text = "跟随柔和度（camera 模式）", Min = 0, Max = 0.95, Default = 0.25, Round = 0.05,
    Callback = function(v) Aim.Set({ smooth = v }) end,
})

secAim:Toggle({
    Text = "隔墙不锁（射线可见检查）", Default = true,
    Callback = function(on) Aim.Set({ wallCheck = on, visibleOnly = on }) end,
})

secAim:Toggle({
    Text = "不锁队友", Default = true,
    Callback = function(on) Aim.Set({ teamCheck = on }) end,
})

local secHit = tabCombat:Section("命中与弹道")

secHit:Toggle({
    Text = "命中盒放大（目标碰撞体 ×2）", Default = false,
    Callback = function(on)
        if on then
            live.hitbox = F.Hitbox(2)
        elseif live.hitbox then
            live.hitbox.Stop()
            live.hitbox = nil
        end
    end,
})

secHit:Toggle({
    Text = "视角锁定（相机朝向钉死）", Default = false,
    Callback = function(on)
        if on then
            live.noRecoil = F.LockView()
        elseif live.noRecoil then
            live.noRecoil.Stop()
            live.noRecoil = nil
        end
    end,
})

secHit:Toggle({
    Text = "无扩散（改手上工具属性）", Default = false,
    Callback = function(on)
        if on then
            live.noSpread = F.NoSpread()
        elseif live.noSpread then
            live.noSpread.Stop()
            live.noSpread = nil
        end
    end,
})

local clickInterval = 0.05
secHit:Toggle({
    Text = "自动点击（左键连点）", Default = false,
    Callback = function(on)
        if on then
            live.autoClick = F.AutoClick(clickInterval)
        elseif live.autoClick then
            live.autoClick.Stop()
            live.autoClick = nil
        end
    end,
})

secHit:Slider({
    Text = "连点间隔（秒）", Min = 0.01, Max = 0.5, Default = 0.05, Round = 0.01,
    Callback = function(v)
        clickInterval = v
        if live.autoClick then
            live.autoClick.Stop()
            live.autoClick = F.AutoClick(v)
        end
    end,
})

secHit:Label("silent 只改 mouse.Hit/UnitRay；相机射线弹道用 InstallCameraRayHook()；")
secHit:Label("服务器弹道用 InstallRemoteHook(remote)。")

-- ── 世界 ────────────────────────────────────────────────────────────
local tabWorld = hub:Tab("世界", "🌍")
local secWorld = tabWorld:Section("环境参数")

secWorld:Slider({
    Text = "时间（ClockTime）", Min = 0, Max = 24, Default = RT.clockTime, Round = 0.5,
    Callback = function(v) RT.clockTime = v; F.SetTime(v) end,
})

secWorld:Slider({
    Text = "重力（Gravity）", Min = 0, Max = 500, Default = RT.gravity,
    Callback = function(v) RT.gravity = v; F.SetGravity(v) end,
})

secWorld:Slider({
    Text = "亮度（Brightness）", Min = 0, Max = 5, Default = 1, Round = 0.1,
    Callback = function(v) F.SetBrightness(v) end,
})

secWorld:Button({
    Text = "恢复默认重力 196.2",
    Callback = function() RT.gravity = 196.2; F.SetGravity(196.2) end,
})

local secServer = tabWorld:Section("服务器")

local serverInfoLabel = secServer:Label("读取中…")
task.defer(function()
    pcall(function() serverInfoLabel.Text = F.ServerInfo() end)
end)

secServer:Button({
    Text = "刷新服务器信息",
    Callback = function()
        serverInfoLabel.Text = F.ServerInfo()
        hub:Notify("已刷新", 1.6, true)
    end,
})

secServer:Button({
    Text = "复制 JobId 到剪贴板",
    Callback = function()
        pcall(function() setclipboard(tostring(game.JobId)) end)
        hub:Notify("JobId 已复制", 2, true)
    end,
})

-- ── 工具 ────────────────────────────────────────────────────────────
local tabUtil = hub:Tab("工具", "🛠")
local secChat = tabUtil:Section("聊天")

secChat:Button({
    Text = "发送：gg",
    Callback = function() F.Chat("gg") end,
})
secChat:Button({
    Text = "发送：hello",
    Callback = function() F.Chat("hello") end,
})

local secPlayer = tabUtil:Section("玩家")

local playerNames = {}
local playerDropdown = secPlayer:Dropdown({
    Text = "选择玩家", Values = playerNames, Default = "—",
    Callback = function() end,
})

secPlayer:Button({
    Text = "刷新玩家列表",
    Callback = function()
        local names = {}
        for _, pl in ipairs(Players:GetPlayers()) do
            if pl ~= LP then table.insert(names, pl.Name) end
        end
        table.insert(names, 1, "—")
        playerDropdown.Refresh(names, true)
        hub:Notify(string.format("共 %d 名其他玩家", #names - 1), 2, true)
    end,
})

secPlayer:Button({
    Text = "传送到选中的玩家",
    Callback = function()
        local name = playerDropdown.Get()
        local target = Players:FindFirstChild(name)
        if target and target.Character then
            local root = target.Character:FindFirstChild("HumanoidRootPart")
            if root then doTeleport(root.Position + Vector3.new(0, 4, 0), target.Name) end
        else
            hub:Notify("先刷新列表并选中一个玩家", 2.2, false)
        end
    end,
})

local secServer2 = tabUtil:Section("服务器操作")

secServer2:Button({
    Text = "重新加入当前服务器",
    Callback = function()
        hub:Notify("正在重进…", 2, true)
        task.delay(0.6, F.Rejoin)
    end,
})

secServer2:Button({
    Text = "跳转到同游戏其他服务器",
    Callback = function()
        hub:Notify("正在寻找服务器…", 2, true)
        task.delay(0.6, F.ServerHop)
    end,
})

local secCfgQuick = tabUtil:Section("快捷操作")

secCfgQuick:Button({
    Text = "一键关闭全部功能（F2）",
    Callback = function()
        for _, s in ipairs(Switches) do
            pcall(function() s.ctl.Set(false) end)
        end
        hub:Notify("全部功能已关闭", 2, false)
    end,
})

secCfgQuick:Button({
    Text = "保存配置（F3）",
    Callback = function() saveCfgRef() end,
})

local secInteract = tabUtil:Section("交互触发")

secInteract:Button({
    Text = "触发附近 ClickDetector（60 studs）",
    Callback = function()
        local n = F.FireClickDetectors()
        hub:Notify(string.format("触发了 %d 个点击器", n), 2, n > 0)
    end,
})

secInteract:Button({
    Text = "触发附近 ProximityPrompt",
    Callback = function()
        local n = F.FireProximityPrompts()
        hub:Notify(string.format("触发了 %d 个提示", n), 2, n > 0)
    end,
})

local secTools = tabUtil:Section("工具")

secTools:Button({
    Text = "丢下所有工具",
    Callback = function()
        local n = F.DropTools()
        hub:Notify(string.format("丢下 %d 个工具", n), 2, n > 0)
    end,
})

secTools:Button({
    Text = "装备背包里的工具",
    Callback = function()
        local n = F.EquipTools()
        hub:Notify(string.format("装备 %d 个工具", n), 2, n > 0)
    end,
})

secTools:Toggle({
    Text = "隐藏游戏内其他 GUI", Default = false,
    Callback = function(on)
        if on then
            live.hideGuis = F.HideGuis()
        elseif live.hideGuis then
            live.hideGuis.Stop()
            live.hideGuis = nil
        end
    end,
})

local secLog = tabUtil:Section("监控")

local logLabel = secLog:Label("（暂无记录）")

secLog:Toggle({
    Text = "开始记录聊天 / 进出", Default = false,
    Callback = function(on)
        if on then
            live.watchChat = F.WatchChat()
        elseif live.watchChat then
            live.watchChat.Stop()
            live.watchChat = nil
        end
    end,
})

secLog:Button({
    Text = "刷新记录（最近 12 条）",
    Callback = function()
        logLabel.Text = F.ChatLogText(12)
        hub:Notify("记录已刷新", 1.6, true)
    end,
})

secLog:Toggle({
    Text = "管理员监控（名字含 admin/mod/staff）", Default = false,
    Callback = function(on)
        if on then
            live.staffWatch = F.StaffWatch()
        elseif live.staffWatch then
            live.staffWatch.Stop()
            live.staffWatch = nil
        end
    end,
})

local secSpam = tabUtil:Section("刷屏")

local spamMsg = "gg"
local spamTimes = 5
local spamInterval = 1

secSpam:Dropdown({
    Text = "消息", Values = { "gg", "hello", "ez", "lag", "nice" }, Default = "gg",
    Callback = function(v) spamMsg = v end,
})

secSpam:Slider({
    Text = "次数", Min = 1, Max = 30, Default = 5,
    Callback = function(v) spamTimes = v end,
})

secSpam:Slider({
    Text = "间隔（秒）", Min = 0.5, Max = 5, Default = 1, Round = 0.5,
    Callback = function(v) spamInterval = v end,
})

secSpam:Button({
    Text = "开始刷屏",
    Callback = function()
        live.spam = F.Spam(spamMsg, spamInterval, spamTimes)
        hub:Notify(string.format("开始刷 %d 条", spamTimes), 2, true)
    end,
})

secSpam:Button({
    Text = "停止刷屏",
    Callback = function()
        if live.spam then
            live.spam.Stop()
            live.spam = nil
            hub:Notify("已停止", 1.6, false)
        end
    end,
})

-- ── 信息 ────────────────────────────────────────────────────────────
local tabInfo = hub:Tab("信息", "ℹ")
local secAbout = tabInfo:Section("关于")
secAbout:Label("版本 v" .. VERSION .. " beta  —  零远程依赖")
secAbout:Label("F 面板开关   F2 一键关闭全部功能   F3 保存配置   每个开关可单独绑键")
secAbout:Label(string.format("当前游戏：%s（PlaceId %d）", tostring(game.Name), game.PlaceId))
secAbout:Label("检测结果：" .. (detectedGame and (detectedGame.name .. " · " .. detectReason) or "未适配，通用功能可用"))
secAbout:Button({
    Text = "打开支持的游戏列表",
    Callback = function() gameListGui.Enabled = true end,
})
secAbout:Label("卸载：getgenv().__Hub:Destroy()（会还原 hook 与约束）")

local secUi = tabInfo:Section("界面")

secUi:Slider({
    Text = "窗口宽度", Min = 460, Max = 1400, Default = math.floor(hub.win.Size.X.Offset),
    Callback = function(v)
        hub.applySize(v, hub.win.Size.Y.Offset)
    end,
})

secUi:Slider({
    Text = "窗口高度", Min = 340, Max = 1000, Default = math.floor(hub.win.Size.Y.Offset),
    Callback = function(v)
        hub.applySize(hub.win.Size.X.Offset, v)
    end,
})

secUi:Slider({
    Text = "界面缩放（UIScale）", Min = 0.7, Max = 1.4, Default = 1, Round = 0.05,
    Callback = function(v)
        if hub.winScale then hub.winScale.Scale = v end
    end,
})

secUi:Toggle({
    Text = "显示「已开启功能」Dock", Default = true,
    Callback = function(on)
        hub.settings.dock = on
        hub:UpdateActive()
    end,
})

secUi:Slider({
    Text = "Dock 最多显示条数", Min = 1, Max = 20, Default = 8,
    Callback = function(v)
        hub.settings.dockMax = v
        hub:UpdateActive()
    end,
})

secUi:Slider({
    Text = "Dock 宽度", Min = 160, Max = 420, Default = 224,
    Callback = function(v)
        hub.settings.dockWidth = v
        hub.ActiveDock.Size = UDim2.fromOffset(v, hub.ActiveDock.Size.Y.Offset)
        hub:UpdateActive()
    end,
})

secUi:Toggle({
    Text = "显示功能提示 Toast", Default = true,
    Callback = function(on)
        hub.settings.toast = on
        if on then hub:Notify("提示已开启", 1.8, true) end
    end,
})

secUi:Toggle({
    Text = "打开面板时强制鼠标可用", Default = true,
    Callback = function(on)
        hub.settings.forceMouse = on
    end,
})

secUi:Button({
    Text = "重置窗口尺寸 660×480",
    Callback = function()
        hub.applySize(660, 480)
        hub:Notify("窗口尺寸已重置", 1.8, true)
    end,
})

secUi:Label("右下角有拖拽把手，也可以直接拖它改大小。Dock 里每条右侧 ✕ 可以单独关掉该功能。")

local secCfg = tabInfo:Section("配置")

local function saveCfg()
    local data = {
        walkspeed = RT.walkspeed,
        jumpPower = RT.jumpPower,
        flySpeed = RT.flySpeed,
        aimMode = RT.aimMode,
        aimPart = RT.aimPart,
        aimFov = RT.aimFov,
        gravity = RT.gravity,
        clockTime = RT.clockTime,
    }
    local ok = pcall(function()
        if typeof(writefile) ~= "function" then error("no writefile") end
        writefile(SAVE_FILE, HttpService:JSONEncode(data))
    end)
    hub:Notify(ok and ("配置已保存到 " .. SAVE_FILE) or "当前 executor 不支持 writefile", 3)
end

saveCfgRef = saveCfg

secCfg:Button({ Text = "保存配置（F3）", Callback = saveCfg })
secCfg:Button({
    Text = "一键关闭全部功能（F2）",
    Callback = function()
        for _, s in ipairs(Switches) do
            pcall(function() s.ctl.Set(false) end)
        end
        hub:Notify("全部功能已关闭", 2)
    end,
})

-- ══════════════════════════════════════════════════════════════════════
-- 7. 快捷键 / 卸载 / 收尾
-- ══════════════════════════════════════════════════════════════════════
addConn(UIS.InputBegan:Connect(function(input, gp)
    if gp then return end
    if hub._bindingEntry then
        hub:BindKey(input.KeyCode)
        return
    end
    if input.KeyCode == Enum.KeyCode.F then
        hub:SetOpen()
        return
    elseif input.KeyCode == Enum.KeyCode.F2 then
        for _, s in ipairs(Switches) do
            pcall(function() s.ctl.Set(false) end)
        end
        hub:Notify("F2：全部功能已关闭", 2.2, false)
        return
    elseif input.KeyCode == Enum.KeyCode.F3 then
        saveCfg()
        return
    end

    for _, entry in ipairs(Bindings) do
        if entry.keyCode == input.KeyCode then
            if entry.kind == "toggle" and entry.ctl then
                entry.ctl.Set(not entry.ctl.Get())
            elseif entry.kind == "action" and entry.action then
                entry.action()
                hub:Notify("已执行 · " .. entry.name, 2.0, true)
            end
            return
        end
    end
end))

-- 角色重生：恢复速度、停飞行
addConn(LP.CharacterAdded:Connect(function(c)
    local hum = c:WaitForChild("Humanoid", 5)
    if hum then hum.WalkSpeed = RT.walkspeed end
    if live.fly then live.fly.Stop(); live.fly = nil end
    if live.flyAlign then live.flyAlign.Stop(); live.flyAlign = nil end
    for _, s in ipairs(Switches) do
        if s.name == "飞行（BodyVelocity 老派）" or s.name == "飞行（AlignPosition 顺滑）" then
            pcall(function() s.ctl.Set(false) end)
        end
    end
end))

function Hub:Destroy()
    -- 1. 停所有功能
    for i = #Cleanup.stops, 1, -1 do
        pcall(Cleanup.stops[i])
    end
    table.clear(Cleanup.stops)

    -- 2. 瞄准（含 hook 还原）
    pcall(Aim.Stop)

    -- 3. 断连接
    for _, c in ipairs(Cleanup.conns) do pcall(function() c:Disconnect() end) end
    table.clear(Cleanup.conns)

    -- 4. ESP 清理
    espClear()

    -- 5. 销毁窗口
    if self.shineTween then pcall(function() self.shineTween:Cancel() end) end
    if self.blur then self.blur:Destroy() end
    if self.gui then self.gui:Destroy() end
    if self.overlayGui then self.overlayGui:Destroy() end
    if gameListGui then gameListGui:Destroy() end
    if self.shadow then self.shadow:Destroy() end
    if getgenv().__Hub == self then getgenv().__Hub = nil end
    if getgenv().__HubAim == Aim then getgenv().__HubAim = nil end
    if getgenv().__HubCfg == RT then getgenv().__HubCfg = nil end

    print("[Hub-All] unloaded")
end

hub:UpdateActive()
hub:SetOpen(true)
hub:Notify("Liquid Glass · v" .. VERSION .. " 已就绪 · F 显隐", 3.4, true)
print("[Hub-All] loaded v" .. VERSION .. "  zero-dependency, 6 modules merged")
