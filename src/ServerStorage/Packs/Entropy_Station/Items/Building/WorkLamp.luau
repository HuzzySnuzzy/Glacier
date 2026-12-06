-- Work Lamp -- Entropy Station pack item.
-- Its world model is the box beside this module (WorkLamp.model.json). Replace
-- it with real art of the same name and nothing else has to change.
return {
	name = "Work Lamp",
	slot = "utility",
	-- Carried as a packed kit; held, it is placed (Entropy Station: building).
	heldModel = "EntropyKit",

	-- What the Entropy Station system reads. Every field is optional.
	survival = {
		category = "Build",
		stack = 5,
		description = "A battery lamp on a stand. Use it to switch it on and off.",
		place = { grid = 0.5, rotate = 15, lamp = true },
		recipe = {
			station = "Workbench",
			inputs = { { "Battery", 1 }, { "Wire", 2 }, { "ScrapMetal", 1 } },
		},
		-- Taken apart (Salvage in the bag), it gives back some of this.
		salvage = { { "Wire", 1 }, { "ScrapMetal", 1 } },
	},
}
