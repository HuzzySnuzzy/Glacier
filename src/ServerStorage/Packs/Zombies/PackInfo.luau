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
	Glacier = "1.2.0",   -- the oldest one it works with (GlacierModules/Version)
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
		Title = "ZOMBIES",
		Desc = "Hold out against the dead, round after round: official servers, or a game of your own.",
		Order = 20,
		Look = "zombies",
		Find = "map",
		Class = "zombies",
		Cards = true,
		CustomDesc = "A game of your own: the map, more packs with maps and guns, and who can join. The rules are set in its lobby.",
		ClassDesc = "What you start with: a pistol with its attachments and camo, and an ability.",
		PacksDesc = "More maps, guns and camos to play zombies with.",
		Tips = {
			"The last zombie of a round glows orange, even through walls.",
			"Shoot a zombie's legs out and it has to crawl.",
			"Ice zombies shatter easily, and the last of them always leaves a Full Reload.",
			"The Upgrader needs the power on.",
			"An upgraded gun glows in one of six colours. Which one is up to luck.",
		},
		Modes = {
			{ Mode = "Zombies", Name = "Zombies", Desc = "Hold out against the dead, round after round.", Max = 4, Min = 1, Needs = { "ZombieSpawn" } },
		},
	},
}
