-- A camo (ReplicatedStorage.GlacierModules.Gunsmith; docs/ATTACHMENTS.md): THE UPGRADED GUN'S.
-- Every gun out of the Upgrader (or an upgraded one out of the Mystery
-- Crate) wears it, over the player's own camo (Loot's upgrade.camo). Moving:
-- an orange hex grid drifting over a dark violet gun, breathing, and turning
-- slowly round the warm end of the rainbow; it fires deep purple.
return {
	name = "Upgraded",
	-- Hidden: never in the gunsmith; only an upgrade (or the mod menu) puts it on.
	hidden = true,
	texture = "rbxassetid://100099190550334",
	tile = 0.55,                        -- studs a tile
	color = { 255, 140, 40 },           -- the picture's tint
	partColor = { 34, 18, 46 },         -- the gun under it
	material = "SmoothPlastic",
	scroll = { 0.55, 0.3 },             -- studs a second, across and down
	pulse = { speed = 0.7, min = 0, max = 0.45 },
	hue = 0.06,                         -- round the rainbow, turns a second
	-- Its muzzle flash and tracers, deep purple.
	fxColor = { 105, 25, 210 },
}
