-- Prison Life
-- Made by hellamane 3/16/26 7:52 PM
-- Credits | FavenLib / dawid for UI | Inf Yield for vehicle stuff, Anti Lag, Loopfb | faven.lua hub

if type(_G.FavenPLCleanup) == "function" then
    pcall(_G.FavenPLCleanup)
end

local lifecycle = {
    connections = {},
    instances = {},
    cleanupCallbacks = {},
    cleaned = false,
}

local function trackConn(conn)
    if conn and conn.Disconnect then
        table.insert(lifecycle.connections, conn)
    end
    return conn
end

local function trackInstance(inst)
    if inst then
        table.insert(lifecycle.instances, inst)
    end
    return inst
end

local function onCleanup(fn)
    if type(fn) == "function" then
        table.insert(lifecycle.cleanupCallbacks, fn)
    end
end

local FavenLib = loadstring(game:HttpGet("https://raw.githubusercontent.com/hellamane/favenlua/refs/heads/main/FavenLib"))()

local win = FavenLib:Window("faven.lua")

_G.FavenPLCleanup = function()
    if lifecycle.cleaned then return end
    lifecycle.cleaned = true

    for i = #lifecycle.cleanupCallbacks, 1, -1 do
        pcall(lifecycle.cleanupCallbacks[i])
    end
    table.clear(lifecycle.cleanupCallbacks)

    for _, conn in ipairs(lifecycle.connections) do
        pcall(function()
            if conn.Connected then
                conn:Disconnect()
            end
        end)
    end
    table.clear(lifecycle.connections)

    for _, inst in ipairs(lifecycle.instances) do
        pcall(function()
            if inst and inst.Parent then
                inst:Destroy()
            end
        end)
    end
    table.clear(lifecycle.instances)

    pcall(function()
        if win and win.Destroy then
            win:Destroy()
        elseif win and win.Close then
            win:Close()
        end
    end)
end

local homeServer = win:Server("Home", "")
local welcomeChan = homeServer:Channel("Welcome")

welcomeChan:Label("Welcome to faven.lua!")
welcomeChan:Label("Game: Prison Life")
welcomeChan:Label("Status: Active & High-UNC")
welcomeChan:Label("Created by hellamane")

local playersServer = win:Server("Players", "")
local playerConfigChan = playersServer:Channel("Player Configurations")
local targetPlayerChan = playersServer:Channel("Target Player")
local combatAurasChan = playersServer:Channel("Combat Auras")
local foodChan = playersServer:Channel("Food")

local weaponsServer = win:Server("Weapons", "")
local weaponTeleportsChan = weaponsServer:Channel("Weapons")
local aimSettingsChannel = weaponsServer:Channel("Aim Settings")
local weaponModsChan = weaponsServer:Channel("Weapon Mods")

local vehicleServer = win:Server("Vehicle", "")
local vehicleChannel = vehicleServer:Channel("Vehicle Controls")
local flingChan = vehicleServer:Channel("Fling")

local Teleports = win:Server("Teleports", "")
local tpChannel = Teleports:Channel("Locations & Methods")

local settingsServer = win:Server("Settings", "")
local settingsChannel = settingsServer:Channel("Settings & Misc")

local Players = game:GetService("Players")
local LocalPlayer = Players.LocalPlayer
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local VirtualInputManager = game:GetService("VirtualInputManager")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local MarketplaceService = game:GetService("MarketplaceService")
local Lighting = game:GetService("Lighting")

local GunRemotes = ReplicatedStorage:FindFirstChild("GunRemotes")
local ShootEvent = GunRemotes and GunRemotes:FindFirstChild("ShootEvent")
local PlayerTasedEvent = GunRemotes and GunRemotes:FindFirstChild("PlayerTased")
local RemotesFolder = ReplicatedStorage:FindFirstChild("Remotes")
local InteractWithItem = RemotesFolder and RemotesFolder:FindFirstChild("InteractWithItem")
local GiverPressed = RemotesFolder and RemotesFolder:FindFirstChild("GiverPressed")
local ArrestPlayerRemote = RemotesFolder and RemotesFolder:FindFirstChild("ArrestPlayer")
local SnackFolder = ReplicatedStorage:FindFirstChild("Snack")
local SnackEatenRemote = SnackFolder and SnackFolder:FindFirstChild("SnackEaten")
local MeleeEvent = ReplicatedStorage:FindFirstChild("meleeEvent")

local function sendBadgeNotification(title, text)
    pcall(function()
        StarterGui:SetCore("SendNotification", {
            Title = title,
            Text = text,
            Duration = 3
        })
    end)
end

local function findPlayerByNameOrDisplay(query)
    if type(query) ~= "string" then return nil end
    local trimmed = query:match("^%s*(.-)%s*$")
    if trimmed == "" then return nil end
    local lowerQuery = trimmed:lower()

    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer then
            if plr.Name:lower() == lowerQuery or plr.DisplayName:lower() == lowerQuery then
                return plr
            end
        end
    end

    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer then
            if plr.Name:lower():find(lowerQuery, 1, true) or plr.DisplayName:lower():find(lowerQuery, 1, true) then
                return plr
            end
        end
    end

    return nil
end

local state = {
    weaponFireRate = 15,
    autoFastFireEnabled = false,
    autoReloadKeyEnabled = false,
    noSpreadEnabled = false,
    forcefieldCheckEnabled = true,
    antiTaseEnabled = false,
    noclipEnabled = false,
    notifiedNoCombatGun = false,
    isApplyingWeaponMods = false,
    cachedWeaponTables = {},
    gamePassCache = {},
    lastGcScanTime = 0,
    lastAutoReloadPress = 0,
    perWeaponCooldowns = {},
    perWeaponReloadTime = {},
    lastJitterTick = 0,
    jitterSeed = 0,
    activeJitterTween = nil,
    activeMoveTween = nil,
    activeMotionLockOwner = nil,
    logs = {},
    maxLogs = 75,
    lastWarnTime = {}
}

local function cancelActiveTween(key)
    local t = state[key]
    if t then
        pcall(function()
            if t.PlaybackState == Enum.PlaybackState.Playing then
                t:Cancel()
            end
        end)
        state[key] = nil
    end
end

local function playCleanTween(key, instance, tweenInfo, goal)
    if not instance or not instance.Parent then return nil end
    cancelActiveTween(key)
    local tween = TweenService:Create(instance, tweenInfo, goal)
    state[key] = tween
    tween:Play()
    return tween
end

local function getTargetDelay()
    return math.clamp(1 / math.max(state.weaponFireRate, 1), 0.01, 0.25)
end

local function isFireKey(k)
    local s = tostring(k):lower()
    return s == "firerate" or s == "fire_rate" or s == "shoottime" or s == "shoot_time"
        or s == "firedelay" or s == "fire_delay" or s == "cooldown" or s == "debounce"
end

local function isReloadKey(k)
    local s = tostring(k):lower()
    return s == "reloadtime" or s == "reload_time"
end

local function isAmmoKey(k)
    local s = tostring(k):lower()
    return s == "magsize" or s == "maxammo" or s == "ammo" or s == "clip" or s == "clipsize"
end

local function isAutoKey(k)
    local s = tostring(k):lower()
    return s == "auto" or s == "automatic" or s == "semiauto" or s == "semi_auto"
        or s == "firemode" or s == "fire_mode" or s == "autofire" or s == "auto_fire"
end

local function isSpreadKey(k)
    local s = tostring(k):lower()
    return s == "spread" or s == "minspread" or s == "maxspread" or s == "hipfirespread"
        or s == "aimspread" or s == "bulletspread" or s == "accuracy" or s == "recoil"
end

local function isBlockedNonWeaponTool(nameLower)
    return nameLower:find("keycard", 1, true)
        or nameLower:find("key card", 1, true)
        or nameLower:find("handcuff", 1, true)
        or nameLower:find("cuff", 1, true)
        or nameLower:find("arrest", 1, true)
        or nameLower:find("shield", 1, true)
        or nameLower:find("riot", 1, true)
        or nameLower:find("taser", 1, true)
        or nameLower:find("tase", 1, true)
        or nameLower:find("baton", 1, true)
end

local function isFirearmTool(tool)
    if not tool or not tool:IsA("Tool") then return false end
    local n = tool.Name:lower()
    if isBlockedNonWeaponTool(n) then return false end
    return n:find("m4a1", 1, true)
        or n:find("mp5", 1, true)
        or n:find("ak-47", 1, true)
        or n:find("ak47", 1, true)
        or n:find("fal", 1, true)
        or n:find("m700", 1, true)
        or n:find("remington 870", 1, true)
        or n:find("remington", 1, true)
        or n:find("m9", 1, true)
        or n:find("revolver", 1, true)
end

local function writeTableValue(tbl, key, newVal)
    if type(tbl) ~= "table" then return false end
    if type(isfrozen) == "function" then
        local okF, frozen = pcall(isfrozen, tbl)
        if okF and frozen then return false end
    end
    if type(isreadonly) == "function" then
        local okRo, ro = pcall(isreadonly, tbl)
        if okRo and ro then return false end
    end

    local ok = pcall(function()
        rawset(tbl, key, newVal)
    end)
    return ok
end

local function patchWeaponTableSafe(tbl, doReload, doFireRate, doAuto, visited, depth)
    depth = (depth or 0) + 1
    if depth > 4 or type(tbl) ~= "table" then return 0 end
    visited = visited or {}
    if visited[tbl] then return 0 end
    visited[tbl] = true

    local changed = 0
    local delayVal = getTargetDelay()

    for k, v in pairs(tbl) do
        if type(v) == "table" then
            changed += patchWeaponTableSafe(v, doReload, doFireRate, doAuto, visited, depth)
        elseif type(v) == "number" then
            if doFireRate and isFireKey(k) and math.abs(v - delayVal) > 1e-4 then
                if writeTableValue(tbl, k, delayVal) then changed += 1 end
            elseif doReload and isReloadKey(k) and v > 0.01 then
                if writeTableValue(tbl, k, 0.01) then changed += 1 end
            elseif doReload and isAmmoKey(k) and v < 999 then
                if writeTableValue(tbl, k, 999) then changed += 1 end
            elseif state.noSpreadEnabled and isSpreadKey(k) and math.abs(v) > 1e-5 then
                local targetVal = tostring(k):lower() == "accuracy" and 1 or 0
                if writeTableValue(tbl, k, targetVal) then changed += 1 end
            end
        elseif type(v) == "boolean" then
            local kl = tostring(k):lower()
            if doFireRate and (kl == "debounce" or kl == "cooldown" or kl == "shooting") and v then
                if writeTableValue(tbl, k, false) then changed += 1 end
            elseif doAuto and isAutoKey(kl) then
                local desired = (kl:find("semi") == nil)
                if v ~= desired and writeTableValue(tbl, k, desired) then changed += 1 end
            end
        elseif type(v) == "string" and doAuto and isAutoKey(k) then
            local vl = v:lower()
            if vl ~= "auto" and vl ~= "automatic" and writeTableValue(tbl, k, "Auto") then
                changed += 1
            end
        end
    end

    return changed
end

local function scanHighUncGc(forceScan)
    local now = tick()
    if not forceScan and (now - state.lastGcScanTime) < 6 then
        return
    end
    state.lastGcScanTime = now

    table.clear(state.cachedWeaponTables)

    if type(getgc) ~= "function" then
        return
    end

    pcall(function()
        for _, obj in ipairs(getgc(false)) do
            if type(obj) == "table" then
                local isRo = false
                if type(isreadonly) == "function" then
                    local okRo, ro = pcall(isreadonly, obj)
                    isRo = okRo and ro
                end
                if not isRo then
                    local fieldCount = 0
                    for k, v in pairs(obj) do
                        if (type(v) == "number" and (isFireKey(k) or isReloadKey(k) or isAmmoKey(k) or isSpreadKey(k)))
                            or ((type(v) == "boolean" or type(v) == "string") and isAutoKey(k)) then
                            fieldCount += 1
                        end
                    end
                    if fieldCount >= 2 then
                        table.insert(state.cachedWeaponTables, obj)
                    end
                end
            end
        end
    end)
end

local favenAI = {
    Name = "faven.lua",
    Father = "hellamane"
}

function favenAI:Log(level, message, notify, throttleKey)
    local now = tick()
    if throttleKey then
        local last = state.lastWarnTime[throttleKey]
        if last and now - last < 4 then
            return
        end
        state.lastWarnTime[throttleKey] = now
    end

    local entry = string.format("[%s][%s] %s", os.date("%X"), level, tostring(message))
    table.insert(state.logs, entry)
    if #state.logs > state.maxLogs then
        table.remove(state.logs, 1)
    end

    if level == "ERROR" then
        warn(entry)
    else
        print(entry)
    end

    pcall(function()
        if FavenLib and FavenLib.Log then
            FavenLib:Log(tostring(message), tostring(level))
        end
    end)

    if notify then
        sendBadgeNotification(self.Name, tostring(message))
    end
end

function favenAI:Try(context, fn, notifyOnError, throttleKey)
    local ok, err = pcall(fn)
    if not ok then
        self:Log("ERROR", context .. " -> " .. tostring(err), notifyOnError ~= false, throttleKey)
        return false, err
    end
    return true, nil
end

function favenAI:InspectTool(tool): number
    if not tool or not tool:IsA("Tool") then
        self:Log("WARN", "Inspect skipped: Equip a Tool first.", true, "no_tool_inspect")
        return 0
    end

    local attrCount = 0
    if tool.GetAttributes then
        for _ in pairs(tool:GetAttributes()) do
            attrCount += 1
        end
    end

    local valsCount = 0
    local modsCount = 0
    local remotesCount = 0

    for _, desc in ipairs(tool:GetDescendants()) do
        if desc:IsA("IntValue") or desc:IsA("NumberValue") or desc:IsA("BoolValue") then
            local lname = desc.Name:lower()
            if lname:find("ammo") or lname:find("clip") or lname:find("mag") or lname:find("reload") or lname:find("rate") or lname:find("cooldown") or lname:find("debounce") or lname:find("spread") then
                valsCount += 1
            end
        elseif desc:IsA("ModuleScript") then
            modsCount += 1
        elseif desc:IsA("RemoteEvent") or desc:IsA("RemoteFunction") then
            remotesCount += 1
        end
    end

    scanHighUncGc(false)

    self:Log(
        "INFO",
        string.format(
            "Tool '%s': %d vals, %d attrs, %d mods, %d gc-tbls",
            tool.Name,
            valsCount,
            attrCount,
            modsCount,
            #state.cachedWeaponTables
        ),
        true
    )

    return remotesCount
end

function favenAI:ApplyWeaponMods(char, doReload, doFireRate, forceGc, doAuto)
    if state.isApplyingWeaponMods then return end
    if not char then
        self:Log("WARN", "Weapon Mods skipped: Character missing.", true, "no_char_wmod")
        return
    end

    state.isApplyingWeaponMods = true
    local ok, err = pcall(function()
        local hum = char:FindFirstChildOfClass("Humanoid")
        local backpack = LocalPlayer:FindFirstChild("Backpack")
        local prevEquipped = char:FindFirstChildOfClass("Tool")

        local firearms = {}
        for _, container in ipairs({ char, backpack }) do
            if container then
                for _, item in ipairs(container:GetChildren()) do
                    if isFirearmTool(item) then
                        table.insert(firearms, item)
                    end
                end
            end
        end

        for _, tool in ipairs(firearms) do
            if hum and hum.Health > 0 then
                pcall(function() hum:EquipTool(tool) end)
                task.wait(0.04)
            end
        end

        local totalChanges = 0
        local delayVal = getTargetDelay()

        for _, tool in ipairs(firearms) do
            if tool.GetAttribute and tool.SetAttribute then
                for attrName, attrVal in pairs(tool:GetAttributes()) do
                    if type(attrVal) == "number" then
                        if doFireRate and isFireKey(attrName) then
                            tool:SetAttribute(attrName, delayVal)
                            totalChanges += 1
                        elseif doReload and isReloadKey(attrName) then
                            tool:SetAttribute(attrName, 0.01)
                            totalChanges += 1
                        elseif doReload and isAmmoKey(attrName) then
                            tool:SetAttribute(attrName, 999)
                            totalChanges += 1
                        elseif state.noSpreadEnabled and isSpreadKey(attrName) then
                            tool:SetAttribute(attrName, tostring(attrName):lower() == "accuracy" and 1 or 0)
                            totalChanges += 1
                        end
                    elseif type(attrVal) == "boolean" and doAuto and isAutoKey(attrName) then
                        tool:SetAttribute(attrName, tostring(attrName):lower():find("semi") == nil)
                        totalChanges += 1
                    elseif type(attrVal) == "string" and doAuto and isAutoKey(attrName) then
                        tool:SetAttribute(attrName, "Auto")
                        totalChanges += 1
                    end
                end
            end

            for _, desc in ipairs(tool:GetDescendants()) do
                local lname = desc.Name:lower()
                if desc:IsA("IntValue") or desc:IsA("NumberValue") then
                    if doReload and isAmmoKey(lname) then
                        desc.Value = 999; totalChanges += 1
                    elseif doReload and isReloadKey(lname) then
                        desc.Value = 0.01; totalChanges += 1
                    elseif doFireRate and isFireKey(lname) then
                        desc.Value = delayVal; totalChanges += 1
                    elseif state.noSpreadEnabled and isSpreadKey(lname) then
                        desc.Value = (lname == "accuracy") and 1 or 0; totalChanges += 1
                    end
                elseif desc:IsA("BoolValue") then
                    if doFireRate and (lname == "debounce" or lname == "cooldown") then
                        desc.Value = false; totalChanges += 1
                    elseif doAuto and isAutoKey(lname) then
                        desc.Value = (lname:find("semi") == nil); totalChanges += 1
                    end
                elseif desc:IsA("StringValue") and doAuto and isAutoKey(lname) then
                    desc.Value = "Auto"; totalChanges += 1
                elseif desc:IsA("ModuleScript") then
                    self:Try("PatchModule:" .. desc.Name, function()
                        local modData = require(desc)
                        if type(modData) == "table" then
                            totalChanges += patchWeaponTableSafe(modData, doReload, doFireRate, doAuto, {}, 0)
                        end
                    end, false)
                end
            end
        end

        if forceGc then
            scanHighUncGc(true)
        end

        for _, tbl in ipairs(state.cachedWeaponTables) do
            totalChanges += patchWeaponTableSafe(tbl, doReload, doFireRate, doAuto, {}, 0)
        end

        if prevEquipped and isFirearmTool(prevEquipped) and hum and hum.Health > 0 then
            pcall(function() hum:EquipTool(prevEquipped) end)
        end

        if totalChanges == 0 then
            self:Log("WARN", "No mutable gun tables matched; server may lock stats.", true, "server_gun_stats")
        else
            self:Log("OK", string.format("Patched %d value(s) (%d RPS).", totalChanges, state.weaponFireRate), true, "wmod_ok")
        end
    end)
    state.isApplyingWeaponMods = false
    if not ok then
        self:Log("ERROR", "ApplyWeaponMods -> " .. tostring(err), true, "wmod_err")
    end
end

local function isToolOutOfAmmo(tool)
    if not isFirearmTool(tool) then return false end

    if tool.GetAttribute then
        for attrName, attrVal in pairs(tool:GetAttributes()) do
            if type(attrVal) == "number" then
                local al = tostring(attrName):lower()
                if al == "ammo" or al == "currentammo" or al == "clip" or al == "mag" then
                    if attrVal <= 0 then
                        return true
                    end
                end
            end
        end
    end

    for _, desc in ipairs(tool:GetDescendants()) do
        if desc:IsA("IntValue") or desc:IsA("NumberValue") then
            local lname = desc.Name:lower()
            if lname == "ammo" or lname == "currentammo" or lname == "clip" or lname == "mag" then
                if desc.Value <= 0 then
                    return true
                end
            end
        end
    end

    return false
end

local function pressReloadKeyR()
    if UserInputService:GetFocusedTextBox() then return end
    if VirtualInputManager and VirtualInputManager.SendKeyEvent then
        pcall(function()
            VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.R, false, game)
            task.wait(0.03)
            VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.R, false, game)
        end)
    end
end

function favenAI:PrintDiagnostics()
    print("=== faven.lua Diagnostic Report ===")
    if #state.logs == 0 then
        print("No logs recorded yet.")
        sendBadgeNotification(self.Name, "No logs recorded yet.")
        return
    end
    for _, line in ipairs(state.logs) do
        print(line)
    end
    sendBadgeNotification(self.Name, "Printed " .. #state.logs .. " logs to console.")
end

favenAI:Log("OK", "faven.lua initialized.", false)

local tasedConnections = {}
local antiTaseHooked = false

local function setAntiTaseEnabled(enabled)
    state.antiTaseEnabled = enabled
    local remotes = ReplicatedStorage:FindFirstChild("GunRemotes")
    local remote = PlayerTasedEvent or (remotes and remotes:FindFirstChild("PlayerTased"))
    if not remote then return end

    if type(getconnections) == "function" and remote.OnClientEvent then
        local ok, conns = pcall(getconnections, remote.OnClientEvent)
        if ok and type(conns) == "table" then
            for _, conn in ipairs(conns) do
                if enabled then
                    if conn.Enabled ~= false then
                        table.insert(tasedConnections, conn)
                        pcall(function() conn:Disable() end)
                    end
                else
                    pcall(function() conn:Enable() end)
                end
            end
            if not enabled then
                table.clear(tasedConnections)
            end
        end
    end

    if enabled and not antiTaseHooked and remote:IsA("RemoteEvent") then
        antiTaseHooked = true
        trackConn(remote.OnClientEvent:Connect(function(...)
            if state.antiTaseEnabled and type(getconnections) == "function" then
                local ok, conns = pcall(getconnections, remote.OnClientEvent)
                if ok and type(conns) == "table" then
                    for _, conn in ipairs(conns) do
                        pcall(function() conn:Disable() end)
                    end
                end
            end
        end))
    end
end

onCleanup(function()
    state.antiTaseEnabled = false
    setAntiTaseEnabled(false)
end)

local function ownsGamePass(passId)
    local cached = state.gamePassCache[passId]
    if cached ~= nil then
        return cached
    end

    local ok, result = favenAI:Try("GamePassCheck:" .. tostring(passId), function()
        return MarketplaceService:UserOwnsGamePassAsync(LocalPlayer.UserId, passId)
    end, false)
    if ok and result == true then
        state.gamePassCache[passId] = true
        return true
    end
    if ok then
        state.gamePassCache[passId] = false
    end
    return false
end

local function triggerInteract(partOrChar)
    if not partOrChar then return end
    favenAI:Try("InteractWithItem", function()
        local remotes = ReplicatedStorage:FindFirstChild("Remotes")
        local interactRemote = InteractWithItem or (remotes and remotes:FindFirstChild("InteractWithItem"))
        if interactRemote then
            if interactRemote:IsA("RemoteFunction") then
                task.spawn(function()
                    pcall(function()
                        interactRemote:InvokeServer(partOrChar)
                    end)
                end)
            elseif interactRemote:IsA("RemoteEvent") then
                interactRemote:FireServer(partOrChar)
            end
        end
    end, false, "interact_err")
end

local cachedGiversByName = {}

local function rebuildGiverCacheForName(targetName)
    local lowerTarget = targetName:lower()
    local list = {}

    if type(getnilinstances) == "function" then
        pcall(function()
            for _, obj in ipairs(getnilinstances()) do
                if obj and obj.Name and obj.Name:lower() == lowerTarget then
                    table.insert(list, obj)
                end
            end
        end)
    end

    for _, obj in ipairs(workspace:GetDescendants()) do
        if obj.Name:lower() == lowerTarget then
            table.insert(list, obj)
        end
    end

    cachedGiversByName[lowerTarget] = list
    return list
end

local function fireGiverForName(targetName, forceRefresh)
    local remote = GiverPressed or (ReplicatedStorage:FindFirstChild("Remotes") and ReplicatedStorage.Remotes:FindFirstChild("GiverPressed"))
    if not remote or not remote:IsA("RemoteEvent") then
        return 0
    end

    local lowerTarget = targetName:lower()
    local matches = cachedGiversByName[lowerTarget]
    if forceRefresh or not matches or #matches == 0 then
        matches = rebuildGiverCacheForName(targetName)
    end

    local fired = 0
    for _, obj in ipairs(matches) do
        if obj then
            local ok = pcall(function()
                remote:FireServer(obj)
            end)
            if ok then
                fired += 1
            end
        end
    end
    return fired
end

local function findToolByKeyword(char, keywords)
    if not char then return nil end

    local function matchesKeywords(tool)
        if not tool:IsA("Tool") then return false end
        local lname = tool.Name:lower()
        for _, kw in ipairs(keywords) do
            if lname:find(kw, 1, true) then
                return true
            end
        end
        return false
    end

    for _, item in ipairs(char:GetChildren()) do
        if matchesKeywords(item) then
            return item
        end
    end

    local backpack = LocalPlayer:FindFirstChild("Backpack")
    if backpack then
        for _, item in ipairs(backpack:GetChildren()) do
            if matchesKeywords(item) then
                return item
            end
        end
    end

    return nil
end

local function equipArrestTool(char)
    local cuffTool = findToolByKeyword(char, { "arrest", "handcuff", "cuff" })
    if cuffTool and cuffTool.Parent ~= char then
        cuffTool.Parent = char
    end
    return cuffTool
end

local function equipTaserTool(char)
    local taserTool = findToolByKeyword(char, { "taser", "tase" })
    if taserTool and taserTool.Parent ~= char then
        taserTool.Parent = char
    end
    return taserTool
end

local function isInmateOrCriminal(plr)
    if not plr or not plr.Team then return false end
    local tname = plr.Team.Name:lower()
    return tname == "inmates" or tname == "inmate" or tname == "criminals" or tname == "criminal"
end

local function hasArrestTools(char)
    local cuffTool = findToolByKeyword(char, { "arrest", "handcuff", "cuff" })
    return cuffTool ~= nil, cuffTool
end

local function taseTargetPlayer(char, targetPlr, targetChar)
    local taserTool = equipTaserTool(char)
    if not taserTool then return false end

    local targetPart = targetChar and (
        targetChar:FindFirstChild("HumanoidRootPart")
        or targetChar:FindFirstChild("Torso")
        or targetChar:FindFirstChild("UpperTorso")
        or targetChar:FindFirstChild("Head")
    )

    pcall(function()
        taserTool:Activate()
    end)

    for _, desc in ipairs(taserTool:GetDescendants()) do
        if desc:IsA("RemoteEvent") and targetPart then
            pcall(function()
                desc:FireServer(targetPart.Position, targetPart)
            end)
            pcall(function()
                desc:FireServer(targetPart)
            end)
            pcall(function()
                desc:FireServer(targetPlr)
            end)
        elseif desc:IsA("RemoteFunction") and targetPart then
            task.spawn(function()
                pcall(function()
                    desc:InvokeServer(targetPart.Position, targetPart)
                end)
                pcall(function()
                    desc:InvokeServer(targetPart)
                end)
            end)
        end
    end

    return true
end

local function invokeArrestPlayerRemote(targetPlr, durationArg)
    local arrestRemote = ArrestPlayerRemote
        or (ReplicatedStorage:FindFirstChild("Remotes") and ReplicatedStorage.Remotes:FindFirstChild("ArrestPlayer"))
    if not arrestRemote or not arrestRemote:IsA("RemoteFunction") or not targetPlr then
        return false, nil
    end

    if not isInmateOrCriminal(targetPlr) then
        return false, nil
    end

    local ok, result = pcall(function()
        return table.pack(arrestRemote:InvokeServer(targetPlr, durationArg or 1))
    end)

    if ok and type(result) == "table" then
        local _unpacked = table.unpack(result, 1, result.n or #result)
        return true, _unpacked
    end

    return false, nil
end

local function _isPreferredHeavyOrAutoGun(nameLower)
    return nameLower:find("mp5", 1, true)
        or nameLower:find("ak-47", 1, true)
        or nameLower:find("ak47", 1, true)
        or nameLower:find("fal", 1, true)
        or nameLower:find("m4a1", 1, true)
        or nameLower:find("remington 870", 1, true)
        or nameLower:find("remington", 1, true)
end

local function isRegularSidearm(nameLower)
    return nameLower:find("m9", 1, true)
        or nameLower:find("revolver", 1, true)
end

local function getPriorityGunScore(nameLower)
    if nameLower:find("fal", 1, true) then return 100 end
    if nameLower:find("m4a1", 1, true) then return 95 end
    if nameLower:find("mp5", 1, true) then return 90 end
    if nameLower:find("ak-47", 1, true) or nameLower:find("ak47", 1, true) then return 85 end
    if nameLower:find("remington 870", 1, true) or nameLower:find("remington", 1, true) then return 80 end
    if nameLower:find("m700", 1, true) then return 70 end
    if nameLower:find("revolver", 1, true) then return 50 end
    if nameLower:find("m9", 1, true) then return 45 end
    return 0
end

local function selectCombatWeaponTool(char)
    if not char then return nil end
    local backpack = LocalPlayer:FindFirstChild("Backpack")

    local equipped = char:FindFirstChildOfClass("Tool")
    if equipped and isFirearmTool(equipped) then
        if isRegularSidearm(equipped.Name:lower()) and state.autoFastFireEnabled and not state.isApplyingWeaponMods then
            favenAI:ApplyWeaponMods(char, false, true, false, true)
        end
        return equipped
    end

    local allTools = {}
    if backpack then
        for _, item in ipairs(backpack:GetChildren()) do
            if isFirearmTool(item) then
                table.insert(allTools, item)
            end
        end
    end

    local bestTool = nil
    local bestScore = 0

    for _, tool in ipairs(allTools) do
        local score = getPriorityGunScore(tool.Name:lower())
        if score > bestScore then
            bestScore = score
            bestTool = tool
        end
    end

    if bestTool then
        local hum = char:FindFirstChildOfClass("Humanoid")
        if hum and hum.Health > 0 then
            pcall(function() hum:EquipTool(bestTool) end)
        else
            bestTool.Parent = char
        end
        if isRegularSidearm(bestTool.Name:lower()) and state.autoFastFireEnabled and not state.isApplyingWeaponMods then
            favenAI:ApplyWeaponMods(char, false, true, false, true)
        end
        return bestTool
    end

    return nil
end

local function getBulletOrigin(char, tool)
    local head = char and char:FindFirstChild("Head")
    if tool then
        local muzzle = tool:FindFirstChild("Muzzle", true) or tool:FindFirstChild("Handle")
        if muzzle and muzzle:IsA("BasePart") then
            return muzzle.Position
        end
    end
    if head then
        return head.Position
    end
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    return hrp and hrp.Position or Vector3.new(0, 0, 0)
end

local function buildAimRays(origin, targetPart, isShotgun)
    local hitPos = targetPart.Position
    local delta = hitPos - origin
    local dist = delta.Magnitude
    local dir = dist > 1e-4 and delta.Unit or Vector3.new(0, 0, -1)
    local count = (isShotgun and not state.noSpreadEnabled) and 5 or 1
    local rays = {}
    local now = tick()

    for i = 1, count do
        local aimDir = dir
        local aimPos = hitPos
        if isShotgun and not state.noSpreadEnabled then
            local spread = Vector3.new(
                math.sin(now * 37 + i) * 0.03,
                math.cos(now * 29 + i) * 0.03,
                0
            )
            aimDir = (dir + spread).Unit
            aimPos = origin + (aimDir * math.max(dist, 1))
        end
        table.insert(rays, {
            Origin = origin,
            Direction = aimDir,
            Position = aimPos,
            Instance = targetPart,
            origin,
            aimPos,
            targetPart,
        })
    end

    return rays
end

local function fireWeaponAtPart(char, targetPart, notifyOnMissing)
    if not char or not targetPart then return end

    local chosenTool = selectCombatWeaponTool(char)
    if not chosenTool then
        if notifyOnMissing ~= false and not state.notifiedNoCombatGun then
            state.notifiedNoCombatGun = true
            favenAI:Log(
                "WARN",
                "No valid combat gun available (MP5/AK-47/FAL/M4A1/Remington 870, or sole M9/Revolver).",
                true,
                "no_gun_autokill"
            )
        end
        return
    end

    state.notifiedNoCombatGun = false

    local now = tick()
    if isToolOutOfAmmo(chosenTool) then
        local lastReload = state.perWeaponReloadTime[chosenTool] or 0
        if (now - lastReload) >= 0.45 then
            state.perWeaponReloadTime[chosenTool] = now
            if state.autoReloadKeyEnabled then
                pressReloadKeyR()
            end
        end
        return
    end

    local lastShot = state.perWeaponCooldowns[chosenTool] or 0
    if (now - lastShot) < getTargetDelay() then
        return
    end
    state.perWeaponCooldowns[chosenTool] = now

    local shootRemote = ShootEvent or (ReplicatedStorage:FindFirstChild("GunRemotes") and ReplicatedStorage.GunRemotes:FindFirstChild("ShootEvent"))
    if not shootRemote or not shootRemote:IsA("RemoteEvent") then
        favenAI:Log("ERROR", "GunRemotes.ShootEvent missing.", true, "no_shoot_remote")
        return
    end

    local origin = getBulletOrigin(char, chosenTool)
    local lname = chosenTool.Name:lower()
    local isShotgun = (lname:find("remington 870", 1, true) ~= nil) or (lname:find("remington", 1, true) ~= nil)
    local rays = buildAimRays(origin, targetPart, isShotgun)

    favenAI:Try("ShootEvent:" .. chosenTool.Name, function()
        shootRemote:FireServer(rays)
    end, false, "weapon_fire_err")
end

local function setEquippedToolNoCollide(char)
    if not char then return end
    for _, item in ipairs(char:GetChildren()) do
        if item:IsA("Tool") then
            for _, desc in ipairs(item:GetDescendants()) do
                if desc:IsA("BasePart") and desc.CanCollide then
                    desc.CanCollide = false
                end
            end
        end
    end
end

state.aimlockMode = "None"
state.aiming = false
state.currentTarget = nil
state.lastAttacker = nil
state.aimlockKey = Enum.KeyCode.RightShift

local toggleSound = trackInstance(Instance.new("Sound"))
toggleSound.SoundId = "rbxassetid://12221967"
toggleSound.Volume = 1
toggleSound.Parent = LocalPlayer:WaitForChild("PlayerGui")

local function IsValidTarget(plr, filterTeam)
    if not plr or plr == LocalPlayer or not plr.Character then return false end
    local hum = plr.Character:FindFirstChild("Humanoid")
    local head = plr.Character:FindFirstChild("Head")
    if not hum or not head or hum.Health <= 0 then return false end
    if filterTeam and LocalPlayer.Team and plr.Team and LocalPlayer.Team == plr.Team then return false end
    if state.forcefieldCheckEnabled and plr.Character:FindFirstChildOfClass("ForceField") then return false end
    return true
end

local function IsGuardOrCrim(plr)
    if not plr.Team then return false end
    local name = plr.Team.Name
    return name == "Guards" or name == "Criminals"
end

local function GetClosestToMouse(filterTeam)
    local cam = workspace.CurrentCamera
    local mousePos = UserInputService:GetMouseLocation()
    local closest, shortest = nil, math.huge

    for _, plr in ipairs(Players:GetPlayers()) do
        if state.aimlockMode == "Guard/Crim Aimlock" then
            if IsValidTarget(plr, false) and (IsGuardOrCrim(plr) or plr == state.lastAttacker) then
                local head = plr.Character.Head
                local screenPos, onScreen = cam:WorldToViewportPoint(head.Position)
                if onScreen then
                    local dist = (Vector2.new(screenPos.X, screenPos.Y) - mousePos).Magnitude
                    if dist < shortest then
                        shortest = dist
                        closest = plr
                    end
                end
            end
        elseif state.aimlockMode == "All Teams Aimlock" then
            if IsValidTarget(plr, true) then
                local head = plr.Character.Head
                local screenPos, onScreen = cam:WorldToViewportPoint(head.Position)
                if onScreen then
                    local dist = (Vector2.new(screenPos.X, screenPos.Y) - mousePos).Magnitude
                    if dist < shortest then
                        shortest = dist
                        closest = plr
                    end
                end
            end
        end
    end

    return closest
end

local function hookCharacterTools(char)
    if not char then return end
    setEquippedToolNoCollide(char)
    trackConn(char.ChildAdded:Connect(function(child)
        if child:IsA("Tool") then
            if isFirearmTool(child) then
                state.notifiedNoCombatGun = false
            end
            setEquippedToolNoCollide(char)
            if state.autoFastFireEnabled and not state.isApplyingWeaponMods and isFirearmTool(child) then
                task.wait(0.1)
                favenAI:ApplyWeaponMods(char, false, true, false, false)
            end
        end
    end))

    local backpack = LocalPlayer:FindFirstChild("Backpack")
    if backpack then
        trackConn(backpack.ChildAdded:Connect(function(child)
            if child:IsA("Tool") and isFirearmTool(child) then
                state.notifiedNoCombatGun = false
                if state.autoFastFireEnabled and not state.isApplyingWeaponMods then
                    task.wait(0.1)
                    favenAI:ApplyWeaponMods(LocalPlayer.Character or char, false, true, false, false)
                end
            end
        end))
    end
end

if LocalPlayer.Character then
    hookCharacterTools(LocalPlayer.Character)
end

trackConn(LocalPlayer.CharacterAdded:Connect(function(char)
    hookCharacterTools(char)
    if state.antiTaseEnabled then
        setAntiTaseEnabled(true)
    end

    local hum = char:WaitForChild("Humanoid")
    trackConn(hum.HealthChanged:Connect(function()
        if hum.Health < hum.MaxHealth then
            local attacker = hum:FindFirstChild("creator")
            if attacker and attacker.Value and attacker.Value ~= LocalPlayer then
                state.lastAttacker = attacker.Value
            end
        end
    end))
end))

trackConn(RunService.RenderStepped:Connect(function()
    if state.aiming and state.aimlockMode ~= "None" then
        if state.aimlockMode == "Guard/Crim Aimlock" and state.lastAttacker and IsValidTarget(state.lastAttacker, false) then
            state.currentTarget = state.lastAttacker
        else
            state.currentTarget = GetClosestToMouse(state.aimlockMode == "All Teams Aimlock")
        end

        if state.currentTarget and state.currentTarget.Character and state.currentTarget.Character:FindFirstChild("Head") then
            local cam = workspace.CurrentCamera
            cam.CFrame = CFrame.new(
                cam.CFrame.Position,
                state.currentTarget.Character.Head.Position
            )
        end
    end
end))

state.currentWS = 24
state.currentJP = 35
state.autoRespawnEnabled = false

playerConfigChan:Textbox("Walk Speed", "Enter a value between 16 and 33", true, function(text)
    local num = tonumber(text)
    if not num or num < 16 or num > 33 then
        favenAI:Log("WARN", "Walk Speed out of range (16-33).", true, "ws_range")
        return
    end
    state.currentWS = num
end, "pl.walk_speed")

playerConfigChan:Seperator()

playerConfigChan:Textbox("Jump Power", "Enter a value between 24 and 100", true, function(text)
    local num = tonumber(text)
    if not num or num < 24 or num > 100 then
        favenAI:Log("WARN", "Jump Power out of range (24-100).", true, "jp_range")
        return
    end
    state.currentJP = num
end, "pl.jump_power")

playerConfigChan:Seperator()

do
    local hitboxEnabled = false
    local connections = {}
    local originalSizes = {}

    local function enlargeHitboxes(char)
        if not hitboxEnabled then return end

        local parts = {
            "Head",
            "Torso",
            "Left Arm",
            "Right Arm",
            "Left Leg",
            "Right Leg"
        }

        for _, name in ipairs(parts) do
            local part = char:FindFirstChild(name)
            if part and part:IsA("BasePart") then
                if not originalSizes[part] then
                    originalSizes[part] = part.Size
                end

                part.Size = Vector3.new(8, 8, 8)
                part.Transparency = 0.8
                part.CanCollide = false
                part.Massless = true
            end
        end
    end

    local function restoreHitboxes()
        for part, size in pairs(originalSizes) do
            if part and part.Parent then
                part.Size = size
                part.Transparency = 0
            end
        end
        for k in pairs(originalSizes) do
            originalSizes[k] = nil
        end
    end

    local function setupPlayer(plr)
        if plr == LocalPlayer then return end

        if plr.Character then
            enlargeHitboxes(plr.Character)
        end

        connections[plr] = plr.CharacterAdded:Connect(function(char)
            task.wait(0.2)
            enlargeHitboxes(char)
        end)
    end

    local function enableHitbox()
        for _, plr in ipairs(Players:GetPlayers()) do
            setupPlayer(plr)
        end

        connections["_PlayerAdded"] = Players.PlayerAdded:Connect(setupPlayer)
    end

    local function disableHitbox()
        hitboxEnabled = false
        restoreHitboxes()

        for _, conn in pairs(connections) do
            if conn.Disconnect then conn:Disconnect() end
        end

        for k in pairs(connections) do
            connections[k] = nil
        end
    end

    onCleanup(disableHitbox)

    playerConfigChan:Toggle("Hitbox Extender", false, function(stateVal)
        hitboxEnabled = stateVal
        if stateVal then
            enableHitbox()
        else
            disableHitbox()
        end
    end, "pl.hitbox_extender")

    playerConfigChan:Seperator()
end

do
    local espEnabled = false
    local espData = {}
    local espPlayerAddedConn
    local espPlayerRemovingConn
    local espHeartbeat

    local function clearESP(plr)
        local data = espData[plr]
        if not data then return end

        if data.highlight then data.highlight:Destroy() end
        if data.bill then data.bill:Destroy() end

        if data.conns then
            for _, c in ipairs(data.conns) do
                if c.Disconnect then c:Disconnect() end
            end
        end

        if data.charConn and data.charConn.Disconnect then
            data.charConn:Disconnect()
        end

        espData[plr] = nil
    end

    local function applyESP(plr, char)
        if not espEnabled then return end
        if plr == LocalPlayer then return end
        if not char then return end

        clearESP(plr)

        local head = char:FindFirstChild("Head")
        local hum = char:FindFirstChildOfClass("Humanoid")
        if not head or not hum then return end

        local color = plr.TeamColor and plr.TeamColor.Color or Color3.new(1, 1, 1)

        local highlight = Instance.new("Highlight")
        highlight.FillTransparency = 0.7
        highlight.OutlineTransparency = 0
        highlight.FillColor = color
        highlight.OutlineColor = color
        highlight.Adornee = char
        highlight.Parent = char

        local bill = Instance.new("BillboardGui")
        bill.Size = UDim2.new(0, 60, 0, 50)
        bill.StudsOffset = Vector3.new(0, 3, 0)
        bill.AlwaysOnTop = true
        bill.Parent = head

        local label = Instance.new("TextLabel")
        label.BackgroundTransparency = 1
        label.Size = UDim2.new(1, 0, 1, 0)
        label.Font = Enum.Font.SourceSansBold
        label.TextColor3 = color
        label.TextStrokeTransparency = 0
        label.TextScaled = true
        label.Parent = bill

        local function updateText()
            label.Text = plr.Name .. " [" .. math.floor(hum.Health) .. "]"
        end
        updateText()

        local conns = {}

        conns[#conns + 1] = hum.HealthChanged:Connect(function()
            updateText()
        end)

        conns[#conns + 1] = plr:GetPropertyChangedSignal("TeamColor"):Connect(function()
            local c = plr.TeamColor and plr.TeamColor.Color or Color3.new(1, 1, 1)
            highlight.FillColor = c
            highlight.OutlineColor = c
            label.TextColor3 = c
        end)

        espData[plr] = {
            highlight = highlight,
            bill = bill,
            conns = conns,
            character = char
        }
    end

    local function setupPlayerESP(plr)
        if plr == LocalPlayer then return end
        if not espEnabled then return end

        if plr.Character then
            applyESP(plr, plr.Character)
        end

        local charConn = plr.CharacterAdded:Connect(function(char)
            char:WaitForChild("HumanoidRootPart", 5)
            applyESP(plr, char)
        end)

        espData[plr] = espData[plr] or {}
        espData[plr].charConn = charConn
    end

    local function enableESP()
        if espEnabled then return end
        espEnabled = true

        for _, plr in ipairs(Players:GetPlayers()) do
            setupPlayerESP(plr)
        end

        espPlayerAddedConn = Players.PlayerAdded:Connect(function(plr)
            setupPlayerESP(plr)
        end)

        espPlayerRemovingConn = Players.PlayerRemoving:Connect(function(plr)
            clearESP(plr)
        end)

        espHeartbeat = RunService.Heartbeat:Connect(function()
            if not espEnabled then return end

            for _, plr in ipairs(Players:GetPlayers()) do
                if plr ~= LocalPlayer then
                    local char = plr.Character
                    if char then
                        local head = char:FindFirstChild("Head")
                        local hum = char:FindFirstChildOfClass("Humanoid")

                        local data = espData[plr]

                        if not data
                        or data.character ~= char
                        or not head
                        or not hum
                        or hum.Health <= 0
                        or not data.highlight
                        or not data.bill
                        or data.highlight.Parent ~= char
                        or data.bill.Parent ~= head then
                            applyESP(plr, char)
                        end
                    end
                end
            end
        end)
    end

    local function disableESP()
        espEnabled = false

        if espPlayerAddedConn then
            espPlayerAddedConn:Disconnect()
            espPlayerAddedConn = nil
        end

        if espPlayerRemovingConn then
            espPlayerRemovingConn:Disconnect()
            espPlayerRemovingConn = nil
        end

        if espHeartbeat then
            espHeartbeat:Disconnect()
            espHeartbeat = nil
        end

        for plr in pairs(espData) do
            clearESP(plr)
        end
    end

    onCleanup(disableESP)

    playerConfigChan:Toggle("ESP", false, function(stateVal)
        if stateVal then
            enableESP()
        else
            disableESP()
        end
    end, "pl.esp")

    playerConfigChan:Seperator()
end

local savedCanCollide = {}
local noclipSteppedConn = nil

local function restoreNoclipParts()
    for part, wasCollidable in pairs(savedCanCollide) do
        if part and part.Parent then
            pcall(function()
                part.CanCollide = wasCollidable
            end)
        end
        savedCanCollide[part] = nil
    end
end

local function setNoclipEnabled(stateVal)
    state.noclipEnabled = stateVal
    if noclipSteppedConn then
        noclipSteppedConn:Disconnect()
        noclipSteppedConn = nil
    end

    if not state.noclipEnabled then
        restoreNoclipParts()
        return
    end

    noclipSteppedConn = RunService.Stepped:Connect(function()
        if not state.noclipEnabled then return end
        local char = LocalPlayer.Character
        if not char then return end

        for _, desc in ipairs(char:GetDescendants()) do
            if desc:IsA("BasePart") then
                if savedCanCollide[desc] == nil then
                    savedCanCollide[desc] = desc.CanCollide
                end
                if desc.CanCollide then
                    desc.CanCollide = false
                end
            end
        end
    end)
end

do
    onCleanup(function()
        setNoclipEnabled(false)
    end)

    trackConn(LocalPlayer.CharacterAdded:Connect(function()
        if state.noclipEnabled then
            table.clear(savedCanCollide)
        end
    end))

    playerConfigChan:Toggle("Noclip", false, function(stateVal)
        setNoclipEnabled(stateVal)
    end, "pl.noclip")

    playerConfigChan:Seperator()
end

do
    local infJumpEnabled = false

    playerConfigChan:Toggle("Infinite Jump", false, function(stateVal)
        infJumpEnabled = stateVal
    end, "pl.inf_jump")

    trackConn(UserInputService.JumpRequest:Connect(function()
        if infJumpEnabled then
            local char = LocalPlayer.Character
            if not char then return end

            local hum = char:FindFirstChildWhichIsA("Humanoid")
            if hum then
                hum:ChangeState(Enum.HumanoidStateType.Jumping)
            end
        end
    end))

    playerConfigChan:Seperator()
end

playerConfigChan:Toggle("Auto Respawn", false, function(stateVal)
    state.autoRespawnEnabled = stateVal
end, "pl.auto_respawn")

playerConfigChan:Seperator()

state.selectedTargetPlayer = nil
state.playerConfigEnabled = false
state.autoFistEnabled = false
state.autoKillEnabled = false
state.autoArrestEnabled = false
state.autoResetEnabled = false
state.originalPositionBeforeTarget = nil
state.isExecutingTargetAction = false
state.lastMeleeFire = 0
state.lastInteractInvoke = 0
state.lastAutoKillFire = 0

state.fistAuraEnabled = false
state.arrestAuraEnabled = false
state.keycardAuraEnabled = false
state.lastFistAuraFire = 0
state.lastArrestAuraInvoke = 0
state.lastKeycardAuraTick = 0
state.wasUnderFistAura = false

state.cachedKeycards = {}
state.keycardDescConn = nil
state.lastKeycardCacheScan = 0

state.selectedFoodItem = "None"
state.autoEatEnabled = false
state.autoEatHealthThreshold = 50
state.isGrabbingFood = false
state.lastAutoEatTick = 0

state.selectedWeapon = nil
state.weaponCoolingDown = false
state.autoGrabWeaponsEnabled = false
state.autoGrabRunning = false

local function reconcileCharacterState(ownerOverride)
    local char = LocalPlayer.Character
    if not char then return end
    local hrp = char:FindFirstChild("HumanoidRootPart")
    local hum = char:FindFirstChildOfClass("Humanoid")

    if hrp then
        for _, child in ipairs(hrp:GetChildren()) do
            if child:IsA("BodyVelocity") or child:IsA("BodyGyro") or child:IsA("BodyPosition") or child:IsA("BodyAngularVelocity") then
                child:Destroy()
            end
        end
    end

    local lockedByTarget = (ownerOverride == "target") or (state.isExecutingTargetAction and state.playerConfigEnabled)
    local lockedByAction = (ownerOverride == "action") or state.isGrabbingFood or (state.activeMotionLockOwner ~= nil)

    if hum and not lockedByTarget and not lockedByAction then
        hum.PlatformStand = false
        hum:SetStateEnabled(Enum.HumanoidStateType.Seated, true)
        hum:SetStateEnabled(Enum.HumanoidStateType.Climbing, true)
        hum.AutoRotate = true
        if hum.WalkSpeed ~= state.currentWS then
            hum.WalkSpeed = state.currentWS
        end
        if hum.JumpPower ~= state.currentJP then
            hum.JumpPower = state.currentJP
        end
    end

    if not state.noclipEnabled and not lockedByTarget and not lockedByAction then
        for _, part in ipairs(char:GetDescendants()) do
            if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" then
                if savedCanCollide[part] ~= nil then
                    part.CanCollide = savedCanCollide[part]
                    savedCanCollide[part] = nil
                end
            end
        end
    end
end

trackConn(RunService.Heartbeat:Connect(function()
    local char = LocalPlayer.Character
    if not char then return end

    setEquippedToolNoCollide(char)

    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hum then return end

    if hum.Health <= 0 and state.autoRespawnEnabled then
        favenAI:Try("AutoRespawn", function()
            LocalPlayer:LoadCharacter()
        end, false, "respawn_err")
        return
    end

    if not state.isExecutingTargetAction and state.activeMotionLockOwner == nil then
        hum.WalkSpeed = state.currentWS
        hum.JumpPower = state.currentJP
    end
end))

onCleanup(function()
    state.autoGrabWeaponsEnabled = false
    state.activeMotionLockOwner = nil
    cancelActiveTween("activeJitterTween")
    cancelActiveTween("activeMoveTween")
    if state.keycardDescConn then
        state.keycardDescConn:Disconnect()
        state.keycardDescConn = nil
    end
end)

targetPlayerChan:Textbox("Target Player", "Enter PlayerName", true, function(text)
    local matched = findPlayerByNameOrDisplay(text)
    if matched then
        state.selectedTargetPlayer = matched
        sendBadgeNotification("faven.lua", string.format("Target set: %s (@%s)", matched.DisplayName, matched.Name))
    else
        state.selectedTargetPlayer = nil
        sendBadgeNotification("faven.lua", "Player not found: " .. tostring(text))
    end
end, "pl.target_player")

targetPlayerChan:Seperator()

targetPlayerChan:Toggle("Enable Target Features", false, function(stateVal)
    state.playerConfigEnabled = stateVal
    if not stateVal then
        cancelActiveTween("activeJitterTween")
        if state.isExecutingTargetAction and state.originalPositionBeforeTarget then
            local char = LocalPlayer.Character
            if char and char:FindFirstChild("HumanoidRootPart") then
                char.HumanoidRootPart.AssemblyLinearVelocity = Vector3.zero
                char.HumanoidRootPart.AssemblyAngularVelocity = Vector3.zero
                char.HumanoidRootPart.CFrame = state.originalPositionBeforeTarget + Vector3.new(0, 1.5, 0)
            end
            state.isExecutingTargetAction = false
            state.originalPositionBeforeTarget = nil
            reconcileCharacterState()
        end
    end
end, "pl.enable_target")

targetPlayerChan:Seperator()

targetPlayerChan:Toggle("Auto Fist", false, function(stateVal)
    state.autoFistEnabled = stateVal
    state.lastMeleeFire = 0
end, "pl.auto_fist")

targetPlayerChan:Seperator()

targetPlayerChan:Toggle("Auto Kill", false, function(stateVal)
    state.autoKillEnabled = stateVal
    if stateVal then
        state.notifiedNoCombatGun = false
    end
end, "pl.auto_kill")

targetPlayerChan:Seperator()

local autoArrestToggle = nil
autoArrestToggle = targetPlayerChan:Toggle("Auto Arrest", false, function(stateVal)
    state.autoArrestEnabled = stateVal
    state.lastInteractInvoke = 0
    if stateVal then
        local char = LocalPlayer.Character
        local hasCuffs = hasArrestTools(char)
        if not hasCuffs then
            state.autoArrestEnabled = false
            pcall(function() autoArrestToggle:Set(false) end)
            sendBadgeNotification("faven.lua", "You need to be on the Guard Team to use this!")
            return
        end

        if state.selectedTargetPlayer and not isInmateOrCriminal(state.selectedTargetPlayer) then
            state.autoArrestEnabled = false
            pcall(function() autoArrestToggle:Set(false) end)
            sendBadgeNotification("faven.lua", "You can only use this on Inmates/Criminals.")
            return
        end
    end
end, "pl.auto_arrest")

targetPlayerChan:Seperator()

targetPlayerChan:Toggle("Forcefield Check", true, function(stateVal)
    state.forcefieldCheckEnabled = stateVal
end, "pl.forcefield_check")

targetPlayerChan:Seperator()

targetPlayerChan:Toggle("Auto Reset", false, function(stateVal)
    state.autoResetEnabled = stateVal
end, "pl.auto_reset")

combatAurasChan:Toggle("Fist Aura", false, function(stateVal)
    state.fistAuraEnabled = stateVal
    state.lastFistAuraFire = 0
end, "pl.fist_aura")

combatAurasChan:Seperator()

local arrestAuraToggle = nil
arrestAuraToggle = combatAurasChan:Toggle("Arrest Aura", false, function(stateVal)
    state.arrestAuraEnabled = stateVal
    state.lastArrestAuraInvoke = 0
    if stateVal then
        local char = LocalPlayer.Character
        local hasCuffs = hasArrestTools(char)
        if not hasCuffs then
            state.arrestAuraEnabled = false
            pcall(function() arrestAuraToggle:Set(false) end)
            sendBadgeNotification("faven.lua", "You need to be on the Guard Team to use this!")
        end
    end
end, "pl.arrest_aura")

combatAurasChan:Seperator()

local function refreshKeycardCache()
    table.clear(state.cachedKeycards)
    if type(getnilinstances) == "function" then
        pcall(function()
            for _, obj in ipairs(getnilinstances()) do
                if obj and obj.Name then
                    local lname = obj.Name:lower()
                    if lname == "key card" or lname == "keycard" then
                        table.insert(state.cachedKeycards, obj)
                    end
                end
            end
        end)
    end

    for _, obj in ipairs(workspace:GetDescendants()) do
        local lname = obj.Name:lower()
        if lname == "key card" or lname == "keycard" then
            table.insert(state.cachedKeycards, obj)
        end
    end
    state.lastKeycardCacheScan = tick()
end

local function getInstanceWorldPosition(obj)
    if not obj then return nil end
    if obj:IsA("BasePart") then
        return obj.Position
    elseif obj:IsA("Model") then
        local p = obj.PrimaryPart or obj:FindFirstChildWhichIsA("BasePart", true)
        return p and p.Position or nil
    elseif obj:IsA("Tool") then
        local handle = obj:FindFirstChild("Handle", true) or obj:FindFirstChildWhichIsA("BasePart", true)
        return handle and handle.Position or nil
    end
    local ancestorPart = obj:FindFirstAncestorWhichIsA("BasePart")
    return ancestorPart and ancestorPart.Position or nil
end

combatAurasChan:Toggle("Keycard Aura", false, function(stateVal)
    state.keycardAuraEnabled = stateVal
    state.lastKeycardAuraTick = 0
    if stateVal then
        refreshKeycardCache()
        if not state.keycardDescConn then
            state.keycardDescConn = workspace.DescendantAdded:Connect(function(obj)
                if not state.keycardAuraEnabled then return end
                local lname = obj.Name:lower()
                if lname == "key card" or lname == "keycard" then
                    table.insert(state.cachedKeycards, obj)
                end
            end)
        end
    elseif state.keycardDescConn then
        state.keycardDescConn:Disconnect()
        state.keycardDescConn = nil
    end
end, "pl.keycard_aura")

combatAurasChan:Seperator()

combatAurasChan:Toggle("Anti Tase", false, function(stateVal)
    setAntiTaseEnabled(stateVal)
end, "pl.anti_tase")

local function hasWeaponMatchingKeywords(keywords)
    local containers = { LocalPlayer.Character, LocalPlayer:FindFirstChild("Backpack") }
    for _, container in ipairs(containers) do
        if container then
            for _, item in ipairs(container:GetChildren()) do
                if isFirearmTool(item) then
                    local lname = item.Name:lower()
                    for _, kw in ipairs(keywords) do
                        if lname:find(kw, 1, true) then
                            return true
                        end
                    end
                end
            end
        end
    end
    return false
end

local function getPriorityGamePassWeaponInfo(hrp)
    local distToCrim = hrp and (hrp.Position - Vector3.new(-943, 94, 2056)).Magnitude or math.huge
    local distToPris = hrp and (hrp.Position - Vector3.new(868, 40, 2342)).Magnitude or math.huge
    local isCrim = (LocalPlayer.Team and LocalPlayer.Team.Name == "Criminals") or (distToCrim < distToPris)

    local ownsFal = ownsGamePass(1443271) or hasWeaponMatchingKeywords({ "fal" })
    local ownsM4 = ownsGamePass(643697197) or hasWeaponMatchingKeywords({ "m4a1" })

    if isCrim then
        if ownsFal then
            return { "fal" }, Vector3.new(-902, 91, 2047), "FAL"
        end
        if ownsM4 then
            return { "m4a1" }, Vector3.new(847, 97, 2229), "M4A1"
        end
        return { "ak-47", "ak47" }, Vector3.new(-931, 91, 2039), "AK-47"
    else
        if ownsM4 then
            return { "m4a1" }, Vector3.new(847, 97, 2229), "M4A1"
        end
        if ownsFal then
            return { "fal" }, Vector3.new(-902, 91, 2047), "FAL"
        end
        return { "mp5" }, Vector3.new(813, 97, 2229), "MP5"
    end
end

local function hasCombatGunAvailable()
    local char = LocalPlayer.Character
    if not char then return false end
    local hrp = char:FindFirstChild("HumanoidRootPart")
    local priKeywords = select(1, getPriorityGamePassWeaponInfo(hrp))
    if hasWeaponMatchingKeywords(priKeywords) or hasWeaponMatchingKeywords({ "remington 870", "remington" }) then
        return true
    end
    return hasWeaponMatchingKeywords({ "m9", "revolver" })
end

local function fixCharacterState()
    reconcileCharacterState()
    local char = LocalPlayer.Character
    if char then
        local hrp = char:FindFirstChild("HumanoidRootPart")
        if hrp then
            hrp.AssemblyLinearVelocity = Vector3.zero
            hrp.AssemblyAngularVelocity = Vector3.zero
        end
        local hum = char:FindFirstChildOfClass("Humanoid")
        if hum and not state.isExecutingTargetAction and state.activeMotionLockOwner == nil then
            hum:ChangeState(Enum.HumanoidStateType.GettingUp)
        end
    end
end

local function getVendingSnackPart(snackName)
    local vm = workspace:FindFirstChild("vending machine")
    if not vm then
        for _, child in ipairs(workspace:GetChildren()) do
            if child.Name:lower():find("vending") then
                vm = child
                break
            end
        end
    end
    if not vm then return nil, nil, nil end

    local lookupName = (snackName and snackName ~= "None") and snackName or "Chips"
    local snackObj = vm:FindFirstChild(lookupName)
    if not snackObj then
        for _, d in ipairs(vm:GetDescendants()) do
            if d.Name:lower() == lookupName:lower() then
                snackObj = d
                break
            end
        end
    end

    local cf = nil
    if vm:IsA("BasePart") then
        cf = vm.CFrame
    elseif vm:IsA("Model") then
        local primary = vm.PrimaryPart or vm:FindFirstChildWhichIsA("BasePart", true)
        if primary then
            cf = primary.CFrame
        end
    end

    if not cf and snackObj then
        if snackObj:IsA("BasePart") then
            cf = snackObj.CFrame
        elseif snackObj:IsA("Model") then
            local p = snackObj.PrimaryPart or snackObj:FindFirstChildWhichIsA("BasePart", true)
            cf = p and p.CFrame or nil
        end
    end

    local frontPos = nil
    if cf then
        local candidates = {
            cf.Position + (cf.LookVector * 3.2),
            cf.Position - (cf.LookVector * 3.2),
        }
        local hostPart = vm:IsA("BasePart") and vm or (vm:IsA("Model") and (vm.PrimaryPart or vm:FindFirstChildWhichIsA("BasePart", true)))
        if hostPart then
            local rayParams = RaycastParams.new()
            rayParams.FilterType = Enum.RaycastFilterType.Exclude
            rayParams.FilterDescendantsInstances = { LocalPlayer.Character }
            for _, cand in ipairs(candidates) do
                local hit = workspace:Raycast(cand + Vector3.new(0, 1.5, 0), (cf.Position - cand).Unit * 4.5, rayParams)
                if hit and hit.Instance and (hit.Instance == hostPart or hit.Instance:IsDescendantOf(vm)) then
                    frontPos = cand + Vector3.new(0, 0.8, 0)
                    break
                end
            end
        end
        frontPos = frontPos or (candidates[1] + Vector3.new(0, 0.8, 0))
    end

    return snackObj, frontPos, cf and cf.Position or nil
end

local function isFoodToolName(toolName)
    local lname = toolName:lower()
    return lname == "chips" or lname == "chocolate" or lname == "dinner" or lname == "soda"
        or lname:find("chips") or lname:find("chocolate") or lname:find("dinner") or lname:find("soda")
end

local function findOwnedSnackTool(char, preferredName)
    local preferLower = (preferredName and preferredName ~= "None") and preferredName:lower() or nil

    local function searchContainer(container, exactOnly)
        if not container then return nil end
        for _, item in ipairs(container:GetChildren()) do
            if item:IsA("Tool") and isFoodToolName(item.Name) then
                if exactOnly and preferLower then
                    if item.Name:lower() == preferLower or item.Name:lower():find(preferLower) then
                        return item
                    end
                elseif not exactOnly then
                    return item
                end
            end
        end
        return nil
    end

    local bp = LocalPlayer:FindFirstChild("Backpack")
    if preferLower then
        local exactHeld = searchContainer(char, true)
        if exactHeld then return exactHeld end
        local exactBp = searchContainer(bp, true)
        if exactBp then return exactBp end
    end

    local anyHeld = searchContainer(char, false)
    if anyHeld then return anyHeld end
    return searchContainer(bp, false)
end

local function consumeSnackTool(char, snackTool)
    if not char or not snackTool then return false end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if snackTool.Parent ~= char and hum and hum.Health > 0 then
        pcall(function() hum:EquipTool(snackTool) end)
    end
    snackTool.Parent = char
    task.wait(0.08)
    pcall(function()
        snackTool:Activate()
    end)
    local remote = SnackEatenRemote or (ReplicatedStorage:FindFirstChild("Remotes") and ReplicatedStorage.Remotes:FindFirstChild("Snack") and ReplicatedStorage.Remotes.Snack:FindFirstChild("SnackEaten"))
    if remote and remote:IsA("RemoteEvent") then
        pcall(function()
            remote:FireServer(snackTool)
            remote:FireServer()
        end)
    end
    return true
end

local function grabSelectedSnack(snackName, eatAfterGrab)
    if state.isGrabbingFood then return end
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not char or not hrp or not hum or hum.Health <= 0 then
        favenAI:Log("WARN", "Character missing; cannot grab snack.", true, "food_no_char")
        return
    end

    local targetSnack = (snackName and snackName ~= "None") and snackName or "Chips"
    local snackObj, frontPos, machinePos = getVendingSnackPart(targetSnack)
    state.isGrabbingFood = true
    local originalCF = hrp.CFrame

    favenAI:Try("GrabSnack:" .. targetSnack, function()
        if frontPos and machinePos then
            hum.Sit = false
            hum:SetStateEnabled(Enum.HumanoidStateType.Seated, false)
            hum:SetStateEnabled(Enum.HumanoidStateType.Climbing, false)
            hum.PlatformStand = true
            hum.AutoRotate = false

            for _, part in ipairs(char:GetDescendants()) do
                if part:IsA("BasePart") then
                    part.CanCollide = false
                end
            end

            local t = playCleanTween("activeMoveTween", hrp, TweenInfo.new(0.06, Enum.EasingStyle.Quad, Enum.EasingStyle.Out), {
                CFrame = CFrame.lookAt(frontPos, machinePos)
            })
            if t then t.Completed:Wait() end
            task.wait(0.12)
        end

        local remotes = ReplicatedStorage:FindFirstChild("Remotes")
        local interact = InteractWithItem or (remotes and remotes:FindFirstChild("InteractWithItem"))
        local owned = findOwnedSnackTool(char, targetSnack)

        for attempt = 1, 3 do
            if owned then break end
            if interact and snackObj then
                if interact:IsA("RemoteFunction") then
                    pcall(function() interact:InvokeServer(snackObj) end)
                elseif interact:IsA("RemoteEvent") then
                    pcall(function() interact:FireServer(snackObj) end)
                end
            end
            fireGiverForName(targetSnack, attempt == 2)
            task.wait(0.14)
            owned = findOwnedSnackTool(char, targetSnack)
        end

        if owned then
            pcall(function() hum:EquipTool(owned) end)
            owned.Parent = char
            if eatAfterGrab then
                consumeSnackTool(char, owned)
                task.wait(0.15)
            end
        end

        if frontPos then
            hrp.CFrame = originalCF + Vector3.new(0, 1.2, 0)
        end
    end, false, "grab_snack_err")

    state.isGrabbingFood = false
    fixCharacterState()
end

foodChan:Dropdown("Select Snack", {"None", "Chips", "Chocolate", "Soda"}, function(choice)
    state.selectedFoodItem = choice
end, "pl.select_snack")

foodChan:Seperator()

foodChan:Button("Grab Item", function()
    task.spawn(function()
        grabSelectedSnack(state.selectedFoodItem, false)
    end)
end)

foodChan:Seperator()

foodChan:Slider("Eat Below Health", 0, 100, 50, function(value)
    state.autoEatHealthThreshold = value
end, "pl.eat_below_health")

foodChan:Seperator()

foodChan:Toggle("Auto Eat", false, function(stateVal)
    state.autoEatEnabled = stateVal
end, "pl.auto_eat")

local function grabSingleGunAtPosition(targetPos, ignoreCooldown)
    if not ignoreCooldown and state.weaponCoolingDown then return false end

    local char = LocalPlayer.Character
    if not char then return false end
    local hrp = char:FindFirstChild("HumanoidRootPart")
    if not hrp then return false end

    if not ignoreCooldown then
        state.weaponCoolingDown = true
    end

    local originalCF = hrp.CFrame
    local hum = char:FindFirstChildOfClass("Humanoid")
    state.activeMotionLockOwner = "grab_gun"

    if hum then
        hum.Sit = false
        hum:SetStateEnabled(Enum.HumanoidStateType.Seated, false)
        hum:SetStateEnabled(Enum.HumanoidStateType.Climbing, false)
        hum.PlatformStand = true
        hum.AutoRotate = false
    end

    for _, part in ipairs(char:GetDescendants()) do
        if part:IsA("BasePart") then
            part.CanCollide = false
        end
    end

    favenAI:Try("GrabGunTween", function()
        local tweenInfo = TweenInfo.new(0.06, Enum.EasingStyle.Quad, Enum.EasingStyle.Out)
        local tweenTo = playCleanTween("activeMoveTween", hrp, tweenInfo, { CFrame = CFrame.new(targetPos + Vector3.new(0, 1.5, 0)) })
        if tweenTo then tweenTo.Completed:Wait() end

        task.wait(0.25)

        local tweenBack = playCleanTween("activeMoveTween", hrp, tweenInfo, { CFrame = originalCF + Vector3.new(0, 1.5, 0) })
        if tweenBack then tweenBack.Completed:Wait() end
    end, false, "grab_gun_err")

    state.activeMotionLockOwner = nil
    fixCharacterState()
    state.notifiedNoCombatGun = false

    if not ignoreCooldown then
        task.delay(3.2, function()
            state.weaponCoolingDown = false
        end)
    end

    return true
end

local function getBestWeapon()
    local hrp = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
    if not hrp or state.weaponCoolingDown then return end

    local isCrim = (LocalPlayer.Team and LocalPlayer.Team.Name == "Criminals")
        or ((hrp.Position - Vector3.new(-943, 94, 2056)).Magnitude < (hrp.Position - Vector3.new(868, 40, 2342)).Magnitude)
    local priKeywords, priPos = getPriorityGamePassWeaponInfo(hrp)
    local shottyKeywords = { "remington 870", "remington" }
    local shottyPos = isCrim and Vector3.new(-938, 91, 2039) or Vector3.new(820, 97, 2229)

    local hasShotty = hasWeaponMatchingKeywords(shottyKeywords)
    local hasPri = hasWeaponMatchingKeywords(priKeywords)

    if hasShotty and hasPri then
        return
    end

    if not hasShotty then
        grabSingleGunAtPosition(shottyPos, false)
    elseif not hasPri then
        grabSingleGunAtPosition(priPos, false)
    end
end

local function resetTargetState(char)
    cancelActiveTween("activeJitterTween")
    if state.isExecutingTargetAction and state.originalPositionBeforeTarget and char and char:FindFirstChild("HumanoidRootPart") then
        char.HumanoidRootPart.AssemblyLinearVelocity = Vector3.zero
        char.HumanoidRootPart.AssemblyAngularVelocity = Vector3.zero
        char.HumanoidRootPart.CFrame = state.originalPositionBeforeTarget + Vector3.new(0, 1.5, 0)
    end
    state.isExecutingTargetAction = false
    state.originalPositionBeforeTarget = nil
    reconcileCharacterState()
end

local function tweenJitterAroundTarget(hrp, targetHrp, now, minRadius, maxRadius)
    if now - state.lastJitterTick < 0.1 then return end
    state.lastJitterTick = now

    state.jitterSeed = (state.jitterSeed + 1) % 100000
    local angle = math.random() * math.pi * 2
    local radius = minRadius + (math.random() * (maxRadius - minRadius))
    local yOffset = 2.0 + (math.random() * 3.5)
    local pos = targetHrp.Position + Vector3.new(math.cos(angle) * radius, yOffset, math.sin(angle) * radius)
    local goalCF = CFrame.lookAt(pos, targetHrp.Position)

    playCleanTween("activeJitterTween", hrp, TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingStyle.Out), { CFrame = goalCF })
end

trackConn(RunService.Heartbeat:Connect(function()
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local now = tick()

    if state.autoReloadKeyEnabled and char and hum and hum.Health > 0 and now - state.lastAutoReloadPress >= 0.4 then
        for _, item in ipairs(char:GetChildren()) do
            if isFirearmTool(item) and isToolOutOfAmmo(item) then
                state.lastAutoReloadPress = now
                pressReloadKeyR()
                break
            end
        end
    end

    if state.autoEatEnabled and not state.isGrabbingFood and not state.isExecutingTargetAction and char and hum and hum.Health > 0 then
        if hum.Health <= state.autoEatHealthThreshold and now - state.lastAutoEatTick >= 1.2 then
            state.lastAutoEatTick = now
            local ownedSnack = findOwnedSnackTool(char, state.selectedFoodItem)
            if ownedSnack then
                task.spawn(function()
                    consumeSnackTool(char, ownedSnack)
                end)
            else
                task.spawn(function()
                    grabSelectedSnack(state.selectedFoodItem, true)
                end)
            end
        end
    end

    if state.keycardAuraEnabled and hrp and now - state.lastKeycardAuraTick >= 0.6 then
        state.lastKeycardAuraTick = now
        if #state.cachedKeycards == 0 and now - state.lastKeycardCacheScan >= 5 then
            refreshKeycardCache()
        end
        local remote = GiverPressed or (ReplicatedStorage:FindFirstChild("Remotes") and ReplicatedStorage.Remotes:FindFirstChild("GiverPressed"))
        local keycardProximityRange = 24
        for i = #state.cachedKeycards, 1, -1 do
            local obj = state.cachedKeycards[i]
            if not obj or (obj.Parent == nil and type(getnilinstances) ~= "function") then
                table.remove(state.cachedKeycards, i)
            else
                local kPos = getInstanceWorldPosition(obj)
                if kPos and (kPos - hrp.Position).Magnitude <= keycardProximityRange then
                    if remote and remote:IsA("RemoteEvent") then
                        pcall(function()
                            remote:FireServer(obj)
                        end)
                    end
                    if obj:IsDescendantOf(workspace) then
                        triggerInteract(obj)
                    end
                end
            end
        end
    end

    if char and hrp and hum and hum.Health > 0 then
        if state.fistAuraEnabled and now - state.lastFistAuraFire >= 0.08 then
            local remote = MeleeEvent or ReplicatedStorage:FindFirstChild("meleeEvent")
            if remote and remote:IsA("RemoteEvent") then
                local hitAny = false
                for _, plr in ipairs(Players:GetPlayers()) do
                    if plr ~= LocalPlayer and plr.Character then
                        local pHum = plr.Character:FindFirstChildOfClass("Humanoid")
                        local pHrp = plr.Character:FindFirstChild("HumanoidRootPart")
                        local sameTeam = LocalPlayer.Team and plr.Team and LocalPlayer.Team == plr.Team
                        if pHum and pHum.Health > 0 and pHrp and not sameTeam and (pHrp.Position - hrp.Position).Magnitude <= 16 then
                            favenAI:Try("FistAura:" .. plr.Name, function()
                                remote:FireServer(plr, 1, 1)
                            end, false, "fist_aura_err")
                            hitAny = true
                        end
                    end
                end
                if hitAny then
                    state.lastFistAuraFire = now
                end
            end
        end

        if state.arrestAuraEnabled then
            local hasCuffs, cuffTool = hasArrestTools(char)
            if not hasCuffs then
                state.arrestAuraEnabled = false
                pcall(function() arrestAuraToggle:Set(false) end)
                sendBadgeNotification("faven.lua", "You need to be on the Guard Team to use this!")
            else
                if cuffTool and cuffTool.Parent ~= char then
                    cuffTool.Parent = char
                end

                local closestArrestPlr = nil
                local bestArrestDist = 4

                for _, plr in ipairs(Players:GetPlayers()) do
                    if plr ~= LocalPlayer and isInmateOrCriminal(plr) and plr.Character then
                        local pHum = plr.Character:FindFirstChildOfClass("Humanoid")
                        local pHrp = plr.Character:FindFirstChild("HumanoidRootPart")
                        if pHum and pHum.Health > 0 and pHrp then
                            local dist = (pHrp.Position - hrp.Position).Magnitude
                            if dist <= bestArrestDist then
                                bestArrestDist = dist
                                closestArrestPlr = plr
                            end
                        end
                    end
                end

                if closestArrestPlr and now - state.lastArrestAuraInvoke >= 0.16 then
                    state.lastArrestAuraInvoke = now
                    equipArrestTool(char)
                    invokeArrestPlayerRemote(closestArrestPlr, 1)
                end
            end
        end
    end

    if state.wasUnderFistAura and not state.isExecutingTargetAction and not state.isGrabbingFood and state.activeMotionLockOwner == nil then
        state.wasUnderFistAura = false
        fixCharacterState()
    end

    if not state.playerConfigEnabled then
        resetTargetState(char)
        return
    end

    if not state.autoFistEnabled and not state.autoKillEnabled and not state.autoArrestEnabled then
        resetTargetState(char)
        return
    end

    if not state.selectedTargetPlayer or not state.selectedTargetPlayer.Parent or not state.selectedTargetPlayer.Character then
        resetTargetState(char)
        return
    end

    local targetChar = state.selectedTargetPlayer.Character
    local targetHum = targetChar and targetChar:FindFirstChildOfClass("Humanoid")
    local targetHrp = targetChar and targetChar:FindFirstChild("HumanoidRootPart")
    local targetTorso = targetChar and (targetChar:FindFirstChild("Torso") or targetChar:FindFirstChild("UpperTorso") or targetHrp)

    if not targetHum or not targetHrp or not targetTorso or targetHum.Health <= 0 then
        if state.autoResetEnabled and hum and hum.Health > 0 then
            hum.Health = 0
        end
        resetTargetState(char)
        return
    end

    if not char or not hrp or not hum or hum.Health <= 0 then return end

    if state.forcefieldCheckEnabled and targetChar:FindFirstChildOfClass("ForceField") then
        cancelActiveTween("activeJitterTween")
        if state.isExecutingTargetAction and state.originalPositionBeforeTarget then
            hrp.AssemblyLinearVelocity = Vector3.zero
            hrp.AssemblyAngularVelocity = Vector3.zero
            hrp.CFrame = state.originalPositionBeforeTarget + Vector3.new(0, 1.5, 0)
            state.isExecutingTargetAction = false
            state.originalPositionBeforeTarget = nil
            fixCharacterState()
        end
        return
    end

    if state.autoArrestEnabled then
        local hasCuffs = hasArrestTools(char)
        if not hasCuffs then
            state.autoArrestEnabled = false
            pcall(function() autoArrestToggle:Set(false) end)
            sendBadgeNotification("faven.lua", "You need to be on the Guard Team to use this!")
            resetTargetState(char)
            return
        end

        if not isInmateOrCriminal(state.selectedTargetPlayer) then
            state.autoArrestEnabled = false
            pcall(function() autoArrestToggle:Set(false) end)
            sendBadgeNotification("faven.lua", "You can only use this on Inmates/Criminals.")
            resetTargetState(char)
            return
        end
    end

    if not state.isExecutingTargetAction then
        state.originalPositionBeforeTarget = hrp.CFrame
        state.isExecutingTargetAction = true
        sendBadgeNotification("faven.lua", "Targeting player: " .. state.selectedTargetPlayer.Name)
    end

    hum.Sit = false
    hum:SetStateEnabled(Enum.HumanoidStateType.Seated, false)
    hum:SetStateEnabled(Enum.HumanoidStateType.Climbing, false)
    hum.PlatformStand = true
    hum.AutoRotate = false

    for _, part in ipairs(char:GetDescendants()) do
        if part:IsA("BasePart") then
            part.CanCollide = false
        end
    end

    if state.autoFistEnabled then
        state.wasUnderFistAura = true
        tweenJitterAroundTarget(hrp, targetHrp, now, 5, 10)
        hrp.AssemblyLinearVelocity = Vector3.zero
        hrp.AssemblyAngularVelocity = Vector3.zero

        if now - state.lastMeleeFire >= 0.08 then
            state.lastMeleeFire = now
            favenAI:Try("AutoFist:" .. state.selectedTargetPlayer.Name, function()
                local remote = MeleeEvent or ReplicatedStorage:FindFirstChild("meleeEvent")
                if not remote or not remote:IsA("RemoteEvent") then
                    error("meleeEvent RemoteEvent missing")
                end
                remote:FireServer(state.selectedTargetPlayer, 1, 1)
            end, false, "autofist_err")
        end
    elseif state.autoKillEnabled then
        tweenJitterAroundTarget(hrp, targetHrp, now, 5, 10)
        hrp.AssemblyLinearVelocity = Vector3.zero
        hrp.AssemblyAngularVelocity = Vector3.zero

        if not hasCombatGunAvailable() then
            getBestWeapon()
        end

        if now - state.lastAutoKillFire >= getTargetDelay() then
            state.lastAutoKillFire = now
            fireWeaponAtPart(char, targetTorso, true)
        end
    elseif state.autoArrestEnabled then
        state.wasUnderFistAura = true
        cancelActiveTween("activeJitterTween")
        local snapDir = (hrp.Position - targetHrp.Position)
        local flatDir = snapDir.Magnitude > 0.1 and snapDir.Unit or Vector3.new(0, 0, 1)
        hrp.CFrame = CFrame.new(targetHrp.Position + (flatDir * 2.2) + Vector3.new(0, 1.0, 0), targetHrp.Position)
        hrp.AssemblyLinearVelocity = Vector3.zero
        hrp.AssemblyAngularVelocity = Vector3.zero

        if now - state.lastInteractInvoke >= 0.18 then
            state.lastInteractInvoke = now
            taseTargetPlayer(char, state.selectedTargetPlayer, targetChar)
            task.wait(0.05)
            equipArrestTool(char)
            local okArrest, arrestRes = invokeArrestPlayerRemote(state.selectedTargetPlayer, 1)
            local arrestedTeam = state.selectedTargetPlayer.Team and state.selectedTargetPlayer.Team.Name:lower()
            if (okArrest and arrestRes == true) or (arrestedTeam ~= "inmates" and arrestedTeam ~= "inmate" and arrestedTeam ~= "criminals" and arrestedTeam ~= "criminal") then
                resetTargetState(char)
            end
        end
    end

    if targetHum.Health <= 0 then
        if state.autoResetEnabled then
            hum.Health = 0
        end
        resetTargetState(char)
    end
end))

local function getVehicleModelFromSeat(seat)
    if not seat then return nil end
    local carContainer = workspace:FindFirstChild("CarContainer")
    local cur = seat
    while cur and cur ~= workspace and (not carContainer or cur.Parent ~= carContainer) do
        cur = cur.Parent
    end
    if cur and cur:IsA("Model") then
        return cur
    end
    return seat:FindFirstAncestorOfClass("Model")
end

local function pivotVehicleAssembly(carModel, seat, targetCF)
    if carModel and carModel:IsA("Model") then
        pcall(function()
            carModel:PivotTo(targetCF)
        end)
    elseif seat and seat:IsA("BasePart") then
        seat.CFrame = targetCF
    end

    local rootPart = (carModel and carModel.PrimaryPart) or seat
    if rootPart and rootPart:IsA("BasePart") then
        rootPart.AssemblyLinearVelocity = Vector3.zero
        rootPart.AssemblyAngularVelocity = Vector3.zero
    end
    return rootPart
end

local spawnAndEnterCarRef = nil

local function acquireVehicleBySpawnerFlow(originPos)
    if type(spawnAndEnterCarRef) == "function" then
        local seated = spawnAndEnterCarRef()
        if seated then
            local char = LocalPlayer.Character
            local hum = char and char:FindFirstChildOfClass("Humanoid")
            local seat = hum and hum.SeatPart
            if seat and seat:IsA("VehicleSeat") then
                return getVehicleModelFromSeat(seat), seat
            end
        end
    end

    local carContainer = workspace:FindFirstChild("CarContainer")
    local bestSeat, bestDist = nil, math.huge
    local function scanContainer(container)
        if not container then return end
        for _, desc in ipairs(container:GetDescendants()) do
            if desc:IsA("VehicleSeat") and not desc.Occupant then
                local d = (desc.Position - originPos).Magnitude
                if d < bestDist then
                    bestDist = d
                    bestSeat = desc
                end
            end
        end
    end
    scanContainer(carContainer)
    if not bestSeat then scanContainer(workspace) end
    return bestSeat and getVehicleModelFromSeat(bestSeat) or nil, bestSeat
end

do
    local FLYING = false
    local vehicleflyspeed = 1
    local flyKeyDown, flyKeyUp

    local function getRoot(char)
        if char and char:FindFirstChildOfClass("Humanoid") then
            return char:FindFirstChildOfClass("Humanoid").RootPart
        else
            return nil
        end
    end

    local function sFLY(vfly)
        local plr = Players.LocalPlayer
        local char = plr.Character or plr.CharacterAdded:Wait()
        local humanoid = char:FindFirstChildOfClass("Humanoid")
        if not humanoid then
            repeat task.wait() until char:FindFirstChildOfClass("Humanoid")
            humanoid = char:FindFirstChildOfClass("Humanoid")
        end

        if flyKeyDown or flyKeyUp then
            flyKeyDown:Disconnect()
            flyKeyUp:Disconnect()
        end

        local T = getRoot(char)
        if not T then return end
        local CONTROL = {F = 0, B = 0, L = 0, R = 0, Q = 0, E = 0}
        local lCONTROL = {F = 0, B = 0, L = 0, R = 0, Q = 0, E = 0}
        local SPEED = 0

        local function FLY()
            FLYING = true
            local BG = Instance.new('BodyGyro')
            local BV = Instance.new('BodyVelocity')
            BG.P = 9e4
            BG.Parent = T
            BV.Parent = T
            BG.MaxTorque = Vector3.new(9e9, 9e9, 9e9)
            BG.CFrame = T.CFrame
            BV.Velocity = Vector3.new(0, 0, 0)
            BV.MaxForce = Vector3.new(9e9, 9e9, 9e9)

            pcall(function()
                local cam = workspace.CurrentCamera
                if humanoid then
                    cam.CameraSubject = humanoid
                end
            end)

            task.spawn(function()
                repeat task.wait()
                    local camera = workspace.CurrentCamera
                    if not vfly and humanoid then
                        humanoid.PlatformStand = true
                    end

                    local hasInput = ((CONTROL.L + CONTROL.R) ~= 0) or ((CONTROL.F + CONTROL.B) ~= 0) or ((CONTROL.Q + CONTROL.E) ~= 0)
                    if hasInput then
                        SPEED = 50 * vehicleflyspeed
                    else
                        SPEED = 0
                    end

                    if hasInput then
                        BV.Velocity = (((camera.CFrame.LookVector * (CONTROL.F + CONTROL.B)) +
                                      ((camera.CFrame * CFrame.new(CONTROL.L + CONTROL.R, 0, 0).p) - camera.CFrame.p)) * SPEED) +
                                      (Vector3.new(0, 1, 0) * (CONTROL.Q + CONTROL.E) * SPEED)
                        lCONTROL = {F = CONTROL.F, B = CONTROL.B, L = CONTROL.L, R = CONTROL.R, Q = CONTROL.Q, E = CONTROL.E}
                    elseif SPEED ~= 0 then
                        BV.Velocity = (((camera.CFrame.LookVector * (lCONTROL.F + lCONTROL.B)) +
                                      ((camera.CFrame * CFrame.new(lCONTROL.L + lCONTROL.R, 0, 0).p) - camera.CFrame.p)) * SPEED) +
                                      (Vector3.new(0, 1, 0) * (lCONTROL.Q + lCONTROL.E) * SPEED)
                    else
                        BV.Velocity = Vector3.new(0, 0, 0)
                    end
                    BG.CFrame = camera.CFrame
                until not FLYING
                CONTROL = {F = 0, B = 0, L = 0, R = 0, Q = 0, E = 0}
                lCONTROL = {F = 0, B = 0, L = 0, R = 0, Q = 0, E = 0}
                SPEED = 0
                BG:Destroy()
                BV:Destroy()

                if humanoid then humanoid.PlatformStand = false end
            end)
        end

        flyKeyDown = UserInputService.InputBegan:Connect(function(input, processed)
            if processed then return end
            if input.KeyCode == Enum.KeyCode.W then
                CONTROL.F = 1
            elseif input.KeyCode == Enum.KeyCode.S then
                CONTROL.B = -1
            elseif input.KeyCode == Enum.KeyCode.A then
                CONTROL.L = -1
            elseif input.KeyCode == Enum.KeyCode.D then
                CONTROL.R = 1
            elseif input.KeyCode == Enum.KeyCode.Q then
                CONTROL.Q = -1
            elseif input.KeyCode == Enum.KeyCode.E then
                CONTROL.E = 1
            end
        end)

        flyKeyUp = UserInputService.InputEnded:Connect(function(input, processed)
            if processed then return end
            if input.KeyCode == Enum.KeyCode.W then
                CONTROL.F = 0
            elseif input.KeyCode == Enum.KeyCode.S then
                CONTROL.B = 0
            elseif input.KeyCode == Enum.KeyCode.A then
                CONTROL.L = 0
            elseif input.KeyCode == Enum.KeyCode.D then
                CONTROL.R = 0
            elseif input.KeyCode == Enum.KeyCode.Q then
                CONTROL.Q = 0
            elseif input.KeyCode == Enum.KeyCode.E then
                CONTROL.E = 0
            end
        end)
        FLY()
    end

    local function NOFLY()
        FLYING = false
        if flyKeyDown then
            flyKeyDown:Disconnect()
            flyKeyDown = nil
        end
        if flyKeyUp then
            flyKeyUp:Disconnect()
            flyKeyUp = nil
        end
        if LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass('Humanoid') then
            LocalPlayer.Character:FindFirstChildOfClass('Humanoid').PlatformStand = false
        end
    end

    onCleanup(NOFLY)

    vehicleChannel:Toggle("Vehicle Fly", false, function(bool)
        if bool then
            NOFLY()
            task.wait()
            sFLY(true)
        else
            NOFLY()
        end
    end, "pl.vehicle_fly")

    vehicleChannel:Seperator()

    vehicleChannel:Toggle("Character Fly", false, function(bool)
        if bool then
            NOFLY()
            task.wait()
            sFLY(false)
        else
            NOFLY()
        end
    end, "pl.character_fly")

    vehicleChannel:Seperator()

    vehicleChannel:Slider("Vehicle Speed", 1, 18, 1, function(value)
        vehicleflyspeed = value
    end, "pl.vehicle_speed")

    vehicleChannel:Seperator()

    local vehicleFloatEnabled = false
    local floatPlatform = nil
    local floatDeckY = nil
    local cachedFloatSeat = nil
    local cachedFloatCar = nil
    local lastFloatScan = 0

    onCleanup(function()
        vehicleFloatEnabled = false
        floatDeckY = nil
        cachedFloatSeat = nil
        cachedFloatCar = nil
        if floatPlatform then
            floatPlatform:Destroy()
            floatPlatform = nil
        end
    end)

    vehicleChannel:Toggle("Vehicle Float", false, function(stateVal)
        vehicleFloatEnabled = stateVal
        cachedFloatSeat = nil
        cachedFloatCar = nil
        if not stateVal then
            floatDeckY = nil
            if floatPlatform then
                floatPlatform:Destroy()
                floatPlatform = nil
            end
        end
    end, "pl.vehicle_float")

    trackConn(UserInputService.InputBegan:Connect(function(input, processed)
        if processed then return end
        if vehicleFloatEnabled and floatDeckY then
            if input.KeyCode == Enum.KeyCode.Q then
                floatDeckY += 3
            elseif input.KeyCode == Enum.KeyCode.E then
                floatDeckY -= 3
            end
        end
    end))

    trackConn(RunService.Heartbeat:Connect(function()
        if not vehicleFloatEnabled then
            return
        end

        local char = LocalPlayer.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if not hrp or not hum then return end

        local now = tick()
        local seat = hum.SeatPart
        if seat and not seat:IsA("VehicleSeat") then
            seat = nil
        end

        if not seat and now - lastFloatScan >= 0.5 then
            lastFloatScan = now
            if cachedFloatSeat and cachedFloatSeat.Parent and cachedFloatSeat.Occupant == hum then
                seat = cachedFloatSeat
            else
                local carContainer = workspace:FindFirstChild("CarContainer")
                local pool = carContainer and carContainer:GetChildren() or workspace:GetChildren()
                for _, obj in ipairs(pool) do
                    local s = obj:IsA("VehicleSeat") and obj or obj:FindFirstChildWhichIsA("VehicleSeat", true)
                    if s and s.Occupant == hum then
                        seat = s
                        break
                    end
                end
            end
        elseif seat then
            cachedFloatSeat = seat
        end

        local supportCenter = seat and seat.Position or hrp.Position
        local supportBottomY = supportCenter.Y - (seat and 2.1 or 3.0)

        if seat then
            if not cachedFloatCar or not cachedFloatCar.Parent or not seat:IsDescendantOf(cachedFloatCar) then
                cachedFloatCar = getVehicleModelFromSeat(seat)
            end
            if cachedFloatCar and cachedFloatCar:IsA("Model") then
                local cf, size = cachedFloatCar:GetBoundingBox()
                supportCenter = cf.Position
                supportBottomY = cf.Position.Y - (size.Y * 0.5)
            end
        end

        if not floatDeckY then
            floatDeckY = supportBottomY + 1.8
        end

        if not floatPlatform or not floatPlatform.Parent then
            floatPlatform = Instance.new("Part")
            floatPlatform.Name = "FavenVehicleFloatPart"
            floatPlatform.Size = Vector3.new(72, 1.5, 72)
            floatPlatform.Transparency = 0.65
            floatPlatform.Material = Enum.Material.SmoothPlastic
            floatPlatform.Anchored = true
            floatPlatform.CanCollide = true
            floatPlatform.Parent = workspace
        end

        floatPlatform.CFrame = CFrame.new(supportCenter.X, floatDeckY - 0.75, supportCenter.Z)
    end))

    vehicleChannel:Seperator()

    vehicleChannel:Button("Grab Vehicle", function()
        task.spawn(function()
            local char = LocalPlayer.Character
            local hrp = char and char:FindFirstChild("HumanoidRootPart")
            local hum = char and char:FindFirstChildOfClass("Humanoid")
            if not char or not hrp or not hum then
                favenAI:Log("WARN", "Grab Vehicle skipped: Character missing.", true, "grab_veh_no_char")
                return
            end

            local savedCF = hrp.CFrame
            state.activeMotionLockOwner = "grab_vehicle"

            local carModel, seat = acquireVehicleBySpawnerFlow(savedCF.Position)
            if not seat then
                state.activeMotionLockOwner = nil
                fixCharacterState()
                favenAI:Log("WARN", "No vehicle could be spawned or grabbed.", true, "grab_veh_none")
                return
            end

            local dropCF = CFrame.new(savedCF.Position + (savedCF.LookVector * 8) + Vector3.new(0, 3.0, 0), savedCF.Position + Vector3.new(0, 3.0, 0))
            pivotVehicleAssembly(carModel, seat, dropCF)

            if hum then hum.Sit = false end
            task.wait(0.05)
            hrp.CFrame = savedCF + Vector3.new(0, 2.0, 0)
            state.activeMotionLockOwner = nil
            fixCharacterState()

            favenAI:Log("INFO", "Vehicle spawned, seated, and brought to your previous position.", true, "grab_veh_ok")
        end)
    end)
end

do
    local flingTargetPlayer = nil
    local flingToggleEnabled = false
    local flingLaunching = false
    local flingPredictionScale = 0.08
    local flingConn = nil
    local flingExitConn = nil
    local flingDiedConn = nil
    local savedFlingCFrame = nil

    local function getPartOrModelPosition(obj)
        if not obj then return nil end
        if obj:IsA("BasePart") then
            return obj.Position
        elseif obj:IsA("Model") then
            if obj.PrimaryPart then
                return obj.PrimaryPart.Position
            end
            local part = obj:FindFirstChildWhichIsA("BasePart", true)
            return part and part.Position or nil
        end
        return nil
    end

    local function getKnownCarSpawners()
        local buttonsFolder = workspace:FindFirstChild("Prison_ITEMS") and workspace.Prison_ITEMS:FindFirstChild("buttons")
        if not buttonsFolder then return {} end

        local children = buttonsFolder:GetChildren()
        local candidates = {}

        local function addSlot(idx)
            local entry = children[idx]
            if entry then
                local spawner = entry:FindFirstChild("Car Spawner") or (entry.Name == "Car Spawner" and entry or nil)
                if spawner then
                    table.insert(candidates, spawner)
                end
            end
        end

        addSlot(4)
        addSlot(5)
        addSlot(8)
        addSlot(7)

        local namedEntry = buttonsFolder:FindFirstChild("Car Spawner")
        if namedEntry then
            local nested = namedEntry:FindFirstChild("Car Spawner")
            if nested then
                table.insert(candidates, nested)
            end
        end

        for _, desc in ipairs(buttonsFolder:GetDescendants()) do
            if desc.Name == "Car Spawner" and not table.find(candidates, desc) then
                table.insert(candidates, desc)
            end
        end

        return candidates
    end

    local function getClosestCarSpawner(fromPos)
        local bestItem = nil
        local bestPos = nil
        local bestDist = math.huge

        for _, spawner in ipairs(getKnownCarSpawners()) do
            local pos = getPartOrModelPosition(spawner)
            if pos then
                local dist = (pos - fromPos).Magnitude
                if dist < bestDist then
                    bestDist = dist
                    bestItem = spawner
                    bestPos = pos
                end
            end
        end

        return bestItem, bestPos
    end

    local function findAvailableVehicleSeat(nearPos, maxDist)
        local bestSeat = nil
        local bestDist = maxDist or 60
        local carContainer = workspace:FindFirstChild("CarContainer")

        if carContainer then
            for _, car in ipairs(carContainer:GetChildren()) do
                local s = car:FindFirstChildWhichIsA("VehicleSeat", true)
                if s and not s.Occupant then
                    local d = (s.Position - nearPos).Magnitude
                    if d < bestDist then
                        bestDist = d
                        bestSeat = s
                    end
                end
            end
        end

        if not bestSeat then
            for _, v in ipairs(workspace:GetDescendants()) do
                if v:IsA("VehicleSeat") and not v.Occupant then
                    local d = (v.Position - nearPos).Magnitude
                    if d < bestDist then
                        bestDist = d
                        bestSeat = v
                    end
                end
            end
        end

        return bestSeat
    end

    local function triggerSpawnerFallback(spawner)
        if not spawner then return false end
        for _, desc in ipairs(spawner:GetDescendants()) do
            if desc:IsA("ProximityPrompt") and type(fireproximityprompt) == "function" then
                pcall(fireproximityprompt, desc)
                return true
            elseif desc:IsA("ClickDetector") and type(fireclickdetector) == "function" then
                pcall(fireclickdetector, desc)
                return true
            end
        end
        return false
    end

    local function waitForSpawnedSeat(nearPos, timeout)
        local deadline = tick() + (timeout or 4.0)
        while tick() < deadline do
            local seat = findAvailableVehicleSeat(nearPos, 75)
            if seat and seat.Parent then
                return seat
            end
            task.wait(0.15)
        end
        return nil
    end

    local function sitInSeat(hum, root, seat)
        if not hum or not root or not seat then return false end
        hum.Sit = false
        hum.PlatformStand = false
        root.CFrame = seat.CFrame + Vector3.new(0, 2.2, 0)
        task.wait(0.05)
        pcall(function()
            seat:Sit(hum)
        end)
        for _ = 1, 10 do
            if hum.SeatPart == seat or seat.Occupant == hum then
                return true
            end
            task.wait(0.05)
        end
        return hum.SeatPart ~= nil
    end

    local function spawnAndEnterCar()
        local char = LocalPlayer.Character
        local root = char and char:FindFirstChild("HumanoidRootPart")
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if not char or not root or not hum then return false end

        local existingSeat = findAvailableVehicleSeat(root.Position, 50)
        if existingSeat and sitInSeat(hum, root, existingSeat) then
            return true
        end

        local spawner, spawnerPos = getClosestCarSpawner(root.Position)
        if not spawner or not spawnerPos then
            favenAI:Log("WARN", "No Car Spawner found in Prison_ITEMS.buttons.", true, "no_spawner")
            return false
        end

        local dir = (root.Position - spawnerPos)
        local flatDir = Vector3.new(dir.X, 0, dir.Z)
        if flatDir.Magnitude < 0.1 then
            flatDir = Vector3.new(0, 0, 1)
        else
            flatDir = flatDir.Unit
        end

        local standPos = spawnerPos + (flatDir * 4.5) + Vector3.new(0, 2, 0)
        root.CFrame = CFrame.new(standPos, spawnerPos)
        task.wait(0.15)

        local ok, result = pcall(function()
            local remotes = ReplicatedStorage:FindFirstChild("Remotes")
            local interact = InteractWithItem or (remotes and remotes:FindFirstChild("InteractWithItem"))
            if not interact then
                error("InteractWithItem remote missing")
            end
            return table.pack(interact:InvokeServer(spawner))
        end)

        if not ok then
            triggerSpawnerFallback(spawner)
        elseif result and result[1] == "Wait for the cooldown" then
            favenAI:Log("WARN", "Car spawner is on cooldown.", true, "spawner_cd")
        end

        local seat = waitForSpawnedSeat(root.Position, 4.0)
        if not seat then
            triggerSpawnerFallback(spawner)
            seat = waitForSpawnedSeat(root.Position, 2.0)
        end

        if seat then
            return sitInSeat(hum, root, seat)
        end

        return false
    end

    spawnAndEnterCarRef = spawnAndEnterCar

    local function getSeatedVehicleModelAndRoot(char)
        if not char then return nil, nil end
        local hum = char:FindFirstChildOfClass("Humanoid")
        local seat = hum and hum.SeatPart

        if not seat then
            for _, v in ipairs(workspace:GetDescendants()) do
                if v:IsA("VehicleSeat") and v.Occupant == hum then
                    seat = v
                    break
                end
            end
        end

        if not seat then
            return nil, char:FindFirstChild("HumanoidRootPart")
        end

        local car = getVehicleModelFromSeat(seat)
        if car and car:IsA("Model") then
            local root = car.PrimaryPart or seat.AssemblyRootPart or seat
            return car, root
        end

        return nil, seat.AssemblyRootPart or seat
    end

    local function setCharNoCollide(char, enabled)
        if char then
            for _, part in ipairs(char:GetDescendants()) do
                if part:IsA("BasePart") then
                    part.CanCollide = not enabled
                end
            end
        end
    end

    local function clearFlingForces(rootObj)
        if not rootObj then return end
        for _, child in ipairs(rootObj:GetChildren()) do
            if child.Name == "FavenSpinForce" then
                child:Destroy()
            end
        end
    end

    local function stopFlingLoop(restorePos)
        flingToggleEnabled = false
        flingLaunching = false

        if flingConn then
            flingConn:Disconnect()
            flingConn = nil
        end
        if flingExitConn then
            flingExitConn:Disconnect()
            flingExitConn = nil
        end
        if flingDiedConn then
            flingDiedConn:Disconnect()
            flingDiedConn = nil
        end

        local char = LocalPlayer.Character
        local root = char and char:FindFirstChild("HumanoidRootPart")
        local hum = char and char:FindFirstChildOfClass("Humanoid")

        if char then
            for _, part in ipairs(char:GetDescendants()) do
                if part:IsA("BasePart") then
                    part.CanCollide = true
                    clearFlingForces(part)
                end
            end
        end

        local carContainer = workspace:FindFirstChild("CarContainer")
        if carContainer then
            for _, car in ipairs(carContainer:GetChildren()) do
                for _, part in ipairs(car:GetDescendants()) do
                    if part:IsA("BasePart") then
                        clearFlingForces(part)
                        part.AssemblyAngularVelocity = Vector3.zero
                    end
                end
            end
        end

        if hum then
            hum.PlatformStand = false
            hum:SetStateEnabled(Enum.HumanoidStateType.Seated, true)
            hum:SetStateEnabled(Enum.HumanoidStateType.Climbing, true)
            hum.AutoRotate = true
        end

        if restorePos and savedFlingCFrame and root then
            pcall(function()
                if hum then hum.Sit = false end
                task.wait(0.05)
                root.CFrame = savedFlingCFrame + Vector3.new(0, 2, 0)
                root.AssemblyLinearVelocity = Vector3.zero
                root.AssemblyAngularVelocity = Vector3.zero
            end)
        end

        savedFlingCFrame = nil
    end

    onCleanup(function()
        stopFlingLoop(false)
    end)

    local function moveVehicleToPosition(carModel, strikePart, targetCF)
        if carModel and carModel:IsA("Model") then
            pcall(function()
                carModel:PivotTo(targetCF)
            end)
        elseif strikePart and strikePart:IsA("BasePart") then
            strikePart.CFrame = targetCF
        end
    end

    local function isTargetCaughtInVehicle(carModel, strikePart, targetChar, targetRoot)
        if not targetChar or not targetRoot then return false end
        local tHum = targetChar:FindFirstChildOfClass("Humanoid")
        if tHum and tHum.SeatPart then
            if carModel and tHum.SeatPart:IsDescendantOf(carModel) then
                return true
            end
        end
        local refPos = strikePart and strikePart.Position or (carModel and carModel:GetPivot().Position)
        return refPos and (targetRoot.Position - refPos).Magnitude <= 9.5
    end

    local function detachAndLaunchCarOnly(strikePart, hum, root, returnCF)
        if returnCF and root then
            if hum then
                hum.Sit = false
                hum:ChangeState(Enum.HumanoidStateType.GettingUp)
            end
            task.wait(0.04)
            root.CFrame = returnCF + Vector3.new(0, 2, 0)
            root.AssemblyLinearVelocity = Vector3.zero
            root.AssemblyAngularVelocity = Vector3.zero
        end

        if strikePart then
            local flatLook = Vector3.new(strikePart.CFrame.LookVector.X, 0, strikePart.CFrame.LookVector.Z)
            flatLook = flatLook.Magnitude > 0.05 and flatLook.Unit or Vector3.new(0, 0, -1)
            strikePart.AssemblyLinearVelocity = flatLook * 360
            strikePart.AssemblyAngularVelocity = Vector3.zero
        end
    end

    local function applyDirectedVehicleRam(carModel, strikePart, curHum, curRoot, targetRoot, predictionScale)
        if not strikePart or not targetRoot or flingLaunching then return end

        if isTargetCaughtInVehicle(carModel, strikePart, flingTargetPlayer and flingTargetPlayer.Character, targetRoot) then
            flingLaunching = true
            local returnCF = savedFlingCFrame
            task.spawn(function()
                detachAndLaunchCarOnly(strikePart, curHum, curRoot, returnCF)
                task.wait(0.15)
                flingLaunching = false
                if flingToggleEnabled then
                    stopFlingLoop(false)
                end
            end)
            return
        end

        local predictedPos = targetRoot.Position + (targetRoot.AssemblyLinearVelocity * (predictionScale or 0.08))
        local delta = Vector3.new(predictedPos.X - strikePart.Position.X, (predictedPos.Y + 0.6) - strikePart.Position.Y, predictedPos.Z - strikePart.Position.Z)
        local dist = delta.Magnitude
        local dir = dist > 0.05 and delta.Unit or Vector3.new(0, 0, -1)

        local flatDir = Vector3.new(dir.X, 0, dir.Z)
        if flatDir.Magnitude < 0.05 then
            flatDir = Vector3.new(0, 0, -1)
        else
            flatDir = flatDir.Unit
        end

        local pullPos = Vector3.new(predictedPos.X, strikePart.Position.Y, predictedPos.Z) - (flatDir * 1.2)
        moveVehicleToPosition(carModel, strikePart, CFrame.lookAt(pullPos, Vector3.new(predictedPos.X, strikePart.Position.Y, predictedPos.Z)))

        local speed = math.clamp(dist * 26, 170, 290)
        strikePart.AssemblyLinearVelocity = Vector3.new(dir.X * speed, 0, dir.Z * speed)
        strikePart.AssemblyAngularVelocity = Vector3.zero
    end

    local function startFlingLoop()
        stopFlingLoop(false)
        flingToggleEnabled = true

        if not flingTargetPlayer or not flingTargetPlayer.Parent then
            flingToggleEnabled = false
            favenAI:Log("WARN", "Select a target player in Fling first.", true, "fling_no_plr")
            return
        end

        local char = LocalPlayer.Character
        local root = char and char:FindFirstChild("HumanoidRootPart")
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if not char or not root or not hum or hum.Health <= 0 then
            flingToggleEnabled = false
            return
        end

        savedFlingCFrame = root.CFrame
        favenAI:Log("INFO", "Spawning car & flinging " .. flingTargetPlayer.Name, true, "fling_start")

        task.spawn(function()
            if not hum.SeatPart then
                local seated = spawnAndEnterCar()
                if not seated or not flingToggleEnabled then
                    if flingToggleEnabled then
                        favenAI:Log("WARN", "Could not enter a vehicle seat; Fling cancelled.", true, "fling_no_seat")
                    end
                    stopFlingLoop(true)
                    return
                end
            end

            task.wait(0.1)
            if not flingToggleEnabled then return end

            flingExitConn = hum:GetPropertyChangedSignal("SeatPart"):Connect(function()
                if flingToggleEnabled and not flingLaunching and not hum.SeatPart then
                    stopFlingLoop(true)
                end
            end)

            flingDiedConn = hum.Died:Connect(function()
                if flingToggleEnabled then
                    stopFlingLoop(false)
                end
            end)

            flingConn = RunService.Heartbeat:Connect(function()
                if not flingToggleEnabled then
                    stopFlingLoop(true)
                    return
                end

                if not flingTargetPlayer or not flingTargetPlayer.Parent or not Players:FindFirstChild(flingTargetPlayer.Name) then
                    stopFlingLoop(true)
                    favenAI:Log("INFO", "Target left; Fling stopped.", true, "fling_left")
                    return
                end

                local curChar = LocalPlayer.Character
                local curRoot = curChar and curChar:FindFirstChild("HumanoidRootPart")
                local curHum = curChar and curChar:FindFirstChildOfClass("Humanoid")
                if not curChar or not curRoot or not curHum or curHum.Health <= 0 then
                    stopFlingLoop(false)
                    return
                end

                if curRoot.Position.Y < -40 then
                    stopFlingLoop(true)
                    return
                end

                local tChar = flingTargetPlayer.Character
                local tRoot = tChar and tChar:FindFirstChild("HumanoidRootPart")
                local tHum = tChar and tChar:FindFirstChildOfClass("Humanoid")
                if not tChar or not tRoot or (tHum and tHum.Health <= 0) then
                    return
                end

                local carModel, strikePart = getSeatedVehicleModelAndRoot(curChar)
                if not strikePart then return end

                if not curHum.SeatPart and not flingLaunching and strikePart:IsA("VehicleSeat") and not strikePart.Occupant then
                    pcall(function() strikePart:Sit(curHum) end)
                end

                setCharNoCollide(curChar, true)
                applyDirectedVehicleRam(carModel, strikePart, curHum, curRoot, tRoot, flingPredictionScale)
            end)
        end)
    end

    flingChan:Textbox("Fling Target", "Enter PlayerName", true, function(text)
        local matched = findPlayerByNameOrDisplay(text)
        if matched then
            flingTargetPlayer = matched
            sendBadgeNotification("faven.lua", string.format("Fling target: %s (@%s)", matched.DisplayName, matched.Name))
        else
            flingTargetPlayer = nil
            sendBadgeNotification("faven.lua", "Player not found: " .. tostring(text))
        end
    end, "pl.fling_target")

    flingChan:Seperator()

    flingChan:Toggle("Hunt & Fling Target", false, function(stateVal)
        flingToggleEnabled = stateVal
        if stateVal then
            startFlingLoop()
        else
            stopFlingLoop(true)
        end
    end, "pl.hunt_fling")

    flingChan:Seperator()

    flingChan:Button("Reset Character", function()
        flingToggleEnabled = false
        stopFlingLoop(false)
        local char = LocalPlayer.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if hum then
            hum.Health = 0
        end
    end)

    flingChan:Seperator()

    flingChan:Button("Throw Vehicle", function()
        task.spawn(function()
            local targetPlr = flingTargetPlayer
            if not targetPlr or not targetPlr.Parent or not Players:FindFirstChild(targetPlr.Name) then
                favenAI:Log("WARN", "Select a valid Fling Target first.", true, "throw_veh_no_target")
                return
            end

            local tChar = targetPlr.Character
            local tRoot = tChar and tChar:FindFirstChild("HumanoidRootPart")
            local char = LocalPlayer.Character
            local hrp = char and char:FindFirstChild("HumanoidRootPart")
            local hum = char and char:FindFirstChildOfClass("Humanoid")
            if not tRoot or not char or not hrp or not hum then
                return
            end

            local savedCF = hrp.CFrame
            state.activeMotionLockOwner = "throw_vehicle"

            local carModel, seat = acquireVehicleBySpawnerFlow(savedCF.Position)
            if not seat then
                state.activeMotionLockOwner = nil
                fixCharacterState()
                favenAI:Log("WARN", "No vehicle could be spawned or grabbed to throw.", true, "throw_veh_no_car")
                return
            end

            local predictedPos = tRoot.Position + (tRoot.AssemblyLinearVelocity * 0.14)
            local dir = (predictedPos - savedCF.Position)
            local flatDir = Vector3.new(dir.X, 0, dir.Z)
            flatDir = flatDir.Magnitude > 0.1 and flatDir.Unit or Vector3.new(0, 0, -1)

            local launchOrigin = predictedPos - (flatDir * 16) + Vector3.new(0, 2.0, 0)
            local strikePart = pivotVehicleAssembly(carModel, seat, CFrame.lookAt(launchOrigin, predictedPos + Vector3.new(0, 1.0, 0)))

            if strikePart and strikePart:IsA("BasePart") then
                strikePart.AssemblyLinearVelocity = (flatDir * 440) + Vector3.new(0, 20, 0)
                strikePart.AssemblyAngularVelocity = Vector3.zero
            end

            task.wait(0.1)
            if hum then hum.Sit = false end
            task.wait(0.05)
            if LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart") then
                LocalPlayer.Character.HumanoidRootPart.CFrame = savedCF + Vector3.new(0, 2.0, 0)
            end
            state.activeMotionLockOwner = nil
            fixCharacterState()
        end)
    end)

    trackConn(Players.PlayerRemoving:Connect(function(plr)
        if flingTargetPlayer == plr then
            flingTargetPlayer = nil
            if flingToggleEnabled then
                flingToggleEnabled = false
                stopFlingLoop(true)
                favenAI:Log("INFO", "Target left the game; Fling stopped.", true, "fling_rem")
            end
        end
    end))
end

do
    local teleportList = {
        ["Town Store"] = CFrame.new(438, 12, 1167),
        ["Secret Highway Room"] = CFrame.new(-36, 11, 1290),
        ["Cells"] = CFrame.new(919, 100, 2448),
        ["Guard Room"] = CFrame.new(817, 101, 2229),
        ["Waiting Room"] = CFrame.new(703, 100, 2247),
        ["Waiting Room 2"] = CFrame.new(766, 100, 2236),
        ["Cafeteria"] = CFrame.new(900, 100, 2261),
        ["Cafeteria Inside"] = CFrame.new(906, 100, 2232),
        ["Yard"] = CFrame.new(803, 98, 2544),
        ["Yard Tower"] = CFrame.new(831, 126, 2598),
        ["Roof"] = CFrame.new(920, 132, 2232),
        ["Crim Base"] = CFrame.new(-943, 94, 2056),
        ["Secret Room"] = CFrame.new(680, 100, 2330),
        ["Sniper Tower"] = CFrame.new(-297, 114, 2023),
        ["Sewer"] = CFrame.new(917, 79, 2109),
        ["Sewer 2"] = CFrame.new(917, 79, 2431),
        ["Neutral Spawn"] = CFrame.new(868, 40, 2342)
    }

    local teleportOptions = {
        "Town Store",
        "Secret Highway Room",
        "Cells",
        "Guard Room",
        "Waiting Room",
        "Waiting Room 2",
        "Cafeteria",
        "Cafeteria Inside",
        "Yard",
        "Yard Tower",
        "Roof",
        "Crim Base",
        "Secret Room",
        "Sniper Tower",
        "Sewer",
        "Sewer 2",
        "Neutral Spawn"
    }

    local selectedTeleportLocation = teleportOptions[1]
    local globalTeleportMethod = "CFrame"
    local isCoolingDown = false
    local coolDownTimer = 0
    local customSpawnCF = nil

    trackConn(LocalPlayer.CharacterAdded:Connect(function(char)
        if not customSpawnCF then return end
        task.wait(0.5)
        local hrp = char:WaitForChild("HumanoidRootPart", 5)
        if hrp then
            hrp.CFrame = customSpawnCF + Vector3.new(0, 3, 0)
        end
    end))

    local function executeTeleport(cf)
        if not cf or isCoolingDown then return end

        local char = LocalPlayer.Character
        if not char then return end

        local hrp = char:FindFirstChild("HumanoidRootPart")
        if not hrp then return end

        local hum = char:FindFirstChildOfClass("Humanoid")
        state.activeMotionLockOwner = "teleport"
        if hum then
            hum.Sit = false
            hum:SetStateEnabled(Enum.HumanoidStateType.Seated, false)
            hum:SetStateEnabled(Enum.HumanoidStateType.Climbing, false)
            hum.PlatformStand = true
            hum.AutoRotate = false
        end

        if globalTeleportMethod == "CFrame" then
            hrp.CFrame = cf + Vector3.new(0, 3, 0)
        elseif globalTeleportMethod == "Tween" then
            favenAI:Try("TeleportTween", function()
                local tweenInfo = TweenInfo.new(0.06, Enum.EasingStyle.Quad, Enum.EasingStyle.Out)
                local tweenTo = playCleanTween("activeMoveTween", hrp, tweenInfo, { CFrame = cf + Vector3.new(0, 3, 0) })
                if tweenTo then tweenTo.Completed:Wait() end
            end, false, "tp_tween_err")
        end

        state.activeMotionLockOwner = nil
        fixCharacterState()

        isCoolingDown = true
        coolDownTimer = 3

        task.spawn(function()
            while coolDownTimer > 0 do
                task.wait(1)
                coolDownTimer -= 1
            end
            isCoolingDown = false
        end)
    end

    local tpDropdown = tpChannel:Dropdown("Select Location", teleportOptions, function(choice)
        selectedTeleportLocation = choice
    end, "pl.tp_location")

    tpChannel:Seperator()

    tpChannel:Button("Teleport to Location", function()
        if selectedTeleportLocation and teleportList[selectedTeleportLocation] then
            executeTeleport(teleportList[selectedTeleportLocation])
        end
    end)

    tpChannel:Seperator()

    tpChannel:Button("Method: CFrame (Instant)", function()
        globalTeleportMethod = "CFrame"
        favenAI:Log("INFO", "Teleport Method set to CFrame", true, "tp_method_cf")
    end)

    tpChannel:Seperator()

    tpChannel:Button("Method: Tween (Smooth)", function()
        globalTeleportMethod = "Tween"
        favenAI:Log("INFO", "Teleport Method set to Tween", true, "tp_method_tw")
    end)

    tpChannel:Seperator()

    tpChannel:Button("Set Spawn Point", function()
        local char = LocalPlayer.Character
        if char and char:FindFirstChild("HumanoidRootPart") then
            customSpawnCF = char.HumanoidRootPart.CFrame
            favenAI:Log("INFO", "Custom spawn point saved", true, "spawn_saved")
        end
    end)

    tpChannel:Seperator()

    tpChannel:Button("Add Custom CFrame Point", function()
        local char = LocalPlayer.Character
        if not char then return end

        local hrp = char:FindFirstChild("HumanoidRootPart")
        if not hrp then return end

        local name = "Custom_" .. tostring(math.random(1000, 9999))
        teleportList[name] = hrp.CFrame
        table.insert(teleportOptions, name)
        selectedTeleportLocation = name

        pcall(function()
            tpDropdown:Add(name)
        end)

        favenAI:Log("INFO", "Added custom location: " .. name, true, "custom_tp_" .. name)
    end)
end

do
    local weaponLocations = {
        ["MP5 Guards"] = Vector3.new(813, 97, 2229),
        ["Remington 870 Guards"] = Vector3.new(820, 97, 2229),
        ["M4A1 Guards"] = Vector3.new(847, 97, 2229),
        ["M700 Guards"] = Vector3.new(835, 97, 2229),
        ["Remington 870 Crims"] = Vector3.new(-938, 91, 2039),
        ["AK-47 Crims"] = Vector3.new(-931, 91, 2039),
        ["M700 Crims"] = Vector3.new(-920, 91, 2036),
        ["FAL Crims"] = Vector3.new(-902, 91, 2047)
    }

    local weaponNames = {}
    for name in pairs(weaponLocations) do
        table.insert(weaponNames, name)
    end

    weaponTeleportsChan:Dropdown(
        "Pick A Weapon",
        weaponNames,
        function(choice)
            state.selectedWeapon = choice
        end,
        "pl.pick_weapon"
    )

    weaponTeleportsChan:Seperator()

    local function waitForAliveCharacter()
        while state.autoGrabWeaponsEnabled do
            local char = LocalPlayer.Character
            local hrp = char and char:FindFirstChild("HumanoidRootPart")
            local hum = char and char:FindFirstChildOfClass("Humanoid")
            if char and hrp and hum and hum.Health > 0 then
                return char, hrp, hum
            end
            task.wait(0.2)
        end
        return nil, nil, nil
    end

    local function grabGunAndReturnNow(hrp, hum, targetPos, returnCF)
        if not hrp or not hum or hum.Health <= 0 then return false end

        state.activeMotionLockOwner = "grab_gun_loop"
        if hum then
            hum.Sit = false
            hum:SetStateEnabled(Enum.HumanoidStateType.Seated, false)
            hum:SetStateEnabled(Enum.HumanoidStateType.Climbing, false)
            hum.PlatformStand = true
            hum.AutoRotate = false
        end

        for _, part in ipairs(LocalPlayer.Character:GetDescendants()) do
            if part:IsA("BasePart") then
                part.CanCollide = false
            end
        end

        favenAI:Try("GrabGunCycle", function()
            local tweenInfo = TweenInfo.new(0.06, Enum.EasingStyle.Quad, Enum.EasingStyle.Out)
            local tweenTo = playCleanTween("activeMoveTween", hrp, tweenInfo, { CFrame = CFrame.new(targetPos + Vector3.new(0, 1.5, 0)) })
            if tweenTo then tweenTo.Completed:Wait() end

            task.wait(0.25)

            local tweenBack = playCleanTween("activeMoveTween", hrp, tweenInfo, { CFrame = returnCF + Vector3.new(0, 1.5, 0) })
            if tweenBack then tweenBack.Completed:Wait() end
        end, false, "grab_gun_err")

        state.activeMotionLockOwner = nil
        fixCharacterState()
        return true
    end

    local function runAutoGrabSequence()
        if state.autoGrabRunning then return end
        state.autoGrabRunning = true

        favenAI:Try("AutoGrabSequence", function()
            while state.autoGrabWeaponsEnabled do
                local char, hrp, hum = waitForAliveCharacter()
                if not state.autoGrabWeaponsEnabled or not char or not hrp or not hum then
                    break
                end

                local isCrim = (LocalPlayer.Team and LocalPlayer.Team.Name == "Criminals")
                    or ((hrp.Position - Vector3.new(-943, 94, 2056)).Magnitude < (hrp.Position - Vector3.new(868, 40, 2342)).Magnitude)

                local priKeywords, priPos = getPriorityGamePassWeaponInfo(hrp)
                local shottyKeywords = { "remington 870", "remington" }
                local shottyPos = isCrim and Vector3.new(-938, 91, 2039) or Vector3.new(820, 97, 2229)

                local hasShotty = hasWeaponMatchingKeywords(shottyKeywords)
                local hasPri = hasWeaponMatchingKeywords(priKeywords)

                if hasShotty and hasPri then
                    task.wait(1.0)
                    continue
                end

                if not state.weaponCoolingDown then
                    local returnCF = hrp.CFrame
                    state.weaponCoolingDown = true

                    if not hasShotty and state.autoGrabWeaponsEnabled then
                        local curChar, curHrp, curHum = waitForAliveCharacter()
                        if curChar and curHrp and curHum then
                            grabGunAndReturnNow(curHrp, curHum, shottyPos, returnCF)
                            task.wait(0.45)
                        end
                    end

                    hasShotty = hasWeaponMatchingKeywords(shottyKeywords)
                    hasPri = hasWeaponMatchingKeywords(priKeywords)
                    if not (hasShotty and hasPri) and not hasPri and state.autoGrabWeaponsEnabled then
                        local curChar, curHrp, curHum = waitForAliveCharacter()
                        if curChar and curHrp and curHum then
                            grabGunAndReturnNow(curHrp, curHum, priPos, curHum.Parent and returnCF or curHrp.CFrame)
                            task.wait(0.45)
                        end
                    end

                    task.delay(2.0, function()
                        state.weaponCoolingDown = false
                    end)
                end

                task.wait(0.6)
            end
        end, false, "autograb_loop_err")

        state.weaponCoolingDown = false
        state.autoGrabRunning = false
    end

    weaponTeleportsChan:Toggle("Auto Grab Weapons", false, function(stateVal)
        state.autoGrabWeaponsEnabled = stateVal
        if stateVal then
            task.spawn(runAutoGrabSequence)
        end
    end, "pl.auto_grab_weapons")

    weaponTeleportsChan:Seperator()

    weaponTeleportsChan:Button("Grab Guns", function()
        if not state.selectedWeapon then return end
        local targetPos = weaponLocations[state.selectedWeapon]
        if targetPos then
            task.spawn(function()
                grabSingleGunAtPosition(targetPos, true)
            end)
        end
    end)
end

do
    aimSettingsChannel:Dropdown(
        "Aimlock Mode",
        {"None", "All Teams Aimlock", "Guard/Crim Aimlock"},
        function(choice)
            state.aimlockMode = choice
        end,
        "pl.aimlock_mode"
    )

    aimSettingsChannel:Seperator()

    aimSettingsChannel:Textbox(
        "Aimlock Keybind",
        "Type key (e.g. Q, E, F)",
        false,
        function(text)
            local keyName = text:upper()
            if Enum.KeyCode[keyName] then
                state.aimlockKey = Enum.KeyCode[keyName]
                favenAI:Log("INFO", "Keybind changed to " .. keyName, true, "keybind_" .. keyName)
            end
        end,
        "pl.aimlock_keybind"
    )

    aimSettingsChannel:Seperator()

    trackConn(UserInputService.InputBegan:Connect(function(input, gameProcessed)
        if gameProcessed then return end
        if input.KeyCode == state.aimlockKey then
            if state.aimlockMode ~= "None" then
                state.aiming = not state.aiming
                toggleSound:Play()
                favenAI:Log("INFO", "Aimlock is " .. (state.aiming and "On" or "Off"), true, "aimlock_toggle")
            end
        end
    end))

    aimSettingsChannel:Seperator()

    local triggerbotEnabled = false
    local triggerbotRange = 250
    local lastTriggerbotFire = 0

    aimSettingsChannel:Toggle("Triggerbot", false, function(stateVal)
        triggerbotEnabled = stateVal
    end, "pl.triggerbot")

    aimSettingsChannel:Seperator()

    aimSettingsChannel:Slider("Triggerbot Range", 100, 500, 250, function(value)
        triggerbotRange = value
    end, "pl.triggerbot_range")

    local function getClosestEnemyInRange(hrp, maxRange)
        if not hrp then return nil end
        local limit = maxRange or triggerbotRange
        local bestPart = nil
        local bestDist = limit

        for _, plr in ipairs(Players:GetPlayers()) do
            if IsValidTarget(plr, true) and plr.Character then
                local aimPart = plr.Character:FindFirstChild("Head")
                    or plr.Character:FindFirstChild("Torso")
                    or plr.Character:FindFirstChild("UpperTorso")
                if aimPart then
                    local dist = (aimPart.Position - hrp.Position).Magnitude
                    if dist <= bestDist then
                        bestDist = dist
                        bestPart = aimPart
                    end
                end
            end
        end

        return bestPart
    end

    trackConn(RunService.RenderStepped:Connect(function()
        if not triggerbotEnabled then return end
        local char = LocalPlayer.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        if not char or not hum or hum.Health <= 0 or not hrp then return end

        local now = tick()
        local aimPart = getClosestEnemyInRange(hrp, triggerbotRange)
        if aimPart and (now - lastTriggerbotFire >= getTargetDelay()) then
            lastTriggerbotFire = now
            fireWeaponAtPart(char, aimPart, false)
        end
    end))
end

do
    weaponModsChan:Toggle("Auto Reload (Press R)", false, function(stateVal)
        state.autoReloadKeyEnabled = stateVal
    end, "pl.auto_reload")

    weaponModsChan:Seperator()

    weaponModsChan:Button("Automatic Weapon", function()
        favenAI:ApplyWeaponMods(LocalPlayer.Character, false, state.autoFastFireEnabled, true, true)
    end)

    weaponModsChan:Seperator()

    weaponModsChan:Slider("Fire Rate (RPS)", 1, 30, 15, function(value)
        state.weaponFireRate = value
        if state.autoFastFireEnabled then
            favenAI:ApplyWeaponMods(LocalPlayer.Character, false, true, false, false)
        end
    end, "pl.fire_rate")

    weaponModsChan:Seperator()

    weaponModsChan:Toggle("Auto Fast Fire", false, function(stateVal)
        state.autoFastFireEnabled = stateVal
        if stateVal then
            favenAI:ApplyWeaponMods(LocalPlayer.Character, false, true, true, true)
        end
    end, "pl.auto_fast_fire")

    weaponModsChan:Seperator()

    weaponModsChan:Toggle("No Spread", false, function(stateVal)
        state.noSpreadEnabled = stateVal
        if stateVal and LocalPlayer.Character then
            favenAI:ApplyWeaponMods(LocalPlayer.Character, false, false, true, false)
        end
    end, "pl.no_spread")

    weaponModsChan:Seperator()

    weaponModsChan:Button("Apply Fire Rate Now", function()
        favenAI:ApplyWeaponMods(LocalPlayer.Character, false, true, true, false)
    end)

    weaponModsChan:Seperator()

    weaponModsChan:Button("Inspect Equipped Weapon", function()
        local char = LocalPlayer.Character
        local tool = char and char:FindFirstChildOfClass("Tool")
        favenAI:InspectTool(tool)
    end)

    weaponModsChan:Seperator()

    weaponModsChan:Button("Print Diagnostic Log", function()
        favenAI:PrintDiagnostics()
    end)

    weaponModsChan:Seperator()

    local noCollideToolsEnabled = false

    weaponModsChan:Toggle("NoCollide Tools", false, function(stateVal)
        noCollideToolsEnabled = stateVal
    end, "pl.nocollide_tools")

    local function applyToolNoCollide(tool)
        if not tool or not tool:IsA("Tool") then return end
        for _, obj in ipairs(tool:GetDescendants()) do
            if obj:IsA("BasePart") and obj.CanCollide then
                obj.CanCollide = false
            end
        end
    end

    trackConn(RunService.Heartbeat:Connect(function()
        if (state.autoFastFireEnabled or state.noSpreadEnabled) and not state.isApplyingWeaponMods and LocalPlayer.Character then
            for _, tbl in ipairs(state.cachedWeaponTables) do
                patchWeaponTableSafe(tbl, false, state.autoFastFireEnabled, false, {}, 0)
            end
        end

        if not noCollideToolsEnabled then return end
        local char = LocalPlayer.Character
        if char then
            for _, item in ipairs(char:GetChildren()) do
                if item:IsA("Tool") then
                    applyToolNoCollide(item)
                end
            end
        end
        local bp = LocalPlayer:FindFirstChild("Backpack")
        if bp then
            for _, item in ipairs(bp:GetChildren()) do
                if item:IsA("Tool") then
                    applyToolNoCollide(item)
                end
            end
        end
    end))
end

do
    onCleanup(function()
        if _G.AntiAFKConnection then
            _G.AntiAFKConnection:Disconnect()
            _G.AntiAFKConnection = nil
        end
    end)

    settingsChannel:Toggle(
        "Anti AFK",
        false,
        function(bool)
            if bool then
                if _G.AntiAFKConnection then
                    _G.AntiAFKConnection:Disconnect()
                end

                _G.AntiAFKConnection = LocalPlayer.Idled:Connect(function()
                    game:GetService("VirtualUser"):Button2Down(Vector2.new(), workspace.CurrentCamera.CFrame)
                    task.wait(1)
                    game:GetService("VirtualUser"):Button2Up(Vector2.new(), workspace.CurrentCamera.CFrame)
                end)
            else
                if _G.AntiAFKConnection then
                    _G.AntiAFKConnection:Disconnect()
                    _G.AntiAFKConnection = nil
                end
            end
        end,
        "pl.anti_afk"
    )

    settingsChannel:Seperator()

    local fullbrightLoop = nil

    onCleanup(function()
        if fullbrightLoop then
            fullbrightLoop:Disconnect()
            fullbrightLoop = nil
        end
    end)

    settingsChannel:Toggle(
        "Loop Day",
        false,
        function(bool)
            if bool then
                if fullbrightLoop then fullbrightLoop:Disconnect() end
                fullbrightLoop = RunService.RenderStepped:Connect(function()
                    Lighting.Brightness = 2
                    Lighting.ClockTime = 14
                    Lighting.FogEnd = 100000
                    Lighting.GlobalShadows = false
                    Lighting.OutdoorAmbient = Color3.fromRGB(128, 128, 128)
                end)
            else
                if fullbrightLoop then
                    fullbrightLoop:Disconnect()
                    fullbrightLoop = nil
                end
            end
        end,
        "pl.loop_day"
    )

    settingsChannel:Seperator()

    settingsChannel:Button(
        "Boost FPS",
        function()
            favenAI:Try("BoostFPS", function()
                local Terrain = workspace:FindFirstChildOfClass("Terrain")

                for _, obj in ipairs(workspace:GetDescendants()) do
                    if obj:IsA("BasePart") then
                        obj.Material = Enum.Material.SmoothPlastic
                        obj.Reflectance = 0
                    elseif obj:IsA("Decal") or obj:IsA("Texture") then
                        obj.Transparency = 1
                    end
                end

                for _, obj in ipairs(workspace:GetDescendants()) do
                    if obj:IsA("ParticleEmitter") or obj:IsA("Trail") or obj:IsA("Fire") or obj:IsA("Smoke") then
                        obj.Enabled = false
                    end
                end

                Lighting.GlobalShadows = false
                Lighting.FogEnd = 9e9
                Lighting.Brightness = 1

                if Terrain then
                    Terrain.WaterWaveSize = 0
                    Terrain.WaterWaveSpeed = 0
                    Terrain.WaterTransparency = 1
                end
            end, true, "fps_err")
        end
    )

    settingsChannel:Seperator()

    settingsChannel:Button(
        "Reset Lighting",
        function()
            if fullbrightLoop then
                fullbrightLoop:Disconnect()
                fullbrightLoop = nil
            end
            favenAI:Try("ResetLighting", function()
                Lighting.Brightness = 1
                Lighting.ClockTime = 12
                Lighting.FogEnd = 10000
                Lighting.GlobalShadows = true
                Lighting.OutdoorAmbient = Color3.fromRGB(140, 140, 140)
            end, true, "reset_light_err")
            favenAI:Log("INFO", "Lighting reset to default", true, "light_reset_ok")
        end
    )
end
