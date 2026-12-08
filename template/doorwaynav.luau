--[[
    doorwaynav.luau  —  自动门洞穿越（这个游戏里唯一稳定的"穿过去"）

    ─── 为什么只能走门 ───
    读 Config.Movement 里的 sanity.clip：
        enforce  = true
        roots    = {"Structures", "Walls"}          ← 只有这两类被检查
        skipRoles= {"innerDoor","outerDoorA","outerDoorB"}
        relocate = { near = 8, maxS = 2 }           ← 抓到就拉回 8 studs 内
        maxHorizontalSpeed = 40

    也就是说：普通墙（Walls / Structures）100% 有穿墙检测，抓到就回弹；
    但地图上的 doorway（门洞）中间那块 Body 是 CanCollide=false 的空洞，
    正常走过去完全合法，不触发 clip。

    实测（doorway_1961，距 8 studs）：朝通道方向走 1.8 秒位移 7 studs，
    从门口直接进到建筑里侧；朝墙那侧走位移 0。

    ─── 用法 ───
        F1  扫描最近的门洞并自动走过去
        F2  只扫描（不移动，面板显示方向/距离）
]]

local Players = game:GetService("Players")
local UIS     = game:GetService("UserInputService")

local LP  = Players.LocalPlayer
local CAM = workspace.CurrentCamera

do
    local old = getgenv().__DoorNav
    if typeof(old) == "table" and typeof(old.Destroy) == "function" then
        pcall(old.Destroy, old)
    end
end

local D = {
    running = false,
    status  = "待机",
    lastDoor = nil,
    stopped = false,
    conns   = {},
}

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local function parts()
    local c = LP.Character
    if not c then return end
    return c, c:FindFirstChild("HumanoidRootPart"), c:FindFirstChildOfClass("Humanoid")
end

-- 收集所有 doorway 模型
local function allDoorways()
    local list = {}
    local roots = { workspace:FindFirstChild("Structures"), workspace:FindFirstChild("Walls") }
    for _, root in ipairs(roots) do
        if root then
            for _, m in ipairs(root:GetDescendants()) do
                if m:IsA("Model") and m.Name:lower():find("doorway", 1, true) then
                    list[#list + 1] = m
                end
            end
        end
    end
    -- 顺便收其它结构里的 doorway
    for _, m in ipairs(workspace:GetDescendants()) do
        if #list > 400 then break end
        if m:IsA("Model") and m.Name:lower():find("doorway", 1, true) then
            list[#list + 1] = m
        end
    end
    return list
end

-- 门洞中间的可通行块（CanCollide=false 的那块）
local function gateOf(dw)
    for _, p in ipairs(dw:GetDescendants()) do
        if p:IsA("BasePart") and not p.CanCollide then
            return p
        end
    end
    return nil
end

-- 通道方向：取 doorway 里两块最大的实心块，它们的连线就是通道轴
-- （Post 和 Body(cc=true) 在门洞两侧，中间那块 CanCollide=false 才是能穿的空洞）
local function passDir(dw, gate)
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
        axis = gate.CFrame.RightVector
        axis = Vector3.new(axis.X, 0, axis.Z)
        axis = axis.Magnitude > 0.3 and axis.Unit or Vector3.new(0, 0, 1)
    end

    -- 不猜方向，把轴交回去，由调用方按"从自己指向门洞再继续往前"来定
    return axis
end

-- 朝"穿过门洞"的方向：先对准门洞，再继续往前
local function passDirection(dw, gate)
    local axis = passDir(dw, gate)
    if not axis then return end
    local _, hrp = parts()
    if not hrp then return axis end
    local toMe = hrp.Position - gate.Position
    toMe = Vector3.new(toMe.X, 0, toMe.Z)
    if toMe.Magnitude < 0.3 then return axis end
    if toMe.Unit:Dot(axis) > 0 then
        return -axis
    end
    return axis
end

local function nearestDoorway()
    local _, hrp = parts()
    if not hrp then return end
    local best, bestD
    for _, dw in ipairs(allDoorways()) do
        local g = gateOf(dw)
        if g then
            local d = (g.Position - hrp.Position).Magnitude
            if d < 120 and (not bestD or d < bestD) then
                bestD, best = d, dw
            end
        end
    end
    return best, bestD
end

local function go()
    local char, hrp, hum = parts()
    if not (hrp and hum) then D.status = "没有角色" return end

    local dw, dist = nearestDoorway()
    if not dw then D.status = "附近 120 studs 内没有门洞" return end

    local gate = gateOf(dw)
    local dir = passDirection(dw, gate)
    if not dir then D.status = "门洞四周都被堵住" return end

    D.lastDoor = dw.Name

    -- 先走到门洞中心，再往通道方向多走 8 studs
    local target = gate.Position + dir * 8 + Vector3.new(0, 1, 0)
    local before = hrp.Position

    hum:MoveTo(gate.Position + Vector3.new(0, 1, 0))
    task.wait(0.6)
    hum:MoveTo(target)

    for i = 1, 14 do
        task.wait(0.2)
        if (hrp.Position - target).Magnitude < 2 then break end
    end

    local moved = (hrp.Position - before).Magnitude
    local passed = (hrp.Position - gate.Position):Dot(dir) > 1.5
    D.status = string.format("%s %s 位移%d %s", dw.Name, tostring(dir),
        math.floor(moved), passed and "穿过去了" or "没过去")
end

-- ───────── 面板 ─────────
local pg = LP:WaitForChild("PlayerGui")
local gui = Instance.new("ScreenGui")
gui.Name = "DoorNavHud"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 67

local frame = Instance.new("Frame")
frame.Size = UDim2.fromOffset(250, 82)
frame.Position = UDim2.fromOffset(12, 200)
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
title.Text = "门洞穿越"
title.Parent = frame

local function button(y, text, name)
    local b = Instance.new("TextButton")
    b.Name = name
    b.Size = UDim2.new(1, -16, 0, 22)
    b.Position = UDim2.fromOffset(8, y)
    b.BackgroundColor3 = Color3.fromRGB(30, 33, 40)
    b.BorderSizePixel = 0
    b.AutoButtonColor = false
    b.Font = Enum.Font.GothamMedium
    b.TextSize = 11
    b.TextColor3 = Color3.fromRGB(200, 205, 215)
    b.TextXAlignment = Enum.TextXAlignment.Left
    b.Text = "  " .. text
    b.Parent = frame
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, 5)
    c.Parent = b
    return b
end

local btnGo = button(26, "走到最近门洞  F1", "BtnGo")
local btnScan = button(50, "只扫描方向  F2", "BtnScan")

local info = Instance.new("TextLabel")
info.Name = "Info"
info.Size = UDim2.new(1, -16, 0, 18)
info.Position = UDim2.fromOffset(8, 74)
info.BackgroundTransparency = 1
info.Font = Enum.Font.Code
info.TextSize = 10
info.TextColor3 = Color3.fromRGB(140, 145, 158)
info.TextXAlignment = Enum.TextXAlignment.Left
info.Text = "待机"
info.Parent = frame

local function hud()
    info.Text = tostring(D.status)
end

local function scanOnly()
    local dw, dist = nearestDoorway()
    if not dw then D.status = "附近没有门洞" else
        local gate = gateOf(dw)
        local dir = passDirection(dw, gate)
        D.status = string.format("%s 距离%d 通道%s", dw.Name, math.floor(dist), tostring(dir))
    end
    hud()
end

local function runGo()
    if D.running then return end
    D.running = true
    D.status = "执行中..."
    hud()
    task.spawn(function()
        local ok, err = pcall(go)
        if not ok then D.status = "出错: " .. tostring(err) end
        D.running = false
        hud()
    end)
end

btnGo.MouseButton1Click:Connect(runGo)
btnScan.MouseButton1Click:Connect(scanOnly)

table.insert(D.conns, UIS.InputBegan:Connect(function(input, gp)
    if gp then return end
    if input.KeyCode == Enum.KeyCode.F1 then
        runGo()
    elseif input.KeyCode == Enum.KeyCode.F2 then
        scanOnly()
    end
end))

gui.Parent = pg

function D.Destroy()
    D.stopped = true
    for _, c in ipairs(D.conns) do pcall(function() c:Disconnect() end) end
    table.clear(D.conns)
    if gui then gui:Destroy() end
    if getgenv().__DoorNav == D then getgenv().__DoorNav = nil end
end

getgenv().__DoorNav = D
hud()
print("[DoorNav] loaded — F1 走到最近门洞")
