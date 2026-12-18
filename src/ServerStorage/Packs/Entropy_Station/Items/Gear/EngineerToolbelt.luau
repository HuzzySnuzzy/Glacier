-- Engineer Toolbelt -- Entropy Station pack item (worn gear).
-- WORN, not held: right-click it in the bag, Wear. While it is on it gives
-- the bonuses below (ReplicatedStorage.GlacierModules.Classes); one piece per slot. Part
-- of the Technician set (the pack's ArmorSets module). Its world model is the box
-- beside this module.
return {
	name = "Engineer Toolbelt",
	slot = "utility",

	gear = {
		slot = "legs",   -- head, body, legs or accessory
		set = "Technician",
		bonuses = {
			engineer = { drones = 1, turrets = 1, buildSpeed = 0.25 },
		},
	},

	survival = {
		category = "Gear",
		stack = 1,
		description = "Pouches and a drone remote. Engineer: one drone per station, one more turret, builds 25% faster.",
		recipe = {
			station = "Workbench",
			inputs = { { "Cloth", 2 }, { "Wire", 2 }, { "Circuit", 1 } },
		},
	},
}
