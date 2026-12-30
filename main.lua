--========================================================
-- main.lua | DRX HUB V5.0 — LOADER UTAMA
-- Repo: watieko265-create/Scriptdesdrails
--========================================================

local GITHUB_USER   = "watieko265-create"
local GITHUB_REPO   = "Scriptdesdrails"
local GITHUB_BRANCH = "main"

local BASE_URL = string.format(
    "https://raw.githubusercontent.com/%s/%s/refs/heads/%s/",
    GITHUB_USER, GITHUB_REPO, GITHUB_BRANCH
)

-- Bersihkan sesi lama kalau user execute ulang
if _G.DRX and _G.DRX._Loaded then
    pcall(function()
        if _G.DRX.CleanupBackend then _G.DRX.CleanupBackend() end
    end)
    pcall(function()
        if _G.DRX.Gui then _G.DRX.Gui:Destroy() end
    end)
    for _, name in ipairs({"DRX_CamLock", "DRX_Aimlock_Target"}) do
        pcall(function()
            game:GetService("RunService"):UnbindFromRenderStep(name)
        end)
    end
    pcall(function()
        local pg = game:GetService("Players").LocalPlayer:FindFirstChild("PlayerGui")
        if pg then
            for _, guiName in ipairs({"DRX_AimlockCrosshair", "DRX_HUB_V5", "DRX_HUB_V4"}) do
                local g = pg:FindFirstChild(guiName)
                if g then g:Destroy() end
            end
        end
    end)
end

_G.DRX = {}
local DRX = _G.DRX
DRX._Loaded = true

DRX.ToggleState = DRX.ToggleState or {
    Farm = false, Win = false, Coin = false,
    Teleport = false, SunShield = false,
    TrainSpeed = false, CamLock = false, AimLock = false
}
DRX.ToggleHandlers = DRX.ToggleHandlers or {}

local function fallbackNotify(msg)
    print("[DRX] " .. tostring(msg))
end
DRX.Notify = DRX.Notify or fallbackNotify

function DRX.RegisterFeature(key, opts)
    opts = opts or {}
    local tkey = opts.ToggleKey or key
    DRX.ToggleHandlers[tkey] = function(state)
        if state then
            if opts.Activate then return opts.Activate() end
        else
            if opts.Deactivate then return opts.Deactivate() end
        end
        return true
    end
end

local function findHandler(key)
    local h = DRX.ToggleHandlers[key]
    if h then return h end

    local lower = string.lower(key)
    for k, fn in pairs(DRX.ToggleHandlers) do
        if string.lower(k) == lower then return fn end
    end

    local aliases = {
        Farm       = {"AutoBond", "AutoFarm", "Core"},
        Win        = {"AutoWin"},
        Coin       = {"Dupe", "AutoCoin"},
        Teleport   = {"Tp", "DestinationTP"},
        SunShield  = {"Sunshield", "VampireShield"},
        TrainSpeed = {"Train", "FastTrain"},
        CamLock    = {"Camera", "ThirdPerson"},
        AimLock    = {"Aimlock", "Aimbot"},
    }
    for _, alt in ipairs(aliases[key] or {}) do
        if DRX.ToggleHandlers[alt] then return DRX.ToggleHandlers[alt] end
    end

    local startFn = DRX["Start" .. key] or DRX["Start" .. key .. "Lock"]
    local stopFn  = DRX["Stop" .. key] or DRX["Stop" .. key .. "Lock"]
    if startFn or stopFn then
        return function(state)
            if state then
                if startFn then return startFn() end
            else
                if stopFn then return stopFn() end
            end
            return true
        end
    end
    return nil
end

function DRX.HandleToggle(key, state)
    local h = findHandler(key)
    if h then
        local ok, res = pcall(h, state)
        if not ok then
            warn("[DRX] Handler '" .. tostring(key) .. "' error: " .. tostring(res))
            return false
        end
        return res ~= false
    end

    if type(rawget(DRX, "_ExternalHandleToggle")) == "function" then
        local ok, res = pcall(rawget(DRX, "_ExternalHandleToggle"), key, state)
        if ok then return res ~= false end
    end

    if state == true and DRX.Notify then
        DRX.Notify("Modul " .. tostring(key) .. " belum terhubung / gagal dimuat")
    end
    return false
end

-- URUTAN PENTING: core dulu, ui, dupe (buat SpawnItemSmart), baru fitur lain
local FILES = {
    {name = "core.lua",      optional = false},
    {name = "ui.lua",        optional = false},
    {name = "dupe.lua",      optional = false},
    {name = "camera.lua",    optional = false},
    {name = "aimlock.lua",   optional = false},
    {name = "sunshield.lua", optional = false},
    {name = "teleport.lua",  optional = false},
    {name = "train.lua",     optional = false},
    {name = "autobond.lua",  optional = true},
    {name = "win.lua",       optional = true},
    {name = "coin.lua",      optional = true},
}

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

print("════════════════════════════════════════════════════════")
print("  DRX HUB V5.0 | LOADER UTAMA")
print("  Repo : " .. GITHUB_USER .. "/" .. GITHUB_REPO .. " (" .. GITHUB_BRANCH .. ")")
print("════════════════════════════════════════════════════════")

local loaded, failed, skipped = 0, 0, 0
for i, entry in ipairs(FILES) do
    local file = entry.name
    local url = BASE_URL .. file .. "?t=" .. tostring(os.time()) .. "_" .. i
    local content = httpGet(url)

    if not content or #content < 20 or content:sub(1, 15):lower():find("404") then
        if entry.optional then
            skipped = skipped + 1
            print("[DRX] ⏭️ " .. file .. " (opsional/tidak ada — dilewati)")
        else
            failed = failed + 1
            warn("[DRX] ❌ Gagal ambil " .. file .. " (404/kosong). Cek nama file di repo root.")
        end
    else
        local fn, compileErr = loadstring(content, "DRX/" .. file)
        if not fn then
            failed = failed + 1
            warn("[DRX] ❌ Syntax error di " .. file .. ": " .. tostring(compileErr))
        else
            local okExec, execErr = pcall(fn)
            if not okExec then
                failed = failed + 1
                warn("[DRX] ❌ Runtime error di " .. file .. ": " .. tostring(execErr))
            else
                loaded = loaded + 1
                print(string.format("[DRX] ✅ %s (%d bytes)", file, #content))
            end
        end
    end
    task.wait(0.05)
end

print("════════════════════════════════════════════════════════")
print(string.format("  Loaded: %d | Skipped: %d | Failed: %d", loaded, skipped, failed))
print("════════════════════════════════════════════════════════")

if failed == 0 then
    if DRX.Notify then DRX.Notify("DRX HUB siap digunakan! 🎉") end
else
    if DRX.Notify then DRX.Notify("⚠️ " .. failed .. " modul gagal dimuat, cek konsol.") end
end

return DRX
