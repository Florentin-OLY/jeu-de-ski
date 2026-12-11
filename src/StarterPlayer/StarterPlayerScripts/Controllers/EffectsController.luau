--!strict
-- EffectsController: Snow tracks, powder spray particles, landing bursts, weather snow & dynamic alpine audio

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")

local WorldConfig = require(ReplicatedStorage.Configurations.WorldConfig)

local EffectsController = {}

local soundFolder: Folder
local glideSound: Sound
local windSound: Sound
local grindSound: Sound
local ambienceSound: Sound
local landSound: Sound
local wipeoutSound: Sound
local masterVolume = 0.85

local weatherPart: Part? = nil
local weatherEmitter: ParticleEmitter? = nil
local currentWeather = "Clear Bluebird"

local function createSound(name: string, assetId: string, looped: boolean, vol: number): Sound
	local s = Instance.new("Sound")
	s.Name = name
	s.SoundId = assetId
	s.Looped = looped
	s.Volume = vol
	s.Parent = soundFolder
	return s
end

function EffectsController.Init()
	soundFolder = SoundService:FindFirstChild("FreerideAudio") :: Folder
	if not soundFolder then
		soundFolder = Instance.new("Folder")
		soundFolder.Name = "FreerideAudio"
		soundFolder.Parent = SoundService
	end

	glideSound = createSound("SnowGlide", WorldConfig.Audio.SnowGlide, true, 0)
	windSound = createSound("AltitudeWind", WorldConfig.Audio.AltitudeWind, true, 0.08)
	grindSound = createSound("RailGrind", WorldConfig.Audio.RailGrind, true, 0)
	ambienceSound = createSound("MountainAmbience", WorldConfig.Audio.MountainAmbience, true, 0.14)
	landSound = createSound("SnowLand", WorldConfig.Audio.SnowLand, false, 0.55)
	wipeoutSound = createSound("WipeoutImpact", WorldConfig.Audio.Wipeout, false, 0.7)

	glideSound:Play()
	windSound:Play()
	grindSound:Play()
	ambienceSound:Play()

	-- Dynamic camera-following atmospheric snowfall emitter
	local wp = Instance.new("Part")
	wp.Name = "AlpineWeatherEmitter"
	wp.Size = Vector3.new(90, 2, 90)
	wp.Anchored = true
	wp.CanCollide = false
	wp.CanQuery = false
	wp.CanTouch = false
	wp.Transparency = 1
	wp.Parent = Workspace
	weatherPart = wp

	local pe = Instance.new("ParticleEmitter")
	pe.Name = "Snowfall"
	pe.Color = ColorSequence.new(Color3.fromRGB(245, 250, 255))
	pe.Size = NumberSequence.new(0.22, 0.35)
	pe.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.8),
		NumberSequenceKeypoint.new(0.2, 0.25),
		NumberSequenceKeypoint.new(0.85, 0.3),
		NumberSequenceKeypoint.new(1, 1),
	})
	pe.Lifetime = NumberRange.new(2.2, 3.6)
	pe.Speed = NumberRange.new(12, 22)
	pe.EmissionDirection = Enum.NormalId.Bottom
	pe.SpreadAngle = Vector2.new(25, 25)
	pe.Rate = 0
	pe.Parent = wp
	weatherEmitter = pe
end

function EffectsController.SetMasterVolume(vol: number)
	masterVolume = math.clamp(vol, 0, 1)
end

function EffectsController.SetWeather(weatherName: string)
	currentWeather = weatherName
	if not weatherEmitter then return end
	local atmo = Lighting:FindFirstChildOfClass("Atmosphere")
	if weatherName == "Powder Storm" then
		weatherEmitter.Rate = 240
		weatherEmitter.Speed = NumberRange.new(24, 38)
		if atmo then atmo.Density = 0.38; atmo.Haze = 2.8 end
	elseif weatherName == "Light Snowfall" then
		weatherEmitter.Rate = 95
		weatherEmitter.Speed = NumberRange.new(12, 20)
		if atmo then atmo.Density = 0.28; atmo.Haze = 2.0 end
	elseif weatherName == "Alpine Mist" then
		weatherEmitter.Rate = 18
		if atmo then atmo.Density = 0.42; atmo.Haze = 3.2 end
	else -- Clear Bluebird
		weatherEmitter.Rate = 0
		if atmo then atmo.Density = 0.22; atmo.Haze = 1.4 end
	end
end

function EffectsController.PlayLandBurst(character: Model, grade: string)
	if grade == "Wipeout" then
		wipeoutSound.Volume = 0.75 * masterVolume
		wipeoutSound:Play()
	else
		landSound.Volume = (if grade == "Perfect" then 0.45 else 0.65) * masterVolume
		landSound.PlaybackSpeed = if grade == "Perfect" then 1.08 else 0.92
		landSound:Play()
	end

	local gear = character:FindFirstChild("FreerideGear")
	if not gear then return end
	for _, desc in ipairs(gear:GetDescendants()) do
		if desc:IsA("ParticleEmitter") then
			desc:Emit(if grade == "Wipeout" then 36 else 20)
		end
	end
end

function EffectsController.Update(
	dt: number,
	character: Model?,
	speed: number,
	carveLean: number,
	rideState: string,
	surfaceName: string,
	altitude: number
)
	-- Keep weather snowfall centered above camera
	local cam = Workspace.CurrentCamera
	if weatherPart and cam then
		weatherPart.CFrame = CFrame.new(cam.CFrame.Position + cam.CFrame.LookVector * 28 + Vector3.new(0, 26, 0))
	end

	-- Update dynamic audio
	local spdNorm = math.clamp(speed / 120, 0, 1.3)
	local carveIntensity = math.abs(carveLean)

	if rideState == "Grounded" and speed > 4 then
		local targetVol = (0.10 + spdNorm * 0.32 + carveIntensity * 0.35) * masterVolume
		glideSound.Volume = math.lerp(glideSound.Volume, targetVol, math.clamp(dt * 10, 0, 1))
		glideSound.PlaybackSpeed = math.clamp(0.75 + spdNorm * 0.45 + carveIntensity * 0.25, 0.7, 1.6)
	else
		glideSound.Volume = math.lerp(glideSound.Volume, 0, math.clamp(dt * 12, 0, 1))
	end

	if rideState == "Grinding" then
		grindSound.Volume = math.lerp(grindSound.Volume, 0.55 * masterVolume, math.clamp(dt * 16, 0, 1))
		grindSound.PlaybackSpeed = math.clamp(0.85 + spdNorm * 0.35, 0.8, 1.4)
	else
		grindSound.Volume = math.lerp(grindSound.Volume, 0, math.clamp(dt * 16, 0, 1))
	end

	local altFactor = math.clamp((altitude - 80) / 500, 0, 0.3)
	local windVol = (0.04 + spdNorm * 0.42 + altFactor) * masterVolume
	windSound.Volume = math.lerp(windSound.Volume, windVol, math.clamp(dt * 6, 0, 1))
	windSound.PlaybackSpeed = math.clamp(0.85 + spdNorm * 0.40, 0.8, 1.5)
	ambienceSound.Volume = math.clamp(0.16 - spdNorm * 0.1, 0.03, 0.16) * masterVolume

	-- Update snow trails & spray particles
	if not character then return end
	local gear = character:FindFirstChild("FreerideGear")
	if not gear then return end

	local onSnow = (rideState == "Grounded") and (surfaceName ~= "ResortFloor") and (speed > 6)
	local sprayMult = if surfaceName == "Powder" then 2.2 elseif surfaceName == "Ice" then 0.35 else 1.0
	local sprayRate = if onSnow then math.clamp((speed * 0.38 + carveIntensity * 55) * sprayMult, 0, 95) else 0

	for _, desc in ipairs(gear:GetDescendants()) do
		if desc:IsA("Trail") then
			desc.Enabled = onSnow
		elseif desc:IsA("ParticleEmitter") then
			desc.Rate = sprayRate
		end
	end
end

return EffectsController
