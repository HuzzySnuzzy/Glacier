-- Technician Hardhat -- Entropy Station pack item (worn gear, Technician set).
-- WORN, not held: right-click it in the bag, Wear. While it is on it gives
-- the bonuses below (ReplicatedStorage.GlacierModules.Classes); with the rest of its set
-- on, the set's bonus too (the pack's ArmorSets module). Its world model is
-- the box beside this module.
return {
	name = "Technician Hardhat",
	slot = "utility",

	gear = {
		slot = "head",   -- head, body, legs or accessory
		set = "Technician",
		bonuses = {
			engineer = { buildSpeed = 0.10 },
		},
		-- How it looks worn (catalog ids, as an NPC's look):
		-- look = { shirt = { 0 }, pants = { 0 }, accessories = { 0 } },
	},

	survival = {
		category = "Gear",
		stack = 1,
		description = "A hardhat with a lamp clip. Engineer: builds 10% faster. Part of the Technician set.",
		recipe = {
			station = "Workbench",
			inputs = { { "Plastic", 2 }, { "Wire", 1 } },
		},
	},
}
