-- tools/test_party.lua: parties' rules (GlacierModules/Party).
-- Run: lua5.1 tools/test_party.lua [repo root]
local root = arg and arg[1] or "."
local Party = assert(loadfile(root .. "/src/ReplicatedStorage/GlacierModules/Party.luau"))()

local checks, bad = 0, 0
local function check(ok, what)
	checks = checks + 1
	if not ok then
		bad = bad + 1
		print("BAD  " .. what)
	end
end
local function names(p)
	local out = {}
	for _, one in ipairs(p.m) do table.insert(out, one.name .. (one.away and "?" or "")) end
	return table.concat(out, ",")
end
local function ids(list) return table.concat(list, ",") end

local T = 1000
local one = Party.New("p1", { id = 1, name = "Ann" }, T)
check(one.lead == 1 and Party.Count(one) == 1 and not Party.Real(one), "whoever asks first leads it")
check(Party.Shown(one, 1) == nil, "and by themselves see no party yet")
check(not Party.Tidy(one, T + 100).over and Party.Tidy(one, T + Party.ASKED).over, "it waits for those asked, and no longer")
check(not Party.Tidy(Party.Asked(one, T + 100), T + 150).over, "asking somebody else: longer")

local two = Party.Join(one, { id = 2, name = "Ben" }, T + 5, 3)
check(names(two) == "Ann,Ben" and names(one) == "Ann", "one in; what was given is as it was")
local again, why = Party.Join(two, { id = 2, name = "Ben" }, T + 6, 3)
check(again == nil and why == "in", "not twice")
local three = Party.Join(two, { id = 3, name = "Cat", w = "HARDPOINT  /  HARBOR" }, T + 7, 3)
local four, full = Party.Join(three, { id = 4, name = "Dan" }, T + 8, 3)
check(four == nil and full == "full", "no more than there is room for")
check(Party.Join(three, { id = 0.5, name = "?" }, T, 9) == nil, "nobody with half an id")

-- who goes along
check(ids(Party.Going(three, 1)) == "1,2,3", "with the leader, everyone")
check(ids(Party.Going(three, 2)) == "2" and ids(Party.Going(nil, 7)) == "7", "anybody else, or with no party: alone")
check(Party.MayPick(three, 1) and not Party.MayPick(three, 2) and Party.MayPick(one, 1) and Party.MayPick(nil, 9), "the leader picks the game")

-- leading
local lead = Party.Lead(three, 1, 3)
check(lead.lead == 3 and three.lead == 1, "handed over")
check(select(2, Party.Lead(three, 2, 3)) == "leader" and select(2, Party.Lead(three, 1, 9)) == "out", "only by the leader, to one of them")
check(names(Party.Kick(three, 1, 2)) == "Ann,Cat", "put out by the leader")
check(select(2, Party.Kick(three, 2, 3)) == "leader" and select(2, Party.Kick(three, 1, 1)) == "self", "and by nobody else, nor themselves")
local left = Party.Leave(three, 1)
check(names(left) == "Ben,Cat" and left.lead == 2, "the leader leaves: the next to have come leads")
check(Party.Leave(three, 9) == nil, "one who is not in it cannot leave it")

-- dropping out and coming back
local away = Party.Away(three, 1, T + 20)
check(names(away) == "Ann?,Ben,Cat" and away.lead == 2, "the leader drops out: another leads at once, and they are still in it")
check(ids(Party.Going(away, 2)) == "2,3", "nobody waits for one who is away")
check(select(2, Party.Lead(away, 2, 1)) == "away", "nor makes them leader")
local back = Party.Seen(away, { [1] = false, [2] = "TDM", [3] = false }, T + 50)
check(names(back) == "Ann,Ben,Cat" and back.m[2].w == "TDM" and back.m[3].w == nil, "back in time: as before; and where everyone is")
check(names(Party.Tidy(Party.Seen(away, { [2] = false, [3] = false }, T + 90), T + 20 + Party.AWAY + 1)) == "Ben,Cat", "too late: out")
local quiet = Party.Seen(three, { [1] = false, [2] = false }, T + Party.LOST)
check(names(Party.Tidy(quiet, T + 7 + Party.LOST + 1)) == "Ann,Ben", "no word of somebody for long: out")
check(Party.Tidy(Party.Leave(two, 2), T + 500).over == true, "one left with nobody to come: over")
check(Party.Tidy(Party.Leave(one, 1), T).over == true, "nobody left: over")

-- what is told
check(Party.Same(three, Party.Seen(three, { [1] = false, [3] = "HARDPOINT  /  HARBOR" }, T + 60)), "seen again as they were: nothing to tell")
check(not Party.Same(three, back) and not Party.Same(three, lead) and not Party.Same(three, two) and Party.Same(nil, nil), "where they are, who leads, who is in: told")
local shown = Party.Shown(away, 2, 6)
check(shown.lead == 2 and shown.x == 6 and #shown.m == 3 and shown.m[1].away == true and shown.m[3].w ~= nil and shown.id == nil and shown.m[1].at == nil, "shown to those in it, without its id")
check(Party.Shown(away, 9, 6) == nil, "and to nobody else")
local news = Party.News(Party.Shown(two, 1), Party.Shown(lead, 1), 1)
check(#news == 2 and news[1][1] == "in" and news[1][2] == "Cat" and news[2][1] == "lead" and news[2][3] == 3, "news: who came, who leads")
check(Party.News(Party.Shown(three, 1), Party.Shown(two, 1), 1)[1][1] == "out", "and who went")
local mine = Party.News(nil, Party.Shown(two, 1), 1)
check(#mine == 1 and mine[1][1] == "in" and mine[1][3] == 2, "a party of my own making: who came in to it")
check(Party.News(nil, Party.Shown(two, 2), 2)[1][1] == "joined" and Party.News(Party.Shown(two, 2), nil, 2)[1][1] == "over" and #Party.News(nil, nil, 2) == 0, "in one, and out of it")
check(Party.Id(5) == 5 and Party.Id(-5) == nil and Party.Id("5") == nil and Party.Id(1.5) == nil and Party.Id(0 / 0) == nil, "ids as a client may say them")

print(("party: %d checks, %d bad"):format(checks, bad))
if bad > 0 then os.exit(1) end
