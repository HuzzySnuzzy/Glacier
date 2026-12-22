-- Cloth -- Entropy Station pack item.
-- Its world model is the box beside this module (Cloth.model.json). Replace
-- it with real art of the same name and nothing else has to change.
return {
	name = "Cloth",
	slot = "utility",

	-- What the Entropy Station system reads. Every field is optional.
	survival = {
		category = "Resource",
		stack = 50,
		description = "Torn fabric. Bandages, rope, padding.",
	},
}
