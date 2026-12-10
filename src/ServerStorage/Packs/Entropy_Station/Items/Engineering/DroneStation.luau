-- Drone Station -- Entropy Station pack item (engineer build).
-- Carried as a packed kit; held, it is placed (Entropy Station: building),
-- and the engine's engineers take it from there (EngineerServer). Its world
-- model is the box beside this module.
return {
	name = "Drone Station",
	slot = "utility",
	heldModel = "EntropyKit",

	survival = {
		category = "Build",
		stack = 3,
		description = "An engineer's landing pad: their drones live here, fetch materials from a depot and build turrets on their blueprints. One each.",
		place = { grid = 0.5, rotate = 15, droneStation = true },
		recipe = {
			station = "Workbench",
			inputs = { { "Circuit", 2 }, { "Battery", 1 }, { "ScrapMetal", 4 } },
		},
	},
}
