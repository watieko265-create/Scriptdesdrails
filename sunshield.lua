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
	HealCooldown = 0.65,          -- jeda minimal antar auto-minum (detik)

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

	-- Pertahankan item yang sudah muncul di Backpack / inventori saat OFF atau respawn
	KeepBackpackItems = true,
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
		local ok, c, hrp, hum = pcall(DRX.GetChar)
		if ok and c then
			return c, hrp, hum
		end
	end
	local c = DRX.Player and DRX.Player.Character
	if c then
		return c, c:FindFirstChild("HumanoidRootPart"), c:FindFirstChildOfClass("Humanoid")
	end
	return nil, nil, nil
end

local function applyProtectionToChar()
	local _, _, hum = getChar()
	if not hum then return end
	pcall(function()
		hum.BreakJointsOnDeath = false
	end)
	pcall(function()
		hum:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
	end)
end

local function removeProtectionFromChar()
	local _, _, hum = getChar()
	if not hum then return end
	pcall(function()
		hum:SetStateEnabled(Enum.HumanoidStateType.Dead, true)
	end)
end

-- ═══════════════════════════════════════════════════════
-- AUTO USE HEAL ITEM (tanpa menghapus item dari Backpack)
-- ═══════════════════════════════════════════════════════
local function useHealItem()
	local now = os.clock()
	if now - Runtime.lastHealAttempt < CONFIG.HealCooldown then return false end
	Runtime.lastHealAttempt = now

	local char, _, hum = getChar()
	if not char or not hum or hum.Health <= 0 then return false end

	local backpack = DRX.Player and DRX.Player:FindFirstChild("Backpack")
	local containers = { char, backpack }

	for _, cont in ipairs(containers) do
		if cont then
			for _, item in ipairs(cont:GetChildren()) do
				if item:IsA("Tool") then
					local nm = string.lower(item.Name or "")
					for _, kw in ipairs(CONFIG.HealKeywords) do
						if nm:find(kw, 1, true) then
							if item.Parent ~= char then
								pcall(function() hum:EquipTool(item) end)
								task.wait(0.08)
							end
							pcall(function() item:Activate() end)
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
	params.FilterDescendantsInstances = { char }
	params.FilterType = Enum.RaycastFilterType.Exclude

	local color = Color3.fromRGB(180, 120, 60)
	local low = string.lower(displayName or "")
	if low:find("snake", 1, true) then color = Color3.fromRGB(80, 220, 140)
	elseif low:find("bandage", 1, true) then color = Color3.fromRGB(240, 240, 240) end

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

		local prompt = Instance.new("ProximityPrompt")
		prompt.ObjectText = displayName
		prompt.ActionText = "Ambil"
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = 12
		prompt.RequiresLineOfSight = false
		prompt.Parent = part

		part.Parent = parentTarget
		placed += 1
	end
	return placed
end

local function spawnItem(displayName, count)
	if DRX.SpawnItemSmart then
		local ok, toolAdded, physAdded, sackAdded = pcall(DRX.SpawnItemSmart, displayName, count)
		if ok then
			return (toolAdded or 0) + (physAdded or 0) + (sackAdded or 0)
		end
	end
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
		local char, _, hum = getChar()
		if char and hum and hum.Health > 0 then
			if hum.MaxHealth < CONFIG.MaxHealthTarget then
				pcall(function()
					hum.MaxHealth = CONFIG.MaxHealthTarget
					hum.Health = CONFIG.MaxHealthTarget
				end)
			end

			if hum.Health < hum.MaxHealth then
				pcall(function() hum.Health = hum.MaxHealth end)
			end

			local ratio = hum.Health / math.max(1, hum.MaxHealth)
			if ratio < CONFIG.AutoHealThreshold then
				if hum.Health < hum.MaxHealth * 0.9 then
					useHealItem()
				end
			end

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

	applyProtectionToChar()

	if not Runtime.charConn and DRX.Player then
		Runtime.charConn = DRX.Player.CharacterAdded:Connect(function()
			task.wait(0.8)
			if Runtime.on then
				applyProtectionToChar()
			end
		end)
	end

	Runtime.thread = task.spawn(sunShieldLoop)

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

	if DRX.Notify then
		DRX.Notify("🛡️ Sun Shield Vampir ON")
	end

	return true
end

local function deactivate()
	Runtime.on = false

	if Runtime.thread then
		pcall(task.cancel, Runtime.thread)
		Runtime.thread = nil
	end

	removeProtectionFromChar()

	-- Item yang sudah muncul di Backpack / inventori tidak dihapus agar tetap ada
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

DRX.SunShieldActive = function()
	return Runtime.on
end

print("[DRX][sunshield] features/sunshield.lua loaded.")
