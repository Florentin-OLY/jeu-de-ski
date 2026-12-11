--!strict
-- WorldConfig: Shared terrain height math, zones, verified audio IDs, challenges & progression

local WorldConfig = {}

local function smoothstep(edge0: number, edge1: number, x: number): number
	local t = math.clamp((x - edge0) / (edge1 - edge0), 0, 1)
	return t * t * (3 - 2 * t)
end

-- Exact analytical terrain function matching sculpted Workspace.Terrain
function WorldConfig.GetTerrainHeight(x: number, z: number): number
	local baseSlope = 24
	if z < 680 then
		local dz = 680 - z
		local u = math.clamp(dz / 1540, 0, 1.25)
		baseSlope = 24 + 480 * (u ^ 1.26)
	end

	local parkXMask = smoothstep(-150, -90, x) * (1 - smoothstep(250, 310, x))
	local parkZMask = smoothstep(-520, -450, z) * (1 - smoothstep(640, 700, z))
	local parkFlat = parkXMask * parkZMask

	local hpXMask = smoothstep(-320, -280, x) * (1 - smoothstep(-180, -140, x))
	local hpZMask = smoothstep(130, 180, z) * (1 - smoothstep(650, 690, z))
	local hpMask = hpXMask * hpZMask
	local hpHeight = 24 + math.max(0, 660 - z) * 0.23

	local raceXMask = smoothstep(300, 350, x) * (1 - smoothstep(750, 810, x))
	local raceZMask = smoothstep(-500, -440, z) * (1 - smoothstep(640, 700, z))
	local raceMask = raceXMask * raceZMask

	local villageMask = smoothstep(-480, -360, x) * (1 - smoothstep(360, 480, x)) * smoothstep(640, 700, z)

	local groomed = math.clamp(parkFlat + hpMask + raceMask + villageMask, 0, 1)
	local naturalWeight = 1 - groomed

	local wave = math.sin(x * 0.011) * math.cos(z * 0.010) * 20
		+ math.sin(x * 0.024 + z * 0.019) * 8
		+ math.cos(x * 0.0055 - z * 0.007) * 24

	local westRidge = smoothstep(-520, -940, x) * 220
	local eastRidge = smoothstep(660, 920, x) * 190
	local northPeaks = smoothstep(-760, -920, z) * (140 + math.abs(math.sin(x * 0.009)) * 110)
	local southRim = smoothstep(940, 1040, z) * 65

	local h = baseSlope + wave * naturalWeight + westRidge + eastRidge + northPeaks + southRim
	h = h * (1 - hpMask) + hpHeight * hpMask
	return h
end

function WorldConfig.GetSurfaceY(x: number, z: number): number
	-- WriteVoxels center offset sits ~2 studs above analytical height
	return WorldConfig.GetTerrainHeight(x, z) + 2.0
end

-- Verified free Creator Store Audio IDs
WorldConfig.Audio = {
	SnowGlide = "rbxassetid://9125945637",
	AltitudeWind = "rbxassetid://9125742262",
	WindGust = "rbxassetid://6438066124",
	SnowLand = "rbxassetid://9119310194",
	RailGrind = "rbxassetid://9125686041",
	Wipeout = "rbxassetid://9113469779",
	MountainAmbience = "rbxassetid://9112832288",
}

WorldConfig.Zones = {
	{
		Id = "BaseVillage",
		Name = "Station & Village",
		Subtitle = "Base Camp • 1,420m",
		Color = Color3.fromRGB(245, 158, 11),
		Bounds = { MinX = -420, MaxX = 420, MinZ = 670, MaxZ = 980 },
		DropIn = Vector3.new(0, 29.5, 755),
		LookAt = Vector3.new(0, 80, 200),
		DiscoveryXP = 50,
	},
	{
		Id = "FreestylePark",
		Name = "Freestyle Snowpark",
		Subtitle = "Kickers, Rails & Pro Big Air",
		Color = Color3.fromRGB(56, 189, 248),
		Bounds = { MinX = -140, MaxX = 290, MinZ = -500, MaxZ = 665 },
		DropIn = Vector3.new(80, 356, -455),
		LookAt = Vector3.new(80, 120, 400),
		DiscoveryXP = 120,
	},
	{
		Id = "HalfpipeArena",
		Name = "Olympic Halfpipe Arena",
		Subtitle = "22ft Superpipe Stadium",
		Color = Color3.fromRGB(99, 102, 241),
		Bounds = { MinX = -325, MaxX = -135, MinZ = 140, MaxZ = 670 },
		DropIn = Vector3.new(-230, 145.5, 165),
		LookAt = Vector3.new(-230, 40, 580),
		DiscoveryXP = 140,
	},
	{
		Id = "RaceTraining",
		Name = "Race & Slalom Piste",
		Subtitle = "Giant Slalom & Speed Trap",
		Color = Color3.fromRGB(239, 68, 68),
		Bounds = { MinX = 305, MaxX = 820, MinZ = -490, MaxZ = 665 },
		DropIn = Vector3.new(540, 349.5, -435),
		LookAt = Vector3.new(540, 80, 400),
		DiscoveryXP = 120,
	},
	{
		Id = "FreerideMountain",
		Name = "Freeride Backcountry",
		Subtitle = "Powder Bowls & Alpine Ridges",
		Color = Color3.fromRGB(16, 185, 129),
		Bounds = { MinX = -940, MaxX = -145, MinZ = -900, MaxZ = 665 },
		DropIn = Vector3.new(-320, 521, -810),
		LookAt = Vector3.new(-340, 220, 0),
		DiscoveryXP = 160,
	},
}

WorldConfig.QuickTeleports = {
	{ Id = "Summit", Name = "Summit Overlook (2,840m)", ZoneId = "FreerideMountain", Pos = Vector3.new(-320, 521, -810), Look = Vector3.new(-340, 220, 0) },
	{ Id = "SnowparkTop", Name = "Snowpark Drop-In", ZoneId = "FreestylePark", Pos = Vector3.new(80, 356, -455), Look = Vector3.new(80, 140, 200) },
	{ Id = "BigAir", Name = "Pro Big Air Deck", ZoneId = "FreestylePark", Pos = Vector3.new(175, 217, -50), Look = Vector3.new(175, 100, 400) },
	{ Id = "Halfpipe", Name = "Olympic Halfpipe Gate", ZoneId = "HalfpipeArena", Pos = Vector3.new(-230, 145.5, 165), Look = Vector3.new(-230, 40, 580) },
	{ Id = "Slalom", Name = "Giant Slalom Start", ZoneId = "RaceTraining", Pos = Vector3.new(540, 349.5, -435), Look = Vector3.new(540, 120, 200) },
	{ Id = "Village", Name = "Base Station & Village", ZoneId = "BaseVillage", Pos = Vector3.new(0, 29.5, 755), Look = Vector3.new(0, 80, 200) },
}

WorldConfig.Challenges = {
	{ Id = "ch_first_360", Name = "Clean Spin", Desc = "Land a clean 360 or higher", Type = "Spin", Target = 360, RewardXP = 120, RewardCredits = 150 },
	{ Id = "ch_grab_master", Name = "Grab Style", Desc = "Land a 540+ with a Grab", Type = "SpinGrab", Target = 540, RewardXP = 220, RewardCredits = 250 },
	{ Id = "ch_backflip", Name = "Invert Pioneer", Desc = "Land a Backflip or Frontflip", Type = "Flip", Target = 1, RewardXP = 200, RewardCredits = 220 },
	{ Id = "ch_rail_5", Name = "Steel Hunter", Desc = "Complete 5 Rail/Box Grinds", Type = "GrindCount", Target = 5, RewardXP = 260, RewardCredits = 300 },
	{ Id = "ch_combo_5k", Name = "Flow State", Desc = "Bank a single combo worth 5,000+ pts", Type = "ComboScore", Target = 5000, RewardXP = 350, RewardCredits = 450 },
	{ Id = "ch_speed_120", Name = "Terminal Velocity", Desc = "Reach 120 km/h on the mountain", Type = "TopSpeed", Target = 120, RewardXP = 240, RewardCredits = 280 },
	{ Id = "ch_slalom", Name = "Gate Crusher", Desc = "Finish the Giant Slalom course", Type = "SlalomFinish", Target = 1, RewardXP = 300, RewardCredits = 350 },
	{ Id = "ch_explorer", Name = "Mountain Explorer", Desc = "Discover all 5 resort zones", Type = "ZonesCount", Target = 5, RewardXP = 500, RewardCredits = 650 },
}

WorldConfig.Titles = {
	{ Level = 1, Title = "Rookie Rider" },
	{ Level = 3, Title = "Piste Carver" },
	{ Level = 5, Title = "Park Regular" },
	{ Level = 8, Title = "Powder Seeker" },
	{ Level = 12, Title = "Freestyle Pro" },
	{ Level = 18, Title = "Backcountry Legend" },
	{ Level = 25, Title = "Mountain Icon" },
}

function WorldConfig.GetXPForLevel(level: number): number
	return math.floor(250 * (level ^ 1.38))
end

function WorldConfig.GetTitleForLevel(level: number): string
	local best = "Rookie Rider"
	for _, t in ipairs(WorldConfig.Titles) do
		if level >= t.Level then
			best = t.Title
		end
	end
	return best
end

function WorldConfig.GetZoneAtPosition(pos: Vector3)
	for _, z in ipairs(WorldConfig.Zones) do
		local b = z.Bounds
		if pos.X >= b.MinX and pos.X <= b.MaxX and pos.Z >= b.MinZ and pos.Z <= b.MaxZ then
			return z
		end
	end
	return WorldConfig.Zones[5] -- Default to Freeride Mountain if outside groomed corridors
end

return WorldConfig
