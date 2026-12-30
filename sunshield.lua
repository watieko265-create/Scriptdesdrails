--========================================================
-- sunshield.lua | DRX HUB V5.0
-- Sun Shield Vampir + langsung kasih Snake Oil & Bandage
--========================================================

local DRX = _G.DRX
if not DRX then
    warn("[DRX][sunshield] core.lua belum di-load.")
    return
end

local Players = game:GetService("Players")
local RunService = DRX.RunService or game:GetService("RunService")
local Player = DRX.Player or Players.LocalPlayer

DRX.ToggleHandlers = DRX.ToggleHandlers or {}

local CONFIG = {
    MaxHealthTarget = 100000,
    AutoHealThreshold = 0.85,
    HealCooldown = 0.5,
    SpawnOnActivate = {
        {name = "Snake Oil", count = 5, toolCount = 2},
        {name = "Bandage",   count = 5, toolCount = 2},
    },
    HealKeywords = {
        "snake","minyak","bandage","perban","medkit","blood","potion","pills","obat"
    },
}

local Runtime = {
    on = false,
    thread = nil,
    charConn = nil,
    lastHealAttempt = 0,
}

local function getChar()
    if DRX.GetChar then
        local c, hrp, hum = DRX.GetChar()
        return c, hrp, hum
    end
    local c = Player.Character
    if c then
        return c, c:FindFirstChild("HumanoidRootPart"), c:FindFirstChildOfClass("Humanoid")
    end
    return nil, nil, nil
end

local function applyProtectionToChar()
    local char, hrp, hum = getChar()
    if not hum then return end
    pcall(function() hum.BreakJointsOnDeath = false end)
    pcall(function() hum:SetStateEnabled(Enum.HumanoidStateType.Dead, false) end)
end

local function removeProtectionFromChar()
    local char, hrp, hum = getChar()
    if not hum then return end
    pcall(function() hum:SetStateEnabled(Enum.HumanoidStateType.Dead, true) end)
end

local function hasHealTool()
    local char, _, _ = getChar()
    local bp = Player:FindFirstChild("Backpack")
    for _, cont in ipairs({bp, char}) do
        if cont then
            for _, obj in ipairs(cont:GetChildren()) do
                if obj:IsA("Tool") then
                    local nm = string.lower(obj.Name or "")
                    for _, kw in ipairs(CONFIG.HealKeywords) do
                        if nm:find(kw, 1, true) then return true end
                    end
                end
            end
        end
    end
    return false
end

local function useHealItem()
    local now = os.clock()
    if now - Runtime.lastHealAttempt < CONFIG.HealCooldown then return false end
    Runtime.lastHealAttempt = now

    local char, _, hum = getChar()
    if not char or not hum then return false end

    local containers = {char, Player:FindFirstChild("Backpack")}
    for _, cont in ipairs(containers) do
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
                            return true
                        end
                    end
                end
            end
        end
    end
    return false
end

local function giveHealItems()
    if not DRX.SpawnItemSmart then
        warn("[DRX][sunshield] dupe.lua belum siap (SpawnItemSmart tidak ada)")
        return
    end
    for _, item in ipairs(CONFIG.SpawnOnActivate) do
        if not Runtime.on then break end
        pcall(function()
            DRX.SpawnItemSmart(item.name, item.count, {toolCount = item.toolCount or 2})
        end)
        task.wait(0.08)
    end
end

local function sunShieldLoop()
    while Runtime.on do
        local char, hrp, hum = getChar()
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
            if ratio < CONFIG.AutoHealThreshold then
                if hum.Health < hum.MaxHealth * 0.9 then
                    useHealItem()
                end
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

    applyProtectionToChar()

    if not Runtime.charConn then
        Runtime.charConn = Player.CharacterAdded:Connect(function()
            task.wait(0.8)
            if Runtime.on then
                applyProtectionToChar()
                task.wait(0.2)
                if not hasHealTool() then
                    giveHealItems()
                end
            end
        end)
    end

    Runtime.thread = task.spawn(sunShieldLoop)

    -- LANGSUNG masukkan Snake Oil & Bandage ke Backpack/Kantong
    giveHealItems()

    if DRX.Notify then
        DRX.Notify("🛡️ Sun Shield ON — Snake Oil & Bandage masuk Backpack/Kantong")
    end
    return true
end

local function deactivate()
    Runtime.on = false

    if Runtime.thread then
        pcall(task.cancel, Runtime.thread)
        Runtime.thread = nil
    end

    if Runtime.charConn then
        Runtime.charConn:Disconnect()
        Runtime.charConn = nil
    end

    removeProtectionFromChar()

    if DRX.Notify then
        DRX.Notify("🛡️ Sun Shield Vampir OFF")
    end
    return true
end

DRX.ToggleHandlers.SunShield = function(state)
    if state then
        return activate()
    else
        return deactivate()
    end
end

local prevOnChar = DRX.OnCharacterAdded
DRX.OnCharacterAdded = function(...)
    if prevOnChar then pcall(prevOnChar, ...) end
    if Runtime.on then
        task.wait(0.6)
        applyProtectionToChar()
        if not hasHealTool() then giveHealItems() end
    end
end

local prevCleanup = DRX.CleanupBackend
DRX.CleanupBackend = function(...)
    if prevCleanup then pcall(prevCleanup, ...) end
    deactivate()
end

DRX.SunShieldActive = function() return Runtime.on end

print("[DRX][sunshield] sunshield.lua loaded.")
