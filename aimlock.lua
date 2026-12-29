--========================================================
-- features/aimlock.lua | DRX HUB V5.0
-- Fitur: Aimlock Kepala — kamera lock ke head musuh + crosshair
-- ToggleKey: "AimLock" (sesuai ui.lua)
--========================================================

local DRX = _G.DRX
if not DRX then
    warn("[DRX][aimlock] core.lua belum di-load.")
    return
end

local Players = game:GetService("Players")
local RunService = DRX.RunService or game:GetService("RunService")
local UIS = game:GetService("UserInputService")

-- ═══════════════════════════════════════════════════════
-- KONFIGURASI
-- ═══════════════════════════════════════════════════════
local CONFIG = {
    MaxRange = 350,             -- radius deteksi musuh (stud)
    Smoothness = 0.45,          -- 0 = instant, 1 = sangat lambat (0.45 = smooth)
    CrosshairSize = 6,          -- ukuran crosshair (pixel)
    CrosshairColor = Color3.fromRGB(255, 60, 60),
    CrosshairOutline = Color3.fromRGB(255, 255, 255),
    FaceEnemy = true,           -- putar HRP menghadap musuh saat lock
    LockMouseCenter = true,     -- force mouse ke tengah layar
    TargetPriority = "distance", -- "distance" atau "nearest-to-cursor"
    IgnoreTeam = true,          -- skip pemain satu tim (kalau friendly fire aktif)
    IgnoreDead = true,          -- skip musuh mati
    IgnoreNPC = false,          -- false = ikut lock ke NPC (Banker, Zombie, dll)
}

-- ═══════════════════════════════════════════════════════
-- STATE
-- ═══════════════════════════════════════════════════════
local Runtime = {
    on = false,
    crosshairGui = nil,
    crosshairDot = nil,
    renderBindName = "DRX_Aimlock_Target",
    lastTargetName = "",
}

-- ═══════════════════════════════════════════════════════
-- HELPER — Karakter
-- ═══════════════════════════════════════════════════════
local function getMyChar()
    local c = DRX.Player.Character
    if c then
        return c, c:FindFirstChild("HumanoidRootPart"), c:FindFirstChildOfClass("Humanoid")
    end
    return nil, nil, nil
end

-- ═══════════════════════════════════════════════════════
-- HELPER — cari target
-- ═══════════════════════════════════════════════════════
local function isSameTeam(player)
    if not CONFIG.IgnoreTeam then return false end
    local ok, same = pcall(function()
        return player.Team ~= nil and player.Team == DRX.Player.Team
    end)
    return ok and same
end

local function isValidTarget(char, hum)
    if not char or not hum then return false end
    if char == DRX.Player.Character then return false end
    if CONFIG.IgnoreDead and hum.Health <= 0 then return false end

    local targetPlayer = Players:GetPlayerFromCharacter(char)
    if targetPlayer then
        if targetPlayer == DRX.Player then return false end
        if isSameTeam(targetPlayer) then return false end
    else
        -- NPC: kalau IgnoreNPC true, skip
        if CONFIG.IgnoreNPC then return false end
    end

    return true
end

local function getHeadPart(char)
    -- Prioritas: Head > HumanoidRootPart > PrimaryPart
    return char:FindFirstChild("Head")
        or char:FindFirstChild("HumanoidRootPart")
        or char.PrimaryPart
end

local function findNearestEnemy()
    local myChar, myHrp, myHum = getMyChar()
    if not myChar or not myHrp then return nil end

    local myPos = myHrp.Position
    local best, bestDist = nil, CONFIG.MaxRange

    -- Cari semua Model di workspace
    for _, obj in ipairs(workspace:GetDescendants()) do
        if obj:IsA("Model") and not obj:IsDescendantOf(myChar) then
            local hum = obj:FindFirstChildOfClass("Humanoid")
            if hum then
                if isValidTarget(obj, hum) then
                    local head = getHeadPart(obj)
                    if head then
                        local dist = (head.Position - myPos).Magnitude
                        if dist < bestDist then
                            bestDist = dist
                            best = {
                                char = obj,
                                hum = hum,
                                head = head,
                                dist = dist,
                                name = obj.Name,
                            }
                        end
                    end
                end
            end
        end
    end

    return best
end

-- ═══════════════════════════════════════════════════════
-- CROSSHAIR
-- ═══════════════════════════════════════════════════════
local function createCrosshair()
    if Runtime.crosshairGui and Runtime.crosshairGui.Parent then return end

    local gui = Instance.new("ScreenGui")
    gui.Name = "DRX_AimlockCrosshair"
    gui.ResetOnSpawn = false
    gui.IgnoreGuiInset = true
    gui.DisplayOrder = 150
    gui.Parent = DRX.PlayerGui
    Runtime.crosshairGui = gui

    local dot = Instance.new("Frame")
    dot.Name = "Dot"
    dot.AnchorPoint = Vector2.new(0.5, 0.5)
    dot.Position = UDim2.fromScale(0.5, 0.5)
    dot.Size = UDim2.fromOffset(CONFIG.CrosshairSize, CONFIG.CrosshairSize)
    dot.BackgroundColor3 = CONFIG.CrosshairColor
    dot.BorderSizePixel = 0
    dot.ZIndex = 200
    dot.Parent = gui
    Runtime.crosshairDot = dot

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(1, 0)
    corner.Parent = dot

    local stroke = Instance.new("UIStroke")
    stroke.Color = CONFIG.CrosshairOutline
    stroke.Thickness = 1.5
    stroke.Parent = dot

    -- Crosshair kecil tambahan (4 garis)
    for i = 1, 4 do
        local line = Instance.new("Frame")
        line.Name = "Line" .. i
        line.AnchorPoint = Vector2.new(0.5, 0.5)
        line.Position = UDim2.fromScale(0.5, 0.5)
        line.BackgroundColor3 = CONFIG.CrosshairColor
        line.BorderSizePixel = 0
        line.ZIndex = 200

        if i == 1 then
            line.Size = UDim2.fromOffset(2, 8)
            line.Position = UDim2.new(0.5, 0, 0.5, -10)
        elseif i == 2 then
            line.Size = UDim2.fromOffset(2, 8)
            line.Position = UDim2.new(0.5, 0, 0.5, 10)
        elseif i == 3 then
            line.Size = UDim2.fromOffset(8, 2)
            line.Position = UDim2.new(0.5, -10, 0.5, 0)
        elseif i == 4 then
            line.Size = UDim2.fromOffset(8, 2)
            line.Position = UDim2.new(0.5, 10, 0.5, 0)
        end

        line.Parent = gui
    end
end

local function destroyCrosshair()
    if Runtime.crosshairGui then
        pcall(function() Runtime.crosshairGui:Destroy() end)
        Runtime.crosshairGui = nil
        Runtime.crosshairDot = nil
    end
end

-- ═══════════════════════════════════════════════════════
-- CORE AIMLOCK (dipanggil tiap frame via BindToRenderStep)
-- ═══════════════════════════════════════════════════════
local function aimlockStep()
    if not Runtime.on then return end

    local cam = workspace.CurrentCamera
    if not cam then return end

    -- Ambil target baru
    local target = findNearestEnemy()

    if target and target.head then
        -- Ada target → arahkan kamera ke head
        local camPos = cam.CFrame.Position
        local targetPos = target.head.Position

        -- Hitung CFrame desired (kamera lihat ke head)
        local desired = CFrame.lookAt(camPos, targetPos)

        -- Lerp smooth (Smoothness 0 = instant, 1 = lambat)
        -- Di sini kita pakai faktor lerp 1 - Smoothness
        local alpha = math.clamp(1 - CONFIG.Smoothness, 0, 1)
        if alpha <= 0 then alpha = 1 end
        cam.CFrame = cam.CFrame:Lerp(desired, alpha)

        -- Kalau FaceEnemy true → putar HRP menghadap musuh
        if CONFIG.FaceEnemy then
            local myChar, myHrp = getMyChar()
            if myHrp then
                local lookPos = Vector3.new(targetPos.X, myHrp.Position.Y, targetPos.Z)
                if (lookPos - myHrp.Position).Magnitude > 0.5 then
                    pcall(function()
                        myHrp.CFrame = CFrame.lookAt(myHrp.Position, lookPos)
                    end)
                end
            end
        end

        -- Update crosshair ke warna aktif
        if Runtime.crosshairDot then
            Runtime.crosshairDot.BackgroundColor3 = CONFIG.CrosshairColor
        end

        -- Log saat target berubah (biar user tahu siapa yang dikunci)
        if target.name ~= Runtime.lastTargetName then
            Runtime.lastTargetName = target.name
        end
    else
        -- Tidak ada target → JANGAN override kamera
        -- (biar kamera tetap bebas / tidak freeze)
        if Runtime.crosshairDot then
            -- Crosshair redup saat tidak ada target
            Runtime.crosshairDot.BackgroundColor3 = Color3.fromRGB(180, 80, 80)
        end
        Runtime.lastTargetName = ""
    end

    -- Kalau LockMouseCenter, paksa mouse ke tengah
    if CONFIG.LockMouseCenter then
        pcall(function()
            if UIS.MouseBehavior ~= Enum.MouseBehavior.LockCenter then
                UIS.MouseBehavior = Enum.MouseBehavior.LockCenter
            end
        end)
    end
end

-- ═══════════════════════════════════════════════════════
-- ACTIVATE / DEACTIVATE
-- ═══════════════════════════════════════════════════════
local function activate()
    if Runtime.on then return true end
    Runtime.on = true

    -- Buat crosshair
    createCrosshair()

    -- Bind ke RenderStep dengan priority Camera + 1
    -- (setelah camera di-update oleh game, tapi sebelum render)
    pcall(function()
        RunService:UnbindFromRenderStep(Runtime.renderBindName)
    end)
    RunService:BindToRenderStep(
        Runtime.renderBindName,
        Enum.RenderPriority.Camera.Value + 1,
        aimlockStep
    )

    -- Set mouse behavior jika perlu
    if CONFIG.LockMouseCenter then
        pcall(function()
            UIS.MouseBehavior = Enum.MouseBehavior.LockCenter
        end)
    end

    if DRX.Notify then
        DRX.Notify("🎯 Aimlock Kepala ON")
    end
    return true
end

local function deactivate()
    Runtime.on = false

    -- Unbind dari RenderStep
    pcall(function()
        RunService:UnbindFromRenderStep(Runtime.renderBindName)
    end)

    -- Hapus crosshair
    destroyCrosshair()

    -- Reset mouse behavior ke default
    pcall(function()
        UIS.MouseBehavior = Enum.MouseBehavior.Default
    end)

    -- Pastikan CameraType tetap Custom (jangan pernah Scriptable)
    local cam = workspace.CurrentCamera
    if cam then
        pcall(function()
            if cam.CameraType == Enum.CameraType.Scriptable then
                cam.CameraType = Enum.CameraType.Custom
            end
            local _, _, hum = getMyChar()
            if hum then
                cam.CameraSubject = hum
            end
        end)
    end

    Runtime.lastTargetName = ""

    if DRX.Notify then
        DRX.Notify("🎯 Aimlock Kepala OFF")
    end
end

-- ═══════════════════════════════════════════════════════
-- REGISTER KE HUB
-- ═══════════════════════════════════════════════════════
if DRX.RegisterFeature then
    DRX.RegisterFeature("AimLock", {
        ToggleKey = "AimLock",
        Activate = activate,
        Deactivate = deactivate,
    })
else
    DRX.StartAimLock = activate
    DRX.StopAimLock = deactivate
end

-- ═══════════════════════════════════════════════════════
-- EXPOSE UNTUK FITUR LAIN
-- ═══════════════════════════════════════════════════════
DRX.AimlockActive = function()
    return Runtime.on
end

DRX.AimlockGetTarget = function()
    if not Runtime.on then return nil end
    return findNearestEnemy()
end

print("[DRX][aimlock] features/aimlock.lua loaded.")