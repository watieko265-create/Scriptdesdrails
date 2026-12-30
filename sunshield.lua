--========================================================
-- features/sunshield.lua | DRX HUB V5.0
-- Fitur: Sun Shield Vampir — auto-heal + spawn/dupe heal items + anti-sun helper
-- ToggleKey: "SunShield" (sesuai ui.lua)
--========================================================

local DRX = _G.DRX
if not DRX then
	warn("[DRX][sunshield] core.lua belum di-load.")
	return
end

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local LocalPlayer = DRX.Player or Players.LocalPlayer

-- ═══════════════════════════════════════════════════════
-- KONFIGURASI
-- ═══════════════════════════════════════════════════════
local CONFIG = {
	RequireVampireClass = false,       -- set true jika ingin membatasi ke class Vampir saja
	VampireKeywords = { "vampire", "vampyr", "blood", "nosferatu" },

	-- Pengaturan item yang ingin di-spawn / di-dupe saat toggle ON
	SpawnOnActivate = {
		{ name = "Snake Oil", count = 10 },
		{ name = "Bandage",   count = 10 },
	},
	SpawnDelay = 0.12,
	TryRemoteSpawnFallback = true,     -- coba cari remote spawn/give/dupe jika SpawnItemSmart kosong

	-- Pengaturan Auto-Heal agar darah tidak mudah turun
	AutoHealEnabled = true,
	AutoHealThreshold = 0.95,          -- pakai item heal jika HP di bawah 95%
	HealCooldown = 0.25,               -- jeda antar pakai item heal (detik)
	HealKeywords = {
		"snake", "oil", "bandage", "medkit", "blood", "potion", "heal",
	},

	-- Anti-sun / stabilitas karakter tanpa mengunci gerakan
	KeepHealthFullClient = true,
	MaxHealthTarget = 100000,
	LoopInterval = 0.08,
}

-- ═══════════════════════════════════════════════════════
-- STATE
-- ═══════════════════════════════════════════════════════
local Runtime = {
	on = false,
	thread = nil,
	charConn = nil,
	lastHealAttempt = 0,
	busyHealing = false,
}

-- ═══════════════════════════════════════════════════════
-- HELPER — KARAKTER & CLASS VAMPIR
-- ═══════════════════════════════════════════════════════
local function getChar()
	if DRX.GetChar then
		local c, hrp, hum = DRX.GetChar()
		return c, hrp, hum
	end
	local c = LocalPlayer and LocalPlayer.Character
	if c then
		return c, c:FindFirstChild("HumanoidRootPart"), c:FindFirstChildOfClass("Humanoid")
	end
	return nil, nil, nil
end

local function matchesVampireKeyword(val)
	if type(val) ~= "string" then return false end
	local low = string.lower(val)
	for _, kw in ipairs(CONFIG.VampireKeywords) do
		if low:find(kw, 1, true) then
			return true
		end
	end
	return false
end

local function isVampireClassActive()
	if not CONFIG.RequireVampireClass then
		return true
	end

	if type(DRX.GetClass) == "function" then
		local ok, res = pcall(DRX.GetClass)
		if ok and matchesVampireKeyword(tostring(res)) then
			return true
		end
	end

	if type(DRX.Class) == "string" and matchesVampireKeyword(DRX.Class) then
		return true
	end

	local char = getChar()
	for _, obj in ipairs({ LocalPlayer, char }) do
		if obj then
			local okAttrs, attrs = pcall(function() return obj:GetAttributes() end)
			if okAttrs and type(attrs) == "table" then
				for _, v in pairs(attrs) do
					if matchesVampireKeyword(tostring(v)) then
						return true
					end
				end
			end
			for _, desc in ipairs(obj:GetDescendants()) do
				if desc:IsA("StringValue") and matchesVampireKeyword(desc.Value) then
					return true
				end
			end
		end
	end

	return false
end

-- ═══════════════════════════════════════════════════════
-- HELPER — AMBIL / DUPE / SPAWN ITEM KE INVENTORY
-- ═══════════════════════════════════════════════════════
local function tryRemoteSpawn(itemName, count)
	if not CONFIG.TryRemoteSpawnFallback then return 0 end

	local added = 0
	local keywords = { "spawn", "give", "item", "dupe", "buy", "purchase", "add" }

	for _, obj in ipairs(ReplicatedStorage:GetDescendants()) do
		if obj:IsA("RemoteEvent") or obj:IsA("RemoteFunction") then
			local lowName = string.lower(obj.Name)
			local relevant = false
			for _, kw in ipairs(keywords) do
				if lowName:find(kw, 1, true) then
					relevant = true
					break
				end
			end

			if relevant then
				for i = 1, count do
					if not Runtime.on then break end
					local ok = pcall(function()
						if obj:IsA("RemoteEvent") then
							obj:FireServer(itemName, 1)
							obj:FireServer({ Name = itemName, Item = itemName, Count = 1 })
						elseif obj:IsA("RemoteFunction") then
							obj:InvokeServer(itemName, 1)
						end
					end)
					if ok then
						added += 1
					end
					task.wait(0.03)
				end
			end
		end
	end

	return added
end

local function countMatchingTools(itemName)
	local char = getChar()
	local backpack = LocalPlayer and LocalPlayer:FindFirstChild("Backpack")
	local lowTarget = string.lower(itemName)
	local total = 0

	for _, container in ipairs({ char, backpack }) do
		if container then
			for _, tool in ipairs(container:GetChildren()) do
				if tool:IsA("Tool") then
					local lowTool = string.lower(tool.Name)
					if lowTool:find(lowTarget, 1, true) then
						total += 1
					end
				end
			end
		end
	end

	return total
end

local function spawnOrDupeItem(displayName, count)
	local beforeCount = countMatchingTools(displayName)
	local spawnedCount = 0

	-- 1. Coba lewat DRX.SpawnItemSmart jika tersedia di hub
	if type(DRX.SpawnItemSmart) == "function" then
		local ok, a, b, c = pcall(DRX.SpawnItemSmart, displayName, count)
		if ok then
			spawnedCount = (tonumber(a) or 0) + (tonumber(b) or 0) + (tonumber(c) or 0)
		end
	end

	-- 2. Jika belum bertambah di inventory, coba jalur remote fallback
	local afterSmart = countMatchingTools(displayName)
	if afterSmart <= beforeCount and spawnedCount <= 0 then
		tryRemoteSpawn(displayName, count)
	end

	local finalCount = countMatchingTools(displayName)
	local gained = math.max(0, finalCount - beforeCount)
	return gained, spawnedCount
end

-- ═══════════════════════════════════════════════════════
-- AUTO-HEAL (PAKAI SNAKE OIL / BANDAGE OTOMATIS)
-- ═══════════════════════════════════════════════════════
local function findBestHealTool()
	local char = getChar()
	local backpack = LocalPlayer and LocalPlayer:FindFirstChild("Backpack")
	if not char then return nil end

	-- Prioritaskan Bandage lalu Snake Oil / item heal lain
	local priority = { "bandage", "snake", "oil", "medkit", "blood", "potion", "heal" }
	local containers = { char, backpack }

	for _, kw in ipairs(priority) do
		for _, cont in ipairs(containers) do
			if cont then
				for _, item in ipairs(cont:GetChildren()) do
					if item:IsA("Tool") and string.lower(item.Name):find(kw, 1, true) then
						return item
					end
				end
			end
		end
	end

	return nil
end

local function useHealItemNow()
	if Runtime.busyHealing then return false end
	local now = os.clock()
	if now - Runtime.lastHealAttempt < CONFIG.HealCooldown then return false end

	local char, _, hum = getChar()
	if not char or not hum or hum.Health <= 0 then return false end

	local tool = findBestHealTool()
	if not tool then return false end

	Runtime.busyHealing = true
	Runtime.lastHealAttempt = now

	local prevTool = char:FindFirstChildOfClass("Tool")

	pcall(function()
		if tool.Parent ~= char then
			hum:EquipTool(tool)
		end
	end)

	task.wait(0.05)

	pcall(function()
		tool:Activate()
	end)

	task.wait(0.08)

	-- Kembalikan tool sebelumnya bila user sedang memegang senjata/item lain
	if prevTool and prevTool ~= tool and prevTool.Parent == char then
		pcall(function()
			hum:EquipTool(prevTool)
		end)
	end

	Runtime.busyHealing = false
	return true
end

-- ═══════════════════════════════════════════════════════
-- MAIN LOOP
-- ═══════════════════════════════════════════════════════
local function sunShieldLoop()
	while Runtime.on do
		local char, _, hum = getChar()
		if char and hum and hum.Health > 0 and isVampireClassActive() then
			if CONFIG.KeepHealthFullClient then
				if hum.MaxHealth < CONFIG.MaxHealthTarget then
					pcall(function()
						hum.MaxHealth = CONFIG.MaxHealthTarget
						hum.Health = CONFIG.MaxHealthTarget
					end)
				elseif hum.Health < hum.MaxHealth then
					pcall(function()
						hum.Health = hum.MaxHealth
					end)
				end
			end

			if CONFIG.AutoHealEnabled then
				local maxHp = math.max(1, hum.MaxHealth)
				if (hum.Health / maxHp) < CONFIG.AutoHealThreshold then
					useHealItemNow()
				end
			end
		end

		task.wait(CONFIG.LoopInterval)
	end
end

-- ═══════════════════════════════════════════════════════
-- ACTIVATE / DEACTIVATE
-- ═══════════════════════════════════════════════════════
local function activate()
	if Runtime.on then return true end
	Runtime.on = true

	if LocalPlayer and not Runtime.charConn then
		Runtime.charConn = LocalPlayer.CharacterAdded:Connect(function()
			task.wait(0.5)
		end)
	end

	Runtime.thread = task.spawn(sunShieldLoop)

	task.spawn(function()
		local totalGained = 0
		for _, entry in ipairs(CONFIG.SpawnOnActivate) do
			if not Runtime.on then break end
			local gained = spawnOrDupeItem(entry.name, entry.count)
			totalGained += gained
			task.wait(CONFIG.SpawnDelay)
		end

		if DRX.Notify then
			if totalGained > 0 then
				DRX.Notify(("🛡️ Sun Shield ON — +%d item masuk ke inventory"):format(totalGained))
			else
				DRX.Notify("🛡️ Sun Shield ON — auto-heal aktif (cek dupe.lua jika item belum masuk)")
			end
		end
	end)

	return true
end

local function deactivate()
	Runtime.on = false

	if Runtime.thread then
		pcall(task.cancel, Runtime.thread)
		Runtime.thread = nil
	end

	if Runtime.charConn then
		Runtime.charConn:Disconnect()
		Runtime.charConn = nil
	end

	if DRX.Notify then
		DRX.Notify("🛡️ Sun Shield OFF")
	end
end

-- ═══════════════════════════════════════════════════════
-- HOOK CHARACTER ADDED & REGISTER KE HUB
-- ═══════════════════════════════════════════════════════
local previousOnCharacterAdded = DRX.OnCharacterAdded
DRX.OnCharacterAdded = function()
	if previousOnCharacterAdded then
		pcall(previousOnCharacterAdded)
	end
end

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

DRX.SunShieldActive = function()
	return Runtime.on
end

print("[DRX][sunshield] features/sunshield.lua loaded.")
