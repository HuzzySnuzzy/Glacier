-- ModuleScript: Zombies/Craftables -- what can be built at a bench
--
-- Plain data (Dev Tools' Hooks tab, Zombies > Craftables, writes it). Each
-- entry is a thing found in parts around the map (CraftPart tags), put
-- together at any bench that takes it (CraftBench tags), and taken from that
-- bench after, as many times as anyone likes:
--
--   [id] = {
--     name      shown on the bench and in the parts box ("Zombie Shield")
--     parts     1 to 6, in order: { id = "body", name = "Shield body" }.
--               The map's CraftPart tags name them (Craftable = this id,
--               Part = the part's id).
--     gives     "shield": the Zombies shield (slot 4, blocks from the front
--               held and from behind on your back, bashes; Shield). Else a
--               weapon or item's name: handed to you as a gun is.
--     buildTime seconds holding use at the bench to build it (3)
--     takeTime  seconds holding use to take one (0.5)
--     cost      points to take one (0)
--   }
--
-- Its looks (Dev Tools: New Craftable makes them):
-- ReplicatedStorage.GlacierAssets.Craftables.<id> holding Finished (the built
-- thing, shown on the bench) and Parts.<part id> (each part, put on a
-- CraftPart marker that is only a spot). With none of its own, the shield
-- uses its weapon model and that model's Body, Top and Bottom.

return {
	shield = {
		name = "Zombie Shield",
		parts = {
			{ id = "body", name = "Shield body" },
			{ id = "top", name = "Shield top" },
			{ id = "bottom", name = "Shield bottom" },
		},
		gives = "shield",
		buildTime = 3,
		takeTime = 0.5,
		cost = 0,
	},
}
