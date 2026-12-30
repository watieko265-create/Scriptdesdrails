--========================================================
-- features/camera.lua | DRX HUB V5.3 | Fitur: Kamera Ketiga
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
	Distance    = 12,     -- jarak awal
	MinZoom     = 8,
	MaxZoom     = 26,
	Sensitivity = 0.006,  -- kecepatan geser, kecilkan kalau terlalu cepat
}

local UIS = game:GetService("UserInputService")
local BIND_NAME = "DRX_CamLock"

local camLocked = false
local savedMode, savedType
local yaw, pitch, distance = 0, 0, CONFIG.Distance
local touches = {}   -- jari yang dipakai memutar kamera
local conns = {}
local lastPinch = 1
local lastCF, overrides, reported = nil, 0, false
local shown = {}     -- bagian badan yang kita munculkan
local renderConn = nil

local BODY = {}
for _, name in ipairs({
	"Head", "Torso", "UpperTorso", "LowerTorso",
	"Left Arm", "Right Arm", "Left Leg", "Right Leg",
	"LeftUpperArm", "LeftLowerArm", "LeftHand",
	"RightUpperArm", "RightLowerArm", "RightHand",
	"LeftUpperLeg", "LeftLowerLeg", "LeftFoot",
	"RightUpperLeg", "RightLowerLeg", "RightFoot",
}) do BODY[name] = true end

local function rotate(dx, dy)
	yaw = yaw - dx * CONFIG.Sensitivity
	pitch = math.clamp(pitch - dy * CONFIG.Sensitivity, -1.3, 1.0)
end

local function connectInput()
	table.insert(conns, UIS.InputBegan:Connect(function(input, processed)
		if input.UserInputType ~= Enum.UserInputType.Touch or processed then return end
		local cam = workspace.CurrentCamera
		-- sisi kiri layar dipakai joystick
		if cam and input.Position.X > cam.ViewportSize.X * 0.4 then
			touches[input] = input.Position
		end
	end))

	table.insert(conns, UIS.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch then
			local last = touches[input]
			if not last then return end
			touches[input] = input.Position
			local count = 0
			for _ in pairs(touches) do count = count + 1 end
			if count == 1 then
				rotate(input.Position.X - last.X, input.Position.Y - last.Y)
			end
		elseif input.UserInputType == Enum.UserInputType.MouseMovement then
			-- PC: tahan klik kanan untuk memutar
			if UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then
				rotate(input.Delta.X, input.Delta.Y)
			end
		elseif input.UserInputType == Enum.UserInputType.MouseWheel then
			distance = math.clamp(distance - input.Position.Z * 2, CONFIG.MinZoom, CONFIG.MaxZoom)
		end
	end))

	table.insert(conns, UIS.InputEnded:Connect(function(input)
		touches[input] = nil
	end))

	table.insert(conns, UIS.TouchPinch:Connect(function(_, scale, _, state, processed)
		if state == Enum.UserInputState.Begin then lastPinch = scale return end
		if not processed and scale > 0 then
			distance = math.clamp(distance * lastPinch / scale, CONFIG.MinZoom, CONFIG.MaxZoom)
		end
		lastPinch = scale
	end))
end

local function disconnectInput()
	for _, c in ipairs(conns) do c:Disconnect() end
	conns = {}
	touches = {}
end

-- Supaya kamera tidak tembus tembok
local function clipDistance(origin, direction, char)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore = { char }
	for _ = 1, 4 do
		params.FilterDescendantsInstances = ignore
		local hit = workspace:Raycast(origin, direction * distance, params)
		if not hit then break end
		if hit.Instance.CanCollide and hit.Instance.Transparency < 0.5 then
			return math.max((hit.Position - origin).Magnitude - 0.5, 1)
		end
		table.insert(ignore, hit.Instance)
	end
	return distance
end

-- Jalan paling akhir tiap frame, jadi posisi kamera ini yang dipakai
local function update()
	local cam = workspace.CurrentCamera
	local char = Player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not cam or not root then return end

	-- cek apakah ada script lain yang menimpa posisi kamera kita
	if lastCF and ((cam.CFrame.Position - lastCF.Position).Magnitude > 0.05
		or (cam.CFrame.LookVector - lastCF.LookVector).Magnitude > 0.002) then
		overrides = overrides + 1
		if overrides == 30 and not reported then
			reported = true
			warn("[DRX] Kamera ditimpa script lain")
			if DRX.Notify then DRX.Notify("Kamera ditimpa script game") end
		end
	end

	cam.CameraType = Enum.CameraType.Scriptable

	local focus = root.Position + Vector3.new(0, 2.5, 0)
	local rotation = CFrame.fromOrientation(pitch, yaw, 0)
	local back = -rotation.LookVector
	cam.CFrame = rotation + (focus + back * clipDistance(focus, back, char))
	cam.Focus = CFrame.new(focus)
	lastCF = cam.CFrame

	-- tampilkan badan karakter (game first person biasanya menyembunyikannya)
	for _, part in ipairs(char:GetDescendants()) do
		if part:IsA("BasePart") then
			part.LocalTransparencyModifier = 0
			if BODY[part.Name] and part.Transparency >= 1 then
				shown[part] = part.Transparency
				part.Transparency = 0
			end
		end
	end
end

local function enableCamLock()
	if not Player then return false end

	if not camLocked then
		local cam = workspace.CurrentCamera
		if not cam then return false end
		savedMode = Player.CameraMode
		savedType = cam.CameraType
		pitch, yaw = cam.CFrame:ToOrientation()
		Player.CameraMode = Enum.CameraMode.Classic
		connectInput()
	end

	camLocked = true
	DRX.ToggleState.CamLock = true

	pcall(function() RunService:UnbindFromRenderStep(BIND_NAME) end)
	RunService:BindToRenderStep(BIND_NAME, Enum.RenderPriority.Last.Value + 1, update)

	-- tulis sekali lagi di RenderStepped, kalau game menimpa di sana
	lastCF, overrides, reported = nil, 0, false
	if renderConn then renderConn:Disconnect() end
	renderConn = RunService.RenderStepped:Connect(function()
		local cam = workspace.CurrentCamera
		if camLocked and cam and lastCF then cam.CFrame = lastCF end
	end)

	print("[DRX] Kamera Ketiga V5.3 aktif")
	if DRX.Notify then DRX.Notify("Kamera Ketiga V5.3 ON") end
	return true
end

local function disableCamLock()
	local wasLocked = camLocked
	camLocked = false
	DRX.ToggleState.CamLock = false

	pcall(function() RunService:UnbindFromRenderStep(BIND_NAME) end)
	disconnectInput()
	if renderConn then
		renderConn:Disconnect()
		renderConn = nil
	end
	for part, value in pairs(shown) do
		if part.Parent then part.Transparency = value end
	end
	shown = {}

	if wasLocked then
		pcall(function()
			Player.CameraMode = savedMode
			local cam = workspace.CurrentCamera
			if cam then cam.CameraType = savedType end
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
