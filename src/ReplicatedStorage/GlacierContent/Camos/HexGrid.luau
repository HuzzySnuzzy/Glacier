-- A camo (ReplicatedStorage.GlacierModules.Gunsmith; docs/ATTACHMENTS.md).
return {
	name = "Hex Grid",
	onlyFor = "examples",                   -- an engine example: only its owner sees it (ReplicatedStorage.GlacierModules.OnlyFor)
	-- MOVING: cells lighting up as waves go through them, painted by the
	-- game (GlacierModules.CamoArt).
	drawn = { kind = "hex", seed = 5, speed = 1 },
	texture = "rbxassetid://120446693451159",  -- it, still, where the game may not paint its own: assets/camos/hexgrid.png, uploaded
	tile = 1,                               -- studs a tile
	color = { 96, 214, 255 },               -- the light
	partColor = { 17, 21, 28 },             -- the gun under it
	material = "SmoothPlastic",
	reflectance = 0.06,
	glow = 2,                               -- how strongly it lights up by itself
}
