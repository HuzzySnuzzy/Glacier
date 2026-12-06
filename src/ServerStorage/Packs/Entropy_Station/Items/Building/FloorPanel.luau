-- Floor Panel -- Entropy Station pack item.
-- Its world model is the box beside this module (FloorPanel.model.json). Replace
-- it with real art of the same name and nothing else has to change.
return {
	name = "Floor Panel",
	slot = "utility",
	-- Carried as a packed kit; held, it is placed (Entropy Station: building).
	heldModel = "EntropyKit",

	-- What the Entropy Station system reads. Every field is optional.
	survival = {
		category = "Build",
		stack = 10,
		description = "A floor section to build on. Snaps to a 3 stud grid.",
		place = { grid = 3, rotate = 90 },
		recipe = {
			station = "Workbench",
			inputs = { { "MetalPlate", 1 }, { "ScrapMetal", 2 } },
		},
		-- Taken apart (Salvage in the bag), it gives back some of this.
		salvage = { { "ScrapMetal", 2 } },
	},
}
