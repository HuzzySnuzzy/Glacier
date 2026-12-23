-- A camo (ReplicatedStorage.GlacierModules.Gunsmith; docs/ATTACHMENTS.md).
return {
	name = "Woodland",
	onlyFor = "examples",                   -- an engine example: only its owner sees it (ReplicatedStorage.GlacierModules.OnlyFor)
	-- Forest patches, painted by the game (GlacierModules.CamoArt).
	drawn = { kind = "blobs", seed = 3,
		colors = { { 104, 112, 66 }, { 62, 78, 42 }, { 92, 68, 44 }, { 26, 28, 22 } } },
	texture = "rbxassetid://86331667120232",  -- the same, sharper: assets/camos/woodland.png, uploaded
	tile = 1.5,                             -- studs a tile
	partColor = { 74, 82, 50 },
	material = "SmoothPlastic",
}
