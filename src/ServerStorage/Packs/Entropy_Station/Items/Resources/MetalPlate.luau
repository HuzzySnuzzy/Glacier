-- Metal Plate -- Entropy Station pack item.
-- Its world model is the box beside this module (MetalPlate.model.json). Replace
-- it with real art of the same name and nothing else has to change.
return {
	name = "Metal Plate",
	slot = "utility",
	-- Worth this much at a Material Depot (engineers' drones build with it).
	material = 3,

	-- What the Entropy Station system reads. Every field is optional.
	survival = {
		category = "Resource",
		stack = 30,
		description = "Scrap hammered flat. Walls and floors are made of these.",
		recipe = {
			station = "Workbench",
			inputs = { { "ScrapMetal", 3 } },
		},
		-- Taken apart (Salvage in the bag), it gives back some of this.
		salvage = { { "ScrapMetal", 2 } },
	},
}
