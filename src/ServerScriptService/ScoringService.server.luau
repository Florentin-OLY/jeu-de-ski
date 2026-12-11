--!strict
-- ScoringService: Server-side trick & combo validation, repetition decay, PBs & leaderboard RF

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local DataService = require(ServerScriptService.DataService)
local AntiExploitService = require(ServerScriptService.AntiExploitService)
local ProgressionService = require(ServerScriptService.ProgressionService)
local TrickConfig = require(ReplicatedStorage.Configurations.TrickConfig)

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local submitTrickRE = remotes:WaitForChild("SubmitTrick") :: RemoteEvent
local submitComboRE = remotes:WaitForChild("SubmitCombo") :: RemoteEvent
local getLeaderboardRF = remotes:WaitForChild("GetLeaderboard") :: RemoteFunction

local repTracker: { [number]: { [string]: number } } = {}

submitTrickRE.OnServerEvent:Connect(function(player: Player, telemetry: any)
	local ok, result = AntiExploitService.ValidateTrick(player, telemetry)
	if not ok or not result then return end

	local profile = DataService.GetProfile(player)
	if not profile then return end

	if result.IsWipeout then
		repTracker[player.UserId] = {}
		return
	end

	local uid = player.UserId
	repTracker[uid] = repTracker[uid] or {}
	local count = (repTracker[uid][result.Signature] or 0) + 1
	repTracker[uid][result.Signature] = count

	-- Challenge checks
	if result.SpinDeg and result.SpinDeg >= 360 then
		ProgressionService.CheckChallenges(player, "Spin", result.SpinDeg)
	end
	if result.SpinDeg and result.SpinDeg >= 540 and result.Grabs and #result.Grabs > 0 then
		ProgressionService.CheckChallenges(player, "SpinGrab", result.SpinDeg)
	end
	if result.FlipType then
		ProgressionService.CheckChallenges(player, "Flip", 1)
	end
	if telemetry.GrindName then
		profile.Records.GrindsCompleted += 1
		ProgressionService.CheckChallenges(player, "GrindCount", profile.Records.GrindsCompleted)
	end

	profile.DailyProgress.Tricks += 1
	DataService.MarkDirty(player)
end)

submitComboRE.OnServerEvent:Connect(function(player: Player, payload: any)
	if not AntiExploitService.ValidateCombo(player, payload) then return end
	local profile = DataService.GetProfile(player)
	if not profile then return end

	local totalScore = math.round(payload.TotalScore)
	profile.Records.TotalScore += totalScore
	if totalScore > profile.Records.BestCombo then
		profile.Records.BestCombo = totalScore
	end
	if totalScore > profile.Records.BestRun then
		profile.Records.BestRun = totalScore
	end
	profile.DailyProgress.Score += totalScore

	repTracker[player.UserId] = {}
	DataService.MarkDirty(player)

	-- Update leaderstats
	local ls = player:FindFirstChild("leaderstats")
	if ls then
		local s = ls:FindFirstChild("Score") :: IntValue?
		local b = ls:FindFirstChild("BestRun") :: IntValue?
		if s then s.Value = profile.Records.TotalScore end
		if b then b.Value = profile.Records.BestRun end
	end

	-- Progression XP & Credits
	local xpGain = math.clamp(math.round(totalScore * 0.045), 10, 450)
	local creditGain = math.clamp(math.round(totalScore * 0.03), 5, 300)
	ProgressionService.AddRewards(player, xpGain, creditGain, nil)
	ProgressionService.CheckChallenges(player, "ComboScore", totalScore)

	-- Forward to CompetitionService if player is in an active timed mode or server competition
	local bridge = ServerScriptService:FindFirstChild("CompetitionScoreBridge")
	if bridge and bridge:IsA("BindableEvent") then
		bridge:Fire(player, totalScore)
	end
end)

getLeaderboardRF.OnServerInvoke = function(_player: Player)
	local rows = {}
	for _, p in ipairs(Players:GetPlayers()) do
		local prof = DataService.GetProfile(p)
		if prof then
			table.insert(rows, {
				UserId = p.UserId,
				Name = p.DisplayName,
				Level = prof.Level,
				Discipline = prof.Discipline,
				TotalScore = prof.Records.TotalScore,
				BestCombo = prof.Records.BestCombo,
				BestSlalomTime = prof.Records.BestSlalomTime,
				TopSpeedKmh = prof.Records.TopSpeedKmh,
			})
		end
	end
	table.sort(rows, function(a, b)
		return a.TotalScore > b.TotalScore
	end)
	return rows
end

Players.PlayerRemoving:Connect(function(p)
	repTracker[p.UserId] = nil
end)
