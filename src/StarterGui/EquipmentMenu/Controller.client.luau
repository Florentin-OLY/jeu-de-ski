--!strict
-- EquipmentMenu.Controller: Gear Locker, balanced Skis/Snowboards shop & Outfit customization [G]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ProximityPromptService = game:GetService("ProximityPromptService")

local lp = Players.LocalPlayer
local gui = script.Parent :: ScreenGui
gui.DisplayOrder = 15
gui.Enabled = false

local sps = lp:WaitForChild("PlayerScripts")
local InputController = require(sps:WaitForChild("Controllers"):WaitForChild("InputController"))
local EquipmentConfig = require(ReplicatedStorage.Configurations.EquipmentConfig)

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local getProfileRF = remotes:WaitForChild("GetProfile") :: RemoteFunction
local purchaseItemRF = remotes:WaitForChild("PurchaseItem") :: RemoteFunction
local equipUpdateRE = remotes:WaitForChild("EquipUpdate") :: RemoteEvent

local profile: any = nil
local activeTab = "Skis" -- Skis | Snowboards | Apparel

-- Modal Container
local bg = Instance.new("Frame", gui)
bg.Size = UDim2.fromScale(1, 1)
bg.BackgroundColor3 = Color3.fromRGB(6, 10, 16)
bg.BackgroundTransparency = 0.35

local modal = Instance.new("Frame", bg)
modal.Size = UDim2.new(0, 760, 0, 500)
modal.Position = UDim2.new(0.5, -380, 0.5, -250)
modal.BackgroundColor3 = Color3.fromRGB(14, 19, 27)
modal.BackgroundTransparency = 0.06
Instance.new("UICorner", modal).CornerRadius = UDim.new(0, 14)
local mStroke = Instance.new("UIStroke", modal)
mStroke.Color = Color3.fromRGB(56, 189, 248)
mStroke.Transparency = 0.5

local header = Instance.new("TextLabel", modal)
header.Size = UDim2.new(0.6, 0, 0, 34)
header.Position = UDim2.new(0, 22, 0, 14)
header.BackgroundTransparency = 1
header.Text = "FREERIDE GEAR LOCKER"
header.TextColor3 = Color3.fromRGB(248, 250, 252)
header.Font = Enum.Font.GothamBlack
header.TextSize = 22
header.TextXAlignment = Enum.TextXAlignment.Left

local creditsLbl = Instance.new("TextLabel", modal)
creditsLbl.Size = UDim2.new(0.3, 0, 0, 28)
creditsLbl.Position = UDim2.new(0.6, 0, 0, 18)
creditsLbl.BackgroundTransparency = 1
creditsLbl.Text = "500 CR • LVL 1"
creditsLbl.TextColor3 = Color3.fromRGB(245, 158, 11)
creditsLbl.Font = Enum.Font.GothamBold
creditsLbl.TextSize = 15
creditsLbl.TextXAlignment = Enum.TextXAlignment.Right

local closeBtn = Instance.new("TextButton", modal)
closeBtn.Size = UDim2.new(0, 34, 0, 34)
closeBtn.Position = UDim2.new(1, -48, 0, 14)
closeBtn.BackgroundColor3 = Color3.fromRGB(30, 41, 59)
closeBtn.Text = "✕"
closeBtn.TextColor3 = Color3.fromRGB(248, 250, 252)
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextSize = 16
Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 8)

-- Category Tabs
local tabBar = Instance.new("Frame", modal)
tabBar.Size = UDim2.new(1, -44, 0, 38)
tabBar.Position = UDim2.new(0, 22, 0, 56)
tabBar.BackgroundTransparency = 1
local tabLayout = Instance.new("UIListLayout", tabBar)
tabLayout.FillDirection = Enum.FillDirection.Horizontal
tabLayout.Padding = UDim.new(0, 8)

local scroll = Instance.new("ScrollingFrame", modal)
scroll.Size = UDim2.new(1, -44, 1, -148)
scroll.Position = UDim2.new(0, 22, 0, 104)
scroll.BackgroundTransparency = 1
scroll.BorderSizePixel = 0
scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
local listLayout = Instance.new("UIListLayout", scroll)
listLayout.Padding = UDim.new(0, 8)

local statusLbl = Instance.new("TextLabel", modal)
statusLbl.Size = UDim2.new(1, -44, 0, 24)
statusLbl.Position = UDim2.new(0, 22, 1, -34)
statusLbl.BackgroundTransparency = 1
statusLbl.Text = "Balanced hardware: every board & ski competes fairly."
statusLbl.TextColor3 = Color3.fromRGB(148, 163, 184)
statusLbl.Font = Enum.Font.Gotham
statusLbl.TextSize = 12
statusLbl.TextXAlignment = Enum.TextXAlignment.Left

local tabBtns: { [string]: TextButton } = {}
local rebuildList: () -> ()

for _, tabName in ipairs({ "Skis", "Snowboards", "Apparel" }) do
	local tb = Instance.new("TextButton", tabBar)
	tb.Size = UDim2.new(0, 130, 0, 34)
	tb.Text = string.upper(tabName)
	tb.Font = Enum.Font.GothamBold
	tb.TextSize = 13
	Instance.new("UICorner", tb).CornerRadius = UDim.new(0, 8)
	tabBtns[tabName] = tb
	tb.MouseButton1Click:Connect(function()
		activeTab = tabName
		rebuildList()
	end)
end

local function makeItemRow(category: string, item: any, equippedId: string, onEquip: () -> ())
	local row = Instance.new("Frame", scroll)
	row.Size = UDim2.new(1, -10, 0, 68)
	row.BackgroundColor3 = Color3.fromRGB(22, 29, 41)
	Instance.new("UICorner", row).CornerRadius = UDim.new(0, 10)

	local swatch = Instance.new("Frame", row)
	swatch.Size = UDim2.new(0, 14, 1, -16)
	swatch.Position = UDim2.new(0, 10, 0, 8)
	swatch.BackgroundColor3 = item.PrimaryColor or item.Color or Color3.fromRGB(56, 189, 248)
	Instance.new("UICorner", swatch).CornerRadius = UDim.new(0, 4)

	local nameLbl = Instance.new("TextLabel", row)
	nameLbl.Size = UDim2.new(0.55, 0, 0, 24)
	nameLbl.Position = UDim2.new(0, 34, 0, 10)
	nameLbl.BackgroundTransparency = 1
	nameLbl.Text = (item.Brand and (item.Brand .. " — ") or "") .. item.Name
	nameLbl.TextColor3 = Color3.fromRGB(248, 250, 252)
	nameLbl.Font = Enum.Font.GothamBold
	nameLbl.TextSize = 15
	nameLbl.TextXAlignment = Enum.TextXAlignment.Left

	local subLbl = Instance.new("TextLabel", row)
	subLbl.Size = UDim2.new(0.55, 0, 0, 22)
	subLbl.Position = UDim2.new(0, 34, 0, 36)
	subLbl.BackgroundTransparency = 1
	if item.Stats then
		subLbl.Text = string.format("%s • SPD %.2f | CRV %.2f | POP %.2f | AIR %.2f", item.Style, item.Stats.Speed, item.Stats.Carve, item.Stats.Pop, item.Stats.Air)
	else
		subLbl.Text = category .. " Customization"
	end
	subLbl.TextColor3 = Color3.fromRGB(148, 163, 184)
	subLbl.Font = Enum.Font.Gotham
	subLbl.TextSize = 11
	subLbl.TextXAlignment = Enum.TextXAlignment.Left

	local owned = profile and profile.OwnedItems and profile.OwnedItems[item.Id] == true
	local isEquipped = (equippedId == item.Id)

	local actBtn = Instance.new("TextButton", row)
	actBtn.Size = UDim2.new(0, 146, 0, 38)
	actBtn.Position = UDim2.new(1, -160, 0.5, -19)
	actBtn.Font = Enum.Font.GothamBold
	actBtn.TextSize = 13
	Instance.new("UICorner", actBtn).CornerRadius = UDim.new(0, 8)

	if isEquipped then
		actBtn.BackgroundColor3 = Color3.fromRGB(16, 185, 129)
		actBtn.TextColor3 = Color3.fromRGB(15, 23, 42)
		actBtn.Text = "EQUIPPED"
	elseif owned then
		actBtn.BackgroundColor3 = Color3.fromRGB(56, 189, 248)
		actBtn.TextColor3 = Color3.fromRGB(15, 23, 42)
		actBtn.Text = "EQUIP"
	else
		actBtn.BackgroundColor3 = Color3.fromRGB(245, 158, 11)
		actBtn.TextColor3 = Color3.fromRGB(15, 23, 42)
		local lvlReq = item.UnlockLevel or 1
		actBtn.Text = string.format("UNLOCK %d CR (L%d)", item.Cost or 0, lvlReq)
	end

	actBtn.MouseButton1Click:Connect(function()
		if owned then
			onEquip()
		else
			local ok, msg, updated = purchaseItemRF:InvokeServer(category, item.Id)
			statusLbl.Text = tostring(msg)
			if ok and updated then
				profile = updated
				onEquip()
			end
		end
	end)
end

rebuildList = function()
	for _, c in ipairs(scroll:GetChildren()) do
		if c:IsA("Frame") then c:Destroy() end
	end
	for tName, btn in pairs(tabBtns) do
		local active = (tName == activeTab)
		btn.BackgroundColor3 = if active then Color3.fromRGB(14, 165, 233) else Color3.fromRGB(28, 36, 50)
		btn.TextColor3 = Color3.fromRGB(248, 250, 252)
	end
	if not profile then return end
	creditsLbl.Text = string.format("%d CR • LVL %d", profile.Credits or 0, profile.Level or 1)

	if activeTab == "Skis" then
		for _, item in ipairs(EquipmentConfig.Skis) do
			makeItemRow("Ski", item, profile.SkiId, function()
				equipUpdateRE:FireServer({ Discipline = "Ski", SkiId = item.Id })
				profile.Discipline = "Ski"
				profile.SkiId = item.Id
				rebuildList()
			end)
		end
	elseif activeTab == "Snowboards" then
		for _, item in ipairs(EquipmentConfig.Snowboards) do
			makeItemRow("Snowboard", item, profile.SnowboardId, function()
				equipUpdateRE:FireServer({ Discipline = "Snowboard", SnowboardId = item.Id })
				profile.Discipline = "Snowboard"
				profile.SnowboardId = item.Id
				rebuildList()
			end)
		end
	else
		for _, item in ipairs(EquipmentConfig.Jackets) do
			makeItemRow("Jacket", item, profile.JacketId, function()
				equipUpdateRE:FireServer({ JacketId = item.Id })
				profile.JacketId = item.Id
				rebuildList()
			end)
		end
		for _, item in ipairs(EquipmentConfig.Pants) do
			makeItemRow("Pants", item, profile.PantsId, function()
				equipUpdateRE:FireServer({ PantsId = item.Id })
				profile.PantsId = item.Id
				rebuildList()
			end)
		end
		for _, item in ipairs(EquipmentConfig.Helmets) do
			makeItemRow("Helmet", item, profile.HelmetId, function()
				equipUpdateRE:FireServer({ HelmetId = item.Id })
				profile.HelmetId = item.Id
				rebuildList()
			end)
		end
		for _, item in ipairs(EquipmentConfig.Goggles) do
			makeItemRow("Goggles", item, profile.GogglesId, function()
				equipUpdateRE:FireServer({ GogglesId = item.Id })
				profile.GogglesId = item.Id
				rebuildList()
			end)
		end
	end
end

local function setOpen(open: boolean)
	gui.Enabled = open
	lp:SetAttribute("UIModalOpen", open)
	if open then
		local ok, prof = pcall(function() return getProfileRF:InvokeServer() end)
		if ok and prof then profile = prof end
		rebuildList()
	end
end

closeBtn.MouseButton1Click:Connect(function()
	setOpen(false)
end)

InputController.OnAction("ToggleEquipment", function()
	if lp:GetAttribute("MenuOpen") == true then return end
	setOpen(not gui.Enabled)
end)

ProximityPromptService.PromptTriggered:Connect(function(prompt, player)
	if player == lp and prompt.Name == "GearLockerPrompt" then
		setOpen(true)
	end
end)

lp:GetAttributeChangedSignal("RequestOpenUI"):Connect(function()
	if lp:GetAttribute("RequestOpenUI") == "Equipment" then
		lp:SetAttribute("RequestOpenUI", "")
		setOpen(true)
	end
end)
