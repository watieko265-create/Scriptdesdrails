--========================================================
-- aimlock.lua | DRX HUB V5.0 — SMOOTH HEAD AIMLOCK
-- Tanpa geter: priority Camera+300, hysteresis target,
-- smoothing posisi kepala & rotasi, kompatibel CamLock & ShadowBody
--========================================================

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local DRX = _G.DRX
if not DRX then return warn("[DRX][aimlock] hub belum siap") end

local Player = DRX.Player or Players.LocalPlayer
local PlayerGui = DRX.PlayerGui or Player:WaitForChild("PlayerGui")

DRX.ToggleHandlers = DRX.ToggleHandlers or {}

local CONFIG = {
    MaxRange = 400,
    SmoothSpeed = 14,          -- rotasi kamera
    TargetSmoothSpeed = 20,    -- smoothing titik bidik (kepala musuh)
    TargetHoldTime = 0.35,     -- tahan target agar tidak gonta-ganti/geter
    FOVDotMin = 0.15,          -- target harus di depan kamera
    ThirdPersonDist = 9,       -- jarak kamera saat CamLock ON
    CrosshairSize = 6,
    CrosshairColor = Color3.fromRGB(255, 60, 60),
    CrosshairOutline = Color3.fromRGB(255, 255, 255),
}

local WEAPON_KEYWORDS = {
    "revolver","shotgun","rifle","pistol","gun","senjata","senapan","sniper","smg","weapon"
}
local NON_WEAPON_KEYWORDS = {
    "pisau","knife","sekop","shovel","kantong","bag",
    "bandage","perban","snake","minyak","coal","batu",
    "gold","emas","dynamite","molotov","ammo","peluru","lantern"
}

local Runtime = {
    on = false,
    crosshairGui = nil,
    renderBindName = "DRX_Aimlock_Target",
    lastStep = 0,
    target = nil,
    targetHoldUntil = 0,
    smoothedAim = nil,
    smoothedTargetChar = nil,
}

local targetCache = {}
local lastScan = 0

-- Bersihkan sisa lama
pcall(function() RunService:UnbindFromRenderStep(Runtime.renderBindName) end)
local oldCross = PlayerGui:FindFirstChild("DRX_AimlockCrosshair")
if oldCross then oldCross:Destroy() end

local function getActiveChar()
    if DRX.GetActiveCharacter then
        local c = DRX.GetActiveCharacter()
        if c then return c end
    end
    local shadow = workspace:FindFirstChild("DRX_ShadowBody")
    if shadow then return shadow end
    return Player.Character
end

local function isWeaponEquipped()
    local char = getActiveChar()
    local tool = char and char:FindFirstChildOfClass("Tool")
    if not tool then return false end
    local name = string.lower(tool.Name or "")

    for _, bad in ipairs(NON_WEAPON_KEYWORDS) do
        if name:find(bad, 1, true) then return false end
    end
    for _, kw in ipairs(WEAPON_KEYWORDS) do
        if name:find(kw, 1, true) then return true end
    end
    if tool:GetAttribute("IsWeapon") == true or tool:GetAttribute("Weapon") == true then
        return true
    end
    return false
end

local function isFriendlyTarget(char)
    local plr = Players:GetPlayerFromCharacter(char)
    if plr then
        if plr == Player then return true end
        if plr.Team and Player.Team and plr.Team == Player.Team then return true end
        return false
    end
    local nm = string.lower(char.Name or "")
    for _, kw in ipairs({"banker","trader","shop","vendor","penjual","teller"}) do
        if nm:find(kw, 1, true) then return true end
    end
    return false
end

local function refreshTargets()
    local now = os.clock()
    if now - lastScan < 0.35 then return end
    lastScan = now
    targetCache = {}

    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= Player then
            local char = plr.Character
            local hum = char and char:FindFirstChildOfClass("Humanoid")
            local head = char and (char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart"))
            if char and hum and head and hum.Health > 0 and not isFriendlyTarget(char) then
                targetCache[#targetCache + 1] = {char = char, hum = hum, head = head}
            end
        end
    end

    local ok, desc = pcall(function() return workspace:GetDescendants() end)
    if ok then
        for _, obj in ipairs(desc) do
            if obj:IsA("Model") and obj.Name ~= "DRX_ShadowBody" then
                local hum = obj:FindFirstChildOfClass("Humanoid")
                if hum and hum.Health > 0 then
                    local plr = Players:GetPlayerFromCharacter(obj)
                    if not plr and not isFriendlyTarget(obj) then
                        local head = obj:FindFirstChild("Head") or obj:FindFirstChild("HumanoidRootPart") or obj.PrimaryPart
                        if head then
                            targetCache[#targetCache + 1] = {char = obj, hum = hum, head = head}
                        end
                    end
                end
            end
        end
    end
end

local function isTargetValid(t, myChar, camPos, camLook)
    if not t or not t.char or not t.char.Parent then return false end
    if not t.hum or t.hum.Health <= 0 then return false end
    if not t.head or not t.head.Parent then return false end
    if t.char == myChar then return false end
    local pos = t.head.Position
    local dist = (pos - camPos).Magnitude
    if dist > CONFIG.MaxRange or dist < 0.5 then return false end
    local dot = camLook:Dot((pos - camPos).Unit)
    return dot > -0.05 -- jangan lock yang terlalu di belakang
end

local function pickTarget(myChar, camPos, camLook)
    refreshTargets()
    local now = os.clock()

    -- Hysteresis: pertahankan target lama jika masih valid
    if Runtime.target and now < Runtime.targetHoldUntil then
        if isTargetValid(Runtime.target, myChar, camPos, camLook) then
            return Runtime.target
        end
    end

    local best, bestScore = nil, math.huge
    for _, t in ipairs(targetCache) do
        if isTargetValid(t, myChar, camPos, camLook) then
            local pos = t.head.Position
            local dist = (pos - camPos).Magnitude
            local dot = camLook:Dot((pos - camPos).Unit)
            if dot >= CONFIG.FOVDotMin then
                local score = dist * 0.02 + (1 - dot) * 2.0
                if score < bestScore then
                    bestScore = score
                    best = t
                end
            end
        end
    end

    if best then
        Runtime.target = best
        Runtime.targetHoldUntil = now + CONFIG.TargetHoldTime
        if Runtime.smoothedTargetChar ~= best.char then
            Runtime.smoothedTargetChar = best.char
            Runtime.smoothedAim = best.head.Position
        end
    else
        Runtime.target = nil
        Runtime.smoothedTargetChar = nil
        Runtime.smoothedAim = nil
    end

    return best
end

local function createCrosshair()
    if Runtime.crosshairGui and Runtime.crosshairGui.Parent then return end
    local gui = Instance.new("ScreenGui")
    gui.Name = "DRX_AimlockCrosshair"
    gui.ResetOnSpawn = false
    gui.IgnoreGuiInset = true
    gui.DisplayOrder = 150
    gui.Parent = PlayerGui
    Runtime.crosshairGui = gui

    local dot = Instance.new("Frame")
    dot.AnchorPoint = Vector2.new(0.5, 0.5)
    dot.Position = UDim2.fromScale(0.5, 0.5)
    dot.Size = UDim2.fromOffset(CONFIG.CrosshairSize, CONFIG.CrosshairSize)
    dot.BackgroundColor3 = CONFIG.CrosshairColor
    dot.BorderSizePixel = 0
    dot.ZIndex = 200
    dot.Parent = gui
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(1, 0)
    corner.Parent = dot
    local stroke = Instance.new("UIStroke")
    stroke.Color = CONFIG.CrosshairOutline
    stroke.Thickness = 1.5
    stroke.Parent = dot
end

local function setCrosshairVisible(v)
    if Runtime.crosshairGui then Runtime.crosshairGui.Enabled = v end
end

local function destroyCrosshair()
    if Runtime.crosshairGui then
        pcall(function() Runtime.crosshairGui:Destroy() end)
        Runtime.crosshairGui = nil
    end
end

local function computeDesiredCamera(myChar, myHRP, myHead, aimPoint, cam, camLockOn)
    local camPos, upVec

    if camLockOn then
        -- Third-person stabil: posisi kamera dihitung dari posisi pemain & target (bukan dari LookVector frame lalu)
        local headPos = myHead and myHead.Position or myHRP.Position
        local flat = Vector3.new(aimPoint.X - headPos.X, 0, aimPoint.Z - headPos.Z)
        if flat.Magnitude < 0.1 then
            flat = Vector3.new(myHRP.CFrame.LookVector.X, 0, myHRP.CFrame.LookVector.Z)
        end
        if flat.Magnitude < 0.1 then flat = Vector3.new(0, 0, -1) end
        flat = flat.Unit

        local focus = headPos + Vector3.new(0, 1.2, 0)
        local desiredPos = focus - flat * CONFIG.ThirdPersonDist

        local params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Blacklist
        params.FilterDescendantsInstances = {myChar, workspace:FindFirstChild("DRX_ShadowBody"), Player.Character}
        local ray = workspace:Raycast(focus, desiredPos - focus, params)
        if ray then
            desiredPos = ray.Position + ray.Normal * 0.4
        end
        camPos = desiredPos

        local dir = aimPoint - camPos
        upVec = (math.abs(dir.Unit.Y) > 0.985) and Vector3.new(1, 0, 0) or Vector3.new(0, 1, 0)
        return CFrame.lookAt(camPos, aimPoint, upVec)
    else
        -- Kamera default/first-person: pertahankan posisi kamera, hanya rotasi menghadap kepala
        camPos = cam.CFrame.Position
        local dir = aimPoint - camPos
        upVec = (math.abs(dir.Unit.Y) > 0.985) and cam.CFrame.RightVector or Vector3.new(0, 1, 0)
        return CFrame.lookAt(camPos, aimPoint, upVec)
    end
end

local function aimStep()
    if not Runtime.on then return end
    if not isWeaponEquipped() then
        setCrosshairVisible(false)
        return
    end

    local cam = workspace.CurrentCamera
    if not cam then return end

    local myChar = getActiveChar()
    local myHRP = myChar and myChar:FindFirstChild("HumanoidRootPart")
    local myHead = myChar and (myChar:FindFirstChild("Head") or myHRP)
    if not myChar or not myHRP or not myHead then
        setCrosshairVisible(false)
        return
    end

    local target = pickTarget(myChar, cam.CFrame.Position, cam.CFrame.LookVector)
    if not target or not target.head then
        setCrosshairVisible(false)
        return
    end

    setCrosshairVisible(true)

    local now = os.clock()
    local dt = math.clamp(now - Runtime.lastStep, 0.001, 0.1)
    Runtime.lastStep = now

    -- Smoothing titik bidik (kepala musuh) agar tidak geter mengikuti bobbing animasi
    if not Runtime.smoothedAim then
        Runtime.smoothedAim = target.head.Position
    else
        local tAlpha = 1 - math.exp(-CONFIG.TargetSmoothSpeed * dt)
        Runtime.smoothedAim = Runtime.smoothedAim:Lerp(target.head.Position, tAlpha)
    end

    local camLockOn = DRX.ToggleState and DRX.ToggleState.CamLock == true
    local desiredCF = computeDesiredCamera(myChar, myHRP, myHead, Runtime.smoothedAim, cam, camLockOn)

    local rotAlpha = 1 - math.exp(-CONFIG.SmoothSpeed * dt)
    local newCF = cam.CFrame:Lerp(desiredCF, rotAlpha)
    -- Pastikan posisi tetap valid & tidak roll: bangun ulang lookAt dengan posisi hasil & up world Y
    local finalPos = camLockOn and desiredCF.Position or cam.CFrame.Position
    local dir = Runtime.smoothedAim - finalPos
    if dir.Magnitude > 0.5 then
        local up = (math.abs(dir.Unit.Y) > 0.985) and Vector3.new(1, 0, 0) or Vector3.new(0, 1, 0)
        cam.CFrame = CFrame.lookAt(finalPos, finalPos + (newCF.LookVector * 10), up)
    end
end

local function activate()
    if Runtime.on then return true end
    Runtime.on = true
    Runtime.lastStep = os.clock()

    createCrosshair()
    setCrosshairVisible(false)

    pcall(function() RunService:UnbindFromRenderStep(Runtime.renderBindName) end)
    -- Priority +300: setelah camera.lua (+100) & semua script kamera game -> tidak geter
    RunService:BindToRenderStep(
        Runtime.renderBindName,
        Enum.RenderPriority.Camera.Value + 300,
        aimStep
    )

    if DRX.Notify then DRX.Notify("🎯 Aimlock Kepala ON — bidik halus otomatis saat pegang senjata") end
    return true
end

local function deactivate()
    Runtime.on = false
    Runtime.target = nil
    Runtime.smoothedAim = nil
    Runtime.smoothedTargetChar = nil

    pcall(function() RunService:UnbindFromRenderStep(Runtime.renderBindName) end)
    destroyCrosshair()

    if DRX.Notify then DRX.Notify("🎯 Aimlock Kepala OFF") end
    return true
end

DRX.ToggleHandlers.AimLock = function(state)
    if state then return activate() else return deactivate() end
end

local prevCleanup = DRX.CleanupBackend
DRX.CleanupBackend = function(...)
    if prevCleanup then pcall(prevCleanup, ...) end
    deactivate()
end

DRX.AimlockActive = function() return Runtime.on end
DRX.AimlockGetTarget = function() return Runtime.target end

print("[DRX][aimlock] aimlock.lua loaded (SMOOTH NO-JITTER).")
