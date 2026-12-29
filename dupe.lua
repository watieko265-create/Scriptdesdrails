--========================================================
-- features/dupe.lua | DRX HUB V5.0
-- Fitur: Bring Item + Dupe (Backpack + Sack + Fisik)
-- Tidak butuh toggle — dipanggil via DRX.SpawnItemSmart()
-- Dipanggil oleh: ui.lua (BRING), sunshield.lua (auto spawn)
--========================================================

local DRX = _G.DRX
if not DRX then
    warn("[DRX][dupe] core.lua belum di-load.")
    return
end

-- ═══════════════════════════════════════════════════════
-- IDEMPOTENT GUARD
-- ═══════════════════════════════════════════════════════
if DRX._DUPE_LOADED then
    print("[DRX][dupe] Sudah loaded sebelumnya, skip.")
    return
end
DRX._DUPE_LOADED = true

-- ═══════════════════════════════════════════════════════
-- KONFIGURASI
-- ═══════════════════════════════════════════════════════
local CONFIG = {
    -- Batas ukuran item untuk dianggap "kecil" (anti-panjangan)
    MaxItemSize   = 18,      -- stud — kalau lebih besar, skip
    MinItemSize   = 0.2,     -- stud — kalau lebih kecil, skip

    -- Jarak maksimum source item dari pemain
    MaxSourceDist = 800,

    -- Layout spawn fisik
    PhysicalSpacingX = 2.6,
    PhysicalSpacingZ = 2.6,
    PhysicalRowSize  = 4,    -- item per baris sebelum wrap
    PhysicalOffsetZ  = -4,   -- posisi di depan pemain (negatif = depan)

    -- Ground raycast untuk spawn di lantai (anti-melayang)
    GroundRayHeight = 10,
    GroundRayDepth  = 40,

    -- Default count kalau tidak di-set
    DefaultCount = 10,

    -- Batas waktu proses pickup
    PickupDelay = 0.05,
    PickupRetry = 2,
}

-- ═══════════════════════════════════════════════════════
-- MAPPING: nama item UI → ObjectId ECS Sack (multi-format)
-- ═══════════════════════════════════════════════════════
local ItemSackFormats = {
    ["coal"]           = { "coal", "Coal", "COAL" },
    ["bandage"]        = { "bandage", "Bandage", "BANDAGE" },
    ["snake oil"]      = { "snakeoil", "snake_oil", "SnakeOil", "snake" },
    ["revolver"]       = { "revolver", "Revolver" },
    ["shotgun"]        = { "shotgun", "Shotgun" },
    ["rifle"]          = { "rifle", "Rifle" },
    ["revolver ammo"]  = { "revolverammo", "revolver_ammo", "revolverAmmo" },
    ["shotgun shells"] = { "shotgunshells", "shotgun_shells", "shells", "shell" },
    ["rifle ammo"]     = { "rifleammo", "rifle_ammo" },
    ["molotov"]        = { "molotov", "Molotov" },
    ["dynamite"]       = { "dynamite", "Dynamite" },
    ["gold bar"]       = { "goldbar", "gold_bar", "gold" },
}

-- Keyword pencarian template di workspace/RS/Backpack
local ItemSearchKeys = {
    ["coal"]           = { "coal" },
    ["bandage"]        = { "bandage" },
    ["snake oil"]      = { "snake oil", "snakeoil", "snake_oil", "snake" },
    ["revolver"]       = { "revolver" },
    ["shotgun"]        = { "shotgun" },
    ["rifle"]          = { "rifle" },
    ["revolver ammo"]  = { "revolver ammo", "revolverammo", "ammo" },
    ["shotgun shells"] = { "shotgun shell", "shell", "shells" },
    ["rifle ammo"]     = { "rifle ammo", "rifleammo", "ammo" },
    ["molotov"]        = { "molotov" },
    ["dynamite"]       = { "dynamite" },
    ["gold bar"]       = { "gold bar", "goldbar", "gold" },
}

-- ═══════════════════════════════════════════════════════
-- HELPER
-- ═══════════════════════════════════════════════════════
local function log(msg, level)
    if DRX.Log then
        DRX.Log(level or "fitur", "[dupe] " .. msg)
    else
        print("[DRX][dupe] " .. msg)
    end
end

local function matchesAnyKey(nameStr, keys)
    if type(nameStr) ~= "string" then return false end
    local low = string.lower(nameStr)
    for _, k in ipairs(keys) do
        if low:find(k, 1, true) then return true end
    end
    return false
end

local function getItemKeys(displayName)
    local low = string.lower(displayName or "")
    return ItemSearchKeys[low] or { low }
end

local function getSackFormats(displayName)
    local low = string.lower(displayName or "")
    return ItemSackFormats[low] or { low:gsub("%s+", "") }
end

-- Cek apakah objek "kecil" (anti-panjangan)
local function isSmallItem(obj)
    if not obj or not obj.Parent then return false end
    if obj:IsA("Tool") then return true end
    if not (obj:IsA("Model") or obj:IsA("BasePart")) then return false end

    -- Skip humanoid / vehicle
    if obj:FindFirstChildOfClass("Humanoid") then return false end
    if obj:FindFirstChildOfClass("VehicleSeat") then return false end

    if obj:IsA("BasePart") then
        local maxDim = math.max(obj.Size.X, obj.Size.Y, obj.Size.Z)
        return maxDim >= CONFIG.MinItemSize and maxDim <= CONFIG.MaxItemSize
    end

    -- Model: pakai bounding box
    local ok, _, size = pcall(function() return obj:GetBoundingBox() end)
    if ok and size then
        local maxDim = math.max(size.X, size.Y, size.Z)
        return maxDim >= CONFIG.MinItemSize and maxDim <= CONFIG.MaxItemSize
    end
    return false
end

-- ═══════════════════════════════════════════════════════
-- CARI SOURCE TEMPLATE
-- ═══════════════════════════════════════════════════════
local function findToolTemplate(keys)
    local roots = { DRX.RS, DRX.Player:FindFirstChild("Backpack"), DRX.Player.Character, workspace }
    for _, root in ipairs(roots) do
        if root then
            local ok, list = pcall(function() return root:GetDescendants() end)
            if ok then
                for _, obj in ipairs(list) do
                    if obj:IsA("Tool") and matchesAnyKey(obj.Name, keys) then
                        return obj
                    end
                end
            end
        end
    end
    return nil
end

local function findPhysicalTemplate(keys)
    local char, hrp = DRX.GetChar and DRX.GetChar() or nil, nil
    if not hrp then
        local c = DRX.Player.Character
        hrp = c and c:FindFirstChild("HumanoidRootPart")
    end
    local myPos = hrp and hrp.Position or Vector3.zero

    local roots = { workspace }
    local rt = workspace:FindFirstChild("RuntimeItems")
    if rt then table.insert(roots, 1, rt) end

    for _, root in ipairs(roots) do
        local ok, list = pcall(function() return root:GetDescendants() end)
        if ok then
            for _, obj in ipairs(list) do
                if obj and obj.Parent and obj ~= DRX.Player.Character then
                    if not obj:IsDescendantOf(DRX.Player.Character) then
                        if (obj:IsA("Model") or obj:IsA("BasePart"))
                           and matchesAnyKey(obj.Name, keys)
                           and isSmallItem(obj) then
                            -- Pastikan tidak terlalu jauh
                            local pos = DRX.GetObjPos(obj)
                            if pos and (pos - myPos).Magnitude <= CONFIG.MaxSourceDist then
                                return obj
                            end
                        end
                    end
                end
            end
        end
    end
    return nil
end

-- ═══════════════════════════════════════════════════════
-- TEKNIK 1: ADD TO ECS SACK
-- ═══════════════════════════════════════════════════════
local function addItemToSack(displayName, count)
    local ECS = DRX.ECS
    if not ECS or not ECS.ready then return 0 end

    local formats = getSackFormats(displayName)
    local added = 0

    pcall(function()
        local comps = ECS.comps
        local world = ECS.world

        if not comps.ClientStateResource or not comps.Sack then return end

        local eChar = world:get_resource(comps.ClientStateResource)
        if not eChar then return end

        -- Pastikan Sack ada
        if not world:has(eChar, comps.Sack) then
            world:add(eChar, comps.Sack)
            world:set(eChar, comps.Sack, { contents = {}, maxContents = 100 })
        end

        local sack = world:get(eChar, comps.Sack)
        if type(sack) ~= "table" then return end

        sack.maxContents = math.max(tonumber(sack.maxContents) or 10, 100)
        if type(sack.contents) ~= "table" then sack.contents = {} end

        -- Deteksi struktur contents (array vs dict)
        local isArray = (#sack.contents > 0)
        local schema = nil
        for k, v in pairs(sack.contents) do
            if type(k) == "number" then isArray = true end
            if type(v) == "table" then schema = v; break end
        end

        -- Coba tiap format ObjectId sampai ada yang "cocok" (tidak error)
        for _, objId in ipairs(formats) do
            local thisFormatAdded = 0
            for i = 1, count do
                local item = {}

                -- Copy schema kalau ada
                if schema then
                    for k, v in pairs(schema) do item[k] = v end
                end

                -- Field ObjectId & Amount (adaptive)
                local setObjId, setAmount = false, false
                for k in pairs(item) do
                    local kl = string.lower(k)
                    if kl:find("id") or kl:find("name") or kl:find("type") then
                        item[k] = objId
                        setObjId = true
                    elseif kl:find("amount") or kl:find("count") or kl:find("quantity") or kl == "qty" then
                        item[k] = 1
                        setAmount = true
                    end
                end
                if not setObjId then item.ObjectId = objId end
                if not setAmount then item.Amount = 1 end

                if isArray then
                    table.insert(sack.contents, item)
                else
                    sack.contents[objId .. "_" .. tostring(os.clock()) .. "_" .. i] = item
                end
                thisFormatAdded = thisFormatAdded + 1
            end
            added = added + thisFormatAdded
            break -- cukup satu format, kalau multi bisa dibuang
        end

        -- Force sync
        pcall(function() world:set(eChar, comps.Sack, sack) end)
    end)

    return added
end

-- ═══════════════════════════════════════════════════════
-- TEKNIK 2: CLONE TOOL KE BACKPACK (bisa dipakai/dijual)
-- ═══════════════════════════════════════════════════════
local function cloneToolsToBackpack(keys, count)
    local template = findToolTemplate(keys)
    if not template then return 0 end

    local bp = DRX.Player:FindFirstChild("Backpack") or DRX.Player.Character
    if not bp then return 0 end

    local cloned = 0
    for i = 1, count do
        local clone
        if pcall(function() clone = template:Clone() end) and clone then
            pcall(function() clone.Parent = bp end)
            cloned = cloned + 1
        end
    end
    return cloned
end

-- ═══════════════════════════════════════════════════════
-- TEKNIK 3: SPAWN FISIK DI LANTAI (dengan ProximityPrompt)
-- ═══════════════════════════════════════════════════════
local function ensurePrompt(obj, displayName)
    if not obj then return end
    local existing = obj:FindFirstChildWhichIsA("ProximityPrompt", true)
    if existing then
        pcall(function()
            existing.ObjectText = displayName
            existing.ActionText = "Ambil"
            existing.Enabled = true
        end)
        return
    end

    local p = Instance.new("ProximityPrompt")
    p.ObjectText = displayName
    p.ActionText = "Ambil"
    p.HoldDuration = 0
    p.MaxActivationDistance = 12
    p.RequiresLineOfSight = false
    p.Parent = obj
end

local function computeSpawnCF(index, origin, baseY)
    local row = math.floor((index - 1) / CONFIG.PhysicalRowSize)
    local col = (index - 1) % CONFIG.PhysicalRowSize

    local offset = Vector3.new(
        (col - (CONFIG.PhysicalRowSize - 1) / 2) * CONFIG.PhysicalSpacingX,
        0,
        CONFIG.PhysicalOffsetZ - row * CONFIG.PhysicalSpacingZ
    )

    local pos = origin.Position + offset

    -- Raycast untuk cari permukaan tanah
    local params = RaycastParams.new()
    if DRX.Player.Character then
        params.FilterDescendantsInstances = { DRX.Player.Character }
    end
    params.FilterType = Enum.RaycastFilterType.Blacklist

    local hit = workspace:Raycast(
        pos + Vector3.new(0, CONFIG.GroundRayHeight, 0),
        Vector3.new(0, -CONFIG.GroundRayDepth, 0),
        params
    )
    local groundY = hit and hit.Position.Y or (pos.Y - 2)

    return Vector3.new(pos.X, groundY, pos.Z), origin
end

local function spawnPhysicalClones(template, displayName, count)
    local char, hrp = DRX.GetChar and DRX.GetChar() or nil, nil
    if not hrp then
        local c = DRX.Player.Character
        char = c
        hrp = c and c:FindFirstChild("HumanoidRootPart")
    end
    if not char or not hrp then return 0 end

    local origin = hrp.CFrame
    local parentTarget = workspace:FindFirstChild("RuntimeItems") or workspace
    local placed = 0

    for i = 1, count do
        local clone
        if pcall(function() clone = template:Clone() end) and clone then
            -- Hitung posisi
            local spawnPos = computeSpawnCF(i, origin, hrp.Position.Y)

            -- Tentukan offset Y dari bounding box
            local ok, _, size = pcall(function() return clone:GetBoundingBox() end)
            local halfY = (ok and size) and (size.Y / 2) or 0.75
            local finalCF = CFrame.new(spawnPos + Vector3.new(0, halfY + 0.05, 0))

            -- Pindahkan ke posisi target
            if clone:IsA("Model") then
                local okPivot = pcall(function() clone:PivotTo(finalCF) end)
                if not okPivot then
                    local anyPart = clone:FindFirstChildWhichIsA("BasePart", true)
                    if anyPart then
                        pcall(function()
                            local delta = finalCF.Position - clone:GetPivot().Position
                            clone:PivotTo(clone:GetPivot() + delta)
                        end)
                    end
                end
            elseif clone:IsA("BasePart") then
                pcall(function() clone.CFrame = finalCF end)
            end

            -- Anchored + CanCollide false: tetap di tempat tapi tidak lempar pemain
            for _, part in ipairs(clone:GetDescendants()) do
                if part:IsA("BasePart") then
                    pcall(function()
                        part.Anchored = true
                        part.CanCollide = false
                    end)
                end
            end

            -- Tambah ProximityPrompt supaya bisa diambil
            ensurePrompt(clone, displayName)
            pcall(function() clone:SetAttribute("DRXDupe", true) end)
            pcall(function() clone:SetAttribute("DRXObjectId", displayName) end)

            pcall(function() clone.Parent = parentTarget end)
            placed = placed + 1
        end
    end

    return placed
end

-- ═══════════════════════════════════════════════════════
-- TEKNIK 4: FALLBACK — PART KOTAK (kalau template tidak ada)
-- ═══════════════════════════════════════════════════════
local function spawnFallbackPart(displayName, count)
    local char, hrp = DRX.GetChar and DRX.GetChar() or nil, nil
    if not hrp then
        local c = DRX.Player.Character
        char = c
        hrp = c and c:FindFirstChild("HumanoidRootPart")
    end
    if not char or not hrp then return 0 end

    local origin = hrp.CFrame
    local parentTarget = workspace:FindFirstChild("RuntimeItems") or workspace
    local placed = 0

    -- Warna adaptif
    local color = Color3.fromRGB(180, 120, 60)
    local low = string.lower(displayName or "")
    if low:find("snake") then color = Color3.fromRGB(80, 220, 140)
    elseif low:find("bandage") then color = Color3.fromRGB(240, 240, 240)
    elseif low:find("coal") then color = Color3.fromRGB(40, 40, 40)
    elseif low:find("gold") then color = Color3.fromRGB(255, 215, 0)
    elseif low:find("dynamite") then color = Color3.fromRGB(200, 50, 50)
    elseif low:find("revolver") or low:find("shotgun") or low:find("rifle") then
        color = Color3.fromRGB(80, 80, 100)
    end

    for i = 1, count do
        local spawnPos = computeSpawnCF(i, origin, hrp.Position.Y)

        local part = Instance.new("Part")
        part.Name = displayName
        part.Size = Vector3.new(1.4, 1.4, 1.4)
        part.Position = spawnPos + Vector3.new(0, 0.75, 0)
        part.Anchored = true
        part.CanCollide = false
        part.Color = color
        part.Material = Enum.Material.SmoothPlastic
        part:SetAttribute("DRXDupe", true)
        part:SetAttribute("DRXObjectId", displayName)

        ensurePrompt(part, displayName)
        pcall(function() part.Parent = parentTarget end)
        placed = placed + 1
    end

    return placed
end

-- ═══════════════════════════════════════════════════════
-- AUTO PICKUP UNTUK CLONE FISIK (via remote)
-- ═══════════════════════════════════════════════════════
local function tryPickupClones()
    if not DRX.DragRemote and not DRX.PickupRemote and not DRX.ActivateRemote then
        return
    end
    task.wait(0.2)

    for _, obj in ipairs(workspace:GetDescendants()) do
        if obj:GetAttribute("DRXDupe") then
            if DRX.DragRemote then
                pcall(function() DRX.DragRemote:FireServer(obj) end)
            end
            if DRX.PickupRemote then
                pcall(function() DRX.PickupRemote:FireServer(obj) end)
            end
            if DRX.ActivateRemote then
                pcall(function() DRX.ActivateRemote:FireServer(obj) end)
            end
        end
    end
end

-- ═══════════════════════════════════════════════════════
-- FUNGSI UTAMA — SpawnItemSmart
-- ═══════════════════════════════════════════════════════
function DRX.SpawnItemSmart(displayName, count)
    count = tonumber(count) or CONFIG.DefaultCount
    if count < 1 then count = 1 end
    if count > 50 then count = 50 end

    if type(displayName) ~= "string" or displayName == "" then
        log("displayName kosong atau tidak valid")
        return 0, 0, 0
    end

    local keys = getItemKeys(displayName)

    -- 1. Clone Tool ke Backpack (paling penting untuk senjata: bisa dipakai/dijual)
    local toolsAdded = 0
    pcall(function()
        toolsAdded = cloneToolsToBackpack(keys, count)
    end)

    -- 2. Spawn fisik ke lantai (dengan ProximityPrompt)
    local physicalAdded = 0
    local physTemplate = findPhysicalTemplate(keys)
    if physTemplate then
        pcall(function()
            physicalAdded = spawnPhysicalClones(physTemplate, displayName, count)
        end)
    else
        -- Fallback: part kotak berwarna
        pcall(function()
            physicalAdded = spawnFallbackPart(displayName, count)
        end)
    end

    -- 3. Tambah ke ECS Sack (bisa dijual/dipakai via inventory internal)
    local sackAdded = 0
    pcall(function()
        sackAdded = addItemToSack(displayName, count)
    end)

    -- 4. Coba pickup otomatis clone fisik (async)
    task.spawn(function()
        pcall(tryPickupClones)
    end)

    -- 5. Notify
    local total = toolsAdded + physicalAdded + sackAdded
    if DRX.Notify then
        if total > 0 then
            DRX.Notify(string.format("📦 %s → Backpack:%d Fisik:%d Sack:%d",
                displayName, toolsAdded, physicalAdded, sackAdded))
        else
            DRX.Notify("⚠️ Gagal spawn " .. displayName)
        end
    end

    log(string.format("SpawnItemSmart(%s, %d) → tools:%d fisik:%d sack:%d",
        displayName, count, toolsAdded, physicalAdded, sackAdded))

    return toolsAdded, physicalAdded, sackAdded
end

-- ═══════════════════════════════════════════════════════
-- HELPER EKSTERNAL (dipanggil fitur lain)
-- ═══════════════════════════════════════════════════════
DRX.FindItemTemplate = function(displayName)
    local keys = getItemKeys(displayName)
    return findToolTemplate(keys) or findPhysicalTemplate(keys)
end

DRX.DupeToBackpack = function(displayName, count)
    local keys = getItemKeys(displayName)
    return cloneToolsToBackpack(keys, count or CONFIG.DefaultCount)
end

DRX.DupeToSack = function(displayName, count)
    return addItemToSack(displayName, count or CONFIG.DefaultCount)
end

DRX.SpawnPhysicalItem = function(displayName, count)
    local keys = getItemKeys(displayName)
    local template = findPhysicalTemplate(keys)
    if template then
        return spawnPhysicalClones(template, displayName, count or CONFIG.DefaultCount)
    else
        return spawnFallbackPart(displayName, count or CONFIG.DefaultCount)
    end
end

-- ═══════════════════════════════════════════════════════
-- REGISTER: Tidak pakai toggle, tapi kalau nanti ada
-- toggle "Farm" yang mau otomatis dupe, tinggal daftar
-- ═══════════════════════════════════════════════════════
-- Tidak register via RegisterFeature karena Bring Item
-- adalah tombol action, bukan toggle.

-- ═══════════════════════════════════════════════════════
-- LOG AKHIR
-- ═══════════════════════════════════════════════════════
log("════════════════════════════════════════")
log("  dupe.lua loaded")
log("  ECS ready  : " .. tostring(DRX.ECS and DRX.ECS.ready))
log("  DragRemote : " .. tostring(DRX.DragRemote ~= nil))
log("  PickupRemote: " .. tostring(DRX.PickupRemote ~= nil))
log("  SpawnItemSmart tersedia")
log("════════════════════════════════════════")

print("[DRX][dupe] features/dupe.lua loaded.")