--!strict
-- RailMath: StreamingEnabled-safe discovery of CollectionService "Grindable" rails/boxes & 3D polyline splines

local CollectionService = game:GetService("CollectionService")

local RailMath = {}

export type RailData = {
	Model: Instance,
	RailType: string,
	Points: { Vector3 },
	Distances: { number },
	TotalLength: number,
}

local railCache: { [Instance]: RailData } = {}

local function buildRailFromInstance(inst: Instance): RailData?
	local rawNodes: { { Index: number, Pos: Vector3 } } = {}
	for _, desc in ipairs(inst:GetDescendants()) do
		if desc:IsA("Attachment") and string.sub(desc.Name, 1, 4) == "Node" then
			local idx = tonumber(string.sub(desc.Name, 5)) or 0
			if idx > 0 then
				table.insert(rawNodes, { Index = idx, Pos = desc.WorldPosition })
			end
		end
	end

	if #rawNodes < 2 then
		return nil
	end

	table.sort(rawNodes, function(a, b)
		return a.Index < b.Index
	end)

	local points: { Vector3 } = {}
	local distances: { number } = {}
	local total = 0

	for i, n in ipairs(rawNodes) do
		table.insert(points, n.Pos)
		if i == 1 then
			table.insert(distances, 0)
		else
			total += (n.Pos - points[i - 1]).Magnitude
			table.insert(distances, total)
		end
	end

	if total < 2 then
		return nil
	end

	local railType = inst:GetAttribute("RailType") or "Rail"
	return {
		Model = inst,
		RailType = tostring(railType),
		Points = points,
		Distances = distances,
		TotalLength = total,
	}
end

function RailMath.Refresh()
	table.clear(railCache)
end

CollectionService:GetInstanceRemovedSignal("Grindable"):Connect(function(inst)
	railCache[inst] = nil
end)

function RailMath.SampleSpline(rail: RailData, dist: number)
	local d = math.clamp(dist, 0, rail.TotalLength)
	local pts = rail.Points
	local dists = rail.Distances

	for i = 1, #pts - 1 do
		local d0 = dists[i]
		local d1 = dists[i + 1]
		if d <= d1 or i == #pts - 1 then
			local segLen = math.max(0.001, d1 - d0)
			local alpha = math.clamp((d - d0) / segLen, 0, 1)
			local pos = pts[i]:Lerp(pts[i + 1], alpha)
			local tangent = (pts[i + 1] - pts[i]).Unit
			local right = tangent:Cross(Vector3.yAxis)
			if right.Magnitude < 0.01 then
				right = Vector3.xAxis
			else
				right = right.Unit
			end
			local up = right:Cross(tangent).Unit
			return pos, tangent, up
		end
	end

	return pts[1], (pts[2] - pts[1]).Unit, Vector3.yAxis
end

local function closestPointOnSegment(p: Vector3, a: Vector3, b: Vector3): (Vector3, number)
	local ab = b - a
	local lenSq = ab:Dot(ab)
	if lenSq < 0.0001 then
		return a, 0
	end
	local t = math.clamp((p - a):Dot(ab) / lenSq, 0, 1)
	return a + ab * t, t
end

function RailMath.FindNearestRail(pos: Vector3, vel: Vector3, maxDist: number, ignoreModel: Instance?)
	local horizVel = Vector3.new(vel.X, 0, vel.Z)
	if horizVel.Magnitude <= 5 then
		return nil
	end

	local bestRail: RailData? = nil
	local bestDistAlong = 0
	local bestDistance = maxDist
	local bestPos = pos
	local bestTangent = Vector3.zAxis

	for _, inst in ipairs(CollectionService:GetTagged("Grindable")) do
		if inst ~= ignoreModel and inst.Parent ~= nil then
			-- Fast bounding check before building/reading spline nodes (StreamingEnabled safe!)
			local approxPos: Vector3? = nil
			if inst:IsA("Model") then
				approxPos = inst:GetPivot().Position
			elseif inst:IsA("BasePart") then
				approxPos = inst.Position
			end
			if approxPos and (approxPos - pos).Magnitude < 160 then
				local rail = railCache[inst]
				if not rail then
					rail = buildRailFromInstance(inst)
					if rail then
						railCache[inst] = rail
					end
				end
				if rail then
					local pts = rail.Points
					local dists = rail.Distances
					for i = 1, #pts - 1 do
						local cp, t = closestPointOnSegment(pos, pts[i], pts[i + 1])
						local d = (pos - cp).Magnitude
						if d < bestDistance then
							local segDir = (pts[i + 1] - pts[i]).Unit
							bestDistance = d
							bestRail = rail
							bestPos = cp
							bestDistAlong = dists[i] + t * (dists[i + 1] - dists[i])
							bestTangent = segDir
						end
					end
				end
			end
		end
	end

	if not bestRail then
		return nil
	end

	local dirSign = if vel:Dot(bestTangent) >= 0 then 1 else -1
	return {
		Rail = bestRail,
		DistAlong = bestDistAlong,
		DirSign = dirSign,
		Point = bestPos,
		Tangent = bestTangent * dirSign,
	}
end

return RailMath
