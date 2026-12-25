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

local function clearTextboxControl(ctrl)
    if not ctrl then return end
    pcall(function()
        if type(ctrl.Set) == "function" then
            ctrl:Set("")
        elseif type(ctrl.SetText) == "function" then
            ctrl:SetText("")
        elseif type(ctrl) == "table" and ctrl.TextBox and typeof(ctrl.TextBox) == "Instance" then
            ctrl.TextBox.Text = ""
        end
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
    antiEscapismEnabled = false,
    antiEscapismNotified = false,
    escapismPhase = 0,
    noclipEnabled = false,
    notifiedNoCombatGun = false,
    isApplyingWeaponMods = false,
    isArrestingTarget = false,
    cachedWeaponTables = {},
    gamePassCache = {},
    lastGcScanTime = 0,
    lastAutoReloadPress = 0,
    perWeaponCooldowns = {},
    perWeaponReloadTime = {},
    lastJitterTick = 0,
    activeJitterTween = nil,
    activeMoveTween = nil,
    activeMotionLockOwner = nil,
    logs = {},
    maxLogs = 75,
    lastWarnTime = {},
    disableVehicleFloatCallback = nil,
    currentWS = nil,
    currentJP = nil,
}

local savedCanCollide = {}
local noclipSteppedConn = nil
local targetPlayerTextbox = nil
local flingTargetTextbox = nil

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

local function restoreCleanCharacterState(restoreCF)
    cancelActiveTween("activeJitterTween")
    cancelActiveTween("activeMoveTween")
    state.activeMotionLockOwner = nil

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
        if restoreCF then
            hrp.AssemblyLinearVelocity = Vector3.zero
            hrp.AssemblyAngularVelocity = Vector3.zero
            hrp.CFrame = restoreCF
        end
    end

    if hum then
        hum.PlatformStand = false
        hum.Sit = false
        hum:SetStateEnabled(Enum.HumanoidStateType.Seated, true)
        hum:SetStateEnabled(Enum.HumanoidStateType.Climbing, true)
        hum.AutoRotate = true
        if state.currentWS then hum.WalkSpeed = state.currentWS end
        if state.currentJP then hum.JumpPower = state.currentJP end
    end

    if not state.noclipEnabled then
        for part, wasCollidable in pairs(savedCanCollide) do
            if part and part.Parent then
                pcall(function() part.CanCollide = wasCollidable end)
            end
            savedCanCollide[part] = nil
        end
    end
end

local function moveCharacterDirect(hrp, hum, targetCF)
    cancelActiveTween("activeJitterTween")
    cancelActiveTween("activeMoveTween")
    state.activeMotionLockOwner = nil
    if hum then
        hum.Sit = false
        hum.PlatformStand = false
        hum:SetStateEnabled(Enum.HumanoidStateType.Seated, true)
        hum:SetStateEnabled(Enum.HumanoidStateType.Climbing, true)
        hum.AutoRotate = true
    end
    if hrp then
        hrp.AssemblyLinearVelocity = Vector3.zero
        hrp.AssemblyAngularVelocity = Vector3.zero
        hrp.CFrame = targetCF
    end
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

local function countOwnedFirearms()
    local seen = {}
    local count = 0
    for _, container in ipairs({ LocalPlayer.Character, LocalPlayer:FindFirstChild("Backpack") }) do
        if container then
            for _, item in ipairs(container:GetChildren()) do
                if isFirearmTool(item) and not seen[item] then
                    seen[item] = true
                    count += 1
                end
            end
        end
    end
    return count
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
    return pcall(function() rawset(tbl, key, newVal) end)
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
    if not forceScan and (now - state.lastGcScanTime) < 6 then return end
    state.lastGcScanTime = now
    table.clear(state.cachedWeaponTables)
    if type(getgc) ~= "function" then return end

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

local favenAI = { Name = "faven.lua", Father = "hellamane" }

function favenAI:Log(level, message, notify, throttleKey)
    local now = tick()
    if throttleKey then
        local last = state.lastWarnTime[throttleKey]
        if last and now - last < 4 then return end
        state.lastWarnTime[throttleKey] = now
    end
    local entry = string.format("[%s][%s] %s", os.date("%X"), level, tostring(message))
    table.insert(state.logs, entry)
    if #state.logs > state.maxLogs then table.remove(state.logs, 1) end
    if level == "ERROR" then warn(entry) else print(entry) end
    pcall(function()
        if FavenLib and FavenLib.Log then FavenLib:Log(tostring(message), tostring(level)) end
    end)
    if notify then sendBadgeNotification(self.Name, tostring(message)) end
end

function favenAI:Try(context, fn, notifyOnError, throttleKey)
    local ok, err = pcall(fn)
    if not ok then
        self:Log("ERROR", context .. " -> " .. tostring(err), notifyOnError ~= false, throttleKey)
        return false, err
    end
    return true, nil
end

function favenAI:InspectTool(tool)
    if not tool or not tool:IsA("Tool") then
        self:Log("WARN", "Inspect skipped: Equip a Tool first.", true, "no_tool_inspect")
        return 0
    end
    local attrCount = 0
    if tool.GetAttributes then
        for _ in pairs(tool:GetAttributes()) do attrCount += 1 end
    end
    local valsCount, modsCount, remotesCount = 0, 0, 0
    for _, desc in ipairs(tool:GetDescendants()) do
        if desc:IsA("IntValue") or desc:IsA("NumberValue") or desc:IsA("BoolValue") then
            local lname = desc.Name:lower()
            if lname:find("ammo") or lname:find("clip") or lname:find("mag") or lname:find("reload")
                or lname:find("rate") or lname:find("cooldown") or lname:find("debounce") or lname:find("spread") then
                valsCount += 1
            end
        elseif desc:IsA("ModuleScript") then modsCount += 1
        elseif desc:IsA("RemoteEvent") or desc:IsA("RemoteFunction") then remotesCount += 1
        end
    end
    scanHighUncGc(false)
    self:Log("INFO", string.format("Tool '%s': %d vals, %d attrs, %d mods, %d gc-tbls", tool.Name, valsCount, attrCount, modsCount, #state.cachedWeaponTables), true)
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
                    if isFirearmTool(item) then table.insert(firearms, item) end
                end
            end
        end

        local totalChanges = 0
        local delayVal = getTargetDelay()
        for _, tool in ipairs(firearms) do
            if tool.GetAttribute and tool.SetAttribute then
                for attrName, attrVal in pairs(tool:GetAttributes()) do
                    if type(attrVal) == "number" then
                        if doFireRate and isFireKey(attrName) then tool:SetAttribute(attrName, delayVal); totalChanges += 1
                        elseif doReload and isReloadKey(attrName) then tool:SetAttribute(attrName, 0.01); totalChanges += 1
                        elseif doReload and isAmmoKey(attrName) then tool:SetAttribute(attrName, 999); totalChanges += 1
                        elseif state.noSpreadEnabled and isSpreadKey(attrName) then
                            tool:SetAttribute(attrName, tostring(attrName):lower() == "accuracy" and 1 or 0); totalChanges += 1
                        end
                    elseif type(attrVal) == "boolean" and doAuto and isAutoKey(attrName) then
                        tool:SetAttribute(attrName, tostring(attrName):lower():find("semi") == nil); totalChanges += 1
                    elseif type(attrVal) == "string" and doAuto and isAutoKey(attrName) then
                        tool:SetAttribute(attrName, "Auto"); totalChanges += 1
                    end
                end
            end
            for _, desc in ipairs(tool:GetDescendants()) do
                local lname = desc.Name:lower()
                if desc:IsA("IntValue") or desc:IsA("NumberValue") then
                    if doReload and isAmmoKey(lname) then desc.Value = 999; totalChanges += 1
                    elseif doReload and isReloadKey(lname) then desc.Value = 0.01; totalChanges += 1
                    elseif doFireRate and isFireKey(lname) then desc.Value = delayVal; totalChanges += 1
                    elseif state.noSpreadEnabled and isSpreadKey(lname) then desc.Value = (lname == "accuracy") and 1 or 0; totalChanges += 1
                    end
                elseif desc:IsA("BoolValue") then
                    if doFireRate and (lname == "debounce" or lname == "cooldown") then desc.Value = false; totalChanges += 1
                    elseif doAuto and isAutoKey(lname) then desc.Value = (lname:find("semi") == nil); totalChanges += 1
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

        if forceGc then scanHighUncGc(true) end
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
    if not ok then self:Log("ERROR", "ApplyWeaponMods -> " .. tostring(err), true, "wmod_err") end
end

local function isToolOutOfAmmo(tool)
    if not isFirearmTool(tool) then return false end
    if tool.GetAttribute then
        for attrName, attrVal in pairs(tool:GetAttributes()) do
            if type(attrVal) == "number" then
                local al = tostring(attrName):lower()
                if (al == "ammo" or al == "currentammo" or al == "clip" or al == "mag") and attrVal <= 0 then return true end
            end
        end
    end
    for _, desc in ipairs(tool:GetDescendants()) do
        if desc:IsA("IntValue") or desc:IsA("NumberValue") then
            local lname = desc.Name:lower()
            if (lname == "ammo" or lname == "currentammo" or lname == "clip" or lname == "mag") and desc.Value <= 0 then return true end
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
    for _, line in ipairs(state.logs) do print(line) end
    sendBadgeNotification(self.Name, "Printed " .. #state.logs .. " logs to console.")
end

favenAI:Log("OK", "faven.lua initialized.", false)

-- Anti-Tase (only active when toggled on; no idle speed/jump changes)
local tasedConnections = {}
local antiTaseHooked = false

local function setAntiTaseEnabled(enabled)
    state.antiTaseEnabled = enabled
    local remotes = ReplicatedStorage:FindFirstChild("GunRemotes")
    local remote = PlayerTasedEvent or (remotes and remotes:FindFirstChild("PlayerTased"))

    if remote and type(getconnections) == "function" and remote.OnClientEvent then
        local ok, conns = pcall(getconnections, remote.OnClientEvent)
        if ok and type(conns) == "table" then
            if enabled then
                for _, conn in ipairs(conns) do
                    if conn.Enabled ~= false and not table.find(tasedConnections, conn) then
                        table.insert(tasedConnections, conn)
                        pcall(function() conn:Disable() end)
                    end
                end
            else
                for _, conn in ipairs(tasedConnections) do
                    pcall(function() conn:Enable() end)
                end
                table.clear(tasedConnections)
            end
        end
    end

    if enabled and remote and not antiTaseHooked and remote:IsA("RemoteEvent") then
        antiTaseHooked = true
        trackConn(remote.OnClientEvent:Connect(function()
            if not state.antiTaseEnabled then return end
            if type(getconnections) == "function" then
                local ok, conns = pcall(getconnections, remote.OnClientEvent)
                if ok and type(conns) == "table" then
                    for _, conn in ipairs(conns) do pcall(function() conn:Disable() end) end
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
    if state.gamePassCache[passId] ~= nil then return state.gamePassCache[passId] end
    local ok, result = favenAI:Try("GamePassCheck:" .. tostring(passId), function()
        return MarketplaceService:UserOwnsGamePassAsync(LocalPlayer.UserId, passId)
    end, false)
    if ok then
        state.gamePassCache[passId] = (result == true)
        return state.gamePassCache[passId]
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
                task.spawn(function() pcall(function() interactRemote:InvokeServer(partOrChar) end) end)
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
                if obj and obj.Name and obj.Name:lower() == lowerTarget then table.insert(list, obj) end
            end
        end)
    end
    for _, obj in ipairs(workspace:GetDescendants()) do
        if obj.Name:lower() == lowerTarget then table.insert(list, obj) end
    end
    cachedGiversByName[lowerTarget] = list
    return list
end

local function fireGiverForName(targetName, forceRefresh)
    local remote = GiverPressed or (ReplicatedStorage:FindFirstChild("Remotes") and ReplicatedStorage.Remotes:FindFirstChild("GiverPressed"))
    if not remote or not remote:IsA("RemoteEvent") then return 0 end
    local lowerTarget = targetName:lower()
    local matches = cachedGiversByName[lowerTarget]
    if forceRefresh or not matches or #matches == 0 then matches = rebuildGiverCacheForName(targetName) end
    local fired = 0
    for _, obj in ipairs(matches) do
        if obj and pcall(function() remote:FireServer(obj) end) then fired += 1 end
    end
    return fired
end

local function findToolByKeyword(char, keywords)
    if not char then return nil end
    local function matches(tool)
        if not tool:IsA("Tool") then return false end
        local lname = tool.Name:lower()
        for _, kw in ipairs(keywords) do
            if lname:find(kw, 1, true) then return true end
        end
        return false
    end
    for _, item in ipairs(char:GetChildren()) do if matches(item) then return item end end
    local backpack = LocalPlayer:FindFirstChild("Backpack")
    if backpack then
        for _, item in ipairs(backpack:GetChildren()) do if matches(item) then return item end end
    end
    return nil
end

local function equipArrestTool(char)
    local cuffTool = findToolByKeyword(char, { "arrest", "handcuff", "cuff" })
    if cuffTool and cuffTool.Parent ~= char then cuffTool.Parent = char end
    return cuffTool
end

local function equipTaserTool(char)
    local taserTool = findToolByKeyword(char, { "taser", "tase" })
    if taserTool and taserTool.Parent ~= char then taserTool.Parent = char end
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
    pcall(function() taserTool:Activate() end)
    for _, desc in ipairs(taserTool:GetDescendants()) do
        if desc:IsA("RemoteEvent") and targetPart then
            pcall(function() desc:FireServer(targetPart.Position, targetPart) end)
            pcall(function() desc:FireServer(targetPart) end)
            pcall(function() desc:FireServer(targetPlr) end)
        end
    end
    return true
end

local function invokeArrestPlayerRemote(targetPlr, targetChar, durationArg)
    if not targetPlr or not isInmateOrCriminal(targetPlr) then return false end
    local arrestRemote = ArrestPlayerRemote
        or (ReplicatedStorage:FindFirstChild("Remotes") and ReplicatedStorage.Remotes:FindFirstChild("ArrestPlayer"))
    local arrested = false

    if arrestRemote and arrestRemote:IsA("RemoteFunction") then
        local ok, result = pcall(function()
            return table.pack(arrestRemote:InvokeServer(targetPlr, durationArg or 1))
        end)
        if ok and type(result) == "table" and result[1] == true then
            arrested = true
        end
    elseif arrestRemote and arrestRemote:IsA("RemoteEvent") then
        pcall(function() arrestRemote:FireServer(targetPlr, durationArg or 1) end)
    end

    if not arrested and targetChar then
        local root = targetChar:FindFirstChild("HumanoidRootPart")
        if root then triggerInteract(root) end
    end

    local teamName = targetPlr.Team and targetPlr.Team.Name:lower() or ""
    return arrested or (teamName ~= "inmates" and teamName ~= "inmate" and teamName ~= "criminals" and teamName ~= "criminal")
end

local function isRegularSidearm(nameLower)
    return nameLower:find("m9", 1, true) or nameLower:find("revolver", 1, true)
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

    local bestTool, bestScore = nil, 0
    if backpack then
        for _, item in ipairs(backpack:GetChildren()) do
            if isFirearmTool(item) then
                local score = getPriorityGunScore(item.Name:lower())
                if score > bestScore then bestScore = score; bestTool = item end
            end
        end
    end

    if bestTool then
        local hum = char:FindFirstChildOfClass("Humanoid")
        if hum and hum.Health > 0 then pcall(function() hum:EquipTool(bestTool) end) else bestTool.Parent = char end
        if isRegularSidearm(bestTool.Name:lower()) and state.autoFastFireEnabled and not state.isApplyingWeaponMods then
            favenAI:ApplyWeaponMods(char, false, true, false, true)
        end
        return bestTool
    end
    return nil
end

local function getBulletOrigin(char, tool)
    if tool then
        local muzzle = tool:FindFirstChild("Muzzle", true) or tool:FindFirstChild("Handle")
        if muzzle and muzzle:IsA("BasePart") then return muzzle.Position end
    end
    local head = char and char:FindFirstChild("Head")
    if head then return head.Position end
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    return hrp and hrp.Position or Vector3.zero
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
        local aimDir, aimPos = dir, hitPos
        if isShotgun and not state.noSpreadEnabled then
            local spread = Vector3.new(math.sin(now * 37 + i) * 0.03, math.cos(now * 29 + i) * 0.03, 0)
            aimDir = (dir + spread).Unit
            aimPos = origin + (aimDir * math.max(dist, 1))
        end
        table.insert(rays, { Origin = origin, Direction = aimDir, Position = aimPos, Instance = targetPart, origin, aimPos, targetPart })
    end
    return rays
end

local function fireWeaponAtPart(char, targetPart, notifyOnMissing)
    if not char or not targetPart then return end
    local chosenTool = selectCombatWeaponTool(char)
    if not chosenTool then
        if notifyOnMissing ~= false and not state.notifiedNoCombatGun then
            state.notifiedNoCombatGun = true
            favenAI:Log("WARN", "No valid combat gun available.", true, "no_gun_autokill")
        end
        return
    end
    state.notifiedNoCombatGun = false

    local now = tick()
    if isToolOutOfAmmo(chosenTool) then
        if (now - (state.perWeaponReloadTime[chosenTool] or 0)) >= 0.45 then
            state.perWeaponReloadTime[chosenTool] = now
            if state.autoReloadKeyEnabled then pressReloadKeyR() end
        end
        return
    end

    if (now - (state.perWeaponCooldowns[chosenTool] or 0)) < getTargetDelay() then return end
    state.perWeaponCooldowns[chosenTool] = now

    local shootRemote = ShootEvent or (ReplicatedStorage:FindFirstChild("GunRemotes") and ReplicatedStorage.GunRemotes:FindFirstChild("ShootEvent"))
    if not shootRemote or not shootRemote:IsA("RemoteEvent") then return end

    local origin = getBulletOrigin(char, chosenTool)
    local lname = chosenTool.Name:lower()
    local isShotgun = lname:find("remington 870", 1, true) ~= nil or lname:find("remington", 1, true) ~= nil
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
                if desc:IsA("BasePart") and desc.CanCollide then desc.CanCollide = false end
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
local playerGui = LocalPlayer:FindFirstChildOfClass("PlayerGui") or LocalPlayer:WaitForChild("PlayerGui", 10)
if playerGui then toggleSound.Parent = playerGui end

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
    if not cam then return nil end
    local mousePos = UserInputService:GetMouseLocation()
    local closest, shortest = nil, math.huge
    for _, plr in ipairs(Players:GetPlayers()) do
        local valid = false
        if state.aimlockMode == "Guard/Crim Aimlock" then
            valid = IsValidTarget(plr, false) and (IsGuardOrCrim(plr) or plr == state.lastAttacker)
        elseif state.aimlockMode == "All Teams Aimlock" then
            valid = IsValidTarget(plr, filterTeam)
        end
        if valid then
            local head = plr.Character.Head
            local screenPos, onScreen = cam:WorldToViewportPoint(head.Position)
            if onScreen then
                local dist = (Vector2.new(screenPos.X, screenPos.Y) - mousePos).Magnitude
                if dist < shortest then shortest = dist; closest = plr end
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
            if isFirearmTool(child) then state.notifiedNoCombatGun = false end
            setEquippedToolNoCollide(char)
            if state.autoFastFireEnabled and not state.isApplyingWeaponMods and isFirearmTool(child) then
                task.delay(0.1, function()
                    if char.Parent and state.autoFastFireEnabled then
                        favenAI:ApplyWeaponMods(char, false, true, false, false)
                    end
                end)
            end
        end
    end))
end

if LocalPlayer.Character then hookCharacterTools(LocalPlayer.Character) end

trackConn(LocalPlayer.CharacterAdded:Connect(function(char)
    hookCharacterTools(char)
    if state.antiTaseEnabled then setAntiTaseEnabled(true) end
    local hum = char:WaitForChild("Humanoid", 10)
    if hum then
        trackConn(hum.HealthChanged:Connect(function()
            if hum.Health < hum.MaxHealth then
                local attacker = hum:FindFirstChild("creator")
                if attacker and attacker.Value and attacker.Value ~= LocalPlayer then
                    state.lastAttacker = attacker.Value
                end
            end
        end))
    end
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
            if cam then cam.CFrame = CFrame.new(cam.CFrame.Position, state.currentTarget.Character.Head.Position) end
        end
    end
end))

state.autoRespawnEnabled = false

playerConfigChan:Textbox("Walk Speed", "Enter a value between 16 and 33", true, function(text)
    local num = tonumber(text)
    if not num or num < 16 or num > 33 then
        favenAI:Log("WARN", "Walk Speed out of range (16-33).", true, "ws_range")
        return
    end
    state.currentWS = num
    local hum = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
    if hum then hum.WalkSpeed = num end
end, "pl.walk_speed")
playerConfigChan:Seperator()

playerConfigChan:Textbox("Jump Power", "Enter a value between 24 and 100", true, function(text)
    local num = tonumber(text)
    if not num or num < 24 or num > 100 then
        favenAI:Log("WARN", "Jump Power out of range (24-100).", true, "jp_range")
        return
    end
    state.currentJP = num
    local hum = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
    if hum then hum.JumpPower = num end
end, "pl.jump_power")
playerConfigChan:Seperator()

do
    local hitboxEnabled = false
    local connections = {}
    local originalSizes = {}

    local function enlargeHitboxes(char)
        if not hitboxEnabled then return end
        for _, name in ipairs({ "Head", "Torso", "Left Arm", "Right Arm", "Left Leg", "Right Leg" }) do
            local part = char:FindFirstChild(name)
            if part and part:IsA("BasePart") then
                if not originalSizes[part] then originalSizes[part] = part.Size end
                part.Size = Vector3.new(8, 8, 8)
                part.Transparency = 0.8
                part.CanCollide = false
                part.Massless = true
            end
        end
    end

    local function restoreHitboxes()
        for part, size in pairs(originalSizes) do
            if part and part.Parent then part.Size = size; part.Transparency = 0 end
            originalSizes[part] = nil
        end
    end

    local function setupPlayer(plr)
        if plr == LocalPlayer then return end
        if plr.Character then enlargeHitboxes(plr.Character) end
        connections[plr] = plr.CharacterAdded:Connect(function(char)
            task.wait(0.2)
            enlargeHitboxes(char)
        end)
    end

    local function enableHitbox()
        hitboxEnabled = true
        for _, plr in ipairs(Players:GetPlayers()) do setupPlayer(plr) end
        connections["_PlayerAdded"] = Players.PlayerAdded:Connect(setupPlayer)
    end

    local function disableHitbox()
        hitboxEnabled = false
        restoreHitboxes()
        for k, conn in pairs(connections) do
            if conn and conn.Disconnect then conn:Disconnect() end
            connections[k] = nil
        end
    end

    onCleanup(disableHitbox)
    playerConfigChan:Toggle("Hitbox Extender", false, function(stateVal)
        if stateVal then enableHitbox() else disableHitbox() end
    end, "pl.hitbox_extender")
    playerConfigChan:Seperator()
end

do
    local espEnabled = false
    local espData = {}
    local espPlayerAddedConn, espPlayerRemovingConn, espHeartbeat

    local function clearESP(plr)
        local data = espData[plr]
        if not data then return end
        if data.highlight then pcall(function() data.highlight:Destroy() end) end
        if data.bill then pcall(function() data.bill:Destroy() end) end
        if data.conns then
            for _, c in ipairs(data.conns) do if c and c.Disconnect then c:Disconnect() end end
        end
        if data.charConn and data.charConn.Disconnect then data.charConn:Disconnect() end
        espData[plr] = nil
    end

    local function applyESP(plr, char)
        if not espEnabled or plr == LocalPlayer or not char then return end
        clearESP(plr)
        local head = char:FindFirstChild("Head")
        local hum = char:FindFirstChildOfClass("Humanoid")
        if not head or not hum then return end

        local color = plr.TeamColor and plr.TeamColor.Color or Color3.new(1, 1, 1)
        local highlight = Instance.new("Highlight")
        highlight.FillTransparency = 0.7; highlight.OutlineTransparency = 0
        highlight.FillColor = color; highlight.OutlineColor = color
        highlight.Adornee = char; highlight.Parent = char

        local bill = Instance.new("BillboardGui")
        bill.Size = UDim2.new(0, 60, 0, 50); bill.StudsOffset = Vector3.new(0, 3, 0)
        bill.AlwaysOnTop = true; bill.Parent = head

        local label = Instance.new("TextLabel")
        label.BackgroundTransparency = 1; label.Size = UDim2.new(1, 0, 1, 0)
        label.Font = Enum.Font.SourceSansBold; label.TextColor3 = color
        label.TextStrokeTransparency = 0; label.TextScaled = true; label.Parent = bill

        local function updateText() label.Text = plr.Name .. " [" .. math.floor(hum.Health) .. "]" end
        updateText()

        local conns = {
            hum.HealthChanged:Connect(updateText),
            plr:GetPropertyChangedSignal("TeamColor"):Connect(function()
                local c = plr.TeamColor and plr.TeamColor.Color or Color3.new(1, 1, 1)
                highlight.FillColor = c; highlight.OutlineColor = c; label.TextColor3 = c
            end)
        }
        espData[plr] = { highlight = highlight, bill = bill, conns = conns, character = char }
    end

    local function setupPlayerESP(plr)
        if plr == LocalPlayer or not espEnabled then return end
        if plr.Character then applyESP(plr, plr.Character) end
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
        for _, plr in ipairs(Players:GetPlayers()) do setupPlayerESP(plr) end
        espPlayerAddedConn = Players.PlayerAdded:Connect(setupPlayerESP)
        espPlayerRemovingConn = Players.PlayerRemoving:Connect(clearESP)
        espHeartbeat = RunService.Heartbeat:Connect(function()
            if not espEnabled then return end
            for _, plr in ipairs(Players:GetPlayers()) do
                if plr ~= LocalPlayer and plr.Character then
                    local char = plr.Character
                    local head = char:FindFirstChild("Head")
                    local hum = char:FindFirstChildOfClass("Humanoid")
                    local data = espData[plr]
                    if head and hum and hum.Health > 0 and (
                        not data or data.character ~= char or not data.highlight or not data.bill
                        or data.highlight.Parent ~= char or data.bill.Parent ~= head
                    ) then
                        applyESP(plr, char)
                    end
                end
            end
        end)
    end

    local function disableESP()
        espEnabled = false
        for _, conn in ipairs({ espPlayerAddedConn, espPlayerRemovingConn, espHeartbeat }) do
            if conn then conn:Disconnect() end
        end
        espPlayerAddedConn, espPlayerRemovingConn, espHeartbeat = nil, nil, nil
        for plr in pairs(espData) do clearESP(plr) end
    end

    onCleanup(disableESP)
    playerConfigChan:Toggle("ESP", false, function(stateVal)
        if stateVal then enableESP() else disableESP() end
    end, "pl.esp")
    playerConfigChan:Seperator()
end

local function setNoclipEnabled(stateVal)
    state.noclipEnabled = stateVal
    if noclipSteppedConn then noclipSteppedConn:Disconnect(); noclipSteppedConn = nil end
    if not state.noclipEnabled then
        restoreCleanCharacterState(nil)
        return
    end
    noclipSteppedConn = RunService.Stepped:Connect(function()
        if not state.noclipEnabled then return end
        local char = LocalPlayer.Character
        if not char then return end
        for _, desc in ipairs(char:GetDescendants()) do
            if desc:IsA("BasePart") then
                if savedCanCollide[desc] == nil then savedCanCollide[desc] = desc.CanCollide end
                if desc.CanCollide then desc.CanCollide = false end
            end
        end
    end)
end

do
    onCleanup(function() setNoclipEnabled(false) end)
    trackConn(LocalPlayer.CharacterAdded:Connect(function()
        if state.noclipEnabled then table.clear(savedCanCollide) end
    end))
    playerConfigChan:Toggle("Noclip", false, setNoclipEnabled, "pl.noclip")
    playerConfigChan:Seperator()
end

do
    local infJumpEnabled = false
    playerConfigChan:Toggle("Infinite Jump", false, function(stateVal) infJumpEnabled = stateVal end, "pl.inf_jump")
    trackConn(UserInputService.JumpRequest:Connect(function()
        if infJumpEnabled then
            local hum = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildWhichIsA("Humanoid")
            if hum then hum:ChangeState(Enum.HumanoidStateType.Jumping) end
        end
    end))
    playerConfigChan:Seperator()
end

playerConfigChan:Toggle("Auto Respawn", false, function(stateVal) state.autoRespawnEnabled = stateVal end, "pl.auto_respawn")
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

local lastAutoRespawnTick = 0

local function clearSelectedTarget(plrToMatch)
    if not plrToMatch or state.selectedTargetPlayer == plrToMatch then
        state.selectedTargetPlayer = nil
        state.isExecutingTargetAction = false
        state.originalPositionBeforeTarget = nil
        state.isArrestingTarget = false
        clearTextboxControl(targetPlayerTextbox)
    end
end

trackConn(Players.PlayerRemoving:Connect(function(plr)
    clearSelectedTarget(plr)
end))

onCleanup(function()
    clearSelectedTarget(nil)
    state.antiEscapismEnabled = false
    state.antiEscapismNotified = false
    state.autoGrabWeaponsEnabled = false
    cancelActiveTween("activeJitterTween")
    cancelActiveTween("activeMoveTween")
    state.activeMotionLockOwner = nil
    if state.keycardDescConn then state.keycardDescConn:Disconnect(); state.keycardDescConn = nil end
end)

local function resetTargetState(char)
    local returnCF = state.originalPositionBeforeTarget and (state.originalPositionBeforeTarget + Vector3.new(0, 1.5, 0)) or nil
    state.isExecutingTargetAction = false
    state.originalPositionBeforeTarget = nil
    state.isArrestingTarget = false
    restoreCleanCharacterState(returnCF)
end

targetPlayerTextbox = targetPlayerChan:Textbox("Target Player", "Enter PlayerName", true, function(text)
    local matched = findPlayerByNameOrDisplay(text)
    state.selectedTargetPlayer = matched
    if matched then
        sendBadgeNotification("faven.lua", string.format("Target set: %s (@%s)", matched.DisplayName, matched.Name))
    elseif text ~= "" then
        sendBadgeNotification("faven.lua", "Player not found: " .. tostring(text))
    end
end)
targetPlayerChan:Seperator()

targetPlayerChan:Toggle("Enable Target Features", false, function(stateVal)
    state.playerConfigEnabled = stateVal
    if not stateVal then resetTargetState(LocalPlayer.Character) end
end, "pl.enable_target")
targetPlayerChan:Seperator()

targetPlayerChan:Toggle("Auto Fist", false, function(stateVal)
    state.autoFistEnabled = stateVal
    state.lastMeleeFire = 0
    if not stateVal and not state.autoKillEnabled and not state.autoArrestEnabled then
        resetTargetState(LocalPlayer.Character)
    end
end, "pl.auto_fist")
targetPlayerChan:Seperator()

targetPlayerChan:Toggle("Auto Kill", false, function(stateVal)
    state.autoKillEnabled = stateVal
    if stateVal then state.notifiedNoCombatGun = false
    elseif not state.autoFistEnabled and not state.autoArrestEnabled then
        resetTargetState(LocalPlayer.Character)
    end
end, "pl.auto_kill")
targetPlayerChan:Seperator()

targetPlayerChan:Toggle("Anti-Escapism", false, function(stateVal)
    state.antiEscapismEnabled = stateVal
    if stateVal then
        if not state.antiEscapismNotified then
            state.antiEscapismNotified = true
            sendBadgeNotification("faven.lua", "Anti-Escapism active for Auto Fist & Auto Kill.")
        end
    else
        state.antiEscapismNotified = false
        state.escapismPhase = 0
        cancelActiveTween("activeJitterTween")
    end
end, "pl.anti_escapism")
targetPlayerChan:Seperator()

local autoArrestToggle
autoArrestToggle = targetPlayerChan:Toggle("Auto Arrest", false, function(stateVal)
    state.autoArrestEnabled = stateVal
    state.lastInteractInvoke = 0
    if not stateVal and not state.autoFistEnabled and not state.autoKillEnabled then
        resetTargetState(LocalPlayer.Character)
        return
    end
    if stateVal then
        if not hasArrestTools(LocalPlayer.Character) then
            state.autoArrestEnabled = false
            pcall(function() autoArrestToggle:Set(false) end)
            sendBadgeNotification("faven.lua", "You need to be on the Guard Team to use this!")
            return
        end
        if state.selectedTargetPlayer and not isInmateOrCriminal(state.selectedTargetPlayer) then
            state.autoArrestEnabled = false
            pcall(function() autoArrestToggle:Set(false) end)
            sendBadgeNotification("faven.lua", "You can only use this on Inmates/Criminals.")
        end
    end
end, "pl.auto_arrest")
targetPlayerChan:Seperator()

targetPlayerChan:Toggle("Forcefield Check", true, function(stateVal) state.forcefieldCheckEnabled = stateVal end, "pl.forcefield_check")
targetPlayerChan:Seperator()
targetPlayerChan:Toggle("Auto Reset", false, function(stateVal) state.autoResetEnabled = stateVal end, "pl.auto_reset")

combatAurasChan:Toggle("Fist Aura", false, function(stateVal) state.fistAuraEnabled = stateVal; state.lastFistAuraFire = 0 end, "pl.fist_aura")
combatAurasChan:Seperator()

local arrestAuraToggle
arrestAuraToggle = combatAurasChan:Toggle("Arrest Aura", false, function(stateVal)
    state.arrestAuraEnabled = stateVal
    state.lastArrestAuraInvoke = 0
    if stateVal and not hasArrestTools(LocalPlayer.Character) then
        state.arrestAuraEnabled = false
        pcall(function() arrestAuraToggle:Set(false) end)
        sendBadgeNotification("faven.lua", "You need to be on the Guard Team to use this!")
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
                    if lname == "key card" or lname == "keycard" then table.insert(state.cachedKeycards, obj) end
                end
            end
        end)
    end
    for _, obj in ipairs(workspace:GetDescendants()) do
        local lname = obj.Name:lower()
        if lname == "key card" or lname == "keycard" then table.insert(state.cachedKeycards, obj) end
    end
    state.lastKeycardCacheScan = tick()
end

local function getInstanceWorldPosition(obj)
    if not obj then return nil end
    if obj:IsA("BasePart") then return obj.Position end
    if obj:IsA("Model") then
        local p = obj.PrimaryPart or obj:FindFirstChildWhichIsA("BasePart", true)
        return p and p.Position or nil
    end
    if obj:IsA("Tool") then
        local h = obj:FindFirstChild("Handle", true) or obj:FindFirstChildWhichIsA("BasePart", true)
        return h and h.Position or nil
    end
    local anc = obj:FindFirstAncestorWhichIsA("BasePart")
    return anc and anc.Position or nil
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
                if lname == "key card" or lname == "keycard" then table.insert(state.cachedKeycards, obj) end
            end)
        end
    elseif state.keycardDescConn then
        state.keycardDescConn:Disconnect()
        state.keycardDescConn = nil
    end
end, "pl.keycard_aura")
combatAurasChan:Seperator()

combatAurasChan:Toggle("Anti Tase", false, setAntiTaseEnabled, "pl.anti_tase")

local function hasWeaponMatchingKeywords(keywords)
    for _, container in ipairs({ LocalPlayer.Character, LocalPlayer:FindFirstChild("Backpack") }) do
        if container then
            for _, item in ipairs(container:GetChildren()) do
                if isFirearmTool(item) then
                    local lname = item.Name:lower()
                    for _, kw in ipairs(keywords) do
                        if lname:find(kw, 1, true) then return true end
                    end
                end
            end
        end
    end
    return false
end

local function getVendingSnackPart(snackName)
    local vm = workspace:FindFirstChild("vending machine")
    if not vm then
        for _, child in ipairs(workspace:GetChildren()) do
            if child.Name:lower():find("vending") then vm = child; break end
        end
    end
    if not vm then return nil, nil, nil end
    local lookupName = (snackName and snackName ~= "None") and snackName or "Chips"
    local snackObj = vm:FindFirstChild(lookupName)
    if not snackObj then
        for _, d in ipairs(vm:GetDescendants()) do
            if d.Name:lower() == lookupName:lower() then snackObj = d; break end
        end
    end
    local cf = vm:IsA("BasePart") and vm.CFrame or (vm:IsA("Model") and (vm.PrimaryPart and vm.PrimaryPart.CFrame) or nil)
    local frontPos = cf and (cf.Position + (cf.LookVector * 3.2) + Vector3.new(0, 0.8, 0)) or nil
    return snackObj, frontPos, cf and cf.Position or nil
end

local function isFoodToolName(toolName)
    local lname = toolName:lower()
    return lname:find("chips") or lname:find("chocolate") or lname:find("dinner") or lname:find("soda")
end

local function findOwnedSnackTool(char, preferredName)
    local preferLower = (preferredName and preferredName ~= "None") and preferredName:lower() or nil
    local bp = LocalPlayer:FindFirstChild("Backpack")
    local function scan(container, exact)
        if not container then return nil end
        for _, item in ipairs(container:GetChildren()) do
            if item:IsA("Tool") and isFoodToolName(item.Name) then
                if not exact or (preferLower and item.Name:lower():find(preferLower)) then return item end
            end
        end
        return nil
    end
    if preferLower then return scan(char, true) or scan(bp, true) or scan(char, false) or scan(bp, false) end
    return scan(char, false) or scan(bp, false)
end

local function consumeSnackTool(char, snackTool)
    if not char or not snackTool then return false end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if snackTool.Parent ~= char and hum and hum.Health > 0 then pcall(function() hum:EquipTool(snackTool) end) end
    snackTool.Parent = char
    task.wait(0.08)
    pcall(function() snackTool:Activate() end)
    local remote = SnackEatenRemote or (ReplicatedStorage:FindFirstChild("Remotes") and ReplicatedStorage.Remotes:FindFirstChild("Snack") and ReplicatedStorage.Remotes.Snack:FindFirstChild("SnackEaten"))
    if remote and remote:IsA("RemoteEvent") then pcall(function() remote:FireServer(snackTool); remote:FireServer() end) end
    return true
end

local function grabSelectedSnack(snackName, eatAfterGrab)
    if state.isGrabbingFood then return end
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not char or not hrp or not hum or hum.Health <= 0 then return end

    local targetSnack = (snackName and snackName ~= "None") and snackName or "Chips"
    local snackObj, frontPos, machinePos = getVendingSnackPart(targetSnack)
    state.isGrabbingFood = true
    local originalCF = hrp.CFrame
    state.activeMotionLockOwner = "grab_snack"

    favenAI:Try("GrabSnack:" .. targetSnack, function()
        if frontPos and machinePos then
            moveCharacterDirect(hrp, hum, CFrame.lookAt(frontPos, machinePos))
            task.wait(0.12)
        end
        local remotes = ReplicatedStorage:FindFirstChild("Remotes")
        local interact = InteractWithItem or (remotes and remotes:FindFirstChild("InteractWithItem"))
        local owned = findOwnedSnackTool(char, targetSnack)
        for attempt = 1, 3 do
            if owned then break end
            if interact and snackObj then
                if interact:IsA("RemoteFunction") then pcall(function() interact:InvokeServer(snackObj) end)
                elseif interact:IsA("RemoteEvent") then pcall(function() interact:FireServer(snackObj) end) end
            end
            fireGiverForName(targetSnack, attempt == 2)
            task.wait(0.14)
            owned = findOwnedSnackTool(char, targetSnack)
        end
        if owned then
            pcall(function() hum:EquipTool(owned) end)
            owned.Parent = char
            if eatAfterGrab then consumeSnackTool(char, owned); task.wait(0.15) end
        end
    end, false, "grab_snack_err")

    state.isGrabbingFood = false
    restoreCleanCharacterState(frontPos and (originalCF + Vector3.new(0, 1.2, 0)) or nil)
end

foodChan:Dropdown("Select Snack", { "None", "Chips", "Chocolate", "Soda" }, function(choice) state.selectedFoodItem = choice end, "pl.select_snack")
foodChan:Seperator()
foodChan:Button("Grab Item", function() task.spawn(function() grabSelectedSnack(state.selectedFoodItem, false) end) end)
foodChan:Seperator()
foodChan:Slider("Eat Below Health", 0, 100, 50, function(value) state.autoEatHealthThreshold = value end, "pl.eat_below_health")
foodChan:Seperator()
foodChan:Toggle("Auto Eat", false, function(stateVal) state.autoEatEnabled = stateVal end, "pl.auto_eat")

local function grabSingleGunAtPosition(targetPos, ignoreCooldown)
    if countOwnedFirearms() >= 2 then return false end
    if not ignoreCooldown and state.weaponCoolingDown then return false end
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not hrp then return false end

    if not ignoreCooldown then state.weaponCoolingDown = true end
    local originalCF = hrp.CFrame

    favenAI:Try("GrabGunDirect", function()
        moveCharacterDirect(hrp, hum, CFrame.new(targetPos + Vector3.new(0, 1.5, 0)))
        task.wait(0.25)
        moveCharacterDirect(hrp, hum, originalCF + Vector3.new(0, 1.5, 0))
    end, false, "grab_gun_err")

    state.notifiedNoCombatGun = false
    if not ignoreCooldown then
        task.delay(3.2, function() state.weaponCoolingDown = false end)
    end
    return true
end

-- Behind-target anchor with optional high-frequency Anti-Escapism weave
local function anchorBehindTarget(hrp, targetHrp, now, distance, heightOffset, allowEscapism)
    if not hrp or not targetHrp then return end
    cancelActiveTween("activeJitterTween")

    local lookFlat = Vector3.new(targetHrp.CFrame.LookVector.X, 0, targetHrp.CFrame.LookVector.Z)
    if lookFlat.Magnitude < 0.05 then
        lookFlat = Vector3.new(0, 0, -1)
    else
        lookFlat = lookFlat.Unit
    end

    local rightFlat = Vector3.new(-lookFlat.Z, 0, lookFlat.X)
    local baseDist = distance or 4.5
    local baseY = heightOffset or 0.9
    local lateral = 0

    if allowEscapism and state.antiEscapismEnabled then
        state.escapismPhase += 1.35
        lateral = math.sin(state.escapismPhase) * 2.4
        baseDist = math.max(2.8, baseDist - 1.2)
        baseY = baseY + (math.cos(state.escapismPhase * 1.7) * 1.1)
    elseif now - state.lastJitterTick < 0.04 then
        return
    end

    state.lastJitterTick = now
    local anchorPos = targetHrp.Position
        - (lookFlat * baseDist)
        + (rightFlat * lateral)
        + Vector3.new(0, baseY, 0)

    hrp.AssemblyLinearVelocity = Vector3.zero
    hrp.AssemblyAngularVelocity = Vector3.zero
    hrp.CFrame = CFrame.lookAt(anchorPos, targetHrp.Position)
end

trackConn(RunService.Heartbeat:Connect(function()
    local char = LocalPlayer.Character
    if not char then return end
    setEquippedToolNoCollide(char)
    local hrp = char:FindFirstChild("HumanoidRootPart")
    local hum = char:FindFirstChildOfClass("Humanoid")
    local now = tick()

    if hum and hum.Health <= 0 and state.autoRespawnEnabled then
        if now - lastAutoRespawnTick >= 2.0 then
            lastAutoRespawnTick = now
            favenAI:Try("AutoRespawn", function() LocalPlayer:LoadCharacter() end, false, "respawn_err")
        end
        return
    end

    -- Looped WalkSpeed & JumpPower (only when idle / not locked by combat or motion)
    if hum and hum.Health > 0 and not state.isExecutingTargetAction and not state.isGrabbingFood and state.activeMotionLockOwner == nil then
        if state.currentWS and hum.WalkSpeed ~= state.currentWS then
            hum.WalkSpeed = state.currentWS
        end
        if state.currentJP and hum.JumpPower ~= state.currentJP then
            hum.JumpPower = state.currentJP
        end
    end

    if state.autoReloadKeyEnabled and hum and hum.Health > 0 and now - state.lastAutoReloadPress >= 0.4 then
        for _, item in ipairs(char:GetChildren()) do
            if isFirearmTool(item) and isToolOutOfAmmo(item) then
                state.lastAutoReloadPress = now; pressReloadKeyR(); break
            end
        end
    end

    if state.autoEatEnabled and not state.isGrabbingFood and not state.isExecutingTargetAction and hum and hum.Health > 0 then
        if hum.Health <= state.autoEatHealthThreshold and now - state.lastAutoEatTick >= 1.2 then
            state.lastAutoEatTick = now
            local ownedSnack = findOwnedSnackTool(char, state.selectedFoodItem)
            task.spawn(function()
                if ownedSnack then consumeSnackTool(char, ownedSnack) else grabSelectedSnack(state.selectedFoodItem, true) end
            end)
        end
    end

    if state.keycardAuraEnabled and hrp and now - state.lastKeycardAuraTick >= 0.6 then
        state.lastKeycardAuraTick = now
        if #state.cachedKeycards == 0 and now - state.lastKeycardCacheScan >= 5 then refreshKeycardCache() end
        local remote = GiverPressed or (ReplicatedStorage:FindFirstChild("Remotes") and ReplicatedStorage.Remotes:FindFirstChild("GiverPressed"))
        for i = #state.cachedKeycards, 1, -1 do
            local obj = state.cachedKeycards[i]
            if not obj or (obj.Parent == nil and type(getnilinstances) ~= "function") then
                table.remove(state.cachedKeycards, i)
            else
                local kPos = getInstanceWorldPosition(obj)
                if kPos and (kPos - hrp.Position).Magnitude <= 24 then
                    if remote and remote:IsA("RemoteEvent") then pcall(function() remote:FireServer(obj) end) end
                    if obj:IsDescendantOf(workspace) then triggerInteract(obj) end
                end
            end
        end
    end

    if hrp and hum and hum.Health > 0 then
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
                            favenAI:Try("FistAura:" .. plr.Name, function() remote:FireServer(plr, 1, 1) end, false, "fist_aura_err")
                            hitAny = true
                        end
                    end
                end
                if hitAny then state.lastFistAuraFire = now end
            end
        end

        if state.arrestAuraEnabled then
            local hasCuffs, cuffTool = hasArrestTools(char)
            if not hasCuffs then
                state.arrestAuraEnabled = false
                pcall(function() arrestAuraToggle:Set(false) end)
                sendBadgeNotification("faven.lua", "You need to be on the Guard Team to use this!")
            else
                if cuffTool and cuffTool.Parent ~= char then cuffTool.Parent = char end
                local closestArrestPlr, bestArrestDist = nil, 5
                for _, plr in ipairs(Players:GetPlayers()) do
                    if plr ~= LocalPlayer and isInmateOrCriminal(plr) and plr.Character then
                        local pHum = plr.Character:FindFirstChildOfClass("Humanoid")
                        local pHrp = plr.Character:FindFirstChild("HumanoidRootPart")
                        if pHum and pHum.Health > 0 and pHrp then
                            local dist = (pHrp.Position - hrp.Position).Magnitude
                            if dist <= bestArrestDist then bestArrestDist = dist; closestArrestPlr = plr end
                        end
                    end
                end
                if closestArrestPlr and now - state.lastArrestAuraInvoke >= 0.2 then
                    state.lastArrestAuraInvoke = now
                    taseTargetPlayer(char, closestArrestPlr, closestArrestPlr.Character)
                    equipArrestTool(char)
                    invokeArrestPlayerRemote(closestArrestPlr, closestArrestPlr.Character, 1)
                end
            end
        end
    end

    if state.wasUnderFistAura and not state.isExecutingTargetAction and not state.isGrabbingFood and state.activeMotionLockOwner == nil then
        state.wasUnderFistAura = false
        restoreCleanCharacterState(nil)
    end

    if not state.playerConfigEnabled or (not state.autoFistEnabled and not state.autoKillEnabled and not state.autoArrestEnabled) then
        if state.isExecutingTargetAction then resetTargetState(char) end
        return
    end

    local targetPlr = state.selectedTargetPlayer
    if not targetPlr or not targetPlr.Parent or not targetPlr.Character then
        resetTargetState(char)
        return
    end

    local targetChar = targetPlr.Character
    local targetHum = targetChar:FindFirstChildOfClass("Humanoid")
    local targetHrp = targetChar:FindFirstChild("HumanoidRootPart")
    local targetTorso = targetChar:FindFirstChild("Torso") or targetChar:FindFirstChild("UpperTorso") or targetHrp

    if not targetHum or not targetHrp or not targetTorso or targetHum.Health <= 0 then
        if state.autoResetEnabled and hum and hum.Health > 0 then hum.Health = 0 end
        resetTargetState(char)
        return
    end

    if not hrp or not hum or hum.Health <= 0 then return end

    if state.forcefieldCheckEnabled and targetChar:FindFirstChildOfClass("ForceField") then
        resetTargetState(char)
        return
    end

    if state.autoArrestEnabled then
        if not hasArrestTools(char) then
            state.autoArrestEnabled = false
            pcall(function() autoArrestToggle:Set(false) end)
            sendBadgeNotification("faven.lua", "You need to be on the Guard Team to use this!")
            resetTargetState(char)
            return
        end
        if not isInmateOrCriminal(targetPlr) then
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
        sendBadgeNotification("faven.lua", "Targeting player: " .. targetPlr.Name)
    end

    hum.Sit = false
    hum:SetStateEnabled(Enum.HumanoidStateType.Seated, false)
    hum:SetStateEnabled(Enum.HumanoidStateType.Climbing, false)
    hum.PlatformStand = true
    hum.AutoRotate = false
    for _, part in ipairs(char:GetDescendants()) do
        if part:IsA("BasePart") then
            if savedCanCollide[part] == nil then savedCanCollide[part] = part.CanCollide end
            part.CanCollide = false
        end
    end

    if state.autoFistEnabled then
        state.wasUnderFistAura = true
        anchorBehindTarget(hrp, targetHrp, now, 4.2, 0.8, true)
        if now - state.lastMeleeFire >= 0.08 then
            state.lastMeleeFire = now
            favenAI:Try("AutoFist:" .. targetPlr.Name, function()
                local remote = MeleeEvent or ReplicatedStorage:FindFirstChild("meleeEvent")
                if not remote or not remote:IsA("RemoteEvent") then error("meleeEvent RemoteEvent missing") end
                remote:FireServer(targetPlr, 1, 1)
            end, false, "autofist_err")
        end
    elseif state.autoKillEnabled then
        anchorBehindTarget(hrp, targetHrp, now, 7.5, 2.0, true)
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

        if not state.isArrestingTarget and (now - state.lastInteractInvoke >= 0.35) then
            state.isArrestingTarget = true
            state.lastInteractInvoke = now
            task.spawn(function()
                taseTargetPlayer(char, targetPlr, targetChar)
                task.wait(0.16)
                equipArrestTool(char)
                local done = invokeArrestPlayerRemote(targetPlr, targetChar, 1)
                state.isArrestingTarget = false
                if done then resetTargetState(char) end
            end)
        end
    end

    if targetHum.Health <= 0 then
        if state.autoResetEnabled then hum.Health = 0 end
        resetTargetState(char)
    end
end))

-- Vehicle helpers (strictly unoccupied driver seats + verification)
local function getVehicleModelFromSeat(seat)
    if not seat then return nil end
    local carContainer = workspace:FindFirstChild("CarContainer")
    local cur = seat
    while cur and cur ~= workspace and (not carContainer or cur.Parent ~= carContainer) do
        cur = cur.Parent
    end
    return (cur and cur:IsA("Model")) and cur or seat:FindFirstAncestorOfClass("Model")
end

local function isDriverSeatAvailable(seat)
    if not seat or not seat:IsA("VehicleSeat") or not seat.Parent then return false end
    if seat.Occupant ~= nil and seat.Occupant.Parent ~= LocalPlayer.Character then return false end
    local carModel = getVehicleModelFromSeat(seat)
    if carModel then
        for _, desc in ipairs(carModel:GetDescendants()) do
            if desc:IsA("Seat") or desc:IsA("VehicleSeat") then
                if desc.Occupant and desc.Occupant.Parent ~= LocalPlayer.Character then
                    return false
                end
            end
        end
    end
    return true
end

local function findAvailableVehicleSeat(nearPos, maxDist)
    local bestSeat, bestDist = nil, maxDist or 70
    local carContainer = workspace:FindFirstChild("CarContainer")
    local function scan(root)
        if not root then return end
        for _, desc in ipairs(root:GetDescendants()) do
            if isDriverSeatAvailable(desc) then
                local d = (desc.Position - nearPos).Magnitude
                if d < bestDist then bestDist = d; bestSeat = desc end
            end
        end
    end
    scan(carContainer)
    if not bestSeat then scan(workspace) end
    return bestSeat
end

local function getAssemblyPosition(carModel, seat)
    local root = (carModel and carModel.PrimaryPart) or (seat and seat.AssemblyRootPart) or seat
    if root and root:IsA("BasePart") then
        return root.Position, root
    end
    if carModel and carModel:IsA("Model") then
        local cf = carModel:GetPivot()
        return cf.Position, nil
    end
    return nil, nil
end

local function verifyVehicleAction(tag, opts)
    opts = opts or {}
    local carModel = opts.carModel
    local seat = opts.seat
    local hum = opts.hum
    local targetRoot = opts.targetRoot
    local beforeCarPos = opts.beforeCarPos
    local beforeTargetPos = opts.beforeTargetPos
    local minCarMove = opts.minCarMove or 3.0
    local minTargetMove = opts.minTargetMove or 6.0

    local seatedOk = (hum and seat and (hum.SeatPart == seat or seat.Occupant == hum)) == true
    local occupiedByOther = seat and (not isDriverSeatAvailable(seat)) or false
    local afterCarPos, rootPart = getAssemblyPosition(carModel, seat)
    local carDelta = (beforeCarPos and afterCarPos) and (afterCarPos - beforeCarPos).Magnitude or 0
    local carSpeed = (rootPart and rootPart.AssemblyLinearVelocity.Magnitude) or 0

    local targetDelta = 0
    local targetSpeed = 0
    if targetRoot and targetRoot.Parent then
        if beforeTargetPos then
            targetDelta = (targetRoot.Position - beforeTargetPos).Magnitude
        end
        targetSpeed = targetRoot.AssemblyLinearVelocity.Magnitude
    end

    local movedCar = carDelta >= minCarMove or carSpeed >= 40
    local hitTarget = (not targetRoot) or (targetDelta >= minTargetMove or targetSpeed >= 35)

    if occupiedByOther then
        favenAI:Log("WARN", string.format("[%s] Aborted: seat became occupied by another player.", tag), true, tag .. "_occ")
        return false
    end
    if opts.requireSeated and not seatedOk then
        favenAI:Log("WARN", string.format("[%s] Failed: character did not stay seated in driver seat.", tag), true, tag .. "_seat")
        return false
    end
    if not movedCar then
        favenAI:Log("WARN", string.format("[%s] Unconfirmed: car barely moved (%.1f studs).", tag, carDelta), true, tag .. "_move")
        return false
    end
    if targetRoot and not hitTarget then
        favenAI:Log("WARN", string.format("[%s] Car moved (%.1f studs), but target barely shifted (%.1f studs, vel %.0f).", tag, carDelta, targetDelta, targetSpeed), true, tag .. "_miss")
        return false
    end

    if targetRoot then
        favenAI:Log("OK", string.format("[%s] Verified: car %.1f studs, target shifted %.1f studs (vel %.0f).", tag, carDelta, targetDelta, targetSpeed), true, tag .. "_ok")
    else
        favenAI:Log("OK", string.format("[%s] Verified: seated=%s, car moved %.1f studs.", tag, tostring(seatedOk), carDelta), true, tag .. "_ok")
    end
    return true
end

local function pivotVehicleAssembly(carModel, seat, targetCF)
    if carModel and carModel:IsA("Model") then
        pcall(function() carModel:PivotTo(targetCF) end)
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
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local currentSeat = hum and hum.SeatPart
    if currentSeat and isDriverSeatAvailable(currentSeat) then
        return getVehicleModelFromSeat(currentSeat), currentSeat
    end

    if type(spawnAndEnterCarRef) == "function" then
        local seated = spawnAndEnterCarRef()
        if seated then
            local seat = hum and hum.SeatPart
            if seat and isDriverSeatAvailable(seat) then
                return getVehicleModelFromSeat(seat), seat
            end
        end
    end

    local seat = findAvailableVehicleSeat(originPos, 45)
    if seat and isDriverSeatAvailable(seat) then
        return getVehicleModelFromSeat(seat), seat
    end
    return nil, nil
end

do
    local FLYING = false
    local vehicleflyspeed = 1
    local flyKeyDown, flyKeyUp

    local function getRoot(char)
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        return hum and hum.RootPart or nil
    end

    local function sFLY(vfly)
        local char = LocalPlayer.Character or LocalPlayer.CharacterAdded:Wait()
        local humanoid = char:FindFirstChildOfClass("Humanoid")
        if flyKeyDown or flyKeyUp then
            if flyKeyDown then flyKeyDown:Disconnect() end
            if flyKeyUp then flyKeyUp:Disconnect() end
        end
        local T = getRoot(char)
        if not T then return end
        local CONTROL = { F = 0, B = 0, L = 0, R = 0, Q = 0, E = 0 }
        local lCONTROL = { F = 0, B = 0, L = 0, R = 0, Q = 0, E = 0 }
        local SPEED = 0

        local function FLY()
            FLYING = true
            local BG = Instance.new("BodyGyro")
            local BV = Instance.new("BodyVelocity")
            BG.P = 9e4; BG.Parent = T; BV.Parent = T
            BG.MaxTorque = Vector3.new(9e9, 9e9, 9e9); BG.CFrame = T.CFrame
            BV.Velocity = Vector3.zero; BV.MaxForce = Vector3.new(9e9, 9e9, 9e9)

            task.spawn(function()
                repeat task.wait()
                    local camera = workspace.CurrentCamera
                    if not vfly and humanoid then humanoid.PlatformStand = true end
                    local hasInput = ((CONTROL.L + CONTROL.R) ~= 0) or ((CONTROL.F + CONTROL.B) ~= 0) or ((CONTROL.Q + CONTROL.E) ~= 0)
                    SPEED = hasInput and (50 * vehicleflyspeed) or 0
                    if hasInput and camera then
                        BV.Velocity = (((camera.CFrame.LookVector * (CONTROL.F + CONTROL.B)) +
                            ((camera.CFrame * CFrame.new(CONTROL.L + CONTROL.R, 0, 0).p) - camera.CFrame.p)) * SPEED) +
                            (Vector3.new(0, 1, 0) * (CONTROL.Q + CONTROL.E) * SPEED)
                        lCONTROL = { F = CONTROL.F, B = CONTROL.B, L = CONTROL.L, R = CONTROL.R, Q = CONTROL.Q, E = CONTROL.E }
                    elseif SPEED ~= 0 and camera then
                        BV.Velocity = (((camera.CFrame.LookVector * (lCONTROL.F + lCONTROL.B)) +
                            ((camera.CFrame * CFrame.new(lCONTROL.L + lCONTROL.R, 0, 0).p) - camera.CFrame.p)) * SPEED) +
                            (Vector3.new(0, 1, 0) * (lCONTROL.Q + lCONTROL.E) * SPEED)
                    else
                        BV.Velocity = Vector3.zero
                    end
                    if camera then BG.CFrame = camera.CFrame end
                until not FLYING
                BG:Destroy(); BV:Destroy()
                if humanoid then humanoid.PlatformStand = false end
            end)
        end

        flyKeyDown = UserInputService.InputBegan:Connect(function(input, processed)
            if processed then return end
            if input.KeyCode == Enum.KeyCode.W then CONTROL.F = 1
            elseif input.KeyCode == Enum.KeyCode.S then CONTROL.B = -1
            elseif input.KeyCode == Enum.KeyCode.A then CONTROL.L = -1
            elseif input.KeyCode == Enum.KeyCode.D then CONTROL.R = 1
            elseif input.KeyCode == Enum.KeyCode.Q then CONTROL.Q = -1
            elseif input.KeyCode == Enum.KeyCode.E then CONTROL.E = 1 end
        end)
        flyKeyUp = UserInputService.InputEnded:Connect(function(input, processed)
            if processed then return end
            if input.KeyCode == Enum.KeyCode.W then CONTROL.F = 0
            elseif input.KeyCode == Enum.KeyCode.S then CONTROL.B = 0
            elseif input.KeyCode == Enum.KeyCode.A then CONTROL.L = 0
            elseif input.KeyCode == Enum.KeyCode.D then CONTROL.R = 0
            elseif input.KeyCode == Enum.KeyCode.Q then CONTROL.Q = 0
            elseif input.KeyCode == Enum.KeyCode.E then CONTROL.E = 0 end
        end)
        FLY()
    end

    local function NOFLY()
        FLYING = false
        if flyKeyDown then flyKeyDown:Disconnect(); flyKeyDown = nil end
        if flyKeyUp then flyKeyUp:Disconnect(); flyKeyUp = nil end
        local hum = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
        if hum then hum.PlatformStand = false end
    end

    onCleanup(NOFLY)
    vehicleChannel:Toggle("Vehicle Fly", false, function(bool) NOFLY(); if bool then task.wait(); sFLY(true) end end, "pl.vehicle_fly")
    vehicleChannel:Seperator()
    vehicleChannel:Toggle("Character Fly", false, function(bool) NOFLY(); if bool then task.wait(); sFLY(false) end end, "pl.character_fly")
    vehicleChannel:Seperator()
    vehicleChannel:Slider("Vehicle Speed", 1, 18, 1, function(value) vehicleflyspeed = value end, "pl.vehicle_speed")
    vehicleChannel:Seperator()

    local vehicleFloatEnabled = false
    local floatPlatform = nil
    local floatDeckY = nil
    local cachedFloatSeat = nil
    local cachedFloatCar = nil
    local lastFloatScan = 0

    local function destroyFloatPlatform()
        floatDeckY = nil; cachedFloatSeat = nil; cachedFloatCar = nil
        if floatPlatform then pcall(function() floatPlatform:Destroy() end); floatPlatform = nil end
    end

    state.disableVehicleFloatCallback = function()
        vehicleFloatEnabled = false
        destroyFloatPlatform()
    end

    onCleanup(state.disableVehicleFloatCallback)

    vehicleChannel:Toggle("Vehicle Float", false, function(stateVal)
        vehicleFloatEnabled = stateVal
        if not stateVal then destroyFloatPlatform() end
    end, "pl.vehicle_float")

    trackConn(UserInputService.InputBegan:Connect(function(input, processed)
        if processed or not vehicleFloatEnabled or not floatDeckY then return end
        if input.KeyCode == Enum.KeyCode.Q then floatDeckY += 3
        elseif input.KeyCode == Enum.KeyCode.E then floatDeckY -= 3 end
    end))

    trackConn(RunService.Heartbeat:Connect(function()
        if not vehicleFloatEnabled then return end
        local char = LocalPlayer.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if not hrp or not hum then return end

        local seat = hum.SeatPart
        if seat and not seat:IsA("VehicleSeat") then seat = nil end
        local now = tick()
        if seat then
            cachedFloatSeat = seat
        elseif now - lastFloatScan >= 0.5 then
            lastFloatScan = now
            if cachedFloatSeat and cachedFloatSeat.Parent and cachedFloatSeat.Occupant == hum then
                seat = cachedFloatSeat
            else
                seat = findAvailableVehicleSeat(hrp.Position, 12)
                cachedFloatSeat = seat
            end
        end

        local supportCenter = seat and seat.Position or hrp.Position
        local supportBottomY = supportCenter.Y - (seat and 2.1 or 3.0)
        if seat then
            if not cachedFloatCar or not cachedFloatCar.Parent or not seat:IsDescendantOf(cachedFloatCar) then
                cachedFloatCar = getVehicleModelFromSeat(seat)
            end
            if cachedFloatCar and cachedFloatCar:IsA("Model") then
                local cf, size = cachedFloatCar:GetBoundingBox()
                supportCenter = cf.Position; supportBottomY = cf.Position.Y - (size.Y * 0.5)
            end
        end

        if not floatDeckY then floatDeckY = supportBottomY + 1.8 end
        if not floatPlatform or not floatPlatform.Parent then
            floatPlatform = Instance.new("Part")
            floatPlatform.Name = "FavenVehicleFloatPart"
            floatPlatform.Size = Vector3.new(72, 1.5, 72)
            floatPlatform.Transparency = 0.65; floatPlatform.Material = Enum.Material.SmoothPlastic
            floatPlatform.Anchored = true; floatPlatform.CanCollide = true; floatPlatform.Parent = workspace
        end
        floatPlatform.CFrame = CFrame.new(supportCenter.X, floatDeckY - 0.75, supportCenter.Z)
    end))

    vehicleChannel:Seperator()
    vehicleChannel:Button("Grab Vehicle", function()
        task.spawn(function()
            local char = LocalPlayer.Character
            local hrp = char and char:FindFirstChild("HumanoidRootPart")
            local hum = char and char:FindFirstChildOfClass("Humanoid")
            if not char or not hrp or not hum then return end

            if state.disableVehicleFloatCallback then state.disableVehicleFloatCallback() end
            local savedCF = hrp.CFrame
            state.activeMotionLockOwner = "grab_vehicle"

            local carModel, seat = acquireVehicleBySpawnerFlow(savedCF.Position)
            if not seat or not isDriverSeatAvailable(seat) then
                restoreCleanCharacterState(nil)
                favenAI:Log("WARN", "No unoccupied vehicle seat available.", true, "grab_veh_none")
                return
            end

            local beforeCarPos = select(1, getAssemblyPosition(carModel, seat))
            local dropPos = savedCF.Position + (savedCF.LookVector * 9) + Vector3.new(0, 2.5, 0)
            local dropCF = CFrame.lookAt(dropPos, savedCF.Position + Vector3.new(0, 2.5, 0))
            local rootPart = pivotVehicleAssembly(carModel, seat, dropCF)
            if rootPart and rootPart:IsA("BasePart") then
                rootPart.AssemblyLinearVelocity = Vector3.zero
                rootPart.AssemblyAngularVelocity = Vector3.zero
            end

            task.wait(0.18)
            verifyVehicleAction("GrabVehicle", {
                carModel = carModel,
                seat = seat,
                hum = hum,
                beforeCarPos = beforeCarPos,
                requireSeated = true,
                minCarMove = 2.5,
            })

            hum.Sit = false
            task.wait(0.08)
            moveCharacterDirect(hrp, hum, savedCF + Vector3.new(0, 2.0, 0))
        end)
    end)
end

do
    local flingTargetPlayer = nil
    local flingToggleEnabled = false
    local flingStarting = false
    local flingLaunching = false
    local flingPredictionScale = 0.10
    local flingConn, flingExitConn, flingDiedConn
    local savedFlingCFrame = nil

    local function getPartOrModelPosition(obj)
        if not obj then return nil end
        if obj:IsA("BasePart") then return obj.Position end
        if obj:IsA("Model") then
            if obj.PrimaryPart then return obj.PrimaryPart.Position end
            local part = obj:FindFirstChildWhichIsA("BasePart", true)
            return part and part.Position or nil
        end
        return nil
    end

    local function getClosestCarSpawner(fromPos)
        local buttonsFolder = workspace:FindFirstChild("Prison_ITEMS") and workspace.Prison_ITEMS:FindFirstChild("buttons")
        if not buttonsFolder then return nil, nil end
        local bestItem, bestPos, bestDist = nil, nil, math.huge
        for _, desc in ipairs(buttonsFolder:GetDescendants()) do
            if desc.Name == "Car Spawner" then
                local pos = getPartOrModelPosition(desc)
                if pos then
                    local d = (pos - fromPos).Magnitude
                    if d < bestDist then bestDist = d; bestItem = desc; bestPos = pos end
                end
            end
        end
        return bestItem, bestPos
    end

    local function sitInSeat(hum, root, seat)
        if not hum or not root or not seat or not isDriverSeatAvailable(seat) then return false end
        hum.Sit = false; hum.PlatformStand = false
        root.CFrame = seat.CFrame + Vector3.new(0, 2.2, 0)
        task.wait(0.05)
        pcall(function() seat:Sit(hum) end)
        for _ = 1, 10 do
            if hum.SeatPart == seat or seat.Occupant == hum then return true end
            task.wait(0.05)
        end
        return hum.SeatPart == seat
    end

    local function spawnAndEnterCar()
        local char = LocalPlayer.Character
        local root = char and char:FindFirstChild("HumanoidRootPart")
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if not char or not root or not hum then return false end

        local existingSeat = findAvailableVehicleSeat(root.Position, 55)
        if existingSeat and sitInSeat(hum, root, existingSeat) then return true end

        local spawner, spawnerPos = getClosestCarSpawner(root.Position)
        if not spawner or not spawnerPos then return false end

        local dir = root.Position - spawnerPos
        local flatDir = Vector3.new(dir.X, 0, dir.Z)
        flatDir = flatDir.Magnitude > 0.1 and flatDir.Unit or Vector3.new(0, 0, 1)
        root.CFrame = CFrame.new(spawnerPos + (flatDir * 4.5) + Vector3.new(0, 2, 0), spawnerPos)
        task.wait(0.15)

        local remotes = ReplicatedStorage:FindFirstChild("Remotes")
        local interact = InteractWithItem or (remotes and remotes:FindFirstChild("InteractWithItem"))
        if interact and interact:IsA("RemoteFunction") then
            pcall(function() interact:InvokeServer(spawner) end)
        end

        local deadline = tick() + 3.5
        while tick() < deadline do
            local seat = findAvailableVehicleSeat(root.Position, 75)
            if seat and sitInSeat(hum, root, seat) then return true end
            task.wait(0.15)
        end
        return false
    end

    spawnAndEnterCarRef = spawnAndEnterCar

    local function getSeatedVehicleModelAndRoot(char)
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        local seat = hum and hum.SeatPart
        if not seat or not seat:IsA("VehicleSeat") then return nil, nil, nil end
        local car = getVehicleModelFromSeat(seat)
        local root = (car and car.PrimaryPart) or seat.AssemblyRootPart or seat
        return car, root, seat
    end

    local function stopFlingLoop(restorePos)
        flingToggleEnabled = false; flingStarting = false; flingLaunching = false
        for _, conn in ipairs({ flingConn, flingExitConn, flingDiedConn }) do
            if conn then conn:Disconnect() end
        end
        flingConn, flingExitConn, flingDiedConn = nil, nil, nil
        local returnCF = (restorePos and savedFlingCFrame) and (savedFlingCFrame + Vector3.new(0, 2, 0)) or nil
        savedFlingCFrame = nil
        restoreCleanCharacterState(returnCF)
    end

    onCleanup(function()
        flingTargetPlayer = nil
        clearTextboxControl(flingTargetTextbox)
        stopFlingLoop(false)
    end)

    local function applySpeedingTrainRam(carModel, strikePart, seat, curHum, targetRoot)
        if not strikePart or not targetRoot or flingLaunching then return end
        local predicted = targetRoot.Position + (targetRoot.AssemblyLinearVelocity * flingPredictionScale)
        local delta = Vector3.new(predicted.X - strikePart.Position.X, 0, predicted.Z - strikePart.Position.Z)
        local dist = delta.Magnitude
        local dir = dist > 0.2 and delta.Unit or Vector3.new(0, 0, -1)

        local stagingCF = CFrame.lookAt(
            Vector3.new(strikePart.Position.X, targetRoot.Position.Y + 0.6, strikePart.Position.Z),
            Vector3.new(predicted.X, targetRoot.Position.Y + 0.6, predicted.Z)
        )
        pivotVehicleAssembly(carModel, strikePart, stagingCF)

        local speed = math.clamp(dist * 28, 220, 360)
        strikePart.AssemblyLinearVelocity = dir * speed

        if dist <= 11 then
            flingLaunching = true
            local returnCF = savedFlingCFrame
            local beforeCarPos = select(1, getAssemblyPosition(carModel, seat))
            local beforeTargetPos = targetRoot.Position
            task.spawn(function()
                local t0 = os.clock()
                while os.clock() - t0 < 0.28 and strikePart and strikePart.Parent do
                    strikePart.AssemblyLinearVelocity = (dir * 480) + Vector3.new(0, 14, 0)
                    task.wait(0.03)
                end

                verifyVehicleAction("HuntFling", {
                    carModel = carModel,
                    seat = seat,
                    hum = curHum,
                    targetRoot = targetRoot,
                    beforeCarPos = beforeCarPos,
                    beforeTargetPos = beforeTargetPos,
                    minCarMove = 6,
                    minTargetMove = 7,
                })

                if curHum then curHum.Sit = false end
                task.wait(0.06)
                stopFlingLoop(false)
                local curChar = LocalPlayer.Character
                local curHrp = curChar and curChar:FindFirstChild("HumanoidRootPart")
                if returnCF and curHrp then
                    moveCharacterDirect(curHrp, curHum, returnCF + Vector3.new(0, 2.0, 0))
                end
            end)
        end
    end

    local function startFlingLoop()
        if flingStarting then return end
        stopFlingLoop(false)
        if state.disableVehicleFloatCallback then state.disableVehicleFloatCallback() end

        if not flingTargetPlayer or not flingTargetPlayer.Parent then
            favenAI:Log("WARN", "Select a target player in Fling first.", true, "fling_no_plr")
            return
        end

        local char = LocalPlayer.Character
        local root = char and char:FindFirstChild("HumanoidRootPart")
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if not char or not root or not hum or hum.Health <= 0 then return end

        flingToggleEnabled = true; flingStarting = true
        savedFlingCFrame = root.CFrame

        task.spawn(function()
            if not hum.SeatPart then
                local seated = spawnAndEnterCar()
                if not seated or not flingToggleEnabled then
                    favenAI:Log("WARN", "No unoccupied vehicle seat found; Fling cancelled.", true, "fling_no_seat")
                    stopFlingLoop(true)
                    return
                end
            end
            flingStarting = false
            if not flingToggleEnabled then return end

            flingExitConn = hum:GetPropertyChangedSignal("SeatPart"):Connect(function()
                if flingToggleEnabled and not flingLaunching and not hum.SeatPart then stopFlingLoop(true) end
            end)
            flingDiedConn = hum.Died:Connect(function()
                if flingToggleEnabled then stopFlingLoop(false) end
            end)

            flingConn = RunService.Heartbeat:Connect(function()
                if not flingToggleEnabled then stopFlingLoop(true); return end
                if not flingTargetPlayer or not flingTargetPlayer.Parent or not Players:FindFirstChild(flingTargetPlayer.Name) then
                    stopFlingLoop(true); return
                end
                local curChar = LocalPlayer.Character
                local curRoot = curChar and curChar:FindFirstChild("HumanoidRootPart")
                local curHum = curChar and curChar:FindFirstChildOfClass("Humanoid")
                if not curChar or not curRoot or not curHum or curHum.Health <= 0 then stopFlingLoop(false); return end

                local tChar = flingTargetPlayer.Character
                local tRoot = tChar and tChar:FindFirstChild("HumanoidRootPart")
                local tHum = tChar and tChar:FindFirstChildOfClass("Humanoid")
                if not tChar or not tRoot or (tHum and tHum.Health <= 0) then return end

                local carModel, strikePart, seat = getSeatedVehicleModelAndRoot(curChar)
                if not strikePart then return end
                applySpeedingTrainRam(carModel, strikePart, seat, curHum, tRoot)
            end)
        end)
    end

    flingTargetTextbox = flingChan:Textbox("Fling Target", "Enter PlayerName", true, function(text)
        local matched = findPlayerByNameOrDisplay(text)
        flingTargetPlayer = matched
        if matched then
            sendBadgeNotification("faven.lua", string.format("Fling target: %s (@%s)", matched.DisplayName, matched.Name))
        elseif text ~= "" then
            sendBadgeNotification("faven.lua", "Player not found: " .. tostring(text))
        end
    end)
    flingChan:Seperator()

    flingChan:Toggle("Hunt & Fling Target", false, function(stateVal)
        if stateVal then startFlingLoop() else stopFlingLoop(true) end
    end, "pl.hunt_fling")
    flingChan:Seperator()

    flingChan:Button("Reset Character", function()
        stopFlingLoop(false)
        local hum = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
        if hum then hum.Health = 0 end
    end)
    flingChan:Seperator()

    flingChan:Button("Throw Vehicle", function()
        task.spawn(function()
            local targetPlr = flingTargetPlayer
            if not targetPlr or not targetPlr.Parent or not Players:FindFirstChild(targetPlr.Name) then
                favenAI:Log("WARN", "Select a valid Fling Target first.", true, "throw_veh_no_target")
                return
            end
            local tRoot = targetPlr.Character and targetPlr.Character:FindFirstChild("HumanoidRootPart")
            local char = LocalPlayer.Character
            local hrp = char and char:FindFirstChild("HumanoidRootPart")
            local hum = char and char:FindFirstChildOfClass("Humanoid")
            if not tRoot or not char or not hrp or not hum or hum.Health <= 0 then return end

            if state.disableVehicleFloatCallback then state.disableVehicleFloatCallback() end
            local savedCF = hrp.CFrame
            state.activeMotionLockOwner = "throw_vehicle"

            local carModel, seat = acquireVehicleBySpawnerFlow(savedCF.Position)
            if not seat or not isDriverSeatAvailable(seat) then
                restoreCleanCharacterState(nil)
                favenAI:Log("WARN", "No unoccupied vehicle seat to throw.", true, "throw_veh_no_car")
                return
            end

            local beforeCarPos = select(1, getAssemblyPosition(carModel, seat))
            local beforeTargetPos = tRoot.Position
            local predicted = tRoot.Position + (tRoot.AssemblyLinearVelocity * 0.14)
            local flatDelta = Vector3.new(predicted.X - hrp.Position.X, 0, predicted.Z - hrp.Position.Z)
            local flatDir = flatDelta.Magnitude > 0.2 and flatDelta.Unit or Vector3.new(0, 0, -1)

            local launchOrigin = predicted - (flatDir * 16) + Vector3.new(0, 1.5, 0)
            local strikePart = pivotVehicleAssembly(carModel, seat, CFrame.lookAt(launchOrigin, predicted + Vector3.new(0, 1.0, 0)))

            local t0 = os.clock()
            while os.clock() - t0 < 0.26 and strikePart and strikePart:IsA("BasePart") do
                strikePart.AssemblyLinearVelocity = (flatDir * 480) + Vector3.new(0, 16, 0)
                strikePart.AssemblyAngularVelocity = Vector3.zero
                task.wait(0.03)
            end

            verifyVehicleAction("ThrowVehicle", {
                carModel = carModel,
                seat = seat,
                hum = hum,
                targetRoot = tRoot,
                beforeCarPos = beforeCarPos,
                beforeTargetPos = beforeTargetPos,
                minCarMove = 8,
                minTargetMove = 7,
            })

            hum.Sit = false
            task.wait(0.06)
            moveCharacterDirect(hrp, hum, savedCF + Vector3.new(0, 2.0, 0))
        end)
    end)

    trackConn(Players.PlayerRemoving:Connect(function(plr)
        if flingTargetPlayer == plr then
            flingTargetPlayer = nil
            clearTextboxControl(flingTargetTextbox)
            stopFlingLoop(true)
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
        "Town Store", "Secret Highway Room", "Cells", "Guard Room", "Waiting Room", "Waiting Room 2",
        "Cafeteria", "Cafeteria Inside", "Yard", "Yard Tower", "Roof", "Crim Base", "Secret Room",
        "Sniper Tower", "Sewer", "Sewer 2", "Neutral Spawn"
    }
    local selectedTeleportLocation = teleportOptions[1]
    local globalTeleportMethod = "CFrame"
    local isCoolingDown = false
    local customSpawnCF = nil

    trackConn(LocalPlayer.CharacterAdded:Connect(function(char)
        if not customSpawnCF then return end
        task.wait(0.5)
        local hrp = char:WaitForChild("HumanoidRootPart", 5)
        if hrp then hrp.CFrame = customSpawnCF + Vector3.new(0, 3, 0) end
    end))

    local function executeTeleport(cf)
        if not cf or isCoolingDown then return end
        local char = LocalPlayer.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if not hrp then return end

        if state.disableVehicleFloatCallback then state.disableVehicleFloatCallback() end
        if globalTeleportMethod == "Tween" then
            cancelActiveTween("activeJitterTween")
            local t = TweenService:Create(hrp, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingStyle.Out), { CFrame = cf + Vector3.new(0, 3, 0) })
            state.activeMoveTween = t
            t:Play()
            t.Completed:Wait()
            moveCharacterDirect(hrp, hum, cf + Vector3.new(0, 3, 0))
        else
            moveCharacterDirect(hrp, hum, cf + Vector3.new(0, 3, 0))
        end

        isCoolingDown = true
        task.delay(1.5, function() isCoolingDown = false end)
    end

    local tpDropdown = tpChannel:Dropdown("Select Location", teleportOptions, function(choice) selectedTeleportLocation = choice end, "pl.tp_location")
    tpChannel:Seperator()
    tpChannel:Button("Teleport to Location", function()
        if selectedTeleportLocation and teleportList[selectedTeleportLocation] then executeTeleport(teleportList[selectedTeleportLocation]) end
    end)
    tpChannel:Seperator()
    tpChannel:Button("Method: CFrame (Instant)", function() globalTeleportMethod = "CFrame"; favenAI:Log("INFO", "Teleport Method set to CFrame", true, "tp_method_cf") end)
    tpChannel:Seperator()
    tpChannel:Button("Method: Tween (Smooth)", function() globalTeleportMethod = "Tween"; favenAI:Log("INFO", "Teleport Method set to Tween", true, "tp_method_tw") end)
    tpChannel:Seperator()
    tpChannel:Button("Set Spawn Point", function()
        local hrp = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
        if hrp then customSpawnCF = hrp.CFrame; favenAI:Log("INFO", "Custom spawn point saved", true, "spawn_saved") end
    end)
    tpChannel:Seperator()
    tpChannel:Button("Add Custom CFrame Point", function()
        local hrp = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
        if not hrp then return end
        local name = "Custom_" .. tostring(math.random(1000, 9999))
        teleportList[name] = hrp.CFrame; table.insert(teleportOptions, name); selectedTeleportLocation = name
        pcall(function() tpDropdown:Add(name) end)
        favenAI:Log("INFO", "Added custom location: " .. name, true, "custom_tp_" .. name)
    end)
end

do
    local weaponLocations = {
        ["MP5 Guards"] = { pos = Vector3.new(813, 97, 2229), kw = { "mp5" }, passId = nil },
        ["Remington 870 Guards"] = { pos = Vector3.new(820, 97, 2229), kw = { "remington 870", "remington" }, passId = nil },
        ["M4A1 Guards"] = { pos = Vector3.new(847, 97, 2229), kw = { "m4a1" }, passId = 643697197 },
        ["M700 Guards"] = { pos = Vector3.new(835, 97, 2229), kw = { "m700" }, passId = nil },
        ["Remington 870 Crims"] = { pos = Vector3.new(-938, 91, 2039), kw = { "remington 870", "remington" }, passId = nil },
        ["AK-47 Crims"] = { pos = Vector3.new(-931, 91, 2039), kw = { "ak-47", "ak47" }, passId = nil },
        ["M700 Crims"] = { pos = Vector3.new(-920, 91, 2036), kw = { "m700" }, passId = nil },
        ["FAL Crims"] = { pos = Vector3.new(-902, 91, 2047), kw = { "fal" }, passId = 1443271 }
    }

    local weaponNames = {}
    for name in pairs(weaponLocations) do table.insert(weaponNames, name) end

    weaponTeleportsChan:Dropdown("Pick A Weapon", weaponNames, function(choice) state.selectedWeapon = choice end, "pl.pick_weapon")
    weaponTeleportsChan:Seperator()

    local function getClosestWeaponCandidate(hrp)
        local bestEntry = nil
        local bestScore = math.huge
        for name, info in pairs(weaponLocations) do
            local allowed = (info.passId == nil) or ownsGamePass(info.passId)
            if allowed and not hasWeaponMatchingKeywords(info.kw) then
                local dist = (info.pos - hrp.Position).Magnitude
                local effectiveDist = (info.passId and dist <= 65) and (dist * 0.35) or dist
                if effectiveDist < bestScore then
                    bestScore = effectiveDist
                    bestEntry = { name = name, info = info }
                end
            end
        end
        return bestEntry
    end

    local function runAutoGrabSequence()
        if state.autoGrabRunning then return end
        state.autoGrabRunning = true

        favenAI:Try("AutoGrabSequence", function()
            while state.autoGrabWeaponsEnabled do
                local char = LocalPlayer.Character
                local hrp = char and char:FindFirstChild("HumanoidRootPart")
                local hum = char and char:FindFirstChildOfClass("Humanoid")
                if not char or not hrp or not hum or hum.Health <= 0 then
                    task.wait(0.25)
                    continue
                end

                if countOwnedFirearms() >= 2 then
                    task.wait(0.8)
                    continue
                end

                local candidate = getClosestWeaponCandidate(hrp)
                if candidate and not state.weaponCoolingDown then
                    grabSingleGunAtPosition(candidate.info.pos, false)
                end
                task.wait(0.6)
            end
        end, false, "autograb_loop_err")

        state.weaponCoolingDown = false
        state.autoGrabRunning = false
    end

    weaponTeleportsChan:Toggle("Auto Grab Weapons", false, function(stateVal)
        state.autoGrabWeaponsEnabled = stateVal
        if stateVal then task.spawn(runAutoGrabSequence) end
    end, "pl.auto_grab_weapons")
    weaponTeleportsChan:Seperator()

    weaponTeleportsChan:Button("Grab Guns", function()
        local entry = state.selectedWeapon and weaponLocations[state.selectedWeapon]
        if entry then task.spawn(function() grabSingleGunAtPosition(entry.pos, true) end) end
    end)
end

do
    aimSettingsChannel:Dropdown("Aimlock Mode", { "None", "All Teams Aimlock", "Guard/Crim Aimlock" }, function(choice) state.aimlockMode = choice end, "pl.aimlock_mode")
    aimSettingsChannel:Seperator()
    aimSettingsChannel:Textbox("Aimlock Keybind", "Type key (e.g. Q, E, F)", false, function(text)
        local keyName = text:upper()
        if Enum.KeyCode[keyName] then
            state.aimlockKey = Enum.KeyCode[keyName]
            favenAI:Log("INFO", "Keybind changed to " .. keyName, true, "keybind_" .. keyName)
        end
    end, "pl.aimlock_keybind")
    aimSettingsChannel:Seperator()

    trackConn(UserInputService.InputBegan:Connect(function(input, gameProcessed)
        if gameProcessed then return end
        if input.KeyCode == state.aimlockKey and state.aimlockMode ~= "None" then
            state.aiming = not state.aiming
            toggleSound:Play()
            favenAI:Log("INFO", "Aimlock is " .. (state.aiming and "On" or "Off"), true, "aimlock_toggle")
        end
    end))
    aimSettingsChannel:Seperator()

    local triggerbotEnabled = false
    local triggerbotRange = 250
    local lastTriggerbotFire = 0

    aimSettingsChannel:Toggle("Triggerbot", false, function(stateVal) triggerbotEnabled = stateVal end, "pl.triggerbot")
    aimSettingsChannel:Seperator()
    aimSettingsChannel:Slider("Triggerbot Range", 100, 500, 250, function(value) triggerbotRange = value end, "pl.triggerbot_range")

    local function getClosestEnemyInRange(hrp, maxRange)
        local bestPart, bestDist = nil, maxRange or triggerbotRange
        for _, plr in ipairs(Players:GetPlayers()) do
            if IsValidTarget(plr, true) and plr.Character then
                local aimPart = plr.Character:FindFirstChild("Head") or plr.Character:FindFirstChild("Torso") or plr.Character:FindFirstChild("UpperTorso")
                if aimPart then
                    local dist = (aimPart.Position - hrp.Position).Magnitude
                    if dist <= bestDist then bestDist = dist; bestPart = aimPart end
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
    weaponModsChan:Toggle("Auto Reload (Press R)", false, function(stateVal) state.autoReloadKeyEnabled = stateVal end, "pl.auto_reload")
    weaponModsChan:Seperator()
    weaponModsChan:Button("Automatic Weapon", function() favenAI:ApplyWeaponMods(LocalPlayer.Character, false, state.autoFastFireEnabled, true, true) end)
    weaponModsChan:Seperator()
    weaponModsChan:Slider("Fire Rate (RPS)", 1, 30, 15, function(value)
        state.weaponFireRate = value
        if state.autoFastFireEnabled then favenAI:ApplyWeaponMods(LocalPlayer.Character, false, true, false, false) end
    end, "pl.fire_rate")
    weaponModsChan:Seperator()
    weaponModsChan:Toggle("Auto Fast Fire", false, function(stateVal)
        state.autoFastFireEnabled = stateVal
        if stateVal then favenAI:ApplyWeaponMods(LocalPlayer.Character, false, true, true, true) end
    end, "pl.auto_fast_fire")
    weaponModsChan:Seperator()
    weaponModsChan:Toggle("No Spread", false, function(stateVal)
        state.noSpreadEnabled = stateVal
        if stateVal and LocalPlayer.Character then favenAI:ApplyWeaponMods(LocalPlayer.Character, false, false, true, false) end
    end, "pl.no_spread")
    weaponModsChan:Seperator()
    weaponModsChan:Button("Apply Fire Rate Now", function() favenAI:ApplyWeaponMods(LocalPlayer.Character, false, true, true, false) end)
    weaponModsChan:Seperator()
    weaponModsChan:Button("Inspect Equipped Weapon", function()
        local tool = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Tool")
        favenAI:InspectTool(tool)
    end)
    weaponModsChan:Seperator()
    weaponModsChan:Button("Print Diagnostic Log", function() favenAI:PrintDiagnostics() end)
    weaponModsChan:Seperator()

    local noCollideToolsEnabled = false
    weaponModsChan:Toggle("NoCollide Tools", false, function(stateVal) noCollideToolsEnabled = stateVal end, "pl.nocollide_tools")

    local function applyToolNoCollide(tool)
        if not tool or not tool:IsA("Tool") then return end
        for _, obj in ipairs(tool:GetDescendants()) do
            if obj:IsA("BasePart") and obj.CanCollide then obj.CanCollide = false end
        end
    end

    trackConn(RunService.Heartbeat:Connect(function()
        if (state.autoFastFireEnabled or state.noSpreadEnabled) and not state.isApplyingWeaponMods and LocalPlayer.Character then
            for _, tbl in ipairs(state.cachedWeaponTables) do
                patchWeaponTableSafe(tbl, false, state.autoFastFireEnabled, false, {}, 0)
            end
        end
        if not noCollideToolsEnabled then return end
        for _, container in ipairs({ LocalPlayer.Character, LocalPlayer:FindFirstChild("Backpack") }) do
            if container then
                for _, item in ipairs(container:GetChildren()) do
                    if item:IsA("Tool") then applyToolNoCollide(item) end
                end
            end
        end
    end))
end

do
    onCleanup(function()
        if _G.AntiAFKConnection then _G.AntiAFKConnection:Disconnect(); _G.AntiAFKConnection = nil end
    end)
    settingsChannel:Toggle("Anti AFK", false, function(bool)
        if _G.AntiAFKConnection then _G.AntiAFKConnection:Disconnect(); _G.AntiAFKConnection = nil end
        if bool then
            _G.AntiAFKConnection = LocalPlayer.Idled:Connect(function()
                game:GetService("VirtualUser"):Button2Down(Vector2.new(), workspace.CurrentCamera.CFrame)
                task.wait(1)
                game:GetService("VirtualUser"):Button2Up(Vector2.new(), workspace.CurrentCamera.CFrame)
            end)
        end
    end, "pl.anti_afk")
    settingsChannel:Seperator()

    local fullbrightLoop = nil
    onCleanup(function() if fullbrightLoop then fullbrightLoop:Disconnect(); fullbrightLoop = nil end end)

    settingsChannel:Toggle("Loop Day", false, function(bool)
        if fullbrightLoop then fullbrightLoop:Disconnect(); fullbrightLoop = nil end
        if bool then
            fullbrightLoop = RunService.RenderStepped:Connect(function()
                Lighting.Brightness = 2; Lighting.ClockTime = 14; Lighting.FogEnd = 100000
                Lighting.GlobalShadows = false; Lighting.OutdoorAmbient = Color3.fromRGB(128, 128, 128)
            end)
        end
    end, "pl.loop_day")
    settingsChannel:Seperator()

    settingsChannel:Button("Boost FPS", function()
        favenAI:Try("BoostFPS", function()
            local Terrain = workspace:FindFirstChildOfClass("Terrain")
            for _, obj in ipairs(workspace:GetDescendants()) do
                if obj:IsA("BasePart") then obj.Material = Enum.Material.SmoothPlastic; obj.Reflectance = 0
                elseif obj:IsA("Decal") or obj:IsA("Texture") then obj.Transparency = 1 end
            end
            for _, obj in ipairs(workspace:GetDescendants()) do
                if obj:IsA("ParticleEmitter") or obj:IsA("Trail") or obj:IsA("Fire") or obj:IsA("Smoke") then obj.Enabled = false end
            end
            Lighting.GlobalShadows = false; Lighting.FogEnd = 9e9; Lighting.Brightness = 1
            if Terrain then Terrain.WaterWaveSize = 0; Terrain.WaterWaveSpeed = 0; Terrain.WaterTransparency = 1 end
        end, true, "fps_err")
    end)
    settingsChannel:Seperator()

    settingsChannel:Button("Reset Lighting", function()
        if fullbrightLoop then fullbrightLoop:Disconnect(); fullbrightLoop = nil end
        favenAI:Try("ResetLighting", function()
            Lighting.Brightness = 1; Lighting.ClockTime = 12; Lighting.FogEnd = 10000
            Lighting.GlobalShadows = true; Lighting.OutdoorAmbient = Color3.fromRGB(140, 140, 140)
        end, true, "reset_light_err")
        favenAI:Log("INFO", "Lighting reset to default", true, "light_reset_ok")
    end)
end
