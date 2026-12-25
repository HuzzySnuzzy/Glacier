-- ModuleScript: MedalImages
-- THE MEDALS' PICTURES (GlacierModules/Medals): one sheet, 1020 x 1020, six
-- across and six down, 170 px each, in Medals.List's order.
--
-- It is assets/hud/medals.png, drawn by tools/art/medals.py. Upload it (Studio:
-- View > Asset Manager > Bulk Import) and put its id in SHEET. AT 0 each is a
-- plain disc with a letter or a number on it.

local MedalImages = {}

MedalImages.SHEET = 113515398863757   -- medals.png   1020 x 1020

-- "rbxassetid://..." for a medal's picture, or nil while there is none.
function MedalImages.Id()
	local id = tonumber(MedalImages.SHEET) or 0
	return id > 0 and ("rbxassetid://%d"):format(id) or nil
end

return MedalImages
