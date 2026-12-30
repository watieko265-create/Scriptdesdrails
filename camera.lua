--========================================================
-- features/camera.lua | DRX HUB V5.5 | Fitur: Kamera Ketiga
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
	Distance = 12,   -- jarak kamera ke belakang
}

-- Cara kerja: kamera game dibiarkan apa adanya (sensitivitas, tangan,
-- aimlock tetap normal). Hasil akhirnya saja yang dimundurkan,
-- lalu dikembalikan lagi sebelum frame berikutnya dihitung.
local BIND_RESTORE = "DRX_CamRestore"
local BIND_OFFSET  = "DRX_CamOffset"

local camLocked = false
local realCF, offsetCF
local currentDistance = CONFIG.Distance

local function restore()
	local cam = workspace.CurrentCamera
	-- kalau sudah diubah script lain (misal aimlock), jangan ditimpa
	if cam and realCF and cam.CFrame == offsetCF then
		cam.CFrame = realCF
	end
	realCF, offsetCF = nil, nil
end

-- Supaya kamera tidak tembus tembok
local function clipDistance(origin, direction)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore = { Player.Character }
	for _ = 1, 4 do
		params.FilterDescendantsInstances = ignore
		local hit = workspace:Raycast(origin, direction * CONFIG.Distance, params)
		if not hit then break end
		if hit.Instance.CanCollide and hit.Instance.Transparency < 0.5 then
			return math.max((hit.Position - origin).Magnitude - 0.5, 0)
		end
		table.insert(ignore, hit.Instance)
	end
	return CONFIG.Distance
end

local function offset(dt)
	local cam = workspace.CurrentCamera
	if not cam then return end
	realCF = cam.CFrame
	local goal = clipDistance(realCF.Position, -realCF.LookVector)
	-- jarak diubah bertahap supaya tidak loncat saat bidik ke atas (kamera kena lantai)
	local speed = goal < currentDistance and 18 or 6
	currentDistance = currentDistance + (goal - currentDistance) * (1 - math.exp(-speed * dt))
	cam.CFrame = realCF * CFrame.new(0, 0, currentDistance)
	offsetCF = cam.CFrame
end

local function unbind()
	pcall(function() RunService:UnbindFromRenderStep(BIND_RESTORE) end)
	pcall(function() RunService:UnbindFromRenderStep(BIND_OFFSET) end)
end

local function enableCamLock()
	if not Player then return false end

	camLocked = true
	DRX.ToggleState.CamLock = true

	unbind()
	RunService:BindToRenderStep(BIND_RESTORE, Enum.RenderPriority.First.Value, restore)
	RunService:BindToRenderStep(BIND_OFFSET, Enum.RenderPriority.Last.Value + 1, offset)

	print("[DRX] Kamera Ketiga V5.5 aktif")
	if DRX.Notify then DRX.Notify("Kamera Ketiga V5.5 ON") end
	return true
end

local function disableCamLock()
	local wasLocked = camLocked
	camLocked = false
	DRX.ToggleState.CamLock = false

	unbind()
	restore()

	if wasLocked and DRX.Notify then DRX.Notify("Kamera Ketiga OFF") end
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
