-- Multiplayer: team against team, or everyone for themselves. Team
-- Deathmatch, Free for All, Hardpoint, Domination, Search and Destroy.
--
-- It is what MULTIPLAYER on the main menu plays (Hub, below): official
-- matches on this pack's maps, and custom games on any map that has what
-- the mode needs. `gamemode TeamDeathmatch` starts one by hand.
-- docs/MULTIPLAYER.md describes the whole thing.

local SCORE = "Score limit"

local function rules(scoreName, scores, own, minutes, ownMinutes)
	return {
		{ Key = "mp_scorelimit", Label = scoreName, Desc = "What wins the match", Choices = scores, Default = own },
		{ Key = "mp_timelimit", Label = "Time limit", Desc = "Minutes. None: until somebody wins", Choices = minutes, Default = ownMinutes, Names = { [0] = "None" }, Fmt = "%g min" },
	}
end

local function with(list, ...)
	for _, more in ipairs({ ... }) do table.insert(list, more) end
	return list
end

local function respawn(own)
	return { Key = "mp_respawndelay", Label = "Respawn delay", Desc = "Seconds before you can come back in", Choices = { 0, 1, 2, 3, 4, 5, 7.5, 10 }, Default = own, Fmt = "%g s" }
end
-- (Bots make up the numbers: Core/Bots. Gone once there are more than
-- mp_bots_most players. LEVEL: how good they are.)
local function bots(own, most)
	local choices = {}
	for n = 0, most, 2 do
		if n ~= 2 then table.insert(choices, n) end
	end
	return { Key = "mp_bots", Label = "Bots", Desc = "Bots make it up to this many, until more than four of you are playing", Choices = choices, Default = own, Names = { [0] = "None" }, Fmt = "Up to %g" }
end
local LEVEL = { Key = "mp_bots_level", Label = "Bot difficulty", Desc = "Mixed: easy, normal and hard at random, with one pro on each side", Choices = { "mixed", "easy", "normal", "hard", "pro" },
	Default = "mixed", Names = { "Mixed", "Easy", "Normal", "Hard", "Pro" } }
local FRIENDLY = { Key = "mp_friendlyfire", Label = "Friendly fire", Desc = "Your own side can be hurt too", Choices = { false, true }, Default = false }
-- (Official matches have the bounces and not the downhill hops: Core.)
local TRICKS = { Key = "mv_tricks", Label = "Movement tricks", Desc = "Bounce off steep faces, gain speed hopping downhill", Choices = { true, false }, Default = true }

-- Somewhere to come in: a side's own spawns, or anyone's.
local SIDES = { "spawn_CT", "spawn_any" }

return {
	Name = "Multiplayer",
	Author = "Glacier",
	Version = "1",
	Glacier = "1.2.0",   -- the oldest one it works with (GlacierModules/Version)
	-- Off: the hub installs it in a server that plays it. Or the main menu's
	-- Packs page, `pack_load Multiplayer`, Dev Tools' Autoload tick.
	Enabled = false,
	Gamemode = "TeamDeathmatch",
	Hub = {
		Game = "mp",
		Title = "MULTIPLAYER",
		Order = 10,
		Class = "mp",
		Versus = true,
		Packs = "any",
		CustomDesc = "A game of your own: the mode, the map, the packs, and who can join.",
		PacksDesc = "What else is in the game: guns, items, whole packs of them.",
		Tips = {
			"Bots make up the numbers. They leave as players come in.",
			"With Scavenger, walk over a gun like one of yours to take its ammo.",
			"There is no coming back in Search and Destroy until the next round.",
			"You can change a class on the way back in: edit it where you pick it.",
		},
		Modes = {
			{ Mode = "TeamDeathmatch", Name = "Team Deathmatch", Desc = "Two teams. Every kill is a point.", Max = 12, Min = 2, Needs = { SIDES },
				Rules = with(rules(SCORE, { 25, 50, 75, 100, 150 }, 75, { 5, 10, 15, 20, 0 }, 10), respawn(3), bots(12, 12), LEVEL, FRIENDLY, TRICKS) },
			{ Mode = "Hardpoint", Name = "Hardpoint", Desc = "Hold the hardpoint for a point a second. It moves every minute.", Max = 12, Min = 2, Needs = { SIDES, "mp_hardpoint" },
				Rules = with(rules(SCORE, { 100, 150, 200, 250, 300 }, 250, { 5, 8, 10, 15, 0 }, 8), respawn(4),
					{ Key = "mp_hardpoint_time", Label = "Moves every", Desc = "Seconds the hardpoint stays in one place", Choices = { 30, 45, 60, 90, 120 }, Fmt = "%g s" }, bots(12, 12), LEVEL, FRIENDLY, TRICKS) },
			{ Mode = "Domination", Name = "Domination", Desc = "Capture the flags. Each one you hold scores.", Max = 12, Min = 2, Needs = { SIDES, "mp_flag" },
				Rules = with(rules(SCORE, { 100, 150, 200, 300 }, 200, { 5, 10, 15, 20, 0 }, 15), respawn(4),
					{ Key = "mp_flagtime", Label = "Capture time", Desc = "Seconds for one player to turn a flag", Choices = { 4, 6, 8, 10, 15 }, Fmt = "%g s" }, bots(12, 12), LEVEL, FRIENDLY, TRICKS) },
			{ Mode = "SearchAndDestroy", Name = "Search and Destroy", Desc = "One life a round. Plant the bomb, or stop it.", Max = 12, Min = 2, Needs = { SIDES, "mp_bombsite" },
				Rules = with(rules("Rounds to win", { 2, 3, 4, 5, 6, 8 }, 4, { 1.5, 2, 2.5, 3, 5 }, 2.5),
					{ Key = "mp_bombtimer", Label = "Bomb timer", Desc = "Seconds from planted to the explosion", Choices = { 30, 40, 45, 60 }, Fmt = "%g s" }, bots(12, 12), LEVEL, FRIENDLY, TRICKS) },
			{ Mode = "FreeForAll", Name = "Free for All", Desc = "Everyone for themselves. Most kills wins.", Max = 8, Min = 2, Alone = true, Needs = { { "spawn_FFA", "spawn_any", "spawn_CT" } },
				Rules = with(rules(SCORE, { 10, 15, 20, 30, 50 }, 30, { 5, 10, 15, 0 }, 10), respawn(2), bots(8, 8), LEVEL, TRICKS) },
		},
	},
}
