-- ModuleScript: ReplicatedStorage/GlacierModules/WeaponFXImages
-- THE PICTURES THE WEAPON EFFECTS USE: muzzle flashes, impacts, bullet
-- holes, rockets and blasts (WeaponFX says how each is laid out and used).
--
-- They are in assets/weaponfx, drawn by tools/make_weaponfx_textures.py.
-- Upload them (Studio: View > Asset Manager > Bulk Import) and put each id
-- here. ONE LEFT AT 0 IS NOT MISSED: what uses it goes on looking as it did,
-- with Roblox's own smoke, spark and fire pictures.
--
-- Your own work as long as they are laid out the same way (WeaponFX.SHEETS).

return {
	-- Flipbooks
	flash       = 0,   -- flash.png        four muzzle flashes
	jet         = 0,   -- jet.png          four tongues of flame out of the barrel
	puff        = 0,   -- puff.png         gun smoke billowing (barrels, rockets, blasts)
	haze        = 0,   -- haze.png         four drifts of dust hanging in the air (big guns)
	burst       = 0,   -- burst.png        dust kicked off a surface
	blood       = 0,   -- blood.png        a spray of blood (grey: coloured in game). Can stay 0: a puff of mist stands in
	splash      = 0,   -- splash.png       a round going into water
	arcs        = 0,   -- arcs.png         crackling electricity (upgraded and charge guns)

	-- Stills
	ring        = 0,   -- ring.png         a shock ring
	spark       = 0,   -- spark.png        one spark
	chip        = 0,   -- chip.png         a chip of stone
	splinter    = 0,   -- splinter.png     a sliver of wood
	shard       = 0,   -- shard.png        a piece of glass
	leaf        = 0,   -- leaf.png         a leaf

	-- Bullet holes
	hole_stone  = 0,   -- hole_stone.png
	hole_metal  = 0,   -- hole_metal.png
	hole_wood   = 0,   -- hole_wood.png
	hole_glass  = 0,   -- hole_glass.png
}
