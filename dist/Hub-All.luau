--[[
    Hub-All.luau  —  零依赖一体化脚本中心  v2.0
    ══════════════════════════════════════════════════════════════════════
    由 D:\ds4.1\gh\template\ 下六个模板合并而成（不是简单拼接，是重构）：

      hub-skeleton.luau  →  UI 层：Hub / Tab / Section，纯 Instance 搭建
      features.luau      →  功能层：速度三流派 / 穿墙 / 跳 / 飞 / ESP / 传送 / 无敌 / 环境 / AFK
      aimbot.luau        →  战斗层：silent / camera / mouse 三模式 + FOV 环 + RemoteHook
      noclip.luau        →  并入「常用」页，不再单独开 HUD 抢 F1
      walltunnel.luau    →  并入「穿透」页，统计从独立面板搬进 UI 行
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
      F1  显示 / 隐藏窗口
      F2  一键关闭全部功能（窗口保留）
      F3  保存当前配置（executor 支持 writefile 时）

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
local HttpService  = game:GetService("HttpService")
local Workspace    = workspace

local LP = Players.LocalPlayer
local PG = LP:WaitForChild("PlayerGui")

local VERSION  = "2.0"
local SAVE_FILE = "HubAll.json"

local function cam()
    return Workspace.CurrentCamera
end

local CFG = {
    Title    = "一体化脚本中心",
    Subtitle = "zero-dependency · v" .. VERSION,
    Footer   = "F1 显隐  |  F2 全部关闭  |  F3 保存配置",
    Theme = {
        Bg     = Color3.fromRGB(18, 19, 24),
        Panel  = Color3.fromRGB(24, 26, 32),
        Card   = Color3.fromRGB(30, 33, 40),
        Accent = Color3.fromRGB(110, 190, 255),
        Ok     = Color3.fromRGB(110, 240, 160),
        Warn   = Color3.fromRGB(255, 190, 110),
        Bad    = Color3.fromRGB(255, 120, 120),
        Text   = Color3.fromRGB(232, 236, 245),
        Dim    = Color3.fromRGB(140, 145, 158),
        Line   = Color3.fromRGB(48, 52, 62),
    },
    Size = UDim2.fromOffset(580, 420),
}

local T = CFG.Theme

-- 运行期配置（会被 F3 存档）
local RT = {
    walkspeed = 16,
    flySpeed  = 60,
    aimMode   = "silent",
    aimPart   = "Head",
    aimFov    = 220,
    tunDepth  = 6,
    tunSpread = 9,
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

-- 开关控件登记（给 F2 一键关闭用）
local Switches = {}

local function regSwitch(ctl, name)
    table.insert(Switches, { ctl = ctl, name = name })
    return ctl
end

-- ══════════════════════════════════════════════════════════════════════
-- 1. 基础工具
-- ══════════════════════════════════════════════════════════════════════
local function mk(class, props, parent)
    local o = Instance.new(class)
    for k, v in pairs(props or {}) do o[k] = v end
    if parent then o.Parent = parent end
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
    local self = setmetatable({ tabs = {}, switches = Switches }, Hub)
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
    }, gui)

    -- 初始位置一律用纯 Offset 表达，拖动时才能和 Position 自洽
    -- （AbsolutePosition 在本客户端比 Position 小 58px，混用会让拖动跳一下）
    local vp0 = (cam() and cam().ViewportSize) or Vector2.new(1920, 1080)
    local initX = math.max(0, vp0.X - size.X.Offset - 24)
    local initY = 60

    local win = mk("Frame", {
        Name = "Window",
        Size = size,
        -- 默认贴右上：面板居中/贴左上时，游戏里左键点击会误触开关和滑块
        Position = UDim2.fromOffset(initX, initY),
        BackgroundColor3 = T.Bg,
        BorderSizePixel = 0,
        ClipsDescendants = true,
    }, root)
    round(win, 10)
    stroke(win, T.Line, 1, 0.25)

    -- 标题栏
    local bar = mk("Frame", {
        Name = "Bar",
        Size = UDim2.new(1, 0, 0, 46),
        BackgroundColor3 = T.Panel,
        BorderSizePixel = 0,
    }, win)

    mk("TextLabel", {
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(16, 6),
        Size = UDim2.new(1, -90, 0, 18),
        Font = Enum.Font.GothamBold,
        TextSize = 14,
        TextColor3 = T.Text,
        TextXAlignment = Enum.TextXAlignment.Left,
        Text = title,
    }, bar)

    mk("TextLabel", {
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(16, 24),
        Size = UDim2.new(1, -90, 0, 14),
        Font = Enum.Font.Gotham,
        TextSize = 11,
        TextColor3 = T.Dim,
        TextXAlignment = Enum.TextXAlignment.Left,
        Text = subtitle,
    }, bar)

    mk("Frame", {
        Size = UDim2.new(1, 0, 0, 1),
        Position = UDim2.new(0, 0, 1, -1),
        BackgroundColor3 = T.Line,
        BorderSizePixel = 0,
    }, bar)

    local close = mk("TextButton", {
        Size = UDim2.fromOffset(26, 26),
        Position = UDim2.new(1, -36, 0, 10),
        BackgroundColor3 = Color3.fromRGB(52, 32, 36),
        BorderSizePixel = 0,
        Font = Enum.Font.GothamBold,
        Text = "×",
        TextSize = 16,
        TextColor3 = Color3.fromRGB(255, 180, 180),
        AutoButtonColor = false,
    }, bar)
    round(close, 6)
    close.MouseButton1Click:Connect(function() gui.Enabled = false end)

    -- 左侧页签栏
    local side = mk("Frame", {
        Name = "Side",
        Size = UDim2.new(0, 138, 1, -69),
        Position = UDim2.fromOffset(0, 46),
        BackgroundColor3 = T.Panel,
        BorderSizePixel = 0,
    }, win)

    local sideList = mk("ScrollingFrame", {
        Size = UDim2.new(1, 0, 1, -8),
        Position = UDim2.fromOffset(0, 4),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 2,
        ScrollBarImageColor3 = T.Line,
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
    }, side)
    mk("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, sideList)
    mk("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6) }, sideList)

    -- 右侧内容区
    local content = mk("Frame", {
        Name = "Content",
        Size = UDim2.new(1, -138, 1, -69),
        Position = UDim2.fromOffset(138, 46),
        BackgroundTransparency = 1,
    }, win)

    -- 底栏
    mk("TextLabel", {
        Size = UDim2.new(1, 0, 0, 22),
        Position = UDim2.new(0, 0, 1, -22),
        BackgroundColor3 = T.Panel,
        BorderSizePixel = 0,
        Font = Enum.Font.Gotham,
        TextSize = 11,
        TextColor3 = T.Dim,
        Text = footer,
    }, win)

    self.gui, self.win, self.sideList, self.content = gui, win, sideList, content

    -- 拖动（带屏幕边界钳制，防止拖出视口后标题栏找不回来）
    local dragging, dragStart, startAbs = false, nil, nil

    local function clampToViewport(x, y)
        local vp = (cam() and cam().ViewportSize) or Vector2.new(1920, 1080)
        x = math.clamp(x, 0, math.max(0, vp.X - size.X.Offset))
        y = math.clamp(y, 0, math.max(0, vp.Y - size.Y.Offset))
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
        local d = UIS:GetMouseLocation() - dragStart
        local nx, ny = clampToViewport(startAbs.X + d.X, startAbs.Y + d.Y)
        win.Position = UDim2.fromOffset(nx, ny)
    end)
    UIS.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end)

    -- 通知容器
    local notes = mk("Frame", {
        Name = "Notes",
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -16, 0, 84),
        Size = UDim2.fromOffset(280, 320),
        BackgroundTransparency = 1,
    }, gui)
    mk("UIListLayout", {
        Padding = UDim.new(0, 6),
        HorizontalAlignment = Enum.HorizontalAlignment.Right,
        VerticalAlignment = Enum.VerticalAlignment.Top,
    }, notes)
    self.notes = notes

    return self
end

function Hub:Notify(text, dur)
    local card = mk("Frame", {
        Size = UDim2.fromOffset(260, 40),
        BackgroundColor3 = T.Card,
        BorderSizePixel = 0,
        BackgroundTransparency = 0.05,
    }, self.notes)
    round(card, 8)
    stroke(card, T.Accent, 1, 0.4)

    mk("Frame", {
        Size = UDim2.fromOffset(3, 26),
        Position = UDim2.fromOffset(6, 7),
        BackgroundColor3 = T.Accent,
        BorderSizePixel = 0,
    }, card)

    mk("TextLabel", {
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(16, 0),
        Size = UDim2.new(1, -24, 1, 0),
        Font = Enum.Font.GothamMedium,
        TextSize = 12,
        TextColor3 = T.Text,
        TextWrapped = true,
        TextXAlignment = Enum.TextXAlignment.Left,
        Text = tostring(text),
    }, card)

    task.delay(dur or 3, function()
        if card and card.Parent then
            TweenService:Create(card, TweenInfo.new(0.25), { BackgroundTransparency = 1 }):Play()
            task.wait(0.26)
            if card and card.Parent then card:Destroy() end
        end
    end)
end

function Hub:Tab(name, icon)
    local t = setmetatable({ hub = self, name = name, order = #self.tabs + 1, secCount = 0 }, Tab)

    local btn = mk("TextButton", {
        Size = UDim2.new(1, 0, 0, 32),
        BackgroundColor3 = T.Card,
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        AutoButtonColor = false,
        Font = Enum.Font.GothamMedium,
        TextSize = 12,
        TextColor3 = T.Dim,
        TextXAlignment = Enum.TextXAlignment.Left,
        Text = "  " .. (icon and (icon .. "  ") or "") .. name,
        LayoutOrder = t.order,
    }, self.sideList)
    round(btn, 6)

    local page = mk("ScrollingFrame", {
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 3,
        ScrollBarImageColor3 = T.Line,
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        Visible = false,
    }, self.content)
    mk("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, page)
    mk("UIPadding", {
        PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12),
        PaddingTop = UDim.new(0, 10), PaddingBottom = UDim.new(0, 10),
    }, page)

    t.btn, t.page = btn, page
    table.insert(self.tabs, t)

    btn.MouseButton1Click:Connect(function()
        for _, other in ipairs(self.tabs) do
            other.page.Visible = (other == t)
            other.btn.TextColor3 = (other == t) and T.Text or T.Dim
            other.btn.BackgroundColor3 = (other == t) and T.Card or T.Panel
        end
    end)

    if #self.tabs == 1 then
        page.Visible = true
        btn.TextColor3 = T.Text
        btn.BackgroundColor3 = T.Card
    end

    return t
end

function Tab:Section(title)
    local s = setmetatable({ tab = self, count = 0 }, Section)
    self.secCount = self.secCount + 1

    local holder = mk("Frame", {
        Size = UDim2.new(1, 0, 0, 30),
        BackgroundTransparency = 1,
        LayoutOrder = self.secCount,
        AutomaticSize = Enum.AutomaticSize.Y,
    }, self.page)

    mk("TextLabel", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 16),
        Font = Enum.Font.GothamBold,
        TextSize = 12,
        TextColor3 = T.Accent,
        TextXAlignment = Enum.TextXAlignment.Left,
        Text = title,
    }, holder)

    mk("Frame", {
        Size = UDim2.new(1, 0, 0, 1),
        Position = UDim2.new(0, 0, 1, -8),
        BackgroundColor3 = T.Line,
        BackgroundTransparency = 0.4,
        BorderSizePixel = 0,
    }, holder)

    local list = mk("Frame", {
        Size = UDim2.new(1, 0, 0, 0),
        Position = UDim2.fromOffset(0, 32),
        BackgroundTransparency = 1,
        AutomaticSize = Enum.AutomaticSize.Y,
    }, holder)
    mk("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, list)

    s.list = list
    return s
end

function Section:_next()
    self.count = self.count + 1
    return self.count
end

function Section:Label(text)
    return mk("TextLabel", {
        Size = UDim2.new(1, 0, 0, 20),
        BackgroundTransparency = 1,
        Font = Enum.Font.Gotham,
        TextSize = 12,
        TextColor3 = T.Dim,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextWrapped = true,
        Text = text,
        LayoutOrder = self:_next(),
    }, self.list)
end

function Section:Toggle(opt)
    local row = mk("Frame", {
        Size = UDim2.new(1, 0, 0, 30),
        BackgroundColor3 = T.Card,
        BorderSizePixel = 0,
        LayoutOrder = self:_next(),
    }, self.list)
    round(row, 6)

    mk("TextLabel", {
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(10, 0),
        Size = UDim2.new(1, -70, 1, 0),
        Font = Enum.Font.GothamMedium,
        TextSize = 12,
        TextColor3 = T.Text,
        TextXAlignment = Enum.TextXAlignment.Left,
        Text = opt.Text or "Toggle",
    }, row)

    local dot = mk("TextButton", {
        Size = UDim2.fromOffset(38, 20),
        Position = UDim2.new(1, -48, 0, 5),
        BackgroundColor3 = Color3.fromRGB(52, 56, 66),
        BorderSizePixel = 0,
        AutoButtonColor = false,
        Text = "",
    }, row)
    round(dot, 10)

    local knob = mk("Frame", {
        Size = UDim2.fromOffset(16, 16),
        Position = UDim2.fromOffset(2, 2),
        BackgroundColor3 = Color3.fromRGB(255, 255, 255),
        BorderSizePixel = 0,
    }, dot)
    round(knob, 8)

    local state = opt.Default == true
    local function render()
        TweenService:Create(dot, TweenInfo.new(0.14), {
            BackgroundColor3 = state and T.Accent or Color3.fromRGB(52, 56, 66),
        }):Play()
        TweenService:Create(knob, TweenInfo.new(0.14), {
            Position = state and UDim2.fromOffset(20, 2) or UDim2.fromOffset(2, 2),
        }):Play()
    end
    render()

    local ctl = {}
    local function set(v, silent)
        state = not not v
        render()
        if opt.Callback and not silent then
            local ok, err = pcall(opt.Callback, state)
            if not ok then warn("[Hub] toggle " .. tostring(opt.Text) .. ": " .. tostring(err)) end
        end
    end

    ctl.Set = function(v) set(v) end
    ctl.Get = function() return state end
    ctl.Name = opt.Text

    dot.MouseButton1Click:Connect(function() set(not state) end)
    row.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then set(not state) end
    end)

    regSwitch(ctl, opt.Text or "toggle")
    return ctl
end

function Section:Slider(opt)
    local min = opt.Min or 0
    local max = opt.Max or 100
    local val = math.clamp(opt.Default or min, min, max)

    local row = mk("Frame", {
        Size = UDim2.new(1, 0, 0, 46),
        BackgroundColor3 = T.Card,
        BorderSizePixel = 0,
        LayoutOrder = self:_next(),
    }, self.list)
    round(row, 6)

    mk("TextLabel", {
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(10, 4),
        Size = UDim2.new(1, -70, 0, 16),
        Font = Enum.Font.GothamMedium,
        TextSize = 12,
        TextColor3 = T.Text,
        TextXAlignment = Enum.TextXAlignment.Left,
        Text = opt.Text or "Slider",
    }, row)

    local valueLabel = mk("TextLabel", {
        BackgroundTransparency = 1,
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -10, 0, 4),
        Size = UDim2.fromOffset(70, 16),
        Font = Enum.Font.GothamBold,
        TextSize = 12,
        TextColor3 = T.Accent,
        TextXAlignment = Enum.TextXAlignment.Right,
        Text = tostring(val),
    }, row)

    local track = mk("Frame", {
        Position = UDim2.fromOffset(10, 28),
        Size = UDim2.new(1, -20, 0, 8),
        BackgroundColor3 = Color3.fromRGB(46, 50, 60),
        BorderSizePixel = 0,
    }, row)
    round(track, 4)

    local fill = mk("Frame", {
        Size = UDim2.new((val - min) / (max - min), 0, 1, 0),
        BackgroundColor3 = T.Accent,
        BorderSizePixel = 0,
    }, track)
    round(fill, 4)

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
        fill.Size = UDim2.new((val - min) / (max - min), 0, 1, 0)
        valueLabel.Text = opt.Format and opt.Format(val) or tostring(val)
        if opt.Callback and not silent then
            local ok, err = pcall(opt.Callback, val)
            if not ok then warn("[Hub] slider " .. tostring(opt.Text) .. ": " .. tostring(err)) end
        end
    end

    local dragging = false
    track.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            apply((input.Position.X - track.AbsolutePosition.X) / math.max(1, track.AbsoluteSize.X))
        end
    end)
    UIS.InputChanged:Connect(function(input)
        if not dragging then return end
        if input.UserInputType ~= Enum.UserInputType.MouseMovement
        and input.UserInputType ~= Enum.UserInputType.Touch then return end
        apply((input.Position.X - track.AbsolutePosition.X) / math.max(1, track.AbsoluteSize.X))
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
        Size = UDim2.new(1, 0, 0, 30),
        BackgroundColor3 = T.Card,
        BorderSizePixel = 0,
        AutoButtonColor = false,
        Font = Enum.Font.GothamMedium,
        TextSize = 12,
        TextColor3 = T.Text,
        Text = opt.Text or "Button",
        LayoutOrder = self:_next(),
    }, self.list)
    round(btn, 6)
    stroke(btn, T.Line, 1, 0.5)

    btn.MouseEnter:Connect(function()
        TweenService:Create(btn, TweenInfo.new(0.12), { BackgroundColor3 = Color3.fromRGB(40, 44, 54) }):Play()
    end)
    btn.MouseLeave:Connect(function()
        TweenService:Create(btn, TweenInfo.new(0.12), { BackgroundColor3 = T.Card }):Play()
    end)
    btn.MouseButton1Click:Connect(function()
        if opt.Callback then
            local ok, err = pcall(opt.Callback)
            if not ok then warn("[Hub] button " .. tostring(opt.Text) .. ": " .. tostring(err)) end
        end
    end)
    return btn
end

function Section:Dropdown(opt)
    local values = opt.Values or {}
    local current = opt.Default or values[1] or "—"
    local idx = 1
    for i, v in ipairs(values) do if v == current then idx = i end end

    local row = mk("Frame", {
        Size = UDim2.new(1, 0, 0, 30),
        BackgroundColor3 = T.Card,
        BorderSizePixel = 0,
        LayoutOrder = self:_next(),
    }, self.list)
    round(row, 6)

    mk("TextLabel", {
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(10, 0),
        Size = UDim2.new(0.5, -10, 1, 0),
        Font = Enum.Font.GothamMedium,
        TextSize = 12,
        TextColor3 = T.Text,
        TextXAlignment = Enum.TextXAlignment.Left,
        Text = opt.Text or "Select",
    }, row)

    local valueLabel = mk("TextLabel", {
        BackgroundTransparency = 1,
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -10, 0, 0),
        Size = UDim2.new(0.5, -10, 1, 0),
        Font = Enum.Font.Gotham,
        TextSize = 12,
        TextColor3 = T.Accent,
        TextXAlignment = Enum.TextXAlignment.Right,
        Text = tostring(current),
    }, row)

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

-- ESP：Highlight 轮廓 + BillboardGui 名字/距离/血量
local ESP = { hl = {}, bb = {}, outline = false, nameTag = false, _at = 0 }

local function espClear()
    for c, inst in pairs(ESP.hl) do
        if inst then pcall(function() inst:Destroy() end) end
        ESP.hl[c] = nil
    end
    for c, inst in pairs(ESP.bb) do
        if inst then pcall(function() inst:Destroy() end) end
        ESP.bb[c] = nil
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
-- 5. 穿透层：自动撞墙 + 门洞导航
-- ══════════════════════════════════════════════════════════════════════
local Tunnel = {
    on = false, depth = 6, spread = 9,
    attempts = 0, successes = 0,
    lastAngle = 0, lastState = "待机",
    stopped = false,
}

local function frontWall(maxDist)
    local _, hrp = parts()
    if not hrp then return end
    local c = cam()
    if not c then return end
    local look = c.CFrame.LookVector
    local flat = Vector3.new(look.X, 0, look.Z)
    if flat.Magnitude < 0.1 then return end
    flat = flat.Unit
    local hit = Workspace:Raycast(hrp.Position, flat * (maxDist or 12), rayParams())
    return hit, flat
end

local function tunnelTryOnce(angleDeg)
    local char, hrp, hum = parts()
    if not (char and hrp and hum) then return false end

    local hit, flat = frontWall(12)
    if not hit then
        Tunnel.lastState = "前方没墙"
        return false
    end

    local rad = math.rad(angleDeg)
    local dir = (CFrame.new(Vector3.zero, flat) * CFrame.Angles(0, rad, 0)).LookVector
    dir = Vector3.new(dir.X, 0, dir.Z)
    if dir.Magnitude < 0.1 then return false end
    dir = dir.Unit

    local before = hrp.Position
    local goal = before + dir * (hit.Distance + Tunnel.depth)

    local deadline = os.clock() + 1.5
    while os.clock() < deadline and not Tunnel.stopped and Tunnel.on do
        if (hrp.Position - goal).Magnitude > 0.4 then
            pcall(function() hum:MoveTo(goal) end)
        end
        task.wait(0.08)
    end

    local moved = (hrp.Position - before).Magnitude
    return moved > (hit.Distance + 2)
end

task.spawn(function()
    while not Tunnel.stopped do
        if Tunnel.on then
            Tunnel.attempts = Tunnel.attempts + 1
            local ang
            if Tunnel.attempts % 4 == 0 then
                ang = 0
            else
                ang = (math.random() * 2 - 1) * Tunnel.spread
            end
            Tunnel.lastAngle = math.floor(ang)

            -- 注意：pcall 第一返回值只是"没报错"，第二返回值才是是否穿过去
            local ok, passed = pcall(tunnelTryOnce, ang)
            if ok and passed then
                Tunnel.successes = Tunnel.successes + 1
                Tunnel.lastState = "穿过去了"
                Tunnel.on = false
                task.wait(0.3)
            elseif not ok then
                Tunnel.lastState = "出错：" .. tostring(passed)
            else
                Tunnel.lastState = string.format("被挡（%d°）", math.floor(ang))
            end
            task.wait(0.15)
        else
            task.wait(0.25)
        end
    end
end)

local DoorNav = { running = false, status = "待机", lastDoor = nil }

local function allDoorways()
    local list = {}
    local roots = { Workspace:FindFirstChild("Structures"), Workspace:FindFirstChild("Walls") }
    for _, root in ipairs(roots) do
        if root then
            for _, m in ipairs(root:GetDescendants()) do
                if m:IsA("Model") and m.Name:lower():find("doorway", 1, true) then
                    list[#list + 1] = m
                end
            end
        end
    end
    if #list == 0 then
        for _, m in ipairs(Workspace:GetDescendants()) do
            if #list > 400 then break end
            if m:IsA("Model") and m.Name:lower():find("doorway", 1, true) then
                list[#list + 1] = m
            end
        end
    end
    return list
end

local function gateOf(dw)
    for _, p in ipairs(dw:GetDescendants()) do
        if p:IsA("BasePart") and not p.CanCollide then
            return p
        end
    end
    return nil
end

local function passDirection(dw, gate)
    local bigs = {}
    for _, p in ipairs(dw:GetDescendants()) do
        if p:IsA("BasePart") and p.CanCollide and p.Size.Magnitude > 3 then
            bigs[#bigs + 1] = p
        end
    end

    local axis
    if #bigs >= 2 then
        local bestLen, ba, bb
        for i = 1, #bigs do
            for j = i + 1, #bigs do
                local d = (bigs[i].Position - bigs[j].Position).Magnitude
                if not bestLen or d > bestLen then
                    bestLen, ba, bb = d, bigs[i], bigs[j]
                end
            end
        end
        if ba then
            local v = bb.Position - ba.Position
            v = Vector3.new(v.X, 0, v.Z)
            if v.Magnitude > 0.3 then axis = v.Unit end
        end
    end

    if not axis then
        local r = gate.CFrame.RightVector
        r = Vector3.new(r.X, 0, r.Z)
        axis = r.Magnitude > 0.3 and r.Unit or Vector3.new(0, 0, 1)
    end

    local _, hrp = parts()
    if not hrp then return axis end
    local toMe = hrp.Position - gate.Position
    toMe = Vector3.new(toMe.X, 0, toMe.Z)
    if toMe.Magnitude < 0.3 then return axis end
    return toMe.Unit:Dot(axis) > 0 and -axis or axis
end

local function nearestDoorway()
    local _, hrp = parts()
    if not hrp then return end
    local best, bestD
    for _, dw in ipairs(allDoorways()) do
        local g = gateOf(dw)
        if g then
            local d = (g.Position - hrp.Position).Magnitude
            if d < 150 and (not bestD or d < bestD) then
                bestD, best = d, dw
            end
        end
    end
    return best, bestD
end

function DoorNav.Scan()
    local dw, dist = nearestDoorway()
    if not (dw and dist) then
        DoorNav.status = "附近 150 studs 内没有门洞"
        return
    end
    local gate = gateOf(dw)
    local dir = passDirection(dw, gate)
    DoorNav.status = string.format("%s  距离 %d  通道方向 %s",
        dw.Name, math.floor(dist), tostring(dir))
end

function DoorNav.Go()
    if DoorNav.running then return end
    DoorNav.running = true
    DoorNav.status = "执行中..."
    task.spawn(function()
        local ok, err = pcall(function()
            local _, hrp, hum = parts()
            if not (hrp and hum) then
                DoorNav.status = "没有角色"
                return
            end

            local dw, dist = nearestDoorway()
            if not (dw and dist) then
                DoorNav.status = "附近 150 studs 内没有门洞"
                return
            end

            local gate = gateOf(dw)
            local dir = passDirection(dw, gate)
            if not dir then
                DoorNav.status = "门洞四周都被堵住"
                return
            end

            DoorNav.lastDoor = dw.Name
            local target = gate.Position + dir * 8 + Vector3.new(0, 1, 0)
            local before = hrp.Position

            hum:MoveTo(gate.Position + Vector3.new(0, 1, 0))
            task.wait(0.6)
            hum:MoveTo(target)
            for _ = 1, 14 do
                task.wait(0.2)
                if (hrp.Position - target).Magnitude < 2 then break end
            end

            local moved = (hrp.Position - before).Magnitude
            local passed = (hrp.Position - gate.Position):Dot(dir) > 1.5
            DoorNav.status = string.format("%s 位移 %d %s", dw.Name,
                math.floor(moved), passed and "穿过去了" or "没过去")
        end)
        if not ok then DoorNav.status = "出错：" .. tostring(err) end
        DoorNav.running = false
    end)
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
}

-- ── 常用 ────────────────────────────────────────────────────────────
local tabMain = hub:Tab("常用", "⚡")
local secSpeed = tabMain:Section("移动速度")

secSpeed:Slider({
    Text = "行走速度 WalkSpeed", Min = 16, Max = 400, Default = RT.walkspeed, NoInit = true,
    Callback = function(v) F.SetWalkSpeed(v) end,
})

secSpeed:Toggle({
    Text = "疾跑（TranslateBy，不进 WalkSpeed）", Default = false,
    Callback = function(on)
        if on then
            live.sprint = F.Sprint(RT.walkspeed * 2)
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

local secBody = tabMain:Section("角色")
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

local secEnv = tabMain:Section("环境")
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

-- ── 移动 ────────────────────────────────────────────────────────────
local tabMove = hub:Tab("移动", "✈")
local secFly = tabMove:Section("飞行")

secFly:Toggle({
    Text = "飞行（BodyVelocity 老派）", Default = false,
    Callback = function(on)
        if on then
            -- 两种飞行互斥：先把另一种关干净，再开这个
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
    Text = "飞行速度", Min = 10, Max = 400, Default = RT.flySpeed,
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
    Text = "目标 X", Min = -2048, Max = 2048, Default = 0,
    Callback = function(v) tpPos.x = v end,
})
secTp:Slider({
    Text = "目标 Y", Min = -512, Max = 2048, Default = 0,
    Callback = function(v) tpPos.y = v end,
})
secTp:Slider({
    Text = "目标 Z", Min = -2048, Max = 2048, Default = 0,
    Callback = function(v) tpPos.z = v end,
})

-- Toggle 创建时不会回调，所以这里的初值必须和 Default 一致
local tpSmooth = true
secTp:Toggle({
    Text = "分步传送（每步 26 studs，穿位移校验）", Default = true,
    Callback = function(on) tpSmooth = on end,
})

local function doTeleport(pos)
    if tpSmooth then
        F.TeleportSmooth(pos)
    else
        F.Teleport(pos)
    end
    hub:Notify(string.format("已传送 %d, %d, %d",
        math.floor(pos.X), math.floor(pos.Y), math.floor(pos.Z)), 2)
end

secTp:Button({
    Text = "传送到上面三个坐标",
    Callback = function()
        doTeleport(Vector3.new(tpPos.x, tpPos.y, tpPos.z))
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
        doTeleport(pos + Vector3.new(0, 3, 0))
    end,
})

secTp:Button({
    Text = "传送到最近玩家",
    Callback = function()
        local _, myRoot = parts()
        if not myRoot then return end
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
        if best then
            doTeleport(best + Vector3.new(0, 3, 0))
        else
            hub:Notify("附近没有其他玩家", 2)
        end
    end,
})

-- ── 视觉 ────────────────────────────────────────────────────────────
local tabVisual = hub:Tab("视觉", "◉")
local secEsp = tabVisual:Section("ESP")

secEsp:Toggle({
    Text = "玩家轮廓（Highlight）", Default = false,
    Callback = function(on) ESP.outline = on end,
})

secEsp:Toggle({
    Text = "玩家名字 / 距离 / 血量", Default = false,
    Callback = function(on) ESP.nameTag = on end,
})

secEsp:Label("两档可同时开。Highlight 最省性能，名字档每 0.2 秒刷新一次。")

local secCross = tabVisual:Section("准心")
secCross:Toggle({
    Text = "显示瞄准 FOV 圆环", Default = true,
    Callback = function(on)
        Aim.cfg.showFov = on
        updateFovRing()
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
                hub:Notify(Aim._degraded or "silent 不可用，已切 camera", 4)
            end
        end
    end,
})

secAim:Dropdown({
    Text = "瞄准部位", Values = { "Head", "HumanoidRootPart", "UpperTorso", "Torso" }, Default = RT.aimPart,
    Callback = function(v) RT.aimPart = v; Aim.Set({ part = v }) end,
})

secAim:Slider({
    Text = "FOV 半径（像素）", Min = 20, Max = 600, Default = RT.aimFov,
    Callback = function(v) RT.aimFov = v; Aim.Set({ fov = v }) end,
})

secAim:Slider({
    Text = "最大距离（studs）", Min = 50, Max = 2000, Default = 600,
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

secAim:Label("silent：只改 mouse.Hit/UnitRay，视角不动。游戏用相机射线算弹道时，")
secAim:Label("在控制台执行 getgenv().__HubAim.InstallCameraRayHook()。")
secAim:Label("服务器算弹道（发的是方向量）时：")
secAim:Label("getgenv().__HubAim.InstallRemoteHook(路径.到.Remote)")

-- ── 穿透 ────────────────────────────────────────────────────────────
local tabBreach = hub:Tab("穿透", "▣")
local secTunnel = tabBreach:Section("自动撞墙")

secTunnel:Toggle({
    Text = "开始自动撞墙（成功后自动停）", Default = false,
    Callback = function(on) Tunnel.on = on end,
})

secTunnel:Slider({
    Text = "推入深度（studs）", Min = 3, Max = 20, Default = RT.tunDepth,
    Callback = function(v) RT.tunDepth = v; Tunnel.depth = v end,
})

secTunnel:Slider({
    Text = "尝试角度范围（±度）", Min = 0, Max = 45, Default = RT.tunSpread,
    Callback = function(v) RT.tunSpread = v; Tunnel.spread = v end,
})

local tunnelStat = secTunnel:Label("尝试 0 / 成功 0   待机")

secTunnel:Label("原理：服务端只接受落在合法位置的位移，回弹点偶尔落在墙后。")
secTunnel:Label("所以是概率事件，脚本负责自动重试换角度。")

local secDoor = tabBreach:Section("门洞导航")
secDoor:Button({
    Text = "走到最近门洞并穿过",
    Callback = function() DoorNav.Go() end,
})
secDoor:Button({
    Text = "只扫描（显示方向与距离）",
    Callback = function() DoorNav.Scan() end,
})
local doorStat = secDoor:Label("待机")
secDoor:Label("目标结构里 Walls / Structures 有 clip 检测，但 doorway 中间那块")
secDoor:Label("CanCollide=false 的空洞属于合法通行，不触发回弹。")

-- 状态刷新
task.spawn(function()
    while true do
        task.wait(0.3)
        pcall(function()
            if tunnelStat and tunnelStat.Parent then
                tunnelStat.Text = string.format("尝试 %d / 成功 %d   最近：%s",
                    Tunnel.attempts, Tunnel.successes, Tunnel.lastState)
            end
            if doorStat and doorStat.Parent then
                doorStat.Text = DoorNav.status
            end
        end)
    end
end)

-- ── 信息 ────────────────────────────────────────────────────────────
local tabInfo = hub:Tab("信息", "ℹ")
local secAbout = tabInfo:Section("关于")
secAbout:Label("版本 v" .. VERSION .. "  —  六个模板合并、零远程依赖")
secAbout:Label("F1 显示/隐藏   F2 一键关闭全部功能   F3 保存配置")
secAbout:Label("卸载：getgenv().__Hub:Destroy()（会还原 hook 与约束）")

local secCfg = tabInfo:Section("配置")

local function saveCfg()
    local data = {
        walkspeed = RT.walkspeed,
        flySpeed = RT.flySpeed,
        aimMode = RT.aimMode,
        aimPart = RT.aimPart,
        aimFov = RT.aimFov,
        tunDepth = RT.tunDepth,
        tunSpread = RT.tunSpread,
    }
    local ok = pcall(function()
        if typeof(writefile) ~= "function" then error("no writefile") end
        writefile(SAVE_FILE, HttpService:JSONEncode(data))
    end)
    hub:Notify(ok and ("配置已保存到 " .. SAVE_FILE) or "当前 executor 不支持 writefile", 3)
end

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
    if input.KeyCode == Enum.KeyCode.F1 then
        hub.gui.Enabled = not hub.gui.Enabled
    elseif input.KeyCode == Enum.KeyCode.F2 then
        for _, s in ipairs(Switches) do
            pcall(function() s.ctl.Set(false) end)
        end
        hub:Notify("F2：全部功能已关闭", 2)
    elseif input.KeyCode == Enum.KeyCode.F3 then
        saveCfg()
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

    -- 5. 撞墙 / 门洞停
    Tunnel.stopped = true
    Tunnel.on = false

    -- 6. 销毁窗口
    if self.gui then self.gui:Destroy() end
    if getgenv().__Hub == self then getgenv().__Hub = nil end
    if getgenv().__HubAim == Aim then getgenv().__HubAim = nil end

    print("[Hub-All] unloaded")
end

hub:Notify("加载完成 v" .. VERSION .. "  —  F1 显隐 / F2 全关", 4)
print("[Hub-All] loaded v" .. VERSION .. "  zero-dependency, 6 modules merged")
