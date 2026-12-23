-- A camo (ReplicatedStorage.GlacierModules.Gunsmith; docs/ATTACHMENTS.md).
return {
	name = "Prism",
	onlyFor = "examples",                   -- an engine example: only its owner sees it (ReplicatedStorage.GlacierModules.OnlyFor)
	-- MOVING: cut glass going round the rainbow, painted by the game
	-- (GlacierModules.CamoArt).
	drawn = { kind = "facets", seed = 5, speed = 1 },
	texture = "rbxassetid://130277013729478",  -- it, still, where the game may not paint its own: assets/camos/prism.png, uploaded
	tile = 1.2,                             -- studs a tile
	transparency = 0.08,                    -- the shine under it
	partColor = { 150, 110, 200 },
	material = "SmoothPlastic",
	reflectance = 0.2,
}
