-- ModuleScript: ReplicatedStorage/GlacierModules/DialImages
-- THE DEVICE IN THE CORNER of the Zombies HUD (Systems/Zombies/Dial): a dial with
-- a plate for each way of the d-pad, a glass core, and a block of ice the ammo
-- glows in. One sheet, each picture a piece of it.
--
-- It is assets/hud/dial.png, modelled and rendered by tools/art/dial.py. Upload
-- it (Studio: View > Asset Manager > Bulk Import) and put its id in SHEET. AT 0
-- the engine's own ammo and a plain cross beside it stand in.
--
-- Your own works too, for all maps or one of them (a map's HUD in its own style:
-- set SHEET, and AT if things are elsewhere, before Zombies starts).

local DialImages = {}

DialImages.SHEET = 0   -- dial.png   1024 x 1024

-- x, y, width, height on the sheet. The body is in its own colours, with nothing
-- lit; the plates alight, and the ring, are white and greys and take the colour
-- they are given; the glass goes over what is in the core.
DialImages.PIECES = {
	body  = { 0, 0, 1024, 640 },
	up    = { 0, 640, 320, 192 },
	down  = { 0, 832, 320, 192 },
	right = { 320, 640, 192, 320 },
	left  = { 512, 640, 192, 320 },
	ring  = { 712, 644, 184, 184 },
	glass = { 712, 836, 184, 184 },
}

-- Where on the body things are, in its own px (dial.py says, when it has drawn
-- one): each plate alight, the icon on it, the channel the ring runs in, the
-- glass, the ice, and the windows the counts stand in.
DialImages.AT = {
	up = { 509, 86, 320, 192 },
	icon_up = { 640, 132, 49, 69 },
	left = { 435, 156, 192, 320 },
	icon_left = { 479, 283, 73, 68 },
	down = { 507, 366, 320, 192 },
	icon_down = { 632, 441, 60, 75 },
	right = { 709, 168, 192, 320 },
	icon_right = { 777, 294, 82, 77 },
	channel = { 571, 226, 188, 194 },
	lens = { 596, 252, 138, 143 },
	slab = { 70, 184, 354, 241 },
	window_up = { 627, 34, 81, 49 },
	window_right = { 902, 298, 53, 75 },
	window_down = { 624, 555, 79, 52 },
}

function DialImages.Has()
	return type(DialImages.SHEET) == "number" and DialImages.SHEET > 0
end

-- `piece` in an ImageLabel, tinted. False (and nothing in it) without the sheet.
function DialImages.Put(image, piece, colour)
	local at = DialImages.PIECES[piece]
	if not (at and DialImages.Has()) then return false end
	image.BackgroundTransparency = 1
	image.Image = ("rbxassetid://%.0f"):format(DialImages.SHEET)
	image.ImageRectOffset, image.ImageRectSize = Vector2.new(at[1], at[2]), Vector2.new(at[3], at[4])
	image.ImageColor3 = colour or Color3.new(1, 1, 1)
	return true
end

return DialImages
