--!strict
-- Leaderboard.Controller: Live Server Riders [Tab], Spectate Mode, Join Friend & Personal Bests

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local lp = Players.LocalPlayer
local gui = script.Parent :: ScreenGui
gui.DisplayOrder = 15
gui.Enabled = false

local sps = lp:WaitForChild("PlayerScripts")
local InputController = require(sps:WaitForChild("Controllers"):WaitForChild("InputController"))

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local getLeaderboardRF = remotes:WaitForChild("GetLeaderboard") :: RemoteFunction
local getProfileRF = remotes:WaitForChild("GetProfile") :: RemoteFunction
local partyActionRE = remotes:WaitForChild("PartyAction") :: RemoteEvent

local bg = Instance.new("Frame", gui)
bg.Size = UDim2.fromScale(1, 1)
bg.BackgroundColor3 = Color3.fromRGB(6, 10, 16)
bg.BackgroundTransparency = 0.35

local modal = Instance.new("Frame", bg)
modal.Size = UDim2.new(0, 740, 0, 480)
modal.Position = UDim2.new(0.5, -370, 0.5, -240)
modal.BackgroundColor3 = Color3.fromRGB(14, 19, 27)
modal.BackgroundTransparency = 0.06
Instance.new("UICorner", modal).CornerRadius = UDim.new(0, 14)
local stroke = Instance.new("UIStroke", modal)
stroke.Color = Color3.fromRGB(56, 189, 248)
stroke.Transparency = 0.5

local header = Instance.new("TextLabel", modal)
header.Size = UDim2.new(0.6, 0, 0, 34)
header.Position = UDim2.new(0, 22, 0, 14)
header.BackgroundTransparency = 1
header.Text = "MOUNTAIN LEADERBOARD & SQUAD"
header.TextColor3 = Color3.fromRGB(248, 250, 252)
header.Font = Enum.Font.GothamBlack
header.TextSize = 20
header.TextXAlignment = Enum.TextXAlignment.Left

local stopSpecBtn = Instance.new("TextButton", modal)
stopSpecBtn.Size = UDim2.new(0, 150, 0, 32)
stopSpecBtn.Position = UDim2.new(1, -210, 0, 14)
stopSpecBtn.BackgroundColor3 = Color3.fromRGB(239, 68, 68)
stopSpecBtn.Text = "STOP SPECTATING"
stopSpecBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
stopSpecBtn.Font = Enum.Font.GothamBold
stopSpecBtn.TextSize = 12
stopSpecBtn.Visible = false
Instance.new("UICorner", stopSpecBtn).CornerRadius = UDim.new(0, 8)

local closeBtn = Instance.new("TextButton", modal)
closeBtn.Size = UDim2.new(0, 34, 0, 34)
closeBtn.Position = UDim2.new(1, -48, 0, 14)
closeBtn.BackgroundColor3 = Color3.fromRGB(30, 41, 59)
closeBtn.Text = "✕"
closeBtn.TextColor3 = Color3.fromRGB(248, 250, 252)
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextSize = 16
Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 8)

local pbLbl = Instance.new("TextLabel", modal)
pbLbl.Size = UDim2.new(1, -44, 0, 34)
pbLbl.Position = UDim2.new(0, 22, 0, 52)
pbLbl.BackgroundColor3 = Color3.fromRGB(22, 29, 41)
pbLbl.Text = "Personal Bests: Loading..."
pbLbl.TextColor3 = Color3.fromRGB(56, 189, 248)
pbLbl.Font = Enum.Font.GothamBold
pbLbl.TextSize = 12
Instance.new("UICorner", pbLbl).CornerRadius = UDim.new(0, 8)

local scroll = Instance.new("ScrollingFrame", modal)
scroll.Size = UDim2.new(1, -44, 1, -112)
scroll.Position = UDim2.new(0, 22, 0, 96)
scroll.BackgroundTransparency = 1
scroll.BorderSizePixel = 0
scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
local listLayout = Instance.new("UIListLayout", scroll)
listLayout.Padding = UDim.new(0, 8)

local function setOpen(open: boolean)
	gui.Enabled = open
	lp:SetAttribute("UIModalOpen", open)
	if not open then return end

	stopSpecBtn.Visible = ((lp:GetAttribute("SpectateUserId") :: number) or 0) > 0

	local okP, prof = pcall(function() return getProfileRF:InvokeServer() end)
	if okP and type(prof) == "table" and prof.Records then
		local r = prof.Records
		pbLbl.Text = string.format(
			"BEST COMBO: %d  |  BIG AIR: %d  |  HALFPIPE: %d  |  SLALOM: %s  |  TOP SPEED: %d km/h",
			r.BestCombo or 0, r.BestBigAir or 0, r.BestHalfpipe or 0,
			if (r.BestSlalomTime or 0) > 0 then string.format("%.2fs", r.BestSlalomTime) else "--",
			r.TopSpeedKmh or 0
		)
	end

	for _, c in ipairs(scroll:GetChildren()) do
		if c:IsA("Frame") then c:Destroy() end
	end

	local okL, rows = pcall(function() return getLeaderboardRF:InvokeServer() end)
	if not okL or type(rows) ~= "table" then return end

	for rank, row in ipairs(rows) do
		local f = Instance.new("Frame", scroll)
		f.Size = UDim2.new(1, -10, 0, 56)
		f.BackgroundColor3 = Color3.fromRGB(22, 29, 41)
		Instance.new("UICorner", f).CornerRadius = UDim.new(0, 10)

		local lbl = Instance.new("TextLabel", f)
		lbl.Size = UDim2.new(0.6, 0, 1, 0)
		lbl.Position = UDim2.new(0, 16, 0, 0)
		lbl.BackgroundTransparency = 1
		lbl.Text = string.format("#%d  %s (LVL %d • %s)  —  %d pts (Best: %d)",
			rank, row.Name, row.Level or 1, row.Discipline or "Ski", row.TotalScore or 0, row.BestCombo or 0)
		lbl.TextColor3 = Color3.fromRGB(248, 250, 252)
		lbl.Font = Enum.Font.GothamBold
		lbl.TextSize = 13
		lbl.TextXAlignment = Enum.TextXAlignment.Left

		if row.UserId ~= lp.UserId then
			local specBtn = Instance.new("TextButton", f)
			specBtn.Size = UDim2.new(0, 96, 0, 32)
			specBtn.Position = UDim2.new(1, -210, 0.5, -16)
			specBtn.BackgroundColor3 = Color3.fromRGB(56, 189, 248)
			specBtn.Text = "SPECTATE"
			specBtn.TextColor3 = Color3.fromRGB(15, 23, 42)
			specBtn.Font = Enum.Font.GothamBold
			specBtn.TextSize = 12
			Instance.new("UICorner", specBtn).CornerRadius = UDim.new(0, 7)
			specBtn.MouseButton1Click:Connect(function()
				lp:SetAttribute("SpectateUserId", row.UserId)
				setOpen(false)
			end)

			local joinBtn = Instance.new("TextButton", f)
			joinBtn.Size = UDim2.new(0, 96, 0, 32)
			joinBtn.Position = UDim2.new(1, -104, 0.5, -16)
			joinBtn.BackgroundColor3 = Color3.fromRGB(245, 158, 11)
			joinBtn.Text = "JOIN LINE"
			joinBtn.TextColor3 = Color3.fromRGB(15, 23, 42)
			joinBtn.Font = Enum.Font.GothamBold
			joinBtn.TextSize = 12
			Instance.new("UICorner", joinBtn).CornerRadius = UDim.new(0, 7)
			joinBtn.MouseButton1Click:Connect(function()
				partyActionRE:FireServer("JoinFriend", row.UserId)
				setOpen(false)
			end)
		end
	end
end

stopSpecBtn.MouseButton1Click:Connect(function()
	lp:SetAttribute("SpectateUserId", 0)
	stopSpecBtn.Visible = false
end)

closeBtn.MouseButton1Click:Connect(function()
	setOpen(false)
end)

InputController.OnAction("ToggleLeaderboard", function()
	if lp:GetAttribute("MenuOpen") == true then return end
	setOpen(not gui.Enabled)
end)
