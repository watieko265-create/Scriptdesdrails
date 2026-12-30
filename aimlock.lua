--========================================================
-- features/aimlock.lua | DRX HUB V5.0
-- Fitur: Aimlock Kepala — aktif saat megang senjata + titik merah bidikan
-- ToggleKey: "AimLock" (sesuai ui.lua)
--========================================================

local DRX = _G.DRX
if not DRX then
	warn("[DRX][aimlock] core.lua belum di-load.")
	return
end

local Players = game:GetService("Players")
local RunService = DRX.RunService or game:GetService("RunService")
local UIS = game:GetService("UserInputService")

local LocalPlayer = DRX.Player or Players.LocalPlayer

-- ═══════════════════════════════════════════════════════
-- KONFIGURASI
-- ═══════════════════════════════════════════════════════
local CONFIG = {
	MaxRange = 350,                 -- radius deteksi target (stud)
	Smoothness = 0.22,              -- 0 = instant, makin besar makin halus (0.15 - 0.35 disarankan)
	RequireGunEquipped = true,      -- true = hanya aktif saat memegang Tool senjata tembakan
	TrackTargetOnScreen = true,     -- true = titik merah mengikuti posisi kepala target di layar

	-- Kata kunci nama/tipe Tool senjata tembakan
	GunKeywords = {
		"gun", "revolver", "shotgun", "rifle", "pistol", "sniper", "carbine",
		"smg", "ar", "musket", "blaster", "launcher", "ammo", "firearm",
	},

	-- Titik merah bidikan
	CrosshairSize = 10,             -- ukuran titik merah (pixel)
	CrosshairColor = Color3.fromRGB(255, 35, 35),
	CrosshairIdleColor = Color3.fromRGB(190, 60, 60),
	CrosshairOutline = Color3.fromRGB(255, 255, 255),

	FaceEnemy = true,               -- putar karakter menghadap target saat lock
	LockMouseCenter = false,        -- biarkan false agar layar tidak geser-geser / bergetar
	TargetPriority = "distance",    -- "distance" atau "nearest-to-cursor"
	IgnoreTeam = true,              -- skip pemain satu tim
	IgnoreDead = true,              -- skip target mati
	IgnoreNPC = false,              -- false = ikut lock ke NPC musuh
	FilterFriendlyNPC = true,       -- skip NPC ramah seperti Banker / Shopkeeper / Villager
	FriendlyNpcKeywords = {
		"banker", "shop", "merchant", "vendor", "villager", "civilian", "npc_friend", "friendly",
	},
	NpcScanInterval = 0.35,         -- jeda scan NPC (detik) agar tidak lag
	MaxScanNodes = 4000,            -- batas node scan agar tidak freeze di map besar
}

-- ═══════════════════════════════════════════════════════
-- STATE
-- ═══════════════════════════════════════════════════════
local Runtime = {
	on = false,
	crosshairGui = nil,
	crosshairDot = nil,
	renderBindName = "DRX_Aimlock_Target",
	lastTargetName = "",
	cachedNpcs = {},
	lastNpcScan = 0,
	savedAutoRotate = nil,
	savedMouseBehavior = nil,
	charAddedConn = nil,
}

-- ═══════════════════════════════════════════════════════
-- HELPER — Karakter & Senjata Tembakan
-- ═══════════════════════════════════════════════════════
local function getMyChar()
	local c = LocalPlayer and LocalPlayer.Character
	if c then
		return c, c:FindFirstChild("HumanoidRootPart"), c:FindFirstChildOfClass("Humanoid")
	end
	return nil, nil, nil
end

local function isGunTool(tool)
	if not tool or not tool:IsA("Tool") then return false end

	-- Jika punya atribut/nilai ammo atau tipe senjata, anggap senjata tembakan
	if tool:GetAttribute("Ammo") ~= nil or tool:GetAttribute("MaxAmmo") ~= nil or tool:GetAttribute("Clip") ~= nil then
		return true
	end

	local nameLow = string.lower(tool.Name or "")
	for _, kw in ipairs(CONFIG.GunKeywords) do
		if nameLow:find(kw, 1, true) then
			return true
		end
	end

	for _, desc in ipairs(tool:GetDescendants()) do
		if desc:IsA("StringValue") or desc:IsA("NumberValue") or desc:IsA("IntValue") then
			local dLow = string.lower(desc.Name)
			if dLow:find("ammo", 1, true) or dLow:find("firemode", 1, true) or dLow:find("recoil", 1, true) then
				return true
			end
		end
	end

	return false
end

local function hasEquippedGun()
	if not CONFIG.RequireGunEquipped then
		return true
	end
	local char = getMyChar()
	if not char then return false end

	for _, child in ipairs(char:GetChildren()) do
		if isGunTool(child) then
			return true
		end
	end

	return false
end

-- ═══════════════════════════════════════════════════════
-- HELPER — Cari Target Entity Jahat
-- ═══════════════════════════════════════════════════════
local function isSameTeam(player)
	if not CONFIG.IgnoreTeam or not LocalPlayer then return false end
	local ok, same = pcall(function()
		return player.Team ~= nil and LocalPlayer.Team ~= nil and player.Team == LocalPlayer.Team
	end)
	return ok and same
end

local function isFriendlyNpc(model)
	if not CONFIG.FilterFriendlyNPC then return false end

	if model:GetAttribute("Friendly") == true or model:GetAttribute("Hostile") == false then
		return true
	end

	local nameLow = string.lower(model.Name or "")
	for _, kw in ipairs(CONFIG.FriendlyNpcKeywords) do
		if nameLow:find(kw, 1, true) then
			return true
		end
	end

	return false
end

local function isValidTarget(char, hum)
	if not char or not char.Parent or not hum or not hum.Parent then return false end
	if LocalPlayer and char == LocalPlayer.Character then return false end
	if CONFIG.IgnoreDead and hum.Health <= 0 then return false end

	local targetPlayer = Players:GetPlayerFromCharacter(char)
	if targetPlayer then
		if LocalPlayer and targetPlayer == LocalPlayer then return false end
		if isSameTeam(targetPlayer) then return false end
		return true
	end

	if CONFIG.IgnoreNPC then return false end
	if isFriendlyNpc(char) then return false end

	return true
end

local function getHeadPart(char)
	return char:FindFirstChild("Head")
		or char:FindFirstChild("HumanoidRootPart")
		or char.PrimaryPart
end

local function refreshNpcCache(myChar)
	local now = os.clock()
	if now - Runtime.lastNpcScan < CONFIG.NpcScanInterval then
		return
	end
	Runtime.lastNpcScan = now

	local list = {}
	local ok, desc = pcall(function() return workspace:GetDescendants() end)
	if ok and type(desc) == "table" then
		local limit = math.min(#desc, CONFIG.MaxScanNodes)
		for i = 1, limit do
			local obj = desc[i]
			if obj:IsA("Model") and (not myChar or not obj:IsDescendantOf(myChar)) then
				if not Players:GetPlayerFromCharacter(obj) then
					local hum = obj:FindFirstChildOfClass("Humanoid")
					if hum then
						table.insert(list, { model = obj, hum = hum })
					end
				end
			end
		end
	end
	Runtime.cachedNpcs = list
end

local function getCursorScreenPos(cam)
	if CONFIG.LockMouseCenter then
		local vp = cam.ViewportSize
		return Vector2.new(vp.X * 0.5, vp.Y * 0.5)
	end
	local loc = UIS:GetMouseLocation()
	return Vector2.new(loc.X, loc.Y)
end

local function findNearestEnemy()
	local myChar, myHrp = getMyChar()
	local cam = workspace.CurrentCamera
	if not myChar or not myHrp or not cam then return nil end

	local myPos = myHrp.Position
	local cursorPos = getCursorScreenPos(cam)
	local best = nil
	local bestMetric = math.huge

	local function evaluateCandidate(char, hum)
		if not isValidTarget(char, hum) then return end
		local head = getHeadPart(char)
		if not head then return end

		local dist = (head.Position - myPos).Magnitude
		if dist > CONFIG.MaxRange then return end

		local metric = dist
		if CONFIG.TargetPriority == "nearest-to-cursor" then
			local screenPos, onScreen = cam:WorldToViewportPoint(head.Position)
			if not onScreen or screenPos.Z <= 0 then return end
			metric = (Vector2.new(screenPos.X, screenPos.Y) - cursorPos).Magnitude
		end

		if metric < bestMetric then
			bestMetric = metric
			best = {
				char = char,
				hum = hum,
				head = head,
				dist = dist,
				name = char.Name,
			}
		end
	end

	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LocalPlayer and plr.Character then
			local hum = plr.Character:FindFirstChildOfClass("Humanoid")
			if hum then
				evaluateCandidate(plr.Character, hum)
			end
		end
	end

	if not CONFIG.IgnoreNPC then
		refreshNpcCache(myChar)
		for _, entry in ipairs(Runtime.cachedNpcs) do
			if entry.model and entry.hum then
				evaluateCandidate(entry.model, entry.hum)
			end
		end
	end

	return best
end

-- ═══════════════════════════════════════════════════════
-- TITIK MERAH BIDIKAN
-- ═══════════════════════════════════════════════════════
local function getParentGui()
	if DRX.PlayerGui then return DRX.PlayerGui end
	if LocalPlayer then return LocalPlayer:FindFirstChildOfClass("PlayerGui") end
	return nil
end

local function createCrosshair()
	if Runtime.crosshairGui and Runtime.crosshairGui.Parent then return end
	local parentGui = getParentGui()
	if not parentGui then return end

	local gui = Instance.new("ScreenGui")
	gui.Name = "DRX_AimlockCrosshair"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 150
	gui.Enabled = false
	gui.Parent = parentGui
	Runtime.crosshairGui = gui

	local dot = Instance.new("Frame")
	dot.Name = "RedDot"
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.Position = UDim2.fromScale(0.5, 0.5)
	dot.Size = UDim2.fromOffset(CONFIG.CrosshairSize, CONFIG.CrosshairSize)
	dot.BackgroundColor3 = CONFIG.CrosshairColor
	dot.BorderSizePixel = 0
	dot.ZIndex = 200
	dot.Parent = gui
	Runtime.crosshairDot = dot

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = dot

	local stroke = Instance.new("UIStroke")
	stroke.Color = CONFIG.CrosshairOutline
	stroke.Thickness = 1.5
	stroke.Parent = dot
end

local function destroyCrosshair()
	if Runtime.crosshairGui then
		pcall(function() Runtime.crosshairGui:Destroy() end)
		Runtime.crosshairGui = nil
		Runtime.crosshairDot = nil
	end
end

local function updateRedDot(cam, target)
	if not Runtime.crosshairGui or not Runtime.crosshairDot then return end

	local gunReady = hasEquippedGun()
	Runtime.crosshairGui.Enabled = gunReady
	if not gunReady then return end

	if target and target.head then
		Runtime.crosshairDot.BackgroundColor3 = CONFIG.CrosshairColor
		if CONFIG.TrackTargetOnScreen and cam then
			local vpPos, onScreen = cam:WorldToViewportPoint(target.head.Position)
			if onScreen and vpPos.Z > 0 then
				Runtime.crosshairDot.Position = UDim2.fromOffset(vpPos.X, vpPos.Y)
				return
			end
		end
	else
		Runtime.crosshairDot.BackgroundColor3 = CONFIG.CrosshairIdleColor
	end

	Runtime.crosshairDot.Position = UDim2.fromScale(0.5, 0.5)
end

-- ═══════════════════════════════════════════════════════
-- HELPER — Rotasi Karakter Tanpa Bentrok AutoRotate
-- ═══════════════════════════════════════════════════════
local function syncAutoRotate(hum, lockFacing)
	if not hum then return end
	if lockFacing then
		if Runtime.savedAutoRotate == nil then
			Runtime.savedAutoRotate = hum.AutoRotate
		end
		if hum.AutoRotate then
			hum.AutoRotate = false
		end
	elseif Runtime.savedAutoRotate ~= nil then
		hum.AutoRotate = Runtime.savedAutoRotate
		Runtime.savedAutoRotate = nil
	end
end

-- ═══════════════════════════════════════════════════════
-- CORE AIMLOCK (dipanggil tiap frame via BindToRenderStep)
-- ═══════════════════════════════════════════════════════
local function aimlockStep(dt)
	if not Runtime.on then return end

	local cam = workspace.CurrentCamera
	if not cam then return end

	local _, myHrp, myHum = getMyChar()

	if not hasEquippedGun() then
		syncAutoRotate(myHum, false)
		updateRedDot(cam, nil)
		Runtime.lastTargetName = ""
		return
	end

	local target = findNearestEnemy()
	updateRedDot(cam, target)

	if target and target.head then
		local camPos = cam.CFrame.Position
		local targetPos = target.head.Position

		if (targetPos - camPos).Magnitude > 0.05 then
			local desired = CFrame.lookAt(camPos, targetPos)
			local responsiveness = math.clamp(1 - CONFIG.Smoothness, 0.05, 1)
			local alpha = 1 - math.exp(-responsiveness * 18 * math.clamp(dt or (1 / 60), 0.001, 0.05))
			cam.CFrame = cam.CFrame:Lerp(desired, math.clamp(alpha, 0, 1))
		end

		if CONFIG.FaceEnemy and myHrp then
			syncAutoRotate(myHum, true)
			local lookPos = Vector3.new(targetPos.X, myHrp.Position.Y, targetPos.Z)
			if (lookPos - myHrp.Position).Magnitude > 0.25 then
				local desiredHrp = CFrame.lookAt(myHrp.Position, lookPos)
				myHrp.CFrame = myHrp.CFrame:Lerp(desiredHrp, 0.35)
			end
		else
			syncAutoRotate(myHum, false)
		end

		Runtime.lastTargetName = target.name
	else
		syncAutoRotate(myHum, false)
		Runtime.lastTargetName = ""
	end

	if CONFIG.LockMouseCenter then
		pcall(function()
			if UIS.MouseBehavior ~= Enum.MouseBehavior.LockCenter then
				UIS.MouseBehavior = Enum.MouseBehavior.LockCenter
			end
		end)
	end
end

-- ═══════════════════════════════════════════════════════
-- ACTIVATE / DEACTIVATE
-- ═══════════════════════════════════════════════════════
local function activate()
	if Runtime.on then return true end
	Runtime.on = true
	Runtime.lastNpcScan = 0

	createCrosshair()

	if CONFIG.LockMouseCenter then
		pcall(function()
			Runtime.savedMouseBehavior = UIS.MouseBehavior
			UIS.MouseBehavior = Enum.MouseBehavior.LockCenter
		end)
	end

	if LocalPlayer and not Runtime.charAddedConn then
		Runtime.charAddedConn = LocalPlayer.CharacterAdded:Connect(function(newChar)
			Runtime.savedAutoRotate = nil
			task.defer(function()
				if not Runtime.on then return end
				local hum = newChar:FindFirstChildOfClass("Humanoid")
				if hum and CONFIG.FaceEnemy and hasEquippedGun() then
					syncAutoRotate(hum, true)
				end
			end)
		end)
	end

	pcall(function()
		RunService:UnbindFromRenderStep(Runtime.renderBindName)
	end)

	RunService:BindToRenderStep(
		Runtime.renderBindName,
		Enum.RenderPriority.Camera.Value + 1,
		aimlockStep
	)

	if DRX.Notify then
		DRX.Notify("🎯 Aimlock Senjata ON")
	end
	return true
end

local function deactivate()
	Runtime.on = false

	pcall(function()
		RunService:UnbindFromRenderStep(Runtime.renderBindName)
	end)

	if Runtime.charAddedConn then
		Runtime.charAddedConn:Disconnect()
		Runtime.charAddedConn = nil
	end

	local _, _, myHum = getMyChar()
	syncAutoRotate(myHum, false)

	destroyCrosshair()

	if CONFIG.LockMouseCenter or Runtime.savedMouseBehavior then
		pcall(function()
			UIS.MouseBehavior = Runtime.savedMouseBehavior or Enum.MouseBehavior.Default
		end)
		Runtime.savedMouseBehavior = nil
	end

	local cam = workspace.CurrentCamera
	if cam then
		pcall(function()
			if cam.CameraType == Enum.CameraType.Scriptable then
				cam.CameraType = Enum.CameraType.Custom
			end
			if myHum then
				cam.CameraSubject = myHum
			end
		end)
	end

	Runtime.lastTargetName = ""

	if DRX.Notify then
		DRX.Notify("🎯 Aimlock Senjata OFF")
	end
end

-- ═══════════════════════════════════════════════════════
-- REGISTER KE HUB
-- ═══════════════════════════════════════════════════════
if DRX.RegisterFeature then
	DRX.RegisterFeature("AimLock", {
		ToggleKey = "AimLock",
		Activate = activate,
		Deactivate = deactivate,
	})
else
	DRX.StartAimLock = activate
	DRX.StopAimLock = deactivate
end

-- ═══════════════════════════════════════════════════════
-- EXPOSE UNTUK FITUR LAIN
-- ═══════════════════════════════════════════════════════
DRX.AimlockActive = function()
	return Runtime.on and hasEquippedGun()
end

DRX.AimlockGetTarget = function()
	if not (Runtime.on and hasEquippedGun()) then return nil end
	return findNearestEnemy()
end

print("[DRX][aimlock] features/aimlock.lua loaded.")
