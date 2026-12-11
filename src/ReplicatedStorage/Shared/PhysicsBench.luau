--!strict
-- PhysicsBench: Deterministic 60 Hz automated physics benchmark & assertion suite (Client)
-- Measures live 3D rig state: position, speed, vY, RideState, 6 ski-sole probes (3/ski),
-- ski-terrain pitch/edge angles, 3D limb knee flexion, ski-terrain penetration & float, and hand-to-ski grab reach.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")

local PhysicsBench = {}

export type TimelineAction = {
	t0: number?,
	t1: number?,
	onAir: boolean?,
	airT0: number?,
	airT1: number?,
	steer: number?,
	throttle: number?,
	tuck: boolean?,
	jump: boolean?,
	grab: string?,
}

export type ScenarioDef = {
	Id: string,
	Name: string,
	Category: string, -- "Slope" | "Carve" | "Bumps" | "Kicker" | "KickerM70" | "LandingGood" | "LandingCrash" | "Rail" | "TrickGrab"
	Duration: number,
	StartPos: Vector3,
	LookAt: Vector3,
	ExactY: boolean?,
	InitialSpeed: number?,
	EntryZ: number?,
	ExitZ: number?,
	LipZ: number?,
	TargetRotationDeg: number?,
	RotationAxis: string?, -- "Yaw" | "Pitch"
	ExpectWipeout: boolean?,
	Actions: { TimelineAction },
}

export type FrameSample = {
	t: number,
	dt: number,
	pos: Vector3,
	speed: number,
	horizSpeed: number,
	kinSpeed: number,
	vY: number,
	rideState: string,
	throttle: number,
	steer: number,
	activeProbes: number,
	skiPitchErrDeg: number,
	skiEdgeDeg: number,
	leftKneeDeg: number,
	rightKneeDeg: number,
	penetration: number,
	skiFloat: number,
	handToSkiDist: number,
	onKicker: boolean,
	dYawDeg: number,
	dPitchDeg: number,
	dRollDeg: number,
}

local PROBE_Z_OFFSETS = { -2.35, 0.0, 2.35 } -- Tip, Waist/Binding, Tail along 5.4-stud ski deck

local function getInputController(): any
	local localPlayer = Players.LocalPlayer
	local ps = localPlayer:WaitForChild("PlayerScripts")
	local controllers = ps:WaitForChild("Controllers")
	return require(controllers:WaitForChild("InputController"))
end

local function pointToPartDistance(worldPt: Vector3, part: BasePart): number
	local localPt = part.CFrame:PointToObjectSpace(worldPt)
	local half = part.Size * 0.5
	local clamped = Vector3.new(
		math.clamp(localPt.X, -half.X, half.X),
		math.clamp(localPt.Y, -half.Y, half.Y),
		math.clamp(localPt.Z, -half.Z, half.Z)
	)
	return (localPt - clamped).Magnitude
end

local function measureKneeFlexDeg(char: Model, side: string): number
	local upper = char:FindFirstChild(side .. "UpperLeg")
	local lower = char:FindFirstChild(side .. "LowerLeg")
	if upper and lower and upper:IsA("BasePart") and lower:IsA("BasePart") then
		local dot = math.clamp(upper.CFrame.UpVector:Dot(lower.CFrame.UpVector), -1, 1)
		return math.deg(math.acos(dot))
	end
	return 0
end

local function isKickerInstance(inst: Instance?): boolean
	if not inst then return false end
	if inst:GetAttribute("SurfaceType") == "Kicker" then return true end
	if CollectionService:HasTag(inst, "Kicker") then return true end
	if inst.Parent and (inst.Parent:GetAttribute("SurfaceType") == "Kicker" or CollectionService:HasTag(inst.Parent, "Kicker")) then
		return true
	end
	return false
end

local function measureSkiProbes(char: Model, rayParams: RaycastParams): (number, number, number, number, number, boolean)
	local gear = char:FindFirstChild("FreerideGear")
	if not gear then
		return 0, 0, 99, 0, 0, false
	end

	local activeProbes = 0
	local maxPen = 0
	local maxSkiMinFloat = 0
	local pitchErrSum = 0
	local edgeDegSum = 0
	local skiHitsCount = 0
	local onKicker = false

	for _, sideTag in ipairs({ "Ski_L", "Ski_R" }) do
		local skiModel = gear:FindFirstChild(sideTag)
		local deck = skiModel and skiModel:FindFirstChild("Deck")
		if deck and deck:IsA("BasePart") then
			local skiMinClearance = 99
			local skiNormalSum = Vector3.zero
			local probeHitsOnSki = 0

			for _, zOff in ipairs(PROBE_Z_OFFSETS) do
				local solePt = (deck.CFrame * CFrame.new(0, -0.045, zOff)).Position
				local hit = Workspace:Raycast(solePt + Vector3.new(0, 3.0, 0), Vector3.new(0, -9.0, 0), rayParams)
				if hit and hit.Normal.Y > 0.35 then
					local clearance = (solePt - hit.Position):Dot(hit.Normal)
					if clearance >= -0.40 and clearance <= 0.48 then
						activeProbes += 1
					end
					if clearance < 0 then
						maxPen = math.max(maxPen, -clearance)
						skiMinClearance = 0
					else
						skiMinClearance = math.min(skiMinClearance, clearance)
					end
					skiNormalSum += hit.Normal
					probeHitsOnSki += 1
					if isKickerInstance(hit.Instance) then
						onKicker = true
					end
				end
			end

			if probeHitsOnSki > 0 then
				maxSkiMinFloat = math.max(maxSkiMinFloat, skiMinClearance)
				local avgNormal = skiNormalSum.Unit
				local skiFwd = deck.CFrame.LookVector
				local skiUp = deck.CFrame.UpVector
				local pitchErr = math.abs(math.deg(math.asin(math.clamp(skiFwd:Dot(avgNormal), -1, 1))))
				-- Edge roll angle: component of normal perpendicular to skiFwd vs skiUp
				local nLat = (avgNormal - skiFwd * avgNormal:Dot(skiFwd))
				local edgeDeg = 0
				if nLat.Magnitude > 0.01 then
					edgeDeg = math.deg(math.acos(math.clamp(skiUp:Dot(nLat.Unit), -1, 1)))
				end
				pitchErrSum += pitchErr
				edgeDegSum += edgeDeg
				skiHitsCount += 1
			else
				maxSkiMinFloat = math.max(maxSkiMinFloat, 9.9)
			end
		end
	end

	local avgPitchErr = if skiHitsCount > 0 then pitchErrSum / skiHitsCount else 0
	local avgEdgeDeg = if skiHitsCount > 0 then edgeDegSum / skiHitsCount else 0
	return activeProbes, maxPen, maxSkiMinFloat, avgPitchErr, avgEdgeDeg, onKicker
end

local function measureHandToSkiDistance(char: Model): number
	local gear = char:FindFirstChild("FreerideGear")
	if not gear then return 99 end
	local lHand = char:FindFirstChild("LeftHand")
	local rHand = char:FindFirstChild("RightHand")
	local hands = {}
	if lHand and lHand:IsA("BasePart") then table.insert(hands, lHand.Position) end
	if rHand and rHand:IsA("BasePart") then table.insert(hands, rHand.Position) end
	if #hands == 0 then return 99 end

	local minDist = 99
	for _, sideTag in ipairs({ "Ski_L", "Ski_R" }) do
		local skiModel = gear:FindFirstChild(sideTag)
		if skiModel then
			for _, partName in ipairs({ "Deck", "Binding", "FrontTip", "RearTip" }) do
				local p = skiModel:FindFirstChild(partName)
				if p and p:IsA("BasePart") then
					for _, hPos in ipairs(hands) do
						local d = pointToPartDistance(hPos, p)
						if d < minDist then
							minDist = d
						end
					end
				end
			end
		end
	end
	return minDist
end

local function setBenchInputs(lp: Player, steer: number, throttle: number, tuck: boolean, jump: boolean, grab: string?)
	lp:SetAttribute("BenchActive", true)
	lp:SetAttribute("BenchSteer", steer)
	lp:SetAttribute("BenchThrottle", throttle)
	lp:SetAttribute("BenchTuck", tuck)
	lp:SetAttribute("BenchJump", jump)
	lp:SetAttribute("BenchGrab", grab or "")
end

local function resetVirtualInputs(lp: Player)
	lp:SetAttribute("BenchSteer", 0)
	lp:SetAttribute("BenchThrottle", 0)
	lp:SetAttribute("BenchTuck", false)
	lp:SetAttribute("BenchJump", false)
	lp:SetAttribute("BenchGrab", "")
	lp:SetAttribute("BenchActive", false)
end

function PhysicsBench.EvaluateAssertions(scenario: ScenarioDef, samples: { FrameSample })
	local assertions: { { Name: string, Passed: boolean, Detail: string } } = {}
	local function addAssert(name: string, passed: boolean, detail: string)
		table.insert(assertions, { Name = name, Passed = passed, Detail = detail })
	end

	-- 1. Sudden speed drop (>25% in <0.2s outside braking/landing)
	local maxDropPct = 0
	local worstDropT = 0
	local lastLandingT = -10
	local wipeoutCount = 0
	local recoveredAfterWipeout = false
	local prevState = "Grounded"

	for i, s in ipairs(samples) do
		if prevState == "Airborne" and s.rideState == "Grounded" then
			lastLandingT = s.t
		end
		if s.rideState == "Wipeout" and prevState ~= "Wipeout" then
			wipeoutCount += 1
		end
		if wipeoutCount > 0 and s.rideState == "Grounded" and prevState == "Wipeout" then
			recoveredAfterWipeout = true
		end
		prevState = s.rideState

		if s.t > 0.45 and s.rideState == "Grounded" and s.throttle >= -0.2 and (s.t - lastLandingT) > 0.35 then
			-- Look back ~0.2s
			for j = i - 1, 1, -1 do
				local prev = samples[j]
				local win = s.t - prev.t
				if win > 0.21 then
					break
				end
				if prev.rideState ~= "Grounded" or prev.throttle < -0.2 or (prev.t - lastLandingT) <= 0.35 then
					break
				end
				if win >= 0.05 and prev.speed >= 16 then
					local drop = (prev.speed - s.speed) / prev.speed
					if drop > maxDropPct then
						maxDropPct = drop
						worstDropT = s.t
					end
				end
			end
		end
	end

	if not scenario.ExpectWipeout then
		addAssert(
			"NoSpeedDrop25Pct",
			maxDropPct <= 0.25 and wipeoutCount == 0,
			string.format("maxDrop=%.1f%% @t=%.2fs, wipeouts=%d", maxDropPct * 100, worstDropT, wipeoutCount)
		)
	end

	-- 2. Ski-terrain penetration (<0.30 stud) & float (<0.50 stud) while Grounded
	local maxPen = 0
	local maxFloat = 0
	local maxPitchErr = 0
	local avgLeftKnee = 0
	local avgRightKnee = 0
	local groundedCount = 0

	for i, s in ipairs(samples) do
		local nextState = if samples[i + 4] then samples[i + 4].rideState else s.rideState
		local prev4State = if samples[i - 4] then samples[i - 4].rideState else s.rideState
		if s.t > 0.30 and s.rideState == "Grounded" and nextState == "Grounded" and prev4State == "Grounded" then
			groundedCount += 1
			if s.penetration > maxPen then maxPen = s.penetration end
			if s.skiFloat < 9.0 and s.skiFloat > maxFloat then maxFloat = s.skiFloat end
			if s.skiPitchErrDeg > maxPitchErr then maxPitchErr = s.skiPitchErrDeg end
			avgLeftKnee += s.leftKneeDeg
			avgRightKnee += s.rightKneeDeg
		end
	end
	if groundedCount > 0 then
		avgLeftKnee /= groundedCount
		avgRightKnee /= groundedCount
	end

	if scenario.Category ~= "Rail" and not scenario.ExpectWipeout then
		addAssert(
			"SkiPenetrationLt0.3",
			maxPen < 0.30,
			string.format("maxPen=%.3f stud (limit 0.30)", maxPen)
		)
		addAssert(
			"SkiFloatLt0.5",
			maxFloat < 0.50 and groundedCount > 10,
			string.format("maxFloat=%.3f stud (limit 0.50), n=%d", maxFloat, groundedCount)
		)
	end

	-- Category-specific assertions
	local maxSpeed = 0
	for _, s in ipairs(samples) do
		if s.speed > maxSpeed then maxSpeed = s.speed end
	end

	if scenario.Category == "Slope" then
		addAssert(
			"NaturalSlopeMotion",
			maxSpeed > 25 and avgLeftKnee > 25,
			string.format("maxSpeed=%.1f st/s, avgKneeL=%.1f°", maxSpeed, avgLeftKnee)
		)
	elseif scenario.Category == "Carve" then
		local maxEdge = 0
		local signChanges = 0
		local lastSign = 0
		local maxKneeDiff = 0
		for _, s in ipairs(samples) do
			if s.rideState == "Grounded" then
				maxEdge = math.max(maxEdge, s.skiEdgeDeg)
				maxKneeDiff = math.max(maxKneeDiff, math.abs(s.leftKneeDeg - s.rightKneeDeg))
				if math.abs(s.steer) > 0.5 then
					local sg = math.sign(s.steer)
					if lastSign ~= 0 and sg ~= lastSign then
						signChanges += 1
					end
					lastSign = sg
				end
			end
		end
		addAssert(
			"CarvingEdgeAndAsymmetry",
			maxEdge >= 12 and maxKneeDiff >= 8 and signChanges >= 5,
			string.format("maxEdge=%.1f°, kneeDiff=%.1f°, turns=%d", maxEdge, maxKneeDiff, signChanges + 1)
		)
	elseif scenario.Category == "Bumps" then
		local entrySpeed: number? = nil
		local exitSpeed: number? = nil
		local entryZ = scenario.EntryZ or -320
		local exitZ = scenario.ExitZ or -50
		for _, s in ipairs(samples) do
			if not entrySpeed and s.pos.Z >= entryZ then
				entrySpeed = s.speed
			end
			if entrySpeed and not exitSpeed and s.pos.Z >= exitZ then
				exitSpeed = s.speed
			end
		end
		local ratio = if (entrySpeed and exitSpeed and entrySpeed > 1) then (exitSpeed / entrySpeed) else 0
		addAssert(
			"BumpsSpeedRetained85Pct",
			entrySpeed ~= nil and exitSpeed ~= nil and ratio >= 0.85,
			string.format("entry=%.1f -> exit=%.1f st/s (%.1f%%)", entrySpeed or 0, exitSpeed or 0, ratio * 100)
		)
	elseif scenario.Category == "Kicker" or scenario.Category == "KickerM70" or scenario.Category == "LandingGood" or scenario.Category == "TrickGrab" then
		-- Find primary airborne flight segment
		local bestAirStart = 0
		local bestAirEnd = 0
		local bestAirDur = 0
		local curStart: number? = nil
		for i, s in ipairs(samples) do
			if s.rideState == "Airborne" then
				if not curStart then curStart = i end
			else
				if curStart then
					local dur = samples[i - 1].t - samples[curStart].t
					if dur > bestAirDur then
						bestAirDur = dur
						bestAirStart = curStart
						bestAirEnd = i - 1
					end
					curStart = nil
				end
			end
		end
		if curStart then
			local dur = samples[#samples].t - samples[curStart].t
			if dur > bestAirDur then
				bestAirDur = dur
				bestAirStart = curStart
				bestAirEnd = #samples
			end
		end

		local airTime = bestAirDur
		local takeoffY = if bestAirStart > 0 then samples[bestAirStart].pos.Y else 0
		local takeoffSpeed = if bestAirStart > 1 then samples[bestAirStart - 1].speed else 0
		local maxHeight = 0
		local minGrabDist = 99
		local accumYaw = 0
		local accumPitch = 0

		if bestAirStart > 0 then
			for i = bestAirStart, bestAirEnd do
				local s = samples[i]
				maxHeight = math.max(maxHeight, s.pos.Y - takeoffY)
				minGrabDist = math.min(minGrabDist, s.handToSkiDist)
				if i > bestAirStart then
					accumYaw += s.dYawDeg
					accumPitch += s.dPitchDeg
				end
			end
		end

		-- Check premature bounce/loss of contact on kicker ramp before lip
		local prematureAir = 0
		local lipZ = scenario.LipZ
		if lipZ and bestAirStart > 1 then
			for i = 2, bestAirStart - 1 do
				if samples[i].onKicker and samples[i].pos.Z < (lipZ - 3.0) and samples[i].rideState == "Airborne" then
					prematureAir += 1
				end
			end
		end

		-- Check landing speed retention (post-landing Grounded speed vs pre-landing Airborne speed)
		local preLandSpeed = if bestAirEnd > 0 then samples[bestAirEnd].speed else 0
		local postLandIdx = math.min(#samples, bestAirEnd + 3)
		local postLandSpeed = if bestAirEnd > 0 and bestAirEnd < #samples then samples[postLandIdx].speed else 0
		local postLandState = if bestAirEnd > 0 and bestAirEnd < #samples then samples[postLandIdx].rideState else "Airborne"
		local landRetention = if preLandSpeed > 1 then (postLandSpeed / preLandSpeed) else 0

		if scenario.Category == "KickerM70" then
			addAssert(
				"KickerM70_Flight1.0_1.6s",
				airTime >= 1.0 and airTime <= 1.6,
				string.format("airTime=%.2fs (target 1.0-1.6s), vTakeoff=%.1f st/s", airTime, takeoffSpeed)
			)
			addAssert(
				"KickerM70_Height6_12",
				maxHeight >= 6.0 and maxHeight <= 12.0,
				string.format("maxHeight=%.2f st (target 6-12 st)", maxHeight)
			)
			addAssert(
				"KickerM70_CleanRampToLip",
				prematureAir == 0 and bestAirStart > 0,
				string.format("prematureAirFrames=%d", prematureAir)
			)
		elseif scenario.Category == "Kicker" then
			addAssert(
				"KickerCleanFlight",
				airTime >= 0.45 and maxHeight >= 2.0 and prematureAir == 0,
				string.format("air=%.2fs, h=%.1f st, v=%.1f st/s, prem=%d", airTime, maxHeight, takeoffSpeed, prematureAir)
			)
		end

		addAssert(
			"LandingSpeedRetained85Pct",
			postLandState == "Grounded" and landRetention >= 0.85,
			string.format("pre=%.1f -> post=%.1f st/s (%.1f%%), state=%s", preLandSpeed, postLandSpeed, landRetention * 100, postLandState)
		)

		if scenario.Category == "TrickGrab" then
			local rotTarget = scenario.TargetRotationDeg or 320
			local rotAchieved = if scenario.RotationAxis == "Pitch" then math.abs(accumPitch) else math.abs(accumYaw)
			addAssert(
				"TrickRotationCompleted",
				rotAchieved >= rotTarget,
				string.format("axis=%s rot=%.0f° (target >=%d°)", scenario.RotationAxis or "Yaw", rotAchieved, rotTarget)
			)
			addAssert(
				"GrabHandToSkiLt0.6",
				minGrabDist < 0.60,
				string.format("minHandToSki=%.3f stud (limit 0.60)", minGrabDist)
			)
		end
	elseif scenario.Category == "LandingCrash" then
		addAssert(
			"BadAngleTriggersCrashAndRecovery",
			wipeoutCount >= 1 and recoveredAfterWipeout,
			string.format("wipeouts=%d, recovered=%s", wipeoutCount, tostring(recoveredAfterWipeout))
		)
	elseif scenario.Category == "Rail" then
		local grindTime = 0
		for _, s in ipairs(samples) do
			if s.rideState == "Grinding" then
				grindTime += s.dt
			end
		end
		addAssert(
			"RailGrindExecuted",
			grindTime >= 0.35 and wipeoutCount == 0,
			string.format("grindTime=%.2fs, wipeouts=%d", grindTime, wipeoutCount)
		)
	end

	local allPassed = true
	for _, a in ipairs(assertions) do
		if not a.Passed then
			allPassed = false
			break
		end
	end

	return allPassed, assertions, {
		MaxSpeed = maxSpeed,
		MaxDropPct = maxDropPct * 100,
		MaxPenetration = maxPen,
		MaxFloat = maxFloat,
		MaxSkiPitchErrDeg = maxPitchErr,
		AvgKneeLeftDeg = avgLeftKnee,
		AvgKneeRightDeg = avgRightKnee,
		Wipeouts = wipeoutCount,
	}
end

function PhysicsBench.RunScenario(scenario: ScenarioDef)
	local localPlayer = Players.LocalPlayer
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local benchRF = remotes:WaitForChild("BenchControl") :: RemoteFunction
	local benchHook = ReplicatedStorage:FindFirstChild("BenchSetState") :: BindableEvent?

	localPlayer:SetAttribute("MenuOpen", false)
	localPlayer:SetAttribute("UIModalOpen", false)
	setBenchInputs(localPlayer, 0, 0, false, false, nil)

	-- Wait safely if character is mid-respawn
	local char = localPlayer.Character
	if not char or not char.Parent or not char:FindFirstChild("HumanoidRootPart") then
		char = localPlayer.CharacterAdded:Wait()
	end
	local hrp = char:WaitForChild("HumanoidRootPart", 5) :: BasePart

	benchRF:InvokeServer("Teleport", {
		Pos = scenario.StartPos,
		LookAt = scenario.LookAt,
		ExactY = scenario.ExactY == true,
	})
	task.wait(0.20)

	if scenario.InitialSpeed and scenario.InitialSpeed > 0 and benchHook then
		local dir = (scenario.LookAt - hrp.Position)
		local horizDir = Vector3.new(dir.X, 0, dir.Z)
		if horizDir.Magnitude > 0.01 then
			benchHook:Fire("SetSpeed", horizDir.Unit * scenario.InitialSpeed)
		end
	end

	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.FilterDescendantsInstances = { char }
	rayParams.IgnoreWater = true

	local samples: { FrameSample } = {}
	local elapsed = 0
	local airElapsed = 0
	local prevPos = hrp.Position
	local prevRot = hrp.CFrame.Rotation

	while elapsed < scenario.Duration do
		local dt = RunService.PostSimulation:Wait()
		elapsed += dt

		local rideState = tostring(localPlayer:GetAttribute("RideState") or "Grounded")
		if rideState == "Airborne" then
			airElapsed += dt
		else
			airElapsed = 0
		end

		local steer = 0
		local throttle = 0
		local tuck = false
		local jump = false
		local grab: string? = nil

		for _, act in ipairs(scenario.Actions) do
			local active = false
			if act.onAir then
				if elapsed > 0.85 and rideState == "Airborne" and airElapsed >= (act.airT0 or 0) and airElapsed <= (act.airT1 or 99) then
					active = true
				end
			else
				if elapsed >= (act.t0 or 0) and elapsed <= (act.t1 or scenario.Duration) then
					active = true
				end
			end
			if active then
				if act.steer ~= nil then steer = act.steer end
				if act.throttle ~= nil then throttle = act.throttle end
				if act.tuck ~= nil then tuck = act.tuck end
				if act.jump ~= nil then jump = act.jump end
				if act.grab ~= nil then grab = act.grab end
			end
		end

		setBenchInputs(localPlayer, steer, throttle, tuck, jump, grab)

		if not hrp.Parent then
			break
		end
		local pos = hrp.Position
		local vel = hrp.AssemblyLinearVelocity
		local kinVel = (pos - prevPos) / math.max(dt, 1 / 240)
		prevPos = pos

		local activeProbes, pen, floatVal, pitchErr, edgeDeg, onKicker = measureSkiProbes(char, rayParams)
		local lKnee = measureKneeFlexDeg(char, "Left")
		local rKnee = measureKneeFlexDeg(char, "Right")
		local handDist = if rideState == "Airborne" then measureHandToSkiDistance(char) else 99
		local curRot = hrp.CFrame.Rotation
		local deltaCf = prevRot:Inverse() * curRot
		prevRot = curRot
		local dpRad, dyRad, drRad = deltaCf:ToEulerAnglesYXZ()

		table.insert(samples, {
			t = elapsed,
			dt = dt,
			pos = pos,
			speed = vel.Magnitude,
			horizSpeed = Vector3.new(vel.X, 0, vel.Z).Magnitude,
			kinSpeed = kinVel.Magnitude,
			vY = vel.Y,
			rideState = rideState,
			throttle = throttle,
			steer = steer,
			activeProbes = activeProbes,
			skiPitchErrDeg = pitchErr,
			skiEdgeDeg = edgeDeg,
			leftKneeDeg = lKnee,
			rightKneeDeg = rKnee,
			penetration = pen,
			skiFloat = floatVal,
			handToSkiDist = handDist,
			onKicker = onKicker,
			dYawDeg = math.deg(dyRad),
			dPitchDeg = math.deg(dpRad),
			dRollDeg = math.deg(drRad),
		})
	end

	resetVirtualInputs(localPlayer)
	if benchHook then
		benchHook:Fire("SetSpeed", Vector3.zero)
	end
	local passed, assertions, summary = PhysicsBench.EvaluateAssertions(scenario, samples)
	return {
		Id = scenario.Id,
		Name = scenario.Name,
		Category = scenario.Category,
		Passed = passed,
		Assertions = assertions,
		Summary = summary,
		SampleCount = #samples,
	}
end

function PhysicsBench.GetBaselineSuite(): { ScenarioDef }
	return {
		{
			Id = "slope_gentle",
			Name = "Pente douce 10 s",
			Category = "Slope",
			Duration = 10.0,
			StartPos = Vector3.new(480, 90, 390),
			LookAt = Vector3.new(480, 20, 680),
			Actions = { { t0 = 0, t1 = 1.0, throttle = 1 } },
		},
		{
			Id = "slope_steep",
			Name = "Pente raide 10 s",
			Category = "Slope",
			Duration = 10.0,
			StartPos = Vector3.new(480, 360, -450),
			LookAt = Vector3.new(480, 50, 500),
			Actions = {},
		},
		{
			Id = "carve_6turns",
			Name = "6 virages alternés",
			Category = "Carve",
			Duration = 9.0,
			StartPos = Vector3.new(480, 340, -400),
			LookAt = Vector3.new(480, 80, 400),
			Actions = {
				{ t0 = 0.0, t1 = 1.2, throttle = 1 },
				{ t0 = 1.2, t1 = 2.4, steer = -0.85 },
				{ t0 = 2.4, t1 = 3.6, steer = 0.85 },
				{ t0 = 3.6, t1 = 4.8, steer = -0.85 },
				{ t0 = 4.8, t1 = 6.0, steer = 0.85 },
				{ t0 = 6.0, t1 = 7.2, steer = -0.85 },
				{ t0 = 7.2, t1 = 8.4, steer = 0.85 },
			},
		},
		{
			Id = "bumps_low",
			Name = "10 bosses (vitesse basse)",
			Category = "Bumps",
			Duration = 8.0,
			StartPos = Vector3.new(232, 330, -370),
			LookAt = Vector3.new(232, 160, 50),
			EntryZ = -335,
			ExitZ = -45,
			Actions = { { t0 = 0, t1 = 0.8, throttle = 1 } },
		},
		{
			Id = "bumps_med",
			Name = "10 bosses (vitesse moyenne)",
			Category = "Bumps",
			Duration = 7.0,
			StartPos = Vector3.new(232, 355, -430),
			LookAt = Vector3.new(232, 160, 50),
			EntryZ = -335,
			ExitZ = -45,
			Actions = { { t0 = 0, t1 = 1.2, throttle = 1, tuck = true } },
		},
		{
			Id = "bumps_high",
			Name = "10 bosses (vitesse haute)",
			Category = "Bumps",
			Duration = 6.5,
			StartPos = Vector3.new(232, 380, -490),
			LookAt = Vector3.new(232, 160, 50),
			EntryZ = -335,
			ExitZ = -45,
			Actions = { { t0 = 0, t1 = 1.8, throttle = 1, tuck = true } },
		},
		{
			Id = "kicker_s_med",
			Name = "Kicker S (approche standard)",
			Category = "Kicker",
			Duration = 4.8,
			StartPos = Vector3.new(105, 350, -445),
			LookAt = Vector3.new(105, 220, -150),
			LipZ = -312,
			Actions = { { t0 = 0, t1 = 1.6, throttle = 1 } },
		},
		{
			Id = "kicker_m_low",
			Name = "Kicker M (vitesse basse)",
			Category = "Kicker",
			Duration = 4.8,
			StartPos = Vector3.new(112, 280, -245),
			LookAt = Vector3.new(112, 180, 20),
			LipZ = -155,
			Actions = { { t0 = 0, t1 = 0.8, throttle = 1 } },
		},
		{
			Id = "kicker_m_70",
			Name = "Kicker M à ~70 studs/s",
			Category = "KickerM70",
			Duration = 5.2,
			StartPos = Vector3.new(112, 298, -288),
			LookAt = Vector3.new(112, 180, 40),
			InitialSpeed = 70,
			LipZ = -155,
			Actions = { { t0 = 0, t1 = 1.5, throttle = 1, tuck = true } },
		},
		{
			Id = "kicker_m_high",
			Name = "Kicker M (vitesse haute)",
			Category = "Kicker",
			Duration = 5.2,
			StartPos = Vector3.new(112, 315, -335),
			LookAt = Vector3.new(112, 180, 60),
			LipZ = -155,
			Actions = { { t0 = 0, t1 = 2.0, throttle = 1, tuck = true } },
		},
		{
			Id = "kicker_l_high",
			Name = "Kicker L / ProBigAir",
			Category = "Kicker",
			Duration = 6.0,
			StartPos = Vector3.new(175, 210, -25),
			LookAt = Vector3.new(175, 90, 400),
			LipZ = 178,
			Actions = { { t0 = 0, t1 = 2.4, throttle = 1, tuck = true } },
		},
		{
			Id = "landing_crash",
			Name = "Réception hors-seuil (chute + relevage)",
			Category = "LandingCrash",
			Duration = 6.5,
			StartPos = Vector3.new(175, 210, -25),
			LookAt = Vector3.new(175, 90, 400),
			ExpectWipeout = true,
			Actions = {
				{ t0 = 0, t1 = 2.3, throttle = 1, tuck = true },
				{ onAir = true, airT0 = 0.05, airT1 = 5.0, throttle = -1, steer = 1 },
			},
		},
		{
			Id = "rail_box",
			Name = "Rail / EntryBox grind",
			Category = "Rail",
			Duration = 4.5,
			StartPos = Vector3.new(0, 355, -455),
			LookAt = Vector3.new(0, 290, -260),
			Actions = { { t0 = 0, t1 = 1.5, throttle = 1 } },
		},
		{
			Id = "trick_360_grab",
			Name = "360 + Mute Grab",
			Category = "TrickGrab",
			Duration = 5.8,
			StartPos = Vector3.new(175, 210, -25),
			LookAt = Vector3.new(175, 90, 400),
			TargetRotationDeg = 310,
			RotationAxis = "Yaw",
			Actions = {
				{ t0 = 0, t1 = 2.4, throttle = 1, tuck = true },
				{ onAir = true, airT0 = 0.02, airT1 = 0.85, steer = -1, grab = "Q" },
			},
		},
		{
			Id = "trick_720_grab",
			Name = "720 + Indy Grab",
			Category = "TrickGrab",
			Duration = 6.0,
			StartPos = Vector3.new(175, 222, -65),
			LookAt = Vector3.new(175, 90, 400),
			TargetRotationDeg = 640,
			RotationAxis = "Yaw",
			Actions = {
				{ t0 = 0, t1 = 2.6, throttle = 1, tuck = true },
				{ onAir = true, airT0 = 0.02, airT1 = 1.35, steer = 1, tuck = true, grab = "F" },
			},
		},
		{
			Id = "trick_backflip_grab",
			Name = "Backflip + Melon Grab",
			Category = "TrickGrab",
			Duration = 5.8,
			StartPos = Vector3.new(175, 210, -25),
			LookAt = Vector3.new(175, 90, 400),
			TargetRotationDeg = 310,
			RotationAxis = "Pitch",
			Actions = {
				{ t0 = 0, t1 = 2.3, throttle = 1, tuck = true },
				{ onAir = true, airT0 = 0.02, airT1 = 0.92, throttle = -1, grab = "E" },
			},
		},
	}
end

function PhysicsBench.GetTestTrackSuite(): { ScenarioDef }
	return {
		{
			Id = "tt_slope_gentle",
			Name = "Pente douce 10 s (10.5°)",
			Category = "Slope",
			Duration = 10.0,
			StartPos = Vector3.new(1410, 325, -305),
			LookAt = Vector3.new(1410, 160, 580),
			Actions = {},
		},
		{
			Id = "tt_slope_steep",
			Name = "Pente raide 10 s (24°)",
			Category = "Slope",
			Duration = 10.0,
			StartPos = Vector3.new(1510, 482, -345),
			LookAt = Vector3.new(1510, 100, 1050),
			Actions = {},
		},
		{
			Id = "tt_carve_6turns",
			Name = "6 virages alternés (couloir 92 st)",
			Category = "Carve",
			Duration = 6.2,
			StartPos = Vector3.new(1510, 482, -345),
			LookAt = Vector3.new(1510, 100, 1050),
			InitialSpeed = 35,
			Actions = {
				{ t0 = 0.50, t1 = 0.86, steer = -0.68 },
				{ t0 = 0.86, t1 = 1.58, steer = 0.68 },
				{ t0 = 1.58, t1 = 2.30, steer = -0.68 },
				{ t0 = 2.30, t1 = 3.02, steer = 0.68 },
				{ t0 = 3.02, t1 = 3.74, steer = -0.68 },
				{ t0 = 3.74, t1 = 4.46, steer = 0.68 },
				{ t0 = 4.46, t1 = 4.82, steer = -0.68 },
			},
		},
		{
			Id = "tt_bumps_low",
			Name = "10 bosses (vitesse basse)",
			Category = "Bumps",
			Duration = 8.2,
			StartPos = Vector3.new(1620, 325, -185),
			LookAt = Vector3.new(1620, 200, 500),
			EntryZ = -118,
			ExitZ = 198,
			Actions = {},
		},
		{
			Id = "tt_bumps_med",
			Name = "10 bosses (vitesse moyenne)",
			Category = "Bumps",
			Duration = 7.4,
			StartPos = Vector3.new(1620, 336, -230),
			LookAt = Vector3.new(1620, 200, 500),
			InitialSpeed = 38,
			EntryZ = -118,
			ExitZ = 198,
			Actions = { { t0 = 0, t1 = 1.4, tuck = true } },
		},
		{
			Id = "tt_bumps_high",
			Name = "10 bosses (vitesse haute)",
			Category = "Bumps",
			Duration = 7.0,
			StartPos = Vector3.new(1620, 345, -265),
			LookAt = Vector3.new(1620, 200, 500),
			InitialSpeed = 58,
			EntryZ = -118,
			ExitZ = 198,
			Actions = { { t0 = 0, t1 = 1.8, tuck = true } },
		},
		{
			Id = "tt_kicker_s",
			Name = "Kicker S (approche 55 st/s)",
			Category = "Kicker",
			Duration = 4.8,
			StartPos = Vector3.new(1705, 332, -210),
			LookAt = Vector3.new(1705, 220, 380),
			LipZ = -50,
			Actions = { { t0 = 0, t1 = 1.4, tuck = true } },
		},
		{
			Id = "tt_kicker_m_low",
			Name = "Kicker M (vitesse basse ~56 st/s)",
			Category = "Kicker",
			Duration = 5.2,
			StartPos = Vector3.new(1785, 344, -222),
			LookAt = Vector3.new(1785, 200, 480),
			InitialSpeed = 30,
			LipZ = -40,
			Actions = { { t0 = 0, t1 = 1.6, tuck = true } },
		},
		{
			Id = "tt_kicker_m_70",
			Name = "Kicker M à 70 studs/s",
			Category = "KickerM70",
			Duration = 5.8,
			StartPos = Vector3.new(1785, 362, -296),
			LookAt = Vector3.new(1785, 200, 480),
			InitialSpeed = 41,
			LipZ = -40,
			Actions = { { t0 = 0, t1 = 2.2, tuck = true } },
		},
		{
			Id = "tt_kicker_m_high",
			Name = "Kicker M (vitesse haute ~80 st/s)",
			Category = "Kicker",
			Duration = 5.8,
			StartPos = Vector3.new(1785, 376, -352),
			LookAt = Vector3.new(1785, 200, 480),
			InitialSpeed = 54,
			LipZ = -40,
			Actions = { { t0 = 0, t1 = 2.2, tuck = true } },
		},
		{
			Id = "tt_kicker_l",
			Name = "Kicker L / Big Air (~90 st/s)",
			Category = "Kicker",
			Duration = 5.6,
			StartPos = Vector3.new(1875, 396, -348),
			LookAt = Vector3.new(1875, 180, 600),
			InitialSpeed = 52,
			LipZ = -24,
			Actions = { { t0 = 0, t1 = 2.4, tuck = true } },
		},
		{
			Id = "tt_landing_crash",
			Name = "Réception hors-seuil (chute ragdoll + relevage)",
			Category = "LandingCrash",
			Duration = 7.4,
			StartPos = Vector3.new(1875, 396, -348),
			LookAt = Vector3.new(1875, 180, 600),
			InitialSpeed = 52,
			ExpectWipeout = true,
			Actions = {
				{ t0 = 0, t1 = 2.3, tuck = true },
				{ onAir = true, airT0 = 0.05, airT1 = 5.0, throttle = -1, steer = 1 },
			},
		},
		{
			Id = "tt_rail_box",
			Name = "Rail / Box grind",
			Category = "Rail",
			Duration = 4.6,
			StartPos = Vector3.new(1965, 336, -245),
			LookAt = Vector3.new(1965, 230, 380),
			Actions = { { t0 = 0, t1 = 1.4, tuck = true } },
		},
		{
			Id = "tt_trick_360_grab",
			Name = "360 + Mute Grab",
			Category = "TrickGrab",
			Duration = 5.6,
			StartPos = Vector3.new(1875, 396, -348),
			LookAt = Vector3.new(1875, 180, 600),
			InitialSpeed = 52,
			TargetRotationDeg = 315,
			RotationAxis = "Yaw",
			Actions = {
				{ t0 = 0, t1 = 2.4, tuck = true },
				{ onAir = true, airT0 = 0.02, airT1 = 0.72, steer = -1, grab = "Q" },
			},
		},
		{
			Id = "tt_trick_720_grab",
			Name = "720 + Indy Grab",
			Category = "TrickGrab",
			Duration = 5.8,
			StartPos = Vector3.new(1875, 396, -348),
			LookAt = Vector3.new(1875, 180, 600),
			InitialSpeed = 56,
			TargetRotationDeg = 640,
			RotationAxis = "Yaw",
			Actions = {
				{ t0 = 0, t1 = 2.4, tuck = true },
				{ onAir = true, airT0 = 0.02, airT1 = 1.22, steer = 1, tuck = true, grab = "F" },
			},
		},
		{
			Id = "tt_trick_backflip_grab",
			Name = "Backflip + Melon Grab",
			Category = "TrickGrab",
			Duration = 5.8,
			StartPos = Vector3.new(1875, 396, -348),
			LookAt = Vector3.new(1875, 180, 600),
			InitialSpeed = 52,
			TargetRotationDeg = 315,
			RotationAxis = "Pitch",
			Actions = {
				{ t0 = 0, t1 = 2.3, tuck = true },
				{ onAir = true, airT0 = 0.02, airT1 = 0.85, throttle = -1, tuck = true, grab = "E" },
			},
		},
	}
end

function PhysicsBench.RunSuite(suite: { ScenarioDef }, indices: { number }?)
	local results = {}
	local list = indices
	if not list then
		list = {}
		for i = 1, #suite do
			table.insert(list, i)
		end
	end
	for _, idx in ipairs(list) do
		local sc = suite[idx]
		if sc then
			local res = PhysicsBench.RunScenario(sc)
			table.insert(results, res)
			task.wait(0.15)
		end
	end
	return results
end

function PhysicsBench.FormatCompactReport(results: { any }): string
	local lines = {}
	local passCount = 0
	for _, r in ipairs(results) do
		if r.Passed then passCount += 1 end
		local assertParts = {}
		for _, a in ipairs(r.Assertions) do
			table.insert(assertParts, string.format("%s=%s(%s)", a.Name, if a.Passed then "PASS" else "FAIL", a.Detail))
		end
		local s = r.Summary
		table.insert(lines, string.format(
			"[%s] %s | maxSpd=%.1f pen=%.3f flt=%.3f kneeL=%.1f° | %s",
			if r.Passed then "PASS" else "FAIL",
			r.Name,
			s.MaxSpeed,
			s.MaxPenetration,
			s.MaxFloat,
			s.AvgKneeLeftDeg,
			table.concat(assertParts, "; ")
		))
	end
	table.insert(lines, 1, string.format("SUITE: %d/%d PASSED", passCount, #results))
	return table.concat(lines, "\n")
end

return PhysicsBench
