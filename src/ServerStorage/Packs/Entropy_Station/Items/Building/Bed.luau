-- Bed -- Entropy Station pack item.
-- Its world model is the box beside this module (Bed.model.json). Replace
-- it with real art of the same name and nothing else has to change.
return {
	name = "Bed",
	slot = "utility",
	-- Carried as a packed kit; held, it is placed (Entropy Station: building).
	heldModel = "EntropyKit",

	-- What the Entropy Station system reads. Every field is optional.
	survival = {
		category = "Build",
		stack = 1,
		description = "A proper bed. Sleep restores energy twice as fast as on a sleeping bag; it is also where you wake up after dying.",
		place = { grid = 0.5, rotate = 15, bed = true, restRate = 2 },
		recipe = {
			station = "Workbench",
			inputs = { { "MetalPlate", 2 }, { "Cloth", 4 }, { "Pipe", 2 } },
		},
		salvage = { { "MetalPlate", 1 }, { "Cloth", 2 } },
	},
}
