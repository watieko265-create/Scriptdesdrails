--========================================================
-- dupe.lua | DRX HUB V5.0 — Real Item Giver
-- Cocok ID/EN, clone item ke dekat pemain + trigger "Ambil"
--========================================================

local Players = game:GetService("Players")
local DRX = _G.DRX
if not DRX then return warn("[DRX][dupe] hub belum siap") end

local Player = DRX.Player or Players.LocalPlayer
local CONFIG = { DefaultCount = 5, MaxCount = 50 }

-- Mapping nama item UI (ID & EN) ke keyword model/tool
local ITEM_MAP = {
    ["batu bara"] = {"batu bara", "coal", "batubara"},
    ["coal"] = {"batu bara", "coal", "batubara"},
    ["perban"] = {"perban", "bandage"},
    ["bandage"] = {"perban", "bandage"},
    ["minyak ular"] = {"minyak ular", "snake oil", "snakeoil", "snake_oil"},
    ["snake oil"] = {"minyak ular", "snake oil", "snakeoil", "snake_oil"},
    ["pistol revolver"] = {"revolver", "pistol revolver"},
    ["revolver"] = {"revolver", "pistol revolver"},
    ["shotgun"] = {"shotgun"},
    ["rifle"] = {"rifle"},
    ["revolver ammo"] = {"revolver ammo", "revolverammo", "ammo revolver"},
    ["shotgun shells"] = {"shotgun shells", "shells", "shell"},
    ["rifle ammo"] = {"rifle ammo", "rifleammo"},
    ["molotov"] = {"molotov"},
    ["dynamite"] = {"dynamite"},
    ["gold bar"] = {"gold bar", "emas", "goldbar", "gold"},
}

local function getKeys(name)
    local low = string.lower(name or "")
    return ITEM_MAP[low] or {low}
end

local function matches(name, keys)
    if type(name) ~= "string" then return false end
    local low = string.lower(name)
    for _, kw in ipairs(keys) do
        if low:find(kw, 1, true) then return true end
    end
    return false
end

-- Cari model item di workspace / RuntimeItems
local function findModel(keys)
    local roots = {}
    local rt = workspace:FindFirstChild("RuntimeItems")
    if rt then table.insert(roots, rt) end
    table.insert(roots, workspace)

    for _, root in ipairs(roots) do
        for _, obj in ipairs(root:GetDescendants()) do
            if (obj:IsA("Model") or obj:IsA("BasePart") or obj:IsA("Tool")) then
                if matches(obj.Name, keys) then
                    -- skip karakter pemain
                    if not (Player.Character and obj:IsDescendantOf(Player.Character)) then
                        if not obj:FindFirstChildOfClass("Humanoid") then
                            return obj
                        end
                    end
                end
            end
        end
    end
    return nil
end

local function triggerPrompt(prompt)
    if not prompt or not prompt.Parent then return end
    pcall(function()
        prompt.HoldDuration = 0
        prompt.RequiresLineOfSight = false
        prompt.MaxActivationDistance = 30
        prompt.Enabled = true
        prompt:InputHoldBegin()
        task.wait(0.05)
        prompt:InputHoldEnd()
    end)
end

-- Spawn/clone item di dekat pemain lalu picu "Ambil"
local function spawnAndPickup(model, displayName, count)
    local char = Player.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not char or not hrp then return 0 end

    local placed = 0
    local origin = hrp.CFrame
    local parent = workspace:FindFirstChild("RuntimeItems") or workspace

    for i = 1, count do
        local ok, clone = pcall(function() return model:Clone() end)
        if ok and clone then
            local angle = (i / count) * math.pi * 2
            local offset = Vector3.new(math.cos(angle) * 2.5, 0, math.sin(angle) * 2.5)
            local pos = origin.Position + origin.LookVector * 3 + offset

            local params = RaycastParams.new()
            params.FilterType = Enum.RaycastFilterType.Blacklist
            params.FilterDescendantsInstances = {char}
            local ray = workspace:Raycast(pos + Vector3.new(0, 8, 0), Vector3.new(0, -30, 0), params)
            local y = ray and ray.Position.Y or (pos.Y - 2)
            local finalPos = Vector3.new(pos.X, y + 0.5, pos.Z)

            if clone:IsA("Model") then
                pcall(function() clone:PivotTo(CFrame.new(finalPos)) end)
            elseif clone:IsA("BasePart") then
                pcall(function() clone.Position = finalPos end)
            end

            clone.Parent = parent
            placed = placed + 1

            local prompt = clone:FindFirstChildWhichIsA("ProximityPrompt", true)
            if not prompt and clone:IsA("BasePart") then
                prompt = Instance.new("ProximityPrompt")
                prompt.Parent = clone
            end
            if prompt then
                task.delay(0.08, function()
                    triggerPrompt(prompt)
                end)
            end
        end
        task.wait(0.08)
    end

    return placed
end

-- Fallback Tool ke Backpack (biar bisa langsung dipakai, terutama heal/weapon)
local function giveBackpackTool(displayName, count)
    local bp = Player:FindFirstChild("Backpack")
    if not bp then return 0 end
    local added = 0
    for i = 1, math.min(count, 3) do
        local tool = Instance.new("Tool")
        tool.Name = displayName
        tool.RequiresHandle = false
        tool.CanBeDropped = false

        local handle = Instance.new("Part")
        handle.Name = "Handle"
        handle.Size = Vector3.new(0.4, 0.4, 0.4)
        handle.Transparency = 1
        handle.CanCollide = false
        handle.Massless = true
        handle.Parent = tool

        local low = string.lower(displayName)
        if low:find("perban") or low:find("bandage") or low:find("minyak") or low:find("snake") then
            tool.Activated:Connect(function()
                local c = Player.Character
                local h = c and c:FindFirstChildOfClass("Humanoid")
                if h and h.Health > 0 then
                    h.Health = math.min(h.MaxHealth, h.Health + 30)
                end
            end)
        end

        tool.Parent = bp
        added = added + 1
    end
    return added
end

function DRX.SpawnItemSmart(displayName, count)
    count = math.clamp(tonumber(count) or CONFIG.DefaultCount, 1, CONFIG.MaxCount)
    local keys = getKeys(displayName)

    local model = findModel(keys)
    local placed = 0
    if model then
        placed = spawnAndPickup(model, displayName, count)
    end

    local bpAdded = giveBackpackTool(displayName, placed > 0 and 1 or count)

    if DRX.Notify then
        if placed > 0 then
            DRX.Notify(string.format("📦 %s ×%d ditaruh di dekatmu (auto Ambil)", displayName, placed))
        elseif bpAdded > 0 then
            DRX.Notify(string.format("📦 %s ×%d masuk Backpack", displayName, bpAdded))
        else
            DRX.Notify("❌ Gagal memberi " .. displayName .. " (model tidak ketemu)")
        end
    end

    return bpAdded, placed, 0
end

DRX.GiveItemToBackpack = function(name, count)
    return giveBackpackTool(name, count or 1)
end

print("[DRX][dupe] dupe.lua siap (Bring Item + auto Ambil).")
