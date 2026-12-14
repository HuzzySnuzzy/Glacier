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
				help = "The barricade(s) its zombies attack: ZombieWindow names, comma separated (each zombie picks one). Empty: the nearest window (a Dig spawn: none, it is in the map). Dev Tools' debug view (Links) draws a line from each spawn to its window." },
			{ name = "Dig", type = "boolean", default = false,
				help = "Its zombies dig up out of the ground here (a burst of dirt, a mound left). Window empty: it is IN the map -- put it where players can stand -- and they come straight for you. Window named: it is outside, and they rise, then go to that window and climb in." },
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
		name = "ZombieCrate",
		label = "Mystery Crate place",
		help = "A place the Mystery Crate can be: pay, and it makes a random gun. It is at one place at a time, with a beam of light up into the sky; the rest stay empty until it moves there. What it holds and costs: Dev Tools' Hooks tab (Zombies) (Loot).",
		system = "Zombies",
		classes = { "BasePart", "Model" },
		attributes = {
			{ name = "Start", type = "boolean", help = "Where it is when a game starts (else any of them)." },
			{ name = "Cost", type = "number", help = "Points a go here (Loot's crate cost when left out)." },
		},
	},
	{
		name = "ZombieUpgrader",
		label = "Upgrader",
		help = "Hold use with a gun in hand and pay: it comes back upgraded -- another weapon, or the same one with better numbers (Dev Tools' Hooks tab (Zombies), Loot).",
		system = "Zombies",
		classes = { "BasePart", "Model" },
		attributes = {
			{ name = "Cost", type = "number", default = 5000, help = "Points an upgrade (Loot's upgrade cost when left out)." },
			{ name = "Power", type = "boolean", default = true, help = "Waits for the power, on a map with a power switch." },
		},
	},
	{
		name = "ZombieTrap",
		label = "Trap handle",
		help = "Hold use and pay: for a while every zombie in its zones dies (no points) and players and soldiers in them get hurt. Its zones are trigger parts (tag Trigger) whose Trap attribute matches this one's.",
		system = "Zombies",
		classes = { "BasePart", "Model" },
		attributes = {
			{ name = "Trap", type = "string", default = "Trap", help = "Its name: the trigger zones with this Trap name are its zones." },
			{ name = "Cost", type = "number", default = 1000, help = "Points to set it off." },
			{ name = "Duration", type = "number", default = 25, help = "Seconds it runs." },
			{ name = "Cooldown", type = "number", default = 60, help = "Seconds it rests afterwards." },
			{ name = "Power", type = "boolean", default = true, help = "Needs the power on (on a map with a switch)." },
			{ name = "HurtPerSecond", type = "number", default = 40, help = "Health a second it takes from a player or soldier in it." },
			{ name = "Kind", type = "string", default = "electric", help = "Its look: electric (sparks, blue light) or fire (flames, orange light)." },
		},
	},
	{
		name = "ZombieTeleporter",
		label = "Teleporter pad",
		help = "Link it (power on, use the pad, reach its mainframe in time), then use it: everyone on the pad sees the scene from its camera and is sent to its destination for a while, then brought back to the spawn. While it warms up, nothing hurts the players on the pad, and zombies that reach it burn up.",
		system = "Zombies",
		classes = { "BasePart", "Model" },
		attributes = {
			{ name = "Teleporter", type = "string", default = "Teleporter", help = "Its name: its mainframe, destination and camera carry the same one." },
			{ name = "Cost", type = "number", default = 0, help = "Points a trip (0: free)." },
			{ name = "Power", type = "boolean", default = true, help = "Needs the power on (on a map with a switch)." },
			{ name = "LinkTime", type = "number", default = 30, help = "Seconds to reach the mainframe after starting the link at the pad." },
			{ name = "Warmup", type = "number", default = 3, help = "Seconds from paying to going: get on the pad." },
			{ name = "Radius", type = "number", default = 6, help = "Studs from the pad's middle that count as on it." },
			{ name = "SceneTime", type = "number", default = 2.5, help = "Seconds everyone going sees from the camera part." },
			{ name = "Duration", type = "number", default = 25, help = "Seconds at the destination before coming back." },
			{ name = "Cooldown", type = "number", default = 60, help = "Seconds it rests after a trip." },
			{ name = "ShelterTime", type = "number", default = 3, help = "Seconds back at the spawn that nothing hurts you and the zombies leave you be." },
			{ name = "Reward", type = "string", default = "", help = "\"powerup\": a power-up waiting where you arrive." },
		},
	},
	{
		name = "ZombieMainframe",
		label = "Teleporter mainframe",
		help = "Where its teleporter (same Teleporter name) is linked. With none, the teleporter starts linked.",
		system = "Zombies",
		classes = { "BasePart", "Model" },
		attributes = {
			{ name = "Teleporter", type = "string", default = "Teleporter", help = "The teleporter it links." },
		},
	},
	{
		name = "ZombieTeleportDest",
		label = "Teleporter destination",
		help = "Where its teleporter sends you, facing the way it faces. More than one: everyone spreads over them.",
		system = "Zombies",
		classes = { "BasePart" },
		attributes = {
			{ name = "Teleporter", type = "string", default = "Teleporter", help = "The teleporter it belongs to." },
		},
	},
	{
		name = "ZombieTeleportCamera",
		label = "Teleport scene camera",
		help = "The teleport's scene: everyone going sees from this part, looking out of its front, for the pad's SceneTime.",
		system = "Zombies",
		classes = { "BasePart" },
		attributes = {
			{ name = "Teleporter", type = "string", default = "Teleporter", help = "The teleporter it belongs to." },
		},
	},
	{
		name = "ZombieEgg",
		label = "Easter egg step",
		help = "One thing to do for the map's easter egg. Every part of a step has to be done before the next step starts; a part does nothing until its step comes. All done, the ZombieEggReward appears.",
		system = "Zombies",
		classes = { "BasePart", "Model" },
		attributes = {
			{ name = "Step", type = "number", default = 1, required = true, help = "Which step it belongs to: 1, 2, 3... (gaps are fine)." },
			{ name = "Action", type = "string", default = "use", options = { "use", "shoot", "knife", "souls" },
				help = "use: hold use on it. shoot: shoot it until it breaks. knife: melee it. souls: kill zombies near it (an invisible marker; the souls fly into it)." },
			{ name = "Order", type = "number", help = "Within its step, the order its parts must be done in. One out of turn undoes the step's ordered parts." },
			{ name = "Label", type = "string", help = "(use) The prompt: \"Tune the radio\"." },
			{ name = "Hold", type = "number", help = "(use) Seconds to hold use (0.5)." },
			{ name = "Gives", type = "string", help = "(use) Taking it, the player carries this (\"Fuse\"): one thing at a time." },
			{ name = "Needs", type = "string", help = "(use) Only someone carrying this can do it; it is used up." },
			{ name = "Health", type = "number", help = "(shoot) How much it takes to break (1)." },
			{ name = "Souls", type = "number", help = "(souls) How many zombies (10)." },
			{ name = "Radius", type = "number", help = "(souls) How near, in studs (12)." },
			{ name = "Power", type = "boolean", help = "Only works once the power is on." },
			{ name = "Hidden", type = "boolean", help = "Not there until its step comes." },
			{ name = "Hint", type = "string", help = "Said to everyone (in chat) when it is done." },
			{ name = "Intro", type = "string", help = "Said to everyone when its step starts: the clue to it (not for step 1)." },
		},
	},
	{
		name = "ZombieEggReward",
		label = "Easter egg reward",
		help = "Appears when every ZombieEgg step is done; each player takes it once with +use.",
		system = "Zombies",
		classes = { "BasePart", "Model" },
		attributes = {
			{ name = "Points", type = "number", help = "Points to each player who takes it." },
			{ name = "Perks", type = "string", help = "\"all\", or perk names comma separated." },
			{ name = "Weapon", type = "string", help = "A weapon to give (its module's name); a comma list gives the first installed." },
			{ name = "Label", type = "string", help = "The prompt: \"Open the locker\"." },
			{ name = "Hint", type = "string", help = "Said to everyone when the egg is done." },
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
