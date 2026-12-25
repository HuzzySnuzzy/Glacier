-- ModuleScript: Multiplayer/Sounds -- the pack's own sound keys (SoundKeys'
-- shape; merged at install). Each is a sound that comes with Roblox, played
-- at a speed that suits it: put your own ids in their place.
--
--   mp_start     off you go                        mp_good     a flag taken, the hardpoint yours
--   mp_bad       a flag lost                       mp_won      a round won, a match drawn
--   mp_lost      a round or the match lost         mp_planted  the bomb is down
--   mp_beep      the bomb, faster and faster
--
-- A match won, points, a hit, medals and the clock running out are the
-- engine's: victory, xp_gain, hitmarker, medal, clock_low (SoundKeys).
return {
	mp_start   = { ids = { "rbxasset://sounds/electronicpingshort.wav" }, volume = 0.6, range = 1, speed = 0.6 },
	mp_good    = { ids = { "rbxasset://sounds/electronicpingshort.wav" }, volume = 0.5, range = 1, speed = 0.9 },
	mp_bad     = { ids = { "rbxasset://sounds/electronicpingshort.wav" }, volume = 0.5, range = 1, speed = 0.45 },
	mp_won     = { ids = { "rbxasset://sounds/electronicpingshort.wav" }, volume = 0.7, range = 1, speed = 0.75 },
	mp_lost    = { ids = { "rbxasset://sounds/electronicpingshort.wav" }, volume = 0.7, range = 1, speed = 0.35 },
	mp_planted = { ids = { "rbxasset://sounds/electronicpingshort.wav" }, volume = 0.7, range = 1, speed = 0.5 },
	mp_beep    = { ids = { "rbxassetid://120703690335120" }, volume = 1.8, range = 110 },
}
