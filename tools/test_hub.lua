-- tools/test_hub.lua: the hub's rules (GlacierModules/HubLogic): seats kept
-- and given up, who is sent where, what the browser says, and what is left
-- of a custom game a player made up. Run: lua5.1 tools/test_hub.lua .
local root = arg and arg[1] or "."
local Hub = dofile(root .. "/src/ReplicatedStorage/GlacierModules/HubLogic.luau")

local bad, n = 0, 0
local function check(ok, what)
	n = n + 1
	if not ok then
		bad = bad + 1
		print("FAIL: " .. what)
	end
end

local NOW = 1000
local function entry(over)
	local e = { kind = "official", game = "mp", mode = "TeamDeathmatch", map = "A", n = 4, x = 12, v = 7, at = NOW }
	for k, v in pairs(over or {}) do e[k] = v end
	return e
end

-- Seats.
do
	local e = entry({ n = 10 })
	check(Hub.Free(e, NOW) == 2, "12 seats, 10 in: 2 free")
	local held, why = Hub.Hold(e, { 1, 2 }, NOW)
	check(held and Hub.Free(held, NOW) == 0, "two held: none free")
	check(e.holds == nil, "the entry given is left alone")
	check(Hub.Hold(held, { 3 }, NOW) == nil, "a third has no seat")
	_, why = Hub.Hold(held, { 3 }, NOW)
	check(why == "full", "and is told it is full")
	check(Hub.Hold(held, { 2 }, NOW) ~= nil, "one of the two asking again keeps their own")
	check(Hub.Free(held, NOW + Hub.HOLD + 1) == 2, "seats nobody came for are free again")
	check(Hub.Hold(held, { 3 }, NOW + Hub.HOLD + 1) ~= nil, "and can be held by others")
	check(Hub.Hold(entry({ shut = true }), { 1 }, NOW) == nil, "not on a server that is closing")
	check(Hub.Hold(nil, { 1 }, NOW) == nil, "nor on one that is gone")
	check(Hub.Hold(entry({ n = 11 }), { 1, 2 }, NOW) == nil, "two together need two seats")
	-- The server's own word: the arrived give up their hold, the others keep it.
	local beat = Hub.Beat(held, entry({ n = 11 }), { [1] = true }, NOW + 5)
	check(beat.holds["1"] == nil and beat.holds["2"] ~= nil, "one came, the other is on the way")
	check(Hub.Free(beat, NOW + 5) == 0 and beat.at == NOW + 5, "11 in, one coming: full")
	check(next(Hub.Beat(nil, entry(), {}, NOW).holds) == nil, "a first word has nobody coming")
end

-- Finding one.
do
	local list = {
		{ key = "empty", value = entry({ n = 0 }) },
		{ key = "busy", value = entry({ n = 9, map = "B" }) },
		{ key = "some", value = entry({ n = 5 }) },
		{ key = "full", value = entry({ n = 12 }) },
		{ key = "old", value = entry({ n = 8, v = 6 }) },
		{ key = "late", value = entry({ n = 8, late = true }) },
		{ key = "shut", value = entry({ n = 8, shut = true }) },
		{ key = "gone", value = entry({ n = 8, at = NOW - Hub.LIFE - 1 }) },
	}
	local function keys(want)
		local out = {}
		for _, item in ipairs(Hub.Pick(list, want, NOW)) do table.insert(out, item.key) end
		return table.concat(out, " ")
	end
	check(keys({ version = 7 }) == "busy some empty", "the fullest with room first: " .. keys({ version = 7 }))
	check(keys({ version = 7, maps = { A = true } }) == "some empty", "kept to the maps ticked")
	check(keys({ version = 7, maps = { C = true } }) == "", "none on a map nobody plays")
	check(keys({ version = 7, avoid = { busy = true } }) == "some empty", "not back to the one just left")
	check(keys({ version = 7, seats = 5 }) == "some empty", "five together need five seats")
	check(Hub.SortKey(list[4].value, NOW) == -1, "a full one goes last in the list")
	check(Hub.SortKey(list[6].value, NOW) < Hub.SortKey(list[3].value, NOW), "a game far on goes under one that is not")
end

-- Who may come in.
do
	local yes, no = function() return true end, function() return false end
	check(Hub.MayJoin(entry(), 5, no) == true, "anyone into an official game")
	-- A teleport that did not start.
	local function after(...) local wait, why = Hub.AfterFail(...) return wait or why end
	check(after("Failure", 1) == 1.5 and after("Failure", 2) == 4 and after("Failure", 3) == 8 and type(after("Failure", 4)) == "string", "tried again a few times, longer apart, then told")
	check(after("Flooded", 1) == 15 and type(after("Flooded", 4)) == "string", "too many at once: a good while")
	check(after("IsTeleporting", 1) == 6 and string.find(after("IsTeleporting", 2), "Close Roblox", 1, true) ~= nil, "stuck on an earlier one: told to restart Roblox, not tried on and on")
	check(after("GameFull", 1) == "That game is full" and after("GameEnded", 1) == "That game is over" and after("GameFull", 1, true) == 1.5, "full or over: said at once; home is another server")
	check(type(after("Unauthorized", 1, true)) == "string", "not let in: not tried again")
	local c = entry({ kind = "custom", hid = 9, join = "friends" })
	check(Hub.MayJoin(c, 5, yes) == true, "a friend into a friends' game")
	check(Hub.MayJoin(c, 5, no) == false, "not a stranger")
	check(Hub.MayJoin(c, 9, no) == true, "its host, always")
	c.join = "none"
	check(Hub.MayJoin(c, 5, yes) == false, "nobody into a closed one")
	check(Hub.Listed(c, 7, NOW) == false, "which is not listed")
	check(Hub.Live(c, 7, NOW) and not Hub.Live(c, 7, NOW + Hub.LIFE + 60), "but it is going, for a friend to see, until it is heard of no more")
	c.join = "all"
	check(Hub.MayJoin(c, 5, no) and Hub.Listed(c, 7, NOW), "an open one is, and takes anyone")
	check(Hub.MayJoin(nil, 5, yes) == false, "nor into one that is over")
	check(Hub.MayJoin({ kind = "custom", join = "none", hid = 9, pass = "abc" }, 5, no, "abc") and not Hub.MayJoin({ kind = "custom", join = "none", hid = 9, pass = "abc" }, 5, no, "abd")
		and not Hub.MayJoin({ kind = "custom", join = "none", hid = 9 }, 5, no, nil) and not Hub.MayJoin({ kind = "custom", join = "none", hid = 9, pass = "abc", shut = true }, 5, no, "abc"), "its host's invite opens a closed one, while it goes on")
	check(not Hub.Listed(entry({ v = 6 }), 7, NOW), "an older version is not listed")
	check(Hub.Listed(entry({ v = 6, kind = "custom", join = "all" }), 7, NOW) and Hub.Live(entry({ v = 6 }), nil, NOW), "but somebody's own game is, and any can be gone to")
	check(Hub.Row("t", { kind = "custom", pass = "abc", n = 1, x = 4 }, NOW).pass == nil, "the word is never in a row")
	check(not Hub.Live(entry({ v = 6 }), 7, NOW) and not Hub.Live(entry({ shut = true }), 7, NOW) and not Hub.Live(nil, 7, NOW), "nor sent to by a search; nor one shut, or none")
	local row = Hub.Row("12", entry({ n = 11, holds = { ["4"] = NOW + 9 } }), NOW)
	check(row.id == "12" and row.n == 12 and row.full == true, "a row counts those on their way")
	check(row.holds == nil and row.v == nil and row.hid == nil, "and keeps the server's business to itself")
end

-- Maps for a mode.
do
	local tags = { spawn_CT = true, spawn_T = true, mp_flag = true }
	check(Hub.Fits({ "spawn_CT", "spawn_T" }, tags) == true, "both sides' spawns")
	check(Hub.Fits({ { "spawn_any", "spawn_T" } }, tags) == true, "either of two")
	local ok, short = Hub.Fits({ "spawn_CT", "mp_bombsite" }, tags)
	check(ok == false and short == "mp_bombsite", "and what it is short of")
	check(Hub.Fits(nil, {}) == true, "a mode that needs nothing")
	local maps = {
		{ name = "A", fits = { TDM = true } }, { name = "B", fits = { TDM = true, SND = true } }, { name = "C", fits = {} },
	}
	check(table.concat(Hub.MapsFor("TDM", maps), " ") == "A B", "the maps a mode suits")
	check(table.concat(Hub.MapsFor("TDM", maps, { B = true, C = true }), " ") == "B", "kept to a pool")
	check(table.concat(Hub.MapsFor("SND", maps, { A = true }), " ") == "B", "unless none of it suits")
	for i = 0, 9 do check(Hub.NextMap({ "A", "B", "C" }, "B", i / 10) ~= "B", "never the same map twice running") end
	check(Hub.NextMap({ "A" }, "A", 0.5) == "A", "unless it is the only one")
	check(Hub.NextMap({ "A", "B" }, nil, 0.999) == "B" and Hub.NextMap({ "A", "B" }, nil, 0) == "A", "any of them, first")
end

-- What a party can play together.
do
	local modes = { { name = "TDM", max = 12 }, { name = "FFA", max = 8, alone = true }, { name = "Duel", max = 2 } }
	local function names(...)
		local list, seats = Hub.ModesFor(modes, ...)
		local out = {}
		for _, m in ipairs(list) do table.insert(out, m.name) end
		return table.concat(out, " "), seats
	end
	check(names(1, 20, true) == "TDM FFA Duel", "one by themselves: any of them")
	check(names(3, 20, true) == "TDM", "a party, whatever is going: on one side, and room for them all")
	check(names(3, 20, false) == "TDM FFA", "asked for by name: against each other too")
	local none, seats = names(5, 4, false)
	check(none == "" and seats == 4, "more than the server takes: nothing, and how many it does")
	check(#Hub.ModesFor({ modes[2] }, 3, 20, true) == 1, "with nothing else going, everyone for themselves")
end

-- A custom game a player made up.
do
	local catalog = {
		mp = {
			modes = { { name = "TDM", label = "Team Deathmatch", max = 12,
				rules = { { key = "score", choices = { 50, 75 }, default = 75 } } } },
			maps = { { name = "A", fits = { TDM = true } }, { name = "Z", fits = {} } },
			packs = { { name = "Extra" } },
		},
		zm = { modes = { { name = "Zombies", max = 4 } }, maps = { { name = "D", fits = { Zombies = true } } }, packs = {} },
	}
	local s = Hub.CleanCustom({ game = "mp", mode = "TDM", map = "A", packs = { "Extra", "Extra", "Hack", 5 }, join = "x",
		rules = { score = 50, god = true }, x = 99, kind = "official", hid = 3 }, catalog)
	check(s and s.kind == "custom" and s.hid == nil, "always custom, its host never theirs to say")
	check(#s.packs == 1 and s.packs[1] == "Extra", "only packs there are, once")
	check(s.join == "all" and s.x == 12 and s.rules.score == 50 and s.rules.god == nil, "nothing made up is kept")
	check(Hub.CleanCustom({ game = "mp", mode = "TDM", map = "A", rules = { score = 1 } }, catalog).rules.score == 75, "a rule off the list: as usual")
	check(Hub.CleanCustom({ game = "mp", mode = "TDM", map = "Z" }, catalog) == nil, "not on a map it does not suit")
	check(Hub.CleanCustom({ game = "mp", mode = "Zombies", map = "D" }, catalog) == nil, "a mode of another game")
	check(Hub.CleanCustom("x", catalog) == nil and Hub.CleanCustom(nil, catalog) == nil, "rubbish")
	local z = Hub.CleanCustom({ game = "zm", map = "D", packs = { "Extra" }, x = 0 / 0 }, catalog)
	check(z and z.mode == "Zombies" and #z.packs == 0 and z.x == 4, "a game of one mode needs none said")
	check(Hub.CleanCustom({ game = "zm", mode = "TDM", map = "D" }, catalog) == nil, "but not another game's")
	check(Hub.CleanCustom({ game = "nope", mode = "TDM", map = "A" }, catalog) == nil and Hub.CleanCustom({ mode = "TDM", map = "A" }, catalog) == nil, "a game nobody has, or none said")
	catalog.mine = { modes = { { name = "Race", max = 6 } }, maps = { { name = "T", fits = { Race = true } } }, packs = {} }
	local own = Hub.CleanCustom({ game = "mine", mode = "Race", map = "T", x = 3 }, catalog)
	check(own and own.game == "mine" and own.x == 3, "any pack's game, by its own name")
	local maps = { { name = "A" }, { name = "B" }, { name = "C" } }
	local pool = Hub.CleanPool({ "A", "X", 4 }, maps)
	check(pool and pool.A and not pool.X, "a pool of maps there are")
	check(Hub.CleanPool({ "A", "B", "C" }, maps) == nil and Hub.CleanPool({}, maps) == nil and Hub.CleanPool(3, maps) == nil,
		"all of them, or none: any map")
end

print(("hub: %d checks, %d failed"):format(n, bad))
if bad > 0 then os.exit(1) end
print("ok")
