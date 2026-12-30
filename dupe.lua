--========================================================
-- features/dupe.lua | DRX HUB V5.6
-- Fitur: Bring Item ASLI (memindahkan barang yang ada di map)
-- Dipanggil via DRX.SpawnItemSmart(nama, jumlah)
--========================================================

local DRX = _G.DRX
if not DRX then
	warn("[DRX][dupe] core.lua belum di-load.")
	return
end

local CONFIG = {
	DefaultCount = 5,
	MaxCount     = 20,
	MaxDistance  = 5000,  -- jarak barang terjauh yang diambil (stud)
	SkipNearby   = 12,    -- barang sedekat ini dianggap sudah sampai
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
	["snake oil"]      = { "snake oil", "snakeoil", "snake_oil" },
	["revolver"]       = { "revolver" },
	["shotgun"]        = { "shotgun" },
	["rifle"]          = { "rifle" },
	["revolver ammo"]  = { "revolver ammo", "revolverammo", "revolver_ammo" },
	["shotgun shells"] = { "shotgun shell", "shotgunshell", "shotgun_shell" },
	["rifle ammo"]     = { "rifle ammo", "rifleammo", "rifle_ammo" },
	["molotov"]        = { "molotov" },
	["dynamite"]       = { "dynamite" },
	["gold bar"]       = { "gold bar", "goldbar", "gold_bar" },
}
local GUNS = { ["revolver"] = true, ["shotgun"] = true, ["rifle"] = true }

local busy = false
local cancel = false

-- Cari remote geser di mana pun letaknya
local function findDragRemotes()
	if DRX.DragRemote then return true end
	local names = {}
	for _, obj in ipairs(game:GetService("ReplicatedStorage"):GetDescendants()) do
		if obj:IsA("RemoteEvent") or obj:IsA("RemoteFunction") or obj:IsA("UnreliableRemoteEvent") then
			table.insert(names, obj.ClassName .. " " .. obj:GetFullName())
			local low = string.lower(obj.Name)
			if obj:IsA("RemoteEvent") then
				if low:find("startdrag", 1, true) then DRX.DragRemote = obj end
				if low:find("stopdrag", 1, true) then DRX.DragStopRemote = obj end
			end
		end
	end
	if DRX.DragRemote then return true end

	-- gagal: salin daftar remote supaya bisa dicek
	local text = "DAFTAR REMOTE (" .. #names .. ")\n" .. table.concat(names, "\n")
	print(text)
	local copied = typeof(setclipboard) == "function" and pcall(setclipboard, text)
	DRX.Notify(copied and "Daftar remote disalin, tempel ke chat"
		or ("Remote geser tidak ada, cek console (F9)"))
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

-- Barang yang dilas ke kereta/benda lain tidak diambil
local function isLoose(obj)
	local part = obj:IsA("BasePart") and obj or obj:FindFirstChildWhichIsA("BasePart", true)
	if not part then return false end
	local root = part.AssemblyRootPart
	return root == nil or root == obj or root:IsDescendantOf(obj)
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
			if matches(obj, name)
				and not (parent and parent ~= workspace and parent ~= folder and matches(parent, name))
				and not obj:GetAttribute("DRXDupe")
				and not obj:FindFirstChildWhichIsA("Humanoid", true)
				and not insideCreature(obj)
				and isLoose(obj)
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

	DRX.DragRemote:FireServer(obj)
	task.wait(CONFIG.DragDelay)
	if not obj.Parent then return false end

	local function place()
		obj:PivotTo(goal)
		for _, part in ipairs(obj:IsA("BasePart") and { obj } or obj:GetDescendants()) do
			if part:IsA("BasePart") then
				part.AssemblyLinearVelocity = Vector3.zero
				part.AssemblyAngularVelocity = Vector3.zero
			end
		end
	end

	-- karakter dan barang pulang bersamaan
	place()
	DRX.SafeTeleportCF(goal * CFrame.new(0, 1, 5), 1.2)
	place()
	task.wait(CONFIG.DragDelay)

	if DRX.DragStopRemote then DRX.DragStopRemote:FireServer() end
	task.wait(CONFIG.DragDelay)

	local now = obj.Parent and DRX.GetObjPos(obj)
	return now ~= nil and now ~= false and (now - goal.Position).Magnitude < 15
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

local function isBuildingName(objName)
	local low = string.lower(objName)
	for _, key in ipairs(CONFIG.BuildingKeywords) do
		if low:find(key, 1, true) then return true end
	end
	return false
end

-- Bangunan yang sudah dimuat dan belum dikunjungi
local function findBuildings(visited)
	local list = {}
	for _, obj in ipairs(workspace:GetDescendants()) do
		if obj:IsA("Model") and isBuildingName(obj.Name)
			and not obj:FindFirstChildOfClass("Humanoid") then
			local pos = DRX.GetObjPos(obj)
			if pos then
				-- kunci per petak 40 stud supaya bangunan yang sama tidak diulang
				local key = math.floor(pos.X / 40) .. ":" .. math.floor(pos.Z / 40)
				if not visited[key] then
					visited[key] = true
					table.insert(list, pos)
				end
			end
		end
	end
	return list
end

local function run(name, label, count, home)
	local moved, tried, visited = 0, {}, {}
	seenNames, buildingCount = {}, 0

	-- ambil semua yang terlihat dari titik ini
	local function collect()
		local _, hrp = DRX.GetChar()
		if not hrp then return end
		rememberItems()
		for _, entry in ipairs((findItems(name, hrp.Position))) do
			if moved >= count or cancel then return end
			local obj = entry.obj
			local pos = obj.Parent and DRX.GetObjPos(obj)
			-- barang yang sudah ada di dekat titik awal dilewati
			if pos and not tried[obj] and (pos - home.Position).Magnitude > 30 then
				tried[obj] = true
				local col = moved % 4
				local row = math.floor(moved / 4)
				local goal = home * CFrame.new((col - 1.5) * 2.5, 0, -5 - row * 2.5)
				local ok, result = pcall(moveItem, obj, goal)
				if ok and result then
					moved = moved + 1
					DRX.Notify(string.format("📦 %s %d/%d", label, moved, count))
				elseif not ok then
					warn("[DRX][dupe] " .. tostring(result))
				end
			end
		end
	end

	-- turun dan masuk ke tiap bangunan yang terlihat, yang terdekat dulu
	local function checkBuildings()
		local _, hrp = DRX.GetChar()
		if not hrp then return end
		local from = hrp.Position
		local list = findBuildings(visited)
		table.sort(list, function(a, b) return (a - from).Magnitude < (b - from).Magnitude end)

		for _, pos in ipairs(list) do
			if moved >= count or cancel then return end
			local _, _, hum = DRX.GetChar()
			if not hum or hum.Health <= 0 then return end

			buildingCount = buildingCount + 1
			if hover(pos + Vector3.new(0, 4, 0), CONFIG.BuildingWait) then
				collect()
			end
		end
	end

	collect()
	checkBuildings()

	local route = buildRoute(home.Position.Z)
	for index, z in ipairs(route) do
		if moved >= count or cancel then break end
		local _, _, hum = DRX.GetChar()
		if not hum or hum.Health <= 0 then break end

		if index % 5 == 1 then
			DRX.Notify(string.format("🔎 Menyisir %d%% | %s %d/%d",
				math.floor(index / #route * 100), label, moved, count))
		end
		for _, x in ipairs(CONFIG.SideOffsets) do
			if moved >= count or cancel then break end
			if hover(Vector3.new(x, home.Position.Y + CONFIG.SweepHeight, z)) then
				collect()
				checkBuildings()
			end
		end
	end

	return moved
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
	if not findDragRemotes() then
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

print("[DRX][dupe] features/dupe.lua V5.6 loaded.")
task.delay(3, function() DRX.Notify("📦 Bring V5.6 siap") end)
