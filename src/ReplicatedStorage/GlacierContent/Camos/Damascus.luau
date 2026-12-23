-- A camo (ReplicatedStorage.GlacierModules.Gunsmith; docs/ATTACHMENTS.md).
return {
	name = "Damascus",
	onlyFor = "examples",                   -- an engine example: only its owner sees it (ReplicatedStorage.GlacierModules.OnlyFor)
	-- Folded steel, painted by the game (GlacierModules.CamoArt).
	drawn = { kind = "folds", seed = 5, colors = { { 92, 98, 108 }, { 172, 178, 188 } } },
	texture = "rbxassetid://101810235926677",  -- the same, sharper: assets/camos/damascus.png, uploaded
	tile = 1,                               -- studs a tile
	transparency = 0.1,                     -- the steel under it
	partColor = { 146, 152, 162 },
	material = "Metal",
	reflectance = 0.12,
}
