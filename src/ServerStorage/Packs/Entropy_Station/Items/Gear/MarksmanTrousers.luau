-- Marksman Trousers -- Entropy Station pack item (worn gear, Marksman set).
-- WORN, not held: right-click it in the bag, Wear. While it is on it gives
-- the bonuses below (ReplicatedStorage.GlacierModules.Classes); with the rest of its set
-- on, the set's bonus too (the pack's ArmorSets module). Its world model is
-- the box beside this module.
return {
	name = "Marksman Trousers",
	slot = "utility",

	gear = {
		slot = "legs",   -- head, body, legs or accessory
		set = "Marksman",
		bonuses = {
			ranged = { speed = 0.05 },
		},
		-- How it looks worn (catalog ids, as an NPC's look):
		-- look = { shirt = { 0 }, pants = { 0 }, accessories = { 0 } },
	},

	survival = {
		category = "Gear",
		stack = 1,
		description = "Kneepads sewn on. Ranged: fires 5% faster. Part of the Marksman set.",
		recipe = {
			station = "Workbench",
			inputs = { { "Cloth", 2 }, { "Tape", 1 } },
		},
	},
}
