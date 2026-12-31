--========================================================
-- features/aimlock.lua | DRX HUB V6.0
-- Fitur: Aimlock Senjata — titik merah di target depan + lock kepala halus anti-getar
--        + Lead Prediction adaptif untuk musuh yang geraknya sulit ditebak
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

	SmoothTime = 0.18,         -- waktu naik ke kepala/dada (makin besar makin lembut)
	MaxTurnDegPerSec = 180,    -- batas kecepatan putar saat menuju target
	HeadVerticalOffset = 0,    -- geser titik bidik ke atas/bawah
	ManualHold = 0.15,         -- jeda aim setelah layar digeser (detik)
	WallCheck = true,          -- jangan kunci target di balik tembok

	-- Tetap nempel: batas lebih longgar untuk target yang sudah terkunci
	StickyFovDegrees = 95,
	StickyRangeBonus = 5,
	LostGrace = 0.35,          -- toleransi kalau target ketutup sesaat (detik)
	HeadSmooth = 0.08,         -- redam goyangan kepala akibat animasi lari

	-- Lead Prediction
	Prediction = true,
	BaseLead = 0.06,           -- waktu prediksi dasar (detik)
	PingFactor = 1.0,          -- pengali ping (0 = abaikan ping)
	BulletSpeed = 0,           -- stud/detik; 0 = peluru instan (hitscan)
	MaxLeadTime = 0.35,
	MaxLeadStuds = 4,          -- batas jauh titik bidik dari kepala
	MinPredictSpeed = 2,       -- musuh lebih lambat dari ini tidak diprediksi
	TeleportSpeed = 90,        -- lebih cepat dari ini dianggap teleport
	VerticalLeadScale = 0.3,   -- lompatan diprediksi sedikit saja
	LeadSmooth = 0.07,         -- kehalusan perubahan prediksi

	-- Profil musuh sulit (dicek berurutan, cocokkan dari nama model)
	-- lead = pengali prediksi, smooth = SmoothTime khusus
	-- range = jarak lock khusus, maxLead = batas prediksi khusus
	-- priority = didahulukan (dianggap lebih dekat sekian stud)
	EnemyProfiles = {
		{ keyword = "werewolf", lead = 1.25, smooth = 0.14 },
		{ keyword = "wolf",     lead = 1.15, smooth = 0.14 },
		{ keyword = "cowboy",   lead = 1.10, smooth = 0.14,
		  range = 120, maxLead = 8, priority = 60 },
		{ keyword = "outlaw",   lead = 1.10, smooth = 0.14,
		  range = 120, maxLead = 8, priority = 60 },
		{ keyword = "vampire",  lead = 1.10, smooth = 0.16 },
		{ keyword = "runner",   lead = 1.10, smooth = 0.16 },
	},
	DefaultLeadScale = 0.6,    -- musuh di luar profil: prediksi ringan

	-- Antisipasi
	DangerRange = 10,          -- musuh sedekat ini selalu didahulukan, walau ada Cowboy
	WallCheckSteps = 10,       -- jumlah benda tembus pandang yang boleh dilewati raycast
	ErrorWarnInterval = 5,     -- jeda antar peringatan error (detik)

	-- Kunci semua NPC kecuali IgnoreKeywords (false = hanya EnemyKeywords seperti dulu)
	LockAll = true,
	IgnoreKeywords = { "horse", "unicorn" },

	-- Deteksi penyerang
	ApproachSpeed = 4,         -- musuh mendekatimu secepat ini (stud/detik) = menyerang
	AttackMemory = 1.5,        -- status menyerang diingat selama (detik)
	AttackerTurnDegPerSec = 300, -- putar lebih cepat ke penyerang
	RangedKeywords = { "outlaw", "cowboy", "soldier", "captain", "goliath" },

	-- Anti pindah-pindah target (penyebab bidikan loncat)
	MinLockTime = 1.2,         -- tahan target minimal selama ini (detik)
	SwitchDistanceRatio = 0.25, -- target jauh butuh selisih lebih besar untuk diganti

	-- Titik bidik dada (selain ini tetap kepala)
	ChestKeywords = { "goliath" },

	MaxWallChecks = 5,         -- batas cek tembok per frame

	-- Panah penyerang di luar layar
	ArrowCount = 4,
	ArrowRadius = 0.36,        -- jarak dari tengah layar (bagian dari tinggi layar)

	RequireGunEquipped = true,

	GunKeywords = {
		"gun", "revolver", "pistol", "shotgun", "rifle", "sniper", "carbine",
		"smg", "musket", "blaster", "launcher", "firearm",
	},

	CrosshairSize = 10,
	CrosshairColor = Color3.fromRGB(80, 160, 255),     -- biru = terkunci
	CrosshairIdleColor = Color3.fromRGB(255, 255, 255), -- putih = belum lock
	CrosshairOutline = Color3.fromRGB(255, 255, 255),

	-- Hanya model yang namanya mengandung kata ini yang dibidik
	EnemyKeywords = {
		"zombie", "runner", "walker", "vampire", "werewolf", "wolf",
		"outlaw", "cowboy", "tesla", "guard", "soldier", "scientist", "skeleton",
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
	lookTouches = {},
	panel = nil,
	reported = {},      -- nama NPC yang tidak dikenali (dicetak sekali)
	npcs = {},          -- [Humanoid] = Model
	conns = {},
	lastManualLookTime = 0,

	-- pelacakan gerak target untuk prediksi
	motionChar = nil,
	history = {},        -- { {t, pos}, ... }
	lead = Vector3.zero,
	headOffset = nil,

	-- deteksi penyerang
	motion = setmetatable({}, { __mode = "k" }),      -- [Humanoid] = { t, pos }
	attackUntil = setmetatable({}, { __mode = "k" }), -- [Humanoid] = waktu
	myLastHealth = nil,

	lockStart = 0,
	arrows = {},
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
	for _, kw in ipairs(CONFIG.IgnoreKeywords) do
		if nameLow:find(kw, 1, true) then return false end
	end
	if CONFIG.LockAll then return true end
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
	local nameLow = string.lower(char.Name)
	for _, kw in ipairs(CONFIG.ChestKeywords) do
		if nameLow:find(kw, 1, true) then
			local chest = char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")
				or char:FindFirstChild("HumanoidRootPart")
			if chest and chest:IsA("BasePart") then return chest, Vector3.zero end
		end
	end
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

local function findProfile(name)
	local nameLow = string.lower(name)
	for _, profile in ipairs(CONFIG.EnemyProfiles) do
		if nameLow:find(profile.keyword, 1, true) then
			return profile
		end
	end
	return nil
end

local function getRange(name)
	local profile = findProfile(name)
	return profile and profile.range or CONFIG.MaxRange
end

local function isAttacking(hum, dist)
	return dist <= CONFIG.DangerRange or (Runtime.attackUntil[hum] or 0) > os.clock()
end

-- musuh yang bergerak ke arahmu ditandai menyerang (gerakmu sendiri tidak dihitung)
local function trackApproach(hum, model, myPos)
	local root = model:FindFirstChild("HumanoidRootPart")
	if not root then return end
	local now = os.clock()
	local last = Runtime.motion[hum]
	if last and now - last.t < 0.15 then return end
	if last and now - last.t < 0.6 then
		local toMe = myPos - last.pos
		if toMe.Magnitude > 0.1 then
			local speed = (root.Position - last.pos):Dot(toMe.Unit) / (now - last.t)
			if speed >= CONFIG.ApproachSpeed and speed <= CONFIG.TeleportSpeed
				and (root.Position - myPos).Magnitude <= getRange(model.Name) then
				Runtime.attackUntil[hum] = now + CONFIG.AttackMemory
			end
		end
	end
	Runtime.motion[hum] = { t = now, pos = root.Position }
end

-- saat darahmu berkurang: tandai penembak terdekat, kalau tidak ada musuh terdekat
local function trackDamage(myHum, myPos)
	local health = myHum.Health
	local last = Runtime.myLastHealth
	Runtime.myLastHealth = health
	if not last or health >= last then return end

	local bestHum, bestScore = nil, math.huge
	for hum, model in pairs(Runtime.npcs) do
		local root = model:FindFirstChild("HumanoidRootPart")
		if root and isValidTarget(model, hum) then
			local dist = (root.Position - myPos).Magnitude
			local score = dist
			local nameLow = string.lower(model.Name)
			for _, kw in ipairs(CONFIG.RangedKeywords) do
				if nameLow:find(kw, 1, true) and dist > CONFIG.DangerRange then
					score = dist - 100
					break
				end
			end
			if dist <= getRange(model.Name) and score < bestScore then
				bestHum, bestScore = hum, score
			end
		end
	end
	if bestHum then
		Runtime.attackUntil[bestHum] = os.clock() + CONFIG.AttackMemory
	end
end

-- makin kecil makin didahulukan
local function getScore(name, dist, hum)
	if isAttacking(hum, dist) then return dist - 1000 end
	local profile = findProfile(name)
	return dist - (profile and profile.priority or 0)
end

-- kuda tidak dianggap tembok, supaya penunggangnya tetap bisa dikunci
local function isHorsePart(part)
	local model = part:FindFirstAncestorOfClass("Model")
	while model and model ~= workspace do
		if string.lower(model.Name):find("horse", 1, true) then return true end
		model = model:FindFirstAncestorOfClass("Model")
	end
	return false
end

local function isVisible(camPos, aimPos, char)
	if not CONFIG.WallCheck then return true end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore = { LocalPlayer.Character, char }
	for _ = 1, CONFIG.WallCheckSteps do
		params.FilterDescendantsInstances = ignore
		local hit = workspace:Raycast(camPos, aimPos - camPos, params)
		if not hit then return true end
		if hit.Instance.CanCollide and hit.Instance.Transparency < 0.5 and not isHorsePart(hit.Instance) then
			return false
		end
		table.insert(ignore, hit.Instance)
	end
	return false
end

-- Jarak target kalau layak dibidik, nil kalau tidak
-- sticky = true untuk target yang sedang terkunci (batas lebih longgar)
local function checkTarget(char, hum, cam, myPos, sticky, skipWall)
	if not isValidTarget(char, hum) then return nil end
	local head, extra = getHead(char)
	if not head then return nil end

	local aimPos = head.Position + extra + Vector3.new(0, CONFIG.HeadVerticalOffset, 0)
	local dist = (aimPos - myPos).Magnitude
	local maxRange = getRange(char.Name) + (sticky and CONFIG.StickyRangeBonus or 0)
	if dist > maxRange then return nil end

	local camPos = cam.CFrame.Position
	local toTarget = aimPos - camPos
	if toTarget.Magnitude < 0.25 then return nil end
	local fov = sticky and CONFIG.StickyFovDegrees or CONFIG.MaxFovDegrees
	-- penyerang tetap dikunci walau ada di samping atau belakang
	if not isAttacking(hum, dist) and cam.CFrame.LookVector:Dot(toTarget.Unit) < math.cos(math.rad(fov)) then
		return nil
	end
	if not skipWall and not isVisible(camPos, aimPos, char) then return nil end

	return dist, head, aimPos
end

local function findNearestHeadTarget()
	local myChar, myHrp = getMyChar()
	local cam = workspace.CurrentCamera
	if not myChar or not myHrp or not cam then return nil end

	local _, _, myHum = getMyChar()
	if myHum then trackDamage(myHum, myHrp.Position) end

	local candidates = {}
	for hum, model in pairs(Runtime.npcs) do
		if not hum:IsDescendantOf(workspace) then
			Runtime.npcs[hum] = nil
		else
			trackApproach(hum, model, myHrp.Position)
			local dist, head, aimPos = checkTarget(model, hum, cam, myHrp.Position, false, true)
			if dist then
				table.insert(candidates, { char = model, hum = hum, head = head, aimPos = aimPos,
					dist = dist, name = model.Name, score = getScore(model.Name, dist, hum) })
			end
		end
	end

	-- urutkan dulu, baru cek tembok dari yang terbaik (hemat raycast)
	table.sort(candidates, function(x, y) return x.score < y.score end)
	local best
	for i = 1, math.min(#candidates, CONFIG.MaxWallChecks) do
		local c = candidates[i]
		if isVisible(cam.CFrame.Position, c.aimPos, c.char) then
			best = c
			break
		end
	end

	-- tahan target lama supaya tidak loncat-loncat
	local old = Runtime.target
	if old and (not best or old.char ~= best.char) then
		local dist, head, aimPos = checkTarget(old.char, old.hum, cam, myHrp.Position, true)
		local keep = false
		if dist then
			if not best then
				keep = true
			elseif best.dist > CONFIG.DangerRange and os.clock() - Runtime.lockStart < CONFIG.MinLockTime then
				keep = true
			else
				local margin = CONFIG.SwitchMargin + best.dist * CONFIG.SwitchDistanceRatio
				keep = getScore(old.name, dist, old.hum) - getScore(best.name, best.dist, best.hum) < margin
			end
		end
		if keep then
			best = { char = old.char, hum = old.hum, head = head, aimPos = aimPos, dist = dist, name = old.name }
		end
	end

	-- toleransi sebentar kalau target ketutup sesaat (saat lari/lompat)
	if best then
		Runtime.lastSeen = os.clock()
	elseif old and os.clock() - Runtime.lastSeen < CONFIG.LostGrace and old.head.Parent
		and old.hum.Health > 0
		and (old.head.Position - myHrp.Position).Magnitude <= getRange(old.name) + CONFIG.StickyRangeBonus then
		local _, extra = getHead(old.char)
		old.aimPos = old.head.Position + (extra or Vector3.zero) + Vector3.new(0, CONFIG.HeadVerticalOffset, 0)
		best = old
	end

	if best and Runtime.motionChar == best.char then
		best.predictedPos = best.aimPos + Runtime.lead
	elseif best then
		best.predictedPos = best.aimPos
	end

	if best and (not old or old.char ~= best.char) then
		Runtime.lockStart = os.clock()
	end

	Runtime.target = best
	return best
end

-- ═══════════════════════════════════════════════════════
-- LEAD PREDICTION
-- ═══════════════════════════════════════════════════════
local function resetMotion()
	Runtime.motionChar = nil
	Runtime.history = {}
	Runtime.lead = Vector3.zero
	Runtime.headOffset = nil
end

local function getProfile(name)
	local nameLow = string.lower(name)
	for _, profile in ipairs(CONFIG.EnemyProfiles) do
		if nameLow:find(profile.keyword, 1, true) then
			return profile.lead, profile.smooth
		end
	end
	return CONFIG.DefaultLeadScale, CONFIG.SmoothTime
end

-- Kecepatan rata-rata dalam jendela waktu tertentu (tahan posisi NPC yang patah-patah)
local function velocityOver(history, window)
	local newest = history[#history]
	if not newest then return Vector3.zero end
	for i = #history - 1, 1, -1 do
		local age = newest.t - history[i].t
		if age >= window or (i == 1 and age >= window * 0.5) then
			return (newest.pos - history[i].pos) / age
		end
	end
	return Vector3.zero
end

local function getLeadTime(dist)
	local ping = 0
	pcall(function() ping = LocalPlayer:GetNetworkPing() end)
	local t = CONFIG.BaseLead + ping * CONFIG.PingFactor
	if CONFIG.BulletSpeed > 0 then
		t = t + dist / CONFIG.BulletSpeed
	end
	return math.min(t, CONFIG.MaxLeadTime)
end

-- Mengembalikan titik bidik: kepala (diredam) + prediksi gerak
local function predictAim(target, dt)
	local root = target.char:FindFirstChild("HumanoidRootPart") or target.head
	if Runtime.motionChar ~= target.char then
		resetMotion()
		Runtime.motionChar = target.char
	end

	-- redam goyangan animasi: yang dihaluskan hanya jarak kepala dari badan,
	-- jadi bidikan tidak tertinggal saat musuh lari
	local offset = target.aimPos - root.Position
	if Runtime.headOffset then
		Runtime.headOffset = Runtime.headOffset:Lerp(offset, 1 - math.exp(-dt / CONFIG.HeadSmooth))
	else
		Runtime.headOffset = offset
	end
	local basePos = root.Position + Runtime.headOffset

	local now = os.clock()
	local history = Runtime.history
	local last = history[#history]
	if last and now - last.t > 0 then
		if (root.Position - last.pos).Magnitude / math.max(now - last.t, 1 / 30) > CONFIG.TeleportSpeed then
			history = {}
			Runtime.history = history
		end
	end
	table.insert(history, { t = now, pos = root.Position })
	while #history > 2 and now - history[1].t > 0.5 do
		table.remove(history, 1)
	end

	local wanted = Vector3.zero
	if CONFIG.Prediction then
		local recent = velocityOver(history, 0.12)
		local longer = velocityOver(history, 0.3)
		if recent.Magnitude > CONFIG.MinPredictSpeed then
			-- yakin = arah gerak konsisten; zig-zag / belok mendadak = prediksi dikecilkan
			local confidence = 0.5
			if longer.Magnitude > CONFIG.MinPredictSpeed then
				confidence = math.clamp(recent.Unit:Dot(longer.Unit), 0, 1) ^ 2
			end

			local velocity = recent:Lerp(longer, 0.3)
			velocity = Vector3.new(velocity.X, velocity.Y * CONFIG.VerticalLeadScale, velocity.Z)

			local scale = getProfile(target.name)
			wanted = velocity * (getLeadTime(target.dist) * scale * confidence)
			local profile = findProfile(target.name)
			local maxLead = profile and profile.maxLead or CONFIG.MaxLeadStuds
			if wanted.Magnitude > maxLead then
				wanted = wanted.Unit * maxLead
			end
		end
	end

	Runtime.lead = Runtime.lead:Lerp(wanted, 1 - math.exp(-dt / CONFIG.LeadSmooth))
	return basePos + Runtime.lead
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
		Runtime.arrows = {}
	end
end

-- ═══════════════════════════════════════════════════════
-- PANEL STATUS
-- ═══════════════════════════════════════════════════════
local COLOR_SEARCH = Color3.fromRGB(80, 160, 255)
local COLOR_LOCK   = COLOR_SEARCH
local COLOR_IGNORE = COLOR_SEARCH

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
	local name, best = nil, math.huge
	for hum, model in pairs(Runtime.npcs) do
		local part = model:FindFirstChild("HumanoidRootPart")
		if part and hum.Health > 0 and not isValidTarget(model, hum)
			and not Players:GetPlayerFromCharacter(model) then
			local d = (part.Position - root.Position).Magnitude
			if d < best and d <= math.max(getRange(model.Name), CONFIG.MaxRange) then name, best = model.Name, d end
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
		if Runtime.lead.Magnitude > 0.3 then title = "TERKUNCI + PRED" end
		info = string.format("%d stud", math.floor(target.dist + 0.5))
		health = math.clamp(target.hum.Health / math.max(target.hum.MaxHealth, 1), 0, 1)
	else
		local ignored = findIgnored()
		if ignored then
			color, title, name = COLOR_IGNORE, "DIABAIKAN", ignored
		else
			color, title, name = COLOR_SEARCH, "MENCARI TARGET", "Belum ada musuh dekat"
		end
		info = "V6.0"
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

-- Panah biru di tepi layar: menunjuk penyerang yang tidak terlihat
local function updateArrows(gui, cam)
	local used = 0
	local view = cam.ViewportSize
	local now = os.clock()

	for hum, model in pairs(Runtime.npcs) do
		if used >= CONFIG.ArrowCount then break end
		local root = model:FindFirstChild("HumanoidRootPart")
		if root and (Runtime.attackUntil[hum] or 0) > now and isValidTarget(model, hum) then
			local _, onScreen = cam:WorldToViewportPoint(root.Position)
			if not onScreen then
				local rel = cam.CFrame:PointToObjectSpace(root.Position)
				local dir = Vector2.new(rel.X, -rel.Y)
				-- tepat di belakang: tunjuk ke bawah
				if rel.Z > 0 and math.abs(rel.X) < 1 then dir = Vector2.new(0, 1) end
				if dir.Magnitude > 0.001 then
					used = used + 1
					local arrow = Runtime.arrows[used]
					if not arrow or arrow.Parent ~= gui then
						arrow = new("TextLabel", {
							AnchorPoint = Vector2.new(0.5, 0.5),
							Size = UDim2.fromOffset(34, 34),
							BackgroundTransparency = 1,
							Font = Enum.Font.GothamBold,
							Text = "▲",
							TextSize = 30,
							TextColor3 = COLOR_SEARCH,
							TextStrokeTransparency = 0.3,
							ZIndex = 190,
						}, gui)
						Runtime.arrows[used] = arrow
					end
					local pos = view / 2 + dir.Unit * (view.Y * CONFIG.ArrowRadius)
					arrow.Position = UDim2.fromOffset(pos.X, pos.Y)
					arrow.Rotation = math.deg(math.atan2(dir.X, -dir.Y))
					arrow.Visible = true
				end
			end
		end
	end

	for i = used + 1, #Runtime.arrows do
		Runtime.arrows[i].Visible = false
	end
end

-- Jalan setelah kamera ketiga memundurkan tampilan, jadi posisi titik pas
local function updateRedDot()
	local gui, dot = Runtime.crosshairGui, Runtime.crosshairDot
	local cam = workspace.CurrentCamera
	if not gui or not dot or not cam then return end

	gui.Enabled = hasEquippedGun()
	local target = Runtime.target
	updatePanel(gui, target)
	updateArrows(gui, cam)
	if target and target.head and target.head.Parent then
		-- titik merah menunjukkan titik yang benar-benar dibidik (termasuk prediksi)
		local pos, onScreen = cam:WorldToViewportPoint(target.predictedPos or target.head.Position)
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
		resetMotion()
		return
	end

	local target = findNearestHeadTarget()
	if not target then
		resetAim()
		resetMotion()
		return
	end

	-- gerak musuh tetap dilacak walau layar sedang digeser manual
	local aimPos = predictAim(target, dt)
	target.predictedPos = aimPos

	if os.clock() - Runtime.lastManualLookTime < CONFIG.ManualHold then
		resetAim()
		return
	end

	local camPos = cam.CFrame.Position
	local turnSpeed = isAttacking(target.hum, target.dist)
		and CONFIG.AttackerTurnDegPerSec or CONFIG.MaxTurnDegPerSec

	-- target di samping/belakang: putar melingkar dulu, baru dihaluskan pegas
	local look = cam.CFrame.LookVector
	local wantedDir = (aimPos - camPos).Unit
	local angle = math.acos(math.clamp(look:Dot(wantedDir), -1, 1))
	if angle > math.rad(50) then
		local axis = look:Cross(wantedDir)
		if axis.Magnitude < 0.001 then axis = Vector3.yAxis end
		local turn = math.min(angle, math.rad(turnSpeed) * dt)
		local newLook = CFrame.fromAxisAngle(axis.Unit, turn):VectorToWorldSpace(look)
		cam.CFrame = CFrame.lookAt(camPos, camPos + newLook, Vector3.yAxis)
		resetAim()
		Runtime.sweepSpeed = math.rad(turnSpeed)
		return
	end

	if Runtime.aimChar ~= target.char then
		-- selisih antara arah pandang sekarang dan kepala target
		local from = camPos + cam.CFrame.LookVector * (aimPos - camPos).Magnitude
		if Runtime.aimPoint then from = Runtime.aimPoint end
		Runtime.aimError = from - aimPos
		Runtime.aimVelocity = Vector3.zero
		Runtime.aimChar = target.char

		-- lanjutkan laju putaran supaya tidak tersendat
		if Runtime.sweepSpeed and Runtime.aimError.Magnitude > 0.001 then
			local _, smooth = getProfile(target.name)
			local speed = math.min(Runtime.sweepSpeed * (aimPos - camPos).Magnitude,
				Runtime.aimError.Magnitude * (2 / smooth) * 0.5)
			Runtime.aimVelocity = -Runtime.aimError.Unit * speed
		end
		Runtime.sweepSpeed = nil
	end

	-- pegas teredam pada selisihnya: naik halus, lalu nempel pas di kepala
	-- walaupun target bergerak
	local _, smoothTime = getProfile(target.name)
	local omega = 2 / smoothTime
	local x = omega * dt
	local decay = 1 / (1 + x + 0.48 * x * x + 0.235 * x * x * x)
	local temp = (Runtime.aimVelocity + Runtime.aimError * omega) * dt
	Runtime.aimVelocity = (Runtime.aimVelocity - temp * omega) * decay
	local newError = (Runtime.aimError + temp) * decay

	-- batasi kecepatan putar saat mendekati target (tidak mengganggu tracking)
	local step = newError - Runtime.aimError
	local maxStep = math.rad(turnSpeed) * dt * (aimPos - camPos).Magnitude
	if step.Magnitude > maxStep then
		newError = Runtime.aimError + step.Unit * maxStep
	end
	Runtime.aimError = newError
	Runtime.aimPoint = aimPos + Runtime.aimError

	cam.CFrame = CFrame.lookAt(camPos, Runtime.aimPoint, Vector3.yAxis)
end

-- ═══════════════════════════════════════════════════════
-- ANTISIPASI MASALAH
-- ═══════════════════════════════════════════════════════
local lastErrorWarn = -math.huge

-- error sesaat (model hilang, game update) tidak membanjiri console
local function safeRun(label, fn, dt)
	local ok, err = pcall(fn, dt)
	if not ok and os.clock() - lastErrorWarn >= CONFIG.ErrorWarnInterval then
		lastErrorWarn = os.clock()
		warn("[DRX][aimlock] error di " .. label .. ": " .. tostring(err))
		Runtime.target = nil
		resetAim()
		resetMotion()
	end
end

-- lepas aim saat karakter mati
local function safeAimStep(dt)
	local _, _, myHum = getMyChar()
	if myHum and myHum.Health <= 0 then
		Runtime.target = nil
		resetAim()
		resetMotion()
		return
	end
	safeRun("aim", aimlockStep, dt)
end

local function safeDotStep(dt)
	safeRun("titik merah", updateRedDot, dt)
end

-- ═══════════════════════════════════════════════════════
-- ACTIVATE / DEACTIVATE
-- ═══════════════════════════════════════════════════════
local function activate()
	if Runtime.on then return true end
	Runtime.on = true
	Runtime.target = nil
	resetAim()
	resetMotion()
	Runtime.reported = {}
	Runtime.myLastHealth = nil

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

	RunService:BindToRenderStep(Runtime.renderBindName, Enum.RenderPriority.Last.Value, safeAimStep)
	RunService:BindToRenderStep(Runtime.dotBindName, Enum.RenderPriority.Last.Value + 2, safeDotStep)

	if DRX.Notify then DRX.Notify("🎯 Aimlock V6.0 ON") end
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
	resetMotion()

	destroyCrosshair()

	if DRX.Notify then DRX.Notify("🎯 Aimlock Senjata OFF") end
end

-- kalau script dijalankan ulang, matikan dulu versi lama supaya tidak dobel
if DRX.AimlockCleanup then pcall(DRX.AimlockCleanup) end
DRX.AimlockCleanup = function()
	if Runtime.on then deactivate() end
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

-- target.aimPos = posisi kepala asli, target.predictedPos = kepala + prediksi
DRX.AimlockGetTarget = function()
	if not (Runtime.on and hasEquippedGun()) then return nil end
	return findNearestHeadTarget()
end

print("[DRX][aimlock] features/aimlock.lua loaded.")
