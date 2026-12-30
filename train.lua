--========================================================
-- train.lua | DRX HUB V5.0 — TRAIN SPEED CONTROL (~125 KM/H TARGET)
--========================================================

local DRX = _G.DRX
if not DRX then return warn("[DRX][train] hub belum siap") end

local RunService = DRX.RunService or game:GetService("RunService")
DRX.ToggleHandlers = DRX.ToggleHandlers or {}

local CONFIG = {
	TargetKmh = 125,          -- target kecepatan (km/jam)
	-- Di Roblox 1 stud ≈ 0.28 meter → 125 km/jam ≈ 34.72 m/s ≈ 124 studs/s
	StudsPerKmh = 0.992,      -- 125 * 0.992 ≈ 124 studs/s
	ForceThrottle = false,    -- true = paksa Throttle = 1, false = hormati throttle/kontrol pemain
	ScanInterval = 1.0,       -- jeda refresh daftar VehicleSeat (detik) agar tidak lag
}

local trainSpeedOn = false
local loopConnection = nil
local cachedSeats = {}
local lastScan = 0

local function refreshSeats()
	local now = os.clock()
	if now - lastScan < CONFIG.ScanInterval and #cachedSeats > 0 then
		return
	end
	lastScan = now

	local found = {}
	local ok, desc = pcall(function() return workspace:GetDescendants() end)
	if ok and type(desc) == "table" then
		for _, v in ipairs(desc) do
			if v:IsA("VehicleSeat") then
				table.insert(found, v)
			end
		end
	end
	cachedSeats = found
end

local function computeMaxSpeed()
	return math.max(1, CONFIG.TargetKmh * CONFIG.StudsPerKmh)
end

local function setTrainSpeed()
	if not trainSpeedOn then return end
	refreshSeats()

	local targetMaxSpeed = computeMaxSpeed()
	for i = #cachedSeats, 1, -1 do
		local seat = cachedSeats[i]
		if seat and seat.Parent then
			pcall(function()
				seat.MaxSpeed = targetMaxSpeed
				if CONFIG.ForceThrottle then
					seat.Throttle = 1
				end
			end)
		else
			table.remove(cachedSeats, i)
		end
	end
end

local function activate()
	if trainSpeedOn then return true end
	trainSpeedOn = true
	lastScan = 0
	setTrainSpeed()

	if loopConnection then
		loopConnection:Disconnect()
		loopConnection = nil
	end

	loopConnection = RunService.Heartbeat:Connect(setTrainSpeed)

	if DRX.Notify then
		DRX.Notify(string.format("🚂 Kereta ON — Target ~%d km/jam (MaxSpeed %.1f)", CONFIG.TargetKmh, computeMaxSpeed()))
	end
	return true
end

local function deactivate()
	trainSpeedOn = false
	if loopConnection then
		loopConnection:Disconnect()
		loopConnection = nil
	end
	cachedSeats = {}

	if DRX.Notify then
		DRX.Notify("🚂 Kereta OFF")
	end
	return true
end

DRX.ToggleHandlers.TrainSpeed = function(state)
	if state then
		return activate()
	else
		return deactivate()
	end
end

print("[DRX][train] train.lua loaded — Target ~125 km/jam.")
