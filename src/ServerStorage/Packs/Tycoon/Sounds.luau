-- ModuleScript: Tycoon/Sounds -- the pack's own sound keys (SoundKeys' shape; merged at
-- install). Each is a sound that comes with Roblox or the engine, played at a speed that
-- suits it: put your own ids in their place.
--
--   ty_chip    a blow to the ice            ty_break   a piece comes off
--   ty_hard    that pick will not do        ty_take    a piece in your arms, on your sled
--   ty_tip     a load into the hopper       ty_melted  some of it has gone
--   ty_bought  something of your plot built ty_storm   a blizzard
--   ty_drone   a drone has its piece off      ty_blast   a stick of dynamite
--   ty_level   a workshop level, or ten      ty_double  one that doubles it all
--   ty_goal    a goal, an order              ty_relic   a relic found
--   ty_place   somewhere new, an outpost     ty_rebirth begun again, and better for it
--
-- Money is the engine's xp_gain, all of it bought its medal (SoundKeys).
return {
	ty_chip   = { ids = { "rbxassetid://9119050772", "rbxassetid://9119050283", "rbxassetid://9119050441", "rbxassetid://9119050444" }, volume = 1, range = 70 },
	ty_break  = { ids = { "rbxasset://sounds/glassbreak.wav" }, volume = 0.8, range = 80, speed = 0.9 },
	ty_drone  = { ids = { "rbxasset://sounds/glassbreak.wav" }, volume = 0.3, range = 45, speed = 1.35 },
	ty_hard   = { ids = { "rbxassetid://98609496290942", "rbxassetid://93157546246483" }, volume = 0.7, range = 60, speed = 0.8 },
	ty_take   = { ids = { "rbxasset://sounds/electronicpingshort.wav" }, volume = 0.35, range = 1, speed = 1.5 },
	ty_tip    = { ids = { "rbxasset://sounds/collide.wav" }, volume = 0.6, range = 50, speed = 0.8 },
	ty_melted = { ids = { "rbxasset://sounds/impact_water.mp3" }, volume = 0.45, range = 1, speed = 1.3 },
	ty_bought = { ids = { "rbxasset://sounds/electronicpingshort.wav" }, volume = 0.6, range = 1, speed = 0.8 },
	ty_blast  = { ids = { "rbxassetid://126212934401370", "rbxassetid://101767123218902" }, volume = 0.9, range = 220, pitch = 1.1 },
	ty_level  = { ids = { "rbxasset://sounds/electronicpingshort.wav" }, volume = 0.45, range = 1, speed = 1.1 },
	ty_double = { ids = { "rbxassetid://9046538585" }, volume = 0.7, range = 1 },
	ty_goal   = { ids = { "rbxassetid://1843650492" }, volume = 0.8, range = 1 },
	ty_relic  = { ids = { "rbxassetid://9046538585" }, volume = 1, range = 1 },
	ty_place  = { ids = { "rbxassetid://9047014318" }, volume = 0.8, range = 1 },
	ty_rebirth = { ids = { "rbxassetid://9046536508" }, volume = 1.1, range = 1 },
	ty_storm  = { ids = { "rbxasset://sounds/electronicpingshort.wav" }, volume = 0.6, range = 1, speed = 0.45 },
}
