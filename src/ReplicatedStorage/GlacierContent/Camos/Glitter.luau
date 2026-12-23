-- A camo (ReplicatedStorage.GlacierModules.Gunsmith; docs/ATTACHMENTS.md).
return {
	name = "Pink Glitter",
	-- FOR SALE: bought once with credits, for every gun (docs/CAREER.md). A
	-- camo with a price is on no gun's ladder.
	price = 2500,
	-- MOVING: pink foil, flakes flashing one after another and white sparks
	-- flaring over them, painted by the game (GlacierModules.CamoArt).
	drawn = { kind = "glitter", seed = 11, speed = 1,
		colors = { { 158, 8, 84 }, { 255, 84, 172 }, { 255, 255, 255 } } },
	texture = "",                           -- it, still, where the game may not paint its own: assets/camos/glitter.png, once uploaded
	tile = 1.2,                             -- studs a tile
	partColor = { 214, 44, 132 },
	material = "SmoothPlastic",
	reflectance = 0.12,
	glow = 2,                               -- how strongly it lights up by itself: the sparks, even in the dark
	glowColor = { 255, 255, 255 },          -- in this colour
}
