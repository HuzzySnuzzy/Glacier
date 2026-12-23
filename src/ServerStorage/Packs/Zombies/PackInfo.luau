-- Zombies: a round-based survival mode. Hold out against waves of the dead
-- that tear through the boards on the windows; earn points for every hit,
-- kill and board put back; spend them on guns off the walls, doors into the
-- rest of the map, and perks once the power is on.
--
-- `gamemode Zombies` starts it on its map (sv_zombies_map, Zombies_Depot).
-- Every model is a placeholder box -- swap in real art of the same name.
-- docs/ZOMBIES.md describes the whole thing.
return {
	Name = "Zombies",
	Author = "Glacier",
	Version = "1",
	-- Off: nothing loads until it is chosen -- the main menu's Packs page
	-- (Install, then pick the map and Start), or `pack_load Zombies`. Dev
	-- Tools' Autoload tick turns it on at Play for testing.
	Enabled = false,
	-- Played as Zombies when it is installed at Play: the engine starts this
	-- mode at boot instead of Custom (mp_packmode 0 keeps Custom).
	Gamemode = "Zombies",
	-- ZOMBIES on the main menu (docs/HUB.md): official matches on the maps
	-- with zombie spawns, four to a game, and custom games -- whose rules the
	-- host sets in the lobby.
	Hub = {
		Game = "zm",
		Modes = {
			{ Mode = "Zombies", Name = "Zombies", Desc = "Hold out against the dead, round after round.", Max = 4, Min = 1, Needs = { "ZombieSpawn" } },
		},
	},
}
