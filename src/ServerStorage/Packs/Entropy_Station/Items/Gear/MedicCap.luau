-- Medic Cap -- Entropy Station pack item (worn gear, FieldMedic set).
-- WORN, not held: right-click it in the bag, Wear. While it is on it gives
-- the bonuses below (ReplicatedStorage.GlacierModules.Classes); with the rest of its set
-- on, the set's bonus too (the pack's ArmorSets module). Its world model is
-- the box beside this module.
return {
	name = "Medic Cap",
	slot = "utility",

	gear = {
		slot = "head",   -- head, body, legs or accessory
		set = "FieldMedic",
		bonuses = {
			healer = { heal = 0.10 },
		},
		-- How it looks worn (catalog ids, as an NPC's look):
		-- look = { shirt = { 0 }, pants = { 0 }, accessories = { 0 } },
	},

	survival = {
		category = "Gear",
		stack = 1,
		description = "A clean surgical cap. Healer: bolts mend 10% more. Part of the Field Medic set.",
		recipe = {
			station = "Workbench",
			inputs = { { "Cloth", 1 }, { "Plastic", 1 } },
		},
	},
}
