-- ModuleScript: ReplicatedStorage/GlacierModules/HudKit
-- THE PLAIN HUD PICTURES, for any game: the box an item is in, a panel, what words lie on, a
-- bar, a key's cap, and an icon for whatever somebody can carry. Dark glass with a light
-- edge, tinted to suit the game. The engine's inventory (Player/Hotbar) and health are drawn
-- with it; a pack's own HUD can be.
--
--   HudKit.Plate(parent, "slot", props, colour)   a piece behind something, as large as you
--                                          like: panel, slot, slot_on, key, bar, fill, strip.
--                                          Without the sheet: plain shapes much like it
--   HudKit.Tint(plate, colour)             its edge in another colour
--   HudKit.Fade(plate, solid)              0 to 1
--   HudKit.Share(plate, 0.4, size)         only that much of it, from the left (`size`: all of
--                                          it): how full a bar is
--   HudKit.Icon(image, "pick", colour)     an icon in an ImageLabel; false without the sheet
--   HudKit.Kind(stats)                     which icon an item is, from its module
--
-- ON THE HUD THAT MOVES (HudMotion) a plate is its whole picture, not one stretched in nine
-- pieces: turned, the cuts between those show as dark lines. So one there should be about the
-- shape it is on the sheet, or its corners are pulled out of theirs.
--
-- The sheet is assets/hud/kit.png, drawn by tools/art/kit.py. Upload it (Studio: View > Asset
-- Manager > Bulk Import) and put its id in SHEET. At 0 the stand-ins are used. (Changed the
-- drawing? A new upload, and the new id here.)

local HudMotion = require(script.Parent:WaitForChild("HudMotion"))

local HudKit = {}

HudKit.SHEET = 83365908198060   -- kit.png   1024 x 640

-- x, y, width, height on the sheet; and, of those that are stretched, the px kept at the
-- left, top, right and bottom.
-- (kit.py writes from here
HudKit.PIECES = {
	strip = { 0, 0, 512, 96 },
	panel = { 516, 0, 192, 128 },
	slot = { 712, 0, 128, 128 },
	slot_on = { 844, 0, 128, 128 },
	bar = { 0, 100, 256, 24 },
	fill = { 0, 128, 256, 24 },
	key = { 260, 100, 56, 56 },
	icon_hand = { 0, 160, 96, 96 },
	icon_pick = { 100, 160, 96, 96 },
	icon_pistol = { 200, 160, 96, 96 },
	icon_rifle = { 300, 160, 96, 96 },
	icon_shotgun = { 400, 160, 96, 96 },
	icon_sniper = { 500, 160, 96, 96 },
	icon_launcher = { 600, 160, 96, 96 },
	icon_knife = { 700, 160, 96, 96 },
	icon_grenade = { 800, 160, 96, 96 },
	icon_shield = { 900, 160, 96, 96 },
	icon_helmet = { 0, 260, 96, 96 },
	icon_heart = { 100, 260, 96, 96 },
	icon_torch = { 200, 260, 96, 96 },
	icon_medkit = { 300, 260, 96, 96 },
	icon_food = { 400, 260, 96, 96 },
	icon_tool = { 500, 260, 96, 96 },
	icon_box = { 600, 260, 96, 96 },
	icon_key = { 700, 260, 96, 96 },
	icon_flask = { 800, 260, 96, 96 },
	icon_dynamite = { 900, 260, 96, 96 },
	icon_sled = { 0, 360, 96, 96 },
	icon_drone = { 100, 360, 96, 96 },
	icon_coin = { 200, 360, 96, 96 },
	icon_gear = { 300, 360, 96, 96 },
	icon_rebirth = { 400, 360, 96, 96 },
	icon_book = { 500, 360, 96, 96 },
	icon_pin = { 600, 360, 96, 96 },
	icon_star = { 700, 360, 96, 96 },
	icon_lock = { 800, 360, 96, 96 },
	icon_check = { 900, 360, 96, 96 },
	icon_arrow = { 0, 460, 96, 96 },
	icon_flake = { 100, 460, 96, 96 },
	icon_flame = { 200, 460, 96, 96 },
	icon_clock = { 300, 460, 96, 96 },
	icon_cup = { 400, 460, 96, 96 },
	icon_bag = { 500, 460, 96, 96 },
}
HudKit.SLICES = {
	panel = { 22, 22, 22, 22 },
	slot = { 22, 22, 22, 22 },
	slot_on = { 30, 30, 30, 30 },
	key = { 14, 14, 14, 14 },
	bar = { 16, 8, 16, 8 },
	fill = { 16, 8, 16, 8 },
}
-- to here.)

local WHITE = Color3.new(1, 1, 1)
local GLASS = Color3.fromRGB(12, 16, 22)

function HudKit.Has() return type(HudKit.SHEET) == "number" and HudKit.SHEET > 0 end

-- `whole`: never in nine pieces.
function HudKit.Put(image, piece, colour, whole)
	local at = HudKit.PIECES[piece]
	if not (at and HudKit.Has()) then return false end
	image.BackgroundTransparency = 1
	image.Image = ("rbxassetid://%.0f"):format(HudKit.SHEET)
	image.ImageRectOffset = Vector2.new(at[1], at[2])
	image.ImageRectSize = Vector2.new(at[3], at[4])
	local cut = not whole and HudKit.SLICES[piece]
	if cut then
		image.ScaleType = Enum.ScaleType.Slice
		image.SliceCenter = Rect.new(cut[1], cut[2], at[3] - cut[3], at[4] - cut[4])
		image.SliceScale = 0.6
	end
	if colour then image.ImageColor3 = colour end
	return true
end

function HudKit.Icon(image, name, colour) return HudKit.Put(image, "icon_" .. tostring(name), colour) end

--=====================================================================
-- PLATES
--=====================================================================
-- An ImageLabel. Without the sheet it is a frame with an edge (a UIStroke) in its place;
-- `Solid` on it says how much of it there is at most.

local SOLID = { panel = 0.42, slot = 0.42, slot_on = 0.3, key = 0.25, bar = 0.45, fill = 0, strip = 0.35 }
local EDGE = { panel = 0.55, slot = 0.65, slot_on = 0, key = 0.45, bar = 0.6 }

function HudKit.Plate(parent, piece, props, colour)
	local image = Instance.new("ImageLabel")
	image.Name = "Plate"
	image.BorderSizePixel = 0
	image.BackgroundTransparency = 1
	if not HudKit.Put(image, piece, colour or WHITE, HudMotion.Holds(parent)) then
		image.BackgroundColor3 = piece == "fill" and (colour or WHITE) or GLASS
		image.BackgroundTransparency = SOLID[piece] or 0.4
		if piece == "strip" then
			local fade = Instance.new("UIGradient")
			fade.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.6, 0.15), NumberSequenceKeypoint.new(1, 0) })
			fade.Parent = image
		else
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(0, (piece == "bar" or piece == "fill") and 2 or piece == "key" and 4 or 7)
			corner.Parent = image
		end
		if EDGE[piece] then
			local edge = Instance.new("UIStroke")
			edge.Name = "Edge"
			edge.Color = colour or WHITE
			edge.Thickness = piece == "slot_on" and 2 or 1
			edge.Transparency = EDGE[piece]
			edge.Parent = image
		end
	end
	for key, value in pairs(props or {}) do image[key] = value end
	image:SetAttribute("Piece", piece)
	image.Parent = parent
	return image
end

function HudKit.Tint(plate, colour)
	if plate.Image ~= "" then
		plate.ImageColor3 = colour
		return
	end
	if plate:GetAttribute("Piece") == "fill" then plate.BackgroundColor3 = colour end
	local edge = plate:FindFirstChild("Edge")
	if edge then edge.Color = colour end
end

function HudKit.Share(plate, share, size)
	share = math.clamp(share, 0, 1)
	plate.Visible = share > 0
	plate.Size = UDim2.new(size.X.Scale * share, size.X.Offset * share, size.Y.Scale, size.Y.Offset)
	local at = HudKit.PIECES[plate:GetAttribute("Piece")]
	if at and plate.Image ~= "" and plate.ScaleType ~= Enum.ScaleType.Slice then
		plate.ImageRectSize = Vector2.new(math.max(at[3] * share, 1), at[4])
	end
end

function HudKit.Fade(plate, solid)
	if plate.Image ~= "" then
		plate.ImageTransparency = 1 - solid
		return
	end
	local piece = plate:GetAttribute("Piece")
	plate.BackgroundTransparency = 1 - (1 - (SOLID[piece] or 0.4)) * solid
	local edge = plate:FindFirstChild("Edge")
	if edge then edge.Transparency = 1 - (1 - (EDGE[piece] or 0.5)) * solid end
end

--=====================================================================
-- WHAT AN ITEM IS
--=====================================================================
-- Its icon where there is no picture of the thing itself. A module names one: icon =
-- "flask" (a piece here), or an uploaded picture's id.

function HudKit.Kind(stats)
	if type(stats) ~= "table" then return "box" end
	if type(stats.icon) == "string" and HudKit.PIECES["icon_" .. stats.icon] then return stats.icon end
	if type(stats.throwable) == "table" then return "grenade" end
	if stats.shield ~= nil then return "shield" end
	if stats.slot == "melee" then return "knife" end
	if type(stats.fireRate) == "number" then
		if type(stats.projectile) == "table" then return "launcher" end
		if (tonumber(stats.pellets) or 1) > 1 then return "shotgun" end
		if type(stats.scope) == "table" or (tonumber(stats.damage) or 0) >= 90 then return "sniper" end
		return stats.slot == "secondary" and "pistol" or "rifle"
	end
	if type(stats.useTime) == "number" then return "medkit" end
	return stats.slot == "utility" and "tool" or "box"
end

return HudKit
