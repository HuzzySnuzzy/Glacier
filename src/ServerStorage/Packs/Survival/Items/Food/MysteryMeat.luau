-- Mystery Meat -- Survival pack item.
-- Its world model is the box beside this module (MysteryMeat.model.json). Replace
-- it with real art of the same name and nothing else has to change.
return {
	name = "Mystery Meat",
	slot = "utility",

	-- Held in a hand slot, the trigger uses one (the Survival pack says what
	-- that does). This is how long it takes.
	useTime = 1.2,

	-- What the Survival system reads. Every field is optional.
	survival = {
		category = "Food",
		stack = 10,
		description = "Off a zed. Edible, technically. Raw, it will probably make you sick; cook it on a stove.",
		consume = { hunger = 15, sickChance = 0.6 },
	},
}
