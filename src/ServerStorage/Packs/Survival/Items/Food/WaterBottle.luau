-- Water Bottle -- Survival pack item.
-- Its world model is the box beside this module (WaterBottle.model.json). Replace
-- it with real art of the same name and nothing else has to change.
return {
	name = "Water Bottle",
	slot = "utility",

	-- What the Survival system reads. Every field is optional.
	survival = {
		category = "Food",
		stack = 10,
		description = "Clean water. Restores thirst.",
		consume = { thirst = 40 },
	},
}
