--!strict
-- HUD.Controller: Minimalist Alpine Telemetry, Trick/Combo Feed, Rail Balance, Zone Banner, & Mobile Touch

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local lp = Players.LocalPlayer
local gui = script.Parent :: ScreenGui
gui.DisplayOrder = 5

local sps = lp:WaitForChild("PlayerScripts")
local Controllers = sps:WaitForChild("Controllers")
local TrickController = require(Controllers:WaitForChild("TrickController"))
local InputController = require(Controllers:WaitForChild("InputController"))
local TrickConfig = require(ReplicatedStorage.Configurations.TrickConfig)
local WorldConfig = require(ReplicatedStorage.Configurations.WorldConfig)

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local notifyRE = remotes:WaitForChild("NotificationEvent") :: RemoteEvent
local compBroadcastRE = remotes:WaitForChild("CompetitionBroadcast") :: RemoteEvent
local finishRunRE = remotes:WaitForChild("FinishRun") :: RemoteEvent
local getProfileRF = remotes:WaitForChild("GetProfile") :: RemoteFunction

local function makeCard(parent: Instance, size: UDim2, pos: UDim2)
	local f = Instance.new("Frame")
	f.Size = size
	f.Position = pos
	f.BackgroundColor3 = Color3.fromRGB(14, 19, 27)
	f.BackgroundTransparency = 0.22
	f.Parent = parent
	Instance.new("UICorner", f).CornerRadius = UDim.new(0, 12)
	local s = Instance.new("UIStroke", f)
	s.Color = Color3.fromRGB(148, 163, 184)
	s.Transparency = 0.72
	s.Thickness = 1
	return f
end

-- TOP-LEFT: Zone, Level/XP, Active Mode & Quick Actions (positioned cleanly below CoreGui topbar)
local topLeft = makeCard(gui, UDim2.new(0, 290, 0, 92), UDim2.new(0, 18, 0, 64))
local zoneLbl = Instance.new("TextLabel", topLeft)
zoneLbl.Size = UDim2.new(1, -24, 0, 24)
zoneLbl.Position = UDim2.new(0, 12, 0, 8)
zoneLbl.BackgroundTransparency = 1
zoneLbl.Text = "Station & Village"
zoneLbl.TextColor3 = Color3.fromRGB(248, 250, 252)
zoneLbl.Font = Enum.Font.GothamBold
zoneLbl.TextSize = 15
zoneLbl.TextXAlignment = Enum.TextXAlignment.Left

local levelLbl = Instance.new("TextLabel", topLeft)
levelLbl.Size = UDim2.new(1, -24, 0, 18)
levelLbl.Position = UDim2.new(0, 12, 0, 32)
levelLbl.BackgroundTransparency = 1
levelLbl.Text = "LVL 1 • Rookie Rider • 500 CR"
levelLbl.TextColor3 = Color3.fromRGB(56, 189, 248)
levelLbl.Font = Enum.Font.GothamMedium
levelLbl.TextSize = 12
levelLbl.TextXAlignment = Enum.TextXAlignment.Left

local xpBg = Instance.new("Frame", topLeft)
xpBg.Size = UDim2.new(1, -24, 0, 6)
xpBg.Position = UDim2.new(0, 12, 0, 56)
xpBg.BackgroundColor3 = Color3.fromRGB(30, 41, 59)
Instance.new("UICorner", xpBg).CornerRadius = UDim.new(1, 0)
local xpFill = Instance.new("Frame", xpBg)
xpFill.Size = UDim2.fromScale(0.1, 1)
xpFill.BackgroundColor3 = Color3.fromRGB(56, 189, 248)
Instance.new("UICorner", xpFill).CornerRadius = UDim.new(1, 0)

local modeLbl = Instance.new("TextLabel", topLeft)
modeLbl.Size = UDim2.new(1, -24, 0, 18)
modeLbl.Position = UDim2.new(0, 12, 0, 68)
modeLbl.BackgroundTransparency = 1
modeLbl.Text = "FREE RIDE • Clear Bluebird"
modeLbl.TextColor3 = Color3.fromRGB(203, 213, 225)
modeLbl.Font = Enum.Font.Gotham
modeLbl.TextSize = 11
modeLbl.TextXAlignment = Enum.TextXAlignment.Left

-- Quick-access toolbar below Top-Left
local bar = Instance.new("Frame", gui)
bar.Size = UDim2.new(0, 440, 0, 32)
bar.Position = UDim2.new(0, 18, 0, 164)
bar.BackgroundTransparency = 1
local barLayout = Instance.new("UIListLayout", bar)
barLayout.FillDirection = Enum.FillDirection.Horizontal
barLayout.Padding = UDim.new(0, 6)

local quickButtons = {
	{ Label = "Map [M]", Action = "ToggleMap" },
	{ Label = "Gear [G]", Action = "ToggleEquipment" },
	{ Label = "Modes [J]", Action = "ToggleModes" },
	{ Label = "Ranks [Tab]", Action = "ToggleLeaderboard" },
	{ Label = "Switch [B]", Action = "ToggleDiscipline" },
	{ Label = "Reset [T]", Action = "ResetToDropIn" },
}
for _, qb in ipairs(quickButtons) do
	local btn = Instance.new("TextButton", bar)
	btn.Size = UDim2.new(0, 66, 0, 28)
	btn.BackgroundColor3 = Color3.fromRGB(14, 19, 27)
	btn.BackgroundTransparency = 0.2
	btn.Text = qb.Label
	btn.TextColor3 = Color3.fromRGB(226, 232, 240)
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 10
	Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 7)
	Instance.new("UIStroke", btn).Color = Color3.fromRGB(71, 85, 105)
	btn.MouseButton1Click:Connect(function()
		InputController.TriggerAction(qb.Action)
	end)
end

-- TOP-CENTER: Combo Meter, Trick Feed & Live Competition Banner
local comboFrame = makeCard(gui, UDim2.new(0, 360, 0, 96), UDim2.new(0.5, -180, 0, 18))
comboFrame.Visible = false

local comboScoreLbl = Instance.new("TextLabel", comboFrame)
comboScoreLbl.Size = UDim2.new(0.7, -12, 0, 38)
comboScoreLbl.Position = UDim2.new(0, 14, 0, 6)
comboScoreLbl.BackgroundTransparency = 1
comboScoreLbl.Text = "0"
comboScoreLbl.TextColor3 = Color3.fromRGB(248, 250, 252)
comboScoreLbl.Font = Enum.Font.GothamBlack
comboScoreLbl.TextSize = 30
comboScoreLbl.TextXAlignment = Enum.TextXAlignment.Left

local multPill = Instance.new("TextLabel", comboFrame)
multPill.Size = UDim2.new(0, 72, 0, 32)
multPill.Position = UDim2.new(1, -86, 0, 10)
multPill.BackgroundColor3 = Color3.fromRGB(245, 158, 11)
multPill.Text = "x1"
multPill.TextColor3 = Color3.fromRGB(15, 23, 42)
multPill.Font = Enum.Font.GothamBlack
multPill.TextSize = 20
Instance.new("UICorner", multPill).CornerRadius = UDim.new(0, 8)

local trickNameLbl = Instance.new("TextLabel", comboFrame)
trickNameLbl.Size = UDim2.new(1, -28, 0, 24)
trickNameLbl.Position = UDim2.new(0, 14, 0, 48)
trickNameLbl.BackgroundTransparency = 1
trickNameLbl.Text = "Backflip 360 Mute Grab"
trickNameLbl.TextColor3 = Color3.fromRGB(56, 189, 248)
trickNameLbl.Font = Enum.Font.GothamBold
trickNameLbl.TextSize = 15
trickNameLbl.TextXAlignment = Enum.TextXAlignment.Left

local gradeLbl = Instance.new("TextLabel", comboFrame)
gradeLbl.Size = UDim2.new(1, -28, 0, 18)
gradeLbl.Position = UDim2.new(0, 14, 0, 70)
gradeLbl.BackgroundTransparency = 1
gradeLbl.Text = "PERFECT"
gradeLbl.TextColor3 = Color3.fromRGB(74, 222, 128)
gradeLbl.Font = Enum.Font.GothamBold
gradeLbl.TextSize = 11
gradeLbl.TextXAlignment = Enum.TextXAlignment.Right

local timerBg = Instance.new("Frame", comboFrame)
timerBg.Size = UDim2.new(1, -28, 0, 4)
timerBg.Position = UDim2.new(0, 14, 1, -8)
timerBg.BackgroundColor3 = Color3.fromRGB(30, 41, 59)
local timerFill = Instance.new("Frame", timerBg)
timerFill.Size = UDim2.fromScale(1, 1)
timerFill.BackgroundColor3 = Color3.fromRGB(245, 158, 11)

-- Rail Grind Balance Meter
local railBar = makeCard(gui, UDim2.new(0, 220, 0, 28), UDim2.new(0.5, -110, 0.72, 0))
railBar.Visible = false
local railTrack = Instance.new("Frame", railBar)
railTrack.Size = UDim2.new(1, -24, 0, 6)
railTrack.Position = UDim2.new(0, 12, 0.5, -3)
railTrack.BackgroundColor3 = Color3.fromRGB(51, 65, 85)
Instance.new("UICorner", railTrack).CornerRadius = UDim.new(1, 0)
local railPip = Instance.new("Frame", railTrack)
railPip.Size = UDim2.new(0, 12, 0, 16)
railPip.Position = UDim2.new(0.5, -6, 0.5, -8)
railPip.BackgroundColor3 = Color3.fromRGB(56, 189, 248)
Instance.new("UICorner", railPip).CornerRadius = UDim.new(0, 4)

-- Live Competition Pill (Top Right)
local compBanner = makeCard(gui, UDim2.new(0, 240, 0, 46), UDim2.new(1, -258, 0, 18))
compBanner.Visible = false
local compLbl = Instance.new("TextLabel", compBanner)
compLbl.Size = UDim2.new(1, -16, 1, -8)
compLbl.Position = UDim2.new(0, 8, 0, 4)
compLbl.BackgroundTransparency = 1
compLbl.Text = "BIG AIR CONTEST • 120s\nPress [J] to Join"
compLbl.TextColor3 = Color3.fromRGB(245, 158, 11)
compLbl.Font = Enum.Font.GothamBold
compLbl.TextSize = 12
compLbl.TextWrapped = true

-- BOTTOM-RIGHT: Speedometer & Stance Badge
local speedCard = makeCard(gui, UDim2.new(0, 210, 0, 84), UDim2.new(1, -228, 1, -102))
local speedLbl = Instance.new("TextLabel", speedCard)
speedLbl.Size = UDim2.new(1, -24, 0, 44)
speedLbl.Position = UDim2.new(0, 12, 0, 8)
speedLbl.BackgroundTransparency = 1
speedLbl.Text = "0 km/h"
speedLbl.TextColor3 = Color3.fromRGB(248, 250, 252)
speedLbl.Font = Enum.Font.GothamBlack
speedLbl.TextSize = 32
speedLbl.TextXAlignment = Enum.TextXAlignment.Right

local stanceLbl = Instance.new("TextLabel", speedCard)
stanceLbl.Size = UDim2.new(1, -24, 0, 20)
stanceLbl.Position = UDim2.new(0, 12, 0, 54)
stanceLbl.BackgroundTransparency = 1
stanceLbl.Text = "SKI • REGULAR"
stanceLbl.TextColor3 = Color3.fromRGB(56, 189, 248)
stanceLbl.Font = Enum.Font.GothamBold
stanceLbl.TextSize = 12
stanceLbl.TextXAlignment = Enum.TextXAlignment.Right

-- Controls Help Card (Toggleable with [H])
local helpCard = makeCard(gui, UDim2.new(0, 300, 0, 168), UDim2.new(0, 18, 1, -186))
helpCard.Visible = false
local helpText = Instance.new("TextLabel", helpCard)
helpText.Size = UDim2.new(1, -20, 1, -16)
helpText.Position = UDim2.new(0, 10, 0, 8)
helpText.BackgroundTransparency = 1
helpText.Text = "CONTROLS [H to hide]\nW/S: Tuck / Brake / Flip\nA/D: Carve / Spin / Rail Balance\nSpace (Hold/Release): Charge & Pop Ollie\nLeft Shift: Aero Tuck / Fast Spin\nQ/E/F/Z/X/1/2: 7 Discipline Grabs\nC: Switch Stance • V: Camera • T: Reset"
helpText.TextColor3 = Color3.fromRGB(226, 232, 240)
helpText.Font = Enum.Font.Gotham
helpText.TextSize = 12
helpText.TextXAlignment = Enum.TextXAlignment.Left
helpText.TextYAlignment = Enum.TextYAlignment.Top

InputController.OnAction("ToggleHelp", function()
	helpCard.Visible = not helpCard.Visible
end)

-- Floating Toast Notification (Zone Discovery, Level Up, Challenges)
local toast = makeCard(gui, UDim2.new(0, 380, 0, 62), UDim2.new(0.5, -190, 0.16, 0))
toast.Visible = false
local toastTitle = Instance.new("TextLabel", toast)
toastTitle.Size = UDim2.new(1, -24, 0, 24)
toastTitle.Position = UDim2.new(0, 12, 0, 8)
toastTitle.BackgroundTransparency = 1
toastTitle.TextColor3 = Color3.fromRGB(245, 158, 11)
toastTitle.Font = Enum.Font.GothamBlack
toastTitle.TextSize = 16
local toastBody = Instance.new("TextLabel", toast)
toastBody.Size = UDim2.new(1, -24, 0, 20)
toastBody.Position = UDim2.new(0, 12, 0, 32)
toastBody.BackgroundTransparency = 1
toastBody.TextColor3 = Color3.fromRGB(241, 245, 249)
toastBody.Font = Enum.Font.GothamMedium
toastBody.TextSize = 13

local toastToken = 0
local function showToast(title: string, body: string)
	toastToken += 1
	local myTok = toastToken
	toastTitle.Text = title
	toastBody.Text = body
	toast.Visible = true
	task.delay(3.4, function()
		if toastToken == myTok then
			toast.Visible = false
		end
	end)
end

notifyRE.OnClientEvent:Connect(function(payload)
	if type(payload) == "table" then
		showToast(payload.Title or "FREERIDE", payload.Body or "")
	end
end)

finishRunRE.OnClientEvent:Connect(function(payload)
	if type(payload) == "table" then
		if payload.Mode == "TimeAttack" then
			showToast("SLALOM COMPLETE!", string.format("Final Time: %.2fs (Penalties: %.1fs)", payload.Time or 0, payload.Penalties or 0))
		else
			showToast((payload.Mode or "RUN") .. " FINISHED!", "Run Score: " .. tostring(payload.Score or 0))
		end
	end
end)

compBroadcastRE.OnClientEvent:Connect(function(data)
	if type(data) ~= "table" then return end
	if data.State == "Active" then
		compBanner.Visible = true
		compLbl.Text = string.format("%s CONTEST • %ds\nPress [J] to Join", string.upper(data.Type or "EVENT"), data.TimeLeft or 0)
	elseif data.State == "Finished" then
		compBanner.Visible = false
		showToast("CONTEST WINNER: " .. tostring(data.Winner), string.format("%s • %d pts", tostring(data.Type), data.WinnerScore or 0))
	end
end)

-- Trick Event Feed
TrickController.OnTrickEvent(function(event, data)
	if event == "TrickLanded" and data then
		comboFrame.Visible = true
		trickNameLbl.Text = string.format("%s (+%d)", tostring(data.TrickName), data.FinalPoints or 0)
		local grade = data.LandingGrade or "Clean"
		local gInfo = TrickConfig.LandingGrades[grade]
		gradeLbl.Text = if gInfo then gInfo.Label else string.upper(grade)
		gradeLbl.TextColor3 = if gInfo then gInfo.Color else Color3.fromRGB(74, 222, 128)
	elseif event == "ComboBanked" and data then
		comboFrame.Visible = true
		trickNameLbl.Text = "COMBO BANKED! +" .. tostring(data.Score)
		gradeLbl.Text = "x" .. tostring(data.Multiplier)
		gradeLbl.TextColor3 = Color3.fromRGB(56, 189, 248)
		task.delay(1.8, function()
			if (lp:GetAttribute("ComboScore") or 0) == 0 then
				comboFrame.Visible = false
			end
		end)
	elseif event == "ComboLost" or event == "Wipeout" then
		comboFrame.Visible = true
		trickNameLbl.Text = "WIPEOUT!"
		gradeLbl.Text = "COMBO LOST"
		gradeLbl.TextColor3 = Color3.fromRGB(248, 113, 113)
		task.delay(1.8, function()
			if (lp:GetAttribute("ComboScore") or 0) == 0 then
				comboFrame.Visible = false
			end
		end)
	end
end)

-- Mobile Touch Controls (auto-shown only on touch devices)
if UserInputService.TouchEnabled then
	local touchFrame = Instance.new("Frame", gui)
	touchFrame.Size = UDim2.fromScale(1, 1)
	touchFrame.BackgroundTransparency = 1

	local function makeTouchBtn(text: string, size: UDim2, pos: UDim2, onDown: () -> (), onUp: () -> ())
		local b = Instance.new("TextButton", touchFrame)
		b.Size = size
		b.Position = pos
		b.BackgroundColor3 = Color3.fromRGB(14, 19, 27)
		b.BackgroundTransparency = 0.3
		b.Text = text
		b.TextColor3 = Color3.fromRGB(248, 250, 252)
		b.Font = Enum.Font.GothamBold
		b.TextSize = 16
		Instance.new("UICorner", b).CornerRadius = UDim.new(0, 14)
		Instance.new("UIStroke", b).Color = Color3.fromRGB(56, 189, 248)
		b.MouseButton1Down:Connect(onDown)
		b.MouseButton1Up:Connect(onUp)
		b.MouseLeave:Connect(onUp)
	end

	makeTouchBtn("◀", UDim2.new(0, 68, 0, 68), UDim2.new(0, 24, 1, -110), function() InputController.SetVirtualSteer(-1) end, function() InputController.SetVirtualSteer(0) end)
	makeTouchBtn("▶", UDim2.new(0, 68, 0, 68), UDim2.new(0, 104, 1, -110), function() InputController.SetVirtualSteer(1) end, function() InputController.SetVirtualSteer(0) end)
	makeTouchBtn("TUCK", UDim2.new(0, 74, 0, 52), UDim2.new(0, 64, 1, -172), function() InputController.SetVirtualTuck(true); InputController.SetVirtualThrottle(1) end, function() InputController.SetVirtualTuck(false); InputController.SetVirtualThrottle(0) end)
	makeTouchBtn("OLLIE", UDim2.new(0, 88, 0, 88), UDim2.new(1, -116, 1, -200), function() InputController.SetVirtualJump(true) end, function() InputController.SetVirtualJump(false) end)
	makeTouchBtn("GRAB", UDim2.new(0, 76, 0, 54), UDim2.new(1, -208, 1, -180), function() InputController.SetVirtualGrab("Q") end, function() InputController.SetVirtualGrab(nil) end)
end

-- Periodic profile XP refresh
task.spawn(function()
	while true do
		local ok, prof = pcall(function() return getProfileRF:InvokeServer() end)
		if ok and type(prof) == "table" then
			local reqXP = WorldConfig.GetXPForLevel(prof.Level or 1)
			local title = WorldConfig.GetTitleForLevel(prof.Level or 1)
			levelLbl.Text = string.format("LVL %d • %s • %d CR", prof.Level or 1, title, prof.Credits or 0)
			xpFill.Size = UDim2.fromScale(math.clamp((prof.XP or 0) / math.max(1, reqXP), 0.04, 1), 1)
		end
		task.wait(2.5)
	end
end)

-- Live HUD update loop
RunService.RenderStepped:Connect(function()
	local menuOpen = lp:GetAttribute("MenuOpen") == true
	gui.Enabled = not menuOpen
	if menuOpen then return end

	local kmh = (lp:GetAttribute("SpeedKmh") :: number) or 0
	local disc = (lp:GetAttribute("Discipline") :: string) or "Ski"
	local stance = (lp:GetAttribute("Stance") :: string) or "REGULAR"
	local isSw = lp:GetAttribute("IsSwitch") == true
	local zone = (lp:GetAttribute("CurrentZone") :: string) or "Station & Village"
	local weather = (lp:GetAttribute("Weather") :: string) or "Clear Bluebird"
	local mode = (lp:GetAttribute("ActiveMode") :: string) or "FreeRide"
	local runScore = (lp:GetAttribute("RunScore") :: number) or 0
	local rideState = (lp:GetAttribute("RideState") :: string) or "Grounded"

	speedLbl.Text = tostring(kmh) .. " km/h"
	stanceLbl.Text = string.format("%s • %s%s", string.upper(disc), stance, if isSw then " (SWITCH)" else "")
	zoneLbl.Text = zone
	modeLbl.Text = if mode ~= "FreeRide" and mode ~= "TrickChallenge"
		then string.format("%s • Run: %d pts", string.upper(mode), runScore)
		else string.format("FREE RIDE • %s", weather)

	local cScore = (lp:GetAttribute("ComboScore") :: number) or 0
	local cMult = (lp:GetAttribute("ComboMult") :: number) or 1
	local cTimer = (lp:GetAttribute("ComboTimer") :: number) or 0
	if cScore > 0 then
		comboFrame.Visible = true
		comboScoreLbl.Text = tostring(cScore)
		multPill.Text = "x" .. tostring(cMult)
		timerFill.Size = UDim2.fromScale(math.clamp(cTimer / TrickConfig.Combo.ChainWindow, 0, 1), 1)
	end

	if rideState == "Grinding" then
		railBar.Visible = true
		local bal = (lp:GetAttribute("RailBalance") :: number) or 0
		local norm = math.clamp(0.5 + bal * 0.45, 0.05, 0.95)
		railPip.Position = UDim2.new(norm, -6, 0.5, -8)
		railPip.BackgroundColor3 = if math.abs(bal) > 0.72 then Color3.fromRGB(248, 113, 113) else Color3.fromRGB(56, 189, 248)
	else
		railBar.Visible = false
	end
end)
