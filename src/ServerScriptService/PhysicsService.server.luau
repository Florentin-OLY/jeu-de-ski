--!strict
-- PhysicsService: Registers CollisionGroups & drives the animated Alpine Chairlift loop

local PhysicsService = game:GetService("PhysicsService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local function registerGroup(name: string)
	local ok = pcall(function()
		PhysicsService:RegisterCollisionGroup(name)
	end)
	return ok
end

registerGroup("Riders")
registerGroup("Equipment")
registerGroup("SnowWorld")
registerGroup("Rails")

-- Riders pass cleanly through each other and equipment never collides with world or riders
PhysicsService:CollisionGroupSetCollidable("Riders", "Riders", false)
PhysicsService:CollisionGroupSetCollidable("Equipment", "Riders", false)
PhysicsService:CollisionGroupSetCollidable("Equipment", "SnowWorld", false)
PhysicsService:CollisionGroupSetCollidable("Equipment", "Rails", false)
PhysicsService:CollisionGroupSetCollidable("Equipment", "Default", false)
PhysicsService:CollisionGroupSetCollidable("Equipment", "Equipment", false)

-- Animate Alpine Chairlift chairs smoothly along Workspace.SkiResorts.Chairlift.Waypoints
local chairSpeed = 24 -- studs/s
local chairLoopConn: RBXScriptConnection? = nil

task.spawn(function()
	while not Workspace:FindFirstChild("SkiResorts") do
		task.wait(0.5)
	end

	local waypoints: { Vector3 } = {}
	local totalDist = 0
	local cumDist: { number } = {}

	local function refreshChairlift()
		local resorts = Workspace:FindFirstChild("SkiResorts")
		local lift = resorts and resorts:FindFirstChild("Chairlift")
		local wpFolder = lift and lift:FindFirstChild("Waypoints")
		local chairsFolder = lift and lift:FindFirstChild("Chairs")
		if not wpFolder or not chairsFolder then return nil end

		local raw = {}
		for _, p in ipairs(wpFolder:GetChildren()) do
			if p:IsA("BasePart") then
				local idx = tonumber(string.match(p.Name, "%d+")) or 0
				table.insert(raw, { Idx = idx, Pos = p.Position })
			end
		end
		table.sort(raw, function(a, b) return a.Idx < b.Idx end)
		if #raw < 2 then return nil end

		table.clear(waypoints)
		table.clear(cumDist)
		totalDist = 0
		for i, item in ipairs(raw) do
			table.insert(waypoints, item.Pos)
			if i == 1 then
				table.insert(cumDist, 0)
			else
				totalDist += (item.Pos - waypoints[i - 1]).Magnitude
				table.insert(cumDist, totalDist)
			end
		end
		-- Close loop back to waypoint 1
		totalDist += (waypoints[1] - waypoints[#waypoints]).Magnitude
		table.insert(waypoints, waypoints[1])
		table.insert(cumDist, totalDist)

		return chairsFolder
	end

	local function sampleLoop(d: number): (Vector3, Vector3)
		d = d % totalDist
		for i = 1, #waypoints - 1 do
			if d <= cumDist[i + 1] or i == #waypoints - 1 then
				local segLen = math.max(0.01, cumDist[i + 1] - cumDist[i])
				local alpha = (d - cumDist[i]) / segLen
				local pos = waypoints[i]:Lerp(waypoints[i + 1], alpha)
				local dir = (waypoints[i + 1] - waypoints[i]).Unit
				return pos, dir
			end
		end
		return waypoints[1], Vector3.zAxis
	end

	local offset = 0
	chairLoopConn = RunService.Heartbeat:Connect(function(dt: number)
		local resorts = Workspace:FindFirstChild("SkiResorts")
		local lift = resorts and resorts:FindFirstChild("Chairlift")
		local chairsFolder = lift and lift:FindFirstChild("Chairs")
		if not chairsFolder then return end

		if #waypoints < 2 then
			refreshChairlift()
			if #waypoints < 2 then return end
		end

		offset = (offset + chairSpeed * dt) % totalDist
		local chairs = chairsFolder:GetChildren()
		local n = #chairs
		if n == 0 then return end

		for i, chair in ipairs(chairs) do
			if chair:IsA("Model") then
				local d = (offset + ((i - 1) / n) * totalDist) % totalDist
				local pos, dir = sampleLoop(d)
				local flatDir = Vector3.new(dir.X, 0, dir.Z)
				if flatDir.Magnitude < 0.01 then flatDir = Vector3.new(0, 0, -1) end
				local cf = CFrame.lookAt(pos, pos + flatDir.Unit)
				chair:PivotTo(cf)
			end
		end
	end)
end)
