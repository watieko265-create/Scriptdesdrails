--========================================================
-- main.lua | DRX HUB V5.0 — LOADER 5 FITUR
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

-- Bersihkan sesi lama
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

DRX.Notify = DRX.Notify or function(msg) print("[DRX] " .. tostring(msg)) end

function DRX.RegisterFeature(nameOrKey, opts)
    opts = opts or {}
    local key = opts.ToggleKey or opts.Key or nameOrKey
    local act = opts.Activate or opts.Start or opts.Enable
    local deact = opts.Deactivate or opts.Stop or opts.Disable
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

local ALIASES = {
    CamLock = {"Camera", "ThirdPerson"},
    AimLock = {"Aimlock", "Aimbot"},
    SunShield = {"Sunshield"},
    TrainSpeed = {"Train", "FastTrain"},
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
    if not h then
        local startFn = DRX["Start" .. key]
        local stopFn = DRX["Stop" .. key]
        if type(startFn) == "function" or type(stopFn) == "function" then
            h = function(st)
                if st then
                    if startFn then local ok, r = pcall(startFn); return ok and r ~= false end
                else
                    if stopFn then local ok, r = pcall(stopFn); return ok and r ~= false end
                end
                return true
            end
        end
    end
    if not h then
        if state and DRX.Notify then DRX.Notify("Modul " .. tostring(key) .. " belum terhubung") end
        return false
    end
    local ok, res = pcall(h, state)
    if not ok then
        warn("[DRX] Handler '" .. tostring(key) .. "' error: " .. tostring(res))
        return false
    end
    return res ~= false
end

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

-- Urutan: ui dulu -> dupe -> fitur
local FILES = {
    "ui.lua",
    "dupe.lua",
    "camera.lua",
    "aimlock.lua",
    "sunshield.lua",
    "train.lua",
}

print("════════════════════════════════════════════════════════")
print("  DRX HUB V5.0 | LOADER 5 FITUR")
print("════════════════════════════════════════════════════════")

local loaded, failed = 0, 0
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
if DRX.Notify then
    if failed == 0 then DRX.Notify("DRX HUB siap! 5 fitur aktif 🎉")
    else DRX.Notify("⚠️ " .. failed .. " modul gagal") end
end
return DRX
