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

local Players = game:GetService("Players")
local LocalPlayer = DRX.Player or Players.LocalPlayer

-- ═══════════════════════════════════════════════════════
-- KONFIGURASI
-- ═══════════════════════════════════════════════════════
local CONFIG = {
	MaxItemSize      = 18,
	MinItemSize      = 0.2,
	MaxSourceDist    = 800,
	MaxScanNodes     = 4500, -- batas scan agar tidak freeze di map besar

	PhysicalSpacingX = 2.6,
	PhysicalSpacingZ = 2.6,
	PhysicalRowSize  = 4,
	PhysicalOffsetZ  = -4,

	GroundRayHeight  = 10,
	GroundRayDepth   = 40,

	DefaultCount     = 10,
	MaxCount         = 50,
}

-- ═══════════════════════════════════════════════════════
-- MAPPING ITEM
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
	if type(DRX.Log) == "function" then
		pcall(DRX.Log, level or "fitur", "[dupe] " .. tostring(msg))
	else
		print("[DRX][dupe] " .. tostring(msg))
	end
end

local function getPlayerCharAndHrp()
	if type(DRX.GetChar) == "function" then
		local ok, c, hrp = pcall(DRX.GetChar)
		if ok and c then
			return c, hrp or c:FindFirstChild("HumanoidRootPart")
		end
	end
	local c = LocalPlayer and LocalPlayer.Character
	return c, c and c:FindFirstChild("HumanoidRootPart")
end

local function matchesAnyKey(nameStr, keys)
	if type(nameStr) ~= "string" then return false end
	local low = string.lower(nameStr)
	for _, k in ipairs(keys) do
		if low:find(k, 1, true) then
			return true
		end
	end
	return false
end

local function getItemKeys(displayName)
	local low = string.lower(tostring(displayName or ""))
	return ItemSearchKeys[low] or { low }
end

local function getSackFormats(displayName)
	local low = string.lower(tostring(displayName or ""))
	return ItemSackFormats[low] or { low:gsub("%s+", "") }
end

local function isOwnCharacterDescendant(obj, myChar)
	if not obj or not myChar then return false end
	if obj == myChar then return true end
	local ok, res = pcall(function() return obj:IsDescendantOf(myChar) end)
	return ok and res == true
end

local function getSafeObjPos(obj)
	if type(DRX.GetObjPos) == "function" then
		local ok, pos = pcall(DRX.GetObjPos, obj)
		if ok and typeof(pos) == "Vector3" then
			return pos
		end
	end
	if obj:IsA("BasePart") then
		return obj.Position
	end
	if obj:IsA("Model") then
		local ok, cf = pcall(function() return obj:GetPivot() end)
		if ok and typeof(cf) == "CFrame" then
			return cf.Position
		end
	end
	return nil
end

local function isSmallItem(obj)
	if not obj or not obj.Parent then return false end
	if obj:IsA("Tool") then return true end
	if not (obj:IsA("Model") or obj:IsA("BasePart")) then return false end

	if obj:FindFirstChildOfClass("Humanoid") then return false end
	if obj:FindFirstChildOfClass("VehicleSeat") then return false end

	if obj:IsA("BasePart") then
		local maxDim = math.max(obj.Size.X, obj.Size.Y, obj.Size.Z)
		return maxDim >= CONFIG.MinItemSize and maxDim <= CONFIG.MaxItemSize
	end

	local ok, _, size = pcall(function() return obj:GetBoundingBox() end)
	if ok and typeof(size) == "Vector3" then
		local maxDim = math.max(size.X, size.Y, size.Z)
		return maxDim >= CONFIG.MinItemSize and maxDim <= CONFIG.MaxItemSize
	end

	return false
end

-- ═══════════════════════════════════════════════════════
-- CARI SOURCE TEMPLATE
-- ═══════════════════════════════════════════════════════
local function findToolTemplate(keys)
	local myChar = getPlayerCharAndHrp()
	local backpack = LocalPlayer and LocalPlayer:FindFirstChild("Backpack")
	local roots = { DRX.RS, backpack, myChar, workspace }

	for _, root in ipairs(roots) do
		if root then
			local ok, list = pcall(function() return root:GetDescendants() end)
			if ok and type(list) == "table" then
				local limit = math.min(#list, CONFIG.MaxScanNodes)
				for i = 1, limit do
					local obj = list[i]
					if typeof(obj) == "Instance" and obj:IsA("Tool") and matchesAnyKey(obj.Name, keys) then
						return obj
					end
				end
			end
		end
	end
	return nil
end

local function findPhysicalTemplate(keys)
	local myChar, myHrp = getPlayerCharAndHrp()
	local myPos = myHrp and myHrp.Position or Vector3.zero

	local roots = {}
	local rt = workspace:FindFirstChild("RuntimeItems")
	if rt then table.insert(roots, rt) end
	table.insert(roots, workspace)

	for _, root in ipairs(roots) do
		local ok, list = pcall(function() return root:GetDescendants() end)
		if ok and type(list) == "table" then
			local limit = math.min(#list, CONFIG.MaxScanNodes)
			for i = 1, limit do
				local obj = list[i]
				if typeof(obj) == "Instance" and obj.Parent and not isOwnCharacterDescendant(obj, myChar) then
					if (obj:IsA("Model") or obj:IsA("BasePart"))
						and matchesAnyKey(obj.Name, keys)
						and isSmallItem(obj) then
						local pos = getSafeObjPos(obj)
						if pos and (pos - myPos).Magnitude <= CONFIG.MaxSourceDist then
							return obj
						end
					end
				end
			end
		end
	end
	return nil
end

-- ═══════════════════════════════════════════════════════
-- TEKNIK 1: ADD TO ECS SACK (jika tersedia)
-- ═══════════════════════════════════════════════════════
local function addItemToSack(displayName, count)
	local ECS = DRX.ECS
	if not ECS or not ECS.ready or not ECS.comps or not ECS.world then
		return 0
	end

	local formats = getSackFormats(displayName)
	local added = 0

	pcall(function()
		local comps = ECS.comps
		local world = ECS.world
		if not comps.ClientStateResource or not comps.Sack then return end

		local eChar = world:get_resource(comps.ClientStateResource)
		if not eChar then return end

		if not world:has(eChar, comps.Sack) then
			world:add(eChar, comps.Sack)
			world:set(eChar, comps.Sack, { contents = {}, maxContents = 100 })
		end

		local sack = world:get(eChar, comps.Sack)
		if type(sack) ~= "table" then return end

		sack.maxContents = math.max(tonumber(sack.maxContents) or 10, 100)
		if type(sack.contents) ~= "table" then sack.contents = {} end

		local isArray = (#sack.contents > 0)
		local schema = nil
		for k, v in pairs(sack.contents) do
			if type(k) == "number" then isArray = true end
			if type(v) == "table" then
				schema = v
				break
			end
		end

		local primaryId = formats[1] or string.lower(tostring(displayName)):gsub("%s+", "")
		for i = 1, count do
			local item = {}
			if schema then
				for k, v in pairs(schema) do
					item[k] = v
				end
			end

			local setObjId, setAmount = false, false
			for k in pairs(item) do
				local kl = string.lower(tostring(k))
				if kl:find("id", 1, true) or kl:find("name", 1, true) or kl:find("type", 1, true) then
					item[k] = primaryId
					setObjId = true
				elseif kl:find("amount", 1, true) or kl:find("count", 1, true) or kl:find("quantity", 1, true) or kl == "qty" then
					item[k] = 1
					setAmount = true
				end
			end

			if not setObjId then item.ObjectId = primaryId end
			if not setAmount then item.Amount = 1 end

			if isArray then
				table.insert(sack.contents, item)
			else
				sack.contents[primaryId .. "_" .. tostring(os.clock()) .. "_" .. i] = item
			end
			added += 1
		end

		pcall(function() world:set(eChar, comps.Sack, sack) end)
	end)

	return added
end

-- ═══════════════════════════════════════════════════════
-- TEKNIK 2: CLONE TOOL KE BACKPACK
-- ═══════════════════════════════════════════════════════
local function cloneToolsToBackpack(keys, count)
	local template = findToolTemplate(keys)
	if not template then return 0 end

	local myChar = getPlayerCharAndHrp()
	local bp = (LocalPlayer and LocalPlayer:FindFirstChild("Backpack")) or myChar
	if not bp then return 0 end

	local cloned = 0
	for _ = 1, count do
		local okClone, clone = pcall(function() return template:Clone() end)
		if okClone and clone then
			if pcall(function() clone.Parent = bp end) then
				cloned += 1
			end
		end
	end
	return cloned
end

-- ═══════════════════════════════════════════════════════
-- TEKNIK 3: SPAWN FISIK DI LANTAI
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

	pcall(function()
		local p = Instance.new("ProximityPrompt")
		p.ObjectText = displayName
		p.ActionText = "Ambil"
		p.HoldDuration = 0
		p.MaxActivationDistance = 12
		p.RequiresLineOfSight = false
		p.Parent = obj
	end)
end

local function computeSpawnPos(index, origin, myChar)
	local row = math.floor((index - 1) / CONFIG.PhysicalRowSize)
	local col = (index - 1) % CONFIG.PhysicalRowSize

	local offset = Vector3.new(
		(col - (CONFIG.PhysicalRowSize - 1) / 2) * CONFIG.PhysicalSpacingX,
		0,
		CONFIG.PhysicalOffsetZ - row * CONFIG.PhysicalSpacingZ
	)

	local pos = origin.Position + offset

	local params = RaycastParams.new()
	if myChar then
		params.FilterDescendantsInstances = { myChar }
	end
	params.FilterType = Enum.RaycastFilterType.Exclude

	local hit = workspace:Raycast(
		pos + Vector3.new(0, CONFIG.GroundRayHeight, 0),
		Vector3.new(0, -CONFIG.GroundRayDepth, 0),
		params
	)
	local groundY = hit and hit.Position.Y or (pos.Y - 2)

	return Vector3.new(pos.X, groundY, pos.Z)
end

local function spawnPhysicalClones(template, displayName, count)
	local myChar, myHrp = getPlayerCharAndHrp()
	if not myChar or not myHrp then return 0 end

	local origin = myHrp.CFrame
	local parentTarget = workspace:FindFirstChild("RuntimeItems") or workspace
	local placed = 0

	for i = 1, count do
		local okClone, clone = pcall(function() return template:Clone() end)
		if okClone and clone then
			local spawnPos = computeSpawnPos(i, origin, myChar)
			local halfY = 0.75

			if clone:IsA("Model") then
				local okBox, _, size = pcall(function() return clone:GetBoundingBox() end)
				if okBox and typeof(size) == "Vector3" then
					halfY = size.Y * 0.5
				end
				pcall(function()
					clone:PivotTo(CFrame.new(spawnPos + Vector3.new(0, halfY + 0.05, 0)))
				end)
			elseif clone:IsA("BasePart") then
				halfY = clone.Size.Y * 0.5
				pcall(function()
					clone.CFrame = CFrame.new(spawnPos + Vector3.new(0, halfY + 0.05, 0))
				end)
			end

			for _, desc in ipairs(clone:GetDescendants()) do
				if desc:IsA("BasePart") then
					pcall(function()
						desc.Anchored = true
						desc.CanCollide = false
					end)
				end
			end

			ensurePrompt(clone, displayName)
			pcall(function()
				clone:SetAttribute("DRXDupe", true)
				clone:SetAttribute("DRXObjectId", displayName)
				clone.Parent = parentTarget
			end)
			placed += 1
		end
	end

	return placed
end

-- ═══════════════════════════════════════════════════════
-- TEKNIK 4: FALLBACK — PART KOTAK
-- ═══════════════════════════════════════════════════════
local function spawnFallbackPart(displayName, count)
	local myChar, myHrp = getPlayerCharAndHrp()
	if not myChar or not myHrp then return 0 end

	local origin = myHrp.CFrame
	local parentTarget = workspace:FindFirstChild("RuntimeItems") or workspace
	local placed = 0

	local color = Color3.fromRGB(180, 120, 60)
	local low = string.lower(tostring(displayName or ""))
	if low:find("snake", 1, true) then color = Color3.fromRGB(80, 220, 140)
	elseif low:find("bandage", 1, true) then color = Color3.fromRGB(240, 240, 240)
	elseif low:find("coal", 1, true) then color = Color3.fromRGB(40, 40, 40)
	elseif low:find("gold", 1, true) then color = Color3.fromRGB(255, 215, 0)
	elseif low:find("dynamite", 1, true) then color = Color3.fromRGB(200, 50, 50)
	elseif low:find("revolver", 1, true) or low:find("shotgun", 1, true) or low:find("rifle", 1, true) then
		color = Color3.fromRGB(80, 80, 100)
	end

	for i = 1, count do
		local spawnPos = computeSpawnPos(i, origin, myChar)

		local part = Instance.new("Part")
		part.Name = tostring(displayName)
		part.Size = Vector3.new(1.4, 1.4, 1.4)
		part.Position = spawnPos + Vector3.new(0, 0.75, 0)
		part.Anchored = true
		part.CanCollide = false
		part.Color = color
		part.Material = Enum.Material.SmoothPlastic
		part:SetAttribute("DRXDupe", true)
		part:SetAttribute("DRXObjectId", displayName)

		ensurePrompt(part, displayName)
		if pcall(function() part.Parent = parentTarget end) then
			placed += 1
		end
	end

	return placed
end

-- ═══════════════════════════════════════════════════════
-- AUTO PICKUP UNTUK CLONE FISIK (via remote jika ada)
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
	count = math.clamp(math.floor(count), 1, CONFIG.MaxCount)

	if type(displayName) ~= "string" or displayName == "" then
		log("displayName kosong atau tidak valid")
		return 0, 0, 0
	end

	local keys = getItemKeys(displayName)

	local toolsAdded = 0
	pcall(function()
		toolsAdded = cloneToolsToBackpack(keys, count)
	end)

	local physicalAdded = 0
	local physTemplate = findPhysicalTemplate(keys)
	if physTemplate then
		pcall(function()
			physicalAdded = spawnPhysicalClones(physTemplate, displayName, count)
		end)
	else
		pcall(function()
			physicalAdded = spawnFallbackPart(displayName, count)
		end)
	end

	local sackAdded = 0
	pcall(function()
		sackAdded = addItemToSack(displayName, count)
	end)

	task.spawn(function()
		pcall(tryPickupClones)
	end)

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
-- HELPER EKSTERNAL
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
	end
	return spawnFallbackPart(displayName, count or CONFIG.DefaultCount)
end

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
