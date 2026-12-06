-- Storage Crate -- Entropy Station pack item.
-- Its world model is the box beside this module (StorageCrate.model.json). Replace
-- it with real art of the same name and nothing else has to change.
return {
	name = "Storage Crate",
	slot = "utility",
	-- Carried as a packed kit; held, it is placed (Entropy Station: building).
	heldModel = "EntropyKit",

	-- What the Entropy Station system reads. Every field is optional.
	survival = {
		category = "Build",
		stack = 5,
		description = "Holds 16 stacks. Use it to open it.",
		place = { grid = 0.5, rotate = 15, storage = 16 },
		recipe = {
			station = "Workbench",
			inputs = { { "MetalPlate", 2 }, { "ScrapMetal", 2 } },
		},
		-- Taken apart (Salvage in the bag), it gives back some of this.
		salvage = { { "MetalPlate", 1 }, { "ScrapMetal", 2 } },
	},
}
