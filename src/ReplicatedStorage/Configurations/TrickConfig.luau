--!strict
-- TrickConfig: Aerial tricks, grabs, grinds, landing grades & anti-spam rules

local TrickConfig = {}

TrickConfig.Spins = {
	{ Deg = 160, Name = "180", Points = 150 },
	{ Deg = 320, Name = "360", Points = 350 },
	{ Deg = 500, Name = "540", Points = 620 },
	{ Deg = 680, Name = "720", Points = 950 },
	{ Deg = 860, Name = "900", Points = 1350 },
	{ Deg = 1040, Name = "1080", Points = 1800 },
	{ Deg = 1220, Name = "1260", Points = 2300 },
	{ Deg = 1400, Name = "1440", Points = 2850 },
	{ Deg = 1580, Name = "1620", Points = 3450 },
}

TrickConfig.Flips = {
	Backflip = { Name = "Backflip", Points = 450 },
	Frontflip = { Name = "Frontflip", Points = 480 },
	DoubleBackflip = { Name = "Double Backflip", Points = 1150 },
	DoubleFrontflip = { Name = "Double Frontflip", Points = 1200 },
	Cork = { Name = "Cork", Points = 550 },
	DoubleCork = { Name = "Double Cork", Points = 1350 },
	Rodeo = { Name = "Rodeo", Points = 620 },
	Misty = { Name = "Misty", Points = 640 },
	Flatspin = { Name = "Flatspin", Points = 580 },
}

TrickConfig.Grabs = {
	Ski = {
		Q = { Id = "Mute", Name = "Mute Grab", Points = 180, Key = "Q" },
		E = { Id = "Melon", Name = "Melon Grab", Points = 200, Key = "E" },
		F = { Id = "Indy", Name = "Indy Grab", Points = 185, Key = "F" },
		Z = { Id = "Tail", Name = "Tail Grab", Points = 175, Key = "Z" },
		X = { Id = "Nose", Name = "Nose Grab", Points = 195, Key = "X" },
		One = { Id = "Japan", Name = "Japan Air", Points = 265, Key = "1" },
		Two = { Id = "Stalefish", Name = "Stalefish", Points = 235, Key = "2" },
	},
	Snowboard = {
		Q = { Id = "Indy", Name = "Indy Grab", Points = 180, Key = "Q" },
		E = { Id = "Melon", Name = "Melon Grab", Points = 200, Key = "E" },
		F = { Id = "Mute", Name = "Mute Grab", Points = 190, Key = "F" },
		Z = { Id = "Tail", Name = "Tail Grab", Points = 185, Key = "Z" },
		X = { Id = "Nose", Name = "Nose Grab", Points = 185, Key = "X" },
		One = { Id = "Method", Name = "Method Air", Points = 280, Key = "1" },
		Two = { Id = "Stalefish", Name = "Stalefish", Points = 235, Key = "2" },
	},
}

TrickConfig.Grinds = {
	Ski = {
		Straight = { Name = "50-50 Grind", PointsPerSec = 140 },
		Sideways = { Name = "Slide", PointsPerSec = 190 },
		Switch = { Name = "Switch Slide", PointsPerSec = 220 },
	},
	Snowboard = {
		Straight = { Name = "50-50", PointsPerSec = 140 },
		Frontside = { Name = "Boardslide", PointsPerSec = 200 },
		Backside = { Name = "Lipslide", PointsPerSec = 215 },
	},
}

TrickConfig.LandingGrades = {
	Perfect = {
		Label = "PERFECT",
		MaxYawErr = 24,
		MaxPitchErr = 24,
		MaxRollErr = 24,
		Multiplier = 1.35,
		Color = Color3.fromRGB(56, 189, 248),
	},
	Clean = {
		Label = "CLEAN",
		MaxYawErr = 46,
		MaxPitchErr = 42,
		MaxRollErr = 40,
		Multiplier = 1.0,
		Color = Color3.fromRGB(74, 222, 128),
	},
	Sketchy = {
		Label = "SKETCHY",
		MaxYawErr = 72,
		MaxPitchErr = 62,
		MaxRollErr = 58,
		Multiplier = 0.65,
		Color = Color3.fromRGB(251, 191, 36),
	},
	Wipeout = {
		Label = "WIPEOUT",
		Multiplier = 0.0,
		Color = Color3.fromRGB(248, 113, 113),
	},
}

TrickConfig.Combo = {
	ChainWindow = 5.5, -- Seconds before combo banks
	MaxMultiplier = 12,
	SwitchBonus = 1.20,
	ModuleBonus = {
		Kicker = 1.15,
		Halfpipe = 1.25,
		Wallride = 1.30,
	},
	RepetitionDecay = { 1.0, 0.72, 0.48, 0.28, 0.15 },
}

return TrickConfig
