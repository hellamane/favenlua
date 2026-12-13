-- Prison Life
-- Made by hellamane 3/16/26 7:52 PM
-- Credits | dawid for UI | Inf Yield for vehicle stuff, Anti Lag, Loopfb | favenAI built-in assistant


local DiscordLib = loadstring(game:HttpGet"https://raw.githubusercontent.com/dawid-scripts/UI-Libs/main/discord%20lib.txt")()

local win = DiscordLib:Window("faven.lua")

local homeServer = win:Server("Home", "")
local welcomeChan = homeServer:Channel("Welcome")

welcomeChan:Label("Welcome to faven.lua!")
welcomeChan:Label("Game: Prison Life")
welcomeChan:Label("Status: Active & High-UNC AI-Assisted")
welcomeChan:Label("Created by hellamane | Powered by favenAI")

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
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local MarketplaceService = game:GetService("MarketplaceService")
local Lighting = game:GetService("Lighting")

local GunRemotes = ReplicatedStorage:FindFirstChild("GunRemotes")
local ShootEvent = GunRemotes and GunRemotes:FindFirstChild("ShootEvent")
local FuncReload = GunRemotes and GunRemotes:FindFirstChild("FuncReload")
local RemotesFolder = ReplicatedStorage:FindFirstChild("Remotes")
local InteractWithItem = RemotesFolder and RemotesFolder:FindFirstChild("InteractWithItem")
local GiverPressed = RemotesFolder and RemotesFolder:FindFirstChild("GiverPressed")
local SnackFolder = RemotesFolder and RemotesFolder:FindFirstChild("Snack")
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

local weaponFireRate = 15
local autoFastFireEnabled = false
local cachedWeaponTables = {}
local cachedUpvalueTargets = {}
local lastGcScanTime = 0

local function getTargetDelay()
    return math.clamp(1 / math.max(weaponFireRate, 1), 0.01, 0.25)
end

local function isFireKey(k)
    local s = tostring(k):lower()
    return s:find("firerate") or s:find("fire_rate") or s:find("shoottime") or s:find("shoot_time")
        or s:find("cooldown") or s:find("debounce") or s:find("delay") or s:find("interval")
end

local function isReloadKey(k)
    local s = tostring(k):lower()
    return s:find("reloadtime") or s:find("reload_time") or s:find("reload")
end

local function isAmmoKey(k)
    local s = tostring(k):lower()
    return s:find("magsize") or s:find("maxammo") or s:find("ammo") or s:find("clip")
end

local function isAutoKey(k)
    local s = tostring(k):lower()
    return s == "auto" or s == "automatic" or s == "semiauto" or s == "semi_auto"
        or s:find("firemode") or s:find("fire_mode") or s:find("autofire") or s:find("auto_fire")
end

local function writeTableValue(tbl, key, newVal)
    local wasReadOnly = false
    if type(isreadonly) == "function" and type(setreadonly) == "function" then
        pcall(function()
            wasReadOnly = isreadonly(tbl)
            if wasReadOnly then
                setreadonly(tbl, false)
            end
        end)
    end

    local ok = pcall(function()
        tbl[key] = newVal
    end)

    if wasReadOnly and type(setreadonly) == "function" then
        pcall(function()
            setreadonly(tbl, true)
        end)
    end

    return ok
end

local function patchWeaponTable(tbl, doReload, doFireRate, doAuto)
    local changed = 0
    local delayVal = getTargetDelay()

    for k, v in pairs(tbl) do
        if type(v) == "number" then
            if doFireRate and isFireKey(k) and v ~= delayVal then
                if writeTableValue(tbl, k, delayVal) then
                    changed += 1
                end
            elseif doReload and isReloadKey(k) and v > 0.01 then
                if writeTableValue(tbl, k, 0.01) then
                    changed += 1
                end
            elseif doReload and isAmmoKey(k) and v < 999 then
                if writeTableValue(tbl, k, 999) then
                    changed += 1
                end
            end
        elseif type(v) == "boolean" then
            local kl = tostring(k):lower()
            if doReload and (kl:find("reloading") or kl:find("reload") or kl:find("empty")) and v then
                if writeTableValue(tbl, k, false) then
                    changed += 1
                end
            elseif doFireRate and (kl:find("debounce") or kl:find("cooldown") or kl:find("shooting")) and v then
                if writeTableValue(tbl, k, false) then
                    changed += 1
                end
            elseif doAuto and isAutoKey(kl) then
                local desired = (kl:find("semi")) and false or true
                if v ~= desired and writeTableValue(tbl, k, desired) then
                    changed += 1
                end
            end
        elseif type(v) == "string" and doAuto and isAutoKey(k) then
            local vl = v:lower()
            if vl ~= "auto" and vl ~= "automatic" then
                if writeTableValue(tbl, k, "Auto") then
                    changed += 1
                end
            end
        end
    end

    return changed
end

local function scanHighUncGc(forceScan)
    local now = tick()
    if not forceScan and (now - lastGcScanTime) < 4 then
        return
    end
    lastGcScanTime = now

    table.clear(cachedWeaponTables)
    table.clear(cachedUpvalueTargets)

    if type(getgc) ~= "function" then
        return
    end

    pcall(function()
        for _, obj in ipairs(getgc(true)) do
            if type(obj) == "table" then
                local hasGunField = false
                for k, v in pairs(obj) do
                    if (type(v) == "number" and (isFireKey(k) or isReloadKey(k) or isAmmoKey(k)))
                        or isAutoKey(k) then
                        hasGunField = true
                        break
                    end
                end
                if hasGunField then
                    table.insert(cachedWeaponTables, obj)
                end
            elseif type(obj) == "function" and debug and debug.getupvalues and debug.setupvalue then
                local okUp, ups = pcall(debug.getupvalues, obj)
                if okUp and type(ups) == "table" then
                    for idx, uv in pairs(ups) do
                        if type(uv) == "table" then
                            for k, v in pairs(uv) do
                                if (type(v) == "number" and (isFireKey(k) or isReloadKey(k) or isAmmoKey(k)))
                                    or isAutoKey(k) then
                                    table.insert(cachedWeaponTables, uv)
                                    break
                                end
                            end
                        elseif type(uv) == "number" and isFireKey(idx) then
                            table.insert(cachedUpvalueTargets, { fn = obj, index = idx })
                        elseif type(uv) == "boolean" and isAutoKey(idx) then
                            table.insert(cachedUpvalueTargets, { fn = obj, index = idx, autoBool = true })
                        end
                    end
                end
            end
        end
    end)
end

local favenAI = {
    Name = "favenAI",
    Father = "hellamane",
    Logs = {},
    MaxLogs = 75,
    LastWarnTime = {}
}

function favenAI:Log(level, message, notify, throttleKey)
    local now = tick()
    if throttleKey then
        local last = self.LastWarnTime[throttleKey]
        if last and now - last < 4 then
            return
        end
        self.LastWarnTime[throttleKey] = now
    end

    local entry = string.format("[%s][%s] %s", os.date("%X"), level, tostring(message))
    table.insert(self.Logs, entry)
    if #self.Logs > self.MaxLogs then
        table.remove(self.Logs, 1)
    end

    if level == "ERROR" then
        warn(entry)
    else
        print(entry)
    end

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

function favenAI:InspectTool(tool)
    if not tool or not tool:IsA("Tool") then
        self:Log("WARN", "Inspect skipped: Equip a Tool first.", true, "no_tool_inspect")
        return nil
    end

    local attrCount = 0
    if tool.GetAttributes then
        for _ in pairs(tool:GetAttributes()) do
            attrCount += 1
        end
    end

    local report = {
        Name = tool.Name,
        AmmoValues = {},
        Modules = {},
        Remotes = {},
        Attributes = attrCount
    }

    for _, desc in ipairs(tool:GetDescendants()) do
        if desc:IsA("IntValue") or desc:IsA("NumberValue") or desc:IsA("BoolValue") then
            local lname = desc.Name:lower()
            if lname:find("ammo") or lname:find("clip") or lname:find("mag") or lname:find("reload") or lname:find("rate") or lname:find("cooldown") or lname:find("debounce") then
                table.insert(report.AmmoValues, desc)
            end
        elseif desc:IsA("ModuleScript") then
            table.insert(report.Modules, desc)
        elseif desc:IsA("RemoteEvent") or desc:IsA("RemoteFunction") then
            table.insert(report.Remotes, desc)
        end
    end

    scanHighUncGc(false)

    self:Log(
        "INFO",
        string.format(
            "Tool '%s': %d vals, %d attrs, %d mods, %d gc-tbls",
            report.Name,
            #report.AmmoValues,
            report.Attributes,
            #report.Modules,
            #cachedWeaponTables
        ),
        true
    )

    return report
end

local function equipGunTool(char)
    if not char then return nil end
    for _, tool in ipairs(char:GetChildren()) do
        if tool:IsA("Tool") then
            local name = tool.Name:lower()
            if not (name:find("taser") or name:find("arrest") or name:find("handcuff") or name:find("cuff") or name:find("keycard") or name:find("card") or name:find("donut") or name:find("hammer") or name:find("lunch") or name:find("chips") or name:find("chocolate") or name:find("soda") or name:find("dinner")) then
                return tool
            end
        end
    end

    local backpack = LocalPlayer:FindFirstChild("Backpack")
    if backpack then
        for _, tool in ipairs(backpack:GetChildren()) do
            if tool:IsA("Tool") then
                local name = tool.Name:lower()
                if not (name:find("taser") or name:find("arrest") or name:find("handcuff") or name:find("cuff") or name:find("keycard") or name:find("card") or name:find("donut") or name:find("hammer") or name:find("lunch") or name:find("chips") or name:find("chocolate") or name:find("soda") or name:find("dinner")) then
                    tool.Parent = char
                    return tool
                end
            end
        end
    end
    return nil
end

function favenAI:ApplyWeaponMods(char, doReload, doFireRate, forceGc, doAuto)
    if not char then
        self:Log("WARN", "Weapon Mods skipped: Character missing.", true, "no_char_wmod")
        return
    end

    local totalChanges = 0
    local delayVal = getTargetDelay()

    for _, item in ipairs(char:GetChildren()) do
        if item:IsA("Tool") then
            if item.GetAttribute and item.SetAttribute then
                for attrName, attrVal in pairs(item:GetAttributes()) do
                    if type(attrVal) == "number" then
                        if doFireRate and isFireKey(attrName) then
                            item:SetAttribute(attrName, delayVal)
                            totalChanges += 1
                        elseif doReload and isReloadKey(attrName) then
                            item:SetAttribute(attrName, 0.01)
                            totalChanges += 1
                        elseif doReload and isAmmoKey(attrName) then
                            item:SetAttribute(attrName, 999)
                            totalChanges += 1
                        end
                    elseif type(attrVal) == "boolean" then
                        local al = tostring(attrName):lower()
                        if doReload and al:find("reload") then
                            item:SetAttribute(attrName, false)
                            totalChanges += 1
                        elseif doAuto and isAutoKey(al) then
                            item:SetAttribute(attrName, not al:find("semi"))
                            totalChanges += 1
                        end
                    elseif type(attrVal) == "string" and doAuto and isAutoKey(attrName) then
                        item:SetAttribute(attrName, "Auto")
                        totalChanges += 1
                    end
                end
            end

            for _, desc in ipairs(item:GetDescendants()) do
                local lname = desc.Name:lower()
                if desc:IsA("IntValue") or desc:IsA("NumberValue") then
                    if doReload and isAmmoKey(lname) then
                        desc.Value = 999
                        totalChanges += 1
                    elseif doReload and isReloadKey(lname) then
                        desc.Value = 0.01
                        totalChanges += 1
                    elseif doFireRate and isFireKey(lname) then
                        desc.Value = delayVal
                        totalChanges += 1
                    end
                elseif desc:IsA("BoolValue") then
                    if doReload and (lname:find("reload") or lname:find("empty")) then
                        desc.Value = false
                        totalChanges += 1
                    elseif doFireRate and (lname:find("debounce") or lname:find("cooldown")) then
                        desc.Value = false
                        totalChanges += 1
                    elseif doAuto and isAutoKey(lname) then
                        desc.Value = not lname:find("semi")
                        totalChanges += 1
                    end
                elseif desc:IsA("StringValue") and doAuto and isAutoKey(lname) then
                    desc.Value = "Auto"
                    totalChanges += 1
                elseif desc:IsA("ModuleScript") then
                    self:Try("PatchModule:" .. desc.Name, function()
                        local modData = require(desc)
                        if type(modData) == "table" then
                            totalChanges += patchWeaponTable(modData, doReload, doFireRate, doAuto)
                        end
                    end, false)
                end
            end
        end
    end

    scanHighUncGc(forceGc)

    for _, tbl in ipairs(cachedWeaponTables) do
        if type(tbl) == "table" then
            totalChanges += patchWeaponTable(tbl, doReload, doFireRate, doAuto)
        end
    end

    if debug and debug.setupvalue then
        for _, entry in ipairs(cachedUpvalueTargets) do
            if type(entry.fn) == "function" then
                if entry.autoBool and doAuto then
                    local okSet = pcall(debug.setupvalue, entry.fn, entry.index, true)
                    if okSet then
                        totalChanges += 1
                    end
                elseif not entry.autoBool and doFireRate then
                    local okSet = pcall(debug.setupvalue, entry.fn, entry.index, delayVal)
                    if okSet then
                        totalChanges += 1
                    end
                end
            end
        end
    end

    if totalChanges == 0 then
        self:Log("WARN", "No mutable gun tables/upvalues matched; server may lock stats.", true, "server_gun_stats")
    else
        self:Log("OK", string.format("Patched %d value(s) (%d RPS).", totalChanges, weaponFireRate), true, "wmod_ok")
    end
end

function favenAI:SmartInstantReload(char)
    if not char then
        self:Log("WARN", "Instant Reload skipped: Character missing.", true, "no_char_reload")
        return
    end

    local tool = nil
    for _, item in ipairs(char:GetChildren()) do
        if item:IsA("Tool") then
            local name = item.Name:lower()
            if not (name:find("taser") or name:find("arrest") or name:find("handcuff") or name:find("cuff") or name:find("keycard") or name:find("card") or name:find("donut") or name:find("hammer") or name:find("lunch") or name:find("chips") or name:find("chocolate") or name:find("soda") or name:find("dinner")) then
                tool = item
                break
            end
        end
    end

    self:ApplyWeaponMods(char, true, autoFastFireEnabled, false, false)

    local reloadRemote = FuncReload or (ReplicatedStorage:FindFirstChild("GunRemotes") and ReplicatedStorage.GunRemotes:FindFirstChild("FuncReload"))
    if tool and reloadRemote and reloadRemote:IsA("RemoteFunction") then
        task.spawn(function()
            self:Try("FuncReload:" .. tool.Name, function()
                reloadRemote:InvokeServer(tool)
            end, false, "func_reload_err")
        end)
    end
end

function favenAI:PrintDiagnostics()
    print("=== favenAI Diagnostic Report (Father: " .. self.Father .. ") ===")
    if #self.Logs == 0 then
        print("No logs recorded yet.")
        sendBadgeNotification(self.Name, "No logs recorded yet.")
        return
    end
    for _, line in ipairs(self.Logs) do
        print(line)
    end
    sendBadgeNotification(self.Name, "Printed " .. #self.Logs .. " logs to console.")
end

favenAI:Log("OK", "favenAI High-UNC initialized.", false)

local function ownsGamePass(passId)
    local ok, result = favenAI:Try("GamePassCheck:" .. tostring(passId), function()
        return MarketplaceService:UserOwnsGamePassAsync(LocalPlayer.UserId, passId)
    end, false)
    return ok and result or false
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

local function fireArrestRemotes(targetPlr, targetChar, cuffTool)
    if not targetPlr and not targetChar then return end
    favenAI:Try("ArrestRemote", function()
        local targetPart = targetChar and (targetChar:FindFirstChild("Torso") or targetChar:FindFirstChild("UpperTorso") or targetChar:FindFirstChild("HumanoidRootPart") or targetChar:FindFirstChild("Head"))

        local wsRemote = workspace:FindFirstChild("Remote")
        local arrestRemote = wsRemote and wsRemote:FindFirstChild("arrest")
        if arrestRemote then
            if arrestRemote:IsA("RemoteFunction") then
                task.spawn(function()
                    if targetPart then pcall(function() arrestRemote:InvokeServer(targetPart) end) end
                    if targetChar then pcall(function() arrestRemote:InvokeServer(targetChar) end) end
                    if targetPlr then pcall(function() arrestRemote:InvokeServer(targetPlr) end) end
                end)
            elseif arrestRemote:IsA("RemoteEvent") then
                if targetPart then arrestRemote:FireServer(targetPart) end
                if targetChar then arrestRemote:FireServer(targetChar) end
                if targetPlr then arrestRemote:FireServer(targetPlr) end
            end
        end

        local remotes = ReplicatedStorage:FindFirstChild("Remotes")
        local interactRemote = InteractWithItem or (remotes and remotes:FindFirstChild("InteractWithItem"))
        if interactRemote then
            if interactRemote:IsA("RemoteFunction") then
                task.spawn(function()
                    if targetPart then pcall(function() interactRemote:InvokeServer(targetPart) end) end
                    if targetChar then pcall(function() interactRemote:InvokeServer(targetChar) end) end
                    if targetPlr then pcall(function() interactRemote:InvokeServer(targetPlr) end) end
                end)
            elseif interactRemote:IsA("RemoteEvent") then
                if targetPart then interactRemote:FireServer(targetPart) end
                if targetChar then interactRemote:FireServer(targetChar) end
                if targetPlr then interactRemote:FireServer(targetPlr) end
            end
        end

        if cuffTool then
            for _, desc in ipairs(cuffTool:GetDescendants()) do
                if desc:IsA("RemoteEvent") then
                    if targetPart then desc:FireServer(targetPart) end
                    if targetChar then desc:FireServer(targetChar) end
                    if targetPlr then desc:FireServer(targetPlr) end
                elseif desc:IsA("RemoteFunction") then
                    task.spawn(function()
                        if targetPart then pcall(function() desc:InvokeServer(targetPart) end) end
                        if targetPlr then pcall(function() desc:InvokeServer(targetPlr) end) end
                    end)
                end
            end
        end
    end, false, "arrest_remote_err")
end

local function equipArrestTool(char)
    if not char then return nil end
    for _, item in ipairs(char:GetChildren()) do
        if item:IsA("Tool") then
            local lname = item.Name:lower()
            if lname:find("arrest") or lname:find("handcuff") or lname:find("cuff") then
                return item
            end
        end
    end

    local backpack = LocalPlayer:FindFirstChild("Backpack")
    if backpack then
        for _, item in ipairs(backpack:GetChildren()) do
            if item:IsA("Tool") then
                local lname = item.Name:lower()
                if lname:find("arrest") or lname:find("handcuff") or lname:find("cuff") then
                    item.Parent = char
                    return item
                end
            end
        end
    end
    return nil
end

local function isPreferredHeavyOrAutoGun(nameLower)
    return nameLower:find("mp5")
        or nameLower:find("ak-47")
        or nameLower:find("ak47")
        or nameLower:find("fal")
        or nameLower:find("m4a1")
        or nameLower:find("remington 870")
        or nameLower:find("remington")
end

local function isRegularSidearm(nameLower)
    return nameLower:find("m9")
        or nameLower:find("revolver")
end

local function selectCombatWeaponTool(char)
    if not char then return nil end
    local backpack = LocalPlayer:FindFirstChild("Backpack")

    local allTools = {}
    for _, item in ipairs(char:GetChildren()) do
        if item:IsA("Tool") then
            table.insert(allTools, item)
        end
    end
    if backpack then
        for _, item in ipairs(backpack:GetChildren()) do
            if item:IsA("Tool") then
                table.insert(allTools, item)
            end
        end
    end

    local priorityOrder = {
        function(n) return n:find("mp5") ~= nil end,
        function(n) return (n:find("ak-47") or n:find("ak47")) ~= nil end,
        function(n) return n:find("fal") ~= nil end,
        function(n) return n:find("m4a1") ~= nil end,
        function(n) return (n:find("remington 870") or n:find("remington")) ~= nil end,
    }

    for _, matcher in ipairs(priorityOrder) do
        for _, tool in ipairs(allTools) do
            if matcher(tool.Name:lower()) then
                if tool.Parent ~= char then
                    tool.Parent = char
                end
                return tool
            end
        end
    end

    if #allTools == 1 then
        local onlyTool = allTools[1]
        if isRegularSidearm(onlyTool.Name:lower()) then
            if onlyTool.Parent ~= char then
                onlyTool.Parent = char
            end
            favenAI:ApplyWeaponMods(char, false, true, false, true)
            return onlyTool
        end
    end

    return nil
end

local function getBulletOrigin(char, tool)
    if tool then
        local muzzle = tool:FindFirstChild("Muzzle", true) or tool:FindFirstChild("Handle")
        if muzzle and muzzle:IsA("BasePart") then
            return muzzle.Position
        end
    end
    local head = char and char:FindFirstChild("Head")
    if head then
        return head.Position
    end
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    return hrp and hrp.Position or Vector3.new(0, 0, 0)
end

local function fireWeaponAtPart(char, targetPart)
    if not char or not targetPart then return end

    local chosenTool = selectCombatWeaponTool(char)
    if not chosenTool then
        favenAI:Log("WARN", "No valid combat gun available (MP5/AK-47/FAL/M4A1/Remington 870, or sole M9/Revolver).", true, "no_gun_autokill")
        return
    end

    local shootRemote = ShootEvent or (ReplicatedStorage:FindFirstChild("GunRemotes") and ReplicatedStorage.GunRemotes:FindFirstChild("ShootEvent"))
    if not shootRemote or not shootRemote:IsA("RemoteEvent") then
        favenAI:Log("ERROR", "GunRemotes.ShootEvent missing.", true, "no_shoot_remote")
        return
    end

    local origin = getBulletOrigin(char, chosenTool)
    local hitPos = targetPart.Position
    local lname = chosenTool.Name:lower()
    local isShotgun = (lname:find("remington 870") ~= nil) or (lname:find("remington") ~= nil)
    local rays = {}

    if isShotgun then
        for _ = 1, 5 do
            table.insert(rays, { origin, hitPos, targetPart })
        end
    else
        table.insert(rays, { origin, hitPos, targetPart })
    end

    favenAI:Try("ShootEvent:" .. chosenTool.Name, function()
        shootRemote:FireServer(rays)
    end, false, "weapon_fire_err")
end

local HitboxEnabled = false
local Connections = {}
local OriginalSizes = {}

local function enlargeHitboxes(char)
    if not HitboxEnabled then return end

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
            if not OriginalSizes[part] then
                OriginalSizes[part] = part.Size
            end

            part.Size = Vector3.new(8, 8, 8)
            part.Transparency = 0.8
            part.CanCollide = false
            part.Massless = true
        end
    end
end

local function restoreHitboxes(char)
    for part, size in pairs(OriginalSizes) do
        if part and part.Parent then
            part.Size = size
            part.Transparency = 0
        end
    end
    OriginalSizes = {}
end

local function setupPlayer(plr)
    if plr == LocalPlayer then return end

    if plr.Character then
        enlargeHitboxes(plr.Character)
    end

    Connections[plr] = plr.CharacterAdded:Connect(function(char)
        task.wait(0.2)
        enlargeHitboxes(char)
    end)
end

local function enableHitbox()
    for _, plr in ipairs(Players:GetPlayers()) do
        setupPlayer(plr)
    end

    Connections["_PlayerAdded"] = Players.PlayerAdded:Connect(setupPlayer)
end

local function disableHitbox()
    HitboxEnabled = false

    for _, plr in ipairs(Players:GetPlayers()) do
        if plr.Character then
            restoreHitboxes(plr.Character)
        end
    end

    for _, conn in pairs(Connections) do
        if conn.Disconnect then conn:Disconnect() end
    end

    Connections = {}
end

local aimlockMode = "None"
local Aiming = false
local currentTarget = nil
local lastAttacker = nil
local aimlockKey = Enum.KeyCode.RightShift

local toggleSound = Instance.new("Sound")
toggleSound.SoundId = "rbxassetid://12221967"
toggleSound.Volume = 1
toggleSound.Parent = LocalPlayer:WaitForChild("PlayerGui")

local function IsValidTarget(plr, filterTeam)
    if not plr or plr == LocalPlayer or not plr.Character then return false end
    local hum = plr.Character:FindFirstChild("Humanoid")
    local head = plr.Character:FindFirstChild("Head")
    if not hum or not head or hum.Health <= 0 then return false end
    if filterTeam and LocalPlayer.Team and plr.Team and LocalPlayer.Team == plr.Team then return false end
    if plr.Character:FindFirstChildOfClass("ForceField") then return false end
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
        if aimlockMode == "Guard/Crim Aimlock" then
            if IsValidTarget(plr, false) and (IsGuardOrCrim(plr) or plr == lastAttacker) then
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
        elseif aimlockMode == "All Teams Aimlock" then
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

LocalPlayer.CharacterAdded:Connect(function(char)
    local hum = char:WaitForChild("Humanoid")
    hum.HealthChanged:Connect(function()
        if hum.Health < hum.MaxHealth then
            local attacker = hum:FindFirstChild("creator")
            if attacker and attacker.Value and attacker.Value ~= LocalPlayer then
                lastAttacker = attacker.Value
            end
        end
    end)

    char.ChildAdded:Connect(function(child)
        if child:IsA("Tool") and autoFastFireEnabled then
            task.wait(0.1)
            favenAI:ApplyWeaponMods(char, false, true, true, false)
        end
    end)
end)

RunService.RenderStepped:Connect(function()
    if Aiming and aimlockMode ~= "None" then
        if aimlockMode == "Guard/Crim Aimlock" and lastAttacker and IsValidTarget(lastAttacker, false) then
            currentTarget = lastAttacker
        else
            currentTarget = GetClosestToMouse(aimlockMode == "All Teams Aimlock")
        end

        if currentTarget and currentTarget.Character and currentTarget.Character:FindFirstChild("Head") then
            local cam = workspace.CurrentCamera
            cam.CFrame = CFrame.new(
                cam.CFrame.Position,
                currentTarget.Character.Head.Position
            )
        end
    end
end)

local currentWS = 24
local currentJP = 35
local autoRespawnEnabled = false

local wsMin, wsMax = 16, 33
local jpMin, jpMax = 24, 100

playerConfigChan:Textbox("Walk Speed", "Enter a value between 16 and 33", true, function(text)
    local num = tonumber(text)
    if not num or num < wsMin or num > wsMax then
        favenAI:Log("WARN", "Walk Speed out of range (" .. wsMin .. "-" .. wsMax .. ").", true, "ws_range")
        return
    end
    currentWS = num
end)

playerConfigChan:Seperator()

playerConfigChan:Textbox("Jump Power", "Enter a value between 24 and 100", true, function(text)
    local num = tonumber(text)
    if not num or num < jpMin or num > jpMax then
        favenAI:Log("WARN", "Jump Power out of range (" .. jpMin .. "-" .. jpMax .. ").", true, "jp_range")
        return
    end
    currentJP = num
end)

playerConfigChan:Seperator()

playerConfigChan:Toggle("Hitbox Extender", false, function(state)
    HitboxEnabled = state
    if state then
        enableHitbox()
    else
        disableHitbox()
    end
end)

playerConfigChan:Seperator()

local ESPEnabled = false
local espData = {}
local espPlayerAddedConn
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
    if not ESPEnabled then return end
    if plr == LocalPlayer then return end
    if not char then return end

    clearESP(plr)

    local head = char:FindFirstChild("Head")
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not head or not hum then return end

    local color = plr.TeamColor and plr.TeamColor.Color or Color3.new(1,1,1)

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

    conns[#conns+1] = hum.HealthChanged:Connect(function()
        updateText()
    end)

    conns[#conns+1] = plr:GetPropertyChangedSignal("TeamColor"):Connect(function()
        local c = plr.TeamColor and plr.TeamColor.Color or Color3.new(1,1,1)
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
    if not ESPEnabled then return end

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
    if ESPEnabled then return end
    ESPEnabled = true

    for _, plr in ipairs(Players:GetPlayers()) do
        setupPlayerESP(plr)
    end

    espPlayerAddedConn = Players.PlayerAdded:Connect(function(plr)
        setupPlayerESP(plr)
    end)

    Players.PlayerRemoving:Connect(function(plr)
        clearESP(plr)
    end)

    espHeartbeat = RunService.Heartbeat:Connect(function()
        if not ESPEnabled then return end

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
    ESPEnabled = false

    if espPlayerAddedConn then
        espPlayerAddedConn:Disconnect()
        espPlayerAddedConn = nil
    end

    if espHeartbeat then
        espHeartbeat:Disconnect()
        espHeartbeat = nil
    end

    for plr in pairs(espData) do
        clearESP(plr)
    end
end

playerConfigChan:Toggle("ESP", false, function(state)
    if state then 
        enableESP() 
    else 
        disableESP() 
    end
end)

playerConfigChan:Seperator()

local InfJumpEnabled = false

playerConfigChan:Toggle("Infinite Jump", false, function(state)
    InfJumpEnabled = state
end)

UserInputService.JumpRequest:Connect(function()
    if InfJumpEnabled then
        local char = LocalPlayer.Character
        if not char then return end

        local hum = char:FindFirstChildWhichIsA("Humanoid")
        if hum then
            hum:ChangeState(Enum.HumanoidStateType.Jumping)
        end
    end
end)

playerConfigChan:Seperator()

local NoclipEnabled = false
local NoclipConnection = nil

playerConfigChan:Toggle("Noclip", false, function(state)
    NoclipEnabled = state
    if not state then
        if NoclipConnection then
            NoclipConnection:Disconnect()
            NoclipConnection = nil
        end
        local character = LocalPlayer.Character
        if character then
            for _, part in ipairs(character:GetDescendants()) do
                if part:IsA("BasePart") then
                    part.CanCollide = true
                end
            end
        end
    elseif not NoclipConnection then
        NoclipConnection = RunService.Stepped:Connect(function()
            if not NoclipEnabled then return end
            local character = LocalPlayer.Character
            if not character then return end

            for _, part in ipairs(character:GetDescendants()) do
                if part:IsA("BasePart") and part.CanCollide then
                    part.CanCollide = false
                end
            end
        end)
    end
end)

playerConfigChan:Seperator()

playerConfigChan:Toggle("Auto Respawn", false, function(state)
    autoRespawnEnabled = state
end)

playerConfigChan:Seperator()

RunService.Heartbeat:Connect(function()
    local char = LocalPlayer.Character
    if not char then return end

    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hum then return end

    if hum.Health <= 0 and autoRespawnEnabled then
        favenAI:Try("AutoRespawn", function()
            LocalPlayer:LoadCharacter()
        end, false, "respawn_err")
        return
    end

    hum.WalkSpeed = currentWS
    hum.JumpPower = currentJP
end)

local selectedTargetPlayer = nil
local playerConfigEnabled = false
local autoFistEnabled = false
local autoKillEnabled = false
local autoArrestEnabled = false
local autoResetEnabled = false
local originalPositionBeforeTarget = nil
local isExecutingTargetAction = false
local lastMeleeFire = 0
local lastInteractInvoke = 0
local lastAutoKillFire = 0

local fistAuraEnabled = false
local arrestAuraEnabled = false
local keycardAuraEnabled = false
local lastFistAuraFire = 0
local lastArrestAuraInvoke = 0
local lastKeycardAuraTick = 0
local wasUnderAura = false
local undergroundSideSign = 1
local lastUndergroundSwitch = 0

local cachedKeycards = {}
local keycardDescConn = nil
local lastKeycardCacheScan = 0

local selectedFoodItem = "None"
local autoEatEnabled = false
local autoEatHealthThreshold = 50
local isGrabbingFood = false
local lastAutoEatTick = 0

local selectedWeapon = nil
local weaponCoolingDown = false
local autoGrabWeaponsEnabled = false
local autoGrabRunning = false

local playerNames = {}
for _, p in ipairs(Players:GetPlayers()) do
    if p ~= LocalPlayer then
        table.insert(playerNames, p.Name)
    end
end

local playerDropdown = targetPlayerChan:Dropdown("Select Target Player", playerNames, function(choice)
    selectedTargetPlayer = Players:FindFirstChild(choice)
end)

targetPlayerChan:Seperator()

targetPlayerChan:Button("Refresh Players", function()
    pcall(function()
        playerDropdown:Clear()
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= LocalPlayer then
                playerDropdown:Add(p.Name)
            end
        end
    end)
end)

targetPlayerChan:Seperator()

targetPlayerChan:Toggle("Enable Target Features", false, function(state)
    playerConfigEnabled = state
    if not state and isExecutingTargetAction and originalPositionBeforeTarget then
        local char = LocalPlayer.Character
        if char and char:FindFirstChild("HumanoidRootPart") then
            char.HumanoidRootPart.CFrame = originalPositionBeforeTarget
            local hum = char:FindFirstChildOfClass("Humanoid")
            if hum then
                hum.PlatformStand = false
                hum:SetStateEnabled(Enum.HumanoidStateType.Seated, true)
                hum:SetStateEnabled(Enum.HumanoidStateType.Climbing, true)
                hum.AutoRotate = true
            end
            for _, part in ipairs(char:GetDescendants()) do
                if part:IsA("BasePart") then part.CanCollide = true end
            end
        end
        isExecutingTargetAction = false
    end
end)

targetPlayerChan:Seperator()

targetPlayerChan:Toggle("Auto Fist", false, function(state)
    autoFistEnabled = state
    lastMeleeFire = 0
end)

targetPlayerChan:Seperator()

targetPlayerChan:Toggle("Auto Kill", false, function(state)
    autoKillEnabled = state
end)

targetPlayerChan:Seperator()

targetPlayerChan:Toggle("Auto Arrest", false, function(state)
    autoArrestEnabled = state
    lastInteractInvoke = 0
end)

targetPlayerChan:Seperator()

targetPlayerChan:Toggle("Auto Reset", false, function(state)
    autoResetEnabled = state
end)

combatAurasChan:Toggle("Fist Aura", false, function(state)
    fistAuraEnabled = state
    lastFistAuraFire = 0
end)

combatAurasChan:Seperator()

combatAurasChan:Toggle("Arrest Aura", false, function(state)
    arrestAuraEnabled = state
    lastArrestAuraInvoke = 0
end)

combatAurasChan:Seperator()

local function refreshKeycardCache()
    table.clear(cachedKeycards)
    if type(getnilinstances) == "function" then
        pcall(function()
            for _, obj in ipairs(getnilinstances()) do
                if obj and obj.Name then
                    local lname = obj.Name:lower()
                    if lname == "key card" or lname == "keycard" then
                        table.insert(cachedKeycards, obj)
                    end
                end
            end
        end)
    end

    for _, obj in ipairs(workspace:GetDescendants()) do
        local lname = obj.Name:lower()
        if lname == "key card" or lname == "keycard" then
            table.insert(cachedKeycards, obj)
        end
    end
    lastKeycardCacheScan = tick()
end

combatAurasChan:Toggle("Keycard Aura", false, function(state)
    keycardAuraEnabled = state
    lastKeycardAuraTick = 0
    if state then
        refreshKeycardCache()
        if not keycardDescConn then
            keycardDescConn = workspace.DescendantAdded:Connect(function(obj)
                if not keycardAuraEnabled then return end
                local lname = obj.Name:lower()
                if lname == "key card" or lname == "keycard" then
                    table.insert(cachedKeycards, obj)
                end
            end)
        end
    elseif keycardDescConn then
        keycardDescConn:Disconnect()
        keycardDescConn = nil
    end
end)

local function hasCombatGunAvailable()
    local char = LocalPlayer.Character
    if not char then return false end
    local backpack = LocalPlayer:FindFirstChild("Backpack")

    local allTools = {}
    for _, item in ipairs(char:GetChildren()) do
        if item:IsA("Tool") then
            table.insert(allTools, item)
        end
    end
    if backpack then
        for _, item in ipairs(backpack:GetChildren()) do
            if item:IsA("Tool") then
                table.insert(allTools, item)
            end
        end
    end

    for _, tool in ipairs(allTools) do
        if isPreferredHeavyOrAutoGun(tool.Name:lower()) then
            return true
        end
    end

    if #allTools == 1 then
        return isRegularSidearm(allTools[1].Name:lower())
    end

    return false
end

local function fixCharacterState()
    local char = LocalPlayer.Character
    if char then
        local hrp = char:FindFirstChild("HumanoidRootPart")
        if hrp then
            hrp.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
            hrp.AssemblyAngularVelocity = Vector3.new(0, 0, 0)
            for _, child in ipairs(hrp:GetChildren()) do
                if child:IsA("BodyVelocity") or child:IsA("BodyGyro") or child:IsA("BodyPosition") or child:IsA("BodyAngularVelocity") then
                    child:Destroy()
                end
            end
        end
        local hum = char:FindFirstChildOfClass("Humanoid")
        if hum then
            hum.PlatformStand = false
            hum:SetStateEnabled(Enum.HumanoidStateType.Seated, true)
            hum:SetStateEnabled(Enum.HumanoidStateType.Climbing, true)
            hum.AutoRotate = true
            hum:ChangeState(Enum.HumanoidStateType.GettingUp)
        end
        for _, part in ipairs(char:GetDescendants()) do
            if part:IsA("BasePart") then
                part.CanCollide = true
            end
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
    if not vm then return nil, nil end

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

    local pos = nil
    if snackObj then
        if snackObj:IsA("BasePart") then
            pos = snackObj.Position
        elseif snackObj:IsA("Model") then
            local p = snackObj.PrimaryPart or snackObj:FindFirstChildWhichIsA("BasePart", true)
            pos = p and p.Position or nil
        end
    end
    if not pos then
        local basePart = vm:IsA("BasePart") and vm or vm:FindFirstChildWhichIsA("BasePart", true)
        pos = basePart and basePart.Position or nil
    end

    return snackObj, pos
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
    if isGrabbingFood then return end
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not char or not hrp or not hum or hum.Health <= 0 then
        favenAI:Log("WARN", "Character missing; cannot grab snack.", true, "food_no_char")
        return
    end

    local targetSnack = (snackName and snackName ~= "None") and snackName or "Chips"
    local snackObj, snackPos = getVendingSnackPart(targetSnack)
    isGrabbingFood = true
    local originalCF = hrp.CFrame

    favenAI:Try("GrabSnack:" .. targetSnack, function()
        if snackPos then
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

            local standPos = snackPos + Vector3.new(0, 1, 3)
            hrp.CFrame = CFrame.new(standPos, snackPos)
            task.wait(0.15)
        end

        local remotes = ReplicatedStorage:FindFirstChild("Remotes")
        local interact = InteractWithItem or (remotes and remotes:FindFirstChild("InteractWithItem"))
        if interact and snackObj then
            if interact:IsA("RemoteFunction") then
                interact:InvokeServer(snackObj)
            elseif interact:IsA("RemoteEvent") then
                interact:FireServer(snackObj)
            end
        end

        task.wait(0.1)
        fireGiverForName(targetSnack, false)
        task.wait(0.15)

        if eatAfterGrab then
            local owned = findOwnedSnackTool(char, targetSnack)
            if owned then
                consumeSnackTool(char, owned)
                task.wait(0.15)
            end
        end

        if snackPos then
            hrp.CFrame = originalCF
            fixCharacterState()
        end
    end, false, "grab_snack_err")

    isGrabbingFood = false
end

foodChan:Dropdown("Select Snack", {"None", "Chips", "Chocolate", "Soda"}, function(choice)
    selectedFoodItem = choice
end)

foodChan:Seperator()

foodChan:Button("Grab Item", function()
    task.spawn(function()
        grabSelectedSnack(selectedFoodItem, false)
    end)
end)

foodChan:Seperator()

foodChan:Slider("Eat Below Health", 0, 100, 50, function(value)
    autoEatHealthThreshold = value
end)

foodChan:Seperator()

foodChan:Toggle("Auto Eat", false, function(state)
    autoEatEnabled = state
end)

local function grabSingleGunAtPosition(targetPos)
    if weaponCoolingDown then return false end

    local char = LocalPlayer.Character
    if not char then return false end
    local hrp = char:FindFirstChild("HumanoidRootPart")
    if not hrp then return false end

    weaponCoolingDown = true

    local originalCF = hrp.CFrame
    local hum = char:FindFirstChildOfClass("Humanoid")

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
        local tweenInfo = TweenInfo.new(0.05, Enum.EasingStyle.Linear)
        local tweenTo = TweenService:Create(hrp, tweenInfo, {CFrame = CFrame.new(targetPos)})
        tweenTo:Play()
        tweenTo.Completed:Wait()

        task.wait(0.25)

        local tweenBack = TweenService:Create(hrp, tweenInfo, {CFrame = originalCF})
        tweenBack:Play()
        tweenBack.Completed:Wait()
    end, false, "grab_gun_err")

    fixCharacterState()

    task.delay(3.2, function()
        weaponCoolingDown = false
    end)

    return true
end

local function getBestWeapon()
    local hrp = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
    if not hrp or weaponCoolingDown then return end

    local crimPos = Vector3.new(-931, 91, 2039)
    local falPos = Vector3.new(-902, 91, 2047)
    local mp5Pos = Vector3.new(813, 97, 2229)
    local m4Pos = Vector3.new(847, 97, 2229)

    local targetPos = mp5Pos
    local distToCrim = (hrp.Position - Vector3.new(-943, 94, 2056)).Magnitude
    local distToPris = (hrp.Position - Vector3.new(868, 40, 2342)).Magnitude

    if distToCrim < distToPris then
        targetPos = ownsGamePass(1443271) and falPos or crimPos
    else
        targetPos = ownsGamePass(643697197) and m4Pos or mp5Pos
    end

    grabSingleGunAtPosition(targetPos)
end

local function resetTargetState(char)
    if isExecutingTargetAction and originalPositionBeforeTarget and char and char:FindFirstChild("HumanoidRootPart") then
        char.HumanoidRootPart.CFrame = originalPositionBeforeTarget
        fixCharacterState()
    end
    isExecutingTargetAction = false
end

local function positionUnderTarget(char, hrp, hum, targetHrp, yDepth, xStrafe)
    if not char or not hrp or not targetHrp then return end
    wasUnderAura = true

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

    local sideOffset = targetHrp.CFrame.RightVector * (xStrafe or 0)
    local underPos = targetHrp.Position + Vector3.new(0, yDepth, 0) + sideOffset
    hrp.CFrame = CFrame.new(underPos, targetHrp.Position)
    hrp.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
    hrp.AssemblyAngularVelocity = Vector3.new(0, 0, 0)
end

local function getUndergroundStrafeCFrame(targetHrp, now)
    if now - lastUndergroundSwitch >= 0.5 then
        lastUndergroundSwitch = now
        undergroundSideSign = -undergroundSideSign
    end

    local sideOffset = targetHrp.CFrame.RightVector * (4 * undergroundSideSign)
    local pos = targetHrp.Position + Vector3.new(0, -5, 0) + sideOffset
    return CFrame.new(pos, targetHrp.Position)
end

RunService.Heartbeat:Connect(function()
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local now = tick()

    if autoEatEnabled and not isGrabbingFood and char and hum and hum.Health > 0 then
        if hum.Health <= autoEatHealthThreshold and now - lastAutoEatTick >= 1.2 then
            lastAutoEatTick = now
            local ownedSnack = findOwnedSnackTool(char, selectedFoodItem)
            if ownedSnack then
                task.spawn(function()
                    consumeSnackTool(char, ownedSnack)
                end)
            else
                task.spawn(function()
                    grabSelectedSnack(selectedFoodItem, true)
                end)
            end
        end
    end

    if keycardAuraEnabled and now - lastKeycardAuraTick >= 0.6 then
        lastKeycardAuraTick = now
        if #cachedKeycards == 0 and now - lastKeycardCacheScan >= 5 then
            refreshKeycardCache()
        end
        local remote = GiverPressed or (ReplicatedStorage:FindFirstChild("Remotes") and ReplicatedStorage.Remotes:FindFirstChild("GiverPressed"))
        for i = #cachedKeycards, 1, -1 do
            local obj = cachedKeycards[i]
            if not obj then
                table.remove(cachedKeycards, i)
            else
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

    local underTargetSet = false

    if char and hrp and hum and hum.Health > 0 then
        if fistAuraEnabled and now - lastFistAuraFire >= 0.08 then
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
                    lastFistAuraFire = now
                end
            end
        end

        if arrestAuraEnabled then
            local closestArrestPlr, closestArrestRoot, closestArrestChar = nil, nil, nil
            local bestArrestDist = 16

            for _, plr in ipairs(Players:GetPlayers()) do
                if plr ~= LocalPlayer and plr.Character then
                    local pHum = plr.Character:FindFirstChildOfClass("Humanoid")
                    local pHrp = plr.Character:FindFirstChild("HumanoidRootPart")
                    local isGuard = plr.Team and plr.Team.Name == "Guards"
                    if pHum and pHum.Health > 0 and pHrp and not isGuard then
                        local dist = (pHrp.Position - hrp.Position).Magnitude
                        if dist <= bestArrestDist then
                            bestArrestDist = dist
                            closestArrestPlr = plr
                            closestArrestRoot = pHrp
                            closestArrestChar = plr.Character
                        end
                    end
                end
            end

            if closestArrestPlr and closestArrestRoot and closestArrestChar then
                positionUnderTarget(char, hrp, hum, closestArrestRoot, -1, 0)
                underTargetSet = true

                if now - lastArrestAuraInvoke >= 0.14 then
                    lastArrestAuraInvoke = now
                    local cuffTool = equipArrestTool(char)
                    fireArrestRemotes(closestArrestPlr, closestArrestChar, cuffTool)
                end
            end
        end
    end

    if not underTargetSet and wasUnderAura and not isExecutingTargetAction and not isGrabbingFood then
        wasUnderAura = false
        fixCharacterState()
    end

    if not playerConfigEnabled then
        resetTargetState(char)
        return
    end

    if not autoFistEnabled and not autoKillEnabled and not autoArrestEnabled then
        resetTargetState(char)
        return
    end

    if not selectedTargetPlayer or not selectedTargetPlayer.Parent or not selectedTargetPlayer.Character then
        resetTargetState(char)
        return
    end

    local targetChar = selectedTargetPlayer.Character
    local targetHum = targetChar and targetChar:FindFirstChildOfClass("Humanoid")
    local targetHrp = targetChar and targetChar:FindFirstChild("HumanoidRootPart")
    local targetTorso = targetChar and (targetChar:FindFirstChild("Torso") or targetChar:FindFirstChild("UpperTorso") or targetHrp)

    if not targetHum or not targetHrp or not targetTorso or targetHum.Health <= 0 then
        if autoResetEnabled and hum and hum.Health > 0 then
            hum.Health = 0
        end
        resetTargetState(char)
        return
    end

    if not char or not hrp or not hum or hum.Health <= 0 then return end

    if not isExecutingTargetAction then
        originalPositionBeforeTarget = hrp.CFrame
        isExecutingTargetAction = true
        sendBadgeNotification("faven.lua", "Targeting player: " .. selectedTargetPlayer.Name)
    end

    hum.Sit = false
    hum:SetStateEnabled(Enum.HumanoidStateType.Seated, false)
    hum:SetStateEnabled(Enum.HumanoidStateType.Climbing, false)
    hum.PlatformStand = true
    hum.AutoRotate = false

    if autoFistEnabled then
        for _, part in ipairs(char:GetDescendants()) do
            if part:IsA("BasePart") then
                part.CanCollide = false
            end
        end
        hrp.CFrame = getUndergroundStrafeCFrame(targetHrp, now)
        hrp.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
        hrp.AssemblyAngularVelocity = Vector3.new(0, 0, 0)

        if now - lastMeleeFire >= 0.08 then
            lastMeleeFire = now
            favenAI:Try("AutoFist:" .. selectedTargetPlayer.Name, function()
                local remote = MeleeEvent or ReplicatedStorage:FindFirstChild("meleeEvent")
                if not remote or not remote:IsA("RemoteEvent") then
                    error("meleeEvent RemoteEvent missing")
                end
                remote:FireServer(selectedTargetPlayer, 1, 1)
            end, false, "autofist_err")
        end
    elseif autoKillEnabled then
        local behindCF = targetHrp.CFrame * CFrame.new(0, 0, 2)
        hrp.CFrame = CFrame.new(behindCF.Position, targetHrp.Position)

        if not hasCombatGunAvailable() then
            getBestWeapon()
        end

        if now - lastAutoKillFire >= getTargetDelay() then
            lastAutoKillFire = now
            fireWeaponAtPart(char, targetTorso)
        end
    elseif autoArrestEnabled then
        for _, part in ipairs(char:GetDescendants()) do
            if part:IsA("BasePart") then
                part.CanCollide = false
            end
        end
        hrp.CFrame = getUndergroundStrafeCFrame(targetHrp, now)
        hrp.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
        hrp.AssemblyAngularVelocity = Vector3.new(0, 0, 0)

        local cuffTool = equipArrestTool(char)
        if now - lastInteractInvoke >= 0.14 then
            lastInteractInvoke = now
            fireArrestRemotes(selectedTargetPlayer, targetChar, cuffTool)
        end
    end

    if targetHum.Health <= 0 then
        if autoResetEnabled then
            hum.Health = 0
        elseif originalPositionBeforeTarget then
            hrp.CFrame = originalPositionBeforeTarget
        end
        fixCharacterState()
        isExecutingTargetAction = false
    end
end)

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
    if flyKeyDown or flyKeyUp then 
        flyKeyDown:Disconnect() 
        flyKeyDown = nil
        flyKeyUp:Disconnect() 
        flyKeyUp = nil
    end
    if LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass('Humanoid') then
        LocalPlayer.Character:FindFirstChildOfClass('Humanoid').PlatformStand = false
    end
end

vehicleChannel:Toggle("Vehicle Fly", false, function(bool)
    if bool then
        NOFLY()
        task.wait()
        sFLY(true)
    else
        NOFLY()
    end
end)

vehicleChannel:Seperator()

vehicleChannel:Toggle("Character Fly", false, function(bool)
    if bool then
        NOFLY()
        task.wait()
        sFLY(false)
    else
        NOFLY()
    end
end)

vehicleChannel:Seperator()

vehicleChannel:Slider("Vehicle Speed", 1, 18, 1, function(value)
    vehicleflyspeed = value
end)

vehicleChannel:Seperator()

local vehicleFloatEnabled = false
local floatPlatform = nil
local floatHeightOffset = 0

vehicleChannel:Toggle("Vehicle Float", false, function(state)
    vehicleFloatEnabled = state
    if not state and floatPlatform then
        floatPlatform:Destroy()
        floatPlatform = nil
    end
end)

UserInputService.InputBegan:Connect(function(input, processed)
    if processed then return end
    if vehicleFloatEnabled then
        if input.KeyCode == Enum.KeyCode.Q then
            floatHeightOffset += 3
        elseif input.KeyCode == Enum.KeyCode.E then
            floatHeightOffset -= 3
        end
    end
end)

RunService.Heartbeat:Connect(function()
    if not vehicleFloatEnabled then
        if floatPlatform then
            floatPlatform:Destroy()
            floatPlatform = nil
        end
        return
    end

    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not hrp then return end

    local seat = nil
    local hum = char:FindFirstChildOfClass("Humanoid")
    if hum and hum.SeatPart and hum.SeatPart:IsA("VehicleSeat") then
        seat = hum.SeatPart
    end

    if not seat then
        for _, v in ipairs(workspace:GetDescendants()) do
            if v:IsA("VehicleSeat") and v.Occupant == hum then
                seat = v
                break
            end
        end
    end

    local anchorPart = seat or hrp
    if not floatPlatform or not floatPlatform.Parent then
        floatPlatform = Instance.new("Part")
        floatPlatform.Name = "FavenVehicleFloatPart"
        floatPlatform.Size = Vector3.new(18, 1, 18)
        floatPlatform.Transparency = 1
        floatPlatform.Anchored = true
        floatPlatform.CanCollide = true
        floatPlatform.Parent = workspace
    end

    local yOffset = seat and -4.2 or -3.5
    floatPlatform.CFrame = CFrame.new(anchorPart.Position + Vector3.new(0, yOffset + floatHeightOffset, 0))
end)

local flingTargetPlayer = nil
local flingToggleEnabled = false
local flingPredictionScale = 0.16
local flingConn = nil
local flingStepConn = nil
local savedFlingCFrame = nil
local flingDropdown = nil

local function getServerPlayerNames()
    local names = {}
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer then
            table.insert(names, plr.Name)
        end
    end
    return names
end

local function refreshFlingPlayerList()
    if not flingDropdown then return end
    local names = getServerPlayerNames()
    pcall(function()
        flingDropdown:Clear()
        for _, name in ipairs(names) do
            flingDropdown:Add(name)
        end
    end)
end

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

local function getClosestCarSpawner(fromPos)
    local buttonsFolder = workspace:FindFirstChild("Prison_ITEMS") and workspace.Prison_ITEMS:FindFirstChild("buttons")
    if not buttonsFolder then return nil, nil end

    local bestItem = nil
    local bestPos = nil
    local bestDist = math.huge

    for _, child in ipairs(buttonsFolder:GetDescendants()) do
        if child.Name == "Car Spawner" then
            local pos = getPartOrModelPosition(child)
            if pos then
                local dist = (pos - fromPos).Magnitude
                if dist < bestDist then
                    bestDist = dist
                    bestItem = child
                    bestPos = pos
                end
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

    if ok and result and result[1] == "Wait for the cooldown" then
        favenAI:Log("WARN", "Car spawner is on cooldown.", true, "spawner_cd")
    end

    task.wait(0.65)
    local seat = findAvailableVehicleSeat(root.Position, 65)
    if seat then
        return sitInSeat(hum, root, seat)
    end

    return false
end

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

    local carContainer = workspace:FindFirstChild("CarContainer")
    local car = seat
    while car and car ~= workspace and (not carContainer or car.Parent ~= carContainer) do
        car = car.Parent
    end

    if car and car:IsA("Model") then
        local root = car.PrimaryPart or seat.AssemblyRootPart or seat
        return car, root
    end

    return nil, seat.AssemblyRootPart or seat
end

local function setVehicleNoCollide(carModel, char, enabled)
    local collideVal = not enabled
    if carModel then
        for _, part in ipairs(carModel:GetDescendants()) do
            if part:IsA("BasePart") then
                part.CanCollide = collideVal
            end
        end
    end
    if char then
        for _, part in ipairs(char:GetDescendants()) do
            if part:IsA("BasePart") then
                part.CanCollide = collideVal
            end
        end
    end
end

local function stopFlingLoop(restorePos)
    if flingConn then
        flingConn:Disconnect()
        flingConn = nil
    end
    if flingStepConn then
        flingStepConn:Disconnect()
        flingStepConn = nil
    end

    local char = LocalPlayer.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")

    if char then
        for _, part in ipairs(char:GetDescendants()) do
            if part:IsA("BasePart") then
                part.CanCollide = true
                local bav = part:FindFirstChild("FavenSpinForce")
                if bav then bav:Destroy() end
            end
        end
    end

    local carContainer = workspace:FindFirstChild("CarContainer")
    if carContainer then
        for _, car in ipairs(carContainer:GetChildren()) do
            for _, part in ipairs(car:GetDescendants()) do
                if part:IsA("BasePart") then
                    part.CanCollide = true
                    local bav = part:FindFirstChild("FavenSpinForce")
                    if bav then bav:Destroy() end
                end
            end
        end
    end

    if restorePos and savedFlingCFrame and root then
        pcall(function()
            if hum then hum.Sit = false end
            task.wait(0.03)
            root.CFrame = savedFlingCFrame
            root.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
            root.AssemblyAngularVelocity = Vector3.new(0, 0, 0)
        end)
    end

    savedFlingCFrame = nil

    if hum then
        hum.PlatformStand = false
        hum:SetStateEnabled(Enum.HumanoidStateType.Seated, true)
        hum:SetStateEnabled(Enum.HumanoidStateType.Climbing, true)
        hum.AutoRotate = true
    end
end

local function startFlingLoop()
    stopFlingLoop(false)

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
            spawnAndEnterCar()
        end

        if not flingToggleEnabled then return end

        local function applyFlingStep()
            if not flingToggleEnabled then
                stopFlingLoop(true)
                return
            end

            if not flingTargetPlayer or not flingTargetPlayer.Parent or not Players:FindFirstChild(flingTargetPlayer.Name) then
                flingToggleEnabled = false
                stopFlingLoop(true)
                favenAI:Log("INFO", "Target left; Fling stopped.", true, "fling_left")
                return
            end

            local curChar = LocalPlayer.Character
            local curRoot = curChar and curChar:FindFirstChild("HumanoidRootPart")
            local curHum = curChar and curChar:FindFirstChildOfClass("Humanoid")
            if not curChar or not curRoot or not curHum or curHum.Health <= 0 then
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

            setVehicleNoCollide(carModel, curChar, true)

            local predictedPos = tRoot.Position + (tRoot.AssemblyLinearVelocity * flingPredictionScale)
            local spinAngle = tick() * 18
            local targetCF = CFrame.new(predictedPos) * CFrame.Angles(0, spinAngle, spinAngle * 0.5)

            local bav = strikePart:FindFirstChild("FavenSpinForce")
            if not bav then
                bav = Instance.new("BodyAngularVelocity")
                bav.Name = "FavenSpinForce"
                bav.MaxTorque = Vector3.new(1e7, 1e7, 1e7)
                bav.P = 1e5
                bav.Parent = strikePart
            end

            bav.AngularVelocity = Vector3.new(2500, 9500, 2500)
            strikePart.CFrame = targetCF
            strikePart.AssemblyAngularVelocity = Vector3.new(2500, 9500, 2500)
            strikePart.AssemblyLinearVelocity = (tRoot.CFrame.LookVector * 450) + Vector3.new(0, 350, 0)
        end

        flingStepConn = RunService.Stepped:Connect(applyFlingStep)
        flingConn = RunService.Heartbeat:Connect(applyFlingStep)
    end)
end

flingDropdown = flingChan:Dropdown("Server Players", getServerPlayerNames(), function(choice)
    flingTargetPlayer = Players:FindFirstChild(choice)
end)

flingChan:Seperator()

flingChan:Button("Refresh Players", function()
    refreshFlingPlayerList()
end)

flingChan:Seperator()

flingChan:Toggle("Hunt & Fling Target", false, function(state)
    flingToggleEnabled = state
    if state then
        startFlingLoop()
    else
        stopFlingLoop(true)
    end
end)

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

Players.PlayerAdded:Connect(function()
    refreshFlingPlayerList()
end)

Players.PlayerRemoving:Connect(function(plr)
    if flingTargetPlayer == plr then
        flingTargetPlayer = nil
        if flingToggleEnabled then
            flingToggleEnabled = false
            stopFlingLoop(true)
            favenAI:Log("INFO", "Target left the game; Fling stopped.", true, "fling_rem")
        end
    end
    refreshFlingPlayerList()
end)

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

LocalPlayer.CharacterAdded:Connect(function(char)
    if not customSpawnCF then return end
    task.wait(0.5)
    local hrp = char:WaitForChild("HumanoidRootPart", 5)
    if hrp then
        hrp.CFrame = customSpawnCF + Vector3.new(0, 3, 0)
    end
end)

local function executeTeleport(cf)
    if not cf or isCoolingDown then return end

    local char = LocalPlayer.Character
    if not char then return end

    local hrp = char:FindFirstChild("HumanoidRootPart")
    if not hrp then return end

    local hum = char:FindFirstChildOfClass("Humanoid")
    if hum then
        hum.Sit = false
        hum:SetStateEnabled(Enum.HumanoidStateType.Seated, false)
        hum:SetStateEnabled(Enum.HumanoidStateType.Climbing, false)
        hum.PlatformStand = true
        hum.AutoRotate = false
    end

    if globalTeleportMethod == "CFrame" then
        hrp.CFrame = cf + Vector3.new(0, 3, 0)
        fixCharacterState()
    elseif globalTeleportMethod == "Tween" then
        favenAI:Try("TeleportTween", function()
            local tweenInfo = TweenInfo.new(0.05, Enum.EasingStyle.Linear)
            local tweenTo = TweenService:Create(hrp, tweenInfo, {CFrame = cf + Vector3.new(0, 3, 0)})
            tweenTo:Play()
            tweenTo.Completed:Wait()
        end, false, "tp_tween_err")
        fixCharacterState()
    end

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
end)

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
        selectedWeapon = choice
    end
)

weaponTeleportsChan:Seperator()

local function countOwnedGuns()
    local char = LocalPlayer.Character
    local backpack = LocalPlayer:FindFirstChild("Backpack")
    local count = 0

    local function countInContainer(container)
        if not container then return end
        for _, item in ipairs(container:GetChildren()) do
            if item:IsA("Tool") then
                local name = item.Name:lower()
                if name:find("remington 870") or name:find("remington") or name:find("ak-47") or name:find("ak47") or name:find("m4a1") or name:find("m700") or name:find("mp5") or name:find("fal") then
                    count += 1
                end
            end
        end
    end

    countInContainer(char)
    countInContainer(backpack)
    return count
end

local function waitForAliveCharacter()
    while autoGrabWeaponsEnabled do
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
        local tweenInfo = TweenInfo.new(0.05, Enum.EasingStyle.Linear)
        local tweenTo = TweenService:Create(hrp, tweenInfo, {CFrame = CFrame.new(targetPos)})
        tweenTo:Play()
        tweenTo.Completed:Wait()

        task.wait(0.25)

        local tweenBack = TweenService:Create(hrp, tweenInfo, {CFrame = returnCF})
        tweenBack:Play()
        tweenBack.Completed:Wait()
    end, false, "grab_gun_err")

    fixCharacterState()
    return true
end

local function runAutoGrabSequence()
    if autoGrabRunning then return end
    autoGrabRunning = true

    favenAI:Try("AutoGrabSequence", function()
        while autoGrabWeaponsEnabled do
            local char, hrp, hum = waitForAliveCharacter()
            if not autoGrabWeaponsEnabled or not char or not hrp or not hum then
                break
            end

            local gunCount = countOwnedGuns()
            if gunCount < 2 then
                local isCrim = (LocalPlayer.Team and LocalPlayer.Team.Name == "Criminals")
                    or ((hrp.Position - Vector3.new(-943, 94, 2056)).Magnitude < (hrp.Position - Vector3.new(868, 40, 2342)).Magnitude)
                local pos1 = isCrim
                    and (ownsGamePass(1443271) and Vector3.new(-902, 91, 2047) or Vector3.new(-931, 91, 2039))
                    or (ownsGamePass(643697197) and Vector3.new(847, 97, 2229) or Vector3.new(813, 97, 2229))
                local pos2 = isCrim and Vector3.new(-938, 91, 2039) or Vector3.new(820, 97, 2229)

                local startCF = hrp.CFrame
                weaponCoolingDown = true

                if gunCount == 0 then
                    grabGunAndReturnNow(hrp, hum, pos1, startCF)
                    task.wait(1.5)

                    if autoGrabWeaponsEnabled then
                        local curChar = LocalPlayer.Character
                        local curHrp = curChar and curChar:FindFirstChild("HumanoidRootPart")
                        local curHum = curChar and curChar:FindFirstChildOfClass("Humanoid")
                        if curChar and curHrp and curHum and curHum.Health > 0 and countOwnedGuns() == 0 then
                            grabGunAndReturnNow(curHrp, curHum, pos2, startCF)
                        end
                    end
                elseif gunCount == 1 then
                    task.wait(1.5)
                    if autoGrabWeaponsEnabled then
                        local curChar = LocalPlayer.Character
                        local curHrp = curChar and curChar:FindFirstChild("HumanoidRootPart")
                        local curHum = curChar and curChar:FindFirstChildOfClass("Humanoid")
                        if curChar and curHrp and curHum and curHum.Health > 0 and countOwnedGuns() < 2 then
                            grabGunAndReturnNow(curHrp, curHum, pos2, startCF)
                        end
                    end
                end

                task.delay(3.2, function()
                    weaponCoolingDown = false
                end)
            end

            task.wait(0.5)
        end
    end, false, "autograb_loop_err")

    weaponCoolingDown = false
    autoGrabRunning = false
end

weaponTeleportsChan:Toggle("Auto Grab Weapons", false, function(state)
    autoGrabWeaponsEnabled = state
    if state then
        task.spawn(runAutoGrabSequence)
    end
end)

weaponTeleportsChan:Seperator()

weaponTeleportsChan:Button("Grab Guns", function()
    if not selectedWeapon or weaponCoolingDown then return end
    local targetPos = weaponLocations[selectedWeapon]
    if targetPos then
        task.spawn(function()
            grabSingleGunAtPosition(targetPos)
        end)
    end
end)

aimSettingsChannel:Dropdown(
    "Aimlock Mode",
    {"None", "All Teams Aimlock", "Guard/Crim Aimlock"},
    function(choice)
        aimlockMode = choice
    end
)

aimSettingsChannel:Seperator()

aimSettingsChannel:Textbox(
    "Aimlock Keybind",
    "Type key (e.g. Q, E, F)",
    false,
    function(text)
        local keyName = text:upper()
        if Enum.KeyCode[keyName] then
            aimlockKey = Enum.KeyCode[keyName]
            favenAI:Log("INFO", "Keybind changed to " .. keyName, true, "keybind_" .. keyName)
        end
    end
)

aimSettingsChannel:Seperator()

UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if gameProcessed then return end
    if input.KeyCode == aimlockKey then
        if aimlockMode ~= "None" then
            Aiming = not Aiming
            toggleSound:Play()
            favenAI:Log("INFO", "Aimlock is " .. (Aiming and "On" or "Off"), true, "aimlock_toggle")
        end
    end
end)

aimSettingsChannel:Seperator()

local triggerbotEnabled = false
local lastTriggerbotFire = 0

aimSettingsChannel:Toggle("Triggerbot", false, function(state)
    triggerbotEnabled = state
end)

local function hasLineOfSight(camPos, targetPart, targetChar)
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    local ignore = {}
    if LocalPlayer.Character then
        table.insert(ignore, LocalPlayer.Character)
    end
    params.FilterDescendantsInstances = ignore

    local direction = targetPart.Position - camPos
    local result = workspace:Raycast(camPos, direction, params)
    if not result then
        return true
    end
    return result.Instance and result.Instance:IsDescendantOf(targetChar)
end

local function getClosestEnemyInVision(cam)
    if not cam then return nil end
    local viewportCenter = Vector2.new(cam.ViewportSize.X * 0.5, cam.ViewportSize.Y * 0.5)
    local bestPart = nil
    local bestDist = math.huge

    for _, plr in ipairs(Players:GetPlayers()) do
        if IsValidTarget(plr, true) and plr.Character then
            local aimPart = plr.Character:FindFirstChild("Head") or plr.Character:FindFirstChild("Torso") or plr.Character:FindFirstChild("UpperTorso")
            if aimPart then
                local screenPos, onScreen = cam:WorldToViewportPoint(aimPart.Position)
                if onScreen and screenPos.Z > 0 and hasLineOfSight(cam.CFrame.Position, aimPart, plr.Character) then
                    local distFromCenter = (Vector2.new(screenPos.X, screenPos.Y) - viewportCenter).Magnitude
                    if distFromCenter < bestDist then
                        bestDist = distFromCenter
                        bestPart = aimPart
                    end
                end
            end
        end
    end

    return bestPart
end

RunService.RenderStepped:Connect(function()
    if not triggerbotEnabled then return end
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not char or not hum or hum.Health <= 0 then return end

    local cam = workspace.CurrentCamera
    local aimPart = getClosestEnemyInVision(cam)
    if aimPart then
        local activeTool = selectCombatWeaponTool(char)
        if not activeTool then return end

        local now = tick()
        if now - lastTriggerbotFire >= getTargetDelay() then
            lastTriggerbotFire = now
            fireWeaponAtPart(char, aimPart)
        end
    end
end)

weaponModsChan:Button("Instant Reload (favenAI)", function()
    favenAI:SmartInstantReload(LocalPlayer.Character)
end)

weaponModsChan:Seperator()

weaponModsChan:Button("Automatic Weapon", function()
    favenAI:ApplyWeaponMods(LocalPlayer.Character, false, autoFastFireEnabled, true, true)
end)

weaponModsChan:Seperator()

weaponModsChan:Slider("Fire Rate (RPS)", 1, 30, 15, function(value)
    weaponFireRate = value
    if autoFastFireEnabled then
        favenAI:ApplyWeaponMods(LocalPlayer.Character, false, true, false, false)
    end
end)

weaponModsChan:Seperator()

weaponModsChan:Toggle("Auto Fast Fire", false, function(state)
    autoFastFireEnabled = state
    if state then
        favenAI:ApplyWeaponMods(LocalPlayer.Character, false, true, true, false)
    end
end)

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

weaponModsChan:Button("Print AI Error Log", function()
    favenAI:PrintDiagnostics()
end)

weaponModsChan:Seperator()

local NoCollideTools = false

weaponModsChan:Toggle("NoCollide Tools", false, function(state)
    NoCollideTools = state
end)

local function makeToolNonCollide(tool)
    for _, obj in ipairs(tool:GetDescendants()) do
        if obj:IsA("BasePart") then
            obj.CanCollide = false
        end
    end
end

RunService.Heartbeat:Connect(function()
    if autoFastFireEnabled and LocalPlayer.Character then
        for _, tbl in ipairs(cachedWeaponTables) do
            if type(tbl) == "table" then
                patchWeaponTable(tbl, false, true, false)
            end
        end
    end

    if not NoCollideTools then return end

    local char = LocalPlayer.Character
    if not char then return end

    for _, tool in ipairs(char:GetChildren()) do
        if tool:IsA("Tool") then
            makeToolNonCollide(tool)
        end
    end

    for _, tool in ipairs(LocalPlayer.Backpack:GetChildren()) do
        if tool:IsA("Tool") then
            makeToolNonCollide(tool)
        end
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
    end
)

settingsChannel:Seperator()

local fullbrightLoop = nil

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
    end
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
