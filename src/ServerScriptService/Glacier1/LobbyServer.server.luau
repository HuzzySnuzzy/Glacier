-- Script: LobbyServer
-- Parent: Glacier1
--
-- WHAT THE SERVER RUNS, from the main menu: the Packs page (Player/PacksPage)
-- asks here and the host -- or an admin -- answers from it:
--
--   GAME MODE   every mode installed (the engine's and every pack's), with
--               what it says about itself
--   MAP         the maps that suit the mode chosen: a mode with a MapTag
--               (Zombies: ZombieSpawn) takes only maps that have one
--   START       loads the map (when it is not the one up already), then
--               starts the mode on it -- or starts it over
--   PACKS       what is installed, and the repo packs left off, which it can
--               install now (pack_load) for as long as this server runs
--
-- Everyone can look; only the host and admins (Glacier.IsAdmin: the host is
-- one) can change anything. Each answer is the page's new contents.

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")

local G        = require(ReplicatedStorage:WaitForChild("Glacier"))
local Config   = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local Registry = require(script.Parent:WaitForChild("Registry"))
local OnlyFor  = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("OnlyFor"))

local remote = G.EnsureRemote("GlacierLobby", "RemoteEvent")

--=====================================================================
-- MAPS AND WHICH TAGS THEY HAVE
--=====================================================================

local mapsFolder = ReplicatedStorage:WaitForChild("Maps", 30)
local tagCache = {}   -- [map] = { [tag] = bool }

local function mapHasTag(map, tag)
	local known = tagCache[map]
	if not known then
		known = {}
		tagCache[map] = known
	end
	if known[tag] == nil then
		local found = CollectionService:HasTag(map, tag)
		if not found then
			for _, d in ipairs(map:GetDescendants()) do
				if CollectionService:HasTag(d, tag) then
					found = true
					break
				end
			end
		end
		known[tag] = found
	end
	return known[tag]
end

if mapsFolder then
	mapsFolder.ChildRemoved:Connect(function(map) tagCache[map] = nil end)
end

-- Which pack each map came with, by name.
local function packOfMaps()
	local out = {}
	local packs = Registry.Packs
	for _, pack in ipairs(packs and packs.Installed or {}) do
		for _, map in ipairs(pack.maps or {}) do
			out[typeof(map) == "Instance" and map.Name or tostring(map)] = pack.name
		end
	end
	return out
end

local function allMaps()
	local out = {}
	if not mapsFolder then return out end
	for _, map in ipairs(mapsFolder:GetChildren()) do
		if map:IsA("Model") or map:IsA("Folder") then table.insert(out, map) end
	end
	table.sort(out, function(a, b) return a.Name < b.Name end)
	return out
end

local function findMap(name)
	if type(name) ~= "string" or not mapsFolder then return nil end
	local map = mapsFolder:FindFirstChild(name)
	if map and (map:IsA("Model") or map:IsA("Folder")) then return map end
	return nil
end

--=====================================================================
-- MODES
--=====================================================================

local function modes()
	local list = Registry.Gamemodes and Registry.Gamemodes() or {}
	local out = {}
	for _, entry in ipairs(list) do
		local mode = entry.mode
		table.insert(out, {
			name = entry.name,
			label = type(mode.Name) == "string" and mode.Name or entry.name,
			desc = type(mode.Description) == "string" and mode.Description or nil,
			tag = type(mode.MapTag) == "string" and mode.MapTag or nil,
		})
	end
	return out
end

local function findMode(name)
	for _, m in ipairs(modes()) do
		if m.name == name then return m end
	end
	return nil
end

--=====================================================================
-- THE PAGE'S CONTENTS
--=====================================================================

local function info(plr)
	local current = Registry.Gamemode and Registry.Gamemode() or nil
	local mapName = Config.Get("mp_map")
	local host = G.Host()

	local mapList = {}
	local packOf = packOfMaps()
	local modeList = modes()
	for _, map in ipairs(allMaps()) do
		-- Only the maps that are for them (OnlyFor).
		if OnlyFor.Allows(plr, map) then
			local fits = {}
			for _, m in ipairs(modeList) do
				if m.tag and mapHasTag(map, m.tag) then fits[m.name] = true end
			end
			table.insert(mapList, { name = map.Name, pack = packOf[map.Name], fits = fits })
		end
	end

	local packList = {}
	local packs = Registry.Packs
	for _, pack in ipairs(packs and packs.Installed or {}) do
		table.insert(packList, {
			name = pack.name, version = pack.version and tostring(pack.version) or nil,
			author = pack.author and tostring(pack.author) or nil, source = pack.source, on = true,
		})
	end
	local off = {}
	for _, entry in pairs(packs and packs.Available or {}) do
		local meta = entry.meta or {}
		table.insert(off, {
			name = entry.name, version = meta.Version and tostring(meta.Version) or nil,
			author = meta.Author and tostring(meta.Author) or nil, on = false,
		})
	end
	table.sort(off, function(a, b) return a.name < b.name end)
	for _, p in ipairs(off) do table.insert(packList, p) end

	return {
		youAdmin = G.IsAdmin(plr),
		youHost = G.IsHost(plr),
		host = host and host.DisplayName or nil,
		current = current and {
			mode = current.name, label = current.label,
			status = current.status and tostring(current.status) or nil,
		} or nil,
		map = (type(mapName) == "string" and mapName ~= "") and mapName or nil,
		modes = modeList,
		maps = mapList,
		packs = packList,
		ready = packs ~= nil and packs.Ready == true,
	}
end

--=====================================================================
-- WHAT IT CAN DO
--=====================================================================

local function start(plr, modeName, mapName)
	local mode = findMode(modeName)
	if not mode then return false, "There is no game mode called " .. tostring(modeName) end
	local map = nil
	if mapName ~= nil then
		map = findMap(mapName)
		if not map or not OnlyFor.Allows(plr, map) then return false, "There is no map called " .. tostring(mapName) end
		if mode.tag and not mapHasTag(map, mode.tag) then
			return false, ("%s has no %s, so %s cannot run on it"):format(map.Name, mode.tag, mode.label)
		end
	end
	if not Registry.StartGamemode then return false, "The game mode server is not running" end

	-- The map first, so the mode starts on it rather than on what was up.
	if map and Config.Get("mp_map") ~= map.Name then
		local ok, why = G.LoadMap(map.Name)
		if not ok then return false, "Could not load " .. map.Name .. ": " .. tostring(why) end
	end
	local ok, why = Registry.StartGamemode(mode.name)
	if not ok then return false, tostring(why) end
	pcall(G.ChatSystem, ("%s started %s%s"):format(plr.DisplayName, mode.label,
		map and (" on " .. map.Name) or ""))
	return true, ("%s started%s"):format(mode.label, map and (" on " .. map.Name) or "")
end

local function loadPack(plr, name)
	local packs = Registry.Packs
	local entry = packs and packs.Available and packs.Available[string.lower(tostring(name))]
	if not entry then return false, tostring(name) .. " is not a pack that is off" end
	local ok, why = G.Exec("pack_load " .. entry.name)
	if not ok then return false, tostring(why or "it did not install") end
	pcall(G.ChatSystem, ("%s installed the %s pack"):format(plr.DisplayName, entry.name))
	return true, entry.name .. " is installed for as long as this server runs"
end

local lastAsk = {}

remote.OnServerEvent:Connect(function(plr, op, a, b)
	local now = os.clock()
	if lastAsk[plr] and now - lastAsk[plr] < 0.25 then return end
	lastAsk[plr] = now

	if op == "info" then
		remote:FireClient(plr, "info", info(plr))
		return
	end

	local ok, why
	if not G.IsAdmin(plr) then
		ok, why = false, "Only the host or an admin can change what the server runs"
	elseif op == "start" then
		ok, why = start(plr, a, b)
	elseif op == "pack" then
		ok, why = loadPack(plr, a)
	else
		return
	end
	remote:FireClient(plr, "notice", tostring(why or ""), not ok)
	-- Everyone with the page up sees the change; the rest ask when they open it.
	task.delay(0.5, function()
		for _, p in ipairs(Players:GetPlayers()) do
			remote:FireClient(p, "info", info(p))
		end
	end)
end)

Players.PlayerRemoving:Connect(function(plr) lastAsk[plr] = nil end)

-- A pack installed (or a map added or taken out) any way at all -- this
-- page, the console, a script, a game mode -- reaches every page: what
-- each player has is sent again once the maps have settled.
if mapsFolder then
	local queued = false
	local function mapsChanged()
		if queued then return end
		queued = true
		task.delay(0.5, function()
			queued = false
			for _, p in ipairs(Players:GetPlayers()) do
				remote:FireClient(p, "info", info(p))
			end
		end)
	end
	mapsFolder.ChildAdded:Connect(mapsChanged)
	mapsFolder.ChildRemoved:Connect(mapsChanged)
end
