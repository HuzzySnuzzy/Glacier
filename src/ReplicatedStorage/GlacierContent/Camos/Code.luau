-- A camo (ReplicatedStorage.GlacierModules.Gunsmith; docs/ATTACHMENTS.md).
return {
	name = "Code Rain",
	onlyFor = "examples",                   -- an engine example: only its owner sees it (ReplicatedStorage.GlacierModules.OnlyFor)
	-- MOVING: signs falling in columns, painted by the game
	-- (GlacierModules.CamoArt).
	drawn = { kind = "code", seed = 5, speed = 1 },
	texture = "rbxassetid://126778731222034",  -- it, still, where the game may not paint its own: assets/camos/code.png, uploaded
	tile = 1.2,                             -- studs a tile
	color = { 70, 255, 124 },               -- the signs
	partColor = { 5, 12, 8 },               -- the gun under them
	material = "SmoothPlastic",
	reflectance = 0.06,
	glow = 2,                               -- how strongly it lights up by itself
}
