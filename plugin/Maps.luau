-- ModuleScript: Maps
--
-- Editing a map means MOVING it out of ReplicatedStorage.Maps into Workspace,
-- where you can see it, and marking it with an attribute. Moving rather than
-- copying keeps one copy of the map in the place, so there is nothing to
-- forget to save back.
--
-- The mark is what MapServer looks for when you press Play: a map left open
-- is put back into Maps before anything loads, and in Studio it is the map
-- that loads. So Play tests the map you are building.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local Selection = game:GetService("Selection")

local History = require(script.Parent.History)

local Maps = {}

-- Also read by MapServer (Glacier1/MapServer.server.luau). Keep in step.
Maps.EDIT_ATTR = "GlacierEditing"

local plugin

function Maps.Init(p)
	plugin = p
end

function Maps.Folder()
	return ReplicatedStorage:FindFirstChild("Maps")
end

local function isMap(inst)
	return inst:IsA("Model") or inst:IsA("Folder")
end

function Maps.List()
	local out = {}
	local folder = Maps.Folder()
	if folder then
		for _, child in ipairs(folder:GetChildren()) do
			if isMap(child) then table.insert(out, child) end
		end
	end
	table.sort(out, function(a, b) return a.Name < b.Name end)
	return out
end

-- The map being edited, if any.
function Maps.Current()
	for _, child in ipairs(workspace:GetChildren()) do
		if child:GetAttribute(Maps.EDIT_ATTR) then return child end
	end
	return nil
end

local function ensureFolder()
	local folder = Maps.Folder()
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Maps"
		folder.Parent = ReplicatedStorage
	end
	return folder
end

local function putBack(map)
	map:SetAttribute(Maps.EDIT_ATTR, nil)
	map.Parent = ensureFolder()
end

-- One open at a time: opening another puts the current one back first.
function Maps.Open(map)
	local ok, err = History.Record("Open map " .. map.Name, function()
		local current = Maps.Current()
		if current and current ~= map then putBack(current) end
		map:SetAttribute(Maps.EDIT_ATTR, true)
		map.Parent = workspace
	end)
	if ok then Selection:Set({ map }) end
	return ok, err
end

function Maps.Close()
	local current = Maps.Current()
	if not current then return false, "no map is open" end
	return History.Record("Close map " .. current.Name, function()
		putBack(current)
	end)
end

-- A floor and one spawn: the least a map needs for someone to stand in it.
function Maps.New(name)
	name = string.match(name or "", "^%s*(.-)%s*$")
	if name == "" then return false, "give the map a name" end
	if string.find(name, "[^%w_%-]") then
		return false, "map names are letters, numbers, _ and - only"
	end
	local folder = Maps.Folder()
	if (folder and folder:FindFirstChild(name)) or workspace:FindFirstChild(name) then
		return false, ("there is already something called %s"):format(name)
	end

	local map
	local ok, err = History.Record("New map " .. name, function()
		local current = Maps.Current()
		if current then putBack(current) end

		map = Instance.new("Model")
		map.Name = name

		local floor = Instance.new("Part")
		floor.Name = "Floor"
		floor.Anchored = true
		floor.Size = Vector3.new(256, 4, 256)
		floor.CFrame = CFrame.new(0, -2, 0)
		floor.Material = Enum.Material.Concrete
		floor.Color = Color3.fromRGB(100, 102, 107)
		floor.TopSurface = Enum.SurfaceType.Smooth
		floor.BottomSurface = Enum.SurfaceType.Smooth
		floor.Parent = map

		local spawn = Instance.new("Part")
		spawn.Name = "Spawn"
		spawn.Anchored = true
		spawn.Size = Vector3.new(4, 1, 4)
		spawn.CFrame = CFrame.new(0, 0.5, 0)
		spawn.Color = Color3.fromRGB(217, 115, 38)
		spawn.TopSurface = Enum.SurfaceType.Smooth
		spawn.BottomSurface = Enum.SurfaceType.Smooth
		spawn.Parent = map
		CollectionService:AddTag(spawn, "spawn_any")

		map:SetAttribute(Maps.EDIT_ATTR, true)
		map.Parent = workspace
	end)
	if ok and map then Selection:Set({ map }) end
	return ok, err
end

-- Save the open map to a file, for src/ReplicatedStorage/Maps/ in the repo.
-- PromptSaveSelection saves the selection, so the map is selected for it. The
-- edit mark comes off for the save: a file carrying it would load into a play
-- session looking like a map somebody left open.
function Maps.Export()
	local current = Maps.Current()
	if not current then return false, "open a map first" end

	local before = Selection:Get()
	current:SetAttribute(Maps.EDIT_ATTR, nil)
	Selection:Set({ current })

	local ok, saved = pcall(function()
		return plugin:PromptSaveSelection(current.Name)
	end)

	current:SetAttribute(Maps.EDIT_ATTR, true)
	Selection:Set(before)

	if not ok then return false, tostring(saved) end
	if not saved then return false, "export cancelled" end
	return true
end

-- Where new things go: a folder in the open map, so they travel with it --
-- Geometry for drawn brushes, Props for placed props. With no map open,
-- straight into Workspace.
local function folderInMap(name)
	local current = Maps.Current()
	if not current then return workspace end
	local folder = current:FindFirstChild(name)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = name
		folder.Parent = current
	end
	return folder
end

function Maps.PropParent()
	return folderInMap("Props")
end

function Maps.GeometryParent()
	return folderInMap("Geometry")
end

return Maps
