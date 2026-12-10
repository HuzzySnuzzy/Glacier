-- Wire -- Entropy Station pack item.
-- Its world model is the box beside this module (Wire.model.json). Replace
-- it with real art of the same name and nothing else has to change.
return {
	name = "Wire",
	slot = "utility",
	-- Worth this much at a Material Depot (engineers' drones build with it).
	material = 1,

	-- What the Entropy Station system reads. Every field is optional.
	survival = {
		category = "Resource",
		stack = 50,
		description = "A coil of copper wire, stripped from somewhere it was needed.",
	},
}
