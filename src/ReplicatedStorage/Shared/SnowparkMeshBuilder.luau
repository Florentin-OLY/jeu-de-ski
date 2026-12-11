--!strict
-- SnowparkMeshBuilder: Single-MeshPart mathematical snowpark & slope module generator
-- Uses AssetService:CreateEditableMesh -> CreateMeshPartAsync with CollisionFidelity.PreciseConvexDecomposition
-- Retains live EditableMesh references, UVs & smooth normals so PBR corduroy snow renders crisply with zero Z-fighting.

local AssetService = game:GetService("AssetService")
local CollectionService = game:GetService("CollectionService")

local SnowparkMeshBuilder = {}

-- Keep strong references to live EditableMesh objects while their MeshPart exists in DataModel
local liveMeshes: { [MeshPart]: EditableMesh } = {}

export type RibbonSpec = {
	Name: string,
	Parent: Instance,
	CenterX: number,
	Z0: number,
	Z1: number,
	Slices: number,
	HalfDeckWidth: number,
	BankWidth: number,
	ShellThickness: number?,
	TopY: (z: number) -> number,
	BankToeY: ((z: number) -> number)?,
	Material: Enum.Material?,
	MaterialVariant: string?,
	Color: Color3?,
	SurfaceType: string?,
	Tag: string?,
	YawRad: number?,
	PivotOrigin: Vector3?,
}

local SNOW_COLOR = Color3.fromRGB(232, 240, 250)
local UV_SCALE = 0.085

local function registerEditableMesh(mp: MeshPart, em: EditableMesh)
	liveMeshes[mp] = em
	mp.Destroying:Connect(function()
		local stored = liveMeshes[mp]
		liveMeshes[mp] = nil
		if stored then
			pcall(function()
				stored:Destroy()
			end)
		end
	end)
end

-- Builds a watertight parallel-shell single MeshPart ribbon with integrated left/right sloped snow banks
function SnowparkMeshBuilder.BuildRibbonMesh(spec: RibbonSpec): MeshPart
	local nz = math.max(2, spec.Slices)
	local halfDeck = spec.HalfDeckWidth
	local bankW = math.max(0.5, spec.BankWidth)
	local halfTotal = halfDeck + bankW
	local thick = spec.ShellThickness or 2.4
	local cx = spec.CenterX
	local yaw = spec.YawRad or 0
	local pivot = spec.PivotOrigin or Vector3.new(cx, 0, spec.Z0)
	local cosY = math.cos(yaw)
	local sinY = math.sin(yaw)

	local function toWorld(lx: number, wy: number, lzFromZ0: number): Vector3
		if math.abs(yaw) < 1e-5 then
			return Vector3.new(cx + lx, wy, spec.Z0 + lzFromZ0)
		end
		local wx = pivot.X + lx * cosY - lzFromZ0 * sinY
		local wz = pivot.Z + lx * sinY + lzFromZ0 * cosY
		return Vector3.new(wx, wy, wz)
	end

	local pts = table.create(nz + 1)
	local uvs = table.create(nz + 1)
	local minV = Vector3.new(1e9, 1e9, 1e9)
	local maxV = Vector3.new(-1e9, -1e9, -1e9)
	local xCoords = { -halfTotal, -halfDeck, halfDeck, halfTotal, -halfTotal, -halfDeck, halfDeck, halfTotal }

	for i = 0, nz do
		local u = i / nz
		local z = spec.Z0 + (spec.Z1 - spec.Z0) * u
		local dz = z - spec.Z0
		local ty = spec.TopY(z)
		local gy = if spec.BankToeY then math.min(ty - 0.15, spec.BankToeY(z)) else (ty - bankW * 0.55)
		local row = {
			toWorld(-halfTotal, gy, dz),
			toWorld(-halfDeck, ty, dz),
			toWorld(halfDeck, ty, dz),
			toWorld(halfTotal, gy, dz),
			toWorld(-halfTotal, gy - thick, dz),
			toWorld(-halfDeck, ty - thick, dz),
			toWorld(halfDeck, ty - thick, dz),
			toWorld(halfTotal, gy - thick, dz),
		}
		local uvRow = table.create(8)
		for k = 1, 8 do
			uvRow[k] = Vector2.new(xCoords[k] * UV_SCALE, z * UV_SCALE)
		end
		pts[i] = row
		uvs[i] = uvRow
		for _, v in ipairs(row) do
			minV = Vector3.new(math.min(minV.X, v.X), math.min(minV.Y, v.Y), math.min(minV.Z, v.Z))
			maxV = Vector3.new(math.max(maxV.X, v.X), math.max(maxV.Y, v.Y), math.max(maxV.Z, v.Z))
		end
	end

	local center = (minV + maxV) * 0.5
	local em = AssetService:CreateEditableMesh()
	local rows = {}
	local uvIds = {}
	for i = 0, nz do
		local r = table.create(8)
		local ur = table.create(8)
		for k = 1, 8 do
			r[k] = em:AddVertex(pts[i][k] - center)
			ur[k] = em:AddUV(uvs[i][k])
		end
		rows[i] = r
		uvIds[i] = ur
	end

	local function addTriWithUV(vA: number, vB: number, vC: number, uvA: number, uvB: number, uvC: number)
		local fid = em:AddTriangle(vA, vB, vC)
		em:SetFaceUVs(fid, { uvA, uvB, uvC })
	end

	local function addQuad(rA: { number }, uA: { number }, kA: number, rB: { number }, uB: { number }, kB: number, rC: { number }, uC: { number }, kC: number, rD: { number }, uD: { number }, kD: number)
		addTriWithUV(rA[kA], rB[kB], rC[kC], uA[kA], uB[kB], uC[kC])
		addTriWithUV(rA[kA], rC[kC], rD[kD], uA[kA], uC[kC], uD[kD])
	end

	for i = 0, nz - 1 do
		local r0, r1 = rows[i], rows[i + 1]
		local u0, u1 = uvIds[i], uvIds[i + 1]
		-- Top skiable surface + side-banks (+Y outward normal)
		addQuad(r0, u0, 1, r1, u1, 1, r1, u1, 2, r0, u0, 2)
		addQuad(r0, u0, 2, r1, u1, 2, r1, u1, 3, r0, u0, 3)
		addQuad(r0, u0, 3, r1, u1, 3, r1, u1, 4, r0, u0, 4)
		-- Parallel underside shell (-Y outward normal)
		addQuad(r0, u0, 6, r1, u1, 6, r1, u1, 5, r0, u0, 5)
		addQuad(r0, u0, 7, r1, u1, 7, r1, u1, 6, r0, u0, 6)
		addQuad(r0, u0, 8, r1, u1, 8, r1, u1, 7, r0, u0, 7)
		-- Outer bank edges
		addQuad(r0, u0, 5, r1, u1, 5, r1, u1, 1, r0, u0, 1)
		addQuad(r0, u0, 4, r1, u1, 4, r1, u1, 8, r0, u0, 8)
	end

	local f, uf = rows[0], uvIds[0]
	local b, ub = rows[nz], uvIds[nz]
	for k = 1, 3 do
		addQuad(f, uf, k + 4, f, uf, k, f, uf, k + 1, f, uf, k + 5)
		addQuad(b, ub, k + 5, b, ub, k + 1, b, ub, k, b, ub, k + 4)
	end

	pcall(function()
		em:ResetNormal()
	end)

	local mp = AssetService:CreateMeshPartAsync(Content.fromObject(em), {
		CollisionFidelity = Enum.CollisionFidelity.PreciseConvexDecomposition,
	})
	registerEditableMesh(mp, em)

	mp.Name = spec.Name
	mp.Anchored = true
	mp.CanCollide = true
	mp.CanQuery = true
	mp.CanTouch = true
	mp.CastShadow = true
	mp.Material = spec.Material or Enum.Material.Snow
	if spec.MaterialVariant then
		mp.MaterialVariant = spec.MaterialVariant
	end
	mp.Color = spec.Color or SNOW_COLOR
	mp.Position = center

	if spec.SurfaceType then
		mp:SetAttribute("SurfaceType", spec.SurfaceType)
	end
	if spec.Tag then
		CollectionService:AddTag(mp, spec.Tag)
	end

	mp.Parent = spec.Parent
	return mp
end

export type KickerSpec = {
	Name: string,
	Parent: Instance,
	CenterX: number,
	Z0: number,
	Length: number,
	HalfWidth: number,
	BankWidth: number,
	EntryY: number,
	EntrySlope: number,
	LipAngleDeg: number,
	GroundY: (z: number) -> number,
}

function SnowparkMeshBuilder.BuildKicker(spec: KickerSpec): (MeshPart, number, number)
	local z0 = spec.Z0
	local L = spec.Length
	local z1 = z0 + L
	local s0 = spec.EntrySlope
	local s1 = math.tan(math.rad(spec.LipAngleDeg))
	local function kickerY(z: number): number
		local u = math.clamp((z - z0) / L, 0, 1)
		return spec.EntryY + s0 * (z - z0) + (s1 - s0) * L * (u ^ 2.65) / 2.65
	end

	local lipY = kickerY(z1)
	local mp = SnowparkMeshBuilder.BuildRibbonMesh({
		Name = spec.Name,
		Parent = spec.Parent,
		CenterX = spec.CenterX,
		Z0 = z0,
		Z1 = z1,
		Slices = math.clamp(math.round(L * 0.9), 24, 56),
		HalfDeckWidth = spec.HalfWidth,
		BankWidth = spec.BankWidth,
		ShellThickness = 2.4,
		TopY = kickerY,
		BankToeY = function(z) return spec.GroundY(z) - 0.8 end,
		Material = Enum.Material.Snow,
		MaterialVariant = "AlpineCorduroySnow",
		Color = Color3.fromRGB(234, 242, 252),
		SurfaceType = "Kicker",
		Tag = "Kicker",
	})

	for _, side in ipairs({ -1, 1 }) do
		local line = Instance.new("Part")
		line.Name = "TakeoffGuide_" .. tostring(side)
		line.Size = Vector3.new(0.35, 0.05, L * 0.72)
		line.Anchored = true
		line.CanCollide = false
		line.CanQuery = false
		line.CanTouch = false
		line.CastShadow = false
		line.Material = Enum.Material.SmoothPlastic
		line.Color = Color3.fromRGB(14, 165, 233)
		local za = z0 + L * 0.22
		local zb = z0 + L * 0.94
		local sx = spec.CenterX + side * (spec.HalfWidth - 1.2)
		local pA = Vector3.new(sx, kickerY(za) + 0.04, za)
		local pB = Vector3.new(sx, kickerY(zb) + 0.04, zb)
		line.Size = Vector3.new(0.35, 0.04, (pB - pA).Magnitude)
		line.CFrame = CFrame.lookAt((pA + pB) * 0.5, pB)
		line.Parent = spec.Parent
	end

	return mp, z1, lipY
end

export type LandingSpec = {
	Name: string,
	Parent: Instance,
	CenterX: number,
	ZStart: number,
	KnuckleLen: number,
	LandingLen: number,
	FlareLen: number,
	HalfWidth: number,
	BankWidth: number,
	LandingSlopeDeg: number,
	RunoutSlope: number,
	EndGroundY: number,
	GroundY: (z: number) -> number,
}

function SnowparkMeshBuilder.BuildLanding(spec: LandingSpec): (MeshPart, (number) -> number)
	local z0 = spec.ZStart
	local zKnuckle = z0 + spec.KnuckleLen
	local zFlare = zKnuckle + spec.LandingLen
	local zEnd = zFlare + spec.FlareLen

	local sRun = spec.RunoutSlope
	local sLand = -math.tan(math.rad(spec.LandingSlopeDeg))
	local sTable = -0.10

	local yFlare = spec.EndGroundY + sRun * (zFlare - zEnd) - (sLand - sRun) * (spec.FlareLen / 3)
	local yKnuckle = yFlare + sLand * (zKnuckle - zFlare)

	local function landingY(z: number): number
		if z >= zFlare then
			local u = math.clamp((z - zFlare) / spec.FlareLen, 0, 1)
			return spec.EndGroundY + sRun * (z - zEnd) - (sLand - sRun) * (spec.FlareLen / 3) * ((1 - u) ^ 3)
		elseif z >= zKnuckle then
			return yFlare + sLand * (z - zFlare)
		else
			local u = math.clamp((z - z0) / spec.KnuckleLen, 0, 1)
			return yKnuckle + sLand * (z - zKnuckle) - (sTable - sLand) * (spec.KnuckleLen * 0.5) * ((1 - u) ^ 2)
		end
	end

	local totalLen = zEnd - z0
	local mp = SnowparkMeshBuilder.BuildRibbonMesh({
		Name = spec.Name,
		Parent = spec.Parent,
		CenterX = spec.CenterX,
		Z0 = z0,
		Z1 = zEnd,
		Slices = math.clamp(math.round(totalLen * 0.65), 32, 72),
		HalfDeckWidth = spec.HalfWidth,
		BankWidth = spec.BankWidth,
		ShellThickness = 2.6,
		TopY = landingY,
		BankToeY = function(z) return math.min(landingY(z) - 0.3, spec.GroundY(z) - 0.8) end,
		Material = Enum.Material.Snow,
		MaterialVariant = "AlpineCorduroySnow",
		Color = SNOW_COLOR,
		SurfaceType = "Landing",
		Tag = "Landing",
	})

	return mp, landingY
end

export type HalfpipeSpec = {
	Name: string,
	Parent: Instance,
	CenterX: number,
	Z0: number,
	Z1: number,
	Slices: number,
	FlatBottomHalfWidth: number,
	WallRadius: number,
	DeckWidth: number,
	OuterBankWidth: number,
	FloorY: (z: number) -> number,
}

function SnowparkMeshBuilder.BuildHalfpipe(spec: HalfpipeSpec): MeshPart
	local nz = math.max(8, spec.Slices)
	local flatHW = spec.FlatBottomHalfWidth
	local R = spec.WallRadius
	local deckW = spec.DeckWidth
	local outerW = spec.OuterBankWidth

	local profX = {}
	local profDY = {}
	table.insert(profX, -(flatHW + R + deckW + outerW)); table.insert(profDY, -2.0)
	table.insert(profX, -(flatHW + R + deckW)); table.insert(profDY, R)
	for step = 7, 0, -1 do
		local th = (step / 7) * (math.pi * 0.5)
		table.insert(profX, -flatHW - R * math.sin(th))
		table.insert(profDY, R - R * math.cos(th))
	end
	for step = 0, 7 do
		local th = (step / 7) * (math.pi * 0.5)
		table.insert(profX, flatHW + R * math.sin(th))
		table.insert(profDY, R - R * math.cos(th))
	end
	table.insert(profX, flatHW + R + deckW); table.insert(profDY, R)
	table.insert(profX, flatHW + R + deckW + outerW); table.insert(profDY, -2.0)

	local nCols = #profX
	local ptsTop = table.create(nz + 1)
	local ptsBot = table.create(nz + 1)
	local minV = Vector3.new(1e9, 1e9, 1e9)
	local maxV = Vector3.new(-1e9, -1e9, -1e9)

	for iz = 0, nz do
		local z = spec.Z0 + (spec.Z1 - spec.Z0) * (iz / nz)
		local fy = spec.FloorY(z)
		local rT = table.create(nCols)
		local rB = table.create(nCols)
		for k = 1, nCols do
			local vt = Vector3.new(spec.CenterX + profX[k], fy + profDY[k], z)
			local vb = Vector3.new(vt.X, vt.Y - 2.6, vt.Z)
			rT[k] = vt
			rB[k] = vb
			minV = Vector3.new(math.min(minV.X, vb.X), math.min(minV.Y, vb.Y), math.min(minV.Z, vb.Z))
			maxV = Vector3.new(math.max(maxV.X, vt.X), math.max(maxV.Y, vt.Y), math.max(maxV.Z, vt.Z))
		end
		ptsTop[iz] = rT
		ptsBot[iz] = rB
	end

	local center = (minV + maxV) * 0.5
	local em = AssetService:CreateEditableMesh()
	local rows = {}
	local uvRows = {}
	for iz = 0, nz do
		local z = spec.Z0 + (spec.Z1 - spec.Z0) * (iz / nz)
		local tIds = table.create(nCols)
		local bIds = table.create(nCols)
		local uIds = table.create(nCols)
		for k = 1, nCols do
			tIds[k] = em:AddVertex(ptsTop[iz][k] - center)
			bIds[k] = em:AddVertex(ptsBot[iz][k] - center)
			uIds[k] = em:AddUV(Vector2.new(profX[k] * UV_SCALE, z * UV_SCALE))
		end
		rows[iz] = { top = tIds, bot = bIds }
		uvRows[iz] = uIds
	end

	local function addQ(vA: number, vB: number, vC: number, vD: number, uA: number, uB: number, uC: number, uD: number)
		local f1 = em:AddTriangle(vA, vB, vC)
		em:SetFaceUVs(f1, { uA, uB, uC })
		local f2 = em:AddTriangle(vA, vC, vD)
		em:SetFaceUVs(f2, { uA, uC, uD })
	end

	for iz = 0, nz - 1 do
		local r0, r1 = rows[iz], rows[iz + 1]
		local u0, u1 = uvRows[iz], uvRows[iz + 1]
		for k = 1, nCols - 1 do
			addQ(r0.top[k], r1.top[k], r1.top[k + 1], r0.top[k + 1], u0[k], u1[k], u1[k + 1], u0[k + 1])
			addQ(r0.bot[k + 1], r1.bot[k + 1], r1.bot[k], r0.bot[k], u0[k + 1], u1[k + 1], u1[k], u0[k])
		end
		addQ(r0.bot[1], r1.bot[1], r1.top[1], r0.top[1], u0[1], u1[1], u1[1], u0[1])
		addQ(r0.top[nCols], r1.top[nCols], r1.bot[nCols], r0.bot[nCols], u0[nCols], u1[nCols], u1[nCols], u0[nCols])
	end
	for k = 1, nCols - 1 do
		local u0, uN = uvRows[0], uvRows[nz]
		addQ(rows[0].bot[k], rows[0].top[k], rows[0].top[k + 1], rows[0].bot[k + 1], u0[k], u0[k], u0[k + 1], u0[k + 1])
		addQ(rows[nz].bot[k + 1], rows[nz].top[k + 1], rows[nz].top[k], rows[nz].bot[k], uN[k + 1], uN[k + 1], uN[k], uN[k])
	end

	pcall(function()
		em:ResetNormal()
	end)

	local mp = AssetService:CreateMeshPartAsync(Content.fromObject(em), {
		CollisionFidelity = Enum.CollisionFidelity.PreciseConvexDecomposition,
	})
	registerEditableMesh(mp, em)

	mp.Name = spec.Name
	mp.Anchored = true
	mp.CanCollide = true
	mp.CanQuery = true
	mp.CastShadow = true
	mp.Material = Enum.Material.Snow
	mp.MaterialVariant = "AlpineCorduroySnow"
	mp.Color = SNOW_COLOR
	mp.Position = center
	mp:SetAttribute("SurfaceType", "Halfpipe")
	CollectionService:AddTag(mp, "Halfpipe")
	mp.Parent = spec.Parent
	return mp
end

export type RailSpec = {
	Name: string,
	Parent: Instance,
	CenterX: number,
	ZEntryStart: number,
	EntryLen: number,
	RailLen: number,
	RailWidth: number,
	RailHeightAboveGround: number,
	RailType: string,
	GroundY: (z: number) -> number,
	GroundSlope: number,
}

function SnowparkMeshBuilder.BuildGrindRail(spec: RailSpec): Model
	local model = Instance.new("Model")
	model.Name = spec.Name
	model:SetAttribute("RailType", spec.RailType)
	CollectionService:AddTag(model, "Grindable")
	model.Parent = spec.Parent

	local z0 = spec.ZEntryStart
	local z1 = z0 + spec.EntryLen
	local yTarget = spec.GroundY(z1) + spec.RailHeightAboveGround - 0.15

	local function rampY(z: number): number
		local u = math.clamp((z - z0) / spec.EntryLen, 0, 1)
		local h = 3 * u * u - 2 * u * u * u
		return spec.GroundY(z) + (yTarget - spec.GroundY(z1)) * h
	end

	SnowparkMeshBuilder.BuildRibbonMesh({
		Name = "EntryRampMesh",
		Parent = model,
		CenterX = spec.CenterX,
		Z0 = z0,
		Z1 = z1 + 0.6,
		Slices = 18,
		HalfDeckWidth = math.max(3.5, spec.RailWidth * 1.6),
		BankWidth = 3.5,
		ShellThickness = 1.8,
		TopY = rampY,
		BankToeY = function(z) return spec.GroundY(z) - 0.5 end,
		Material = Enum.Material.Snow,
		MaterialVariant = "AlpineCorduroySnow",
		Color = SNOW_COLOR,
	})

	local zRailStart = z1 + 0.4
	local zRailEnd = zRailStart + spec.RailLen
	local zMid = (zRailStart + zRailEnd) * 0.5
	local yStart = spec.GroundY(zRailStart) + spec.RailHeightAboveGround
	local yEnd = spec.GroundY(zRailEnd) + spec.RailHeightAboveGround
	local dir = Vector3.new(0, yEnd - yStart, zRailEnd - zRailStart)
	local actualLen = dir.Magnitude
	local pitch = math.asin((yEnd - yStart) / actualLen)

	local deck = Instance.new("Part")
	deck.Name = "RailDeck"
	local deckThick = if spec.RailType == "Box" then 0.55 else 0.36
	deck.Size = Vector3.new(spec.RailWidth, deckThick, actualLen)
	deck.Anchored = true
	deck.CanCollide = true
	deck.CanQuery = true
	deck.Material = if spec.RailType == "Box" then Enum.Material.SmoothPlastic else Enum.Material.Metal
	deck.Color = if spec.RailType == "Box" then Color3.fromRGB(30, 41, 59) else Color3.fromRGB(226, 232, 240)
	pcall(function()
		deck.CollisionGroup = "Rails"
	end)
	deck.CFrame = CFrame.new(spec.CenterX, (yStart + yEnd) * 0.5 - deckThick * 0.5, zMid) * CFrame.Angles(-pitch, 0, 0)
	deck.Parent = model

	if spec.RailType == "Box" then
		for _, side in ipairs({ -1, 1 }) do
			local trim = Instance.new("Part")
			trim.Name = "CopingEdge"
			trim.Size = Vector3.new(0.14, deckThick + 0.02, actualLen)
			trim.Anchored = true
			trim.CanCollide = false
			trim.CanQuery = false
			trim.Material = Enum.Material.Metal
			trim.Color = Color3.fromRGB(56, 189, 248)
			trim.CFrame = deck.CFrame * CFrame.new(side * (spec.RailWidth * 0.5), 0, 0)
			trim.Parent = model
		end
	end

	local numPosts = math.max(2, math.floor(spec.RailLen / 18) + 1)
	for i = 0, numPosts - 1 do
		local u = i / math.max(1, numPosts - 1)
		local zp = zRailStart + 2 + (spec.RailLen - 4) * u
		local gy = spec.GroundY(zp)
		local ty = gy + spec.RailHeightAboveGround - deckThick
		local ph = math.max(0.5, ty - gy + 0.8)
		local post = Instance.new("Part")
		post.Name = "Post_" .. tostring(i + 1)
		post.Size = Vector3.new(0.32, ph, 0.32)
		post.Anchored = true
		post.CanCollide = false
		post.CanQuery = false
		post.Material = Enum.Material.Metal
		post.Color = Color3.fromRGB(51, 65, 85)
		post.Position = Vector3.new(spec.CenterX, gy + ph * 0.5 - 0.6, zp)
		post.Parent = model
	end

	local nNodes = 5
	for i = 1, nNodes do
		local u = (i - 1) / (nNodes - 1)
		local localZ = -actualLen * 0.5 + actualLen * u
		local att = Instance.new("Attachment")
		att.Name = "Node" .. tostring(i)
		att.Position = Vector3.new(0, deckThick * 0.5 + 0.04, localZ)
		att.Parent = deck
	end

	model.PrimaryPart = deck
	return model
end

return SnowparkMeshBuilder
