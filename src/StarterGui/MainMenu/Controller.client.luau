--!strict
-- MainMenu.Controller: Cinematic Alpine Drop-In Screen

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local lp = Players.LocalPlayer
local gui = script.Parent :: ScreenGui
gui.DisplayOrder = 20

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local equipUpdateRE = remotes:WaitForChild("EquipUpdate") :: RemoteEvent
local teleportZoneRE = remotes:WaitForChild("TeleportZone") :: RemoteEvent

local selectedDiscipline = (lp:GetAttribute("Discipline") :: string) or "Ski"

local backdrop = Instance.new("Frame")
backdrop.Name = "Backdrop"
backdrop.Size = UDim2.fromScale(1, 1)
backdrop.BackgroundColor3 = Color3.fromRGB(10, 15, 24)
backdrop.BackgroundTransparency = 0.42
backdrop.BorderSizePixel = 0
backdrop.Parent = gui

-- Left editorial hero panel
local panel = Instance.new("Frame")
panel.Size = UDim2.new(0, 440, 0, 500)
panel.Position = UDim2.new(0.06, 0, 0.5, -250)
panel.BackgroundColor3 = Color3.fromRGB(14, 19, 27)
panel.BackgroundTransparency = 0.14
panel.Parent = backdrop
Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 16)
local pStroke = Instance.new("UIStroke", panel)
pStroke.Color = Color3.fromRGB(56, 189, 248)
pStroke.Transparency = 0.6
pStroke.Thickness = 1.5

local tagLbl = Instance.new("TextLabel", panel)
tagLbl.Size = UDim2.new(1, -48, 0, 22)
tagLbl.Position = UDim2.new(0, 24, 0, 28)
tagLbl.BackgroundTransparency = 1
tagLbl.Text = "ALPINE FREESTYLE EXPERIENCE"
tagLbl.TextColor3 = Color3.fromRGB(56, 189, 248)
tagLbl.Font = Enum.Font.GothamBold
tagLbl.TextSize = 13
tagLbl.TextXAlignment = Enum.TextXAlignment.Left

local titleLbl = Instance.new("TextLabel", panel)
titleLbl.Size = UDim2.new(1, -48, 0, 62)
titleLbl.Position = UDim2.new(0, 24, 0, 52)
titleLbl.BackgroundTransparency = 1
titleLbl.Text = "FREERIDE"
titleLbl.TextColor3 = Color3.fromRGB(248, 250, 252)
titleLbl.Font = Enum.Font.GothamBlack
titleLbl.TextSize = 52
titleLbl.TextXAlignment = Enum.TextXAlignment.Left

local sloganLbl = Instance.new("TextLabel", panel)
sloganLbl.Size = UDim2.new(1, -48, 0, 26)
sloganLbl.Position = UDim2.new(0, 24, 0, 114)
sloganLbl.BackgroundTransparency = 1
sloganLbl.Text = "Find your line. Own the mountain."
sloganLbl.TextColor3 = Color3.fromRGB(148, 163, 184)
sloganLbl.Font = Enum.Font.GothamMedium
sloganLbl.TextSize = 17
sloganLbl.TextXAlignment = Enum.TextXAlignment.Left

-- Discipline selector
local discHeader = Instance.new("TextLabel", panel)
discHeader.Size = UDim2.new(1, -48, 0, 20)
discHeader.Position = UDim2.new(0, 24, 0, 165)
discHeader.BackgroundTransparency = 1
discHeader.Text = "SELECT DISCIPLINE"
discHeader.TextColor3 = Color3.fromRGB(203, 213, 225)
discHeader.Font = Enum.Font.GothamBold
discHeader.TextSize = 12
discHeader.TextXAlignment = Enum.TextXAlignment.Left

local skiBtn = Instance.new("TextButton", panel)
skiBtn.Size = UDim2.new(0.5, -30, 0, 54)
skiBtn.Position = UDim2.new(0, 24, 0, 192)
skiBtn.Text = "SKI"
skiBtn.Font = Enum.Font.GothamBold
skiBtn.TextSize = 18
Instance.new("UICorner", skiBtn).CornerRadius = UDim.new(0, 10)
local skiStroke = Instance.new("UIStroke", skiBtn)

local boardBtn = Instance.new("TextButton", panel)
boardBtn.Size = UDim2.new(0.5, -30, 0, 54)
boardBtn.Position = UDim2.new(0.5, 6, 0, 192)
boardBtn.Text = "SNOWBOARD"
boardBtn.Font = Enum.Font.GothamBold
boardBtn.TextSize = 18
Instance.new("UICorner", boardBtn).CornerRadius = UDim.new(0, 10)
local boardStroke = Instance.new("UIStroke", boardBtn)

local function refreshDiscButtons()
	local isSki = (selectedDiscipline == "Ski")
	skiBtn.BackgroundColor3 = if isSki then Color3.fromRGB(14, 165, 233) else Color3.fromRGB(28, 36, 50)
	skiBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	skiStroke.Color = if isSki then Color3.fromRGB(125, 211, 252) else Color3.fromRGB(51, 65, 85)

	boardBtn.BackgroundColor3 = if not isSki then Color3.fromRGB(14, 165, 233) else Color3.fromRGB(28, 36, 50)
	boardBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	boardStroke.Color = if not isSki then Color3.fromRGB(125, 211, 252) else Color3.fromRGB(51, 65, 85)
end
refreshDiscButtons()

skiBtn.MouseButton1Click:Connect(function()
	selectedDiscipline = "Ski"
	refreshDiscButtons()
	equipUpdateRE:FireServer({ Discipline = "Ski" })
end)

boardBtn.MouseButton1Click:Connect(function()
	selectedDiscipline = "Snowboard"
	refreshDiscButtons()
	equipUpdateRE:FireServer({ Discipline = "Snowboard" })
end)

-- Drop-in destination quick picker
local dropBtn = Instance.new("TextButton", panel)
dropBtn.Size = UDim2.new(1, -48, 0, 58)
dropBtn.Position = UDim2.new(0, 24, 0, 272)
dropBtn.BackgroundColor3 = Color3.fromRGB(245, 158, 11)
dropBtn.Text = "DROP IN — FREESTYLE PARK"
dropBtn.TextColor3 = Color3.fromRGB(15, 23, 42)
dropBtn.Font = Enum.Font.GothamBlack
dropBtn.TextSize = 18
Instance.new("UICorner", dropBtn).CornerRadius = UDim.new(0, 12)

local villageBtn = Instance.new("TextButton", panel)
villageBtn.Size = UDim2.new(1, -48, 0, 44)
villageBtn.Position = UDim2.new(0, 24, 0, 342)
villageBtn.BackgroundColor3 = Color3.fromRGB(30, 41, 59)
villageBtn.Text = "SPAWN AT BASE STATION VILLAGE"
villageBtn.TextColor3 = Color3.fromRGB(226, 232, 240)
villageBtn.Font = Enum.Font.GothamBold
villageBtn.TextSize = 14
Instance.new("UICorner", villageBtn).CornerRadius = UDim.new(0, 10)

local gearBtn = Instance.new("TextButton", panel)
gearBtn.Size = UDim2.new(0.5, -30, 0, 40)
gearBtn.Position = UDim2.new(0, 24, 0, 400)
gearBtn.BackgroundColor3 = Color3.fromRGB(24, 32, 46)
gearBtn.Text = "GEAR LOCKER [G]"
gearBtn.TextColor3 = Color3.fromRGB(56, 189, 248)
gearBtn.Font = Enum.Font.GothamBold
gearBtn.TextSize = 13
Instance.new("UICorner", gearBtn).CornerRadius = UDim.new(0, 8)

local mapBtn = Instance.new("TextButton", panel)
mapBtn.Size = UDim2.new(0.5, -30, 0, 40)
mapBtn.Position = UDim2.new(0.5, 6, 0, 400)
mapBtn.BackgroundColor3 = Color3.fromRGB(24, 32, 46)
mapBtn.Text = "MOUNTAIN MAP [M]"
mapBtn.TextColor3 = Color3.fromRGB(56, 189, 248)
mapBtn.Font = Enum.Font.GothamBold
mapBtn.TextSize = 13
Instance.new("UICorner", mapBtn).CornerRadius = UDim.new(0, 8)

local controlsHint = Instance.new("TextLabel", panel)
controlsHint.Size = UDim2.new(1, -48, 0, 34)
controlsHint.Position = UDim2.new(0, 24, 0, 452)
controlsHint.BackgroundTransparency = 1
controlsHint.Text = "WASD Carve & Flip • Space Ollie • Shift Tuck • Q/E/F/Z/X Grabs • C Stance"
controlsHint.TextColor3 = Color3.fromRGB(148, 163, 184)
controlsHint.Font = Enum.Font.Gotham
controlsHint.TextSize = 11
controlsHint.TextWrapped = true

local function closeMenuAndDrop(tpId: string?)
	lp:SetAttribute("MenuOpen", false)
	gui.Enabled = false
	if tpId then
		teleportZoneRE:FireServer(tpId)
	end
end

dropBtn.MouseButton1Click:Connect(function()
	closeMenuAndDrop("SnowparkTop")
end)

villageBtn.MouseButton1Click:Connect(function()
	closeMenuAndDrop("Village")
end)

gearBtn.MouseButton1Click:Connect(function()
	closeMenuAndDrop("Village")
	lp:SetAttribute("RequestOpenUI", "Equipment")
end)

mapBtn.MouseButton1Click:Connect(function()
	closeMenuAndDrop(nil)
	lp:SetAttribute("RequestOpenUI", "Map")
end)

lp:GetAttributeChangedSignal("MenuOpen"):Connect(function()
	local isOpen = lp:GetAttribute("MenuOpen") == true
	gui.Enabled = isOpen
end)
