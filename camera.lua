--========================================================
-- features/camera.lua | DRX HUB V5.1 | Fitur: Kamera Ketiga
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
-- KONFIGURASI & STATE
-- ═══════════════════════════════════════════════════════
local CONFIG = {
	MinZoom = 12,
	MaxZoom = 26,
}

local BIND_NAME = "DRX_CamLock"

local camLocked = false
local savedMode, savedMin, savedMax

local function getHumanoid()
	local char = Player and Player.Character
	return char and char:FindFirstChildOfClass("Humanoid")
end

-- Dipanggil tiap frame, SEBELUM kamera bawaan Roblox dihitung.
-- Cuma mengubah nilai kalau memang beda, jadi tidak bikin getar.
local function enforce()
	if not camLocked then return end

	if Player.CameraMode ~= Enum.CameraMode.Classic then
		Player.CameraMode = Enum.CameraMode.Classic
	end
	-- Max harus diset dulu, baru Min
	if Player.CameraMaxZoomDistance < CONFIG.MaxZoom then
		Player.CameraMaxZoomDistance = CONFIG.MaxZoom
	end
	if Player.CameraMinZoomDistance < CONFIG.MinZoom then
		Player.CameraMinZoomDistance = CONFIG.MinZoom
	end

	local cam = workspace.CurrentCamera
	if not cam then return end

	if cam.CameraType ~= Enum.CameraType.Custom then
		cam.CameraType = Enum.CameraType.Custom
	end

	local humanoid = getHumanoid()
	local subject = cam.CameraSubject
	-- Kursi kendaraan dll. dibiarkan supaya tidak rebutan
	if humanoid and subject ~= humanoid and (not subject or subject:IsA("Humanoid")) then
		cam.CameraSubject = humanoid
	end
end

local function enableCamLock()
	if not Player then return false end

	if not camLocked then
		savedMode = Player.CameraMode
		savedMin  = Player.CameraMinZoomDistance
		savedMax  = Player.CameraMaxZoomDistance
	end

	camLocked = true
	DRX.ToggleState.CamLock = true

	pcall(function() RunService:UnbindFromRenderStep(BIND_NAME) end)
	RunService:BindToRenderStep(BIND_NAME, Enum.RenderPriority.Camera.Value - 1, enforce)

	if DRX.Notify then DRX.Notify("Kamera Ketiga ON") end
	return true
end

local function disableCamLock()
	local wasLocked = camLocked
	camLocked = false
	DRX.ToggleState.CamLock = false

	pcall(function() RunService:UnbindFromRenderStep(BIND_NAME) end)

	if wasLocked then
		pcall(function()
			Player.CameraMinZoomDistance = 0.5
			Player.CameraMaxZoomDistance = savedMax
			Player.CameraMinZoomDistance = savedMin
			Player.CameraMode = savedMode

			local cam = workspace.CurrentCamera
			local humanoid = getHumanoid()
			if cam and humanoid then
				cam.CameraSubject = humanoid
			end
		end)

		if DRX.Notify then DRX.Notify("Kamera Ketiga OFF") end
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
	if DRX.ToggleState.CamLock and not camLocked then
		enableCamLock()
	end
end)

local prevCleanup = DRX.CleanupBackend
DRX.CleanupBackend = function()
	if prevCleanup then pcall(prevCleanup) end
	disableCamLock()
end

print("[DRX] Modul Kamera Ketiga (CamLock) dimuat.")
