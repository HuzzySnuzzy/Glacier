-- ModuleScript: FlareImages
-- Parent: ReplicatedStorage
--
-- THE PICTURES light glare and lens flares are drawn with (Player/Flares).
--
-- The PNGs are in the repo, in assets/flares (tools/make_flare_textures.py
-- draws them: run it again after changing a shape). Upload them in Studio
-- -- View > Asset Manager > Bulk Import, then right-click each > Copy Asset
-- ID -- and paste the ids here: a number, or "rbxassetid://123".
--
-- One left empty is drawn from plain shapes instead (soft discs, rings,
-- tapered bars), which works everywhere but looks plainer. So set them all
-- for the real look; any one on its own still works. (Not the dirt: it is
-- drawn with its picture or not at all.)
--
-- They are white on transparency: each is tinted the light's colour as it
-- is drawn. Your own pictures work as long as they are made the same way
-- (the rainbow halo is the one in colour).

return {
	glow   = 123412038886388,   -- glow.png    the soft round halo round a light
	star   = 106836991467301,   -- star.png    starburst rays through it
	streak = 138773996886732,   -- streak.png  the long thin line across it
	ring   = 85573293792740,    -- ring.png    ghosts as thin circles
	hex    = 100099190550334,   -- hex.png     ghosts in the shape of the lens's iris
	disc   = 130077417784908,   -- disc.png    soft round ghosts
	halo   = 88722833641998,    -- halo.png    the rainbow ring round the middle of the screen
	dirt   = 0,                 -- dirt.png    grime on the lens: a sheet of four (tools/make_lensdirt_texture.py).
	                            --             Left at 0 there is no lens dirt: plain shapes do not pass for it
}
