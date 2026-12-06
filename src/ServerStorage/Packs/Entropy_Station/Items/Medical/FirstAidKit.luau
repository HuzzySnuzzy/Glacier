-- First Aid Kit -- Entropy Station pack item.
-- Its world model is the box beside this module (FirstAidKit.model.json). Replace
-- it with real art of the same name and nothing else has to change.
return {
	name = "First Aid Kit",
	slot = "utility",
	-- Held in a hand slot, the trigger uses one (the Entropy Station pack says what
	-- that does). This is how long it takes.
	useTime = 1.0,

	-- What the Entropy Station system reads. Every field is optional.
	survival = {
		category = "Medical",
		stack = 5,
		description = "Everything for a bad day. Restores a lot of health.",
		consume = { heal = 60 },
		recipe = {
			station = "Workbench",
			inputs = { { "Bandage", 2 }, { "Tape", 1 }, { "Plastic", 1 } },
		},
		-- Taken apart (Salvage in the bag), it gives back some of this.
		salvage = { { "Bandage", 1 }, { "Plastic", 1 } },
	},
}
