-- Canned Food -- Survival pack item.
-- Its world model is the box beside this module (CannedFood.model.json). Replace
-- it with real art of the same name and nothing else has to change.
return {
	name = "Canned Food",
	slot = "utility",
	-- Held in a hand slot, the trigger uses one (the Survival pack says what
	-- that does). This is how long it takes.
	useTime = 1.0,

	-- What the Survival system reads. Every field is optional.
	survival = {
		category = "Food",
		stack = 10,
		description = "Cold, but food. Restores a lot of hunger and a little thirst.",
		consume = { hunger = 45, thirst = 5 },
	},
}
