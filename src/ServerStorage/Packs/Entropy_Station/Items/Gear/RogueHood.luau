-- Rogue Hood -- Entropy Station pack item (worn gear).
-- WORN, not held: right-click it in the bag, Wear. While it is on it gives
-- the bonuses below (ReplicatedStorage.GlacierModules.Classes); one piece per slot. Part
-- of the Infiltrator set (the pack's ArmorSets module). Its world model is the box
-- beside this module.
return {
	name = "Rogue Hood",
	slot = "utility",

	gear = {
		slot = "head",   -- head, body, legs or accessory
		set = "Infiltrator",
		bonuses = {
			rogue = { damage = 0.10, stealth = 100, stealthStrike = 0.5 },
		},
	},

	survival = {
		category = "Gear",
		stack = 1,
		description = "A dark hood. Rogue: +10% damage and a stealth meter -- hold back, then strike.",
		recipe = {
			station = "Workbench",
			inputs = { { "Cloth", 3 }, { "Rope", 1 } },
		},
	},
}
