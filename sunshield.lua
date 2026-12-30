--========================================================
-- sunshield.lua | DRX HUB V5.0
--========================================================

local DRX = _G.DRX
if not DRX then return warn("[DRX][sunshield] hub belum siap") end

local Players = game:GetService("Players")
local RunService = DRX.RunService or game:GetService("RunService")
local Player = DRX.Player or Players.LocalPlayer

DRX.ToggleHandlers = DRX.ToggleHandlers or {}

local CONFIG = {
    MaxHealthTarget = 100000,
    AutoHealThreshold = 0.85,
    HealCooldown = 0.5,
    SpawnOnActivate = {
        {name = "Minyak Ular", count = 3},
        {name = "Perban", count = 3},
    },
    HealKeywords = {"snake", "minyak", "bandage", "perban", "medkit", "potion", "obat"},
}

local Runtime = { on = false, thread = nil, lastHeal = 0 }

local function getChar()
    local c = Player.Character
    if c then
        return c, c:FindFirstChild("HumanoidRootPart"), c:FindFirstChildOfClass("Humanoid")
    end
end

local function protect()
    local _, _, hum = getChar()
    if not hum then return end
    pcall(function() hum.BreakJointsOnDeath = false end)
    pcall(function() hum:SetStateEnabled(Enum.HumanoidStateType.Dead, false) end)
end

local function unprotect()
    local _, _, hum = getChar()
    if not hum then return end
    pcall(function() hum:SetStateEnabled(Enum.HumanoidStateType.Dead, true) end)
end

local function useHeal()
    local now = os.clock()
    if now - Runtime.lastHeal < CONFIG.HealCooldown then return end
    Runtime.lastHeal = now

    local char, _, hum = getChar()
    if not char or not hum then return end

    for _, cont in ipairs({char, Player:FindFirstChild("Backpack")}) do
        if cont then
            for _, item in ipairs(cont:GetChildren()) do
                if item:IsA("Tool") then
                    local nm = string.lower(item.Name or "")
                    for _, kw in ipairs(CONFIG.HealKeywords) do
                        if nm:find(kw, 1, true) then
                            if item.Parent ~= char then
                                pcall(function() hum:EquipTool(item) end)
                                task.wait(0.06)
                            end
                            pcall(function() item:Activate() end)
                            task.wait(0.08)
                            return
                        end
                    end
                end
            end
        end
    end
end

local function giveHealItems()
    if not DRX.SpawnItemSmart then return end
    for _, item in ipairs(CONFIG.SpawnOnActivate) do
        if not Runtime.on then break end
        pcall(DRX.SpawnItemSmart, item.name, item.count)
        task.wait(0.1)
    end
end

local function loop()
    while Runtime.on do
        local char, _, hum = getChar()
        if char and hum and hum.Health > 0 then
            if hum.MaxHealth < CONFIG.MaxHealthTarget then
                pcall(function()
                    hum.MaxHealth = CONFIG.MaxHealthTarget
                    hum.Health = CONFIG.MaxHealthTarget
                end)
            end
            if hum.Health < hum.MaxHealth then
                pcall(function() hum.Health = hum.MaxHealth end)
            end
            local ratio = hum.Health / math.max(1, hum.MaxHealth)
            if ratio < CONFIG.AutoHealThreshold and hum.Health < hum.MaxHealth * 0.9 then
                useHeal()
            end
            pcall(function()
                if hum:GetState() == Enum.HumanoidStateType.Dead then
                    hum:ChangeState(Enum.HumanoidStateType.Running)
                end
            end)
        end
        RunService.Heartbeat:Wait()
    end
end

local function activate()
    if Runtime.on then return true end
    Runtime.on = true
    protect()
    Runtime.thread = task.spawn(loop)
    giveHealItems()
    if DRX.Notify then DRX.Notify("🛡️ Sun Shield ON — Minyak Ular & Perban ditaruh dekatmu") end
    return true
end

local function deactivate()
    Runtime.on = false
    if Runtime.thread then pcall(task.cancel, Runtime.thread); Runtime.thread = nil end
    unprotect()
    if DRX.Notify then DRX.Notify("🛡️ Sun Shield OFF") end
    return true
end

DRX.ToggleHandlers.SunShield = function(state)
    if state then return activate() else return deactivate() end
end

local prevOnChar = DRX.OnCharacterAdded
DRX.OnCharacterAdded = function(...)
    if prevOnChar then pcall(prevOnChar, ...) end
    if Runtime.on then
        task.wait(0.6)
        protect()
    end
end

local prevCleanup = DRX.CleanupBackend
DRX.CleanupBackend = function(...)
    if prevCleanup then pcall(prevCleanup, ...) end
    deactivate()
end

print("[DRX][sunshield] sunshield.lua loaded.")
