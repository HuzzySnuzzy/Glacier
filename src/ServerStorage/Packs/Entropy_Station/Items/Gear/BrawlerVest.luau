-- Brawler Vest -- Entropy Station pack item (worn gear).
-- WORN, not held: right-click it in the bag, Wear. While it is on it gives
-- the bonuses below (ReplicatedStorage.GlacierModules.Classes); one piece per slot. Part
-- of the Brawler set (the pack's ArmorSets module). Its world model is the box
-- beside this module.
return {
	name = "Brawler Vest",
	slot = "utility",

	gear = {
		slot = "body",   -- head, body, legs or accessory
		set = "Brawler",
		bonuses = {
			melee = { damage = 0.15, speed = 0.10 },
		},
	},

	survival = {
		category = "Gear",
		stack = 1,
		description = "Padded and strapped down. Melee: +15% damage, swings 10% faster.",
		recipe = {
			station = "Workbench",
			inputs = { { "Cloth", 3 }, { "MetalPlate", 1 } },
		},
	},
}
