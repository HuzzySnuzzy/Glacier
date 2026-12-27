-- ModuleScript: Tycoon/Sounds -- the pack's own sound keys (SoundKeys' shape; merged at
-- install). Each is a sound that comes with Roblox or the engine, played at a speed that
-- suits it: put your own ids in their place.
--
--   ty_chip    a blow to the ice            ty_break   a piece comes off
--   ty_hard    that pick will not do        ty_take    a piece in your arms, on your sled
--   ty_tip     a load into the hopper       ty_melted  some of it has gone
--   ty_bought  something of your plot built ty_storm   a blizzard
--   ty_drone   a drone has its piece off
--
-- Money is the engine's xp_gain, all of it bought its medal (SoundKeys).
return {
	ty_chip   = { ids = { "rbxassetid://93748663519982", "rbxassetid://99255639682760", "rbxassetid://122511104023124" }, volume = 0.55, range = 60, speed = 1.25 },
	ty_break  = { ids = { "rbxasset://sounds/glassbreak.wav" }, volume = 0.8, range = 80, speed = 0.9 },
	ty_drone  = { ids = { "rbxasset://sounds/glassbreak.wav" }, volume = 0.3, range = 45, speed = 1.35 },
	ty_hard   = { ids = { "rbxassetid://98609496290942", "rbxassetid://93157546246483" }, volume = 0.7, range = 60, speed = 0.8 },
	ty_take   = { ids = { "rbxasset://sounds/electronicpingshort.wav" }, volume = 0.35, range = 1, speed = 1.5 },
	ty_tip    = { ids = { "rbxasset://sounds/collide.wav" }, volume = 0.6, range = 50, speed = 0.8 },
	ty_melted = { ids = { "rbxasset://sounds/impact_water.mp3" }, volume = 0.45, range = 1, speed = 1.3 },
	ty_bought = { ids = { "rbxasset://sounds/electronicpingshort.wav" }, volume = 0.6, range = 1, speed = 0.8 },
	ty_storm  = { ids = { "rbxasset://sounds/electronicpingshort.wav" }, volume = 0.6, range = 1, speed = 0.45 },
}
