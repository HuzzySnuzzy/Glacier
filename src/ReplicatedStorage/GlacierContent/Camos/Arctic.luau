-- A camo (ReplicatedStorage.GlacierModules.Gunsmith; docs/ATTACHMENTS.md).
return {
	name = "Arctic",
	onlyFor = "examples",                   -- an engine example: only its owner sees it (ReplicatedStorage.GlacierModules.OnlyFor)
	-- Splinters of ice, painted by the game (GlacierModules.CamoArt).
	drawn = { kind = "shards", seed = 5 },
	texture = "rbxassetid://135066962032325",  -- the same, sharper: assets/camos/arctic.png, uploaded
	tile = 1.2,                             -- studs a tile
	partColor = { 214, 226, 236 },
	material = "SmoothPlastic",
}
