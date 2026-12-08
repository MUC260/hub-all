--[[
    features.luau  —  功能片段库（从 Scirpt-Source 那批源码提炼）
    ------------------------------------------------------------
    每个函数都自带清理，全部挂在 Features 表上，可单独 require / 内联使用。
    使用方式：script 顶部注入本文件 → Features.Fly.start(60)

    约定：
      · 所有开关型功能返回一个 handle，调用 handle:Stop() 即可完全还原
      · 所有连接集中在 Features._conns，Features.CleanAll() 一次清空
      · 不依赖任何 UI，不依赖远程库
]]

local Players      = game:GetService("Players")
local RunService   = game:GetService("RunService")
local UIS          = game:GetService("UserInputService")
local Lighting     = game:GetService("Lighting")
local StarterGui   = game:GetService("StarterGui")

local LP = Players.LocalPlayer

local Features = {}
Features._conns = {}

local function track(conn)
    table.insert(Features._conns, conn)
    return conn
end

function Features.CleanAll()
    for _, c in ipairs(Features._conns) do pcall(function() c:Disconnect() end) end
    table.clear(Features._conns)
end

function Features.Notify(title, text, dur)
    pcall(function()
        StarterGui:SetCore("SendNotification", {
            Title = title or "提示", Text = text or "", Duration = dur or 3,
        })
    end)
end

-- ───────────────────────────── 角色工具 ─────────────────────────────
function Features.Parts()
    local c = LP.Character
    if not c then return end
    return c, c:FindFirstChild("HumanoidRootPart"), c:FindFirstChildOfClass("Humanoid")
end

-- ───────────────────────────── 速度 ─────────────────────────────
-- 流派①：直接改 WalkSpeed（最稳，服务端常见唯一可见值）
function Features.SetWalkSpeed(v)
    local _, _, hum = Features.Parts()
    if hum then hum.WalkSpeed = v end
end

-- 流派②：TranslateBy 位移式疾跑（不进 WalkSpeed，很多反作弊看不见）
function Features.Sprint(speed)
    local on = true
    local conn = track(RunService.Heartbeat:Connect(function()
        if not on then return end
        local char, _, hum = Features.Parts()
        if char and hum and hum.MoveDirection.Magnitude > 0.05 then
            char:TranslateBy(hum.MoveDirection * (speed / 0.5))
        end
    end))
    return { Stop = function() on = false; if conn then conn:Disconnect() end end }
end

-- 流派③：只放大水平速度，保留重力（跑跳不受影响）
function Features.SpeedMultiplier(mult)
    local conn = track(RunService.Heartbeat:Connect(function()
        local _, hrp = Features.Parts()
        if not hrp then return end
        local v = hrp.AssemblyLinearVelocity
        local flat = Vector3.new(v.X, 0, v.Z)
        if flat.Magnitude > 0.1 then
            hrp.AssemblyLinearVelocity = Vector3.new(v.X * mult, v.Y, v.Z * mult)
        end
    end))
    return { Stop = function() if conn then conn:Disconnect() end end }
end

-- ───────────────────────────── 穿墙 ─────────────────────────────
function Features.Noclip()
    local on = true
    task.spawn(function()
        while on do
            local c = LP.Character
            if c then
                for _, p in ipairs(c:GetDescendants()) do
                    if p:IsA("BasePart") then p.CanCollide = false end
                end
            end
            task.wait(0.1)
        end
    end)
    return { Stop = function()
        on = false
        local c = LP.Character
        if c then
            for _, p in ipairs(c:GetDescendants()) do
                if p:IsA("BasePart") and p.Name ~= "HumanoidRootPart" then p.CanCollide = true end
            end
        end
    end }
end

-- ───────────────────────────── 无限跳 ─────────────────────────────
function Features.InfiniteJump()
    local on = true
    local conn = track(UIS.JumpRequest:Connect(function()
        if not on then return end
        local _, _, hum = Features.Parts()
        if hum then hum:ChangeState(Enum.HumanoidStateType.Jumping) end
    end))
    return { Stop = function() on = false; if conn then conn:Disconnect() end end }
end

-- ───────────────────────────── 飞行 ─────────────────────────────
-- 老派：BodyVelocity + BodyGyro（兼容性最好）
-- 关闭时必须 Destroy 两个约束，否则角色会一直飘
function Features.Fly(speed)
    speed = speed or 60
    local char, hrp, hum = Features.Parts()
    if not hrp then return end

    local on = true
    hum.PlatformStand = true

    local bv = Instance.new("BodyVelocity")
    bv.Name = "FeatFlyBV"
    bv.MaxForce = Vector3.new(1e6, 1e6, 1e6)
    bv.P = 1250
    bv.Velocity = Vector3.zero
    bv.Parent = hrp

    local bg = Instance.new("BodyGyro")
    bg.Name = "FeatFlyBG"
    bg.MaxTorque = Vector3.new(1e6, 1e6, 1e6)
    bg.P = 3000
    bg.D = 400
    bg.CFrame = hrp.CFrame
    bg.Parent = hrp

    local conn = track(RunService.RenderStepped:Connect(function()
        if not on or not bv.Parent then return end
        local cam = workspace.CurrentCamera
        local look = cam.CFrame.LookVector
        local right = cam.CFrame.RightVector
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

    return { Stop = function()
        on = false
        if conn then conn:Disconnect() end
        if bv then bv:Destroy() end
        if bg then bg:Destroy() end
        local _, _, h = Features.Parts()
        if h then
            h.PlatformStand = false
            pcall(function() h:ChangeState(Enum.HumanoidStateType.Freefall) end)
        end
    end, SetSpeed = function(v) speed = v end }
end

-- 新派：AlignPosition（更顺，指向性更稳，适合需要精确悬停的场景）
function Features.FlyAlign(speed)
    speed = speed or 60
    local char, hrp, hum = Features.Parts()
    if not hrp then return end

    local on = true
    hum.PlatformStand = true

    local att = Instance.new("Attachment")
    att.Parent = hrp

    local align = Instance.new("AlignPosition")
    align.Mode = Enum.PositionAlignmentMode.OneAttachment
    align.Attachment0 = att
    align.MaxForce = 1e6
    align.MaxVelocity = speed
    align.Responsiveness = 200
    align.Position = hrp.Position
    align.Parent = hrp

    local conn = track(RunService.RenderStepped:Connect(function()
        if not on then return end
        local cam = workspace.CurrentCamera
        local look = cam.CFrame.LookVector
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

    return { Stop = function()
        on = false
        if conn then conn:Disconnect() end
        if align then align:Destroy() end
        if att then att:Destroy() end
        local _, _, h = Features.Parts()
        if h then h.PlatformStand = false end
    end }
end

-- ───────────────────────────── ESP ─────────────────────────────
-- Highlight 版（最轻，轮廓 + 穿墙显示）
function Features.ESPHighlight(getTarget)
    local active = {}
    local on = true
    local conn = track(RunService.Heartbeat:Connect(function()
        if not on then return end
        local targets = getTarget and getTarget() or Players:GetPlayers()
        local alive = {}
        for _, pl in ipairs(targets) do
            if pl ~= LP and pl.Character then
                alive[pl.Character] = true
                if not active[pl.Character] then
                    local hl = Instance.new("Highlight")
                    hl.Name = "FeatESP"
                    hl.FillColor = Color3.fromRGB(255, 80, 80)
                    hl.FillTransparency = 0.6
                    hl.OutlineColor = Color3.fromRGB(255, 220, 220)
                    hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                    hl.Parent = pl.Character
                    active[pl.Character] = hl
                end
            end
        end
        for c, hl in pairs(active) do
            if not alive[c] or not c.Parent then
                if hl then hl:Destroy() end
                active[c] = nil
            end
        end
    end))
    return { Stop = function()
        on = false
        if conn then conn:Disconnect() end
        for c, hl in pairs(active) do
            if hl then hl:Destroy() end
            active[c] = nil
        end
    end }
end

-- ───────────────────────────── 传送 ─────────────────────────────
-- 直接写坐标（客户端权威时可用；服务器有位移校验会被拉回）
function Features.Teleport(pos)
    local _, hrp = Features.Parts()
    if hrp then hrp.CFrame = CFrame.new(pos) end
end

-- 分步传送（每步 26 studs / 0.09s，实测能穿过大多数位移校验）
function Features.TeleportSmooth(pos)
    local char, hrp, hum = Features.Parts()
    if not (hrp and char) then return end
    local goal = Vector3.new(pos.X, pos.Y, pos.Z)
    local ok = pcall(function() hum:ChangeState(Enum.HumanoidStateType.Physics) end)
    for _ = 1, 120 do
        local cur = hrp.Position
        local d = goal - cur
        if d.Magnitude < 4 then break end
        char:PivotTo(CFrame.new(cur + d.Unit * math.min(26, d.Magnitude)))
        task.wait(0.09)
    end
    if ok then pcall(function() hum:ChangeState(Enum.HumanoidStateType.GettingUp) end) end
end

-- 走到目标（最安全）
function Features.TeleportWalk(pos)
    local _, _, hum = Features.Parts()
    if hum then hum:MoveTo(pos + Vector3.new(0, 2, 0)) end
end

-- ───────────────────────────── 无敌 / 保血 ─────────────────────────────
function Features.GodMode()
    local on = true
    task.spawn(function()
        while on do
            local _, _, hum = Features.Parts()
            if hum then hum.Health = hum.MaxHealth end
            task.wait(0.1)
        end
    end)
    return { Stop = function() on = false end }
end

-- ───────────────────────────── 环境 ─────────────────────────────
function Features.NightVision()
    Lighting.Brightness = 2
    Lighting.ClockTime = 14
    Lighting.OutdoorAmbient = Color3.fromRGB(255, 255, 255)
    return { Stop = function()
        Lighting.Brightness = 1
        Lighting.OutdoorAmbient = Color3.fromRGB(128, 128, 128)
    end }
end

function Features.NoFog()
    local old = Lighting.FogEnd
    Lighting.FogEnd = 1e6
    return { Stop = function() Lighting.FogEnd = old end }
end

-- ───────────────────────────── 自动 / 循环 ─────────────────────────────
-- 通用自动执行器：每次执行一次 body，间隔 interval 秒
function Features.AutoLoop(body, interval, limit)
    interval = interval or 0.5
    limit = limit or math.huge
    local on = true
    local count = 0
    task.spawn(function()
        while on and count < limit do
            count = count + 1
            local ok, err = pcall(body)
            if not ok then warn("[Features.AutoLoop] " .. tostring(err)) end
            task.wait(interval)
        end
    end)
    return {
        Stop = function() on = false end,
        GetCount = function() return count end,
        IsRunning = function() return on end,
    }
end

-- 防 AFK（Roblox 20 分钟无输入会直接断线，跟游戏反作弊无关）
function Features.AntiAfk(minutes)
    minutes = minutes or 4
    local on = true
    local idleConn = LP.Idled:Connect(function()
        pcall(function()
            local VU = game:GetService("VirtualUser")
            VU:CaptureController()
            VU:Button2Down(Vector2.new(0, 0), workspace.CurrentCamera.CFrame)
            task.wait(0.1)
            VU:Button2Up(Vector2.new(0, 0), workspace.CurrentCamera.CFrame)
        end)
    end)
    task.spawn(function()
        local VIM = game:GetService("VirtualInputManager")
        while on do
            task.wait(minutes * 60)
            pcall(function()
                VIM:SendKeyEvent(true, Enum.KeyCode.RightShift, false, game)
                task.wait(0.08)
                VIM:SendKeyEvent(false, Enum.KeyCode.RightShift, false, game)
            end)
        end
    end)
    return { Stop = function()
        on = false
        if idleConn then idleConn:Disconnect() end
    end }
end

return Features
