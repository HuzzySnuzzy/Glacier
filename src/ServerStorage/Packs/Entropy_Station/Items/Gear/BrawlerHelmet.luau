-- Brawler Helmet -- Entropy Station pack item (worn gear, Brawler set).
-- WORN, not held: right-click it in the bag, Wear. While it is on it gives
-- the bonuses below (ReplicatedStorage.GlacierModules.Classes); with the rest of its set
-- on, the set's bonus too (the pack's ArmorSets module). Its world model is
-- the box beside this module.
return {
	name = "Brawler Helmet",
	slot = "utility",

	gear = {
		slot = "head",   -- head, body, legs or accessory
		set = "Brawler",
		bonuses = {
			melee = { damage = 0.05 },
		},
		-- How it looks worn (catalog ids, as an NPC's look):
		-- look = { shirt = { 0 }, pants = { 0 }, accessories = { 0 } },
	},

	survival = {
		category = "Gear",
		stack = 1,
		description = "A dented work helmet. Melee: +5% damage. Part of the Brawler set.",
		recipe = {
			station = "Workbench",
			inputs = { { "MetalPlate", 1 }, { "Cloth", 1 } },
		},
	},
}
