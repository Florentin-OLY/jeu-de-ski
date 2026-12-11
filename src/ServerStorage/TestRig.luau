--!strict
-- TestRig: Server-side automated physics test harness (teleports, anti-exploit whitelist, bench control)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local AntiExploitService = require(ServerScriptService:WaitForChild("AntiExploitService"))

local TestRig = {}
local mounted = false

local function resolveGroundSpawn(pos: Vector3, exactY: boolean?, char: Model?): Vector3
	if exactY then
		return pos
	end
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	if char then
		rp.FilterDescendantsInstances = { char }
	end
	rp.IgnoreWater = true
	local hit = Workspace:Raycast(Vector3.new(pos.X, 1400, pos.Z), Vector3.new(0, -1800, 0), rp)
	if hit then
		return Vector3.new(pos.X, hit.Position.Y + 3.2, pos.Z)
	end
	return pos
end

function TestRig.Mount()
	if mounted then
		return
	end
	mounted = true

	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local teleportZoneRE = remotes:WaitForChild("TeleportZone") :: RemoteEvent

	local benchRF = remotes:FindFirstChild("BenchControl") :: RemoteFunction?
	if not benchRF then
		local rf = Instance.new("RemoteFunction")
		rf.Name = "BenchControl"
		rf.Parent = remotes
		benchRF = rf
	end

	(benchRF :: RemoteFunction).OnServerInvoke = function(player: Player, action: string, payload: any)
		if action == "Teleport" and type(payload) == "table" then
			local rawPos: Vector3 = payload.Pos
			local lookAt: Vector3 = payload.LookAt
			local exactY: boolean = payload.ExactY == true
			if typeof(rawPos) ~= "Vector3" or typeof(lookAt) ~= "Vector3" then
				return { Ok = false, Error = "Invalid coordinates" }
			end

			AntiExploitService.WhitelistTeleport(player, 25.0)
			pcall(function()
				player:RequestStreamAroundAsync(Vector3.new(rawPos.X, rawPos.Y, rawPos.Z + 180), 2.0)
			end)
			local char = player.Character
			local spawnPos = resolveGroundSpawn(rawPos, exactY, char)

			if char then
				local hrp = char:FindFirstChild("HumanoidRootPart")
				if hrp and hrp:IsA("BasePart") then
					local dir = lookAt - spawnPos
					local yaw = math.atan2(-dir.X, -dir.Z)
					hrp.AssemblyLinearVelocity = Vector3.zero
					hrp.AssemblyAngularVelocity = Vector3.zero
					hrp.CFrame = CFrame.new(spawnPos) * CFrame.Angles(0, yaw, 0)
				end
			end

			teleportZoneRE:FireClient(player, spawnPos, lookAt)
			return {
				Ok = true,
				SpawnPos = spawnPos,
			}
		elseif action == "Whitelist" then
			AntiExploitService.WhitelistTeleport(player, 30.0)
			return { Ok = true }
		end
		return { Ok = false, Error = "Unknown action" }
	end
end

return TestRig
