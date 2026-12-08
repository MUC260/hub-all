--[[
    aimbot.luau  —  自动瞄准 / 子弹追踪（通用版）

    ────────────────────────────────────────────────────────────
    三种工作模式，按游戏实现挑一个就能用：

    silent  ── 不改你的视角，只 hook 鼠标命中点。
               开枪瞬间游戏读 mouse.Hit / mouse.UnitRay 时，
               悄悄返回目标坐标 → 子弹飞向敌人，你屏幕上准心没动。
               最隐蔽，适合大多数 FPS（依赖游戏用 mouse.Hit 决定弹道）。

    camera  ── 把相机直接锁到目标身上。最直观、兼容性最好，
               但画面会跟着甩，别人通过观战能看出来。

    mouse   ── 用 mousemoverel 把准心滑到目标屏幕坐标上。
               折中：视角有动但幅度小，不依赖 hook。

    ────────────────────────────────────────────────────────────
    用法：

        local Aim = loadstring(readfile("aimbot.luau"))()   -- 或直接内联返回表

        Aim.Start({
            mode      = "silent",     -- silent / camera / mouse
            fov       = 220,          -- 屏幕像素半径，越小越像人
            part      = "Head",       -- Head / HumanoidRootPart / UpperTorso
            wallCheck = true,         -- 只锁看得见的人
            teamCheck = true,         -- 不锁队友
            prediction= 0.12,         -- 提前量（秒），打移动目标用
            maxDist   = 600,          -- studs
            smooth    = 0.25,         -- camera 模式的跟随柔和度 0~1，越小越跟手
        })

        Aim.Set({ part = "HumanoidRootPart" })   -- 运行中改参数
        Aim.Toggle()                             -- 开关
        Aim.Stop()                               -- 完全卸载（还原 hook）

    ────────────────────────────────────────────────────────────
    自定义目标过滤：

        Aim.filter = function(pl)      -- 返回 false 就跳过这个人
            return not pl:GetAttribute("Spectating")
        end

    ────────────────────────────────────────────────────────────
    注意：silent 模式对"客户端决定弹道"的游戏有效。
    如果这个游戏是服务器端算弹道（你发的是方向向量而不是鼠标位置），
    换用 Aim.InstallRemoteHook(remote) —— 见文件末尾的辅助函数。
]]

local Players     = game:GetService("Players")
local RunService  = game:GetService("RunService")
local UIS         = game:GetService("UserInputService")
local Workspace   = game:GetService("Workspace")
local StarterGui  = game:GetService("StarterGui")

local LP    = Players.LocalPlayer
local CAM   = Workspace.CurrentCamera
local MOUSE = LP:GetMouse()

local Aim = {}

Aim.cfg = {
    mode       = "silent",
    fov        = 220,
    part       = "Head",
    wallCheck  = true,
    teamCheck  = true,
    prediction = 0.12,
    maxDist    = 600,
    smooth     = 0.25,
    visibleOnly = true,
    showFov    = true,
}

Aim.enabled  = false
Aim.running  = false
Aim.target   = nil
Aim.targetPl = nil
Aim.filter   = nil
Aim._conns   = {}
Aim._hooks   = {}

-- ─────────────────────────── 工具 ───────────────────────────
local function notify(text)
    pcall(function()
        StarterGui:SetCore("SendNotification", { Title = "Aimbot", Text = text, Duration = 2 })
    end)
end

local function track(c)
    table.insert(Aim._conns, c)
    return c
end

local function rayParams(exclude)
    local p = RaycastParams.new()
    p.FilterType = Enum.RaycastFilterType.Exclude
    local list = { LP.Character }
    if exclude then table.insert(list, exclude) end
    p.FilterDescendantsInstances = list
    return p
end

local function isTeammate(pl)
    if not Aim.cfg.teamCheck then return false end
    local myChar, myHum = LP.Character, LP.Character and LP.Character:FindFirstChildOfClass("Humanoid")
    local theirChar, theirHum = pl.Character, pl.Character and pl.Character:FindFirstChildOfClass("Humanoid")
    if not (myHum and theirHum) then return false end
    -- 多数游戏用 Team 对象，少数用 Player.TeamColor / 属性
    if LP.Team and pl.Team and LP.Team == pl.Team then return true end
    local myRank = LP:GetAttribute("Team") or LP:GetAttribute("TeamId")
    local otherRank = pl:GetAttribute("Team") or pl:GetAttribute("TeamId")
    if myRank ~= nil and otherRank ~= nil and myRank == otherRank then return true end
    return false
end

-- 取瞄准点：带移动预判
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

local function visible(pos, char)
    if not Aim.cfg.wallCheck then return true end
    local origin = CAM.CFrame.Position
    local dir = pos - origin
    local hit = Workspace:Raycast(origin, dir, rayParams(char))
    if not hit then return true end
    return hit.Instance:IsDescendantOf(char)
end

-- ─────────────────────────── 选目标 ───────────────────────────
function Aim.FindTarget()
    local center = Vector2.new(CAM.ViewportSize.X / 2, CAM.ViewportSize.Y / 2)
    local best, bestScore, bestPl, bestPartPos = nil, math.huge, nil, nil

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
                if pos and (CAM.CFrame.Position - pos).Magnitude <= Aim.cfg.maxDist then
                    local sp, onScreen = CAM:WorldToViewportPoint(pos)
                    if onScreen then
                        local d = (Vector2.new(sp.X, sp.Y) - center).Magnitude
                        if d <= Aim.cfg.fov and (not Aim.cfg.visibleOnly or visible(pos, char)) then
                            if d < bestScore then
                                bestScore, best, bestPl, bestPartPos = d, part, pl, pos
                            end
                        end
                    end
                end
            end
        end
    end

    Aim.target, Aim.targetPl, Aim._targetPos = best, bestPl, bestPartPos
    return best, bestPartPos
end

-- ─────────────────────────── hook：silent 模式 ───────────────────────────
local function installSilent()
    if Aim._hooks.silent then return end

    local oldIndex
    oldIndex = hookmetamethod(game, "__index", function(self, key)
        if Aim.enabled and Aim.cfg.mode == "silent" and self == MOUSE then
            local pos = Aim._targetPos
            if pos then
                if key == "Hit" then
                    return CFrame.new(pos)
                elseif key == "Target" then
                    return Aim.target
                elseif key == "UnitRay" then
                    return Ray.new(CAM.CFrame.Position, (pos - CAM.CFrame.Position).Unit)
                end
            end
        end
        return oldIndex(self, key)
    end)

    Aim._hooks.silent = oldIndex
end

-- 如果游戏用相机射线决定弹道，用这个替换（或同时开）
function Aim.InstallCameraRayHook()
    local oldScreenPoint
    oldScreenPoint = hookfunction(CAM.ScreenPointToRay, function(self, x, y)
        local pos = Aim._targetPos
        if Aim.enabled and Aim.cfg.mode == "silent" and pos then
            return Ray.new(self.CFrame.Position, (pos - self.CFrame.Position).Unit)
        end
        return oldScreenPoint(self, x, y)
    end)

    local oldViewportPoint
    oldViewportPoint = hookfunction(CAM.ViewportPointToRay, function(self, x, y)
        local pos = Aim._targetPos
        if Aim.enabled and Aim.cfg.mode == "silent" and pos then
            return Ray.new(self.CFrame.Position, (pos - self.CFrame.Position).Unit)
        end
        return oldViewportPoint(self, x, y)
    end)

    Aim._hooks.screenRay = { oldScreenPoint, oldViewportPoint }
end

-- ─────────────────────────── hook：远程改方向（服务器算弹道时） ───────────────────────────
-- 用法：Aim.InstallRemoteHook(ReplicatedStorage.Weapon.Fire)
-- 会把该 remote 参数里的第一个 Vector3 / CFrame 换成"朝向目标"的坐标
function Aim.InstallRemoteHook(remote)
    if typeof(remote) ~= "Instance" or not (remote:IsA("RemoteEvent") or remote:IsA("UnreliableRemoteEvent")) then
        return notify("RemoteHook 需要传 RemoteEvent")
    end

    local oldFire
    oldFire = hookfunction(remote.FireServer, function(self, ...)
        local args = { ... }
        local pos = Aim._targetPos
        if Aim.enabled and pos then
            local origin = CAM.CFrame.Position
            local dir = (pos - origin)
            for i = 1, #args do
                local v = args[i]
                if typeof(v) == "Vector3" then
                    -- 方向量（长度通常 <100）→ 换成单位方向；位置量 → 换成目标附近
                    if v.Magnitude < 100 then
                        args[i] = dir.Unit * v.Magnitude
                    else
                        args[i] = pos
                    end
                elseif typeof(v) == "CFrame" then
                    args[i] = CFrame.lookAt(origin, pos)
                end
            end
        end
        return oldFire(self, table.unpack(args))
    end)

    Aim._hooks.remote = oldFire
    notify("Remote hook 已挂上：" .. remote.Name)
end

-- ─────────────────────────── FOV 圆环（可视化） ───────────────────────────
local fovGui, fovRing

local function buildFov()
    local pg = LP:FindFirstChild("PlayerGui")
    if not pg then return end

    fovGui = Instance.new("ScreenGui")
    fovGui.Name = "AimFovGui"
    fovGui.ResetOnSpawn = false
    fovGui.IgnoreGuiInset = true
    fovGui.DisplayOrder = 60

    fovRing = Instance.new("Frame")
    fovRing.Name = "Ring"
    fovRing.AnchorPoint = Vector2.new(0.5, 0.5)
    fovRing.Position = UDim2.fromScale(0.5, 0.5)
    fovRing.Size = UDim2.fromOffset(Aim.cfg.fov * 2, Aim.cfg.fov * 2)
    fovRing.BackgroundTransparency = 1
    fovRing.Parent = fovGui

    local uiStroke = Instance.new("UIStroke")
    uiStroke.Color = Color3.fromRGB(120, 200, 255)
    uiStroke.Thickness = 1
    uiStroke.Transparency = 0.45
    uiStroke.Parent = fovRing

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(1, 0)
    corner.Parent = fovRing

    fovGui.Parent = pg
end

local function updateFov()
    if not fovRing then return end
    fovRing.Visible = Aim.cfg.showFov and Aim.enabled
    fovRing.Size = UDim2.fromOffset(Aim.cfg.fov * 2, Aim.cfg.fov * 2)
end

-- ─────────────────────────── 主循环 ───────────────────────────
local function step(dt)
    if not Aim.enabled then return end
    if not (LP.Character and LP.Character:FindFirstChildOfClass("Humanoid")) then return end

    local part, pos = Aim.FindTarget()
    updateFov()
    if not (part and pos) then return end

    if Aim.cfg.mode == "camera" then
        local goal = CFrame.lookAt(CAM.CFrame.Position, pos)
        local k = math.clamp(1 - Aim.cfg.smooth, 0.01, 1)
        CAM.CFrame = CAM.CFrame:Lerp(goal, k)

    elseif Aim.cfg.mode == "mouse" then
        local sp = CAM:WorldToViewportPoint(pos)
        local center = Vector2.new(CAM.ViewportSize.X / 2, CAM.ViewportSize.Y / 2)
        local delta = Vector2.new(sp.X, sp.Y) - center
        if delta.Magnitude > 1 then
            local k = math.clamp(1 - Aim.cfg.smooth, 0.01, 1)
            mousemoverel(delta.X * k, delta.Y * k)
        end
    end
    -- silent 模式不需要每帧动视角，hook 里已经处理
end

-- ─────────────────────────── 对外接口 ───────────────────────────
function Aim.Start(cfg)
    if cfg then
        for k, v in pairs(cfg) do Aim.cfg[k] = v end
    end

    if Aim.cfg.showFov and not fovGui then buildFov() end

    if Aim.cfg.mode == "silent" then
        installSilent()
    end

    if not Aim.running then
        Aim.running = true
        track(RunService.RenderStepped:Connect(step))
    end

    Aim.enabled = true
    updateFov()
    notify("已开启（" .. tostring(Aim.cfg.mode) .. "）")
    return Aim
end

function Aim.Set(cfg)
    for k, v in pairs(cfg or {}) do Aim.cfg[k] = v end
    updateFov()
    return Aim
end

function Aim.Toggle()
    Aim.enabled = not Aim.enabled
    if Aim.enabled and not Aim.running then Aim.Start() end
    updateFov()
    notify(Aim.enabled and "已开启" or "已关闭")
end

function Aim.Stop()
    Aim.enabled = false

    for _, c in ipairs(Aim._conns) do pcall(function() c:Disconnect() end) end
    table.clear(Aim._conns)
    Aim.running = false

    -- 还原 hook
    if Aim._hooks.silent then
        pcall(function()
            hookmetamethod(game, "__index", Aim._hooks.silent)
        end)
        Aim._hooks.silent = nil
    end
    if Aim._hooks.screenRay then
        pcall(function()
            hookfunction(CAM.ScreenPointToRay, Aim._hooks.screenRay[1])
            hookfunction(CAM.ViewportPointToRay, Aim._hooks.screenRay[2])
        end)
        Aim._hooks.screenRay = nil
    end
    if Aim._hooks.remote and Aim._remoteRef then
        pcall(function() hookfunction(Aim._remoteRef.FireServer, Aim._hooks.remote) end)
        Aim._hooks.remote = nil
    end

    if fovGui then fovGui.Enabled = false end
    notify("已卸载，hook 已还原")
end

-- 热键：按住右键锁人（和其他游戏的右键瞄准不冲突时用）
UIS.InputBegan:Connect(function(input, gp)
    if gp then return end
    if input.UserInputType == Enum.UserInputType.MouseButton2 and UIS:IsKeyDown(Enum.KeyCode.LeftAlt) then
        Aim.Toggle()
    end
end)

return Aim
