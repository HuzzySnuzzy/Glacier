-- A camo (ReplicatedStorage.GlacierModules.Gunsmith; docs/ATTACHMENTS.md).
return {
	name = "Tiger",
	onlyFor = "examples",                   -- an engine example: only its owner sees it (ReplicatedStorage.GlacierModules.OnlyFor)
	-- A tiger's coat, painted by the game (GlacierModules.CamoArt).
	drawn = { kind = "stripes", seed = 9 },
	texture = "rbxassetid://136797638789791",  -- the same, sharper: assets/camos/tiger.png, uploaded
	tile = 1.3,                             -- studs a tile
	partColor = { 214, 108, 30 },
	material = "SmoothPlastic",
}
