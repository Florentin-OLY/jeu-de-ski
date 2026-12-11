--!strict
-- ProgressionService: XP, Levels, Titles, Credits, Challenges & Notifications

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local WorldConfig = require(ReplicatedStorage.Configurations.WorldConfig)
local DataService = require(ServerScriptService.DataService)

local ProgressionService = {}

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local notifyRE = remotes:WaitForChild("NotificationEvent") :: RemoteEvent

function ProgressionService.AddRewards(player: Player, xp: number, credits: number, reason: string?)
	local profile = DataService.GetProfile(player)
	if not profile then return end

	xp = math.max(0, math.round(xp))
	credits = math.max(0, math.round(credits))

	profile.XP += xp
	profile.Credits += credits

	local leveledUp = false
	while profile.XP >= WorldConfig.GetXPForLevel(profile.Level) and profile.Level < 50 do
		profile.XP -= WorldConfig.GetXPForLevel(profile.Level)
		profile.Level += 1
		leveledUp = true
	end

	DataService.MarkDirty(player)

	local ls = player:FindFirstChild("leaderstats")
	if ls then
		local lvl = ls:FindFirstChild("Level")
		if lvl and lvl:IsA("IntValue") then
			lvl.Value = profile.Level
		end
	end

	if leveledUp then
		local title = WorldConfig.GetTitleForLevel(profile.Level)
		notifyRE:FireClient(player, {
			Type = "LevelUp",
			Title = "LEVEL " .. tostring(profile.Level) .. "!",
			Body = "New Title: " .. title .. " • +" .. tostring(credits) .. " CR",
		})
	elseif reason and (xp > 0 or credits > 0) then
		notifyRE:FireClient(player, {
			Type = "Reward",
			Title = reason,
			Body = "+" .. tostring(xp) .. " XP • +" .. tostring(credits) .. " CR",
		})
	end
end

function ProgressionService.CheckChallenges(player: Player, eventType: string, value: number)
	local profile = DataService.GetProfile(player)
	if not profile then return end

	for _, ch in ipairs(WorldConfig.Challenges) do
		if not profile.CompletedChallenges[ch.Id] and ch.Type == eventType and value >= ch.Target then
			profile.CompletedChallenges[ch.Id] = true
			ProgressionService.AddRewards(player, ch.RewardXP, ch.RewardCredits, "Challenge: " .. ch.Name)
		end
	end
end

function ProgressionService.OnZoneVisited(player: Player, zoneId: string)
	local profile = DataService.GetProfile(player)
	if not profile then return end
	if profile.DiscoveredZones[zoneId] then return end

	for _, z in ipairs(WorldConfig.Zones) do
		if z.Id == zoneId then
			profile.DiscoveredZones[zoneId] = true
			DataService.MarkDirty(player)
			ProgressionService.AddRewards(player, z.DiscoveryXP, math.round(z.DiscoveryXP * 0.8), "Zone Discovered: " .. z.Name)

			local count = 0
			for _ in pairs(profile.DiscoveredZones) do
				count += 1
			end
			ProgressionService.CheckChallenges(player, "ZonesCount", count)
			break
		end
	end
end

return ProgressionService
