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
