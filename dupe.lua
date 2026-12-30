--========================================================
-- features/dupe.lua | DRX HUB V5.3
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
	MaxDistance  = 1500,  -- jarak barang terjauh yang diambil (stud)
	SkipNearby   = 12,    -- barang sedekat ini dianggap sudah sampai
	DragDelay    = 0.3,   -- naikkan kalau barang sering tertinggal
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

local function findItems(name, origin)
	local folder = workspace:FindFirstChild("RuntimeItems")
	local list = {}
	if not folder then return list end
	for _, obj in ipairs(folder:GetChildren()) do
		if (obj:IsA("Model") or obj:IsA("BasePart"))
			and matches(obj, name)
			and not obj:GetAttribute("DRXDupe")
			and not obj:FindFirstChildWhichIsA("Humanoid", true)
			and isLoose(obj) then
			local pos = DRX.GetObjPos(obj)
			local dist = pos and (pos - origin).Magnitude
			if dist and dist > CONFIG.SkipNearby and dist <= CONFIG.MaxDistance then
				table.insert(list, { obj = obj, dist = dist })
			end
		end
	end
	table.sort(list, function(a, b) return a.dist < b.dist end)
	return list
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
	DRX.SafeTeleportCF(goal * CFrame.new(0, 1, 5))
	place()
	task.wait(CONFIG.DragDelay)

	if DRX.DragStopRemote then DRX.DragStopRemote:FireServer() end
	task.wait(CONFIG.DragDelay)

	local now = obj.Parent and DRX.GetObjPos(obj)
	return now ~= nil and now ~= false and (now - goal.Position).Magnitude < 15
end

local function bring(name, items, count)
	local _, hrp = DRX.GetChar()
	local home = hrp.CFrame
	local moved = 0

	for _, entry in ipairs(items) do
		if moved >= count then break end
		if entry.obj.Parent then
			-- disusun berjajar di depan posisi awal
			local col = moved % 4
			local row = math.floor(moved / 4)
			local goal = home * CFrame.new((col - 1.5) * 2.5, 0, -5 - row * 2.5)
			local ok, result = pcall(moveItem, entry.obj, goal)
			if ok and result then
				moved = moved + 1
			elseif not ok then
				warn("[DRX][dupe] " .. tostring(result))
			end
		end
	end

	DRX.SafeTeleportCF(home)
	DRX.Notify(string.format("📦 %s: %d barang dibawa", name, moved))
end

function DRX.SpawnItemSmart(displayName, count)
	local name = string.lower(tostring(displayName or ""))
	count = math.clamp(math.floor(tonumber(count) or CONFIG.DefaultCount), 1, CONFIG.MaxCount)

	local _, hrp = DRX.GetChar()
	if name == "" or not hrp then return 0, 0, 0 end
	if name:find("bond", 1, true) then
		DRX.Notify("Bond tidak didukung")
		return 0, 0, 0
	end
	if not findDragRemotes() then
		return 0, 0, 0
	end
	if busy then
		DRX.Notify("Masih mengambil barang, tunggu dulu")
		return 0, 0, 0
	end

	local items = findItems(name, hrp.Position)
	if #items == 0 then
		DRX.Notify("⚠️ " .. displayName .. " tidak ada di map sekitar")
		return 0, 0, 0
	end

	busy = true
	task.spawn(function()
		local ok, err = pcall(bring, displayName, items, count)
		if not ok then warn("[DRX][dupe] " .. tostring(err)) end
		busy = false
	end)

	return 0, math.min(#items, count), 0
end

DRX.SpawnPhysicalItem = DRX.SpawnItemSmart

print("[DRX][dupe] features/dupe.lua V5.3 loaded.")
task.delay(3, function() DRX.Notify("📦 Bring V5.3 siap") end)
