-- Medic Armband -- Entropy Station pack item (worn gear).
-- WORN, not held: right-click it in the bag, Wear. While it is on it gives
-- the bonuses below (ReplicatedStorage.GlacierModules.Classes); one piece per slot. Its
-- world model is the box beside this module.
return {
	name = "Medic Armband",
	slot = "utility",

	gear = {
		slot = "accessory",   -- head, body, legs or accessory
		bonuses = {
			healer = { heal = 0.30, damage = 0.05 },
		},
	},

	survival = {
		category = "Gear",
		stack = 1,
		description = "A red-cross band. Healer: bolts mend 30% more, and hurt a little more.",
		recipe = {
			station = "Workbench",
			inputs = { { "Cloth", 2 }, { "Plastic", 1 } },
		},
	},
}
