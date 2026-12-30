--========================================================
-- features/aimlock.lua | DRX HUB V5.6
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

	-- Prediksi gerak musuh
	LeadEnabled = true,
	LeadTime = 0.06,           -- dasar prediksi (detik); 0 kalau peluru malah lewat di depan
	PingFactor = 1,            -- tambahan sesuai ping
	MaxLeadTime = 0.25,

	-- Musuh bersenjata didahulukan
	GunnerFirst = true,
	GunnerRange = 45,          -- jarak lock khusus penembak (samakan dengan MaxRange kalau tidak mau)
	GunnerKeywords = { "outlaw", "cowboy", "bandit", "soldier", "turret" },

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
		"outlaw", "tesla", "guard", "soldier", "scientist", "skeleton", "cowboy", "bandit",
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
	aimError = Vector3.zero,
	lead = Vector3.zero,
	lookTouches = {},
	panel = nil,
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

local function isGunner(char)
	if not CONFIG.GunnerFirst then return false end
	local low = string.lower(char.Name)
	for _, kw in ipairs(CONFIG.GunnerKeywords) do
		if low:find(kw, 1, true) then return true end
	end
	return false
end

local function rangeFor(char)
	if isGunner(char) then return math.max(CONFIG.GunnerRange, CONFIG.MaxRange) end
	return CONFIG.MaxRange
end

-- angka kecil = lebih diprioritaskan (penembak selalu menang)
local function scoreOf(char, dist)
	return isGunner(char) and dist - 1000 or dist
end

-- Jarak target kalau layak dibidik, nil kalau tidak
local function checkTarget(char, hum, cam, myPos)
	if not isValidTarget(char, hum) then return nil end
	local head, extra = getHead(char)
	if not head then return nil end

	local aimPos = head.Position + extra + Vector3.new(0, CONFIG.HeadVerticalOffset, 0)
	local dist = (aimPos - myPos).Magnitude
	if dist > rangeFor(char) then return nil end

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
			if dist and (not best or scoreOf(model, dist) < scoreOf(best.char, best.dist)) then
				best = { char = model, hum = hum, head = head, aimPos = aimPos, dist = dist, name = model.Name }
			end
		end
	end

	-- tahan target lama supaya tidak loncat-loncat
	local old = Runtime.target
	if old and best and old.char ~= best.char then
		local dist, head, aimPos = checkTarget(old.char, old.hum, cam, myHrp.Position)
		if dist and scoreOf(old.char, dist) - scoreOf(best.char, best.dist) < CONFIG.SwitchMargin then
			best = { char = old.char, hum = old.hum, head = head, aimPos = aimPos, dist = dist, name = old.name }
		end
	end

	-- toleransi sebentar kalau target ketutup sesaat (saat lari/lompat)
	if best then
		Runtime.lastSeen = os.clock()
	elseif old and os.clock() - Runtime.lastSeen < 0.2 and old.head.Parent
		and old.hum.Health > 0 and (old.head.Position - myHrp.Position).Magnitude <= rangeFor(old.char) then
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

-- ═══════════════════════════════════════════════════════
-- PANEL STATUS
-- ═══════════════════════════════════════════════════════
local COLOR_LOCK   = Color3.fromRGB(255, 70, 70)
local COLOR_IGNORE = Color3.fromRGB(255, 180, 50)
local COLOR_SEARCH = Color3.fromRGB(80, 160, 255)

local function new(class, props, parent)
	local obj = Instance.new(class)
	for key, value in pairs(props) do obj[key] = value end
	obj.Parent = parent
	return obj
end

local function createPanel(gui)
	local frame = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.19),
		Size = UDim2.fromOffset(230, 48),
		BackgroundColor3 = Color3.fromRGB(14, 20, 40),
		BackgroundTransparency = 0.15,
		BorderSizePixel = 0,
	}, gui)
	new("UICorner", { CornerRadius = UDim.new(0, 12) }, frame)
	local stroke = new("UIStroke", { Thickness = 1.5, Color = COLOR_SEARCH }, frame)

	local icon = new("Frame", {
		Position = UDim2.fromOffset(12, 13),
		Size = UDim2.fromOffset(10, 10),
		BorderSizePixel = 0,
	}, frame)
	new("UICorner", { CornerRadius = UDim.new(1, 0) }, icon)

	local function text(x, y, w, size, font, align)
		return new("TextLabel", {
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(x, y),
			Size = UDim2.fromOffset(w, 16),
			Font = font,
			TextSize = size,
			TextColor3 = Color3.new(1, 1, 1),
			TextXAlignment = align or Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
		}, frame)
	end

	local title = text(30, 10, 120, 11, Enum.Font.GothamBold)
	local info = text(150, 10, 68, 11, Enum.Font.Gotham, Enum.TextXAlignment.Right)
	local name = text(12, 25, 206, 13, Enum.Font.GothamMedium)

	local barBack = new("Frame", {
		Position = UDim2.new(0, 12, 1, -5),
		Size = UDim2.new(1, -24, 0, 3),
		BackgroundColor3 = Color3.fromRGB(60, 65, 85),
		BorderSizePixel = 0,
	}, frame)
	local bar = new("Frame", { BorderSizePixel = 0, Size = UDim2.fromScale(0, 1) }, barBack)

	return { frame = frame, stroke = stroke, icon = icon, title = title,
		info = info, name = name, barBack = barBack, bar = bar }
end

local function findIgnored()
	local _, root = getMyChar()
	if not root then return nil end
	local name, best = nil, CONFIG.MaxRange
	for hum, model in pairs(Runtime.npcs) do
		local part = model:FindFirstChild("HumanoidRootPart")
		if part and hum.Health > 0 and not isValidTarget(model, hum)
			and not Players:GetPlayerFromCharacter(model) then
			local d = (part.Position - root.Position).Magnitude
			if d < best then name, best = model.Name, d end
		end
	end
	return name
end

local function updatePanel(gui, target)
	local p = Runtime.panel
	if not p or p.frame.Parent ~= gui then
		p = createPanel(gui)
		Runtime.panel = p
	end

	local color, title, name, info, health
	if target then
		color, title, name = COLOR_LOCK, "TERKUNCI", target.name
		info = string.format("%d stud", math.floor(target.dist + 0.5))
		health = math.clamp(target.hum.Health / math.max(target.hum.MaxHealth, 1), 0, 1)
	else
		local ignored = findIgnored()
		if ignored then
			color, title, name = COLOR_IGNORE, "DIABAIKAN", ignored
		else
			color, title, name = COLOR_SEARCH, "MENCARI TARGET", "Belum ada musuh dekat"
		end
		info = "V5.6"
	end

	p.stroke.Color = color
	p.icon.BackgroundColor3 = color
	p.title.TextColor3 = color
	p.title.Text = title
	p.name.Text = name
	p.info.Text = info
	p.barBack.Visible = health ~= nil
	p.bar.BackgroundColor3 = color
	p.bar.Size = UDim2.fromScale(health or 0, 1)
end

-- Jalan setelah kamera ketiga memundurkan tampilan, jadi posisi titik pas
local function updateRedDot()
	local gui, dot = Runtime.crosshairGui, Runtime.crosshairDot
	local cam = workspace.CurrentCamera
	if not gui or not dot or not cam then return end

	gui.Enabled = hasEquippedGun()
	local target = Runtime.target
	updatePanel(gui, target)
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
-- seberapa jauh di depan kepala yang harus dibidik
local function leadOffset(target)
	if not CONFIG.LeadEnabled then return Vector3.zero end
	local root = target.char:FindFirstChild("HumanoidRootPart")
	if not root then return Vector3.zero end
	local v = root.AssemblyLinearVelocity
	local flat = Vector3.new(v.X, 0, v.Z)      -- naik-turun diabaikan supaya tidak goyang
	if flat.Magnitude < 2 then return Vector3.zero end
	if flat.Magnitude > 60 then flat = flat.Unit * 60 end
	local ok, ping = pcall(function() return LocalPlayer:GetNetworkPing() end)
	local t = CONFIG.LeadTime + (ok and ping * CONFIG.PingFactor or 0)
	return flat * math.min(t, CONFIG.MaxLeadTime)
end

local function resetAim()
	Runtime.lead = Vector3.zero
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
	if Runtime.aimChar ~= target.char then Runtime.lead = Vector3.zero end
	-- prediksi dihaluskan supaya tidak bikin getar
	Runtime.lead = Runtime.lead:Lerp(leadOffset(target), 1 - math.exp(-10 * dt))
	local goalPoint = target.aimPos + Runtime.lead
	if Runtime.aimChar ~= target.char then
		-- selisih antara arah pandang sekarang dan kepala target
		local from = camPos + cam.CFrame.LookVector * (goalPoint - camPos).Magnitude
		if Runtime.aimPoint then from = Runtime.aimPoint end
		Runtime.aimError = from - goalPoint
		Runtime.aimVelocity = Vector3.zero
		Runtime.aimChar = target.char
	end

	-- pegas teredam pada selisihnya: naik halus, lalu nempel pas di kepala
	-- walaupun target bergerak
	local omega = 2 / CONFIG.SmoothTime
	local x = omega * dt
	local decay = 1 / (1 + x + 0.48 * x * x + 0.235 * x * x * x)
	local temp = (Runtime.aimVelocity + Runtime.aimError * omega) * dt
	Runtime.aimVelocity = (Runtime.aimVelocity - temp * omega) * decay
	Runtime.aimError = (Runtime.aimError + temp) * decay
	Runtime.aimPoint = goalPoint + Runtime.aimError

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

	-- hanya geseran layar yang menjeda aim, tombol tembak/lompat tidak
	Runtime.lookTouches = {}
	table.insert(Runtime.conns, UIS.InputBegan:Connect(function(input, processed)
		local cam = workspace.CurrentCamera
		if not cam or processed or input.UserInputType ~= Enum.UserInputType.Touch then return end
		if input.Position.X >= cam.ViewportSize.X * 0.4 then
			Runtime.lookTouches[input] = true
		end
	end))
	table.insert(Runtime.conns, UIS.InputEnded:Connect(function(input)
		Runtime.lookTouches[input] = nil
	end))
	table.insert(Runtime.conns, UIS.InputChanged:Connect(function(input)
		local isSwipe = Runtime.lookTouches[input]
		local isMouse = input.UserInputType == Enum.UserInputType.MouseMovement
		if (isSwipe or isMouse) and (math.abs(input.Delta.X) > 2.5 or math.abs(input.Delta.Y) > 2.5) then
			Runtime.lastManualLookTime = os.clock()
		end
	end))

	RunService:BindToRenderStep(Runtime.renderBindName, Enum.RenderPriority.Last.Value, aimlockStep)
	RunService:BindToRenderStep(Runtime.dotBindName, Enum.RenderPriority.Last.Value + 2, updateRedDot)

	if DRX.Notify then DRX.Notify("🎯 Aimlock V5.6 ON") end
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
