--!strict
-- PlayerService: Lifecycle, leaderstats, equipment shop, customization, zone teleports & MP state relay

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ProximityPromptService = game:GetService("ProximityPromptService")

local DataService = require(ServerScriptService.DataService)
local AntiExploitService = require(ServerScriptService.AntiExploitService)
local ProgressionService = require(ServerScriptService.ProgressionService)
local EquipmentConfig = require(ReplicatedStorage.Configurations.EquipmentConfig)
local WorldConfig = require(ReplicatedStorage.Configurations.WorldConfig)
local EquipmentBuilder = require(ReplicatedStorage.Shared.EquipmentBuilder)

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local equipUpdateRE = remotes:WaitForChild("EquipUpdate") :: RemoteEvent
local syncRiderRE = remotes:WaitForChild("SyncRiderState") :: RemoteEvent
local teleportZoneRE = remotes:WaitForChild("TeleportZone") :: RemoteEvent
local zoneDiscoveredRE = remotes:WaitForChild("ZoneDiscovered") :: RemoteEvent
local partyActionRE = remotes:WaitForChild("PartyAction") :: RemoteEvent
local notifyRE = remotes:WaitForChild("NotificationEvent") :: RemoteEvent

local getProfileRF = remotes:WaitForChild("GetProfile") :: RemoteFunction
local purchaseItemRF = remotes:WaitForChild("PurchaseItem") :: RemoteFunction

local function setCharacterCollisionGroup(character: Model)
	for _, part in ipairs(character:GetDescendants()) do
		if part:IsA("BasePart") and part.CollisionGroup ~= "Equipment" then
			part.CollisionGroup = "Riders"
		end
	end
end

local function updateLeaderstats(player: Player, profile: any)
	local ls = player:FindFirstChild("leaderstats")
	if not ls then return end
	local score = ls:FindFirstChild("Score") :: IntValue?
	local best = ls:FindFirstChild("BestRun") :: IntValue?
	local level = ls:FindFirstChild("Level") :: IntValue?
	local disc = ls:FindFirstChild("Discipline") :: StringValue?

	if score then score.Value = profile.Records.TotalScore or 0 end
	if best then best.Value = profile.Records.BestRun or 0 end
	if level then level.Value = profile.Level or 1 end
	if disc then disc.Value = profile.Discipline or "Ski" end
end

local function applyGearToCharacter(player: Player, character: Model)
	local profile = DataService.GetProfile(player)
	if not profile then return end
	task.wait(0.1)
	if not character.Parent then return end
	EquipmentBuilder.Build(character, profile)
	setCharacterCollisionGroup(character)
end

Players.PlayerAdded:Connect(function(player: Player)
	local profile = DataService.LoadProfile(player)

	local ls = Instance.new("Folder")
	ls.Name = "leaderstats"
	ls.Parent = player

	local scoreVal = Instance.new("IntValue")
	scoreVal.Name = "Score"
	scoreVal.Value = profile.Records.TotalScore or 0
	scoreVal.Parent = ls

	local bestVal = Instance.new("IntValue")
	bestVal.Name = "BestRun"
	bestVal.Value = profile.Records.BestRun or 0
	bestVal.Parent = ls

	local lvlVal = Instance.new("IntValue")
	lvlVal.Name = "Level"
	lvlVal.Value = profile.Level or 1
	lvlVal.Parent = ls

	local discVal = Instance.new("StringValue")
	discVal.Name = "Discipline"
	discVal.Value = profile.Discipline or "Ski"
	discVal.Parent = ls

	player.CharacterAdded:Connect(function(char)
		applyGearToCharacter(player, char)
	end)
	if player.Character then
		task.spawn(applyGearToCharacter, player, player.Character)
	end
end)

Players.PlayerRemoving:Connect(function(player: Player)
	DataService.UnloadProfile(player)
end)

getProfileRF.OnServerInvoke = function(player: Player)
	local p = DataService.GetProfile(player)
	if not p then
		p = DataService.LoadProfile(player)
	end
	return p
end

purchaseItemRF.OnServerInvoke = function(player: Player, category: string, itemId: string)
	if not AntiExploitService.AllowRemote(player, "PurchaseItem", 4) then
		return false, "Rate limited"
	end
	local profile = DataService.GetProfile(player)
	if not profile then return false, "No profile" end

	local catalogMap = {
		Ski = EquipmentConfig.Skis,
		Snowboard = EquipmentConfig.Snowboards,
		Jacket = EquipmentConfig.Jackets,
		Pants = EquipmentConfig.Pants,
		Helmet = EquipmentConfig.Helmets,
		Goggles = EquipmentConfig.Goggles,
	}
	local list = catalogMap[category]
	if not list then return false, "Unknown category" end

	local targetItem: any = nil
	for _, item in ipairs(list) do
		if item.Id == itemId then
			targetItem = item
			break
		end
	end
	if not targetItem then return false, "Item not found" end

	if profile.OwnedItems[itemId] then
		return true, "Already owned", profile
	end

	local reqLevel = targetItem.UnlockLevel or 1
	if profile.Level < reqLevel then
		return false, "Requires Level " .. tostring(reqLevel)
	end

	local cost = targetItem.Cost or 0
	if profile.Credits < cost then
		return false, "Not enough Credits"
	end

	profile.Credits -= cost
	profile.OwnedItems[itemId] = true
	DataService.MarkDirty(player)
	return true, "Unlocked " .. targetItem.Name, profile
end

equipUpdateRE.OnServerEvent:Connect(function(player: Player, updates: any)
	if not AntiExploitService.AllowRemote(player, "EquipUpdate", 6) then return end
	if type(updates) ~= "table" then return end
	local profile = DataService.GetProfile(player)
	if not profile then return end

	if updates.Discipline == "Ski" or updates.Discipline == "Snowboard" then
		profile.Discipline = updates.Discipline
	end
	if type(updates.Goofy) == "boolean" then
		profile.Goofy = updates.Goofy
	end

	local ownedChecks = {
		{ Field = "SkiId", Key = updates.SkiId },
		{ Field = "SnowboardId", Key = updates.SnowboardId },
		{ Field = "JacketId", Key = updates.JacketId },
		{ Field = "PantsId", Key = updates.PantsId },
		{ Field = "HelmetId", Key = updates.HelmetId },
		{ Field = "GogglesId", Key = updates.GogglesId },
	}
	for _, c in ipairs(ownedChecks) do
		if type(c.Key) == "string" and profile.OwnedItems[c.Key] then
			profile[c.Field] = c.Key
		end
	end

	DataService.MarkDirty(player)
	updateLeaderstats(player, profile)
	if player.Character then
		EquipmentBuilder.Build(player.Character, profile)
		setCharacterCollisionGroup(player.Character)
	end
	equipUpdateRE:FireClient(player, profile)
end)

teleportZoneRE.OnServerEvent:Connect(function(player: Player, zoneOrTpId: string)
	if not AntiExploitService.AllowRemote(player, "TeleportZone", 3) then return end
	local pos: Vector3? = nil
	local look: Vector3? = nil

	for _, tp in ipairs(WorldConfig.QuickTeleports) do
		if tp.Id == zoneOrTpId then
			pos = tp.Pos
			look = tp.Look
			break
		end
	end
	if not pos then
		for _, z in ipairs(WorldConfig.Zones) do
			if z.Id == zoneOrTpId then
				pos = z.DropIn
				look = z.LookAt
				break
			end
		end
	end

	if pos and look and player.Character then
		AntiExploitService.WhitelistTeleport(player, 2.5)
		local root = player.Character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			root.AssemblyLinearVelocity = Vector3.zero
			root.CFrame = CFrame.lookAt(pos, Vector3.new(look.X, pos.Y, look.Z))
		end
		teleportZoneRE:FireClient(player, pos, look)
	end
end)

zoneDiscoveredRE.OnServerEvent:Connect(function(player: Player, zoneId: string)
	if not AntiExploitService.AllowRemote(player, "ZoneDiscovered", 4) then return end
	if type(zoneId) == "string" then
		ProgressionService.OnZoneVisited(player, zoneId)
	end
end)

syncRiderRE.OnServerEvent:Connect(function(player: Player, statePacket: any)
	if not AntiExploitService.AllowRemote(player, "SyncRiderState", 24) then return end
	if type(statePacket) ~= "table" then return end
	for _, other in ipairs(Players:GetPlayers()) do
		if other ~= player then
			syncRiderRE:FireClient(other, player, statePacket)
		end
	end
end)

partyActionRE.OnServerEvent:Connect(function(player: Player, action: string, targetUserId: number)
	if not AntiExploitService.AllowRemote(player, "PartyAction", 3) then return end
	if action == "JoinFriend" and type(targetUserId) == "number" then
		local target = Players:GetPlayerByUserId(targetUserId)
		if target and target.Character and player.Character then
			local tRoot = target.Character:FindFirstChild("HumanoidRootPart")
			local pRoot = player.Character:FindFirstChild("HumanoidRootPart")
			if tRoot and pRoot and tRoot:IsA("BasePart") and pRoot:IsA("BasePart") then
				AntiExploitService.WhitelistTeleport(player, 2.5)
				local dest = tRoot.Position + Vector3.new(6, 3, 6)
				pRoot.AssemblyLinearVelocity = Vector3.zero
				pRoot.CFrame = CFrame.new(dest) * tRoot.CFrame.Rotation
				teleportZoneRE:FireClient(player, dest, dest + tRoot.CFrame.LookVector * 30)
				notifyRE:FireClient(target, {
					Type = "Info",
					Title = player.DisplayName .. " joined your line!",
					Body = "Riding together on the mountain.",
				})
			end
		end
	end
end)

ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt, player: Player)
	if prompt.Name == "ChairliftPrompt" and player.Character then
		for _, tp in ipairs(WorldConfig.QuickTeleports) do
			if tp.Id == "Summit" then
				AntiExploitService.WhitelistTeleport(player, 2.5)
				local root = player.Character:FindFirstChild("HumanoidRootPart")
				if root and root:IsA("BasePart") then
					root.AssemblyLinearVelocity = Vector3.zero
					root.CFrame = CFrame.lookAt(tp.Pos, Vector3.new(tp.Look.X, tp.Pos.Y, tp.Look.Z))
				end
				teleportZoneRE:FireClient(player, tp.Pos, tp.Look)
				notifyRE:FireClient(player, {
					Type = "Info",
					Title = "Summit Express Arrived",
					Body = "Welcome to Summit Overlook (2,840m)!",
				})
				break
			end
		end
	end
end)
