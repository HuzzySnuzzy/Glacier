-- Scrap Metal -- Entropy Station pack item.
-- Its world model is the box beside this module (ScrapMetal.model.json). Replace
-- it with real art of the same name and nothing else has to change.
return {
	name = "Scrap Metal",
	slot = "utility",
	-- Worth this much at a Material Depot (engineers' drones build with it).
	material = 1,

	-- What the Entropy Station system reads. Every field is optional.
	survival = {
		category = "Resource",
		stack = 50,
		description = "Bent offcuts and brackets. Most of what you build starts here.",
	},
}
