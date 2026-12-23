-- THE GAME'S WEAPON LEVELS (ReplicatedStorage.GlacierModules.WeaponXP; docs/WEAPON_LEVELS.md).
-- One for the whole game, not a pack's: every pack's guns level up by these,
-- and what a player earns is kept in their own save, in every mode and map.
-- Dev Tools' Gunsmith tab (Levels) writes this.
return {
	maxLevel = 20,
	first = 1000,        -- XP from level 1 to level 2
	step = 250,          -- each level after that needs this much more
	kill = 100,          -- XP for a kill with the gun
	headshot = 50,       -- more, when the kill was to the head

	-- An attachment or camo that no list below names: "open" (from level 1)
	-- or "locked" (never, until a list names it).
	unlisted = "open",

	-- WHAT UNLOCKS AT EACH LEVEL: attachments by name, camos as "camo:Name".
	-- "*" is every gun; a gun's own list (its name -- the gun it started as,
	-- so an upgraded one counts as it) goes over it for the names it has.
	unlocks = {
		["*"] = {
			[2] = { "RedDot" },
			[3] = { "Foregrip" },
			[4] = { "FastMag" },
			[5] = { "camo:Woodland", "camo:Arctic" },
			[6] = { "Laser" },
			[7] = { "HeavyStock", "camo:Digital" },
			[8] = { "ExtendedMag" },
			[9] = { "Flashlight", "camo:Tiger" },
			[10] = { "camo:HexGrid" },
			[11] = { "camo:Carbon" },
			[12] = { "Scope4x" },
			[13] = { "camo:Tide" },
			[14] = { "GlacierCharm", "camo:Damascus" },
			[15] = { "camo:Code" },
			[16] = { "camo:Prism" },
			[17] = { "camo:Magma" },
			[18] = { "camo:Galaxy" },
			[20] = { "camo:Gold" },
		},
	},
}
