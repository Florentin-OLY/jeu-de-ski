--!strict
-- TrickRecognizer: Pure shared module classifying spins, flips, corks, grabs, grinds & landing grades

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TrickConfig = require(ReplicatedStorage.Configurations.TrickConfig)

local TrickRecognizer = {}

export type Telemetry = {
	Discipline: string,
	AirTime: number,
	MaxHeight: number,
	YawDeg: number,
	PitchDeg: number,
	RollDeg: number,
	IsSwitchTakeoff: boolean,
	IsSwitchLanding: boolean,
	Grabs: { string },
	UsedModule: string?,
	LandingYawErr: number,
	LandingPitchErr: number,
	LandingRollErr: number,
	GrindName: string?,
	GrindDuration: number?,
}

local function matchSpin(absYawDeg: number)
	local best = nil
	for _, s in ipairs(TrickConfig.Spins) do
		if absYawDeg >= s.Deg then
			best = s
		end
	end
	return best
end

function TrickRecognizer.EvaluateLandingGrade(yawErr: number, pitchErr: number, rollErr: number): string
	local grades = TrickConfig.LandingGrades
	if pitchErr > grades.Sketchy.MaxPitchErr or rollErr > grades.Sketchy.MaxRollErr or yawErr > grades.Sketchy.MaxYawErr then
		return "Wipeout"
	end
	if yawErr <= grades.Perfect.MaxYawErr and pitchErr <= grades.Perfect.MaxPitchErr and rollErr <= grades.Perfect.MaxRollErr then
		return "Perfect"
	end
	if yawErr <= grades.Clean.MaxYawErr and pitchErr <= grades.Clean.MaxPitchErr and rollErr <= grades.Clean.MaxRollErr then
		return "Clean"
	end
	return "Sketchy"
end

function TrickRecognizer.ValidateTelemetry(t: Telemetry): (boolean, string?)
	if typeof(t) ~= "table" then
		return false, "Invalid telemetry table"
	end
	if t.Discipline ~= "Ski" and t.Discipline ~= "Snowboard" then
		return false, "Invalid discipline"
	end
	local airTime = tonumber(t.AirTime) or 0
	if airTime ~= airTime or airTime < 0 or airTime > 16 then
		return false, "Invalid airTime"
	end
	if t.GrindName then
		local dur = tonumber(t.GrindDuration) or 0
		if dur ~= dur or dur < 0 or dur > 18 then
			return false, "Invalid grindDuration"
		end
		return true, nil
	end

	local absYaw = math.abs(tonumber(t.YawDeg) or 0)
	local absPitch = math.abs(tonumber(t.PitchDeg) or 0)
	local absRoll = math.abs(tonumber(t.RollDeg) or 0)

	-- Sanity cap: max ~560 deg/s spin, ~480 deg/s flip/roll (with small tolerance)
	if absYaw > (airTime * 620 + 90) or absPitch > (airTime * 540 + 90) or absRoll > (airTime * 540 + 90) then
		return false, "Rotation exceeds physical bounds"
	end
	if type(t.Grabs) == "table" and #t.Grabs > 6 then
		return false, "Too many grabs"
	end
	return true, nil
end

function TrickRecognizer.Analyze(t: Telemetry)
	-- Handle Rail / Box Grind
	if t.GrindName then
		local dur = math.max(0.15, t.GrindDuration or 0.2)
		local pps = 150
		local discGrinds = TrickConfig.Grinds[t.Discipline] or TrickConfig.Grinds.Ski
		for _, g in pairs(discGrinds) do
			if g.Name == t.GrindName then
				pps = g.PointsPerSec
				break
			end
		end
		local basePts = math.round(pps * dur)
		return {
			TrickName = t.GrindName,
			BasePoints = basePts,
			FinalPoints = basePts,
			LandingGrade = "Clean",
			IsWipeout = false,
			Signature = "GRIND:" .. t.GrindName,
			FlipType = nil,
			SpinDeg = 0,
			Grabs = {},
		}
	end

	local absYaw = math.abs(t.YawDeg or 0)
	local absPitch = math.abs(t.PitchDeg or 0)
	local absRoll = math.abs(t.RollDeg or 0)
	local pitchDeg = t.PitchDeg or 0

	local parts = {}
	local basePts = 0
	local signatureParts = {}

	if t.IsSwitchTakeoff then
		table.insert(parts, "Switch")
		table.insert(signatureParts, "SW")
	end

	local spin = matchSpin(absYaw)
	local spinNum = 0
	if spin then
		spinNum = tonumber(spin.Name) or 0
	end

	-- Classify flips & off-axis maneuvers (Cork, Rodeo, Misty, Flatspin)
	local flipCount = math.floor((absPitch + 85) / 340)
	local rollCount = math.floor((absRoll + 85) / 340)
	local flipType: string? = nil

	if flipCount >= 1 or rollCount >= 1 then
		local isOffAxis = (spinNum >= 360 and (absRoll >= 180 or absPitch >= 190)) or (absPitch >= 190 and absRoll >= 180)
		if isOffAxis then
			if pitchDeg < -160 then
				-- Nose-down off-axis: Misty / Cork
				if spinNum >= 720 and flipCount >= 2 then
					flipType = "Double Cork"
					basePts += TrickConfig.Flips.DoubleCork.Points
				elseif absYaw >= 320 then
					flipType = "Cork"
					basePts += TrickConfig.Flips.Cork.Points
				else
					flipType = "Misty"
					basePts += TrickConfig.Flips.Misty.Points
				end
			elseif absRoll >= 220 and absPitch < 180 then
				flipType = "Flatspin"
				basePts += TrickConfig.Flips.Flatspin.Points
			else
				flipType = "Rodeo"
				basePts += TrickConfig.Flips.Rodeo.Points
			end
		elseif absPitch >= absRoll then
			if pitchDeg > 0 then
				if flipCount >= 2 then
					flipType = "Double Backflip"
					basePts += TrickConfig.Flips.DoubleBackflip.Points
				else
					flipType = "Backflip"
					basePts += TrickConfig.Flips.Backflip.Points
				end
			else
				if flipCount >= 2 then
					flipType = "Double Frontflip"
					basePts += TrickConfig.Flips.DoubleFrontflip.Points
				else
					flipType = "Frontflip"
					basePts += TrickConfig.Flips.Frontflip.Points
				end
			end
		else
			-- Barrel roll / Misty-style roll
			flipType = "Flatspin"
			basePts += TrickConfig.Flips.Flatspin.Points
		end
		if flipType then
			table.insert(parts, flipType)
			table.insert(signatureParts, flipType)
		end
	end

	if spin then
		table.insert(parts, spin.Name)
		table.insert(signatureParts, spin.Name)
		basePts += spin.Points
	end

	-- Grabs
	local validGrabs = {}
	local grabTable = TrickConfig.Grabs[t.Discipline] or TrickConfig.Grabs.Ski
	if type(t.Grabs) == "table" then
		local seen = {}
		for _, gId in ipairs(t.Grabs) do
			if not seen[gId] then
				seen[gId] = true
				for _, gDef in pairs(grabTable) do
					if gDef.Id == gId or gDef.Name == gId then
						table.insert(validGrabs, gDef.Name)
						basePts += gDef.Points
						table.insert(signatureParts, gDef.Id)
						break
					end
				end
			end
		end
	end

	if #validGrabs > 0 then
		table.insert(parts, table.concat(validGrabs, " to "))
	end

	-- Plain air credit if huge air without spin/grab
	if #parts == 0 or (#parts == 1 and t.IsSwitchTakeoff) then
		if (t.AirTime or 0) >= 0.65 then
			table.insert(parts, "Straight Air")
			table.insert(signatureParts, "AIR")
			basePts += math.round(45 + (t.AirTime or 0) * 60)
		else
			return nil
		end
	end

	if t.IsSwitchTakeoff or t.IsSwitchLanding then
		basePts = math.round(basePts * TrickConfig.Combo.SwitchBonus)
	end
	if t.UsedModule and TrickConfig.Combo.ModuleBonus[t.UsedModule] then
		basePts = math.round(basePts * TrickConfig.Combo.ModuleBonus[t.UsedModule])
	end

	local grade = TrickRecognizer.EvaluateLandingGrade(
		t.LandingYawErr or 0,
		t.LandingPitchErr or 0,
		t.LandingRollErr or 0
	)
	local gradeData = TrickConfig.LandingGrades[grade]
	local finalPts = math.round(basePts * (gradeData and gradeData.Multiplier or 1.0))

	return {
		TrickName = table.concat(parts, " "),
		BasePoints = basePts,
		FinalPoints = finalPts,
		LandingGrade = grade,
		IsWipeout = (grade == "Wipeout"),
		Signature = table.concat(signatureParts, "+"),
		FlipType = flipType,
		SpinDeg = spinNum,
		Grabs = validGrabs,
	}
end

return TrickRecognizer
