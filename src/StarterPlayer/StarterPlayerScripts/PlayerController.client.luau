--!strict
-- PlayerController: Phase 1 Dual-Architecture Alpine Ski & Snowboard Physics Orchestrator
-- Supports BOTH Architecture A (6-Probe Per-Ski Force-Integrated Custom Controller)
-- and Architecture B (Rigid-Body Root + 2 Physical Colliding Part Skis with Spring/Prismatic Suspension & Per-Ski VectorForces)
-- for direct quantitative head-to-head comparison on PhysicsBench at 60 Hz.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")

local localPlayer = Players.LocalPlayer
local Controllers = script.Parent:WaitForChild("Controllers")

local InputController = require(Controllers:WaitForChild("InputController"))
local SkiController = require(Controllers:WaitForChild("SkiController"))
local SnowboardController = require(Controllers:WaitForChild("SnowboardController"))
local TrickController = require(Controllers:WaitForChild("TrickController"))
local CameraController = require(Controllers:WaitForChild("CameraController"))
local EffectsController = require(Controllers:WaitForChild("EffectsController"))

local PhysicsConfig = require(ReplicatedStorage.Configurations.PhysicsConfig)
local EquipmentConfig = require(ReplicatedStorage.Configurations.EquipmentConfig)
local WorldConfig = require(ReplicatedStorage.Configurations.WorldConfig)
local EquipmentBuilder = require(ReplicatedStorage.Shared.EquipmentBuilder)

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local syncRiderRE = remotes:WaitForChild("SyncRiderState") :: RemoteEvent
local equipUpdateRE = remotes:WaitForChild("EquipUpdate") :: RemoteEvent
local teleportZoneRE = remotes:WaitForChild("TeleportZone") :: RemoteEvent
local zoneDiscoveredRE = remotes:WaitForChild("ZoneDiscovered") :: RemoteEvent
local slalomGateRE = remotes:WaitForChild("SlalomGatePassed") :: RemoteEvent
local weatherUpdateRE = remotes:WaitForChild("WeatherUpdate") :: RemoteEvent
local getProfileRF = remotes:WaitForChild("GetProfile") :: RemoteFunction

-- BindableEvent hook for deterministic PhysicsBench speed injection & Architecture A/B switching
local benchHook = ReplicatedStorage:FindFirstChild("BenchSetState") :: BindableEvent?
if not benchHook then
	local be = Instance.new("BindableEvent")
	be.Name = "BenchSetState"
	be.Parent = ReplicatedStorage
	benchHook = be
end

InputController.Init()
CameraController.Init()
EffectsController.Init()

local physicsArch = "A" -- "A" (Custom 6-Probe Per-Ski Force) | "B" (Rigid-Body Physical Skis + Springs)
local character: Model? = nil
local rootPart: BasePart? = nil
local humanoid: Humanoid? = nil
local alignOrient: AlignOrientation? = nil
local gravCancelForce: VectorForce? = nil
local jointsCache: { [string]: any }? = nil
local archBRig: Folder? = nil

local profile: any = {
	Discipline = "Ski",
	SkiId = "ski_starter",
	SnowboardId = "board_starter",
	JacketId = "jacket_slate",
	PantsId = "pants_charcoal",
	HelmetId = "helmet_matte_black",
	GogglesId = "goggles_ice",
	Goofy = false,
}

local trickState = TrickController.CreateState()
local velocity = Vector3.zero
local headingYaw = 0
local carveAngle = 0
local edgeAngleDeg = 0
local skidAngle = 0
local currentSurface = "Snow"
local currentNormal = Vector3.yAxis
local leftGroundPos: Vector3? = nil
local rightGroundPos: Vector3? = nil
local leftSkiNormal: Vector3? = nil
local rightSkiNormal: Vector3? = nil
local leftConcaveLift = 0
local rightConcaveLift = 0
local leftCompression = 0
local rightCompression = 0
local isSwitch = false
local airCooldown = 0
local popExtend = 0
local landingImpact = 0
local lastZoneId = ""
local lastSlalomGate = 0
local syncTimer = 0
local menuOpen = true
local uiModalOpen = false

local peerStates: { [Player]: any } = {}
local peerJoints: { [Player]: { [string]: any } } = {}

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.IgnoreWater = true

local function fetchProfile()
	local ok, res = pcall(function()
		return getProfileRF:InvokeServer()
	end)
	if ok and type(res) == "table" then
		profile = res
	end
end

local function getActiveGearStats()
	local disc = profile.Discipline or "Ski"
	local id = if disc == "Snowboard" then profile.SnowboardId else profile.SkiId
	local spec = EquipmentConfig.GetBoardOrSki(disc, id or "")
	return spec and spec.Stats
end

local function disableCharacterCollisions(char: Model)
	for _, p in ipairs(char:GetDescendants()) do
		if p:IsA("BasePart") and (not archBRig or not p:IsDescendantOf(archBRig)) then
			p.CanCollide = false
		end
	end
end

local function updateRaycastExclusions()
	local list: { Instance } = {}
	if character then table.insert(list, character) end
	if archBRig then table.insert(list, archBRig) end
	rayParams.FilterDescendantsInstances = list
end

local function clearArchBRig()
	if archBRig then
		archBRig:Destroy()
		archBRig = nil
	end
	updateRaycastExclusions()
end

-- Architecture B Prototype: Real Rigid-Body Root + 2 Colliding Physical Part Skis + Prismatic/Spring Suspension + Per-Ski VectorForces
local function buildArchBRig(hrp: BasePart)
	clearArchBRig()
	local gCfg = PhysicsConfig.Global
	local folder = Instance.new("Folder")
	folder.Name = "ArchB_PhysicalSkis"
	folder.Parent = Workspace
	archBRig = folder

	local mass = hrp.AssemblyMass
	for _, sideInfo in ipairs({ { Tag = "L", Sign = -1 }, { Tag = "R", Sign = 1 } }) do
		local xOff = sideInfo.Sign * gCfg.SkiHalfSpacing
		local skiPart = Instance.new("Part")
		skiPart.Name = "PhysSki_" .. sideInfo.Tag
		skiPart.Size = Vector3.new(0.54, 0.24, 4.9)
		skiPart.Transparency = 1 -- Visual Ski_L / Ski_R tracks on top
		skiPart.CanCollide = true
		skiPart.CanQuery = false
		skiPart.CanTouch = false
		skiPart.CustomPhysicalProperties = PhysicalProperties.new(0.6, 0.005, 0.0, 100.0, 100.0)
		skiPart.CFrame = hrp.CFrame * CFrame.new(xOff, -gCfg.RideHeight + 0.12, 0)
		skiPart.Parent = folder

		local rootAtt = Instance.new("Attachment")
		rootAtt.Name = "SuspRootAtt_" .. sideInfo.Tag
		rootAtt.Position = Vector3.new(xOff, 0, 0)
		rootAtt.Axis = Vector3.new(0, -1, 0)
		rootAtt.SecondaryAxis = Vector3.new(0, 0, -1)
		rootAtt.Parent = hrp

		local skiAtt = Instance.new("Attachment")
		skiAtt.Name = "SuspSkiAtt_" .. sideInfo.Tag
		skiAtt.Position = Vector3.new(0, 0.12, 0)
		skiAtt.Axis = Vector3.new(0, -1, 0)
		skiAtt.SecondaryAxis = Vector3.new(0, 0, -1)
		skiAtt.Parent = skiPart

		-- PrismaticConstraint allows vertical suspension travel while locking lateral/fore-aft binding attachment
		local prism = Instance.new("PrismaticConstraint")
		prism.Name = "SkiPrism_" .. sideInfo.Tag
		prism.Attachment0 = rootAtt
		prism.Attachment1 = skiAtt
		prism.LimitsEnabled = true
		prism.LowerLimit = 1.95
		prism.UpperLimit = 3.55
		prism.Parent = skiPart

		-- SpringConstraint supports half rider weight at RideHeight = 3.05
		local spring = Instance.new("SpringConstraint")
		spring.Name = "SkiSpring_" .. sideInfo.Tag
		spring.Attachment0 = rootAtt
		spring.Attachment1 = skiAtt
		spring.Stiffness = mass * 220
		spring.Damping = mass * 26
		spring.FreeLength = 3.22
		spring.Parent = skiPart

		local force = Instance.new("VectorForce")
		force.Name = "SkiVectorForce_" .. sideInfo.Tag
		force.Attachment0 = skiAtt
		force.RelativeTo = Enum.ActuatorRelativeTo.World
		force.ApplyAtCenterOfMass = true
		force.Force = Vector3.zero
		force.Parent = skiPart
	end

	updateRaycastExclusions()
end

local function setupCharacter(char: Model)
	clearArchBRig()
	character = char
	local hrp = char:WaitForChild("HumanoidRootPart") :: BasePart
	local hum = char:WaitForChild("Humanoid") :: Humanoid
	rootPart = hrp
	humanoid = hum

	local animScript = char:FindFirstChild("Animate")
	if animScript and animScript:IsA("LocalScript") then
		animScript.Disabled = true
	end
	local animator = hum:FindFirstChildOfClass("Animator")
	if animator then
		for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
			track:Stop(0)
		end
	end

	hum.PlatformStand = true
	hum.AutoRotate = false
	hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
	hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
	hum:SetStateEnabled(Enum.HumanoidStateType.GettingUp, false)

	disableCharacterCollisions(char)
	hrp.CustomPhysicalProperties = PhysicalProperties.new(0.7, 0.0, 0.0, 1.0, 1.0)

	local att = hrp:FindFirstChild("PhysicsAtt") :: Attachment
	if not att then
		att = Instance.new("Attachment")
		att.Name = "PhysicsAtt"
		att.Parent = hrp
	end

	local ao = hrp:FindFirstChild("RiderAlign") :: AlignOrientation
	if not ao then
		ao = Instance.new("AlignOrientation")
		ao.Name = "RiderAlign"
		ao.Mode = Enum.OrientationAlignmentMode.OneAttachment
		ao.Attachment0 = att
		ao.RigidityEnabled = true
		ao.MaxTorque = 1e8
		ao.Responsiveness = 120
		ao.Parent = hrp
	end
	ao.RigidityEnabled = true
	alignOrient = ao

	local vf = hrp:FindFirstChild("GravityCancel") :: VectorForce
	if not vf then
		vf = Instance.new("VectorForce")
		vf.Name = "GravityCancel"
		vf.Attachment0 = att
		vf.RelativeTo = Enum.ActuatorRelativeTo.World
		vf.ApplyAtCenterOfMass = true
		vf.Parent = hrp
	end
	gravCancelForce = vf

	task.wait(0.15)
	if not char:FindFirstChild("FreerideGear") then
		EquipmentBuilder.Build(char, profile)
	end
	jointsCache = nil
	if physicsArch == "B" then
		buildArchBRig(hrp)
	else
		updateRaycastExclusions()
	end

	velocity = Vector3.zero
	local _, y, _ = hrp.CFrame:ToEulerAnglesYXZ()
	headingYaw = y
	trickState = TrickController.CreateState()
	SkiController.ResetInputs()
	SnowboardController.ResetInputs()
	localPlayer:SetAttribute("Discipline", profile.Discipline)
	localPlayer:SetAttribute("Stance", if profile.Goofy then "GOOFY" else "REGULAR")
	localPlayer:SetAttribute("PhysicsArch", physicsArch)
end

if benchHook then
	benchHook.Event:Connect(function(cmd: string, arg: any)
		if cmd == "SetSpeed" and typeof(arg) == "Vector3" and rootPart then
			velocity = arg
			rootPart.AssemblyLinearVelocity = arg
			if archBRig then
				for _, p in ipairs(archBRig:GetChildren()) do
					if p:IsA("BasePart") then p.AssemblyLinearVelocity = arg end
				end
			end
		elseif cmd == "SetArch" and (arg == "A" or arg == "B") then
			physicsArch = arg
			localPlayer:SetAttribute("PhysicsArch", physicsArch)
			if rootPart then
				if physicsArch == "B" then
					buildArchBRig(rootPart)
				else
					clearArchBRig()
				end
			end
		end
	end)
end

TrickController.OnTrickEvent(function(event, data)
	if event == "TrickLanded" and data and data.LandingGrade then
		if character then
			EffectsController.PlayLandBurst(character, data.LandingGrade)
		end
		if data.LandingGrade == "Sketchy" then
			CameraController.AddShake(0.55)
		elseif data.LandingGrade == "Clean" then
			CameraController.AddShake(0.18)
		end
	elseif event == "Wipeout" and character then
		EffectsController.PlayLandBurst(character, "Wipeout")
		CameraController.AddShake(1.2)
	end
end)

InputController.OnAction("ToggleStance", function()
	profile.Goofy = not profile.Goofy
	localPlayer:SetAttribute("Stance", if profile.Goofy then "GOOFY" else "REGULAR")
	equipUpdateRE:FireServer({ Goofy = profile.Goofy })
end)

InputController.OnAction("ToggleDiscipline", function()
	profile.Discipline = if profile.Discipline == "Ski" then "Snowboard" else "Ski"
	localPlayer:SetAttribute("Discipline", profile.Discipline)
	equipUpdateRE:FireServer({ Discipline = profile.Discipline })
end)

InputController.OnAction("CycleCamera", function()
	local name = CameraController.CyclePreset()
	localPlayer:SetAttribute("CameraPreset", name)
end)

InputController.OnAction("ResetToDropIn", function()
	local zone = if lastZoneId ~= "" then lastZoneId else "FreestylePark"
	teleportZoneRE:FireServer(zone)
end)

equipUpdateRE.OnClientEvent:Connect(function(newProfile)
	if type(newProfile) == "table" then
		profile = newProfile
		localPlayer:SetAttribute("Discipline", profile.Discipline)
		localPlayer:SetAttribute("Stance", if profile.Goofy then "GOOFY" else "REGULAR")
		if character then
			jointsCache = nil
			disableCharacterCollisions(character)
		end
	end
end)

teleportZoneRE.OnClientEvent:Connect(function(targetPos: Vector3, lookTarget: Vector3)
	velocity = Vector3.zero
	trickState.RideState = "Grounded"
	trickState.PitchDeg = 0
	trickState.RollDeg = 0
	trickState.NaturalArcPitchDeg = 0
	trickState.ActiveRail = nil
	landingImpact = 0
	popExtend = 0
	leftCompression = 0
	rightCompression = 0
	SkiController.ResetInputs()
	SnowboardController.ResetInputs()
	if rootPart and lookTarget then
		local dir = (lookTarget - targetPos)
		local yaw = math.atan2(-dir.X, -dir.Z)
		headingYaw = yaw
		local newCf = CFrame.new(targetPos) * CFrame.Angles(0, yaw, 0)
		rootPart.AssemblyLinearVelocity = Vector3.zero
		rootPart.AssemblyAngularVelocity = Vector3.zero
		rootPart.CFrame = newCf
		if alignOrient then
			alignOrient.CFrame = newCf.Rotation
		end
		if archBRig then
			for _, p in ipairs(archBRig:GetChildren()) do
				if p:IsA("BasePart") then
					local xOff = if p.Name == "PhysSki_L" then -PhysicsConfig.Global.SkiHalfSpacing else PhysicsConfig.Global.SkiHalfSpacing
					p.AssemblyLinearVelocity = Vector3.zero
					p.AssemblyAngularVelocity = Vector3.zero
					p.CFrame = newCf * CFrame.new(xOff, -PhysicsConfig.Global.RideHeight + 0.12, 0)
				end
			end
		end
	end
end)

weatherUpdateRE.OnClientEvent:Connect(function(weatherName: string)
	localPlayer:SetAttribute("Weather", weatherName)
	EffectsController.SetWeather(weatherName)
end)

syncRiderRE.OnClientEvent:Connect(function(player: Player, statePacket: any)
	if player ~= localPlayer and type(statePacket) == "table" then
		peerStates[player] = statePacket
	end
end)

Players.PlayerRemoving:Connect(function(p)
	peerStates[p] = nil
	peerJoints[p] = nil
end)

fetchProfile()
if localPlayer.Character then
	task.spawn(setupCharacter, localPlayer.Character)
end
localPlayer.CharacterAdded:Connect(setupCharacter)

localPlayer:GetAttributeChangedSignal("MenuOpen"):Connect(function()
	menuOpen = localPlayer:GetAttribute("MenuOpen") == true
	CameraController.SetMenuMode(menuOpen)
end)
localPlayer:GetAttributeChangedSignal("UIModalOpen"):Connect(function()
	uiModalOpen = localPlayer:GetAttribute("UIModalOpen") == true
end)
localPlayer:GetAttributeChangedSignal("SpectateUserId"):Connect(function()
	local uid = localPlayer:GetAttribute("SpectateUserId")
	if type(uid) == "number" and uid > 0 then
		CameraController.SetSpectate(Players:GetPlayerByUserId(uid))
	else
		CameraController.SetSpectate(nil)
	end
end)
localPlayer:GetAttributeChangedSignal("MasterVolume"):Connect(function()
	local v = localPlayer:GetAttribute("MasterVolume")
	if type(v) == "number" then
		EffectsController.SetMasterVolume(v)
	end
end)

localPlayer:SetAttribute("MenuOpen", true)
CameraController.SetMenuMode(true)

-- =============================================================================
-- CORE PHYSICS LOOP (PreSimulation) — Architecture A & Architecture B
-- =============================================================================
RunService.PreSimulation:Connect(function(dt: number)
	dt = math.min(dt, 0.04)
	if not character or not rootPart or not humanoid then return end
	if humanoid.Health <= 0 then return end

	local gCfg = PhysicsConfig.Global
	local totalMass = rootPart.AssemblyMass

	if menuOpen then
		if gravCancelForce then
			gravCancelForce.Force = Vector3.new(0, totalMass * Workspace.Gravity, 0)
		end
		rootPart.AssemblyLinearVelocity = Vector3.zero
		return
	end

	local input = if uiModalOpen then {
		Steer = 0, Throttle = 0, Tuck = false,
		JumpHeld = false, JumpJustPressed = false, JumpJustReleased = false,
		ActiveGrabKey = nil, SwitchPressed = false,
	} else InputController.Sample()

	local pos = rootPart.Position
	local disc = profile.Discipline or "Ski"
	local cfg = PhysicsConfig.Disciplines[disc] or PhysicsConfig.Disciplines.Ski
	local gearStats = getActiveGearStats()

	airCooldown = math.max(0, airCooldown - dt)
	popExtend = math.max(0, popExtend - dt * 3.6)
	landingImpact = math.max(0, landingImpact - dt * 3.2)
	TrickController.StepComboTimer(trickState, dt)

	-- -------------------------------------------------------------------------
	-- ARCHITECTURE B: Real Rigid-Body Root + 2 Physical Part Skis + VectorForces
	-- -------------------------------------------------------------------------
	if physicsArch == "B" and archBRig then
		-- Let PGS rigid-body solver integrate collision & springs; cancel default gravity & apply alpine g=118 + anisotropic ski forces
		if gravCancelForce then
			gravCancelForce.Force = Vector3.new(0, totalMass * (Workspace.Gravity - gCfg.Gravity), 0)
		end

		local rbVel = rootPart.AssemblyLinearVelocity
		local probes = SkiController.SampleSixProbes(dt, pos, headingYaw, currentNormal, rayParams)
		leftGroundPos = if probes.Left.ContactCount > 0 then probes.Left.GroundPos else nil
		rightGroundPos = if probes.Right.ContactCount > 0 then probes.Right.GroundPos else nil
		leftSkiNormal = if probes.Left.ContactCount > 0 then probes.Left.Normal else nil
		rightSkiNormal = if probes.Right.ContactCount > 0 then probes.Right.Normal else nil
		leftCompression = probes.Left.Compression
		rightCompression = probes.Right.Compression

		if trickState.RideState == "Wipeout" then
			trickState.WipeoutTimer -= dt
			rootPart.AssemblyLinearVelocity = rbVel * math.exp(-3.0 * dt)
			if trickState.WipeoutTimer <= 0 then trickState.RideState = "Grounded" end
			velocity = rootPart.AssemblyLinearVelocity
			return
		end

		if probes.ActiveProbes > 0 and trickState.RideState == "Grounded" then
			currentNormal = currentNormal:Lerp(probes.CombinedNormal, math.clamp(dt * 22, 0, 1)).Unit
			currentSurface = probes.DominantSurface
			local targetVel, newYaw, cAng, sAng, eDeg = SkiController.StepPerSkiForces(
				dt, rbVel, headingYaw, probes, input, gearStats, isSwitch
			)
			headingYaw = newYaw
			carveAngle = cAng
			skidAngle = sAng
			edgeAngleDeg = eDeg

			-- Convert desired tangential acceleration into clamped physical per-ski VectorForces (prevent PGS sub-step ringing!)
			local planeVel = rbVel - currentNormal * rbVel:Dot(currentNormal)
			local desiredAccel = (targetVel - planeVel) * 14.0
			local clampedAccel = if desiredAccel.Magnitude > 180 then desiredAccel.Unit * 180 else desiredAccel
			local perSkiForce = clampedAccel * (totalMass * 0.5)
			for _, p in ipairs(archBRig:GetChildren()) do
				if p:IsA("BasePart") then
					local vf = p:FindFirstChildOfClass("VectorForce")
					if vf then vf.Force = perSkiForce end
				end
			end
		else
			for _, p in ipairs(archBRig:GetChildren()) do
				local vf = p:FindFirstChildOfClass("VectorForce")
				if vf then vf.Force = Vector3.zero end
			end
			if trickState.RideState == "Grounded" and probes.ActiveProbes == 0 then
				TrickController.EnterAir(trickState, pos, isSwitch, if currentSurface == "Kicker" then "Kicker" else nil, input.Throttle > 0.35, input.Steer, 0)
			elseif trickState.RideState == "Airborne" then
				local newAirVel, newYaw = TrickController.StepAir(trickState, dt, pos, rbVel, headingYaw, disc, input, gearStats)
				headingYaw = newYaw
				rootPart.AssemblyLinearVelocity = newAirVel
				if airCooldown <= 0 and probes.ActiveProbes > 0 and rbVel:Dot(probes.CombinedNormal) < 2 then
					local lVel, lSw, imp = TrickController.LandAir(trickState, rbVel, headingYaw, probes.CombinedNormal, disc)
					rootPart.AssemblyLinearVelocity = lVel
					isSwitch = lSw
					landingImpact = imp
				end
			end
		end

		velocity = rootPart.AssemblyLinearVelocity
		local rotCf: CFrame
		if trickState.RideState == "Airborne" then
			rotCf = CFrame.Angles(0, headingYaw, 0) * CFrame.Angles(math.rad(trickState.PitchDeg + trickState.NaturalArcPitchDeg), 0, math.rad(trickState.RollDeg))
		else
			local rawFwd = Vector3.new(-math.sin(headingYaw), 0, -math.cos(headingYaw))
			local slopeFwd = (rawFwd - currentNormal * rawFwd:Dot(currentNormal))
			if slopeFwd.Magnitude < 0.01 then slopeFwd = rawFwd else slopeFwd = slopeFwd.Unit end
			local slopeRight = slopeFwd:Cross(currentNormal).Unit
			rotCf = CFrame.fromMatrix(Vector3.zero, slopeRight, currentNormal, -slopeFwd) * CFrame.Angles(0, 0, math.rad(-edgeAngleDeg * 0.55))
		end
		if alignOrient then alignOrient.CFrame = rotCf end
		localPlayer:SetAttribute("SpeedKmh", math.round(velocity.Magnitude * gCfg.SpeedToKmh))
		localPlayer:SetAttribute("RideState", trickState.RideState)
		return
	end

	-- -------------------------------------------------------------------------
	-- ARCHITECTURE A: 6-Probe Per-Ski Force-Integrated Custom Controller
	-- -------------------------------------------------------------------------
	if gravCancelForce then
		gravCancelForce.Force = Vector3.new(0, totalMass * Workspace.Gravity, 0)
	end

	-- 1. Short Ragdoll Tumble & Automatic Recovery
	if trickState.RideState == "Wipeout" then
		trickState.WipeoutTimer -= dt
		velocity *= math.exp(-3.4 * dt)
		local hit = Workspace:Raycast(pos + Vector3.new(0, 3.5, 0), Vector3.new(0, -9.0, 0), rayParams)
		if hit and hit.Normal.Y > 0.35 then
			local targetY = hit.Position.Y + gCfg.RideHeight - 0.15
			pos = Vector3.new(pos.X, math.lerp(pos.Y, targetY, math.clamp(dt * 18, 0, 1)), pos.Z)
			velocity = velocity - hit.Normal * math.min(0, velocity:Dot(hit.Normal))
			leftGroundPos = hit.Position
			rightGroundPos = hit.Position
			leftSkiNormal = hit.Normal
			rightSkiNormal = hit.Normal
		else
			velocity += Vector3.new(0, -gCfg.Gravity * dt, 0)
		end
		local rawFwd = Vector3.new(-math.sin(headingYaw), 0, -math.cos(headingYaw))
		local slopeFwd = (rawFwd - currentNormal * rawFwd:Dot(currentNormal))
		if slopeFwd.Magnitude < 0.01 then slopeFwd = rawFwd else slopeFwd = slopeFwd.Unit end
		local slopeRight = slopeFwd:Cross(currentNormal).Unit
		local rotCf = CFrame.fromMatrix(Vector3.zero, slopeRight, currentNormal, -slopeFwd)
		rootPart.CFrame = CFrame.new(pos) * rotCf
		rootPart.AssemblyLinearVelocity = velocity
		if alignOrient then alignOrient.CFrame = rotCf end
		if trickState.WipeoutTimer <= 0 then
			trickState.RideState = "Grounded"
		end
		localPlayer:SetAttribute("RideState", trickState.RideState)
		localPlayer:SetAttribute("SpeedKmh", math.round(velocity.Magnitude * gCfg.SpeedToKmh))
		return
	end

	-- 2. Rail & Box Spline Grinding
	if trickState.RideState == "Grinding" then
		local railPos, railVel, newYaw, stillOnRail, railUp = TrickController.StepRail(trickState, dt, velocity, headingYaw, disc, input)
		velocity = railVel
		headingYaw = newYaw
		currentNormal = railUp
		leftGroundPos = railPos - railUp * PhysicsConfig.Rail.RideHeightOffset
		rightGroundPos = leftGroundPos
		leftSkiNormal = railUp
		rightSkiNormal = railUp
		local rotCf = CFrame.Angles(0, headingYaw, 0)
		rootPart.CFrame = CFrame.new(railPos) * rotCf
		rootPart.AssemblyLinearVelocity = velocity
		if alignOrient then alignOrient.CFrame = rotCf end
		localPlayer:SetAttribute("RideState", trickState.RideState)
		localPlayer:SetAttribute("SpeedKmh", math.round(velocity.Magnitude * gCfg.SpeedToKmh))
		localPlayer:SetAttribute("RailBalance", trickState.RailBalance)
		if not stillOnRail then
			airCooldown = 0.16
		end
		return
	end

	-- 3. Sample 6 Ski-Sole Probes (Tip, Waist, Tail on Left & Right Skis)
	local stickDownhill = (trickState.RideState == "Grounded") and (currentSurface ~= "Kicker") and (currentSurface ~= "Halfpipe") and (velocity.Y <= 4.0)
	local probes = SkiController.SampleSixProbes(dt, pos, headingYaw, currentNormal, rayParams, stickDownhill)
	local horizVel = Vector3.new(velocity.X, 0, velocity.Z)
	local rawFwd = Vector3.new(-math.sin(headingYaw), 0, -math.cos(headingYaw))
	local lookDir = if horizVel.Magnitude > 5 then horizVel.Unit else rawFwd

	-- Chest-height obstacle deflector (trees, chalets, sheer walls — NEVER blocks ramps Normal.Y >= 0.36)
	if horizVel.Magnitude > 4 then
		local wallHit = Workspace:Spherecast(pos + Vector3.new(0, 1.4, 0), 0.85, lookDir * 2.1, rayParams)
		if wallHit and wallHit.Normal.Y < 0.34 then
			local pushOut = Vector3.new(wallHit.Normal.X, 0, wallHit.Normal.Z)
			if pushOut.Magnitude > 0.05 then
				pushOut = pushOut.Unit
				local inward = velocity:Dot(pushOut)
				if inward < 0 then
					velocity -= pushOut * (inward * 1.12)
					velocity *= 0.88
				end
				pos += pushOut * 0.32
			end
		end
	end

	if trickState.RideState == "Grounded" then
		-- Automatic passive takeoff when all 6 probes detach (lip of kicker, sharp drop, or jump release)
		local allDetached = (probes.ActiveProbes == 0)
		-- Also check look-ahead lip edge when rising fast up a Kicker/Halfpipe (`velocity.Y > 4`)
		local lookAheadHit = Workspace:Raycast(pos + lookDir * 1.6 + Vector3.new(0, 3.0, 0), Vector3.new(0, -8.0, 0), rayParams)
		local atKickerLip = (currentSurface == "Kicker" or currentSurface == "Halfpipe")
			and velocity.Y > 4.0
			and (allDetached or (lookAheadHit == nil) or ((probes.AvgGroundY - lookAheadHit.Position.Y) > 2.2))

		if not allDetached and not atKickerLip then
			-- Track rising ramp normals responsively so tangential velocity matches exact lip angle!
			local normalAlpha = if probes.DominantSurface == "Kicker" or probes.DominantSurface == "Halfpipe"
				then math.clamp(dt * 42, 0, 1)
				else math.clamp(dt * 24, 0, 1)
			currentNormal = currentNormal:Lerp(probes.CombinedNormal, normalAlpha).Unit
			currentSurface = probes.DominantSurface

			leftGroundPos = if probes.Left.ContactCount > 0 then probes.Left.GroundPos else probes.Right.GroundPos
			rightGroundPos = if probes.Right.ContactCount > 0 then probes.Right.GroundPos else probes.Left.GroundPos
			leftSkiNormal = if probes.Left.ContactCount > 0 then probes.Left.Normal else currentNormal
			rightSkiNormal = if probes.Right.ContactCount > 0 then probes.Right.Normal else currentNormal
			leftConcaveLift = probes.Left.ConcaveLift
			rightConcaveLift = probes.Right.ConcaveLift
			leftCompression = math.lerp(leftCompression, probes.Left.Compression, math.clamp(dt * 20, 0, 1))
			rightCompression = math.lerp(rightCompression, probes.Right.Compression, math.clamp(dt * 20, 0, 1))

			if horizVel.Magnitude > 10 then
				isSwitch = rawFwd:Dot(horizVel.Unit) < -0.35
			else
				isSwitch = false
			end

			if disc == "Snowboard" then
				velocity, headingYaw, carveAngle, skidAngle = SnowboardController.StepGroundPhysics(
					dt, velocity, headingYaw, currentNormal, currentSurface, input, gearStats, isSwitch, profile.Goofy == true
				)
				edgeAngleDeg = carveAngle * PhysicsConfig.Disciplines.Snowboard.MaxEdgeAngleDeg
			else
				velocity, headingYaw, carveAngle, skidAngle, edgeAngleDeg = SkiController.StepPerSkiForces(
					dt, velocity, headingYaw, probes, input, gearStats, isSwitch
				)
			end

			if input.JumpHeld then
				trickState.OllieCharge = math.min(1.0, trickState.OllieCharge + dt * cfg.PopChargeRate)
			end

			if input.JumpJustReleased then
				-- Optional manual ollie/pop (NOT required on kickers!)
				local popMult = gearStats and gearStats.Pop or 1.0
				local modTag: string? = if currentSurface == "Kicker" then "Kicker" elseif currentSurface == "Halfpipe" then "Halfpipe" else nil
				local impulse = (cfg.PopImpulse + trickState.OllieCharge * cfg.MaxPopBonus) * popMult
				velocity += (currentNormal * 0.4 + Vector3.yAxis * 0.6).Unit * impulse
				trickState.OllieCharge = 0
				popExtend = 1.0
				airCooldown = 0.22
				local slopePitchDeg = if velocity.Magnitude > 5 then math.deg(math.asin(math.clamp(velocity.Y / velocity.Magnitude, -0.8, 0.8))) else 0
				TrickController.EnterAir(trickState, pos, isSwitch, modTag, input.Throttle > 0.35, input.Steer, slopePitchDeg)
			else
				local avgComp = (probes.Left.Compression + probes.Right.Compression) * 0.5
				local restVert = gCfg.RideHeight / math.max(0.55, currentNormal.Y)
				local targetComY = probes.AvgGroundY + restVert - math.clamp(avgComp * 0.38, -0.35, 0.65)
				-- Follow rising kickers and steep downward landing slopes tightly so downhill drop never outruns RideHeight!
				local vertAlpha = if (currentSurface == "Kicker" or currentSurface == "Landing" or math.abs(targetComY - pos.Y) > 0.40)
					then math.clamp(dt * 54, 0, 1)
					else math.clamp(dt * 26, 0, 1)
				pos = Vector3.new(pos.X, math.lerp(pos.Y, targetComY, vertAlpha), pos.Z)
			end

			if velocity.Magnitude > PhysicsConfig.Rail.MinEntrySpeed then
				TrickController.TrySnapRail(trickState, pos, velocity, disc)
			end
		else
			-- Pure passive Newtonian takeoff! Velocity already carries exact tangential lip speed & angle (zero fake boost!)
			local modTag: string? = if currentSurface == "Kicker" then "Kicker" elseif currentSurface == "Halfpipe" then "Halfpipe" else nil
			trickState.OllieCharge = 0
			popExtend = 0.55
			airCooldown = 0.18
			leftGroundPos = nil
			rightGroundPos = nil
			local slopePitchDeg = if velocity.Magnitude > 5 then math.deg(math.asin(math.clamp(velocity.Y / velocity.Magnitude, -0.85, 0.85))) else 0
			TrickController.EnterAir(trickState, pos, isSwitch, modTag, input.Throttle > 0.35, 0, slopePitchDeg)
		end
	elseif trickState.RideState == "Airborne" then
		leftGroundPos = nil
		rightGroundPos = nil
		leftCompression = 0
		rightCompression = 0
		velocity, headingYaw = TrickController.StepAir(trickState, dt, pos, velocity, headingYaw, disc, input, gearStats)
		carveAngle = math.lerp(carveAngle, input.Steer * 0.35, math.clamp(dt * 8, 0, 1))
		edgeAngleDeg = math.lerp(edgeAngleDeg, 0, math.clamp(dt * 10, 0, 1))

		if airCooldown <= 0 and velocity.Y <= 16 then
			if TrickController.TrySnapRail(trickState, pos, velocity, disc) then
				rootPart.AssemblyLinearVelocity = velocity
				return
			end
		end

		-- Touchdown check when 6 ski probes re-enter snow contact while descending onto slope
		if airCooldown <= 0 and probes.ActiveProbes > 0 and velocity:Dot(probes.CombinedNormal) < 2.0 then
			currentNormal = probes.CombinedNormal
			currentSurface = probes.DominantSurface
			leftGroundPos = if probes.Left.ContactCount > 0 then probes.Left.GroundPos else probes.Right.GroundPos
			rightGroundPos = if probes.Right.ContactCount > 0 then probes.Right.GroundPos else probes.Left.GroundPos
			leftSkiNormal = currentNormal
			rightSkiNormal = currentNormal
			leftConcaveLift = probes.Left.ConcaveLift
			rightConcaveLift = probes.Right.ConcaveLift

			local landedVel, landedSwitch, impact = TrickController.LandAir(trickState, velocity, headingYaw, currentNormal, disc)
			velocity = landedVel
			isSwitch = landedSwitch
			landingImpact = impact
			local restVert = gCfg.RideHeight / math.max(0.55, currentNormal.Y)
			pos = Vector3.new(pos.X, probes.AvgGroundY + restVert - impact * 0.25, pos.Z)
		end
	end

	-- Compute exact 3D body rotation CFrame (deterministic in both Grounded and Airborne — zero AlignOrientation lag!)
	local rotCf: CFrame
	if trickState.RideState == "Airborne" then
		local totalPitchRad = math.rad(trickState.PitchDeg + trickState.NaturalArcPitchDeg)
		rotCf = CFrame.Angles(0, headingYaw, 0) * CFrame.Angles(totalPitchRad, 0, math.rad(trickState.RollDeg))
	else
		rawFwd = Vector3.new(-math.sin(headingYaw), 0, -math.cos(headingYaw))
		local slopeFwd = rawFwd - currentNormal * rawFwd:Dot(currentNormal)
		if slopeFwd.Magnitude < 0.01 then slopeFwd = rawFwd else slopeFwd = slopeFwd.Unit end
		local slopeRight = slopeFwd:Cross(currentNormal).Unit
		local slopeBasis = CFrame.fromMatrix(Vector3.zero, slopeRight, currentNormal, -slopeFwd)
		local leanRad = math.rad(-edgeAngleDeg * 0.52)
		rotCf = slopeBasis * CFrame.Angles(0, 0, leanRad)
	end

	rootPart.CFrame = CFrame.new(pos) * rotCf
	rootPart.AssemblyLinearVelocity = velocity
	rootPart.AssemblyAngularVelocity = Vector3.zero
	if alignOrient then
		alignOrient.CFrame = rotCf
	end

	-- Synchronize ski-to-snow contact transforms immediately in PreSimulation so landing frames have zero 1-frame pitch lag!
	if profile.Discipline ~= "Snowboard" then
		jointsCache = SkiController.UpdateAnimation(character, dt, {
			State = trickState.RideState,
			CarveAngle = carveAngle,
			EdgeAngleDeg = edgeAngleDeg,
			SkidAngle = skidAngle,
			Speed = velocity.Magnitude,
			Tuck = input.Tuck == true,
			OllieCharge = trickState.OllieCharge,
			PopExtend = popExtend,
			LandingImpact = landingImpact,
			LeftCompression = leftCompression,
			RightCompression = rightCompression,
			LeftGroundPos = leftGroundPos,
			RightGroundPos = rightGroundPos,
			LeftNormal = leftSkiNormal,
			RightNormal = rightSkiNormal,
			LeftConcaveLift = leftConcaveLift,
			RightConcaveLift = rightConcaveLift,
			HeadingYaw = headingYaw,
			SlopePitchRad = math.asin(math.clamp(currentNormal.Z, -0.7, 0.7)),
			VerticalVel = velocity.Y,
			Velocity = velocity,
			RayParams = rayParams,
			GrabId = trickState.CurrentGrab,
			WipeoutTime = trickState.WipeoutTimer,
		}, jointsCache)
	end

	local kmh = math.round(velocity.Magnitude * gCfg.SpeedToKmh)
	localPlayer:SetAttribute("SpeedKmh", kmh)
	localPlayer:SetAttribute("RideState", trickState.RideState)
	localPlayer:SetAttribute("ComboScore", trickState.ComboScore)
	localPlayer:SetAttribute("ComboMult", trickState.ComboMult)
	localPlayer:SetAttribute("ComboTimer", trickState.ComboTimer)
	localPlayer:SetAttribute("RailBalance", trickState.RailBalance)
	localPlayer:SetAttribute("IsSwitch", isSwitch)
end)

-- =============================================================================
-- BIOMECHANICAL PROCEDURAL KINEMATICS & SKI/GRAB IK LOOP (Stepped)
-- =============================================================================
RunService.Stepped:Connect(function(_, dt: number)
	dt = math.min(dt, 0.05)
	if character and humanoid and humanoid.Health > 0 then
		disableCharacterCollisions(character)
		local input = InputController.Sample()
		local ctx = {
			State = trickState.RideState,
			CarveAngle = carveAngle,
			EdgeAngleDeg = edgeAngleDeg,
			SkidAngle = skidAngle,
			Speed = velocity.Magnitude,
			Tuck = input.Tuck == true,
			OllieCharge = trickState.OllieCharge,
			PopExtend = popExtend,
			LandingImpact = landingImpact,
			LeftCompression = leftCompression,
			RightCompression = rightCompression,
			LeftGroundPos = leftGroundPos,
			RightGroundPos = rightGroundPos,
			LeftNormal = leftSkiNormal,
			RightNormal = rightSkiNormal,
			LeftConcaveLift = leftConcaveLift,
			RightConcaveLift = rightConcaveLift,
			HeadingYaw = headingYaw,
			SlopePitchRad = math.asin(math.clamp(currentNormal.Z, -0.7, 0.7)),
			VerticalVel = velocity.Y,
			Velocity = velocity,
			RayParams = rayParams,
			GrabId = trickState.CurrentGrab,
			WipeoutTime = trickState.WipeoutTimer,
		}
		if profile.Discipline == "Snowboard" then
			jointsCache = SnowboardController.UpdateAnimation(character, dt, ctx, profile.Goofy == true, jointsCache)
		else
			jointsCache = SkiController.UpdateAnimation(character, dt, ctx, jointsCache)
		end
	end

	for peer, st in pairs(peerStates) do
		local pChar = peer.Character
		if pChar and pChar.Parent then
			local pLean = st.Lean or 0
			local pCtx = {
				State = st.State or "Grounded",
				CarveAngle = pLean,
				EdgeAngleDeg = pLean * 36,
				SkidAngle = 0,
				Speed = st.Speed or 0,
				Tuck = st.Tuck == true,
				OllieCharge = 0,
				PopExtend = 0,
				LandingImpact = 0,
				LeftCompression = 0,
				RightCompression = 0,
				LeftGroundPos = nil,
				RightGroundPos = nil,
				LeftNormal = nil,
				RightNormal = nil,
				HeadingYaw = 0,
				SlopePitchRad = 0,
				VerticalVel = 0,
				GrabId = st.Grab,
				WipeoutTime = 0.8,
			}
			if st.Discipline == "Snowboard" then
				peerJoints[peer] = SnowboardController.UpdateAnimation(pChar, dt, pCtx, st.Goofy == true, peerJoints[peer])
			else
				peerJoints[peer] = SkiController.UpdateAnimation(pChar, dt, pCtx, peerJoints[peer])
			end
		end
	end
end)

-- =============================================================================
-- CAMERA, SNOW/AUDIO FX, ZONES & 15 Hz MULTIPLAYER SYNC (RenderStepped)
-- =============================================================================
RunService.RenderStepped:Connect(function(dt: number)
	dt = math.min(dt, 0.05)
	CameraController.Update(dt, rootPart, velocity, headingYaw, carveAngle, trickState.RideState, profile.Discipline or "Ski")

	local alt = if rootPart then rootPart.Position.Y else 30
	EffectsController.Update(dt, character, velocity.Magnitude, carveAngle, trickState.RideState, currentSurface, alt)

	if rootPart and not menuOpen then
		local pos = rootPart.Position
		local zone = WorldConfig.GetZoneAtPosition(pos)
		if zone and zone.Id ~= lastZoneId then
			lastZoneId = zone.Id
			localPlayer:SetAttribute("CurrentZone", zone.Name)
			localPlayer:SetAttribute("CurrentZoneId", zone.Id)
			zoneDiscoveredRE:FireServer(zone.Id)
		end

		for _, gate in ipairs(CollectionService:GetTagged("SlalomGate")) do
			if gate:IsA("BasePart") or gate:IsA("Model") then
				local gPos = if gate:IsA("Model") then gate:GetPivot().Position else gate.Position
				if (Vector3.new(pos.X, 0, pos.Z) - Vector3.new(gPos.X, 0, gPos.Z)).Magnitude < 13 and math.abs(pos.Y - gPos.Y) < 14 then
					local idx = gate:GetAttribute("GateIndex")
					if type(idx) == "number" and idx ~= lastSlalomGate then
						lastSlalomGate = idx
						slalomGateRE:FireServer(idx, math.round(velocity.Magnitude * PhysicsConfig.Global.SpeedToKmh))
					end
				end
			end
		end

		syncTimer += dt
		if syncTimer >= 0.066 then
			syncTimer = 0
			syncRiderRE:FireServer({
				Discipline = profile.Discipline,
				Goofy = profile.Goofy,
				State = trickState.RideState,
				Lean = math.round(carveAngle * 100) / 100,
				Speed = math.round(velocity.Magnitude),
				Grab = trickState.CurrentGrab,
				Tuck = InputController.Sample().Tuck,
			})
		end
	end
end)
