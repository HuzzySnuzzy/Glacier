-- Marksman Coat -- Entropy Station pack item (worn gear, Marksman set).
-- WORN, not held: right-click it in the bag, Wear. While it is on it gives
-- the bonuses below (ReplicatedStorage.GlacierModules.Classes); with the rest of its set
-- on, the set's bonus too (the pack's ArmorSets module). Its world model is
-- the box beside this module.
return {
	name = "Marksman Coat",
	slot = "utility",

	gear = {
		slot = "body",   -- head, body, legs or accessory
		set = "Marksman",
		bonuses = {
			ranged = { damage = 0.05 },
		},
		-- How it looks worn (catalog ids, as an NPC's look):
		-- look = { shirt = { 0 }, pants = { 0 }, accessories = { 0 } },
	},

	survival = {
		category = "Gear",
		stack = 1,
		description = "A long coat with ammo loops. Ranged: +5% damage. Part of the Marksman set.",
		recipe = {
			station = "Workbench",
			inputs = { { "Cloth", 3 }, { "Plastic", 1 } },
		},
	},
}
