--========================================================
-- features/aimlock.lua | DRX HUB V5.0
-- Fitur: Aimlock Kepala — kamera lock ke head musuh + crosshair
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
	MaxRange = 350,              -- radius deteksi musuh (stud)
	Smoothness = 0.25,           -- 0 = instant, makin besar makin halus (0.15 - 0.35 disarankan)
	CrosshairSize = 6,           -- ukuran crosshair (pixel)
	CrosshairColor = Color3.fromRGB(255, 60, 60),
	CrosshairOutline = Color3.fromRGB(255, 255, 255),
	FaceEnemy = true,            -- putar karakter menghadap musuh saat lock
	LockMouseCenter = false,     -- true hanya jika game memang memakai center lock (bisa memicu getar di beberapa game)
	TargetPriority = "distance", -- "distance" atau "nearest-to-cursor"
	IgnoreTeam = true,           -- skip pemain satu tim
	IgnoreDead = true,           -- skip musuh mati
	IgnoreNPC = false,           -- false = ikut lock ke NPC
	NpcScanInterval = 0.35,      -- jeda scan NPC (detik) agar tidak lag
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
-- HELPER — Karakter & Tim
-- ═══════════════════════════════════════════════════════
local function getMyChar()
	local c = LocalPlayer and LocalPlayer.Character
	if c then
		return c, c:FindFirstChild("HumanoidRootPart"), c:FindFirstChildOfClass("Humanoid")
	end
	return nil, nil, nil
end

local function isSameTeam(player)
	if not CONFIG.IgnoreTeam or not LocalPlayer then return false end
	local ok, same = pcall(function()
		return player.Team ~= nil and LocalPlayer.Team ~= nil and player.Team == LocalPlayer.Team
	end)
	return ok and same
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

	return not CONFIG.IgnoreNPC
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
	for _, obj in ipairs(workspace:GetDescendants()) do
		if obj:IsA("Model") and (not myChar or not obj:IsDescendantOf(myChar)) then
			if not Players:GetPlayerFromCharacter(obj) then
				local hum = obj:FindFirstChildOfClass("Humanoid")
				if hum then
					table.insert(list, { model = obj, hum = hum })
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

	-- Cek pemain terlebih dahulu (lebih cepat & akurat)
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LocalPlayer and plr.Character then
			local hum = plr.Character:FindFirstChildOfClass("Humanoid")
			if hum then
				evaluateCandidate(plr.Character, hum)
			end
		end
	end

	-- Cek NPC dari cache jika diaktifkan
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
-- CROSSHAIR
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
	gui.Parent = parentGui
	Runtime.crosshairGui = gui

	local dot = Instance.new("Frame")
	dot.Name = "Dot"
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

	local offsets = {
		{ UDim2.fromOffset(2, 8), UDim2.new(0.5, 0, 0.5, -10) },
		{ UDim2.fromOffset(2, 8), UDim2.new(0.5, 0, 0.5, 10) },
		{ UDim2.fromOffset(8, 2), UDim2.new(0.5, -10, 0.5, 0) },
		{ UDim2.fromOffset(8, 2), UDim2.new(0.5, 10, 0.5, 0) },
	}

	for i, cfg in ipairs(offsets) do
		local line = Instance.new("Frame")
		line.Name = "Line" .. i
		line.AnchorPoint = Vector2.new(0.5, 0.5)
		line.Size = cfg[1]
		line.Position = cfg[2]
		line.BackgroundColor3 = CONFIG.CrosshairColor
		line.BorderSizePixel = 0
		line.ZIndex = 200
		line.Parent = gui
	end
end

local function destroyCrosshair()
	if Runtime.crosshairGui then
		pcall(function() Runtime.crosshairGui:Destroy() end)
		Runtime.crosshairGui = nil
		Runtime.crosshairDot = nil
	end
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
	local target = findNearestEnemy()

	if target and target.head then
		local camPos = cam.CFrame.Position
		local targetPos = target.head.Position

		if (targetPos - camPos).Magnitude > 0.05 then
			local desired = CFrame.lookAt(camPos, targetPos)
			-- Faktor alpha stabil terhadap framerate agar tidak patah-patah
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

		if Runtime.crosshairDot then
			Runtime.crosshairDot.BackgroundColor3 = CONFIG.CrosshairColor
		end
		Runtime.lastTargetName = target.name
	else
		syncAutoRotate(myHum, false)
		if Runtime.crosshairDot then
			Runtime.crosshairDot.BackgroundColor3 = Color3.fromRGB(180, 80, 80)
		end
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
				if hum and CONFIG.FaceEnemy then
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
		DRX.Notify("🎯 Aimlock Kepala ON")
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
		DRX.Notify("🎯 Aimlock Kepala OFF")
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
	return Runtime.on
end

DRX.AimlockGetTarget = function()
	if not Runtime.on then return nil end
	return findNearestEnemy()
end

print("[DRX][aimlock] features/aimlock.lua loaded.")
