-- Workbench -- Entropy Station pack item.
-- Its world model is the box beside this module (Workbench.model.json). Replace
-- it with real art of the same name and nothing else has to change.
return {
	name = "Workbench",
	slot = "utility",
	-- Carried as a packed kit; held, it is placed (Entropy Station: building).
	heldModel = "EntropyKit",

	-- What the Entropy Station system reads. Every field is optional.
	survival = {
		category = "Build",
		stack = 2,
		description = "A sturdy table to work at. Unlocks most recipes while you stand near it.",
		place = { grid = 0.5, rotate = 15, station = "Workbench" },
		recipe = {
			inputs = { { "ScrapMetal", 6 }, { "Pipe", 2 }, { "Tape", 2 } },
		},
		-- Taken apart (Salvage in the bag), it gives back some of this.
		salvage = { { "ScrapMetal", 4 }, { "Pipe", 1 } },
	},
}
