-- Script: HubServer
-- Parent: Glacier1
--
-- THE HUB (docs/HUB.md): public servers are the main menu; every game is
-- played on a server of its own that this script makes, lists, finds and
-- sends players to. HubRole says which of the two this server is.
--
--   ON THE HUB      "find": the fullest official server with room for what
--                   they asked for -- or, with none, a new one. "create": a
--                   custom game of theirs. "list" / "join": the browser.
--   ON A MATCH      it reads what it was made for, installs the packs, loads
--                   the map and starts the mode, then says how it is doing
--                   every so often for as long as it runs.
--   IN STUDIO       there are no other servers: whatever is picked is played
--                   right here, and leaving it comes back to the menu.
--
-- HOW A SERVER IS MADE: a reserved server is an id we make up. The first
-- teleport to it starts it, later ones join it, and it finds its own id in
-- game.PrivateServerId -- under which its setup is waiting. A client is
-- never told an id: the browser's rows carry tickets that only this server
-- can read.
--
-- KEPT IN MEMORY STORES (short-lived, shared by every server of the game):
--   GlacierHubSetups     [id] = what that server is to play
--   GlacierHub_<list>    a sorted map a list: "mp_TeamDeathmatch", ... for
--                        official servers, "mp_custom" / "zm_custom" for
--                        players' own -- entries as HubLogic describes, the
--                        fullest with room first
--   GlacierHubLocks      one hub at a time makes a server for a list
--   GlacierHubWho        [user id] = the match they are in, so a friend can
--                        see it and come in too (WITH A FRIEND, below)
--
-- For game modes: Glacier.Match() says what is being played (nil: not one of
-- the hub's matches), Glacier.MatchStatus({ text, late, shut }) puts it in
-- the browser, Glacier.MatchMaps() is what the mode can move on to.

local HttpService        = game:GetService("HttpService")
local MemoryStoreService = game:GetService("MemoryStoreService")
local Players            = game:GetService("Players")
local ReplicatedStorage  = game:GetService("ReplicatedStorage")
local RunService         = game:GetService("RunService")
local TeleportService    = game:GetService("TeleportService")

local Modules  = ReplicatedStorage:WaitForChild("GlacierModules")
local Config   = require(Modules:WaitForChild("Config"))
local HubLogic = require(Modules:WaitForChild("HubLogic"))
local Friends  = require(Modules:WaitForChild("Friends"))
local OnlyFor  = require(Modules:WaitForChild("OnlyFor"))
local G        = require(ReplicatedStorage:WaitForChild("Glacier"))
local Registry = require(script.Parent:WaitForChild("Registry"))
local HubRole  = require(script.Parent:WaitForChild("HubRole"))
local HubCatalog = require(script.Parent:WaitForChild("HubCatalog"))

local ROLE    = HubRole.Get()
local OFFERED = HubRole.On()                 -- whether this place has the hub at all
local HERE    = RunService:IsStudio()        -- games are played in this server

local SETUP_LIFE = 2 * 60 * 60   -- seconds a setup waits; its server renews it
local LIST_FOR   = 10            -- seconds the browser's list is good for
local LOCK_FOR   = 8
local TRIES      = 4

local remote = G.EnsureRemote("GlacierHub", "RemoteEvent")

local match = nil        -- what this server plays: the setup, and `began`, `madeIt`
local status = {}        -- the mode's word: text, late, shut
local ready = false      -- the match is up
local cvars = {}         -- in Studio: what was set for a match, as it was

--=====================================================================
-- MEMORY STORES
--=====================================================================

local function attempt(what, fn)
	local why = nil
	for try = 1, TRIES do
		local ok, a = pcall(fn)
		if ok then return true, a end
		why = a
		if try < TRIES then task.wait(try * 0.7) end
	end
	warn(("[Hub] %s: %s"):format(what, tostring(why)))
	return false, why
end

local function setups() return MemoryStoreService:GetHashMap("GlacierHubSetups") end
local function locks() return MemoryStoreService:GetHashMap("GlacierHubLocks") end
local function whoIsWhere() return MemoryStoreService:GetHashMap("GlacierHubWho") end
local function listOf(name) return MemoryStoreService:GetSortedMap("GlacierHub_" .. name) end

local function listName(setup)
	return setup.game .. "_" .. (setup.kind == "custom" and "custom" or setup.mode)
end

local function readList(name)
	local ok, items = attempt("reading " .. name, function()
		return listOf(name):GetRangeAsync(Enum.SortDirection.Descending, HubLogic.LIST)
	end)
	local out = {}
	for _, item in ipairs(ok and items or {}) do
		table.insert(out, { key = item.key, value = item.value, list = name })
	end
	return out, ok
end

-- Seats for these players on that server: its entry, or nil and why.
local function hold(list, id, ids)
	local entry, why = nil, "gone"
	local ok = attempt("keeping a seat", function()
		entry, why = nil, "gone"
		listOf(list):UpdateAsync(id, function(old)
			local now = os.time()
			entry, why = HubLogic.Hold(old, ids, now)
			if not entry then return nil end
			return entry, HubLogic.SortKey(entry, now)
		end, HubLogic.LIFE)
	end)
	if not ok then return nil, "store" end
	return entry, why
end

--=====================================================================
-- SENDING PLAYERS
--=====================================================================

local function say(plr, op, ...)
	if plr.Parent == Players then remote:FireClient(plr, op, ...) end
end

local failed = {}   -- [plr] = tries that came back

local function send(list, id, data)
	local options = Instance.new("TeleportOptions")
	if id then
		options.ReservedServerId = id
	else
		options.ForcePublicServer = true
	end
	options:SetTeleportData(data)
	for _, p in ipairs(list) do failed[p] = nil end
	local ok, why = attempt("a teleport", function()
		return TeleportService:TeleportAsync(game.PlaceId, list, options)
	end)
	return ok, why
end

TeleportService.TeleportInitFailed:Connect(function(plr, result, message, placeId, options)
	failed[plr] = (failed[plr] or 0) + 1
	if failed[plr] > 4 or plr.Parent ~= Players then
		say(plr, "going", nil)
		say(plr, "notice", "Could not get you there: " .. tostring(message), true)
		return
	end
	task.wait(result == Enum.TeleportResult.Flooded and 15 or 1.5)
	if plr.Parent ~= Players then return end
	pcall(TeleportService.TeleportAsync, TeleportService, placeId, { plr }, options)
end)

-- Home: to a public server, which is the hub.
local function sendHome(list, why)
	if #list == 0 then return end
	local page = match and match.game or nil
	for _, p in ipairs(list) do say(p, "going", "BACK TO THE MAIN MENU") end
	local ok = send(list, nil, { glacierPage = page, glacierNotice = why })
	if not ok then
		for _, p in ipairs(list) do
			say(p, "going", nil)
			say(p, "notice", "Could not get back to the main menu -- try again in a moment", true)
		end
	end
end

--=====================================================================
-- WHAT THE MENU IS TOLD
--=====================================================================

-- The match as anyone may see it.
local function publicMatch()
	if not match then return nil end
	return {
		kind = match.kind, game = match.game, mode = match.mode, label = match.label,
		host = match.host, map = Config.Values.mp_map, x = match.x, packs = match.packs, ready = ready,
	}
end

local function publishMatch()
	local pub = publicMatch()
	ReplicatedStorage:SetAttribute("GlacierMatch", pub and HttpService:JSONEncode(pub) or nil)
end

local function sendState(plr)
	say(plr, "state", {
		role = ROLE, offered = OFFERED, here = HERE, match = publicMatch(),
		max = Players.MaxPlayers, catalog = HubCatalog.For(plr),
	})
end

local function sendStates()
	for _, p in ipairs(Players:GetPlayers()) do task.spawn(sendState, p) end
end

--=====================================================================
-- PLAYING A MATCH ON THIS SERVER
--=====================================================================

local function waitForEngine()
	local deadline = os.clock() + 25
	while os.clock() < deadline and not (Registry.Lifecycle and Registry.StartGamemode and Registry.Packs and Registry.Packs.Ready) do
		task.wait(0.1)
	end
	return Registry.StartGamemode ~= nil and Registry.Packs ~= nil
end

local function setCvar(key, value)
	if Config.Get(key) == nil then return end
	if cvars[key] == nil then cvars[key] = Config.Get(key) end
	Config.Set(key, value, true)
end

local function putBack()
	for key, was in pairs(cvars) do Config.Set(key, was, true) end
	cvars = {}
end

-- Everything `setup` asks for, up and running. True, or false and why.
local function play(setup)
	local catalog = HubCatalog.Read()
	local game_ = catalog[setup.game]
	local mode = game_ and HubLogic.Find(game_.modes, setup.mode)
	if not mode then return false, ("there is no mode called %s here"):format(tostring(setup.mode)) end
	setup.label = mode.label

	-- The packs a player added first, so what the game's own does with guns
	-- and maps finds them there.
	local wanted = {}
	for _, name in ipairs(setup.packs or {}) do table.insert(wanted, name) end
	table.insert(wanted, mode.pack)
	for _, name in ipairs(wanted) do
		local ok, why = Registry.Packs.Install(name)
		if not ok then
			if name == mode.pack then return false, why end
			warn("[Hub] " .. tostring(why))
		end
	end

	if Registry.StopGamemode then Registry.StopGamemode() end
	for key, value in pairs(setup.rules or {}) do setCvar(key, value) end
	setCvar("mp_respawn_on_mapchange", false)

	local maps = ReplicatedStorage:FindFirstChild("Maps")
	local template = maps and maps:FindFirstChild(setup.map)
	-- A map for some players only loads with one of them here.
	local deadline = os.clock() + 40
	while template and not OnlyFor.AnyoneHere(template) and os.clock() < deadline do task.wait(0.5) end
	local ok, why = G.LoadMap(setup.map)
	if not ok then return false, ("%s did not load: %s"):format(tostring(setup.map), tostring(why)) end
	ok, why = Registry.StartGamemode(setup.mode)
	if not ok then return false, ("%s did not start: %s"):format(mode.label, tostring(why)) end
	return true
end

-- In Studio: this server becomes that match, and later the menu again.
local function playHere(setup)
	if not waitForEngine() then return false, "The engine is still starting" end
	match, ready, status = setup, false, {}
	setup.began, setup.madeIt = os.clock(), true
	for _, p in ipairs(Players:GetPlayers()) do pcall(G.Unload, p) end
	publishMatch()
	local ok, why = play(setup)
	ready = ok
	if not ok then
		match = nil
		putBack()
	end
	publishMatch()
	sendStates()
	return ok, why
end

local function leaveHere()
	if not match then return end
	match, ready, status = nil, false, {}
	if Registry.StopGamemode then Registry.StopGamemode() end
	putBack()
	for _, p in ipairs(Players:GetPlayers()) do pcall(G.Unload, p) end
	publishMatch()
	local start = Config.Get("mp_startmap")
	if type(start) == "string" and start ~= "" then pcall(G.LoadMap, start) end
	if Registry.StartGamemode then Registry.StartGamemode(Config.Defaults.mp_gamemode) end
	sendStates()
end

--=====================================================================
-- A MATCH SERVER
--=====================================================================

local beatQueued = false
local closing = false   -- the server is going: nothing lists it again

local function beat()
	if ROLE ~= "match" or closing or not (match and match.game) then return end
	local host = Registry.Host and Registry.Host.Get()
	if host and match.kind == "custom" then match.host, match.hid = host.DisplayName, host.UserId end
	local here, list = {}, Players:GetPlayers()
	for _, p in ipairs(list) do here[p.UserId] = true end
	local map = Config.Values.mp_map
	local fresh = {
		kind = match.kind, game = match.game, mode = match.mode, map = map ~= "" and map or match.map,
		n = #list, x = match.x, v = game.PlaceVersion, text = status.text, late = status.late or nil,
		shut = status.shut or nil, host = match.host, hid = match.hid, join = match.join, packs = match.packs,
	}
	attempt("the match's listing", function()
		listOf(listName(match)):UpdateAsync(game.PrivateServerId, function(old)
			local now = os.time()
			if closing then return nil end
			local entry = HubLogic.Beat(old, fresh, here, now)
			return entry, HubLogic.SortKey(entry, now)
		end, HubLogic.LIFE)
	end)
end

-- Soon, and once however many ask: someone came, a round ended.
local function beatSoon()
	if beatQueued or ROLE ~= "match" then return end
	beatQueued = true
	task.delay(2, function()
		beatQueued = false
		beat()
	end)
end

-- WHO IS IN IT, for their friends: said as they come, again now and then, and
-- taken back as they go -- unless they are already somewhere else.
local WHO_LIFE, WHO_EVERY = 300, 120
local whoWarned = false

local function sayWho(plr, gone)
	if ROLE ~= "match" or not (match and match.game) or plr.UserId <= 0 then return end
	local at = { list = listName(match), id = game.PrivateServerId }
	local ok, why = pcall(function()
		if gone then
			whoIsWhere():UpdateAsync(tostring(plr.UserId), function(old)
				return type(old) == "table" and old.id == at.id and {} or nil
			end, 1)
		else
			whoIsWhere():SetAsync(tostring(plr.UserId), at, WHO_LIFE)
		end
	end)
	if not ok and not whoWarned then
		whoWarned = true
		warn("[Hub] friends cannot see who is here: " .. tostring(why))
	end
end

local function sayEveryone()
	while not closing do
		for _, p in ipairs(Players:GetPlayers()) do task.spawn(sayWho, p) end
		task.wait(WHO_EVERY + math.random() * 10)
	end
end

local function giveUp(why)
	warn("[Hub] this match cannot be played: " .. tostring(why))
	status.shut = true
	beat()
	local function home(p) task.spawn(sendHome, { p }, "That game could not be started: " .. tostring(why)) end
	for _, p in ipairs(Players:GetPlayers()) do home(p) end
	Players.PlayerAdded:Connect(home)
end

local function runMatch()
	local id = game.PrivateServerId
	local setup = nil
	for _ = 1, 8 do
		local ok, value = attempt("reading what to play", function() return setups():GetAsync(id) end)
		if ok and type(value) == "table" then
			setup = value
			break
		end
		task.wait(2)
	end
	if not setup then
		match = { kind = "official", game = nil }
		return giveUp("it is over")
	end
	setup.began = os.clock()
	match = setup
	publishMatch()
	if Registry.Host then Registry.Host.Pick() end
	Players.PlayerAdded:Connect(function(p)
		if p.UserId == setup.hid then setup.madeIt = true end
		if Registry.Host and setup.kind == "custom" then Registry.Host.Pick() end
		beatSoon()
		sayWho(p)
	end)
	Players.PlayerRemoving:Connect(function(p) sayWho(p, true) end)
	task.spawn(sayEveryone)
	for _, p in ipairs(Players:GetPlayers()) do
		if p.UserId == setup.hid then setup.madeIt = true end
	end
	-- The host never came: someone else hosts.
	task.delay(50, function()
		if Registry.Host and not Registry.Host.Get() then Registry.Host.Pick() end
	end)
	Players.PlayerRemoving:Connect(beatSoon)
	Config.OnChange("mp_map", function()
		publishMatch()
		beatSoon()
	end)
	beat()

	if not waitForEngine() then return giveUp("the engine did not start") end
	local ok, why = play(setup)
	if not ok then return giveUp(why) end
	ready = true
	publishMatch()
	sendStates()
	print(("[Hub] %s match: %s on %s"):format(setup.kind, tostring(setup.label), tostring(setup.map)))

	game:BindToClose(function()
		closing = true
		pcall(function() listOf(listName(match)):RemoveAsync(id) end)
		pcall(function() setups():RemoveAsync(id) end)
	end)
	local renew = os.clock()
	while true do
		beat()
		if os.clock() - renew > SETUP_LIFE / 4 then
			renew = os.clock()
			local keep = {}
			for k, v in pairs(setup) do keep[k] = v end
			keep.began, keep.madeIt = nil, nil
			attempt("renewing the setup", function() setups():SetAsync(id, keep, SETUP_LIFE) end)
		end
		task.wait(HubLogic.BEAT + math.random() * 4)
	end
end

--=====================================================================
-- FINDING AND MAKING SERVERS (the hub)
--=====================================================================

local asking = {}   -- [plr] = a token: what they are looking for now

local function newServer(setup, holdFor)
	local id = HttpService:GenerateGUID(false)
	local ok = attempt("a new server's setup", function() setups():SetAsync(id, setup, SETUP_LIFE) end)
	if not ok then return nil end
	-- Listed before it is even up, with a seat for whoever asked: those
	-- looking in the same moment find it instead of making more.
	attempt("listing a new server", function()
		local now = os.time()
		local entry = HubLogic.Hold({
			kind = setup.kind, game = setup.game, mode = setup.mode, map = setup.map, n = 0, x = setup.x,
			v = game.PlaceVersion, text = "STARTING", host = setup.host, hid = setup.hid, join = setup.join,
			packs = setup.packs, at = now,
		}, holdFor, now)
		listOf(listName(setup)):SetAsync(id, entry, HubLogic.LIFE, HubLogic.SortKey(entry, now))
	end)
	return id
end

local function travel(plr, token, id, setup)
	if asking[plr] ~= token then return end
	say(plr, "going", setup.text or "JOINING", setup.map, setup.mode)
	local ok, why = send({ plr }, id, { glacierGame = setup.game })
	if not ok and asking[plr] == token then
		asking[plr] = nil
		say(plr, "going", nil)
		say(plr, "notice", "Could not get you there: " .. tostring(why), true)
	end
end

local function official(catalog, gameId, modeName)
	local out = {}
	for _, mode in ipairs(catalog[gameId] and catalog[gameId].modes or {}) do
		if mode.official and (modeName == nil or mode.name == modeName) then
			if #HubLogic.MapsFor(mode.name, HubCatalog.OfficialMaps(catalog, gameId)) > 0 then table.insert(out, mode) end
		end
	end
	return out
end

local function setupFor(mode, gameId, catalog, pool, plr)
	local names = HubLogic.MapsFor(mode.name, HubCatalog.OfficialMaps(catalog, gameId), pool)
	return {
		kind = "official", game = gameId, mode = mode.name, x = math.min(mode.max, Players.MaxPlayers),
		map = HubLogic.NextMap(names, nil, math.random()),
	}
end

-- FIND A GAME: the fullest official server with a seat; none, a new one.
local function find(plr, token, gameId, modeName, rawPool)
	local catalog = HubCatalog.Read()
	local modes = official(catalog, gameId, modeName)
	if #modes == 0 then return "There is nothing to play there yet: no map suits it" end
	local pool = HubLogic.CleanPool(rawPool, HubCatalog.OfficialMaps(catalog, gameId))
	if HERE then
		local setup = setupFor(modes[1], gameId, catalog, pool)
		say(plr, "going", "STARTING HERE (STUDIO)", setup.map, setup.mode)
		local ok, why = playHere(setup)
		say(plr, "going", nil)
		return not ok and why or nil
	end

	local want = { version = game.PlaceVersion, maps = pool, seats = 1 }
	for round = 1, 4 do
		if asking[plr] ~= token then return end
		local found, reached = {}, false
		for _, mode in ipairs(modes) do
			local items, ok = readList(gameId .. "_" .. mode.name)
			reached = reached or ok
			for _, item in ipairs(items) do table.insert(found, item) end
		end
		if not reached then return "The server list cannot be reached -- try again in a moment" end
		for i, item in ipairs(HubLogic.Pick(found, want, os.time())) do
			if i > 5 or asking[plr] ~= token then break end
			local entry = hold(item.list, item.key, { plr.UserId })
			if entry then
				travel(plr, token, item.key, { text = "JOINING", game = gameId, map = entry.map, mode = entry.mode })
				return
			end
		end

		-- None: make one, unless another hub is doing just that -- then look
		-- again in a moment, for the one it made.
		local mode = modes[1]
		local list, mine = gameId .. "_" .. mode.name, false
		pcall(function()
			locks():UpdateAsync(list, function(old)
				local now = os.time()
				mine = not (type(old) == "table" and (tonumber(old.till) or 0) > now)
				return mine and { till = now + LOCK_FOR } or nil
			end, LOCK_FOR * 2)
		end)
		if mine or round == 4 then
			if asking[plr] ~= token then return end
			say(plr, "going", "STARTING A SERVER")
			local setup = setupFor(mode, gameId, catalog, pool)
			local id = newServer(setup, { plr.UserId })
			pcall(function() locks():RemoveAsync(list) end)
			if not id then return "A server could not be made -- try again in a moment" end
			setup.text = "STARTING A SERVER"
			travel(plr, token, id, setup)
			return
		end
		task.wait(1 + math.random())
	end
end

-- A CUSTOM GAME of theirs.
local function create(plr, token, raw)
	local catalog = HubCatalog.For(plr)
	local setup, why = HubLogic.CleanCustom(raw, catalog)
	if not setup then return why end
	setup.host, setup.hid = plr.DisplayName, plr.UserId
	setup.x = math.min(setup.x, Players.MaxPlayers)
	if HERE then
		say(plr, "going", "STARTING HERE (STUDIO)", setup.map, setup.mode)
		local ok, whyNot = playHere(setup)
		say(plr, "going", nil)
		return not ok and whyNot or nil
	end
	say(plr, "going", "STARTING YOUR GAME", setup.map, setup.mode)
	local id = newServer(setup, { plr.UserId })
	if not id then return "A server could not be made -- try again in a moment" end
	setup.text = "STARTING YOUR GAME"
	travel(plr, token, id, setup)
end

--=====================================================================
-- THE BROWSER
--=====================================================================

local tickets, ticketOf, nextTicket = {}, {}, 0   -- [ticket] = { list, id }, [id] = ticket
local lists = {}   -- [game] = { at, items }

local function ticketFor(item)
	local t = ticketOf[item.key]
	if not t then
		nextTicket += 1
		t = tostring(nextTicket)
		ticketOf[item.key] = t
		tickets[t] = { list = item.list, id = item.key }
	end
	return t
end

-- Every server of a game: read once for everyone looking at it.
local function browse(gameId)
	local have = lists[gameId]
	if have and (have.reading or os.clock() - have.at < LIST_FOR) then
		while have.reading do task.wait(0.1) end
		return have.items
	end
	have = { at = os.clock(), reading = true, items = {} }
	lists[gameId] = have
	local catalog = HubCatalog.Read()
	local names = { gameId .. "_custom" }
	for _, mode in ipairs(official(catalog, gameId)) do table.insert(names, gameId .. "_" .. mode.name) end
	local left = #names
	for _, name in ipairs(names) do
		task.spawn(function()
			local ok, items = pcall(readList, name)
			for _, item in ipairs(ok and items or {}) do table.insert(have.items, item) end
			left -= 1
		end)
	end
	local deadline = os.clock() + 8
	while left > 0 and os.clock() < deadline do task.wait(0.1) end
	have.reading = nil
	return have.items
end

local function rowsFor(plr, gameId)
	local now, rows = os.time(), {}
	for _, item in ipairs(browse(gameId)) do
		if HubLogic.Listed(item.value, game.PlaceVersion, now) then
			table.insert(rows, HubLogic.Row(ticketFor(item), item.value, now))
		end
	end
	table.sort(rows, function(a, b)
		if (a.full or false) ~= (b.full or false) then return not a.full end
		if a.n ~= b.n then return a.n > b.n end
		return a.id < b.id
	end)
	while #rows > 60 do table.remove(rows) end
	return rows
end

local function join(plr, token, ticket)
	local t = tickets[tostring(ticket)]
	if not t then return "That game is over" end
	local ok, entry = attempt("a server's listing", function() return listOf(t.list):GetAsync(t.id) end)
	if not ok then return "The server list cannot be reached -- try again in a moment" end
	local may, why = HubLogic.MayJoin(entry, plr.UserId, function()
		local okF, friends = pcall(function() return plr:IsFriendsWithAsync(entry.hid) end)
		return okF and friends == true
	end)
	if not may then return why end
	local held, whyNot = hold(t.list, t.id, { plr.UserId })
	if not held then
		return whyNot == "full" and "That game is full" or "That game is over"
	end
	travel(plr, token, t.id, { text = "JOINING", game = held.game, map = held.map, mode = held.mode })
end

--=====================================================================
-- WITH A FRIEND
--=====================================================================
-- The match a friend is in (GlacierHubWho, the server's listing), and into it.
-- Only ever told of, or let in to, a friend's.

local WHERE_FOR = 10       -- seconds an answer is good for
local whereIs, asked = {}, 0         -- [user id] = { at, list, id, entry }

local function isFriend(plr, id)
	if Registry.Friends and Registry.Friends.Is(plr, id) then return true end
	local ok, yes = pcall(function() return plr:IsFriendsWithAsync(id) end)
	return ok and yes == true
end

local function whereabouts(id)
	local have = whereIs[id]
	if have and os.clock() - have.at < WHERE_FOR then return have.entry and have or nil end
	asked += 1
	if asked % 400 == 0 then table.clear(whereIs) end
	have = { at = os.clock() }
	local ok, at = pcall(function() return whoIsWhere():GetAsync(tostring(id)) end)
	if ok and type(at) == "table" and at.id and at.list then
		local okE, entry = pcall(function() return listOf(at.list):GetAsync(at.id) end)
		if okE and HubLogic.Live(entry, game.PlaceVersion, os.time()) then have.list, have.id, have.entry = at.list, at.id, entry end
	end
	whereIs[id] = have
	return have.entry and have or nil
end

local function mayFollow(plr, at)
	return HubLogic.MayJoin(at.entry, plr.UserId, function() return isFriend(plr, at.entry.hid) end)
end

local function sayWhere(plr, raw)
	local ids = Friends.Ids(raw, 25)
	local out, left = {}, #ids
	for _, id in ipairs(ids) do
		task.spawn(function()
			local ok, why = pcall(function()
				local at = isFriend(plr, id) and whereabouts(id)
				if not at then return end
				local e, catalog = at.entry, HubCatalog.Read()
				local g = catalog[e.game] or { modes = {}, maps = {} }
				local mode, map = HubLogic.Find(g.modes, e.mode), HubLogic.Find(g.maps, e.map)
				local may, whyNot = mayFollow(plr, at)
				local full = HubLogic.Free(e, os.time()) <= 0
				table.insert(out, {
					id = id, game = e.game, mode = e.mode, map = e.map, kind = e.kind, n = e.n, x = e.x,
					text = string.upper((mode and mode.label or tostring(e.mode)) .. "  /  " .. (map and map.label or tostring(e.map))),
					same = at.id == game.PrivateServerId or nil, may = may and not full or nil, why = full and "That game is full." or whyNot,
				})
			end)
			if not ok then warn("[Hub] where a friend is: " .. tostring(why)) end
			left -= 1
		end)
	end
	local deadline = os.clock() + 6
	while left > 0 and os.clock() < deadline do task.wait(0.05) end
	say(plr, "friends", out)
end

local function with(plr, token, id)
	if not isFriend(plr, id) then return "They are not on your friends list" end
	whereIs[id] = nil
	local at = whereabouts(id)
	if not at then return "They are not in a match any more" end
	if at.id == game.PrivateServerId and ROLE == "match" then return "They are right here" end
	local may, why = mayFollow(plr, at)
	if not may then return why end
	local held, whyNot = hold(at.list, at.id, { plr.UserId })
	if not held then return whyNot == "full" and "That game is full" or "That game is over" end
	travel(plr, token, at.id, { text = "JOINING", game = held.game, map = held.map, mode = held.mode })
end

--=====================================================================
-- WHAT PLAYERS ASK
--=====================================================================

local lastWhere = {}

local lastAsk = {}
local lastState = {}

-- One thing at a time each: a new one replaces what they were looking for.
local function start(plr, fn, ...)
	local token = {}
	asking[plr] = token
	local args = table.pack(...)
	task.spawn(function()
		local ok, why = pcall(fn, plr, token, table.unpack(args, 1, args.n))
		if not ok then warn("[Hub] " .. tostring(why)) end
		if asking[plr] ~= token or why == nil then return end
		asking[plr] = nil
		say(plr, "going", nil)
		say(plr, "notice", ok and tostring(why) or "Something went wrong -- try again", true)
	end)
end

remote.OnServerEvent:Connect(function(plr, op, a, b, c)
	local now = os.clock()
	if op == "state" then
		if lastState[plr] and now - lastState[plr] < 1 then return end
		lastState[plr] = now
		sendState(plr)
		return
	end
	if op == "cancel" then
		if asking[plr] then
			asking[plr] = nil
			say(plr, "going", nil)
		end
		return
	end
	if op == "friends" then
		if HERE or not OFFERED or lastWhere[plr] and now - lastWhere[plr] < 5 then return end
		lastWhere[plr] = now
		task.spawn(sayWhere, plr, a)
		return
	end
	if lastAsk[plr] and now - lastAsk[plr] < 0.4 then return end
	lastAsk[plr] = now

	if op == "leave" then
		if HERE then return leaveHere() end
		if ROLE == "match" then sendHome({ plr }) end
		return
	end
	-- In with a friend: from a match too, which it takes them out of.
	if op == "with" and OFFERED and not HERE and Friends.Ids({ a })[1] then
		start(plr, with, a)
		return
	end
	-- From here on: the hub, or somewhere it can be reached from. A match
	-- is left first.
	if not OFFERED or ROLE == "match" or (HERE and match) then return end
	local gameId = a == "zm" and "zm" or "mp"
	if op == "find" then
		start(plr, find, gameId, type(b) == "string" and b or nil, c)
	elseif op == "create" then
		start(plr, create, a)
	elseif op == "join" and not HERE then
		start(plr, join, a)
	elseif op == "list" then
		task.spawn(function()
			local rows = {}
			if not HERE then rows = rowsFor(plr, gameId) end
			say(plr, "list", gameId, rows)
		end)
	end
end)

Players.PlayerRemoving:Connect(function(plr)
	asking[plr], lastAsk[plr], lastState[plr], failed[plr], lastWhere[plr] = nil, nil, nil, nil, nil
end)

-- ASKED IN by a friend (Player/MyFriends' invite carries who): in to the match
-- that friend is in, if they are in one; else the main menu, as anybody.
if ROLE == "hub" then
	local function invited(plr)
		local ok, data = pcall(function() return plr:GetJoinData() end)
		local by = ok and type(data) == "table" and Friends.InvitedBy(data.LaunchData)
		-- (Not again when they come back here from it.)
		if by and not data.TeleportData and by ~= plr.UserId and isFriend(plr, by) and whereabouts(by) then start(plr, with, by) end
	end
	Players.PlayerAdded:Connect(invited)
	for _, p in ipairs(Players:GetPlayers()) do task.spawn(invited, p) end
end

--=====================================================================
-- FOR GAME MODES AND THE REST OF THE ENGINE
--=====================================================================

Registry.Hub = {
	Role = function() return ROLE end,
	Match = function() return match end,
	-- HOW MUCH OF ITS XP AND CREDITS a game here pays (CareerServer,
	-- WeaponXPServer): all of it on a public or an official server,
	-- sv_custom_pay of it in a game somebody runs for themselves -- a custom
	-- one, or a private server's.
	Pay = function()
		local own = match ~= nil and match.kind == "custom" or match == nil and game.PrivateServerOwnerId ~= 0
		return own and math.clamp(tonumber(Config.Values.sv_custom_pay) or 1, 0, 1) or 1
	end,
	Status = function(t)
		if type(t) ~= "table" then return end
		local text = t.text ~= nil and string.sub(tostring(t.text), 1, 40) or nil
		if text == status.text and t.late == status.late and t.shut == status.shut then return end
		-- A word that decides who is sent here goes out at once; a score can
		-- wait for the next beat.
		local soon = t.late ~= status.late or t.shut ~= status.shut
		status = { text = text, late = t.late, shut = t.shut }
		if soon then beatSoon() end
	end,
	-- The maps this mode can go on to: official matches the official ones,
	-- a custom game any there is.
	Maps = function()
		if not match then return {} end
		local catalog = HubCatalog.Read()
		local list = match.kind == "official" and HubCatalog.OfficialMaps(catalog, match.game)
			or (catalog[match.game] and catalog[match.game].maps or {})
		return HubLogic.MapsFor(match.mode, list)
	end,
	SendHome = function(list, why)
		if HERE then return leaveHere() end
		if ROLE == "match" then sendHome(list, why) end
	end,
}

ReplicatedStorage:SetAttribute("GlacierRole", ROLE)

-- CHEATS AND WHAT IS KEPT: levels, credits and ranks are one save for the
-- whole game, so on any live server that has had cheats on, what is earned
-- from then on is not saved (WeaponXPServer, CareerServer).
if not RunService:IsStudio() then
	local function cheated()
		local v = Config.Values.sv_cheats
		if (v == true or v == 1) and not workspace:GetAttribute("GlacierCheated") then
			workspace:SetAttribute("GlacierCheated", true)
			pcall(G.ChatSystem, "Cheats are on: XP and credits from here on are not saved")
		end
	end
	Config.OnChange("sv_cheats", cheated)
	cheated()
end

if ROLE ~= "open" then
	ReplicatedStorage:WaitForChild("GlacierRemotes"):WaitForChild("OnPlayerJoined", 30)
	-- The menu, for everyone who comes: on the hub it is all there is, and
	-- on a match it is up until the mode has something to show.
	G.On("PlayerJoined", function(plr)
		if ROLE == "hub" or not ready then
			local show = G.Remote("ShowJoinUI")
			if show then show:FireClient(plr, true) end
		end
	end)
end
if ROLE == "match" then task.spawn(runMatch) end
