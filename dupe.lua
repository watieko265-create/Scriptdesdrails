--========================================================
-- features/dupe.lua | DRX HUB V5.8
-- Fitur: Bring Item ASLI (memindahkan barang yang ada di map)
-- Dipanggil via DRX.SpawnItemSmart(nama, jumlah)
--========================================================

local DRX = _G.DRX
if not DRX then
	warn("[DRX][dupe] core.lua belum di-load.")
	return
end

local CONFIG = {
	DefaultCount = 10,
	SackSize     = 10,    -- isi kantong penuh
	MaxCount     = 20,
	MaxDistance  = 5000,  -- jarak barang terjauh yang diambil (stud)
	SkipNearby   = -1,    -- jangan lewati barang yang dekat karakter
	DragDelay    = 0.3,   -- naikkan kalau barang sering tertinggal

	-- Sisir seluruh map (Dead Rails memanjang di sumbu Z)
	RouteStartZ  = 30000,
	RouteEndZ    = -49000,
	RouteStep    = 700,                  -- jarak antar titik
	SideOffsets  = { 0, -450, 450 },     -- kiri-kanan rel: rumah & bangunan
	SweepHeight  = 60,
	LoadWait     = 0.35,                 -- tunggu di titik sisir (makin kecil makin cepat)
	BuildingWait = 0.6,                  -- tunggu di dalam bangunan

	BuildingKeywords = {
		"house", "store", "shop", "town", "saloon", "bank", "barn", "cabin",
		"gunsmith", "doctor", "sheriff", "church", "station", "building",
		"mine", "farm", "fort", "castle", "lab", "outpost", "camp",
	},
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

local busy = false
local cancel = false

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
	if GUNS[name] and (low:find("ammo", 1, true) or low:find("shell", 1, true)) then
		return false
	end
	for _, key in ipairs(ItemKeys[name] or { name }) do
		if low:find(key, 1, true) then return true end
	end
	return false
end

-- Barang di dalam karakter/NPC/toko bukan barang lepas
local function insideCreature(obj)
	local parent = obj.Parent
	while parent and parent ~= workspace do
		if parent:FindFirstChildOfClass("Humanoid") then return true end
		parent = parent.Parent
	end
	return false
end

-- Cari di SELURUH workspace yang sudah dimuat game di HP
local function findItems(name, origin)
	local folder = workspace:FindFirstChild("RuntimeItems")
	local list, seen = {}, {}
	local nearby = 0

	for _, obj in ipairs(workspace:GetDescendants()) do
		if (obj:IsA("Model") or obj:IsA("Tool")) or obj:IsA("BasePart") then
			local parent = obj.Parent
			local inFolder = folder and obj:IsDescendantOf(folder)
			local templates = workspace:FindFirstChild("ObjectModels")
			if matches(obj, name)
				and not (templates and obj:IsDescendantOf(templates))
				and not (parent and parent ~= workspace and parent ~= folder and matches(parent, name))
				and not obj:GetAttribute("DRXDupe")
				and not obj:FindFirstChildWhichIsA("Humanoid", true)
				and not insideCreature(obj)
				-- di luar RuntimeItems, benda yang dipaku ke map dilewati
				and (inFolder or not (obj:IsA("BasePart") and obj.Anchored))
				and not seen[obj] then
				seen[obj] = true
				local pos = DRX.GetObjPos(obj)
				local dist = pos and (pos - origin).Magnitude
				if dist and dist <= CONFIG.SkipNearby then
					nearby = nearby + 1
				elseif dist and dist <= CONFIG.MaxDistance then
					table.insert(list, { obj = obj, dist = dist })
				end
			end
		end
	end
	table.sort(list, function(a, b) return a.dist < b.dist end)
	return list, nearby
end

local seenNames = {}     -- nama barang yang terlihat selama menyisir
local buildingCount = 0

local function rememberItems()
	local folder = workspace:FindFirstChild("RuntimeItems")
	if not folder then return end
	for _, obj in ipairs(folder:GetChildren()) do
		seenNames[obj.Name] = true
	end
end

local function reportItems()
	local items, folders = {}, {}
	for n in pairs(seenNames) do table.insert(items, n) end
	for _, obj in ipairs(workspace:GetChildren()) do
		if obj:IsA("Folder") or obj:IsA("Model") then table.insert(folders, obj.Name) end
	end
	table.sort(items)
	table.sort(folders)

	local text = "LAPORAN DRX | bangunan dicek: " .. buildingCount
		.. " | barang terlihat: " .. (#items > 0 and table.concat(items, ", ") or "kosong")
		.. " | isi workspace: " .. table.concat(folders, ", ", 1, math.min(#folders, 60))
	print(text)
	if typeof(setclipboard) == "function" then pcall(setclipboard, text) end
	DRX.Notify("Laporan disalin / cek console")
end

local function moveItem(obj, goal)
	local pos = DRX.GetObjPos(obj)
	if not pos or not DRX.SafeTeleport(pos) then return false end

	Remotes.StartDrag:FireServer(obj)
	task.wait(CONFIG.DragDelay + 0.1)
	if not obj.Parent then return false end

	-- karakter dan barang pulang bersamaan, ditahan sebentar
	local _, hrp = DRX.GetChar()
	if not hrp then return false end
	hrp.Anchored = true
	local t0 = os.clock()
	while os.clock() - t0 < 1.2 and obj.Parent do
		hrp.CFrame = goal * CFrame.new(0, 1, 5)
		obj:PivotTo(goal)
		task.wait()
	end
	Remotes.StopDrag:FireServer()
	hrp.Anchored = false
	task.wait(0.5)

	if not obj.Parent then return false end
	local now = DRX.GetObjPos(obj)
	return now ~= nil and (now - goal.Position).Magnitude < 15
end

-- Urutan titik sisir: dari posisimu dulu, melebar ke depan dan belakang
local function buildRoute(startZ)
	local zs = {}
	for z = CONFIG.RouteStartZ, CONFIG.RouteEndZ, -CONFIG.RouteStep do
		table.insert(zs, z)
	end
	table.sort(zs, function(a, b) return math.abs(a - startZ) < math.abs(b - startZ) end)
	return zs
end

-- Tahan karakter di udara sementara area dimuat
local function hover(position, waitTime)
	local _, hrp = DRX.GetChar()
	if not hrp then return false end
	hrp.Anchored = true
	hrp.CFrame = CFrame.new(position)
	task.wait(waitTime or CONFIG.LoadWait)
	return true
end

local BUILDING_FOLDERS = { "TownBuildings", "Towns", "RandomBuildings", "TeslaLab" }

-- Ambil bangunan langsung dari folder game, bukan menebak dari nama
local function findBuildings(visited)
	local list = {}
	local function add(model, depth)
		if not model:IsA("Model") and not model:IsA("Folder") then return end
		if model:IsA("Model") then
			local ok, cf, size = pcall(model.GetBoundingBox, model)
			if ok and math.max(size.X, size.Z) >= 8 and math.max(size.X, size.Z) <= 120 then
				local key = math.floor(cf.Position.X / 20) .. ":" .. math.floor(cf.Position.Z / 20)
				if not visited[key] then
					visited[key] = true
					table.insert(list, { cf = cf, size = size })
				end
				return
			end
		end
		-- terlalu besar (satu kota) atau folder: pecah per isinya
		if depth < 4 then
			for _, child in ipairs(model:GetChildren()) do add(child, depth + 1) end
		end
	end
	for _, name in ipairs(BUILDING_FOLDERS) do
		local folder = workspace:FindFirstChild(name)
		if folder then add(folder, 0) end
	end
	return list
end

-- Titik DI DALAM bangunan, setinggi lantai (bukan di atap)
local function insidePoints(building)
	local cf, size = building.cf, building.size
	local y = -size.Y / 2 + 4
	local points = { (cf * CFrame.new(0, y, 0)).Position }
	if math.max(size.X, size.Z) > 30 then
		table.insert(points, (cf * CFrame.new(size.X / 4, y, size.Z / 4)).Position)
		table.insert(points, (cf * CFrame.new(-size.X / 4, y, -size.Z / 4)).Position)
	end
	return points
end

local function getSack()
	local player = DRX.Player
	local char, _, hum = DRX.GetChar()
	if not char or not hum then return nil end
	for _, place in ipairs({ char, player:FindFirstChild("Backpack") }) do
		for _, tool in ipairs(place:GetChildren()) do
			local low = string.lower(tool.Name)
			if tool:IsA("Tool") and (low:find("sack", 1, true) or low:find("kantong", 1, true)) then
				if tool.Parent ~= char then
					hum:EquipTool(tool)
					task.wait(0.3)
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

-- Masukkan satu barang ke kantong. true kalau barangnya benar-benar hilang/pindah
local function storeItem(obj)
	local remote = getRemote("StoreItem")
	local pos = DRX.GetObjPos(obj)
	if not remote or not pos or not getSack() then return false end
	if not DRX.SafeTeleport(pos, 0.4) then return false end

	local parent = obj.Parent
	remote:FireServer(obj)
	task.wait(0.5)
	if obj.Parent ~= parent then return true end
	local now = DRX.GetObjPos(obj)
	return now ~= nil and (now - pos).Magnitude > 50
end

local function run(name, label, count, home)
	local done, stored, failed, found = 0, 0, 0, 0
	local tried, visited = {}, {}
	local useSack = getSack() ~= nil and getRemote("StoreItem") ~= nil
	seenNames, buildingCount = {}, 0

	if not useSack then
		DRX.Notify("Kantong tidak ketemu, barang dibawa satu per satu")
	end

	local function goalFor(index)
		local col = index % 4
		local row = math.floor(index / 4)
		return home * CFrame.new((col - 1.5) * 2.5, 0, -5 - row * 2.5)
	end

	-- pulang lalu keluarkan isi kantong
	local function unload()
		if stored == 0 then return end
		DRX.Notify("Pulang, menjatuhkan " .. stored .. " " .. label)
		DRX.SafeTeleportCF(home, 2)
		local remote = getRemote("DropItem")
		if remote and getSack() then
			for _ = 1, stored do
				remote:FireServer()
				task.wait(0.4)
			end
		else
			DRX.Notify("Tidak bisa menjatuhkan otomatis, jatuhkan manual")
		end
		stored = 0
	end

	local function collect()
		local _, hrp = DRX.GetChar()
		if not hrp then return end
		rememberItems()
		for _, entry in ipairs((findItems(name, hrp.Position))) do
			if done >= count or cancel then return end
			local obj = entry.obj
			local pos = obj.Parent and DRX.GetObjPos(obj)
			if pos and not tried[obj] and (pos - home.Position).Magnitude > 20 then
				tried[obj] = true
				found = found + 1

				local ok, result = false, false
				if useSack then
					ok, result = pcall(storeItem, obj)
					if ok and result then stored = stored + 1 end
				end
				-- kantong gagal: pakai geser (sudah terbukti lewat tes)
				if not result and obj.Parent then
					ok, result = pcall(moveItem, obj, goalFor(done))
				end

				if ok and result then
					done = done + 1
					DRX.Notify(string.format("📦 %s %d/%d", label, done, count))
				else
					failed = failed + 1
					if not ok then warn("[DRX][dupe] " .. tostring(result)) end
				end
				if stored >= CONFIG.SackSize then unload() end
			end
		end
	end

	-- masuk ke tiap bangunan, yang terdekat dulu
	local function checkBuildings()
		local _, hrp = DRX.GetChar()
		if not hrp then return end
		local from = hrp.Position
		local list = findBuildings(visited)
		table.sort(list, function(a, b)
			return (a.cf.Position - from).Magnitude < (b.cf.Position - from).Magnitude
		end)

		for _, building in ipairs(list) do
			buildingCount = buildingCount + 1
			for _, point in ipairs(insidePoints(building)) do
				local _, _, hum = DRX.GetChar()
				if done >= count or cancel or not hum or hum.Health <= 0 then return end
				if hover(point, CONFIG.BuildingWait) then collect() end
			end
		end
	end

	collect()
	checkBuildings()

	local route = buildRoute(home.Position.Z)
	for index, z in ipairs(route) do
		if done >= count or cancel then break end
		local _, _, hum = DRX.GetChar()
		if not hum or hum.Health <= 0 then break end

		if index % 5 == 1 then
			DRX.Notify(string.format("🔎 %d%% | bangunan %d | %s %d/%d",
				math.floor(index / #route * 100), buildingCount, label, done, count))
		end
		for _, x in ipairs(CONFIG.SideOffsets) do
			if done >= count or cancel then break end
			if hover(Vector3.new(x, home.Position.Y + CONFIG.SweepHeight, z)) then
				collect()
				checkBuildings()
			end
		end
	end

	unload()
	DRX.Notify(string.format("Ketemu %d, berhasil %d, gagal %d", found, done, failed))
	task.wait(3)
	return done
end

function DRX.SpawnItemSmart(displayName, count)
	local name = string.lower(tostring(displayName or ""))
	count = math.clamp(math.floor(tonumber(count) or CONFIG.DefaultCount), 1, CONFIG.MaxCount)

	-- tekan Bring lagi saat menyisir = berhenti
	if busy then
		cancel = true
		DRX.Notify("Berhenti, kembali ke titik awal...")
		return 0, 0, 0
	end

	local _, hrp = DRX.GetChar()
	if name == "" or not hrp then return 0, 0, 0 end
	if name:find("bond", 1, true) then
		DRX.Notify("Bond tidak didukung")
		return 0, 0, 0
	end
	if not loadRemotes() then
		return 0, 0, 0
	end

	busy, cancel = true, false
	local home = hrp.CFrame
	task.spawn(function()
		local ok, result = pcall(run, name, displayName, count, home)

		-- selalu pulang, dan tahan sampai tanah dimuat lagi
		pcall(DRX.SafeTeleportCF, home, 2)
		local _, root = DRX.GetChar()
		if root then root.Anchored = false end
		busy = false

		if not ok then
			warn("[DRX][dupe] " .. tostring(result))
			DRX.Notify("⚠️ Error, cek console")
		elseif result > 0 then
			DRX.Notify(string.format("📦 Selesai: %d %s dibawa", result, displayName))
		else
			DRX.Notify("⚠️ " .. displayName .. " tidak ketemu")
			task.delay(2.5, reportItems)
		end
	end)

	return 0, count, 0
end

DRX.SpawnPhysicalItem = DRX.SpawnItemSmart

print("[DRX][dupe] features/dupe.lua V5.8 loaded.")
task.delay(3, function() DRX.Notify("📦 Bring V5.8 siap") end)
