-- Rope -- Entropy Station pack item.
-- Its world model is the box beside this module (Rope.model.json). Replace
-- it with real art of the same name and nothing else has to change.
return {
	name = "Rope",
	slot = "utility",

	-- What the Entropy Station system reads. Every field is optional.
	survival = {
		category = "Resource",
		stack = 20,
		description = "Cloth twisted into something that will take weight.",
		recipe = {
			inputs = { { "Cloth", 3 } },
		},
		-- Taken apart (Salvage in the bag), it gives back some of this.
		salvage = { { "Cloth", 2 } },
	},
}
