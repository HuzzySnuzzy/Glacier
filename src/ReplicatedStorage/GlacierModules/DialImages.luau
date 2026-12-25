-- ModuleScript: ReplicatedStorage/GlacierModules/DialImages
-- THE DEVICE IN THE CORNER of the HUD (GlacierModules/HudDevice): a dial with a
-- plate for each way of the d-pad, a ball of energy under glass in the middle, a
-- block of ice the ammo glows in, and on top a pouch for a card. Two sheets, each
-- picture a piece of one.
--
-- They are assets/hud/dial.png and core.png, modelled and rendered by
-- tools/art/dial.py and core.py. Upload both (Studio: View > Asset Manager > Bulk
-- Import) and put their ids in SHEET and CORE. WITH EITHER AT 0 there is no device:
-- the engine's own ammo stays (and Zombies draws a plain cross beside it).
--
-- Your own work too, for all maps or one of them (a map's HUD in its own style:
-- set SHEET and CORE, and AT if things are elsewhere, before the mode starts).

local DialImages = {}

DialImages.SHEET = 70424063574155   -- dial.png   1024 x 1024
DialImages.CORE = 108855513528091   -- core.png   1024 x 1024

-- x, y, width, height on the first. The body is in its own colours, with nothing
-- lit; the plates alight and the icons are white and greys and take the colour they
-- are given; the glass goes over what is in the core.
DialImages.PIECES = {
	body  = { 0, 0, 1024, 640 },
	up    = { 0, 640, 320, 192 },
	down  = { 0, 832, 320, 192 },
	right = { 320, 640, 192, 320 },
	left  = { 512, 640, 192, 320 },
	icon_up    = { 904, 640, 120, 96 },
	icon_right = { 904, 736, 120, 96 },
	icon_down  = { 904, 832, 120, 96 },
	icon_left  = { 904, 928, 120, 96 },
	glass = { 712, 836, 184, 184 },
}

-- And on the second: the pouch in front of a card and behind it, the light the ball
-- throws round it, one of the lights that count down.
DialImages.CORE_PIECES = {
	pouch = { 0, 680, 320, 168 },
	back  = { 0, 852, 320, 168 },
	halo  = { 336, 688, 256, 256 },
	tick  = { 608, 688, 56, 48 },
}
-- The ball: so many frames, so many across, each `size`; its body (greys), and the
-- fire in it (white) from `fire` down. It goes round without a join.
DialImages.BALL = { size = 112, across = 9, frames = 27, fire = 336 }

-- What the icons are of, by a name to ask for them with (HudDevice's `icon`).
DialImages.ICONS = { card = "icon_up", mine = "icon_right", shield = "icon_down", case = "icon_left" }

-- Where on the body things are, in its own px (dial.py says, when it has drawn
-- one): each plate alight, the icon on it, the channel round the ball, the glass,
-- the ice, the windows the counts stand in, and the one for the gun's name.
DialImages.AT = {
	up = { 509, 86, 320, 192 },
	icon_up = { 604, 118, 120, 96 },
	left = { 435, 156, 192, 320 },
	icon_left = { 456, 269, 120, 96 },
	down = { 507, 366, 320, 192 },
	icon_down = { 602, 430, 120, 96 },
	right = { 709, 168, 192, 320 },
	icon_right = { 758, 284, 120, 96 },
	channel = { 571, 226, 188, 194 },
	lens = { 596, 252, 138, 143 },
	slab = { 66, 184, 358, 238 },
	window_up = { 627, 34, 81, 49 },
	window_right = { 902, 298, 53, 75 },
	window_down = { 624, 555, 79, 52 },
	window_name = { 85, 120, 297, 48 },
}
-- The pouch on it: its middle and its top (it stands behind the top window), how
-- large, and in its own px (core.py says) the plate a name goes on and what shows
-- of it; the card in it, how wide and how much of it stands out.
DialImages.POUCH = { x = 667, y = -116, scale = 1.08, name = { 44, 84, 232, 43 }, hide = { 14, 32, 292, 133 }, card = 196, out = 214 }

function DialImages.Has()
	return type(DialImages.SHEET) == "number" and DialImages.SHEET > 0 and type(DialImages.CORE) == "number" and DialImages.CORE > 0
end

local function cut(image, sheet, x, y, w, h)
	image.BackgroundTransparency = 1
	image.Image = ("rbxassetid://%.0f"):format(sheet)
	image.ImageRectOffset, image.ImageRectSize = Vector2.new(x, y), Vector2.new(w, h)
end

-- `piece` in an ImageLabel, tinted. False (and nothing in it) without the sheets.
function DialImages.Put(image, piece, colour)
	local at, sheet = DialImages.PIECES[piece], DialImages.SHEET
	if not at then at, sheet = DialImages.CORE_PIECES[piece], DialImages.CORE end
	if not (at and DialImages.Has()) then return false end
	cut(image, sheet, at[1], at[2], at[3], at[4])
	image.ImageColor3 = colour or Color3.new(1, 1, 1)
	return true
end

-- Frame `i` of the ball (from 0, and round again), or of the fire in it.
function DialImages.Frame(image, i, fire)
	local b = DialImages.BALL
	i = i % b.frames
	cut(image, DialImages.CORE, i % b.across * b.size, math.floor(i / b.across) * b.size + (fire and b.fire or 0), b.size, b.size)
end

return DialImages
