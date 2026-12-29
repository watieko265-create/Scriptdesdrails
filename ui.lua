--========================================================
-- ui.lua | DRX HUB V5.0 | KUDA PETIR UI
-- Developer: Ralz
-- Toggle switch | Daftar item | Animasi | Mobile + PC
--
-- KABEL PUSAT (HUB) — menyambung ke file fitur eksternal via _G.DRX
--========================================================

local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")

local Player = Players.LocalPlayer
local PlayerGui = Player:WaitForChild("PlayerGui")

-- 🔌 KABEL #1: hub global
local DRX = _G.DRX or {}
_G.DRX = DRX

local CONFIG = {
    Developer = "Ralz",
    Since = "29 December 2026",
    SupportedGame = "Dead Rails (Roblox)",
    Version = "5.0"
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
    ["Electric Blue"] = Palette(rgb(8,13,25), rgb(12,20,37), rgb(17,28,49), rgb(30,46,74), rgb(35,130,255), rgb(148,165,190), rgb(38,68,105)),
    Purple = Palette(rgb(15,10,29), rgb(22,15,39), rgb(31,23,52), rgb(51,38,78), rgb(155,95,255), rgb(178,160,200), rgb(85,58,120)),
    Red = Palette(rgb(25,10,14), rgb(36,14,19), rgb(49,21,28), rgb(75,34,42), rgb(255,65,85), rgb(195,155,163), rgb(110,47,58)),
    Green = Palette(rgb(8,20,17), rgb(12,29,23), rgb(17,40,31), rgb(30,62,48), rgb(40,210,135), rgb(145,185,165), rgb(40,95,70))
}

-- Daftar item untuk menu Bring Item (boleh ditambah)
local Items = {
    {"🪨", "Coal"}, {"🩹", "Bandage"}, {"🧪", "Snake Oil"}, {"🔫", "Revolver"},
    {"💥", "Shotgun"}, {"🎯", "Rifle"}, {"📦", "Revolver Ammo"}, {"📦", "Shotgun Shells"},
    {"📦", "Rifle Ammo"}, {"🔥", "Molotov"}, {"🧨", "Dynamite"}, {"🥇", "Gold Bar"}
}

local Words = {
    ID = {
        Information = "Information", MainMenu = "Main Menu", BringItem = "Bring Item", Setting = "Setting",
        InfoTitle = "Informasi DRX HUB", InfoDesc = "Informasi developer dan kompatibilitas.",
        Developer = "Developer", Since = "Dibuat Sejak", Game = "Game Tersedia", Version = "Versi",
        MainTitle = "Main Menu", MainDesc = "Geser tombol untuk menyalakan fitur.",
        Farm = "Auto obligasi", FarmDesc = "Cowboy + Solo Nightmare + Kuda + Auto Hop.",
        Win = "Auto Win", WinDesc = "Penyelesaian permainan otomatis.",
        Coin = "Auto Infinite Coin", CoinDesc = "Dupe Item / Sell Item.",
        Teleport = "Teleport Tujuan", TeleportDesc = "Auto teleport ke Bond / Bank / Boss / Finish.",
        SunShield = "Sun Shield Vampir", SunShieldDesc = "Kebal sinar matahari class Vampir.",
        TrainSpeed = "Kereta Cepat", TrainSpeedDesc = "Atur kecepatan kereta 200 km/jam.",
        CamLock = "Kamera Ketiga", CamLockDesc = "Tampilkan karakter dari belakang.",
        AimLock = "Aimlock Kepala", AimLockDesc = "Kunci bidikan ke kepala musuh terdekat.",
        BringTitle = "Bring Item", BringDesc = "Pilih item lalu tekan Bring.",
        Search = "Cari nama item...", NotFound = "Item tidak ditemukan.",
        SettingTitle = "Pengaturan", SettingDesc = "Ubah tampilan secara langsung.",
        Theme = "Warna Tema", Language = "Bahasa",
        Demo = "", Loading = "Memuat..."
    },
    EN = {
        Information = "Information", MainMenu = "Main Menu", BringItem = "Bring Item", Setting = "Setting",
        InfoTitle = "DRX HUB Information", InfoDesc = "Developer and compatibility information.",
        Developer = "Developer", Since = "Created Since", Game = "Supported Game", Version = "Version",
        MainTitle = "Main Menu", MainDesc = "Slide a switch to turn a feature on.",
        Farm = "Auto obligasi", FarmDesc = "Cowboy + Solo Nightmare + Horse + Auto Hop.",
        Win = "Auto Win", WinDesc = "Automatic game completion.",
        Coin = "Auto Infinite Coin", CoinDesc = "Dupe Item / Sell Item.",
        Teleport = "Destination TP", TeleportDesc = "Auto teleport to Bond / Bank / Boss / Finish.",
        SunShield = "Vampire Sun Shield", SunShieldDesc = "Immune to sunlight damage for Vampire.",
        TrainSpeed = "Fast Train", TrainSpeedDesc = "Set train speed to 200 km/h.",
        CamLock = "Third Person", CamLockDesc = "Third person view.",
        AimLock = "Head Aimlock", AimLockDesc = "Lock aim to nearest enemy head.",
        BringTitle = "Bring Item", BringDesc = "Pick an item and press Bring.",
        Search = "Search item name...", NotFound = "No item found.",
        SettingTitle = "Settings", SettingDesc = "Change the appearance instantly.",
        Theme = "Theme Color", Language = "Language",
        Demo = "", Loading = "Loading..."
    }
}

local Language, CurrentTheme, CurrentPage = "ID", "Electric Blue", "Information"
local Theme = Themes[CurrentTheme]

-- 🔌 KABEL #2: state bersama (fitur bisa baca/tulis)
local ToggleState = DRX.ToggleState or {
    Farm = false, Win = false, Coin = false,
    Teleport = false, SunShield = false, TrainSpeed = false, CamLock = false, AimLock = false
}
DRX.ToggleState = ToggleState

local function T(id) return Words[Language][id] or id end

--========================================================
-- HELPERS
--========================================================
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

-- warna yang otomatis ikut ganti tema
local Bindings = {}
local function Bind(object, property, key)
    object[property] = Theme[key]
    table.insert(Bindings, {object, property, key})
    return object
end

local function Corner(parent, radius)
    return Make("UICorner", {CornerRadius = UDim.new(0, radius or 12)}, parent)
end

local function Stroke(parent, key, thickness)
    local s = Make("UIStroke", {
        Thickness = thickness or 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    }, parent)
    Bind(s, "Color", key or "Border")
    return s
end

local function Label(parent, text, size, position, dimensions, font, colorKey)
    local l = Make("TextLabel", {
        BackgroundTransparency = 1, Position = position, Size = dimensions,
        Text = text, TextSize = size, Font = font or Enum.Font.Gotham,
        TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = true
    }, parent)
    Bind(l, "TextColor3", colorKey or "Text")
    return l
end

local function Button(parent, props, radius)
    props.AutoButtonColor = false
    props.Font = props.Font or Enum.Font.GothamBold
    props.TextColor3 = props.TextColor3 or Color3.new(1, 1, 1)
    local b = Make("TextButton", props, parent)
    Corner(b, radius or 9)
    local scale = Make("UIScale", {}, b)
    b.MouseEnter:Connect(function() Tween(scale, 0.15, {Scale = 1.04}) end)
    b.MouseLeave:Connect(function() Tween(scale, 0.15, {Scale = 1}) end)
    b.Activated:Connect(function()
        scale.Scale = 0.9
        Tween(scale, 0.3, {Scale = 1}, Enum.EasingStyle.Back)
    end)
    return b
end

--========================================================
-- SCREEN GUI
--========================================================
local OldGui = PlayerGui:FindFirstChild("DRX_HUB_V4") or PlayerGui:FindFirstChild("DRX_HUB_V5")
if OldGui then OldGui:Destroy() end

local Gui = Make("ScreenGui", {
    Name = "DRX_HUB_V5", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 100,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling
}, PlayerGui)
DRX.Gui = Gui

local Connections = {}
DRX.Connections = Connections

local ToastId = 0
local function Notify(message)
    local old = Gui:FindFirstChild("Toast")
    if old then old:Destroy() end
    ToastId = ToastId + 1
    local id = ToastId

    local toast = Make("TextLabel", {
        Name = "Toast", AnchorPoint = Vector2.new(0.5, 0), Size = UDim2.new(0.7, 0, 0, 44),
        Position = UDim2.new(0.5, 0, 1, 10), Text = "⚡ " .. message, TextSize = 12,
        Font = Enum.Font.GothamSemibold, TextWrapped = true, ZIndex = 100
    }, Gui)
    Bind(toast, "BackgroundColor3", "Panel2")
    Bind(toast, "TextColor3", "Text")
    Corner(toast)
    Stroke(toast, "Accent")
    Tween(toast, 0.4, {Position = UDim2.new(0.5, 0, 1, -64)}, Enum.EasingStyle.Back)

    task.delay(2.2, function()
        if id == ToastId and toast.Parent then
            Tween(toast, 0.3, {Position = UDim2.new(0.5, 0, 1, 10)})
            task.wait(0.3)
            toast:Destroy()
        end
    end)
end
-- 🔌 KABEL #3: Notify diekspor ke hub (dipakai fitur untuk lapor status)
DRX.Notify = Notify

--========================================================
-- MAIN WINDOW
--========================================================
local Main = Make("Frame", {
    AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
    Size = UDim2.fromScale(0.94, 0.84), BorderSizePixel = 0, ClipsDescendants = true,
    Visible = false
}, Gui)
Bind(Main, "BackgroundColor3", "Background")
Corner(Main, 18)
local MainScale = Make("UIScale", {Scale = 0.7}, Main)
Make("UISizeConstraint", {MaxSize = Vector2.new(780, 500)}, Main)

-- garis tepi bercahaya yang berputar
local MainStroke = Stroke(Main, "Accent", 2)
local Spin = Make("UIGradient", {
    Transparency = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 0),
        NumberSequenceKeypoint.new(0.5, 0.85),
        NumberSequenceKeypoint.new(1, 0)
    })
}, MainStroke)
TweenService:Create(Spin, TweenInfo.new(3, Enum.EasingStyle.Linear,
    Enum.EasingDirection.InOut, -1), {Rotation = 360}):Play()

local Header = Make("Frame", {Size = UDim2.new(1, 0, 0, 58), BorderSizePixel = 0}, Main)
Bind(Header, "BackgroundColor3", "Sidebar")

local Horse = Label(Header, "🐎", 28, UDim2.new(0, 12, 0, 0), UDim2.new(0, 36, 1, 0))
local Bolt = Label(Header, "⚡", 20, UDim2.new(0, 47, 0, 0), UDim2.new(0, 22, 1, 0))
local HeaderTitle = Label(Header, "DRX HUB", 19, UDim2.new(0, 74, 0, 0),
    UDim2.new(1, -175, 1, 0), Enum.Font.GothamBlack)

-- kuda berlari (naik turun)
TweenService:Create(Horse, TweenInfo.new(0.35, Enum.EasingStyle.Sine,
    Enum.EasingDirection.InOut, -1, true), {Position = UDim2.new(0, 12, 0, -5), Rotation = -8}):Play()

local Minimize = Button(Header, {
    Size = UDim2.fromOffset(38, 34), Position = UDim2.new(1, -91, 0.5, -17),
    Text = "−", TextSize = 22
})
Bind(Minimize, "BackgroundColor3", "Panel2")
local Close = Button(Header, {
    Size = UDim2.fromOffset(38, 34), Position = UDim2.new(1, -45, 0.5, -17),
    Text = "×", TextSize = 21, BackgroundColor3 = rgb(170, 42, 55)
})

local Body = Make("Frame", {
    Position = UDim2.new(0, 0, 0, 58), Size = UDim2.new(1, 0, 1, -58), BackgroundTransparency = 1
}, Main)

local Sidebar = Make("ScrollingFrame", {
    Size = UDim2.new(0, 150, 1, 0), BorderSizePixel = 0, ScrollBarThickness = 0,
    CanvasSize = UDim2.new(0, 0, 0, 0), AutomaticCanvasSize = Enum.AutomaticSize.Y
}, Body)
Bind(Sidebar, "BackgroundColor3", "Sidebar")
Make("UIListLayout", {Padding = UDim.new(0, 8), HorizontalAlignment = Enum.HorizontalAlignment.Center}, Sidebar)
Make("UIPadding", {PaddingTop = UDim.new(0, 12), PaddingBottom = UDim.new(0, 12)}, Sidebar)

local Content = Make("Frame", {
    Position = UDim2.new(0, 150, 0, 0), Size = UDim2.new(1, -150, 1, 0),
    BackgroundTransparency = 1, ClipsDescendants = true
}, Body)

local PageScroll = Make("ScrollingFrame", {
    Position = UDim2.new(0, 12, 0, 10), Size = UDim2.new(1, -24, 1, -20),
    BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 4,
    CanvasSize = UDim2.new(0, 0, 0, 0), AutomaticCanvasSize = Enum.AutomaticSize.Y
}, Content)
Bind(PageScroll, "ScrollBarImageColor3", "Accent")
Make("UIListLayout", {Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder}, PageScroll)
Make("UIPadding", {
    PaddingLeft = UDim.new(0, 2), PaddingRight = UDim.new(0, 7),
    PaddingTop = UDim.new(0, 2), PaddingBottom = UDim.new(0, 12)
}, PageScroll)

--========================================================
-- EFEK PETIR
--========================================================
local function Lightning()
    if not Main.Visible then return end
    local flash = Make("Frame", {
        Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1),
        BackgroundTransparency = 0.82, BorderSizePixel = 0, ZIndex = 30
    }, Main)
    Tween(flash, 0.35, {BackgroundTransparency = 1})

    -- sambaran zig-zag dari atas
    local x = math.random(30, 70) / 100
    local y = 0
    for i = 1, 7 do
        local part = Make("Frame", {
            AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(x, 0, 0, y),
            Size = UDim2.fromOffset(3, 34), Rotation = (i % 2 == 0) and 28 or -28,
            BorderSizePixel = 0, ZIndex = 31, BackgroundColor3 = Theme.Accent
        }, Main)
        Tween(part, 0.45, {BackgroundTransparency = 1}, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
        task.delay(0.5, function() part:Destroy() end)
        y = y + 29
    end
    task.delay(0.5, function() flash:Destroy() end)

    Bolt.TextSize = 32
    Tween(Bolt, 0.4, {TextSize = 20}, Enum.EasingStyle.Back)
end

--========================================================
-- KARTU & TOGGLE
--========================================================
local function Card(height, order)
    local c = Make("Frame", {
        Size = UDim2.new(1, 0, 0, height), BorderSizePixel = 0, LayoutOrder = order or 0
    }, PageScroll)
    Bind(c, "BackgroundColor3", "Panel")
    Corner(c)
    Stroke(c)
    return c
end

local function Heading(title, description)
    local f = Make("Frame", {Size = UDim2.new(1, 0, 0, 56), BackgroundTransparency = 1, LayoutOrder = -1}, PageScroll)
    Label(f, title, 20, UDim2.new(0, 0, 0, 0), UDim2.new(1, 0, 0, 30), Enum.Font.GothamBlack)
    Label(f, description, 11, UDim2.new(0, 0, 0, 30), UDim2.new(1, 0, 0, 24), nil, "Muted")
end

-- Toggle: ON = geser ke kanan dan menyala, OFF = ke kiri dan mati
local function ToggleCard(key, order)
    local c = Card(78, order)
    local glow = Stroke(Make("Frame", {Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1}, c), "Accent", 2)
    Corner(glow.Parent)

    Label(c, T(key), 13, UDim2.new(0, 14, 0, 9), UDim2.new(1, -90, 0, 24), Enum.Font.GothamBold)
    Label(c, T(key .. "Desc"), 10, UDim2.new(0, 14, 0, 34), UDim2.new(1, -90, 0, 36), nil, "Muted")

    local track = Make("TextButton", {
        AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0),
        Size = UDim2.fromOffset(58, 30), Text = "", AutoButtonColor = false
    }, c)
    Corner(track, 15)
    local knob = Make("Frame", {Size = UDim2.fromOffset(24, 24), BorderSizePixel = 0}, track)
    Corner(knob, 12)
    local state = Make("TextLabel", {
        Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, TextSize = 9,
        Font = Enum.Font.GothamBlack, ZIndex = 2
    }, knob)

    local function draw(time)
        local on = ToggleState[key]
        Tween(knob, time, {
            Position = UDim2.fromOffset(on and 31 or 3, 3),
            BackgroundColor3 = on and Color3.new(1, 1, 1) or rgb(130, 138, 150)
        }, Enum.EasingStyle.Back)
        Tween(track, time, {BackgroundColor3 = on and Theme.Accent or Theme.Panel2})
        Tween(glow, time, {Transparency = on and 0 or 1})
        state.Text = on and "ON" or "OFF"
        state.TextColor3 = on and Theme.Accent or Color3.new(1, 1, 1)
    end
    draw(0)

    track.Activated:Connect(function()
        local newState = not ToggleState[key]
        ToggleState[key] = newState
        draw(0.28)
        if newState then Lightning() end

        -- 🔌 KABEL #4: panggil komputer fitur lewat hub
        local ok = true
        if DRX.HandleToggle then
            ok = DRX.HandleToggle(key, newState)
        end
        if newState and ok == false then
            ToggleState[key] = false
            draw(0.2)
        end

        Notify(T(key) .. (ToggleState[key] and " ON" or " OFF"))
    end)
end

--========================================================
-- HALAMAN
--========================================================
local NavButtons = {}
local RenderPage, RefreshNavigation, ApplyTheme

local Pages = {}

function Pages.Information()
    Heading(T("InfoTitle"), T("InfoDesc"))
    local rows = {
        {"👤", "Developer", CONFIG.Developer}, {"📅", "Since", CONFIG.Since},
        {"🚂", "Game", CONFIG.SupportedGame}, {"⚡", "Version", CONFIG.Version}
    }
    for i, row in ipairs(rows) do
        local c = Card(62, i)
        Label(c, row[1], 22, UDim2.new(0, 12, 0, 0), UDim2.new(0, 32, 1, 0))
        Label(c, T(row[2]), 10, UDim2.new(0, 52, 0, 9), UDim2.new(1, -60, 0, 18), nil, "Muted")
        Label(c, row[3], 14, UDim2.new(0, 52, 0, 28), UDim2.new(1, -60, 0, 26), Enum.Font.GothamBold)
    end
end

function Pages.MainMenu()
    Heading(T("MainTitle"), T("MainDesc"))
    ToggleCard("Farm", 1)
    ToggleCard("Win", 2)
    ToggleCard("Coin", 3)
    -- fitur baru (kartu toggle sama gayanya, otomatis nyambung ke hub)
    ToggleCard("Teleport", 4)
    ToggleCard("SunShield", 5)
    ToggleCard("TrainSpeed", 6)
    ToggleCard("CamLock", 7)
    ToggleCard("AimLock", 8)
end

function Pages.BringItem()
    Heading(T("BringTitle"), T("BringDesc"))

    local search = Make("TextBox", {
        Size = UDim2.new(1, 0, 0, 38), PlaceholderText = "🔍 " .. T("Search"), Text = "",
        TextSize = 12, Font = Enum.Font.Gotham, ClearTextOnFocus = false, LayoutOrder = 0
    }, PageScroll)
    Bind(search, "BackgroundColor3", "Panel2")
    Bind(search, "TextColor3", "Text")
    Bind(search, "PlaceholderColor3", "Muted")
    Corner(search, 10)
    Stroke(search)

    local rows = {}
    for i, item in ipairs(Items) do
        local c = Card(52, i)
        Label(c, item[1], 20, UDim2.new(0, 12, 0, 0), UDim2.new(0, 30, 1, 0))
        Label(c, item[2], 12, UDim2.new(0, 46, 0, 0), UDim2.new(1, -130, 1, 0), Enum.Font.GothamBold)
        local bring = Button(c, {
            AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0),
            Size = UDim2.fromOffset(70, 32), Text = "BRING", TextSize = 11
        })
        Bind(bring, "BackgroundColor3", "Accent")
        bring.Activated:Connect(function()
            Lightning()
            -- 🔌 KABEL #5: kirim item ke hub dupe
            if DRX.SpawnItemSmart then
                local ok, err = pcall(DRX.SpawnItemSmart, item[2], 10)
                if not ok then Notify("Bring " .. item[2] .. ": " .. tostring(err)) end
            else
                Notify("Bring " .. item[2] .. " (modul belum dimuat)")
            end
        end)
        rows[c] = string.lower(item[2])
    end

    local empty = Label(PageScroll, T("NotFound"), 12, UDim2.new(), UDim2.new(1, 0, 0, 34), nil, "Muted")
    empty.LayoutOrder = 100
    empty.Visible = false

    search:GetPropertyChangedSignal("Text"):Connect(function()
        local query, found = string.lower(search.Text), false
        for c, name in pairs(rows) do
            c.Visible = string.find(name, query, 1, true) ~= nil
            found = found or c.Visible
        end
        empty.Visible = not found
    end)
end

function Pages.Setting()
    Heading(T("SettingTitle"), T("SettingDesc"))

    local function choices(order, title, list, selected, textOf, onPick)
        local c = Card(44 + #list * 40, order)
        Label(c, T(title), 13, UDim2.new(0, 14, 0, 8), UDim2.new(1, -28, 0, 24), Enum.Font.GothamBold)
        for i, value in ipairs(list) do
            local b = Button(c, {
                Position = UDim2.new(0, 12, 0, 38 + (i - 1) * 40), Size = UDim2.new(1, -24, 0, 34),
                Text = textOf(value) .. (value == selected and "  ✓" or ""), TextSize = 11
            })
            Bind(b, "BackgroundColor3", value == selected and "Accent" or "Panel2")
            b.Activated:Connect(function() onPick(value) end)
        end
    end

    choices(1, "Theme", ThemeOrder, CurrentTheme, function(v) return v end, function(name)
        CurrentTheme = name
        Theme = Themes[name]
        ApplyTheme()
        Lightning()
    end)

    choices(2, "Language", {"ID", "EN"}, Language,
        function(v) return v == "ID" and "Indonesia" or "English" end,
        function(code)
            Language = code
            RefreshNavigation()
            RenderPage()
        end)
end

function RenderPage()
    for _, child in ipairs(PageScroll:GetChildren()) do
        if not child:IsA("UIListLayout") and not child:IsA("UIPadding") then child:Destroy() end
    end
    Pages[CurrentPage]()
    PageScroll.CanvasPosition = Vector2.new(0, 0)
    PageScroll.Position = UDim2.new(0, 60, 0, 10)
    Tween(PageScroll, 0.35, {Position = UDim2.new(0, 12, 0, 10)})
end

function RefreshNavigation()
    for key, b in pairs(NavButtons) do
        b.Text = T(key)
        local active = key == CurrentPage
        Tween(b, 0.25, {
            BackgroundColor3 = active and Theme.Accent or Theme.Panel,
            TextColor3 = active and Color3.new(1, 1, 1) or Theme.Muted
        })
    end
end

function ApplyTheme()
    for i = #Bindings, 1, -1 do
        local object, property, key = Bindings[i][1], Bindings[i][2], Bindings[i][3]
        if object.Parent then
            object[property] = Theme[key]
        else
            table.remove(Bindings, i)
        end
    end
    RefreshNavigation()
    RenderPage()
end

for i, key in ipairs({"Information", "MainMenu", "BringItem", "Setting"}) do
    local b = Button(Sidebar, {
        Size = UDim2.new(1, -16, 0, 42), Text = T(key), TextSize = 11,
        BackgroundColor3 = Theme.Panel, LayoutOrder = i
    })
    NavButtons[key] = b
    b.Activated:Connect(function()
        CurrentPage = key
        RefreshNavigation()
        RenderPage()
    end)
end

--========================================================
-- LOGO MELAYANG (bisa digeser)
--========================================================
local Logo = Make("TextButton", {
    Size = UDim2.fromOffset(136, 48), Position = UDim2.new(0.72, 0, 0.45, 0),
    Text = "🐎⚡ DRX HUB", TextSize = 15, Font = Enum.Font.GothamBlack,
    AutoButtonColor = false, Visible = false, ZIndex = 50
}, Gui)
Bind(Logo, "BackgroundColor3", "Panel")
Bind(Logo, "TextColor3", "Text")
Corner(Logo, 14)
local LogoStroke = Stroke(Logo, "Accent", 2)
TweenService:Create(LogoStroke, TweenInfo.new(0.8, Enum.EasingStyle.Sine,
    Enum.EasingDirection.InOut, -1, true), {Transparency = 0.7, Thickness = 4}):Play()

local function OpenMain()
    Logo.Visible = false
    Main.Visible = true
    MainScale.Scale = 0.6
    Tween(MainScale, 0.45, {Scale = 1}, Enum.EasingStyle.Back)
    task.delay(0.2, Lightning)
end
DRX.OpenMain = OpenMain

local dragInput, dragStart, startPos, moved

Logo.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
    or input.UserInputType == Enum.UserInputType.Touch then
        dragInput, dragStart, moved = input, input.Position, false
        startPos = Logo.AbsolutePosition - Gui.AbsolutePosition
    end
end)

table.insert(Connections, UIS.InputChanged:Connect(function(input)
    if not dragInput then return end
    local isMouse = dragInput.UserInputType == Enum.UserInputType.MouseButton1
        and input.UserInputType == Enum.UserInputType.MouseMovement
    if not (isMouse or input == dragInput) then return end

    local delta = input.Position - dragStart
    if math.abs(delta.X) > 5 or math.abs(delta.Y) > 5 then moved = true end
    if moved then
        local size = Gui.AbsoluteSize
        Logo.Position = UDim2.fromOffset(
            math.clamp(startPos.X + delta.X, 0, math.max(0, size.X - Logo.AbsoluteSize.X)),
            math.clamp(startPos.Y + delta.Y, 0, math.max(0, size.Y - Logo.AbsoluteSize.Y)))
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

Minimize.Activated:Connect(function()
    Tween(MainScale, 0.2, {Scale = 0.5})
    task.wait(0.2)
    Main.Visible = false
    Logo.Visible = true
end)

Close.Activated:Connect(function()
    -- 🔌 KABEL #6: matikan semua fitur di hub sebelum tutup
    if DRX.CleanupBackend then pcall(DRX.CleanupBackend) end
    for _, c in ipairs(Connections) do c:Disconnect() end
    Gui:Destroy()
end)

-- 🔌 KABEL #7: saat respawn, kabari fitur yang butuh re-apply
table.insert(Connections, Player.CharacterAdded:Connect(function()
    task.wait(0.6)
    if DRX.OnCharacterAdded then pcall(DRX.OnCharacterAdded) end
end))

--========================================================
-- RESPONSIVE
--========================================================
local function UpdateResponsive()
    local camera = workspace.CurrentCamera
    if not camera then return end
    local width = camera.ViewportSize.X < 600 and 104 or 150
    Sidebar.Size = UDim2.new(0, width, 1, 0)
    Content.Position = UDim2.new(0, width, 0, 0)
    Content.Size = UDim2.new(1, -width, 1, 0)
end

if workspace.CurrentCamera then
    table.insert(Connections,
        workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(UpdateResponsive))
end

--========================================================
-- START (layar loading)
--========================================================
UpdateResponsive()
RefreshNavigation()
RenderPage()

local Splash = Make("Frame", {
    AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
    Size = UDim2.fromOffset(250, 150), BorderSizePixel = 0
}, Gui)
Bind(Splash, "BackgroundColor3", "Background")
Corner(Splash, 18)
Stroke(Splash, "Accent", 2)

local Runner = Label(Splash, "🐎", 40, UDim2.new(0, 15, 0, 14), UDim2.fromOffset(50, 50))
local title = Label(Splash, "⚡ DRX HUB ⚡", 22, UDim2.new(0, 0, 0, 70), UDim2.new(1, 0, 0, 30), Enum.Font.GothamBlack)
title.TextXAlignment = Enum.TextXAlignment.Center
local loading = Label(Splash, T("Loading"), 10, UDim2.new(0, 0, 0, 102), UDim2.new(1, 0, 0, 18), nil, "Muted")
loading.TextXAlignment = Enum.TextXAlignment.Center

local bar = Make("Frame", {Position = UDim2.new(0, 20, 1, -20), Size = UDim2.new(1, -40, 0, 6), BorderSizePixel = 0}, Splash)
Bind(bar, "BackgroundColor3", "Panel2")
Corner(bar, 3)
local fill = Make("Frame", {Size = UDim2.fromScale(0, 1), BorderSizePixel = 0}, bar)
Bind(fill, "BackgroundColor3", "Accent")
Corner(fill, 3)

Tween(Runner, 1.6, {Position = UDim2.new(1, -65, 0, 14)}, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
Tween(fill, 1.6, {Size = UDim2.fromScale(1, 1)}, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)

task.delay(1.8, function()
    if not Gui.Parent then return end
    Splash:Destroy()
    OpenMain()
end)

-- petir sesekali
task.spawn(function()
    while Gui.Parent do
        task.wait(math.random(6, 10))
        if Gui.Parent then Lightning() end
    end
end)

print("DRX HUB V" .. CONFIG.Version .. " loaded successfully.")