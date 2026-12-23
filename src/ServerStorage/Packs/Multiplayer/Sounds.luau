-- ModuleScript: Multiplayer/Sounds -- the pack's own sound keys (SoundKeys'
-- shape; merged at install). Each is a sound that comes with Roblox, played
-- at a speed that suits it: put your own ids in their place.
--
--   mp_tick      the countdown's last seconds      mp_start    off you go
--   mp_points    points for you                    mp_good     a flag taken, the hardpoint yours
--   mp_bad       a flag lost                       mp_won, mp_lost   the round or the match
--   mp_planted   the bomb is down                  mp_beep     the bomb, faster and faster
return {
	mp_tick    = { ids = { "rbxasset://sounds/clickfast.wav" }, volume = 0.5, range = 1, speed = 0.9 },
	mp_start   = { ids = { "rbxasset://sounds/electronicpingshort.wav" }, volume = 0.6, range = 1, speed = 0.6 },
	mp_points  = { ids = { "rbxasset://sounds/clickfast.wav" }, volume = 0.45, range = 1, speed = 1.7 },
	mp_good    = { ids = { "rbxasset://sounds/electronicpingshort.wav" }, volume = 0.5, range = 1, speed = 0.9 },
	mp_bad     = { ids = { "rbxasset://sounds/electronicpingshort.wav" }, volume = 0.5, range = 1, speed = 0.45 },
	mp_won     = { ids = { "rbxasset://sounds/electronicpingshort.wav" }, volume = 0.7, range = 1, speed = 0.75 },
	mp_lost    = { ids = { "rbxasset://sounds/electronicpingshort.wav" }, volume = 0.7, range = 1, speed = 0.35 },
	mp_planted = { ids = { "rbxasset://sounds/electronicpingshort.wav" }, volume = 0.7, range = 1, speed = 0.5 },
	mp_beep    = { ids = { "rbxasset://sounds/electronicpingshort.wav" }, volume = 0.8, range = 110, speed = 1.5 },
}
