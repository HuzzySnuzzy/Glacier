-- A camo (ReplicatedStorage.GlacierModules.Gunsmith; docs/ATTACHMENTS.md).
return {
	name = "Galaxy",
	onlyFor = "examples",                   -- an engine example: only its owner sees it (ReplicatedStorage.GlacierModules.OnlyFor)
	-- MOVING: a nebula slowly turning colour, stars twinkling in it, painted by
	-- the game (GlacierModules.CamoArt).
	drawn = { kind = "stars", seed = 5, speed = 1,
		colors = { { 12, 14, 46 }, { 74, 30, 140 }, { 196, 48, 158 }, { 34, 128, 196 } } },
	texture = "rbxassetid://119426106993459",  -- it, still, where the game may not paint its own: assets/camos/galaxy.png, uploaded
	tile = 1.5,                             -- studs a tile
	partColor = { 14, 12, 36 },
	material = "SmoothPlastic",
	reflectance = 0.08,
	glow = 2,                               -- how strongly it lights up by itself
	glowColor = { 128, 112, 255 },          -- in this colour
}
