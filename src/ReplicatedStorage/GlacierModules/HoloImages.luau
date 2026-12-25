-- ModuleScript: ReplicatedStorage/GlacierModules/HoloImages
-- THE HOLOGRAM IN THE CORNER of the HUD (GlacierModules/HudHolo, what
-- Glacier.HudDevice makes with look = "holo"): one sheet, each picture a piece of it,
-- all in greys: they take the colour the hologram is made in.
--
-- It is assets/hud/holo.png, drawn by tools/art/holo.py. Upload it (Studio: View >
-- Asset Manager > Bulk Import) and put its id in SHEET. AT 0 there is no hologram:
-- the engine's own ammo stays.
--
-- Your own works as long as it is laid out the same way, or with your own PIECES.

local HoloImages = {}

HoloImages.SHEET = 99984531392795   -- holo.png   1024 x 1024

-- x, y, width, height on the sheet. `body`: all of it with nothing lit; `plate`: the
-- top one lit (turned for the others); `orbit`: the scale round it that turns with you;
-- `spin`: what goes round in the middle; `seg`: a light of the magazine's; `tick`: of
-- the countdown's; icon_...: what an icon is called, after that.
-- (holo.py writes from here
HoloImages.PIECES = {
	body = { 0, 0, 1024, 560 },
	orbit = { 0, 562, 372, 372 },
	plate = { 374, 562, 304, 156 },
	spin = { 680, 562, 208, 208 },
	halo = { 890, 562, 128, 128 },
	sweep = { 374, 722, 256, 40 },
	tick = { 634, 722, 40, 32 },
	seg = { 890, 700, 44, 44 },
	icon_scores = { 374, 776, 96, 96 },
	icon_person = { 474, 776, 96, 96 },
	icon_drop = { 574, 776, 96, 96 },
	icon_classes = { 674, 776, 96, 96 },
	icon_bomb = { 774, 776, 96, 96 },
	icon_light_foot = { 874, 776, 96, 96 },
	icon_long_wind = { 374, 876, 96, 96 },
	icon_deft_hands = { 474, 876, 96, 96 },
	icon_deep_pockets = { 574, 876, 96, 96 },
	icon_head_start = { 674, 876, 96, 96 },
	icon_thick_skin = { 774, 876, 96, 96 },
	icon_scavenger = { 874, 876, 96, 96 },
}
-- On the body, in its px: the ring's middle, how far out its plates are (their top
-- edge, and the icon on one), the lights, how wide the scale round it all is.
HoloImages.RING = { x = 774, y = 292, plate = 152.0, icon = 165, ticks = 100, orbit = 524.9 }
-- (to here)

function HoloImages.Has()
	return type(HoloImages.SHEET) == "number" and HoloImages.SHEET > 0
end

-- `piece` in an ImageLabel. False (and nothing in it) without the sheet, or without
-- such a piece.
function HoloImages.Put(image, piece)
	local at = HoloImages.PIECES[piece]
	if not (at and HoloImages.Has()) then return false end
	image.BackgroundTransparency = 1
	image.Image = ("rbxassetid://%.0f"):format(HoloImages.SHEET)
	image.ImageRectOffset, image.ImageRectSize = Vector2.new(at[1], at[2]), Vector2.new(at[3], at[4])
	return true
end

return HoloImages
