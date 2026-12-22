-- Kitchen Stove -- Entropy Station pack item.
-- Its world model is the box beside this module (KitchenStove.model.json). Replace
-- it with real art of the same name and nothing else has to change.
return {
	name = "Kitchen Stove",
	slot = "utility",
	-- Carried as a packed kit; held, it is placed (Entropy Station: building).
	heldModel = "EntropyKit",

	-- What the Entropy Station system reads. Every field is optional.
	survival = {
		category = "Build",
		stack = 1,
		description = "Cooks what you would rather not eat raw. Cooking recipes need one nearby.",
		place = { grid = 0.5, rotate = 15, station = "Stove" },
		recipe = {
			station = "Workbench",
			inputs = { { "MetalPlate", 2 }, { "Pipe", 1 }, { "Circuit", 1 }, { "Wire", 2 } },
		},
		salvage = { { "MetalPlate", 1 }, { "Wire", 1 } },
	},
}
