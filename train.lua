--========================================================
-- train.lua | DRX HUB V5.0 — FORCE TRAIN SPEED 300
--========================================================

local DRX = _G.DRX
if not DRX then return warn("[DRX][train] hub belum siap") end

local RunService = DRX.RunService or game:GetService("RunService")
DRX.ToggleHandlers = DRX.ToggleHandlers or {}

local trainSpeedOn = false
local loopConnection = nil

local function setTrainSpeed()
    for _, v in ipairs(workspace:GetDescendants()) do
        if v:IsA("VehicleSeat") then
            v.Throttle = 1
            v.MaxSpeed = 300
        end
    end
end

local function activate()
    if trainSpeedOn then return true end
    trainSpeedOn = true
    setTrainSpeed()
    if loopConnection then loopConnection:Disconnect() end
    loopConnection = RunService.Heartbeat:Connect(setTrainSpeed)
    if DRX.Notify then DRX.Notify("🚂 Kereta Cepat ON — MaxSpeed dipaksa 300") end
    return true
end

local function deactivate()
    trainSpeedOn = false
    if loopConnection then loopConnection:Disconnect(); loopConnection = nil end
    if DRX.Notify then DRX.Notify("🚂 Kereta Cepat OFF") end
    return true
end

DRX.ToggleHandlers.TrainSpeed = function(state)
    if state then return activate() else return deactivate() end
end

print("[DRX][train] train.lua loaded — FORCE SPEED 300.")
