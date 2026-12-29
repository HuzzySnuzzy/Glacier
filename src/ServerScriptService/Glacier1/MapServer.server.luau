-- Script: MapServer
-- Place under ServerScriptService > Glacier1
--
-- Maps live in ReplicatedStorage.Maps and are CLONED into workspace, never
-- reparented -- a reparent empties the folder and makes the second loadmap
-- of the same name fail. The live copy carries a CollectionService tag so
-- clearmap can find it without caring how the map is structured internally.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local RunService        = game:GetService("RunService")
local Players           = game:GetService("Players")

local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local OnlyFor = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("OnlyFor"))
-- Only used by the respawn-on-map-change pass at the bottom. Resolving the
-- lifecycle is deferred inside Glacier, so requiring it here does not depend
-- on PlayerLifecycleServer having started yet.
local Glacier = require(ReplicatedStorage:WaitForChild("Glacier"))
-- Content, so it may not be there: a fresh Rojo build has no maps until
-- they are exported into the repo. Waited for briefly (a single-model
-- install moves it in at boot), then made empty, so the console commands
-- and the map API below still come up and `loadmap` can say what is missing.
local MapsFolder = ReplicatedStorage:WaitForChild("Maps", 5)
if not MapsFolder then
	MapsFolder = Instance.new("Folder")
	MapsFolder.Name = "Maps"
	MapsFolder.Parent = ReplicatedStorage
	warn("[Maps] ReplicatedStorage.Maps is missing -- no maps to load. "
		.. "Maps live in src/ReplicatedStorage/Maps/, one .rbxm each, or come in a pack's Maps")
end

local Registry = require(script.Parent:WaitForChild("Registry"))

local MAP_TAG = "GlacierMap"

-- EVERY MAP ITS OWN TERRAIN (ReplicatedStorage.GlacierModules.MapTerrain): a map with a
-- MapTerrain in it has Roblox's one Terrain cleared and its own pasted in
-- when it loads; loading one without, or clearing the map, puts back the
-- place's own -- what was there at boot, or what Dev Tools set aside
-- (ServerStorage.GlacierBaseTerrain) while a map of its was open.
local MapTerrain = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("MapTerrain"))
local terrainOwned = false   -- a map's terrain is down
local baseTerrain = nil      -- the place's own (a TerrainRegion), or nil: none
do
	local stash = game:GetService("ServerStorage"):FindFirstChild("GlacierBaseTerrain")
	if stash and stash:IsA("TerrainRegion") then
		baseTerrain = stash
	elseif not game:GetService("ServerStorage"):GetAttribute("GlacierBaseTerrainEmpty") then
		baseTerrain = MapTerrain.Capture(workspace.Terrain)
	end
end

local function mapTerrain(template)
	local region = MapTerrain.Of(template)
	if region then
		MapTerrain.Apply(workspace.Terrain, region)
		terrainOwned = true
	elseif terrainOwned then
		MapTerrain.Apply(workspace.Terrain, baseTerrain)
		terrainOwned = false
	end
end

-- Fired AFTER the map is parented / destroyed, with the live model (or nil).
-- HullGenerator, spawn-point collection and the gamemode should listen here
-- rather than polling workspace. A load fires exactly ONCE, with the new
-- model -- it does not fire nil first.
local MapChanged = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):FindFirstChild("MapChanged")
if not MapChanged then
	MapChanged = Instance.new("BindableEvent")
	MapChanged.Name = "MapChanged"
	MapChanged.Parent = ReplicatedStorage:WaitForChild("GlacierRemotes")
end

-- Fired once a map has been put back as it was (Map.Clean), for whatever else
-- keeps something of a round: a mode, a pack. And every screen's own litter,
-- cleared by this (Player/MapClean).
local MapCleaned = Glacier.EnsureRemote("MapCleaned", "BindableEvent")
local CleanFX = Glacier.EnsureRemote("MapCleanFX", "RemoteEvent")

local Map = {}

--=====================================================================
-- Console output
--=====================================================================
-- ctx.reply is injected by Glacier1's ConsoleEvent handler and routes to the
-- ConsoleLog remote for whoever typed the line. Commands invoked from a server
-- script (ConfigExec, the boot path) have no ctx.player, so those fall through
-- to print. Without this, every command that produces a LIST silently writes
-- to the server log and the player sees nothing.

local function reply(ctx, text, isError)
	if ctx and type(ctx.reply) == "function" then
		ctx.reply(text, isError)
	elseif isError then
		warn(text)
	else
		print(text)
	end
end

--=====================================================================
-- Resolution
--=====================================================================
-- Console input is typed by hand; folder children are authored mixed-case
-- ("Mirage", "de_dust2"). Exact match wins, then case-insensitive, then a
-- unique prefix -- ambiguity is an error, same rule as the player parser.

-- A map is a Folder (Dev Tools makes them so: a click selects a part, not
-- the whole map), or a Model, as older ones are. Anything else in there (a
-- ModuleScript of map metadata, a Configuration) is not a loadable map and
-- must not appear in the listing or be matched by resolve().
local function isMapTemplate(inst)
	return inst:IsA("Model") or inst:IsA("Folder")
end

local function listTemplates()
	local out = {}
	for _, child in ipairs(MapsFolder:GetChildren()) do
		if isMapTemplate(child) then table.insert(out, child) end
	end
	table.sort(out, function(a, b) return a.Name < b.Name end)
	return out
end

local function resolve(name)
	if type(name) ~= "string" or name == "" then
		return nil, "expected a map name"
	end

	local exact = MapsFolder:FindFirstChild(name)
	if exact and isMapTemplate(exact) then return exact end

	-- Typed short, the nearest map there is (Config.Match): `loadmap out`.
	local names, byName = {}, {}
	for _, child in ipairs(listTemplates()) do
		table.insert(names, child.Name)
		byName[child.Name] = child
	end
	local match, why = Config.Match(name, names, "map")
	if not match then return nil, why end
	return byName[match]
end

--=====================================================================
-- Load / clear
--=====================================================================

function Map.Current()
	for _, inst in ipairs(CollectionService:GetTagged(MAP_TAG)) do
		if inst:IsDescendantOf(workspace) then return inst end
	end
	return nil
end

-- One thing that cannot be cleared does not keep the rest from it.
local function tidy(owner, verb)
	local api = Registry[owner]
	if not (api and api[verb]) then return end
	local ok, err = pcall(api[verb])
	if not ok then warn(("[Maps] cleaning up (%s.%s): %s"):format(owner, verb, tostring(err))) end
end

-- WHAT A FIGHT LEAVES LYING ABOUT: bodies, dropped guns, grenades and smoke,
-- rockets in the air; and on every screen the ragdolls, blood, bullet holes,
-- scorch marks, shells and shards.
local function sweep()
	tidy("WeaponServer", "ClearProjectiles")
	tidy("Grenades", "Clear")
	tidy("Drops", "Clear")
	tidy("NPC", "ClearDead")
	CleanFX:FireAllClients()
end

-- THE MAP AS IT WAS WHEN IT LOADED, without loading it again -- between two
-- rounds: swept, everything Destructible whole, every door and lift back at
-- the end it began at, the ammo boxes full, the triggers that go off once
-- ready to. What players built (turrets, stations), drove here or put on
-- stays, and so do the living: players, NPCs.
function Map.Clean()
	sweep()
	tidy("Props", "RepairAll")
	tidy("Movers", "Home")
	tidy("Ammo", "Refill")
	tidy("Triggers", "Reset")
	MapCleaned:Fire(Map.Current())
	return true
end
Registry.Maps = Map

-- notify=false is used by Load: firing MapChanged(nil) an instant before
-- MapChanged(model) makes every listener tear down and immediately rebuild,
-- which for HullGenerator means regenerating collision for a map that is
-- about to be destroyed anyway.
local function clear(notify, keepTerrain)
	local removed = false
	-- The map's terrain goes with it (not when another map is loading in:
	-- that one decides).
	if terrainOwned and not keepTerrain then
		MapTerrain.Apply(workspace.Terrain, baseTerrain)
		terrainOwned = false
	end
	for _, inst in ipairs(CollectionService:GetTagged(MAP_TAG)) do
		if inst:IsDescendantOf(workspace) then
			inst:Destroy()
			removed = true
		end
	end
	-- The weather, the warmth and the wind it was given (Glacier.SetWeather,
	-- SetTemperature, SetWind) were that map's.
	if removed then
		sweep()
		ReplicatedStorage:SetAttribute("GlacierWeather", nil)
		ReplicatedStorage:SetAttribute("GlacierTemperature", nil)
		ReplicatedStorage:SetAttribute("GlacierWind", nil)
	end

	if Config.Get("mp_map") ~= "" then Config.Set("mp_map", "") end
	if notify ~= false then MapChanged:Fire(nil) end
	return removed
end

function Map.Clear()
	return clear(true)
end

-- THE LOADING SCREEN (Player/MapLoading) for everyone: which map, how many
-- pieces it has (each client counts them arriving), when it began, and the
-- least it shows for (sv_maploading_min) -- so a quick load still reads as
-- one. Glacier.ShowMapLoading puts it up for a map already loaded (parts 0).
function Map.Announce(name, parts, seconds)
	ReplicatedStorage:SetAttribute("MapLoadName", tostring(name or ""))
	ReplicatedStorage:SetAttribute("MapLoadParts", math.max(math.floor(tonumber(parts) or 0), 0))
	ReplicatedStorage:SetAttribute("MapLoadMin", math.max(tonumber(seconds) or tonumber(Config.Get("sv_maploading_min")) or 0, 0))
	ReplicatedStorage:SetAttribute("MapLoadAt", workspace:GetServerTimeNow())
	ReplicatedStorage:SetAttribute("MapLoadId", (tonumber(ReplicatedStorage:GetAttribute("MapLoadId")) or 0) + 1)
end

-- HOW MANY PIECES IT REALLY HAS, counted again a few times after it is up: the
-- mode it is for may put some of it away as it starts (the Tycoon, all that nobody
-- has bought yet), and a client waiting for those would wait for nothing.
local function countAgain(map)
	local id = ReplicatedStorage:GetAttribute("MapLoadId")
	task.spawn(function()
		for _, after in ipairs({ 0, 0.5, 1, 2, 4 }) do
			task.wait(after)
			if not map:IsDescendantOf(workspace) or ReplicatedStorage:GetAttribute("MapLoadId") ~= id then return end
			ReplicatedStorage:SetAttribute("MapLoadParts", #map:GetDescendants())
		end
	end)
end

-- `who`: the player asking (the console), who must be one it is for
-- (OnlyFor); with none -- the server, a game mode -- someone here must be.
function Map.Load(name, who)
	local template, reason = resolve(name)
	if not template then return false, reason end
	if who ~= nil then
		if not OnlyFor.Allows(who, template) then return false, ("there is no map called %s"):format(tostring(name)) end
	elseif not OnlyFor.AnyoneHere(template) then
		return false, ("%s is only for some players, and none of them is here"):format(template.Name)
	end

	Map.Announce(template.Name, #template:GetDescendants())
	clear(false, true)

	local clone = template:Clone()
	CollectionService:AddTag(clone, MAP_TAG)
	clone.Parent = workspace
	mapTerrain(template)

	-- Set the cvar BEFORE firing, so a MapChanged listener reading mp_map
	-- during its own handler sees the new value, not the old one.
	Config.Set("mp_map", template.Name)
	MapChanged:Fire(clone)
	countAgain(clone)
	return true, template.Name
end

-- Glacier.ShowMapLoading reaches Announce here (server to server).
do
	local show = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):FindFirstChild("ShowMapLoading")
	if not show then
		show = Instance.new("BindableFunction")
		show.Name = "ShowMapLoading"
		show.Parent = ReplicatedStorage:WaitForChild("GlacierRemotes")
	end
	show.OnInvoke = function(name, seconds)
		Map.Announce(name, 0, seconds)
		return true
	end
end

--=====================================================================
-- BINDABLES
--=====================================================================
-- Server-to-server map control. Safe to leave in ReplicatedStorage:
-- BindableEvents never cross the network boundary, so a client firing this
-- only reaches client-side listeners (there are none).
--
--   ReplicatedStorage.GlacierRemotes.SetMap:Fire("dust2")   -- load
--   ReplicatedStorage.GlacierRemotes.SetMap:Fire(nil)       -- clear
--
-- Fire-and-forget by design. Listen on MapChanged if you need to know when it
-- actually landed, or call Config.Get("mp_map") after -- Fire is synchronous
-- on the firing thread, so the map is already parented when Fire returns.

local SetMap = Instance.new("BindableEvent")
SetMap.Name = "SetMap"
SetMap.Parent = ReplicatedStorage:WaitForChild("GlacierRemotes")

SetMap.Event:Connect(function(name)
	if name == nil or name == "" then
		Map.Clear()
		return
	end

	if type(name) ~= "string" then
		warn("[MapServer] SetMap expects a string map name or nil")
		return
	end

	local ok, reason = Map.Load(name)
	if not ok then warn("[MapServer] SetMap: " .. tostring(reason)) end
end)

-- Invoke() -> model|nil, name. Lets a gamemode check a map is up before it
-- starts a round, without knowing the tag or reaching into workspace.
local GetMap = Instance.new("BindableFunction")
GetMap.Name = "GetMap"
GetMap.OnInvoke = function()
	local current = Map.Current()
	return current, current and current.Name or nil
end
GetMap.Parent = ReplicatedStorage:WaitForChild("GlacierRemotes")

--=====================================================================
-- COMMANDS
--=====================================================================
-- REPLICATED flag: runCommand rejects these client-side unless ctx.admin,
-- so a client console has to forward the line to the server. Registering
-- here also fires notifyCommandsChanged(), which is what pushes the name
-- into the ConsoleManifest clients pull for autocomplete.

Config.Command("loadmap", {
	args = { "string" },
	flag = Config.FCVAR.REPLICATED,
	help = "clone a map from ReplicatedStorage.Maps into workspace",
	run = function(ctx, name)
		local ok, result = Map.Load(name, ctx and ctx.player or nil)
		if not ok then return false, result end
		reply(ctx, ("[Maps] loaded %s"):format(result))
		return true
	end,
})

Config.Command("clearmap", {
	args = {},
	flag = Config.FCVAR.REPLICATED,
	help = "destroy the currently loaded map",
	run = function(ctx)
		-- Anyone standing on the map falls; the gamemode should respawn or
		-- freeze players off the back of MapChanged(nil).
		if not Map.Clear() then return false, "no map is loaded" end
		reply(ctx, "[Maps] cleared")
		return true
	end,
})

Config.Command("cleanmap", {
	args = {},
	flag = Config.FCVAR.REPLICATED,
	help = "the map as it was when it loaded: no bodies, blood, holes or dropped guns, props whole, doors as they were",
	run = function(ctx)
		Map.Clean()
		reply(ctx, "[Maps] cleaned")
		return true
	end,
})

Config.Command("maps", {
	args = {},
	flag = Config.FCVAR.REPLICATED,
	help = "list maps available in ReplicatedStorage.Maps",
	run = function(ctx)
		local templates = {}
		for _, t in ipairs(listTemplates()) do
			if not (ctx and ctx.player) or OnlyFor.Allows(ctx.player, t) then table.insert(templates, t) end
		end

		if #templates == 0 then
			reply(ctx, "[Maps] ReplicatedStorage.Maps is empty (no Models or Folders)", true)
			return true
		end

		local current = Config.Get("mp_map")
		local names = {}
		for _, t in ipairs(templates) do
			-- Mark the live one so it's obvious what clearmap would remove.
			table.insert(names, (t.Name == current) and ("* " .. t.Name) or t.Name)
		end

		reply(ctx, ("[Maps] %d available: %s"):format(#templates, table.concat(names, ", ")))
		return true
	end,
})

--=====================================================================
-- RESPAWN ON MAP CHANGE
--=====================================================================
-- Every live body is standing in geometry that has just been deleted, at
-- coordinates the new map has never heard of, and the spawn points they would
-- have used went with it. Doing nothing leaves players floating in the void
-- of the old map -- which is what happened before this existed.
--
-- HERE rather than in a gamemode, because it is true of every mode. A mode
-- with its own opinion (a round system that reloads the map as part of
-- starting a round and deploys everyone itself a moment later) sets
-- mp_respawn_on_mapchange 0, which is one line in one place instead of every
-- other mode having to remember to do this.
--
-- Deferred off the MapChanged thread. Respawn yields -- it tears down a body,
-- resolves a spawn point and fetches an avatar -- and yielding inside a
-- BindableEvent handler blocks every other listener behind it, including the
-- collision generator that is trying to build the map these players are about
-- to be placed on.
local function respawnEveryone(map)
	if not map then return end   -- a clear, not a load; nothing to spawn onto
	if Config.Get("mp_respawn_on_mapchange") == false then return end

	local reviveDead = Config.Get("mp_mapchange_revives_dead") == true

	for _, plr in ipairs(Players:GetPlayers()) do
		-- A player who was dead stays dead unless the cvar says otherwise: a
		-- map change is not a free life, and a mode with a respawn timer has
		-- its own idea of when they come back.
		if reviveDead or Glacier.IsAlive(plr) then
			task.spawn(function()
				local ok, reason = Glacier.Respawn(plr)
				if not ok then
					warn(("[MapServer] respawn after map change failed for %s: %s")
						:format(plr.Name, tostring(reason)))
				end
			end)
		end
	end
end

MapChanged.Event:Connect(respawnEveryone)

--=====================================================================
-- BOOT
--=====================================================================

-- A MAP LEFT OPEN IN GLACIER DEV TOOLS. The plugin edits a map by moving it
-- out of Maps into Workspace and marking it, so pressing Play with one open
-- brings it into the session sitting in Workspace -- where it would stay, as
-- a second copy under whatever map loads. It goes back into Maps here, before
-- anything loads. And in Studio it is what loads: Play shows the map you are
-- building, not mp_startmap.
local EDIT_ATTR = "GlacierEditing"   -- the plugin's mark (plugin/Maps.luau); keep in step
local opened = {}
for _, child in ipairs(workspace:GetChildren()) do
	if child:GetAttribute(EDIT_ATTR) then
		child:SetAttribute(EDIT_ATTR, nil)
		-- The terrain there is the open map's, as sculpted so far: it goes
		-- with the map, so loading the map puts it down again.
		if game:GetService("ServerStorage"):GetAttribute("GlacierTerrainOpen") then
			MapTerrain.Store(child, MapTerrain.Capture(workspace.Terrain))
			terrainOwned = true
		end
		local stale = MapsFolder:FindFirstChild(child.Name)
		if stale and stale ~= child then stale:Destroy() end
		child.Parent = MapsFolder
		table.insert(opened, child.Name)
	end
end

if #opened == 1 and RunService:IsStudio() then
	print(("[Maps] %s is open in Dev Tools -- loading it instead of %s")
		:format(opened[1], tostring(Config.Get("mp_startmap"))))
	Config.Set("mp_startmap", opened[1])
elseif #opened > 1 then
	warn(("[Maps] %d maps were left open in Dev Tools (%s); loading mp_startmap")
		:format(#opened, table.concat(opened, ", ")))
end

-- A start map that comes from a pack on Roblox is not here yet: those load
-- over the network after boot. Waited for only then, and not for long --
-- every other start goes straight ahead.
local startMap = Config.Get("mp_startmap")
-- The hub has no world, and a match loads its own map (HubServer).
if require(script.Parent:WaitForChild("HubRole")).Get() ~= "open" then startMap = "" end
if startMap and startMap ~= "" then
	if not MapsFolder:FindFirstChild(startMap) then
		local deadline = os.clock() + 20
		while not (Registry.Packs and Registry.Packs.Ready) and os.clock() < deadline do
			task.wait(0.25)
		end
	end
	local ok, reason = Map.Load(startMap)
	if not ok then warn("[MapServer] " .. tostring(reason)) end
end