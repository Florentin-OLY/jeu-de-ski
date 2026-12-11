--!strict
-- CameraController: Horizon-stable alpine chase camera + close-up inspection framing mode for visual verification

local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local CameraController = {}

local PRESETS = {
	{ Name = "Action", Dist = 14.0, Height = 5.0, LookAhead = 15, BaseFov = 72 },
	{ Name = "Wide", Dist = 19.5, Height = 6.5, LookAhead = 18, BaseFov = 76 },
	{ Name = "Close", Dist = 10.0, Height = 3.8, LookAhead = 10, BaseFov = 70 },
	{ Name = "Cinematic", Dist = 24.0, Height = 7.4, LookAhead = 22, BaseFov = 68 },
}

local presetIdx = 1
local orbitYawOffset = 0
local orbitPitchOffset = 0.14
local isDragging = false
local smoothCamPos = Vector3.new(0, 45, 780)
local smoothLookPos = Vector3.new(0, 30, 720)
local smoothFollowYaw = 0
local smoothRoll = 0
local shakeIntensity = 0
local menuMode = true
local menuAngle = 0
local spectateTarget: Player? = nil
local initialized = false

local function lerpAngle(a: number, b: number, t: number): number
	local diff = (b - a + math.pi) % (2 * math.pi) - math.pi
	return a + diff * t
end

function CameraController.Init()
	if initialized then return end
	initialized = true

	UserInputService.InputBegan:Connect(function(input, gp)
		if gp then return end
		if input.UserInputType == Enum.UserInputType.MouseButton2 then
			isDragging = true
		end
	end)

	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton2 then
			isDragging = false
		end
	end)

	UserInputService.InputChanged:Connect(function(input)
		if isDragging and input.UserInputType == Enum.UserInputType.MouseMovement then
			orbitYawOffset -= input.Delta.X * 0.005
			orbitPitchOffset = math.clamp(orbitPitchOffset + input.Delta.Y * 0.004, -0.25, 0.72)
		elseif input.UserInputType == Enum.UserInputType.MouseWheel then
			PRESETS[presetIdx].Dist = math.clamp(PRESETS[presetIdx].Dist - input.Position.Z * 1.4, 8, 32)
		end
	end)
end

function CameraController.CyclePreset(): string
	presetIdx = (presetIdx % #PRESETS) + 1
	return PRESETS[presetIdx].Name
end

function CameraController.GetPresetName(): string
	return PRESETS[presetIdx].Name
end

function CameraController.SetMenuMode(enabled: boolean)
	menuMode = enabled
end

function CameraController.SetSpectate(target: Player?)
	spectateTarget = target
end

function CameraController.AddShake(amount: number)
	shakeIntensity = math.min(1.6, shakeIntensity + amount)
end

function CameraController.Update(
	dt: number,
	localRoot: BasePart?,
	vel: Vector3,
	headingYaw: number,
	carveLean: number,
	rideState: string,
	discipline: string
)
	local cam = Workspace.CurrentCamera
	if not cam then return end
	cam.CameraType = Enum.CameraType.Scriptable

	local lp = Players.LocalPlayer
	-- Optional relative inspection camera offset for visual QA captures (e.g. side-profile of carving/grabs/skis)
	local inspectOffset = lp and lp:GetAttribute("BenchCamOffset")
	if typeof(inspectOffset) == "Vector3" and localRoot then
		local lookOff = lp:GetAttribute("BenchLookOffset")
		local targetLook = localRoot.Position + (if typeof(lookOff) == "Vector3" then lookOff else Vector3.new(0, -1.0, 0))
		local yawCf = CFrame.new(localRoot.Position) * CFrame.Angles(0, headingYaw, 0)
		local camPos = (yawCf * CFrame.new(inspectOffset)).Position
		cam.CFrame = CFrame.lookAt(camPos, targetLook)
		cam.FieldOfView = 58
		return
	end

	if menuMode then
		menuAngle += dt * 0.14
		local center = Vector3.new(80, 190, 80)
		local radius = 340
		local camPos = center + Vector3.new(math.cos(menuAngle) * radius, 120 + math.sin(menuAngle * 0.7) * 35, math.sin(menuAngle) * radius)
		cam.CFrame = CFrame.lookAt(camPos, Vector3.new(20, 130, -100))
		cam.FieldOfView = 66
		return
	end

	local targetRoot = localRoot
	if spectateTarget and spectateTarget.Character then
		local r = spectateTarget.Character:FindFirstChild("HumanoidRootPart")
		if r and r:IsA("BasePart") then
			targetRoot = r
			vel = r.AssemblyLinearVelocity
		end
	end
	if not targetRoot then return end

	local p = PRESETS[presetIdx]
	local speed = vel.Magnitude

	if not isDragging and speed > 15 then
		orbitYawOffset = math.lerp(orbitYawOffset, 0, math.clamp(dt * 1.8, 0, 1))
	end

	local horizVel = Vector3.new(vel.X, 0, vel.Z)
	local desiredYaw = if horizVel.Magnitude > 10 then math.atan2(-horizVel.X, -horizVel.Z) else headingYaw
	smoothFollowYaw = lerpAngle(smoothFollowYaw, desiredYaw, math.clamp(dt * (if rideState == "Airborne" then 3.5 else 6.5), 0, 1))

	local camYaw = smoothFollowYaw + orbitYawOffset
	local backDir = Vector3.new(math.sin(camYaw), 0, math.cos(camYaw))
	local fwdDir = -backDir

	local sideOffset = if discipline == "Snowboard" then (fwdDir:Cross(Vector3.yAxis).Unit * 1.5) else Vector3.zero
	local airPullback = if rideState == "Airborne" then 2.6 else 0
	local airHeightBoost = if rideState == "Airborne" then 2.0 else 0

	local pitchY = math.sin(orbitPitchOffset) * (p.Dist + airPullback)
	local horizDist = math.cos(orbitPitchOffset) * (p.Dist + airPullback)

	local desiredPos = targetRoot.Position
		+ backDir * horizDist
		+ Vector3.new(0, p.Height + pitchY + airHeightBoost, 0)
		+ sideOffset

	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	rp.FilterDescendantsInstances = { targetRoot.Parent :: Instance }
	local camRay = Workspace:Raycast(targetRoot.Position + Vector3.new(0, 2.2, 0), desiredPos - (targetRoot.Position + Vector3.new(0, 2.2, 0)), rp)
	if camRay then
		desiredPos = camRay.Position + camRay.Normal * 1.4
	end

	local lookAheadDist = math.clamp(speed * 0.14, 4, p.LookAhead)
	local desiredLook = targetRoot.Position + fwdDir * lookAheadDist + Vector3.new(0, 1.2, 0)
	if rideState == "Airborne" and vel.Y < -8 then
		desiredLook += Vector3.new(0, math.clamp(vel.Y * 0.14, -9, 0), 0)
	end

	if (desiredPos - smoothCamPos).Magnitude > 65 then
		smoothCamPos = desiredPos
		smoothLookPos = desiredLook
		smoothFollowYaw = desiredYaw
	else
		smoothCamPos = smoothCamPos:Lerp(desiredPos, math.clamp(dt * 11.5, 0, 1))
		smoothLookPos = smoothLookPos:Lerp(desiredLook, math.clamp(dt * 14.5, 0, 1))
	end

	local targetRoll = if rideState == "Grounded" then math.rad(carveLean * 5.2) else 0
	smoothRoll = math.lerp(smoothRoll, targetRoll, math.clamp(dt * 7.5, 0, 1))

	local shakeOffset = Vector3.zero
	if shakeIntensity > 0.01 then
		shakeOffset = Vector3.new(
			(math.random() - 0.5) * shakeIntensity,
			(math.random() - 0.5) * shakeIntensity,
			0
		)
		shakeIntensity = math.max(0, shakeIntensity - dt * 5.2)
	end

	local baseCf = CFrame.lookAt(smoothCamPos + shakeOffset, smoothLookPos)
	cam.CFrame = baseCf * CFrame.Angles(0, 0, smoothRoll)

	local targetFov = p.BaseFov + math.clamp((speed - 25) * 0.17, 0, 18)
	cam.FieldOfView = math.lerp(cam.FieldOfView, targetFov, math.clamp(dt * 6, 0, 1))
end

return CameraController
