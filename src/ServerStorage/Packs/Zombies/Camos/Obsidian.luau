-- A camo (ReplicatedStorage.GlacierModules.Gunsmith; docs/ATTACHMENTS.md): THE UPGRADED GUN'S.
-- Every gun out of the Upgrader (or an upgraded one out of the Mystery Crate)
-- wears it, over the player's own camo (Loot's upgrade.camo): black volcanic
-- glass with glowing cracks in it, light running along them, IN A COLOUR
-- ROLLED EACH TIME. It fires in that colour too.
return {
	name = "Obsidian",
	-- Hidden: never in the gunsmith; only an upgrade (or the mod menu) puts it on.
	hidden = true,
	-- The picture, drawn by the game itself (GlacierModules.CamoStreaks); the
	-- seed is which cracks.
	streaks = { seed = 23 },
	-- The same one still, for where the game can't draw it, and the sharper
	-- glow map where it can: assets/camos/obsidian.png, uploaded.
	texture = "",                       -- "rbxassetid://..."
	tile = 1.3,                         -- studs a tile
	partColor = { 9, 8, 13 },           -- the glass
	material = "SmoothPlastic",
	reflectance = 0.14,
	glow = 2.5,                         -- how strongly the streaks light up by themselves
	-- One of these at random. Each is a camo too: Obsidian_Red...
	colors = {
		{ name = "Red", color = { 255, 42, 36 } },
		{ name = "Purple", color = { 168, 62, 255 } },
		{ name = "Green", color = { 58, 255, 96 } },
		{ name = "Yellow", color = { 255, 218, 48 } },
		{ name = "Blue", color = { 48, 130, 255 } },
		{ name = "Orange", color = { 255, 122, 24 } },
	},
}
