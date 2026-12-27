-- ModuleScript: ReplicatedStorage/GlacierModules/UiSkin
-- A PACK'S OWN PICTURES for the engine's screens: one sheet, and where each piece is on
-- it. The main menu (Glacier.FrontMenu) and the d-pad's instrument (Glacier.DPad) take
-- one; what a skin has no piece for is drawn as the engine draws it.
--
--   local skin = UiSkin.New({
--       sheet = 1234,                       -- the picture's id; 0: not uploaded yet
--       pieces = { row = { x, y, w, h }, icon_store = { ... } },
--       slices = { row = { left, top, right, bottom, scale } },   -- px kept at the edges
--   })                                       --   of a piece that is stretched
--   skin.Has()                               it can be seen
--   skin.Put(image, "icon_store")            in an ImageLabel; false without it
--   skin.At("row")                           { x, y, w, h }, or nil
--   skin.Edge("row")                         how wide its left and right edges stay, px: what
--                                            is written on it keeps clear of them

local UiSkin = {}

function UiSkin.New(spec)
	spec = type(spec) == "table" and spec or {}
	local skin = { sheet = tonumber(spec.sheet) or 0, pieces = spec.pieces or {}, slices = spec.slices or {} }
	function skin.Has() return skin.sheet > 0 end
	function skin.At(piece) return skin.sheet > 0 and piece ~= nil and skin.pieces[piece] or nil end
	function skin.Edge(piece)
		local cut = skin.At(piece) and skin.slices[piece]
		if not cut then return 0, 0 end
		return cut[1] * (cut[5] or 1), cut[3] * (cut[5] or 1)
	end
	function skin.Put(image, piece)
		local at = skin.At(piece)
		if not at then return false end
		image.BackgroundTransparency = 1
		image.Image = ("rbxassetid://%.0f"):format(skin.sheet)
		image.ImageRectOffset, image.ImageRectSize = Vector2.new(at[1], at[2]), Vector2.new(at[3], at[4])
		local cut = skin.slices[piece]
		if cut then
			image.ScaleType = Enum.ScaleType.Slice
			image.SliceCenter = Rect.new(cut[1], cut[2], at[3] - cut[3], at[4] - cut[4])
			image.SliceScale = cut[5] or 1
		end
		return true
	end
	return skin
end

-- What was given as a skin: made already, how to make one, or nothing.
function UiSkin.Of(spec)
	if type(spec) ~= "table" then return nil end
	return spec.Put and spec or UiSkin.New(spec)
end

return UiSkin
