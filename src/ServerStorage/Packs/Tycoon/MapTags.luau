-- ModuleScript: Tycoon/MapTags
--
-- The tags the Tycoon mode reads off a map, for Glacier Dev Tools (its Tag and
-- Check tabs). Hooks > Tycoon puts them down for you. docs/TYCOON.md.

return {
	{
		name = "tycoon_plot", label = "Tycoon: a plot", system = "Tycoon", classes = { "Model", "Folder" },
		help = "One player's tycoon: a Model with everything of it inside. Who joins gets the first that is free.",
		attributes = { { name = "Order", type = "number", help = "Which is given out first: 1, 2... Left out, by name." } },
	},
	{
		name = "tycoon_button", label = "Tycoon: a button", system = "Tycoon", classes = { "BasePart", "Model" },
		help = "Stepped on by the plot's owner, it buys what it names. That is not there until it is bought.",
		attributes = {
			{ name = "Buys", type = "string", help = "The Name of what in the plot it buys; several with commas." },
			{ name = "Price", type = "number", help = "What it costs. 0 is free." },
			{ name = "After", type = "string", help = "What has to be bought before it shows up; several with commas. Left out, it is there from the start." },
			{ name = "Label", type = "string", help = "What is written over it. Left out, the name of what it buys." },
		},
	},
	{
		name = "tycoon_dropper", label = "Tycoon: a dropper", system = "Tycoon", classes = { "BasePart", "Model" },
		help = "Drops a block from under it, over and over. Over a conveyor that runs to the collector, each is money.",
		attributes = {
			{ name = "Value", type = "number", help = "What a block is worth. 5 when left out." },
			{ name = "Every", type = "number", help = "Seconds between two. 2 when left out." },
			{ name = "BlockSize", type = "number", help = "Studs. 1.2 when left out." },
			{ name = "BlockColor", type = "Color3", help = "Left out, the dropper's own colour." },
			{ name = "BlockMaterial", type = "string", help = "Ice when left out; any of Roblox's: Neon, Wood, Metal..." },
			{ name = "Drone", type = "string", help = "A drone feeds it, from the nearest ice of this kind (common, blue, uncommon... as a tycoon_ice's Tier). What it drops is that, and worth that." },
			{ name = "Ore", type = "string", help = "It bores for this kind of ice itself: no drone, no ice on the map. Worth what that is." },
		},
	},
	{
		name = "tycoon_conveyor", label = "Tycoon: a conveyor", system = "Tycoon", classes = { "BasePart" },
		help = "Blocks on it go to its front (the way an arrow on it points in the markers), and drop onto whatever is next. It carries players the same way.",
		attributes = { { name = "Speed", type = "number", help = "Studs a second. 8 when left out." } },
	},
	{
		name = "tycoon_upgrader", label = "Tycoon: an upgrader", system = "Tycoon", classes = { "BasePart", "Model" },
		help = "Blocks that pass through it are worth more. Stand it across a conveyor.",
		attributes = {
			{ name = "Times", type = "number", help = "Their worth times this: 1.5, 2..." },
			{ name = "Adds", type = "number", help = "And this much more." },
			{ name = "Makes", type = "string", help = "What it turns it into, to look at: Block, Cubes, Water, Sculpture, Crate, Ingot, Coin, Gem, Vial, Cell or Core." },
		},
	},
	{
		name = "tycoon_collector", label = "Tycoon: the collector", system = "Tycoon", classes = { "BasePart", "Model" },
		help = "The end of the line: a block that gets here is paid for.",
	},
	{
		name = "tycoon_pad", label = "Tycoon: the collect pad", system = "Tycoon", classes = { "BasePart", "Model" },
		help = "Stepped on by the owner, it hands over what the collector has. A plot with none is paid straight away.",
	},
	{
		name = "tycoon_auto", label = "Tycoon: collects by itself", system = "Tycoon", classes = { "BasePart", "Model" },
		help = "While it is there (make a button buy it), money goes straight to the owner.",
	},
	{
		name = "tycoon_spawn", label = "Tycoon: the owner's spawn", system = "Tycoon", classes = { "BasePart", "Model" },
		help = "Where the plot's owner comes in, looking the way its front does.",
	},
	{
		name = "tycoon_sign", label = "Tycoon: the owner's sign", system = "Tycoon", classes = { "BasePart" },
		help = "The owner's name, on its front and back.",
		attributes = { { name = "Text", type = "string", help = "%s is the name: %s'S ICE WORKS. Left out, %s'S TYCOON." } },
	},
	{
		name = "tycoon_hopper", label = "Tycoon: the hopper", system = "Tycoon", classes = { "BasePart", "Model" },
		help = "Where mined ice goes in: its plot's owner comes up to it and their load drops out under it, piece by piece. Stand it over the start of a conveyor.",
		attributes = { { name = "Reach", type = "number", help = "Studs from it that are near enough. 7 when left out." } },
	},
	{
		name = "tycoon_perk", label = "Tycoon: something its owner gets", system = "Tycoon", classes = { "BasePart", "Model", "Folder" },
		help = "While it is there (make a button buy it) the plot's owner mines, carries or runs better. Of several, the best of each counts.",
		attributes = {
			{ name = "Pick", type = "number", help = "Which ice they can break, 1 to 8: the ice pick, steel, reinforced, crystal, aurora, obsidian, the Tidebreaker, the Thunderhead." },
			{ name = "Power", type = "number", help = "How hard they hit: 2 is half the blows." },
			{ name = "Carry", type = "number", help = "Pieces they can haul. 3 in their arms." },
			{ name = "Sled", type = "string", help = "What they haul it on: Wood, Steel, Insulated, Motor, Hover or Cargo." },
			{ name = "Melt", type = "number", help = "How fast it melts on it: 0.5 half as fast, 0 not at all." },
			{ name = "Speed", type = "number", help = "How fast they run: 1.3 is a third faster." },
			{ name = "Feed", type = "number", help = "Seconds between two pieces out of their hopper. 0.6 when left out." },
			{ name = "Sells", type = "number", help = "All they sell is worth this many times as much. Of several, all of them count, one on top of the other." },
			{ name = "Item", type = "string", help = "Something to hold, in their next slot: Thermos or Dynamite." },
		},
	},
	{
		name = "tycoon_ice", label = "Tycoon: ice to mine", system = "Tycoon", classes = { "Model", "BasePart" },
		help = "Out on the map, not on a plot. Its parts named Shard go as it is mined, and grow back; the rest stays.",
		attributes = {
			{ name = "Tier", type = "string", help = "common, blue, uncommon, amber, rare, gold, mythic, aurora, black, tide, ancient, storm or zero: what it is worth, how fast it melts, which pick it takes." },
			{ name = "Chunks", type = "number", help = "Pieces to it. 6 when left out." },
			{ name = "Regrow", type = "number", help = "Seconds for one to grow back. 10 when left out." },
			{ name = "Blizzard", type = "boolean", help = "Only there while a blizzard blows. So it is with mythic ice when left out." },
		},
	},
	{
		name = "tycoon_zone", label = "Tycoon: colder, or hotter", system = "Tycoon", classes = { "BasePart" },
		help = "Ice melts at its own pace in here, and its name comes up as you walk in.",
		attributes = {
			{ name = "Melt", type = "number", help = "0.5 half as fast as outside, 1.5 half as fast again." },
			{ name = "Label", type = "string", help = "DEEP FROST CAVE." },
			{ name = "Area", type = "string", help = "The place it is, in one word (cave): walked into, it has been found. Its gate and its outpost have the same." },
			{ name = "Rebirths", type = "number", help = "Its ice breaks only for who has been reborn so often: what its gate says." },
		},
	},
	{
		name = "tycoon_gate", label = "Tycoon: a gate", system = "Tycoon", classes = { "BasePart" },
		help = "Shut, for whoever has not been reborn often enough. Each player has it open or shut for themselves.",
		attributes = {
			{ name = "Rebirths", type = "number", help = "How often. 1 when left out." },
			{ name = "Label", type = "string", help = "What is behind it, written over it." },
			{ name = "Area", type = "string", help = "The Area of the zone behind it." },
		},
	},
	{
		name = "tycoon_post", label = "Tycoon: an outpost", system = "Tycoon", classes = { "Model", "BasePart" },
		help = "Stepped on, with the money, it is that player's for good: their ice sells there, for 80% of what it fetches at home, and they can travel to it. A part of it named Pad is what is stepped on, one named Flag goes green.",
		attributes = {
			{ name = "Area", type = "string", help = "The place it is in: its zone's Area." },
			{ name = "Label", type = "string", help = "Its name, over it and in the menu." },
			{ name = "Price", type = "number", help = "What it costs to build." },
		},
	},
	{
		name = "tycoon_relic", label = "Tycoon: a relic", system = "Tycoon", classes = { "Model", "BasePart" },
		help = "Something to find. Walked up to it is taken, once by each player, and all they sell is worth 5% more for good.",
		attributes = {
			{ name = "Number", type = "number", help = "1, 2, 3...: which it is, a number each. Saves go by it." },
			{ name = "Label", type = "string", help = "What it is: MAMMOTH TUSK." },
		},
	},
	{
		name = "tycoon_stand", label = "Tycoon: a relic, on a plot", system = "Tycoon", classes = { "Model", "BasePart" },
		help = "In a plot: seen once its owner has found the relic of that number.",
		attributes = { { name = "Number", type = "number", help = "The relic's." } },
	},
}
