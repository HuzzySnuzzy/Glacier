-- ModuleScript: ReplicatedStorage/GlacierModules/Party
--
-- A PARTY, AS RULES: friends who stay together from game to game (docs/HUB.md,
-- Parties). Who is in it, who leads it, who goes along when the leader goes
-- somewhere, and when somebody is gone. HubParty keeps it and tells everyone;
-- Player/MyParty shows it.
--
-- A PARTY, as it is kept (short names: it is written often):
--   id     its own
--   lead   the UserId of whoever picks the games
--   rev    goes up with every change
--   open   somebody was asked in, and may still come until then (os.time)
--   m      { { id, name, at, away, w }, ... } in the order they came:
--            at     last heard of
--            away   out of the game since then, without a word
--            w      the match they are in, in words; nil at the menu
--
-- Nothing given is changed: what comes back is a new one (a memory store may run
-- a change twice). Plain Lua 5.1, no requires (tools/test_party.lua).

local Party = {}

Party.MOST = 6         -- where the server does not say (sv_party_max)
Party.BEAT = 60        -- seconds between a server's word of those of it who are there
Party.AWAY = 75        -- seconds somebody who dropped out has to come back
Party.LOST = 210       -- seconds without a word of somebody, wherever they are
Party.ASKED = 120      -- seconds a party of one waits for those asked
Party.LIFE = 1800      -- seconds it is kept without any word

local function copy(p)
	local out = {}
	for k, v in pairs(p) do out[k] = v end
	out.m = {}
	for i, one in ipairs(p.m or {}) do
		local c = {}
		for k, v in pairs(one) do c[k] = v end
		out.m[i] = c
	end
	return out
end

local function whole(id) return type(id) == "number" and id == math.floor(id) and id ~= 0 end

-- Of one, waiting for whoever is asked.
function Party.New(id, who, now)
	return { id = id, lead = who.id, rev = 1, open = now + Party.ASKED, m = { { id = who.id, name = who.name, at = now, w = who.w } } }
end

function Party.Find(p, id)
	for i, one in ipairs(p and p.m or {}) do
		if one.id == id then return one, i end
	end
	return nil
end
function Party.Has(p, id) return Party.Find(p, id) ~= nil end
function Party.Count(p) return p and #(p.m or {}) or 0 end

-- One that is worth calling a party: more than one in it.
function Party.Real(p) return Party.Count(p) > 1 end

-- Whoever is left once somebody has gone: the next to have come leads, one who is
-- there before one who dropped out.
local function settle(p)
	if #p.m > 0 and not Party.Has(p, p.lead) then
		p.lead = p.m[1].id
		for _, one in ipairs(p.m) do
			if not one.away then
				p.lead = one.id
				break
			end
		end
	end
	return p
end

--=====================================================================
-- COMING AND GOING
--=====================================================================

-- Somebody has been asked in: it waits for them. `seconds`: longer than usual.
function Party.Asked(p, now, seconds)
	local out = copy(p)
	out.open = math.max(tonumber(out.open) or 0, now + (seconds or Party.ASKED))
	return out
end

-- In: who = { id, name, w }. nil and why: "full", "in".
function Party.Join(p, who, now, most)
	if not whole(who.id) then return nil, "nobody" end
	if Party.Has(p, who.id) then return nil, "in" end
	if #p.m >= (most or Party.MOST) then return nil, "full" end
	local out = copy(p)
	table.insert(out.m, { id = who.id, name = who.name, at = now, w = who.w })
	return out
end

function Party.Leave(p, id)
	local _, i = Party.Find(p, id)
	if not i then return nil, "out" end
	local out = copy(p)
	table.remove(out.m, i)
	return settle(out)
end

-- The leader's: somebody out, or leading instead.
function Party.Kick(p, by, id)
	if p.lead ~= by then return nil, "leader" end
	if id == by then return nil, "self" end
	return Party.Leave(p, id)
end

function Party.Lead(p, by, id)
	if p.lead ~= by then return nil, "leader" end
	local one = Party.Find(p, id)
	if not one or id == by then return nil, "out" end
	if one.away then return nil, "away" end
	local out = copy(p)
	out.lead = id
	return out
end

-- A server's word of those of it who are there: { [id] = the match, in words, or
-- false at the menu }.
function Party.Seen(p, there, now)
	local out = copy(p)
	for _, one in ipairs(out.m) do
		local w = there[one.id]
		if w ~= nil then one.at, one.away, one.w = now, nil, w or nil end
	end
	return out
end

-- Out of the game, without leaving the party: a while to come back in.
function Party.Away(p, id, now)
	local one = Party.Find(p, id)
	if not one or one.away then return nil, "out" end
	local out = copy(p)
	one = Party.Find(out, id)
	one.away, one.w = now, nil
	-- (Not left waiting for one who may never come back.)
	if out.lead == id then
		for _, other in ipairs(out.m) do
			if not other.away then
				out.lead = other.id
				break
			end
		end
	end
	return out
end

-- Those who are gone, taken out. Nobody left, or one with nobody still to come:
-- `over`.
function Party.Tidy(p, now)
	local out = copy(p)
	for i = #out.m, 1, -1 do
		local one = out.m[i]
		if one.away and now - one.away > Party.AWAY or now - (tonumber(one.at) or 0) > Party.LOST then table.remove(out.m, i) end
	end
	settle(out)
	if #out.m == 0 or #out.m == 1 and (tonumber(out.open) or 0) <= now then out.over = true end
	return out
end

-- Whether everybody would be shown the same of both.
function Party.Same(a, b)
	if a == nil or b == nil then return a == b end
	if a.lead ~= b.lead or (a.over or false) ~= (b.over or false) or #a.m ~= #b.m then return false end
	for i, one in ipairs(a.m) do
		local other = b.m[i]
		if one.id ~= other.id or one.name ~= other.name or one.w ~= other.w or (one.away ~= nil) ~= (other.away ~= nil) then return false end
	end
	return true
end

--=====================================================================
-- TOGETHER
--=====================================================================

-- WHO GOES, when this one goes somewhere: with the leader everyone who is there;
-- anybody else by themselves. The ids, theirs first.
function Party.Going(p, id)
	local out = { id }
	if not p or p.lead ~= id then return out end
	for _, one in ipairs(p.m) do
		if one.id ~= id and not one.away then table.insert(out, one.id) end
	end
	return out
end

-- Whether this one may pick a game to play: yes by themselves, or leading.
function Party.MayPick(p, id) return not Party.Real(p) or p.lead == id end

-- What one of them is shown: { lead, x, m = { { id, name, w, away } } }, or nil for
-- no party (or only them, waiting).
function Party.Shown(p, id, most)
	if not p or p.over or not Party.Real(p) or not Party.Has(p, id) then return nil end
	local out = { lead = p.lead, x = most or Party.MOST, m = {} }
	for _, one in ipairs(p.m) do
		table.insert(out.m, { id = one.id, name = one.name, w = one.w, away = one.away ~= nil or nil })
	end
	return out
end

-- What is new between two of those, to tell somebody of it: { { "in", name, id },
-- { "out", ... }, { "lead", ... } }; `me`: not of themselves.
function Party.News(was, now, me)
	local out = {}
	if not now then return was and { { "over" } } or out end
	local function has(list, id)
		for _, one in ipairs(list or {}) do if one.id == id then return true end end
		return false
	end
	-- (One of my own making: that is somebody coming in to it.)
	if not was and now.lead ~= me then return { { "joined", #now.m } } end
	was = was or { lead = me, m = {} }
	for _, one in ipairs(now.m) do
		if one.id ~= me and not has(was.m, one.id) then table.insert(out, { "in", one.name, one.id }) end
	end
	for _, one in ipairs(was.m) do
		if one.id ~= me and not has(now.m, one.id) then table.insert(out, { "out", one.name, one.id }) end
	end
	if was.lead ~= now.lead then
		for _, one in ipairs(now.m) do
			if one.id == now.lead then table.insert(out, { "lead", one.name, one.id }) end
		end
	end
	return out
end

-- Asked for by a client: a UserId, whole.
function Party.Id(v) return type(v) == "number" and v > 0 and v < 2 ^ 53 and v == math.floor(v) and v or nil end

return Party
