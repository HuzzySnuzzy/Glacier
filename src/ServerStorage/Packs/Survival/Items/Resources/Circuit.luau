-- Circuit Board -- Survival pack item.
-- Its world model is the box beside this module (Circuit.model.json). Replace
-- it with real art of the same name and nothing else has to change.
return {
	name = "Circuit Board",
	slot = "utility",

	-- What the Survival system reads. Every field is optional.
	survival = {
		category = "Resource",
		stack = 20,
		description = "A populated board pulled from dead equipment.",
	},
}
