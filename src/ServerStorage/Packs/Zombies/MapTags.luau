-- ModuleScript: Zombies/MapTags
--
-- The tags the Zombies game mode reads off a map, for Glacier Dev Tools: its
-- Tag tab offers each with an editor for its attributes, and its Check tab
-- flags one missing a required attribute. What each does is in
-- docs/ZOMBIES.md; Gamemodes/Zombies is what reads them. Players come in at
-- the engine's spawn_any points.

local ZONE = { name = "Zone", type = "string", default = "Start",
	help = "The area it belongs to: it works once that area is open (Start is open from the beginning; a ZombieDoor's Opens opens another)." }

return {
	{
		name = "ZombieSpawn",
		label = "Zombie spawn",
		help = "Where zombies come from, out of sight beyond a window. Its zombies go to its window (Window), tear the boards off and climb in. Hidden when the match starts.",
		system = "Zombies",
		classes = { "BasePart" },
		attributes = {
			ZONE,
			{ name = "Window", type = "string", link = "ZombieWindow", list = true, nearest = true,
				help = "The barricade(s) its zombies attack: ZombieWindow names, comma separated (each zombie picks one). Empty: the nearest window. Dev Tools' debug view (Links) draws a line from each spawn to its window." },
		},
	},
	{
		name = "ZombieWindow",
		label = "Barricaded window",
		help = "A gap zombies come in by. The part fills the gap with its FRONT (-Z, the blue face) facing OUT. Boards go across it; zombies outside tear them off, players put them back with +use for points. Rounds go straight through.",
		system = "Zombies",
		classes = { "BasePart" },
		attributes = {
			{ name = "Boards", type = "number", default = 6, help = "How many boards it holds (1-10)." },
			ZONE,
		},
	},
	{
		name = "ZombieWallBuy",
		label = "Wall buy",
		help = "A gun on the wall: buy it, or ammo for it once you have it.",
		system = "Zombies",
		classes = { "BasePart", "Model" },
		attributes = {
			{ name = "Weapon", type = "string", required = true, help = "The weapon's class (its module's name), e.g. ak47." },
			{ name = "Cost", type = "number", default = 500, help = "Points for the gun." },
			{ name = "AmmoCost", type = "number", help = "Points to fill it up again (half the Cost when left out)." },
		},
	},
	{
		name = "ZombieDoor",
		label = "Buyable door",
		help = "A way into another area: bought, it goes, and that area's spawns and windows come alive.",
		system = "Zombies",
		classes = { "BasePart", "Model" },
		attributes = {
			{ name = "Cost", type = "number", default = 750, help = "Points to open it." },
			{ name = "Opens", type = "string", required = true, help = "The zone it opens (the Zone on the spawns and windows behind it)." },
		},
	},
	{
		name = "ZombiePerk",
		label = "Perk machine",
		help = "Buy a perk. Needs the power on, if the map has a ZombiePower switch. Four perks at most; lost when you go down.",
		system = "Zombies",
		classes = { "BasePart", "Model" },
		attributes = {
			{ name = "Perk", type = "string", required = true,
				options = { "ironhide", "quickhands", "rapidround", "fleetfoot", "thirdhand", "secondwind" },
				help = "Iron Hide (250 health), Quickhands (reload twice as fast), Rapid Round (fire a third faster), Fleet Foot (run faster), Third Hand (a third gun), Second Wind (back up once where you fell)." },
			{ name = "Cost", type = "number", help = "Points (the perk's own price when left out)." },
		},
	},
	{
		name = "ZombiePower",
		label = "Power switch",
		help = "Thrown once with +use: the perks start working and ZombieLights come on.",
		system = "Zombies",
		classes = { "BasePart", "Model" },
		attributes = {
			{ name = "Grid", type = "string", help = "An engine power grid to turn on with it, if the map uses one." },
		},
	},
	{
		name = "ZombieLight",
		label = "Light on the power",
		help = "Its lights (and a part's Neon) come on when the power does.",
		system = "Zombies",
		classes = { "BasePart", "Model" },
		attributes = {},
	},
}
