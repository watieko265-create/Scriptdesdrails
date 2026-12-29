--========================================================
-- features/train.lua | DRX HUB V5.0
-- Fitur: Kereta Cepat 200 km/jam (tanpa class Conductor)
-- ToggleKey: "TrainSpeed" (sesuai ui.lua)
--========================================================

local DRX = _G.DRX
if not DRX then
    warn("[DRX][train] core.lua belum di-load. File ini butuh hub DRX.")
    return
end

-- ═══════════════════════════════════════════════════════
-- KONFIGURASI
-- ═══════════════════════════════════════════════════════
local CONFIG = {
    TargetSpeed = 200,          -- km/jam target (max normal ~65)
    ReapplyInterval = 0.35,     -- seberapa sering re-apply (detik)
    MinPartSize = 4,            -- ukuran minimal part untuk dijadikan PrimaryPart
    DefaultMaxSpeed = 65,       -- nilai normal untuk restore
    TrainNameHints = {
        "train", "kereta", "locomotive", "engine",
        "tender", "cart", "carriage", "boiler", "wagon",
    },
    FallbackDirection = Vector3.new(0, 0, -1), -- arah default kalau belum bergerak
}

-- ═══════════════════════════════════════════════════════
-- STATE
-- ═══════════════════════════════════════════════════════
local Runtime = {
    on = false,
    thread = nil,
    trackedSeats = {},      -- VehicleSeat yang sudah kita modif
    trackedPart = {},       -- PrimaryPart yang sudah dipasang BodyVelocity
    trackedTrain = {},      -- Model kereta yang sudah kita tandai
}

-- ═══════════════════════════════════════════════════════
-- HELPER
-- ═══════════════════════════════════════════════════════
local function isTrainName(str)
    if type(str) ~= "string" then return false end
    local low = string.lower(str)
    for _, hint in ipairs(CONFIG.TrainNameHints) do
        if low:find(hint, 1, true) then return true end
    end
    return false
end

local function findPrimaryPart(model)
    if not model or not model:IsA("Model") then return nil end
    if model.PrimaryPart then return model.PrimaryPart end
    -- Kalau tidak ada PrimaryPart, cari part terbesar
    local bestPart, bestSize = nil, 0
    for _, d in ipairs(model:GetDescendants()) do
        if d:IsA("BasePart") then
            local size = d.Size.Magnitude
            if size > bestSize and size >= CONFIG.MinPartSize then
                bestPart, bestSize = d, size
            end
        end
    end
    return bestPart
end

local function isTrainModel(obj)
    if not obj:IsA("Model") then return false end
    if obj.Name == "DRX_TrainSpeed_Proxy" then return false end
    -- Cek nama model
    if isTrainName(obj.Name) then return true end
    -- Cek apakah model punya VehicleSeat di dalamnya
    if obj:FindFirstChildWhichIsA("VehicleSeat", true) then return true end
    return false
end

local function getTrainDirection(primaryPart)
    -- Kalau kereta sudah bergerak, pakai arah velocity-nya
    local vel = primaryPart.AssemblyLinearVelocity
    if vel and vel.Magnitude > 2 then
        local dir = vel.Unit
        return Vector3.new(dir.X, 0, dir.Z).Unit
    end
    -- Kalau belum, coba pakai arah -Z lokal (umumnya arah rel)
    local lookDir = -primaryPart.CFrame.ZVector
    if lookDir and lookDir.Magnitude > 0.1 then
        local flat = Vector3.new(lookDir.X, 0, lookDir.Z)
        if flat.Magnitude > 0.1 then
            return flat.Unit
        end
    end
    return CONFIG.FallbackDirection
end

local function attachBodyVelocity(primaryPart)
    if not primaryPart then return nil end
    if Runtime.trackedPart[primaryPart] then
        -- Update yang sudah ada
        local existing = primaryPart:FindFirstChild("DRX_TrainSpeed")
        if existing and existing:IsA("BodyVelocity") then
            local dir = getTrainDirection(primaryPart)
            existing.Velocity = dir * CONFIG.TargetSpeed
            existing.MaxForce = Vector3.new(1e7, 0, 1e7)
            existing.P = 1e5
            return existing
        end
    end

    -- Buat BodyVelocity baru
    local bv = Instance.new("BodyVelocity")
    bv.Name = "DRX_TrainSpeed"
    bv.MaxForce = Vector3.new(1e7, 0, 1e7)
    bv.P = 1e5
    bv.Velocity = getTrainDirection(primaryPart) * CONFIG.TargetSpeed

    local ok = pcall(function() bv.Parent = primaryPart end)
    if not ok then
        bv:Destroy()
        return nil
    end
    Runtime.trackedPart[primaryPart] = true
    return bv
end

local function applyToTrain(model)
    if not model or not model:IsA("Model") then return 0 end
    local applied = 0

    -- 1. Set VehicleSeat.MaxSpeed + Torque + ThrottleFloat
    for _, seat in ipairs(model:GetDescendants()) do
        if seat:IsA("VehicleSeat") then
            pcall(function()
                seat.MaxSpeed = CONFIG.TargetSpeed
                seat.Torque = math.huge
                seat.ThrottleFloat = 1
                seat.SteerFloat = 0
            end)
            Runtime.trackedSeats[seat] = true
            applied = applied + 1
        end
        -- Kadang game pakai NumberValue/IntValue untuk speed
        if seat:IsA("NumberValue") or seat:IsA("IntValue") then
            local nm = string.lower(seat.Name)
            if nm:find("speed") or nm:find("velocity") then
                pcall(function() seat.Value = CONFIG.TargetSpeed end)
            end
        end
    end

    -- 2. Set attributes di model kereta
    pcall(function()
        model:SetAttribute("MaxSpeed", CONFIG.TargetSpeed)
        model:SetAttribute("Speed", CONFIG.TargetSpeed)
        model:SetAttribute("TrainSpeed", CONFIG.TargetSpeed)
        model:SetAttribute("MaxVelocity", CONFIG.TargetSpeed)
    end)

    -- 3. Attach BodyVelocity ke PrimaryPart
    local primary = findPrimaryPart(model)
    if primary then
        attachBodyVelocity(primary)
        applied = applied + 1
    end

    Runtime.trackedTrain[model] = true
    return applied
end

local function getAllTrains()
    local list = {}
    for _, child in ipairs(workspace:GetChildren()) do
        if isTrainModel(child) then
            table.insert(list, child)
        end
    end
    return list
end

local function applyAllTrains()
    local total = 0
    local trains = getAllTrains()
    for _, train in ipairs(trains) do
        local ok, applied = pcall(applyToTrain, train)
        if ok then
            total = total + applied
        end
    end
    return total, #trains
end

-- ═══════════════════════════════════════════════════════
-- ACTIVATE / DEACTIVATE
-- ═══════════════════════════════════════════════════════
local function activate()
    if Runtime.on then
        return true
    end
    Runtime.on = true

    -- Apply pertama kali
    local ok, applied, trainCount = pcall(applyAllTrains)

    -- Loop re-apply (game bisa reset MaxSpeed)
    Runtime.thread = task.spawn(function()
        while Runtime.on do
            pcall(applyAllTrains)
            task.wait(CONFIG.ReapplyInterval)
        end
    end)

    if DRX.Notify then
        if ok and trainCount and trainCount > 0 then
            DRX.Notify("🚂 Kereta Cepat ON — " .. CONFIG.TargetSpeed .. " km/jam (" .. trainCount .. " kereta)")
        else
            DRX.Notify("🚂 Kereta Cepat ON — " .. CONFIG.TargetSpeed .. " km/jam")
        end
    end
    return true
end

local function deactivate()
    Runtime.on = false

    -- Stop thread
    if Runtime.thread then
        pcall(task.cancel, Runtime.thread)
        Runtime.thread = nil
    end

    -- Cleanup: hapus semua BodyVelocity DRX_TrainSpeed
    for _, obj in ipairs(workspace:GetDescendants()) do
        if obj:IsA("BodyVelocity") and obj.Name == "DRX_TrainSpeed" then
            pcall(function() obj:Destroy() end)
        end
    end

    -- Reset VehicleSeat.MaxSpeed ke default
    for _, seat in ipairs(workspace:GetDescendants()) do
        if seat:IsA("VehicleSeat") then
            pcall(function()
                seat.MaxSpeed = CONFIG.DefaultMaxSpeed
                seat.Torque = 20000 -- nilai default umum Roblox
            end)
        end
    end

    -- Clear cache
    table.clear(Runtime.trackedSeats)
    table.clear(Runtime.trackedPart)
    table.clear(Runtime.trackedTrain)

    if DRX.Notify then
        DRX.Notify("🚂 Kereta Cepat OFF")
    end
end

-- ═══════════════════════════════════════════════════════
-- REGISTER KE HUB
-- ═══════════════════════════════════════════════════════
if DRX.RegisterFeature then
    DRX.RegisterFeature("TrainSpeed", {
        ToggleKey = "TrainSpeed",
        Activate = activate,
        Deactivate = deactivate,
    })
else
    -- Fallback kalau core.lua versi lama tidak punya RegisterFeature
    -- Expose manual agar bisa dipanggil manual
    DRX.StartTrainSpeed = activate
    DRX.StopTrainSpeed = deactivate
    warn("[DRX][train] core.lua tidak punya RegisterFeature. Fitur di-expose manual via DRX.StartTrainSpeed / DRX.StopTrainSpeed")
end

-- ═══════════════════════════════════════════════════════
-- HOOK RESPAWN (opsional)
-- ═══════════════════════════════════════════════════════
-- Kalau user respawn, kereta tetap di workspace jadi BodyVelocity tidak hilang.
-- Tapi kalau server reset kereta (jarang), loop re-apply akan handle.

print("[DRX][train] features/train.lua loaded — Target " .. CONFIG.TargetSpeed .. " km/jam")