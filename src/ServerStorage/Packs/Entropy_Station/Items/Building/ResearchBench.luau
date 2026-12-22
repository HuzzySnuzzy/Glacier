-- Research Bench -- Entropy Station pack item.
-- Its world model is the box beside this module (ResearchBench.model.json). Replace
-- it with real art of the same name and nothing else has to change.
return {
	name = "Research Bench",
	slot = "utility",
	-- Carried as a packed kit; held, it is placed (Entropy Station: building).
	heldModel = "EntropyKit",

	-- What the Entropy Station system reads. Every field is optional.
	survival = {
		category = "Build",
		stack = 1,
		description = "Analyze strange parts here to work out what can be made from them. Recipes that need a part you have not analyzed stay locked.",
		place = { grid = 0.5, rotate = 15, station = "Research" },
		recipe = {
			station = "Workbench",
			inputs = { { "MetalPlate", 2 }, { "Wire", 2 }, { "Plastic", 2 } },
		},
		salvage = { { "MetalPlate", 1 }, { "Wire", 1 } },
	},
}
