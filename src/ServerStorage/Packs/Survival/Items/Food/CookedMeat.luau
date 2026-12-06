-- Cooked Meat -- Survival pack item.
-- Its world model is the box beside this module (CookedMeat.model.json). Replace
-- it with real art of the same name and nothing else has to change.
return {
	name = "Cooked Meat",
	slot = "utility",

	-- Held in a hand slot, the trigger uses one (the Survival pack says what
	-- that does). This is how long it takes.
	useTime = 1.2,

	-- What the Survival system reads. Every field is optional.
	survival = {
		category = "Food",
		stack = 10,
		description = "Mystery meat, made less mysterious by heat. Filling, and safe.",
		consume = { hunger = 40, cooked = true },
		recipe = {
			station = "Stove",
			inputs = { { "MysteryMeat", 1 } },
		},
	},
}
