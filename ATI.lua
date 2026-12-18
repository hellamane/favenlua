local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local VirtualUser = game:GetService("VirtualUser")
local Lighting = game:GetService("Lighting")
local CoreGui = game:GetService("CoreGui")

local LocalPlayer = Players.LocalPlayer

local FavenLib = loadstring(game:HttpGet("https://raw.githubusercontent.com/hellamane/favenlua/refs/heads/main/FavenLib"))()

local ACCENT_PRESETS = {
	{ "Silver", Color3.fromRGB(220, 224, 230) },
	{ "Red", Color3.fromRGB(220, 75, 75) },
	{ "Green", Color3.fromRGB(85, 195, 130) },
	{ "Blue", Color3.fromRGB(85, 145, 235) },
	{ "Purple", Color3.fromRGB(165, 105, 235) },
	{ "Amber", Color3.fromRGB(235, 175, 65) },
}

local function syncAccentPicker()
	local guiParent = (gethui and gethui()) or CoreGui
	local gui = guiParent:FindFirstChild("faven.lua")
	if not gui then
		return
	end

	local settingsHolder = gui:FindFirstChild("MainFrame")
		and gui.MainFrame:FindFirstChild("SettingsFrame")
		and gui.MainFrame.SettingsFrame:FindFirstChild("Settings")
		and gui.MainFrame.SettingsFrame.Settings:FindFirstChild("SettingsHolder")

	if settingsHolder and not settingsHolder:FindFirstChild("AccentPickerRow") then
		local row = Instance.new("Frame")
		row.Name = "AccentPickerRow"
		row.Parent = settingsHolder
		row.BackgroundColor3 = FavenLib.Theme.PanelBg
		row.Position = UDim2.new(0, 235, 0, 230)
		row.Size = UDim2.new(0, 380, 0, 96)
		row.ZIndex = 16
		Instance.new("UICorner", row).CornerRadius = UDim.new(0, 6)

		local stroke = Instance.new("UIStroke")
		stroke.Color = FavenLib.Theme.Stroke
		stroke.Thickness = 1
		stroke.Parent = row

		FavenLib:BindTheme(row, "BackgroundColor3", "PanelBg", 0.18)
		FavenLib:BindTheme(stroke, "Color", "Stroke", 0.18)

		local title = Instance.new("TextLabel")
		title.Parent = row
		title.BackgroundTransparency = 1
		title.Position = UDim2.new(0, 14, 0, 8)
		title.Size = UDim2.new(1, -28, 0, 18)
		title.Font = Enum.Font.GothamBold
		title.Text = "UI ACCENT COLOR"
		title.TextSize = 12
		title.TextXAlignment = Enum.TextXAlignment.Left
		title.ZIndex = 17
		FavenLib:BindTheme(title, "TextColor3", "TextPrimary", 0.18)

		for i, item in ipairs(ACCENT_PRESETS) do
			local btn = Instance.new("TextButton")
			btn.Parent = row
			btn.BackgroundColor3 = item[2]
			btn.Position = UDim2.new(0, 14 + ((i - 1) * 60), 0, 38)
			btn.Size = UDim2.new(0, 52, 0, 36)
			btn.Font = Enum.Font.GothamBold
			btn.Text = item[1]
			btn.TextColor3 = Color3.fromRGB(20, 21, 24)
			btn.TextSize = 10
			btn.AutoButtonColor = false
			btn.ZIndex = 17
			Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 5)

			btn.MouseButton1Click:Connect(function()
				FavenLib:SetAccent(item[2], true, 0.2)
				FavenLib:Log("Accent switched to " .. item[1], "UI")
			end)
		end
	end
end

local win = FavenLib:Window("faven.lua")
local serv = win:Server("World 1", "")

local autofarm = serv:Channel("Autofarm")
local upgrades = serv:Channel("Upgrades")
local tweaks = serv:Channel("Tweaks")
local settings = serv:Channel("Settings")

local RemotesFolder = ReplicatedStorage:FindFirstChild("AtomicGame")
	and ReplicatedStorage.AtomicGame:FindFirstChild("Remotes")

local function findRemote(names)
	if not RemotesFolder then
		return nil
	end
	for _, name in ipairs(names) do
		local remote = RemotesFolder:FindFirstChild(name)
		if remote and remote:IsA("RemoteEvent") then
			return remote
		end
	end
	return nil
end

local BuyProtonUpgrade = findRemote({ "BuyProtonUpgrade", "BuyUpgrade", "Upgrade" })
local BuyElectronUpgrade = findRemote({ "BuyElectronUpgrade", "BuyUpgrade", "Upgrade" })
local BuyAtomUpgrade = findRemote({ "BuyAtomUpgrade", "BuyUpgrade", "Upgrade" })
local PrestigeRemote = findRemote({ "Prestige" })
local QuickOfferCloseRemote = findRemote({ "QuickOfferClose" })
local ConverseRemote = findRemote({ "Converse", "ConvertElectrons", "ConverseElectrons", "BuyElectron" })
local AtomConverseRemote = findRemote({ "ConvertAtoms", "ConverseAtoms", "AtomConvert", "Convert" }) or ConverseRemote

local SUFFIX_MULTIPLIERS = {
	k = 1e3,
	m = 1e6,
	b = 1e9,
	t = 1e12,
	qa = 1e15,
	qd = 1e15,
	qi = 1e18,
	qn = 1e18,
	sx = 1e21,
	sp = 1e24,
	oc = 1e27,
	no = 1e30,
	dc = 1e33,
}

local function parseFormattedNumber(raw)
	if typeof(raw) == "number" then
		return raw
	end
	if typeof(raw) ~= "string" then
		return 0
	end

	local cleaned = raw:gsub(",", ""):gsub("%s+", ""):lower()
	local numPart, suffix = cleaned:match("([%d%.]+)([a-z]*)")
	local value = tonumber(numPart)
	if not value then
		return 0
	end

	if suffix and suffix ~= "" then
		value *= (SUFFIX_MULTIPLIERS[suffix] or 1)
	end

	return value
end

local function readWallGain(wallName, cardName)
	local upgWalls = workspace:FindFirstChild("UpgWalls")
	local wall = upgWalls and upgWalls:FindFirstChild(wallName)
	local board = wall and wall:FindFirstChild("Board")
	local gui = board and board:FindFirstChild("UpgradesGui")
	local root = gui and gui:FindFirstChild("Root")
	local content = root and root:FindFirstChild("Content")
	local cardsArea = content and content:FindFirstChild("CardsArea")
	local cards = cardsArea and cardsArea:FindFirstChild("Cards")
	local card = cards and cards:FindFirstChild(cardName)
	local gainLabel = card and card:FindFirstChild("Gain")

	if gainLabel and (gainLabel:IsA("TextLabel") or gainLabel:IsA("TextBox")) then
		return parseFormattedNumber(gainLabel.Text)
	end

	return 0
end

local function getElectronGain()
	return readWallGain("Stage1ElectronWall", "Rebirth")
end

local function getAvailableAtoms()
	return readWallGain("AtomConverterWall", "Convert")
end

local SPEED_TIERS = {
	[1] = 180,
	[2] = 320,
	[3] = 500,
	[4] = 750,
	[5] = 1100,
}

local COLLECT_PROTONS = false
local TWEEN_SPEED_LEVEL = 5
local COLLECT_DELAY = 0.02
local collectRunning = false
local activeTween = nil

local function getAnchorPart(obj)
	if obj:IsA("BasePart") then
		return obj
	end
	if obj:IsA("Model") then
		return obj.PrimaryPart or obj:FindFirstChildWhichIsA("BasePart", true)
	end
	return nil
end

local function tweenToTarget(targetPart)
	local char = LocalPlayer.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not root or not targetPart or not targetPart.Parent then
		return
	end

	local speed = SPEED_TIERS[TWEEN_SPEED_LEVEL] or 1100
	local distance = (root.Position - targetPart.Position).Magnitude
	local duration = math.clamp(distance / speed, 0.01, 0.35)

	if activeTween then
		activeTween:Cancel()
		activeTween = nil
	end

	local tween = TweenService:Create(
		root,
		TweenInfo.new(duration, Enum.EasingStyle.Linear),
		{ CFrame = targetPart.CFrame + Vector3.new(0, 2.5, 0) }
	)
	activeTween = tween
	tween:Play()

	local elapsed = 0
	while tween.PlaybackState == Enum.PlaybackState.Playing and COLLECT_PROTONS do
		elapsed += task.wait(0.01)
		if elapsed >= duration + 0.05 then
			break
		end
	end

	if not COLLECT_PROTONS and activeTween then
		activeTween:Cancel()
		activeTween = nil
	end
end

local function collectProtonsOnce()
	local folder = workspace:FindFirstChild("LocalProtons")
	if not folder then
		return
	end

	for _, obj in ipairs(folder:GetDescendants()) do
		if not COLLECT_PROTONS then
			break
		end

		local part = getAnchorPart(obj)
		if part and part.Parent then
			tweenToTarget(part)
			task.wait(COLLECT_DELAY)
		end
	end
end

local function startCollectProtons()
	if collectRunning then
		return
	end
	collectRunning = true

	task.spawn(function()
		while COLLECT_PROTONS do
			collectProtonsOnce()
			task.wait(0.05)
		end
		if activeTween then
			activeTween:Cancel()
			activeTween = nil
		end
		collectRunning = false
	end)
end

-- ============================================================
-- AUTOFARM CHANNEL
-- ============================================================
autofarm:Label("Proton Autofarm")
autofarm:Seperator()

autofarm:Toggle("Collect Protons", false, function(bool)
	COLLECT_PROTONS = bool
	FavenLib:Log("Collect Protons = " .. tostring(bool), "FARM")
	if bool then
		startCollectProtons()
	elseif activeTween then
		activeTween:Cancel()
		activeTween = nil
	end
end, "atomic.collect_protons")

autofarm:Slider("Tween Speed", 1, 5, 5, function(val)
	TWEEN_SPEED_LEVEL = math.clamp(val, 1, 5)
	FavenLib:Log("Tween Speed tier -> " .. tostring(TWEEN_SPEED_LEVEL), "FARM")
end, "atomic.tween_speed")

autofarm:Seperator()
autofarm:Label("Electron Autofarm")

local AUTO_CONVERSE = false
local CONVERSE_AMOUNT = 1
local converseRunning = false

local function converseOnce()
	local availableGain = getElectronGain()
	if availableGain < CONVERSE_AMOUNT then
		return
	end

	if ConverseRemote then
		pcall(function()
			ConverseRemote:FireServer(CONVERSE_AMOUNT)
			FavenLib:Log(string.format("Converted electrons (target: %s, gain: %s)", tostring(CONVERSE_AMOUNT), tostring(availableGain)), "CONV")
		end)
	end
end

local function startAutoConverse()
	if converseRunning then
		return
	end
	converseRunning = true

	task.spawn(function()
		while AUTO_CONVERSE do
			converseOnce()
			task.wait(0.5)
		end
		converseRunning = false
	end)
end

autofarm:Toggle("Auto Converse", false, function(bool)
	AUTO_CONVERSE = bool
	FavenLib:Log("Auto Converse = " .. tostring(bool), "CONV")
	if bool then
		startAutoConverse()
	end
end, "atomic.auto_converse")

autofarm:Textbox("Converse Amount", "e.g. 1, 1.6m, 1.5t", false, function(text)
	local parsed = math.max(1, math.floor(parseFormattedNumber(text)))
	CONVERSE_AMOUNT = parsed
	FavenLib:Log("Converse Amount -> " .. tostring(parsed), "CONV")
end, "atomic.converse_amount")

autofarm:Seperator()
autofarm:Label("Atom Autofarm")

local AUTO_REBIRTH = false
local rebirthRunning = false

local function startAutoRebirth()
	if rebirthRunning then
		return
	end
	rebirthRunning = true

	task.spawn(function()
		while AUTO_REBIRTH do
			if PrestigeRemote then
				pcall(function()
					PrestigeRemote:FireServer()
				end)
			end
			task.wait(0.5)
		end
		rebirthRunning = false
	end)
end

autofarm:Toggle("Auto Rebirth", false, function(bool)
	AUTO_REBIRTH = bool
	FavenLib:Log("Auto Rebirth = " .. tostring(bool), "ATOM")
	if bool then
		startAutoRebirth()
	end
end, "atomic.auto_rebirth")

local AUTO_ATOM_CONVERSE = false
local ATOM_CONVERSE_AMOUNT = 1
local atomConverseRunning = false

local function converseAtomsOnce()
	local availableAtoms = getAvailableAtoms()
	if availableAtoms < ATOM_CONVERSE_AMOUNT then
		return
	end

	if AtomConverseRemote then
		pcall(function()
			AtomConverseRemote:FireServer(ATOM_CONVERSE_AMOUNT)
			FavenLib:Log(string.format("Converted atoms (target: %s, available: %s)", tostring(ATOM_CONVERSE_AMOUNT), tostring(availableAtoms)), "ATOM")
		end)
	end
end

local function startAutoAtomConverse()
	if atomConverseRunning then
		return
	end
	atomConverseRunning = true

	task.spawn(function()
		while AUTO_ATOM_CONVERSE do
			converseAtomsOnce()
			task.wait(0.5)
		end
		atomConverseRunning = false
	end)
end

autofarm:Toggle("Auto Converse (Atoms)", false, function(bool)
	AUTO_ATOM_CONVERSE = bool
	FavenLib:Log("Auto Converse (Atoms) = " .. tostring(bool), "ATOM")
	if bool then
		startAutoAtomConverse()
	end
end, "atomic.auto_atom_converse")

autofarm:Textbox("Atom Converse Amount", "e.g. 1, 1.6m, 1.6qd", false, function(text)
	local parsed = math.max(1, math.floor(parseFormattedNumber(text)))
	ATOM_CONVERSE_AMOUNT = parsed
	FavenLib:Log("Atom Converse Amount -> " .. tostring(parsed), "ATOM")
end, "atomic.atom_converse_amount")

-- ============================================================
-- SCREEN GUI BOARD SCRAPER (PLAYERGUI ONLY)
-- ============================================================
local ALL_OPTION = "All Board Upgrades"

local SKIP_TEXT = {
	[""] = true,
	["buy"] = true,
	["max"] = true,
	["maxed"] = true,
	["locked"] = true,
	["convert"] = true,
	["rebirth"] = true,
	["close"] = true,
	["upgrades"] = true,
	["proton upgrades"] = true,
	["electron upgrades"] = true,
	["atom upgrades"] = true,
}

local function cleanBoardText(raw)
	if type(raw) ~= "string" then
		return nil
	end
	local s = raw:gsub("<[^>]->", ""):match("^%s*(.-)%s*$")
	if not s or s == "" or #s > 32 then
		return nil
	end
	local l = s:lower()
	if SKIP_TEXT[l] then
		return nil
	end
	if l:find("level%s*%d")
		or l:find("needs%s+")
		or l:find("max%s*%(x")
		or l:find("banked")
		or l:find("multiplies every")
		or l:find("unlocks the")
		or l:find("makes atoms")
		or l:find("roller spins")
		or l:find("roll more")
		or l:find("rarer elements")
		or l:find("run around")
		or l:find("collector grabs")
		or l:find("->")
		or l:match("^x?%d+%.?%d*%s*[kmbtdqsnoc]?/?s?$")
	then
		return nil
	end
	return s
end

local function detectBoardCategory(root)
	local name = root.Name:lower()
	if name:find("atom") then
		return "atom"
	elseif name:find("electron") then
		return "electron"
	elseif name:find("proton") then
		return "proton"
	end

	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("TextLabel") or d:IsA("TextButton") then
			local l = d.Text:lower()
			if l:find("atom upgrades") then
				return "atom"
			elseif l:find("electron upgrades") then
				return "electron"
			elseif l:find("proton upgrades") then
				return "proton"
			end
		end
	end
	return nil
end

local function extractBoardNames(boardRoot)
	local names = {}
	local seen = {}

	local function push(txt)
		local cleaned = cleanBoardText(txt)
		if cleaned then
			local k = cleaned:lower()
			if not seen[k] then
				seen[k] = true
				table.insert(names, cleaned)
			end
		end
	end

	-- Look for card containers that hold a Buy/Max/Gain/Level child
	for _, d in ipairs(boardRoot:GetDescendants()) do
		if d:IsA("GuiObject") then
			local hasAction = d:FindFirstChild("Buy", true)
				or d:FindFirstChild("Max", true)
				or d:FindFirstChild("Gain", true)
				or d:FindFirstChild("Level", true)

			if hasAction then
				local bestLabel = nil
				local bestY = math.huge
				for _, child in ipairs(d:GetDescendants()) do
					if child:IsA("TextLabel") and cleanBoardText(child.Text) then
						local y = child.AbsolutePosition.Y
						if y < bestY then
							bestY = y
							bestLabel = child.Text
						end
					end
				end
				if bestLabel then
					push(bestLabel)
				end
			end
		end
	end

	return names
end

local function scrapeUpgradeBoards()
	local boards = {
		proton = {},
		electron = {},
		atom = {},
	}

	local playerGui = LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if not playerGui then
		return boards
	end

	for _, gui in ipairs(playerGui:GetDescendants()) do
		if gui:IsA("ScreenGui") or gui:IsA("Frame") or gui:IsA("CanvasGroup") then
			local cat = detectBoardCategory(gui)
			if cat then
				local found = extractBoardNames(gui)
				local seen = {}
				for _, existing in ipairs(boards[cat]) do
					seen[existing:lower()] = true
				end
				for _, n in ipairs(found) do
					if not seen[n:lower()] then
						seen[n:lower()] = true
						table.insert(boards[cat], n)
					end
				end
			end
		end
	end

	return boards
end

local boards = scrapeUpgradeBoards()

local function buildDropdownOptions(list)
	local out = { ALL_OPTION }
	for _, n in ipairs(list) do
		table.insert(out, n)
	end
	return out
end

local UpgradeState = {
	proton = {
		selected = ALL_OPTION,
		list = boards.proton,
		auto = false,
		buyMax = false,
		interval = 0.35,
		running = false,
		remote = BuyProtonUpgrade,
	},
	electron = {
		selected = ALL_OPTION,
		list = boards.electron,
		auto = false,
		buyMax = false,
		interval = 0.35,
		running = false,
		remote = BuyElectronUpgrade,
	},
	atom = {
		selected = ALL_OPTION,
		list = boards.atom,
		auto = false,
		buyMax = false,
		interval = 0.35,
		running = false,
		remote = BuyAtomUpgrade,
	},
}

local function fireSingleUpgrade(category, upgradeName)
	local cfg = UpgradeState[category]
	if not cfg or not cfg.remote or not upgradeName then
		return
	end
	pcall(function()
		cfg.remote:FireServer(upgradeName, cfg.buyMax)
	end)
end

local function buyCategoryOnce(category)
	local cfg = UpgradeState[category]
	if not cfg then
		return
	end

	if cfg.selected == ALL_OPTION then
		if #cfg.list == 0 then
			-- Fallback if board isn't mounted yet: still fire remote with nil/true so user isn't stuck
			pcall(function()
				cfg.remote:FireServer(nil, cfg.buyMax)
			end)
			return
		end
		for _, name in ipairs(cfg.list) do
			if not cfg.auto then
				break
			end
			fireSingleUpgrade(category, name)
			task.wait(0.06)
		end
	else
		fireSingleUpgrade(category, cfg.selected)
	end
end

local function startCategoryLoop(category, tag)
	local cfg = UpgradeState[category]
	if not cfg or cfg.running then
		return
	end
	cfg.running = true

	task.spawn(function()
		while cfg.auto do
			buyCategoryOnce(category)
			task.wait(cfg.interval)
		end
		cfg.running = false
		FavenLib:Log(tag .. " auto-buy stopped", "UPG")
	end)
end

local function refreshBoards(tag)
	local fresh = scrapeUpgradeBoards()
	UpgradeState.proton.list = fresh.proton
	UpgradeState.electron.list = fresh.electron
	UpgradeState.atom.list = fresh.atom
	if tag then
		FavenLib:Log(string.format("%s: P=%d E=%d A=%d", tag, #fresh.proton, #fresh.electron, #fresh.atom), "UPG")
	end
end

-- ============================================================
-- UPGRADES CHANNEL (INDEPENDENT PROTON / ELECTRON / ATOM)
-- ============================================================
upgrades:Label("Proton Upgrades")
upgrades:Seperator()

upgrades:Dropdown("Proton Upgrades", buildDropdownOptions(boards.proton), function(choice)
	UpgradeState.proton.selected = choice
	FavenLib:Log("Proton target -> " .. tostring(choice), "UPG")
end, "upgrades.proton_dropdown")

upgrades:Toggle("Auto Buy Proton Upgrades", false, function(bool)
	UpgradeState.proton.auto = bool
	if bool then
		refreshBoards("Board sync")
		startCategoryLoop("proton", "Proton")
	end
end, "upgrades.auto_proton")

upgrades:Toggle("Buy Max Proton Upgrades", false, function(bool)
	UpgradeState.proton.buyMax = bool
end, "upgrades.buy_max_proton")

upgrades:Slider("Proton Buy Interval (ds)", 1, 20, 4, function(val)
	UpgradeState.proton.interval = val / 10
end, "upgrades.interval_proton")

upgrades:Button("Buy Proton Once", function()
	refreshBoards(nil)
	buyCategoryOnce("proton")
end)

upgrades:Seperator()
upgrades:Label("Electron Upgrades")

upgrades:Dropdown("Electron Upgrades", buildDropdownOptions(boards.electron), function(choice)
	UpgradeState.electron.selected = choice
	FavenLib:Log("Electron target -> " .. tostring(choice), "UPG")
end, "upgrades.electron_dropdown")

upgrades:Toggle("Auto Buy Electron Upgrades", false, function(bool)
	UpgradeState.electron.auto = bool
	if bool then
		refreshBoards("Board sync")
		startCategoryLoop("electron", "Electron")
	end
end, "upgrades.auto_electron")

upgrades:Toggle("Buy Max Electron Upgrades", false, function(bool)
	UpgradeState.electron.buyMax = bool
end, "upgrades.buy_max_electron")

upgrades:Slider("Electron Buy Interval (ds)", 1, 20, 4, function(val)
	UpgradeState.electron.interval = val / 10
end, "upgrades.interval_electron")

upgrades:Button("Buy Electron Once", function()
	refreshBoards(nil)
	buyCategoryOnce("electron")
end)

upgrades:Seperator()
upgrades:Label("Atom Upgrades")

upgrades:Dropdown("Atom Upgrades", buildDropdownOptions(boards.atom), function(choice)
	UpgradeState.atom.selected = choice
	FavenLib:Log("Atom target -> " .. tostring(choice), "UPG")
end, "upgrades.atom_dropdown")

upgrades:Toggle("Auto Buy Atom Upgrades", false, function(bool)
	UpgradeState.atom.auto = bool
	if bool then
		refreshBoards("Board sync")
		startCategoryLoop("atom", "Atom")
	end
end, "upgrades.auto_atom")

upgrades:Toggle("Buy Max Atom Upgrades", false, function(bool)
	UpgradeState.atom.buyMax = bool
end, "upgrades.buy_max_atom")

upgrades:Slider("Atom Buy Interval (ds)", 1, 20, 4, function(val)
	UpgradeState.atom.interval = val / 10
end, "upgrades.interval_atom")

upgrades:Button("Buy Atom Once", function()
	refreshBoards(nil)
	buyCategoryOnce("atom")
end)

upgrades:Seperator()
upgrades:Button("Rescan Board GUIs", function()
	refreshBoards("Rescanned boards")
end)

-- ============================================================
-- TWEAKS CHANNEL
-- ============================================================
local UpgradesFolder = LocalPlayer:FindFirstChild("Upgrades")
local upgradeMap = {}
local selectedUpgradeName = nil

if UpgradesFolder then
	for _, item in ipairs(UpgradesFolder:GetDescendants()) do
		if item:IsA("ValueBase") then
			upgradeMap[item.Name] = item
		end
	end
end

tweaks:Label("LocalPlayer.Upgrades Editor")
tweaks:Seperator()

local selectedUpgradeLabel = tweaks:Label("Selected: None")

local function bindTweaksDropdown(label, list, key)
	local opts = #list > 0 and list or { "None Found" }
	tweaks:Dropdown(label, opts, function(choice)
		if choice == "None Found" then
			return
		end
		selectedUpgradeName = choice
		local inst = upgradeMap[choice]
		selectedUpgradeLabel:Set("Selected: " .. choice .. (inst and (" (Val: " .. tostring(inst.Value) .. ")") or " (No ValueBase)"))
	end, key)
end

bindTweaksDropdown("Proton Upgrades", boards.proton, "tweaks.proton_dropdown")
bindTweaksDropdown("Electron Upgrades", boards.electron, "tweaks.electron_dropdown")
bindTweaksDropdown("Atom Upgrades", boards.atom, "tweaks.atom_dropdown")

tweaks:Textbox("Enter Value", "e.g. 500, 1.6m, 1.6qd", false, function(text)
	if not selectedUpgradeName then
		FavenLib:Log("Select an upgrade first before entering a value", "WARN")
		return
	end

	local targetVal = upgradeMap[selectedUpgradeName]
	if not targetVal then
		FavenLib:Log(selectedUpgradeName .. " is not a ValueBase under LocalPlayer.Upgrades", "WARN")
		return
	end

	local ok, err = pcall(function()
		if targetVal:IsA("NumberValue") or targetVal:IsA("IntValue") then
			targetVal.Value = parseFormattedNumber(text)
		elseif targetVal:IsA("BoolValue") then
			local l = text:lower()
			targetVal.Value = (l == "true" or l == "1" or l == "on")
		else
			targetVal.Value = text
		end
	end)

	if ok then
		selectedUpgradeLabel:Set("Selected: " .. selectedUpgradeName .. " (Val: " .. tostring(targetVal.Value) .. ")")
		FavenLib:Log(selectedUpgradeName .. " set to " .. tostring(targetVal.Value), "TWK")
	else
		FavenLib:Log("Failed to set " .. selectedUpgradeName .. ": " .. tostring(err), "WARN")
	end
end, "tweaks.enter_value")

-- ============================================================
-- SETTINGS CHANNEL
-- ============================================================
local TARGET_WALKSPEED = 16
local TARGET_JUMPPOWER = 50
local WALKSPEED_LOOP = false
local JUMPPOWER_LOOP = false
local INF_JUMP = false
local NOCLIP = false
local ANTI_AFK = false
local ANTI_POPUP = false
local antiPopupRunning = false
local noclipConn = nil
local antiAfkConn = nil

settings:Label("Movement")
settings:Seperator()

settings:Slider("WalkSpeed", 16, 150, 16, function(val)
	TARGET_WALKSPEED = val
	WALKSPEED_LOOP = (val > 16)
	local char = LocalPlayer.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.WalkSpeed = val
	end
end, "settings.walkspeed")

settings:Slider("JumpPower", 50, 200, 50, function(val)
	TARGET_JUMPPOWER = val
	JUMPPOWER_LOOP = (val > 50)
	local char = LocalPlayer.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.UseJumpPower = true
		hum.JumpPower = val
	end
end, "settings.jumppower")

task.spawn(function()
	while task.wait(0.1) do
		local char = LocalPlayer.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hum then
			if WALKSPEED_LOOP and hum.WalkSpeed ~= TARGET_WALKSPEED then
				hum.WalkSpeed = TARGET_WALKSPEED
			end
			if JUMPPOWER_LOOP then
				hum.UseJumpPower = true
				if hum.JumpPower ~= TARGET_JUMPPOWER then
					hum.JumpPower = TARGET_JUMPPOWER
				end
			end
		end
	end
end)

settings:Seperator()
settings:Label("Utility")

settings:Toggle("Inf Jump", false, function(bool)
	INF_JUMP = bool
	FavenLib:Log("Inf Jump = " .. tostring(bool), "SET")
end, "settings.inf_jump")

UserInputService.JumpRequest:Connect(function()
	if INF_JUMP then
		local char = LocalPlayer.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hum then
			hum:ChangeState(Enum.HumanoidStateType.Jumping)
		end
	end
end)

settings:Toggle("Noclip", false, function(bool)
	NOCLIP = bool
	FavenLib:Log("Noclip = " .. tostring(bool), "SET")
	if NOCLIP then
		if not noclipConn then
			noclipConn = RunService.Stepped:Connect(function()
				if not NOCLIP then
					return
				end
				local char = LocalPlayer.Character
				if char then
					for _, part in ipairs(char:GetDescendants()) do
						if part:IsA("BasePart") then
							part.CanCollide = false
						end
					end
				end
			end)
		end
	else
		if noclipConn then
			noclipConn:Disconnect()
			noclipConn = nil
		end
	end
end, "settings.noclip")

settings:Toggle("Boost FPS", false, function(bool)
	FavenLib:Log("Boost FPS = " .. tostring(bool), "SET")
	pcall(function()
		Lighting.GlobalShadows = not bool
		Lighting.FogEnd = bool and 9e9 or 100000
		if bool then
			for _, obj in ipairs(workspace:GetDescendants()) do
				if obj:IsA("ParticleEmitter") or obj:IsA("Trail") or obj:IsA("Smoke") or obj:IsA("Fire") or obj:IsA("Sparkles") then
					obj.Enabled = false
				elseif obj:IsA("Decal") or obj:IsA("Texture") then
					obj.Transparency = 1
				end
			end
		end
	end)
end, "settings.boost_fps")

settings:Toggle("Anti AFK", false, function(bool)
	ANTI_AFK = bool
	FavenLib:Log("Anti AFK = " .. tostring(bool), "SET")
	if ANTI_AFK then
		if not antiAfkConn then
			antiAfkConn = LocalPlayer.Idled:Connect(function()
				if ANTI_AFK then
					VirtualUser:CaptureController()
					VirtualUser:ClickButton2(Vector2.new())
				end
			end)
		end
	else
		if antiAfkConn then
			antiAfkConn:Disconnect()
			antiAfkConn = nil
		end
	end
end, "settings.anti_afk")

local function startAntiPopup()
	if antiPopupRunning then
		return
	end
	antiPopupRunning = true

	task.spawn(function()
		while ANTI_POPUP do
			if QuickOfferCloseRemote then
				pcall(function()
					QuickOfferCloseRemote:FireServer()
				end)
			end
			task.wait(0.25)
		end
		antiPopupRunning = false
	end)
end

settings:Toggle("Anti Popup", false, function(bool)
	ANTI_POPUP = bool
	FavenLib:Log("Anti Popup = " .. tostring(bool), "SET")
	if bool then
		startAntiPopup()
	end
end, "settings.anti_popup")

task.defer(function()
	syncAccentPicker()
	refreshBoards("Initial board scan")
	if not BuyProtonUpgrade then
		FavenLib:Log("Proton buy remote not found under ReplicatedStorage.AtomicGame.Remotes", "WARN")
	end
	if not ConverseRemote then
		FavenLib:Log("Converse remote not found; Auto Converse will idle", "WARN")
	end
	if not PrestigeRemote then
		FavenLib:Log("Prestige remote not found under ReplicatedStorage.AtomicGame.Remotes", "WARN")
	end
	if not QuickOfferCloseRemote then
		FavenLib:Log("QuickOfferClose remote not found under ReplicatedStorage.AtomicGame.Remotes", "WARN")
	end
end)
