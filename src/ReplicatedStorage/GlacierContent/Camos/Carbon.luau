-- A camo (ReplicatedStorage.GlacierModules.Gunsmith; docs/ATTACHMENTS.md).
return {
	name = "Carbon Fibre",
	onlyFor = "examples",                   -- an engine example: only its owner sees it (ReplicatedStorage.GlacierModules.OnlyFor)
	-- Woven carbon, painted by the game (GlacierModules.CamoArt).
	drawn = { kind = "weave", seed = 5 },
	texture = "rbxassetid://105634961132258",  -- the same, sharper: assets/camos/carbon.png, uploaded
	tile = 0.45,                            -- studs a tile
	transparency = 0.12,                    -- the gloss under it
	partColor = { 26, 27, 30 },
	material = "SmoothPlastic",
	reflectance = 0.12,
}
