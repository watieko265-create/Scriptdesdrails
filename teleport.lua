--========================================================
-- features/teleport.lua | DRX HUB V5.0
-- Fitur: Peta Tujuan — panel visual + klik teleport instant
-- ToggleKey: "Teleport" (sesuai ui.lua)
--========================================================

local DRX = _G.DRX
if not DRX then
    warn("[DRX][teleport] core.lua belum di-load.")
    return
end

if DRX._TELEPORT_LOADED then
    print("[DRX][teleport] Sudah loaded sebelumnya.")
    return
end
DRX._TELEPORT_LOADED = true

-- ═══════════════════════════════════════════════════════
-- COLOR PALETTE (matching Electric Blue theme)
-- ═══════════════════════════════════════════════════════
local rgb = Color3.fromRGB
local COLORS = {
    Background = rgb(8, 13, 25),
    Sidebar    = rgb(12, 20, 37),
    Panel      = rgb(17, 28, 49),
    Panel2     = rgb(30, 46, 74),
    Accent     = rgb(35, 130, 255),
    Muted      = rgb(148, 165, 190),
    Border     = rgb(38, 68, 105),
    Text       = rgb(245, 249, 255),
    Success    = rgb(40, 210, 135),
    Danger     = rgb(255, 65, 85),
    Gold       = rgb(255, 215, 0),
    Orange     = rgb(255, 140, 0),
}

-- ═══════════════════════════════════════════════════════
-- KONFIGURASI
-- ═══════════════════════════════════════════════════════
local CONFIG = {
    SearchRadius    = 5000,   -- radius maksimum pencarian destinasi (stud)
    LockTime        = 0.30,   -- durasi anchor lock saat teleport (anti rubberband)
    RefreshInterval = 1.00,   -- update jarak tiap 1 detik
    PanelWidth      = 400,
    PanelHeight     = 540,
    AutoCycleDelay  = 0.60,   -- jeda antar destinasi di mode auto cycle
    AfterTeleportDelay = 0.25, -- jeda kecil sebelum refresh jarak setelah teleport
}

-- ═══════════════════════════════════════════════════════
-- DESTINASI
-- ═══════════════════════════════════════════════════════
local DESTINATIONS = {
    { key = "Bond",     icon = "💎", name = "Bond",         keywords = { "bond" } },
    { key = "Bank",     icon = "🏦", name = "Bank / Vault", keywords = { "bank", "vault", "safe", "deposit" } },
    { key = "Banker",   icon = "🔫", name = "Banker NPC",   keywords = { "banker" } },
    { key = "Captain",  icon = "👑", name = "Captain",      keywords = { "captain", "prescott" } },
    { key = "Werewolf", icon = "🐺", name = "Werewolf",     keywords = { "werewolf" } },
    { key = "Shop",     icon = "💰", name = "Shop / Sell",  keywords = { "shop", "sell", "peddler", "trader", "merchant", "vendor" } },
    { key = "Doctor",   icon = "🧪", name = "Doctor",       keywords = { "doctor", "snake", "medical" } },
    { key = "Finish",   icon = "🏁", name = "Finish Line",  keywords = { "finish", "mexico", "endzone", "extraction" } },
}

-- ═══════════════════════════════════════════════════════
-- STATE
-- ═══════════════════════════════════════════════════════
local Runtime = {
    on            = false,
    panel         = nil,
    cards         = {},       -- key -> {card, stroke, distLbl, dest}
    refreshThread = nil,
    autoOn        = false,
    autoThread    = nil,
    dragConn      = nil,
    lastScanPos   = nil,
}

-- ═══════════════════════════════════════════════════════
-- HELPER — buat element
-- ═══════════════════════════════════════════════════════
local function makeEl(className, props, parent)
    local el = Instance.new(className)
    for k, v in pairs(props) do el[k] = v end
    el.Parent = parent
    return el
end

local function addCorner(parent, radius)
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, radius or 10)
    c.Parent = parent
    return c
end

local function addStroke(parent, color, thickness)
    local s = Instance.new("UIStroke")
    s.Color = color or COLORS.Border
    s.Thickness = thickness or 1
    s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    s.Parent = parent
    return s
end

-- ═══════════════════════════════════════════════════════
-- HELPER — cari destinasi terdekat (single scan)
-- ═══════════════════════════════════════════════════════
local function scanAllDestinations()
    local char, hrp = DRX.GetChar()
    if not char or not hrp then return {} end
    local myPos = hrp.Position

    local results = {}
    for _, dest in ipairs(DESTINATIONS) do
        results[dest.key] = { dist = math.huge, pos = nil, name = nil }
    end

    local roots = { workspace }
    local rt = workspace:FindFirstChild("RuntimeItems")
    if rt then table.insert(roots, 1, rt) end

    for _, root in ipairs(roots) do
        local ok, list = pcall(function() return root:GetDescendants() end)
        if ok then
            for _, obj in ipairs(list) do
                if obj and obj.Parent and obj ~= char then
                    if not obj:IsDescendantOf(char) then
                        if obj:IsA("Model") or obj:IsA("BasePart") then
                            local nm = type(obj.Name) == "string" and string.lower(obj.Name) or ""
                            for _, dest in ipairs(DESTINATIONS) do
                                for _, kw in ipairs(dest.keywords) do
                                    if nm:find(kw, 1, true) then
                                        local pos = DRX.GetObjPos(obj)
                                        if pos then
                                            local d = (pos - myPos).Magnitude
                                            if d < results[dest.key].dist then
                                                results[dest.key].dist = d
                                                results[dest.key].pos = pos
                                                results[dest.key].name = obj.Name
                                            end
                                        end
                                        break
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    return results
end

local function findNearestByKey(key)
    local dest = nil
    for _, d in ipairs(DESTINATIONS) do
        if d.key == key then dest = d; break end
    end
    if not dest then return nil end

    local results = scanAllDestinations()
    local r = results[key]
    if r and r.pos then
        return { obj = nil, pos = r.pos, dist = r.dist, name = r.name }
    end
    return nil
end

-- ═══════════════════════════════════════════════════════
-- REFRESH JARAK (single scan → update semua kartu)
-- ═══════════════════════════════════════════════════════
local function refreshAllDistances()
    if not Runtime.panel then return end

    local results = scanAllDestinations()

    for key, data in pairs(Runtime.cards) do
        local r = results[key]
        if r and r.pos and r.dist <= CONFIG.SearchRadius then
            data.distLbl.Text = math.floor(r.dist) .. " stud"
            data.distLbl.TextColor3 = COLORS.Success
            data.stroke.Color = COLORS.Accent
        else
            data.distLbl.Text = "tidak ada"
            data.distLbl.TextColor3 = COLORS.Danger
            data.stroke.Color = COLORS.Border
        end
    end
end

-- ═══════════════════════════════════════════════════════
-- AUTO CYCLE
-- ═══════════════════════════════════════════════════════
local function stopAutoCycle()
    Runtime.autoOn = false
    if Runtime.autoThread then
        pcall(task.cancel, Runtime.autoThread)
        Runtime.autoThread = nil
    end
end

local function startAutoCycle()
    if Runtime.autoThread then return end
    Runtime.autoOn = true
    Runtime.autoThread = task.spawn(function()
        while Runtime.autoOn and Runtime.on do
            for _, dest in ipairs(DESTINATIONS) do
                if not Runtime.autoOn or not Runtime.on then break end
                local found = findNearestByKey(dest.key)
                if found then
                    DRX.SafeTeleport(found.pos, CONFIG.LockTime)
                    if DRX.Notify then
                        DRX.Notify("🔄 Auto → " .. dest.name)
                    end
                    task.wait(CONFIG.AutoCycleDelay)
                end
            end
            task.wait(0.3)
        end
    end)
end

-- ═══════════════════════════════════════════════════════
-- SYNC TOGGLE UI (via firesignal — best effort)
-- ═══════════════════════════════════════════════════════
local function trySyncToggleOff()
    if not firesignal then return false end
    local gui = DRX.PlayerGui

    for _, d in ipairs(gui:GetDescendants()) do
        if d:IsA("TextButton") and d.Parent then
            local parent = d.Parent
            if parent and parent:IsA("Frame") then
                for _, child in ipairs(parent:GetChildren()) do
                    if child:IsA("TextLabel") and child.Text then
                        local low = string.lower(child.Text)
                        if low:find("teleport") or low:find("tujuan") then
                            -- Cek ini track button (bukan tombol lain)
                            if d.Text == "" or d.Text == nil then
                                local ok = pcall(function() firesignal(d.Activated) end)
                                if ok then return true end
                            end
                        end
                    end
                end
            end
        end
    end
    return false
end

-- ═══════════════════════════════════════════════════════
-- BUILD PANEL
-- ═══════════════════════════════════════════════════════
local function buildPanel()
    if Runtime.panel and Runtime.panel.Parent then return Runtime.panel end

    local gui = DRX.PlayerGui

    local panel = makeEl("Frame", {
        Name = "DRX_TeleportMap",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(CONFIG.PanelWidth, CONFIG.PanelHeight),
        BackgroundColor3 = COLORS.Background,
        BorderSizePixel = 0,
        Visible = true,
        ZIndex = 90,
    }, gui)
    addCorner(panel, 16)
    addStroke(panel, COLORS.Accent, 2)

    -- Header
    local header = makeEl("Frame", {
        Size = UDim2.new(1, 0, 0, 52),
        BackgroundColor3 = COLORS.Sidebar,
        BorderSizePixel = 0,
    }, panel)
    addCorner(header, 16)

    -- Header bottom fix
    makeEl("Frame", {
        Size = UDim2.new(1, 0, 0, 20),
        Position = UDim2.new(0, 0, 1, -20),
        BackgroundColor3 = COLORS.Sidebar,
        BorderSizePixel = 0,
    }, header)

    -- Title
    makeEl("TextLabel", {
        Size = UDim2.new(1, -100, 0, 22),
        Position = UDim2.new(0, 14, 0, 6),
        BackgroundTransparency = 1,
        Text = "🗺️ PETA TUJUAN",
        TextColor3 = COLORS.Text,
        TextSize = 15,
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, header)

    makeEl("TextLabel", {
        Size = UDim2.new(1, -100, 0, 16),
        Position = UDim2.new(0, 14, 0, 28),
        BackgroundTransparency = 1,
        Text = "Klik kartu untuk teleport instan",
        TextColor3 = COLORS.Muted,
        TextSize = 10,
        Font = Enum.Font.Gotham,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, header)

    -- Auto toggle
    local autoBtn = makeEl("TextButton", {
        Size = UDim2.fromOffset(58, 30),
        Position = UDim2.new(1, -110, 0.5, -15),
        BackgroundColor3 = COLORS.Panel2,
        Text = "AUTO",
        TextColor3 = COLORS.Text,
        TextSize = 10,
        Font = Enum.Font.GothamBold,
        AutoButtonColor = false,
        BorderSizePixel = 0,
    }, header)
    addCorner(autoBtn, 8)
    addStroke(autoBtn, COLORS.Border, 1)

    -- Close button
    local closeBtn = makeEl("TextButton", {
        Size = UDim2.fromOffset(30, 30),
        Position = UDim2.new(1, -42, 0.5, -15),
        BackgroundColor3 = COLORS.Danger,
        Text = "✕",
        TextColor3 = COLORS.Text,
        TextSize = 14,
        Font = Enum.Font.GothamBold,
        AutoButtonColor = false,
        BorderSizePixel = 0,
    }, header)
    addCorner(closeBtn, 8)

    -- Draggable
    local dragging, dragStart, startPos
    header.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPos = panel.Position
            input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then
                    dragging = false
                end
            end)
        end
    end)

    Runtime.dragConn = DRX.UIS.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement
        or input.UserInputType == Enum.UserInputType.Touch) then
            local delta = input.Position - dragStart
            panel.Position = UDim2.new(
                startPos.X.Scale, startPos.X.Offset + delta.X,
                startPos.Y.Scale, startPos.Y.Offset + delta.Y
            )
        end
    end)

    -- Cards container
    local cardsContainer = makeEl("Frame", {
        Size = UDim2.new(1, -16, 1, -60),
        Position = UDim2.new(0, 8, 0, 56),
        BackgroundTransparency = 1,
    }, panel)

    makeEl("UIGridLayout", {
        CellSize = UDim2.new(0.5, -8, 0, 92),
        CellPadding = UDim2.new(0, 8, 0, 8),
        SortOrder = Enum.SortOrder.LayoutOrder,
        HorizontalAlignment = Enum.HorizontalAlignment.Center,
    }, cardsContainer)

    -- Cards
    for i, dest in ipairs(DESTINATIONS) do
        local card = makeEl("TextButton", {
            Name = "Card_" .. dest.key,
            LayoutOrder = i,
            BackgroundColor3 = COLORS.Panel,
            Text = "",
            AutoButtonColor = false,
            BorderSizePixel = 0,
        }, cardsContainer)
        addCorner(card, 10)
        local cardStroke = addStroke(card, COLORS.Border, 1)

        -- Icon
        makeEl("TextLabel", {
            Size = UDim2.new(1, 0, 0, 34),
            Position = UDim2.new(0, 0, 0, 4),
            BackgroundTransparency = 1,
            Text = dest.icon,
            TextSize = 28,
            Font = Enum.Font.Gotham,
            TextXAlignment = Enum.TextXAlignment.Center,
            TextYAlignment = Enum.TextYAlignment.Center,
        }, card)

        -- Name
        makeEl("TextLabel", {
            Size = UDim2.new(1, -8, 0, 18),
            Position = UDim2.new(0, 4, 0, 40),
            BackgroundTransparency = 1,
            Text = dest.name,
            TextColor3 = COLORS.Text,
            TextSize = 11,
            Font = Enum.Font.GothamBold,
            TextXAlignment = Enum.TextXAlignment.Center,
        }, card)

        -- Distance
        local distLbl = makeEl("TextLabel", {
            Size = UDim2.new(1, -8, 0, 16),
            Position = UDim2.new(0, 4, 0, 60),
            BackgroundTransparency = 1,
            Text = "mencari...",
            TextColor3 = COLORS.Muted,
            TextSize = 10,
            Font = Enum.Font.Gotham,
            TextXAlignment = Enum.TextXAlignment.Center,
        }, card)

        -- Save refs
        Runtime.cards[dest.key] = {
            card     = card,
            stroke   = cardStroke,
            distLbl  = distLbl,
            dest     = dest,
        }

        -- Click handler
        card.Activated:Connect(function()
            local found = findNearestByKey(dest.key)
            if found then
                -- Flash effect on card
                cardStroke.Color = COLORS.Success
                task.delay(0.4, function()
                    if Runtime.cards[dest.key] then
                        Runtime.cards[dest.key].stroke.Color = COLORS.Accent
                    end
                end)

                DRX.SafeTeleport(found.pos, CONFIG.LockTime)
                if DRX.Notify then
                    DRX.Notify(string.format("🎯 Teleport → %s (%d stud)",
                        dest.name, math.floor(found.dist)))
                end

                -- Refresh after short delay
                task.spawn(function()
                    task.wait(CONFIG.AfterTeleportDelay)
                    pcall(refreshAllDistances)
                end)
            else
                -- Not found: flash red
                cardStroke.Color = COLORS.Danger
                task.delay(0.6, function()
                    if Runtime.cards[dest.key] then
                        Runtime.cards[dest.key].stroke.Color = COLORS.Border
                    end
                end)
                if DRX.Notify then
                    DRX.Notify("❌ " .. dest.name .. " tidak ditemukan")
                end
            end
        end)
    end

    -- Auto button handler
    autoBtn.Activated:Connect(function()
        Runtime.autoOn = not Runtime.autoOn
        if Runtime.autoOn then
            autoBtn.BackgroundColor3 = COLORS.Accent
            autoBtn.Text = "AUTO ●"
            startAutoCycle()
        else
            autoBtn.BackgroundColor3 = COLORS.Panel2
            autoBtn.Text = "AUTO"
            stopAutoCycle()
        end
    end)

    -- Close button
    closeBtn.Activated:Connect(function()
        -- Try sync via firesignal (cleanest - closes panel AND updates toggle)
        if trySyncToggleOff() then
            return
        end
        -- Fallback: manual close
        DRX.HandleToggle("Teleport", false)
    end)

    Runtime.panel = panel
    return panel
end

-- ═══════════════════════════════════════════════════════
-- ACTIVATE / DEACTIVATE
-- ═══════════════════════════════════════════════════════
local function activate()
    if Runtime.on then return true end

    -- Cek lobby
    if DRX.IsInLobby and DRX.IsInLobby() then
        if DRX.Notify then
            DRX.Notify("⚠️ Masih di lobby, tekan MAIN dulu")
        end
        return false
    end

    Runtime.on = true
    buildPanel()

    -- First refresh
    task.spawn(function()
        task.wait(0.15)
        pcall(refreshAllDistances)
    end)

    -- Refresh loop
    Runtime.refreshThread = task.spawn(function()
        while Runtime.on do
            pcall(refreshAllDistances)
            task.wait(CONFIG.RefreshInterval)
        end
    end)

    if DRX.Notify then
        DRX.Notify("🗺️ Peta Tujuan terbuka")
    end
    return true
end

local function deactivate()
    Runtime.on = false
    stopAutoCycle()

    if Runtime.refreshThread then
        pcall(task.cancel, Runtime.refreshThread)
        Runtime.refreshThread = nil
    end

    if Runtime.dragConn then
        pcall(function() Runtime.dragConn:Disconnect() end)
        Runtime.dragConn = nil
    end

    if Runtime.panel then
        pcall(function() Runtime.panel:Destroy() end)
        Runtime.panel = nil
    end
    Runtime.cards = {}

    -- Sync state
    if DRX.ToggleState then
        DRX.ToggleState.Teleport = false
    end

    if DRX.Notify then
        DRX.Notify("🗺️ Peta Tujuan ditutup")
    end
end

-- ═══════════════════════════════════════════════════════
-- REGISTER KE HUB
-- ═══════════════════════════════════════════════════════
if DRX.RegisterFeature then
    DRX.RegisterFeature("TeleportMap", {
        ToggleKey = "Teleport",
        Activate = activate,
        Deactivate = deactivate,
    })
else
    DRX.StartTeleportMap = activate
    DRX.StopTeleportMap = deactivate
end

-- ═══════════════════════════════════════════════════════
-- EXPOSE UNTUK FITUR LAIN
-- ═══════════════════════════════════════════════════════
DRX.TeleportTo = function(key)
    local found = findNearestByKey(key)
    if found then
        DRX.SafeTeleport(found.pos, CONFIG.LockTime)
        return true
    end
    return false
end

DRX.GetDestinationList = function()
    return DESTINATIONS
end

print("[DRX][teleport] features/teleport.lua loaded.")