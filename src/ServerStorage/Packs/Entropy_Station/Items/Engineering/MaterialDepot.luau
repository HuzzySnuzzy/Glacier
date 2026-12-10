-- Material Depot -- Entropy Station pack item (engineer build).
-- Carried as a packed kit; held, it is placed (Entropy Station: building),
-- and the engine's engineers take it from there (EngineerServer). Its world
-- model is the box beside this module.
return {
	name = "Material Depot",
	slot = "utility",
	heldModel = "EntropyKit",

	survival = {
		category = "Build",
		stack = 3,
		description = "Everyone's store of building materials: use it to put in scrap, plates, pipe, wire and circuits. Engineers' drones take from it.",
		place = { grid = 0.5, rotate = 15, depot = true },
		recipe = {
			station = "Workbench",
			inputs = { { "MetalPlate", 2 }, { "ScrapMetal", 3 } },
		},
	},
}
