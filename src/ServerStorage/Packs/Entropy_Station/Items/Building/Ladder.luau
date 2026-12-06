-- Ladder -- Entropy Station pack item.
-- Its world model is the box beside this module (Ladder.model.json). Replace
-- it with real art of the same name and nothing else has to change.
return {
	name = "Ladder",
	slot = "utility",
	-- Carried as a packed kit; held, it is placed (Entropy Station: building).
	heldModel = "EntropyKit",

	-- What the Entropy Station system reads. Every field is optional.
	survival = {
		category = "Build",
		stack = 5,
		description = "Pipes and rope. Climb it like any ladder.",
		place = { grid = 0.5, rotate = 90 },
		recipe = {
			station = "Workbench",
			inputs = { { "Pipe", 4 }, { "Rope", 1 } },
		},
		-- Taken apart (Salvage in the bag), it gives back some of this.
		salvage = { { "Pipe", 2 } },
	},
}
