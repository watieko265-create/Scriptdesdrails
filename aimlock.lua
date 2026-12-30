--========================================================
-- features/aimlock.lua | DRX HUB V5.0
-- Fitur: Aimlock Senjata — titik merah di target depan + lock kepala halus anti-getar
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
	MaxRange = 205,                 -- jarak maksimum deteksi target (stud)
	CloseRange = 35,                -- arahkan bidikan ke kepala saat jarak target <= batas ini (stud)
	MaxFovDegrees = 65,             -- batas sudut pencarian target di depan layar
	UnlockFovDegrees = 96,          -- batas sudut lebih longgar untuk target yang sedang terkunci
	PreferFrontConeDegrees = 34,    -- prioritas kuat untuk target di depan layar
	TargetStickTime = 0.25,         -- toleransi waktu (detik) mempertahankan target terkunci

	-- Pengaturan halus & anti-getar
	Smoothness = 0.88,              -- kehalusan dasar (0.85 - 0.94)
	CloseSmoothness = 0.78,         -- lebih cepat menyesuaikan saat target dekat, tetap halus
	FarSmoothness = 0.92,           -- lebih tenang saat target jauh
	MaxTurnSpeedDegPerSec = 200,    -- kecepatan putar standar (deg/detik)
	CloseMaxTurnDegPerSec = 330,    -- lebih sigap saat target dekat tanpa patah-patah
	FarMaxTurnDegPerSec = 120,      -- lebih lambat/halus saat target jauh
	HeadVerticalOffset = 0.16,      -- penyesuaian vertikal halus ke area kepala (stud)
	DeadzoneDegrees = 0.35,         -- ambang sudut agar titik lock stabil tanpa getar

	RequireGunEquipped = true,      -- aktif saat memegang senjata tembakan
	TrackTargetOnScreen = true,     -- titik merah mengikuti posisi kepala target yang terkunci
	KeepLevelHorizon = true,        -- menjaga horizon kamera tetap tegak (anti-miring)

	GunKeywords = {
		"gun", "revolver", "pistol", "shotgun", "rifle", "sniper", "carbine",
		"smg", "ar", "musket", "blaster", "launcher", "ammo", "firearm",
	},

	-- Titik merah bidikan
	CrosshairSize = 10,
	CrosshairColor = Color3.fromRGB(255, 35, 35),
	CrosshairIdleColor = Color3.fromRGB(190, 60, 60),
	CrosshairOutline = Color3.fromRGB(255, 255, 255),

	-- "screen-center" atau "distance"
	TargetPriority = "screen-center",
	IgnoreTeam = true,
	IgnoreDead = true,
	IgnoreNPC = false,
	FilterFriendlyNPC = true,
	FriendlyNpcKeywords = {
		"banker", "shop", "merchant", "vendor", "villager", "civilian", "npc_friend", "friendly",
	},
	NpcScanInterval = 0.25,
	MaxScanNodes = 4000,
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
	lockedChar = nil,
	lastLockedTime = 0,
	cachedNpcs = {},
	lastNpcScan = 0,
	charAddedConn = nil,
	inputConn = nil,
	lastManualLookTime = 0,
	manualLookHoldSec = 0.08,
	smoothedLook = nil,
}

-- ═══════════════════════════════════════════════════════
-- HELPER — KARAKTER & SENJATA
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
-- HELPER — CARI TARGET KEPALA DI DEPAN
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

local function getHeadAimPoint(char)
	local head = char:FindFirstChild("Head")
	if head and head:IsA("BasePart") then
		return head, head.Position + Vector3.new(0, CONFIG.HeadVerticalOffset, 0)
	end

	local hrp = char:FindFirstChild("HumanoidRootPart") or char.PrimaryPart
	if hrp and hrp:IsA("BasePart") then
		return hrp, hrp.Position + Vector3.new(0, 1.5 + CONFIG.HeadVerticalOffset, 0)
	end

	return nil, nil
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

local function findNearestHeadTarget()
	local myChar, myHrp = getMyChar()
	local cam = workspace.CurrentCamera
	if not myChar or not myHrp or not cam then return nil end

	local now = os.clock()
	local myPos = myHrp.Position
	local camPos = cam.CFrame.Position
	local camLook = cam.CFrame.LookVector
	local vp = cam.ViewportSize
	local screenCenter = Vector2.new(vp.X * 0.5, vp.Y * 0.5)

	local activeStickyChar = nil
	if Runtime.lockedChar and (now - Runtime.lastLockedTime) <= CONFIG.TargetStickTime then
		local stickyHum = Runtime.lockedChar:FindFirstChildOfClass("Humanoid")
		if isValidTarget(Runtime.lockedChar, stickyHum) then
			activeStickyChar = Runtime.lockedChar
		end
	end

	local best = nil
	local bestMetric = math.huge

	local function evaluateCandidate(char, hum)
		if not isValidTarget(char, hum) then return end
		local aimPart, aimPos = getHeadAimPoint(char)
		if not aimPart or not aimPos then return end

		local dist = (aimPos - myPos).Magnitude
		if dist > CONFIG.MaxRange then return end

		local toTarget = aimPos - camPos
		if toTarget.Magnitude < 0.25 then return end

		local angleDeg = math.deg(math.acos(math.clamp(camLook:Dot(toTarget.Unit), -1, 1)))
		local isCurrentStick = (char == activeStickyChar)
		local fovLimit = isCurrentStick and CONFIG.UnlockFovDegrees or CONFIG.MaxFovDegrees
		if angleDeg > fovLimit then return end

		local screenPos, onScreen = cam:WorldToViewportPoint(aimPos)
		if screenPos.Z <= 0 and not isCurrentStick then return end

		local clampedX = math.clamp(screenPos.X, 0, vp.X)
		local clampedY = math.clamp(screenPos.Y, 0, vp.Y)
		local centerDist = (Vector2.new(clampedX, clampedY) - screenCenter).Magnitude
		local offScreenPenalty = (not onScreen and not isCurrentStick) and 160 or 0
		local frontPenalty = (angleDeg > CONFIG.PreferFrontConeDegrees and not isCurrentStick) and 200 or 0
		local stickBonus = isCurrentStick and -200 or 0

		local metric
		if CONFIG.TargetPriority == "distance" then
			metric = dist + (angleDeg * 1.0) + frontPenalty + offScreenPenalty + stickBonus
		else
			metric = centerDist + (dist * 0.65) + frontPenalty + offScreenPenalty + stickBonus
		end

		if metric < bestMetric then
			bestMetric = metric
			best = {
				char = char,
				hum = hum,
				head = aimPart,
				aimPos = aimPos,
				screenPos = Vector2.new(clampedX, clampedY),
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

	if best then
		Runtime.lockedChar = best.char
		Runtime.lastLockedTime = now
	elseif not activeStickyChar then
		Runtime.lockedChar = nil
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

local function updateRedDot(target)
	if not Runtime.crosshairGui or not Runtime.crosshairDot then return end

	local gunReady = hasEquippedGun()
	Runtime.crosshairGui.Enabled = gunReady
	if not gunReady then return end

	if target and target.screenPos then
		Runtime.crosshairDot.BackgroundColor3 = CONFIG.CrosshairColor
		if CONFIG.TrackTargetOnScreen then
			local curPos = Runtime.crosshairDot.Position
			local targetX = target.screenPos.X
			local targetY = target.screenPos.Y
			local vp = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.zero
			local px = curPos.X.Scale * vp.X + curPos.X.Offset
			local py = curPos.Y.Scale * vp.Y + curPos.Y.Offset
			local nextX = px + (targetX - px) * 0.55
			local nextY = py + (targetY - py) * 0.55
			Runtime.crosshairDot.Position = UDim2.fromOffset(nextX, nextY)
			return
		end
	else
		Runtime.crosshairDot.BackgroundColor3 = CONFIG.CrosshairIdleColor
	end

	Runtime.crosshairDot.Position = UDim2.fromScale(0.5, 0.5)
end

-- ═══════════════════════════════════════════════════════
-- PENYESUAIAN ARAH HALUS KE KEPALA (ANTI-MIRING & ANTI-GETAR)
-- ═══════════════════════════════════════════════════════
local function buildLevelLookCFrame(camPos, targetPos)
	local flatDir = Vector3.new(targetPos.X - camPos.X, 0, targetPos.Z - camPos.Z)
	if flatDir.Magnitude < 0.001 then
		return CFrame.lookAt(camPos, targetPos, Vector3.yAxis)
	end

	local yawCF = CFrame.lookAt(Vector3.zero, flatDir.Unit, Vector3.yAxis)
	local horizDist = flatDir.Magnitude
	local dy = targetPos.Y - camPos.Y
	local pitch = math.clamp(math.atan2(dy, math.max(0.001, horizDist)), math.rad(-80), math.rad(80))

	return CFrame.new(camPos) * yawCF * CFrame.Angles(pitch, 0, 0)
end

local function getAimSpeedParams(dist)
	if dist <= CONFIG.CloseRange then
		return CONFIG.CloseSmoothness, CONFIG.CloseMaxTurnDegPerSec, 22, 0.28
	end
	return CONFIG.FarSmoothness or CONFIG.Smoothness, CONFIG.FarMaxTurnDegPerSec or CONFIG.MaxTurnSpeedDegPerSec, 11, 0.14
end

-- ═══════════════════════════════════════════════════════
-- CORE AIMLOCK
-- ═══════════════════════════════════════════════════════
local function aimlockStep(dt)
	if not Runtime.on then return end

	local cam = workspace.CurrentCamera
	if not cam then return end

	if not hasEquippedGun() then
		Runtime.lockedChar = nil
		Runtime.smoothedLook = nil
		updateRedDot(nil)
		Runtime.lastTargetName = ""
		return
	end

	local target = findNearestHeadTarget()
	updateRedDot(target)

	if not target or not target.aimPos then
		Runtime.smoothedLook = nil
		Runtime.lastTargetName = ""
		return
	end

	Runtime.lastTargetName = target.name

	-- Naik ke kepala hanya ketika musuh berada dalam jarak dekat
	if target.dist > CONFIG.CloseRange then
		Runtime.smoothedLook = cam.CFrame.LookVector
		return
	end

	if (os.clock() - Runtime.lastManualLookTime) < Runtime.manualLookHoldSec then
		Runtime.smoothedLook = cam.CFrame.LookVector
		return
	end

	local safeDt = math.clamp(dt or (1 / 60), 0.001, 0.05)
	local camPos = cam.CFrame.Position
	local targetPos = target.aimPos

	if (targetPos - camPos).Magnitude < 0.25 then
		return
	end

	local desired = CONFIG.KeepLevelHorizon
		and buildLevelLookCFrame(camPos, targetPos)
		or CFrame.lookAt(camPos, targetPos, Vector3.yAxis)

	local currentLook = Runtime.smoothedLook or cam.CFrame.LookVector
	local desiredLook = desired.LookVector
	local angleBetween = math.acos(math.clamp(currentLook:Dot(desiredLook), -1, 1))

	if angleBetween <= math.rad(CONFIG.DeadzoneDegrees) then
		Runtime.smoothedLook = desiredLook
		return
	end

	local chosenSmooth, chosenMaxTurn, rateScale, maxAlpha = getAimSpeedParams(target.dist)
	local maxAngleStep = math.rad(chosenMaxTurn) * safeDt
	local smoothFactor = math.clamp(1 - chosenSmooth, 0.015, 0.55)
	local alpha = math.clamp(smoothFactor * (safeDt * rateScale), 0.012, maxAlpha)
	local stepT = math.min(alpha, maxAngleStep / math.max(angleBetween, 0.0001))

	local blendedLook = currentLook:Lerp(desiredLook, math.clamp(stepT, 0, 1))
	if blendedLook.Magnitude > 0.0001 then
		local finalLook = blendedLook.Unit
		Runtime.smoothedLook = finalLook
		cam.CFrame = CFrame.lookAt(camPos, camPos + finalLook, Vector3.yAxis)
	end
end

-- ═══════════════════════════════════════════════════════
-- ACTIVATE / DEACTIVATE
-- ═══════════════════════════════════════════════════════
local function activate()
	if Runtime.on then return true end
	Runtime.on = true
	Runtime.lastNpcScan = 0
	Runtime.lockedChar = nil
	Runtime.lastLockedTime = 0
	Runtime.smoothedLook = nil

	createCrosshair()

	if not Runtime.inputConn then
		Runtime.inputConn = UIS.InputChanged:Connect(function(input)
			if not Runtime.on then return end
			if input.UserInputType == Enum.UserInputType.Touch
				or input.UserInputType == Enum.UserInputType.MouseMovement then
				if math.abs(input.Delta.X) > 2.5 or math.abs(input.Delta.Y) > 2.5 then
					Runtime.lastManualLookTime = os.clock()
				end
			end
		end)
	end

	if LocalPlayer and not Runtime.charAddedConn then
		Runtime.charAddedConn = LocalPlayer.CharacterAdded:Connect(function()
			Runtime.lockedChar = nil
			Runtime.lastLockedTime = 0
			Runtime.smoothedLook = nil
			task.wait(0.2)
		end)
	end

	pcall(function()
		RunService:UnbindFromRenderStep(Runtime.renderBindName)
	end)

	RunService:BindToRenderStep(
		Runtime.renderBindName,
		Enum.RenderPriority.Camera.Value + 2,
		aimlockStep
	)

	if DRX.Notify then
		DRX.Notify("🎯 Aimlock Senjata ON")
	end
	return true
end

local function deactivate()
	Runtime.on = false
	Runtime.lockedChar = nil
	Runtime.lastLockedTime = 0
	Runtime.smoothedLook = nil

	pcall(function()
		RunService:UnbindFromRenderStep(Runtime.renderBindName)
	end)

	if Runtime.inputConn then
		Runtime.inputConn:Disconnect()
		Runtime.inputConn = nil
	end

	if Runtime.charAddedConn then
		Runtime.charAddedConn:Disconnect()
		Runtime.charAddedConn = nil
	end

	destroyCrosshair()

	local cam = workspace.CurrentCamera
	if cam then
		pcall(function()
			if cam.CameraType == Enum.CameraType.Scriptable then
				cam.CameraType = Enum.CameraType.Custom
			end
			local _, _, hum = getMyChar()
			if hum then
				cam.CameraSubject = hum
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
	return findNearestHeadTarget()
end

print("[DRX][aimlock] features/aimlock.lua loaded.")
