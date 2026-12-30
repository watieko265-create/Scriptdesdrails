--========================================================
-- features/camera.lua | DRX HUB V5.0 | Fitur: Kamera Ketiga
-- Connect ke hub via _G.DRX (HandleToggle + Notify)
--========================================================

local Players    = game:GetService("Players")
local RunService = game:GetService("RunService")

local DRX = _G.DRX or {}
_G.DRX = DRX

local Player = DRX.Player or Players.LocalPlayer

DRX.ToggleHandlers = DRX.ToggleHandlers or {}
DRX.ToggleState    = DRX.ToggleState or {}

if not DRX.HandleToggle then
	DRX.HandleToggle = function(key, state)
		local handler = DRX.ToggleHandlers[key]
		if handler then
			local ok, result = pcall(handler, state)
			if not ok then
				warn("[DRX] Error handler '" .. tostring(key) .. "': " .. tostring(result))
				return false
			end
			if result == false then return false end
		end
		return true
	end
end

-- ═══════════════════════════════════════════════════════
-- KONFIGURASI & STATE KAMERA KETIGA
-- ═══════════════════════════════════════════════════════
local CONFIG = {
	MinZoom  = 8,
	MaxZoom  = 18,
	BindName = "DRX_CamLock",
}

local camLocked = false
local savedMode, savedMin, savedMax
local charAddedConn = nil

local function getHumanoid(char)
	if not char then return nil end
	return char:FindFirstChildOfClass("Humanoid")
end

local function applyThirdPerson()
	if not Player then return end

	local char = Player.Character
	local humanoid = getHumanoid(char)

	pcall(function()
		Player.CameraMode = Enum.CameraMode.Classic
		Player.CameraMinZoomDistance = CONFIG.MinZoom
		if Player.CameraMaxZoomDistance < CONFIG.MaxZoom then
			Player.CameraMaxZoomDistance = CONFIG.MaxZoom
		end
	end)

	local cam = workspace.CurrentCamera
	if cam then
		pcall(function()
			if cam.CameraType == Enum.CameraType.Scriptable then
				cam.CameraType = Enum.CameraType.Custom
			end
			if humanoid and cam.CameraSubject ~= humanoid then
				cam.CameraSubject = humanoid
			end
		end)
	end
end

local function forceThirdPerson()
	if not camLocked or not Player then return end

	pcall(function()
		if Player.CameraMode ~= Enum.CameraMode.Classic then
			Player.CameraMode = Enum.CameraMode.Classic
		end
		if Player.CameraMinZoomDistance > CONFIG.MinZoom then
			Player.CameraMinZoomDistance = CONFIG.MinZoom
		end
		if Player.CameraMaxZoomDistance < CONFIG.MaxZoom then
			Player.CameraMaxZoomDistance = CONFIG.MaxZoom
		end
	end)

	local cam = workspace.CurrentCamera
	local humanoid = getHumanoid(Player.Character)
	if cam and humanoid then
		pcall(function()
			if cam.CameraType == Enum.CameraType.Scriptable then
				cam.CameraType = Enum.CameraType.Custom
			end
			if cam.CameraSubject ~= humanoid then
				cam.CameraSubject = humanoid
			end
		end)
	end
end

local function enableCamLock()
	if not Player then return false end

	if not camLocked then
		pcall(function()
			savedMode = Player.CameraMode
			savedMin  = Player.CameraMinZoomDistance
			savedMax  = Player.CameraMaxZoomDistance
		end)
	end

	camLocked = true
	DRX.ToggleState.CamLock = true

	applyThirdPerson()

	if not charAddedConn then
		charAddedConn = Player.CharacterAdded:Connect(function()
			if not camLocked then return end
			task.wait(0.25)
			applyThirdPerson()
		end)
	end

	pcall(function() RunService:UnbindFromRenderStep(CONFIG.BindName) end)
	RunService:BindToRenderStep(
		CONFIG.BindName,
		Enum.RenderPriority.Camera.Value + 20,
		forceThirdPerson
	)

	if DRX.Notify then
		DRX.Notify("Kamera Ketiga ON")
	end
	return true
end

local function disableCamLock()
	camLocked = false
	DRX.ToggleState.CamLock = false

	pcall(function() RunService:UnbindFromRenderStep(CONFIG.BindName) end)

	if charAddedConn then
		charAddedConn:Disconnect()
		charAddedConn = nil
	end

	if Player then
		pcall(function()
			if savedMode then Player.CameraMode = savedMode end
			if savedMin  then Player.CameraMinZoomDistance = savedMin end
			if savedMax  then Player.CameraMaxZoomDistance = savedMax end
		end)
	end

	local cam = workspace.CurrentCamera
	local humanoid = Player and getHumanoid(Player.Character)
	if cam then
		pcall(function()
			if cam.CameraType == Enum.CameraType.Scriptable then
				cam.CameraType = Enum.CameraType.Custom
			end
			if humanoid then
				cam.CameraSubject = humanoid
			end
		end)
	end

	if DRX.Notify then
		DRX.Notify("Kamera Ketiga OFF")
	end
	return true
end

DRX.ToggleHandlers.CamLock = function(state)
	if state then
		return enableCamLock()
	else
		return disableCamLock()
	end
end

if DRX.RegisterFeature then
	DRX.RegisterFeature("CamLock", {
		ToggleKey = "CamLock",
		Activate = enableCamLock,
		Deactivate = disableCamLock,
	})
end

task.defer(function()
	task.wait(0.5)
	if DRX.ToggleState and DRX.ToggleState.CamLock and not camLocked then
		enableCamLock()
	end
end)

local prevOnChar = DRX.OnCharacterAdded
DRX.OnCharacterAdded = function()
	if prevOnChar then pcall(prevOnChar) end
	if camLocked then
		task.wait(0.25)
		applyThirdPerson()
	end
end

local prevCleanup = DRX.CleanupBackend
DRX.CleanupBackend = function()
	if prevCleanup then pcall(prevCleanup) end
	disableCamLock()
end

print("[DRX] Modul Kamera Ketiga (CamLock) dimuat.")
