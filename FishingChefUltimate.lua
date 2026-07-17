-- Fishing Chef Ultimate
-- Target experience: Fishing Chef (PlaceId 88599461076137)
-- Standalone executor script; no external UI library is required.

local repo = "https://raw.githubusercontent.com/xiaolime666/FishChef/main/"

local TARGET_PLACE_ID = 88599461076137
local ENV = (getgenv and getgenv()) or _G

if ENV.FishingChefUltimate and type(ENV.FishingChefUltimate.Unload) == "function" then
    pcall(function()
        ENV.FishingChefUltimate:Unload()
    end)
end

local Hub = {
    Alive = true,
    Version = "1.0.0",
    Connections = {},
    Jobs = {},
    Logs = {},
    Stats = {
        FishCycles = 0,
        SellCalls = 0,
        Cooked = 0,
        Errors = 0,
    },
    Remotes = {},
}

ENV.FishingChefUltimate = Hub

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")
local VirtualUser = game:GetService("VirtualUser")
local TeleportService = game:GetService("TeleportService")
local HttpService = game:GetService("HttpService")
local CoreGui = game:GetService("CoreGui")

local LocalPlayer = Players.LocalPlayer

local Defaults = {
    AutoFish = false,
    AutoSell = false,
    AutoCook = false,
    FishingLocation = "Stay Here",
    CookDish = "Nigiri",
    FishCastPower = 99999999999,
    FishCastDelay = 2.8,
    FishCycleDelay = 0.8,
    SellInterval = 4,
    SellBatchSize = 20,
    SellFallbackSweep = false,
    SellSweepMax = 1000,
    CookStepDelay = 0.20,
    CookInterval = 3.5,
    FreezeWhileFishing = false,
    AntiAFK = true,
    AntiKick = true,
    RemoteSpy = false,
    AutoReconnect = false,
    EnforceMovement = false,
    WalkSpeed = 16,
    JumpPower = 50,
    Fly = false,
    FlySpeed = 60,
    Noclip = false,
    InfiniteJump = false,
    AntiFling = false,
    Fullbright = false,
    NoFog = false,
    TimeMode = "Game",
}

local Config = {}
for key, value in pairs(Defaults) do
    Config[key] = value
end
Hub.Config = Config

local Locations = {
    ["Stay Here"] = nil,
    ["Moon Tuna Hunt"] = Vector3.new(60, 10, -858),
    ["Moon Tuna Island 2"] = Vector3.new(-166, 9, -817),
    ["Moon Tuna Island 3"] = Vector3.new(40, 8, -586),
    ["Koi Pond"] = Vector3.new(-88, 11, -1350),
    ["Shark Hunt"] = Vector3.new(-16, 4, 325),
    ["Bamboo Islands"] = Vector3.new(-2359, 4, -928),
    ["Snow Islands"] = Vector3.new(-3743, 6, 1484),
    ["Koi Farm"] = Vector3.new(-112.332, 2.689, -1336.005),
    ["Snow Peak"] = Vector3.new(-3875.299, 38.839, 1557.888),
    ["Outer Island"] = Vector3.new(-1315.620, 37.832, 1635.639),
    ["Ocean"] = Vector3.new(-2.137, 23.070, 175.539),
}

local LocationNames = {
    "Stay Here",
    "Moon Tuna Hunt",
    "Moon Tuna Island 2",
    "Moon Tuna Island 3",
    "Koi Pond",
    "Shark Hunt",
    "Bamboo Islands",
    "Snow Islands",
    "Koi Farm",
    "Snow Peak",
    "Outer Island",
    "Ocean",
}

local ConfigFolder = "FishingChefUltimate"
local ConfigPath = ConfigFolder .. "/config.json"

local function canUseFiles()
    return type(writefile) == "function"
        and type(readfile) == "function"
        and type(isfile) == "function"
end

function Hub:Log(message)
    local text = tostring(message)
    table.insert(self.Logs, 1, os.date and (os.date("%H:%M:%S") .. "  " .. text) or text)
    while #self.Logs > 40 do
        table.remove(self.Logs)
    end
    print("[FishingChefUltimate] " .. text)
    if self.StatusLabel then
        self.StatusLabel.Text = text
    end
end

function Hub:Connect(signal, callback)
    local connection = signal:Connect(callback)
    table.insert(self.Connections, connection)
    return connection
end

function Hub:LoadConfig()
    if not canUseFiles() or not isfile(ConfigPath) then
        return
    end

    local ok, decoded = pcall(function()
        return HttpService:JSONDecode(readfile(ConfigPath))
    end)

    if not ok or type(decoded) ~= "table" then
        self:Log("Config load failed")
        return
    end

    for key, defaultValue in pairs(Defaults) do
        if decoded[key] ~= nil and type(decoded[key]) == type(defaultValue) then
            Config[key] = decoded[key]
        end
    end

    -- Automation never starts silently after injection.
    Config.AutoFish = false
    Config.AutoSell = false
    Config.AutoCook = false
    Config.Fly = false
end

function Hub:SaveConfig()
    if not canUseFiles() then
        self:Log("Executor does not support config files")
        return false
    end

    local ok, err = pcall(function()
        if type(isfolder) == "function" and type(makefolder) == "function" then
            if not isfolder(ConfigFolder) then
                makefolder(ConfigFolder)
            end
        elseif type(makefolder) == "function" then
            pcall(makefolder, ConfigFolder)
        end

        writefile(ConfigPath, HttpService:JSONEncode(Config))
    end)

    if ok then
        self:Log("Config saved")
        return true
    end

    self:Log("Config save failed: " .. tostring(err))
    return false
end

Hub:LoadConfig()

local function getCharacter()
    return LocalPlayer.Character
end

local function getHumanoid()
    local character = getCharacter()
    return character and character:FindFirstChildOfClass("Humanoid") or nil
end

local function getRoot()
    local character = getCharacter()
    return character and character:FindFirstChild("HumanoidRootPart") or nil
end

function Hub:Teleport(position)
    local root = getRoot()
    if not root or not position then
        return false
    end
    root.CFrame = CFrame.new(position + Vector3.new(0, 2.5, 0))
    return true
end

local function findChild(parent, name, timeout)
    if not parent then
        return nil
    end
    local found = parent:FindFirstChild(name)
    if found then
        return found
    end
    return parent:WaitForChild(name, timeout or 8)
end

function Hub:ResolveRemotes()
    local packages = findChild(ReplicatedStorage, "Packages", 8)
    local knit = findChild(packages, "Knit", 8)
    local services = findChild(knit, "Services", 8)
    local fishService = findChild(services, "Fish", 8)
    local rf = findChild(fishService, "RF", 8)
    local re = findChild(fishService, "RE", 8)

    self.FishService = fishService
    self.RF = rf
    self.RE = re

    local definitions = {
        CastRequest = {rf, "CastRequest"},
        MinigameResolved = {rf, "MinigameResolved"},
        RequestFishData = {rf, "RequestFishData"},
        StartCutSession = {rf, "StartCutSession"},
        CutFish = {rf, "CutFish"},
        RequestRestaurauntData = {rf, "RequestRestaurauntData"},
        Cook = {rf, "Cook"},
        SellFish = {re, "SellFish"},
        CutAction = {re, "CutAction"},
        ServerAnims = {re, "ServerAnims"},
    }

    for key, definition in pairs(definitions) do
        local parent = definition[1]
        local name = definition[2]
        self.Remotes[key] = parent and parent:FindFirstChild(name) or nil
    end

    local ready = self.Remotes.CastRequest
        and self.Remotes.MinigameResolved
        and self.Remotes.RequestFishData
        and self.Remotes.SellFish

    self:Log(ready and "Fishing remotes ready" or "Some fishing remotes are missing")
    return ready and true or false
end

function Hub:Invoke(name, ...)
    local remote = self.Remotes[name]
    if not remote or not remote:IsA("RemoteFunction") then
        self.Stats.Errors = self.Stats.Errors + 1
        self:Log("Missing RemoteFunction: " .. tostring(name))
        return false, nil
    end

    local ok, result = pcall(remote.InvokeServer, remote, ...)
    if not ok then
        self.Stats.Errors = self.Stats.Errors + 1
        self:Log(name .. " failed: " .. tostring(result))
        return false, nil
    end
    return true, result
end

function Hub:Fire(name, ...)
    local remote = self.Remotes[name]
    if not remote or not remote:IsA("RemoteEvent") then
        self.Stats.Errors = self.Stats.Errors + 1
        self:Log("Missing RemoteEvent: " .. tostring(name))
        return false
    end

    local ok, err = pcall(remote.FireServer, remote, ...)
    if not ok then
        self.Stats.Errors = self.Stats.Errors + 1
        self:Log(name .. " failed: " .. tostring(err))
        return false
    end
    return true
end

function Hub:StartJob(name, runner)
    self:StopJob(name)
    local token = {
        Cancelled = false,
    }
    self.Jobs[name] = token

    token.Thread = task.spawn(function()
        local ok, err = pcall(runner, token)
        if not ok and self.Alive and not token.Cancelled then
            self.Stats.Errors = self.Stats.Errors + 1
            self:Log(name .. " stopped: " .. tostring(err))
        end
        if self.Jobs[name] == token then
            self.Jobs[name] = nil
        end
    end)

    return token
end

function Hub:StopJob(name)
    local token = self.Jobs[name]
    if token then
        token.Cancelled = true
        self.Jobs[name] = nil
    end
end

function Hub:StopAutomation()
    Config.AutoFish = false
    Config.AutoSell = false
    Config.AutoCook = false
    self:StopJob("AutoFish")
    self:StopJob("AutoSell")
    self:StopJob("AutoCook")
    self:Log("Automation stopped")
end

function Hub:GetInventory()
    local ok, data = self:Invoke("RequestFishData")
    if not ok or type(data) ~= "table" then
        return {}
    end

    local source = data
    if type(data.Fish) == "table" then
        source = data.Fish
    elseif type(data.Inventory) == "table" then
        source = data.Inventory
    elseif type(data.Items) == "table" then
        source = data.Items
    end

    local fishList = {}
    for _, fish in pairs(source) do
        if type(fish) == "table" and fish.ID ~= nil then
            table.insert(fishList, {
                ID = fish.ID,
                CF = fish.CF or fish.Name or "tuna",
                Name = fish.Name or "fish",
                Weight = fish.Weight or fish.Data or 1,
                Mutations = fish.Mutations or {},
                Data = fish.Data or 1,
                Value = fish.Value or 0,
            })
        end
    end
    return fishList
end

function Hub:FishOnce()
    if not self.Remotes.CastRequest then
        self:ResolveRemotes()
    end

    local okCast = self:Invoke("CastRequest", Config.FishCastPower)
    if not okCast then
        return false
    end

    task.wait(math.max(0.05, Config.FishCastDelay))
    local okResolve = self:Invoke("MinigameResolved", true)
    if okResolve then
        self.Stats.FishCycles = self.Stats.FishCycles + 1
        return true
    end
    return false
end

function Hub:SetAutoFish(enabled)
    Config.AutoFish = enabled and true or false
    if not enabled then
        self:StopJob("AutoFish")
        return
    end

    self:StartJob("AutoFish", function(token)
        local target = Locations[Config.FishingLocation]
        if target then
            self:Teleport(target)
            task.wait(0.4)
        end

        local lockedCFrame = nil
        local root = getRoot()
        if Config.FreezeWhileFishing and root then
            lockedCFrame = root.CFrame
        end

        while self.Alive and Config.AutoFish and not token.Cancelled do
            if lockedCFrame then
                root = getRoot()
                if root then
                    root.CFrame = lockedCFrame
                    root.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
                end
            end

            self:FishOnce()
            task.wait(math.max(0.05, Config.FishCycleDelay))
        end
    end)
end

local function chunkArray(array, chunkSize)
    local chunks = {}
    local current = {}
    for _, item in ipairs(array) do
        table.insert(current, item)
        if #current >= chunkSize then
            table.insert(chunks, current)
            current = {}
        end
    end
    if #current > 0 then
        table.insert(chunks, current)
    end
    return chunks
end

function Hub:SellInventoryOnce()
    local fishList = self:GetInventory()
    local payload = {}

    for _, fish in ipairs(fishList) do
        table.insert(payload, {
            ID = fish.ID,
            Name = fish.Name,
            Weight = fish.Weight,
        })
    end

    if #payload > 0 then
        for _, batch in ipairs(chunkArray(payload, math.max(1, Config.SellBatchSize))) do
            if self:Fire("SellFish", batch) then
                self.Stats.SellCalls = self.Stats.SellCalls + 1
            end
            task.wait(0.08)
        end
        self:Log("Sell payload sent for " .. tostring(#payload) .. " fish")
        return #payload
    end

    if Config.SellFallbackSweep then
        for id = 1, math.max(1, Config.SellSweepMax) do
            self:Fire("SellFish", {
                {
                    ID = id,
                    Name = "fish",
                    Weight = 9999999999,
                },
            })
            self.Stats.SellCalls = self.Stats.SellCalls + 1
            if id % 25 == 0 then
                task.wait(0.05)
            end
        end
        self:Log("Fallback sell sweep completed")
        return Config.SellSweepMax
    end

    self:Log("Inventory returned no fish")
    return 0
end

function Hub:SetAutoSell(enabled)
    Config.AutoSell = enabled and true or false
    if not enabled then
        self:StopJob("AutoSell")
        return
    end

    self:StartJob("AutoSell", function(token)
        while self.Alive and Config.AutoSell and not token.Cancelled do
            self:SellInventoryOnce()
            task.wait(math.max(0.25, Config.SellInterval))
        end
    end)
end

function Hub:FindCuttingBoard()
    local code = Workspace:FindFirstChild("Code")
    local plots = code and code:FindFirstChild("Plots")
    local playerPlot = plots and plots:FindFirstChild(LocalPlayer.Name)
    local stall = playerPlot and playerPlot:FindFirstChild("STALL")
    local station = stall and stall:FindFirstChild("CookingStation")
    local direct = station and station:FindFirstChild("CuttingBoard")
    if direct then
        return direct
    end

    if playerPlot then
        for _, descendant in ipairs(playerPlot:GetDescendants()) do
            if descendant.Name == "CuttingBoard" then
                return descendant
            end
        end
    end
    return nil
end

function Hub:CookFish(fish, dish)
    local stepDelay = math.max(0.05, Config.CookStepDelay)
    self:Invoke("StartCutSession")
    task.wait(stepDelay)
    self:Fire("CutAction", 1)
    task.wait(stepDelay)
    self:Fire("CutAction", 2)
    task.wait(stepDelay)

    local board = self:FindCuttingBoard()
    if board then
        self:Fire("ServerAnims", "CuttingBoard", board, false)
    end

    task.wait(stepDelay)
    self:Invoke("CutFish", 1, 1.85)
    task.wait(stepDelay)
    self:Invoke("RequestRestaurauntData")
    task.wait(stepDelay)

    local ok = self:Invoke("Cook", dish, {
        CF = fish.CF,
        Name = "Fish Filet",
        Amount = 1,
        Value = fish.Value,
        Mutations = fish.Mutations,
        Data = fish.Data,
        ID = fish.ID,
    })

    if ok then
        self.Stats.Cooked = self.Stats.Cooked + 1
    end
    return ok
end

function Hub:CookInventoryOnce(dish, token)
    local fishList = self:GetInventory()
    if #fishList == 0 then
        self:Log("No fish available for cooking")
        return 0
    end

    local cooked = 0
    for _, fish in ipairs(fishList) do
        if token and token.Cancelled then
            break
        end
        if self:CookFish(fish, dish or Config.CookDish) then
            cooked = cooked + 1
        end
        task.wait(math.max(0.15, Config.CookInterval))
    end

    self:Log("Cook cycle processed " .. tostring(cooked) .. " fish")
    return cooked
end

function Hub:SetAutoCook(enabled)
    Config.AutoCook = enabled and true or false
    if not enabled then
        self:StopJob("AutoCook")
        return
    end

    self:StartJob("AutoCook", function(token)
        while self.Alive and Config.AutoCook and not token.Cancelled do
            self:CookInventoryOnce(Config.CookDish, token)
            task.wait(1)
        end
    end)
end

function Hub:ScanRemotes()
    local results = {}
    local root = self.FishService
    if not root then
        self:ResolveRemotes()
        root = self.FishService
    end

    if root then
        for _, descendant in ipairs(root:GetDescendants()) do
            if descendant:IsA("RemoteEvent") or descendant:IsA("RemoteFunction") then
                table.insert(results, descendant.ClassName .. "  " .. descendant:GetFullName())
            end
        end
    end

    table.sort(results)
    print("----- Fishing Chef Remote Scan -----")
    for _, result in ipairs(results) do
        print(result)
    end
    print("------------------------------------")
    self:Log("Printed " .. tostring(#results) .. " remotes to console")
    return results
end

function Hub:ScanEquipmentRemotes()
    local matches = {}
    local patterns = {
        "rod",
        "knife",
        "equip",
        "unlock",
        "gamepass",
        "purchase",
        "buy",
        "shop",
        "item",
    }

    local root = ReplicatedStorage
    for _, descendant in ipairs(root:GetDescendants()) do
        if descendant:IsA("RemoteEvent") or descendant:IsA("RemoteFunction") then
            local lowerName = string.lower(descendant.Name)
            for _, pattern in ipairs(patterns) do
                if string.find(lowerName, pattern, 1, true) then
                    table.insert(matches, descendant.ClassName .. "  " .. descendant:GetFullName())
                    break
                end
            end
        end
    end

    table.sort(matches)
    print("----- Equipment-related Remote Scan -----")
    for _, result in ipairs(matches) do
        print(result)
    end
    print("-----------------------------------------")
    self:Log("Printed " .. tostring(#matches) .. " equipment-related remotes")
    return matches
end

local OriginalLighting = {
    Brightness = Lighting.Brightness,
    GlobalShadows = Lighting.GlobalShadows,
    Ambient = Lighting.Ambient,
    OutdoorAmbient = Lighting.OutdoorAmbient,
    ExposureCompensation = Lighting.ExposureCompensation,
    FogStart = Lighting.FogStart,
    FogEnd = Lighting.FogEnd,
    ClockTime = Lighting.ClockTime,
}

function Hub:ApplyVisuals()
    if Config.Fullbright then
        Lighting.Brightness = 2
        Lighting.GlobalShadows = false
        Lighting.Ambient = Color3.fromRGB(205, 205, 205)
        Lighting.OutdoorAmbient = Color3.fromRGB(205, 205, 205)
        Lighting.ExposureCompensation = 0.4
    end

    if Config.NoFog then
        Lighting.FogStart = 1000000
        Lighting.FogEnd = 1000000
    end

    if Config.TimeMode == "Day" then
        Lighting.ClockTime = 14
    elseif Config.TimeMode == "Night" then
        Lighting.ClockTime = 0
    end
end

function Hub:RestoreVisuals()
    for key, value in pairs(OriginalLighting) do
        pcall(function()
            Lighting[key] = value
        end)
    end
end

function Hub:FPSBoost()
    for _, descendant in ipairs(Workspace:GetDescendants()) do
        if descendant:IsA("BasePart") then
            descendant.Material = Enum.Material.SmoothPlastic
            descendant.Reflectance = 0
            descendant.CastShadow = false
        elseif descendant:IsA("ParticleEmitter")
            or descendant:IsA("Trail")
            or descendant:IsA("Beam")
            or descendant:IsA("Smoke")
            or descendant:IsA("Fire")
            or descendant:IsA("Sparkles") then
            descendant.Enabled = false
        elseif descendant:IsA("Decal") or descendant:IsA("Texture") then
            descendant.Transparency = math.max(descendant.Transparency, 0.35)
        end
    end
    self:Log("FPS boost applied")
end

local SavedPosition = nil
local FlyConnection = nil

function Hub:SetFly(enabled)
    Config.Fly = enabled and true or false

    if FlyConnection then
        FlyConnection:Disconnect()
        FlyConnection = nil
    end

    local humanoid = getHumanoid()
    if not enabled then
        if humanoid then
            humanoid.PlatformStand = false
        end
        local root = getRoot()
        if root then
            root.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
        end
        return
    end

    FlyConnection = RunService.RenderStepped:Connect(function()
        if not Hub.Alive or not Config.Fly then
            return
        end

        local root = getRoot()
        local currentHumanoid = getHumanoid()
        local camera = Workspace.CurrentCamera
        if not root or not currentHumanoid or not camera then
            return
        end

        currentHumanoid.PlatformStand = true
        local direction = Vector3.new(0, 0, 0)
        if UserInputService:IsKeyDown(Enum.KeyCode.W) then
            direction = direction + camera.CFrame.LookVector
        end
        if UserInputService:IsKeyDown(Enum.KeyCode.S) then
            direction = direction - camera.CFrame.LookVector
        end
        if UserInputService:IsKeyDown(Enum.KeyCode.A) then
            direction = direction - camera.CFrame.RightVector
        end
        if UserInputService:IsKeyDown(Enum.KeyCode.D) then
            direction = direction + camera.CFrame.RightVector
        end
        if UserInputService:IsKeyDown(Enum.KeyCode.Space) then
            direction = direction + Vector3.new(0, 1, 0)
        end
        if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then
            direction = direction - Vector3.new(0, 1, 0)
        end

        if direction.Magnitude > 0 then
            direction = direction.Unit * Config.FlySpeed
        end
        root.AssemblyLinearVelocity = direction
    end)

    table.insert(self.Connections, FlyConnection)
end

function Hub:InstallAntiKick()
    if self.AntiKickInstalled then
        return true
    end

    if type(hookmetamethod) ~= "function"
        or type(getnamecallmethod) ~= "function"
        or type(newcclosure) ~= "function" then
        self:Log("Anti-kick API unavailable")
        return false
    end

    local oldNamecall
    oldNamecall = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
        local method = getnamecallmethod()
        if Hub.Alive
            and Config.RemoteSpy
            and (method == "FireServer" or method == "InvokeServer")
            and typeof(self) == "Instance" then
            local arguments = {...}
            local rendered = {}
            for index = 1, math.min(#arguments, 8) do
                rendered[index] = tostring(arguments[index])
            end
            print(
                "[FishingChefUltimate][RemoteSpy] "
                    .. method
                    .. " "
                    .. self:GetFullName()
                    .. " | "
                    .. table.concat(rendered, ", ")
            )
        end
        if Hub.Alive
            and Config.AntiKick
            and self == LocalPlayer
            and method == "Kick" then
            Hub:Log("Blocked client Kick call")
            return nil
        end
        return oldNamecall(self, ...)
    end))

    self.AntiKickInstalled = true
    return true
end

Hub:Connect(LocalPlayer.Idled, function()
    if not Hub.Alive or not Config.AntiAFK then
        return
    end
    pcall(function()
        VirtualUser:Button2Down(Vector2.new(0, 0), Workspace.CurrentCamera.CFrame)
        task.wait(0.1)
        VirtualUser:Button2Up(Vector2.new(0, 0), Workspace.CurrentCamera.CFrame)
    end)
end)

Hub:Connect(UserInputService.JumpRequest, function()
    if Config.InfiniteJump then
        local humanoid = getHumanoid()
        if humanoid then
            humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
        end
    end
end)

Hub:Connect(RunService.Stepped, function()
    if not Hub.Alive then
        return
    end

    local character = getCharacter()
    local humanoid = getHumanoid()
    local root = getRoot()

    if Config.EnforceMovement and humanoid then
        humanoid.WalkSpeed = Config.WalkSpeed
        humanoid.JumpPower = Config.JumpPower
        humanoid.UseJumpPower = true
    end

    if Config.Noclip and character then
        for _, descendant in ipairs(character:GetDescendants()) do
            if descendant:IsA("BasePart") then
                descendant.CanCollide = false
            end
        end
    end

    if Config.AntiFling and root then
        if root.AssemblyLinearVelocity.Magnitude > 220
            or root.AssemblyAngularVelocity.Magnitude > 220 then
            root.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
            root.AssemblyAngularVelocity = Vector3.new(0, 0, 0)
        end
    end
end)

Hub:Connect(RunService.Heartbeat, function()
    if Hub.Alive and (Config.Fullbright or Config.NoFog or Config.TimeMode ~= "Game") then
        Hub:ApplyVisuals()
    end
end)

pcall(function()
    local promptGui = CoreGui:WaitForChild("RobloxPromptGui", 5)
    local overlay = promptGui and promptGui:WaitForChild("promptOverlay", 5)
    if overlay then
        Hub:Connect(overlay.ChildAdded, function(child)
            if Config.AutoReconnect and child.Name == "ErrorPrompt" then
                task.wait(3)
                pcall(function()
                    TeleportService:Teleport(game.PlaceId, LocalPlayer)
                end)
            end
        end)
    end
end)

if Config.AntiKick then
    pcall(function()
        Hub:InstallAntiKick()
    end)
end

Hub:ResolveRemotes()

-- UI -------------------------------------------------------------------------

local Theme = {
    Background = Color3.fromRGB(15, 18, 24),
    Panel = Color3.fromRGB(23, 27, 35),
    Panel2 = Color3.fromRGB(31, 36, 46),
    Accent = Color3.fromRGB(69, 145, 255),
    Accent2 = Color3.fromRGB(83, 214, 151),
    Text = Color3.fromRGB(236, 240, 248),
    Muted = Color3.fromRGB(145, 156, 176),
    Danger = Color3.fromRGB(234, 83, 98),
}

local function make(className, properties)
    local object = Instance.new(className)
    for key, value in pairs(properties or {}) do
        object[key] = value
    end
    return object
end

local function corner(parent, radius)
    make("UICorner", {
        Parent = parent,
        CornerRadius = UDim.new(0, radius or 6),
    })
end

local uiParent = CoreGui
pcall(function()
    if type(gethui) == "function" then
        uiParent = gethui()
    end
end)

local ScreenGui = make("ScreenGui", {
    Name = "FishingChefUltimateUI",
    Parent = uiParent,
    ResetOnSpawn = false,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
})

pcall(function()
    if syn and type(syn.protect_gui) == "function" then
        syn.protect_gui(ScreenGui)
    end
end)

Hub.Gui = ScreenGui

local Main = make("Frame", {
    Parent = ScreenGui,
    Name = "Main",
    Size = UDim2.fromOffset(760, 500),
    Position = UDim2.new(0.5, -380, 0.5, -250),
    BackgroundColor3 = Theme.Background,
    BorderSizePixel = 0,
})
corner(Main, 10)

local Topbar = make("Frame", {
    Parent = Main,
    Size = UDim2.new(1, 0, 0, 50),
    BackgroundColor3 = Theme.Panel,
    BorderSizePixel = 0,
})
corner(Topbar, 10)

make("Frame", {
    Parent = Topbar,
    Position = UDim2.new(0, 0, 1, -10),
    Size = UDim2.new(1, 0, 0, 10),
    BackgroundColor3 = Theme.Panel,
    BorderSizePixel = 0,
})

make("TextLabel", {
    Parent = Topbar,
    Position = UDim2.fromOffset(18, 7),
    Size = UDim2.new(1, -150, 0, 22),
    BackgroundTransparency = 1,
    Font = Enum.Font.GothamBold,
    Text = "Fishing Chef Ultimate",
    TextColor3 = Theme.Text,
    TextSize = 17,
    TextXAlignment = Enum.TextXAlignment.Left,
})

make("TextLabel", {
    Parent = Topbar,
    Position = UDim2.fromOffset(18, 28),
    Size = UDim2.new(1, -150, 0, 15),
    BackgroundTransparency = 1,
    Font = Enum.Font.Gotham,
    Text = "Standalone build  •  v" .. Hub.Version,
    TextColor3 = Theme.Muted,
    TextSize = 11,
    TextXAlignment = Enum.TextXAlignment.Left,
})

local Minimize = make("TextButton", {
    Parent = Topbar,
    Position = UDim2.new(1, -84, 0, 10),
    Size = UDim2.fromOffset(32, 30),
    BackgroundColor3 = Theme.Panel2,
    BorderSizePixel = 0,
    Font = Enum.Font.GothamBold,
    Text = "—",
    TextColor3 = Theme.Text,
    TextSize = 15,
})
corner(Minimize, 6)

local Close = make("TextButton", {
    Parent = Topbar,
    Position = UDim2.new(1, -44, 0, 10),
    Size = UDim2.fromOffset(32, 30),
    BackgroundColor3 = Theme.Danger,
    BorderSizePixel = 0,
    Font = Enum.Font.GothamBold,
    Text = "×",
    TextColor3 = Color3.new(1, 1, 1),
    TextSize = 18,
})
corner(Close, 6)

local Sidebar = make("Frame", {
    Parent = Main,
    Position = UDim2.fromOffset(0, 50),
    Size = UDim2.new(0, 150, 1, -78),
    BackgroundColor3 = Theme.Panel,
    BorderSizePixel = 0,
})

local SidePadding = make("UIPadding", {
    Parent = Sidebar,
    PaddingTop = UDim.new(0, 12),
    PaddingLeft = UDim.new(0, 10),
    PaddingRight = UDim.new(0, 10),
})

local SideLayout = make("UIListLayout", {
    Parent = Sidebar,
    Padding = UDim.new(0, 7),
    SortOrder = Enum.SortOrder.LayoutOrder,
})

local Content = make("Frame", {
    Parent = Main,
    Position = UDim2.fromOffset(150, 50),
    Size = UDim2.new(1, -150, 1, -78),
    BackgroundTransparency = 1,
    ClipsDescendants = true,
})

local Status = make("TextLabel", {
    Parent = Main,
    Position = UDim2.new(0, 10, 1, -28),
    Size = UDim2.new(1, -20, 0, 20),
    BackgroundTransparency = 1,
    Font = Enum.Font.Gotham,
    Text = "Ready",
    TextColor3 = Theme.Muted,
    TextSize = 11,
    TextXAlignment = Enum.TextXAlignment.Left,
})
Hub.StatusLabel = Status

local Tabs = {}
local CurrentTab = nil

local function createTab(name)
    local button = make("TextButton", {
        Parent = Sidebar,
        Size = UDim2.new(1, 0, 0, 38),
        BackgroundColor3 = Theme.Panel2,
        BorderSizePixel = 0,
        Font = Enum.Font.GothamMedium,
        Text = name,
        TextColor3 = Theme.Muted,
        TextSize = 13,
    })
    corner(button, 7)

    local page = make("ScrollingFrame", {
        Parent = Content,
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 4,
        ScrollBarImageColor3 = Theme.Accent,
        CanvasSize = UDim2.new(0, 0, 0, 0),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        Visible = false,
    })

    make("UIPadding", {
        Parent = page,
        PaddingTop = UDim.new(0, 12),
        PaddingBottom = UDim.new(0, 12),
        PaddingLeft = UDim.new(0, 14),
        PaddingRight = UDim.new(0, 14),
    })

    make("UIListLayout", {
        Parent = page,
        Padding = UDim.new(0, 10),
        SortOrder = Enum.SortOrder.LayoutOrder,
    })

    local tab = {
        Button = button,
        Page = page,
    }
    Tabs[name] = tab

    local function selectTab()
        if CurrentTab then
            CurrentTab.Page.Visible = false
            CurrentTab.Button.BackgroundColor3 = Theme.Panel2
            CurrentTab.Button.TextColor3 = Theme.Muted
        end
        CurrentTab = tab
        page.Visible = true
        button.BackgroundColor3 = Theme.Accent
        button.TextColor3 = Color3.new(1, 1, 1)
    end

    Hub:Connect(button.MouseButton1Click, selectTab)
    return page, selectTab
end

local function addSection(page, title)
    local section = make("Frame", {
        Parent = page,
        Size = UDim2.new(1, 0, 0, 44),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundColor3 = Theme.Panel,
        BorderSizePixel = 0,
    })
    corner(section, 8)

    make("UIPadding", {
        Parent = section,
        PaddingTop = UDim.new(0, 12),
        PaddingBottom = UDim.new(0, 12),
        PaddingLeft = UDim.new(0, 12),
        PaddingRight = UDim.new(0, 12),
    })

    make("UIListLayout", {
        Parent = section,
        Padding = UDim.new(0, 8),
        SortOrder = Enum.SortOrder.LayoutOrder,
    })

    make("TextLabel", {
        Parent = section,
        Size = UDim2.new(1, 0, 0, 20),
        BackgroundTransparency = 1,
        Font = Enum.Font.GothamBold,
        Text = title,
        TextColor3 = Theme.Text,
        TextSize = 13,
        TextXAlignment = Enum.TextXAlignment.Left,
    })
    return section
end

local function addInfo(parent, text)
    return make("TextLabel", {
        Parent = parent,
        Size = UDim2.new(1, 0, 0, 34),
        BackgroundTransparency = 1,
        Font = Enum.Font.Gotham,
        Text = text,
        TextWrapped = true,
        TextColor3 = Theme.Muted,
        TextSize = 11,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Top,
    })
end

local function addButton(parent, text, callback, color)
    local button = make("TextButton", {
        Parent = parent,
        Size = UDim2.new(1, 0, 0, 34),
        BackgroundColor3 = color or Theme.Panel2,
        BorderSizePixel = 0,
        Font = Enum.Font.GothamMedium,
        Text = text,
        TextColor3 = Theme.Text,
        TextSize = 12,
    })
    corner(button, 6)
    Hub:Connect(button.MouseButton1Click, function()
        local ok, err = pcall(callback)
        if not ok then
            Hub:Log("Button error: " .. tostring(err))
        end
    end)
    return button
end

local function addToggle(parent, text, default, callback)
    local state = default and true or false
    local button = make("TextButton", {
        Parent = parent,
        Size = UDim2.new(1, 0, 0, 34),
        BackgroundColor3 = Theme.Panel2,
        BorderSizePixel = 0,
        Text = "",
    })
    corner(button, 6)

    make("TextLabel", {
        Parent = button,
        Position = UDim2.fromOffset(10, 0),
        Size = UDim2.new(1, -60, 1, 0),
        BackgroundTransparency = 1,
        Font = Enum.Font.Gotham,
        Text = text,
        TextColor3 = Theme.Text,
        TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Left,
    })

    local indicator = make("Frame", {
        Parent = button,
        Position = UDim2.new(1, -42, 0.5, -9),
        Size = UDim2.fromOffset(32, 18),
        BackgroundColor3 = Theme.Background,
        BorderSizePixel = 0,
    })
    corner(indicator, 9)

    local knob = make("Frame", {
        Parent = indicator,
        Position = UDim2.fromOffset(2, 2),
        Size = UDim2.fromOffset(14, 14),
        BackgroundColor3 = Theme.Muted,
        BorderSizePixel = 0,
    })
    corner(knob, 7)

    local function render()
        indicator.BackgroundColor3 = state and Theme.Accent or Theme.Background
        knob.BackgroundColor3 = state and Color3.new(1, 1, 1) or Theme.Muted
        knob.Position = state and UDim2.fromOffset(16, 2) or UDim2.fromOffset(2, 2)
    end

    local function set(value, invoke)
        state = value and true or false
        render()
        if invoke ~= false then
            callback(state)
        end
    end

    Hub:Connect(button.MouseButton1Click, function()
        set(not state, true)
    end)
    render()

    return {
        Set = set,
        Get = function()
            return state
        end,
    }
end

local function addChoice(parent, text, values, defaultValue, callback)
    local index = 1
    for valueIndex, value in ipairs(values) do
        if value == defaultValue then
            index = valueIndex
            break
        end
    end

    local button = make("TextButton", {
        Parent = parent,
        Size = UDim2.new(1, 0, 0, 36),
        BackgroundColor3 = Theme.Panel2,
        BorderSizePixel = 0,
        Font = Enum.Font.Gotham,
        TextColor3 = Theme.Text,
        TextSize = 12,
    })
    corner(button, 6)

    local function render()
        button.Text = text .. ":  " .. tostring(values[index])
    end

    Hub:Connect(button.MouseButton1Click, function()
        index = index + 1
        if index > #values then
            index = 1
        end
        render()
        callback(values[index])
    end)
    render()
    return button
end

local function addSlider(parent, text, minimum, maximum, defaultValue, callback)
    local value = math.clamp(defaultValue, minimum, maximum)
    local row = make("Frame", {
        Parent = parent,
        Size = UDim2.new(1, 0, 0, 52),
        BackgroundColor3 = Theme.Panel2,
        BorderSizePixel = 0,
    })
    corner(row, 6)

    local label = make("TextLabel", {
        Parent = row,
        Position = UDim2.fromOffset(10, 3),
        Size = UDim2.new(1, -20, 0, 24),
        BackgroundTransparency = 1,
        Font = Enum.Font.Gotham,
        TextColor3 = Theme.Text,
        TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Left,
    })

    local bar = make("Frame", {
        Parent = row,
        Position = UDim2.fromOffset(10, 34),
        Size = UDim2.new(1, -20, 0, 6),
        BackgroundColor3 = Theme.Background,
        BorderSizePixel = 0,
    })
    corner(bar, 3)

    local fill = make("Frame", {
        Parent = bar,
        Size = UDim2.new(0, 0, 1, 0),
        BackgroundColor3 = Theme.Accent,
        BorderSizePixel = 0,
    })
    corner(fill, 3)

    local dragging = false

    local function render()
        local ratio = (value - minimum) / (maximum - minimum)
        fill.Size = UDim2.new(ratio, 0, 1, 0)
        local rounded = math.floor(value * 100 + 0.5) / 100
        label.Text = text .. ":  " .. tostring(rounded)
    end

    local function setFromX(x)
        local ratio = math.clamp((x - bar.AbsolutePosition.X) / bar.AbsoluteSize.X, 0, 1)
        value = minimum + (maximum - minimum) * ratio
        render()
        callback(value)
    end

    Hub:Connect(bar.InputBegan, function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then
            dragging = true
            setFromX(input.Position.X)
        end
    end)

    Hub:Connect(UserInputService.InputChanged, function(input)
        if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
            setFromX(input.Position.X)
        end
    end)

    Hub:Connect(UserInputService.InputEnded, function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then
            dragging = false
        end
    end)

    render()
    return row
end

local FarmPage, selectFarm = createTab("Farm")
local CookingPage = createTab("Cooking")
local TeleportPage = createTab("Teleport")
local PlayerPage = createTab("Player")
local VisualPage = createTab("Visual")
local SystemPage = createTab("System")

local FarmMain = addSection(FarmPage, "Fishing automation")
addInfo(FarmMain, "Calls Fish.RF.CastRequest and MinigameResolved. The location selector can move before the loop starts.")
local AutoFishToggle = addToggle(FarmMain, "Auto fish", Config.AutoFish, function(value)
    Hub:SetAutoFish(value)
end)
addChoice(FarmMain, "Fishing location", LocationNames, Config.FishingLocation, function(value)
    Config.FishingLocation = value
    if Config.AutoFish and Locations[value] then
        Hub:Teleport(Locations[value])
    end
end)
addToggle(FarmMain, "Freeze at fishing position", Config.FreezeWhileFishing, function(value)
    Config.FreezeWhileFishing = value
end)
addSlider(FarmMain, "Cast wait", 0.25, 8, Config.FishCastDelay, function(value)
    Config.FishCastDelay = value
end)
addSlider(FarmMain, "Cycle wait", 0.05, 4, Config.FishCycleDelay, function(value)
    Config.FishCycleDelay = value
end)
addButton(FarmMain, "Run one fishing cycle", function()
    task.spawn(function()
        Hub:FishOnce()
    end)
end, Theme.Accent)

local SellSection = addSection(FarmPage, "Selling")
local AutoSellToggle = addToggle(SellSection, "Auto sell inventory", Config.AutoSell, function(value)
    Hub:SetAutoSell(value)
end)
addSlider(SellSection, "Sell interval", 0.5, 15, Config.SellInterval, function(value)
    Config.SellInterval = value
end)
addSlider(SellSection, "Batch size", 1, 50, Config.SellBatchSize, function(value)
    Config.SellBatchSize = math.floor(value + 0.5)
end)
addToggle(SellSection, "Fallback ID sweep", Config.SellFallbackSweep, function(value)
    Config.SellFallbackSweep = value
end)
addButton(SellSection, "Sell inventory now", function()
    task.spawn(function()
        Hub:SellInventoryOnce()
    end)
end)

local CookSection = addSection(CookingPage, "Automatic cooking")
addInfo(CookSection, "Processes current fish inventory through the cutting session and Cook RemoteFunction.")
local AutoCookToggle = addToggle(CookSection, "Auto cook", Config.AutoCook, function(value)
    Hub:SetAutoCook(value)
end)
addChoice(CookSection, "Dish", {"Nigiri", "Sushi", "Sashimi"}, Config.CookDish, function(value)
    Config.CookDish = value
end)
addSlider(CookSection, "Step delay", 0.05, 1.25, Config.CookStepDelay, function(value)
    Config.CookStepDelay = value
end)
addSlider(CookSection, "Per-fish delay", 0.2, 8, Config.CookInterval, function(value)
    Config.CookInterval = value
end)
addButton(CookSection, "Cook current inventory once", function()
    task.spawn(function()
        Hub:CookInventoryOnce(Config.CookDish)
    end)
end, Theme.Accent2)
addButton(CookSection, "Show inventory count", function()
    task.spawn(function()
        local inventory = Hub:GetInventory()
        Hub:Log("Inventory fish count: " .. tostring(#inventory))
    end)
end)

local TeleportSection = addSection(TeleportPage, "Fishing locations")
for _, locationName in ipairs(LocationNames) do
    local location = Locations[locationName]
    if location then
        addButton(TeleportSection, locationName, function()
            Hub:Teleport(location)
            Hub:Log("Teleported to " .. locationName)
        end)
    end
end

local PositionSection = addSection(TeleportPage, "Saved position")
addButton(PositionSection, "Save current position", function()
    local root = getRoot()
    if root then
        SavedPosition = root.CFrame
        Hub:Log("Position saved")
    end
end)
addButton(PositionSection, "Return to saved position", function()
    local root = getRoot()
    if root and SavedPosition then
        root.CFrame = SavedPosition
        Hub:Log("Returned to saved position")
    end
end)

local MovementSection = addSection(PlayerPage, "Movement")
addToggle(MovementSection, "Enforce movement values", Config.EnforceMovement, function(value)
    Config.EnforceMovement = value
end)
addSlider(MovementSection, "Walk speed", 16, 150, Config.WalkSpeed, function(value)
    Config.WalkSpeed = value
end)
addSlider(MovementSection, "Jump power", 50, 250, Config.JumpPower, function(value)
    Config.JumpPower = value
end)
local FlyToggle = addToggle(MovementSection, "Fly (WASD / Space / Ctrl)", Config.Fly, function(value)
    Hub:SetFly(value)
end)
addSlider(MovementSection, "Fly speed", 10, 250, Config.FlySpeed, function(value)
    Config.FlySpeed = value
end)
addToggle(MovementSection, "Noclip", Config.Noclip, function(value)
    Config.Noclip = value
end)
addToggle(MovementSection, "Infinite jump", Config.InfiniteJump, function(value)
    Config.InfiniteJump = value
end)
addToggle(MovementSection, "Anti fling", Config.AntiFling, function(value)
    Config.AntiFling = value
end)

local VisualSection = addSection(VisualPage, "Lighting")
addToggle(VisualSection, "Fullbright", Config.Fullbright, function(value)
    Config.Fullbright = value
    if not value then
        Hub:RestoreVisuals()
    end
end)
addToggle(VisualSection, "No fog", Config.NoFog, function(value)
    Config.NoFog = value
    if not value then
        Lighting.FogStart = OriginalLighting.FogStart
        Lighting.FogEnd = OriginalLighting.FogEnd
    end
end)
addChoice(VisualSection, "Time", {"Game", "Day", "Night"}, Config.TimeMode, function(value)
    Config.TimeMode = value
    if value == "Game" then
        Lighting.ClockTime = OriginalLighting.ClockTime
    end
end)
addButton(VisualSection, "Apply FPS boost", function()
    Hub:FPSBoost()
end)
addButton(VisualSection, "Restore original lighting", function()
    Config.Fullbright = false
    Config.NoFog = false
    Config.TimeMode = "Game"
    Hub:RestoreVisuals()
end)

local ProtectionSection = addSection(SystemPage, "Protection")
addToggle(ProtectionSection, "Anti AFK", Config.AntiAFK, function(value)
    Config.AntiAFK = value
end)
addToggle(ProtectionSection, "Block client Kick", Config.AntiKick, function(value)
    Config.AntiKick = value
    if value then
        Hub:InstallAntiKick()
    end
end)
addToggle(ProtectionSection, "Remote spy to console", Config.RemoteSpy, function(value)
    Config.RemoteSpy = value
    if value then
        Hub:InstallAntiKick()
        Hub:Log("Remote spy enabled; perform an action manually")
    end
end)
addToggle(ProtectionSection, "Reconnect after disconnect prompt", Config.AutoReconnect, function(value)
    Config.AutoReconnect = value
end)

local DiagnosticsSection = addSection(SystemPage, "Diagnostics")
local StatsLabel = addInfo(DiagnosticsSection, "Stats loading...")
addButton(DiagnosticsSection, "Rescan game remotes", function()
    Hub:ResolveRemotes()
end)
addButton(DiagnosticsSection, "Print all Fish service remotes", function()
    Hub:ScanRemotes()
end)
addButton(DiagnosticsSection, "Scan rod / knife / shop remotes", function()
    Hub:ScanEquipmentRemotes()
end)
addButton(DiagnosticsSection, "Rejoin current experience", function()
    TeleportService:Teleport(game.PlaceId, LocalPlayer)
end)
addButton(DiagnosticsSection, "Save config", function()
    Hub:SaveConfig()
end, Theme.Accent2)
addButton(DiagnosticsSection, "Stop all automation", function()
    Hub:StopAutomation()
    AutoFishToggle.Set(false, false)
    AutoSellToggle.Set(false, false)
    AutoCookToggle.Set(false, false)
end, Theme.Danger)
addButton(DiagnosticsSection, "Unload script", function()
    Hub:Unload()
end, Theme.Danger)

Hub:Connect(RunService.Heartbeat, function()
    if Hub.Alive and StatsLabel then
        StatsLabel.Text = string.format(
            "Fish cycles: %d   Sell calls: %d   Cooked: %d   Errors: %d",
            Hub.Stats.FishCycles,
            Hub.Stats.SellCalls,
            Hub.Stats.Cooked,
            Hub.Stats.Errors
        )
    end
end)

local dragging = false
local dragStart = nil
local startPosition = nil

Hub:Connect(Topbar.InputBegan, function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 then
        dragging = true
        dragStart = input.Position
        startPosition = Main.Position
    end
end)

Hub:Connect(UserInputService.InputChanged, function(input)
    if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
        local delta = input.Position - dragStart
        Main.Position = UDim2.new(
            startPosition.X.Scale,
            startPosition.X.Offset + delta.X,
            startPosition.Y.Scale,
            startPosition.Y.Offset + delta.Y
        )
    end
end)

Hub:Connect(UserInputService.InputEnded, function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 then
        dragging = false
    end
end)

local minimized = false
Hub:Connect(Minimize.MouseButton1Click, function()
    minimized = not minimized
    Sidebar.Visible = not minimized
    Content.Visible = not minimized
    Status.Visible = not minimized
    Main.Size = minimized and UDim2.fromOffset(760, 50) or UDim2.fromOffset(760, 500)
end)

Hub:Connect(Close.MouseButton1Click, function()
    Hub:Unload()
end)

Hub:Connect(UserInputService.InputBegan, function(input, processed)
    if processed then
        return
    end
    if input.KeyCode == Enum.KeyCode.RightShift then
        Main.Visible = not Main.Visible
    end
end)

function Hub:Unload()
    if not self.Alive then
        return
    end

    self.Alive = false
    self:StopAutomation()
    Config.AntiKick = false
    Config.Fly = false

    if FlyConnection then
        pcall(function()
            FlyConnection:Disconnect()
        end)
        FlyConnection = nil
    end

    local humanoid = getHumanoid()
    if humanoid then
        humanoid.PlatformStand = false
    end

    local character = getCharacter()
    if character then
        for _, descendant in ipairs(character:GetDescendants()) do
            if descendant:IsA("BasePart") then
                descendant.CanCollide = true
            end
        end
    end

    self:RestoreVisuals()

    for _, connection in ipairs(self.Connections) do
        pcall(function()
            connection:Disconnect()
        end)
    end
    self.Connections = {}

    if self.Gui then
        pcall(function()
            self.Gui:Destroy()
        end)
    end

    ENV.FishingChefUltimate = nil
    print("[FishingChefUltimate] Unloaded")
end

selectFarm()

if game.PlaceId ~= TARGET_PLACE_ID then
    Hub:Log("Warning: current PlaceId is not the expected Fishing Chef place")
else
    Hub:Log("Loaded. RightShift toggles the menu")
end
