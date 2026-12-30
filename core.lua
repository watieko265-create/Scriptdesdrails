--========================================================
-- core.lua | DRX HUB V5.1 — HUB PUSAT
-- Developer: Ralz
--
-- Isi:
--   1. Services
--   2. _G.DRX (hub global)
--   3. State bersama (ToggleState, Backend, FeatureGroups)
--   4. Logger + Notify placeholder
--   5. Helper karakter & objek
--   6. SafeTeleport anti-rubberband
--   7. ECS setup (pcall, tidak blocking)
--   8. Remotes setup (FindFirstChild, tidak blocking)
--   9. Feature registry + HandleToggle + CleanupBackend
--   10. Hook respawn (OnCharacterAdded)
--   11. Placeholder SpawnItemSmart
--========================================================

-- ═══════════════════════════════════════════════════════
-- IDEMPOTENT GUARD
-- ═══════════════════════════════════════════════════════
if _G.DRX and _G.DRX._CORE_LOADED then
    print("[DRX][core] Sudah loaded sebelumnya, skip re-init.")
    return _G.DRX
end

-- ═══════════════════════════════════════════════════════
-- 1. SERVICES
-- ═══════════════════════════════════════════════════════
local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")
local UserInputService  = game:GetService("UserInputService")
local Lighting          = game:GetService("Lighting")
local TweenService      = game:GetService("TweenService")
local CoreGui           = game:GetService("CoreGui")

local LocalPlayer = Players.LocalPlayer
local PlayerGui   = LocalPlayer:WaitForChild("PlayerGui")

-- ═══════════════════════════════════════════════════════
-- 2. HUB GLOBAL
-- ═══════════════════════════════════════════════════════
local DRX = _G.DRX or {}
_G.DRX = DRX

DRX._CORE_LOADED = true
DRX._VERSION     = "5.1"

-- Services (shortcut)
DRX.Players   = Players
DRX.Player    = LocalPlayer
DRX.PlayerGui = PlayerGui
DRX.RS        = ReplicatedStorage
DRX.RunService= RunService
DRX.UIS       = UserInputService
DRX.Lighting  = Lighting
DRX.TweenService = TweenService
DRX.CoreGui   = CoreGui

-- ═══════════════════════════════════════════════════════
-- 3. STATE BERSAMA
-- ═══════════════════════════════════════════════════════
DRX.ToggleState = DRX.ToggleState or {
    Farm       = false,
    Win        = false,
    Coin       = false,
    Teleport   = false,
    SunShield  = false,
    TrainSpeed = false,
    CamLock    = false,
    AimLock    = false,
}

DRX.Backend = DRX.Backend or {
    sunOn = false, sunThread = nil, sunCharConn = nil,
    tpOn = false, tpThread = nil, tpIndex = 1, stepZ = 30000,
    trainOn = false, trainThread = nil,
    camOn = false, camConn = nil,
    aimOn = false, aimGui = nil,
    winOn = false, coinOn = false,
}

DRX.FeatureGroups = DRX.FeatureGroups or {
    Farm = {}, Win = {}, Coin = {},
    Teleport = {}, SunShield = {}, TrainSpeed = {},
    CamLock = {}, AimLock = {},
}

DRX.Connections = DRX.Connections or {}

-- ═══════════════════════════════════════════════════════
-- 4. LOGGER + NOTIFY PLACEHOLDER
-- ═══════════════════════════════════════════════════════
function DRX.Log(level, msg)
    local prefix = "[DRX]"
    if level == "error" then prefix = "[DRX ERROR]"
    elseif level == "warn"  then prefix = "[DRX WARN]"
    elseif level == "core"  then prefix = "[DRX][core]"
    elseif level == "fitur" then prefix = "[DRX][fitur]"
    end
    print(prefix .. " " .. tostring(msg))
end

-- Placeholder — ui.lua akan override ini setelah UI dibuat
if not DRX.Notify then
    DRX.Notify = function(msg)
        DRX.Log("core", "NOTIFY: " .. tostring(msg))
    end
end

-- ═══════════════════════════════════════════════════════
-- 5. HELPER — KARAKTER
-- ═══════════════════════════════════════════════════════
function DRX.GetChar()
    local char = LocalPlayer.Character
    if char then
        return char, char:FindFirstChild("HumanoidRootPart"), char:FindFirstChildOfClass("Humanoid")
    end
    return nil, nil, nil
end

function DRX.GetHrp()
    local _, hrp = DRX.GetChar()
    return hrp
end

function DRX.GetHum()
    local _, _, hum = DRX.GetChar()
    return hum
end

function DRX.GetPosition()
    local _, hrp = DRX.GetChar()
    return hrp and hrp.Position or nil
end

-- ═══════════════════════════════════════════════════════
-- 6. HELPER — OBJEK
-- ═══════════════════════════════════════════════════════
function DRX.GetObjPos(obj)
    if not obj then return nil end
    if obj:IsA("Model") then
        local ok, p = pcall(function() return obj:GetPivot().Position end)
        if ok and p then return p end
        if obj.PrimaryPart then return obj.PrimaryPart.Position end
        local first = obj:FindFirstChildWhichIsA("BasePart", true)
        return first and first.Position or nil
    elseif obj:IsA("BasePart") then
        return obj.Position
    end
    return nil
end

function DRX.FirePrompt(prompt)
    if not prompt or not prompt.Parent or not prompt.Enabled then return false end
    pcall(function() fireproximityprompt(prompt, 1) end)
    pcall(function()
        if prompt.InputHoldBegin and prompt.InputHoldEnd then
            prompt:InputHoldBegin()
            task.wait(0.05)
            prompt:InputHoldEnd()
        end
    end)
    return true
end

function DRX.FirePromptOn(obj)
    if not obj then return false end
    local p = obj:FindFirstChildWhichIsA("ProximityPrompt", true)
    if p then return DRX.FirePrompt(p) end
    return false
end

-- ═══════════════════════════════════════════════════════
-- 7. SAFE TELEPORT (anti rubberband)
-- ═══════════════════════════════════════════════════════
function DRX.SafeTeleport(pos, lockTime)
    if not pos then return false end
    local char, hrp = DRX.GetChar()
    if not char or not hrp then return false end

    lockTime = lockTime or 0.25
    local targetCF = CFrame.new(pos + Vector3.new(0, 4, 0))

    hrp.Anchored = true
    hrp.CFrame    = targetCF
    hrp.Velocity  = Vector3.zero
    hrp.RotVelocity = Vector3.zero

    local t0 = os.clock()
    while os.clock() - t0 < lockTime do
        local _, r = DRX.GetChar()
        if r then
            r.CFrame = targetCF
            r.Velocity = Vector3.zero
            r.RotVelocity = Vector3.zero
            if r.AssemblyLinearVelocity then
                r.AssemblyLinearVelocity = Vector3.zero
            end
        end
        RunService.Heartbeat:Wait()
    end

    local _, hrp2 = DRX.GetChar()
    if hrp2 then hrp2.Anchored = false end
    return true
end

function DRX.SafeTeleportCF(cframe, lockTime)
    if not cframe then return false end
    local char, hrp = DRX.GetChar()
    if not char or not hrp then return false end

    lockTime = lockTime or 0.25
    hrp.Anchored = true
    hrp.CFrame    = cframe
    hrp.Velocity  = Vector3.zero
    hrp.RotVelocity = Vector3.zero

    local t0 = os.clock()
    while os.clock() - t0 < lockTime do
        local _, r = DRX.GetChar()
        if r then
            r.CFrame = cframe
            r.Velocity = Vector3.zero
            r.RotVelocity = Vector3.zero
        end
        RunService.Heartbeat:Wait()
    end

    local _, hrp2 = DRX.GetChar()
    if hrp2 then hrp2.Anchored = false end
    return true
end

-- ═══════════════════════════════════════════════════════
-- 8. CEK LOBBY
-- ═══════════════════════════════════════════════════════
function DRX.IsInLobby()
    if workspace:FindFirstChild("TeleportZones") then return true end
    if workspace:FindFirstChild("BondProductOptions") then return true end
    return false
end

-- ═══════════════════════════════════════════════════════
-- 9. TRACKING KONEKSI
-- ═══════════════════════════════════════════════════════
function DRX.TrackConnection(conn)
    if conn then table.insert(DRX.Connections, conn) end
    return conn
end

function DRX.DisconnectAll()
    for i = #DRX.Connections, 1, -1 do
        local c = DRX.Connections[i]
        if c then pcall(function() c:Disconnect() end) end
        DRX.Connections[i] = nil
    end
end

-- ═══════════════════════════════════════════════════════
-- 10. ECS SETUP (anti-hang — semua pcall)
-- ═══════════════════════════════════════════════════════
local ECS = { ready = false, world = nil, comps = nil,
              replicator = nil, Remotes = nil, Event = nil, err = nil }

local okW,   world      = pcall(function() return require(ReplicatedStorage.Shared.Universe.ECS.world) end)
local okC,   comps      = pcall(function() return require(ReplicatedStorage.Shared.Universe.ECS.components) end)
local okR,   replicator = pcall(function() return require(ReplicatedStorage.Client.Universe.Replication.clientReplicator) end)
local okRem, Remotes    = pcall(function() return require(ReplicatedStorage.Shared.Universe.Remotes) end)
local okE,   Event      = pcall(function() return ReplicatedStorage.Shared.Universe.Network.RemoteEvent.Actionable end)

if okW and okC and okRem
    and type(world) == "table" and type(comps) == "table"
    and Remotes and Remotes.Store then
    ECS.ready      = true
    ECS.world      = world
    ECS.comps      = comps
    ECS.replicator = okR and replicator or nil
    ECS.Remotes    = Remotes
    ECS.Event      = okE and Event or nil
    DRX.Log("core", "✅ ECS tervalidasi (ready=true)")
else
    ECS.err = string.format("W:%s C:%s R:%s Rem:%s",
        tostring(okW), tostring(okC), tostring(okR), tostring(okRem))
    DRX.Log("warn", "ECS tidak tersedia — fitur ECS-only dinonaktifkan (" .. ECS.err .. ")")
end
DRX.ECS = ECS

-- ═══════════════════════════════════════════════════════
-- 11. REMOTES (FindFirstChild berjenjang — anti-blocking)
-- ═══════════════════════════════════════════════════════
DRX.PickupRemote   = ReplicatedStorage:FindFirstChild("Pickup", true)
DRX.InteractRemote = ReplicatedStorage:FindFirstChild("Interact", true)
    or ReplicatedStorage:FindFirstChild("C_Interact", true)

-- ActivateRemote
do
    local shared = ReplicatedStorage:FindFirstChild("Shared")
    if shared then
        local network = shared:FindFirstChild("Network")
        if network then
            local promise = network:FindFirstChild("RemotePromise")
            if promise then
                local remotes = promise:FindFirstChild("Remotes")
                if remotes then
                    DRX.ActivateRemote = remotes:FindFirstChild("C_ActivateObject")
                end
            end
        end
    end
end

-- DragRemote
do
    local shared = ReplicatedStorage:FindFirstChild("Shared")
    if shared then
        local remotes = shared:FindFirstChild("Remotes")
        if remotes then
            local drag = remotes:FindFirstChild("Drag")
            if drag then
                DRX.DragRemote     = drag:FindFirstChild("RequestStartDrag")
                DRX.DragStopRemote = drag:FindFirstChild("RequestStopDrag")
            end
        end
    end
end

-- ═══════════════════════════════════════════════════════
-- 12. FEATURE REGISTRY + ROUTER
-- ═══════════════════════════════════════════════════════
function DRX.RegisterFeature(name, opts)
    if type(name) ~= "string" or type(opts) ~= "table" then
        DRX.Log("warn", "RegisterFeature: argumen tidak valid")
        return
    end

    local key = opts.ToggleKey or "Farm"
    if not DRX.FeatureGroups[key] then
        DRX.FeatureGroups[key] = {}
    end

    for i, f in ipairs(DRX.FeatureGroups[key]) do
        if f.Name == name then
            DRX.FeatureGroups[key][i] = {
                Name = name,
                Activate   = opts.Activate,
                Deactivate = opts.Deactivate,
            }
            DRX.Log("core", "Fitur '" .. name .. "' replaced di " .. key)
            return
        end
    end

    table.insert(DRX.FeatureGroups[key], {
        Name = name,
        Activate   = opts.Activate,
        Deactivate = opts.Deactivate,
    })
    DRX.Log("core", "Fitur terdaftar: " .. name .. " → " .. key)
end

function DRX.HandleToggle(key, stateOn)
    if not key then return false end
    local list = DRX.FeatureGroups[key]
    if not list or #list == 0 then
        DRX.Log("warn", "Tidak ada fitur untuk toggle: " .. tostring(key))
        return false
    end

    local anySuccess = false
    for _, f in ipairs(list) do
        if stateOn and f.Activate then
            local ok, err = pcall(f.Activate)
            if ok then anySuccess = true
            else DRX.Log("error", f.Name .. " Activate gagal: " .. tostring(err)) end
        elseif not stateOn and f.Deactivate then
            local ok, err = pcall(f.Deactivate)
            if ok then anySuccess = true
            else DRX.Log("error", f.Name .. " Deactivate gagal: " .. tostring(err)) end
        end
    end

    return anySuccess
end

function DRX.CleanupBackend()
    DRX.Log("core", "Cleanup — mematikan semua fitur")
    for _, list in pairs(DRX.FeatureGroups) do
        for _, f in ipairs(list) do
            if f.Deactivate then pcall(f.Deactivate) end
        end
    end
    DRX.DisconnectAll()
end

-- ═══════════════════════════════════════════════════════
-- 13. HOOK RESPAWN
-- ═══════════════════════════════════════════════════════
DRX.OnCharacterAdded = DRX.OnCharacterAdded or function()
    DRX.Log("core", "Character respawn — fitur aktif akan re-apply")
end

-- ═══════════════════════════════════════════════════════
-- 14. PLACEHOLDER SpawnItemSmart (di-override oleh dupe.lua)
-- ═══════════════════════════════════════════════════════
if not DRX.SpawnItemSmart then
    DRX.SpawnItemSmart = function(displayName, count)
        DRX.Log("warn", "SpawnItemSmart: dupe.lua belum di-load")
        DRX.Notify("⚠️ Dupe belum siap")
        return 0, 0, 0
    end
end

-- ═══════════════════════════════════════════════════════
-- 15. SUMMARY
-- ═══════════════════════════════════════════════════════
DRX.Log("core", "════════════════════════════════════════")
DRX.Log("core", "  DRX HUB V5.1 — core.lua loaded")
DRX.Log("core", "  Player        : " .. LocalPlayer.Name)
DRX.Log("core", "  ECS ready     : " .. tostring(ECS.ready))
DRX.Log("core", "  PickupRemote  : " .. tostring(DRX.PickupRemote ~= nil))
DRX.Log("core", "  ActivateRemote: " .. tostring(DRX.ActivateRemote ~= nil))
DRX.Log("core", "  DragRemote    : " .. tostring(DRX.DragRemote ~= nil))
DRX.Log("core", "  DragStopRemote: " .. tostring(DRX.DragStopRemote ~= nil))
DRX.Log("core", "  InteractRemote: " .. tostring(DRX.InteractRemote ~= nil))
DRX.Log("core", "════════════════════════════════════════")

return DRX
