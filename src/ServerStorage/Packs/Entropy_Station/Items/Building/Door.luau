-- Door -- Entropy Station pack item.
-- Its world model is the box beside this module (Door.model.json). Replace
-- it with real art of the same name and nothing else has to change.
return {
	name = "Door",
	slot = "utility",
	-- Carried as a packed kit; held, it is placed (Entropy Station: building).
	heldModel = "EntropyKit",

	-- What the Entropy Station system reads. Every field is optional.
	survival = {
		category = "Build",
		stack = 5,
		description = "A hinged door. Use it to open and close it.",
		place = { grid = 1, rotate = 90, door = true },
		recipe = {
			station = "Workbench",
			inputs = { { "MetalPlate", 2 }, { "Pipe", 1 }, { "Wire", 1 } },
		},
		-- Taken apart (Salvage in the bag), it gives back some of this.
		salvage = { { "MetalPlate", 1 }, { "Pipe", 1 } },
	},
}
