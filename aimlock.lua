--========================================================
-- aimlock.lua | DRX HUB V5.0
-- Aimlock Kepala: aktif hanya saat pegang senjata & ada musuh
-- Tanpa rotate HumanoidRootPart, tanpa LockCenter mouse
--========================================================

local DRX = _G.DRX
if not DRX then
    warn("[DRX][aimlock] core.lua belum di-load.")
    return
end

local Players = game:GetService("Players")
local RunService = DRX.RunService or game:GetService("RunService")

local Player = DRX.Player or Players.LocalPlayer
local PlayerGui = DRX.PlayerGui or Player:WaitForChild("PlayerGui")

DRX.ToggleHandlers = DRX.ToggleHandlers or {}

local CONFIG = {
    MaxRange = 350,
    SmoothSpeed = 10,          -- makin besar makin cepat lock
    CrosshairSize = 6,
    CrosshairColor = Color3.fromRGB(255, 60, 60),
    CrosshairOutline = Color3.fromRGB(255, 255, 255),
    IgnoreTeam = true,
    IgnoreFriendlyNames = {"banker","trader","shop","vendor","penjual","teller"},
}

local WEAPON_KEYWORDS = {
    "revolver","shotgun","rifle","pistol","gun","senjata","senapan",
    "sniper","smg","machine","firearm","weapon"
}
local NON_WEAPON_KEYWORDS = {
    "pisau","knife","sekop","shovel","kantong","bag",
    "bandage","perban","snake","minyak","coal","batu",
    "gold","emas","dynamite","molotov","ammo","peluru","lantern"
}

local Runtime = {
    on = false,
    crosshairGui = nil,
    crosshairDot = nil,
    crosshairLines = {},
    renderBindName = "DRX_Aimlock_Target",
    lastStep = 0,
}

local targetCache = {}
local lastScan = 0

-- Bersihkan sisa sesi lama
pcall(function() RunService:UnbindFromRenderStep(Runtime.renderBindName) end)
local oldCross = PlayerGui:FindFirstChild("DRX_AimlockCrosshair")
if oldCross then oldCross:Destroy() end

local function getEquippedTool()
    local char = Player.Character
    if not char then return nil end
    return char:FindFirstChildOfClass("Tool")
end

local function isWeaponEquipped()
    local tool = getEquippedTool()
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
        if CONFIG.IgnoreTeam and plr.Team and Player.Team and plr.Team == Player.Team then
            return true
        end
        return false
    end
    local nm = string.lower(char.Name or "")
    for _, friendly in ipairs(CONFIG.IgnoreFriendlyNames) do
        if nm:find(friendly, 1, true) then return true end
    end
    return false
end

local function refreshTargets()
    local now = os.clock()
    if now - lastScan < 0.6 then return end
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
        local myChar = Player.Character
        for _, obj in ipairs(desc) do
            if obj:IsA("Model") and obj ~= myChar and not obj:IsDescendantOf(myChar or workspace) then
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

local function findTarget()
    refreshTargets()

    local myChar = Player.Character
    local myHrp = myChar and myChar:FindFirstChild("HumanoidRootPart")
    local cam = workspace.CurrentCamera
    if not myHrp or not cam then return nil end

    local camPos = cam.CFrame.Position
    local camLook = cam.CFrame.LookVector
    local myPos = myHrp.Position

    local best, bestScore = nil, math.huge

    for _, t in ipairs(targetCache) do
        if t.char ~= myChar and t.head and t.head.Parent and t.hum and t.hum.Health > 0 then
            local pos = t.head.Position
            local dist = (pos - myPos).Magnitude
            if dist > 0.5 and dist <= CONFIG.MaxRange then
                local toTarget = pos - camPos
                local mag = toTarget.Magnitude
                if mag > 0.5 then
                    local dot = camLook:Dot(toTarget.Unit)
                    -- hanya target di depan kamera (hindari lock ke belakang -> layar muter/stuck)
                    if dot > -0.2 then
                        local score = dist * 0.02 + (1 - dot) * 2.5
                        if score < bestScore then
                            bestScore = score
                            best = t
                        end
                    end
                end
            end
        end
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
    dot.Name = "Dot"
    dot.AnchorPoint = Vector2.new(0.5, 0.5)
    dot.Position = UDim2.fromScale(0.5, 0.5)
    dot.Size = UDim2.fromOffset(CONFIG.CrosshairSize, CONFIG.CrosshairSize)
    dot.BackgroundColor3 = CONFIG.CrosshairColor
    dot.BorderSizePixel = 0
    dot.ZIndex = 200
    dot.Parent = gui
    Runtime.crosshairDot = dot

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(1, 0)
    corner.Parent = dot

    local stroke = Instance.new("UIStroke")
    stroke.Color = CONFIG.CrosshairOutline
    stroke.Thickness = 1.5
    stroke.Parent = dot

    Runtime.crosshairLines = {}
    for i = 1, 4 do
        local line = Instance.new("Frame")
        line.AnchorPoint = Vector2.new(0.5, 0.5)
        line.Position = UDim2.fromScale(0.5, 0.5)
        line.BackgroundColor3 = CONFIG.CrosshairColor
        line.BorderSizePixel = 0
        line.ZIndex = 200
        if i == 1 then
            line.Size = UDim2.fromOffset(2, 8)
            line.Position = UDim2.new(0.5, 0, 0.5, -10)
        elseif i == 2 then
            line.Size = UDim2.fromOffset(2, 8)
            line.Position = UDim2.new(0.5, 0, 0.5, 10)
        elseif i == 3 then
            line.Size = UDim2.fromOffset(8, 2)
            line.Position = UDim2.new(0.5, -10, 0.5, 0)
        else
            line.Size = UDim2.fromOffset(8, 2)
            line.Position = UDim2.new(0.5, 10, 0.5, 0)
        end
        line.Parent = gui
        Runtime.crosshairLines[i] = line
    end
end

local function setCrosshairVisible(v)
    if Runtime.crosshairGui then
        Runtime.crosshairGui.Enabled = v
    end
end

local function destroyCrosshair()
    if Runtime.crosshairGui then
        pcall(function() Runtime.crosshairGui:Destroy() end)
        Runtime.crosshairGui = nil
        Runtime.crosshairDot = nil
        Runtime.crosshairLines = {}
    end
end

local function aimStep()
    if not Runtime.on then return end

    -- Pemicu: harus pegang senjata
    if not isWeaponEquipped() then
        setCrosshairVisible(false)
        return
    end

    local cam = workspace.CurrentCamera
    if not cam then return end

    local target = findTarget()
    if not target or not target.head then
        -- tidak ada musuh -> biarkan kamera bebas (tidak stuck)
        setCrosshairVisible(false)
        return
    end

    setCrosshairVisible(true)

    local camPos = cam.CFrame.Position
    local targetPos = target.head.Position
    local dir = targetPos - camPos
    if dir.Magnitude < 1 then return end

    local unit = dir.Unit
    local up = Vector3.new(0, 1, 0)
    -- Hindari degenerate kalau target vertikal lurus
    if math.abs(unit.Y) > 0.98 then
        up = Vector3.new(1, 0, 0)
    end

    local desired = CFrame.lookAt(camPos, targetPos, up)

    local now = os.clock()
    local dt = math.clamp(now - Runtime.lastStep, 0, 0.1)
    Runtime.lastStep = now
    local alpha = 1 - math.exp(-CONFIG.SmoothSpeed * dt)

    cam.CFrame = cam.CFrame:Lerp(desired, alpha)
end

local function activate()
    if Runtime.on then return true end
    Runtime.on = true
    Runtime.lastStep = os.clock()

    createCrosshair()
    setCrosshairVisible(false)

    pcall(function() RunService:UnbindFromRenderStep(Runtime.renderBindName) end)
    RunService:BindToRenderStep(
        Runtime.renderBindName,
        Enum.RenderPriority.Camera.Value + 1,
        aimStep
    )

    if DRX.Notify then DRX.Notify("🎯 Aimlock Kepala ON (aktif saat pegang senjata + ada musuh)") end
    return true
end

local function deactivate()
    Runtime.on = false

    pcall(function() RunService:UnbindFromRenderStep(Runtime.renderBindName) end)
    destroyCrosshair()

    if DRX.Notify then DRX.Notify("🎯 Aimlock Kepala OFF") end
    return true
end

DRX.ToggleHandlers.AimLock = function(state)
    if state then
        return activate()
    else
        return deactivate()
    end
end

local prevCleanup = DRX.CleanupBackend
DRX.CleanupBackend = function(...)
    if prevCleanup then pcall(prevCleanup, ...) end
    deactivate()
end

DRX.AimlockActive = function() return Runtime.on end
DRX.AimlockGetTarget = function()
    if not Runtime.on then return nil end
    return findTarget()
end

print("[DRX][aimlock] aimlock.lua loaded.")
