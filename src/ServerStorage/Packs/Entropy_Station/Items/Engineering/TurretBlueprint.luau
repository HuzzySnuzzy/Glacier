-- Turret Blueprint -- Entropy Station pack item (engineer build).
-- Carried as a packed kit; held, it is placed (Entropy Station: building),
-- and the engine's engineers take it from there (EngineerServer). Its world
-- model is the box beside this module.
return {
	name = "Turret Blueprint",
	slot = "utility",
	heldModel = "EntropyKit",

	survival = {
		category = "Build",
		stack = 3,
		description = "Marks where an engineer's drones build a turret. The turret's cost comes from a depot.",
		place = { grid = 0.5, rotate = 15, turretSite = true },
		recipe = {
			station = "Workbench",
			inputs = { { "Plastic", 1 }, { "Tape", 1 } },
		},
	},
}
