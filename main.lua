--========================================================
-- main.lua | DRX HUB V5.0 — LOADER UTAMA
-- Developer: Ralz
--
-- Cara pakai di Delta:
--   loadstring(game:HttpGet("https://raw.githubusercontent.com/USERNAME/Deadrails/main/main.lua"))()
--
-- ⚠️ GANTI "USERNAME" di bawah dengan username GitHub kamu (huruf kecil semua)
--========================================================

-- ═══════════════════════════════════════════════════════
-- 1. KONFIGURASI — WAJIB EDIT DI SINI
-- ═══════════════════════════════════════════════════════
local GITHUB_USER = "watieko265-create"          -- ← GANTI INI (contoh: "ralz123")
local GITHUB_REPO = "Scriptdesdrails"         -- ← nama repo kamu
local GITHUB_BRANCH = "main"            -- ← branch (biasanya "main")

-- ═══════════════════════════════════════════════════════
-- 2. BASE URL (jangan diubah)
-- ═══════════════════════════════════════════════════════
local BASE_URL = string.format(
    "https://raw.githubusercontent.com/%s/%s/%s/",
    GITHUB_USER, GITHUB_REPO, GITHUB_BRANCH
)

-- ═══════════════════════════════════════════════════════
-- 3. DAFTAR FILE (urutan WAJIB, jangan diacak)
-- ═══════════════════════════════════════════════════════
local FILES = {
    "core.lua",
    "features/sunshield.lua",
    "features/dupe.lua",
    "features/teleport.lua",
    "features/train.lua",
    "features/camera.lua",
    "features/aimlock.lua",
    "features/win.lua",
    "features/coin.lua",
    "ui.lua",
}

-- ═══════════════════════════════════════════════════════
-- 4. HUB GLOBAL (dibuat sebelum apapun di-load)
-- ═══════════════════════════════════════════════════════
_G.DRX = _G.DRX or {}

-- ═══════════════════════════════════════════════════════
-- 5. HELPER — HTTP GET dengan timeout & retry
-- ═══════════════════════════════════════════════════════
local function httpGet(url)
    -- Coba beberapa executor API (Delta, Xeno, Synapse, dll)
    local ok, res = pcall(function() return game:HttpGet(url) end)
    if ok and type(res) == "string" and #res > 0 then
        return res, nil
    end
    -- Fallback ke request/http_request kalau game:HttpGet gagal
    local reqFunc = request or http_request or (syn and syn.request) or (http and http.request)
    if reqFunc then
        local ok2, res2 = pcall(function()
            return reqFunc({ Url = url, Method = "GET" })
        end)
        if ok2 and res2 and res2.Body and #res2.Body > 0 then
            return res2.Body, nil
        end
        return nil, "HTTP request gagal"
    end
    return nil, "HTTP tidak didukung executor ini"
end

-- ═══════════════════════════════════════════════════════
-- 6. NOTIFIKASI (berbasis print + toast sederhana)
-- ═══════════════════════════════════════════════════════
local function log(msg, level)
    local prefix = level == "error" and "[DRX ERROR] " or level == "warn" and "[DRX WARN] " or "[DRX] "
    print(prefix .. msg)
end

local function toast(msg)
    -- Toast GUI sementara (tidak bergantung pada ui.lua)
    local ok, coreGui = pcall(function() return game:GetService("CoreGui") end)
    if not ok or not coreGui then return end
    if not coreGui:FindFirstChild("DRX_LoaderToast") then
        local gui = Instance.new("ScreenGui")
        gui.Name = "DRX_LoaderToast"
        gui.ResetOnSpawn = false
        gui.DisplayOrder = 999
        gui.IgnoreGuiInset = true
        gui.Parent = coreGui
    end
    local gui = coreGui:FindFirstChild("DRX_LoaderToast")
    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(0, 280, 0, 36)
    lbl.Position = UDim2.new(0.5, -140, 0, 20)
    lbl.BackgroundColor3 = Color3.fromRGB(16, 16, 24)
    lbl.BackgroundTransparency = 0.15
    lbl.TextColor3 = Color3.fromRGB(255, 255, 255)
    lbl.Text = "⚡ " .. msg
    lbl.TextSize = 13
    lbl.Font = Enum.Font.GothamBold
    lbl.Parent = gui
    local corner = Instance.new("UICorner", lbl)
    corner.CornerRadius = UDim.new(0, 8)
    local stroke = Instance.new("UIStroke", lbl)
    stroke.Color = Color3.fromRGB(35, 130, 255)
    stroke.Thickness = 1.5
    task.delay(2.2, function()
        if lbl and lbl.Parent then lbl:Destroy() end
    end)
end

-- ═══════════════════════════════════════════════════════
-- 7. VALIDASI KONFIGURASI
-- ═══════════════════════════════════════════════════════
if GITHUB_USER == "USERNAME" or GITHUB_USER == "" then
    warn("[DRX] USERNAME belum diganti! Edit main.lua lalu ganti 'USERNAME' dengan username GitHub kamu.")
    toast("❌ USERNAME belum diganti!")
    return
end

-- ═══════════════════════════════════════════════════════
-- 8. BANNER AWAL
-- ═══════════════════════════════════════════════════════
print("════════════════════════════════════════════════════════")
print("  DRX HUB V5.0 | KUDA PETIR MODULAR LOADER")
print("  Developer: Ralz")
print("  Repo     : " .. GITHUB_USER .. "/" .. GITHUB_REPO .. " (" .. GITHUB_BRANCH .. ")")
print("  Base URL : " .. BASE_URL)
print("════════════════════════════════════════════════════════")

toast("Memuat DRX HUB...")

-- ═══════════════════════════════════════════════════════
-- 9. LOAD SEMUA FILE BERURUTAN
-- ═══════════════════════════════════════════════════════
local loaded = 0
local failed = {}

for i, file in ipairs(FILES) do
    local url = BASE_URL .. file .. "?t=" .. tostring(os.time())
    -- Tambah ?t=... untuk bypass cache CDN GitHub (raw.githubusercontent cache 5 menit)

    log(string.format("Loading %d/%d: %s", i, #FILES, file))

    local content, err = httpGet(url)

    if not content then
        local msg = string.format("Gagal download %s: %s", file, tostring(err))
        log(msg, "error")
        table.insert(failed, {file = file, reason = tostring(err)})
        continue
    end

    if #content < 20 then
        local msg = string.format("%s kosong / terlalu pendek (%d bytes). Cek apakah file benar ada di GitHub.", file, #content)
        log(msg, "error")
        table.insert(failed, {file = file, reason = "empty/404"})
        continue
    end

    -- Deteksi 404 dari GitHub (biasanya HTML "404: Not Found")
    if content:sub(1, 15):lower():find("404") then
        local msg = string.format("%s → 404 Not Found. Cek path & nama file di GitHub (case-sensitive).", file)
        log(msg, "error")
        table.insert(failed, {file = file, reason = "404"})
        continue
    end

    local fn, compileErr = loadstring(content, "DRX/" .. file)

    if not fn then
        local msg = string.format("Syntax error di %s: %s", file, tostring(compileErr))
        log(msg, "error")
        table.insert(failed, {file = file, reason = "syntax: " .. tostring(compileErr)})
        continue
    end

    local okExec, execErr = pcall(fn)

    if not okExec then
        local msg = string.format("Runtime error di %s: %s", file, tostring(execErr))
        log(msg, "error")
        table.insert(failed, {file = file, reason = "runtime: " .. tostring(execErr)})
        continue
    end

    loaded = loaded + 1
    log(string.format("✅ %s loaded (%d bytes)", file, #content))
    task.wait(0.05) -- Jeda kecil agar tidak flood
end

-- ═══════════════════════════════════════════════════════
-- 10. RINGKASAN
-- ═══════════════════════════════════════════════════════
print("════════════════════════════════════════════════════════")
print(string.format("  Loaded  : %d/%d file berhasil", loaded, #FILES))
print(string.format("  Failed  : %d file gagal", #failed))
print("════════════════════════════════════════════════════════")

if #failed > 0 then
    print("  ── FILE GAGAL ──")
    for _, f in ipairs(failed) do
        print(string.format("  • %s → %s", f.file, f.reason))
    end
    toast("⚠️ " .. #failed .. " file gagal dimuat")
else
    toast("✅ DRX HUB siap digunakan!")
    print("[DRX] 🎉 Semua modul berhasil dimuat. UI akan muncul sebentar lagi.")
end

-- ═══════════════════════════════════════════════════════
-- 11. AUTO CLEANUP SAAT EXECUTE ULANG
-- ═══════════════════════════════════════════════════════
-- Kalau user execute ulang main.lua, hub lama tetap ada
-- tapi file di-reload; ui.lua sudah handle destroy GUI lama
-- (OldGui:Destroy() di ui.lua)

return _G.DRX
