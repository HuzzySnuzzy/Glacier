-- tools/test_zombies_ready.lua: the Zombies lobby's ready-up (Gamemodes/
-- Zombies/Ready) outside Roblox: who has to be ready, when the countdown
-- starts, is called off and ends, solo going in at once, and companion
-- soldiers counting as ready. Run by tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_zombies_ready.lua <repo root>

local root = arg[1] or "."
local Ready = dofile(root .. "/src/ServerStorage/Packs/Zombies/Gamemodes/Zombies/Ready.luau")

local fails = 0
local function check(cond, what)
	if not cond then
		fails = fails + 1
		print("FAIL: " .. what)
	end
end

local function crowd(n)
	local out = {}
	for i = 1, n do out[i] = { name = "p" .. i, UserId = 100 + i } end
	return out
end

-- Three in four: 2 of 2, 3 of 3, 3 of 4, 4 of 5, 6 of 8.
check(Ready.Need(1) == 1, "1 player needs 1")
check(Ready.Need(2) == 2, "2 players need 2")
check(Ready.Need(3) == 3, "3 players need 3")
check(Ready.Need(4) == 3, "4 players need 3")
check(Ready.Need(5) == 4, "5 players need 4")
check(Ready.Need(8) == 6, "8 players need 6")
check(Ready.Need(4, 0.5) == 2, "half of 4 is 2")
check(Ready.Need(4, 0) == 1, "never fewer than 1")

-- Solo, nobody ready: wait. Ready: in at once.
do
	local ps = crowd(1)
	local m = { ready = {} }
	check(Ready.Tick(m, ps, 0, 0) == nil, "solo, not ready: waits")
	m.ready[ps[1]] = true
	check(Ready.Tick(m, ps, 0, 0) == "start", "solo, ready: starts at once")
	check(m.countdownAt == nil, "solo: no countdown")
end

-- Solo with a soldier: a countdown, not at once.
do
	local ps = crowd(1)
	local m = { ready = {} }
	check(Ready.Tick(m, ps, 1, 0) == nil, "soldiers alone never start it")
	m.ready[ps[1]] = true
	check(Ready.Tick(m, ps, 1, 5) == "changed", "solo + soldier, ready: countdown starts")
	check(m.countdownAt == 15, "countdown ends 10 seconds on")
	check(Ready.Tick(m, ps, 1, 9) == nil, "mid countdown: nothing")
	check(Ready.Tick(m, ps, 1, 15) == "start", "countdown over: starts")
end

-- Four players: three ready starts the countdown; one calling it off stops it.
do
	local ps = crowd(4)
	local m = { ready = {} }
	m.ready[ps[1]], m.ready[ps[2]] = true, true
	check(Ready.Tick(m, ps, 0, 0) == nil, "2 of 4: waits")
	m.ready[ps[3]] = true
	check(Ready.Tick(m, ps, 0, 1) == "changed", "3 of 4: countdown")
	m.ready[ps[2]] = nil
	check(Ready.Tick(m, ps, 0, 2) == "changed", "back to 2 of 4: called off")
	check(m.countdownAt == nil, "called off: no countdown")
	check(Ready.Tick(m, ps, 0, 3) == nil, "still 2 of 4: nothing")
end

-- Someone joining mid countdown so too few are ready calls it off; someone
-- ready leaving is dropped.
do
	local ps = crowd(3)
	local m = { ready = {} }
	for _, p in ipairs(ps) do m.ready[p] = true end
	check(Ready.Tick(m, ps, 0, 0) == "changed", "3 of 3: countdown")
	local more = crowd(5)
	more[1], more[2], more[3] = ps[1], ps[2], ps[3]
	check(Ready.Tick(m, more, 0, 1) == "changed", "3 of 5 after two join: called off")
	local fewer = { ps[1], ps[2] }
	Ready.Tick(m, fewer, 0, 2)
	check(m.ready[ps[3]] == nil, "a player who left is no longer ready")
end

-- Soldiers count as ready: 2 players + 2 soldiers, 1 player ready is 3 of 4.
do
	local ps = crowd(2)
	local m = { ready = {} }
	m.ready[ps[1]] = true
	check(Ready.Tick(m, ps, 2, 0) == "changed", "1 of 2 players + 2 soldiers: countdown")
	local s = Ready.Status(m.ready, ps, 2)
	check(s.ready == 3 and s.total == 4 and s.need == 3, "status counts soldiers")
end

-- What the lobby is sent.
do
	local ps = crowd(3)
	local m = { ready = {}, countdownAt = 20 }
	m.ready[ps[3]], m.ready[ps[1]] = true, true
	local ids, left = Ready.Publish(m, 14, function(p) return p.UserId end)
	check(#ids == 2 and ids[1] == 101 and ids[2] == 103, "publish: the ready players' ids, sorted")
	check(left == 6, "publish: seconds left")
	local _, none = Ready.Publish({ ready = {} }, 0, function(p) return p.UserId end)
	check(none == nil, "publish: no countdown")
end

-- A countdown of 0: in as soon as enough are ready.
do
	local ps = crowd(2)
	local m = { ready = {} }
	m.ready[ps[1]], m.ready[ps[2]] = true, true
	check(Ready.Tick(m, ps, 0, 0, 0) == "start", "countdown 0: starts at once")
end

print(("zombies ready: %d failures"):format(fails))
os.exit(fails == 0 and 0 or 1)
