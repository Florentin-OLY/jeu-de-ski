--!strict
-- CompetitionMenu.Controller: Mountain Map Fast Travel [M], Game Modes [J], Challenges & Settings

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local lp = Players.LocalPlayer
local gui = script.Parent :: ScreenGui
gui.DisplayOrder = 15
gui.Enabled = false

local sps = lp:WaitForChild("PlayerScripts")
local InputController = require(sps:WaitForChild("Controllers"):WaitForChild("InputController"))
local WorldConfig = require(ReplicatedStorage.Configurations.WorldConfig)

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local teleportZoneRE = remotes:WaitForChild("TeleportZone") :: RemoteEvent
local startModeRE = remotes:WaitForChild("StartMode") :: RemoteEvent
local joinCompRE = remotes:WaitForChild("JoinCompetition") :: RemoteEvent
local updateSettingsRE = remotes:WaitForChild("UpdateSettings") :: RemoteEvent
local getProfileRF = remotes:WaitForChild("GetProfile") :: RemoteFunction

local activeTab = "Map" -- Map | Modes | Challenges | Settings
local profile: any = nil

local bg = Instance.new("Frame", gui)
bg.Size = UDim2.fromScale(1, 1)
bg.BackgroundColor3 = Color3.fromRGB(6, 10, 16)
bg.BackgroundTransparency = 0.35

local modal = Instance.new("Frame", bg)
modal.Size = UDim2.new(0, 780, 0, 510)
modal.Position = UDim2.new(0.5, -390, 0.5, -255)
modal.BackgroundColor3 = Color3.fromRGB(14, 19, 27)
modal.BackgroundTransparency = 0.06
Instance.new("UICorner", modal).CornerRadius = UDim.new(0, 14)
local stroke = Instance.new("UIStroke", modal)
stroke.Color = Color3.fromRGB(56, 189, 248)
stroke.Transparency = 0.5

local header = Instance.new("TextLabel", modal)
header.Size = UDim2.new(0.7, 0, 0, 34)
header.Position = UDim2.new(0, 22, 0, 14)
header.BackgroundTransparency = 1
header.Text = "MOUNTAIN HUB & COMPETITIONS"
header.TextColor3 = Color3.fromRGB(248, 250, 252)
header.Font = Enum.Font.GothamBlack
header.TextSize = 22
header.TextXAlignment = Enum.TextXAlignment.Left

local closeBtn = Instance.new("TextButton", modal)
closeBtn.Size = UDim2.new(0, 34, 0, 34)
closeBtn.Position = UDim2.new(1, -48, 0, 14)
closeBtn.BackgroundColor3 = Color3.fromRGB(30, 41, 59)
closeBtn.Text = "✕"
closeBtn.TextColor3 = Color3.fromRGB(248, 250, 252)
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextSize = 16
Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 8)

local tabBar = Instance.new("Frame", modal)
tabBar.Size = UDim2.new(1, -44, 0, 36)
tabBar.Position = UDim2.new(0, 22, 0, 56)
tabBar.BackgroundTransparency = 1
local tabLayout = Instance.new("UIListLayout", tabBar)
tabLayout.FillDirection = Enum.FillDirection.Horizontal
tabLayout.Padding = UDim.new(0, 8)

local content = Instance.new("ScrollingFrame", modal)
content.Size = UDim2.new(1, -44, 1, -118)
content.Position = UDim2.new(0, 22, 0, 102)
content.BackgroundTransparency = 1
content.BorderSizePixel = 0
content.AutomaticCanvasSize = Enum.AutomaticSize.Y
content.CanvasSize = UDim2.new(0, 0, 0, 0)
local listLayout = Instance.new("UIListLayout", content)
listLayout.Padding = UDim.new(0, 8)

local tabBtns: { [string]: TextButton } = {}
local rebuild: () -> ()

local function setOpen(open: boolean)
	gui.Enabled = open
	lp:SetAttribute("UIModalOpen", open)
	if open then
		local ok, p = pcall(function() return getProfileRF:InvokeServer() end)
		if ok and p then profile = p end
		rebuild()
	end
end

for _, tName in ipairs({ "Map", "Modes", "Challenges", "Settings" }) do
	local tb = Instance.new("TextButton", tabBar)
	tb.Size = UDim2.new(0, 130, 0, 34)
	tb.Text = string.upper(tName)
	tb.Font = Enum.Font.GothamBold
	tb.TextSize = 13
	Instance.new("UICorner", tb).CornerRadius = UDim.new(0, 8)
	tabBtns[tName] = tb
	tb.MouseButton1Click:Connect(function()
		activeTab = tName
		rebuild()
	end)
end

local function makeRow(title: string, desc: string, btnLabel: string, btnColor: Color3, onClick: () -> ())
	local r = Instance.new("Frame", content)
	r.Size = UDim2.new(1, -10, 0, 64)
	r.BackgroundColor3 = Color3.fromRGB(22, 29, 41)
	Instance.new("UICorner", r).CornerRadius = UDim.new(0, 10)

	local t = Instance.new("TextLabel", r)
	t.Size = UDim2.new(0.68, 0, 0, 24)
	t.Position = UDim2.new(0, 16, 0, 8)
	t.BackgroundTransparency = 1
	t.Text = title
	t.TextColor3 = Color3.fromRGB(248, 250, 252)
	t.Font = Enum.Font.GothamBold
	t.TextSize = 15
	t.TextXAlignment = Enum.TextXAlignment.Left

	local d = Instance.new("TextLabel", r)
	d.Size = UDim2.new(0.68, 0, 0, 22)
	d.Position = UDim2.new(0, 16, 0, 34)
	d.BackgroundTransparency = 1
	d.Text = desc
	d.TextColor3 = Color3.fromRGB(148, 163, 184)
	d.Font = Enum.Font.Gotham
	d.TextSize = 12
	d.TextXAlignment = Enum.TextXAlignment.Left

	local b = Instance.new("TextButton", r)
	b.Size = UDim2.new(0, 148, 0, 38)
	b.Position = UDim2.new(1, -162, 0.5, -19)
	b.BackgroundColor3 = btnColor
	b.Text = btnLabel
	b.TextColor3 = Color3.fromRGB(15, 23, 42)
	b.Font = Enum.Font.GothamBold
	b.TextSize = 13
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 8)
	b.MouseButton1Click:Connect(onClick)
end

rebuild = function()
	for _, c in ipairs(content:GetChildren()) do
		if c:IsA("Frame") then c:Destroy() end
	end
	for k, btn in pairs(tabBtns) do
		local act = (k == activeTab)
		btn.BackgroundColor3 = if act then Color3.fromRGB(14, 165, 233) else Color3.fromRGB(28, 36, 50)
		btn.TextColor3 = Color3.fromRGB(248, 250, 252)
	end

	if activeTab == "Map" then
		for _, tp in ipairs(WorldConfig.QuickTeleports) do
			makeRow(tp.Name, "Drop-In Fast Travel • Instant Spawn", "FAST TRAVEL", Color3.fromRGB(56, 189, 248), function()
				teleportZoneRE:FireServer(tp.Id)
				setOpen(false)
			end)
		end
	elseif activeTab == "Modes" then
		makeRow("LIVE SERVER CONTEST", "Join the active server-wide freestyle event!", "JOIN CONTEST", Color3.fromRGB(245, 158, 11), function()
			joinCompRE:FireServer()
			setOpen(false)
		end)
		local modes = {
			{ Id = "FreeRide", Name = "Free Ride", Desc = "Explore the entire alpine resort at your own pace." },
			{ Id = "FreestyleSession", Name = "Freestyle Session (90s)", Desc = "Maximize your score across the Snowpark." },
			{ Id = "BigAir", Name = "Pro Big Air Contest (75s)", Desc = "Launch the Pro Big Air kicker for massive combos." },
			{ Id = "Halfpipe", Name = "Olympic Halfpipe Run (90s)", Desc = "Chain wall-to-wall airs in the 22ft Superpipe." },
			{ Id = "Slopestyle", Name = "Slopestyle Course (105s)", Desc = "Link rails, boxes & kickers down the entire park." },
			{ Id = "TimeAttack", Name = "Giant Slalom Time Attack", Desc = "Race all 16 slalom gates as fast as possible." },
			{ Id = "TrickChallenge", Name = "Trick Challenges", Desc = "Complete trick objectives to earn bonus XP & Credits." },
		}
		for _, m in ipairs(modes) do
			makeRow(m.Name, m.Desc, "START MODE", Color3.fromRGB(74, 222, 128), function()
				startModeRE:FireServer(m.Id)
				setOpen(false)
			end)
		end
	elseif activeTab == "Challenges" then
		local doneMap = (profile and profile.CompletedChallenges) or {}
		for _, ch in ipairs(WorldConfig.Challenges) do
			local done = doneMap[ch.Id] == true
			makeRow(
				ch.Name .. (if done then "  [COMPLETED]" else ""),
				string.format("%s • Reward: +%d XP, +%d CR", ch.Desc, ch.RewardXP, ch.RewardCredits),
				if done then "DONE ✓" else "ACTIVE",
				if done then Color3.fromRGB(74, 222, 128) else Color3.fromRGB(56, 189, 248),
				function() end
			)
		end
	else
		makeRow("Time of Day: Morning Bluebird", "Crisp 10:00 AM Alpine Sunshine", "APPLY", Color3.fromRGB(245, 158, 11), function()
			updateSettingsRE:FireServer({ ClockTime = 10.2 })
		end)
		makeRow("Time of Day: Golden Hour", "Warm 17:45 Alpine Sunset", "APPLY", Color3.fromRGB(245, 158, 11), function()
			updateSettingsRE:FireServer({ ClockTime = 17.75 })
		end)
		makeRow("Time of Day: Night Park Session", "Floodlights & Chalets Illuminated (22:00)", "APPLY", Color3.fromRGB(56, 189, 248), function()
			updateSettingsRE:FireServer({ ClockTime = 22.0 })
		end)
		makeRow("Dynamic Day/Night Cycle", "Resume automatic alpine sun progression", "RESUME", Color3.fromRGB(74, 222, 128), function()
			updateSettingsRE:FireServer({ DynamicCycle = true })
		end)
		for _, w in ipairs({ "Clear Bluebird", "Light Snowfall", "Powder Storm", "Alpine Mist" }) do
			makeRow("Weather: " .. w, "Preview dynamic mountain atmosphere & snowfall", "SET WEATHER", Color3.fromRGB(56, 189, 248), function()
				updateSettingsRE:FireServer({ Weather = w })
			end)
		end
	end
end

closeBtn.MouseButton1Click:Connect(function()
	setOpen(false)
end)

InputController.OnAction("ToggleMap", function()
	if lp:GetAttribute("MenuOpen") == true then return end
	if gui.Enabled and activeTab == "Map" then
		setOpen(false)
	else
		activeTab = "Map"
		setOpen(true)
	end
end)

InputController.OnAction("ToggleModes", function()
	if lp:GetAttribute("MenuOpen") == true then return end
	if gui.Enabled and activeTab == "Modes" then
		setOpen(false)
	else
		activeTab = "Modes"
		setOpen(true)
	end
end)

lp:GetAttributeChangedSignal("RequestOpenUI"):Connect(function()
	if lp:GetAttribute("RequestOpenUI") == "Map" then
		lp:SetAttribute("RequestOpenUI", "")
		activeTab = "Map"
		setOpen(true)
	end
end)
