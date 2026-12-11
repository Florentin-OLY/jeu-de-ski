--!strict
-- TrickController: Inertial aerial angular momentum, 7 grabs, streaming-safe rail splines & 3-tier physical landings

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local PhysicsConfig = require(ReplicatedStorage.Configurations.PhysicsConfig)
local TrickConfig = require(ReplicatedStorage.Configurations.TrickConfig)
local TrickRecognizer = require(ReplicatedStorage.Shared.TrickRecognizer)
local RailMath = require(ReplicatedStorage.Shared.RailMath)

local TrickController = {}

export type TrickState = {
	RideState: string, -- "Grounded" | "Airborne" | "Grinding" | "Wipeout"
	OllieCharge: number,
	AirTime: number,
	MaxHeightAboveTakeoff: number,
	TakeoffY: number,
	AccumYaw: number,
	AccumPitch: number,
	AccumRoll: number,
	PitchDeg: number,
	RollDeg: number,
	NaturalArcPitchDeg: number,
	AirYawVel: number,
	AirPitchVel: number,
	AirRollVel: number,
	WHeldOnTakeoff: boolean,
	Grabs: { string },
	CurrentGrab: string?,
	UsedModule: string?,
	IsSwitchTakeoff: boolean,
	ActiveRail: any?,
	RailDist: number,
	RailDir: number,
	RailTime: number,
	RailBalance: number,
	LastRailModel: Instance?,
	RailCooldown: number,
	WipeoutTimer: number,
	ComboScore: number,
	ComboMult: number,
	ComboTimer: number,
	ComboTricks: { string },
	RepCounts: { [string]: number },
}

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local submitTrickRE = remotes:WaitForChild("SubmitTrick") :: RemoteEvent
local submitComboRE = remotes:WaitForChild("SubmitCombo") :: RemoteEvent

local uiListeners: { (event: string, data: any) -> () } = {}

function TrickController.OnTrickEvent(fn: (event: string, data: any) -> ())
	table.insert(uiListeners, fn)
end

local function notifyUI(event: string, data: any)
	for _, fn in ipairs(uiListeners) do
		task.spawn(fn, event, data)
	end
end

function TrickController.CreateState(): TrickState
	return {
		RideState = "Grounded",
		OllieCharge = 0,
		AirTime = 0,
		MaxHeightAboveTakeoff = 0,
		TakeoffY = 0,
		AccumYaw = 0,
		AccumPitch = 0,
		AccumRoll = 0,
		PitchDeg = 0,
		RollDeg = 0,
		NaturalArcPitchDeg = 0,
		AirYawVel = 0,
		AirPitchVel = 0,
		AirRollVel = 0,
		WHeldOnTakeoff = false,
		Grabs = {},
		CurrentGrab = nil,
		UsedModule = nil,
		IsSwitchTakeoff = false,
		ActiveRail = nil,
		RailDist = 0,
		RailDir = 1,
		RailTime = 0,
		RailBalance = 0,
		LastRailModel = nil,
		RailCooldown = 0,
		WipeoutTimer = 0,
		ComboScore = 0,
		ComboMult = 1,
		ComboTimer = 0,
		ComboTricks = {},
		RepCounts = {},
	}
end

local function normalizeAngleDeg(deg: number): number
	return (deg + 180) % 360 - 180
end

local function moveTowards(cur: number, target: number, maxDelta: number): number
	if math.abs(target - cur) <= maxDelta then
		return target
	end
	return cur + math.sign(target - cur) * maxDelta
end

function TrickController.BankCombo(st: TrickState)
	if st.ComboScore <= 0 then return end
	local banked = math.round(st.ComboScore * st.ComboMult)
	submitComboRE:FireServer({
		TotalScore = banked,
		Multiplier = st.ComboMult,
		Tricks = st.ComboTricks,
	})
	notifyUI("ComboBanked", {
		Score = banked,
		Multiplier = st.ComboMult,
		Tricks = st.ComboTricks,
	})
	st.ComboScore = 0
	st.ComboMult = 1
	st.ComboTimer = 0
	table.clear(st.ComboTricks)
	table.clear(st.RepCounts)
end

function TrickController.FailCombo(st: TrickState, reason: string)
	if st.ComboScore > 0 then
		notifyUI("ComboLost", { Score = math.round(st.ComboScore * st.ComboMult), Reason = reason })
	end
	st.ComboScore = 0
	st.ComboMult = 1
	st.ComboTimer = 0
	table.clear(st.ComboTricks)
	table.clear(st.RepCounts)
end

function TrickController.EnterAir(
	st: TrickState,
	pos: Vector3,
	isSwitch: boolean,
	moduleType: string?,
	wHeld: boolean?,
	preWindSteer: number?,
	initialSlopePitchDeg: number?
)
	st.RideState = "Airborne"
	st.AirTime = 0
	st.TakeoffY = pos.Y
	st.MaxHeightAboveTakeoff = 0
	st.AccumYaw = 0
	st.AccumPitch = 0
	st.AccumRoll = 0
	st.PitchDeg = 0
	st.RollDeg = 0
	st.NaturalArcPitchDeg = math.clamp(initialSlopePitchDeg or 0, -25, 35)
	st.AirYawVel = -(preWindSteer or 0) * 110
	st.AirPitchVel = 0
	st.AirRollVel = 0
	st.WHeldOnTakeoff = wHeld == true
	table.clear(st.Grabs)
	st.CurrentGrab = nil
	st.IsSwitchTakeoff = isSwitch
	st.UsedModule = moduleType
end

function TrickController.StepComboTimer(st: TrickState, dt: number)
	if st.RideState == "Grounded" and st.ComboScore > 0 then
		st.ComboTimer -= dt
		if st.ComboTimer <= 0 then
			TrickController.BankCombo(st)
		end
	end
	if st.RailCooldown > 0 then
		st.RailCooldown = math.max(0, st.RailCooldown - dt)
	end
end

function TrickController.TrySnapRail(st: TrickState, pos: Vector3, vel: Vector3, discipline: string?): boolean
	if st.RailCooldown > 0 or st.RideState == "Grinding" or st.RideState == "Wipeout" then
		return false
	end
	if vel.Magnitude < PhysicsConfig.Rail.MinEntrySpeed then
		return false
	end
	-- Check near actual ski-sole level (pos - RideHeightOffset)
	local soleQueryPos = pos - Vector3.new(0, 2.55, 0)
	local match = RailMath.FindNearestRail(soleQueryPos, vel, PhysicsConfig.Rail.SnapRadius, st.LastRailModel)
	if not match then
		return false
	end

	if st.RideState == "Airborne" and st.AirTime > 0.35 then
		local telemetry = {
			Discipline = discipline or "Ski",
			AirTime = st.AirTime,
			MaxHeight = st.MaxHeightAboveTakeoff,
			YawDeg = st.AccumYaw,
			PitchDeg = st.AccumPitch,
			RollDeg = st.AccumRoll,
			IsSwitchTakeoff = st.IsSwitchTakeoff,
			IsSwitchLanding = false,
			Grabs = st.Grabs,
			UsedModule = st.UsedModule,
			LandingYawErr = 10,
			LandingPitchErr = math.abs(normalizeAngleDeg(st.PitchDeg)),
			LandingRollErr = math.abs(normalizeAngleDeg(st.RollDeg)),
		}
		local res = TrickRecognizer.Analyze(telemetry)
		if res and not res.IsWipeout then
			st.ComboScore += res.FinalPoints
			st.ComboMult = math.min(TrickConfig.Combo.MaxMultiplier, st.ComboMult + 1)
			table.insert(st.ComboTricks, res.TrickName)
			notifyUI("TrickLanded", res)
			submitTrickRE:FireServer(telemetry)
		end
	end

	st.RideState = "Grinding"
	st.ActiveRail = match.Rail
	st.RailDist = match.DistAlong
	st.RailDir = match.DirSign
	st.RailTime = 0
	st.RailBalance = 0
	st.LastRailModel = match.Rail.Model
	st.PitchDeg = 0
	st.RollDeg = 0
	st.NaturalArcPitchDeg = 0
	notifyUI("GrindStart", { RailType = match.Rail.RailType })
	return true
end

function TrickController.StepRail(
	st: TrickState,
	dt: number,
	vel: Vector3,
	headingYaw: number,
	discipline: string,
	input: any
): (Vector3, Vector3, number, boolean, Vector3)
	local rail = st.ActiveRail
	local rCfg = PhysicsConfig.Rail
	if not rail then
		return Vector3.zero, vel, headingYaw, false, Vector3.yAxis
	end

	st.RailTime += dt
	local speed = math.max(18, vel.Magnitude * math.exp(-rCfg.RailFriction * dt))
	st.RailDist += st.RailDir * speed * dt

	local drift = (math.sin(st.RailTime * 2.8) * 0.55) * rCfg.BalanceDriftRate * dt
	st.RailBalance = math.clamp(st.RailBalance + drift + input.Steer * rCfg.BalanceRecoverRate * dt, -1.25, 1.25)

	local popOff = input.JumpJustPressed
	local endReached = st.RailDist <= 0 or st.RailDist >= rail.TotalLength
	local balanceFail = math.abs(st.RailBalance) > rCfg.MaxBalanceOffset

	local pos, tangent, up = RailMath.SampleSpline(rail, st.RailDist)
	local moveDir = tangent * st.RailDir
	local newVel = moveDir * speed

	if popOff or endReached or balanceFail then
		local grindName = if discipline == "Snowboard"
			then (if math.abs(math.sin(headingYaw - math.atan2(-moveDir.X, -moveDir.Z))) > 0.45 then "Boardslide" else "50-50")
			else (if math.abs(math.sin(headingYaw - math.atan2(-moveDir.X, -moveDir.Z))) > 0.45 then "Slide" else "50-50 Grind")

		if not balanceFail and st.RailTime >= 0.25 then
			local telemetry = {
				Discipline = discipline,
				AirTime = 0,
				MaxHeight = 0,
				YawDeg = 0,
				PitchDeg = 0,
				RollDeg = 0,
				IsSwitchTakeoff = false,
				IsSwitchLanding = false,
				Grabs = {},
				LandingYawErr = 0,
				LandingPitchErr = 0,
				LandingRollErr = 0,
				GrindName = grindName,
				GrindDuration = st.RailTime,
			}
			local res = TrickRecognizer.Analyze(telemetry)
			if res then
				local sig = res.Signature
				local count = (st.RepCounts[sig] or 0) + 1
				st.RepCounts[sig] = count
				local decay = TrickConfig.Combo.RepetitionDecay[math.min(count, #TrickConfig.Combo.RepetitionDecay)]
				local pts = math.round(res.FinalPoints * decay)

				st.ComboScore += pts
				st.ComboMult = math.min(TrickConfig.Combo.MaxMultiplier, st.ComboMult + 1)
				st.ComboTimer = TrickConfig.Combo.ChainWindow
				table.insert(st.ComboTricks, res.TrickName)
				submitTrickRE:FireServer(telemetry)
				notifyUI("TrickLanded", {
					TrickName = res.TrickName,
					FinalPoints = pts,
					LandingGrade = "Clean",
					ComboScore = st.ComboScore,
					ComboMult = st.ComboMult,
				})
			end
		end

		st.ActiveRail = nil
		st.RailCooldown = 0.35
		if popOff then
			newVel += Vector3.new(0, rCfg.PopOutImpulse, 0)
		elseif balanceFail then
			newVel += moveDir:Cross(Vector3.yAxis).Unit * (if st.RailBalance >= 0 then 10 else -10)
		end
		TrickController.EnterAir(st, pos + up * rCfg.RideHeightOffset, false, "Rail", false, 0, 0)
		return pos + up * rCfg.RideHeightOffset, newVel, headingYaw, false, up
	end

	local targetPos = pos + up * rCfg.RideHeightOffset
	return targetPos, newVel, headingYaw, true, up
end

function TrickController.StepAir(
	st: TrickState,
	dt: number,
	pos: Vector3,
	vel: Vector3,
	headingYaw: number,
	discipline: string,
	input: any,
	gearStats: any?
): (Vector3, number)
	local cfg = PhysicsConfig.Disciplines[discipline] or PhysicsConfig.Disciplines.Ski
	local airMult = gearStats and gearStats.Air or 1.0
	-- Compacting body (Tuck or holding Grab) reduces moment of inertia -> faster spin/flip rate!
	local inertiaBoost = if input.Tuck then 1.28 elseif st.CurrentGrab ~= nil then 1.08 else 1.0

	st.AirTime += dt
	st.MaxHeightAboveTakeoff = math.max(st.MaxHeightAboveTakeoff, pos.Y - st.TakeoffY)

	-- Takeoff W-hold guard prevents unintentional frontflips when holding W before takeoff
	local pitchInput = input.Throttle
	if st.WHeldOnTakeoff then
		if pitchInput <= 0.15 then
			st.WHeldOnTakeoff = false
		elseif pitchInput > 0 then
			pitchInput = 0
		end
	end

	-- Simulated rotational moment of inertia: bounded angular acceleration & angular damping when released
	local targetYawVel = -input.Steer * cfg.AirYawRate * airMult * inertiaBoost
	local targetPitchVel = -pitchInput * cfg.AirPitchRate * airMult * inertiaBoost
	local targetRollVel = 0
	if math.abs(input.Steer) > 0.25 and math.abs(pitchInput) > 0.25 then
		targetRollVel = input.Steer * pitchInput * cfg.AirRollRate * airMult
	end

	local yawAccel = if math.abs(input.Steer) > 0.1 then cfg.AirYawAccel else cfg.AirAngularDamping
	local pitchAccel = if math.abs(pitchInput) > 0.1 then cfg.AirPitchAccel else cfg.AirAngularDamping
	local rollAccel = if math.abs(targetRollVel) > 1 then cfg.AirRollAccel else cfg.AirAngularDamping

	st.AirYawVel = moveTowards(st.AirYawVel, targetYawVel, yawAccel * dt)
	st.AirPitchVel = moveTowards(st.AirPitchVel, targetPitchVel, pitchAccel * dt)
	st.AirRollVel = moveTowards(st.AirRollVel, targetRollVel, rollAccel * dt)

	local dYaw = st.AirYawVel * dt
	local dPitch = st.AirPitchVel * dt
	local dRoll = st.AirRollVel * dt

	headingYaw += math.rad(dYaw)
	st.AccumYaw += dYaw
	st.AccumPitch += dPitch
	st.AccumRoll += dRoll
	st.PitchDeg += dPitch
	st.RollDeg += dRoll

	-- Natural flight-arc pitch tracking (skis follow parabolic velocity tangent gently during straight jumps)
	local horizSpeed = Vector3.new(vel.X, 0, vel.Z).Magnitude
	local trajPitchDeg = if horizSpeed > 8 then math.clamp(math.deg(math.atan2(vel.Y, horizSpeed)) * 0.55, -34, 32) else 0
	st.NaturalArcPitchDeg = math.lerp(st.NaturalArcPitchDeg, trajPitchDeg, math.clamp(dt * 4.5, 0, 1))

	-- Progressive landing-spot assist ONLY when descending AND player has released rotation controls
	if math.abs(input.Steer) < 0.08 and math.abs(pitchInput) < 0.08 and st.AirTime > 0.30 then
		local pErr = normalizeAngleDeg(st.PitchDeg)
		local rErr = normalizeAngleDeg(st.RollDeg)
		if math.abs(pErr) < 52 then
			local corrP = -pErr * math.clamp(dt * 6.5, 0, 1)
			st.PitchDeg += corrP
			st.AccumPitch += corrP
		end
		if math.abs(rErr) < 52 then
			local corrR = -rErr * math.clamp(dt * 6.5, 0, 1)
			st.RollDeg += corrR
			st.AccumRoll += corrR
		end

		local horizVel = Vector3.new(vel.X, 0, vel.Z)
		if vel.Y < -4 and horizVel.Magnitude > 10 then
			local moveYaw = math.atan2(-horizVel.X, -horizVel.Z)
			local diffDeg = normalizeAngleDeg(math.deg(headingYaw - moveYaw))
			local targetErr = diffDeg
			if math.abs(diffDeg) > 90 then
				targetErr = normalizeAngleDeg(diffDeg - 180)
			end
			if math.abs(targetErr) < 42 then
				local corrY = -targetErr * math.clamp(dt * 5.5, 0, 1)
				headingYaw += math.rad(corrY)
				st.AccumYaw += corrY
			end
		end
	end

	-- 7 Grabs per discipline
	local grabTable = TrickConfig.Grabs[discipline] or TrickConfig.Grabs.Ski
	local grabDef = if input.ActiveGrabKey then grabTable[input.ActiveGrabKey] else nil
	if grabDef then
		st.CurrentGrab = grabDef.Id
		if not table.find(st.Grabs, grabDef.Id) then
			table.insert(st.Grabs, grabDef.Id)
		end
	else
		st.CurrentGrab = nil
	end

	-- Pure Newtonian projectile gravity + light quadratic/exponential air drag
	vel += Vector3.new(0, -PhysicsConfig.Global.Gravity * dt, 0)
	vel *= math.exp(-PhysicsConfig.Global.AirDrag * dt)

	return vel, headingYaw
end

-- 3-Tier Physical Landing Solver: Quality = f(ski-slope pitch angle, yaw misalignment, normal impact speed)
function TrickController.LandAir(
	st: TrickState,
	vel: Vector3,
	headingYaw: number,
	groundNormal: Vector3,
	discipline: string
): (Vector3, boolean, number)
	local preSpeed = vel.Magnitude
	local horizVel = Vector3.new(vel.X, 0, vel.Z)
	local yawErr = 0
	local isSwitchLanding = false

	if horizVel.Magnitude > 8 then
		local moveYaw = math.atan2(-horizVel.X, -horizVel.Z)
		local diff = math.abs(normalizeAngleDeg(math.deg(headingYaw - moveYaw)))
		if diff > 90 then
			isSwitchLanding = true
			yawErr = math.abs(180 - diff)
		else
			yawErr = diff
		end
	end

	-- Ski-to-slope pitch error (st.PitchDeg is flip angle relative to natural slope-aligned flight arc!)
	local pitchErr = math.abs(normalizeAngleDeg(st.PitchDeg))
	local rollErr = math.abs(normalizeAngleDeg(st.RollDeg))
	local normalImpactSpeed = math.max(0, -vel:Dot(groundNormal))
	local landingImpact = math.clamp((normalImpactSpeed - 8) / 56, 0.15, 1.0)

	local telemetry = {
		Discipline = discipline,
		AirTime = st.AirTime,
		MaxHeight = st.MaxHeightAboveTakeoff,
		YawDeg = st.AccumYaw,
		PitchDeg = st.AccumPitch,
		RollDeg = st.AccumRoll,
		IsSwitchTakeoff = st.IsSwitchTakeoff,
		IsSwitchLanding = isSwitchLanding,
		Grabs = st.Grabs,
		UsedModule = st.UsedModule,
		LandingYawErr = yawErr,
		LandingPitchErr = pitchErr,
		LandingRollErr = rollErr,
	}

	-- Crash threshold: misaligned skis (>58° yaw or >54° pitch/roll) OR extreme flat bottom-out (>125 st/s normal impact)
	local isHardCrash = (yawErr > 58) or (pitchErr > 54) or (rollErr > 54) or (normalImpactSpeed > 125)
	local res = TrickRecognizer.Analyze(telemetry)

	st.PitchDeg = 0
	st.RollDeg = 0
	st.NaturalArcPitchDeg = 0
	st.CurrentGrab = nil

	if isHardCrash or (res and res.IsWipeout) then
		st.RideState = "Wipeout"
		st.WipeoutTimer = PhysicsConfig.Global.WipeoutDuration
		TrickController.FailCombo(st, "Crash!")
		notifyUI("Wipeout", { TrickName = if res then res.TrickName else "Crash Landing" })
		local slideVel = (vel - groundNormal * math.min(0, vel:Dot(groundNormal))) * 0.32
		return slideVel, false, 1.0
	end

	if res then
		local sig = res.Signature
		local count = (st.RepCounts[sig] or 0) + 1
		st.RepCounts[sig] = count
		local decay = TrickConfig.Combo.RepetitionDecay[math.min(count, #TrickConfig.Combo.RepetitionDecay)]
		local pts = math.round(res.FinalPoints * decay)

		st.ComboScore += pts
		st.ComboMult = math.min(TrickConfig.Combo.MaxMultiplier, st.ComboMult + 1)
		st.ComboTimer = TrickConfig.Combo.ChainWindow
		table.insert(st.ComboTricks, res.TrickName)

		submitTrickRE:FireServer(telemetry)
		notifyUI("TrickLanded", {
			TrickName = res.TrickName,
			FinalPoints = pts,
			LandingGrade = res.LandingGrade,
			ComboScore = st.ComboScore,
			ComboMult = st.ComboMult,
		})
	end

	st.RideState = "Grounded"

	-- Project velocity onto landing slope + cambered ski flex energy return (strictly passive: never exceeds 95% of preSpeed!)
	local vSlope = vel - groundNormal * math.min(0, vel:Dot(groundNormal))
	local slopeDir = if vSlope.Magnitude > 0.5 then vSlope.Unit else Vector3.new(-math.sin(headingYaw), 0, -math.cos(headingYaw))

	-- Quality factor in [0..1] from alignment errors (yawErr <= 35 deg is Clean!)
	local alignQuality = 1.0 - math.clamp(math.max(yawErr / 58, pitchErr / 54, rollErr / 54), 0, 1)
	if alignQuality >= 0.40 then
		-- GOOD / CLEAN LANDING: cambered skis absorb normal shock & flex forward down the landing slope (>= 85% speed retained!)
		local camberReturn = normalImpactSpeed * (0.16 * alignQuality)
		local targetSpeed = math.min(preSpeed * (0.89 + 0.06 * alignQuality), vSlope.Magnitude + camberReturn)
		targetSpeed = math.max(targetSpeed, preSpeed * 0.88)
		targetSpeed = math.min(targetSpeed, preSpeed * 0.96) -- Strictly < 100% energy!
		return slopeDir * targetSpeed, isSwitchLanding, landingImpact * 0.75
	else
		-- MEDIUM / SKETCHY LANDING: partial speed loss + deep suspension compression
		local sketchySpeed = vSlope.Magnitude * (0.72 + 0.18 * alignQuality)
		return slopeDir * sketchySpeed, isSwitchLanding, math.min(1.0, landingImpact * 1.25)
	end
end

return TrickController
