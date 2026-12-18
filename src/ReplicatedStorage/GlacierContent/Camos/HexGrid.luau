-- A camo (ReplicatedStorage.GlacierModules.Gunsmith; docs/ATTACHMENTS.md).
return {
	name = "Hex Grid",
	onlyFor = "examples",                   -- an engine example: only its owner sees it (ReplicatedStorage.GlacierModules.OnlyFor)
	-- MOVING: a tiled picture of hexagons over a dark gun, drifting and
	-- breathing.
	texture = "rbxassetid://100099190550334",
	tile = 0.6,                       -- studs a tile
	color = { 120, 220, 255 },        -- the picture's tint
	partColor = { 22, 26, 32 },
	material = "SmoothPlastic",
	scroll = { 0.25, 0.12 },          -- studs a second, across and down
	pulse = { speed = 0.5, min = 0.15, max = 0.6 },
}
