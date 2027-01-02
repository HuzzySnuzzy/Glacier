-- tools/test_medals.lua: MEDALS (GlacierModules/Medals): when each is won, and the order they
-- cross the screen in. Outside Roblox:   lua5.1 tools/test_medals.lua .
local ROOT = (arg and arg[1]) or "."
local packAt = dofile((arg[1] or ".") .. "/tools/pack_there.lua")
local function read(p) local f = assert(io.open(ROOT .. "/" .. p)) local s = f:read("*a") f:close() return s end
local bad, n = 0, 0
local function check(ok, what) n = n + 1 if not ok then bad = bad + 1 print("BAD " .. what) end end
local G = "src/ReplicatedStorage/GlacierModules/"
local Medals = assert(loadstring(read(G .. "Medals.luau"), "Medals"))()
local function has(list, id) for _, v in ipairs(list) do if (type(v) == "table" and v.id or v) == id then return true end end return false end
local function words(list) local o = {} for i, v in ipairs(list) do o[i] = type(v) == "table" and v.id or v end return table.concat(o, " ") end

-- ---- what they are
check(#Medals.List == 39, "39 of them, as on the sheets")
local ids, names = {}, {}
for i, d in ipairs(Medals.List) do
	check(d.id:match("^%l[%l%d]*$") and not ids[d.id] and not names[d.name], d.id .. ": its own id and name")
	ids[d.id], names[d.name] = true, true
	check(d.tier >= 1 and d.tier <= Medals.TIERS and (d.xp == nil or d.xp > 0) and #d.mark <= 3 and #d.what > 0 and #d.name <= 16, d.id .. ": all there")
	local x, y, w, page = Medals.Cell(d)
	check(x >= 0 and y >= 0 and x + w <= 1020 and y + w <= 1020 and x / 170 + y / 170 * 6 + 1 + (page - 1) * 36 == i, d.id .. ": its cell")
	check(Medals.Get(d.id) == d and Medals.Clean(d.id) == d.id, d.id .. ": found")
end
local art = read("tools/art/medals.py")
for id in pairs(ids) do check(art:find("[%(, ]" .. id .. "="), id .. ": drawn") end
check(Medals.Clean("nope") == nil and Medals.Clean(3) == nil and Medals.Clean({}) == nil and Medals.Clean({ name = "" }) == nil, "nothing else")
local own = Medals.Clean({ name = "Goal", tier = 9, image = "rbxassetid://12", junk = true })
check(own.name == "Goal" and own.tier == 6 and own.mark == "G" and own.image == "rbxassetid://12" and own.junk == nil, "a mode's own")
-- What a streak is, says and pays.
for _, d in ipairs(Medals.List) do check((d.say ~= nil) == (d.family == "streak") and (d.say == nil or #d.say <= 26), d.id .. ": a few words under a streak") end
check(Medals.Get("streak15").say == "15 kills without dying", "as many as it is")
check(Medals.Clean({ name = "x", say = ("w"):rep(99) }).say == ("w"):rep(40) and Medals.Clean({ name = "x", say = 5 }).say == nil and Medals.Clean({ name = "x", say = "" }).say == nil, "a mode's own words")
local pays = {}
for _, d in ipairs(Medals.List) do if d.family == "streak" then table.insert(pays, d.chain .. "=" .. d.xp) else check(d.xp == nil, d.id .. ": pays nothing more") end end
check(table.concat(pays, " ") == "5=250 10=500 15=750 20=1000 25=1000 30=1000 31=100", "streaks pay " .. table.concat(pays, " "))
check(Medals.Clean({ name = "x", image = "http://x" }).image == nil, "with a picture of Roblox's or none")

-- ---- players against players
local v = Medals.Versus()
local t = 0
local function kill(a, b, how, dt) t = t + (dt or 100) how = how or {} how.t = t return v:Kill(a, b, how) end
check(words(kill("bot", "me")) == "first", "the first of the match")
check(words(kill("me", "bot")) == "payback", "got back at them: " .. words(kill("x", "y")))
check(words(kill("me", "bot")) == "", "once")
check(words(kill("me", "a", { head = true }, 100)) == "headshot", "a head")
check(words(kill("me", "a", { head = true, distance = 121 }, 100)) == "headshot longshot", "from far")
local got = kill("me", "a", { melee = true, distance = 200, head = true, health = 0.1 }, 100)
check(has(got, "melee") and not has(got, "headshot") and not has(got, "longshot") and has(got, "thinice") and has(got, "streak5"), "a blade, near dead, the fifth: " .. words(got))
check(words(kill("me", "a", { blast = true, health = 0.9 })) == "blast", "a blast")
v = Medals.Versus() kill("z", "q")
local want = { "", "double", "triple", "quad", "penta streak5", "avalanche", "avalanche", "avalanche", "avalanche", "avalanche streak10" }
for i, w in ipairs(want) do local g = words(kill("me", "v" .. i, nil, i == 1 and 100 or 4)) check(g == w, ("%d together: %s, not %s"):format(i, g, w)) end
check(words(kill("me", "late", nil, 4.1)) == "", "too late to be one more")
for i = 12, 40 do
	local g = words(kill("me", "w"))
	check(g == (i > 30 and "streak31" or i % 5 == 0 and "streak" .. i or ""), i .. " without dying: " .. g)
end
check(has(kill("w2", "me"), "meltdown"), "it ended")
check(not has(kill("w2", "me"), "meltdown"), "with it")
kill(nil, "me")
got = kill("me", "nobody")
check(words(got) == "comeback", "three down, and back: " .. words(got))
check(words(kill("me", "nobody")) == "", "once")
kill("ann", "me") v:Forget("ann")
check(not has(kill("me", "ann"), "payback"), "left: forgotten")
check(words(kill("me", "me")) == "" and words(kill(nil, "me")) == "", "yourself, or nobody: none")

-- ---- a horde
local h = Medals.Horde()
t = 0
local seen = {}
for i = 1, 100 do
	t = t + (i <= 41 and 1 or 5)
	for _, w in ipairs(h:Kill("me", { t = t, head = i > 60 and i <= 80 })) do table.insert(seen, i .. ":" .. w.id .. (w.note and "/" .. w.note or "")) end
end
check(table.concat(seen, " ") == "5:pileup 10:landslide 20:wipeout 30:wipeout 40:wipeout 70:sharpshooter/10 in a row 80:sharpshooter/20 in a row 100:exterminator/100 kills", "in one go: " .. table.concat(seen, " "))
h:Begin(2, { "me", "you" })
check(words(h:Over(2, "me")) == "", "the first rounds are easy")
h:Begin(3, { "me", "you" }) h:Hurt("you")
check(words(h:Over(3, "me")) == "untouched" and words(h:Over(3, "you")) == "" and words(h:Over(3, "late")) == "", "a round without a scratch")
h:Begin(5, { "you" })
check(words(h:Over(5, "you")) == "untouched rounds" and words(h:Over(5, "me")) == "", "five, for those in it from its start")
h:Forget("you") check(words(h:Over(5, "you")) == "", "gone")

-- ---- across the screen
local function def(id) return Medals.Get(id) end
local s = Medals.Strip()
local function run(seconds, dt)
	local log = {}
	dt = dt or 1 / 60
	for _ = 1, math.floor(seconds / dt + 0.5) do
		local shown = s:Step(dt)
		check(#shown <= 2, "two at most at once")
		for i, m in ipairs(shown) do
			check(m.x <= 1 and m.x >= -1 and m.k >= 0 and m.k <= 1, "on the belt")
			if i > 1 then check(m.x >= shown[i - 1].x, "in line") end
			if m.fresh then table.insert(log, (m.def.id or m.def.name) .. (m.times > 1 and "x" .. m.times or "")) end
		end
	end
	return table.concat(log, " ")
end
check(s:Empty() and run(0.1) == "", "nothing")
s:Add(def("headshot"))
check(run(Medals.IN + Medals.LAST - 0.05) == "headshot", "one") check(s.shown[1].x == 0 and s.shown[1].k == 1, "it stays a while")
run(Medals.OUT + 0.15) check(s:Empty(), "and goes")
for _, id in ipairs({ "headshot", "payback", "streak5" }) do s:Add(def(id)) end
local quick = 2 * (Medals.IN + Medals.HOLD)
check(run(quick + 0.1) == "headshot payback streak5", "several: quickly, one after another, in " .. quick)
check(quick < 1.5, "quickly")
run(Medals.LAST) check(#s.shown == 1 and s.shown[1].def.id == "streak5", "the last stays longer")
run(1) check(s:Empty(), "then none")
for _, id in ipairs({ "streak5", "headshot" }) do s:Add(def(id)) end
check(run(Medals.IN + Medals.HOLD + Medals.READ - 0.05) == "streak5" and run(0.15) == "headshot", "one with words is there long enough to read") s:Clear()
s:Add(def("headshot")) run(1)
s:Add(def("headshot")) s:Add(def("headshot")) s:Add(def("double"))  s:Add(def("triple"))
check(#s.waiting == 2, "the same again counts up; a triple takes the double's place")
check(run(3) == "headshotx2 triple", "so") run(3)
s:Add(def("headshot")) s:Step(0) s:Add(def("streak30")) s:Add(def("streak31")) s:Add(def("streak31"))
check(#s.waiting == 2 and s.waiting[1].def.id == "streak30" and s.waiting[2].times == 2, "each after thirty is besides it, not in its place") s:Clear()
s:Add(def("headshot")) s:Step(0) s:Add(def("rounds"), "Round 5") s:Add(def("rounds"), "Round 10") check(#s.waiting == 2, "not with other words under it")
s:Clear() check(s:Empty(), "cleared")
for _, id in ipairs({ "headshot", "avalanche", "payback", "melee", "blast", "streak20", "power", "last", "final" }) do s:Add(def(id)) end
check(#s.waiting == Medals.WAITING, "no more than so many wait")
local left = {} for _, w in ipairs(s.waiting) do left[w.def.id] = true end
check(left.avalanche and left.streak20 and left.final, "the best of them kept")
s:Clear() s:Add(own, "x") check(run(0.1, 0.05) == "Goal", "a mode's own") s:Clear()
s:Add(own) s:Add(Medals.Clean({ name = "Goal" })) check(#s.waiting == 1 and s.waiting[1].times == 2, "the same by its name")
-- However long a frame is.
s:Clear() for _, id in ipairs({ "headshot", "payback" }) do s:Add(def(id)) end
check(run(4, 0.1) == "headshot payback", "a slow screen")

-- ---- and the engine and the packs ask for ones there are
local function asked(p, pattern) if p:find("/Packs/", 1, true) and not io.open(ROOT .. "/" .. p) then return end for id in read(p):gmatch(pattern) do check(ids[id], p .. " asks for " .. id) end end
for _, p in ipairs({ "TeamDeathmatch/Core/init.luau", "Domination.luau", "Hardpoint.luau", "SearchAndDestroy.luau" }) do
	asked((packAt("Multiplayer") or "src/ServerStorage/Packs/Multiplayer") .. "/Gamemodes/" .. p, ':medal%([^,\n]+, "(%w+)"')
end
asked((packAt("Zombies") or "src/ServerStorage/Packs/Zombies") .. "/Gamemodes/Zombies/init.luau", 'G%.Medal, [^,\n]+, "(%w+)"')
asked("src/ServerScriptService/Glacier1/Player/MedalStrip.luau", '"(%l+%d*)", "double"')

print(("medals: %d checks, %d bad"):format(n, bad))
if bad > 0 then os.exit(1) end
