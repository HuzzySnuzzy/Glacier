-- ModuleScript: ReplicatedStorage/GlacierModules/Friends
--
-- FRIENDS, AS RULES: which offline friend a bot stands in for (FriendsServer),
-- the order and words of the friends list (Player/FriendsMenu), and who is asked
-- in to what (HubServer).
-- docs/HUB.md, Friends.
--
-- Plain Lua, no requires (tools/test_friends.lua).

local Friends = {}

Friends.MOST = 200         -- of one player's, looked at

-- User ids as a client may say them: whole, above 0, each once, no more
-- than MOST.
function Friends.Ids(list, most)
	local out, seen = {}, {}
	for _, id in ipairs(type(list) == "table" and list or {}) do
		if #out >= (most or Friends.MOST) then break end
		if type(id) == "number" and id > 0 and id == math.floor(id) and id < 2 ^ 53 and not seen[id] then
			seen[id] = true
			table.insert(out, id)
		end
	end
	return out
end

--=====================================================================
-- WHO A BOT IS
--=====================================================================
-- Somebody's friend who is not playing now. `lists`: { { friends = { { id,
-- name }, ... }, online = { [id] = true } }, ... }, one a player here. Each
-- player as likely as the next to have theirs picked, however many friends
-- they have. Never one who is online for anybody, in this server (`here`:
-- { [id] = true }), or already somebody (`taken`: { [id or name] = true }).
-- { id, name }, or nil when there is nobody.
function Friends.Offline(lists, here, taken, random)
	local online = {}
	for _, one in ipairs(lists) do
		for id in pairs(one.online or {}) do online[id] = true end
	end
	local from = {}
	for _, one in ipairs(lists) do
		local free = {}
		for _, f in ipairs(one.friends or {}) do
			if not (online[f.id] or here[f.id] or taken[f.id] or taken[f.name]) then table.insert(free, f) end
		end
		if #free > 0 then table.insert(from, free) end
	end
	if #from == 0 then return nil end
	local list = from[math.min(math.floor(random() * #from) + 1, #from)]
	return list[math.min(math.floor(random() * #list) + 1, #list)]
end

--=====================================================================
-- THE LIST
--=====================================================================
-- What a friend is up to, best first:
--   here     in this very server
--   match    in a match of this game: `where` says which (HubServer)
--   menu     in this game, no match (`where.menu`, or only Roblox says so)
--   playing  in some other game
--   online   on the website or in Studio
--   offline
Friends.ORDER = { "here", "match", "menu", "playing", "online", "offline" }
local RANK = {}
for i, what in ipairs(Friends.ORDER) do RANK[what] = i end

-- One friend's state. `o`: what Roblox says of one online (Player:
-- GetFriendsOnlineAsync), nil for one who is not. `where`: { text, ... },
-- the match they are in.
function Friends.State(id, o, here, where, placeId)
	if here[id] then return "here" end
	if where then return where.menu and "menu" or "match" end
	if not o then return "offline" end
	if o.PlaceId and o.PlaceId == placeId then return "menu" end
	-- (LocationType: 1 mobile game, 4 game, 5 Xbox, 7 and over other in-game
	-- ones; 0, 2 the website, 3 and 6 Studio.)
	local kind = tonumber(o.LocationType)
	if o.PlaceId and kind ~= 0 and kind ~= 2 and kind ~= 3 and kind ~= 6 then return "playing" end
	return "online"
end

-- The words for it.
function Friends.Words(state, o, where)
	if state == "here" then return "WITH YOU" end
	if state == "match" then return where.text or "IN A MATCH" end
	if state == "menu" then return where and (where.text or "AT THE MAIN MENU") or "IN THIS GAME" end
	if state == "playing" then
		local at = o and type(o.LastLocation) == "string" and o.LastLocation:gsub("^%s*[Pp]laying%s+", "") or ""
		return at ~= "" and "PLAYING " .. string.upper(at) or "PLAYING SOMETHING ELSE"
	end
	return state == "online" and "ONLINE" or "OFFLINE"
end

-- Every friend as a row { id, name, user, state, words, where }, whoever can
-- be joined at the top, then by name. `offline` false: only those online.
function Friends.Rows(all, online, here, where, placeId, offline)
	local by, rows, seen = {}, {}, {}
	for _, o in ipairs(online or {}) do
		if o.VisitorId then by[o.VisitorId] = o end
	end
	local function add(id, name, user)
		if not id or seen[id] then return end
		seen[id] = true
		local o, at = by[id], where and where[id] or nil
		local state = Friends.State(id, o, here or {}, at, placeId)
		if state == "offline" and offline == false then return end
		name = name ~= nil and name ~= "" and name or user or ("Player " .. id)
		table.insert(rows, { id = id, name = name, user = user, state = state, words = Friends.Words(state, o, at), where = at })
	end
	for _, o in ipairs(online or {}) do add(o.VisitorId, o.DisplayName, o.UserName) end
	for _, f in ipairs(all or {}) do add(f.id, f.name, f.user) end
	table.sort(rows, function(a, b)
		if a.state ~= b.state then return RANK[a.state] < RANK[b.state] end
		local x, y = string.lower(a.name), string.lower(b.name)
		if x ~= y then return x < y end
		return a.id < b.id
	end)
	return rows
end

-- How many are online, and how many of those in this game.
function Friends.Count(rows)
	local online, inGame = 0, 0
	for _, r in ipairs(rows) do
		if r.state ~= "offline" then online = online + 1 end
		if r.state == "here" or r.state == "match" or r.state == "menu" then inGame = inGame + 1 end
	end
	return online, inGame
end

-- WHOM TO ASK THE SERVER ABOUT, so many at a time: what match they are in. Roblox
-- is slow to say who is online, and does not say where somebody is who lets nobody
-- join them. So: those last seen in this game, those Roblox says are in it, those
-- online it says no more of, the rest who are online; and in what room is left, the
-- next few of all the others, from `turn` on. The ids, and the turn after.
function Friends.Ask(all, online, where, placeId, turn, most)
	local out, seen = {}, {}
	local function add(id)
		if type(id) ~= "number" or id <= 0 or seen[id] or #out >= most then return end
		seen[id] = true
		table.insert(out, id)
	end
	local known = {}
	for id in pairs(where or {}) do table.insert(known, id) end
	table.sort(known)
	for _, id in ipairs(known) do add(id) end
	for pass = 1, 3 do
		for _, o in ipairs(online or {}) do
			if pass == 3 or pass == 1 and o.PlaceId ~= nil and o.PlaceId == placeId or pass == 2 and o.PlaceId == nil then add(o.VisitorId) end
		end
	end
	local n = #(all or {})
	turn = n > 0 and ((turn or 1) - 1) % n + 1 or 1
	if turn and n > 0 then
		for _ = 1, n do
			if #out >= most then break end
			add(all[turn].id)
			turn = turn % n + 1
		end
	end
	return out, turn
end

-- WHO ASKED THEM IN: what Roblox's invite carries, and who that is. `pass`: the word
-- that opens a closed game, which only its host has to give.
function Friends.Invite(id, pass) return "with:" .. string.format("%d", id) .. (pass and ":" .. pass or "") end
function Friends.InvitedBy(data)
	if type(data) ~= "string" then return nil end
	local who, pass = string.match(data, "^with:(%d+):?(%w*)$")
	local id = tonumber(who)
	if not id or id <= 0 then return nil end
	return id, pass ~= "" and pass or nil
end

return Friends
