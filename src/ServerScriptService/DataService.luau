--!strict
-- DataService: Safe DataStoreService persistence with automatic in-memory fallback for unpublished Studio places

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")

local DataService = {}

local STORE_NAME = "FREERIDE_Profile_v1"
local profileStore: DataStore? = nil
local useMemoryFallback = false

do
	local ok, store = pcall(function()
		return DataStoreService:GetDataStore(STORE_NAME)
	end)
	if ok and store then
		profileStore = store
	else
		useMemoryFallback = true
	end
end

local profiles: { [number]: any } = {}
local dirty: { [number]: boolean } = {}

local function createDefaultProfile()
	return {
		Level = 1,
		XP = 0,
		Credits = 500,
		Discipline = "Ski",
		Goofy = false,
		SkiId = "ski_starter",
		SnowboardId = "board_starter",
		JacketId = "jacket_slate",
		PantsId = "pants_charcoal",
		HelmetId = "helmet_matte_black",
		GogglesId = "goggles_ice",
		OwnedItems = {
			ski_starter = true,
			board_starter = true,
			jacket_slate = true,
			pants_charcoal = true,
			helmet_matte_black = true,
			goggles_ice = true,
		},
		DiscoveredZones = {},
		Records = {
			TotalScore = 0,
			BestCombo = 0,
			BestRun = 0,
			BestBigAir = 0,
			BestHalfpipe = 0,
			BestSlopestyle = 0,
			BestSlalomTime = 0,
			TopSpeedKmh = 0,
			GrindsCompleted = 0,
		},
		CompletedChallenges = {},
		DailyDayKey = os.date("!%Y-%m-%d"),
		DailyProgress = {
			Tricks = 0,
			Score = 0,
		},
	}
end

local function mergeDefaults(saved: any)
	local def = createDefaultProfile()
	if type(saved) ~= "table" then
		return def
	end
	for k, v in pairs(def) do
		if saved[k] == nil then
			saved[k] = v
		elseif type(v) == "table" and type(saved[k]) == "table" then
			for subK, subV in pairs(v) do
				if saved[k][subK] == nil then
					saved[k][subK] = subV
				end
			end
		end
	end
	-- Reset daily progress if new UTC day
	local today = os.date("!%Y-%m-%d")
	if saved.DailyDayKey ~= today then
		saved.DailyDayKey = today
		saved.DailyProgress = { Tricks = 0, Score = 0 }
	end
	return saved
end

function DataService.LoadProfile(player: Player)
	local uid = player.UserId
	local key = "player_" .. tostring(uid)

	if not useMemoryFallback and profileStore then
		for attempt = 1, 3 do
			local ok, result = pcall(function()
				return (profileStore :: DataStore):GetAsync(key)
			end)
			if ok then
				local p = mergeDefaults(result)
				profiles[uid] = p
				dirty[uid] = false
				return p
			end
			-- If Studio API access is disabled, switch cleanly to memory fallback
			if string.find(tostring(result), "Studio") or string.find(tostring(result), "API") or string.find(tostring(result), "502") then
				useMemoryFallback = true
				break
			end
			task.wait(0.4 * attempt)
		end
	end

	local p = createDefaultProfile()
	profiles[uid] = p
	dirty[uid] = false
	return p
end

function DataService.GetProfile(player: Player)
	return profiles[player.UserId]
end

function DataService.MarkDirty(player: Player)
	dirty[player.UserId] = true
end

function DataService.SaveProfile(player: Player): boolean
	local uid = player.UserId
	local p = profiles[uid]
	if not p or useMemoryFallback or not profileStore then
		return false
	end
	if not dirty[uid] then
		return true
	end

	local key = "player_" .. tostring(uid)
	for attempt = 1, 3 do
		local ok = pcall(function()
			(profileStore :: DataStore):SetAsync(key, p)
		end)
		if ok then
			dirty[uid] = false
			return true
		end
		task.wait(0.35 * attempt)
	end
	return false
end

function DataService.UnloadProfile(player: Player)
	DataService.SaveProfile(player)
	profiles[player.UserId] = nil
	dirty[player.UserId] = nil
end

-- Periodic auto-save & BindToClose safety
task.spawn(function()
	while true do
		task.wait(120)
		for _, p in ipairs(Players:GetPlayers()) do
			DataService.SaveProfile(p)
		end
	end
end)

game:BindToClose(function()
	for _, p in ipairs(Players:GetPlayers()) do
		DataService.SaveProfile(p)
	end
end)

return DataService
