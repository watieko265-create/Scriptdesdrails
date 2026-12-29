--========================================================
-- features/sunshield.lua | DRX HUB V5.0
-- Fitur: Sun Shield Vampir — kebal matahari + auto-heal + spawn heal items
-- ToggleKey: "SunShield" (sesuai ui.lua)
--========================================================

local DRX = _G.DRX
if not DRX then
    warn("[DRX][sunshield] core.lua belum di-load.")
    return
end

-- ═══════════════════════════════════════════════════════
-- KONFIGURASI
-- ═══════════════════════════════════════════════════════
local CONFIG = {
    -- Health protection
    MaxHealthTarget = 100000,
    AutoHealThreshold = 0.85,     -- kalau HP < 85% MaxHealth, auto-minum
    HealCooldown = 0.5,           -- jeda minimal antar auto-minum (detik)

    -- Spawn items saat toggle ON
    SpawnOnActivate = {
        { name = "Snake Oil", count = 5 },
        { name = "Bandage",   count = 5 },
    },
    SpawnDelay = 0.15,            -- jeda antar spawn item

    -- Keywords untuk auto-minum
    HealKeywords = {
        "snake", "bandage", "medkit", "blood", "potion", "pills",
    },

    -- Untuk spawn visual (kalau SpawnItemSmart tidak tersedia)
    VisualFallback = true,
}

-- ═══════════════════════════════════════════════════════
-- STATE
-- ═══════════════════════════════════════════════════════
local Runtime = {
    on = false,
    thread = nil,
    charConn = nil,
    lastHealAttempt = 0,
}

-- ═══════════════════════════════════════════════════════
-- HELPER
-- ═══════════════════════════════════════════════════════
local function getChar()
    if DRX.GetChar then
        local c, hrp, hum = DRX.GetChar()
        return c, hrp, hum
    end
    local c = DRX.Player.Character
    if c then
        return c, c:FindFirstChild("HumanoidRootPart"), c:FindFirstChildOfClass("Humanoid")
    end
    return nil, nil, nil
end

local function applyProtectionToChar()
    local char, hrp, hum = getChar()
    if not hum then return end
    pcall(function()
        hum.BreakJointsOnDeath = false
    end)
    pcall(function()
        hum:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
    end)
end

local function removeProtectionFromChar()
    local char, hrp, hum = getChar()
    if not hum then return end
    pcall(function()
        hum:SetStateEnabled(Enum.HumanoidStateType.Dead, true)
    end)
end

-- ═══════════════════════════════════════════════════════
-- AUTO USE HEAL ITEM
-- ═══════════════════════════════════════════════════════
local function useHealItem()
    local now = os.clock()
    if now - Runtime.lastHealAttempt < CONFIG.HealCooldown then return false end
    Runtime.lastHealAttempt = now

    local char, _, hum = getChar()
    if not char or not hum then return false end

    -- Cari di Character dulu (yang sudah dipegang), lalu Backpack
    local containers = {char, DRX.Player:FindFirstChild("Backpack")}
    for _, cont in ipairs(containers) do
        if cont then
            for _, item in ipairs(cont:GetChildren()) do
                if item:IsA("Tool") then
                    local nm = string.lower(item.Name or "")
                    for _, kw in ipairs(CONFIG.HealKeywords) do
                        if nm:find(kw, 1, true) then
                            -- Equip kalau belum di Character
                            if item.Parent ~= char then
                                pcall(function() hum:EquipTool(item) end)
                                task.wait(0.05)
                            end
                            -- Activate (minum)
                            pcall(function() item:Activate() end)
                            task.wait(0.08)
                            return true
                        end
                    end
                end
            end
        end
    end
    return false
end

-- ═══════════════════════════════════════════════════════
-- SPAWN HEAL ITEMS (Snake Oil + Bandage)
-- ═══════════════════════════════════════════════════════
local function spawnFallbackVisual(displayName, count)
    local char, hrp = getChar()
    if not char or not hrp then return 0 end

    local origin = hrp.CFrame
    local placed = 0
    local parentTarget = workspace:FindFirstChild("RuntimeItems") or workspace
    local params = RaycastParams.new()
    params.FilterDescendantsInstances = {char}
    params.FilterType = Enum.RaycastFilterType.Blacklist

    local color = Color3.fromRGB(180, 120, 60)
    local low = string.lower(displayName)
    if low:find("snake") then color = Color3.fromRGB(80, 220, 140)
    elseif low:find("bandage") then color = Color3.fromRGB(240, 240, 240) end

    for i = 1, count do
        local row = math.floor((i - 1) / 4)
        local col = (i - 1) % 4
        local offset = Vector3.new((col - 1.5) * 2.6, 0, -4 - row * 2.6)
        local basePos = origin.Position + offset
        local hit = workspace:Raycast(basePos + Vector3.new(0, 10, 0), Vector3.new(0, -40, 0), params)
        local groundY = hit and hit.Position.Y or (basePos.Y - 2.5)

        local part = Instance.new("Part")
        part.Name = displayName
        part.Size = Vector3.new(1.4, 1.4, 1.4)
        part.Position = Vector3.new(basePos.X, groundY + 0.75, basePos.Z)
        part.Anchored = true
        part.CanCollide = false
        part.Color = color
        part.Material = Enum.Material.SmoothPlastic
        part:SetAttribute("DRXSunShield", true)

        -- Tambah ProximityPrompt supaya bisa diambil
        local prompt = Instance.new("ProximityPrompt")
        prompt.ObjectText = displayName
        prompt.ActionText = "Ambil"
        prompt.HoldDuration = 0
        prompt.MaxActivationDistance = 12
        prompt.RequiresLineOfSight = false
        prompt.Parent = part

        part.Parent = parentTarget
        placed = placed + 1
    end
    return placed
end

local function spawnItem(displayName, count)
    -- Prioritas 1: pakai DRX.SpawnItemSmart (kalau dupe.lua sudah load)
    if DRX.SpawnItemSmart then
        local ok, toolAdded, physAdded, sackAdded = pcall(DRX.SpawnItemSmart, displayName, count)
        if ok then
            return (toolAdded or 0) + (physAdded or 0) + (sackAdded or 0)
        end
    end
    -- Prioritas 2: fallback visual
    if CONFIG.VisualFallback then
        return spawnFallbackVisual(displayName, count)
    end
    return 0
end

-- ═══════════════════════════════════════════════════════
-- MAIN LOOP (Heartbeat — anti matahari)
-- ═══════════════════════════════════════════════════════
local function sunShieldLoop()
    local RunService = DRX.RunService or game:GetService("RunService")

    while Runtime.on do
        local char, hrp, hum = getChar()
        if char and hum and hum.Health > 0 then
            -- 1. Force MaxHealth tinggi di client (kalau belum)
            if hum.MaxHealth < CONFIG.MaxHealthTarget then
                pcall(function()
                    hum.MaxHealth = CONFIG.MaxHealthTarget
                    hum.Health = CONFIG.MaxHealthTarget
                end)
            end

            -- 2. Kalau Health < MaxHealth, langsung restore penuh (anti sun damage)
            if hum.Health < hum.MaxHealth then
                pcall(function() hum.Health = hum.MaxHealth end)
            end

            -- 3. Kalau HP drop di bawah threshold, auto-minum item heal
            local ratio = hum.Health / math.max(1, hum.MaxHealth)
            if ratio < CONFIG.AutoHealThreshold then
                -- Coba minum heal item (kalau ada di Kantong)
                -- (Ini tetap berguna walau MaxHealth manipulation berhasil,
                --  sebagai backup healing natural game)
                if hum.Health < hum.MaxHealth * 0.9 then
                    useHealItem()
                end
            end

            -- 4. Cegah state Dead
            pcall(function()
                if hum:GetState() == Enum.HumanoidStateType.Dead then
                    hum:ChangeState(Enum.HumanoidStateType.Running)
                end
            end)
        end

        RunService.Heartbeat:Wait()
    end
end

-- ═══════════════════════════════════════════════════════
-- ACTIVATE / DEACTIVATE
-- ═══════════════════════════════════════════════════════
local function activate()
    if Runtime.on then return true end
    Runtime.on = true

    -- 1. Apply protection sekarang
    applyProtectionToChar()

    -- 2. Hook CharacterAdded untuk respawn
    if not Runtime.charConn then
        Runtime.charConn = DRX.Player.CharacterAdded:Connect(function()
            task.wait(0.8)
            if Runtime.on then
                applyProtectionToChar()
            end
        end)
    end

    -- 3. Mulai loop heartbeat
    Runtime.thread = task.spawn(sunShieldLoop)

    -- 4. Spawn heal items (Snake Oil + Bandage)
    task.spawn(function()
        task.wait(0.25)
        for _, item in ipairs(CONFIG.SpawnOnActivate) do
            if not Runtime.on then break end
            pcall(spawnItem, item.name, item.count)
            task.wait(CONFIG.SpawnDelay)
        end
        if DRX.Notify then
            DRX.Notify("🛡️ Sun Shield ON — kebal matahari + heal items spawned")
        end
    end)

    -- 5. Notify langsung (biar user tahu toggle aktif)
    if DRX.Notify then
        DRX.Notify("🛡️ Sun Shield Vampir ON")
    end

    return true
end

local function deactivate()
    Runtime.on = false

    -- 1. Stop loop thread
    if Runtime.thread then
        pcall(task.cancel, Runtime.thread)
        Runtime.thread = nil
    end

    -- 2. Lepas protection
    removeProtectionFromChar()

    -- 3. Bersihkan visual fallback yang kita spawn (opsional — biar rapi)
    --    Kalau user mau biarkan, comment baris ini
    -- pcall(cleanupFallbackVisuals)

    if DRX.Notify then
        DRX.Notify("🛡️ Sun Shield Vampir OFF")
    end
end

-- ═══════════════════════════════════════════════════════
-- HOOK CHARACTER ADDED (untuk dipanggil ui.lua saat respawn)
-- ═══════════════════════════════════════════════════════
local previousOnCharacterAdded = DRX.OnCharacterAdded
DRX.OnCharacterAdded = function()
    if previousOnCharacterAdded then
        pcall(previousOnCharacterAdded)
    end
    if Runtime.on then
        task.wait(0.6)
        applyProtectionToChar()
    end
end

-- ═══════════════════════════════════════════════════════
-- REGISTER KE HUB
-- ═══════════════════════════════════════════════════════
if DRX.RegisterFeature then
    DRX.RegisterFeature("SunShield", {
        ToggleKey = "SunShield",
        Activate = activate,
        Deactivate = deactivate,
    })
else
    DRX.StartSunShield = activate
    DRX.StopSunShield = deactivate
end

-- ═══════════════════════════════════════════════════════
-- EXPOSE UNTUK DIPAKAI FITUR LAIN (misal Farm)
-- ═══════════════════════════════════════════════════════
-- Kalau Auto Bond butuh Sun Shield tetap aktif, bisa panggil:
--   DRX.StartSunShield()
DRX.SunShieldActive = function()
    return Runtime.on
end

print("[DRX][sunshield] features/sunshield.lua loaded.")