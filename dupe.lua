--========================================================
-- dupe.lua | DRX HUB V5.0 — BRING ITEM (ECS SACK + TOOL)
--========================================================

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")

local DRX = _G.DRX
if not DRX then return warn("[DRX][dupe] hub belum siap") end

local Player = DRX.Player or Players.LocalPlayer
local CONFIG = { DefaultCount = 5, MaxCount = 50 }

-- Mapping nama UI (ID/EN) -> kandidat ObjectId Sack + keyword model + tipe
local ITEM_DB = {
    { names = {"batu bara","coal","batubara"}, sackIds = {"coal","Coal","batu_bara"}, keys = {"coal","batu bara","batubara"}, kind = "material" },
    { names = {"perban","bandage"}, sackIds = {"bandage","Bandage","perban"}, keys = {"perban","bandage"}, kind = "heal", heal = 30 },
    { names = {"minyak ular","snake oil","snakeoil","snake_oil"}, sackIds = {"snakeoil","snake_oil","SnakeOil","snake"}, keys = {"minyak ular","snake oil","snakeoil","snake_oil"}, kind = "heal", heal = 50 },
    { names = {"pistol revolver","revolver"}, sackIds = {"revolver","Revolver"}, keys = {"revolver"}, kind = "weapon" },
    { names = {"shotgun"}, sackIds = {"shotgun","Shotgun"}, keys = {"shotgun"}, kind = "weapon" },
    { names = {"rifle"}, sackIds = {"rifle","Rifle"}, keys = {"rifle"}, kind = "weapon" },
    { names = {"revolver ammo","revolverammo"}, sackIds = {"revolverammo","revolver_ammo"}, keys = {"revolver ammo","revolverammo","ammo"}, kind = "ammo" },
    { names = {"shotgun shells","shotgunshells","shells"}, sackIds = {"shotgunshells","shotgun_shells","shells"}, keys = {"shotgun shell","shells","shell"}, kind = "ammo" },
    { names = {"rifle ammo","rifleammo"}, sackIds = {"rifleammo","rifle_ammo"}, keys = {"rifle ammo","rifleammo"}, kind = "ammo" },
    { names = {"molotov"}, sackIds = {"molotov","Molotov"}, keys = {"molotov"}, kind = "throwable" },
    { names = {"dynamite"}, sackIds = {"dynamite","Dynamite"}, keys = {"dynamite"}, kind = "throwable" },
    { names = {"gold bar","goldbar","emas"}, sackIds = {"goldbar","gold_bar","gold"}, keys = {"gold bar","goldbar","gold"}, kind = "valuable" },
}

local function findEntry(name)
    local low = string.lower(name or "")
    for _, e in ipairs(ITEM_DB) do
        for _, nm in ipairs(e.names) do
            if low == nm or low:find(nm, 1, true) then return e end
        end
    end
    return { names = {low}, sackIds = {low}, keys = {low}, kind = "material" }
end

local function matches(text, keys)
    if type(text) ~= "string" then return false end
    local low = string.lower(text)
    for _, k in ipairs(keys) do
        if low:find(k, 1, true) then return true end
    end
    return false
end

local function getActiveChar()
    if DRX.GetActiveCharacter then
        local c = DRX.GetActiveCharacter()
        if c then return c end
    end
    local shadow = workspace:FindFirstChild("DRX_ShadowBody")
    if shadow then return shadow end
    return Player.Character
end

--========================================================
-- 1) ECS SACK INJECTION (biar masuk Kantong & bisa dijual)
--========================================================
local function waitECS()
    local tries = 0
    while tries < 30 do
        if DRX.ECS and DRX.ECS.ready then return DRX.ECS end
        task.wait(0.1)
        tries = tries + 1
    end
    return DRX.ECS
end

local function makeSackItem(schema, objId, amount)
    local item = {}
    if type(schema) == "table" then
        for k, v in pairs(schema) do item[k] = v end
    end

    local setObj, setAmt = false, false
    for k in pairs(item) do
        local kl = string.lower(k)
        if kl:find("id") or kl:find("name") or kl:find("type") or kl == "key" then
            item[k] = objId
            setObj = true
        elseif kl:find("amount") or kl:find("count") or kl:find("quantity") or kl == "qty" then
            item[k] = amount
            setAmt = true
        end
    end

    if not schema then
        item.ObjectId = objId
        item.Id = objId
        item.id = objId
        item.Name = objId
        item.name = objId
        item.Type = objId
        item.type = objId
        item.Amount = amount
        item.Count = amount
        item.count = amount
        item.Quantity = amount
        item.quantity = amount
        item.qty = amount
    else
        if not setObj then item.ObjectId = objId; item.id = objId; item.name = objId end
        if not setAmt then item.Amount = amount; item.Count = amount; item.count = amount end
    end

    return item
end

local function addToSack(entry, count)
    local ECS = waitECS()
    if not ECS or not ECS.world or not ECS.comps then return 0 end

    local world, comps = ECS.world, ECS.comps

    -- Cari komponen Sack
    local sackId = comps.Sack or comps.Inventory or comps.Kantong or comps.Bag
    if not sackId then
        for k, v in pairs(comps) do
            local kl = string.lower(k)
            if kl:find("sack") or kl:find("invent") or kl:find("kantong") or kl:find("bag") then
                sackId = v; break
            end
        end
    end
    if not sackId then return 0 end

    -- Cari resource entity player
    local resId = comps.ClientStateResource or comps.ClientState or comps.LocalPlayerResource or comps.PlayerResource
    if not resId then
        for k, v in pairs(comps) do
            local kl = string.lower(k)
            if kl:find("client") or kl:find("localplayer") or kl:find("player") then
                resId = v; break
            end
        end
    end
    if not resId then return 0 end

    local eChar = world:get_resource(resId)
    if not eChar then return 0 end

    local added = 0
    pcall(function()
        if not world:has(eChar, sackId) then
            world:add(eChar, sackId)
            world:set(eChar, sackId, { contents = {}, maxContents = 500 })
        end

        local sack = world:get(eChar, sackId)
        if type(sack) ~= "table" then
            sack = { contents = {}, maxContents = 500 }
            world:set(eChar, sackId, sack)
        end

        sack.maxContents = math.max(tonumber(sack.maxContents) or 10, 999)
        if type(sack.contents) ~= "table" then sack.contents = {} end

        local contents = sack.contents

        -- Deteksi format: array / dict / schema
        local schema, isArray, hasEntries, dictNumber, dictTable = nil, true, false, false, false
        for k, v in pairs(contents) do
            hasEntries = true
            if type(k) ~= "number" then isArray = false end
            if type(v) == "table" then
                dictTable = true
                if not schema then schema = v end
            elseif type(v) == "number" then
                dictNumber = true
            end
        end
        if not hasEntries then isArray = true end

        local objIds = entry.sackIds or {"item"}

        -- Kalau sudah ada stack item yang sama, tambah amount-nya
        local stacked = false
        if type(contents) == "table" then
            for k, v in pairs(contents) do
                if type(v) == "table" then
                    local curId = v.ObjectId or v.Id or v.id or v.Name or v.name or v.Type
                    if type(curId) == "string" and matches(curId, entry.keys) then
                        for ak, av in pairs(v) do
                            local akl = string.lower(ak)
                            if akl:find("amount") or akl:find("count") or akl:find("quantity") or akl == "qty" then
                                v[ak] = (tonumber(av) or 0) + count
                                stacked = true
                                added = count
                                break
                            end
                        end
                        if stacked then break end
                    end
                end
            end
        end

        if not stacked then
            local objId = objIds[1]

            -- Kalau dict angka murni (contents[objId] = jumlah)
            if dictNumber then
                contents[objId] = (tonumber(contents[objId]) or 0) + count
                added = count
            else
                local item = makeSackItem(schema, objId, count)
                if isArray and not dictTable then
                    table.insert(contents, item)
                elseif dictTable then
                    -- dict berisi table item: masukkan dengan key unik atau objId
                    if contents[objId] == nil then
                        contents[objId] = item
                    else
                        local foundSlot = false
                        for k, v in pairs(contents) do
                            if type(v) == "table" then
                                local curId = v.ObjectId or v.Id or v.id or v.Name or v.name or v.Type
                                if curId == objId then
                                    local curAmt = v.Amount or v.Count or v.count or v.Quantity or 1
                                    v.Amount = curAmt + count
                                    foundSlot = true
                                    break
                                end
                            end
                        end
                        if not foundSlot then
                            contents[objId .. "_" .. tostring(os.clock())] = item
                        end
                    end
                else
                    -- kosong / campur: masukkan array
                    table.insert(contents, item)
                end
                added = count
            end
        end

        pcall(function() world:set(eChar, sackId, sack) end)
        if ECS.Sync then pcall(ECS.Sync) end
        if ECS.flush then pcall(ECS.flush) end
        if ECS.ForceUpdate then pcall(ECS.ForceUpdate) end
    end)

    return added
end

--========================================================
-- 2) TOOL PAKAI/MINUM (Backpack) untuk heal/weapon
--========================================================
local function applyHeal(amount)
    local char = getActiveChar()
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not hum then return end
    local realChar = Player.Character
    local realHum = realChar and realChar:FindFirstChildOfClass("Humanoid")
    local realTargets = {hum, realHum}
    for _, h in ipairs(realTargets) do
        if h and h.Health > 0 then
            h.Health = math.min(h.MaxHealth, h.Health + (amount or 30))
        end
    end
end

local function tryFireConsumeRemote(displayName)
    local folders = {RS, RS:FindFirstChild("Shared"), RS:FindFirstChild("Remotes")}
    for _, root in ipairs(folders) do
        if root then
            for _, obj in ipairs(root:GetDescendants()) do
                if obj:IsA("RemoteEvent") or obj:IsA("RemoteFunction") then
                    local nm = string.lower(obj.Name)
                    if nm:find("use") or nm:find("consume") or nm:find("action") or nm:find("item") or nm:find("eat") or nm:find("drink") then
                        pcall(function()
                            if obj:IsA("RemoteEvent") then
                                obj:FireServer(displayName)
                            else
                                obj:InvokeServer(displayName)
                            end
                        end)
                    end
                end
            end
        end
    end
end

local function createUsableTool(entry, displayName)
    local bp = Player:FindFirstChild("Backpack")
    if not bp then return 0 end

    local tool = Instance.new("Tool")
    tool.Name = displayName
    tool.RequiresHandle = false
    tool.CanBeDropped = false
    if entry.kind == "heal" then
        tool.ToolTip = "Minum / Pakai untuk sembuh"
    elseif entry.kind == "weapon" then
        tool.ToolTip = "Senjata"
    end

    local handle = Instance.new("Part")
    handle.Name = "Handle"
    handle.Size = Vector3.new(0.4, 0.4, 0.4)
    handle.Transparency = 1
    handle.CanCollide = false
    handle.Massless = true
    handle.Parent = tool

    tool.Activated:Connect(function()
        if entry.kind == "heal" then
            applyHeal(entry.heal or 30)
            tryFireConsumeRemote(displayName)
        else
            tryFireConsumeRemote(displayName)
        end
    end)

    tool.Parent = bp
    return 1
end

--========================================================
-- 3) FISIK / VISUAL FALLBACK
--========================================================
local function findTemplateModel(entry)
    local roots = {}
    local rt = workspace:FindFirstChild("RuntimeItems")
    if rt then table.insert(roots, rt) end
    table.insert(roots, workspace)

    for _, root in ipairs(roots) do
        for _, obj in ipairs(root:GetDescendants()) do
            if (obj:IsA("Model") or obj:IsA("BasePart")) and matches(obj.Name, entry.keys) then
                if not obj:FindFirstChildOfClass("Humanoid") then
                    local active = getActiveChar()
                    if not (active and obj:IsDescendantOf(active)) then
                        return obj
                    end
                end
            end
        end
    end
    return nil
end

local function spawnPhysical(entry, displayName, count)
    local template = findTemplateModel(entry)
    if not template then return 0 end

    local active = getActiveChar()
    local hrp = active and active:FindFirstChild("HumanoidRootPart")
    if not hrp then return 0 end

    local parent = workspace:FindFirstChild("RuntimeItems") or workspace
    local placed = 0

    for i = 1, count do
        local clone = template:Clone()
        local angle = (i / math.max(1, count)) * math.pi * 2
        local offset = Vector3.new(math.cos(angle) * 2.2, 0, math.sin(angle) * 2.2)
        local base = hrp.Position + hrp.CFrame.LookVector * 3 + offset

        local params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Blacklist
        params.FilterDescendantsInstances = {active}
        local ray = workspace:Raycast(base + Vector3.new(0, 8, 0), Vector3.new(0, -30, 0), params)
        local y = ray and ray.Position.Y or (base.Y - 2)
        local pos = Vector3.new(base.X, y + 0.4, base.Z)

        if clone:IsA("Model") then
            pcall(function() clone:PivotTo(CFrame.new(pos)) end)
        elseif clone:IsA("BasePart") then
            pcall(function() clone.Position = pos end)
        end

        clone.Parent = parent
        placed = placed + 1

        local prompt = clone:FindFirstChildWhichIsA("ProximityPrompt", true)
        if prompt then
            pcall(function()
                prompt.Enabled = true
                prompt.HoldDuration = 0
                prompt.MaxActivationDistance = 20
                prompt.RequiresLineOfSight = false
            end)
            task.delay(0.1, function()
                pcall(function()
                    prompt:InputHoldBegin()
                    task.wait(0.05)
                    prompt:InputHoldEnd()
                end)
            end)
        end
        task.wait(0.06)
    end

    return placed
end

--========================================================
-- MAIN API
--========================================================
function DRX.SpawnItemSmart(displayName, count)
    count = math.clamp(tonumber(count) or CONFIG.DefaultCount, 1, CONFIG.MaxCount)
    local entry = findEntry(displayName)

    -- 1. Masukkan ke ECS Sack/Kantong (utama: biar muncul di bar bawah & bisa dijual)
    local sackAdded = addToSack(entry, count)

    -- 2. Tool di Backpack hanya untuk heal/weapon (jangan masukkan coal/material ke backpack)
    local toolAdded = 0
    if entry.kind == "heal" or entry.kind == "weapon" then
        toolAdded = createUsableTool(entry, displayName)
    end

    -- 3. Spawn model fisik di dekat pemain (opsional biar kelihatan muncul)
    local placed = 0
    if sackAdded == 0 then
        placed = spawnPhysical(entry, displayName, math.min(count, 5))
    end

    if DRX.Notify then
        if sackAdded > 0 then
            DRX.Notify(string.format("📦 %s ×%d masuk Kantong%s", displayName, sackAdded,
                toolAdded > 0 and " + Tool siap pakai" or ""))
        elseif placed > 0 then
            DRX.Notify(string.format("📦 %s ×%d muncul di dekatmu", displayName, placed))
        else
            DRX.Notify("❌ Gagal memberi " .. displayName .. " (ECS/model tidak ketemu)")
        end
    end

    return toolAdded, placed, sackAdded
end

DRX.GiveItemToBackpack = function(name, count)
    local e = findEntry(name)
    return createUsableTool(e, name)
end

print("[DRX][dupe] dupe.lua loaded — ECS Sack + Tool siap.")
