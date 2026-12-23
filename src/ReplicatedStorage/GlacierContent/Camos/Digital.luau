-- A camo (ReplicatedStorage.GlacierModules.Gunsmith; docs/ATTACHMENTS.md).
return {
	name = "Digital",
	onlyFor = "examples",                   -- an engine example: only its owner sees it (ReplicatedStorage.GlacierModules.OnlyFor)
	-- Blocks of slate and grey, painted by the game (GlacierModules.CamoArt).
	drawn = { kind = "pixels", seed = 7,
		colors = { { 150, 158, 166 }, { 98, 108, 120 }, { 56, 65, 78 }, { 23, 27, 34 } } },
	texture = "rbxassetid://97178315773591",  -- the same, sharper: assets/camos/digital.png, uploaded
	tile = 1.4,                             -- studs a tile
	partColor = { 74, 84, 96 },
	material = "SmoothPlastic",
}
