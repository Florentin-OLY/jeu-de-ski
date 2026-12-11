--!strict
-- CompetitionService: Game modes, Slalom timing, Server Multiplayer Competitions, Day/Night & Dynamic Weather

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")

local DataService = require(ServerScriptService.DataService)
local AntiExploitService = require(ServerScriptService.AntiExploitService)
local ProgressionService = require(ServerScriptService.ProgressionService)
local WorldConfig = require(ReplicatedStorage.Configurations.WorldConfig)

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local startModeRE = remotes:WaitForChild("StartMode") :: RemoteEvent
local finishRunRE = remotes:WaitForChild("FinishRun") :: RemoteEvent
local joinCompRE = remotes:WaitForChild("JoinCompetition") :: RemoteEvent
local compBroadcastRE = remotes:WaitForChild("CompetitionBroadcast") :: RemoteEvent
local weatherUpdateRE = remotes:WaitForChild("WeatherUpdate") :: RemoteEvent
local updateSettingsRE = remotes:WaitForChild("UpdateSettings") :: RemoteEvent
local slalomGateRE = remotes:WaitForChild("SlalomGatePassed") :: RemoteEvent
local teleportZoneRE = remotes:WaitForChild("TeleportZone") :: RemoteEvent
local notifyRE = remotes:WaitForChild("NotificationEvent") :: RemoteEvent

-- Bridge for ScoringService -> CompetitionService
local scoreBridge = Instance.new("BindableEvent")
scoreBridge.Name = "CompetitionScoreBridge"
scoreBridge.Parent = ServerScriptService

local activeRuns: { [number]: { Mode: string, StartTime: number, Duration: number, Score: number, GateIndex: number, Penalties: number } } = {}

local serverComp = {
	Active = false,
	Type = "BigAir", -- BigAir | Halfpipe | Slopestyle
	EndsAt = 0,
	Participants = {} :: { [number]: { Name: string, Score: number } },
}

local MODES_CONFIG = {
	FreeRide = { Zone = "FreestylePark", Duration = 0 },
	FreestyleSession = { Zone = "SnowparkTop", Duration = 90 },
	BigAir = { Zone = "BigAir", Duration = 75 },
	Halfpipe = { Zone = "Halfpipe", Duration = 90 },
	Slopestyle = { Zone = "SnowparkTop", Duration = 105 },
	TimeAttack = { Zone = "Slalom", Duration = 180 },
	TrickChallenge = { Zone = "SnowparkTop", Duration = 0 },
}

local function teleportPlayerTo(player: Player, tpId: string)
	for _, tp in ipairs(WorldConfig.QuickTeleports) do
		if tp.Id == tpId and player.Character then
			AntiExploitService.WhitelistTeleport(player, 2.5)
			local root = player.Character:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") then
				root.AssemblyLinearVelocity = Vector3.zero
				root.CFrame = CFrame.lookAt(tp.Pos, Vector3.new(tp.Look.X, tp.Pos.Y, tp.Look.Z))
			end
			teleportZoneRE:FireClient(player, tp.Pos, tp.Look)
			break
		end
	end
end

local function concludeRun(player: Player)
	local run = activeRuns[player.UserId]
	if not run then return end
	activeRuns[player.UserId] = nil

	local profile = DataService.GetProfile(player)
	if profile and run.Mode ~= "TimeAttack" then
		if run.Mode == "BigAir" and run.Score > profile.Records.BestBigAir then
			profile.Records.BestBigAir = run.Score
		elseif run.Mode == "Halfpipe" and run.Score > profile.Records.BestHalfpipe then
			profile.Records.BestHalfpipe = run.Score
		elseif run.Mode == "Slopestyle" and run.Score > profile.Records.BestSlopestyle then
			profile.Records.BestSlopestyle = run.Score
		end
		if run.Score > profile.Records.BestRun then
			profile.Records.BestRun = run.Score
		end
		DataService.MarkDirty(player)
		local xp = math.clamp(math.round(run.Score * 0.03), 30, 500)
		local cr = math.clamp(math.round(run.Score * 0.025), 25, 350)
		ProgressionService.AddRewards(player, xp, cr, run.Mode .. " Run Complete!")
	end

	finishRunRE:FireClient(player, {
		Mode = run.Mode,
		Score = run.Score,
	})
end

scoreBridge.Event:Connect(function(player: Player, points: number)
	local run = activeRuns[player.UserId]
	if run and run.Mode ~= "TimeAttack" then
		run.Score += points
		player:SetAttribute("RunScore", run.Score)
	end
	if serverComp.Active and serverComp.Participants[player.UserId] then
		serverComp.Participants[player.UserId].Score += points
	end
end)

startModeRE.OnServerEvent:Connect(function(player: Player, modeName: string)
	if not AntiExploitService.AllowRemote(player, "StartMode", 3) then return end
	local cfg = MODES_CONFIG[modeName]
	if not cfg then return end

	if modeName == "FreeRide" or modeName == "TrickChallenge" then
		activeRuns[player.UserId] = nil
		player:SetAttribute("ActiveMode", modeName)
		player:SetAttribute("RunScore", 0)
		if modeName == "TrickChallenge" then
			teleportPlayerTo(player, cfg.Zone)
		end
		return
	end

	activeRuns[player.UserId] = {
		Mode = modeName,
		StartTime = os.clock(),
		Duration = cfg.Duration,
		Score = 0,
		GateIndex = 0,
		Penalties = 0,
	}
	player:SetAttribute("ActiveMode", modeName)
	player:SetAttribute("RunScore", 0)
	teleportPlayerTo(player, cfg.Zone)

	notifyRE:FireClient(player, {
		Type = "Mode",
		Title = modeName .. " Started!",
		Body = if modeName == "TimeAttack" then "Pass all 16 Slalom gates as fast as possible!" else ("Timer: " .. tostring(cfg.Duration) .. "s — Shred!"),
	})
end)

slalomGateRE.OnServerEvent:Connect(function(player: Player, gateIdx: number, speedKmh: number)
	if not AntiExploitService.AllowRemote(player, "SlalomGatePassed", 10) then return end
	local profile = DataService.GetProfile(player)
	if profile and type(speedKmh) == "number" and speedKmh > 0 and speedKmh < 240 then
		if speedKmh > profile.Records.TopSpeedKmh then
			profile.Records.TopSpeedKmh = speedKmh
			ProgressionService.CheckChallenges(player, "TopSpeed", speedKmh)
		end
		-- Update Speed Trap Radar board in world if present
		local tracks = Workspace:FindFirstChild("Tracks")
		local radar = tracks and tracks:FindFirstChild("SpeedTrapRadar")
		local board = radar and radar:FindFirstChild("DisplayBoard")
		local gui = board and board:FindFirstChildOfClass("SurfaceGui")
		local lbl = gui and gui:FindFirstChild("SpeedLabel")
		if lbl and lbl:IsA("TextLabel") then
			lbl.Text = string.format("%d km/h\n%s", speedKmh, player.DisplayName)
		end
	end

	local run = activeRuns[player.UserId]
	if not run or run.Mode ~= "TimeAttack" then return end

	if gateIdx > run.GateIndex then
		local skipped = gateIdx - run.GateIndex - 1
		if skipped > 0 then
			run.Penalties += skipped * 3.0
		end
		run.GateIndex = gateIdx

		if gateIdx >= 16 then
			local elapsed = (os.clock() - run.StartTime) + run.Penalties
			activeRuns[player.UserId] = nil
			player:SetAttribute("ActiveMode", "FreeRide")
			if profile then
				if profile.Records.BestSlalomTime == 0 or elapsed < profile.Records.BestSlalomTime then
					profile.Records.BestSlalomTime = math.round(elapsed * 100) / 100
				end
				DataService.MarkDirty(player)
				ProgressionService.CheckChallenges(player, "SlalomFinish", 1)
				ProgressionService.AddRewards(player, 180, 220, string.format("Slalom Finish: %.2fs!", elapsed))
			end
			finishRunRE:FireClient(player, {
				Mode = "TimeAttack",
				Time = elapsed,
				Penalties = run.Penalties,
			})
		end
	end
end)

joinCompRE.OnServerEvent:Connect(function(player: Player)
	if not AntiExploitService.AllowRemote(player, "JoinCompetition", 2) then return end
	if not serverComp.Active then return end
	serverComp.Participants[player.UserId] = { Name = player.DisplayName, Score = 0 }
	local tpMap = { BigAir = "BigAir", Halfpipe = "Halfpipe", Slopestyle = "SnowparkTop" }
	teleportPlayerTo(player, tpMap[serverComp.Type] or "SnowparkTop")
	notifyRE:FireClient(player, {
		Type = "Mode",
		Title = "Joined " .. serverComp.Type .. " Contest!",
		Body = "Score big before time runs out!",
	})
end)

-- Allow solo settings preview (time of day / weather)
local weatherOptions = { "Clear Bluebird", "Light Snowfall", "Powder Storm", "Alpine Mist" }
local currentWeatherIdx = 1
local dynamicTimeCycle = true

updateSettingsRE.OnServerEvent:Connect(function(player: Player, payload: any)
	if not AntiExploitService.AllowRemote(player, "UpdateSettings", 5) then return end
	if type(payload) ~= "table" then return end
	if type(payload.ClockTime) == "number" then
		dynamicTimeCycle = false
		Lighting.ClockTime = math.clamp(payload.ClockTime, 0, 24)
	elseif payload.DynamicCycle == true then
		dynamicTimeCycle = true
	end
	if type(payload.Weather) == "string" and table.find(weatherOptions, payload.Weather) then
		weatherUpdateRE:FireAllClients(payload.Weather)
	end
end)

-- Timed run expiration monitor
task.spawn(function()
	while true do
		task.wait(0.5)
		local now = os.clock()
		for uid, run in pairs(activeRuns) do
			if run.Duration > 0 and (now - run.StartTime) >= run.Duration then
				local p = Players:GetPlayerByUserId(uid)
				if p then
					concludeRun(p)
					p:SetAttribute("ActiveMode", "FreeRide")
				else
					activeRuns[uid] = nil
				end
			end
		end
	end
end)

-- Day/Night Cycle + Automatic Night Floodlights & Chalet Windows
local function updateNightLights(isNight: boolean)
	for _, folderName in ipairs({ "Snowparks", "SkiResorts" }) do
		local f = Workspace:FindFirstChild(folderName)
		if f then
			for _, desc in ipairs(f:GetDescendants()) do
				if desc:IsA("SpotLight") or desc:IsA("PointLight") then
					desc.Enabled = isNight
				elseif desc.Name == "WindowGlass" and desc:IsA("BasePart") then
					desc.Material = if isNight then Enum.Material.Neon else Enum.Material.Glass
					desc.Color = if isNight then Color3.fromRGB(255, 200, 115) else Color3.fromRGB(165, 195, 220)
				end
			end
		end
	end
end

task.spawn(function()
	local lastNight = false
	while true do
		task.wait(2.0)
		if dynamicTimeCycle then
			Lighting.ClockTime = (Lighting.ClockTime + 0.018) % 24
		end
		local ct = Lighting.ClockTime
		local isNight = (ct < 6.2 or ct > 18.4)
		if isNight ~= lastNight then
			lastNight = isNight
			updateNightLights(isNight)
		end
	end
end)

-- Weather & Server Multiplayer Competition Scheduler
task.spawn(function()
	local compTypes = { "BigAir", "Halfpipe", "Slopestyle" }
	local compIdx = 1
	local weatherTick = 0

	while true do
		task.wait(10)
		weatherTick += 1
		if weatherTick % 18 == 0 then -- Rotate weather every 3 minutes
			currentWeatherIdx = (currentWeatherIdx % #weatherOptions) + 1
			weatherUpdateRE:FireAllClients(weatherOptions[currentWeatherIdx])
		end

		if not serverComp.Active then
			serverComp.Active = true
			serverComp.Type = compTypes[compIdx]
			compIdx = (compIdx % #compTypes) + 1
			serverComp.EndsAt = os.clock() + 120
			table.clear(serverComp.Participants)

			compBroadcastRE:FireAllClients({
				State = "Active",
				Type = serverComp.Type,
				TimeLeft = 120,
			})
		elseif os.clock() >= serverComp.EndsAt then
			-- Crown winner
			local rankings = {}
			for uid, info in pairs(serverComp.Participants) do
				table.insert(rankings, { UserId = uid, Name = info.Name, Score = info.Score })
			end
			table.sort(rankings, function(a, b) return a.Score > b.Score end)

			for rank, r in ipairs(rankings) do
				local p = Players:GetPlayerByUserId(r.UserId)
				if p then
					local bonus = math.max(100, 600 - (rank - 1) * 150)
					ProgressionService.AddRewards(p, bonus, bonus, string.format("#%d in %s Contest!", rank, serverComp.Type))
				end
			end

			compBroadcastRE:FireAllClients({
				State = "Finished",
				Type = serverComp.Type,
				Winner = rankings[1] and rankings[1].Name or "No Entries",
				WinnerScore = rankings[1] and rankings[1].Score or 0,
			})
			serverComp.Active = false
			task.wait(35) -- Intermission before next live event
		else
			compBroadcastRE:FireAllClients({
				State = "Active",
				Type = serverComp.Type,
				TimeLeft = math.max(0, math.round(serverComp.EndsAt - os.clock())),
			})
		end
	end
end)

Players.PlayerRemoving:Connect(function(p)
	activeRuns[p.UserId] = nil
	serverComp.Participants[p.UserId] = nil
end)
