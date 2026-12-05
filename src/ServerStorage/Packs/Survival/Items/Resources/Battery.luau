-- Battery -- Survival pack item.
-- Its world model is the box beside this module (Battery.model.json). Replace
-- it with real art of the same name and nothing else has to change.
return {
	name = "Battery",
	slot = "utility",

	-- What the Survival system reads. Every field is optional.
	survival = {
		category = "Resource",
		stack = 20,
		description = "Still holds a charge. Powers lamps and anything else that hums.",
	},
}
