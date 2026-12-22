-- Infiltrator Boots -- Entropy Station pack item (worn gear, Infiltrator set).
-- WORN, not held: right-click it in the bag, Wear. While it is on it gives
-- the bonuses below (ReplicatedStorage.GlacierModules.Classes); with the rest of its set
-- on, the set's bonus too (the pack's ArmorSets module). Its world model is
-- the box beside this module.
return {
	name = "Infiltrator Boots",
	slot = "utility",

	gear = {
		slot = "legs",   -- head, body, legs or accessory
		set = "Infiltrator",
		bonuses = {
			rogue = { stealthRegen = 0.25 },
		},
		-- How it looks worn (catalog ids, as an NPC's look):
		-- look = { shirt = { 0 }, pants = { 0 }, accessories = { 0 } },
	},

	survival = {
		category = "Gear",
		stack = 1,
		description = "Soft soles. Rogue: stealth fills 25% faster. Part of the Infiltrator set.",
		recipe = {
			station = "Workbench",
			inputs = { { "Cloth", 2 }, { "Plastic", 1 } },
		},
	},
}
