-- Tycoon: mine ice, race it home before it melts, sell what your machines make of it,
-- and build your plot up a button at a time.
--
-- Off by default. Ticked to Autoload (Dev Tools > Packs), the place starts
-- straight in it: no menu to join through, everyone on a plot of their own. Or
-- `pack_load Tycoon`, or the main menu's Packs page, or `gamemode Tycoon`.
-- docs/TYCOON.md describes the whole thing.
return {
	Name = "Tycoon",
	Author = "Glacier",
	Version = "1",
	Glacier = "1.2.0",   -- the oldest one it works with (GlacierModules/Version)
	Enabled = false,
	Gamemode = "Tycoon",
	-- ICEWORKS on the main menu, in a place that has one (docs/HUB.md). What you have
	-- built is the same save there and in a place that is only this.
	Hub = {
		Game = "tycoon",
		Title = "ICEWORKS",
		Desc = "Mine ice, race it home before it melts, and build a plot of your own. Everything is saved.",
		Order = 30,
		Find = "now",
		Career = false,
		FindDesc = "Onto a plot of your own, among others building theirs.",
		CustomDesc = "A server of your own, with whoever you let in.",
		Tips = {
			"Ice melts on the way. A better sled gets more of it home.",
			"In a blizzard ice melts half as fast. Haul while it blows.",
			"Your machines go on earning for some hours after you leave.",
			"A rebirth starts your plot over, with a buff that stays.",
		},
		Modes = {
			{ Mode = "Tycoon", Name = "Iceworks", Desc = "A plot each, and a glacier to share.", Max = 6, Min = 1, Needs = { "tycoon_plot" } },
		},
	},
}
