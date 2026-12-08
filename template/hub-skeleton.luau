--[[
    hub-skeleton.luau  —  零依赖 Roblox 脚本中心骨架
    ------------------------------------------------------------
    从 chinzhuoxuan3-byte/Scirpt-Source 那批 Hub 里提炼的最小可用实现，
    不依赖任何远程 UI 库（HttpGet/loadstring 全部不需要），直接注入即用。

    用法：
      1) 改 CFG.Title / CFG.Subtitle / CFG.Footer
      2) 在 build() 里照抄 Section:Toggle / Slider / Button 的写法加功能
      3) 需要卸载：getgenv().__Hub:Destroy()

    API：
      local hub = Hub.new({ Title=..., Subtitle=..., Footer=... })
      local tab = hub:Tab("通用", "🎮")
      local sec = tab:Section("基础功能")
      sec:Toggle({ Text="穿墙", Default=false, Callback=function(v) end })
      sec:Slider({ Text="速度", Min=16, Max=200, Default=16, Callback=function(v) end })
      sec:Button({ Text="执行", Callback=function() end })
      sec:Label("说明文字")
      sec:Dropdown({ Text="目标", Values={"A","B"}, Callback=function(v) end })
      hub:Notify("已开启", 3)
]]

local Players     = game:GetService("Players")
local UIS         = game:GetService("UserInputService")
local RunService  = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local StarterGui  = game:GetService("StarterGui")

local LP = Players.LocalPlayer
local PG = LP:WaitForChild("PlayerGui")

local CFG = {
    Title    = "我的脚本中心",
    Subtitle = "zero-dependency skeleton",
    Footer   = "F1 显示/隐藏 | 拖动标题栏移动",
    Theme    = {
        Bg      = Color3.fromRGB(18, 19, 24),
        Panel   = Color3.fromRGB(24, 26, 32),
        Card    = Color3.fromRGB(30, 33, 40),
        Accent  = Color3.fromRGB(110, 190, 255),
        Text    = Color3.fromRGB(232, 236, 245),
        Dim     = Color3.fromRGB(140, 145, 158),
        Line    = Color3.fromRGB(48, 52, 62),
    },
    Size = UDim2.fromOffset(560, 400),
}

local T = CFG.Theme

-- 卸载旧实例，避免重复注入叠加
do
    local old = getgenv().__Hub
    if typeof(old) == "table" and typeof(old.Destroy) == "function" then
        pcall(old.Destroy, old)
    end
end

-- ────────────────────────────── 小工具 ──────────────────────────────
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

-- ────────────────────────────── Hub ──────────────────────────────
local Hub = {}
Hub.__index = Hub

local Tab = {}
Tab.__index = Tab

local Section = {}
Section.__index = Section

function Hub.new(cfg)
    local self = setmetatable({ tabs = {}, }, Hub)
    CFG = setmetatable(cfg or {}, { __index = CFG })

    local gui = mk("ScreenGui", {
        Name = "HubSkeleton",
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

    local win = mk("Frame", {
        Name = "Window",
        Size = CFG.Size,
        Position = UDim2.new(0.5, -CFG.Size.X.Offset / 2, 0.5, -CFG.Size.Y.Offset / 2),
        BackgroundColor3 = T.Bg,
        BorderSizePixel = 0,
        ClipsDescendants = true,
    }, root)
    round(win, 10); stroke(win)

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
        Text = CFG.Title,
    }, bar)

    mk("TextLabel", {
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(16, 24),
        Size = UDim2.new(1, -90, 0, 14),
        Font = Enum.Font.Gotham,
        TextSize = 11,
        TextColor3 = T.Dim,
        TextXAlignment = Enum.TextXAlignment.Left,
        Text = CFG.Subtitle,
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

    -- 左侧 Tab 栏
    local side = mk("Frame", {
        Name = "Side",
        Size = UDim2.new(0, 138, 1, -47),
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
        Size = UDim2.new(1, -138, 1, -47),
        Position = UDim2.fromOffset(138, 46),
        BackgroundTransparency = 1,
    }, win)

    -- 底栏
    local foot = mk("TextLabel", {
        Size = UDim2.new(1, 0, 0, 22),
        Position = UDim2.new(0, 0, 1, -22),
        BackgroundColor3 = T.Panel,
        BorderSizePixel = 0,
        Font = Enum.Font.Gotham,
        TextSize = 11,
        TextColor3 = T.Dim,
        Text = CFG.Footer,
    }, win)

    self.gui, self.win, self.sideList, self.content = gui, win, sideList, content

    -- 拖动
    local dragging, dragStart, startPos = false, nil, nil
    bar.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPos = win.Position
        end
    end)
    UIS.InputChanged:Connect(function(input)
        if not dragging then return end
        if input.UserInputType ~= Enum.UserInputType.MouseMovement
        and input.UserInputType ~= Enum.UserInputType.Touch then return end
        local d = input.Position - dragStart
        win.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X,
                                 startPos.Y.Scale, startPos.Y.Offset + d.Y)
    end)
    UIS.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end)

    -- F1 显隐
    self.conn = UIS.InputBegan:Connect(function(input, gp)
        if gp then return end
        if input.KeyCode == Enum.KeyCode.F1 then
            gui.Enabled = not gui.Enabled
        end
    end)

    -- 通知容器
    local notes = mk("Frame", {
        Name = "Notes",
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -16, 0, 84),
        Size = UDim2.fromOffset(280, 300),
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
    round(card, 8); stroke(card, T.Accent, 1, 0.4)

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
            card:Destroy()
        end
    end)
end

function Hub:Tab(name, icon)
    local t = setmetatable({ hub = self, name = name, order = #self.tabs + 1 }, Tab)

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
        end
    end)

    if #self.tabs == 1 then
        page.Visible = true
        btn.TextColor3 = T.Text
    end

    return t
end

function Tab:Section(title)
    local s = setmetatable({ tab = self }, Section)
    local holder = mk("Frame", {
        Size = UDim2.new(1, 0, 0, 30),
        BackgroundTransparency = 1,
        LayoutOrder = #self.page:GetChildren(),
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

    holder.AutomaticSize = Enum.AutomaticSize.Y
    s.list = list
    s.count = 0
    return s
end

local function rowHeight(sec)
    sec.count = sec.count + 1
    return sec.count
end

function Section:Label(text)
    local row = mk("TextLabel", {
        Size = UDim2.new(1, 0, 0, 20),
        BackgroundTransparency = 1,
        Font = Enum.Font.Gotham,
        TextSize = 12,
        TextColor3 = T.Dim,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextWrapped = true,
        Text = text,
        LayoutOrder = rowHeight(self),
    }, self.list)
    return row
end

function Section:Toggle(opt)
    local row = mk("Frame", {
        Size = UDim2.new(1, 0, 0, 30),
        BackgroundColor3 = T.Card,
        BorderSizePixel = 0,
        LayoutOrder = rowHeight(self),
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

    local knob = mk("Frame", {
        Name = "Knob",
        Size = UDim2.fromOffset(20, 20),
        Position = UDim2.fromOffset(8, 5),
        BackgroundColor3 = Color3.fromRGB(70, 74, 84),
        BorderSizePixel = 0,
    }, nil)

    local dot = mk("TextButton", {
        Size = UDim2.fromOffset(38, 20),
        Position = UDim2.new(1, -48, 0, 5),
        BackgroundColor3 = Color3.fromRGB(52, 56, 66),
        BorderSizePixel = 0,
        AutoButtonColor = false,
        Text = "",
    }, row)
    round(dot, 10)
    knob.Parent = dot
    round(knob, 10)

    local state = opt.Default == true
    local function render()
        TweenService:Create(dot, TweenInfo.new(0.14), {
            BackgroundColor3 = state and T.Accent or Color3.fromRGB(52, 56, 66),
        }):Play()
        TweenService:Create(knob, TweenInfo.new(0.14), {
            Position = state and UDim2.fromOffset(16, 0) or UDim2.fromOffset(2, 0),
            BackgroundColor3 = Color3.fromRGB(255, 255, 255),
        }):Play()
    end
    render()

    local function set(v)
        state = not not v
        render()
        if opt.Callback then
            local ok, err = pcall(opt.Callback, state)
            if not ok then warn("[Hub] toggle cb: " .. tostring(err)) end
        end
    end

    dot.MouseButton1Click:Connect(function() set(not state) end)
    row.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then set(not state) end
    end)

    return { Set = set, Get = function() return state end }
end

function Section:Slider(opt)
    local min = opt.Min or 0
    local max = opt.Max or 100
    local val = math.clamp(opt.Default or min, min, max)

    local row = mk("Frame", {
        Size = UDim2.new(1, 0, 0, 46),
        BackgroundColor3 = T.Card,
        BorderSizePixel = 0,
        LayoutOrder = rowHeight(self),
    }, self.list)
    round(row, 6)

    local label = mk("TextLabel", {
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
        Size = UDim2.fromOffset(60, 16),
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

    local function apply(alpha)
        alpha = math.clamp(alpha, 0, 1)
        val = min + (max - min) * alpha
        if opt.Round then val = math.floor(val / opt.Round + 0.5) * opt.Round
        elseif max <= 5 then val = math.floor(val * 100 + 0.5) / 100
        else val = math.floor(val + 0.5) end
        fill.Size = UDim2.new((val - min) / (max - min), 0, 1, 0)
        valueLabel.Text = tostring(val)
        if opt.Callback then
            local ok, err = pcall(opt.Callback, val)
            if not ok then warn("[Hub] slider cb: " .. tostring(err)) end
        end
    end

    local dragging = false
    track.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then
            dragging = true
            apply((input.Position.X - track.AbsolutePosition.X) / track.AbsoluteSize.X)
        end
    end)
    UIS.InputChanged:Connect(function(input)
        if not dragging then return end
        if input.UserInputType ~= Enum.UserInputType.MouseMovement then return end
        apply((input.Position.X - track.AbsolutePosition.X) / track.AbsoluteSize.X)
    end)
    UIS.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then dragging = false end
    end)

    if opt.Callback then pcall(opt.Callback, val) end

    return { Set = apply, Get = function() return val end }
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
        LayoutOrder = rowHeight(self),
    }, self.list)
    round(btn, 6); stroke(btn, T.Line, 1, 0.5)

    btn.MouseEnter:Connect(function()
        TweenService:Create(btn, TweenInfo.new(0.12), {
            BackgroundColor3 = Color3.fromRGB(40, 44, 54),
        }):Play()
    end)
    btn.MouseLeave:Connect(function()
        TweenService:Create(btn, TweenInfo.new(0.12), {
            BackgroundColor3 = T.Card,
        }):Play()
    end)
    btn.MouseButton1Click:Connect(function()
        if opt.Callback then
            local ok, err = pcall(opt.Callback)
            if not ok then warn("[Hub] button cb: " .. tostring(err)) end
        end
    end)
    return btn
end

function Section:Dropdown(opt)
    local values = opt.Values or {}
    local current = opt.Default or values[1] or "—"

    local row = mk("Frame", {
        Size = UDim2.new(1, 0, 0, 30),
        BackgroundColor3 = T.Card,
        BorderSizePixel = 0,
        LayoutOrder = rowHeight(self),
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

    local idx = 1
    for i, v in ipairs(values) do if v == current then idx = i end end

    row.InputBegan:Connect(function(input)
        if input.UserInputType ~= Enum.UserInputType.MouseButton1 then return end
        if #values == 0 then return end
        idx = idx % #values + 1
        current = values[idx]
        valueLabel.Text = tostring(current)
        if opt.Callback then
            local ok, err = pcall(opt.Callback, current)
            if not ok then warn("[Hub] dropdown cb: " .. tostring(err)) end
        end
    end)

    return { Get = function() return current end }
end

function Hub:Destroy()
    if self.conn then self.conn:Disconnect() end
    if self.gui then self.gui:Destroy() end
    if getgenv().__Hub == self then getgenv().__Hub = nil end
end

-- ────────────────────────────── 业务区（改成你自己的） ──────────────────────────────
local hub = Hub.new(CFG)
getgenv().__Hub = hub

local tabMain = hub:Tab("通用", "🎮")
local secBasic = tabMain:Section("基础功能")

local Players_, LP_ = Players, LP

local function charParts()
    local c = LP_.Character
    if not c then return end
    return c, c:FindFirstChild("HumanoidRootPart"), c:FindFirstChildOfClass("Humanoid")
end

-- 速度
secBasic:Slider({
    Text = "移动速度", Min = 16, Max = 300, Default = 16,
    Callback = function(v)
        local _, _, hum = charParts()
        if hum then hum.WalkSpeed = v end
        getgenv().HubSpeed = v
    end,
})

-- 穿墙（循环兜底，角色重生也不失效）
local noclip = false
secBasic:Toggle({
    Text = "穿墙 Noclip", Default = false,
    Callback = function(on)
        noclip = on
        task.spawn(function()
            while noclip do
                local c = LP_.Character
                if c then
                    for _, p in ipairs(c:GetDescendants()) do
                        if p:IsA("BasePart") then p.CanCollide = false end
                    end
                end
                task.wait(0.1)
            end
        end)
    end,
})

-- 无限跳
local infJump = false
secBasic:Toggle({
    Text = "无限跳", Default = false,
    Callback = function(on) infJump = on end,
})
UIS.JumpRequest:Connect(function()
    if not infJump then return end
    local _, _, hum = charParts()
    if hum then hum:ChangeState(Enum.HumanoidStateType.Jumping) end
end)

-- 飞行（BodyVelocity + BodyGyro，关闭时彻底清理）
local flyState = { on = false, speed = 60, bv = nil, bg = nil, loop = nil }

local function flyStop()
    flyState.on = false
    if flyState.loop then flyState.loop:Disconnect(); flyState.loop = nil end
    if flyState.bv then flyState.bv:Destroy(); flyState.bv = nil end
    if flyState.bg then flyState.bg:Destroy(); flyState.bg = nil end
    local _, _, hum = charParts()
    if hum then
        hum.PlatformStand = false
        pcall(function() hum:ChangeState(Enum.HumanoidStateType.Freefall) end)
    end
end

local function flyStart()
    local char, hrp, hum = charParts()
    if not hrp then return end
    flyState.on = true
    hum.PlatformStand = true

    local bv = mk("BodyVelocity", {
        Name = "HubFlyVelocity",
        MaxForce = Vector3.new(1e6, 1e6, 1e6),
        P = 1250,
        Velocity = Vector3.zero,
    }, hrp)
    flyState.bv = bv

    local bg = mk("BodyGyro", {
        Name = "HubFlyGyro",
        MaxTorque = Vector3.new(1e6, 1e6, 1e6),
        P = 3000, D = 400,
        CFrame = hrp.CFrame,
    }, hrp)
    flyState.bg = bg

    flyState.loop = RunService.RenderStepped:Connect(function()
        if not flyState.on or not bv.Parent then return end
        local cam = workspace.CurrentCamera
        local look = cam.CFrame.LookVector
        local flat = Vector3.new(look.X, 0, look.Z)
        flat = flat.Magnitude > 1e-3 and flat.Unit or Vector3.zero

        local dir = Vector3.zero
        if UIS:IsKeyDown(Enum.KeyCode.W) then dir += flat end
        if UIS:IsKeyDown(Enum.KeyCode.S) then dir -= flat end
        if UIS:IsKeyDown(Enum.KeyCode.D) then dir += cam.CFrame.RightVector * Vector3.new(1, 0, 1) end
        if UIS:IsKeyDown(Enum.KeyCode.A) then dir -= cam.CFrame.RightVector * Vector3.new(1, 0, 1) end
        if UIS:IsKeyDown(Enum.KeyCode.Space) then dir += Vector3.yAxis end
        if UIS:IsKeyDown(Enum.KeyCode.LeftControl) then dir -= Vector3.yAxis end

        bv.Velocity = dir.Magnitude > 1e-3 and dir.Unit * flyState.speed or Vector3.zero
        if bg then
            bg.CFrame = flat.Magnitude > 1e-3
                and CFrame.lookAt(hrp.Position, hrp.Position + flat)
                or hrp.CFrame
        end
    end)
end

secBasic:Toggle({
    Text = "飞行", Default = false,
    Callback = function(on) if on then flyStart() else flyStop() end end,
})
secBasic:Slider({
    Text = "飞行速度", Min = 10, Max = 300, Default = 60,
    Callback = function(v) flyState.speed = v end,
})

-- 遗言：角色重生后恢复速度
LP_.CharacterAdded:Connect(function(c)
    local hum = c:WaitForChild("Humanoid", 5)
    if hum then hum.WalkSpeed = getgenv().HubSpeed or 16 end
    flyStop()
end)

-- 公告页
local tabInfo = hub:Tab("信息", "ℹ")
local secInfo = tabInfo:Section("关于")
secInfo:Label("这是从 Scirpt-Source 那批 Hub 提炼出来的零依赖骨架。")
secInfo:Label("所有控件都在本文件内实现，不需要任何远程 UI 库。")
secInfo:Button({
    Text = "复制骨架路径",
    Callback = function()
        setclipboard([[D:\ds4.1\gh\template\hub-skeleton.luau]])
        hub:Notify("已复制本地路径", 2)
    end,
})

hub:Notify("Hub 已加载 — F1 显示/隐藏", 4)
print("[Hub] loaded, zero-dependency")
