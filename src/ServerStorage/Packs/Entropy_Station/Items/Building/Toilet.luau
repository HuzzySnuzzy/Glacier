-- Toilet -- Entropy Station pack item.
-- Its world model is the box beside this module (Toilet.model.json). Replace
-- it with real art of the same name and nothing else has to change.
return {
	name = "Toilet",
	slot = "utility",
	-- Carried as a packed kit; held, it is placed (Entropy Station: building).
	heldModel = "EntropyKit",

	-- What the Entropy Station system reads. Every field is optional.
	survival = {
		category = "Build",
		stack = 1,
		description = "The single most important thing in any facility. Use it before you have an accident.",
		place = { grid = 0.5, rotate = 90, toilet = true },
		recipe = {
			station = "Workbench",
			inputs = { { "Plastic", 3 }, { "Pipe", 2 }, { "MetalPlate", 1 } },
		},
		salvage = { { "Plastic", 2 }, { "Pipe", 1 } },
	},
}
