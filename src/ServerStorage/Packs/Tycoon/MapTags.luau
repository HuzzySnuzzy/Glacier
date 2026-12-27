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
		name = "tycoon_giver", label = "Tycoon: gives a weapon", system = "Tycoon", classes = { "BasePart", "Model" },
		help = "Used (it needs GlacierUse as well) by the plot's owner, it hands over a weapon.",
		attributes = { { name = "Weapon", type = "string", help = "The weapon's class: ak47, M1911..." } },
	},
	{
		name = "tycoon_bounty", label = "Tycoon: pays when broken", system = "Tycoon", classes = { "BasePart", "Model" },
		help = "Whoever breaks it (it needs Destructible as well) is paid. RespawnTime brings it back.",
		attributes = { { name = "Worth", type = "number", help = "25 when left out." } },
	},
}
