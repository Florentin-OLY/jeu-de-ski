--!strict
-- SnowboardController: Newtonian edge-carving physics & persistent biomechanical R15 Snowboard solver

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local PhysicsConfig = require(ReplicatedStorage.Configurations.PhysicsConfig)

local SnowboardController = {}

local jointStates: { [Model]: { [string]: CFrame } } = {}
local edgeAngleDeg = 0
local smoothedCarve = 0
local smoothedSkid = 0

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

function SnowboardController.ResetInputs()
	edgeAngleDeg = 0
	smoothedCarve = 0
	smoothedSkid = 0
end

function SnowboardController.StepGroundPhysics(
	dt: number,
	vel: Vector3,
	headingYaw: number,
	normal: Vector3,
	surfaceName: string,
	input: any,
	gearStats: any?,
	isSwitch: boolean,
	isGoofy: boolean
): (Vector3, number, number, number)
	local cfg = PhysicsConfig.Disciplines.Snowboard
	local gCfg = PhysicsConfig.Global
	local surf = PhysicsConfig.Surfaces[surfaceName] or PhysicsConfig.Surfaces.Snow
	local carveMult = gearStats and gearStats.Carve or 1.0

	local speed = vel.Magnitude
	local isTucking = input.Tuck == true
	local isBraking = input.Throttle < -0.25

	local stanceDir = if isGoofy then -1 else 1
	local isToeSide = (input.Steer * stanceDir) > 0.1
	local edgeBonus = if isToeSide then cfg.ToeEdgeBonus else cfg.HeelEdgeBonus

	local speedBalance = math.clamp(0.35 + speed / 52, 0.35, 1.0)
	local targetEdgeDeg = input.Steer * cfg.MaxEdgeAngleDeg * speedBalance
	if isSwitch then
		targetEdgeDeg *= gCfg.SwitchControlFactor
	end
	edgeAngleDeg = math.lerp(edgeAngleDeg, targetEdgeDeg, math.clamp(dt * cfg.EdgeBuildRate, 0, 1))
	local edgeRad = math.rad(edgeAngleDeg)

	local rawFwd = Vector3.new(-math.sin(headingYaw), 0, -math.cos(headingYaw))
	local fwd = (rawFwd - normal * rawFwd:Dot(normal))
	if fwd.Magnitude < 0.01 then fwd = rawFwd else fwd = fwd.Unit end
	local right = fwd:Cross(normal).Unit

	local vn = vel:Dot(normal)
	local vPlane = vel - normal * vn
	if vn < 0 and vPlane.Magnitude > 2.0 and math.abs(vn) < speed * 0.65 then
		vPlane = vPlane.Unit * speed
	end

	local vFwd = vPlane:Dot(fwd)
	local vLat = vPlane:Dot(right)

	if math.abs(edgeRad) > 0.015 and math.abs(vFwd) > 1.5 then
		local compliance = 1.0 + (speed / 105) ^ 2 * 0.32
		local rTurn = (cfg.SidecutRadius * compliance) / math.max(0.05, math.sin(math.abs(edgeRad)) * carveMult * edgeBonus)
		local omega = -math.sign(edgeRad) * (vFwd / rTurn)
		headingYaw += omega * dt

		rawFwd = Vector3.new(-math.sin(headingYaw), 0, -math.cos(headingYaw))
		fwd = (rawFwd - normal * rawFwd:Dot(normal)).Unit
		right = fwd:Cross(normal).Unit
		local carveLock = if isBraking then 0.15 else math.clamp(surf.GripMult * 0.80, 0, 0.92)
		vFwd = math.lerp(vPlane:Dot(fwd), vFwd, carveLock)
		vLat = math.lerp(vPlane:Dot(right), vLat, carveLock)
	end

	local gravVec = Vector3.new(0, -gCfg.Gravity, 0)
	local gravSlope = gravVec - normal * gravVec:Dot(normal)
	local normAccel = gCfg.Gravity * math.max(0.3, normal.Y)

	local muLong = surf.FrictionMu + (if isBraking then cfg.BrakeCoulombMu * math.abs(input.Throttle) else 0)
	local aFricLong = if math.abs(vFwd) > 0.05 then -math.sign(vFwd) * (muLong * normAccel + surf.ViscousDrag * math.abs(vFwd)) else 0

	local edgeSin = math.sin(math.abs(edgeRad))
	local maxLatGrip = (0.45 + 1.95 * edgeSin) * surf.GripMult * carveMult * edgeBonus * normAccel
	local latStiff = if isBraking then cfg.SkidLateralStiff else cfg.CarveLateralStiff
	local aEdgeLat = math.clamp(-vLat * latStiff, -maxLatGrip, maxLatGrip)

	local cdA = if isTucking then gCfg.AeroDragTuck else gCfg.AeroDragUpright
	local slopeSin = math.sqrt(math.max(0, 1 - normal.Y * normal.Y))
	local aPush = if (input.Throttle > 0.25 and slopeSin < 0.08 and math.abs(vFwd) < cfg.FlatPolePushMaxSpeed)
		then cfg.FlatPolePushAccel * input.Throttle else 0

	vFwd += (gravSlope:Dot(fwd) + aFricLong - cdA * speed * vFwd + aPush) * dt
	vLat += (gravSlope:Dot(right) + aEdgeLat - cdA * speed * vLat) * dt

	local targetCarve = math.clamp(edgeAngleDeg / cfg.MaxEdgeAngleDeg, -1, 1)
	local targetSkid = if isBraking and speed > 8 then math.clamp(speed / 45, 0.3, 1.0) else 0
	smoothedCarve = math.lerp(smoothedCarve, targetCarve, math.clamp(dt * 12, 0, 1))
	smoothedSkid = math.lerp(smoothedSkid, targetSkid, math.clamp(dt * 9, 0, 1))

	return fwd * vFwd + right * vLat, headingYaw, smoothedCarve, smoothedSkid
end

function SnowboardController.UpdateAnimation(
	character: Model,
	dt: number,
	ctx: any,
	isGoofy: boolean,
	jointsCache: { [string]: any }?
): { [string]: any }
	local joints = jointsCache or getJoints(character)
	local st = ensureState(character)
	local alpha = math.clamp(dt * 16, 0, 1)
	local s = if isGoofy then -1 else 1
	local state = ctx.State
	local carve = ctx.CarveAngle or 0

	if state == "Wipeout" then
		driveMotor(joints, st, "Root", CFrame.new(0, -1.0, 0) * CFrame.Angles(math.rad(-20), math.rad(s * 30), math.rad(25)), alpha)
		driveMotor(joints, st, "Waist", CFrame.Angles(math.rad(-20), math.rad(s * 30), math.rad(25)), alpha)
		driveMotor(joints, st, "LeftShoulder", CFrame.Angles(math.rad(65), 0, math.rad(-55)), alpha)
		driveMotor(joints, st, "RightShoulder", CFrame.Angles(math.rad(40), 0, math.rad(60)), alpha)
		driveMotor(joints, st, "LeftHip", CFrame.Angles(math.rad(40), 0, 0), alpha)
		driveMotor(joints, st, "RightHip", CFrame.Angles(math.rad(40), 0, 0), alpha)
		driveMotor(joints, st, "LeftKnee", CFrame.Angles(math.rad(-55), 0, 0), alpha)
		driveMotor(joints, st, "RightKnee", CFrame.Angles(math.rad(-55), 0, 0), alpha)
		driveMotor(joints, st, "BoardJoint", CFrame.Angles(0, 0, math.rad(20)), alpha)
		return joints
	end

	if state == "Airborne" then
		local grabId = ctx.GrabId
		if grabId then
			driveMotor(joints, st, "Root", CFrame.new(0, -0.45, 0), alpha)
			driveMotor(joints, st, "Waist", CFrame.Angles(math.rad(-28), math.rad(s * 55), 0), alpha)
			driveMotor(joints, st, "Neck", CFrame.Angles(math.rad(10), math.rad(-s * 42), 0), alpha)
			driveMotor(joints, st, "LeftHip", CFrame.Angles(math.rad(96), math.rad(s * 18), math.rad(-14)), alpha)
			driveMotor(joints, st, "RightHip", CFrame.Angles(math.rad(96), math.rad(s * 18), math.rad(14)), alpha)
			driveMotor(joints, st, "LeftKnee", CFrame.Angles(math.rad(-62), 0, 0), alpha)
			driveMotor(joints, st, "RightKnee", CFrame.Angles(math.rad(-62), 0, 0), alpha)
			driveMotor(joints, st, "BoardJoint", CFrame.Angles(0, 0, math.rad(if grabId == "Method" then s * 22 else 0)), alpha)
			driveMotor(joints, st, "RightShoulder", CFrame.Angles(math.rad(82), 0, math.rad(-12)), alpha)
			driveMotor(joints, st, "LeftShoulder", CFrame.Angles(math.rad(28), 0, math.rad(-54)), alpha)
		else
			local pop = ctx.PopExtend or 0
			driveMotor(joints, st, "Root", CFrame.new(0, -0.35 + pop * 0.35, 0), alpha)
			driveMotor(joints, st, "Waist", CFrame.Angles(math.rad(-10), math.rad(s * 58), math.rad(-carve * 10)), alpha)
			driveMotor(joints, st, "Neck", CFrame.Angles(math.rad(8), math.rad(-s * 48), 0), alpha)
			driveMotor(joints, st, "LeftHip", CFrame.Angles(math.rad(42 - pop * 24), math.rad(s * 28), math.rad(-12)), alpha)
			driveMotor(joints, st, "RightHip", CFrame.Angles(math.rad(42 - pop * 24), math.rad(s * 28), math.rad(12)), alpha)
			driveMotor(joints, st, "LeftKnee", CFrame.Angles(math.rad(-62 + pop * 40), 0, 0), alpha)
			driveMotor(joints, st, "RightKnee", CFrame.Angles(math.rad(-62 + pop * 40), 0, 0), alpha)
			driveMotor(joints, st, "LeftShoulder", CFrame.Angles(math.rad(24), 0, math.rad(-54)), alpha)
			driveMotor(joints, st, "RightShoulder", CFrame.Angles(math.rad(24), 0, math.rad(54)), alpha)
			driveMotor(joints, st, "BoardJoint", CFrame.identity, alpha)
		end
		return joints
	end

	local crouch = 0.32 + (ctx.OllieCharge or 0) * 0.45 + (ctx.LandingImpact or 0) * 0.52
	if ctx.Tuck then crouch = math.max(crouch, 0.76) end
	crouch = math.clamp(crouch, 0.22, 1.0)

	local yawOffset = if state == "Grinding" then s * 24 else s * 62
	driveMotor(joints, st, "Root", CFrame.new(carve * 0.45, -0.25 - crouch * 0.45, 0) * CFrame.Angles(0, 0, math.rad(-carve * 18)), alpha)
	driveMotor(joints, st, "Waist", CFrame.Angles(math.rad(-8 - crouch * 18), math.rad(yawOffset), math.rad(carve * 10)), alpha)
	driveMotor(joints, st, "Neck", CFrame.Angles(math.rad(6 + crouch * 10), math.rad(-yawOffset * 0.78), 0), alpha)

	local hipFlex = math.rad(24 + crouch * 38)
	local kneeFlex = math.rad(-40 - crouch * 50)
	local ankleFlex = -(hipFlex + kneeFlex)
	driveMotor(joints, st, "LeftHip", CFrame.Angles(hipFlex, math.rad(s * 45), math.rad(-14)), alpha)
	driveMotor(joints, st, "RightHip", CFrame.Angles(hipFlex, math.rad(s * 45), math.rad(14)), alpha)
	driveMotor(joints, st, "LeftKnee", CFrame.Angles(kneeFlex, 0, 0), alpha)
	driveMotor(joints, st, "RightKnee", CFrame.Angles(kneeFlex, 0, 0), alpha)
	driveMotor(joints, st, "LeftAnkle", CFrame.Angles(ankleFlex, 0, 0), alpha)
	driveMotor(joints, st, "RightAnkle", CFrame.Angles(ankleFlex, 0, 0), alpha)

	local armSpread = if state == "Grinding" then 64 else 44
	driveMotor(joints, st, "LeftShoulder", CFrame.Angles(math.rad(16), 0, math.rad(-armSpread - carve * 14)), alpha)
	driveMotor(joints, st, "RightShoulder", CFrame.Angles(math.rad(16), 0, math.rad(armSpread - carve * 14)), alpha)
	driveMotor(joints, st, "LeftElbow", CFrame.Angles(math.rad(30), 0, 0), alpha)
	driveMotor(joints, st, "RightElbow", CFrame.Angles(math.rad(30), 0, 0), alpha)
	driveMotor(joints, st, "BoardJoint", CFrame.Angles(0, 0, math.rad(-carve * 22)), alpha)

	return joints
end

return SnowboardController
