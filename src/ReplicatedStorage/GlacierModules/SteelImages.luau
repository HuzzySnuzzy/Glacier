-- ModuleScript: ReplicatedStorage/GlacierModules/SteelImages
-- THE ENGINE'S OWN DIAL (GlacierModules/HudSteel; Player/CoreDial has it up when no
-- game mode has one of its own): one sheet, each picture a piece of it.
--
-- It is assets/hud/steel.png, drawn by tools/art/steel.py. Upload it (Studio: View >
-- Asset Manager > Bulk Import) and put its id in SHEET. AT 0 there is no such dial: the
-- plain ammo in the corner stays.
--
-- Your own works as long as it is laid out the same way, or with your own PIECES.

local SteelImages = {}

SteelImages.SHEET = 108072170182931   -- steel.png   1024 x 1024

-- x, y, width, height on the sheet. `body`: the box and the ring; `wheel`: a counter's
-- figures unrolled, 0 to 9 and 0 again; `blank`, `endless`: a wheel with nothing on it,
-- and all three saying there is no end to it; `curve`: the shade over one; `card`: the
-- compass's, that turns; `glass`; `key`: the top one alight (turned for the others);
-- `lamp`: the one that warns; `tick`: of the countdown's; icon_...: what an icon is
-- called, after that.
-- (steel.py writes from here
SteelImages.PIECES = {
	body = { 0, 0, 1024, 560 },
	wheel = { 0, 562, 32, 462 },
	card = { 36, 562, 212, 212 },
	glass = { 252, 562, 228, 228 },
	key = { 484, 562, 304, 156 },
	curve = { 792, 562, 40, 64 },
	blank = { 836, 562, 32, 54 },
	endless = { 872, 562, 96, 54 },
	lamp = { 792, 630, 72, 72 },
	tick = { 868, 630, 40, 32 },
	tape_end = { 912, 630, 12, 40 },
	icon_scores = { 36, 794, 96, 96 },
	icon_person = { 136, 794, 96, 96 },
	icon_drop = { 236, 794, 96, 96 },
	icon_torch = { 336, 794, 96, 96 },
	icon_inspect = { 436, 794, 96, 96 },
	icon_classes = { 536, 794, 96, 96 },
	icon_bomb = { 636, 794, 96, 96 },
	icon_spare = { 736, 794, 96, 96 },
	icon_bag = { 836, 794, 96, 96 },
	frag = { 484, 722, 64, 64 },
	smoke = { 552, 722, 64, 64 },
}
-- The tape's letters: the first one, how far apart, how many in a row; and which.
SteelImages.TAPE = { x = 36, y = 894, w = 26, h = 40, stepX = 28, stepY = 42, row = 35 }
SteelImages.LETTERS = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-./&'+() "
-- A wheel's figures: the middle of its 0, down the strip, and how far to the next.
SteelImages.WHEEL = { first = 31, step = 40 }
-- On the body, in its px: the ring's middle, the lit key's and the icons' way out from it,
-- the compass, its glass, the countdown's lights; and the windows.
SteelImages.RING = { x = 772, y = 286, key = 146.0, icon = 157, card = 212, glass = 228, ticks = 84 }
SteelImages.AT = {
	mag = { 40, 218, 180, 114 },
	reserve = { 242, 258, 132, 74 },
	lethal = { 394, 258, 60, 74 },
	tactical = { 464, 258, 60, 74 },
	slot = { 40, 350, 486, 62 },
	tape = { 40, 154, 420, 46 },
	lamp = { 484, 157, 40, 40 },
}
-- (to here)

function SteelImages.Has()
	return type(SteelImages.SHEET) == "number" and SteelImages.SHEET > 0
end

local function put(image, x, y, w, h)
	image.BackgroundTransparency = 1
	image.Image = ("rbxassetid://%.0f"):format(SteelImages.SHEET)
	image.ImageRectOffset, image.ImageRectSize = Vector2.new(x, y), Vector2.new(w, h)
	return true
end

-- `piece` in an ImageLabel. False (and nothing in it) without the sheet, or without
-- such a piece.
function SteelImages.Put(image, piece)
	local at = SteelImages.PIECES[piece]
	if not (at and SteelImages.Has()) then return false end
	return put(image, at[1], at[2], at[3], at[4])
end

-- One letter of the tape: what is not on it is a gap.
function SteelImages.Letter(image, letter, anyway)
	if not (anyway or SteelImages.Has()) then return false end
	local T = SteelImages.TAPE
	local i = string.find(SteelImages.LETTERS, letter, 1, true) or #SteelImages.LETTERS
	return put(image, T.x + (i - 1) % T.row * T.stepX, T.y + math.floor((i - 1) / T.row) * T.stepY, T.w, T.h)
end

-- THE SAME INSTRUMENT IN OTHER PICTURES (Glacier.DPad's `look`): { sheet = id, pieces }.
-- The sheet is laid out as steel.png is (tools/art/steel.py --skin draws one); `pieces`
-- are its own besides: more icons (icon_<name>), a round for the slot. With no id it is
-- this one, and what is only its own is not there.
function SteelImages.Skin(spec)
	local sheet = tonumber(spec and spec.sheet) or 0
	if sheet <= 0 then return SteelImages end
	local skin = setmetatable({ SHEET = sheet, PIECES = setmetatable({}, { __index = SteelImages.PIECES }) }, { __index = SteelImages })
	for name, at in pairs(spec.pieces or {}) do skin.PIECES[name] = at end
	local function from(image, ok)
		if ok then image.Image = ("rbxassetid://%.0f"):format(sheet) end
		return ok
	end
	function skin.Has() return true end
	function skin.Put(image, piece)
		local at = skin.PIECES[piece]
		return at ~= nil and from(image, put(image, at[1], at[2], at[3], at[4]))
	end
	function skin.Letter(image, letter) return from(image, SteelImages.Letter(image, letter, true)) end
	return skin
end

return SteelImages
