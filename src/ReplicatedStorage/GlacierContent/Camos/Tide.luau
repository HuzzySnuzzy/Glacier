-- A camo (ReplicatedStorage.GlacierModules.Gunsmith; docs/ATTACHMENTS.md).
return {
	name = "Tide",
	onlyFor = "examples",                   -- an engine example: only its owner sees it (ReplicatedStorage.GlacierModules.OnlyFor)
	-- MOVING: sunlight through water, painted by the game
	-- (GlacierModules.CamoArt).
	drawn = { kind = "caustics", seed = 5, speed = 1,
		colors = { { 4, 44, 78 }, { 18, 132, 158 }, { 214, 255, 248 } } },
	texture = "rbxassetid://81760514810841",  -- it, still, where the game may not paint its own: assets/camos/tide.png, uploaded
	tile = 1.4,                             -- studs a tile
	partColor = { 10, 84, 118 },
	material = "SmoothPlastic",
	reflectance = 0.1,
}
