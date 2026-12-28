-- ModuleScript: Multiplayer/MapTags
--
-- The tags the multiplayer modes read off a map, for Glacier Dev Tools (its
-- Tag and Check tabs). Sides come in at the engine's spawn_CT, spawn_T,
-- spawn_FFA and spawn_any points. Hooks > Multiplayer puts all of it down
-- for you. docs/MULTIPLAYER.md.

return {
	{
		name = "mp_hardpoint",
		label = "Hardpoint",
		help = "A zone the hardpoint moves to: a block as wide and long as the area to hold, its bottom on the floor. Hidden while playing. Four or five a map, in different places.",
		system = "Multiplayer",
		classes = { "BasePart" },
		attributes = {
			{ name = "Order", type = "number", help = "When its turn comes: 1 first. Left out, by name." },
		},
	},
	{
		name = "mp_flag",
		label = "Flag (Domination)",
		help = "A zone to capture: stand in it until it is yours. A block over the area, its bottom on the floor. Hidden while playing. Three as a rule: one near each side, one in the middle.",
		system = "Multiplayer",
		classes = { "BasePart" },
		attributes = {
			{ name = "Letter", type = "string", help = "A, B, C... Left out, in the order of their names." },
		},
	},
	{
		name = "mp_bombsite",
		label = "Bomb site (Search and Destroy)",
		help = "The thing to blow up (a crate, a generator): the one with the bomb holds use on it to plant. Stays in sight. Two a map, nearer the spawn_CT side, which defends.",
		system = "Multiplayer",
		classes = { "BasePart" },
		attributes = {
			{ name = "Site", type = "string", help = "A or B. Left out, in the order of their names." },
		},
	},
}
