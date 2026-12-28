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
--   GlacierHubWho        [user id] = the match they are in, or that they are
--                        at the menu, so a friend can see it and come in too
--                        (WITH A FRIEND, below)
--   GlacierHubInvites    [user id] = the last invite to them (ASKING A FRIEND
--                        IN), for one who is between two servers
--   (and parties: HubParty)
--
-- Invites go to whatever server a friend is on by MessagingService: a topic
-- a player, "GlacierFriend<user id>".
--
-- A PARTY (HubParty) goes wherever its leader does: seats are kept for all of
-- them together, those on this server are sent in one go, and those on another
-- are told where to come.
--
-- For game modes: Glacier.Match() says what is being played (nil: not one of
-- the hub's matches), Glacier.MatchStatus({ text, late, shut }) puts it in
-- the browser, Glacier.MatchMaps() is what the mode can move on to.

local HttpService        = game:GetService("HttpService")
local MemoryStoreService = game:GetService("MemoryStoreService")
local MessagingService   = game:GetService("MessagingService")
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
local HubParty = require(script.Parent:WaitForChild("HubParty"))
local Party    = require(Modules:WaitForChild("Party"))

local ROLE    = HubRole.Get()
local OFFERED = HubRole.On()                 -- whether this place has the hub at all
local HERE    = RunService:IsStudio()        -- games are played in this server
local LIVE    = OFFERED and not HERE         -- there are other servers, with friends on them

local SETUP_LIFE = 2 * 60 * 60   -- seconds a setup waits; its server renews it
local LIST_FOR   = 10            -- seconds the browser's list is good for
local LOCK_FOR   = 8
local TRIES      = 4

local remote = G.EnsureRemote("GlacierHub", "RemoteEvent")

local match = nil        -- what this server plays: the setup, and `began`, `madeIt`
local status = {}        -- the mode's word: text, late, shut
local ready = false      -- the match is up
local cvars = {}         -- in Studio: what was set for a match, as it was
local party              -- HubParty's (ASKING A FRIEND IN, below)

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
local function letters() return MemoryStoreService:GetHashMap("GlacierHubInvites") end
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

local failed = {}   -- [plr] = tries that came back; math.huge: called off
local going = {}    -- [plr] = where they are being sent: a match, or false for home
local asking = {}   -- [plr] = a token: what they are looking for now, or on the way to

local function send(list, id, data)
	local options = Instance.new("TeleportOptions")
	if id then
		options.ReservedServerId = id
	else
		options.ForcePublicServer = true
	end
	options:SetTeleportData(data)
	for _, p in ipairs(list) do failed[p], going[p] = nil, id or false end
	local ok, why = attempt("a teleport", function()
		return TeleportService:TeleportAsync(game.PlaceId, list, options)
	end)
	return ok, why
end

TeleportService.TeleportInitFailed:Connect(function(plr, result, message, placeId, options)
	if plr.Parent ~= Players or failed[plr] == math.huge then return end
	failed[plr] = (failed[plr] or 0) + 1
	local tries, to = failed[plr], going[plr]
	warn(("[Hub] %s could not be sent (try %d): %s, %s"):format(plr.Name, tries, result.Name, tostring(message)))
	local wait, why = HubLogic.AfterFail(result.Name, tries, to == false)
	if wait then
		task.wait(wait)
		-- (Not if they thought better of it, or are off somewhere else by now.)
		if plr.Parent ~= Players or failed[plr] ~= tries or going[plr] ~= to then return end
		local ok, bad = pcall(TeleportService.TeleportAsync, TeleportService, placeId, { plr }, options)
		if ok then return end
		warn("[Hub] and could not be tried again: " .. tostring(bad))
		why = "Could not get you there -- try again in a moment"
	end
	asking[plr], going[plr] = nil, nil
	say(plr, "going", nil)
	say(plr, "notice", why, true)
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
		host = match.host, hid = match.hid, join = match.join, map = Config.Values.mp_map, x = match.x, packs = match.packs, ready = ready,
	}
end

local function publishMatch()
	local pub = publicMatch()
	ReplicatedStorage:SetAttribute("GlacierMatch", pub and HttpService:JSONEncode(pub) or nil)
	party.Moved()
end

local function hosts(plr) return match ~= nil and match.kind == "custom" and match.hid == plr.UserId end

local function sendState(plr)
	say(plr, "state", {
		role = ROLE, offered = OFFERED, here = HERE, match = publicMatch(),
		-- (Only the host's invites open a closed game.)
		pass = hosts(plr) and match.pass or nil,
		parties = LIVE and party.On() or nil,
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
	setup.versus = game_.versus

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
	if host and match.kind == "custom" and match.hid ~= host.UserId then
		match.host, match.hid = host.DisplayName, host.UserId
		publishMatch()
	end
	local here, list = {}, Players:GetPlayers()
	for _, p in ipairs(list) do here[p.UserId] = true end
	local map = Config.Values.mp_map
	local fresh = {
		kind = match.kind, game = match.game, mode = match.mode, map = map ~= "" and map or match.map,
		n = #list, x = match.x, v = game.PlaceVersion, text = status.text, late = status.late or nil,
		shut = status.shut or nil, host = match.host, hid = match.hid, join = match.join, pass = match.pass, packs = match.packs,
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

-- WHO IS HERE, for their friends: which match, or that they are at the menu. Said
-- as they come, again now and then, and taken back as they go -- unless they are
-- already somewhere else.
local WHO_LIFE, WHO_EVERY = 300, 120
local whoWarned = false

local function sayWho(plr, gone)
	if not LIVE or plr.UserId <= 0 then return end
	if ROLE == "match" and not (match and match.game) then return end
	local at = ROLE == "match" and { list = listName(match), id = game.PrivateServerId } or { menu = ROLE, id = game.JobId }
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

local function joinData(plr)
	local ok, data = pcall(function() return plr:GetJoinData() end)
	return ok and type(data) == "table" and data or {}
end

local isFriend, inviteTo, nameOf, start   -- (below)

-- STRAIGHT IN FROM ROBLOX, by its own Join button on a friend (a place can let
-- that through to servers like this one: docs/HUB.md). Nobody at the hub looked at
-- the door for them, or kept them a seat, so it is done here.
local function atTheDoor(plr)
	local data = joinData(plr)
	if data.TeleportData ~= nil then return end
	local _, pass = Friends.InvitedBy(data.LaunchData)
	local may, why = HubLogic.MayJoin(match, plr.UserId, function() return isFriend(plr, match.hid) end, pass)
	if may and #Players:GetPlayers() > (tonumber(match.x) or math.huge) then may, why = false, "That game is full." end
	if may then return end
	-- (Somebody we did send has a seat kept: what Roblox said of them went missing.)
	local ok, entry = pcall(function() return listOf(listName(match)):GetAsync(game.PrivateServerId) end)
	if ok and type(entry) == "table" and entry.holds and entry.holds[tostring(plr.UserId)] then return end
	if plr.Parent == Players then sendHome({ plr }, why) end
end

-- Those they asked along at the menu, now that there is something to ask them to.
local function bringAlong(plr)
	local data = joinData(plr).TeleportData
	-- (Not for each of a party that came together: only whoever asked them.)
	if type(data) ~= "table" or data.glacierBy ~= plr.UserId then return end
	local ids = Friends.Ids(data.glacierBring, 12)
	if #ids == 0 then return end
	task.wait(3)
	for _, id in ipairs(ids) do
		if plr.Parent ~= Players then return end
		inviteTo(plr, id)
		task.wait(0.2)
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
	local maker = setup.hid
	Players.PlayerAdded:Connect(function(p)
		if p.UserId == maker then setup.madeIt = true end
		if Registry.Host and setup.kind == "custom" then Registry.Host.Pick() end
		beatSoon()
		task.spawn(sayWho, p)
		task.spawn(atTheDoor, p)
		task.spawn(bringAlong, p)
	end)
	Players.PlayerRemoving:Connect(function(p) sayWho(p, true) end)
	task.spawn(sayEveryone)
	for _, p in ipairs(Players:GetPlayers()) do
		if p.UserId == maker then setup.madeIt = true end
		task.spawn(bringAlong, p)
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
			pass = setup.pass, packs = setup.packs, at = now,
		}, holdFor, now)
		listOf(listName(setup)):SetAsync(id, entry, HubLogic.LIFE, HubLogic.SortKey(entry, now))
	end)
	return id
end

-- What the loading screen says on the way to that game.
local function tipsOf(gameId)
	local game_ = gameId and HubCatalog.Read()[gameId]
	return game_ and game_.tips or nil
end

local bring = {}    -- [plr] = { user ids }: friends asked along before there was a match
local LED = "Your party's leader picks the game. Leave the party to go by yourself"

-- To that server, and with a party's leader the rest of it: their seats are kept
-- already. to: { text, game, map, mode }, and for those of them on other servers
-- { list, pass, kind }.
local function travel(plr, token, id, to)
	if asking[plr] ~= token then return end
	local list = { plr }
	for _, p in ipairs((party.Others(plr))) do
		asking[p] = token
		table.insert(list, p)
	end
	for _, p in ipairs(list) do say(p, "going", p == plr and to.text or "WITH YOUR PARTY", to.map, to.mode) end
	if to.list then
		party.Call(plr, {
			call = id, list = to.list, from = plr.UserId, name = plr.DisplayName, pass = to.pass, kind = to.kind, game = to.game, map = to.map, mode = to.mode,
			till = os.time() + 60,
		})
	end
	local ok, why = send(list, id, { glacierGame = to.game, glacierTips = tipsOf(to.game), glacierBring = bring[plr], glacierBy = plr.UserId })
	if ok then return end
	for _, p in ipairs(list) do
		if asking[p] == token then
			asking[p] = nil
			say(p, "going", nil)
			say(p, "notice", "Could not get you there: " .. tostring(why), true)
		end
	end
end

-- Why there is no room, for one or for a party of `n`.
local function noRoom(n) return n > 1 and "There is no room for all of your party in that game" or "That game is full" end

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

-- FIND A MATCH: the fullest official server with a seat; none, a new one.
local function find(plr, token, gameId, modeName, rawPool)
	local catalog = HubCatalog.Read()
	local modes = official(catalog, gameId, modeName)
	if #modes == 0 then return "There is nothing to play there yet: no map suits it" end
	if not party.MayPick(plr) then return LED end
	local ids, most = party.Going(plr), 0
	modes, most = HubLogic.ModesFor(modes, #ids, Players.MaxPlayers, modeName == nil)
	if #modes == 0 then return ("Your party is %d, and that takes %d at most"):format(#ids, most) end
	local pool = HubLogic.CleanPool(rawPool, HubCatalog.OfficialMaps(catalog, gameId))
	if HERE then
		local setup = setupFor(modes[1], gameId, catalog, pool)
		say(plr, "going", "STARTING HERE (STUDIO)", setup.map, setup.mode)
		local ok, why = playHere(setup)
		say(plr, "going", nil)
		return not ok and why or nil
	end

	local want = { version = game.PlaceVersion, maps = pool, seats = #ids }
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
			local entry = hold(item.list, item.key, ids)
			if entry then
				travel(plr, token, item.key, { text = "JOINING", game = gameId, map = entry.map, mode = entry.mode, list = item.list, kind = entry.kind })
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
			local id = newServer(setup, ids)
			pcall(function() locks():RemoveAsync(list) end)
			if not id then return "A server could not be made -- try again in a moment" end
			setup.text, setup.list = "STARTING A SERVER", listName(setup)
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
	if not party.MayPick(plr) then return LED end
	local ids = party.Going(plr)
	if #ids > math.min(setup.x, Players.MaxPlayers) then return ("Your party is %d: make room for all of them (PLAYERS)"):format(#ids) end
	setup.host, setup.hid = plr.DisplayName, plr.UserId
	setup.pass = string.sub(string.gsub(HttpService:GenerateGUID(false), "%W", ""), 1, 10)
	setup.x = math.min(setup.x, Players.MaxPlayers)
	if HERE then
		say(plr, "going", "STARTING HERE (STUDIO)", setup.map, setup.mode)
		local ok, whyNot = playHere(setup)
		say(plr, "going", nil)
		return not ok and whyNot or nil
	end
	say(plr, "going", "STARTING YOUR GAME", setup.map, setup.mode)
	local id = newServer(setup, ids)
	if not id then return "A server could not be made -- try again in a moment" end
	setup.text, setup.list = "STARTING YOUR GAME", listName(setup)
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
	if not party.MayPick(plr) then return LED end
	local ids = party.Going(plr)
	local ok, entry = attempt("a server's listing", function() return listOf(t.list):GetAsync(t.id) end)
	if not ok then return "The server list cannot be reached -- try again in a moment" end
	local may, why = HubLogic.MayJoin(entry, plr.UserId, function()
		local okF, friends = pcall(function() return plr:IsFriendsWithAsync(entry.hid) end)
		return okF and friends == true
	end)
	if not may then return why end
	local held, whyNot = hold(t.list, t.id, ids)
	if not held then
		return whyNot == "full" and noRoom(#ids) or "That game is over"
	end
	travel(plr, token, t.id, { text = "JOINING", game = held.game, map = held.map, mode = held.mode, list = t.list, pass = held.pass, kind = held.kind })
end

--=====================================================================
-- WITH A FRIEND
--=====================================================================
-- The match a friend is in (GlacierHubWho, the server's listing), and into it.
-- Only ever told of, or let in to, a friend's.

local WHERE_FOR = 10       -- seconds an answer is good for
local whereIs, asked = {}, 0         -- [user id] = { at, list, id, entry } or { at, menu }

function isFriend(plr, id)
	if Registry.Friends and Registry.Friends.Is(plr, id) then return true end
	local ok, yes = pcall(function() return plr:IsFriendsWithAsync(id) end)
	return ok and yes == true
end

-- Where they are: { list, id, entry } in a match, { menu } in this game without one,
-- or nil. `fresh`: asked again, whatever is known.
local function whereabouts(id, fresh)
	local have = whereIs[id]
	if have and not fresh and os.clock() - have.at < WHERE_FOR then return (have.entry or have.menu) and have or nil end
	asked += 1
	if asked % 400 == 0 then table.clear(whereIs) end
	have = { at = os.clock() }
	local ok, at = pcall(function() return whoIsWhere():GetAsync(tostring(id)) end)
	if ok and type(at) == "table" and at.id and at.list then
		-- (Of any version of the game: theirs goes on with the one it began with.)
		local okE, entry = pcall(function() return listOf(at.list):GetAsync(at.id) end)
		if okE and HubLogic.Live(entry, nil, os.time()) then have.list, have.id, have.entry = at.list, at.id, entry end
	elseif ok and type(at) == "table" and at.menu then
		have.menu = at.menu
	end
	whereIs[id] = have
	return (have.entry or have.menu) and have or nil
end

local function mayFollow(plr, entry, pass)
	return HubLogic.MayJoin(entry, plr.UserId, function() return isFriend(plr, entry.hid) end, pass)
end

-- "HARDPOINT  /  ICEBREAKER"
function nameOf(entry)
	local g = HubCatalog.Read()[entry.game] or { modes = {}, maps = {} }
	local mode, map = HubLogic.Find(g.modes, entry.mode), HubLogic.Find(g.maps, entry.map)
	return string.upper((mode and mode.label or tostring(entry.mode)) .. "  /  " .. (map and map.label or tostring(entry.map)))
end

local function sayWhere(plr, raw)
	local ids = Friends.Ids(raw, 25)
	local out, left = {}, #ids
	for _, id in ipairs(ids) do
		task.spawn(function()
			local ok, why = pcall(function()
				local at = isFriend(plr, id) and whereabouts(id)
				if not at then return end
				if at.menu then
					table.insert(out, { id = id, menu = true, text = at.menu == "open" and "ON A PRIVATE SERVER" or nil })
					return
				end
				local e = at.entry
				local may, whyNot = mayFollow(plr, e)
				local full = HubLogic.Free(e, os.time()) <= 0
				table.insert(out, {
					id = id, game = e.game, mode = e.mode, map = e.map, kind = e.kind, n = e.n, x = e.x, text = nameOf(e),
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

-- Into that server, if it will have them.
local function goIn(plr, token, list, id, entry, pass)
	if id == game.PrivateServerId and ROLE == "match" then return "They are right here" end
	local may, why = mayFollow(plr, entry, pass)
	if not may then return why end
	local ids = party.Going(plr)
	local held, whyNot = hold(list, id, ids)
	if not held then
		return whyNot == "full" and noRoom(#ids) or whyNot == "store" and "The server list cannot be reached -- try again in a moment" or "That game is over"
	end
	travel(plr, token, id, { text = "JOINING", game = held.game, map = held.map, mode = held.mode, list = list, pass = held.pass, kind = held.kind })
end

local function with(plr, token, id, pass)
	if not isFriend(plr, id) then return "They are not on your friends list" end
	local at = whereabouts(id, true)
	if not (at and at.entry) then return "They are not in a match any more" end
	return goIn(plr, token, at.list, at.id, at.entry, pass)
end

--=====================================================================
-- ASKING A FRIEND IN
--=====================================================================
-- From the friends list, to a friend who is in this game: it comes up on their
-- screen, on whatever server they are (Player/InvitePop), and one press brings them.
-- Asked from the main menu there is nothing to come to yet: they are told, and the
-- invite goes as soon as whoever asked is in a match (glacierBring). For friends
-- who are not in this game there is Roblox's own invite (Player/MyFriends).

local INVITE_FOR = 120               -- seconds an invite is good for
local ASK_AGAIN = 8                  -- seconds before the same friend can be asked again
local invites = {}                   -- [plr] = { [from] = the letter }
local partyAsks = {}                 -- [plr] = { [from] = the letter }: into a party
local sentTo = {}                    -- [plr] = { [user id] = when }
local topics = {}                    -- [plr] = what listens for theirs

local function letterFor(from, name, list, id, entry, pass)
	return {
		from = from, name = name, list = list, id = id, pass = pass, till = os.time() + INVITE_FOR,
		text = nameOf(entry), kind = entry.kind, game = entry.game, map = entry.map, mode = entry.mode,
	}
end

-- Off with their party, whose leader is on another server: the seat is kept.
local function follow(plr, token, letter)
	local held, whyNot = hold(letter.list, letter.call, { plr.UserId })
	if not held then return whyNot == "full" and "Your party has gone to a game that is full" or "Your party has gone to a game that is over" end
	travel(plr, token, letter.call, { text = "WITH YOUR PARTY", game = letter.game, map = letter.map, mode = letter.mode })
end

-- It has come to them.
local function deliver(plr, letter)
	if type(letter) ~= "table" or plr.Parent ~= Players then return end
	if letter.party then return party.Heard(plr, letter) end
	if type(letter.from) ~= "number" then return end
	local name = string.sub(tostring(letter.name or "A friend"), 1, 40)
	if letter.inparty then
		local left = (tonumber(letter.till) or 0) - os.time()
		if left <= 3 or not party.On() or not isFriend(plr, letter.from) or party.Together(plr, letter.from) or plr.Parent ~= Players then return end
		partyAsks[plr] = partyAsks[plr] or {}
		partyAsks[plr][letter.from] = letter
		say(plr, "partyinvite", { from = letter.from, name = name, n = letter.n, x = letter.x, left = left })
		return
	end
	if letter.call then
		-- WHERE THE PARTY IS GOING. At a menu they are off with it; in the middle of
		-- another match they are asked, as by an invite.
		if party.Leader(plr) ~= letter.from or letter.call == game.PrivateServerId or type(letter.list) ~= "string" then return end
		if ROLE ~= "match" then return start(plr, follow, letter) end
		letter.id, letter.text = letter.call, nameOf(letter)
		invites[plr] = invites[plr] or {}
		invites[plr][letter.from] = letter
		say(plr, "invite", { from = letter.from, name = name, text = letter.text, kind = letter.kind, game = letter.game, map = letter.map, left = letter.till - os.time(), party = true })
		return
	end
	if letter.soon then
		if isFriend(plr, letter.from) then say(plr, "invitesoon", letter.from, name) end
		return
	end
	local left = (tonumber(letter.till) or 0) - os.time()
	if left <= 3 or type(letter.id) ~= "string" or type(letter.list) ~= "string" then return end
	if ROLE == "match" and letter.id == game.PrivateServerId or not isFriend(plr, letter.from) or plr.Parent ~= Players then return end
	local mine = invites[plr] or {}
	invites[plr] = mine
	mine[letter.from] = letter
	say(plr, "invite", { from = letter.from, name = name, text = letter.text, kind = letter.kind, game = letter.game, map = letter.map, left = left })
end

local function forget(plr, from)
	local mine = invites[plr]
	if mine then mine[from] = nil end
	task.spawn(function() pcall(function() letters():RemoveAsync(tostring(plr.UserId)) end) end)
end

-- To them, wherever in this game they are. Kept a while too, for one who is on the
-- way from one server to another as it goes.
local function post(id, letter)
	local here = Players:GetPlayerByUserId(id)
	if here then
		task.spawn(deliver, here, letter)
		return true
	end
	if not (letter.soon or letter.party or letter.call) then
		task.spawn(function() pcall(function() letters():SetAsync(tostring(id), letter, INVITE_FOR) end) end)
	end
	return (attempt("an invite", function() MessagingService:PublishAsync("GlacierFriend" .. id, letter) end))
end

-- True; "later" when it waits for a match; or false and why not.
function inviteTo(plr, id)
	if not isFriend(plr, id) then return false, "They are not on your friends list" end
	local inMatch = ROLE == "match" and match ~= nil and match.game ~= nil
	local letter
	if inMatch then
		if Players:GetPlayerByUserId(id) then return false, "They are right here" end
		if status.shut then return false, "This game is ending" end
		if #Players:GetPlayers() >= (tonumber(match.x) or math.huge) then return false, "This game is full" end
		if match.kind == "custom" and match.join == "none" and not hosts(plr) then return false, "Only the host can ask people in to this game" end
		local map = Config.Values.mp_map
		letter = letterFor(plr.UserId, plr.DisplayName, listName(match), game.PrivateServerId, {
			kind = match.kind, game = match.game, mode = match.mode, map = map ~= "" and map or match.map,
		}, hosts(plr) and match.pass or nil)
	else
		local list = bring[plr] or {}
		if not table.find(list, id) then table.insert(list, id) end
		while #list > 12 do table.remove(list, 1) end
		bring[plr] = list
		letter = { from = plr.UserId, name = plr.DisplayName, soon = true }
	end
	local mine = sentTo[plr] or {}
	sentTo[plr] = mine
	if not (mine[id] and os.clock() - mine[id] < ASK_AGAIN) then
		mine[id] = os.clock()
		if not post(id, letter) then return false, "The invite did not go: try again in a moment" end
	end
	return inMatch or "later"
end

local function accept(plr, token, from)
	local letter = invites[plr] and invites[plr][from]
	if not letter or letter.till <= os.time() then return "That invite has run out" end
	forget(plr, from)
	local ok, entry = attempt("an invite's match", function() return listOf(letter.list):GetAsync(letter.id) end)
	if not ok then return "The server list cannot be reached -- try again in a moment" end
	if not HubLogic.Live(entry, nil, os.time()) then return "That game is over" end
	return goIn(plr, token, letter.list, letter.id, entry, letter.pass)
end

--=====================================================================
-- PARTIES
--=====================================================================

party = HubParty.new({
	attempt = attempt, say = say, post = post, isFriend = isFriend,
	match = function()
		if ROLE ~= "match" or not (match and match.game) then return nil end
		local map = Config.Values.mp_map
		return nameOf({ game = match.game, mode = match.mode, map = map ~= "" and map or match.map })
	end,
})

-- To where their party's leader is: in to that match; or, for one who has just
-- `joined` in the middle of another, back to the menu.
local function toLeader(plr, token, joined)
	local lead = party.Leader(plr)
	local at = lead and lead ~= plr.UserId and not Players:GetPlayerByUserId(lead) and whereabouts(lead, true)
	if at and at.entry then
		-- (Whatever its door: their leader is in there. Nobody's closed game, though, unless
		-- it is one of theirs.)
		local e = at.entry
		return goIn(plr, token, at.list, at.id, e, (e.join ~= "none" or party.Together(plr, e.hid)) and e.pass or nil)
	end
	if asking[plr] == token then asking[plr] = nil end
	if not at then
		if not joined then return "They are not in a match any more" end
	elseif joined and ROLE == "match" then
		sendHome({ plr })
	end
end

local function acceptParty(plr, token, from)
	local letter = partyAsks[plr] and partyAsks[plr][from]
	if not letter or letter.till <= os.time() then return "That invite has run out" end
	partyAsks[plr][from] = nil
	task.spawn(function() pcall(function() letters():RemoveAsync(tostring(plr.UserId)) end) end)
	local p, why = party.Join(plr, letter)
	if not p then return why end
	return toLeader(plr, token, true)
end

-- What they ask of theirs: "invite", "accept", "refuse", "kick", "lead" and whom;
-- "leave"; "join", in to the match it is in; "open", before asking somebody by
-- Roblox's own invite.
local function onParty(plr, what, id)
	if not party.On() then return say(plr, "notice", "There are no parties here", true) end
	if what == "invite" and id then
		local mine = sentTo[plr] or {}
		sentTo[plr] = mine
		if mine[id] and os.clock() - mine[id] < ASK_AGAIN then return say(plr, "invited", id, "party") end
		mine[id] = os.clock()
		local sent, why = party.Invite(plr, id)
		if not sent then mine[id] = nil end
		say(plr, "invited", id, sent, why)
	elseif what == "accept" and id then
		start(plr, acceptParty, id)
	elseif what == "refuse" and id then
		if partyAsks[plr] then partyAsks[plr][id] = nil end
		pcall(function() letters():RemoveAsync(tostring(plr.UserId)) end)
	elseif what == "join" then
		start(plr, toLeader)
	elseif what == "open" then
		party.Open(plr)
	else
		local why = nil
		if what == "leave" then why = party.Leave(plr) end
		if what == "kick" and id then why = party.Kick(plr, id) end
		if what == "lead" and id then why = party.Lead(plr, id) end
		if why then say(plr, "notice", why, true) end
	end
end

-- WHO CAN JOIN, changed by the host while it goes on.
local function door(plr, join)
	if ROLE ~= "match" or not hosts(plr) or not table.find(HubLogic.JOIN, join) or match.join == join then return end
	match.join = join
	publishMatch()
	beatSoon()
end

--=====================================================================
-- WHAT PLAYERS ASK
--=====================================================================

local lastWhere = {}

local lastAsk = {}
local lastState = {}

-- One thing at a time each: a new one replaces what they were looking for.
function start(plr, fn, ...)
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
		if LIVE then party.Show(plr) end
		return
	end
	if op == "cancel" then
		local token = asking[plr]
		if token then
			-- (A party's leader calls it off for everyone who was going with them.)
			local leads = party.Leader(plr) == plr.UserId
			for p, theirs in pairs(table.clone(asking)) do
				if theirs == token and (p == plr or leads) then
					asking[p] = nil
					failed[p] = math.huge
					say(p, "going", nil)
				end
			end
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
		if ROLE == "match" then
			-- (`a`: "party", and its leader takes the rest of it along.)
			local list = a == "party" and party.Others(plr) or {}
			table.insert(list, 1, plr)
			sendHome(list)
		end
		return
	end
	if op == "party" and LIVE and type(a) == "string" then
		task.spawn(function()
			local ok, why = pcall(onParty, plr, a, Party.Id(b))
			if not ok then warn("[Hub] a party: " .. tostring(why)) end
		end)
		return
	end
	-- In with a friend: from a match too, which it takes them out of.
	local id = LIVE and Friends.Ids({ a })[1]
	if op == "with" and id then
		start(plr, with, id)
		return
	end
	if op == "accept" and id then
		start(plr, accept, id)
		return
	end
	if op == "refuse" and id then
		if invites[plr] and invites[plr][id] then forget(plr, id) end
		return
	end
	if op == "invite" and id then
		task.spawn(function()
			local ok, sent, why = pcall(inviteTo, plr, id)
			if not ok then warn("[Hub] an invite: " .. tostring(sent)) end
			say(plr, "invited", id, ok and sent or false, ok and why or "Something went wrong -- try again")
		end)
		return
	end
	if op == "door" then return door(plr, a) end
	-- From here on: the hub, or somewhere it can be reached from. A match
	-- is left first.
	if not OFFERED or ROLE == "match" or (HERE and match) then return end
	local gameId = nil
	if op == "find" or op == "list" then
		if not HubCatalog.Has(a) then return end
		gameId = a
	end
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
	party.Gone(plr, going[plr] ~= nil and failed[plr] ~= math.huge)
	asking[plr], lastAsk[plr], lastState[plr], failed[plr], lastWhere[plr], going[plr] = nil, nil, nil, nil, nil, nil
	invites[plr], partyAsks[plr], sentTo[plr], bring[plr] = nil, nil, nil, nil
	local topic = topics[plr]
	topics[plr] = nil
	if topic then pcall(function() topic:Disconnect() end) end
end)

-- WHO THEY CAME AFTER: whose invite of Roblox's they took (it carries who, and
-- the host's word: Player/MyFriends), or whom they pressed Join on. What it
-- carries can be some seconds behind them. Nil for one who came by themselves, or
-- was sent here from a match.
local function cameAfter(plr)
	for i = 1, 8 do
		local data = joinData(plr)
		if data.TeleportData ~= nil then return nil end
		local by, pass = Friends.InvitedBy(data.LaunchData)
		if by then return by, pass end
		local ok, after = pcall(function() return plr.FollowUserId end)
		after = ok and tonumber(after) or 0
		if after <= 0 and i >= 5 then after = tonumber(data.ReferredByPlayerId) or 0 end
		if after > 0 and i >= 2 then return after end
		task.wait(1)
		-- (Off on their own already.)
		if plr.Parent ~= Players or asking[plr] then return nil end
	end
	return nil
end

-- In to the match that friend is in. Not in one yet: they are told, and asked as
-- soon as that friend is.
local WAIT_FOR, WAIT_EVERY = 600, 12
local function afterFriend(plr)
	local by, pass = cameAfter(plr)
	if not by or by == plr.UserId or not isFriend(plr, by) then return end
	for i = 1, 3 do
		local at = whereabouts(by, true)
		if plr.Parent ~= Players or asking[plr] then return end
		if at and at.entry then return start(plr, with, by, pass) end
		if i < 3 then task.wait(2) end
	end
	local name = Registry.Friends and Registry.Friends.Name and Registry.Friends.Name(plr, by) or "Your friend"
	-- At the menu, with a party: into that.
	local letter = party.LetterFrom(by, name)
	if letter then return deliver(plr, letter) end
	say(plr, "invitesoon", by, name)
	local till = os.clock() + WAIT_FOR
	while os.clock() < till do
		task.wait(WAIT_EVERY)
		if plr.Parent ~= Players then return end
		if invites[plr] and invites[plr][by] then return end
		local at = whereabouts(by, true)
		if at and at.entry then return deliver(plr, letterFor(by, name, at.list, at.id, at.entry, pass)) end
	end
end

if LIVE then
	local function came(plr)
		if plr.UserId <= 0 then return end
		task.spawn(party.Came, plr)
		if ROLE ~= "match" then task.spawn(sayWho, plr) end
		if ROLE == "hub" then task.spawn(afterFriend, plr) end
		-- Invites to them: one that went while they were on their way here, and
		-- from now on.
		task.spawn(function()
			local ok, topic = attempt("listening for invites", function()
				return MessagingService:SubscribeAsync("GlacierFriend" .. plr.UserId, function(message)
					deliver(plr, message.Data)
				end)
			end)
			if ok and plr.Parent == Players then topics[plr] = topic elseif ok then pcall(function() topic:Disconnect() end) end
		end)
		local ok, letter = pcall(function() return letters():GetAsync(tostring(plr.UserId)) end)
		if ok and letter then
			task.wait(4)          -- (their screen has something on it by then)
			deliver(plr, letter)
		end
	end
	Players.PlayerAdded:Connect(came)
	for _, p in ipairs(Players:GetPlayers()) do task.spawn(came, p) end
	task.spawn(party.Run)
	if ROLE ~= "match" then
		Players.PlayerRemoving:Connect(function(p) sayWho(p, true) end)
		task.spawn(sayEveryone)
	end
end

--=====================================================================
-- FOR GAME MODES AND THE REST OF THE ENGINE
--=====================================================================

Registry.Hub = {
	Role = function() return ROLE end,
	Match = function() return match end,
	-- Whether that user is in a party with this player.
	Together = function(plr, id) return party.Together(plr, id) end,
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
