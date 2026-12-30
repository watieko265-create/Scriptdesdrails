--========================================================
-- camera.lua | DRX HUB V5.0 | Kamera Ketiga (support ShadowBody)
--========================================================

local Players    = game:GetService("Players")
local RunService = game:GetService("RunService")

local DRX = _G.DRX or {}
_G.DRX = DRX

local Player = Players.LocalPlayer
DRX.ToggleHandlers = DRX.ToggleHandlers or {}

local camLocked = false
local BIND_NAME = "DRX_CamLock"
local savedMode, savedMin, savedMax
local modeConn = nil

local MIN_ZOOM, MAX_ZOOM, DIST, FOCUS_HEIGHT = 8, 16, 9, 1.0

local function getActiveParts()
    local char
    if DRX.GetActiveCharacter then
        char = DRX.GetActiveCharacter()
    end
    if not char then
        char = workspace:FindFirstChild("DRX_ShadowBody") or Player.Character
    end
    if not char then return nil end
    local hrp = char:FindFirstChild("HumanoidRootPart")
    local hum = char:FindFirstChildOfClass("Humanoid")
    local head = char:FindFirstChild("Head") or hrp
    return char, hrp, hum, head
end

local function forceProps()
    if Player.CameraMode ~= Enum.CameraMode.Classic then
        Player.CameraMode = Enum.CameraMode.Classic
    end
    if Player.CameraMinZoomDistance < MIN_ZOOM then
        Player.CameraMinZoomDistance = MIN_ZOOM
    end
    if Player.CameraMaxZoomDistance < MAX_ZOOM then
        Player.CameraMaxZoomDistance = MAX_ZOOM
    end
end

local function applyCameraStep()
    if not camLocked then return end
    -- Jika Aimlock sedang aktif dan mengunci target, biarkan Aimlock yang atur kamera (priority +300)
    if DRX.ToggleState and DRX.ToggleState.AimLock and DRX.AimlockGetTarget and DRX.AimlockGetTarget() then
        forceProps()
        return
    end

    forceProps()
    local char, hrp, hum, head = getActiveParts()
    if not char or not hrp or not hum or not head then return end

    local cam = workspace.CurrentCamera
    if not cam then return end
    if cam.CameraSubject ~= hum then cam.CameraSubject = hum end

    local focusPos = head.Position + Vector3.new(0, FOCUS_HEIGHT, 0)
    local lookDir = cam.CFrame.LookVector
    if lookDir.Magnitude < 0.05 then
        lookDir = hrp.CFrame.LookVector
    else
        lookDir = lookDir.Unit
    end

    local desiredPos = focusPos - lookDir * DIST
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Blacklist
    params.FilterDescendantsInstances = {char, Player.Character}
    local ray = workspace:Raycast(focusPos, desiredPos - focusPos, params)
    if ray then
        desiredPos = ray.Position + ray.Normal * 0.5
    end

    cam.CFrame = CFrame.lookAt(desiredPos, focusPos, Vector3.new(0, 1, 0))
end

local function enableCamLock()
    if camLocked then return true end
    savedMode = Player.CameraMode
    savedMin  = Player.CameraMinZoomDistance
    savedMax  = Player.CameraMaxZoomDistance
    camLocked = true

    forceProps()
    local _, _, hum = getActiveParts()
    local cam = workspace.CurrentCamera
    if cam and hum then
        cam.CameraType = Enum.CameraType.Custom
        cam.CameraSubject = hum
    end

    if not modeConn then
        modeConn = Player:GetPropertyChangedSignal("CameraMode"):Connect(function()
            if camLocked then Player.CameraMode = Enum.CameraMode.Classic end
        end)
    end

    pcall(function() RunService:UnbindFromRenderStep(BIND_NAME) end)
    RunService:BindToRenderStep(BIND_NAME, Enum.RenderPriority.Camera.Value + 100, applyCameraStep)

    if DRX.Notify then DRX.Notify("Kamera Ketiga ON") end
    return true
end

local function disableCamLock()
    camLocked = false
    pcall(function() RunService:UnbindFromRenderStep(BIND_NAME) end)
    if modeConn then modeConn:Disconnect(); modeConn = nil end
    if savedMode then Player.CameraMode = savedMode end
    if savedMin then Player.CameraMinZoomDistance = savedMin end
    if savedMax then Player.CameraMaxZoomDistance = savedMax end
    if DRX.Notify then DRX.Notify("Kamera Ketiga OFF") end
    return true
end

DRX.ToggleHandlers.CamLock = function(state)
    if state then return enableCamLock() else return disableCamLock() end
end

local prevCleanup = DRX.CleanupBackend
DRX.CleanupBackend = function(...)
    if prevCleanup then pcall(prevCleanup, ...) end
    disableCamLock()
end

print("[DRX] Modul Kamera Ketiga (CamLock) dimuat.")
