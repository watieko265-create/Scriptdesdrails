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

-- ═══════════════════════════════════════════════════════
-- 1. HUB GLOBAL + DISPATCHER (biar semua modul nyambung)
-- ═══════════════════════════════════════════════════════
local DRX = _G.DRX or {}
_G.DRX = DRX

DRX.ToggleState = DRX.ToggleState or {
    Farm = false, Win = false, Coin = false,
    Teleport = false, SunShield = false,
    TrainSpeed = false, CamLock = false, AimLock = false
}
DRX.ToggleHandlers = DRX.ToggleHandlers or {}

-- Fallback notify kalau modul jalan sebelum ui.lua
local function fallbackNotify(msg)
    print("[DRX] " .. tostring(msg))
end
DRX.Notify = DRX.Notify or fallbackNotify

-- Cari handler dengan toleransi huruf besar/kecil & alias nama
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
    return nil
end

local function dispatcher(key, state)
    local handler = findHandler(key)
    if handler then
        local ok, res = pcall(handler, state)
        if not ok then
            warn("[DRX] Handler '" .. tostring(key) .. "' error: " .. tostring(res))
            return false
        end
        return res ~= false
    end

    -- Dukungan modul gaya lama yang set DRX.HandleToggle langsung
    local ext = rawget(DRX, "_ExternalHandleToggle")
    if type(ext) == "function" then
        local ok, res = pcall(ext, key, state)
        if not ok then
            warn("[DRX] HandleToggle error: " .. tostring(res))
            return false
        end
        return res ~= false
    end

    if state == true then
        if DRX.Notify then
            DRX.Notify("Modul " .. tostring(key) .. " belum terhubung / gagal dimuat")
        end
        return false -- tolak ON kalau modulnya nggak ada
    end
    return true
end

-- Metatable: HandleToggle, OnCharacterAdded, CleanupBackend aman dari timpa-menimpa
setmetatable(DRX, {
    __index = function(t, k)
        if k == "HandleToggle"      then return dispatcher end
        if k == "OnCharacterAdded"  then return rawget(t, "_OnChar") end
        if k == "CleanupBackend"    then return rawget(t, "_Cleanup") end
        return rawget(t, k)
    end,
    __newindex = function(t, k, v)
        if k == "HandleToggle" then
            rawset(t, "_ExternalHandleToggle", v)
        elseif k == "OnCharacterAdded" or k == "CleanupBackend" then
            local field = (k == "OnCharacterAdded") and "_OnChar" or "_Cleanup"
            local prev = rawget(t, field)
            if type(v) == "function" then
                rawset(t, field, function(...)
                    if type(prev) == "function" then pcall(prev, ...) end
                    pcall(v, ...)
                end)
            end
        else
            rawset(t, k, v)
        end
    end
})

-- ═══════════════════════════════════════════════════════
-- 2. DAFTAR MODUL (semua di root repo, ui.lua WAJIB PERTAMA)
-- ═══════════════════════════════════════════════════════
local FILES = {
    {name = "ui.lua",        optional = false},
    {name = "core.lua",      optional = false},
    {name = "sunshield.lua", optional = false},
    {name = "dupe.lua",      optional = false},
    {name = "teleport.lua",  optional = false},
    {name = "train.lua",     optional = false},
    {name = "camera.lua",    optional = false},
    {name = "aimlock.lua",   optional = false},
    {name = "win.lua",       optional = true},
    {name = "coin.lua",      optional = true},
    {name = "autobond.lua",  optional = true},
}

-- ═══════════════════════════════════════════════════════
-- 3. HELPER HTTP (anti-cache pake ?t=timestamp)
-- ═══════════════════════════════════════════════════════
local function httpGet(url)
    local ok, res = pcall(function() return game:HttpGet(url) end)
    if ok and type(res) == "string" and #res > 0 then
        return res
    end
    local reqFunc = request or http_request or (syn and syn.request) or (http and http.request)
    if reqFunc then
        local ok2, res2 = pcall(function()
            return reqFunc({ Url = url, Method = "GET" })
        end)
        if ok2 and res2 and res2.Body and #res2.Body > 0 then
            return res2.Body
        end
    end
    return nil
end

-- ═══════════════════════════════════════════════════════
-- 4. LOAD SEMUA FILE
-- ═══════════════════════════════════════════════════════
print("════════════════════════════════════════════════════════")
print("  DRX HUB V5.0 | KUDA PETIR MODULAR LOADER")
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
            print("[DRX] ⏭️  " .. file .. " (opsional, tidak ada di repo — dilewati)")
        else
            failed = failed + 1
            warn("[DRX] ❌ Gagal ambil " .. file .. " (404/kosong). Cek nama file di repo root.")
        end
        continue
    end

    local fn, compileErr = loadstring(content, "DRX/" .. file)
    if not fn then
        failed = failed + 1
        warn("[DRX] ❌ Syntax error di " .. file .. ": " .. tostring(compileErr))
        continue
    end

    local okExec, execErr = pcall(fn)
    if not okExec then
        failed = failed + 1
        warn("[DRX] ❌ Runtime error di " .. file .. ": " .. tostring(execErr))
        continue
    end

    loaded = loaded + 1
    print(string.format("[DRX] ✅ %s (%d bytes)", file, #content))
    task.wait(0.05)
end

print("════════════════════════════════════════════════════════")
print(string.format("  Loaded: %d | Skipped: %d | Failed: %d", loaded, skipped, failed))
print("════════════════════════════════════════════════════════")

if failed == 0 then
    if DRX.Notify then DRX.Notify("DRX HUB siap digunakan! 🎉") end
    print("[DRX] 🎉 Semua modul siap. Klik logo 🐎⚡ DRX HUB untuk buka menu.")
else
    if DRX.Notify then DRX.Notify("⚠️ " .. failed .. " modul gagal dimuat, cek konsol.") end
end

return DRX
