--========================================================
-- features/win.lua | DRX HUB V5.0
-- Fitur: Auto Win — teleport ke garis finish + trigger prompt/remote
-- ToggleKey: "Win" (sesuai ui.lua)
--========================================================

local DRX = _G.DRX
if not DRX then
    warn("[DRX][win] core.lua belum di-load.")
    return
end

-- ═══════════════════════════════════════════════════════
-- KONFIGURASI
-- ═══════════════════════════════════════════════════════
local CONFIG = {
    LoopInterval = 1.2,          -- jeda antar percobaan (detik)
    FinishFallbackPos = Vector3.new(0, 20, -79000),
    FinishNameHints = {
        "finish", "mexico", "endzone", "extraction",
        "end_zone", "border", "goal", "victory",
    },
    WinRemotes = {
        "Finish", "Complete", "EndRun", "Win", "Extract",
        "CompleteRun", "EndGame", "Victory", "FinishRun",
    },
    AnchorLockTime = 0.35,       -- durasi anchor lock saat teleport (anti rubberband)
    TeleportOffset = Vector3.new(0, 5, 0),
}

-- ═══════════════════════════════════════════════════════
-- STATE
-- ═══════════════════════════════════════════════════════
local Runtime = {
    on = false,
    thread = nil,
    lastWinAttempt = 0,
}

-- ═══════════════════════════════════════════════════════
-- HELPER
-- ═══════════════════════════════════════════════════════
local function findFinishZone()
    -- Cari BasePart yang namanya mengandung hint finish
    for _, obj in ipairs(workspace:GetDescendants()) do
        if obj:IsA("BasePart") then
            local nm = string.lower(obj.Name or "")
            for _, hint in ipairs(CONFIG.FinishNameHints) do
                if nm:find(hint, 1, true) then
                    return obj
                end
            end
        end
    end
    return nil
end

local function findFinishPrompts(finishPart)
    local prompts = {}
    if finishPart then
        for _, d in ipairs(finishPart:GetDescendants()) do
            if d:IsA("ProximityPrompt") then
                table.insert(prompts, d)
            end
        end
    end
    return prompts
end

local function safeTeleport(pos)
    local char, hrp = DRX.GetChar and DRX.GetChar() or nil, nil
    if not char then
        char = DRX.Player.Character
        hrp = char and char:FindFirstChild("HumanoidRootPart")
    end
    if not char or not hrp then return false end

    -- Anchor lock untuk anti rubberband
    hrp.Anchored = true
    hrp.CFrame = CFrame.new(pos + CONFIG.TeleportOffset)
    hrp.Velocity = Vector3.zero
    hrp.RotVelocity = Vector3.zero

    -- Heartbeat lock selama AnchorLockTime
    local RunService = DRX.RunService or game:GetService("RunService")
    local t0 = os.clock()
    while os.clock() - t0 < CONFIG.AnchorLockTime do
        local _, r = nil, nil
        local c = DRX.Player.Character
        if c then r = c:FindFirstChild("HumanoidRootPart") end
        if r then
            r.CFrame = CFrame.new(pos + CONFIG.TeleportOffset)
            r.Velocity = Vector3.zero
            r.RotVelocity = Vector3.zero
        end
        RunService.Heartbeat:Wait()
    end

    -- Release
    local char2 = DRX.Player.Character
    local hrp2 = char2 and char2:FindFirstChild("HumanoidRootPart")
    if hrp2 then hrp2.Anchored = false end

    return true
end

local function firePrompt(prompt)
    if not prompt or not prompt.Parent or not prompt.Enabled then return false end
    pcall(function() fireproximityprompt(prompt, 1) end)
    -- Support hold prompt
    pcall(function()
        if prompt.InputHoldBegin and prompt.InputHoldEnd then
            prompt:InputHoldBegin()
            task.wait(0.05)
            prompt:InputHoldEnd()
        end
    end)
    return true
end

local function tryWinRemotes()
    local RS = DRX.RS or game:GetService("ReplicatedStorage")
    for _, name in ipairs(CONFIG.WinRemotes) do
        local rem = RS:FindFirstChild(name, true)
        if rem then
            if rem:IsA("RemoteEvent") then
                pcall(function() rem:FireServer() end)
            elseif rem:IsA("RemoteFunction") then
                pcall(function() rem:InvokeServer() end)
            end
        end
    end
end

local function attemptWin()
    -- Cek lobby — jangan jalan kalau di lobby
    if workspace:FindFirstChild("TeleportZones") or workspace:FindFirstChild("BondProductOptions") then
        return false
    end

    local finishPart = findFinishZone()
    local targetPos = finishPart and finishPart.Position or CONFIG.FinishFallbackPos
    local teleported = safeTeleport(targetPos)

    if not teleported then
        return false
    end

    task.wait(0.1)

    -- Coba fire prompt finish
    if finishPart then
        local prompts = findFinishPrompts(finishPart)
        for _, p in ipairs(prompts) do
            firePrompt(p)
            task.wait(0.05)
        end
    end

    -- Coba fire remote win umum
    tryWinRemotes()

    -- Coba trigger prompt di sekitar karakter
    local char = DRX.Player.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if hrp then
        for _, obj in ipairs(workspace:GetDescendants()) do
            if obj:IsA("ProximityPrompt") then
                local parentPart = obj.Parent
                if parentPart and (parentPart:IsA("BasePart") or parentPart:IsA("Model")) then
                    local pos
                    if parentPart:IsA("BasePart") then
                        pos = parentPart.Position
                    else
                        local ok, pivot = pcall(function() return parentPart:GetPivot().Position end)
                        pos = ok and pivot or nil
                    end
                    if pos and (pos - hrp.Position).Magnitude < 30 then
                        firePrompt(obj)
                    end
                end
            end
        end
    end

    return true
end

-- ═══════════════════════════════════════════════════════
-- ACTIVATE / DEACTIVATE
-- ═══════════════════════════════════════════════════════
local function activate()
    if Runtime.on then return true end
    Runtime.on = true

    -- Immediate first attempt
    pcall(attemptWin)

    Runtime.thread = task.spawn(function()
        while Runtime.on do
            pcall(attemptWin)
            task.wait(CONFIG.LoopInterval)
        end
    end)

    if DRX.Notify then
        DRX.Notify("🏁 Auto Win ON")
    end
    return true
end

local function deactivate()
    Runtime.on = false
    if Runtime.thread then
        pcall(task.cancel, Runtime.thread)
        Runtime.thread = nil
    end
    -- Pastikan karakter tidak anchored
    local char = DRX.Player.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if hrp then pcall(function() hrp.Anchored = false end) end

    if DRX.Notify then
        DRX.Notify("🏁 Auto Win OFF")
    end
end

-- ═══════════════════════════════════════════════════════
-- REGISTER KE HUB
-- ═══════════════════════════════════════════════════════
if DRX.RegisterFeature then
    DRX.RegisterFeature("AutoWin", {
        ToggleKey = "Win",
        Activate = activate,
        Deactivate = deactivate,
    })
else
    DRX.StartAutoWin = activate
    DRX.StopAutoWin = deactivate
end

print("[DRX][win] features/win.lua loaded.")