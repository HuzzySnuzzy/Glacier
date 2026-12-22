-- ModuleScript: RainImages
-- Parent: ReplicatedStorage
--
-- THE PICTURES rain is drawn with (Player/Rain).
--
-- The PNGs are in the repo, in assets/rain (tools/make_rain_textures.py
-- draws them). Upload them in Studio -- View > Asset Manager > Bulk Import,
-- then right-click each > Copy Asset ID -- and paste the ids here: a number,
-- or "rbxassetid://123". One left at 0 is not drawn: without `streaks`
-- there is no falling rain to see, only its fog and its sound.

return {
	streaks = 76233776669996,   -- streaks.png  falling drops
	splash  = 71332451878192,   -- splash.png   a drop bursting on the ground (2 x 2 frames)
	ripple  = 96003791140476,   -- ripple.png   the ring it leaves
	lens    = 70732236937184,   -- lens.png     water on the lens (a sheet of four)
}
