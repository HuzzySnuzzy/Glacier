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
	flash       = 115354674688680,   -- flash.png        four muzzle flashes
	jet         = 130288802849490,   -- jet.png          four tongues of flame out of the barrel
	puff        = 131999084464801,   -- puff.png         gun smoke billowing (barrels, rockets, blasts)
	haze        = 117388805524822,   -- haze.png         four drifts of dust hanging in the air (big guns)
	burst       = 113896926003148,   -- burst.png        dust kicked off a surface
	blood       = 95941460852575,    -- blood.png        a spray of blood (grey: coloured in game). Can stay 0: a puff of mist stands in
	splash      = 78202851686894,    -- splash.png       a round going into water
	arcs        = 77188827051485,    -- arcs.png         crackling electricity (upgraded and charge guns)

	-- Stills
	ring        = 119430523270992,   -- ring.png         a shock ring
	spark       = 108920055613957,   -- spark.png        one spark
	chip        = 95685873654397,    -- chip.png         a chip of stone
	splinter    = 116550712403794,   -- splinter.png     a sliver of wood
	shard       = 133709882313068,   -- shard.png        a piece of glass
	leaf        = 136962797566236,   -- leaf.png         a leaf

	-- Bullet holes
	hole_stone  = 114905054744030,   -- hole_stone.png
	hole_metal  = 104040762991465,   -- hole_metal.png
	hole_wood   = 84296240906163,    -- hole_wood.png
	hole_glass  = 118877383804041,   -- hole_glass.png
}
