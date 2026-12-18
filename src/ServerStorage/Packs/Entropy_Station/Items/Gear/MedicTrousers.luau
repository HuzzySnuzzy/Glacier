-- Medic Trousers -- Entropy Station pack item (worn gear, FieldMedic set).
-- WORN, not held: right-click it in the bag, Wear. While it is on it gives
-- the bonuses below (ReplicatedStorage.GlacierModules.Classes); with the rest of its set
-- on, the set's bonus too (the pack's ArmorSets module). Its world model is
-- the box beside this module.
return {
	name = "Medic Trousers",
	slot = "utility",

	gear = {
		slot = "legs",   -- head, body, legs or accessory
		set = "FieldMedic",
		bonuses = {
			healer = { damage = 0.05 },
		},
		-- How it looks worn (catalog ids, as an NPC's look):
		-- look = { shirt = { 0 }, pants = { 0 }, accessories = { 0 } },
	},

	survival = {
		category = "Gear",
		stack = 1,
		description = "Scrub trousers. Healer: bolts hurt 5% more. Part of the Field Medic set.",
		recipe = {
			station = "Workbench",
			inputs = { { "Cloth", 2 } },
		},
	},
}
