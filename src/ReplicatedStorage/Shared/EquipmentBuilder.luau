--!strict
-- EquipmentBuilder: Constructs detailed 3D Skis, Poles, Snowboards, Helmets, Goggles & Outfits on R15 rigs

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local EquipmentConfig = require(ReplicatedStorage.Configurations.EquipmentConfig)

local EquipmentBuilder = {}

local function makePart(name: string, size: Vector3, color: Color3, material: Enum.Material, parent: Instance): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CollisionGroup = "Equipment"
	p.Parent = parent
	return p
end

local function weld(part0: BasePart, part1: BasePart, c0: CFrame)
	part1.CFrame = part0.CFrame * c0
	local w = Instance.new("WeldConstraint")
	w.Part0 = part0
	w.Part1 = part1
	w.Parent = part1
end

local function motorJoin(name: string, part0: BasePart, part1: BasePart, c0: CFrame): Motor6D
	part1.CFrame = part0.CFrame * c0
	local m = Instance.new("Motor6D")
	m.Name = name
	m.Part0 = part0
	m.Part1 = part1
	m.C0 = c0
	m.C1 = CFrame.identity
	m.Parent = part1
	return m
end

local function attachSnowFX(parentPart: BasePart, trailWidth: number, sideTag: string)
	local a0 = Instance.new("Attachment")
	a0.Name = "TrailA0_" .. sideTag
	a0.Position = Vector3.new(-trailWidth * 0.5, -0.05, 0.8)
	a0.Parent = parentPart

	local a1 = Instance.new("Attachment")
	a1.Name = "TrailA1_" .. sideTag
	a1.Position = Vector3.new(trailWidth * 0.5, -0.05, 0.8)
	a1.Parent = parentPart

	local trail = Instance.new("Trail")
	trail.Name = "SnowTrack_" .. sideTag
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Lifetime = 3.2
	trail.MinLength = 0.4
	trail.MaxLength = 90
	trail.FaceCamera = false
	trail.Color = ColorSequence.new(Color3.fromRGB(205, 222, 238), Color3.fromRGB(235, 244, 255))
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(0.7, 0.55),
		NumberSequenceKeypoint.new(1, 1.0),
	})
	trail.LightEmission = 0.05
	trail.Enabled = false
	trail.Parent = parentPart

	local sprayAtt = Instance.new("Attachment")
	sprayAtt.Name = "SprayAtt_" .. sideTag
	sprayAtt.Position = Vector3.new(0, 0.05, 0.9)
	sprayAtt.Parent = parentPart

	local spray = Instance.new("ParticleEmitter")
	spray.Name = "SnowSpray_" .. sideTag
	spray.Color = ColorSequence.new(Color3.fromRGB(244, 249, 255))
	spray.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.5),
		NumberSequenceKeypoint.new(0.5, 1.6),
		NumberSequenceKeypoint.new(1, 2.4),
	})
	spray.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.15),
		NumberSequenceKeypoint.new(0.65, 0.5),
		NumberSequenceKeypoint.new(1, 1),
	})
	spray.Lifetime = NumberRange.new(0.35, 0.75)
	spray.Speed = NumberRange.new(6, 20)
	spray.SpreadAngle = Vector2.new(38, 38)
	spray.Acceleration = Vector3.new(0, -32, 0)
	spray.Rate = 0
	spray.Enabled = true
	spray.Parent = sprayAtt
end

function EquipmentBuilder.Clear(character: Model)
	local existing = character:FindFirstChild("FreerideGear")
	if existing then
		existing:Destroy()
	end
end

function EquipmentBuilder.ApplyOutfit(character: Model, profile: any)
	local jacket = EquipmentConfig.FindById(EquipmentConfig.Jackets, profile.JacketId or "jacket_slate")
	local pants = EquipmentConfig.FindById(EquipmentConfig.Pants, profile.PantsId or "pants_charcoal")

	local upperParts = { "UpperTorso", "LowerTorso", "LeftUpperArm", "LeftLowerArm", "RightUpperArm", "RightLowerArm" }
	local lowerParts = { "LeftUpperLeg", "LeftLowerLeg", "RightUpperLeg", "RightLowerLeg" }
	local gloveParts = { "LeftHand", "RightHand" }
	local bootParts = { "LeftFoot", "RightFoot" }

	for _, name in ipairs(upperParts) do
		local p = character:FindFirstChild(name)
		if p and p:IsA("BasePart") then
			p.Color = jacket.Color
		end
	end
	for _, name in ipairs(lowerParts) do
		local p = character:FindFirstChild(name)
		if p and p:IsA("BasePart") then
			p.Color = pants.Color
		end
	end
	for _, name in ipairs(gloveParts) do
		local p = character:FindFirstChild(name)
		if p and p:IsA("BasePart") then
			p.Color = Color3.fromRGB(25, 28, 34)
		end
	end
	for _, name in ipairs(bootParts) do
		local p = character:FindFirstChild(name)
		if p and p:IsA("BasePart") then
			p.Color = Color3.fromRGB(32, 36, 44)
		end
	end
end

local function buildSingleSki(gearFolder: Folder, foot: BasePart, sideTag: string, spec: any)
	local skiModel = Instance.new("Model")
	skiModel.Name = "Ski_" .. sideTag
	skiModel.Parent = gearFolder

	local primary = spec.PrimaryColor
	local accent = spec.AccentColor

	-- Sculpted Alpine Ski Boot Shell + Cuff around foot
	local bootShell = makePart("SkiBoot_" .. sideTag, Vector3.new(0.62, 0.56, 1.18), Color3.fromRGB(28, 32, 40), Enum.Material.SmoothPlastic, skiModel)
	weld(foot, bootShell, CFrame.new(0, -foot.Size.Y * 0.5 + 0.24, -0.05))
	local bootBuckle = makePart("BootBuckle_" .. sideTag, Vector3.new(0.66, 0.14, 0.55), accent, Enum.Material.Metal, skiModel)
	weld(bootShell, bootBuckle, CFrame.new(0, 0.12, 0.05))

	-- Main ski body (cambered flat deck) articulated via Motor6D for edging/slope/grab tilt
	local deck = makePart("Deck", Vector3.new(0.54, 0.09, 5.4), primary, Enum.Material.SmoothPlastic, skiModel)
	motorJoin("SkiJoint_" .. sideTag, foot, deck, CFrame.new(0, -foot.Size.Y * 0.5 - 0.12, -0.08))

	-- Steel edges
	local edge = makePart("SteelEdge", Vector3.new(0.58, 0.04, 5.36), Color3.fromRGB(190, 198, 210), Enum.Material.Metal, skiModel)
	weld(deck, edge, CFrame.new(0, -0.025, 0))

	-- Accent graphic inlay
	local stripe = makePart("GraphicStripe", Vector3.new(0.28, 0.10, 4.2), accent, Enum.Material.SmoothPlastic, skiModel)
	weld(deck, stripe, CFrame.new(0, 0.005, 0))

	-- Upturned front twin-tip
	local frontTip = makePart("FrontTip", Vector3.new(0.52, 0.08, 0.94), primary, Enum.Material.SmoothPlastic, skiModel)
	weld(deck, frontTip, CFrame.new(0, 0.16, -3.02) * CFrame.Angles(math.rad(24), 0, 0))

	-- Upturned rear twin-tip
	local rearTip = makePart("RearTip", Vector3.new(0.52, 0.08, 0.82), primary, Enum.Material.SmoothPlastic, skiModel)
	weld(deck, rearTip, CFrame.new(0, 0.13, 2.96) * CFrame.Angles(math.rad(-20), 0, 0))

	-- Ski binding
	local binding = makePart("Binding", Vector3.new(0.42, 0.20, 1.24), Color3.fromRGB(24, 26, 32), Enum.Material.Metal, skiModel)
	weld(deck, binding, CFrame.new(0, 0.12, 0.05))

	attachSnowFX(deck, 0.52, sideTag)
end

local function buildPole(gearFolder: Folder, hand: BasePart, sideTag: string)
	local poleModel = Instance.new("Model")
	poleModel.Name = "Pole_" .. sideTag
	poleModel.Parent = gearFolder

	local shaft = makePart("Shaft", Vector3.new(0.08, 3.6, 0.08), Color3.fromRGB(34, 38, 46), Enum.Material.Metal, poleModel)
	motorJoin("PoleJoint_" .. sideTag, hand, shaft, CFrame.new(0, -0.1, -1.35) * CFrame.Angles(math.rad(76), 0, 0))

	local grip = makePart("Grip", Vector3.new(0.14, 0.48, 0.14), Color3.fromRGB(20, 20, 24), Enum.Material.Rubber, poleModel)
	weld(shaft, grip, CFrame.new(0, 1.55, 0))

	local basket = makePart("Basket", Vector3.new(0.38, 0.06, 0.38), Color3.fromRGB(245, 158, 11), Enum.Material.Plastic, poleModel)
	basket.Shape = Enum.PartType.Cylinder
	weld(shaft, basket, CFrame.new(0, -1.62, 0) * CFrame.Angles(0, 0, math.rad(90)))
end

local function buildSnowboard(gearFolder: Folder, root: BasePart, spec: any, isGoofy: boolean)
	local boardModel = Instance.new("Model")
	boardModel.Name = "SnowboardModel"
	boardModel.Parent = gearFolder

	local primary = spec.PrimaryColor
	local accent = spec.AccentColor
	local stanceAngle = if isGoofy then math.rad(-72) else math.rad(72)

	-- Articulated board deck attached to HumanoidRootPart via Motor6D
	local deck = makePart("Deck", Vector3.new(1.36, 0.10, 4.8), primary, Enum.Material.SmoothPlastic, boardModel)
	motorJoin("BoardJoint", root, deck, CFrame.new(0, -2.92, 0) * CFrame.Angles(0, stanceAngle, 0))

	local edge = makePart("SteelEdge", Vector3.new(1.40, 0.05, 4.75), Color3.fromRGB(195, 205, 218), Enum.Material.Metal, boardModel)
	weld(deck, edge, CFrame.new(0, -0.03, 0))

	local stripe = makePart("GraphicInlay", Vector3.new(0.62, 0.11, 4.0), accent, Enum.Material.SmoothPlastic, boardModel)
	weld(deck, stripe, CFrame.new(0, 0.005, 0))

	local nose = makePart("NoseKick", Vector3.new(1.30, 0.09, 0.92), primary, Enum.Material.SmoothPlastic, boardModel)
	weld(deck, nose, CFrame.new(0, 0.16, -2.76) * CFrame.Angles(math.rad(24), 0, 0))

	local tail = makePart("TailKick", Vector3.new(1.30, 0.09, 0.92), primary, Enum.Material.SmoothPlastic, boardModel)
	weld(deck, tail, CFrame.new(0, 0.16, 2.76) * CFrame.Angles(math.rad(-24), 0, 0))

	local bindFront = makePart("BindingFront", Vector3.new(0.92, 0.24, 0.56), Color3.fromRGB(24, 24, 28), Enum.Material.Metal, boardModel)
	weld(deck, bindFront, CFrame.new(0, 0.15, -1.0) * CFrame.Angles(0, math.rad(14), 0))

	local bindRear = makePart("BindingRear", Vector3.new(0.92, 0.24, 0.56), Color3.fromRGB(24, 24, 28), Enum.Material.Metal, boardModel)
	weld(deck, bindRear, CFrame.new(0, 0.15, 1.0) * CFrame.Angles(0, math.rad(-8), 0))

	attachSnowFX(deck, 1.24, "Board")
end

local function buildHelmetAndGoggles(gearFolder: Folder, head: BasePart, profile: any)
	local helmetSpec = EquipmentConfig.FindById(EquipmentConfig.Helmets, profile.HelmetId or "helmet_matte_black")
	local gogglesSpec = EquipmentConfig.FindById(EquipmentConfig.Goggles, profile.GogglesId or "goggles_ice")

	if not helmetSpec.Hidden then
		-- Tuck only Hat/Hair accessories cleanly under the alpine helmet (keep layered clothing visible)
		local char = head.Parent
		if char then
			for _, acc in ipairs(char:GetChildren()) do
				if acc:IsA("Accessory") and (acc.AccessoryType == Enum.AccessoryType.Hat or acc.AccessoryType == Enum.AccessoryType.Hair) then
					local handle = acc:FindFirstChild("Handle")
					if handle and handle:IsA("BasePart") then
						handle.Transparency = 1
					end
				end
			end
		end

		local shell = makePart("AlpineHelmet", Vector3.new(1.52, 1.06, 1.56), helmetSpec.Color, Enum.Material.SmoothPlastic, gearFolder)
		shell.Shape = Enum.PartType.Ball
		weld(head, shell, CFrame.new(0, 0.28, 0.04))

		local brim = makePart("HelmetVisor", Vector3.new(1.26, 0.12, 0.44), helmetSpec.Color, Enum.Material.SmoothPlastic, gearFolder)
		weld(head, brim, CFrame.new(0, 0.42, -0.64) * CFrame.Angles(math.rad(-12), 0, 0))
	else
		local char = head.Parent
		if char then
			for _, acc in ipairs(char:GetChildren()) do
				if acc:IsA("Accessory") and (acc.AccessoryType == Enum.AccessoryType.Hat or acc.AccessoryType == Enum.AccessoryType.Hair) then
					local handle = acc:FindFirstChild("Handle")
					if handle and handle:IsA("BasePart") then
						handle.Transparency = 0
					end
				end
			end
		end
	end

	-- Tinted Ski/Board Goggles
	local frame = makePart("GoggleFrame", Vector3.new(1.18, 0.38, 0.24), Color3.fromRGB(20, 22, 28), Enum.Material.Rubber, gearFolder)
	weld(head, frame, CFrame.new(0, 0.12, -0.58))

	local lens = makePart("GoggleLens", Vector3.new(1.06, 0.28, 0.12), gogglesSpec.Color, Enum.Material.Glass, gearFolder)
	lens.Reflectance = 0.65
	weld(frame, lens, CFrame.new(0, 0, -0.09))
end

function EquipmentBuilder.Build(character: Model, profile: any)
	EquipmentBuilder.Clear(character)
	local gearFolder = Instance.new("Folder")
	gearFolder.Name = "FreerideGear"
	gearFolder.Parent = character

	EquipmentBuilder.ApplyOutfit(character, profile)

	local discipline = profile.Discipline or "Ski"
	local gearId = if discipline == "Snowboard" then profile.SnowboardId else profile.SkiId
	local spec = EquipmentConfig.GetBoardOrSki(discipline, gearId or "")

	local head = character:FindFirstChild("Head")
	if head and head:IsA("BasePart") then
		buildHelmetAndGoggles(gearFolder, head, profile)
	end

	if discipline == "Snowboard" then
		local root = character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			buildSnowboard(gearFolder, root, spec, profile.Goofy == true)
		end
	else
		local leftFoot = character:FindFirstChild("LeftFoot")
		local rightFoot = character:FindFirstChild("RightFoot")
		local leftHand = character:FindFirstChild("LeftHand")
		local rightHand = character:FindFirstChild("RightHand")

		if leftFoot and leftFoot:IsA("BasePart") then
			buildSingleSki(gearFolder, leftFoot, "L", spec)
		end
		if rightFoot and rightFoot:IsA("BasePart") then
			buildSingleSki(gearFolder, rightFoot, "R", spec)
		end
		if leftHand and leftHand:IsA("BasePart") then
			buildPole(gearFolder, leftHand, "L")
		end
		if rightHand and rightHand:IsA("BasePart") then
			buildPole(gearFolder, rightHand, "R")
		end
	end

	return gearFolder
end

return EquipmentBuilder
