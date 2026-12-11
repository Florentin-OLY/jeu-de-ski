--!strict
-- EquipmentConfig: Balanced skis, snowboards, outfits, helmets, goggles & patterns

local EquipmentConfig = {}

EquipmentConfig.Skis = {
	{
		Id = "ski_starter",
		Name = "Alpine Carver 92",
		Brand = "NORDKAMM",
		Style = "All-Mountain",
		PrimaryColor = Color3.fromRGB(34, 42, 56),
		AccentColor = Color3.fromRGB(56, 189, 248),
		Pattern = "TwinStripe",
		Cost = 0,
		UnlockLevel = 1,
		Stats = { Speed = 1.00, Carve = 1.02, Pop = 0.98, Air = 1.00 },
	},
	{
		Id = "ski_park",
		Name = "Kinetic Twin 98",
		Brand = "KINETIC",
		Style = "Freestyle Park",
		PrimaryColor = Color3.fromRGB(26, 30, 38),
		AccentColor = Color3.fromRGB(245, 158, 11),
		Pattern = "DiagonalSlash",
		Cost = 450,
		UnlockLevel = 2,
		Stats = { Speed = 0.98, Carve = 0.98, Pop = 1.05, Air = 1.04 },
	},
	{
		Id = "ski_powder",
		Name = "Glacier Soul 112",
		Brand = "APEX",
		Style = "Freeride Powder",
		PrimaryColor = Color3.fromRGB(20, 83, 98),
		AccentColor = Color3.fromRGB(167, 243, 208),
		Pattern = "AlpineTopo",
		Cost = 950,
		UnlockLevel = 4,
		Stats = { Speed = 1.02, Carve = 1.04, Pop = 0.97, Air = 1.01 },
	},
	{
		Id = "ski_race",
		Name = "Veloce GS Pro",
		Brand = "VELOCE",
		Style = "Slalom & Speed",
		PrimaryColor = Color3.fromRGB(185, 28, 28),
		AccentColor = Color3.fromRGB(248, 250, 252),
		Pattern = "RaceChevron",
		Cost = 1400,
		UnlockLevel = 6,
		Stats = { Speed = 1.06, Carve = 1.05, Pop = 0.95, Air = 0.97 },
	},
	{
		Id = "ski_carbon",
		Name = "Obsidian Carbon X",
		Brand = "FREERIDE",
		Style = "Pro Freestyle",
		PrimaryColor = Color3.fromRGB(17, 24, 39),
		AccentColor = Color3.fromRGB(34, 211, 238),
		Pattern = "CarbonPrism",
		Cost = 2400,
		UnlockLevel = 9,
		Stats = { Speed = 1.03, Carve = 1.02, Pop = 1.04, Air = 1.05 },
	},
}

EquipmentConfig.Snowboards = {
	{
		Id = "board_starter",
		Name = "Summit Twin 154",
		Brand = "NORDKAMM",
		Style = "All-Mountain",
		PrimaryColor = Color3.fromRGB(38, 46, 61),
		AccentColor = Color3.fromRGB(56, 189, 248),
		Pattern = "TwinStripe",
		Cost = 0,
		UnlockLevel = 1,
		Stats = { Speed = 1.00, Carve = 1.00, Pop = 1.00, Air = 1.00 },
	},
	{
		Id = "board_jib",
		Name = "Railmaster 151",
		Brand = "KINETIC",
		Style = "Park & Jib",
		PrimaryColor = Color3.fromRGB(217, 119, 6),
		AccentColor = Color3.fromRGB(24, 24, 27),
		Pattern = "DiagonalSlash",
		Cost = 450,
		UnlockLevel = 2,
		Stats = { Speed = 0.98, Carve = 0.98, Pop = 1.05, Air = 1.04 },
	},
	{
		Id = "board_pow",
		Name = "Backcountry Surf 160",
		Brand = "APEX",
		Style = "Deep Powder",
		PrimaryColor = Color3.fromRGB(238, 242, 246),
		AccentColor = Color3.fromRGB(14, 116, 144),
		Pattern = "AlpineTopo",
		Cost = 950,
		UnlockLevel = 4,
		Stats = { Speed = 1.03, Carve = 1.04, Pop = 0.97, Air = 1.00 },
	},
	{
		Id = "board_pipe",
		Name = "Superpipe Camber 157",
		Brand = "VELOCE",
		Style = "Halfpipe & Big Air",
		PrimaryColor = Color3.fromRGB(30, 58, 138),
		AccentColor = Color3.fromRGB(251, 191, 36),
		Pattern = "RaceChevron",
		Cost = 1400,
		UnlockLevel = 6,
		Stats = { Speed = 1.05, Carve = 1.03, Pop = 1.02, Air = 1.02 },
	},
	{
		Id = "board_pro",
		Name = "Aether Stealth 156",
		Brand = "FREERIDE",
		Style = "Pro Signature",
		PrimaryColor = Color3.fromRGB(15, 23, 42),
		AccentColor = Color3.fromRGB(244, 63, 94),
		Pattern = "CarbonPrism",
		Cost = 2400,
		UnlockLevel = 9,
		Stats = { Speed = 1.03, Carve = 1.03, Pop = 1.04, Air = 1.04 },
	},
}

EquipmentConfig.Jackets = {
	{ Id = "jacket_slate", Name = "Alpine Slate", Color = Color3.fromRGB(45, 55, 72), Cost = 0 },
	{ Id = "jacket_cobalt", Name = "Glacier Cobalt", Color = Color3.fromRGB(29, 78, 216), Cost = 200 },
	{ Id = "jacket_amber", Name = "Rescue Amber", Color = Color3.fromRGB(217, 119, 6), Cost = 250 },
	{ Id = "jacket_pine", Name = "Spruce Olive", Color = Color3.fromRGB(39, 78, 59), Cost = 300 },
	{ Id = "jacket_crimson", Name = "Summit Crimson", Color = Color3.fromRGB(153, 27, 27), Cost = 400 },
	{ Id = "jacket_ivory", Name = "Chalk Ivory", Color = Color3.fromRGB(226, 232, 240), Cost = 500 },
}

EquipmentConfig.Pants = {
	{ Id = "pants_charcoal", Name = "Charcoal Bib", Color = Color3.fromRGB(28, 32, 38), Cost = 0 },
	{ Id = "pants_stone", Name = "Granite Grey", Color = Color3.fromRGB(92, 100, 112), Cost = 150 },
	{ Id = "pants_ochre", Name = "Sandstone Tan", Color = Color3.fromRGB(146, 115, 76), Cost = 200 },
	{ Id = "pants_navy", Name = "Deep Navy", Color = Color3.fromRGB(23, 37, 84), Cost = 250 },
	{ Id = "pants_burgundy", Name = "Alpine Oxblood", Color = Color3.fromRGB(91, 24, 34), Cost = 300 },
}

EquipmentConfig.Helmets = {
	{ Id = "helmet_matte_black", Name = "Stealth Matte", Color = Color3.fromRGB(24, 24, 27), Cost = 0 },
	{ Id = "helmet_glacier_white", Name = "Glacier White", Color = Color3.fromRGB(241, 245, 249), Cost = 150 },
	{ Id = "helmet_cyan", Name = "Ice Cyan", Color = Color3.fromRGB(14, 165, 233), Cost = 250 },
	{ Id = "helmet_orange", Name = "Safety Orange", Color = Color3.fromRGB(234, 88, 12), Cost = 250 },
	{ Id = "helmet_none", Name = "Beanie / No Helmet", Color = Color3.fromRGB(51, 65, 85), Cost = 350, Hidden = true },
}

EquipmentConfig.Goggles = {
	{ Id = "goggles_ice", Name = "Iridium Blue", Color = Color3.fromRGB(56, 189, 248), Cost = 0 },
	{ Id = "goggles_gold", Name = "Solar Amber", Color = Color3.fromRGB(245, 158, 11), Cost = 150 },
	{ Id = "goggles_emerald", Name = "Alpine Emerald", Color = Color3.fromRGB(16, 185, 129), Cost = 200 },
	{ Id = "goggles_rose", Name = "Storm Rose", Color = Color3.fromRGB(244, 63, 94), Cost = 250 },
	{ Id = "goggles_obsidian", Name = "Blackout Smoke", Color = Color3.fromRGB(15, 23, 42), Cost = 300 },
}

EquipmentConfig.Helper = {}

function EquipmentConfig.GetBoardOrSki(discipline: string, id: string)
	local list = if discipline == "Snowboard" then EquipmentConfig.Snowboards else EquipmentConfig.Skis
	for _, item in ipairs(list) do
		if item.Id == id then
			return item
		end
	end
	return list[1]
end

function EquipmentConfig.FindById(list: { any }, id: string)
	for _, item in ipairs(list) do
		if item.Id == id then
			return item
		end
	end
	return list[1]
end

return EquipmentConfig
