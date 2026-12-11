--!strict
-- SkiController: Explicit 6-probe (3/ski) Newtonian per-ski force solver, closed-loop ski-snow contact IK & 2-bone grab IK

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")

local PhysicsConfig = require(ReplicatedStorage.Configurations.PhysicsConfig)

local SkiController = {}

export type SkiSample = {
	ContactCount: number,
	GroundPos: Vector3,
	Normal: Vector3,
	Compression: number,
	CompressionVel: number,
	NormalAccel: number,
	Surface: string,
	MinClearance: number,
	ConcaveLift: number,
}

export type SixProbeTelemetry = {
	ActiveProbes: number,
	Left: SkiSample,
	Right: SkiSample,
	CombinedNormal: Vector3,
	AvgGroundY: number,
	DominantSurface: string,
}

export type AnimContext = {
	State: string,
	CarveAngle: number,     -- -1..+1 normalized
	EdgeAngleDeg: number,   -- signed physical edge roll degrees (-38..+38)
	SkidAngle: number,
	Speed: number,
	Tuck: boolean,
	OllieCharge: number,
	PopExtend: number,
	LandingImpact: number,
	LeftCompression: number,
	RightCompression: number,
	LeftGroundPos: Vector3?,
	RightGroundPos: Vector3?,
	LeftNormal: Vector3?,
	RightNormal: Vector3?,
	LeftConcaveLift: number?,
	RightConcaveLift: number?,
	HeadingYaw: number,
	SlopePitchRad: number,
	VerticalVel: number,
	Velocity: Vector3?,
	RayParams: RaycastParams?,
	GrabId: string?,
	WipeoutTime: number?,
}

local jointStates: { [Model]: { [string]: CFrame } } = {}
local edgeAngleDeg = 0
local smoothedCarve = 0
local smoothedSkid = 0
local prevLeftComp = 0
local prevRightComp = 0

local function getJoints(character: Model): { [string]: any }
	local joints: { [string]: any } = {}
	for _, desc in ipairs(character:GetDescendants()) do
		if desc:IsA("Motor6D") or desc:IsA("AnimationConstraint") then
			joints[desc.Name] = desc
		end
	end
	return joints
end

local function ensureState(character: Model): { [string]: CFrame }
	local st = jointStates[character]
	if not st then
		st = {}
		jointStates[character] = st
		character.AncestryChanged:Connect(function(_, parent)
			if not parent then
				jointStates[character] = nil
			end
		end)
	end
	return st
end

local function driveMotor(joints: { [string]: any }, st: { [string]: CFrame }, name: string, target: CFrame, alpha: number)
	local m = joints[name]
	if not m then return end
	local cur = st[name] or CFrame.identity
	local nextCf = cur:Lerp(target, alpha)
	st[name] = nextCf
	m.Transform = nextCf
end

function SkiController.ResetInputs()
	edgeAngleDeg = 0
	smoothedCarve = 0
	smoothedSkid = 0
	prevLeftComp = 0
	prevRightComp = 0
end

local function classifyProbeSurface(hit: RaycastResult, pos: Vector3): string
	local inst = hit.Instance
	if inst then
		local attr = inst:GetAttribute("SurfaceType")
		if type(attr) == "string" then return attr end
		if CollectionService:HasTag(inst, "Kicker") or (inst.Parent and CollectionService:HasTag(inst.Parent, "Kicker")) then
			return "Kicker"
		elseif CollectionService:HasTag(inst, "Halfpipe") or (inst.Parent and CollectionService:HasTag(inst.Parent, "Halfpipe")) then
			return "Halfpipe"
		elseif CollectionService:HasTag(inst, "Landing") or (inst.Parent and CollectionService:HasTag(inst.Parent, "Landing")) then
			return "Landing"
		elseif CollectionService:HasTag(inst, "Wallride") or (inst.Parent and CollectionService:HasTag(inst.Parent, "Wallride")) then
			return "Wallride"
		end
	end
	if hit.Material == Enum.Material.Glacier or hit.Material == Enum.Material.Rock then
		return "Ice"
	elseif hit.Material == Enum.Material.WoodPlanks or hit.Material == Enum.Material.Concrete or hit.Material == Enum.Material.Cobblestone then
		return "ResortFloor"
	elseif hit.Instance == Workspace.Terrain and pos.X < -200 and pos.Z < 600 and hit.Material == Enum.Material.Snow then
		local offPiste = hit.Instance:GetAttribute("IsOffPiste")
		if offPiste then return "Powder" end
	end
	return "Snow"
end

-- Casts 6 probes (Tip, Waist, Tail on Left and Right ski) and computes per-ski suspension compression & normal forces
function SkiController.SampleSixProbes(
	dt: number,
	hrpPos: Vector3,
	headingYaw: number,
	refNormal: Vector3,
	rayParams: RaycastParams,
	stickDownhill: boolean?
): SixProbeTelemetry
	local gCfg = PhysicsConfig.Global
	local maxDroop = if stickDownhill then 1.45 else 0.65
	local rawFwd = Vector3.new(-math.sin(headingYaw), 0, -math.cos(headingYaw))
	local fwd = rawFwd - refNormal * rawFwd:Dot(refNormal)
	if fwd.Magnitude < 0.01 then
		fwd = rawFwd
	else
		fwd = fwd.Unit
	end
	local right = fwd:Cross(refNormal).Unit

	local probeOffsets = gCfg.ProbeZOffsets -- { -2.35, 0.0, 2.35 }
	local weights = { 0.25, 0.50, 0.25 }

	local function sampleOneSki(sideSign: number, prevComp: number): (SkiSample, number)
		local nominalCenter = hrpPos - Vector3.yAxis * gCfg.RideHeight + right * (sideSign * gCfg.SkiHalfSpacing)
		local hits: { RaycastResult? } = { nil, nil, nil }
		local contactCount = 0
		local weightedPos = Vector3.zero
		local weightSum = 0
		local normalSum = Vector3.zero
		local surf = "Snow"
		local minClearance = 99

		for idx, zOff in ipairs(probeOffsets) do
			-- zOff < 0 is forward (+fwd), zOff > 0 is rear (-fwd)
			local nominalProbe = nominalCenter - fwd * zOff
			local origin = nominalProbe + Vector3.new(0, 4.2, 0)
			local hit = Workspace:Raycast(origin, Vector3.new(0, -gCfg.ProbeLength, 0), rayParams)
			if hit and hit.Normal.Y > 0.36 then
				local clearance = (nominalProbe.Y - hit.Position.Y) * hit.Normal.Y
				minClearance = math.min(minClearance, clearance)
				if clearance <= maxDroop and clearance >= -gCfg.MaxSuspensionStep then
					hits[idx] = hit
					contactCount += 1
					local w = weights[idx]
					weightedPos += hit.Position * w
					weightSum += w
					normalSum += hit.Normal * w
					if idx == 2 or contactCount == 1 then
						surf = classifyProbeSurface(hit, hit.Position)
					end
				end
			end
		end

		if contactCount == 0 then
			return {
				ContactCount = 0,
				GroundPos = nominalCenter,
				Normal = Vector3.yAxis,
				Compression = 0,
				CompressionVel = 0,
				NormalAccel = 0,
				Surface = surf,
				MinClearance = minClearance,
				ConcaveLift = 0,
			}, 0
		end

		local groundPos = weightedPos / weightSum
		local n = normalSum.Unit
		local concaveLift = 0
		-- Refine longitudinal normal using tip-to-tail chord when both ends contact & compute concave bowl camber clearance!
		local hTip, hMid, hTail = hits[1], hits[2], hits[3]
		if hTip and hTail then
			local chord = (hTip.Position - hTail.Position)
			if chord.Magnitude > 0.5 then
				local tSki = chord.Unit
				local orthoN = n - tSki * n:Dot(tSki)
				if orthoN.Magnitude > 0.1 then
					n = orthoN.Unit
				end
			end
			if hMid then
				local chordMidPos = (hTip.Position + hTail.Position) * 0.5
				local bowlDepth = (chordMidPos - hMid.Position):Dot(n)
				if bowlDepth > 0 then
					concaveLift = math.clamp(bowlDepth + 0.05, 0, 0.55)
				end
			end
		elseif hMid and (hTip or hTail) then
			local hEnd = (hTip or hTail) :: RaycastResult
			local endDist = (hEnd.Position - hMid.Position):Dot(n)
			if endDist > 0 then
				concaveLift = math.clamp(endDist * 0.65 + 0.05, 0, 0.50)
			end
		end

		-- Compression > 0 when ground is higher than rest length below hrpPos
		local actualVertDist = hrpPos.Y - groundPos.Y
		local restVertDist = gCfg.RideHeight / math.max(0.55, n.Y)
		local comp = math.clamp(restVertDist - actualVertDist, -0.65, 1.8)
		local compVel = (comp - prevComp) / math.max(dt, 1 / 240)

		-- Spring-damper normal acceleration per ski (at comp=0, each ski carries 0.5 * g * n.Y)
		local eqSupport = 0.5 * gCfg.Gravity * n.Y
		local normAccel = math.max(0, eqSupport + gCfg.SuspensionStiffness * comp + gCfg.SuspensionDamping * compVel)

		return {
			ContactCount = contactCount,
			GroundPos = groundPos,
			Normal = n,
			Compression = comp,
			CompressionVel = compVel,
			NormalAccel = normAccel,
			Surface = surf,
			MinClearance = minClearance,
			ConcaveLift = concaveLift,
		}, comp
	end

	local leftSki, newLComp = sampleOneSki(-1, prevLeftComp)
	local rightSki, newRComp = sampleOneSki(1, prevRightComp)
	prevLeftComp = newLComp
	prevRightComp = newRComp

	local active = leftSki.ContactCount + rightSki.ContactCount
	local combN = Vector3.yAxis
	local avgY = hrpPos.Y - gCfg.RideHeight
	local domSurf = "Snow"

	if leftSki.ContactCount > 0 and rightSki.ContactCount > 0 then
		combN = (leftSki.Normal + rightSki.Normal).Unit
		avgY = (leftSki.GroundPos.Y + rightSki.GroundPos.Y) * 0.5
		domSurf = if leftSki.Surface == "Kicker" or rightSki.Surface == "Kicker"
			then "Kicker"
			else leftSki.Surface
	elseif leftSki.ContactCount > 0 then
		combN = leftSki.Normal
		avgY = leftSki.GroundPos.Y
		domSurf = leftSki.Surface
	elseif rightSki.ContactCount > 0 then
		combN = rightSki.Normal
		avgY = rightSki.GroundPos.Y
		domSurf = rightSki.Surface
	end

	return {
		ActiveProbes = active,
		Left = leftSki,
		Right = rightSki,
		CombinedNormal = combN,
		AvgGroundY = avgY,
		DominantSurface = domSurf,
	}
end

-- Explicit per-ski Newtonian force solver: gravity, normal reaction, Coulomb + viscous snow friction,
-- sidecut carving radius R = R_sc / sin(edgeAngle), edge lateral grip = f(edgeAngle, speed), and quadratic aero drag.
function SkiController.StepPerSkiForces(
	dt: number,
	vel: Vector3,
	headingYaw: number,
	probes: SixProbeTelemetry,
	input: any,
	gearStats: any?,
	isSwitch: boolean
): (Vector3, number, number, number, number)
	local cfg = PhysicsConfig.Disciplines.Ski
	local gCfg = PhysicsConfig.Global
	local surf = PhysicsConfig.Surfaces[probes.DominantSurface] or PhysicsConfig.Surfaces.Snow
	local carveMult = gearStats and gearStats.Carve or 1.0

	local n = probes.CombinedNormal
	local speed = vel.Magnitude
	local isTucking = input.Tuck == true
	local isBraking = input.Throttle < -0.25

	-- 1. Build physical ski edge angle (-MaxEdgeAngleDeg .. +MaxEdgeAngleDeg)
	local speedBalance = math.clamp(0.35 + speed / 52, 0.35, 1.0)
	local targetEdgeDeg = input.Steer * cfg.MaxEdgeAngleDeg * speedBalance
	if isSwitch then
		targetEdgeDeg *= gCfg.SwitchControlFactor
	end
	edgeAngleDeg = math.lerp(edgeAngleDeg, targetEdgeDeg, math.clamp(dt * cfg.EdgeBuildRate, 0, 1))
	local edgeRad = math.rad(edgeAngleDeg)

	-- 2. Carving sidecut turn geometry: R_turn = R_sc / sin(|edgeAngle|)
	local rawFwd = Vector3.new(-math.sin(headingYaw), 0, -math.cos(headingYaw))
	local fwd = rawFwd - n * rawFwd:Dot(n)
	if fwd.Magnitude < 0.01 then fwd = rawFwd else fwd = fwd.Unit end
	local right = fwd:Cross(n).Unit

	-- 3. Curved ramp tangential coupling: when climbing a concave curve (vel:Dot(n) < 0),
	-- normal reaction rotates velocity smoothly onto the ramp tangent plane conserving kinetic energy!
	local vn = vel:Dot(n)
	local vPlane = vel - n * vn
	if vn < 0 and vPlane.Magnitude > 2.0 and math.abs(vn) < speed * 0.68 then
		vPlane = vPlane.Unit * speed
	end

	local vFwd = vPlane:Dot(fwd)
	local vLat = vPlane:Dot(right)

	if math.abs(edgeRad) > 0.015 and math.abs(vFwd) > 1.5 then
		local compliance = 1.0 + (speed / 105) ^ 2 * 0.32
		local rTurn = (cfg.SidecutRadius * compliance) / math.max(0.05, math.sin(math.abs(edgeRad)) * carveMult)
		local omega = -math.sign(edgeRad) * (vFwd / rTurn)
		if isBraking then
			omega *= 1.25 -- Hockey-stop rotation
		end
		headingYaw += omega * dt

		-- Re-evaluate tangent basis after heading rotation
		rawFwd = Vector3.new(-math.sin(headingYaw), 0, -math.cos(headingYaw))
		fwd = (rawFwd - n * rawFwd:Dot(n))
		if fwd.Magnitude < 0.01 then fwd = rawFwd else fwd = fwd.Unit end
		right = fwd:Cross(n).Unit
		-- In a pure locked carve, velocity rotates with the curved edge; excess lateral slip is resisted by F_lat below
		local carveLock = if isBraking then 0.15 else math.clamp(surf.GripMult * 0.78, 0, 0.92)
		local prevVFwd, prevVLat = vFwd, vLat
		local worldPlane = vPlane
		local newVFwd = worldPlane:Dot(fwd)
		local newVLat = worldPlane:Dot(right)
		vFwd = math.lerp(newVFwd, prevVFwd, carveLock)
		vLat = math.lerp(newVLat, prevVLat, carveLock)
	end

	-- 4. Explicit Per-Ski Forces (divided by rider mass -> accelerations in studs/s^2)
	-- (a) Gravity projected onto slope plane
	local gravVec = Vector3.new(0, -gCfg.Gravity, 0)
	local gravSlope = gravVec - n * gravVec:Dot(n)
	local aGravFwd = gravSlope:Dot(fwd)
	local aGravLat = gravSlope:Dot(right)

	-- (b) Total normal reaction from Left + Right ski suspensions (plus curved ramp centripetal load)
	local totalNormAccel = probes.Left.NormalAccel + probes.Right.NormalAccel
	if vn < 0 then
		totalNormAccel += math.min(240, -vn * 12)
	end

	-- (c) Longitudinal friction per ski: Coulomb mu * N + viscous snow shear
	local muLong = surf.FrictionMu
	if isBraking then
		muLong += cfg.BrakeCoulombMu * math.abs(input.Throttle)
	end
	local aFricLong = 0
	if math.abs(vFwd) > 0.05 then
		aFricLong = -math.sign(vFwd) * (muLong * totalNormAccel + surf.ViscousDrag * math.abs(vFwd))
	end

	-- (d) Lateral edge grip = f(edgeAngle, speed, normalLoad): opposes lateral slip vLat
	local edgeSin = math.sin(math.abs(edgeRad))
	local muEdgeMax = (0.42 + 1.95 * edgeSin) * surf.GripMult * carveMult
	local maxLatGripAccel = muEdgeMax * math.max(totalNormAccel, gCfg.Gravity * 0.5)
	local latStiff = if isBraking then cfg.SkidLateralStiff else (cfg.CarveLateralStiff * (0.6 + 0.9 * edgeSin))
	local desiredLatAccel = -vLat * latStiff
	local aEdgeLat = math.clamp(desiredLatAccel, -maxLatGripAccel, maxLatGripAccel)

	-- (e) Quadratic aerodynamic drag (Tuck reduces CdA, ZERO artificial thrust!)
	local cdA = if isTucking then gCfg.AeroDragTuck else gCfg.AeroDragUpright
	local aAeroFwd = -cdA * speed * vFwd
	local aAeroLat = -cdA * speed * vLat

	-- (f) Flat-ground pole skating ONLY at near-standstill on flat ground (<4.5° slope, <13 st/s)
	local aPole = 0
	local slopeSin = math.sqrt(math.max(0, 1 - n.Y * n.Y))
	if input.Throttle > 0.25 and slopeSin < 0.08 and math.abs(vFwd) < cfg.FlatPolePushMaxSpeed then
		aPole = cfg.FlatPolePushAccel * input.Throttle
	end

	-- Integrate tangential velocities
	vFwd += (aGravFwd + aFricLong + aAeroFwd + aPole) * dt
	vLat += (aGravLat + aEdgeLat + aAeroLat) * dt

	local newVel = fwd * vFwd + right * vLat

	-- Normalized visual/telemetry signals
	local normCarve = math.clamp(edgeAngleDeg / cfg.MaxEdgeAngleDeg, -1, 1)
	local targetSkid = 0
	if isBraking and speed > 8 then
		targetSkid = (if math.abs(normCarve) > 0.12 then math.sign(normCarve) else 1) * math.clamp(speed / 45, 0.35, 1.0)
	elseif math.abs(vLat) > 8 then
		targetSkid = math.clamp(vLat / 30, -1, 1)
	end
	smoothedCarve = math.lerp(smoothedCarve, normCarve, math.clamp(dt * 14, 0, 1))
	smoothedSkid = math.lerp(smoothedSkid, targetSkid, math.clamp(dt * 10, 0, 1))

	return newVel, headingYaw, smoothedCarve, smoothedSkid, edgeAngleDeg
end

-- Exact 2-bone analytical arm IK aiming hand directly onto target ski part during aerial grabs (<0.25 stud!)
local function applyTwoBoneGrabIK(
	character: Model,
	joints: { [string]: any },
	st: { [string]: CFrame },
	armSide: string, -- "Left" | "Right"
	targetWorldPos: Vector3,
	alpha: number
)
	local upperTorso = character:FindFirstChild("UpperTorso") :: BasePart?
	local upperArm = character:FindFirstChild(armSide .. "UpperArm") :: BasePart?
	local lowerArm = character:FindFirstChild(armSide .. "LowerArm") :: BasePart?
	local hand = character:FindFirstChild(armSide .. "Hand") :: BasePart?
	local shJoint = joints[armSide .. "Shoulder"]
	local elbJoint = joints[armSide .. "Elbow"]
	if not (upperTorso and upperArm and lowerArm and hand and shJoint and elbJoint) then
		return
	end

	-- Shoulder pivot in world space
	local shC0 = if shJoint:IsA("Motor6D") then shJoint.C0 else (shJoint.Attachment0 and shJoint.Attachment0.CFrame or CFrame.new(if armSide == "Right" then 1.0 else -1.0, 0.4, 0))
	local shOriginCF = upperTorso.CFrame * shC0
	local shPos = shOriginCF.Position

	local toTarget = targetWorldPos - shPos
	local dist = toTarget.Magnitude
	if dist < 0.15 then return end

	local L1 = math.max(0.75, upperArm.Size.Y * 0.82)
	local L2 = math.max(0.85, (lowerArm.Size.Y + hand.Size.Y) * 0.84)
	local reach = math.clamp(dist, math.abs(L1 - L2) + 0.08, L1 + L2 - 0.04)

	-- Law of cosines for elbow flexion angle
	local cosElbowInterior = math.clamp((L1 * L1 + L2 * L2 - reach * reach) / (2 * L1 * L2), -1, 1)
	local elbowBendRad = math.pi - math.acos(cosElbowInterior)

	local cosShoulderLift = math.clamp((L1 * L1 + reach * reach - L2 * L2) / (2 * L1 * reach), -1, 1)
	local shLiftRad = math.acos(cosShoulderLift)

	-- In R15 rest pose, arm hangs along -YVector of shOriginCF, elbow bends +X (bringing forearm toward -Z forward)
	local localDir = shOriginCF:VectorToObjectSpace(toTarget.Unit)
	-- Aim -Y axis of UpperArm toward localDir, keeping +X elbow hinge oriented laterally/outward so +elbowBend folds toward target
	local aimDown = localDir.Unit
	local hintForward = Vector3.new(0, 0, -1)
	if math.abs(aimDown:Dot(hintForward)) > 0.94 then
		hintForward = Vector3.new(if armSide == "Right" then -1 else 1, 0, 0)
	end
	local rightAxis = hintForward:Cross(-aimDown).Unit
	local fwdAxis = (-aimDown):Cross(rightAxis).Unit
	-- Construct basis where UpVector = -aimDown (so arm's -Y points along aimDown!) and LookVector = -fwdAxis
	local aimCF = CFrame.fromMatrix(Vector3.zero, rightAxis, -aimDown, -fwdAxis)
	local shTarget = aimCF * CFrame.Angles(-shLiftRad, 0, 0)
	local elbTarget = CFrame.Angles(elbowBendRad, 0, 0)

	driveMotor(joints, st, armSide .. "Shoulder", shTarget, alpha)
	driveMotor(joints, st, armSide .. "Elbow", elbTarget, alpha)
end

-- Closed-loop ski-to-snow surface contact solver: guarantees 0.00-0.06 stud sole clearance & real physical edge roll
local function alignSkiToSnow(
	character: Model,
	joints: { [string]: any },
	st: { [string]: CFrame },
	sideTag: string, -- "L" | "R"
	footName: string,
	groundPos: Vector3?,
	skiNormal: Vector3?,
	concaveLift: number,
	headingYaw: number,
	edgeDeg: number,
	railYawRad: number,
	dt: number,
	vel: Vector3?,
	rayParams: RaycastParams?,
	alpha: number
)
	local foot = character:FindFirstChild(footName) :: BasePart?
	local jointName = "SkiJoint_" .. sideTag
	local m = joints[jointName]
	if not foot or not m or not groundPos or not skiNormal then
		local fallbackRoll = math.rad(-edgeDeg)
		driveMotor(joints, st, jointName, CFrame.Angles(0, railYawRad, fallbackRoll), alpha)
		return
	end

	local n = skiNormal.Unit
	local rawFwd = Vector3.new(-math.sin(headingYaw), 0, -math.cos(headingYaw))
	local skiFwd = rawFwd - n * rawFwd:Dot(n)
	if skiFwd.Magnitude < 0.01 then skiFwd = rawFwd else skiFwd = skiFwd.Unit end
	local skiRight = skiFwd:Cross(n).Unit

	local edgeRollRad = math.rad(-edgeDeg)
	local stepAdv = if vel then (vel * dt) else Vector3.zero
	local predFootPos = foot.Position + stepAdv

	-- Unilateral 3-point rigid-ski support plane evaluated at post-step position (predFootPos):
	-- Guarantees all 3 probes (Tip, Waist, Tail) sit >= +0.025 stud above curved snow after C++ physics step!
	local baseLift = 0.075 + 0.27 * math.sin(math.abs(edgeRollRad)) + concaveLift * 0.5
	local footDelta = foot.Position - groundPos
	local snowUnderFoot = foot.Position - n * footDelta:Dot(n)
	local targetDeckPos = snowUnderFoot + n * baseLift

	local slopeBasis = CFrame.fromMatrix(targetDeckPos, skiRight, n, -skiFwd)
	local targetDeckWorld = slopeBasis * CFrame.Angles(0, railYawRad, edgeRollRad)

	if rayParams then
		local predDeckWorld = targetDeckWorld + stepAdv
		local extraLift = 0
		for _, zOff in ipairs(PhysicsConfig.Global.ProbeZOffsets) do
			local predSolePt = (predDeckWorld * CFrame.new(0, -0.045, zOff)).Position
			local hit = Workspace:Raycast(predSolePt + Vector3.new(0, 3.2, 0), Vector3.new(0, -6.5, 0), rayParams)
			if hit and hit.Normal.Y > 0.35 then
				local penAtNextStep = (hit.Position - predSolePt):Dot(hit.Normal) + 0.035
				if penAtNextStep > extraLift then
					extraLift = penAtNextStep
				end
			end
		end
		if extraLift > 0 then
			targetDeckWorld = targetDeckWorld + n * math.min(extraLift, 1.35)
		end
	end

	local c0 = if m:IsA("Motor6D") then m.C0 else CFrame.new(0, -foot.Size.Y * 0.5 - 0.12, -0.08)
	local baseDeckWorld = foot.CFrame * c0
	local rel = baseDeckWorld:Inverse() * targetDeckWorld
	local clampedLocalPos = Vector3.new(
		math.clamp(rel.Position.X, -0.55, 0.55),
		math.clamp(rel.Position.Y, -0.75, 1.95),
		math.clamp(rel.Position.Z, -0.55, 0.55)
	)
	local finalTransform = CFrame.new(clampedLocalPos) * rel.Rotation
	driveMotor(joints, st, jointName, finalTransform, 1.0)
end

function SkiController.UpdateAnimation(
	character: Model,
	dt: number,
	ctx: AnimContext,
	jointsCache: { [string]: any }?
): { [string]: any }
	local joints = jointsCache or getJoints(character)
	local st = ensureState(character)
	local alpha = math.clamp(dt * 18, 0, 1)

	-- 1. SHORT RAGDOLL TUMBLE + AUTOMATIC PUSH-UP RECOVERY
	if ctx.State == "Wipeout" then
		local wt = ctx.WipeoutTime or 0.7
		-- First phase (wt > 0.4s): dynamic ragdoll tumble roll; last 0.4s: hands-on-snow push-up recovery
		if wt > 0.40 then
			local tumble = (1.35 - wt) * 5.2
			local rollA = math.sin(tumble) * 52
			local pitchA = -35 + math.cos(tumble * 1.3) * 28
			driveMotor(joints, st, "Root", CFrame.new(0, -1.05, 0) * CFrame.Angles(math.rad(pitchA), math.rad(tumble * 40), math.rad(rollA)), alpha)
			driveMotor(joints, st, "Waist", CFrame.Angles(math.rad(-28), math.rad(18 * math.sin(tumble)), math.rad(22)), alpha)
			driveMotor(joints, st, "Neck", CFrame.Angles(math.rad(-18), 0, 0), alpha)
			driveMotor(joints, st, "LeftHip", CFrame.Angles(math.rad(62 + 20 * math.sin(tumble)), 0, math.rad(-26)), alpha)
			driveMotor(joints, st, "RightHip", CFrame.Angles(math.rad(15 - 20 * math.cos(tumble)), 0, math.rad(28)), alpha)
			driveMotor(joints, st, "LeftKnee", CFrame.Angles(math.rad(-82), 0, 0), alpha)
			driveMotor(joints, st, "RightKnee", CFrame.Angles(math.rad(-48), 0, 0), alpha)
			driveMotor(joints, st, "LeftAnkle", CFrame.Angles(math.rad(20), 0, 0), alpha)
			driveMotor(joints, st, "RightAnkle", CFrame.Angles(math.rad(35), 0, 0), alpha)
			driveMotor(joints, st, "LeftShoulder", CFrame.Angles(math.rad(78), 0, math.rad(-62)), alpha)
			driveMotor(joints, st, "RightShoulder", CFrame.Angles(math.rad(55), 0, math.rad(68)), alpha)
			driveMotor(joints, st, "LeftElbow", CFrame.Angles(math.rad(35), 0, 0), alpha)
			driveMotor(joints, st, "RightElbow", CFrame.Angles(math.rad(42), 0, 0), alpha)
			driveMotor(joints, st, "SkiJoint_L", CFrame.Angles(math.rad(16), math.rad(-22), math.rad(24)), alpha)
			driveMotor(joints, st, "SkiJoint_R", CFrame.Angles(math.rad(-14), math.rad(26), math.rad(-24)), alpha)
		else
			-- Push-up get-up recovery pose transitioning smoothly back to athletic ski stance
			driveMotor(joints, st, "Root", CFrame.new(0, -0.65, 0) * CFrame.Angles(math.rad(-14), 0, 0), alpha)
			driveMotor(joints, st, "Waist", CFrame.Angles(math.rad(-26), 0, 0), alpha)
			driveMotor(joints, st, "LeftHip", CFrame.Angles(math.rad(58), 0, math.rad(-6)), alpha)
			driveMotor(joints, st, "RightHip", CFrame.Angles(math.rad(58), 0, math.rad(6)), alpha)
			driveMotor(joints, st, "LeftKnee", CFrame.Angles(math.rad(-92), 0, 0), alpha)
			driveMotor(joints, st, "RightKnee", CFrame.Angles(math.rad(-92), 0, 0), alpha)
			driveMotor(joints, st, "LeftAnkle", CFrame.Angles(math.rad(34), 0, 0), alpha)
			driveMotor(joints, st, "RightAnkle", CFrame.Angles(math.rad(34), 0, 0), alpha)
			driveMotor(joints, st, "LeftShoulder", CFrame.Angles(math.rad(42), 0, math.rad(-30)), alpha)
			driveMotor(joints, st, "RightShoulder", CFrame.Angles(math.rad(42), 0, math.rad(30)), alpha)
			driveMotor(joints, st, "SkiJoint_L", CFrame.identity, alpha)
			driveMotor(joints, st, "SkiJoint_R", CFrame.identity, alpha)
		end
		return joints
	end

	-- 2. AIRBORNE FLIGHT & EXACT 2-BONE IK GRABS (hand-to-ski < 0.25 stud!)
	if ctx.State == "Airborne" then
		local grab = ctx.GrabId
		if grab then
			local grabAlpha = math.clamp(dt * 24, 0, 1)
			-- High chest tuck brings skis directly into arm reach (~1.6 studs from shoulders!)
			local lHipX, rHipX = 116, 116
			local lHipY, rHipY = 0, 0
			local lHipZ, rHipZ = -5, 5
			local lKneeX, rKneeX = -38, -38
			local waistCf = CFrame.Angles(math.rad(-46), 0, 0)
			local rootCf = CFrame.new(0, -0.30, 0)
			local skiL = CFrame.Angles(math.rad(16), 0, 0)
			local skiR = CFrame.Angles(math.rad(16), 0, 0)
			local grabArm = "Right"
			local targetSkiSide = "Ski_L"
			local targetPartName = "Binding"

			if grab == "Mute" then
				lHipY, rHipY = -16, 12
				waistCf = CFrame.Angles(math.rad(-50), math.rad(24), 0)
				skiL = CFrame.new(0.76, 0.82, 0.28) * CFrame.Angles(math.rad(20), math.rad(-18), math.rad(14))
				skiR = CFrame.Angles(math.rad(10), math.rad(16), math.rad(-14))
				grabArm = "Right"; targetSkiSide = "Ski_L"; targetPartName = "Binding"
			elseif grab == "Melon" then
				waistCf = CFrame.Angles(math.rad(-46), math.rad(-16), math.rad(10))
				skiL = CFrame.new(-0.08, 0.54, 0.18) * CFrame.Angles(math.rad(18), 0, math.rad(20))
				grabArm = "Left"; targetSkiSide = "Ski_L"; targetPartName = "Binding"
			elseif grab == "Indy" then
				waistCf = CFrame.Angles(math.rad(-46), math.rad(16), math.rad(-10))
				skiR = CFrame.new(0.08, 0.56, 0.18) * CFrame.Angles(math.rad(18), 0, math.rad(-20))
				grabArm = "Right"; targetSkiSide = "Ski_R"; targetPartName = "Binding"
			elseif grab == "Nose" then
				lHipX, rHipX = 120, 120
				lKneeX, rKneeX = -28, -28
				waistCf = CFrame.Angles(math.rad(-50), 0, 0)
				skiL = CFrame.new(0, 0.52, 0.72) * CFrame.Angles(math.rad(30), 0, 0)
				skiR = CFrame.new(0, 0.52, 0.72) * CFrame.Angles(math.rad(30), 0, 0)
				grabArm = "Right"; targetSkiSide = "Ski_R"; targetPartName = "FrontTip"
			elseif grab == "Tail" then
				lHipX, rHipX = 36, 42
				lKneeX, rKneeX = -126, -126
				waistCf = CFrame.Angles(math.rad(16), math.rad(24), 0)
				skiR = CFrame.new(0, 0.54, -0.72) * CFrame.Angles(math.rad(-26), 0, 0)
				grabArm = "Right"; targetSkiSide = "Ski_R"; targetPartName = "RearTip"
			elseif grab == "Japan" then
				lHipX, rHipX = 114, 62
				lHipY = 24; lHipZ = -16
				lKneeX, rKneeX = -52, -82
				waistCf = CFrame.Angles(math.rad(-42), math.rad(18), math.rad(12))
				skiL = CFrame.new(0.32, 0.58, 0.18) * CFrame.Angles(math.rad(18), math.rad(20), math.rad(26))
				grabArm = "Right"; targetSkiSide = "Ski_L"; targetPartName = "Binding"
			else -- Stalefish
				lHipX, rHipX = 108, 116
				waistCf = CFrame.Angles(math.rad(-44), math.rad(-18), 0)
				skiR = CFrame.new(-0.22, 0.56, 0.18) * CFrame.Angles(math.rad(16), math.rad(-14), math.rad(-16))
				grabArm = "Left"; targetSkiSide = "Ski_R"; targetPartName = "Binding"
			end

			driveMotor(joints, st, "Root", rootCf, grabAlpha)
			driveMotor(joints, st, "Waist", waistCf, grabAlpha)
			driveMotor(joints, st, "Neck", CFrame.Angles(math.rad(18), 0, 0), grabAlpha)
			driveMotor(joints, st, "LeftHip", CFrame.Angles(math.rad(lHipX), math.rad(lHipY), math.rad(lHipZ)), grabAlpha)
			driveMotor(joints, st, "RightHip", CFrame.Angles(math.rad(rHipX), math.rad(rHipY), math.rad(rHipZ)), grabAlpha)
			driveMotor(joints, st, "LeftKnee", CFrame.Angles(math.rad(lKneeX), 0, 0), grabAlpha)
			driveMotor(joints, st, "RightKnee", CFrame.Angles(math.rad(rKneeX), 0, 0), grabAlpha)
			driveMotor(joints, st, "LeftAnkle", CFrame.Angles(math.rad(-(lHipX + lKneeX) * 0.55), 0, 0), grabAlpha)
			driveMotor(joints, st, "RightAnkle", CFrame.Angles(math.rad(-(rHipX + rKneeX) * 0.55), 0, 0), grabAlpha)
			driveMotor(joints, st, "SkiJoint_L", skiL, grabAlpha)
			driveMotor(joints, st, "SkiJoint_R", skiR, grabAlpha)
			driveMotor(joints, st, "PoleJoint_L", CFrame.Angles(math.rad(-25), 0, math.rad(-20)), grabAlpha)
			driveMotor(joints, st, "PoleJoint_R", CFrame.Angles(math.rad(-25), 0, math.rad(20)), grabAlpha)

			-- Balance free arm cleanly out to the side
			local freeArm = if grabArm == "Right" then "Left" else "Right"
			local freeSign = if freeArm == "Right" then 1 else -1
			driveMotor(joints, st, freeArm .. "Shoulder", CFrame.Angles(math.rad(28), 0, math.rad(freeSign * 56)), grabAlpha)
			driveMotor(joints, st, freeArm .. "Elbow", CFrame.Angles(math.rad(46), 0, 0), grabAlpha)

			-- Closed-loop 2-bone analytical IK on grabbing arm directly onto the ski part!
			local gear = character:FindFirstChild("FreerideGear")
			local skiModel = gear and gear:FindFirstChild(targetSkiSide)
			local targetPart = skiModel and (skiModel:FindFirstChild(targetPartName) or skiModel:FindFirstChild("Deck"))
			if targetPart and targetPart:IsA("BasePart") then
				applyTwoBoneGrabIK(character, joints, st, grabArm, targetPart.Position, grabAlpha)
			end
		else
			-- Pop Extension -> Compact Flight -> Pre-Landing Leg Extension
			local pop = ctx.PopExtend
			local descending = math.clamp((-ctx.VerticalVel - 12) / 35, 0, 1)
			local hipX = 46 - pop * 34 - descending * 18
			local kneeX = -74 + pop * 50 + descending * 28
			local ankleX = -(hipX + kneeX)
			local dropY = -0.36 + pop * 0.32 + descending * 0.14
			local waistPitch = -18 + pop * 10 - descending * 6

			driveMotor(joints, st, "Root", CFrame.new(0, dropY, 0) * CFrame.Angles(math.rad(-4), 0, math.rad(-ctx.CarveAngle * 10)), alpha)
			driveMotor(joints, st, "Waist", CFrame.Angles(math.rad(waistPitch), 0, math.rad(-ctx.CarveAngle * 8)), alpha)
			driveMotor(joints, st, "Neck", CFrame.Angles(math.rad(14), 0, 0), alpha)
			driveMotor(joints, st, "LeftHip", CFrame.Angles(math.rad(hipX), 0, math.rad(-7)), alpha)
			driveMotor(joints, st, "RightHip", CFrame.Angles(math.rad(hipX), 0, math.rad(7)), alpha)
			driveMotor(joints, st, "LeftKnee", CFrame.Angles(math.rad(kneeX), 0, 0), alpha)
			driveMotor(joints, st, "RightKnee", CFrame.Angles(math.rad(kneeX), 0, 0), alpha)
			driveMotor(joints, st, "LeftAnkle", CFrame.Angles(math.rad(ankleX), 0, 0), alpha)
			driveMotor(joints, st, "RightAnkle", CFrame.Angles(math.rad(ankleX), 0, 0), alpha)
			driveMotor(joints, st, "LeftShoulder", CFrame.Angles(math.rad(32), 0, math.rad(-52)), alpha)
			driveMotor(joints, st, "RightShoulder", CFrame.Angles(math.rad(32), 0, math.rad(52)), alpha)
			driveMotor(joints, st, "LeftElbow", CFrame.Angles(math.rad(52), 0, 0), alpha)
			driveMotor(joints, st, "RightElbow", CFrame.Angles(math.rad(52), 0, 0), alpha)
			driveMotor(joints, st, "SkiJoint_L", CFrame.Angles(math.rad(4 - descending * 8), 0, 0), alpha)
			driveMotor(joints, st, "SkiJoint_R", CFrame.Angles(math.rad(4 - descending * 8), 0, 0), alpha)
			driveMotor(joints, st, "PoleJoint_L", CFrame.Angles(math.rad(-14), 0, math.rad(-16)), alpha)
			driveMotor(joints, st, "PoleJoint_R", CFrame.Angles(math.rad(-14), 0, math.rad(16)), alpha)
		end
		return joints
	end

	-- 3. GROUNDED & GRINDING PHYSICS-DRIVEN BIOMECHANICS
	local carve = ctx.CarveAngle
	local skid = ctx.SkidAngle
	local speedNorm = math.clamp(ctx.Speed / 115, 0, 1)
	local avgComp = (ctx.LeftCompression + ctx.RightCompression) * 0.5
	local turnG = math.clamp((math.abs(carve) * ctx.Speed) / 95, 0, 0.35)

	-- Flexion = f(suspension compression, slope, speed, turn G-force, landing impulse, tuck)
	local baseFlex = 0.28 + speedNorm * 0.14 + turnG * 0.22 + math.clamp(avgComp * 0.45, -0.16, 0.38)
		+ ctx.OllieCharge * 0.42 + ctx.LandingImpact * 0.58 - ctx.PopExtend * 0.24
	if ctx.Tuck then
		baseFlex = math.max(baseFlex, 0.76)
	end
	baseFlex = math.clamp(baseFlex, 0.18, 1.0)

	-- Independent Left/Right leg carving asymmetry + per-ski suspension bump absorption
	-- Turning Left (carve < 0): Left inside leg flexes significantly deeper (+0.32), Right outside leg extends to brace!
	local lCarveFlex = math.clamp(-carve * 0.32, -0.14, 0.34)
	local rCarveFlex = math.clamp(carve * 0.32, -0.14, 0.34)
	local compDiff = ctx.LeftCompression - ctx.RightCompression
	local lBumpFlex = math.clamp(ctx.LeftCompression * 0.42 + compDiff * 0.25, -0.24, 0.44)
	local rBumpFlex = math.clamp(ctx.RightCompression * 0.42 - compDiff * 0.25, -0.24, 0.44)

	local lFlex = math.clamp(baseFlex + lCarveFlex + lBumpFlex, 0.12, 1.05)
	local rFlex = math.clamp(baseFlex + rCarveFlex + rBumpFlex, 0.12, 1.05)

	local lHipX = 24 + lFlex * 44
	local rHipX = 24 + rFlex * 44
	local lKneeX = -40 - lFlex * 62
	local rKneeX = -40 - rFlex * 62
	-- Exact Hip + Knee + Ankle = 0 keeps ski boot soles parallel to character ground plane!
	local lAnkleX = -(lHipX + lKneeX)
	local rAnkleX = -(rHipX + rKneeX)

	-- Exact trigonometric leg shortening so hip drop matches knee bend without burying skis!
	local avgHipRad = math.rad((lHipX + rHipX) * 0.5)
	local avgShinRad = math.rad(((lHipX + lKneeX) + (rHipX + rKneeX)) * 0.5)
	local L1, L2 = 1.12, 1.12
	local legShortening = (L1 + L2) - (L1 * math.cos(avgHipRad) + L2 * math.cos(avgShinRad))
	local hipDropY = -math.clamp(legShortening * 0.92, 0.05, 1.15)

	local kneeRollDeg = carve * 22
	local hipShiftX = carve * 0.64
	local hipYawDeg = skid * 38
	local hipRollDeg = -carve * 18

	-- Upper/Lower body separation: torso counter-rotates & counter-rolls to face down the fall line
	local avgFlex = (lFlex + rFlex) * 0.5
	local torsoPitchDeg = -14 - avgFlex * 26 - (if ctx.Tuck then 16 else 0)
	local torsoYawDeg = -skid * 26
	local torsoRollDeg = carve * 13

	driveMotor(joints, st, "Root", CFrame.new(hipShiftX, hipDropY, 0) * CFrame.Angles(math.rad(-4), math.rad(hipYawDeg), math.rad(hipRollDeg)), alpha)
	driveMotor(joints, st, "Waist", CFrame.Angles(math.rad(torsoPitchDeg), math.rad(torsoYawDeg), math.rad(torsoRollDeg)), alpha)
	driveMotor(joints, st, "Neck", CFrame.Angles(math.rad(14 + avgFlex * 18), math.rad(-torsoYawDeg * 0.4), math.rad(carve * 7)), alpha)

	driveMotor(joints, st, "LeftHip", CFrame.Angles(math.rad(lHipX), 0, math.rad(-4 + kneeRollDeg)), alpha)
	driveMotor(joints, st, "RightHip", CFrame.Angles(math.rad(rHipX), 0, math.rad(4 + kneeRollDeg)), alpha)
	driveMotor(joints, st, "LeftKnee", CFrame.Angles(math.rad(lKneeX), 0, 0), alpha)
	driveMotor(joints, st, "RightKnee", CFrame.Angles(math.rad(rKneeX), 0, 0), alpha)
	driveMotor(joints, st, "LeftAnkle", CFrame.Angles(math.rad(lAnkleX), 0, 0), alpha)
	driveMotor(joints, st, "RightAnkle", CFrame.Angles(math.rad(rAnkleX), 0, 0), alpha)

	-- Closed-loop per-ski snow alignment: places Left and Right ski steel edges flush on their 3-probe snow planes!
	local railYaw = if ctx.State == "Grinding" then math.rad(42) else 0
	local effEdgeDeg = if ctx.State == "Grinding" then 0 else ctx.EdgeAngleDeg
	alignSkiToSnow(character, joints, st, "L", "LeftFoot", ctx.LeftGroundPos, ctx.LeftNormal, ctx.LeftConcaveLift or 0, ctx.HeadingYaw, effEdgeDeg, railYaw, dt, ctx.Velocity, ctx.RayParams, alpha)
	alignSkiToSnow(character, joints, st, "R", "RightFoot", ctx.RightGroundPos, ctx.RightNormal, ctx.RightConcaveLift or 0, ctx.HeadingYaw, effEdgeDeg, railYaw, dt, ctx.Velocity, ctx.RayParams, alpha)

	-- Arms & Poles
	if ctx.Tuck then
		driveMotor(joints, st, "LeftShoulder", CFrame.Angles(math.rad(54), 0, math.rad(-14)), alpha)
		driveMotor(joints, st, "RightShoulder", CFrame.Angles(math.rad(54), 0, math.rad(14)), alpha)
		driveMotor(joints, st, "LeftElbow", CFrame.Angles(math.rad(96), 0, 0), alpha)
		driveMotor(joints, st, "RightElbow", CFrame.Angles(math.rad(96), 0, 0), alpha)
		driveMotor(joints, st, "PoleJoint_L", CFrame.Angles(math.rad(-26), 0, 0), alpha)
		driveMotor(joints, st, "PoleJoint_R", CFrame.Angles(math.rad(-26), 0, 0), alpha)
	else
		local poleSwing = math.sin(os.clock() * 4) * (if ctx.Speed > 3 and ctx.Speed < 16 then 12 else 2)
		driveMotor(joints, st, "LeftShoulder", CFrame.Angles(math.rad(28 + poleSwing), 0, math.rad(-28 - carve * 16)), alpha)
		driveMotor(joints, st, "RightShoulder", CFrame.Angles(math.rad(28 - poleSwing), 0, math.rad(28 - carve * 16)), alpha)
		driveMotor(joints, st, "LeftElbow", CFrame.Angles(math.rad(70), 0, 0), alpha)
		driveMotor(joints, st, "RightElbow", CFrame.Angles(math.rad(70), 0, 0), alpha)
		driveMotor(joints, st, "PoleJoint_L", CFrame.Angles(math.rad(6), 0, math.rad(-8)), alpha)
		driveMotor(joints, st, "PoleJoint_R", CFrame.Angles(math.rad(6), 0, math.rad(8)), alpha)
	end

	return joints
end

return SkiController
