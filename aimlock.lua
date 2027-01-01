--========================================================
-- features/aimlock.lua | DRX HUB V7.0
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
	MaxRange = 35,             -- cuma lock musuh sedekat ini (stud)
	MaxFovDegrees = 60,        -- batas KIRI-KANAN saja; atas-bawah bebas
	SwitchMargin = 6,          -- ganti target kalau yang baru lebih dekat sekian stud

	SmoothTime = 0.07,         -- waktu naik ke kepala/dada (makin besar makin lembut)
	MaxTurnDegPerSec = 360,    -- batas kecepatan putar saat menuju target
	HeadVerticalOffset = 0,    -- geser titik bidik ke atas/bawah
	ManualHold = 0.15,         -- jeda aim setelah layar digeser (detik)
	WallCheck = true,          -- jangan kunci target di balik tembok

	-- Tetap nempel: batas lebih longgar untuk target yang sudah terkunci
	StickyFovDegrees = 100,
	StickyRangeBonus = 15,
	LostGrace = 1.5,           -- toleransi kalau target ketutup sesaat (detik)
	HeadSmooth = 0.08,         -- redam goyangan kepala akibat animasi lari

	-- Lead Prediction
	Prediction = false,        -- true = bidik di depan musuh yang bergerak
	BaseLead = 0.06,           -- waktu prediksi dasar (detik)
	PingFactor = 1.0,          -- pengali ping (0 = abaikan ping)
	BulletSpeed = 0,           -- stud/detik; 0 = peluru instan (hitscan)
	MaxLeadTime = 0.35,
	MaxLeadStuds = 4,          -- batas jauh titik bidik dari kepala
	MinPredictSpeed = 2,       -- musuh lebih lambat dari ini tidak diprediksi
	TeleportSpeed = 90,        -- lebih cepat dari ini dianggap teleport
	VerticalLeadScale = 0,     -- lompatan diprediksi sedikit saja
	LeadSmooth = 0.07,         -- kehalusan perubahan prediksi

	-- Profil musuh sulit (dicek berurutan, cocokkan dari nama model)
	-- lead = pengali prediksi, smooth = SmoothTime khusus
	-- range = jarak lock khusus, maxLead = batas prediksi khusus
	-- priority = didahulukan (dianggap lebih dekat sekian stud)
	EnemyProfiles = {
		{ keyword = "werewolf", lead = 1.25, smooth = 0.09, range = 70 },
		{ keyword = "wolf",     lead = 1.15, smooth = 0.09 },
		{ keyword = "cowboy",   lead = 1.10, smooth = 0.085,
		  range = 120, maxLead = 8, priority = 60 },
		{ keyword = "outlaw",   lead = 1.10, smooth = 0.085,
		  range = 120, maxLead = 8, priority = 60 },
		{ keyword = "vampire",  lead = 1.10, smooth = 0.09 },
		{ keyword = "runner",   lead = 1.10, smooth = 0.09 },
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
	AttackerTurnDegPerSec = 480, -- putar lebih cepat ke penyerang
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

	CloseRange = 12,           -- musuh sedekat ini dibidik lebih sigap
	CloseSmooth = 0.06,
	MinLeadDistance = 20,      -- lebih dekat dari ini tanpa prediksi (bidik pas di kepala)
	DragPixels = 6,            -- geser sejauh ini = aim dilepas sampai jari diangkat

	RequireGunEquipped = true,

	-- URUTAN YANG DIUTAMAKAN (paling atas = nomor satu). Silakan tukar posisinya
	PriorityOrder = {
		"cowboy", "outlaw", "soldier",   -- penembak
		"werewolf", "vampire",
		"runner",
		"armored",
		"walker", "zombie",
	},
	SwitchDelay = 0.9,         -- paling cepat ganti target setelah sekian detik
	PickByLook = true,         -- geser ke musuh lalu lepas = dia yang dikunci
	PickAngle = 20,            -- seberapa dekat ke tengah layar (derajat)

	ShowPanel = true,          -- kotak "TERKUNCI / nama target"
	AutoTurn = true,           -- langsung putar ke musuh dari arah mana pun (false = cuma depan)
	TurnToAttacker = false,    -- true = kamera boleh diputar ke penyerang di samping/belakang
	SnapDegrees = 1.5,         -- selisih sekecil ini langsung ditempel pas
	FollowStrength = 1,        -- seberapa nempel mengikuti gerak target (0-1)

	-- PENYETABIL (naik kuda, zigzag, nikung cepat)
	Stabilizer = true,
	StabSpeed = 20,            -- kecepatanmu (stud/detik) yang dianggap ngebut
	StabTurnDeg = 120,         -- kecepatan belok badan (derajat/detik) yang dianggap nikung
	StabTargetDeg = 60,        -- target bergeser di layar secepat ini (derajat/detik)
	StabSmooth = 0.035,        -- waktu nempel saat penyetabil aktif
	StabTurnSpeed = 720,       -- batas putar saat penyetabil aktif
	StabHold = 0.5,            -- tetap aktif sebentar supaya tidak nyala-mati

	ShowArrows = false,        -- panah penunjuk penyerang di luar layar
	BaseSmooth = 0.05,         -- redam gerak musuh yang patah-patah (0 = mati)

	GunKeywords = {
		"gun", "revolver", "pistol", "shotgun", "rifle", "sniper", "carbine",
		"smg", "musket", "blaster", "launcher", "firearm",
	},

	CrosshairSize = 10,
	CrosshairColor = Color3.fromRGB(255, 35, 35),      -- merah = terkunci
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
	dragging = {},      -- jari yang sedang menggeser kamera
	gunCheckAt = -math.huge,
	gunEquipped = false,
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
	smoothBase = nil,
	seenAt = 0,          -- kapan target terakhir benar-benar terlihat
	choosing = false,    -- habis digeser, pilih sesuai arah pandang
	manualPick = nil,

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

local function scanEquippedGun()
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

-- hasil cek disimpan sebentar supaya tidak memindai berkali-kali per frame
local function hasEquippedGun()
	if os.clock() - Runtime.gunCheckAt >= 0.2 then
		Runtime.gunCheckAt = os.clock()
		Runtime.gunEquipped = scanEquippedGun()
	end
	return Runtime.gunEquipped
end

-- mayat / ragdoll: darah habis atau badan sudah rebah
local function isDown(char, hum)
	if hum.Health <= 1 or hum:GetState() == Enum.HumanoidStateType.Dead then return true end
	local root = char:FindFirstChild("HumanoidRootPart")
	return root ~= nil and root.CFrame.UpVector.Y < 0.4
end

-- ═══════════════════════════════════════════════════════
-- HELPER — CARI TARGET KEPALA DI DEPAN
-- ═══════════════════════════════════════════════════════
-- Hanya NPC yang dibidik, pemain lain tidak
local function isValidTarget(char, hum)
	if not char or not char.Parent or not hum or not hum.Parent then return false end
	if isDown(char, hum) then return false end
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

local function getRank(name)
	local low = string.lower(name)
	for index, keyword in ipairs(CONFIG.PriorityOrder) do
		if low:find(keyword, 1, true) then return index end
	end
	return #CONFIG.PriorityOrder + 1
end

-- makin kecil makin didahulukan:
-- yang sudah menempel, lalu urutan prioritas (penyerang didulukan), lalu jarak
local function getScore(name, dist, hum)
	if dist <= CONFIG.DangerRange then return dist - 100000 end
	local bonus = isAttacking(hum, dist) and 500 or 0
	return getRank(name) * 1000 - bonus + dist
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
	local ignore = { LocalPlayer.Character, char, workspace.CurrentCamera }
	for _, model in pairs(Runtime.npcs) do
		table.insert(ignore, model)
	end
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

-- titik kepala yang tidak terhalang: tengah dulu, lalu bagian atas
local function visiblePoint(camPos, aimPos, char)
	if isVisible(camPos, aimPos, char) then return aimPos end
	local top = aimPos + Vector3.new(0, 0.45, 0)
	if isVisible(camPos, top, char) then return top end
	return nil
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
	if not (CONFIG.AutoTurn or (CONFIG.TurnToAttacker and isAttacking(hum, dist))) then
		-- dibandingkan mendatar, jadi layar boleh mengarah ke bawah atau ke atas
		local look = ((sticky and Runtime.aimDir) or cam.CFrame.LookVector) * Vector3.new(1, 0, 1)
		local flat = toTarget * Vector3.new(1, 0, 1)
		if look.Magnitude > 0.05 and flat.Magnitude > 2
			and look.Unit:Dot(flat.Unit) < math.cos(math.rad(fov)) then
			return nil
		end
	end
	if not skipWall then
		aimPos = visiblePoint(camPos, aimPos, char)
		if not aimPos then return nil end
	end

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
				local dir = (aimPos - cam.CFrame.Position).Unit
				local away = math.deg(math.acos(math.clamp(cam.CFrame.LookVector:Dot(dir), -1, 1)))
				table.insert(candidates, { char = model, hum = hum, head = head, aimPos = aimPos,
					dist = dist, name = model.Name, score = getScore(model.Name, dist, hum) + away / 6 })
			end
		end
	end

	-- urutkan dulu, baru cek tembok dari yang terbaik (hemat raycast)
	table.sort(candidates, function(x, y) return x.score < y.score end)
	local best
	for i = 1, math.min(#candidates, CONFIG.MaxWallChecks) do
		local c = candidates[i]
		local point = visiblePoint(cam.CFrame.Position, c.aimPos, c.char)
		if point then
			c.aimPos = point
			best = c
			break
		end
	end

	-- habis digeser: kunci musuh yang paling dekat ke tengah layar
	if Runtime.choosing and os.clock() - Runtime.lastManualLookTime >= CONFIG.ManualHold then
		Runtime.choosing = false
		local look = cam.CFrame.LookVector
		local limit = math.cos(math.rad(CONFIG.PickAngle))
		for _, c in ipairs(candidates) do
			local dot = look:Dot((c.aimPos - cam.CFrame.Position).Unit)
			local point = dot > limit and visiblePoint(cam.CFrame.Position, c.aimPos, c.char)
			if point then
				c.aimPos = point
				limit, best = dot, c
				Runtime.manualPick = c.char
			end
		end
	end

	-- SATU TARGET SAMPAI MATI, supaya tidak bolak-balik
	local old = Runtime.target
	local now = os.clock()
	if old then
		local dist, head, aimPos = checkTarget(old.char, old.hum, cam, myHrp.Position, true)
		if dist then
			Runtime.seenAt = now
			local switch = false
			if best and best.char ~= old.char and now - Runtime.lockStart >= CONFIG.SwitchDelay then
				-- darurat: ada yang menempel dan jauh lebih dekat
				local emergency = best.dist <= CONFIG.DangerRange and dist - best.dist > 5
				-- musuh dengan prioritas lebih tinggi muncul (tidak berlaku untuk pilihanmu sendiri)
				local higher = old.char ~= Runtime.manualPick and getRank(best.name) < getRank(old.name)
				switch = emergency or higher
			end
			if not switch then
				best = { char = old.char, hum = old.hum, head = head, aimPos = aimPos, dist = dist, name = old.name }
			end
		elseif now - Runtime.seenAt < CONFIG.LostGrace and old.head.Parent and not isDown(old.char, old.hum)
			and (old.head.Position - myHrp.Position).Magnitude <= getRange(old.name) + CONFIG.StickyRangeBonus then
			-- ketutup sebentar: tetap di target yang sama
			local _, extra = getHead(old.char)
			old.aimPos = old.head.Position + (extra or Vector3.zero) + Vector3.new(0, CONFIG.HeadVerticalOffset, 0)
			best = old
		end
	end
	if best and (not old or old.char ~= best.char) then
		Runtime.seenAt = now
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
	Runtime.smoothBase = nil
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

	-- posisi badan diramal dari kecepatannya lalu dikoreksi pelan, supaya
	-- gerak patah-patah jadi mulus tapi tidak ketinggalan
	local rootPos = root.Position
	local smooth = Runtime.smoothBase
	if smooth and CONFIG.BaseSmooth > 0 and (smooth - rootPos).Magnitude < 4 then
		smooth = smooth + velocityOver(history, 0.15) * dt
		smooth = smooth:Lerp(rootPos, 1 - math.exp(-dt / CONFIG.BaseSmooth))
	else
		smooth = rootPos
	end
	Runtime.smoothBase = smooth
	local basePos = smooth + Runtime.headOffset

	local wanted = Vector3.zero
	if CONFIG.Prediction then
		local recent = velocityOver(history, 0.12)
		local longer = velocityOver(history, 0.3)
		if recent.Magnitude > CONFIG.MinPredictSpeed and target.dist >= CONFIG.MinLeadDistance then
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
	gui.DisplayOrder = 90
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
local COLOR_SEARCH = Color3.fromRGB(255, 35, 35)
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
		Size = UDim2.fromOffset(230, 64),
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
	local stab = text(12, 41, 206, 11, Enum.Font.GothamMedium)

	local barBack = new("Frame", {
		Position = UDim2.new(0, 12, 1, -5),
		Size = UDim2.new(1, -24, 0, 3),
		BackgroundColor3 = Color3.fromRGB(60, 65, 85),
		BorderSizePixel = 0,
	}, frame)
	local bar = new("Frame", { BorderSizePixel = 0, Size = UDim2.fromScale(0, 1) }, barBack)

	return { frame = frame, stroke = stroke, icon = icon, title = title,
		info = info, name = name, stab = stab, barBack = barBack, bar = bar }
end

local function findIgnored()
	local _, root = getMyChar()
	if not root then return nil end
	local name, best = nil, math.huge
	for hum, model in pairs(Runtime.npcs) do
		local part = model:FindFirstChild("HumanoidRootPart")
		if part and not isDown(model, hum) and not isValidTarget(model, hum)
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
		info = "V7.0"
	end

	p.stroke.Color = color
	p.icon.BackgroundColor3 = color
	p.title.TextColor3 = color
	p.title.Text = title
	p.name.Text = name
	p.info.Text = info
	if not CONFIG.Stabilizer then
		p.stab.Text = "Penyetabil: MATI"
		p.stab.TextColor3 = Color3.fromRGB(150, 155, 170)
	elseif target and Runtime.boost then
		p.stab.Text = "Penyetabil: CEPAT ⚡ · V7.0"
		p.stab.TextColor3 = Color3.fromRGB(255, 200, 60)
	else
		p.stab.Text = "Penyetabil: SIAP · V7.0"
		p.stab.TextColor3 = Color3.fromRGB(90, 230, 130)
	end
	p.barBack.Visible = health ~= nil
	p.bar.BackgroundColor3 = color
	p.bar.Size = UDim2.fromScale(health or 0, 1)
end

-- Panah merah di tepi layar: menunjuk penyerang yang tidak terlihat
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
	if CONFIG.ShowPanel then updatePanel(gui, target) end
	if CONFIG.ShowArrows then updateArrows(gui, cam) end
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
	Runtime.lastDesired = nil
	Runtime.aimDir = nil
	Runtime.boost = false
end

-- sudut dan sumbu putar dari arah a ke arah b
local function turnBetween(a, b)
	local axis = a:Cross(b)
	return math.atan2(axis.Magnitude, a:Dot(b)), axis
end

-- true kalau kamu atau target lagi bergerak cepat
local function updateStabilizer(wantedDir, dt)
	if not CONFIG.Stabilizer then return false end
	local _, root = getMyChar()
	if not root or dt <= 0 then return false end

	local flat = Vector3.new(1, 0, 1)
	local speed = (root.AssemblyLinearVelocity * flat).Magnitude
	local facing = root.CFrame.LookVector * flat
	local turnRate = 0
	if Runtime.lastFacing and facing.Magnitude > 0.05 then
		turnRate = math.deg((turnBetween(Runtime.lastFacing, facing.Unit))) / dt
	end
	Runtime.lastFacing = facing.Magnitude > 0.05 and facing.Unit or nil

	local targetRate = 0
	if Runtime.lastDesired then
		targetRate = math.deg((turnBetween(Runtime.lastDesired, wantedDir))) / dt
	end

	local now = os.clock()
	if speed >= CONFIG.StabSpeed
		or (speed > 6 and turnRate >= CONFIG.StabTurnDeg)
		or targetRate >= CONFIG.StabTargetDeg then
		Runtime.stabUntil = now + CONFIG.StabHold
	end
	return now < (Runtime.stabUntil or 0)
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

	for input in pairs(Runtime.dragging) do
		if input.UserInputState == Enum.UserInputState.End
			or input.UserInputState == Enum.UserInputState.Cancel then
			Runtime.dragging[input] = nil
			Runtime.lookTouches[input] = nil
		else
			Runtime.lastManualLookTime = os.clock()
		end
	end

	if os.clock() - Runtime.lastManualLookTime < CONFIG.ManualHold then
		Runtime.sweepSpeed = nil
		resetAim()
		if CONFIG.PickByLook then
			-- lepaskan kunci lama, nanti pilih ulang sesuai arah pandang
			Runtime.target = nil
			Runtime.manualPick = nil
			Runtime.choosing = true
		end
		return
	end

	local camPos = cam.CFrame.Position
	local turnSpeed = isAttacking(target.hum, target.dist)
		and CONFIG.AttackerTurnDegPerSec or CONFIG.MaxTurnDegPerSec

	-- target di samping/belakang: putar melingkar dulu, baru dihaluskan pegas
	local look = cam.CFrame.LookVector
	local wantedDir = (aimPos - camPos).Unit
	local angle = math.acos(math.clamp(look:Dot(wantedDir), -1, 1))
	if CONFIG.TurnToAttacker and angle > math.rad(50) then
		local axis = look:Cross(wantedDir)
		if axis.Magnitude < 0.001 then axis = Vector3.yAxis end
		local turn = math.min(angle, math.rad(turnSpeed) * dt)
		local newLook = CFrame.fromAxisAngle(axis.Unit, turn):VectorToWorldSpace(look)
		cam.CFrame = CFrame.lookAt(camPos, camPos + newLook, Vector3.yAxis)
		resetAim()
		Runtime.sweepSpeed = math.rad(turnSpeed)
		return
	end

	-- arah bidik disimpan sendiri, jadi tetap sampai ke kepala walau game
	-- mengembalikan kameranya setiap frame
	local current = Runtime.aimDir or cam.CFrame.LookVector
	local now = os.clock()

	local boost = updateStabilizer(wantedDir, dt)
	Runtime.boost = boost
	if boost then turnSpeed = math.max(turnSpeed, CONFIG.StabTurnSpeed) end

	-- 1) ikut gerak target: kamera digeser sebanyak target bergeser
	if Runtime.aimChar == target.char and Runtime.lastDesired then
		local moved, axis = turnBetween(Runtime.lastDesired, wantedDir)
		-- lompatan besar (teleport / kamera tersentak) tidak diikuti mentah-mentah
		if moved < math.rad(boost and 12 or 3) and axis.Magnitude > 1e-7 then
			current = CFrame.fromAxisAngle(axis.Unit, moved * CONFIG.FollowStrength)
				:VectorToWorldSpace(current)
		end
	end
	Runtime.aimChar = target.char
	Runtime.lastDesired = wantedDir

	-- 2) sisa selisih dikejar halus, tanpa pernah kelewatan (tidak bisa mantul)
	local _, smoothTime = getProfile(target.name)
	if target.dist <= CONFIG.CloseRange then smoothTime = CONFIG.CloseSmooth end
	-- awal lock dibuat lebih lembut supaya tidak menyentak
	smoothTime = smoothTime + 0.08 * math.max(0, 1 - (now - Runtime.lockStart) / 0.25)

	if boost then smoothTime = math.min(smoothTime, CONFIG.StabSmooth) end

	-- kiri-kanan dan atas-bawah diputar bersamaan, lewat jalan terpendek
	local yaw = math.atan2(-current.X, -current.Z)
	local pitch = math.asin(math.clamp(current.Y, -1, 1))
	local yawLeft = math.atan2(-wantedDir.X, -wantedDir.Z) - yaw
	yawLeft = (yawLeft + math.pi) % (2 * math.pi) - math.pi
	local pitchLeft = math.asin(math.clamp(wantedDir.Y, -1, 1)) - pitch

	local left = math.sqrt(yawLeft * yawLeft + pitchLeft * pitchLeft)
	if left > 1e-6 then
		local turn = math.min(left * (1 - math.exp(-dt / smoothTime)), math.rad(turnSpeed) * dt)
		yaw = yaw + yawLeft * turn / left
		pitch = pitch + pitchLeft * turn / left
		current = Vector3.new(-math.sin(yaw) * math.cos(pitch), math.sin(pitch),
			-math.cos(yaw) * math.cos(pitch))
	end
	-- sudah hampir pas: tempel tepat di kepala
	if turnBetween(current, wantedDir) < math.rad(boost and CONFIG.SnapDegrees * 2 or CONFIG.SnapDegrees) then
		current = wantedDir
	end
	Runtime.aimDir = current

	cam.CFrame = CFrame.lookAt(camPos, camPos + current, Vector3.yAxis)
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
	Runtime.dragging = {}
	table.insert(Runtime.conns, UIS.InputBegan:Connect(function(input, processed)
		local cam = workspace.CurrentCamera
		if not cam or processed or input.UserInputType ~= Enum.UserInputType.Touch then return end
		if input.Position.X >= cam.ViewportSize.X * 0.4 then
			Runtime.lookTouches[input] = { start = input.Position }
		end
	end))
	table.insert(Runtime.conns, UIS.InputEnded:Connect(function(input)
		Runtime.lookTouches[input] = nil
		Runtime.dragging[input] = nil
	end))
	table.insert(Runtime.conns, UIS.InputChanged:Connect(function(input)
		local isSwipe = Runtime.lookTouches[input]
		local isMouse = input.UserInputType == Enum.UserInputType.MouseMovement
		-- geseran pelan juga dihitung: total jarak dari titik sentuh awal
		if isSwipe and (input.Position - isSwipe.start).Magnitude > CONFIG.DragPixels then
			Runtime.dragging[input] = true
			Runtime.lastManualLookTime = os.clock()
		end
		if isMouse and (math.abs(input.Delta.X) > 2.5 or math.abs(input.Delta.Y) > 2.5) then
			Runtime.lastManualLookTime = os.clock()
		end
	end))

	RunService:BindToRenderStep(Runtime.renderBindName, Enum.RenderPriority.Last.Value, safeAimStep)
	RunService:BindToRenderStep(Runtime.dotBindName, Enum.RenderPriority.Last.Value + 2, safeDotStep)

	if DRX.Notify then DRX.Notify("🎯 Aimlock V7.0 ON") end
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

print("[DRX][aimlock] features/aimlock.lua V7.0 loaded.")

-- ═══════════════════════════════════════════════════════
-- MODE SURVIVALIST (digabung, tidak perlu file terpisah)
-- ═══════════════════════════════════════════════════════
;(function()
--========================================================
-- features/survival.lua | DRX HUB | Fitur: Survivalist
-- 1. Indikator HP   2. Pesan HP kritis (tanpa kedip)
-- 3. Pengingat heal 4. Panah musuh (cuma belakang & dekat)
--========================================================

local Players    = game:GetService("Players")
local RunService = game:GetService("RunService")

local DRX = _G.DRX or {}
_G.DRX = DRX

-- matikan versi lama kalau script dijalankan ulang
if DRX.SurvivalStop then pcall(DRX.SurvivalStop) end

local Player = DRX.Player or Players.LocalPlayer
local PlayerGui = Player:WaitForChild("PlayerGui")

DRX.ToggleHandlers = DRX.ToggleHandlers or {}
DRX.ToggleState    = DRX.ToggleState or {}

local CONFIG = {
	CriticalHP  = 0.20,  -- pesan kritis di bawah 20%
	HealHP      = 0.50,  -- pengingat heal di bawah 50%
	HealEvery   = 25,    -- jeda pengingat heal (detik)
	ArrowRange  = 20,    -- panah cuma untuk musuh sedekat ini (stud)
	ArrowRadius = 0.30,  -- jarak panah dari tengah layar
	Ignore      = { "horse", "unicorn" },
}

local gui, hpLabel, message, arrow
local conns, enemies = {}, {}
local running = false
local lastHeal, healUntil = 0, 0

local function make(class, props, parent)
	local obj = Instance.new(class)
	for k, v in pairs(props) do obj[k] = v end
	obj.Parent = parent
	return obj
end

local function textBox(y, width, height, size)
	local label = make("TextLabel", {
		AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, y),
		Size = UDim2.fromOffset(width, height), TextSize = size,
		Font = Enum.Font.GothamBold, TextColor3 = Color3.new(1, 1, 1),
		BackgroundColor3 = Color3.fromRGB(15, 18, 28), BackgroundTransparency = 0.35,
		BorderSizePixel = 0,
	}, gui)
	make("UICorner", { CornerRadius = UDim.new(0, 8) }, label)
	return label
end

local function buildGui()
	gui = make("ScreenGui", {
		Name = "DRX_SURVIVAL", ResetOnSpawn = false,
		IgnoreGuiInset = true, DisplayOrder = 50,
	}, PlayerGui)
	hpLabel = textBox(52, 130, 26, 14)
	message = textBox(84, 200, 40, 12)
	message.TextWrapped = true
	message.Visible = false
	arrow = make("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(26, 26),
		BackgroundTransparency = 1, Text = "▲", TextSize = 22,
		Font = Enum.Font.GothamBold, TextColor3 = Color3.fromRGB(255, 80, 80),
		TextTransparency = 0.35, Visible = false,
	}, gui)
end

-- daftar NPC disimpan, supaya tidak menyisir workspace tiap frame
local function track(obj)
	if obj:IsA("Humanoid") then enemies[obj] = true end
end

local function ignored(name)
	name = string.lower(name)
	for _, word in ipairs(CONFIG.Ignore) do
		if string.find(name, word, 1, true) then return true end
	end
	return false
end

local function nearestBehind(root, cam)
	local best, bestDist = nil, CONFIG.ArrowRange
	local look = cam.CFrame.LookVector * Vector3.new(1, 0, 1)
	for hum in pairs(enemies) do
		local model = hum.Parent
		if not model or not hum:IsDescendantOf(workspace) then
			enemies[hum] = nil
		elseif hum.Health > 0 and not Players:GetPlayerFromCharacter(model)
			and not ignored(model.Name) then
			local part = model:FindFirstChild("HumanoidRootPart") or model:FindFirstChild("Head")
			if part then
				local offset = part.Position - root.Position
				local flat = offset * Vector3.new(1, 0, 1)
				if offset.Magnitude < bestDist and flat:Dot(look) < 0 then
					best, bestDist = part, offset.Magnitude
				end
			end
		end
	end
	return best
end

local function step()
	local char = Player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local cam = workspace.CurrentCamera
	if not (hum and root and cam) or hum.Health <= 0 then
		hpLabel.Visible, message.Visible, arrow.Visible = false, false, false
		return
	end

	-- 1. indikator HP
	local ratio = hum.Health / math.max(hum.MaxHealth, 1)
	hpLabel.Visible = true
	hpLabel.Text = string.format("HP %d%%", math.floor(ratio * 100 + 0.5))
	hpLabel.TextColor3 = ratio <= CONFIG.CriticalHP and Color3.fromRGB(255, 80, 80)
		or ratio <= CONFIG.HealHP and Color3.fromRGB(255, 190, 60)
		or Color3.fromRGB(90, 230, 130)

	-- 2 & 3. pesan kritis / pengingat heal
	local now = os.clock()
	if ratio <= CONFIG.CriticalHP then
		message.Text = "⚠️ HP KRITIS, mundur!"
		message.Visible = true
	else
		if ratio <= CONFIG.HealHP and now - lastHeal >= CONFIG.HealEvery then
			lastHeal, healUntil = now, now + 4
		end
		message.Text = "🩹 Jangan lupa heal kalau sudah aman"
		message.Visible = ratio <= CONFIG.HealHP and now < healUntil
	end

	-- 4. panah musuh dari belakang
	local part = nearestBehind(root, cam)
	if part then
		local rel = cam.CFrame:PointToObjectSpace(part.Position)
		local dir = Vector2.new(rel.X, math.max(rel.Z, 0.1))
		dir = dir.Unit
		local radius = gui.AbsoluteSize.Y * CONFIG.ArrowRadius
		local center = gui.AbsoluteSize / 2
		arrow.Position = UDim2.fromOffset(center.X + dir.X * radius, center.Y + dir.Y * radius)
		arrow.Rotation = math.deg(math.atan2(dir.X, -dir.Y))
		arrow.Visible = true
	else
		arrow.Visible = false
	end
end

local function disable()
	running = false
	DRX.ToggleState.Survival = false
	for _, c in ipairs(conns) do c:Disconnect() end
	conns, enemies = {}, {}
	if gui then gui:Destroy() gui = nil end
	return true
end

local function enable()
	if running then return true end
	running = true
	DRX.ToggleState.Survival = true
	lastHeal, healUntil = 0, 0
	buildGui()
	for _, obj in ipairs(workspace:GetDescendants()) do track(obj) end
	table.insert(conns, workspace.DescendantAdded:Connect(track))
	table.insert(conns, RunService.RenderStepped:Connect(function()
		local ok, err = pcall(step)
		if not ok then
			warn("[DRX][survival] " .. tostring(err))
			disable()
		end
	end))
	return true
end

DRX.SurvivalStop = disable

DRX.ToggleHandlers.Survival = function(state)
	if state then return enable() else return disable() end
end

local function register()
	DRX.RegisterFeature("Survival", {
		ToggleKey = "Survival",
		Activate = enable,
		Deactivate = disable,
	})
end

if DRX.RegisterFeature then
	register()
else
	-- dijalankan sebelum core.lua: daftar begitu core siap
	task.spawn(function()
		while not DRX.RegisterFeature do task.wait(0.5) end
		register()
	end)
end

local prevCleanup = DRX.CleanupBackend
DRX.CleanupBackend = function()
	if prevCleanup then pcall(prevCleanup) end
	disable()
end

print("[DRX] Modul Survivalist dimuat.")
end)()
