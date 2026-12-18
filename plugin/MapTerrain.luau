-- ModuleScript: MapTerrain (Glacier Dev Tools)
--
-- EVERY MAP ITS OWN TERRAIN. Roblox has one Terrain; a map carries a copy of
-- its own as a TerrainRegion called MapTerrain (Dev Tools makes it when you
-- close or export the map you sculpted), with its water and its materials'
-- colours as attributes on it. MapServer pastes it in when the map loads, and
-- puts the place's own terrain back when a map without any loads, or the map
-- is cleared. Dev Tools does the same when you open and close maps to edit.
--
--   MapTerrain.Of(map)               its TerrainRegion, or nil
--   MapTerrain.Capture(terrain)      the terrain now, as a TerrainRegion (nil: none)
--   MapTerrain.Apply(terrain, r)     cleared, then `r` pasted in (nil: left empty)
--   MapTerrain.Store(map, r)         `r` kept in the map (nil: its own taken out)
--
-- (The plugin's copy of ReplicatedStorage/GlacierModules/MapTerrain, which MapServer uses:
-- keep the two in step. Plain Lua 5.1, as the plugin is.)

local MapTerrain = {}

MapTerrain.NAME = "MapTerrain"

local WATER = { "WaterColor", "WaterTransparency", "WaterWaveSize", "WaterWaveSpeed", "WaterReflectance" }
local MATERIALS = { "Asphalt", "Basalt", "Brick", "Cobblestone", "Concrete", "CrackedLava", "Glacier", "Grass",
	"Ground", "Ice", "LeafyGrass", "Limestone", "Mud", "Pavement", "Rock", "Salt", "Sand", "Sandstone", "Slate",
	"Snow", "WoodPlanks" }

function MapTerrain.Of(map)
	if typeof(map) ~= "Instance" then return nil end
	local r = map:FindFirstChild(MapTerrain.NAME)
	if r and r:IsA("TerrainRegion") then return r end
	return nil
end

function MapTerrain.Capture(terrain)
	terrain = terrain or workspace.Terrain
	local ok, count = pcall(function() return terrain:CountCells() end)
	if not ok or (tonumber(count) or 0) <= 0 then return nil end
	local region = terrain:CopyRegion(terrain.MaxExtents)
	region.Name = MapTerrain.NAME
	region:SetAttribute("Cells", count)
	for _, key in ipairs(WATER) do
		pcall(function() region:SetAttribute(key, terrain[key]) end)
	end
	pcall(function() region:SetAttribute("Decoration", terrain.Decoration) end)
	for _, name in ipairs(MATERIALS) do
		pcall(function() region:SetAttribute("Color_" .. name, terrain:GetMaterialColor(Enum.Material[name])) end)
	end
	return region
end

function MapTerrain.Apply(terrain, region)
	terrain = terrain or workspace.Terrain
	terrain:Clear()
	if not region then return end
	terrain:PasteRegion(region, terrain.MaxExtents.Min, false)
	for _, key in ipairs(WATER) do
		local v = region:GetAttribute(key)
		if v ~= nil then pcall(function() terrain[key] = v end) end
	end
	local deco = region:GetAttribute("Decoration")
	if deco ~= nil then pcall(function() terrain.Decoration = deco end) end
	for _, name in ipairs(MATERIALS) do
		local c = region:GetAttribute("Color_" .. name)
		if typeof(c) == "Color3" then pcall(function() terrain:SetMaterialColor(Enum.Material[name], c) end) end
	end
end

function MapTerrain.Store(map, region)
	local old = MapTerrain.Of(map)
	if old then old.Parent = nil end
	if region then
		region.Name = MapTerrain.NAME
		region.Parent = map
	end
end

return MapTerrain
