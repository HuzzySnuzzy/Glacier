-- ModuleScript: Rules (Multiplayer/Gamemodes/TeamDeathmatch/Core)
--
-- THE RULES OF THE MULTIPLAYER MODES, as sums on plain numbers and tables:
-- who holds a point, when a flag turns, who won a round, which spawn is
-- safest. No Roblox in here, so tools/test_multiplayer.lua plays them
-- through; Core does the rest (bodies, clocks, what is said to whom).
--
-- Teams are names ("CT", "T"). Plain Lua 5.1.

local Rules = {}

-- What each mode is, and its own numbers (a server's mp_scorelimit,
-- mp_timelimit and mp_respawndelay go over them).
--   score    what wins it          time     minutes (a round's, in rounds)
--   respawn  seconds dead before you may come back in (mp_respawnauto: by
--            yourself)             rounds   one life a round
Rules.MODES = {
	TeamDeathmatch = {
		label = "TEAM DEATHMATCH", short = "TDM", teams = true, score = 75, time = 10, respawn = 3,
		goal = "Kill the enemy team", needs = {},
	},
	FreeForAll = {
		label = "FREE FOR ALL", short = "FFA", teams = false, score = 30, time = 10, respawn = 2,
		goal = "Everyone for themselves: most kills wins", needs = {},
	},
	Hardpoint = {
		label = "HARDPOINT", short = "HP", teams = true, score = 250, time = 8, respawn = 4,
		goal = "Hold the hardpoint. It moves", needs = { "mp_hardpoint" },
	},
	Domination = {
		label = "DOMINATION", short = "DOM", teams = true, score = 200, time = 15, respawn = 4,
		goal = "Capture the flags and keep them", needs = { "mp_flag" },
	},
	SearchAndDestroy = {
		label = "SEARCH AND DESTROY", short = "S&D", teams = true, score = 4, time = 2.5, respawn = 0, rounds = true, swap = 3,
		goal = "Attackers plant the bomb, defenders stop it. One life a round", needs = { "mp_bombsite" },
	},
}

-- What things are worth to the one who did them.
Rules.POINTS = {
	kill = 100, headshot = 25, assist = 40, hold = 10, capture = 200, neutral = 100,
	plant = 200, defuse = 250, carrier = 50,
}

--=====================================================================
-- ZONES
--=====================================================================

-- Is something at (x, y, z) -- in the part's own space -- in a zone of this
-- size: over its floor, and at least ten studs up from it whatever its
-- height, a little slack round the edge.
local SLACK, UP = 1, 10
function Rules.Inside(x, y, z, sx, sy, sz)
	if math.abs(x) > sx / 2 + SLACK or math.abs(z) > sz / 2 + SLACK then return false end
	local floor = -sy / 2
	return y >= floor - 3 and y <= floor + math.max(sy, UP)
end

-- Who holds a place with these on it ({ [team] = how many }): a team,
-- "contested", or nil for nobody.
function Rules.Holder(counts)
	local who = nil
	for team, n in pairs(counts) do
		if n > 0 then
			if who then return "contested" end
			who = team
		end
	end
	return who
end

-- THE HARDPOINT for `dt` seconds with `counts` on it: who holds it now, and
-- the whole points they made (parts of a second carry over in hp.part).
function Rules.StepHardpoint(hp, counts, dt)
	local now = Rules.Holder(counts)
	hp.contested = now == "contested"
	if hp.contested then return hp.owner, 0 end
	if now ~= hp.owner then
		hp.owner, hp.part = now, 0
	end
	if not now then return nil, 0 end
	hp.part = (hp.part or 0) + dt
	local whole = math.floor(hp.part + 1e-6)
	hp.part = hp.part - whole
	return now, whole
end

-- A FLAG for `dt` seconds with `counts` on it. flag: owner (a team or nil),
-- taking (who is on it), p (0 to 1: how far the turn has got). Someone
-- else's flag comes down first, then goes up as yours: `seconds` each, one
-- person; two are twice as quick, three or more three times. Left alone it
-- goes back. Returns "neutral" (it came down) or "captured", and by whom.
function Rules.StepFlag(flag, counts, dt, seconds)
	flag.p = flag.p or 0
	local now = Rules.Holder(counts)
	flag.contested = now == "contested"
	if flag.contested then return nil end
	local step = dt / math.max(seconds or 8, 0.1)
	if not now or now == flag.owner then
		-- Its own team on it puts it right twice as fast as leaving it does.
		flag.p = math.max(flag.p - step * (now and 2 or 1), 0)
		if flag.p <= 0 then flag.taking = nil end
		return nil
	end
	if flag.taking ~= now then
		-- Another team's go at it: from the start.
		flag.taking, flag.p = now, 0
	end
	flag.p = flag.p + step * math.min(counts[now], 3)
	if flag.p < 1 then return nil end
	flag.p = 0
	if flag.owner then
		flag.owner = nil
		return "neutral", now
	end
	flag.owner, flag.taking = now, nil
	return "captured", now
end

-- Flags held by each team: { [team] = n }.
function Rules.Flags(flags)
	local out = {}
	for _, f in ipairs(flags) do
		if f.owner then out[f.owner] = (out[f.owner] or 0) + 1 end
	end
	return out
end

--=====================================================================
-- WINNING
--=====================================================================

-- The match: { { name, score }, ... } against the limit (0: none) and the
-- clock. Returns the winner's name, "draw", or nil to play on.
function Rules.Winner(sides, limit, timeUp)
	local best, second = nil, nil
	for _, s in ipairs(sides) do
		if not best or s.score > best.score then
			best, second = s, best
		elseif not second or s.score > second.score then
			second = s
		end
	end
	local reached = limit > 0 and best ~= nil and best.score >= limit
	if not (reached or timeUp) then return nil end
	if not best or (second and second.score == best.score) then return "draw" end
	return best.name
end

Rules.TIME_UP = "Time ran out"

-- A SEARCH AND DESTROY ROUND as it stands: "attackers" or "defenders" and
-- why, or nil to play on. A side counts as wiped out only if it had anyone.
--   attackers, defenders     how many began it
--   aliveA, aliveD           how many are left
--   planted, exploded, defused, timeUp
function Rules.Round(r)
	if r.exploded then return "attackers", "The target was destroyed" end
	if r.defused then return "defenders", "The bomb was defused" end
	if r.defenders > 0 and r.aliveD <= 0 then return "attackers", "The defenders were eliminated" end
	if r.planted then return nil end
	if r.attackers > 0 and r.aliveA <= 0 then return "defenders", "The attackers were eliminated" end
	if r.timeUp then return "defenders", Rules.TIME_UP end
	return nil
end

-- Have the sides changed over, with this many rounds behind them?
function Rules.Swapped(played, every)
	if not every or every <= 0 then return false end
	return math.floor(played / every) % 2 == 1
end

--=====================================================================
-- TEAMS
--=====================================================================

-- Which side somebody new goes on: the smaller, then the one behind, then
-- the first (roll 0 to 1 decides a dead heat).
function Rules.PickTeam(names, counts, scores, roll)
	local best, ties = nil, {}
	for _, name in ipairs(names) do
		local n, s = counts[name] or 0, scores and scores[name] or 0
		if not best or n < best.n or (n == best.n and s < best.s) then
			best, ties = { n = n, s = s }, { name }
		elseif n == best.n and s == best.s then
			table.insert(ties, name)
		end
	end
	return ties[math.min(math.floor((roll or 0) * #ties) + 1, #ties)]
end

-- A PARTY'S SIDE, for one of it who comes in: where the others of it are. mates:
-- { [side] = how many of them }, counts: everyone, room: the most a side holds.
-- nil: there are none, or there is no room; as anybody else, then.
function Rules.PartySide(names, mates, counts, room)
	local best = nil
	for _, name in ipairs(names) do
		if (mates[name] or 0) > (best and mates[best] or 0) and (counts[name] or 0) < room then best = name end
	end
	return best
end

-- MAKING THEM EVEN: { { id, team, at (when they came), party }, ... } -> { [id] =
-- the side to move to }: those of one party (the same `party`) on one side first,
-- `room` on a side allowing; then the last to come go over, those by themselves
-- before a whole party. No more than one apart after, unless a party makes it so.
function Rules.Balance(list, a, b, room)
	room = room or math.huge
	local on, side, n, parties, order = { [a] = 0, [b] = 0 }, {}, 0, {}, {}
	local units = {}      -- those who go together: { at, side, ids }
	for _, p in ipairs(list) do
		if on[p.team] then
			on[p.team], side[p.id], n = on[p.team] + 1, p.team, n + 1
			local unit = p.party and parties[p.party]
			if not unit then
				unit = { at = p.at or 0, ids = {}, n = n, [a] = 0, [b] = 0 }
				table.insert(units, unit)
				if p.party then parties[p.party] = unit end
			end
			table.insert(unit.ids, p.id)
			unit.at = math.max(unit.at, p.at or 0)
			unit[p.team] = unit[p.team] + 1
		end
	end
	local moves = {}
	local function move(unit, to)
		for _, id in ipairs(unit.ids) do
			if side[id] ~= to then
				on[side[id]], on[to] = on[side[id]] - 1, on[to] + 1
				side[id], moves[id] = to, to
			end
		end
		unit.side = to
	end
	for _, unit in ipairs(units) do
		if unit[a] > 0 and unit[b] > 0 then
			local to = (unit[a] > unit[b] or unit[a] == unit[b] and on[a] <= on[b]) and a or b
			local other = to == a and b or a
			if on[to] + unit[other] <= room then move(unit, to) end      -- (else apart, and left as they are)
		else
			unit.side = unit[a] > 0 and a or b
		end
	end
	table.sort(units, function(x, y)
		if #x.ids ~= #y.ids then return #x.ids < #y.ids end
		if x.at ~= y.at then return x.at > y.at end
		return x.n < y.n
	end)
	while math.abs(on[a] - on[b]) > 1 do
		local big, small = a, b
		if on[b] > on[a] then big, small = b, a end
		local apart, best, left = on[big] - on[small], nil, nil
		for _, unit in ipairs(units) do
			local after = math.abs(apart - 2 * #unit.ids)
			if unit.side == big and after < (left or apart) and on[small] + #unit.ids <= room then
				best, left = unit, after
				-- (A party only when nobody by themselves is left to go.)
				if #unit.ids == 1 then break end
			end
		end
		if not best then break end
		move(best, small)
	end
	for id, to in pairs(moves) do
		for _, p in ipairs(list) do if p.id == id and p.team == to then moves[id] = nil end end
	end
	return moves
end

--=====================================================================
-- SPAWNS
--=====================================================================

local function apart(a, b)
	local x, y, z = a.x - b.x, a.y - b.y, a.z - b.z
	return math.sqrt(x * x + y * y + z * z)
end

-- HOW GOOD a spawn is right now (more is better). spot: x, y, z, side (whose
-- it is, or nil), used (when it was last), seen (an enemy can see it), hot
-- (it is in the middle of an objective). now: the time.
--   first   the start of a match: your own side, whatever else
function Rules.SpawnScore(spot, side, friends, enemies, now, first)
	local score = 0
	if spot.side ~= nil then
		if spot.side == side then
			score = score + (first and 1000 or 20)
		elseif first then
			score = score - 1000
		end
	end
	local near = math.huge
	for _, e in ipairs(enemies) do near = math.min(near, apart(spot, e)) end
	if near < math.huge then
		score = score + math.min(near, 140)
		if near < 50 then score = score - (50 - near) * 4 end
	else
		score = score + 140
	end
	if spot.seen then score = score - 90 end
	if spot.hot then score = score - 70 end
	local mate = math.huge
	for _, f in ipairs(friends) do mate = math.min(mate, apart(spot, f)) end
	if mate < 4 then
		score = score - 300        -- someone is standing on it
	elseif mate < 80 then
		score = score + 25 * (1 - mate / 80)
	end
	if spot.used and now - spot.used < 4 then score = score - 60 * (1 - (now - spot.used) / 4) end
	return score
end

-- The best of them (roll(): 0 to 1, a little luck so it is not always the
-- same one). Returns its index and score.
function Rules.PickSpawn(spots, side, friends, enemies, now, first, roll)
	local best, at = nil, nil
	for i, spot in ipairs(spots) do
		local s = Rules.SpawnScore(spot, side, friends, enemies, now, first) + (roll and roll() or 0) * 14
		if not best or s > best then best, at = s, i end
	end
	return at, best
end

--=====================================================================
-- WORDS
--=====================================================================

-- "2:05".
function Rules.Clock(seconds)
	seconds = math.max(math.ceil((tonumber(seconds) or 0) - 0.001), 0)
	return ("%d:%02d"):format(math.floor(seconds / 60), seconds % 60)
end

-- What the server browser says of a match: "34 - 28", "ROUND 3   2 - 1".
function Rules.Status(phase, sides, round)
	if phase == "waiting" then return "WAITING FOR PLAYERS" end
	if phase == "over" then return "MATCH OVER" end
	if #sides == 2 then
		return ("%s%d - %d"):format(round and ("ROUND %d   "):format(round) or "", sides[1].score, sides[2].score)
	end
	local best = 0
	for _, s in ipairs(sides) do best = math.max(best, s.score) end
	return ("LEADER ON %d"):format(best)
end

-- Is it nearly over (nobody new is sent to it)?
function Rules.Late(sides, limit, left, total)
	for _, s in ipairs(sides) do
		if limit > 0 and s.score >= limit * 0.85 then return true end
	end
	return total ~= nil and total > 0 and left ~= nil and left < math.min(total * 0.15, 60)
end

return Rules
