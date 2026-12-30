--========================================================
-- main.lua | DRX HUB V5.0 — LOADER 5 FITUR + ECS CORE
--========================================================

local GITHUB_USER   = "watieko265-create"
local GITHUB_REPO   = "Scriptdesdrails"
local GITHUB_BRANCH = "main"

local BASE_URL = string.format(
    "https://raw.githubusercontent.com/%s/%s/refs/heads/%s/",
    GITHUB_USER, GITHUB_REPO, GITHUB_BRANCH
)

local RunService = game:GetService("RunService")
local Players = game:GetService("Players")

if _G.DRX and _G.DRX._Loaded then
    pcall(function()
        if _G.DRX.CleanupBackend then _G.DRX.CleanupBackend() end
    end)
    pcall(function()
        if _G.DRX.Gui then _G.DRX.Gui:Destroy() end
    end)
    for _, name in ipairs({"DRX_CamLock", "DRX_Aimlock_Target"}) do
        pcall(function() RunService:UnbindFromRenderStep(name) end)
    end
    pcall(function()
        local pg = Players.LocalPlayer:FindFirstChild("PlayerGui")
        if pg then
            for _, gname in ipairs({"DRX_AimlockCrosshair", "DRX_HUB_V5", "DRX_HUB_V4"}) do
                local g = pg:FindFirstChild(gname)
                if g then g:Destroy() end
            end
        end
    end)
    local shadow = workspace:FindFirstChild("DRX_ShadowBody")
    if shadow then shadow:Destroy() end
end

_G.DRX = {}
local DRX = _G.DRX
DRX._Loaded = true
DRX.Player = Players.LocalPlayer
DRX.PlayerGui = DRX.Player:WaitForChild("PlayerGui")
DRX.RunService = RunService
DRX.RS = game:GetService("ReplicatedStorage")

DRX.ToggleState = {
    CamLock = false, AimLock = false, SunShield = false, TrainSpeed = false
}
DRX.ToggleHandlers = {}
DRX.Notify = function(msg) print("[DRX] " .. tostring(msg)) end

local function httpGet(url)
    local ok, res = pcall(function() return game:HttpGet(url) end)
    if ok and type(res) == "string" and #res > 0 then return res end
    local reqFunc = request or http_request or (syn and syn.request) or (http and http.request)
    if reqFunc then
        local ok2, res2 = pcall(function() return reqFunc({Url = url, Method = "GET"}) end)
        if ok2 and res2 and res2.Body and #res2.Body > 0 then return res2.Body end
    end
    return nil
end

local function loadFile(file)
    local url = BASE_URL .. file .. "?t=" .. tostring(os.time()) .. "_" .. math.random(1000, 9999)
    local content = httpGet(url)
    if not content or #content < 20 or content:sub(1, 15):lower():find("404") then
        return false, "404/kosong"
    end
    local fn, cerr = loadstring(content, "DRX/" .. file)
    if not fn then return false, "syntax: " .. tostring(cerr) end
    local ok, rerr = pcall(fn)
    if not ok then return false, "runtime: " .. tostring(rerr) end
    return true, #content
end

-- 1) Load core.lua dulu supaya DRX.ECS & remote terbentuk
local okCore, infoCore = loadFile("core.lua")
if okCore then print("[DRX] ✅ core.lua (" .. tostring(infoCore) .. " bytes)")
else warn("[DRX] ❌ core.lua: " .. tostring(infoCore)) end

-- 2) Simpan fungsi core sebelum dibridge
local coreHandleToggle = DRX.HandleToggle
local coreRegisterFeature = DRX.RegisterFeature

DRX.RegisterFeature = function(nameOrKey, opts)
    opts = opts or {}
    local key = opts.ToggleKey or opts.Key or nameOrKey
    local act = opts.Activate or opts.Start or opts.Enable
    local deact = opts.Deactivate or opts.Stop or opts.Disable
    if act or deact then
        DRX.ToggleHandlers[key] = function(state)
            if state then
                if act then local ok, r = pcall(act); return ok and r ~= false end
                return true
            else
                if deact then local ok, r = pcall(deact); return ok and r ~= false end
                return true
            end
        end
        DRX.ToggleHandlers[nameOrKey] = DRX.ToggleHandlers[key]
    end
    if type(coreRegisterFeature) == "function" and coreRegisterFeature ~= DRX.RegisterFeature then
        pcall(coreRegisterFeature, nameOrKey, opts)
    end
end

local ALIASES = {
    Teleport   = {"TeleportMap","Tp"},
    TrainSpeed = {"Train","FastTrain"},
    SunShield  = {"Sunshield"},
    CamLock    = {"Camera","ThirdPerson"},
    AimLock    = {"Aimlock","Aimbot"},
}

function DRX.HandleToggle(key, state)
    local h = DRX.ToggleHandlers[key]
    if not h then
        local lower = string.lower(key)
        for k, fn in pairs(DRX.ToggleHandlers) do
            if string.lower(k) == lower then h = fn; break end
        end
    end
    if not h then
        for _, alt in ipairs(ALIASES[key] or {}) do
            if DRX.ToggleHandlers[alt] then h = DRX.ToggleHandlers[alt]; break end
        end
    end
    if h then
        local ok, res = pcall(h, state)
        if not ok then
            warn("[DRX] Handler '" .. tostring(key) .. "' error: " .. tostring(res))
            return false
        end
        return res ~= false
    end
    if type(coreHandleToggle) == "function" and coreHandleToggle ~= DRX.HandleToggle then
        local ok, res = pcall(coreHandleToggle, key, state)
        if ok and res ~= false then return true end
    end
    if state and DRX.Notify then DRX.Notify("Modul " .. tostring(key) .. " belum terhubung") end
    return false
end

local FILES = {
    "ui.lua",
    "dupe.lua",
    "camera.lua",
    "aimlock.lua",
    "sunshield.lua",
    "train.lua",
}

print("════════════════════════════════════════════════════════")
print("  DRX HUB V5.0 | LOADER 5 FITUR + ECS")
print("════════════════════════════════════════════════════════")

local loaded, failed = okCore and 1 or 0, (not okCore) and 1 or 0
for i, file in ipairs(FILES) do
    local ok, info = loadFile(file)
    if ok then
        loaded = loaded + 1
        print(string.format("[DRX] ✅ %s (%d bytes)", file, info))
    else
        failed = failed + 1
        warn("[DRX] ❌ " .. file .. ": " .. tostring(info))
    end
    task.wait(0.08)
end

print(string.format("[DRX] Selesai. Loaded: %d | Failed: %d", loaded, failed))
return DRX
