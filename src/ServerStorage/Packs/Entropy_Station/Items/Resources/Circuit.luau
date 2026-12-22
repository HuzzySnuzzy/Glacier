-- Circuit Board -- Entropy Station pack item.
-- Its world model is the box beside this module (Circuit.model.json). Replace
-- it with real art of the same name and nothing else has to change.
return {
	name = "Circuit Board",
	slot = "utility",
	-- Worth this much at a Material Depot (engineers' drones build with it).
	material = 2,

	-- What the Entropy Station system reads. Every field is optional.
	survival = {
		category = "Resource",
		stack = 20,
		-- An advanced part: recipes that use it stay locked until it has been
		-- analyzed at a Research Bench.
		research = true,
		description = "A populated board pulled from dead equipment.",
		-- Taken apart (Salvage in the bag), it gives back some of this.
		salvage = { { "Wire", 1 }, { "Plastic", 1 } },
	},
}
