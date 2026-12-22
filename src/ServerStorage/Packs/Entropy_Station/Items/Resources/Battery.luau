-- Battery -- Entropy Station pack item.
-- Its world model is the box beside this module (Battery.model.json). Replace
-- it with real art of the same name and nothing else has to change.
return {
	name = "Battery",
	slot = "utility",

	-- What the Entropy Station system reads. Every field is optional.
	survival = {
		category = "Resource",
		stack = 20,
		-- An advanced part: recipes that use it stay locked until it has been
		-- analyzed at a Research Bench.
		research = true,
		description = "Still holds a charge. Powers lamps and anything else that hums.",
		-- Taken apart (Salvage in the bag), it gives back some of this.
		salvage = { { "ScrapMetal", 1 }, { "Wire", 1 } },
	},
}
