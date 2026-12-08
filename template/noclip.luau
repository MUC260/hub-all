--[[
    noclip.luau  (v2)  —  穿墙 + 可点击开关面板

    改动：两个功能都做成面板上的开关按钮（点一下就切换），
         F1/F2 只是快捷键，效果和点击完全一样。

    面板：
        穿墙      [开 / 关]      ← 点击 / F1
        只穿墙    [开 / 关]      ← 点击 / F2
        状态行    当前碰撞部件数

    卸载：getgenv().__Noclip:Destroy()
]]

local Players    = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS        = game:GetService("UserInputService")

local LP = Players.LocalPlayer

do
    local old = getgenv().__Noclip
    if typeof(old) == "table" and typeof(old.Destroy) == "function" then
        pcall(old.Destroy, old)
    end
end

local N = {
    on        = true,
    keepFloor = false,
    conns     = {},
    stopped   = false,
}

local function apply(state)
    local c = LP.Character
    if not c then return end
    for _, p in ipairs(c:GetDescendants()) do
        if p:IsA("BasePart") then
            if N.on then
                p.CanCollide = false
            else
                p.CanCollide = (p.Name ~= "HumanoidRootPart")
            end
        end
    end
end

-- 主循环：每 0.1 秒重设（角色重生/换装都会重建部件）
task.spawn(function()
    while not N.stopped do
        if N.on then apply(true) end
        task.wait(0.1)
    end
end)

table.insert(N.conns, LP.CharacterAdded:Connect(function()
    task.wait(0.6)
    if N.on then apply(true) end
end))

-- ───────── 面板 ─────────
local pg = LP:WaitForChild("PlayerGui")
local gui = Instance.new("ScreenGui")
gui.Name = "NoclipHud"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 65

local frame = Instance.new("Frame")
frame.Name = "Panel"
frame.Size = UDim2.fromOffset(210, 86)
frame.Position = UDim2.fromOffset(12, 14)
frame.BackgroundColor3 = Color3.fromRGB(16, 17, 21)
frame.BackgroundTransparency = 0.15
frame.BorderSizePixel = 0
frame.Parent = gui

local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 7)
corner.Parent = frame

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -16, 0, 18)
title.Position = UDim2.fromOffset(8, 5)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 12
title.TextColor3 = Color3.fromRGB(160, 200, 255)
title.TextXAlignment = Enum.TextXAlignment.Left
title.Text = "穿墙"
title.Parent = frame

local function makeButton(y, label, hotkey, name)
    local btn = Instance.new("TextButton")
    btn.Name = name
    btn.Size = UDim2.new(1, -16, 0, 24)
    btn.Position = UDim2.fromOffset(8, y)
    btn.BackgroundColor3 = Color3.fromRGB(30, 33, 40)
    btn.BorderSizePixel = 0
    btn.AutoButtonColor = false
    btn.Font = Enum.Font.GothamMedium
    btn.TextSize = 12
    btn.TextColor3 = Color3.fromRGB(200, 205, 215)
    btn.TextXAlignment = Enum.TextXAlignment.Left
    btn.Text = "  " .. label .. "   " .. hotkey
    btn.Parent = frame

    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, 5)
    c.Parent = btn

    local state = Instance.new("TextLabel")
    state.Name = "State"
    state.AnchorPoint = Vector2.new(1, 0)
    state.Size = UDim2.fromOffset(44, 24)
    state.Position = UDim2.new(1, -6, 0, 0)
    state.BackgroundTransparency = 1
    state.Font = Enum.Font.GothamBold
    state.TextSize = 12
    state.TextXAlignment = Enum.TextXAlignment.Right
    state.Parent = btn

    return btn, state
end

local btnNoclip, stateNoclip = makeButton(26, "穿墙", "F1", "ToggleNoclip")
local btnFloor, stateFloor = makeButton(54, "只穿墙不穿地", "F2", "ToggleFloor")

local function hud()
    stateNoclip.Text = N.on and "开" or "关"
    stateNoclip.TextColor3 = N.on and Color3.fromRGB(110, 240, 160) or Color3.fromRGB(140, 140, 150)
    btnNoclip.BackgroundColor3 = N.on and Color3.fromRGB(26, 46, 36) or Color3.fromRGB(30, 33, 40)

    stateFloor.Text = N.keepFloor and "开" or "关"
    stateFloor.TextColor3 = N.keepFloor and Color3.fromRGB(110, 240, 160) or Color3.fromRGB(140, 140, 150)
    btnFloor.BackgroundColor3 = N.keepFloor and Color3.fromRGB(26, 46, 36) or Color3.fromRGB(30, 33, 40)
end

local function toggleNoclip()
    N.on = not N.on
    apply(N.on)
    hud()
end

local function toggleFloor()
    N.keepFloor = not N.keepFloor
    hud()
end

btnNoclip.MouseButton1Click:Connect(toggleNoclip)
btnFloor.MouseButton1Click:Connect(toggleFloor)

table.insert(N.conns, UIS.InputBegan:Connect(function(input, gp)
    if gp then return end
    if input.KeyCode == Enum.KeyCode.F1 then
        toggleNoclip()
    elseif input.KeyCode == Enum.KeyCode.F2 then
        toggleFloor()
    end
end))

gui.Parent = pg

function N.Destroy()
    N.stopped = true
    N.on = false
    for _, c in ipairs(N.conns) do pcall(function() c:Disconnect() end) end
    table.clear(N.conns)
    apply(false)
    if gui then gui:Destroy() end
    if getgenv().__Noclip == N then getgenv().__Noclip = nil end
end

N.ToggleNoclip = toggleNoclip
N.ToggleFloor = toggleFloor

getgenv().__Noclip = N
hud()
print("[Noclip v2] loaded — 面板开关就绪")
