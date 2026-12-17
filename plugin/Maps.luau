-- ModuleScript: Maps
--
-- Editing a map means MOVING it out of where it lives -- ReplicatedStorage.Maps,
-- or a pack's Maps folder in ServerStorage.Packs -- into Workspace, where you
-- can see it, and marking it with an attribute. Moving rather than copying
-- keeps one copy of the map in the place, so there is nothing to forget to
-- save back; a second attribute remembers where it came from, so Close puts
-- a pack's map back in its pack.
--
-- The mark is what MapServer looks for when you press Play: a map left open
-- is put back into Maps before anything loads, and in Studio it is the map
-- that loads. So Play tests the map you are building -- a pack's too.
--
-- A MAP IS A FOLDER: click a part and you get the part, not the whole map
-- (a Model selects as one). New maps are Folders, and opening one that is
-- still a Model makes it a Folder (Ctrl+Z puts it back). The game loads
-- either.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local CollectionService = game:GetService("CollectionService")
local Selection = game:GetService("Selection")

local History = require(script.Parent.History)
local MapTerrain = require(script.Parent.MapTerrain)

local Maps = {}

-- Also read by MapServer (Glacier1/MapServer.server.luau). Keep in step.
Maps.EDIT_ATTR = "GlacierEditing"
-- Where an open map goes back to, as a path from game ("ServerStorage.Packs.X.Maps").
Maps.FROM_ATTR = "GlacierEditFrom"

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

-- A Model map as a Folder, in its place: same name, attributes, tags and
-- children (the Model itself is taken out, not destroyed, so Ctrl+Z brings
-- it back). Anything else comes back as it is. Call inside History.Record.
local function asFolder(map)
	if not map:IsA("Model") then return map end
	local folder = Instance.new("Folder")
	folder.Name = map.Name
	for key, value in pairs(map:GetAttributes()) do folder:SetAttribute(key, value) end
	for _, tag in ipairs(CollectionService:GetTags(map)) do CollectionService:AddTag(folder, tag) end
	folder.Parent = map.Parent
	for _, child in ipairs(map:GetChildren()) do child.Parent = folder end
	map.Parent = nil
	return folder
end

-- The open map, if it is still a Model, made a Folder.
function Maps.MakeFolder()
	local current = Maps.Current()
	if not current then return false, "no map is open" end
	if not current:IsA("Model") then return false, current.Name .. " is a folder already" end
	local made
	local ok, err = History.Record("Map " .. current.Name .. " as a folder", function()
		made = asFolder(current)
	end)
	if ok and made then Selection:Set({ made }) end
	return ok, err
end

-- Every map that is not open: { map, where } -- where is "place" for
-- ReplicatedStorage.Maps, or the pack's name.
function Maps.List()
	local out = {}
	local function from(folder, where)
		if not folder then return end
		local maps = {}
		for _, child in ipairs(folder:GetChildren()) do
			if isMap(child) then table.insert(maps, child) end
		end
		table.sort(maps, function(a, b) return a.Name < b.Name end)
		for _, map in ipairs(maps) do table.insert(out, { map = map, where = where }) end
	end
	from(Maps.Folder(), "place")
	local packs = ServerStorage:FindFirstChild("Packs")
	if packs then
		local list = packs:GetChildren()
		table.sort(list, function(a, b) return a.Name < b.Name end)
		for _, pack in ipairs(list) do from(pack:FindFirstChild("Maps"), pack.Name) end
	end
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

local function resolve(path)
	if type(path) ~= "string" then return nil end
	local at = game
	for name in string.gmatch(path, "[^%.]+") do
		at = at:FindFirstChild(name)
		if not at then return nil end
	end
	return at
end

local function pathOf(inst)
	local names = {}
	local at = inst
	while at and at ~= game do
		table.insert(names, 1, at.Name)
		at = at.Parent
	end
	return table.concat(names, ".")
end

-- EVERY MAP ITS OWN TERRAIN (MapTerrain): opening the first map sets the
-- place's own terrain aside (ServerStorage.GlacierBaseTerrain) and puts the
-- map's down -- none, to start one; closing it keeps what you sculpted in
-- the map and puts the place's back. MapServer reads the same marks, so
-- Play with a map open plays its terrain.
local STASH = "GlacierBaseTerrain"
local OPEN = "GlacierTerrainOpen"       -- the terrain down is the open map's
local EMPTY = "GlacierBaseTerrainEmpty" -- the place had none of its own

local function setBaseAside()
	if ServerStorage:GetAttribute(OPEN) then return end
	local old = ServerStorage:FindFirstChild(STASH)
	if old then old.Parent = nil end
	local region = MapTerrain.Capture(workspace.Terrain)
	if region then
		region.Name = STASH
		region.Parent = ServerStorage
		ServerStorage:SetAttribute(EMPTY, nil)
	else
		ServerStorage:SetAttribute(EMPTY, true)
	end
	ServerStorage:SetAttribute(OPEN, true)
end

local function putBaseBack()
	if not ServerStorage:GetAttribute(OPEN) then return end
	local stash = ServerStorage:FindFirstChild(STASH)
	MapTerrain.Apply(workspace.Terrain, stash)
	if stash then stash.Parent = nil end
	ServerStorage:SetAttribute(OPEN, nil)
	ServerStorage:SetAttribute(EMPTY, nil)
end

-- The terrain down now, kept in the open map (none: its own taken out).
local function keepTerrain(map)
	if ServerStorage:GetAttribute(OPEN) then
		MapTerrain.Store(map, MapTerrain.Capture(workspace.Terrain))
	end
end

-- The place's own terrain, set aside while a map is open (nil: none).
function Maps.BaseTerrain()
	return ServerStorage:FindFirstChild(STASH)
end

-- The open map's terrain, in cells (0: none).
function Maps.TerrainCells()
	local ok, n = pcall(function() return workspace.Terrain:CountCells() end)
	return ok and n or 0
end

-- The open map takes the place's own terrain for its own (Ctrl+Z undoes).
function Maps.UsePlaceTerrain()
	local stash = Maps.BaseTerrain()
	if not (Maps.Current() and stash) then return false, "the place has no terrain of its own to take" end
	return History.Record("Glacier: map takes the place's terrain", function()
		MapTerrain.Apply(workspace.Terrain, stash)
	end)
end

-- The open map's terrain, all of it, gone.
function Maps.ClearTerrain()
	if not Maps.Current() then return false, "open a map first" end
	return History.Record("Glacier: clear the map's terrain", function()
		workspace.Terrain:Clear()
	end)
end

local function putBack(map)
	keepTerrain(map)
	local home = resolve(map:GetAttribute(Maps.FROM_ATTR)) or ensureFolder()
	map:SetAttribute(Maps.EDIT_ATTR, nil)
	map:SetAttribute(Maps.FROM_ATTR, nil)
	map.Parent = home
end

-- Where the open map lives when it is not open: "place" or a pack's name.
function Maps.Home(map)
	local path = map:GetAttribute(Maps.FROM_ATTR)
	local pack = type(path) == "string" and string.match(path, "^ServerStorage%.Packs%.([^%.]+)%.Maps$")
	return pack or "place"
end

-- One open at a time: opening another puts the current one back first.
-- A Model map is made a Folder as it opens.
function Maps.Open(map)
	local ok, err = History.Record("Open map " .. map.Name, function()
		local current = Maps.Current()
		if current and current ~= map then putBack(current) end
		if map ~= current then map = asFolder(map) end
		if map.Parent and map.Parent ~= workspace then
			map:SetAttribute(Maps.FROM_ATTR, pathOf(map.Parent))
		end
		map:SetAttribute(Maps.EDIT_ATTR, true)
		map.Parent = workspace
		-- Its own terrain down (none: an empty one to sculpt) -- not again
		-- for the map already open, over what you have sculpted since.
		if current ~= map then
			setBaseAside()
			MapTerrain.Apply(workspace.Terrain, MapTerrain.Of(map))
		end
	end)
	if ok then Selection:Set({ map }) end
	return ok, err
end

function Maps.Close()
	local current = Maps.Current()
	if not current then return false, "no map is open" end
	return History.Record("Close map " .. current.Name, function()
		putBack(current)
		putBaseBack()
	end)
end

-- A floor and one spawn: the least a map needs for someone to stand in it.
-- `home` is where it goes when closed: ReplicatedStorage.Maps, or a pack's
-- Maps folder.
function Maps.New(name, home)
	name = string.match(name or "", "^%s*(.-)%s*$")
	if name == "" then return false, "give the map a name" end
	if string.find(name, "[^%w_%-]") then
		return false, "map names are letters, numbers, _ and - only"
	end
	local folder = home or Maps.Folder()
	if (folder and folder:FindFirstChild(name)) or workspace:FindFirstChild(name) then
		return false, ("there is already something called %s"):format(name)
	end

	local map
	local ok, err = History.Record("New map " .. name, function()
		local current = Maps.Current()
		if current then putBack(current) end
		-- A new map starts with no terrain of its own.
		setBaseAside()
		workspace.Terrain:Clear()

		map = Instance.new("Folder")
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

		if home then map:SetAttribute(Maps.FROM_ATTR, pathOf(home)) end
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
	local from = current:GetAttribute(Maps.FROM_ATTR)
	-- Its terrain as it is now goes in the file with it.
	keepTerrain(current)
	current:SetAttribute(Maps.EDIT_ATTR, nil)
	current:SetAttribute(Maps.FROM_ATTR, nil)
	Selection:Set({ current })

	local ok, saved = pcall(function()
		return plugin:PromptSaveSelection(current.Name)
	end)

	current:SetAttribute(Maps.EDIT_ATTR, true)
	current:SetAttribute(Maps.FROM_ATTR, from)
	Selection:Set(before)

	if not ok then return false, tostring(saved) end
	if not saved then return false, "export cancelled" end
	return true
end

return Maps
