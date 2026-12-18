-- Technician Overalls -- Entropy Station pack item (worn gear, Technician set).
-- WORN, not held: right-click it in the bag, Wear. While it is on it gives
-- the bonuses below (ReplicatedStorage.GlacierModules.Classes); with the rest of its set
-- on, the set's bonus too (the pack's ArmorSets module). Its world model is
-- the box beside this module.
return {
	name = "Technician Overalls",
	slot = "utility",

	gear = {
		slot = "body",   -- head, body, legs or accessory
		set = "Technician",
		bonuses = {
			engineer = { damage = 0.05 },
		},
		-- How it looks worn (catalog ids, as an NPC's look):
		-- look = { shirt = { 0 }, pants = { 0 }, accessories = { 0 } },
	},

	survival = {
		category = "Gear",
		stack = 1,
		description = "Pockets for everything. Engineer: turrets hit 5% harder. Part of the Technician set.",
		recipe = {
			station = "Workbench",
			inputs = { { "Cloth", 3 }, { "Wire", 1 } },
		},
	},
}
