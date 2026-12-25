-- ModuleScript: MedalImages
-- THE MEDALS' PICTURES (GlacierModules/Medals): 170 px each, six across, 36 on
-- a sheet, in Medals.List's order.
--
-- They are assets/hud/medals.png and medals2.png, drawn by tools/art/medals.py.
-- Upload them (Studio: View > Asset Manager > Bulk Import) and put their ids
-- here. AT 0 each on that sheet is a plain disc with a letter or a number on it.

local MedalImages = {}

MedalImages.SHEET = 113515398863757   -- medals.png    1020 x 1020
MedalImages.SHEET2 = 0                -- medals2.png   1020 x 170

-- "rbxassetid://..." for a sheet (1, 2), or nil while there is none.
function MedalImages.Id(sheet)
	local id = tonumber(MedalImages[sheet == 2 and "SHEET2" or "SHEET"]) or 0
	return id > 0 and ("rbxassetid://%d"):format(id) or nil
end

return MedalImages
