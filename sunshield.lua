--========================================================
-- sunshield.lua | DRX HUB V5.0 — SPLIT BODY GOD MODE
-- Tubuh asli di rumah/safe (server detek di rumah)
-- Shadow Body (clone lokal) kebal dikontrol di luar
--========================================================

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")

local DRX = _G.DRX
if not DRX then return warn("[DRX][sunshield] hub belum siap") end

local Player = DRX.Player or Players.LocalPlayer
DRX.ToggleHandlers = DRX.ToggleHandlers or {}

local CONFIG = {
    MaxHealthTarget = 10000000,
    CloneWalkSpeed = 60,
    CloneJumpPower = 95,
    SafeKeywords = {"safe","bank","home","rumah","base","spawn","train","kereta","cabin","room"},
}

local Runtime = {
    on = false,
    realChar = nil,
    realHRP = nil,
    realHum = nil,
    clone = nil,
    cloneHRP = nil,
    cloneHum = nil,
    homeCF = nil,
    conns = {},
    hbConn = nil,
}

local function getRealParts()
    local c = Player.Character
    if not c then return nil end
    return c, c:FindFirstChild("HumanoidRootPart"), c:FindFirstChildOfClass("Humanoid")
end

-- Cari lokasi aman / rumah / bank
local function findHomeCF()
    local char, hrp = getRealParts()
    local bestCF, bestDist = nil, math.huge
    local myPos = hrp and hrp.Position or Vector3.zero

    for _, obj in ipairs(workspace:GetDescendants()) do
        if obj:IsA("BasePart") or obj:IsA("Model") then
            local nm = string.lower(obj.Name or "")
            for _, kw in ipairs(CONFIG.SafeKeywords) do
                if nm:find(kw, 1, true) then
                    local cf
                    if obj:IsA("Model") then
                        local ok, pivot = pcall(function() return obj:GetPivot() end)
                        if ok and pivot then cf = pivot end
                    elseif obj:IsA("BasePart") then
                        cf = obj.CFrame
                    end
                    if cf then
                        local dist = (cf.Position - myPos).Magnitude
                        if dist < bestDist then
                            bestDist = dist
                            bestCF = cf * CFrame.new(0, 3, 0)
                        end
                    end
                end
            end
        end
    end

    if bestCF then return bestCF end

    local spawnLoc = workspace:FindFirstChildOfClass("SpawnLocation")
    if spawnLoc then return spawnLoc.CFrame * CFrame.new(0, 3, 0) end

    if hrp then return hrp.CFrame end
    return CFrame.new(0, 10, 0)
end

local function protectHumanoid(hum)
    if not hum then return end
    pcall(function()
        hum.MaxHealth = CONFIG.MaxHealthTarget
        hum.Health = CONFIG.MaxHealthTarget
        hum.BreakJointsOnDeath = false
        hum:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
    end)
end

local function hideRealBodyLocally(char, hide)
    if not char then return end
    for _, obj in ipairs(char:GetDescendants()) do
        if obj:IsA("BasePart") then
            obj.LocalTransparencyModifier = hide and 1 or 0
        elseif obj:IsA("Decal") or obj:IsA("Texture") then
            pcall(function() obj.Transparency = hide and 1 or 0 end)
        end
    end
end

local function destroyClone()
    if Runtime.clone and Runtime.clone.Parent then
        pcall(function() Runtime.clone:Destroy() end)
    end
    Runtime.clone = nil
    Runtime.cloneHRP = nil
    Runtime.cloneHum = nil
end

local function createShadowBody(spawnCF)
    local realChar = Runtime.realChar
    if not realChar then return false end

    local clone = realChar:Clone()
    clone.Name = "DRX_ShadowBody"
    clone.Parent = workspace

    local cloneHRP = clone:FindFirstChild("HumanoidRootPart")
    local cloneHum = clone:FindFirstChildOfClass("Humanoid")
    if not cloneHRP or not cloneHum then
        clone:Destroy()
        return false
    end

    clone.PrimaryPart = cloneHRP

    -- Set posisi awal shadow body ke posisi luar sebelum ditarik ke rumah
    pcall(function() clone:PivotTo(spawnCF) end)

    -- Pastikan tampilan shadow body normal & terlihat
    for _, obj in ipairs(clone:GetDescendants()) do
        if obj:IsA("BasePart") then
            obj.LocalTransparencyModifier = 0
            obj.CanCollide = (obj.Name ~= "HumanoidRootPart")
        end
    end

    cloneHum.MaxHealth = CONFIG.MaxHealthTarget
    cloneHum.Health = CONFIG.MaxHealthTarget
    cloneHum.BreakJointsOnDeath = false
    pcall(function() cloneHum:SetStateEnabled(Enum.HumanoidStateType.Dead, false) end)
    cloneHum.WalkSpeed = CONFIG.CloneWalkSpeed
    cloneHum.JumpPower = CONFIG.CloneJumpPower
    cloneHum.UseJumpPower = true
    cloneHum.AutoRotate = true

    Runtime.clone = clone
    Runtime.cloneHRP = cloneHRP
    Runtime.cloneHum = cloneHum

    -- Kamera ikut shadow body
    local cam = workspace.CurrentCamera
    if cam then
        pcall(function()
            cam.CameraType = Enum.CameraType.Custom
            cam.CameraSubject = cloneHum
        end)
    end

    DRX.ActiveCharacter = clone
    return true
end

local function activate()
    if Runtime.on then return true end
    local realChar, realHRP, realHum = getRealParts()
    if not realChar or not realHRP or not realHum then
        if DRX.Notify then DRX.Notify("❌ Karakter belum siap") end
        return false
    end

    Runtime.on = true
    Runtime.realChar = realChar
    Runtime.realHRP = realHRP
    Runtime.realHum = realHum

    local spawnCF = realHRP.CFrame
    local homeCF = findHomeCF()
    Runtime.homeCF = homeCF

    -- 1. Lindungi tubuh asli
    protectHumanoid(realHum)

    -- 2. Pindahkan tubuh asli ke rumah/safe & biarkan server mendeteksi di rumah
    pcall(function() realChar:PivotTo(homeCF) end)
    pcall(function()
        realHRP.AssemblyLinearVelocity = Vector3.zero
        realHRP.AssemblyAngularVelocity = Vector3.zero
    end)
    task.wait(0.15) -- beri waktu server menerima posisi rumah

    -- 3. Anchor lokal tubuh asli di rumah (client berhenti kirim update fisika -> server tetap di rumah)
    pcall(function()
        realHRP.Anchored = true
        realHRP.CanCollide = false
    end)
    hideRealBodyLocally(realChar, true)

    -- 4. Buat shadow body di posisi luar sebelumnya
    if not createShadowBody(spawnCF) then
        Runtime.on = false
        if DRX.Notify then DRX.Notify("❌ Gagal membuat shadow body") end
        return false
    end

    -- 5. Sinkronkan gerakan & lompatan dari real humanoid (input WASD/joystick tetap dibaca) ke shadow body
    if Runtime.hbConn then Runtime.hbConn:Disconnect() end
    Runtime.hbConn = RunService.Heartbeat:Connect(function()
        if not Runtime.on then return end
        local realC, realH, realHumNow = getRealParts()
        local clone, cloneHum, cloneHRP = Runtime.clone, Runtime.cloneHum, Runtime.cloneHRP
        if not clone or not cloneHum or not cloneHRP or cloneHum.Health <= 0 then return end

        protectHumanoid(cloneHum)
        if realHumNow then protectHumanoid(realHumNow) end

        -- Gerakkan shadow body mengikuti arah input real humanoid
        local moveDir = realHumNow and realHumNow.MoveDirection or Vector3.zero
        if moveDir.Magnitude > 0.05 then
            cloneHum:Move(moveDir, false)
        end

        -- Lompat
        if realHumNow then
            local st = realHumNow:GetState()
            if st == Enum.HumanoidStateType.Jumping or st == Enum.HumanoidStateType.Freefall then
                local cloneState = cloneHum:GetState()
                if cloneState == Enum.HumanoidStateType.Landed or cloneState == Enum.HumanoidStateType.Running then
                    pcall(function() cloneHum:ChangeState(Enum.HumanoidStateType.Jumping) end)
                end
            end
        end
    end)

    -- Jump request mobile/PC
    local jumpConn = UIS.JumpRequest:Connect(function()
        if not Runtime.on or not Runtime.cloneHum then return end
        pcall(function() Runtime.cloneHum:ChangeState(Enum.HumanoidStateType.Jumping) end)
    end)
    table.insert(Runtime.conns, jumpConn)

    if DRX.Notify then
        DRX.Notify("🛡️ Sun Shield ON — Tubuh asli di rumah (aman), Shadow Body kebal di luar")
    end
    return true
end

local function deactivate()
    if not Runtime.on then return true end
    Runtime.on = false

    if Runtime.hbConn then
        Runtime.hbConn:Disconnect()
        Runtime.hbConn = nil
    end
    for _, c in ipairs(Runtime.conns) do pcall(function() c:Disconnect() end) end
    table.clear(Runtime.conns)

    destroyClone()
    DRX.ActiveCharacter = nil

    local realChar, realHRP, realHum = getRealParts()
    if realChar and realHRP then
        pcall(function()
            realHRP.Anchored = false
            realHRP.CanCollide = true
        end)
        hideRealBodyLocally(realChar, false)
    end
    if realHum then
        pcall(function() realHum:SetStateEnabled(Enum.HumanoidStateType.Dead, true) end)
    end

    local cam = workspace.CurrentCamera
    if cam and realHum then
        pcall(function()
            cam.CameraType = Enum.CameraType.Custom
            cam.CameraSubject = realHum
        end)
    end

    if DRX.Notify then DRX.Notify("🛡️ Sun Shield OFF") end
    return true
end

DRX.ToggleHandlers.SunShield = function(state)
    if state then return activate() else return deactivate() end
end

DRX.GetActiveCharacter = function()
    if Runtime.on and Runtime.clone and Runtime.clone.Parent then return Runtime.clone end
    return Player.Character
end

local prevOnChar = DRX.OnCharacterAdded
DRX.OnCharacterAdded = function(...)
    if prevOnChar then pcall(prevOnChar, ...) end
    if Runtime.on then
        task.wait(0.5)
        deactivate()
        task.wait(0.1)
        activate()
    end
end

local prevCleanup = DRX.CleanupBackend
DRX.CleanupBackend = function(...)
    if prevCleanup then pcall(prevCleanup, ...) end
    deactivate()
end

print("[DRX][sunshield] sunshield.lua loaded (SPLIT BODY).")
