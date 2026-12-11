--!strict
-- TestRigService: Mounts ServerStorage.TestRig immediately for automated Play Mode benchmarks

local ServerStorage = game:GetService("ServerStorage")
local rigModule = ServerStorage:FindFirstChild("TestRig")
if rigModule and rigModule:IsA("ModuleScript") then
	local TestRig = require(rigModule)
	TestRig.Mount()
end
