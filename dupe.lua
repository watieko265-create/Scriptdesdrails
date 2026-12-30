--========================================================
-- dupe.lua | DRX HUB V5.0 — REAL ITEM GIVER
-- Masuk Backpack (Tool asli / heal tool) + ECS Sack (Kantong)
--========================================================

local Players = game:GetService("Players")
local DRX = _G.DRX
if not DRX then
    warn("[DRX][dupe] core.lua belum di-load.")
    return
end

DRX.ToggleHandlers = DRX.ToggleHandlers or {}
local Player = DRX.Player or Players.LocalPlayer

local CONFIG = {
    DefaultCount = 10,
    MaxCount = 50,
}

local ITEM_DB = {
    { names = {"coal","batu bara","batubara"}, sackIds = {"coal","Coal"} },
    { names = {"bandage","perban","perban medis"}, sackIds = {"bandage","Bandage","perban"}, heal = true, healAmount = 25 },
    { names = {"snake oil","snakeoil","snake_oil","minyak ular","minyakular"}, sackIds = {"snakeoil","snake_oil","SnakeOil","snake","minyak_ular"}, heal = true, healAmount = 50 },
    { names = {"revolver"}, sackIds = {"revolver","Revolver"}, weapon = true },
    { names = {"shotgun"}, sackIds = {"shotgun","Shotgun"}, weapon = true },
    { names = {"rifle"}, sackIds = {"rifle","Rifle"}, weapon = true },
    { names = {"revolver ammo","peluru revolver","revolverammo"}, sackIds = {"revolverammo","revolver_ammo","revolverAmmo"} },
    { names = {"shotgun shells","peluru shotgun","shotgunshells","shells","shell"}, sackIds = {"shotgunshells","shotgun_shells","shells","shell"} },
    { names = {"rifle ammo","peluru rifle","rifleammo"}, sackIds = {"rifleammo","rifle_ammo"} },
    { names = {"molotov"}, sackIds = {"molotov","Molotov"} },
    { names = {"dynamite"}, sackIds = {"dynamite","Dynamite"} },
    { names = {"gold bar","goldbar","batang emas","emas"}, sackIds = {"goldbar","gold_bar","gold"} },
}

local function matchesAny(name, keys)
    if type(name) ~= "string" then return false end
    local low = string.lower(name)
    for _, k in ipairs(keys) do
        if low:find(k, 1, true) then return true end
    end
    return false
end

local function findEntry(displayName)
    local low = string.lower(displayName or "")
    for _, entry in ipairs(ITEM_DB) do
        for _, nm in ipairs(entry.names) do
            if low == nm or low:find(nm, 1, true) then
                return entry
            end
        end
    end
    return nil
end

-- ═══════════════════════════════════════════════════════
-- CACHE TOOL TEMPLATE (jangan pakai ipairs campur nil!)
-- ═══════════════════════════════════════════════════════
local toolCache = {}
local cacheBuilt = false

local function scanToolsIn(root)
    if not root then return end
    local ok, desc = pcall(function() return root:GetDescendants() end)
    if not ok then return end
    for _, obj in ipairs(desc) do
        if obj:IsA("Tool") then
            toolCache[#toolCache + 1] = obj
        end
    end
end

local function refreshToolCache()
    if cacheBuilt then return end
    cacheBuilt = true
    toolCache = {}
    scanToolsIn(DRX.RS or game:GetService("ReplicatedStorage"))
    scanToolsIn(workspace)
    for _, plr in ipairs(Players:GetPlayers()) do
        scanToolsIn(plr:FindFirstChild("Backpack"))
        scanToolsIn(plr.Character)
    end
end

local function findToolTemplate(keys)
    -- Cek Backpack & Character sendiri dulu
    for _, cont in ipairs({Player:FindFirstChild("Backpack"), Player.Character}) do
        if cont then
            for _, obj in ipairs(cont:GetChildren()) do
                if obj:IsA("Tool") and matchesAny(obj.Name, keys) then
                    return obj
                end
            end
        end
    end
    refreshToolCache()
    for _, tool in ipairs(toolCache) do
        if tool and tool.Parent and matchesAny(tool.Name, keys) then
            return tool
        end
    end
    return nil
end

-- ═══════════════════════════════════════════════════════
-- FALLBACK HEAL TOOL (kalau template game tidak ketemu)
-- ═══════════════════════════════════════════════════════
local function createFallbackHealTool(entry, displayName)
    local bp = Player:FindFirstChild("Backpack")
    if not bp then return nil end

    local tool = Instance.new("Tool")
    tool.Name = displayName
    tool.RequiresHandle = false
    tool.CanBeDropped = false
    tool.ToolTip = displayName

    local handle = Instance.new("Part")
    handle.Name = "Handle"
    handle.Size = Vector3.new(0.35, 0.35, 0.35)
    handle.Transparency = 1
    handle.CanCollide = false
    handle.Massless = true
    handle.Parent = tool

    tool.Activated:Connect(function()
        local char = Player.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if hum and hum.Health > 0 then
            hum.Health = math.min(hum.MaxHealth, hum.Health + (entry.healAmount or 25))
        end
    end)

    tool.Parent = bp
    return tool
end

-- ═══════════════════════════════════════════════════════
-- GIVE TOOL KE BACKPACK
-- ═══════════════════════════════════════════════════════
local function giveTools(entry, displayName, count)
    count = math.clamp(tonumber(count) or 1, 1, CONFIG.MaxCount)
    local bp = Player:FindFirstChild("Backpack")
    if not bp then return 0 end

    local template = findToolTemplate(entry.names)
    local added = 0

    if template then
        for i = 1, count do
            local ok, clone = pcall(function() return template:Clone() end)
            if ok and clone then
                clone.Parent = bp
                added = added + 1
            end
        end
    elseif entry.heal then
        -- minimal buat heal tool yang bisa dipakai
        for i = 1, math.min(count, 3) do
            if createFallbackHealTool(entry, displayName) then
                added = added + 1
            end
        end
    end

    return added
end

-- ═══════════════════════════════════════════════════════
-- ECS SACK (KANTONG)
-- ═══════════════════════════════════════════════════════
local function waitECS()
    if not DRX.ECS then return nil end
    local tries = 0
    while not (DRX.ECS and DRX.ECS.ready) and tries < 20 do
        task.wait(0.1)
        tries = tries + 1
    end
    if DRX.ECS and DRX.ECS.ready then return DRX.ECS end
    return nil
end

local function addToSack(entry, count)
    local ECS = waitECS()
    if not ECS then return 0 end

    local world, comps = ECS.world, ECS.comps
    if not world or not comps then return 0 end

    local sackId = comps.Sack or comps.Inventory or comps.Kantong or comps.Bag
    if not sackId then return 0 end

    local resId = comps.ClientStateResource or comps.ClientState or comps.LocalPlayerResource or comps.PlayerResource
    if not resId then
        for k, v in pairs(comps) do
            local kl = string.lower(k)
            if kl:find("client") or kl:find("localplayer") or kl:find("player") then
                resId = v
                break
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
            world:set(eChar, sackId, {contents = {}, maxContents = 100})
        end

        local sack = world:get(eChar, sackId)
        if type(sack) ~= "table" then
            sack = {contents = {}, maxContents = 100}
            world:set(eChar, sackId, sack)
        end

        sack.maxContents = math.max(tonumber(sack.maxContents) or 10, 100)
        if type(sack.contents) ~= "table" then sack.contents = {} end

        local contents = sack.contents
        local primaryId = entry.sackIds[1]

        local existingSchema, isArray, hasEntries, dictNumber = nil, true, false, false
        for k, v in pairs(contents) do
            hasEntries = true
            if type(k) ~= "number" then isArray = false end
            if type(v) == "table" and not existingSchema then existingSchema = v end
            if type(v) == "number" then dictNumber = true end
        end
        if not hasEntries then isArray = true end

        local function makeItem(id, amount)
            local item = {}
            if existingSchema then
                for k, v in pairs(existingSchema) do item[k] = v end
            end

            local setObj, setAmt = false, false
            for k in pairs(item) do
                local kl = string.lower(k)
                if kl:find("id") or kl:find("name") or kl:find("type") then
                    item[k] = id
                    setObj = true
                elseif kl:find("amount") or kl:find("count") or kl:find("quantity") or kl == "qty" then
                    item[k] = amount
                    setAmt = true
                end
            end
            if not setObj then item.ObjectId = id end
            if not setAmt then item.Amount = amount end

            if not existingSchema then
                item.Id = id; item.id = id
                item.ObjectId = id
                item.Name = id; item.name = id
                item.Amount = amount
                item.Count = amount; item.count = amount
                item.Quantity = amount; item.quantity = amount
            end
            return item, setObj, setAmt
        end

        if dictNumber then
            contents[primaryId] = (tonumber(contents[primaryId]) or 0) + count
            added = count
        elseif isArray then
            local item, setObj, setAmt = makeItem(primaryId, count)
            if not existingSchema or setAmt then
                table.insert(contents, item)
                added = count
            else
                for i = 1, count do
                    local it = makeItem(primaryId, 1)
                    table.insert(contents, it)
                end
                added = count
            end
        else
            local item = makeItem(primaryId, count)
            contents[primaryId] = item
            added = count
        end

        pcall(function() world:set(eChar, sackId, sack) end)
    end)

    return added
end

-- ═══════════════════════════════════════════════════════
-- FUNGSI UTAMA
-- ═══════════════════════════════════════════════════════
function DRX.SpawnItemSmart(displayName, count, opts)
    opts = opts or {}
    count = math.clamp(tonumber(count) or CONFIG.DefaultCount, 1, CONFIG.MaxCount)

    if type(displayName) ~= "string" or displayName == "" then
        return 0, 0, 0
    end

    local entry = findEntry(displayName)
    if not entry then
        if DRX.Notify then DRX.Notify("❌ Item tidak dikenal: " .. displayName) end
        return 0, 0, 0
    end

    local toolCount = opts.toolCount
    if toolCount == nil then toolCount = 1 end

    local toolsAdded = 0
    if opts.tools ~= false then
        toolsAdded = giveTools(entry, displayName, toolCount)
    end

    local sackAdded = addToSack(entry, count)
    local total = toolsAdded + sackAdded

    if DRX.Notify then
        if total > 0 then
            DRX.Notify(string.format("📦 %s → Backpack:%d Kantong:%d", displayName, toolsAdded, sackAdded))
        else
            DRX.Notify("⚠️ Gagal memberi " .. displayName .. " (template/ECS tidak ketemu)")
        end
    end

    return toolsAdded, 0, sackAdded
end

function DRX.GiveItemToBackpack(displayName, count, toolCount)
    return DRX.SpawnItemSmart(displayName, count, {toolCount = toolCount or 1})
end

DRX.FindItemTemplate = function(displayName)
    local entry = findEntry(displayName)
    if not entry then return nil end
    return findToolTemplate(entry.names)
end

DRX.DupeToBackpack = function(displayName, count)
    local entry = findEntry(displayName)
    if not entry then return 0 end
    return giveTools(entry, displayName, count or 1)
end

DRX.DupeToSack = function(displayName, count)
    local entry = findEntry(displayName)
    if not entry then return 0 end
    return addToSack(entry, count or CONFIG.DefaultCount)
end

print("[DRX][dupe] dupe.lua loaded — real item giver aktif.")
