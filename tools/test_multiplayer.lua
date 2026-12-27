-- tools/test_multiplayer.lua: the Multiplayer pack's rules (its Core's Rules
-- module): zones held and contested, flags turning, rounds and matches won,
-- teams made even, spawns picked. Run: lua5.1 tools/test_multiplayer.lua .
local root = arg and arg[1] or "."
local Rules = dofile(root .. "/src/ServerStorage/Packs/Multiplayer/Gamemodes/TeamDeathmatch/Core/Rules.luau")

local bad, n = 0, 0
local function check(ok, what)
	n = n + 1
	if not ok then
		bad = bad + 1
		print("FAIL: " .. what)
	end
end
local function near(a, b) return math.abs(a - b) < 1e-6 end

-- Zones: a 20 x 1 x 20 plate on the floor counts ten studs up.
check(Rules.Inside(0, 3, 0, 20, 1, 20), "standing on a thin plate is in it")
check(Rules.Inside(10.5, 3, 0, 20, 1, 20), "a toe over the edge still counts")
check(not Rules.Inside(12, 3, 0, 20, 1, 20), "two studs off does not")
check(not Rules.Inside(0, 14, 0, 20, 1, 20), "the floor above does not")
check(Rules.Inside(0, 14, 0, 20, 30, 20), "unless the zone is that tall")
check(not Rules.Inside(0, -6, 0, 20, 1, 20), "nor the one below")

check(Rules.Holder({}) == nil and Rules.Holder({ CT = 0, T = 0 }) == nil, "nobody holds an empty place")
check(Rules.Holder({ CT = 2, T = 0 }) == "CT", "one team alone holds it")
check(Rules.Holder({ CT = 2, T = 1 }) == "contested", "both on it: contested")

-- Hardpoint.
do
	local hp, total = {}, 0
	for _ = 1, 50 do
		local _, add = Rules.StepHardpoint(hp, { CT = 1 }, 0.1)
		total = total + add
	end
	check(total == 5, "five seconds held is five points, got " .. total)
	local _, add = Rules.StepHardpoint(hp, { CT = 3, T = 1 }, 5)
	check(add == 0 and hp.contested and hp.owner == "CT", "contested: no points, still theirs")
	_, add = Rules.StepHardpoint(hp, { T = 1 }, 1)
	check(hp.owner == "T" and add == 1 and not hp.contested, "the other team alone takes it at once")
	Rules.StepHardpoint(hp, {}, 1)
	check(hp.owner == nil, "left, it is nobody's")
end

-- Flags.
do
	local f = {}
	local got = nil
	local t = 0
	while not got and t < 30 do
		got = Rules.StepFlag(f, { CT = 1 }, 0.1, 8)
		t = t + 0.1
	end
	check(got == "captured" and f.owner == "CT" and math.abs(t - 8) < 0.25, "a free flag is one person's in eight seconds, was " .. t)
	-- An enemy's comes down first.
	got, t = nil, 0
	local seen = {}
	while f.owner ~= "T" and t < 40 do
		got = Rules.StepFlag(f, { T = 2 }, 0.1, 8)
		if got then table.insert(seen, got) end
		t = t + 0.1
	end
	check(seen[1] == "neutral" and seen[2] == "captured" and #seen == 2, "down first, then up")
	check(math.abs(t - 8) < 0.4, "two people: twice as quick, was " .. t)
	-- Contested: nothing moves.
	f = { owner = "T", taking = "CT", p = 0.5 }
	Rules.StepFlag(f, { CT = 1, T = 1 }, 1, 8)
	check(f.p == 0.5 and f.contested, "contested holds it where it is")
	Rules.StepFlag(f, {}, 1, 8)
	check(near(f.p, 0.375) and not f.contested, "left alone it goes back")
	Rules.StepFlag(f, { T = 1 }, 1, 8)
	check(near(f.p, 0.125), "its own team puts it right quicker")
	Rules.StepFlag(f, { T = 1 }, 1, 8)
	check(f.p == 0 and f.taking == nil, "and it is whole again")
	-- Someone else's half done work is not yours.
	f = { taking = "T", p = 0.9 }
	Rules.StepFlag(f, { CT = 1 }, 0.1, 8)
	check(f.taking == "CT" and f.p < 0.1, "a new team starts from nothing")
	local many = { p = 0 }
	Rules.StepFlag(many, { CT = 9 }, 1, 8)
	check(near(many.p, 3 / 8), "nine are no quicker than three")
	local held = Rules.Flags({ { owner = "CT" }, { owner = "CT" }, { owner = "T" }, {} })
	check(held.CT == 2 and held.T == 1, "flags counted")
end

-- Matches.
do
	local function sides(a, b) return { { name = "CT", score = a }, { name = "T", score = b } } end
	check(Rules.Winner(sides(74, 20), 75, false) == nil, "one short: play on")
	check(Rules.Winner(sides(75, 20), 75, false) == "CT", "the limit wins it")
	check(Rules.Winner(sides(20, 21), 75, true) == "T", "ahead when time runs out wins it")
	check(Rules.Winner(sides(21, 21), 75, true) == "draw", "level: a draw")
	check(Rules.Winner(sides(75, 75), 75, false) == "draw", "both at once: a draw")
	check(Rules.Winner(sides(999, 0), 0, false) == nil, "no limit: only the clock")
	check(Rules.Winner({}, 30, true) == "draw", "nobody there: a draw")
	check(Rules.Winner({ { name = "a", score = 3 }, { name = "b", score = 9 }, { name = "c", score = 5 } }, 30, true) == "b", "the best of three")
end

-- Rounds.
do
	local function r(over)
		local out = { attackers = 3, defenders = 3, aliveA = 3, aliveD = 3 }
		for k, v in pairs(over) do out[k] = v end
		return (Rules.Round(out))
	end
	check(r({}) == nil, "a round goes on")
	check(r({ aliveA = 0 }) == "defenders", "attackers gone: defenders")
	check(r({ aliveA = 0, planted = true }) == nil, "not once it is planted")
	check(r({ aliveD = 0 }) == "attackers", "defenders gone: attackers")
	check(r({ aliveD = 0, planted = true }) == "attackers", "planted or not")
	check(r({ timeUp = true }) == "defenders", "time is the defenders'")
	check(r({ timeUp = true, planted = true }) == nil, "a planted bomb has its own clock")
	check(r({ exploded = true, aliveA = 0 }) == "attackers", "bang")
	check(r({ defused = true, aliveD = 0 }) == "defenders", "defused with the last of them dead")
	check(r({ defenders = 0, aliveD = 0 }) == nil, "an empty side was not wiped out (one player looking round)")
	check(r({ aliveA = 0, aliveD = 0 }) == "attackers", "both gone at once, no bomb: somebody wins")
	check(not Rules.Swapped(2, 3) and Rules.Swapped(3, 3) and Rules.Swapped(5, 3) and not Rules.Swapped(6, 3), "sides change every three rounds")
	check(not Rules.Swapped(9, 0), "or never")
end

-- Teams.
do
	local names = { "CT", "T" }
	check(Rules.PickTeam(names, { CT = 3, T = 2 }, nil, 0) == "T", "the smaller side")
	check(Rules.PickTeam(names, { CT = 2, T = 2 }, { CT = 10, T = 30 }, 0) == "CT", "level: the one behind")
	check(Rules.PickTeam(names, {}, nil, 0) == "CT" and Rules.PickTeam(names, {}, nil, 0.99) == "T", "a dead heat: luck")
	check(Rules.PickTeam(names, {}, nil, 1) == "T", "luck of exactly one is still a side")
	local list = {}
	for i = 1, 5 do table.insert(list, { id = i, team = "CT", at = i }) end
	table.insert(list, { id = 6, team = "T", at = 6 })
	local moves = Rules.Balance(list, "CT", "T")
	check(moves[5] == "T" and moves[4] == "T" and moves[3] == nil and moves[1] == nil, "five and one: the last two to come move")
	check(next(Rules.Balance({ list[1], list[2], list[6] }, "CT", "T")) == nil, "two and one is even enough")
	check(next(Rules.Balance({}, "CT", "T")) == nil, "nobody to move")
	-- PARTIES
	check(Rules.PartySide(names, { CT = 0, T = 2 }, { CT = 1, T = 4 }, 6) == "T", "one of a party: where the others are")
	check(Rules.PartySide(names, { CT = 0, T = 2 }, { CT = 1, T = 6 }, 6) == nil and Rules.PartySide(names, { CT = 0, T = 0 }, {}, 6) == nil, "no room there, or none of them: as anybody")
	check(Rules.PartySide(names, { CT = 1, T = 3 }, { CT = 1, T = 3 }, 6) == "T", "apart: where most of them are")
	local function play(text, room)
		-- "CT:a1 a2 x,T:y": a1 and a2 are of party a; the later named came later
		local who, sides, n = {}, {}, 0
		for side, them in text:gmatch("(%a+):([^,]*)") do
			for id in them:gmatch("%S+") do
				n = n + 1
				local party = id:match("^(%a)%d$")
				table.insert(who, { id = id, team = side, at = n, party = party })
				sides[id] = side
			end
		end
		for id, to in pairs(Rules.Balance(who, "CT", "T", room)) do
			check(sides[id] ~= to, "moved to where they were: " .. id)
			sides[id] = to
		end
		local out = { CT = {}, T = {} }
		for _, p in ipairs(who) do table.insert(out[sides[p.id]], p.id) end
		return table.concat(out.CT, " ") .. " | " .. table.concat(out.T, " ")
	end
	check(play("CT:a1 a2 x y,T:z") == "a1 a2 x | y z", "the last by themselves goes, not one of a party")
	check(play("CT:a1 a2 a3 x,T:") == "a1 a2 a3 | x", "two over, and nobody left but the party: it stays together")
	check(play("CT:a1 a2 b1 b2,T:") == "a1 a2 | b1 b2", "two parties on one side: one of them goes, whole")
	check(play("CT:a1 a2 a3 a4 a5,T:") == "a1 a2 a3 a4 a5 | ", "a party alone is not broken up")
	check(play("CT:a1 x y,T:a2 a3 z") == "x y | a1 a2 a3 z" or play("CT:a1 x y,T:a2 a3 z") == "x y z | a1 a2 a3", "one apart from the rest goes to them: " .. play("CT:a1 x y,T:a2 a3 z"))
	check(play("CT:a1 a2 x,T:a3 y z", 3) == "a1 a2 x | a3 y z", "no room for all of them on one side: left as they are")
	-- However they are dealt out: never less even than a party makes it, and no party broken up.
	math.randomseed(7)
	for _ = 1, 400 do
		local who, sides = {}, { CT = 0, T = 0 }
		for i = 1, math.random(2, 12) do
			local party = math.random() < 0.5 and math.random(1, 3) or nil
			who[i] = { id = i, at = i, team = party and (party == 2 and "T" or "CT") or names[math.random(2)], party = party }
		end
		local moves, where = Rules.Balance(who, "CT", "T", 12), {}
		for _, p in ipairs(who) do
			local side = moves[p.id] or p.team
			sides[side] = sides[side] + 1
			if p.party then
				check(where[p.party] == nil or where[p.party] == side, "a party apart")
				where[p.party] = side
			end
		end
		local apart, lone = math.abs(sides.CT - sides.T), false
		for _, p in ipairs(who) do
			if not p.party and (moves[p.id] or p.team) == (sides.CT > sides.T and "CT" or "T") then lone = true end
		end
		check(apart < 2 or not lone, "two apart with somebody by themselves left to go")
	end
end

-- Spawns.
do
	local function p(x, z) return { x = x, y = 0, z = z } end
	local spots = {
		{ x = 0, y = 0, z = 0, side = "CT" }, { x = 10, y = 0, z = 0, side = "CT" },
		{ x = 200, y = 0, z = 0, side = "T" }, { x = 100, y = 0, z = 80 },
	}
	check(spots[Rules.PickSpawn(spots, "CT", {}, {}, 0, true)].side == "CT", "the match starts on your own side")
	check(spots[Rules.PickSpawn(spots, "CT", {}, { p(5, 0) }, 0, true)].side == "CT", "even with one of them there")
	local i = Rules.PickSpawn(spots, "CT", {}, { p(5, 5) }, 0, false)
	check(spots[i].side ~= "CT", "later, not on top of an enemy")
	i = Rules.PickSpawn(spots, "CT", {}, { p(195, 0) }, 0, false)
	check(spots[i].side == "CT", "nor on theirs when they are home")
	i = Rules.PickSpawn({ p(0, 0), p(12, 0) }, "CT", { p(0, 1) }, {}, 0, false)
	check(i == 2, "not where a teammate stands")
	local a, b = p(0, 0), p(12, 0)
	a.used = 10
	check(Rules.PickSpawn({ a, b }, "CT", {}, {}, 11, false) == 2, "not the one just used")
	a.used = nil
	a.seen = true
	check(Rules.PickSpawn({ a, b }, "CT", {}, { p(6, 200) }, 11, false) == 2, "not one an enemy can see")
	a.seen, a.hot = nil, true
	check(Rules.PickSpawn({ a, b }, "CT", {}, { p(6, 200) }, 11, false) == 2, "nor in the middle of the hardpoint")
	check(Rules.PickSpawn({}, "CT", {}, {}, 0, false) == nil, "no spawns: none")
	-- Every spot bad: still one.
	check(Rules.PickSpawn({ p(0, 0) }, "CT", { p(0, 0) }, { p(0, 1) }, 0, false) == 1, "somewhere rather than nowhere")
end

-- Words.
check(Rules.Clock(125) == "2:05" and Rules.Clock(0) == "0:00" and Rules.Clock(-4) == "0:00" and Rules.Clock(59.2) == "1:00", "clocks")
check(Rules.Status("live", { { score = 34 }, { score = 28 } }) == "34 - 28", "the browser's word")
check(Rules.Status("live", { { score = 2 }, { score = 1 } }, 4) == "ROUND 4   2 - 1", "with the round")
check(Rules.Status("live", { { score = 2 }, { score = 9 }, { score = 1 } }) == "LEADER ON 9", "free for all")
check(Rules.Late({ { score = 70 } }, 75, 500, 600) and not Rules.Late({ { score = 20 } }, 75, 500, 600), "nearly won is late")
check(Rules.Late({ { score = 20 } }, 75, 50, 600) and not Rules.Late({ { score = 20 } }, 0, nil, nil), "nearly out of time too; no clock never")
for name, mode in pairs(Rules.MODES) do
	check(mode.label and mode.short and mode.goal and mode.score > 0 and mode.time > 0 and mode.respawn >= 0, name .. " is complete")
end

print(("multiplayer: %d checks, %d failed"):format(n, bad))
os.exit(bad == 0 and 0 or 1)
