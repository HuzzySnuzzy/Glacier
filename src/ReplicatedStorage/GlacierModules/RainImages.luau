-- ModuleScript: RainImages
-- Parent: ReplicatedStorage
--
-- THE PICTURES rain, snow and frost are drawn with (Player/Rain, Player/Wetness,
-- Player/FrostEdge).
--
-- The PNGs are in the repo, in assets/rain and assets/frost
-- (tools/make_rain_textures.py and tools/make_frost_textures.py draw them).
-- Upload them in Studio -- View > Asset Manager > Bulk Import,
-- then right-click each > Copy Asset ID -- and paste the ids here: a number,
-- or "rbxassetid://123". One left at 0 is not drawn: without `streaks`
-- there is no falling rain to see, only its fog and its sound. (Without
-- `snow` plain round flakes fall, one by one, and thinner.)

return {
	streaks = 76233776669996,   -- streaks.png  falling drops
	splash  = 71332451878192,   -- splash.png   a drop bursting on the ground (2 x 2 frames)
	ripple  = 96003791140476,   -- ripple.png   the ring it leaves
	beads   = 92196591984310,   -- beads.png    water beaded on bodies and guns (tiles)
	drip    = 104032338790296,  -- drip.png     a drop falling off them
	snow    = 76646131393068,   -- snow.png     falling snowflakes
	frost     = 85167431015296,   -- frost.png      ice grown over bodies and guns (tiles)
	frostedge = 95958800578514,   -- frostedge.png  frost at the edges of your view
}
