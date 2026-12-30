--========================================================
-- features/dupe.lua | DRX HUB V5.9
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
	FlySpeed     = 60,   -- stud per detik, kecilkan kalau ditarik balik oleh server
	Refresh      = 1,    -- ESP diperbarui tiap sekian detik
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
	if GUNS[name] and (low:find("ammo", 1, true) or low:find("shell", 1, true)) then
		return false
	end
	for _, key in ipairs(ItemKeys[name] or { name }) do
		if low:find(key, 1, true) then return true end
	end
	return false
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

local function findItems(name)
	local list = {}
	local templates = workspace:FindFirstChild("ObjectModels")
	for _, obj in ipairs(workspace:GetDescendants()) do
		if (obj:IsA("Model") or obj:IsA("BasePart"))
			and matches(obj, name)
			and not (obj.Parent ~= workspace and matches(obj.Parent, name))
			and not (templates and obj:IsDescendantOf(templates))
			and not ownedBySomeone(obj) then
			table.insert(list, obj)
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

DRX.StartItemESP = function(displayName) startESP(string.lower(tostring(displayName))) end
DRX.ClearItemESP = clearESP

-- ═══════════ GERAK HALUS ═══════════
-- carry: barang yang ikut dibawa (opsional)
local function flyTo(position, carry)
	local _, hrp = DRX.GetChar()
	if not hrp then return false end
	hrp.Anchored = true
	while not cancel do
		local dt = RunService.Heartbeat:Wait()
		local _, root, hum = DRX.GetChar()
		if not root or not hum or hum.Health <= 0 then return false end
		local offset = position - root.Position
		local step = CONFIG.FlySpeed * dt
		local nextPos = offset.Magnitude <= step and position or root.Position + offset.Unit * step
		local flat = Vector3.new(offset.X, 0, offset.Z)
		if flat.Magnitude > 0.5 then
			root.CFrame = CFrame.lookAt(nextPos, nextPos + flat)
		else
			root.CFrame = CFrame.new(nextPos) * root.CFrame.Rotation
		end
		if carry and carry.Parent then
			carry:PivotTo(root.CFrame * CFrame.new(0, 0, -4))
		end
		if nextPos == position then return true end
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
	task.wait(0.7)
	if obj.Parent ~= parent then return true end
	local now = getPos(obj)
	return now ~= nil and (now - before).Magnitude > 50
end

-- ═══════════ ALUR BRING ═══════════
local function nearest(name, tried, home)
	local _, hrp = DRX.GetChar()
	if not hrp then return nil end
	local best, bestDist
	for _, obj in ipairs(findItems(name)) do
		local pos = getPos(obj)
		if pos and not tried[obj] and (pos - home.Position).Magnitude > 15 then
			local d = (pos - hrp.Position).Magnitude
			if not bestDist or d < bestDist then best, bestDist = obj, d end
		end
	end
	return best
end

local function describe(obj)
	local part = obj:IsA("BasePart") and obj or obj:FindFirstChildWhichIsA("BasePart", true)
	local root = part and part.AssemblyRootPart
	return obj:GetFullName() .. " anchored=" .. tostring(part and part.Anchored)
		.. " root=" .. (root and root:GetFullName() or "-")
end

local function run(name, label, count, home)
	local tried, stored, done = {}, 0, 0
	local report = {}
	local sack = getSack()
	if not sack then
		DRX.Notify("Kantong tidak ketemu, barang digeser satu per satu")
	end

	local function unload()
		if stored == 0 then return end
		DRX.Notify("Pulang, menjatuhkan " .. stored .. " " .. label)
		if not flyTo(home.Position) then return end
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

	while done < count and not cancel do
		local obj = nearest(name, tried, home)
		if not obj then break end
		tried[obj] = true

		local pos = getPos(obj)
		if not flyTo(pos + Vector3.new(0, 2, 3)) then break end
		local cam = workspace.CurrentCamera
		if cam then cam.CFrame = CFrame.lookAt(cam.CFrame.Position, pos) end

		if obj.Parent then
			local ok = sack and storeItem(obj)
			if ok then
				stored = stored + 1
			else
				table.insert(report, "gagal kantong: " .. (obj.Parent and describe(obj) or "hilang"))
				-- cadangan: geser pulang (sudah terbukti lewat tes)
				if obj.Parent then
					Remotes.StartDrag:FireServer(obj)
					task.wait(0.4)
					local arrived = flyTo(home.Position, obj)
					Remotes.StopDrag:FireServer()
					task.wait(0.4)
					ok = arrived and obj.Parent and (getPos(obj) - home.Position).Magnitude < 20
				end
			end
			if ok then
				done = done + 1
				DRX.Notify(string.format("📦 %s %d/%d", label, done, count))
			end
			if stored >= CONFIG.SackSize then unload() end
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
	local name = string.lower(tostring(displayName or ""))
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
	if found == 0 then
		DRX.Notify("ESP aktif. " .. displayName .. " belum terlihat, dekati bangunannya")
		return 0, 0, 0
	end
	if not loadRemotes() then return 0, 0, 0 end

	busy, cancel = true, false
	local home = hrp.CFrame
	DRX.Notify("ESP: " .. found .. " " .. displayName .. " terlihat")
	task.spawn(function()
		local ok, result = pcall(run, name, displayName, count, home)
		-- pulang dengan halus, juga saat dibatalkan
		cancel = false
		pcall(flyTo, home.Position)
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

print("[DRX][dupe] features/dupe.lua V5.9 loaded.")
task.delay(3, function() DRX.Notify("📦 Bring V5.9 siap") end)
