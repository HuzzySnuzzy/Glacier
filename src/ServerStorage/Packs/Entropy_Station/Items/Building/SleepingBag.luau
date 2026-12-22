-- Sleeping Bag -- Entropy Station pack item.
-- Its world model is the box beside this module (SleepingBag.model.json). Replace
-- it with real art of the same name and nothing else has to change.
return {
	name = "Sleeping Bag",
	slot = "utility",
	-- Carried as a packed kit; held, it is placed (Entropy Station: building).
	heldModel = "EntropyKit",

	-- What the Entropy Station system reads. Every field is optional.
	survival = {
		category = "Build",
		stack = 2,
		description = "Somewhere to sleep that is not the floor. Sleep to restore energy; it is also where you wake up after dying.",
		place = { grid = 0.5, rotate = 15, bed = true },
		recipe = {
			inputs = { { "Cloth", 4 }, { "Rope", 1 } },
		},
		salvage = { { "Cloth", 2 } },
	},
}
