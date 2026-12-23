-- A camo (ReplicatedStorage.GlacierModules.Gunsmith; docs/ATTACHMENTS.md).
return {
	name = "Gold",
	onlyFor = "examples",                   -- an engine example: only its owner sees it (ReplicatedStorage.GlacierModules.OnlyFor)
	-- Scrolls engraved in polished gold, painted by the game (GlacierModules.CamoArt).
	drawn = { kind = "filigree", seed = 5 },
	texture = "rbxassetid://88796748290341",  -- the same, sharper: assets/camos/gold.png, uploaded
	tile = 1.1,                             -- studs a tile
	partColor = { 212, 166, 52 },           -- the gold, between them
	material = "Metal",
	reflectance = 0.22,
}
