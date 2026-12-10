-- Pipe -- Entropy Station pack item.
-- Its world model is the box beside this module (Pipe.model.json). Replace
-- it with real art of the same name and nothing else has to change.
return {
	name = "Pipe",
	slot = "utility",
	-- Worth this much at a Material Depot (engineers' drones build with it).
	material = 2,

	-- What the Entropy Station system reads. Every field is optional.
	survival = {
		category = "Resource",
		stack = 20,
		description = "A length of steel pipe. Structure, or a weapon in a pinch.",
	},
}
