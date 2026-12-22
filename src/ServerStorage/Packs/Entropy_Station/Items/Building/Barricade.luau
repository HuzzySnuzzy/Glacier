-- Barricade -- Entropy Station pack item.
-- Its world model is the box beside this module (Barricade.model.json). Replace
-- it with real art of the same name and nothing else has to change.
return {
	name = "Barricade",
	slot = "utility",
	-- Carried as a packed kit; held, it is placed (Entropy Station: building).
	heldModel = "EntropyKit",

	-- What the Entropy Station system reads. Every field is optional.
	survival = {
		category = "Build",
		stack = 10,
		description = "Scrap lashed together. Quick cover, no bench needed.",
		place = { grid = 0.5, rotate = 15 },
		recipe = {
			inputs = { { "ScrapMetal", 4 }, { "Tape", 1 } },
		},
		-- Taken apart (Salvage in the bag), it gives back some of this.
		salvage = { { "ScrapMetal", 3 } },
	},
}
