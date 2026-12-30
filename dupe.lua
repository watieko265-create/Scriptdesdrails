--========================================================
-- dupe.lua | DRX HUB V5.0 — FORCE SERVER ACCEPT ITEM
--========================================================

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local DRX = _G.DRX
if not DRX then return warn("[DRX][dupe] hub belum siap") end

local Player = DRX.Player or Players.LocalPlayer

-- Ambil RemoteEvent dari game
local Event = RS:WaitForChild("Shared", 10)
    and RS.Shared:WaitForChild("Universe", 10)
    and RS.Shared.Universe:WaitForChild("Network", 10)
    and RS.Shared.Universe.Network:WaitForChild("RemoteEvent", 10)
    and RS.Shared.Universe.Network.RemoteEvent:WaitForChild("Actionable", 10)

local Remotes = require(RS.Shared.Universe.Remotes)

-- Mapping nama item UI ke ObjectId ECS
local ITEM_MAP = {
    ["batu bara"] = "coal", ["coal"] = "coal",
    ["perban"] = "bandage", ["bandage"] = "bandage",
    ["minyak ular"] = "snakeoil", ["snake oil"] = "snakeoil", ["snakeoil"] = "snakeoil",
    ["pistol revolver"] = "revolver", ["revolver"] = "revolver",
    ["shotgun"] = "shotgun", ["rifle"] = "rifle",
    ["revolver ammo"] = "revolverammo", ["shotgun shells"] = "shotgunshells",
    ["rifle ammo"] = "rifleammo", ["molotov"] = "molotov",
    ["dynamite"] = "dynamite", ["gold bar"] = "goldbar",
}

-- Fungsi paksa server menerima item ke Sack
local function forceStoreToSack(objectId, count)
    if not Remotes or not Remotes.Store then
        return false, "Remotes.Store tidak ditemukan"
    end

    local success = pcall(function()
        for i = 1, count do
            Remotes.Store:FireServer(objectId)
            if Event then Event:FireServer(objectId) end
            task.wait(0.05)
        end
    end)

    return success
end

-- Fungsi buat Tool untuk item yang bisa dipakai (heal)
local function createHealTool(displayName, objectId)
    local bp = Player:FindFirstChild("Backpack")
    if not bp then return nil end

    local tool = Instance.new("Tool")
    tool.Name = displayName
    tool.RequiresHandle = false
    tool.CanBeDropped = false
    tool.ToolTip = "Minum untuk sembuh"

    tool.Activated:Connect(function()
        local char = Player.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if hum and hum.Health > 0 then
            local healAmount = (objectId == "snakeoil") and 50 or 25
            hum.Health = math.min(hum.MaxHealth, hum.Health + healAmount)
        end
    end)

    tool.Parent = bp
    return tool
end

-- Fungsi utama
function DRX.SpawnItemSmart(displayName, count)
    count = math.clamp(tonumber(count) or 1, 1, 50)
    local key = string.lower(displayName or "")
    local objectId = ITEM_MAP[key] or key

    -- 1. Paksa server menyimpan ke Sack
    local ok, err = forceStoreToSack(objectId, count)

    -- 2. Untuk item heal, buat Tool di Backpack
    local toolAdded = false
    if objectId == "snakeoil" or objectId == "bandage" then
        toolAdded = createHealTool(displayName, objectId)
    end

    if DRX.Notify then
        if ok then
            DRX.Notify(string.format("📦 %s ×%d dipaksa masuk Kantong (server)", displayName, count))
        else
            DRX.Notify("❌ Gagal paksa server: " .. tostring(err))
        end
    end
    return toolAdded, 0, ok and count or 0
end

print("[DRX][dupe] dupe.lua siap — FORCE SERVER mode.")
