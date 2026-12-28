-- ModuleScript: HubLogic
--
-- THE HUB'S RULES, with nothing of Roblox in them: which server someone is
-- sent to, who has a seat on it, what the server browser says about it, and
-- whether what a player asked for makes sense. HubServer does the talking
-- (MemoryStore, teleports); docs/HUB.md has the whole picture.
--
-- A SERVER'S ENTRY, as it is listed (short names: it is stored many times):
--
--   kind   "official" or "custom"
--   game   which game: "mp", "zm", a pack's own (Hub in its PackInfo)
--   mode   the game mode's module (TeamDeathmatch)
--   map    the map up now
--   n, x   players in it, and the most it takes
--   text   what it is doing ("LOBBY", "ROUND 6", "34 - 28")
--   late   true: too far on for someone looking for a game (the browser
--          still shows it, and lets them in)
--   shut   true: nobody else (the match is ending, the server is closing)
--   v      the version of the place it runs
--   host, hid   a custom game's host: name and UserId
--   join   a custom game's door: "all", "friends", "none"
--   pass   a word that opens it whatever the door: in its host's invites
--   packs  the packs a custom game has on, by name
--   holds  seats kept for players on their way: { [UserId] = until }
--   at     when it last said so (os.time)
--
-- Plain Lua 5.1 (tools/test_hub.lua runs it).

local Hub = {}

Hub.BEAT = 20    -- seconds between a match server's word of itself
Hub.LIFE = 75    -- seconds its entry lasts without one
Hub.HOLD = 40    -- seconds a seat is kept for someone on their way
Hub.LIST = 40    -- entries looked at in one go

Hub.JOIN = { "all", "friends", "none" }
Hub.JOIN_NAMES = { all = "EVERYONE", friends = "FRIENDS", none = "NOBODY" }

local function copy(t)
	local out = {}
	for k, v in pairs(t or {}) do out[k] = v end
	return out
end

local function whole(v, low, high, default)
	v = tonumber(v)
	if not v or v ~= v then return default end
	v = math.floor(v + 0.5)
	if v < low then v = low end
	if v > high then v = high end
	return v
end
Hub.Whole = whole

--=====================================================================
-- SEATS
--=====================================================================

-- Seats kept for players who have not arrived (and have not run out).
function Hub.Held(entry, now)
	local n = 0
	for _, till in pairs(entry.holds or {}) do
		if (tonumber(till) or 0) > now then n = n + 1 end
	end
	return n
end

function Hub.Free(entry, now)
	local free = (tonumber(entry.x) or 0) - (tonumber(entry.n) or 0) - Hub.Held(entry, now)
	return free > 0 and free or 0
end

-- KEEPING SEATS for `ids` (UserIds going together): the entry with them
-- kept, or nil and why not. Someone holding one already keeps that one.
-- The entry given is left as it was.
function Hub.Hold(entry, ids, now)
	if type(entry) ~= "table" then return nil, "gone" end
	if entry.shut then return nil, "closed" end
	local out = copy(entry)
	out.holds = {}
	for id, till in pairs(entry.holds or {}) do
		if (tonumber(till) or 0) > now then out.holds[id] = till end
	end
	for _, id in ipairs(ids) do out.holds[tostring(id)] = nil end
	if Hub.Free(out, now) < #ids then return nil, "full" end
	for _, id in ipairs(ids) do out.holds[tostring(id)] = now + Hub.HOLD end
	return out
end

-- A MATCH SERVER'S WORD OF ITSELF over what was listed: `fresh` as it is
-- now, keeping the seats of those still on their way. `here`: the UserIds
-- that have arrived, { [id] = true }.
function Hub.Beat(old, fresh, here, now)
	local out = copy(fresh)
	out.at = now
	out.holds = {}
	for id, till in pairs(type(old) == "table" and old.holds or {}) do
		if (tonumber(till) or 0) > now and not here[tostring(id)] and not here[tonumber(id)] then out.holds[id] = till end
	end
	return out
end

--=====================================================================
-- FINDING ONE
--=====================================================================

-- The order the list is kept in: the fullest with room first, so games
-- fill up instead of everyone sitting in one of their own. Nobody else
-- wanted, or no room: last.
function Hub.SortKey(entry, now)
	if entry.shut or Hub.Free(entry, now) <= 0 then return -1 end
	local key = (tonumber(entry.n) or 0) + Hub.Held(entry, now)
	if entry.late then key = key * 0.01 end
	return key
end

-- Whether someone looking for a game can be sent there. want: { version,
-- maps = { [name] = true } or nil for any, seats, avoid = { [key] = true } }.
function Hub.Suits(key, entry, want, now)
	if type(entry) ~= "table" or entry.shut or entry.late then return false end
	if want.version and entry.v and entry.v < want.version then return false end
	if want.avoid and want.avoid[key] then return false end
	if want.maps and next(want.maps) ~= nil and not want.maps[entry.map] then return false end
	if now - (tonumber(entry.at) or 0) > Hub.LIFE then return false end
	return Hub.Free(entry, now) >= (want.seats or 1)
end

-- The ones to try, best first: { { key, value } } as the list gives them.
function Hub.Pick(list, want, now)
	local out = {}
	for _, item in ipairs(list) do
		if Hub.Suits(item.key, item.value, want, now) then table.insert(out, item) end
	end
	table.sort(out, function(a, b)
		local ka, kb = Hub.SortKey(a.value, now), Hub.SortKey(b.value, now)
		if ka ~= kb then return ka > kb end
		return tostring(a.key) < tostring(b.key)
	end)
	return out
end

-- Whether `userId` may come into it. friend: whether the host is a friend
-- of theirs (a function: only asked when it matters). pass: what the host's
-- invite gave them, if they have one.
function Hub.MayJoin(entry, userId, friend, pass)
	if type(entry) ~= "table" then return false, "That game is over." end
	if entry.shut then return false, "That game is ending." end
	if entry.kind ~= "custom" or entry.hid == userId then return true end
	if pass ~= nil and pass == entry.pass then return true end
	if entry.join == "none" then return false, "That game is closed to others." end
	if entry.join == "friends" and not friend() then return false, "That game is for the host's friends." end
	return true
end

--=====================================================================
-- THE BROWSER
--=====================================================================

-- What a player is told of a server. Never its id: a row has a ticket that
-- means nothing anywhere but on the server that made it.
function Hub.Row(ticket, entry, now)
	return {
		id = ticket, kind = entry.kind, game = entry.game, mode = entry.mode, map = entry.map,
		n = math.min((tonumber(entry.n) or 0) + Hub.Held(entry, now), tonumber(entry.x) or 0), x = tonumber(entry.x) or 0,
		text = entry.text, late = entry.late or nil, host = entry.host, join = entry.join, packs = entry.packs,
		full = Hub.Free(entry, now) <= 0 or nil,
	}
end

-- Whether it is still going; and, where that matters, no older than `version`.
-- (A server goes on with the version it began with, and can be joined from any:
-- only finding a game for somebody keeps to the newest.)
function Hub.Live(entry, version, now)
	if type(entry) ~= "table" or entry.shut then return false end
	if version and entry.v and entry.v < version then return false end
	return now - (tonumber(entry.at) or 0) <= Hub.LIFE
end

-- Whether the browser lists it at all: official ones of this version, and every
-- game of somebody's own.
function Hub.Listed(entry, version, now)
	if type(entry) ~= "table" then return false end
	local custom = entry.kind == "custom"
	return Hub.Live(entry, not custom and version or nil, now) and not (custom and entry.join == "none")
end

--=====================================================================
-- MODES AND MAPS
--=====================================================================

-- WHETHER A MAP SUITS A MODE: every one of the mode's `needs` is a tag the
-- map has -- or, where one is a list, any of those. tags: { [tag] = true }.
function Hub.Fits(needs, tags)
	for _, need in ipairs(needs or {}) do
		local ok = false
		if type(need) == "table" then
			for _, tag in ipairs(need) do ok = ok or tags[tag] == true end
		else
			ok = tags[need] == true
		end
		if not ok then return false, type(need) == "table" and need[1] or need end
	end
	return true
end

-- The names of `maps` ({ { name, fits = { [mode] = true } } }) a mode can
-- be played on, kept to `pool` ({ [name] = true }) if any of it suits.
function Hub.MapsFor(mode, maps, pool)
	local all, picked = {}, {}
	for _, map in ipairs(maps) do
		if map.fits and map.fits[mode] then
			table.insert(all, map.name)
			if pool and pool[map.name] then table.insert(picked, map.name) end
		end
	end
	return #picked > 0 and picked or all
end

-- THE MODES A PARTY OF `n` CAN PLAY TOGETHER, of `modes` ({ name, max, alone }), where
-- a server takes `most` players: those with a seat for each of them. `any`: they
-- asked for no mode in particular, so none where they would be against each other
-- (alone) while there is another. And the most any of the modes takes.
function Hub.ModesFor(modes, n, most, any)
	local out, sides, seats = {}, {}, 0
	for _, mode in ipairs(modes) do
		local x = math.min(tonumber(mode.max) or 12, most or math.huge)
		seats = math.max(seats, x)
		if x >= n then
			table.insert(out, mode)
			if not mode.alone then table.insert(sides, mode) end
		end
	end
	if any and n > 1 and #sides > 0 then out = sides end
	return out, seats
end

-- The next map of a rotation: any but the last one, unless it is alone.
function Hub.NextMap(names, last, roll)
	local out = {}
	for _, name in ipairs(names) do
		if name ~= last then table.insert(out, name) end
	end
	if #out == 0 then return names[1] end
	return out[math.floor(roll * #out) % #out + 1]
end

local function findIn(list, name)
	for _, item in ipairs(list or {}) do
		if item.name == name then return item end
	end
	return nil
end
Hub.Find = findIn

-- A CUSTOM GAME as a player asked for it, made sound against what there is
-- (catalog: { mp = { modes, maps, packs }, zm = ... }): the setup, or nil
-- and why. Nothing they sent is kept as they sent it.
function Hub.CleanCustom(raw, catalog)
	if type(raw) ~= "table" then return nil, "Nothing was chosen." end
	local gameName = raw.game
	local game = type(gameName) == "string" and catalog[gameName] or nil
	if not game or #game.modes == 0 then return nil, "That game is not installed here." end
	local mode = findIn(game.modes, raw.mode) or (raw.mode == nil and #game.modes == 1 and game.modes[1]) or nil
	if not mode then return nil, "Pick a game mode." end
	local map = findIn(game.maps, raw.map)
	if not map or not (map.fits and map.fits[mode.name]) then
		return nil, ("Pick a map %s can be played on."):format(mode.label or mode.name)
	end
	local packs, seen = {}, {}
	if type(raw.packs) == "table" then
		for _, name in ipairs(raw.packs) do
			local pack = findIn(game.packs, name)
			if pack and not seen[pack.name] and #packs < 12 then
				seen[pack.name] = true
				table.insert(packs, pack.name)
			end
		end
	end
	local join = "all"
	for _, j in ipairs(Hub.JOIN) do
		if raw.join == j then join = j end
	end
	local rules = {}
	for _, rule in ipairs(mode.rules or {}) do
		local v = type(raw.rules) == "table" and raw.rules[rule.key] or nil
		rules[rule.key] = rule.default
		for _, choice in ipairs(rule.choices or {}) do
			if v == choice then rules[rule.key] = choice end
		end
	end
	return {
		kind = "custom", game = gameName, mode = mode.name, map = map.name, packs = packs, join = join, rules = rules,
		x = whole(raw.x, 1, mode.max or 12, mode.max or 12),
	}
end

-- A map pool as a player ticked it: { [name] = true } of maps there are,
-- or nil for any.
function Hub.CleanPool(raw, maps)
	if type(raw) ~= "table" then return nil end
	local out, n, all = {}, 0, true
	local wanted = {}
	for _, name in ipairs(raw) do
		if type(name) == "string" then wanted[name] = true end
	end
	for _, map in ipairs(maps) do
		if wanted[map.name] then
			out[map.name] = true
			n = n + 1
		else
			all = false
		end
	end
	if n == 0 or all then return nil end
	return out
end

-- A TELEPORT THAT DID NOT START: whether to try again, and in how many seconds; or
-- not, and what to tell them. result: Enum.TeleportResult's name. tries: how many have
-- failed, this one too. home: to the main menu, any server of it.
-- (IsTeleporting: Roblox says one is under way. Said twice, theirs is stuck on one that
-- failed, as it can be, and every try after it fails too until Roblox is restarted.)
local WAITS = { 1.5, 4, 8 }
function Hub.AfterFail(result, tries, home)
	if result == "IsTeleporting" then
		if tries < 2 then return 6 end
		return nil, "Roblox is stuck on an earlier try. Close Roblox, open it again and join"
	end
	if not home then
		if result == "GameFull" then return nil, "That game is full" end
		if result == "GameEnded" or result == "GameNotFound" then return nil, "That game is over" end
	end
	if result == "Unauthorized" then return nil, "Roblox will not let you in there" end
	local wait = WAITS[tries]
	if not wait then return nil, "Could not get you there. If it goes on, close Roblox and open it again" end
	return result == "Flooded" and 15 or wait
end

return Hub
