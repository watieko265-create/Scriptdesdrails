--========================================================
-- features/aimlock.lua | DRX HUB V5.4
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
	MaxRange = 25,             -- cuma lock musuh sedekat ini (stud)
	MaxFovDegrees = 70,        -- hanya target di depan layar
	SwitchMargin = 6,          -- ganti target kalau yang baru lebih dekat sekian stud

	SmoothTime = 0.09,         -- waktu naik ke kepala (0.06 = cepat, 0.15 = lembut)
	MaxTurnDegPerSec = 360,    -- batas kecepatan putar
	HeadVerticalOffset = 0,    -- geser titik bidik ke atas/bawah
	ManualHold = 0.15,         -- jeda aim setelah layar digeser (detik)
	WallCheck = true,          -- jangan kunci target di balik tembok

	RequireGunEquipped = true,

	GunKeywords = {
		"gun", "revolver", "pistol", "shotgun", "rifle", "sniper", "carbine",
		"smg", "musket", "blaster", "launcher", "firearm",
	},

	CrosshairSize = 10,
	CrosshairColor = Color3.fromRGB(255, 35, 35),
	CrosshairIdleColor = Color3.fromRGB(255, 255, 255), -- putih = belum lock
	CrosshairOutline = Color3.fromRGB(255, 255, 255),

	-- Hanya model yang namanya mengandung kata ini yang dibidik
	EnemyKeywords = {
		"zombie", "runner", "walker", "vampire", "werewolf", "wolf",
		"outlaw", "tesla", "guard", "soldier", "scientist", "skeleton",
	},
}

-- ═══════════════════════════════════════════════════════
-- STATE
-- ═══════════════════════════════════════════════════════
local Runtime = {
	on = false,
	crosshairGui = nil,
	crosshairDot = nil,
	renderBindName = "DRX_Aimlock_Target",
	dotBindName = "DRX_Aimlock_Dot",
	target = nil,
	lastSeen = 0,
	aimPoint = nil,    -- titik bidik yang dihaluskan
	aimChar = nil,
	aimVelocity = Vector3.zero,
	label = nil,
	reported = {},      -- nama NPC yang tidak dikenali (dicetak sekali)
	npcs = {},          -- [Humanoid] = Model
	conns = {},
	lastManualLookTime = 0,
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
-- Hanya NPC yang dibidik, pemain lain tidak
local function isValidTarget(char, hum)
	if not char or not char.Parent or not hum or not hum.Parent then return false end
	if hum.Health <= 0 then return false end
	if Players:GetPlayerFromCharacter(char) then return false end
	local nameLow = string.lower(char.Name)
	if nameLow:find("horse", 1, true) then return false end
	for _, kw in ipairs(CONFIG.EnemyKeywords) do
		if nameLow:find(kw, 1, true) then return true end
	end
	if not Runtime.reported[char.Name] then
		Runtime.reported[char.Name] = true
		print("[DRX][aimlock] NPC diabaikan: " .. char.Name)
	end
	return false
end

local function getHead(char)
	local head = char:FindFirstChild("Head")
	if head and head:IsA("BasePart") then return head, Vector3.zero end
	local root = char:FindFirstChild("HumanoidRootPart")
	if root then return root, Vector3.new(0, 1.5, 0) end
	return nil
end

local function addNpc(obj)
	if obj:IsA("Humanoid") and obj.Parent and obj.Parent:IsA("Model") then
		Runtime.npcs[obj] = obj.Parent
	end
end

local function isVisible(camPos, aimPos, char)
	if not CONFIG.WallCheck then return true end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore = { LocalPlayer.Character, char }
	for _ = 1, 5 do
		params.FilterDescendantsInstances = ignore
		local hit = workspace:Raycast(camPos, aimPos - camPos, params)
		if not hit then return true end
		if hit.Instance.CanCollide and hit.Instance.Transparency < 0.5 then
			return false
		end
		table.insert(ignore, hit.Instance)
	end
	return false
end

-- Jarak target kalau layak dibidik, nil kalau tidak
local function checkTarget(char, hum, cam, myPos)
	if not isValidTarget(char, hum) then return nil end
	local head, extra = getHead(char)
	if not head then return nil end

	local aimPos = head.Position + extra + Vector3.new(0, CONFIG.HeadVerticalOffset, 0)
	local dist = (aimPos - myPos).Magnitude
	if dist > CONFIG.MaxRange then return nil end

	local camPos = cam.CFrame.Position
	local toTarget = aimPos - camPos
	if toTarget.Magnitude < 0.25 then return nil end
	if cam.CFrame.LookVector:Dot(toTarget.Unit) < math.cos(math.rad(CONFIG.MaxFovDegrees)) then
		return nil
	end
	if not isVisible(camPos, aimPos, char) then return nil end

	return dist, head, aimPos
end

local function findNearestHeadTarget()
	local myChar, myHrp = getMyChar()
	local cam = workspace.CurrentCamera
	if not myChar or not myHrp or not cam then return nil end

	local best
	for hum, model in pairs(Runtime.npcs) do
		if not hum:IsDescendantOf(workspace) then
			Runtime.npcs[hum] = nil
		else
			local dist, head, aimPos = checkTarget(model, hum, cam, myHrp.Position)
			if dist and (not best or dist < best.dist) then
				best = { char = model, hum = hum, head = head, aimPos = aimPos, dist = dist, name = model.Name }
			end
		end
	end

	-- tahan target lama supaya tidak loncat-loncat
	local old = Runtime.target
	if old and best and old.char ~= best.char then
		local dist, head, aimPos = checkTarget(old.char, old.hum, cam, myHrp.Position)
		if dist and dist - best.dist < CONFIG.SwitchMargin then
			best = { char = old.char, hum = old.hum, head = head, aimPos = aimPos, dist = dist, name = old.name }
		end
	end

	-- toleransi sebentar kalau target ketutup sesaat (saat lari/lompat)
	if best then
		Runtime.lastSeen = os.clock()
	elseif old and os.clock() - Runtime.lastSeen < 0.2 and old.head.Parent
		and old.hum.Health > 0 and (old.head.Position - myHrp.Position).Magnitude <= CONFIG.MaxRange then
		old.aimPos = old.head.Position + Vector3.new(0, CONFIG.HeadVerticalOffset, 0)
		best = old
	end

	Runtime.target = best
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

-- Jalan setelah kamera ketiga memundurkan tampilan, jadi posisi titik pas
local function updateRedDot()
	local gui, dot = Runtime.crosshairGui, Runtime.crosshairDot
	local cam = workspace.CurrentCamera
	if not gui or not dot or not cam then return end

	gui.Enabled = hasEquippedGun()
	local target = Runtime.target
	local label = Runtime.label
	if not label or label.Parent ~= gui then
		label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.AnchorPoint = Vector2.new(0.5, 0)
		label.Position = UDim2.fromScale(0.5, 0.18)
		label.Size = UDim2.fromOffset(360, 20)
		label.TextColor3 = Color3.new(1, 1, 1)
		label.TextStrokeTransparency = 0.3
		label.TextSize = 14
		label.Parent = gui
		Runtime.label = label
	end
	if target then
		label.Text = "V5.4 | Lock: " .. target.name
	else
		-- tampilkan nama NPC terdekat yang tidak masuk daftar musuh
		local _, root = getMyChar()
		local name, best = nil, CONFIG.MaxRange
		for hum, model in pairs(Runtime.npcs) do
			local part = model:FindFirstChild("HumanoidRootPart")
			if root and part and hum.Health > 0 and not isValidTarget(model, hum)
				and not Players:GetPlayerFromCharacter(model) then
				local d = (part.Position - root.Position).Magnitude
				if d < best then name, best = model.Name, d end
			end
		end
		label.Text = name and ("V5.4 | Diabaikan: " .. name) or "V5.4 | Cari target"
	end
	if target and target.head and target.head.Parent then
		local pos, onScreen = cam:WorldToViewportPoint(target.head.Position)
		if onScreen then
			dot.BackgroundColor3 = CONFIG.CrosshairColor
			dot.Position = UDim2.fromOffset(pos.X, pos.Y)
			return
		end
	end
	dot.BackgroundColor3 = CONFIG.CrosshairIdleColor
	dot.Position = UDim2.fromScale(0.5, 0.5)
end

-- ═══════════════════════════════════════════════════════
-- CORE AIMLOCK
-- ═══════════════════════════════════════════════════════
local function resetAim()
	Runtime.aimPoint = nil
	Runtime.aimChar = nil
	Runtime.aimVelocity = Vector3.zero
end

local function aimlockStep(dt)
	if not Runtime.on then return end
	local cam = workspace.CurrentCamera
	if not cam then return end

	if not hasEquippedGun() then
		Runtime.target = nil
		resetAim()
		return
	end

	local target = findNearestHeadTarget()
	if not target or os.clock() - Runtime.lastManualLookTime < CONFIG.ManualHold then
		resetAim()
		return
	end

	local camPos = cam.CFrame.Position
	if Runtime.aimChar ~= target.char then
		-- mulai dari arah pandang sekarang, lalu naik halus ke kepala
		local from = camPos + cam.CFrame.LookVector * (target.aimPos - camPos).Magnitude
		if Runtime.aimPoint then from = Runtime.aimPoint end
		Runtime.aimPoint = from
		Runtime.aimChar = target.char
	end

	-- yang dihaluskan titiknya, jadi lari/lompat tidak membuat bidikan ketinggalan
	-- pegas teredam: mulai lembut, cepat di tengah, berhenti lembut tanpa mantul
	local omega = 2 / CONFIG.SmoothTime
	local x = omega * dt
	local decay = 1 / (1 + x + 0.48 * x * x + 0.235 * x * x * x)
	local change = Runtime.aimPoint - target.aimPos
	local temp = (Runtime.aimVelocity + change * omega) * dt
	Runtime.aimVelocity = (Runtime.aimVelocity - temp * omega) * decay
	Runtime.aimPoint = target.aimPos + (change + temp) * decay
	cam.CFrame = CFrame.lookAt(camPos, Runtime.aimPoint, Vector3.yAxis)
end

-- ═══════════════════════════════════════════════════════
-- ACTIVATE / DEACTIVATE
-- ═══════════════════════════════════════════════════════
local function activate()
	if Runtime.on then return true end
	Runtime.on = true
	Runtime.target = nil
	resetAim()
	Runtime.reported = {}

	createCrosshair()

	Runtime.npcs = {}
	for _, obj in ipairs(workspace:GetDescendants()) do addNpc(obj) end
	table.insert(Runtime.conns, workspace.DescendantAdded:Connect(addNpc))

	table.insert(Runtime.conns, UIS.InputChanged:Connect(function(input)
		local cam = workspace.CurrentCamera
		if not cam then return end
		local isTouch = input.UserInputType == Enum.UserInputType.Touch
		-- jempol di joystick (sisi kiri) tidak menjeda aim
		if isTouch and input.Position.X < cam.ViewportSize.X * 0.4 then return end
		if isTouch or input.UserInputType == Enum.UserInputType.MouseMovement then
			if math.abs(input.Delta.X) > 2.5 or math.abs(input.Delta.Y) > 2.5 then
				Runtime.lastManualLookTime = os.clock()
			end
		end
	end))

	RunService:BindToRenderStep(Runtime.renderBindName, Enum.RenderPriority.Last.Value, aimlockStep)
	RunService:BindToRenderStep(Runtime.dotBindName, Enum.RenderPriority.Last.Value + 2, updateRedDot)

	if DRX.Notify then DRX.Notify("🎯 Aimlock V5.4 ON") end
	return true
end

local function deactivate()
	Runtime.on = false
	Runtime.target = nil

	pcall(function() RunService:UnbindFromRenderStep(Runtime.renderBindName) end)
	pcall(function() RunService:UnbindFromRenderStep(Runtime.dotBindName) end)

	for _, c in ipairs(Runtime.conns) do c:Disconnect() end
	Runtime.conns = {}
	Runtime.npcs = {}

	destroyCrosshair()

	if DRX.Notify then DRX.Notify("🎯 Aimlock Senjata OFF") end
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
