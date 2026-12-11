--!strict
-- TestTrackBuilder: Constructs the Phase 2 precision physics test zone (Workspace.TestTrack)
-- Built exclusively with single-MeshPart mathematical surfaces via SnowparkMeshBuilder (zero 100-block stacks).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local SnowparkMeshBuilder = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SnowparkMeshBuilder"))

local TestTrackBuilder = {}

function TestTrackBuilder.Build(): Folder
	local existing = Workspace:FindFirstChild("TestTrack")
	if existing then
		existing:Destroy()
	end

	local root = Instance.new("Folder")
	root.Name = "TestTrack"
	root.Parent = Workspace

	-- LANE 1 (X = 1410): Pente douce 10.5° (920 studs unobstructed for full 10s glide)
	local sGentle = -math.tan(math.rad(10.5))
	local function yGentle(z: number): number
		return 320 + sGentle * (z - (-320))
	end
	SnowparkMeshBuilder.BuildRibbonMesh({
		Name = "Lane1_GentleSlope",
		Parent = root,
		CenterX = 1410,
		Z0 = -320,
		Z1 = 600,
		Slices = 36,
		HalfDeckWidth = 28,
		BankWidth = 6,
		ShellThickness = 3.0,
		TopY = yGentle,
		Material = Enum.Material.Snow,
		MaterialVariant = "AlpineCorduroySnow",
	})

	-- LANE 2 (X = 1510): Pente raide 24° + Couloir de Carving (largeur 92 studs, 1460 studs total)
	local sSteep = -math.tan(math.rad(24.0))
	local sSteepRun = -math.tan(math.rad(14.5))
	local function ySteep(z: number): number
		if z <= 180 then
			return 480 + sSteep * (z - (-360))
		elseif z <= 260 then
			local y180 = 480 + sSteep * (180 - (-360))
			local u = (z - 180) / 80
			return y180 + sSteep * (z - 180) + (sSteepRun - sSteep) * 80 * (u ^ 3 - 0.5 * (u ^ 4))
		else
			local y180 = 480 + sSteep * 540
			local y260 = y180 + sSteep * 80 + (sSteepRun - sSteep) * 40
			return y260 + sSteepRun * (z - 260)
		end
	end
	SnowparkMeshBuilder.BuildRibbonMesh({
		Name = "Lane2_SteepAndCarveUpper",
		Parent = root,
		CenterX = 1510,
		Z0 = -360,
		Z1 = 260,
		Slices = 38,
		HalfDeckWidth = 46,
		BankWidth = 8,
		ShellThickness = 3.2,
		TopY = ySteep,
		Material = Enum.Material.Snow,
		MaterialVariant = "AlpineCorduroySnow",
	})
	SnowparkMeshBuilder.BuildRibbonMesh({
		Name = "Lane2_SteepAndCarveLower",
		Parent = root,
		CenterX = 1510,
		Z0 = 260,
		Z1 = 1100,
		Slices = 36,
		HalfDeckWidth = 46,
		BankWidth = 8,
		ShellThickness = 3.2,
		TopY = ySteep,
		Material = Enum.Material.Snow,
		MaterialVariant = "AlpineCorduroySnow",
	})

	-- LANE 3 (X = 1620): 10 Bosses sinusoïdales (h = 2.6 studs, lambda = 32 studs)
	local sBumpBase = -math.tan(math.rad(13.5))
	local function yBumpGround(z: number): number
		return 360 + sBumpBase * (z - (-340))
	end
	SnowparkMeshBuilder.BuildRibbonMesh({
		Name = "Lane3_BumpsApproach",
		Parent = root,
		CenterX = 1620,
		Z0 = -340,
		Z1 = -120,
		Slices = 18,
		HalfDeckWidth = 22,
		BankWidth = 6,
		ShellThickness = 2.6,
		TopY = yBumpGround,
		Material = Enum.Material.Snow,
		MaterialVariant = "AlpineCorduroySnow",
	})
	local bumpsFolder = Instance.new("Folder")
	bumpsFolder.Name = "Lane3_10SineBumps"
	bumpsFolder.Parent = root
	for b = 1, 10 do
		local zb0 = -120 + (b - 1) * 32
		local zb1 = zb0 + 32
		SnowparkMeshBuilder.BuildRibbonMesh({
			Name = string.format("SineBump_%02d", b),
			Parent = bumpsFolder,
			CenterX = 1620,
			Z0 = zb0,
			Z1 = zb1,
			Slices = 20,
			HalfDeckWidth = 22,
			BankWidth = 6,
			ShellThickness = 2.4,
			TopY = function(z: number): number
				local phase = 2 * math.pi * (z - zb0) / 32
				return yBumpGround(z) + 1.3 * (1 - math.cos(phase))
			end,
			BankToeY = function(z: number): number
				return yBumpGround(z) - 0.8
			end,
			Material = Enum.Material.Snow,
			MaterialVariant = "AlpineCorduroySnow",
		})
	end
	SnowparkMeshBuilder.BuildRibbonMesh({
		Name = "Lane3_BumpsRunout",
		Parent = root,
		CenterX = 1620,
		Z0 = 200,
		Z1 = 620,
		Slices = 22,
		HalfDeckWidth = 22,
		BankWidth = 6,
		ShellThickness = 2.6,
		TopY = yBumpGround,
		Material = Enum.Material.Snow,
		MaterialVariant = "AlpineCorduroySnow",
	})

	-- LANE 4A (X = 1705): Kicker S + Landing S
	local sPark = -math.tan(math.rad(14.0))
	local function yParkS(z: number): number
		if z <= -50 then
			return 350 + sPark * (z - (-300))
		else
			local yLipGround = 350 + sPark * 250
			return yLipGround - 16.0 + sPark * (z - (-50))
		end
	end
	SnowparkMeshBuilder.BuildRibbonMesh({
		Name = "Lane4A_KickerS_Approach",
		Parent = root,
		CenterX = 1705,
		Z0 = -300,
		Z1 = -80,
		Slices = 18,
		HalfDeckWidth = 18,
		BankWidth = 6,
		TopY = function(z) return 350 + sPark * (z - (-300)) end,
		MaterialVariant = "AlpineCorduroySnow",
	})
	SnowparkMeshBuilder.BuildKicker({
		Name = "TestKicker_S",
		Parent = root,
		CenterX = 1705,
		Z0 = -80,
		Length = 30,
		HalfWidth = 12,
		BankWidth = 8,
		EntryY = 350 + sPark * 220,
		EntrySlope = sPark,
		LipAngleDeg = 28,
		GroundY = function(z) return 350 + sPark * (z - (-300)) end,
	})
	local yEndS = yParkS(46)
	SnowparkMeshBuilder.BuildLanding({
		Name = "TestLanding_S",
		Parent = root,
		CenterX = 1705,
		ZStart = -50,
		KnuckleLen = 14,
		LandingLen = 58,
		FlareLen = 24,
		HalfWidth = 16,
		BankWidth = 8,
		LandingSlopeDeg = 28,
		RunoutSlope = sPark,
		EndGroundY = yEndS,
		GroundY = yParkS,
	})
	SnowparkMeshBuilder.BuildRibbonMesh({
		Name = "Lane4A_KickerS_Runout",
		Parent = root,
		CenterX = 1705,
		Z0 = 46,
		Z1 = 420,
		Slices = 20,
		HalfDeckWidth = 18,
		BankWidth = 6,
		TopY = yParkS,
		MaterialVariant = "AlpineCorduroySnow",
	})

	-- LANE 4B (X = 1785): Kicker M + Landing M (v0 = 70 st/s -> t = 1.26s, h = 8.22 st!)
	local endGroundYM = 231.5
	local function yParkM(z: number): number
		if z <= -40 then
			return 360 + sPark * (z - (-300))
		else
			return endGroundYM + sPark * (z - 96)
		end
	end
	SnowparkMeshBuilder.BuildRibbonMesh({
		Name = "Lane4B_KickerM_Approach",
		Parent = root,
		CenterX = 1785,
		Z0 = -360,
		Z1 = -84,
		Slices = 22,
		HalfDeckWidth = 18,
		BankWidth = 6,
		TopY = function(z) return 360 + sPark * (z - (-300)) end,
		MaterialVariant = "AlpineCorduroySnow",
	})
	SnowparkMeshBuilder.BuildKicker({
		Name = "TestKicker_M",
		Parent = root,
		CenterX = 1785,
		Z0 = -84,
		Length = 44,
		HalfWidth = 13,
		BankWidth = 9,
		EntryY = 360 + sPark * 216,
		EntrySlope = sPark,
		LipAngleDeg = 39,
		GroundY = function(z) return 360 + sPark * (z - (-300)) end,
	})
	SnowparkMeshBuilder.BuildLanding({
		Name = "TestLanding_M",
		Parent = root,
		CenterX = 1785,
		ZStart = -40,
		KnuckleLen = 22,
		LandingLen = 82,
		FlareLen = 32,
		HalfWidth = 18,
		BankWidth = 10,
		LandingSlopeDeg = 32.5,
		RunoutSlope = sPark,
		EndGroundY = endGroundYM,
		GroundY = yParkM,
	})
	SnowparkMeshBuilder.BuildRibbonMesh({
		Name = "Lane4B_KickerM_Runout",
		Parent = root,
		CenterX = 1785,
		Z0 = 96,
		Z1 = 520,
		Slices = 24,
		HalfDeckWidth = 18,
		BankWidth = 6,
		TopY = yParkM,
		MaterialVariant = "AlpineCorduroySnow",
	})

	-- LANE 4C (X = 1875): Kicker L / Big Air & Trick Zone
	local sBig = -math.tan(math.rad(15.5))
	local endGroundYL = 216.0
	local function yParkL(z: number): number
		if z <= -24 then
			return 385 + sBig * (z - (-320))
		else
			return endGroundYL + sBig * (z - 156)
		end
	end
	SnowparkMeshBuilder.BuildRibbonMesh({
		Name = "Lane4C_KickerL_Approach",
		Parent = root,
		CenterX = 1875,
		Z0 = -360,
		Z1 = -80,
		Slices = 22,
		HalfDeckWidth = 20,
		BankWidth = 7,
		TopY = function(z) return 385 + sBig * (z - (-320)) end,
		MaterialVariant = "AlpineCorduroySnow",
	})
	SnowparkMeshBuilder.BuildKicker({
		Name = "TestKicker_L",
		Parent = root,
		CenterX = 1875,
		Z0 = -80,
		Length = 56,
		HalfWidth = 15,
		BankWidth = 10,
		EntryY = 385 + sBig * 240,
		EntrySlope = sBig,
		LipAngleDeg = 38,
		GroundY = function(z) return 385 + sBig * (z - (-320)) end,
	})
	SnowparkMeshBuilder.BuildLanding({
		Name = "TestLanding_L",
		Parent = root,
		CenterX = 1875,
		ZStart = -24,
		KnuckleLen = 30,
		LandingLen = 112,
		FlareLen = 38,
		HalfWidth = 22,
		BankWidth = 11,
		LandingSlopeDeg = 34.0,
		RunoutSlope = sBig,
		EndGroundY = endGroundYL,
		GroundY = yParkL,
	})
	SnowparkMeshBuilder.BuildRibbonMesh({
		Name = "Lane4C_KickerL_Runout",
		Parent = root,
		CenterX = 1875,
		Z0 = 156,
		Z1 = 640,
		Slices = 26,
		HalfDeckWidth = 22,
		BankWidth = 7,
		TopY = yParkL,
		MaterialVariant = "AlpineCorduroySnow",
	})

	-- LANE 5 (X = 1965): Grindable Freestyle Rail/Box Lane
	local sRail = -math.tan(math.rad(12.5))
	local function yRailGround(z: number): number
		return 340 + sRail * (z - (-280))
	end
	SnowparkMeshBuilder.BuildRibbonMesh({
		Name = "Lane5_RailTrack",
		Parent = root,
		CenterX = 1965,
		Z0 = -280,
		Z1 = 420,
		Slices = 32,
		HalfDeckWidth = 18,
		BankWidth = 6,
		TopY = yRailGround,
		MaterialVariant = "AlpineCorduroySnow",
	})
	SnowparkMeshBuilder.BuildGrindRail({
		Name = "TestParkBoxRail",
		Parent = root,
		CenterX = 1965,
		ZEntryStart = -110,
		EntryLen = 22,
		RailLen = 58,
		RailWidth = 2.6,
		RailHeightAboveGround = 2.4,
		RailType = "Box",
		GroundY = yRailGround,
		GroundSlope = sRail,
	})

	return root
end

return TestTrackBuilder
