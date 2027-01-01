--========================================================
-- ui.lua | DRX HUB V6.1 | NEON RAIL UI
-- Fitur: Kamera Ketiga, Aimlock, Sun Shield, Kereta Cepat,
--        Mode Survivalist, Lari Cepat, Bring Item
--========================================================

local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local Stats = game:GetService("Stats")

local Player = Players.LocalPlayer
local PlayerGui = Player:WaitForChild("PlayerGui")

local DRX = _G.DRX or {}
_G.DRX = DRX

local CONFIG = {
    Developer = "Ralz",
    Since = "29 December 2026",
    SupportedGame = "Dead Rails (Roblox)",
    Version = "6.1",
    WalkSpeed = 24,      -- kecepatan jalan saat fitur ON (normal Roblox: 16)
    Lightning = false,   -- true = kilat saat fitur dinyalakan (gaya lama)
}

local rgb = Color3.fromRGB
local function Palette(bg, side, panel, panel2, accent, muted, border)
    return {
        Background = bg, Sidebar = side, Panel = panel, Panel2 = panel2,
        Accent = accent, Muted = muted, Border = border, Text = rgb(245, 249, 255)
    }
end

local ThemeOrder = {"Electric Blue", "Purple", "Red", "Green"}
local Themes = {
    ["Electric Blue"] = Palette(rgb(4,14,33), rgb(8,22,46), rgb(9,25,52), rgb(27,45,76), rgb(0,212,255), rgb(160,185,220), rgb(40,70,115)),
    Purple = Palette(rgb(15,10,29), rgb(22,15,39), rgb(31,23,52), rgb(51,38,78), rgb(175,110,255), rgb(185,168,210), rgb(85,58,120)),
    Red = Palette(rgb(25,10,14), rgb(36,14,19), rgb(49,21,28), rgb(75,34,42), rgb(255,65,85), rgb(205,165,173), rgb(110,47,58)),
    Green = Palette(rgb(6,20,17), rgb(10,29,23), rgb(14,40,31), rgb(28,62,48), rgb(40,225,145), rgb(155,195,175), rgb(40,95,70))
}

-- Daftar item Bring Item (dicocokkan di dupe.lua untuk ID/EN)
local Items = {
    {"⚫", "Batu Bara"}, {"🩹", "Perban"}, {"🧪", "Minyak Ular"}, {"🔫", "Pistol Revolver"},
    {"💥", "Shotgun"}, {"🎯", "Rifle"}, {"📦", "Revolver Ammo"}, {"📦", "Shotgun Shells"},
    {"📦", "Rifle Ammo"}, {"🔥", "Molotov"}, {"🧨", "Dynamite"}, {"🥇", "Gold Bar"}
}

local Words = {
    ID = {
        Information = "Information", MainMenu = "Main Menu", BringItem = "Bring Item", Setting = "Setting",
        Developer = "Developer", Since = "Dibuat Sejak", Game = "Game Tersedia", Version = "Versi",
        CamLock = "Kamera Ketiga", CamLockDesc = "Tampilkan karakter dari belakang.",
        AimLock = "Aimlock Kepala", AimLockDesc = "Mengunci bidikan ke kepala musuh.",
        SunShield = "Sun Shield Vampir", SunShieldDesc = "Kebal sinar matahari + Minyak Ular & Perban.",
        TrainSpeed = "Kereta Cepat", TrainSpeedDesc = "Target kecepatan kereta 125 km/jam.",
        Survival = "Mode Survivalist", SurvivalDesc = "Info HP, pengingat heal, panah musuh belakang.",
        WalkSpeed = "Jalan Cepat", WalkSpeedDesc = "Gerak lebih cepat tanpa Minyak Ular.",
        SpeedLevel = "Kecepatan Jalan",
        Search = "Cari nama item...", NotFound = "Item tidak ditemukan.",
        Theme = "Warna Tema", Language = "Bahasa", Loading = "Memuat..."
    },
    EN = {
        Information = "Information", MainMenu = "Main Menu", BringItem = "Bring Item", Setting = "Setting",
        Developer = "Developer", Since = "Created Since", Game = "Supported Game", Version = "Version",
        CamLock = "Third Person", CamLockDesc = "Third person camera view.",
        AimLock = "Head Aimlock", AimLockDesc = "Lock aim to enemy head.",
        SunShield = "Vampire Sun Shield", SunShieldDesc = "Immune to sunlight + Snake Oil & Bandage.",
        TrainSpeed = "Fast Train", TrainSpeedDesc = "Train speed target 125 km/h.",
        Survival = "Survivalist Mode", SurvivalDesc = "HP info, heal reminder, rear enemy arrow.",
        WalkSpeed = "Walk Speed", WalkSpeedDesc = "Move faster without Snake Oil.",
        SpeedLevel = "Walk Speed Level",
        Search = "Search item name...", NotFound = "No item found.",
        Theme = "Theme Color", Language = "Language", Loading = "Loading..."
    }
}

local Language, CurrentTheme, CurrentPage = "ID", "Electric Blue", "MainMenu"
local Theme = Themes[CurrentTheme]

DRX.ToggleState = DRX.ToggleState or {}
local ToggleState = DRX.ToggleState

local function T(id) return Words[Language][id] or id end

local function Make(className, properties, parent)
    local object = Instance.new(className)
    for property, value in pairs(properties) do object[property] = value end
    object.Parent = parent
    return object
end

local function Tween(object, time, goal, style, direction)
    local tween = TweenService:Create(object, TweenInfo.new(
        time, style or Enum.EasingStyle.Quart, direction or Enum.EasingDirection.Out), goal)
    tween:Play()
    return tween
end

-- ═══ jalan cepat ═══
local speedConn, speedHum, speedBefore

local function stopSpeed()
    if speedConn then speedConn:Disconnect() speedConn = nil end
    if speedHum and speedBefore then
        pcall(function() speedHum.WalkSpeed = speedBefore end)
    end
    speedHum, speedBefore = nil, nil
    ToggleState.WalkSpeed = false
    return true
end

local function startSpeed()
    if speedConn then return true end
    speedConn = RunService.Heartbeat:Connect(function()
        local char = Player.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if not hum then return end
        if hum ~= speedHum then speedHum, speedBefore = hum, nil end
        -- 0 = game sedang menahan karaktermu, jangan dipaksa
        -- kalau game memberi kecepatan lebih tinggi (lari), dibiarkan
        if hum.WalkSpeed > 0 and hum.WalkSpeed < CONFIG.WalkSpeed then
            if hum.WalkSpeed ~= speedBefore then speedBefore = hum.WalkSpeed end
            hum.WalkSpeed = CONFIG.WalkSpeed
        end
    end)
    return true
end

-- ═══ bersihkan versi lama ═══
if DRX.UICleanup then pcall(DRX.UICleanup) end
for _, name in ipairs({"DRX_HUB_V4", "DRX_HUB_V5", "DRX_HUB_V6"}) do
    local old = PlayerGui:FindFirstChild(name)
    if old then old:Destroy() end
end

local Gui = Make("ScreenGui", {
    Name = "DRX_HUB_V6", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 100,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling
}, PlayerGui)
DRX.Gui = Gui

local Connections = {}
DRX.Connections = DRX.Connections or {}
DRX.UICleanup = function()
    stopSpeed()
    for _, c in ipairs(Connections) do c:Disconnect() end
    Connections = {}
    Gui:Destroy()
end

-- ═══ skala: ukuran desain 1620 x 757, disesuaikan layar HP ═══
local S = 0.45
local function computeScale()
    local cam = workspace.CurrentCamera
    local v = cam and cam.ViewportSize or Vector2.new(800, 360)
    S = math.min(v.X * 0.88 / 1620, v.Y * 0.84 / 757, 0.65)
end
local function P(x, y) return UDim2.fromOffset(x * S, y * S) end
local function FS(n) return math.max(8, math.floor(n * S + 0.5)) end

local function Corner(parent, radius)
    return Make("UICorner", {CornerRadius = UDim.new(0, radius * S)}, parent)
end
local function Round(parent)
    return Make("UICorner", {CornerRadius = UDim.new(1, 0)}, parent)
end
local function Stroke(parent, color, thickness, transparency)
    return Make("UIStroke", {
        Color = color, Thickness = math.max(1, thickness * S), Transparency = transparency or 0,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    }, parent)
end

local function Box(parent, x, y, w, h, color, radius, transparency)
    local f = Make("Frame", {
        Position = P(x, y), Size = P(w, h), BackgroundColor3 = color,
        BackgroundTransparency = transparency or 0, BorderSizePixel = 0
    }, parent)
    if radius then Corner(f, radius) end
    return f
end

local function Label(parent, text, size, x, y, w, h, color, font, align)
    return Make("TextLabel", {
        BackgroundTransparency = 1, Position = P(x, y), Size = P(w, h),
        Text = text, TextSize = FS(size), Font = font or Enum.Font.GothamMedium,
        TextColor3 = color or Theme.Text, TextXAlignment = align or Enum.TextXAlignment.Left,
        TextWrapped = true
    }, parent)
end

local function Button(parent, x, y, w, h, color, radius, text, size)
    local b = Make("TextButton", {
        Position = P(x, y), Size = P(w, h), BackgroundColor3 = color, BorderSizePixel = 0,
        AutoButtonColor = false, Text = text or "", TextSize = FS(size or 26),
        Font = Enum.Font.GothamBold, TextColor3 = Theme.Text
    }, parent)
    Corner(b, radius)
    return b
end

-- ═══ ikon digambar dari garis & lingkaran (tanpa upload gambar) ═══
local function Line(parent, x1, y1, x2, y2, thick, color)
    local dx, dy = x2 - x1, y2 - y1
    local f = Make("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5), Position = P((x1 + x2) / 2, (y1 + y2) / 2),
        Size = P(math.sqrt(dx * dx + dy * dy) + thick, thick),
        Rotation = math.deg(math.atan2(dy, dx)), BackgroundColor3 = color, BorderSizePixel = 0
    }, parent)
    Round(f)
    return f
end

local function Path(parent, points, thick, color, closed)
    for i = 1, #points - 1 do
        Line(parent, points[i][1], points[i][2], points[i + 1][1], points[i + 1][2], thick, color)
    end
    if closed then
        Line(parent, points[#points][1], points[#points][2], points[1][1], points[1][2], thick, color)
    end
end

local function Ring(parent, cx, cy, r, thick, color)
    local f = Make("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5), Position = P(cx, cy), Size = P(r * 2, r * 2),
        BackgroundTransparency = 1, BorderSizePixel = 0
    }, parent)
    Round(f)
    Stroke(f, color, thick)
    return f
end

local function Dot(parent, cx, cy, r, color)
    local f = Make("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5), Position = P(cx, cy), Size = P(r * 2, r * 2),
        BackgroundColor3 = color, BorderSizePixel = 0
    }, parent)
    Round(f)
    return f
end

local function shield(parent, cx, cy, color)
    Path(parent, {{cx - 30, cy - 24}, {cx, cy - 36}, {cx + 30, cy - 24}, {cx + 27, cy + 10},
        {cx, cy + 34}, {cx - 27, cy + 10}}, 6, color, true)
end

local Icons = {}
function Icons.WalkSpeed(p, x, y)
    local c = rgb(255, 145, 60)
    Path(p, {{x - 6, y - 26}, {x + 20, y}, {x - 6, y + 26}}, 8, c)
    Path(p, {{x - 30, y - 26}, {x - 4, y}, {x - 30, y + 26}}, 8, c)
end
function Icons.CamLock(p, x, y)
    local c = rgb(90, 200, 255)
    Path(p, {{x - 32, y - 16}, {x - 14, y - 16}, {x - 8, y - 27}, {x + 8, y - 27}, {x + 14, y - 16},
        {x + 32, y - 16}, {x + 32, y + 27}, {x - 32, y + 27}}, 6, c, true)
    Ring(p, x, y + 5, 12, 6, c)
end
function Icons.AimLock(p, x, y)
    local c = rgb(255, 80, 105)
    Ring(p, x, y, 26, 6, c)
    Dot(p, x, y, 7, c)
    Line(p, x, y - 37, x, y - 18, 6, c)
    Line(p, x, y + 18, x, y + 37, 6, c)
    Line(p, x - 37, y, x - 18, y, 6, c)
    Line(p, x + 18, y, x + 37, y, 6, c)
end
function Icons.SunShield(p, x, y)
    local c = rgb(255, 196, 40)
    shield(p, x, y, c)
    Dot(p, x, y - 2, 9, c)
    for i = 0, 7 do
        local a = i * math.pi / 4
        Line(p, x + math.cos(a) * 14, y - 2 + math.sin(a) * 14,
            x + math.cos(a) * 19, y - 2 + math.sin(a) * 19, 4, c)
    end
end
function Icons.TrainSpeed(p, x, y)
    local c = rgb(30, 235, 120)
    local points = {}
    for i = 0, 10 do
        local a = math.pi * (0.9 + 1.2 * i / 10)
        table.insert(points, {x + math.cos(a) * 34, y + 10 + math.sin(a) * 34})
    end
    Path(p, points, 7, c)
    Line(p, x, y + 10, x + 18, y - 10, 7, c)
    Dot(p, x, y + 10, 8, c)
end
function Icons.Survival(p, x, y)
    local c = rgb(175, 125, 255)
    shield(p, x, y, c)
    local star = {}
    for i = 0, 9 do
        local a = -math.pi / 2 + i * math.pi / 5
        local r = (i % 2 == 0) and 17 or 7
        table.insert(star, {x + math.cos(a) * r, y - 1 + math.sin(a) * r})
    end
    Path(p, star, 5, c, true)
    Dot(p, x, y - 1, 6, c)
end
function Icons.Information(p, x, y, c)
    Dot(p, x, y, 22, c)
    Dot(p, x, y - 10, 4, Theme.Background)
    Line(p, x, y - 1, x, y + 12, 7, Theme.Background)
end
function Icons.MainMenu(p, x, y, c)
    for _, o in ipairs({{-20, -20}, {4, -20}, {-20, 4}, {4, 4}}) do
        Box(p, x + o[1], y + o[2], 18, 18, c, 4)
    end
end
function Icons.BringItem(p, x, y, c)
    Path(p, {{x, y - 24}, {x + 22, y - 12}, {x + 22, y + 13}, {x, y + 25}, {x - 22, y + 13},
        {x - 22, y - 12}}, 5, c, true)
    Path(p, {{x - 22, y - 12}, {x, y}, {x + 22, y - 12}}, 5, c)
    Line(p, x, y, x, y + 25, 5, c)
end
function Icons.Setting(p, x, y, c)
    Ring(p, x, y, 14, 9, c)
    for i = 0, 7 do
        local a = i * math.pi / 4
        Line(p, x + math.cos(a) * 18, y + math.sin(a) * 18,
            x + math.cos(a) * 23, y + math.sin(a) * 23, 9, c)
    end
end

-- logo segi enam "DRX" + petir
local function Logo(parent, cx, cy, r)
    local points = {}
    for i = 0, 5 do
        local a = -math.pi / 2 + i * math.pi / 3
        table.insert(points, {cx + math.cos(a) * r, cy + math.sin(a) * r})
    end
    Path(parent, points, r * 0.11, Theme.Accent, true)
    Label(parent, "DRX", r * 0.6, cx - r, cy - r * 0.42, r * 2, r * 0.6,
        Theme.Text, Enum.Font.GothamBlack, Enum.TextXAlignment.Center)
    Path(parent, {{cx + r * 0.12, cy + r * 0.18}, {cx - r * 0.14, cy + r * 0.48},
        {cx + r * 0.08, cy + r * 0.48}, {cx - r * 0.1, cy + r * 0.78}}, r * 0.1, Theme.Accent)
end

local ToastId = 0
local function Notify(message)
    if not Gui.Parent then return end
    local old = Gui:FindFirstChild("Toast")
    if old then old:Destroy() end
    ToastId = ToastId + 1
    local id = ToastId
    local toast = Make("TextLabel", {
        Name = "Toast", AnchorPoint = Vector2.new(0.5, 0), Size = UDim2.new(0.6, 0, 0, 38),
        Position = UDim2.new(0.5, 0, 1, 10), Text = "⚡ " .. message, TextSize = 12,
        Font = Enum.Font.GothamSemibold, TextWrapped = true, ZIndex = 100,
        BackgroundColor3 = Theme.Panel, TextColor3 = Theme.Text
    }, Gui)
    Make("UICorner", {CornerRadius = UDim.new(0, 10)}, toast)
    Make("UIStroke", {Color = Theme.Accent, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, toast)
    Tween(toast, 0.4, {Position = UDim2.new(0.5, 0, 1, -56)}, Enum.EasingStyle.Back)
    task.delay(2.2, function()
        if id == ToastId and toast.Parent then
            Tween(toast, 0.3, {Position = UDim2.new(0.5, 0, 1, 10)})
            task.wait(0.3)
            toast:Destroy()
        end
    end)
end
DRX.Notify = Notify

local Main, Mini, Page, FpsLabel, PingLabel
local Switches = {}
local Build, RenderPage

local function Lightning()
    if not CONFIG.Lightning or not Main or not Main.Visible then return end
    local flash = Box(Main, 0, 0, 1620, 757, Color3.new(1, 1, 1), 44, 0.82)
    flash.ZIndex = 30
    Tween(flash, 0.35, {BackgroundTransparency = 1})
    task.delay(0.5, function() flash:Destroy() end)
end

local function runToggle(key, state)
    if key == "WalkSpeed" then
        if state then return startSpeed() else return stopSpeed() end
    end
    if DRX.HandleToggle then
        return DRX.HandleToggle(key, state) ~= false
    elseif DRX.ToggleHandlers and DRX.ToggleHandlers[key] then
        local ok, res = pcall(DRX.ToggleHandlers[key], state)
        return ok and res ~= false
    end
    return false
end

local function ToggleCard(key, index)
    local card = Box(Page, 0, (index - 1) * 119, 1218, 104, Theme.Panel, 26)
    local edge = Stroke(card, Theme.Border, 3)
    Icons[key](card, 76, 52)
    Label(card, T(key), 31, 162, 17, 840, 40, Theme.Text, Enum.Font.GothamBold)
    Label(card, T(key .. "Desc"), 23, 162, 58, 850, 32, Theme.Muted)

    local track = Button(card, 1032, 21, 158, 62, Theme.Panel2, 31)
    local trackEdge = Stroke(track, Theme.Border, 3)
    local word = Label(track, "OFF", 27, 0, 0, 158, 62, Theme.Muted,
        Enum.Font.GothamBold, Enum.TextXAlignment.Center)
    local knob = Dot(track, 33, 31, 22, Color3.new(1, 1, 1))

    local shown
    local function draw(time)
        shown = ToggleState[key] == true
        Tween(knob, time, {Position = P(shown and 125 or 33, 31)}, Enum.EasingStyle.Back)
        Tween(track, time, {BackgroundColor3 = shown and Theme.Accent or Theme.Panel2})
        trackEdge.Color = shown and Theme.Accent or Theme.Border
        edge.Color = shown and Theme.Accent:Lerp(Theme.Border, 0.5) or Theme.Border
        word.Text = shown and "ON" or "OFF"
        word.TextColor3 = shown and Color3.new(1, 1, 1) or Theme.Muted
        word.Position = P(shown and -28 or 24, 0)
    end
    draw(0)

    track.Activated:Connect(function()
        local newState = not ToggleState[key]
        ToggleState[key] = newState
        draw(0.25)
        if newState then Lightning() end
        local ok = runToggle(key, newState)
        if newState and not ok then
            ToggleState[key] = false
            draw(0.2)
        end
        Notify(T(key) .. (ToggleState[key] and " ON" or " OFF"))
    end)

    -- ikut berubah kalau status diubah dari script lain
    table.insert(Switches, function()
        if (ToggleState[key] == true) ~= shown then draw(0.2) end
    end)
end

local function Card(y, h)
    local c = Box(Page, 0, y, 1218, h, Theme.Panel, 26)
    Stroke(c, Theme.Border, 3)
    return c
end

local Pages = {}

function Pages.Information()
    local rows = {
        {"👤", "Developer", CONFIG.Developer}, {"📅", "Since", CONFIG.Since},
        {"🚂", "Game", CONFIG.SupportedGame}, {"⚡", "Version", CONFIG.Version}
    }
    for i, row in ipairs(rows) do
        local c = Card((i - 1) * 140, 124)
        Label(c, row[1], 46, 30, 0, 90, 124)
        Label(c, T(row[2]), 24, 140, 18, 1000, 34, Theme.Muted)
        Label(c, row[3], 32, 140, 58, 1000, 46, Theme.Text, Enum.Font.GothamBold)
    end
    return 4 * 140
end

function Pages.MainMenu()
    for i, key in ipairs({"CamLock", "AimLock", "SunShield", "TrainSpeed", "Survival", "WalkSpeed"}) do
        ToggleCard(key, i)
    end
    return 6 * 119 - 15
end

function Pages.BringItem()
    local search = Make("TextBox", {
        Position = P(0, 0), Size = P(1218, 84), PlaceholderText = "🔍 " .. T("Search"), Text = "",
        TextSize = FS(28), Font = Enum.Font.Gotham, ClearTextOnFocus = false,
        BackgroundColor3 = Theme.Panel2, TextColor3 = Theme.Text, PlaceholderColor3 = Theme.Muted,
        BorderSizePixel = 0
    }, Page)
    Corner(search, 22)
    Stroke(search, Theme.Border, 3)

    local rows = {}
    for i, item in ipairs(Items) do
        local c = Card(100 + (i - 1) * 119, 104)
        Label(c, item[1], 40, 35, 0, 90, 104)
        Label(c, item[2], 31, 162, 0, 780, 104, Theme.Text, Enum.Font.GothamBold)
        local bring = Button(c, 1012, 21, 178, 62, Theme.Accent, 31, "BRING", 27)
        bring.TextColor3 = rgb(3, 15, 35)
        bring.Activated:Connect(function()
            Lightning()
            if DRX.SpawnItemSmart then
                local ok, err = pcall(DRX.SpawnItemSmart, item[2], 5)
                if not ok then Notify("Bring " .. item[2] .. ": " .. tostring(err)) end
            else
                Notify("Modul dupe belum siap")
            end
        end)
        table.insert(rows, {card = c, name = string.lower(item[2])})
    end

    local empty = Label(Page, T("NotFound"), 28, 0, 110, 1218, 60, Theme.Muted)
    empty.Visible = false
    local total = 100 + #Items * 119

    search:GetPropertyChangedSignal("Text"):Connect(function()
        local query, n = string.lower(search.Text), 0
        for _, row in ipairs(rows) do
            local match = string.find(row.name, query, 1, true) ~= nil
            row.card.Visible = match
            if match then
                row.card.Position = P(0, 100 + n * 119)
                n = n + 1
            end
        end
        empty.Visible = n == 0
        Page.CanvasSize = P(0, 100 + n * 119)
        Page.CanvasPosition = Vector2.new(0, 0)
    end)
    return total
end

function Pages.Setting()
    local y = 0
    local function choices(title, list, selected, textOf, onPick)
        local c = Card(y, 100 + #list * 86)
        Label(c, T(title), 31, 30, 20, 900, 50, Theme.Text, Enum.Font.GothamBold)
        for i, value in ipairs(list) do
            local active = value == selected
            local b = Button(c, 24, 86 + (i - 1) * 86, 1170, 72, active and Theme.Accent or Theme.Panel2,
                20, textOf(value) .. (active and "  ✓" or ""), 27)
            if active then b.TextColor3 = rgb(3, 15, 35) end
            b.Activated:Connect(function() onPick(value) end)
        end
        y = y + 100 + #list * 86 + 18
    end
    choices("Theme", ThemeOrder, CurrentTheme, function(v) return v end, function(name)
        CurrentTheme, Theme = name, Themes[name]
        task.defer(Build)
    end)
    choices("SpeedLevel", {20, 24, 28}, CONFIG.WalkSpeed, tostring, function(v)
        CONFIG.WalkSpeed = v
        task.defer(Build)
    end)
    choices("Language", {"ID", "EN"}, Language,
        function(v) return v == "ID" and "Indonesia" or "English" end,
        function(code)
            Language = code
            task.defer(Build)
        end)
    return y
end

function RenderPage()
    Page:ClearAllChildren()
    Switches = {}
    Page.CanvasSize = P(0, Pages[CurrentPage]())
    Page.CanvasPosition = Vector2.new(0, 0)
end

local miniPosition = UDim2.new(0.9, 0, 0.5, 0)
local dragInput, dragStart, startPos, moved

local function OpenMain()
    Mini.Visible = false
    Main.Visible = true
    local scale = Main:FindFirstChildOfClass("UIScale")
    scale.Scale = 0.85
    Tween(scale, 0.35, {Scale = 1}, Enum.EasingStyle.Back)
end
DRX.OpenMain = OpenMain

function Build()
    local wasOpen = not Main or Main.Visible
    if Main then Main:Destroy() end
    if Mini then Mini:Destroy() end
    computeScale()

    Main = Make("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
        Size = P(1620, 757), BackgroundColor3 = Theme.Background,
        BackgroundTransparency = 0.04, BorderSizePixel = 0, Visible = wasOpen, Active = true
    }, Gui)
    Corner(Main, 44)
    Stroke(Main, Theme.Accent, 4)
    Make("UIScale", {}, Main)

    -- header
    Logo(Main, 100, 66, 52)
    Box(Main, 196, 30, 3, 70, Theme.Border)
    Label(Main, "DRX HUB", 52, 238, 32, 260, 68, Theme.Text, Enum.Font.GothamBlack)
    local pill = Box(Main, 497, 41, 90, 46, Theme.Panel, 16)
    Stroke(pill, Theme.Accent, 2)
    Label(pill, "V" .. CONFIG.Version, 26, 0, 0, 90, 46, Theme.Accent,
        Enum.Font.GothamBold, Enum.TextXAlignment.Center)
    Path(Main, {{952, 72}, {965, 56}, {974, 66}, {987, 50}}, 4, Theme.Text)
    FpsLabel = Label(Main, "FPS: --", 28, 1008, 36, 125, 52, Theme.Text, Enum.Font.GothamBold)
    Box(Main, 1135, 40, 3, 44, Theme.Border)
    Path(Main, {{1160, 58}, {1175, 49}, {1190, 58}}, 5, Theme.Text)
    Path(Main, {{1167, 66}, {1175, 61}, {1183, 66}}, 5, Theme.Text)
    Dot(Main, 1175, 74, 4, Theme.Text)
    PingLabel = Label(Main, "Ping: --", 28, 1206, 36, 195, 52, Theme.Text, Enum.Font.GothamBold)

    local minimize = Button(Main, 1410, 26, 72, 67, Theme.Panel2, 18)
    Line(minimize, 23, 33, 49, 33, 7, Theme.Text)
    local close = Button(Main, 1509, 26, 69, 67, rgb(200, 25, 60), 18)
    Line(close, 23, 22, 46, 45, 7, Color3.new(1, 1, 1))
    Line(close, 46, 22, 23, 45, 7, Color3.new(1, 1, 1))

    Box(Main, 20, 122, 1580, 2, Theme.Border)
    Box(Main, 320, 124, 2, 620, Theme.Border)
    for i = 0, 2 do Line(Main, 40 + i * 42, 724, 60 + i * 42, 696, 12, Theme.Border) end
    Line(Main, 180, 696, 285, 696, 3, Theme.Border)

    -- sidebar
    for i, key in ipairs({"Information", "MainMenu", "BringItem", "Setting"}) do
        local active = key == CurrentPage
        local b = Button(Main, 18, 148 + (i - 1) * 101, 290, 90,
            active and Theme.Panel2 or Theme.Sidebar, 22)
        if active then
            Stroke(b, Theme.Accent, 4)
            Box(b, 0, 14, 10, 62, Theme.Accent, 5)
        end
        Icons[key](b, 54, 45, active and Theme.Accent or Theme.Muted)
        Label(b, T(key), 29, 104, 0, 184, 90, active and Theme.Text or Theme.Muted, Enum.Font.GothamBold)
        b.Activated:Connect(function()
            CurrentPage = key
            task.defer(Build)
        end)
    end

    Page = Make("ScrollingFrame", {
        Position = P(340, 136), Size = P(1260, 604), BackgroundTransparency = 1,
        BorderSizePixel = 0, ScrollBarThickness = math.max(3, 12 * S),
        ScrollBarImageColor3 = Theme.Accent, CanvasSize = P(0, 0),
        ScrollingDirection = Enum.ScrollingDirection.Y
    }, Main)
    -- beri ruang 4 px supaya garis tepi kartu tidak terpotong
    Make("UIPadding", {PaddingTop = UDim.new(0, 4 * S), PaddingLeft = UDim.new(0, 4 * S)}, Page)
    RenderPage()

    -- tombol kecil saat menu ditutup
    Mini = Make("TextButton", {
        AnchorPoint = Vector2.new(0.5, 0.5), Position = miniPosition, Size = P(124, 124),
        BackgroundColor3 = Theme.Background, BackgroundTransparency = 0.2, Text = "",
        AutoButtonColor = false, Visible = not wasOpen, ZIndex = 50
    }, Gui)
    Corner(Mini, 34)
    Logo(Mini, 62, 62, 56)

    Mini.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
            dragInput, dragStart, moved = input, input.Position, false
            startPos = Mini.AbsolutePosition - Gui.AbsolutePosition + Mini.AbsoluteSize / 2
        end
    end)

    minimize.Activated:Connect(function()
        Main.Visible = false
        Mini.Visible = true
    end)
    close.Activated:Connect(function()
        if DRX.CleanupBackend then pcall(DRX.CleanupBackend) end
        DRX.UICleanup()
    end)
end

table.insert(Connections, UIS.InputChanged:Connect(function(input)
    if not dragInput then return end
    local isMouse = dragInput.UserInputType == Enum.UserInputType.MouseButton1
        and input.UserInputType == Enum.UserInputType.MouseMovement
    if not (isMouse or input == dragInput) then return end
    local delta = input.Position - dragStart
    if math.abs(delta.X) > 5 or math.abs(delta.Y) > 5 then moved = true end
    if moved then
        local size = Gui.AbsoluteSize
        miniPosition = UDim2.fromOffset(
            math.clamp(startPos.X + delta.X, 30, math.max(30, size.X - 30)),
            math.clamp(startPos.Y + delta.Y, 30, math.max(30, size.Y - 30)))
        Mini.Position = miniPosition
    end
end))

table.insert(Connections, UIS.InputEnded:Connect(function(input)
    if not dragInput then return end
    local isMouse = dragInput.UserInputType == Enum.UserInputType.MouseButton1
        and input.UserInputType == Enum.UserInputType.MouseButton1
    if isMouse or input == dragInput then
        dragInput = nil
        if not moved then OpenMain() end
    end
end))

-- FPS, ping, dan sinkron status switch
local frames, since = 0, os.clock()
table.insert(Connections, RunService.RenderStepped:Connect(function()
    frames = frames + 1
    local now = os.clock()
    if now - since < 0.5 then return end
    local fps = math.floor(frames / (now - since) + 0.5)
    frames, since = 0, now
    if not Main or not Main.Visible then return end
    local ok, ping = pcall(function() return Stats.Network.ServerStatsItem["Data Ping"]:GetValue() end)
    if not ok then ok, ping = pcall(function() return Player:GetNetworkPing() * 1000 end) end
    FpsLabel.Text = "FPS: " .. fps
    PingLabel.Text = "Ping: " .. (ok and math.floor(ping + 0.5) or "--") .. "ms"
    for _, sync in ipairs(Switches) do sync() end
end))

table.insert(Connections, Player.CharacterAdded:Connect(function()
    task.wait(0.6)
    if DRX.OnCharacterAdded then pcall(DRX.OnCharacterAdded) end
end))

if workspace.CurrentCamera then
    table.insert(Connections,
        workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
            if Gui.Parent then Build() end
        end))
end

-- splash
computeScale()
local Splash = Make("Frame", {
    AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
    Size = P(560, 380), BackgroundColor3 = Theme.Background, BorderSizePixel = 0
}, Gui)
Corner(Splash, 44)
Stroke(Splash, Theme.Accent, 4)
Logo(Splash, 280, 115, 78)
Label(Splash, "DRX HUB", 52, 0, 210, 560, 60, Theme.Text, Enum.Font.GothamBlack, Enum.TextXAlignment.Center)
Label(Splash, T("Loading"), 24, 0, 272, 560, 34, Theme.Muted, nil, Enum.TextXAlignment.Center)
local bar = Box(Splash, 60, 325, 440, 14, Theme.Panel2, 7)
local fill = Box(bar, 0, 0, 0, 14, Theme.Accent, 7)
Tween(fill, 1.4, {Size = P(440, 14)}, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)

task.delay(1.6, function()
    if not Gui.Parent then return end
    Splash:Destroy()
    Build()
    OpenMain()
end)

print("DRX HUB UI V" .. CONFIG.Version .. " loaded.")
