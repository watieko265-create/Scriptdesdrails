--========================================================
-- features/dupe.lua | DRX HUB V6.5
-- Fitur: ESP + Bring Item (datangi, masuk kantong, pulang)
-- Dipanggil via DRX.SpawnItemSmart(nama, jumlah)
--========================================================

local DRX = _G.DRX
if not DRX then
	warn("[DRX][dupe] core.lua belum di-load.")
	return
end

local CONFIG = {
	DefaultCount = 10,
	MaxCount     = 20,
	SackSize     = 10,
	FlySpeed     = 90,   -- kecepatan saat menggeser item / batas terendah
	TravelSpeed  = 220,  -- kecepatan perjalanan jauh (turun sendiri kalau ditarik server)
	SearchSpeed  = 28,   -- kecepatan halus saat dekat item / di dalam bangunan
	NearDistance = 25,   -- jarak mulai melambat (stud)
	Refresh      = 1,    -- ESP diperbarui tiap sekian detik

	ItemFolders  = { "ObjectModels", "RuntimeItems" }, -- folder item (kalau tidak ada, cari di semua)
	MaxItemSize  = 15,   -- lebih besar dari ini dianggap bangunan, bukan item
	SettleTime   = 0.35, -- diam sebentar setelah sampai, supaya server tahu posisimu
	StoreTimeout = 1.5,  -- batas tunggu item masuk kantong
	MaxTries     = 2,    -- percobaan per item sebelum dilewati
	HomeRadius   = 15,   -- item sedekat ini dari base dianggap sudah di base

	-- Mode sisir: keliling kalau item di sekitar sudah habis
	Sweep        = true,
	SweepMax     = 5000, -- jarak terjauh ke depan dari base (stud)
	Forward      = Vector3.new(0, 0, -1), -- arah depan rel; kalau terbalik ganti jadi (0, 0, 1)
	UseSack      = false, -- true = coba kantong dulu sebelum geser
	SweepWait    = 0.3,  -- tunggu game memuat bangunan (detik)
	MinHealth    = 0.5,  -- darah di bawah setengah = berhenti dan pulang
	BuildingFolders = { "TownBuildings", "Towns", "RandomBuildings" },
}

local ItemKeys = {
	["coal"]           = { "coal" },
	["bandage"]        = { "bandage" },
	["snake oil"]      = { "snake_oil" },
	["revolver"]       = { "revolver" },
	["shotgun"]        = { "shotgun" },
	["rifle"]          = { "rifle" },
	["revolver ammo"]  = { "ammo_light" },
	["shotgun shells"] = { "ammo_shells" },
	["rifle ammo"]     = { "ammo_medium" },
	["molotov"]        = { "molotov" },
	["dynamite"]       = { "dynamite" },
	["gold bar"]       = { "gold_bar" },
}
local GUNS = { ["revolver"] = true, ["shotgun"] = true, ["rifle"] = true }

-- nama yang mengandung kata ini adalah bangunan/pajangan, bukan item
local NOT_ITEMS = { "mine", "storage", "house", "shop", "building", "station", "sign" }

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local busy, cancel = false, false
local espName = nil
local markers = {}   -- [barang] = { gui, label, highlight }

-- Perintah geser ada di modul game (sudah diuji lewat tes.lua)
local Remotes
local function loadRemotes()
	if Remotes then return true end
	local ok, result = pcall(function()
		return require(game:GetService("ReplicatedStorage").Shared.Universe.Remotes)
	end)
	if ok and result and result.StartDrag and result.StopDrag then
		Remotes = result
		return true
	end
	warn("[DRX][dupe] Remotes gagal: " .. tostring(result))
	DRX.Notify("⚠️ Perintah geser tidak bisa dimuat")
	return false
end

local function matches(obj, name)
	local low = string.lower(obj.Name)
	if low:find("bond", 1, true) then return false end
	for _, word in ipairs(NOT_ITEMS) do
		if low:find(word, 1, true) then return false end
	end
	if GUNS[name] and (low:find("ammo", 1, true) or low:find("shell", 1, true)) then
		return false
	end
	for _, key in ipairs(ItemKeys[name] or { name }) do
		if low:find(key, 1, true) then return true end
	end
	return false
end

-- ═══════════ NAMA DARI MENU ═══════════
-- menu memakai nama Indonesia, model di game memakai nama Inggris
local function resolveName(text)
	local low = string.lower(text)
	if ItemKeys[low] then return low end
	local function has(...)
		for _, word in ipairs({ ... }) do
			if low:find(word, 1, true) then return true end
		end
		return false
	end

	-- amunisi dicek dulu supaya tidak tertukar dengan senjatanya
	if has("peluru", "amunisi", "ammo", "shell") then
		if has("shotgun", "tabur") then return "shotgun shells" end
		if has("rifle", "senapan") then return "rifle ammo" end
		return "revolver ammo"
	end
	if has("batu bara", "batubara", "coal") then return "coal" end
	if has("perban") then return "bandage" end
	if has("minyak ular") then return "snake oil" end
	if has("revolver") then return "revolver" end
	if has("shotgun", "tabur") then return "shotgun" end
	if has("rifle", "senapan") then return "rifle" end
	if has("molotov") then return "molotov" end
	if has("dinamit", "dynamite") then return "dynamite" end
	if has("emas") then return "gold bar" end
	return low
end

-- kalau tidak ketemu: tampilkan nama yang benar-benar ada di folder item
local function reportNames(label)
	local lines = { "DICARI: " .. label }
	for _, folderName in ipairs(CONFIG.ItemFolders) do
		local folder = workspace:FindFirstChild(folderName)
		local seen, names = {}, {}
		for _, obj in ipairs(folder and folder:GetChildren() or {}) do
			if not seen[obj.Name] then
				seen[obj.Name] = true
				table.insert(names, obj.Name)
			end
		end
		table.insert(lines, "FOLDER " .. folderName .. ": "
			.. (folder and (#names > 0 and table.concat(names, ", ") or "kosong") or "tidak ada"))
	end
	local text = table.concat(lines, "\n")
	print(text)
	if typeof(setclipboard) == "function" then pcall(setclipboard, text) end
end

-- ═══════════ PENCARIAN ═══════════
local function getPos(obj)
	if obj:IsA("BasePart") then return obj.Position end
	if obj:IsA("Model") then return obj:GetPivot().Position end
	return nil
end

local function ownedBySomeone(obj)
	for _, player in ipairs(Players:GetPlayers()) do
		if player.Character and obj:IsDescendantOf(player.Character) then return true end
	end
	return false
end

-- item asli: ada bendanya, ukurannya kecil, dan tidak sedang dipegang NPC
local function isRealItem(obj)
	if obj:IsA("BasePart") then
		local size = obj.Size
		if math.max(size.X, size.Y, size.Z) > CONFIG.MaxItemSize then return false end
	else
		if not obj:FindFirstChildWhichIsA("BasePart", true) then return false end
		local size = obj:GetExtentsSize()
		if math.max(size.X, size.Y, size.Z) > CONFIG.MaxItemSize then return false end
	end
	local model = obj:FindFirstAncestorOfClass("Model")
	while model and model ~= workspace do
		if model:FindFirstChildOfClass("Humanoid") then return false end
		model = model:FindFirstAncestorOfClass("Model")
	end
	return true
end

local function itemSources()
	local sources = {}
	for _, folderName in ipairs(CONFIG.ItemFolders) do
		local folder = workspace:FindFirstChild(folderName)
		if folder then table.insert(sources, folder) end
	end
	if #sources == 0 then sources[1] = workspace end
	return sources
end

local function findItems(name)
	local list = {}
	for _, source in ipairs(itemSources()) do
		for _, obj in ipairs(source:GetDescendants()) do
			if (obj:IsA("Model") or obj:IsA("BasePart"))
				and matches(obj, name)
				and not (obj.Parent ~= source and matches(obj.Parent, name))
				and not ownedBySomeone(obj)
				and isRealItem(obj) then
				table.insert(list, obj)
			end
		end
	end
	return list
end

-- ═══════════ ESP ═══════════
local function removeMarker(obj)
	local m = markers[obj]
	if m then
		m.gui:Destroy()
		if m.highlight then m.highlight:Destroy() end
		markers[obj] = nil
	end
end

local function clearESP()
	espName = nil
	for obj in pairs(markers) do removeMarker(obj) end
end

local function updateESP()
	if not espName then return end
	local _, hrp = DRX.GetChar()
	local alive, total = {}, 0
	for _, obj in ipairs(findItems(espName)) do
		local pos = getPos(obj)
		local part = obj:IsA("BasePart") and obj or obj:FindFirstChildWhichIsA("BasePart", true)
		if pos and part then
			alive[obj] = true
			total = total + 1
			local m = markers[obj]
			if not m then
				local gui = Instance.new("BillboardGui")
				gui.Name = "DRX_ESP"
				gui.AlwaysOnTop = true
				gui.Size = UDim2.fromOffset(120, 24)
				gui.StudsOffset = Vector3.new(0, 2, 0)
				gui.Adornee = part
				gui.Parent = DRX.PlayerGui
				local label = Instance.new("TextLabel")
				label.Size = UDim2.fromScale(1, 1)
				label.BackgroundTransparency = 1
				label.Font = Enum.Font.GothamBold
				label.TextSize = 13
				label.TextColor3 = Color3.fromRGB(255, 220, 60)
				label.TextStrokeTransparency = 0
				label.Parent = gui
				local highlight
				if total <= 20 then
					highlight = Instance.new("Highlight")
					highlight.FillColor = Color3.fromRGB(255, 220, 60)
					highlight.FillTransparency = 0.5
					highlight.Adornee = obj
					highlight.Parent = DRX.PlayerGui
				end
				m = { gui = gui, label = label, highlight = highlight }
				markers[obj] = m
			end
			m.gui.Adornee = part
			local dist = hrp and math.floor((pos - hrp.Position).Magnitude) or 0
			m.label.Text = "◆ " .. obj.Name .. " [" .. dist .. "]"
		end
	end
	for obj in pairs(markers) do
		if not alive[obj] then removeMarker(obj) end
	end
end

local function startESP(name)
	clearESP()
	espName = name
	task.spawn(function()
		while espName == name do
			pcall(updateESP)
			task.wait(CONFIG.Refresh)
		end
	end)
end

DRX.StartItemESP = function(displayName) startESP(resolveName(tostring(displayName))) end
DRX.ClearItemESP = clearESP

-- ═══════════ GERAK HALUS ═══════════
-- position: Vector3, atau fungsi yang mengembalikan Vector3 (base yang bergerak)
-- carry: barang yang ikut dibawa (opsional)
local travelSpeed = CONFIG.TravelSpeed

local function flyTo(position, carry, gentle, stopCheck)
	local _, hrp = DRX.GetChar()
	if not hrp then return false end
	hrp.Anchored = true
	local lastSet
	local nextCheck = 0
	while not cancel do
		local dt = RunService.Heartbeat:Wait()
		-- cek sambil terbang, berhenti begitu ketemu
		if stopCheck and os.clock() >= nextCheck then
			nextCheck = os.clock() + 0.2
			if stopCheck() then return true end
		end
		local _, root, hum = DRX.GetChar()
		if not root or not hum or hum.Health <= 0 then return false end
		local goal = type(position) == "function" and position() or position
		local offset = goal - root.Position
		-- posisi berubah sendiri = ditarik server, jadi pelankan
		if lastSet and (root.Position - lastSet).Magnitude > 15 and travelSpeed > CONFIG.FlySpeed then
			travelSpeed = math.max(CONFIG.FlySpeed, travelSpeed * 0.7)
			DRX.Notify("Ditarik server, kecepatan jadi " .. math.floor(travelSpeed))
		end
		-- jauh = cepat, dekat atau di dalam bangunan = halus
		local speed = travelSpeed
		if carry then
			speed = CONFIG.FlySpeed
		elseif gentle then
			speed = CONFIG.SearchSpeed
		elseif offset.Magnitude < CONFIG.NearDistance then
			speed = CONFIG.SearchSpeed + (travelSpeed - CONFIG.SearchSpeed) * (offset.Magnitude / CONFIG.NearDistance)
		end
		local step = speed * dt
		local nextPos = offset.Magnitude <= step and goal or root.Position + offset.Unit * step
		local flat = Vector3.new(offset.X, 0, offset.Z)
		if flat.Magnitude > 0.5 then
			root.CFrame = CFrame.lookAt(nextPos, nextPos + flat)
		else
			root.CFrame = CFrame.new(nextPos) * root.CFrame.Rotation
		end
		lastSet = nextPos
		if carry and carry.Parent then
			carry:PivotTo(root.CFrame * CFrame.new(0, 0, -4))
		end
		if nextPos == goal then return true end
	end
	return false
end

local function release()
	local _, hrp = DRX.GetChar()
	if hrp then hrp.Anchored = false end
end

-- ═══════════ KANTONG ═══════════
local function getSack()
	local char, _, hum = DRX.GetChar()
	if not char or not hum then return nil end
	for _, place in ipairs({ char, DRX.Player:FindFirstChild("Backpack") }) do
		for _, tool in ipairs(place:GetChildren()) do
			local low = string.lower(tool.Name)
			if tool:IsA("Tool") and (low:find("sack", 1, true) or low:find("kantong", 1, true)) then
				if tool.Parent ~= char then
					hum:EquipTool(tool)
					task.wait(0.4)
				end
				return tool
			end
		end
	end
	return nil
end

local function getRemote(name)
	local folder = game:GetService("ReplicatedStorage"):FindFirstChild("Remotes")
	return folder and folder:FindFirstChild(name)
end

local function storeItem(obj)
	local remote = getRemote("StoreItem")
	local before = getPos(obj)
	if not remote or not before or not getSack() then return false end
	local parent = obj.Parent
	remote:FireServer(obj)
	local started = os.clock()
	repeat
		task.wait(0.1)
		if obj.Parent ~= parent then return true end
		local now = getPos(obj)
		if now and (now - before).Magnitude > 50 then return true end
	until os.clock() - started >= CONFIG.StoreTimeout
	return false
end

-- ═══════════ BASE ═══════════
-- base diikat ke lantai yang diinjak, jadi ikut bergerak kalau itu kereta
local function makeHome(hrp)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { DRX.Player.Character }
	local hit = workspace:Raycast(hrp.Position, Vector3.new(0, -12, 0), params)
	local floor = hit and hit.Instance:IsA("BasePart") and hit.Instance or nil
	local start = hrp.CFrame
	local offset = floor and floor.CFrame:ToObjectSpace(start)

	return function()
		if floor and floor.Parent then return (floor.CFrame * offset).Position end
		return start.Position
	end
end

local function nearest(name, tried, home)
	local _, hrp = DRX.GetChar()
	if not hrp then return nil end
	local best, bestDist
	for _, obj in ipairs(findItems(name)) do
		local pos = getPos(obj)
		if pos and (tried[obj] or 0) < CONFIG.MaxTries and (pos - home()).Magnitude > CONFIG.HomeRadius then
			local d = (pos - hrp.Position).Magnitude
			if not bestDist or d < bestDist then best, bestDist = obj, d end
		end
	end
	return best
end

-- ═══════════ MODE SISIR ═══════════
local function healthy()
	local _, _, hum = DRX.GetChar()
	return hum ~= nil and hum.Health > hum.MaxHealth * CONFIG.MinHealth
end

-- minta game memuat area tanpa membuat karakter berhenti
local function preload(position)
	task.spawn(function()
		pcall(function() DRX.Player:RequestStreamAroundAsync(position, 3) end)
	end)
end

local function visit(position)
	preload(position)
	if cancel or not flyTo(position) then return false end
	task.wait(CONFIG.SweepWait)
	return true
end

-- bangunan termuat yang belum dikunjungi, mulai dari yang terdekat
local function nextBuilding(visited, home)
	local _, hrp = DRX.GetChar()
	if not hrp then return nil end
	local best, bestDist
	for _, folderName in ipairs(CONFIG.BuildingFolders) do
		local folder = workspace:FindFirstChild(folderName)
		for _, building in ipairs(folder and folder:GetChildren() or {}) do
			local pos = not visited[building] and getPos(building)
			-- hanya bangunan di depan base
			local ahead = pos and (pos - home()):Dot(CONFIG.Forward)
			if pos and ahead > -100 and ahead <= CONFIG.SweepMax then
				local d = (pos - hrp.Position).Magnitude
				if not bestDist or d < bestDist then best, bestDist = building, d end
			end
		end
	end
	return best
end

-- titik-titik di dalam bangunan: tengah, empat sudut, lalu lantai atas
local function searchPoints(building)
	if not building:IsA("Model") then
		local pos = getPos(building)
		return pos and { pos + Vector3.new(0, 4, 0) } or {}
	end
	local cf, size = building:GetBoundingBox()
	local x, z = math.min(size.X * 0.3, 30), math.min(size.Z * 0.3, 30)
	local floor = -size.Y / 2 + 5
	local heights = { floor }
	if size.Y > 22 then table.insert(heights, floor + 12) end

	local points = {}
	for _, y in ipairs(heights) do
		for _, spot in ipairs({ { 0, 0 }, { -x, -z }, { x, -z }, { x, z }, { -x, z } }) do
			table.insert(points, (cf * CFrame.new(spot[1], y, spot[2])).Position)
		end
	end
	return points
end

-- keliling sampai ada item baru; false kalau semua sudah disisir
local function explore(name, tried, home, sweep)
	while not cancel do
		if not healthy() then
			DRX.Notify("Darah rendah, sisir dihentikan")
			return false
		end

		local building = nextBuilding(sweep.visited, home)
		if building then
			local points = searchPoints(building)
			local index = sweep.progress[building] or 0
			if index == 0 then
				-- menuju bangunan dengan cepat
				if points[1] and not visit(points[1]) then return false end
				index = 1
			end
			-- menyisir ruangan dengan halus, berhenti begitu ada item
			while index < #points and not cancel and healthy() and not nearest(name, tried, home) do
				index = index + 1
				if not flyTo(points[index], nil, true) then return false end
				task.wait(0.25)
			end
			sweep.progress[building] = index
			if index >= #points then sweep.visited[building] = true end
		else
			-- tidak ada bangunan baru: terbang terus ke depan tanpa jeda
			local _, hrp = DRX.GetChar()
			if not hrp then return false end
			local ahead = (hrp.Position - home()):Dot(CONFIG.Forward)
			if ahead >= CONFIG.SweepMax - 1 then return false end

			DRX.Notify("Mencari bangunan di depan...")
			local goal = home() + CONFIG.Forward * CONFIG.SweepMax + Vector3.new(0, 15, 0)
			local lastLoad = 0
			local arrived = flyTo(goal, nil, false, function()
				local _, root = DRX.GetChar()
				if root and os.clock() - lastLoad >= 1 then
					lastLoad = os.clock()
					preload(root.Position + CONFIG.Forward * 400)
				end
				return not healthy() or nearest(name, tried, home) ~= nil
					or nextBuilding(sweep.visited, home) ~= nil
			end)
			if not arrived then return false end
		end

		if nearest(name, tried, home) then return true end
	end
	return false
end

-- ═══════════ ALUR BRING ═══════════
local function describe(obj)
	local part = obj:IsA("BasePart") and obj or obj:FindFirstChildWhichIsA("BasePart", true)
	local root = part and part.AssemblyRootPart
	return obj:GetFullName() .. " anchored=" .. tostring(part and part.Anchored)
		.. " root=" .. (root and root:GetFullName() or "-")
end

local function run(name, label, count, home)
	travelSpeed = CONFIG.TravelSpeed
	local tried, stored, done = {}, 0, 0
	local report = {}
	if CONFIG.UseSack and not getRemote("StoreItem") then table.insert(report, "remote StoreItem tidak ada") end
	local sack = CONFIG.UseSack and getSack() or nil
	if CONFIG.UseSack and not sack then
		DRX.Notify("Kantong tidak ketemu, barang digeser satu per satu")
	end

	local function unload()
		if stored == 0 then return end
		DRX.Notify("Pulang, menjatuhkan " .. stored .. " " .. label)
		if not flyTo(home) then return end
		release()
		local remote = getRemote("DropItem")
		if remote and getSack() then
			for _ = 1, stored do
				remote:FireServer()
				task.wait(0.5)
			end
		end
		stored = 0
	end

	local sweep = { visited = {}, progress = {} }
	local storeFails = 0

	while done < count and not cancel do
		local obj = nearest(name, tried, home)
		if not obj then
			if not CONFIG.Sweep or not explore(name, tried, home, sweep) then break end
			obj = nearest(name, tried, home)
		end
		if not obj then break end
		tried[obj] = (tried[obj] or 0) + 1

		local pos = getPos(obj)
		-- percobaan kedua mendekat dari sisi lain
		local side = tried[obj] == 1 and Vector3.new(0, 2, 3) or Vector3.new(0, 4, -3)
		if not flyTo(pos + side) then break end
		task.wait(CONFIG.SettleTime)
		local cam = workspace.CurrentCamera
		if cam then cam.CFrame = CFrame.lookAt(cam.CFrame.Position, pos) end

		if not obj.Parent or not isRealItem(obj) then
			table.insert(report, label .. " sudah tidak ada saat didatangi")
		else
			local ok = sack and storeItem(obj)
			-- kantong mungkin penuh: pulang kosongkan dulu, item ini dicoba lagi
			if sack and not ok and stored > 0 then
				tried[obj] = tried[obj] - 1
				unload()
			else
				if ok then
					stored = stored + 1
					storeFails = 0
				else
					-- kantong dua kali gagal: langsung pakai geser saja
					storeFails = storeFails + 1
					if storeFails >= 2 then sack = nil end
					if CONFIG.UseSack then
						table.insert(report, "gagal kantong: " .. (obj.Parent and describe(obj) or "hilang"))
					end
					-- cadangan: geser pulang (sudah terbukti lewat tes)
					if obj.Parent then
						Remotes.StartDrag:FireServer(obj)
						task.wait(0.4)
						local arrived = flyTo(home, obj)
						Remotes.StopDrag:FireServer()
						-- tunggu server: kalau ditolak, item kembali ke tempat lama
						task.wait(1.2)
						ok = arrived and obj.Parent ~= nil and (getPos(obj) - home()).Magnitude < 20
						if not ok then table.insert(report, "gagal geser: " .. obj.Name) end
					end
				end
				if ok then
					done = done + 1
					DRX.Notify(string.format("📦 %s %d/%d", label, done, count))
				end
				if stored >= CONFIG.SackSize then unload() end
			end
		end
	end

	unload()

	if #report > 0 then
		local text = "LAPORAN BRING\n" .. table.concat(report, "\n")
		print(text)
		if typeof(setclipboard) == "function" then pcall(setclipboard, text) end
	end
	return done
end

function DRX.SpawnItemSmart(displayName, count)
	local name = resolveName(tostring(displayName or ""))
	count = math.clamp(math.floor(tonumber(count) or CONFIG.DefaultCount), 1, CONFIG.MaxCount)

	if busy then
		cancel = true
		clearESP()
		DRX.Notify("Berhenti...")
		return 0, 0, 0
	end

	local _, hrp = DRX.GetChar()
	if name == "" or not hrp then return 0, 0, 0 end
	if name:find("bond", 1, true) then
		DRX.Notify("Bond tidak didukung")
		return 0, 0, 0
	end

	startESP(name)
	local found = #findItems(name)
	if found == 0 and not CONFIG.Sweep then
		reportNames(name)
		DRX.Notify("ESP aktif. " .. displayName .. " belum terlihat, dekati bangunannya")
		return 0, 0, 0
	end
	if not loadRemotes() then return 0, 0, 0 end

	busy, cancel = true, false
	local home = makeHome(hrp)
	DRX.Notify("ESP: " .. found .. " " .. displayName .. " terlihat")
	task.spawn(function()
		local ok, result = pcall(run, name, displayName, count, home)
		-- pulang dengan halus, juga saat dibatalkan
		cancel = false
		pcall(flyTo, home)
		release()
		busy = false
		if ok then
			DRX.Notify(string.format("Selesai: %d %s", result, displayName))
		else
			warn("[DRX][dupe] " .. tostring(result))
			DRX.Notify("⚠️ Error, cek console")
		end
	end)

	return 0, math.min(found, count), 0
end

DRX.SpawnPhysicalItem = DRX.SpawnItemSmart

print("[DRX][dupe] features/dupe.lua V6.5 loaded.")
task.delay(3, function() DRX.Notify("📦 Bring V6.5 siap") end)
