-- Empty Bottle -- Entropy Station pack item.
-- Its world model is the box beside this module (EmptyBottle.model.json). Replace
-- it with real art of the same name and nothing else has to change.
return {
	name = "Empty Bottle",
	slot = "utility",

	-- What the Entropy Station system reads. Every field is optional.
	survival = {
		category = "Resource",
		stack = 10,
		description = "Fill it at a sink or a water cooler. Or take it apart for plastic.",
		salvage = { { "Plastic", 1 } },
	},
}
