--[[
    walltunnel.luau  —  撞墙穿透（把"概率穿墙"自动化）

    ─── 为什么会有概率穿过去 ───
    这台游戏的移动是服务端校验的：客户端 MoveTo 一个"墙内/墙后"的点，
    服务端只接受落在它认可位置上的那部分位移，剩下的把你推回最近合法点。
    而"最近合法点"有时落在墙的另一侧 —— 于是你就穿过去了。

    所以它能过，但不是每次都能过。实测 3 次尝试过 1 次（约 30%）。
    这个脚本把这件事变成自动重试：朝墙推 1.5 秒不动 → 换个角度再来一次。

    ─── 用法 ───
        F1  开始 / 停止 自动撞墙
        F2  切换推入深度（3 / 6 / 10 studs）
        F3  切换尝试角度范围（窄 ±9° / 宽 ±30°）

    面板会显示：尝试次数、成功次数、当前角度、前方墙距离。
]]

local Players    = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS        = game:GetService("UserInputService")

local LP  = Players.LocalPlayer
local CAM = workspace.CurrentCamera

do
    local old = getgenv().__Tunnel
    if typeof(old) == "table" and typeof(old.Destroy) == "function" then
        pcall(old.Destroy, old)
    end
end

local T = {
    on        = false,
    depth     = 6,        -- 推到墙后多少 studs
    spread    = 9,        -- 角度范围 ±度
    attempts  = 0,
    successes = 0,
    lastAngle = 0,
    lastState = "待机",
    stopped   = false,
    conns     = {},
}

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local function parts()
    local c = LP.Character
    if not c then return end
    return c, c:FindFirstChild("HumanoidRootPart"), c:FindFirstChildOfClass("Humanoid")
end

local function frontWall(maxDist)
    local _, hrp = parts()
    if not hrp then return end
    local look = CAM.CFrame.LookVector
    local flat = Vector3.new(look.X, 0, look.Z)
    if flat.Magnitude < 0.1 then return end
    flat = flat.Unit
    rayParams.FilterDescendantsInstances = { LP.Character }
    local hit = workspace:Raycast(hrp.Position + Vector3.new(0, 0, 0), flat * (maxDist or 10), rayParams)
    return hit, flat
end

local function tryOnce(angleDeg)
    local char, hrp, hum = parts()
    if not (char and hrp and hum) then return false end

    local hit, flat = frontWall(12)
    if not hit then
        T.lastState = "前方没墙"
        return false
    end

    local rad = math.rad(angleDeg)
    local dir = (CFrame.new(Vector3.zero, flat) * CFrame.Angles(0, rad, 0)).LookVector
    dir = Vector3.new(dir.X, 0, dir.Z)
    if dir.Magnitude < 0.1 then return false end
    dir = dir.Unit

    local before = hrp.Position
    local goal = before + dir * (hit.Distance + T.depth)

    -- 持续重设 MoveTo，避免被中途打断
    local deadline = os.clock() + 1.5
    while os.clock() < deadline and not T.stopped do
        if (hrp.Position - goal).Magnitude > 0.4 then
            pcall(function() hum:MoveTo(goal) end)
        end
        task.wait(0.08)
    end

    local moved = (hrp.Position - before).Magnitude
    return moved > (hit.Distance + 2)
end

local function loop()
    while not T.stopped do
        if T.on then
            T.attempts = T.attempts + 1
            local ang
            if T.attempts % 4 == 0 then
                ang = 0
            else
                ang = (math.random() * 2 - 1) * T.spread
            end
            T.lastAngle = math.floor(ang)

            local ok = pcall(tryOnce, ang)
            if ok == true then
                T.successes = T.successes + 1
                T.lastState = "穿过去了"
                T.on = false
                task.wait(0.3)
            else
                T.lastState = string.format("被挡（%d°）", math.floor(ang))
            end
            task.wait(0.15)
        else
            task.wait(0.25)
        end
    end
end
task.spawn(loop)

-- ───────── 面板 ─────────
local pg = LP:WaitForChild("PlayerGui")
local gui = Instance.new("ScreenGui")
gui.Name = "TunnelHud"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 66

local frame = Instance.new("Frame")
frame.Size = UDim2.fromOffset(240, 108)
frame.Position = UDim2.fromOffset(12, 108)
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
title.Text = "撞墙穿透"
title.Parent = frame

local function row(y, name)
    local btn = Instance.new("TextButton")
    btn.Name = name
    btn.Size = UDim2.new(1, -16, 0, 22)
    btn.Position = UDim2.fromOffset(8, y)
    btn.BackgroundColor3 = Color3.fromRGB(30, 33, 40)
    btn.BorderSizePixel = 0
    btn.AutoButtonColor = false
    btn.Font = Enum.Font.GothamMedium
    btn.TextSize = 11
    btn.TextColor3 = Color3.fromRGB(200, 205, 215)
    btn.TextXAlignment = Enum.TextXAlignment.Left
    btn.Text = "  " .. name
    btn.Parent = frame
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, 5)
    c.Parent = btn
    local st = Instance.new("TextLabel")
    st.Name = "State"
    st.AnchorPoint = Vector2.new(1, 0)
    st.Size = UDim2.fromOffset(56, 22)
    st.Position = UDim2.new(1, -6, 0, 0)
    st.BackgroundTransparency = 1
    st.Font = Enum.Font.GothamBold
    st.TextSize = 11
    st.TextXAlignment = Enum.TextXAlignment.Right
    st.Parent = btn
    return btn, st
end

local btnRun, stRun = row(26, "自动撞墙  F1")
local btnDepth, stDepth = row(50, "推入深度  F2")
local btnSpread, stSpread = row(74, "角度范围  F3")

local info = Instance.new("TextLabel")
info.Name = "Info"
info.Size = UDim2.new(1, -16, 0, 18)
info.Position = UDim2.fromOffset(8, 96)
info.BackgroundTransparency = 1
info.Font = Enum.Font.Code
info.TextSize = 10
info.TextColor3 = Color3.fromRGB(140, 145, 158)
info.TextXAlignment = Enum.TextXAlignment.Left
info.Text = "尝试 0 / 成功 0"
info.Parent = frame

local function hud()
    stRun.Text = T.on and "运行中" or "停止"
    stRun.TextColor3 = T.on and Color3.fromRGB(110, 240, 160) or Color3.fromRGB(140, 140, 150)
    btnRun.BackgroundColor3 = T.on and Color3.fromRGB(26, 46, 36) or Color3.fromRGB(30, 33, 40)

    stDepth.Text = T.depth .. " studs"
    stSpread.Text = "±" .. T.spread .. "°"
    info.Text = string.format("尝试 %d / 成功 %d   最近 %s", T.attempts, T.successes, T.lastState)
end

btnRun.MouseButton1Click:Connect(function() T.on = not T.on; hud() end)
btnDepth.MouseButton1Click:Connect(function()
    T.depth = (T.depth == 3) and 6 or ((T.depth == 6) and 10 or 3)
    hud()
end)
btnSpread.MouseButton1Click:Connect(function()
    T.spread = (T.spread == 9) and 30 or ((T.spread == 30) and 5 or 9)
    hud()
end)

table.insert(T.conns, UIS.InputBegan:Connect(function(input, gp)
    if gp then return end
    if input.KeyCode == Enum.KeyCode.F1 then T.on = not T.on
    elseif input.KeyCode == Enum.KeyCode.F2 then T.depth = (T.depth == 3) and 6 or ((T.depth == 6) and 10 or 3)
    elseif input.KeyCode == Enum.KeyCode.F3 then T.spread = (T.spread == 9) and 30 or ((T.spread == 30) and 5 or 9)
    end
    hud()
end))

table.insert(T.conns, RunService.Heartbeat:Connect(function()
    if os.clock() - (T._hudAt or 0) < 0.3 then return end
    T._hudAt = os.clock()
    hud()
end))

gui.Parent = pg

function T.Destroy()
    T.stopped = true
    T.on = false
    for _, c in ipairs(T.conns) do pcall(function() c:Disconnect() end) end
    table.clear(T.conns)
    if gui then gui:Destroy() end
    if getgenv().__Tunnel == T then getgenv().__Tunnel = nil end
end

getgenv().__Tunnel = T
hud()
print("[WallTunnel] loaded — F1 开始自动撞墙")
