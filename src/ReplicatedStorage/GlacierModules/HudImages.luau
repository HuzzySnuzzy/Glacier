-- ModuleScript: ReplicatedStorage/GlacierModules/HudImages
-- THE PICTURE THE HUD IS DRAWN FROM: brush smears, blood, the marks and
-- figures the rounds are counted in, the rounds in a magazine, grenades. One
-- sheet, each picture a piece of it.
--
-- It is assets/hud/hud.png, drawn by tools/make_hud_texture.py. Upload it
-- (Studio: View > Asset Manager > Bulk Import) and put its id in SHEET. LEFT
-- AT 0 NOTHING IS MISSED: plain shapes and letters stand in for it.
--
-- Your own works as long as it is laid out the same way (PIECES).

local HudImages = {}

HudImages.SHEET = 139253142414938   -- hud.png   1024 x 1024

-- x, y, width, height on the sheet. White ones are tinted where they are
-- used; the rounds are in their own colours.
HudImages.PIECES = {
	smear   = { 4, 4, 616, 176 },      -- a dry brush stroke, thinning to the left
	blood   = { 628, 4, 392, 176 },    -- a splash of it

	mark1   = { 4, 188, 72, 224 },     -- a round scratched on the wall: four,
	mark2   = { 84, 188, 72, 224 },
	mark3   = { 164, 188, 72, 224 },
	mark4   = { 244, 188, 72, 224 },
	mark5   = { 324, 188, 340, 224 },  -- and the one struck through them
	grenade = { 680, 188, 104, 104 },
	shield  = { 792, 188, 104, 104 },
	helmet  = { 904, 188, 104, 104 },

	digit0  = { 4, 420, 96, 216 },
	digit1  = { 104, 420, 96, 216 },
	digit2  = { 204, 420, 96, 216 },
	digit3  = { 304, 420, 96, 216 },
	digit4  = { 404, 420, 96, 216 },
	digit5  = { 504, 420, 96, 216 },
	digit6  = { 604, 420, 96, 216 },
	digit7  = { 704, 420, 96, 216 },
	digit8  = { 804, 420, 96, 216 },
	digit9  = { 904, 420, 96, 216 },

	pistol  = { 4, 648, 48, 112 },
	rifle   = { 60, 648, 40, 168 },
	shell   = { 108, 648, 60, 144 },
	big     = { 176, 648, 44, 168 },   -- a sniper's
	rocket  = { 228, 648, 56, 168 },
	rod     = { 292, 648, 28, 168 },   -- what a charge gun throws
	knife   = { 328, 648, 44, 168 },
}

function HudImages.Has()
	return type(HudImages.SHEET) == "number" and HudImages.SHEET > 0
end

-- `piece` in an ImageLabel, tinted. False (and nothing in it) without the
-- sheet, or without such a piece.
function HudImages.Put(image, piece, colour)
	local at = HudImages.PIECES[piece]
	if not (at and HudImages.Has()) then return false end
	image.BackgroundTransparency = 1
	image.Image = ("rbxassetid://%.0f"):format(HudImages.SHEET)
	image.ImageRectOffset = Vector2.new(at[1], at[2])
	image.ImageRectSize = Vector2.new(at[3], at[4])
	if colour then image.ImageColor3 = colour end
	return true
end

-- HOW THE HUD LOOKS, for everything that draws on it (Player/Hud, AmmoHud,
-- Interact, the Zombies pack's): one face, bone white, keys in yellow.
HudImages.Look = {
	font  = Enum.Font.Oswald,
	text  = Color3.fromRGB(236, 231, 216),
	dim   = Color3.fromRGB(168, 163, 148),
	key   = Color3.fromRGB(255, 226, 104),
	keyHex = "#ffe268",
	low   = Color3.fromRGB(226, 52, 36),
	blood = Color3.fromRGB(118, 8, 6),
}

-- What text sits on, behind everything else in `parent`: HudKit's strip of dark glass,
-- gone at its left; or a `piece` of this sheet (a brush smear, blood: Zombies'), black or
-- `colour`. Without the sheet, a shade thinning to the left.
function HudImages.Back(parent, props, colour, piece)
	if not piece then
		local plate = require(script.Parent:WaitForChild("HudKit")).Plate(parent, "strip", { Name = "Back", ZIndex = 0 })
		plate.ImageTransparency = 0.12
		for key, value in pairs(props or {}) do plate[key] = value end
		return plate
	end
	local image = Instance.new("ImageLabel")
	image.Name = "Back"
	image.ZIndex = 0
	image.BorderSizePixel = 0
	image.BackgroundTransparency = 1
	image.ImageTransparency = 0.5
	if not HudImages.Put(image, piece, colour or Color3.new(0, 0, 0)) then
		image.BackgroundColor3 = colour or Color3.new(0, 0, 0)
		image.BackgroundTransparency = 0.6
		local fade = Instance.new("UIGradient")
		fade.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.55, 0.15), NumberSequenceKeypoint.new(1, 0),
		})
		fade.Parent = image
	end
	for key, value in pairs(props or {}) do image[key] = value end
	image.Parent = parent
	return image
end

-- Its width for one of height.
function HudImages.Shape(piece)
	local at = HudImages.PIECES[piece]
	return at and at[3] / at[4] or 1
end

return HudImages
