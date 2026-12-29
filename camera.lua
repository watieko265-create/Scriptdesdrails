--========================================================
-- camera.lua | DRX HUB V5.0 | Fitur: Kamera Ketiga
-- Connect ke hub via _G.DRX (HandleToggle + Notify)
--========================================================

local Players    = game:GetService("Players")
local RunService = game:GetService("RunService")

-- 🔌 KABEL #1: ambil hub global (sama seperti ui.lua)
local DRX = _G.DRX or {}
_G.DRX = DRX

local Player = Players.LocalPlayer

--========================================================
-- KABEL #2: dispatcher HandleToggle
-- (aman kalau file lain juga pakai hub)
--========================================================
DRX.ToggleHandlers = DRX.ToggleHandlers or {}

if not DRX.HandleToggle then
    DRX.HandleToggle = function(key, state)
        local handler = DRX.ToggleHandlers[key]
        if handler then
            local ok, result = pcall(handler, state)
            if not ok then
                warn("[DRX] Error handler '"..tostring(key).."': "..tostring(result))
                return false
            end
            if result == false then return false end -- tolak toggle
        end
        return true
    end
end

--========================================================
-- STATE KAMERA
--========================================================
local camLocked = false
local BIND_NAME = "DRX_CamLock"      -- nama unik untuk BindToRenderStep
local savedMode, savedMin, savedMax  -- simpan setting asli game

local MIN_ZOOM = 8
local MAX_ZOOM = 16

-- Terapkan pengaturan kamera ketiga
local function applyThirdPerson()
    local char = Player.Character
    if not char then return end

    -- Ini yang bikin Roblox masuk mode third person klasik
    Player.CameraMode           = Enum.CameraMode.Classic
    Player.CameraMinZoomDistance = MIN_ZOOM
    Player.CameraMaxZoomDistance = MAX_ZOOM

    local cam = workspace.CurrentCamera
    if cam then
        cam.CameraType = Enum.CameraType.Custom
        local humanoid = char:FindFirstChildOfClass("Humanoid")
        if humanoid then
            cam.CameraSubject = humanoid -- lihat karakter sendiri
        end
    end
end

-- Dipaksa tiap frame (kalau game balikin ke first-person)
local function forceThirdPerson()
    if not camLocked then return end
    if Player.CameraMode ~= Enum.CameraMode.Classic then
        Player.CameraMode = Enum.CameraMode.Classic
    end
    if Player.CameraMaxZoomDistance < MAX_ZOOM then
        Player.CameraMaxZoomDistance = MAX_ZOOM
    end
    if Player.CameraMinZoomDistance < MIN_ZOOM then
        Player.CameraMinZoomDistance = MIN_ZOOM
    end
end

--========================================================
-- ENABLE / DISABLE
--========================================================
local function enableCamLock()
    if not camLocked then
        -- Simpan setting asli game (biar baliknya pas)
        savedMode = Player.CameraMode
        savedMin  = Player.CameraMinZoomDistance
        savedMax  = Player.CameraMaxZoomDistance
    end
    camLocked = true

    applyThirdPerson()

    -- RenderPriority.Camera + 100 = jalan SETELAH kamera game update
    -- jadi kita selalu menang lawan game yang paksa first-person
    pcall(function() RunService:UnbindFromRenderStep(BIND_NAME) end)
    RunService:BindToRenderStep(BIND_NAME,
        Enum.RenderPriority.Camera.Value + 100, forceThirdPerson)

    if DRX.Notify then DRX.Notify("Kamera Ketiga ON") end
end

local function disableCamLock()
    camLocked = false
    pcall(function() RunService:UnbindFromRenderStep(BIND_NAME) end)

    -- Kembalikan ke setting asli game
    if savedMode then Player.CameraMode           = savedMode end
    if savedMin  then Player.CameraMinZoomDistance = savedMin  end
    if savedMax  then Player.CameraMaxZoomDistance = savedMax  end

    if DRX.Notify then DRX.Notify("Kamera Ketiga OFF") end
end

--========================================================
-- KABEL #3: daftarkan handler ke hub
-- UI akan panggil ini otomatis lewat DRX.HandleToggle
--========================================================
DRX.ToggleHandlers.CamLock = function(state)
    if state then enableCamLock() else disableCamLock() end
    return true
end

--========================================================
-- KABEL #4: sinkron dengan state awal (kalau CamLock sudah ON duluan)
--========================================================
task.defer(function()
    task.wait(0.5)
    if DRX.ToggleState and DRX.ToggleState.CamLock and not camLocked then
        enableCamLock()
    end
end)

--========================================================
-- KABEL #5: respawn -> re-apply kamera
--========================================================
local prevOnChar = DRX.OnCharacterAdded
DRX.OnCharacterAdded = function()
    if prevOnChar then pcall(prevOnChar) end
    if camLocked then
        task.wait(0.25)
        applyThirdPerson()
    end
end

--========================================================
-- KABEL #6: cleanup saat GUI ditutup (via tombol ×)
--========================================================
local prevCleanup = DRX.CleanupBackend
DRX.CleanupBackend = function()
    if prevCleanup then pcall(prevCleanup) end
    disableCamLock()
end

print("[DRX] Modul Kamera Ketiga (CamLock) dimuat.")