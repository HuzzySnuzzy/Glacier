-- Marksman Goggles -- Entropy Station pack item (worn gear).
-- WORN, not held: right-click it in the bag, Wear. While it is on it gives
-- the bonuses below (ReplicatedStorage.GlacierModules.Classes); one piece per slot. Part
-- of the Marksman set (the pack's ArmorSets module). Its world model is the box
-- beside this module.
return {
	name = "Marksman Goggles",
	slot = "utility",

	gear = {
		slot = "head",   -- head, body, legs or accessory
		set = "Marksman",
		bonuses = {
			ranged = { damage = 0.10, speed = 0.05 },
		},
	},

	survival = {
		category = "Gear",
		stack = 1,
		description = "Scratched but clear. Ranged: +10% damage, fires 5% faster.",
		recipe = {
			station = "Workbench",
			inputs = { { "Plastic", 2 }, { "Tape", 1 } },
		},
	},
}
