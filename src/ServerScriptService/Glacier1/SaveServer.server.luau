-- Script: SaveServer
-- Parent: Glacier1
--
-- WHAT IS KEPT BETWEEN SESSIONS (DataStoreService). Two kinds of save:
--
--   PLAYER  one per player: the engine's settings for them (section
--           "settings": their client cvars and key binds, SettingsSync
--           below) and any pack's own (Glacier.PlayerSave(plr, "MyPack")).
--   WORLD   one per world (sv_save_world): what the map keeps -- saved props'
--           state (doors left open: the SaveState attribute, section
--           "props", Movers) and any pack's (Glacier.WorldSave("MyPack")).
--           By default THE HOST'S: each player who hosts has a world of
--           their own, as a survival game's host does (WORLD OWNER, below).
--
-- A save is a table of SECTIONS, each a plain table its owner changes in
-- place. Saved as JSON, so: strings, numbers, booleans and tables of those.
-- No Vector3, CFrame or Instance -- write them as numbers (a value that is
-- not saveable is dropped, with one warning naming where it was).
--
-- WHEN: when a player's save is loaded (SaveLoaded fires), every
-- sv_save_interval seconds, when they leave, and at shutdown. Before each,
-- Saving fires, so a pack can write what it keeps elsewhere into its section.
--
-- ONE SERVER AT A TIME. Each save carries a lock: which server holds it, and
-- when it last saved. A player who joins while their last server is still
-- saving them waits for it; a lock older than LOCK_STALE (a server that
-- crashed) is taken over. A server that finds its lock taken stops saving
-- that save rather than write over the newer one. A world held by another
-- server that is still running is not opened here: this server plays it
-- fresh and unsaved, and says so.
--
-- STUDIO WITHOUT API ACCESS (Game Settings > Security > Enable Studio Access
-- to API Services): saves are kept in memory for the session, with one
-- warning, so everything still works and nothing is written.
--
--   save_status            what is open, how, and when it last saved
--   save_now               save everything now
--   save_wipe_me           forget your own save (cheat)
--
-- A PLAYER STARTING AGAIN (WipePlayer: Account Reset, CareerServer): their
-- save is emptied and written so at once. Whatever is still kept for them
-- after that, until they leave, is thrown away.

local Players           = game:GetService("Players")
local DataStoreService  = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")

local Config   = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local Registry = require(script.Parent:WaitForChild("Registry"))

local F = Config.FCVAR   -- sv_save, sv_save_interval, sv_save_world: Config

local VERSION = 1
local SPARE_READS = 30          -- reads a minute left alone, for the saves of those who are here (API.Read)
local LOCK_STALE = 15 * 60      -- seconds since its holder last saved before a lock is taken over
local LOAD_TRIES = 6            -- player: tries while another server holds the save...
local LOAD_WAIT = 5             -- ...this many seconds apart, then it is taken over
local PLAYER_STORE = "GlacierPlayers"
local WORLD_STORE = "GlacierWorlds"

local JOB = (game.JobId ~= "" and game.JobId) or ("studio-" .. tostring(math.random(1, 1e9)))

local function ensureRemote(name)
	local folder = ReplicatedStorage:WaitForChild("GlacierRemotes")
	local e = folder:FindFirstChild(name)
	if not e then
		e = Instance.new("BindableEvent")
		e.Name = name
		e.Parent = folder
	end
	return e
end

-- Glacier.On("SaveLoaded", fn(plr | nil)) -- nil: the world's.
-- Glacier.On("Saving", fn(plr | nil, why)) -- why: "auto" | "leave" | "shutdown" | "manual"
local SaveLoaded = ensureRemote("OnSaveLoaded")
local Saving = ensureRemote("OnSaving")

--=====================================================================
-- THE STORE: DataStore, or memory when there is none
--=====================================================================

local memoryMode = false
local memory = { [PLAYER_STORE] = {}, [WORLD_STORE] = {} }
local stores = {}

local function deepCopy(v)
	if type(v) ~= "table" then return v end
	local out = {}
	for k, x in pairs(v) do out[k] = deepCopy(x) end
	return out
end

local function noAccess(err)
	local s = tostring(err)
	return s:find("StudioAccessToApisNotAllowed") ~= nil or s:find("403") ~= nil
		or s:find("not allowed") ~= nil or s:find("Place has to be opened") ~= nil
end

local function toMemory(why)
	if memoryMode then return end
	memoryMode = true
	warn(("[Save] no DataStore here (%s) -- saves are kept in memory for this session only. "
		.. "In Studio: Game Settings > Security > Enable Studio Access to API Services."):format(tostring(why)))
end

local function storeFor(name)
	if memoryMode then return nil end
	if stores[name] then return stores[name] end
	local ok, store = pcall(function() return DataStoreService:GetDataStore(name) end)
	if not ok then
		toMemory(store)
		return nil
	end
	stores[name] = store
	return store
end

-- One read-change-write. `transform(old)` returns the new record, or nil to
-- write nothing. Returns true when the store answered (whatever transform
-- chose), false when it could not be reached.
local function update(storeName, key, transform)
	local store = storeFor(storeName)
	if not store then
		local bucket = memory[storeName]
		local result = transform(deepCopy(bucket[key]))
		if result ~= nil then bucket[key] = deepCopy(result) end
		return true
	end
	for attempt = 1, 4 do
		local ok, err = pcall(function()
			store:UpdateAsync(key, function(old) return transform(old) end)
		end)
		if ok then return true end
		if noAccess(err) then
			toMemory(err)
			return update(storeName, key, transform)
		end
		warn(("[Save] %s/%s: %s (try %d)"):format(storeName, key, tostring(err), attempt))
		task.wait(attempt * 2)
	end
	return false
end

--=====================================================================
-- SAVEABLE VALUES
--=====================================================================

local droppedWarned = {}

-- A copy holding only what JSON keeps; anything else is dropped, once named.
local function clean(v, path, seen)
	local t = type(v)
	if t == "string" or t == "boolean" then return v end
	if t == "number" then
		if v ~= v or v == math.huge or v == -math.huge then return nil end
		return v
	end
	if t == "table" then
		seen = seen or {}
		if seen[v] then return nil end
		seen[v] = true
		local out = {}
		for k, x in pairs(v) do
			local kt = type(k)
			if kt == "string" or kt == "number" then
				local c = clean(x, path .. "." .. tostring(k), seen)
				if c ~= nil then out[k] = c end
			end
		end
		seen[v] = nil
		return out
	end
	if not droppedWarned[path] then
		droppedWarned[path] = true
		warn(("[Save] %s is a %s, which a save cannot keep -- dropped (write it as numbers)")
			:format(path, typeof(v)))
	end
	return nil
end

--=====================================================================
-- OPEN AND KEEP ONE SAVE (a player's or the world's)
--=====================================================================

-- Opens a save for this server. Returns its data, or nil and why ("busy":
-- another live server holds it; "store": the store could not be reached).
-- `takeOver`: once LOAD_TRIES are spent, take the lock anyway (a player:
-- their last server is gone or about to be).
local function open(storeName, key, takeOver)
	local tries = takeOver and LOAD_TRIES or 1
	for attempt = 1, tries do
		local got, busy = nil, false
		local force = takeOver and attempt == tries
		local reached = update(storeName, key, function(old)
			old = type(old) == "table" and old or { v = VERSION, data = {} }
			local lock = old.lock
			if not force and type(lock) == "table" and lock.job ~= JOB
				and os.time() - (tonumber(lock.at) or 0) < LOCK_STALE then
				busy = true
				return nil
			end
			old.lock = { job = JOB, at = os.time() }
			old.data = type(old.data) == "table" and old.data or {}
			got = old
			return old
		end)
		if not reached then return nil, "store" end
		if got then return got.data end
		if attempt < tries then task.wait(LOAD_WAIT) end
	end
	return nil, "busy"
end

-- Writes it back. `release`: let go of the lock too (leaving, shutting
-- down). Returns true, or false and "lost" (another server took it over: our
-- copy is the older one and is not written) or "store".
local function commit(storeName, key, data, release)
	local lost = false
	local cleaned = clean(data, key) or {}
	local reached = update(storeName, key, function(old)
		old = type(old) == "table" and old or { v = VERSION }
		if type(old.lock) == "table" and old.lock.job ~= JOB then
			lost = true
			return nil
		end
		old.v = VERSION
		old.data = cleaned
		old.savedAt = os.time()
		old.lock = (not release) and { job = JOB, at = os.time() } or nil
		return old
	end)
	if not reached then return false, "store" end
	if lost then return false, "lost" end
	return true
end

--=====================================================================
-- PLAYERS
--=====================================================================

local sessions = {}   -- [plr] = { data, loaded, held, savedAt, why, wiped }

local function playerKey(plr) return "p_" .. plr.UserId end

local function tell(plr, text)
	local log = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):FindFirstChild("ConsoleLog")
	if log and plr.Parent then log:FireClient(plr, text, true) end
end

local function loadPlayer(plr)
	local session = { data = {}, loaded = false, held = false }
	sessions[plr] = session
	if Config.Values.sv_save == false then
		session.loaded, session.why = true, "sv_save 0"
		SaveLoaded:Fire(plr)
		return
	end
	local data, why = open(PLAYER_STORE, playerKey(plr), true)
	if sessions[plr] ~= session then return end   -- left while loading
	if data then
		session.data, session.held = data, true
	else
		-- Played unsaved: never written, so the real save is not overwritten
		-- with an empty one.
		session.why = why
		warn(("[Save] %s's save could not be opened (%s) -- not saving them this session")
			:format(plr.Name, tostring(why)))
		tell(plr, "[save] your save could not be loaded -- progress this session will not be kept")
	end
	session.loaded = true
	SaveLoaded:Fire(plr)
end

local function savePlayer(plr, why, release)
	local session = sessions[plr]
	if not session or not session.loaded then return false end
	if not session.wiped then pcall(function() Saving:Fire(plr, why) end) end
	if not session.held then return false end
	local ok, err = commit(PLAYER_STORE, playerKey(plr), session.wiped and {} or session.data, release)
	if ok then
		session.savedAt = os.time()
	elseif err == "lost" then
		session.held = false
		warn(("[Save] %s's save was taken over by another server -- no longer saving it here"):format(plr.Name))
	end
	return ok
end

--=====================================================================
-- THE WORLD
--=====================================================================

local world = { data = nil, key = nil, held = false, why = nil, savedAt = nil, loaded = false, owner = nil }

-- WORLD OWNER (sv_save_world "host", the default): whose world this server
-- plays. A private server's owner, from the start; otherwise the session's
-- host (Registry.Host: ModMenuServer) -- a listed admin, or in Studio the
-- first player in -- and, with no host named a few seconds after the first
-- player arrives, that first player. Decided once: if they leave, the world
-- stays theirs (and keeps saving to them) until the server closes -- a new
-- host does not swap the world out from under everyone.
local function worldOwner()
	if game.PrivateServerOwnerId and game.PrivateServerOwnerId ~= 0 then
		return game.PrivateServerOwnerId
	end
	local first = Players:GetPlayers()[1]
	while not first do
		Players.PlayerAdded:Wait()
		first = Players:GetPlayers()[1]
	end
	local deadline = os.clock() + 5
	while os.clock() < deadline do
		local hostApi = Registry.Host
		local host = hostApi and hostApi.Get and hostApi.Get()
		if host then return host.UserId end
		task.wait(0.2)
	end
	local now = first.Parent and first or Players:GetPlayers()[1]
	return now and now.UserId or first.UserId
end

local function worldKey()
	local v = tostring(Config.Values.sv_save_world or "host")
	if v == "off" or v == "" then return nil end
	-- The hub and official matches are nobody's world: nothing of a player's
	-- own (the admins they made) comes in with them. A custom game is its
	-- host's.
	local role = require(script.Parent:WaitForChild("HubRole")).Get()
	if role == "hub" then return nil end
	if role == "match" then
		while not (Registry.Hub and Registry.Hub.Match()) do task.wait(0.5) end
		local match = Registry.Hub.Match()
		if match.kind ~= "custom" then return nil end
		if v == "host" and match.hid then
			world.owner = match.hid
			workspace:SetAttribute("GlacierWorldOwner", world.owner)
			return "host_" .. tostring(world.owner)
		end
	end
	if v == "host" then
		world.owner = worldOwner()
		workspace:SetAttribute("GlacierWorldOwner", world.owner)
		return "host_" .. tostring(world.owner)
	end
	if v == "auto" then
		if game.PrivateServerId ~= "" then return "ps_" .. game.PrivateServerId end
		return "place_" .. game.PlaceId
	end
	return "w_" .. v
end

local function loadWorld()
	local key = worldKey()
	world.key = key
	if Config.Values.sv_save == false or not key then
		world.data, world.why = {}, key and "sv_save 0" or "sv_save_world off"
	else
		local data, why = open(WORLD_STORE, key, false)
		if data then
			world.data, world.held = data, true
		else
			world.data, world.why = {}, why
			warn(("[Save] world '%s' %s -- playing it fresh and unsaved here"):format(key,
				why == "busy" and "is open on another server" or "could not be opened"))
		end
	end
	world.loaded = true
	SaveLoaded:Fire(nil)
end

local function saveWorld(why, release)
	if not world.loaded then return false end
	pcall(function() Saving:Fire(nil, why) end)
	if not world.held then return false end
	local ok, err = commit(WORLD_STORE, world.key, world.data, release)
	if ok then
		world.savedAt = os.time()
	elseif err == "lost" then
		world.held = false
		warn(("[Save] world '%s' was taken over by another server -- no longer saving it here"):format(world.key))
	end
	return ok
end

--=====================================================================
-- API (Registry.Save; Glacier.PlayerSave / WorldSave / ...)
--=====================================================================

local function sectionOf(data, name)
	if type(name) ~= "string" or name == "" then error("[Save] a section needs a name", 3) end
	local s = data[name]
	if type(s) ~= "table" then
		s = {}
		data[name] = s
	end
	return s
end

local API = {}

-- A player's section, or nil until their save is loaded.
function API.Player(plr, section)
	local session = sessions[plr]
	if not session or not session.loaded then return nil end
	return sectionOf(session.data, section)
end

function API.AwaitPlayer(plr, section, timeout)
	local deadline = os.clock() + (tonumber(timeout) or 30)
	while os.clock() < deadline do
		local s = API.Player(plr, section)
		if s then return s end
		if not plr.Parent then return nil end
		task.wait(0.1)
	end
	return nil
end

function API.PlayerLoaded(plr)
	local session = sessions[plr]
	return session ~= nil and session.loaded
end

-- Is this player's save being kept (loaded and ours)?
function API.PlayerSaving(plr)
	local session = sessions[plr]
	return session ~= nil and session.held
end

-- The world's section, or nil until the world is loaded.
function API.World(section)
	if not world.loaded then return nil end
	return sectionOf(world.data, section)
end

function API.AwaitWorld(section, timeout)
	local deadline = os.clock() + (tonumber(timeout) or 30)
	while os.clock() < deadline do
		local s = API.World(section)
		if s then return s end
		task.wait(0.1)
	end
	return nil
end

function API.WorldLoaded() return world.loaded end
-- Whose world this is (sv_save_world "host"): a UserId, or nil.
function API.WorldOwner() return world.owner end
function API.WorldSaving() return world.held end

-- Save now: one player, or (nil) everyone and the world.
function API.SaveNow(plr)
	if plr then return savePlayer(plr, "manual", false) end
	for p in pairs(sessions) do task.spawn(savePlayer, p, "manual", false) end
	return saveWorld("manual", false)
end

-- THEIR SAVE, FORGOTTEN: every section, now and for as long as they stay
-- (what is written to a section from here on is not kept). They have to leave
-- and come back to begin again. False and why when it could not be written:
-- it is tried again as they leave.
function API.WipePlayer(plr)
	local session = sessions[plr]
	if not session or not session.loaded then return false, "the save has not loaded yet" end
	if not session.held then return false, "the save is not being kept on this server: try on another" end
	session.wiped, session.data = true, {}
	if savePlayer(plr, "wipe", false) then return true end
	return false, "the save could not be reached: it is tried again when you leave"
end

-- A FRESH WORLD: every section of the world's save dropped but those named
-- in `keep` ({ admins = true }). Not written at once -- a system that keeps
-- state in memory (a pack's builds) clears its own first, and the next save
-- writes what is left (SaveNow to make it stick now).
function API.WipeWorld(keep)
	if not world.loaded then return false, "the world is not loaded yet" end
	keep = type(keep) == "table" and keep or {}
	for name in pairs(world.data) do
		if not keep[name] then world.data[name] = nil end
	end
	return true
end

-- SOMEBODY'S WHO IS NOT HERE (DataServer: a developer's), by UserId.
-- Which server has it open: its JobId, or nil for none that is running.
local function holder(record)
	local lock = type(record) == "table" and record.lock
	if type(lock) == "table" and lock.job ~= JOB and os.time() - (tonumber(lock.at) or 0) < LOCK_STALE then return lock.job end
	return nil
end

API.Job = JOB

-- Read, as it was last written: its data (a copy), the server that has it
-- open, when it was written. nil and why: "none" (they have never played),
-- "store".
function API.Peek(userId)
	local got = nil
	if not update(PLAYER_STORE, "p_" .. userId, function(old)
		got = type(old) == "table" and deepCopy(old) or false
		return nil
	end) then return nil, "store" end
	if not got then return nil, "none" end
	return type(got.data) == "table" and got.data or {}, holder(got), got.savedAt
end

-- The same, only to look (CareerServer: a friend's rank): never a write, and
-- never what the saves of those who are here may need ("busy").
function API.Read(userId)
	local store = storeFor(PLAYER_STORE)
	if not store then return (API.Peek(userId)) end
	local ok, spare = pcall(function() return DataStoreService:GetRequestBudgetForRequestType(Enum.DataStoreRequestType.GetAsync) end)
	if ok and spare < SPARE_READS then return nil, "busy" end
	local okGet, got = pcall(function() return (store:GetAsync("p_" .. userId)) end)
	if not okGet then return nil, "store" end
	if type(got) ~= "table" then return nil, "none" end
	return type(got.data) == "table" and got.data or {}
end

-- `fn(data)` on it and written, unless a server has it open, which would write
-- over that with its own. True; or false and why: "busy" and that server's
-- JobId, "none", "store". (fn may run again if the store asks for it to.)
function API.Edit(userId, fn)
	local why, job = nil, nil
	local reached = update(PLAYER_STORE, "p_" .. userId, function(old)
		why, job = nil, nil
		if type(old) ~= "table" then
			why = "none"
			return nil
		end
		job = holder(old)
		if job then
			why = "busy"
			return nil
		end
		old.data = type(old.data) == "table" and old.data or {}
		fn(old.data)
		old.data = clean(old.data, "p_" .. userId) or {}
		old.savedAt = os.time()
		return old
	end)
	if not reached then return false, "store" end
	return why == nil, why, job
end

function API.Status()
	return {
		mode = (Config.Values.sv_save == false and "off") or (memoryMode and "memory") or "datastore",
		worldKey = world.key, worldHeld = world.held, worldWhy = world.why, worldSavedAt = world.savedAt,
		worldOwner = world.owner,
	}
end

Registry.Save = API

--=====================================================================
-- WIRING
--=====================================================================

Players.PlayerAdded:Connect(function(plr) task.spawn(loadPlayer, plr) end)
for _, plr in ipairs(Players:GetPlayers()) do task.spawn(loadPlayer, plr) end

Players.PlayerRemoving:Connect(function(plr)
	savePlayer(plr, "leave", true)
	sessions[plr] = nil
end)

task.spawn(loadWorld)

-- Autosave: players a little apart, then the world.
task.spawn(function()
	while true do
		task.wait(math.max(tonumber(Config.Values.sv_save_interval) or 180, 20))
		for plr in pairs(sessions) do
			if plr.Parent then
				savePlayer(plr, "auto", false)
				task.wait(0.5)
			end
		end
		saveWorld("auto", false)
	end
end)

-- Shutdown: everyone and the world, released, together -- within Roblox's 30 s.
game:BindToClose(function()
	local pending = 0
	local function run(fn, ...)
		pending += 1
		local args = table.pack(...)
		task.spawn(function()
			pcall(fn, table.unpack(args, 1, args.n))
			pending -= 1
		end)
	end
	for plr in pairs(sessions) do run(savePlayer, plr, "shutdown", true) end
	run(saveWorld, "shutdown", true)
	local deadline = os.clock() + (RunService:IsStudio() and 5 or 25)
	while pending > 0 and os.clock() < deadline do task.wait(0.1) end
end)

--=====================================================================
-- ENGINE SETTINGS: each player's client cvars and key binds
--=====================================================================
-- The client sends what it has changed (Player/SettingsSave) once its saved
-- settings have been put back; the server keeps it in section "settings" and
-- sends it again on the next join. Only CLIENT cvars, never a cheat one, and
-- bounded: a client can only ever write its own save, but not without limit.

local SettingsSync = ReplicatedStorage:WaitForChild("GlacierRemotes"):FindFirstChild("SettingsSync")
if not SettingsSync then
	SettingsSync = Instance.new("RemoteEvent")
	SettingsSync.Name = "SettingsSync"
	SettingsSync.Parent = ReplicatedStorage:WaitForChild("GlacierRemotes")
end

local MAX_CVARS, MAX_BINDS, MAX_STRING = 600, 400, 200
local lastSettings = {}

local function boundedStrings(t, max)
	if type(t) ~= "table" then return {} end
	local out, n = {}, 0
	for k, v in pairs(t) do
		if type(k) == "string" and #k <= 64 and type(v) == "string" and #v <= MAX_STRING then
			n += 1
			if n > max then break end
			out[k] = v
		end
	end
	return out
end

local function cleanSettings(packet)
	if type(packet) ~= "table" then return nil end
	local cvars, n = {}, 0
	if type(packet.cvars) == "table" then
		for key, value in pairs(packet.cvars) do
			local flag = Config.Flags[key]
			if type(key) == "string" and flag
				and bit32.band(flag, F.REPLICATED) == 0 and bit32.band(flag, F.CHEAT) == 0 then
				local vt = type(value)
				local okValue = vt == "number" or vt == "boolean"
					or (vt == "string" and #value <= MAX_STRING)
					or (vt == "table" and value[1] == "c3" and type(value[2]) == "number"
						and type(value[3]) == "number" and type(value[4]) == "number")
				if okValue then
					n += 1
					if n > MAX_CVARS then break end
					cvars[key] = value
				end
			end
		end
	end
	local binds = {}
	if type(packet.binds) == "table" then
		binds.player = boundedStrings(packet.binds.player, MAX_BINDS)
		binds.vehicle = boundedStrings(packet.binds.vehicle, MAX_BINDS)
	end
	return { cvars = cvars, binds = binds }
end

-- The client asks for its settings when it is ready for them ("get"), and
-- sends them when they change ("put").
SettingsSync.OnServerEvent:Connect(function(plr, verb, packet)
	if verb == "get" then
		task.spawn(function()
			local s = API.AwaitPlayer(plr, "settings", 60)
			-- Where they are kept, so the settings menu can say whether a
			-- change will still be there next time.
			local store = API.Status().mode
			if s and plr.Parent then
				SettingsSync:FireClient(plr, "settings", { cvars = s.cvars or {}, binds = s.binds, store = store })
			elseif plr.Parent then
				SettingsSync:FireClient(plr, "settings", { cvars = {}, store = store })
			end
		end)
	elseif verb == "put" then
		local now = os.clock()
		if lastSettings[plr] and now - lastSettings[plr] < 1 then return end
		lastSettings[plr] = now
		local s = API.Player(plr, "settings")
		local cleaned = s and cleanSettings(packet)
		if cleaned then
			s.cvars = cleaned.cvars
			if next(cleaned.binds) then s.binds = cleaned.binds end
		end
	end
end)
Players.PlayerRemoving:Connect(function(plr) lastSettings[plr] = nil end)

--=====================================================================
-- CONSOLE
--=====================================================================

local function ago(t)
	if not t then return "never" end
	return ("%ds ago"):format(os.time() - t)
end

Config.Command("save_status", {
	args = {},
	flag = F.REPLICATED,
	help = "what is saved: the store, the world, and your own save",
	run = function(ctx)
		local st = API.Status()
		local owner = ""
		if st.worldOwner then
			local ok, name = pcall(Players.GetNameFromUserIdAsync, Players, st.worldOwner)
			owner = (" (%s's)"):format(ok and name or tostring(st.worldOwner))
		end
		local lines = {
			("store %s   world %s%s: %s%s, saved %s"):format(st.mode, tostring(st.worldKey or "-"), owner,
				st.worldHeld and "kept here" or "not kept",
				st.worldWhy and (" (" .. tostring(st.worldWhy) .. ")") or "", ago(st.worldSavedAt)),
		}
		local plr = ctx and ctx.player
		local session = plr and sessions[plr]
		if session then
			local names = {}
			for name in pairs(session.data) do table.insert(names, name) end
			table.sort(names)
			table.insert(lines, ("you: %s%s, saved %s, sections %s"):format(
				session.held and "kept" or "not kept",
				session.why and (" (" .. tostring(session.why) .. ")") or "",
				ago(session.savedAt), #names > 0 and table.concat(names, ", ") or "none"))
		end
		if ctx and ctx.reply then ctx.reply(table.concat(lines, "\n")) end
		return true
	end,
})

Config.Command("save_now", {
	args = {},
	flag = F.REPLICATED,
	help = "save every player and the world now",
	run = function(ctx)
		task.spawn(API.SaveNow)
		if ctx and ctx.reply then ctx.reply("[save] saving everything") end
		return true
	end,
})

Config.Command("save_wipe_me", {
	args = {},
	flag = F.REPLICATED + F.CHEAT,
	help = "forget your own save (settings and every pack's) -- from now on, and when you leave",
	run = function(ctx)
		local plr = ctx and ctx.player
		local session = plr and sessions[plr]
		if not session then return false, "no save open for you" end
		local ok, why = API.WipePlayer(plr)
		if not ok then return false, why end
		if ctx.reply then ctx.reply("[save] your save is wiped; rejoin to start clean") end
		return true
	end,
})
