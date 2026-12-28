-- ModuleScript: Tycoon/Growth -- how a tycoon goes on growing: the WORKSHOP (what is
-- bought a level at a time, each dearer than the last), REBIRTHS (all of it given up for a
-- buff that is yours for good, and stacks), RELICS found out in the world, OUTPOSTS, and what
-- came in while you were away. Nothing of Roblox's: the server plays by it, the screens say
-- what it says, tools/test_growth.lua tests it.
--
-- Plain Lua 5.1 (Dev Tools runs it too).
--
-- WHAT A PLAYER HAS (Growth.New, kept in their save by Growth.Write):
--   levels   { [key] = level }      the workshop's; gone with a rebirth
--   buffs    { [key] = times }      picked at rebirths, one each
--   times    rebirths
--   relics, posts, found, seen      sets: relics by number, outposts and places by their
--                                   area's key, kinds of ice sold at least once
--   sold     { [kind of ice] = pieces }
--   goal, order, deal, count        where they are in Goals: the goal they are on (".": past
--                                   the last), the order, what it asks for, how much is in
--   at       when they were last here (os.time)

local Growth = {}

local floor, max, min = math.floor, math.max, math.min

--=====================================================================
-- THE WORKSHOP
--=====================================================================
-- first     what the first level costs; grows: every next one, times that
-- most      levels there are
-- says      what `level` levels of it do, in words

local MARKS = { 10, 25, 50, 75, 100, 150, 200 }       -- at each of these, twice as good

function Growth.Doubles(level)
	local n = 0
	for _, m in ipairs(MARKS) do if level >= m then n = n + 1 end end
	return 2 ^ n
end
function Growth.NextMark(level)
	for _, m in ipairs(MARKS) do if level < m then return m end end
	return nil
end

local function short(n)
	if n >= 1000 then return string.format("%.0f", n) end
	return (string.gsub(string.gsub(string.format("%.2f", n), "0+$", ""), "%.$", ""))
end
local function times(n) return "x" .. short(n) end

Growth.LEVELS = {
	{ key = "edge", label = "KEEN EDGE", icon = "pick", first = 30, grows = 1.5, most = 200, doubles = true,
		desc = "Every blow of your pick does more. With enough behind it, several pieces come off at once.",
		at = function(l) return (1 + 0.15 * l) * Growth.Doubles(l) end, says = function(v) return times(v) .. " A BLOW" end },
	{ key = "straps", label = "BIGGER STRAPS", icon = "sled", first = 80, grows = 1.85, most = 24,
		desc = "Room for one more piece of ice, on your back or your sled.",
		at = function(l) return l end, says = function(v) return "+" .. v .. " ROOM" end },
	{ key = "market", label = "BETTER PRICES", icon = "coin", first = 120, grows = 1.5, most = 200, doubles = true,
		desc = "Whatever you sell is worth more, however it was mined.",
		at = function(l) return (1 + 0.1 * l) * Growth.Doubles(l) end, says = function(v) return times(v) .. " A PIECE" end },
	{ key = "wrap", label = "WOOL WRAP", icon = "flake", first = 110, grows = 1.6, most = 20,
		desc = "The ice you carry melts slower.",
		at = function(l) return 0.95 ^ l end, says = function(v) return short(floor((1 - v) * 100 + 0.5)) .. "% SLOWER" end },
	{ key = "boots", label = "SPIKED BOOTS", icon = "arrow", first = 140, grows = 1.7, most = 20,
		desc = "You run faster, sled and all.",
		at = function(l) return 1 + 0.015 * l end, says = function(v) return "+" .. short((v - 1) * 100) .. "% SPEED" end },
	{ key = "gears", label = "OILED GEARS", icon = "gear", first = 400, grows = 1.45, most = 200,
		desc = "What your drones and bores bring in by themselves is worth more.",
		at = function(l) return 1 + 0.1 * l end, says = function(v) return times(v) .. " BY ITSELF" end },
	{ key = "arms", label = "LONG ARMS", icon = "hand", first = 60, grows = 2.1, most = 10,
		desc = "Loose ice comes to you from further off.",
		at = function(l) return l end, says = function(v) return "+" .. v .. " STUDS" end },
}
local LEVEL = {}
for _, u in ipairs(Growth.LEVELS) do LEVEL[u.key] = u end

function Growth.Level(key) return LEVEL[key] end

--=====================================================================
-- REBIRTH
--=====================================================================
-- Everything on the plot, the workshop and the money go; the buffs, the relics, the
-- outposts and what has been found stay. One buff, any of them, however often: never drawn
-- by lot.

Growth.EACH = 0.25                 -- worth more by this much for every rebirth, buff or no
-- (What each costs, and after the last of these, `grows` times the one before for ever.)
Growth.REBIRTH = { 3e7, 6e8, 1.8e10, 3e11, 4e12, 7e13, 5e15, grows = 2 }

Growth.BUFFS = {
	{ key = "value", label = "GOLDEN TOUCH", icon = "coin", each = "x1.4 on everything you sell",
		at = function(n) return 1.4 ^ n end, says = function(v) return times(v) .. " SALES" end },
	{ key = "power", label = "MIGHTY SWING", icon = "pick", each = "x1.6 on every blow",
		at = function(n) return 1.6 ^ n end, says = function(v) return times(v) .. " A BLOW" end },
	{ key = "lines", label = "OVERCLOCK", icon = "gear", each = "x1.5 on what drones and bores bring in",
		at = function(n) return 1.5 ^ n end, says = function(v) return times(v) .. " BY ITSELF" end },
	{ key = "carry", label = "BIG BACK", icon = "sled", each = "+5 room", most = 6,
		at = function(n) return 5 * n end, says = function(v) return "+" .. v .. " ROOM" end },
	{ key = "fresh", label = "STILL FROZEN", icon = "flake", each = "x1.6 on ice you bring in at least 90% whole",
		at = function(n) return 1.6 ^ n end, says = function(v) return times(v) .. " FOR FRESH ICE" end },
	{ key = "second", label = "SHATTER", icon = "star", each = "+15% chance that a blow brings twice as much down", most = 6,
		at = function(n) return min(0.15 * n, 0.9) end, says = function(v) return short(v * 100) .. "% FOR TWICE AS MUCH" end },
	{ key = "cheap", label = "BARGAIN", icon = "key", each = "12% off every button and level", most = 7,
		at = function(n) return max(0.88 ^ n, 0.4) end, says = function(v) return short(floor((1 - v) * 100 + 0.5)) .. "% OFF" end },
	{ key = "start", label = "HEAD START", icon = "rebirth", each = "begin with money: $2K, then ten times as much", most = 8,
		at = function(n) return n > 0 and 2000 * 10 ^ (n - 1) or 0 end, says = function(v) return "BEGIN WITH $" .. (v >= 1e9 and short(v / 1e9) .. "B" or v >= 1e6 and short(v / 1e6) .. "M" or short(v / 1e3) .. "K") end },
	{ key = "speed", label = "TAILWIND", icon = "arrow", each = "6% faster on your feet", most = 5,
		at = function(n) return 1 + 0.06 * n end, says = function(v) return "+" .. short((v - 1) * 100) .. "% SPEED" end },
	{ key = "away", label = "NIGHT SHIFT", icon = "clock", each = "+25% of what comes in, and 2 hours more, while you are away", most = 3,
		at = function(n) return n end, says = function(v) return (25 + 25 * v) .. "% FOR " .. (2 + 2 * v) .. " HOURS AWAY" end },
}
local BUFF = {}
for _, b in ipairs(Growth.BUFFS) do BUFF[b.key] = b end

function Growth.Buff(key) return BUFF[key] end

-- What the next one costs, with `n` behind them.
function Growth.Price(n)
	local list = Growth.REBIRTH
	n = max(floor(tonumber(n) or 0), 0) + 1
	return list[n] or floor(list[#list] * list.grows ^ (n - #list))
end

-- Can they, and with that buff? false and why.
function Growth.CanRebirth(state, cash, key)
	local b = BUFF[key]
	if not b then return false, "buff" end
	if b.most and (state.buffs[key] or 0) >= b.most then return false, "most" end
	if cash < Growth.Price(state.times) then return false, "short" end
	return true
end

-- Done: the state as it is after. (The plot and the money are the caller's to clear.)
function Growth.Rebirth(state, key)
	state.times = state.times + 1
	state.buffs[key] = (state.buffs[key] or 0) + 1
	state.levels = {}
	return Growth.Of(state, "start")
end

--=====================================================================
-- WHAT IT ALL COMES TO
--=====================================================================

Growth.RELIC = 0.05                -- worth more by this much for every relic

function Growth.New()
	return { levels = {}, buffs = {}, times = 0, relics = {}, posts = {}, found = {}, seen = {}, sold = {}, goal = nil, order = 1, count = 0, at = nil }
end

local function size(set)
	local n = 0
	for _ in pairs(set) do n = n + 1 end
	return n
end
Growth.Count = size

-- What a buff comes to with as many as they have.
function Growth.Of(state, key) return BUFF[key].at(state.buffs[key] or 0) end
function Growth.At(state, key) return LEVEL[key].at(state.levels[key] or 0) end

-- What a dollar of ice is to them, before any pass.
function Growth.Value(state)
	return Growth.Of(state, "value") * (1 + Growth.EACH * state.times) * (1 + Growth.RELIC * size(state.relics)) * Growth.At(state, "market")
end
-- ...and what a dollar the drones and bores bring is, on top of that.
function Growth.Lines(state) return Growth.Of(state, "lines") * Growth.At(state, "gears") end

Growth.CARRY = 60                  -- as much as anybody can take
Growth.SPEED = 1.75                -- and as fast as anybody goes

-- Ice.Perks as the plot gives them, with all of this on top (a new table).
function Growth.Perks(perks, state)
	local p = {}
	for k, v in pairs(perks) do p[k] = v end
	p.power = p.power * Growth.At(state, "edge") * Growth.Of(state, "power")
	p.carry = min(p.carry + Growth.At(state, "straps") + Growth.Of(state, "carry"), Growth.CARRY)
	p.melt = p.melt * Growth.At(state, "wrap")
	p.fresh = Growth.Of(state, "fresh")
	p.speed = min(p.speed * Growth.At(state, "boots") * Growth.Of(state, "speed"), Growth.SPEED)
	p.grab = Growth.At(state, "arms")
	p.second = Growth.Of(state, "second")
	return p
end

-- What something costs them.
function Growth.Off(state, price) return floor(price * Growth.Of(state, "cheap") + 0.5) end

-- The next `n` levels of it: what they cost together, and how many that is (fewer, near the
-- top; 0: there are no more).
function Growth.Cost(state, key, n)
	local u = LEVEL[key]
	if not u then return 0, 0 end
	local from = state.levels[key] or 0
	n = min(max(floor(tonumber(n) or 1), 1), u.most - from)
	local sum, off = 0, Growth.Of(state, "cheap")
	for i = 0, n - 1 do sum = sum + max(floor(u.first * u.grows ^ (from + i) * off + 0.5), 1) end
	return sum, max(n, 0)
end

-- As many as that much money buys: how many, and what they cost.
function Growth.Afford(state, key, cash)
	local u = LEVEL[key]
	if not u then return 0, 0 end
	local from, off = state.levels[key] or 0, Growth.Of(state, "cheap")
	local n, sum = 0, 0
	while from + n < u.most do
		local next_ = max(floor(u.first * u.grows ^ (from + n) * off + 0.5), 1)
		if sum + next_ > cash then break end
		n, sum = n + 1, sum + next_
	end
	return n, sum
end

--=====================================================================
-- WHILE YOU WERE AWAY
--=====================================================================

-- What came in, `seconds` gone, for somebody whose lines make `rate` a second; and for how
-- many of those seconds it counts.
function Growth.Away(state, seconds, rate)
	local n = Growth.Of(state, "away")
	seconds = tonumber(seconds) or 0
	if seconds ~= seconds then return 0, 0 end
	seconds = min(max(seconds, 0), (2 + 2 * n) * 3600)
	if seconds < 60 or not (rate > 0) then return 0, 0 end
	return floor(seconds * rate * (0.25 + 0.25 * n)), seconds
end

--=====================================================================
-- SAVED
--=====================================================================

local function whole(v, most)
	v = tonumber(v) or 0
	if v ~= v or v < 0 then return 0 end
	return min(floor(v), most or 1e9)
end

local function setOf(list, number)
	local out = {}
	for _, v in pairs(type(list) == "table" and list or {}) do
		if number then v = tonumber(v) end
		if type(v) == (number and "number" or "string") and v == v then out[v] = true end
	end
	return out
end

-- Whatever is in a save, as a state: nonsense is left out, and what is not there any more.
function Growth.Read(raw)
	local s = Growth.New()
	if type(raw) ~= "table" then return s end
	for key, level in pairs(type(raw.levels) == "table" and raw.levels or {}) do
		if LEVEL[key] then s.levels[key] = whole(level, LEVEL[key].most) end
	end
	for key, n in pairs(type(raw.buffs) == "table" and raw.buffs or {}) do
		if BUFF[key] then s.buffs[key] = whole(n, BUFF[key].most or 1000) end
	end
	s.times = whole(raw.times, 1000)
	s.relics, s.posts, s.found, s.seen = setOf(raw.relics, true), setOf(raw.posts), setOf(raw.found), setOf(raw.seen)
	for tier, n in pairs(type(raw.sold) == "table" and raw.sold or {}) do
		if type(tier) == "string" then s.sold[tier] = whole(n, 1e12) end
	end
	s.goal = type(raw.goal) == "string" and raw.goal or nil
	s.order = max(whole(raw.order, 1e6), 1)
	s.count = whole(raw.count, 1e9)
	s.deal = type(raw.deal) == "string" and #raw.deal < 40 and raw.deal or nil
	s.at = whole(raw.at, 1e11)
	if s.at == 0 then s.at = nil end
	return s
end

local function listOf(set)
	local out = {}
	for v in pairs(set) do table.insert(out, v) end
	table.sort(out)
	return out
end

function Growth.Write(s, now)
	local out = { levels = {}, buffs = {}, sold = {}, times = s.times, goal = s.goal, order = s.order, deal = s.deal, count = s.count, at = now or s.at }
	for k, v in pairs(s.levels) do out.levels[k] = v end
	for k, v in pairs(s.buffs) do out.buffs[k] = v end
	for k, v in pairs(s.sold) do out.sold[k] = v end
	out.relics, out.posts, out.found, out.seen = listOf(s.relics), listOf(s.posts), listOf(s.found), listOf(s.seen)
	return out
end

-- As attributes can hold it, and back: "edge:3,market:12" and "1,4,7".
function Growth.Pack(map)
	local out = {}
	for k, v in pairs(map) do if v ~= 0 then table.insert(out, v == true and tostring(k) or k .. ":" .. string.format("%d", v)) end end
	table.sort(out)
	return table.concat(out, ",")
end
function Growth.Unpack(text)
	local out = {}
	for part in string.gmatch(type(text) == "string" and text or "", "[^,]+") do
		local k, v = string.match(part, "^([^:]+):(%d+)$")
		if k then out[k] = tonumber(v) else out[tonumber(part) or part] = true end
	end
	return out
end

return Growth
