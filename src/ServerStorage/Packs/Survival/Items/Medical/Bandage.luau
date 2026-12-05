-- Bandage -- Survival pack item.
-- Its world model is the box beside this module (Bandage.model.json). Replace
-- it with real art of the same name and nothing else has to change.
return {
	name = "Bandage",
	slot = "utility",

	-- What the Survival system reads. Every field is optional.
	survival = {
		category = "Medical",
		stack = 10,
		description = "Clean cloth strips. Restores a little health.",
		consume = { heal = 20 },
		recipe = {
			inputs = { { "Cloth", 2 } },
		},
	},
}
