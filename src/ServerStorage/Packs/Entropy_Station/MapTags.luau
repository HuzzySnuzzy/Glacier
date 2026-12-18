-- ModuleScript: Entropy_Station/MapTags
--
-- The tags this pack reads off a map, for Glacier Dev Tools: its Tag tab
-- offers each one with an editor for its attributes, and its Check tab flags
-- a fixture missing one. The format is the engine's
-- (ReplicatedStorage.GlacierModules.MapTags has the field list). The install leaves this
-- module where it is: it is for the tools, not the game.
--
-- What each does is in docs/ENTROPY_STATION.md; the Server half
-- (Systems/Entropy_Station/Server.luau) is what reads them.

local USE_LABEL = { name = "UseLabel", type = "string", help = "What the use prompt calls it." }

return {
	{
		name = "EntropyLoot",
		label = "Loot box",
		help = "A container to search. Fills from its loot table the first time anyone looks in, and again once RefillTime has passed.",
		system = "Entropy Station",
		classes = { "BasePart", "Model" },
		attributes = {
			{ name = "LootTable", type = "string", options = { "storage", "office", "kitchen", "medical" },
				default = "storage", required = true, help = "Which table it rolls from (top of Server.luau)." },
			USE_LABEL,
			{ name = "EntropySlots", type = "number", help = "How many stacks it holds (8 when left out)." },
			{ name = "RefillTime", type = "number", help = "Seconds before it refills (sv_entropy_loot_refill when left out)." },
		},
	},
	{
		name = "EntropyCrafting",
		label = "Crafting station",
		help = "Recipes that need this station can be made within reach of it.",
		system = "Entropy Station",
		classes = { "BasePart", "Model" },
		attributes = {
			{ name = "Station", type = "string", options = { "Workbench", "Stove", "Research" },
				default = "Workbench", required = true, help = "Which station it is: the recipes' station names." },
			USE_LABEL,
		},
	},
	{
		name = "EntropyWater",
		label = "Water source",
		help = "A sink or cooler: drink from it, or fill every empty bottle you carry.",
		system = "Entropy Station",
		classes = { "BasePart", "Model" },
		attributes = { USE_LABEL },
	},
	{
		name = "EntropyToilet",
		label = "Toilet",
		help = "Empties your bladder.",
		system = "Entropy Station",
		classes = { "BasePart", "Model" },
		attributes = { USE_LABEL },
	},
	{
		name = "EntropyBed",
		label = "Bed",
		help = "Somewhere to sleep, and where you wake up after dying once you have lain in it.",
		system = "Entropy Station",
		classes = { "BasePart", "Model" },
		attributes = {
			{ name = "RestRate", type = "number", default = 1, help = "How fast it restores energy: 1 a sleeping bag, 2 a bed." },
			USE_LABEL,
		},
	},
	{
		name = "EntropySalvage",
		label = "Salvageable junk",
		help = "Strip it with +use for parts; it comes back after sv_entropy_salvage_refill seconds.",
		system = "Entropy Station",
		classes = { "BasePart", "Model" },
		attributes = {
			{ name = "SalvageKind", type = "string", options = { "electronics", "furniture", "appliance", "junk" },
				default = "junk", required = true, help = "What it is made of, so what stripping it gives." },
			USE_LABEL,
		},
	},
}
