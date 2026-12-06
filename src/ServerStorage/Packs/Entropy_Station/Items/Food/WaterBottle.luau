-- Water Bottle -- Entropy Station pack item.
-- Its world model is the box beside this module (WaterBottle.model.json). Replace
-- it with real art of the same name and nothing else has to change.
return {
	name = "Water Bottle",
	slot = "utility",
	-- Held in a hand slot, the trigger uses one (the Entropy Station pack says what
	-- that does). This is how long it takes.
	useTime = 1.0,

	-- What the Entropy Station system reads. Every field is optional.
	survival = {
		category = "Food",
		stack = 10,
		description = "Clean water. Restores thirst.",
		consume = { thirst = 40 },
		returns = "EmptyBottle",   -- what is left in your hand
	},
}
