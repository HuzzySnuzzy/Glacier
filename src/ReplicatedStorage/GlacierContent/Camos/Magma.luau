-- A camo (ReplicatedStorage.GlacierModules.Gunsmith; docs/ATTACHMENTS.md).
return {
	name = "Magma",
	onlyFor = "examples",                   -- an engine example: only its owner sees it (ReplicatedStorage.GlacierModules.OnlyFor)
	-- MOVING: cracks between plates of rock, heat moving along them, painted by
	-- the game (GlacierModules.CamoArt).
	drawn = { kind = "magma", seed = 5, speed = 1 },
	texture = "rbxassetid://95920864380531",  -- it, still, where the game may not paint its own: assets/camos/magma.png, uploaded
	tile = 1.3,                             -- studs a tile
	partColor = { 26, 20, 20 },
	material = "Slate",
	glow = 2,                               -- how strongly it lights up by itself
	glowColor = { 255, 130, 35 },           -- in this colour
	fxColor = { 255, 110, 30 },             -- its flash and tracers
}
