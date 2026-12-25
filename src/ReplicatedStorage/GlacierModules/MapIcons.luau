-- ModuleScript: ReplicatedStorage/GlacierModules/MapIcons
-- WHAT STANDS ON THE MINIMAP (Player/Minimap): your own arrow, your side, one
-- of them down, an enemy who fired, a gun for sale on a wall. One sheet, each
-- picture a piece of it.
--
-- It is assets/hud/map_icons.png, drawn by tools/make_map_icons.py; SHEET is
-- its id as uploaded. Drawn again, upload it (Studio: View > Asset Manager >
-- Bulk Import) and put the new one in. At 0 plain shapes and letters stand in.
--
-- Your own works as long as it is laid out the same way (PIECES), whatever has
-- a front facing up.

local MapIcons = {}

MapIcons.SHEET = 73056486887396   -- map_icons.png   256 x 128

-- x, y, width, height on the sheet, and how big it is on the map (px). All of
-- it is greys: each takes the colour it is given (cl_minimap_color..., a
-- MapColor on the thing itself).
MapIcons.PIECES = {
	me      = { 0, 0, 64, 64, 24 },       -- you: a cut arrowhead
	friend  = { 64, 0, 64, 64, 20 },      -- your side, pointing where they look
	down    = { 128, 0, 64, 64, 20 },     -- one of them down: a cross
	enemy   = { 192, 0, 64, 64, 22 },    -- an enemy's shot: a red blip
	wallbuy = { 0, 64, 64, 64, 26 },      -- a gun on the wall, in chalk
}

function MapIcons.Has()
	return type(MapIcons.SHEET) == "number" and MapIcons.SHEET > 0
end

-- `piece` in an ImageLabel, in `colour`. How big it is to be, or nil: no
-- sheet, or no such piece on it.
function MapIcons.Put(image, piece, colour)
	local at = MapIcons.PIECES[piece]
	if not (at and MapIcons.Has()) then return nil end
	image.Image = ("rbxassetid://%.0f"):format(MapIcons.SHEET)
	image.ImageRectOffset, image.ImageRectSize = Vector2.new(at[1], at[2]), Vector2.new(at[3], at[4])
	image.ImageColor3 = colour or Color3.new(1, 1, 1)
	return at[5]
end

return MapIcons
