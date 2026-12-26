-- tools/test_dataedit.lua: what a developer can change in a player's save
-- (GlacierModules.DataEdit), on the real rules of careers, cards and weapon
-- levels; and that nobody else can ask for any of it.
--   lua5.1 tools/test_dataedit.lua [root]

local root = arg and arg[1] or "."
local checks, bad = 0, 0
local function check(ok, what)
	checks = checks + 1
	if not ok then bad = bad + 1 print("FAIL: " .. what) end
end
local M = root .. "/src/ReplicatedStorage/GlacierModules/"
local function read(p) local f = assert(io.open(root .. "/" .. p)) local s = f:read("*a") f:close() return s end

local DataEdit = dofile(M .. "DataEdit.luau")
local Career = dofile(M .. "Career.luau")
Career.Use(dofile(M .. "CareerSettings.luau"))
local Cards = dofile(M .. "Cards.luau")
Cards.Use(dofile(M .. "CardSettings.luau"))
local WeaponXP = dofile(M .. "WeaponXP.luau")
WeaponXP.Use({ maxLevel = 20 })

local GUNS = { ak47 = true, M4A1 = true, Bayonet = false }      -- whether each is sold
local lib = { Career = Career, Cards = Cards, WeaponXP = WeaponXP,
	gun = function(n) if GUNS[n] ~= nil then return n, GUNS[n] end end,
	camo = function(n) if n == "Glitter" then return n, true elseif n == "Gold" then return n, false end end,
	guns = function() return { "ak47", "M4A1" } end,
	sold = function(kind) return kind == "gun" and { "ak47", "M4A1" } or { "Glitter" } end }

local data = {}
local function set(what, key, value)
	local section = DataEdit.Section(what)
	if not section then return false, "no section" end
	data[section] = DataEdit.Clean(section, data[section], lib)
	return DataEdit.Do(what, data[section], key, value, lib)
end
local function now() return DataEdit.View(data, lib) end

-- Rank and prestige.
check(now().rank == 1 and now().prestige == 0, "a new save: rank 1, no prestige")
for rank = 1, Career.Ranks() do
	check(set("rank", nil, rank) and now().rank == rank and now().into == 0, "rank " .. rank)
end
check(set("rank", nil, Career.Ranks() + 1) and now().rank == Career.Ranks() + 1 and Career.CanPrestige(data.career), "full: ready to prestige")
for _, junk in ipairs({ 0, -1, 13, 1e9, 0 / 0, "x", {}, true }) do
	local before = data.career.xp
	check(not set("rank", nil, junk) and data.career.xp == before, "no rank " .. tostring(junk))
	check(not set("prestige", nil, type(junk) == "number" and junk == 0 and 99 or junk) and data.career.prestige == 0, "no prestige " .. tostring(junk))
end
set("rank", nil, 5)
check(set("prestige", nil, 10) and now().prestige == 10 and now().rank == 5, "a prestige keeps the rank")
check(set("prestige", nil, 0) and now().prestige == 0 and now().rank == 5, "and back")
set("rank", nil, 1)
check(set("xp", nil, 500) and data.career.xp == 500, "xp")
check(set("xp", nil, -1e12) and data.career.xp == 0, "no less than none")

-- Credits and Essence.
set("creditsSet", nil, 1000)
check(set("credits", nil, 500) and now().credits == 1500, "credits given")
check(set("credits", nil, -9999) and now().credits == 0, "taken: never below none")
check(set("creditsSet", nil, 0 / 0) == false and set("credits") == false and set("credits", nil, "lots") == false, "not a number")
check(set("credits", nil, math.huge) and now().credits <= 1e9 * 2, "a silly number is held in: " .. now().credits)
check(set("essenceSet", nil, 700) and set("essence", nil, 50) and now().essence == 750, "Essence")
check(set("essence", nil, -1000) and now().essence == 0, "Essence, never below none")

-- What they have bought.
check(set("gun", "ak47", true) and now().guns.ak47 and not now().guns.M4A1, "a gun")
check(set("gun", "ak47", false) and not now().guns.ak47, "and gone")
check(not set("gun", "Bayonet", true) and not set("gun", "nope", true) and not set("gun", nil, true) and not set("camo", "Gold", true), "not what is not sold")
check(set("guns", nil, true) and now().guns.ak47 and now().guns.M4A1 and not now().guns.Bayonet, "every gun")
check(set("guns", nil, false) and next(now().guns) == nil, "none")
check(set("camo", "Glitter", true) and now().camos.Glitter and set("camos", nil, false) and next(now().camos) == nil and set("camos", nil, true) and now().camos.Glitter, "camos")
data.career.tag = "RUDE"
check(set("tag") and now().tag == "", "a clan tag off")

-- Cards.
local rare, exotic, common
for _, id in ipairs(Cards.All()) do
	if Cards.Endless(id) then common = common or id elseif Cards.Earned(id) then exotic = exotic or id else rare = rare or id end
end
set("cards", nil, false)
check(next(now().have) == nil, "no cards")
check(set("card", rare, 5) and now().have[rare] == 5, "five of one")
check(set("card", rare, -2) and now().have[rare] == 3, "two taken")
check(set("card", rare, -1000) and now().have[rare] == nil and data.cards.new[rare] == nil, "all of them")
check(set("card", exotic, 99) and now().have[exotic] == 1, "one of an Exotic is all there is")
check(set("card", exotic, -1) and now().have[exotic] == nil, "an Exotic taken")
check(not set("card", common, 1) and not set("card", "nope", 1) and not set("card", rare, "x"), "not an endless one, nor one there is not")
check(set("cards", nil, true), "every card")
for _, id in ipairs(Cards.All()) do
	local want = not Cards.Endless(id) and (Cards.Earned(id) and 1 or Cards.Settings().most) or nil
	check(now().have[id] == want, id .. ": " .. tostring(now().have[id]))
end

-- Weapon levels.
check(set("level", "ak47", 7) and now().levels.ak47 == 7 and now().levels.M4A1 == nil, "a level")
check(set("level", "ak47", 1) and data.weaponXP.xp.ak47 == nil, "from the start")
check(not set("level", "ak47", 21) and not set("level", "ak47", 0) and not set("level", "nope", 3), "no such level")
check(set("levels", nil, 20) and now().levels.ak47 == 20 and now().levels.M4A1 == 20, "all of them")
check(set("levels", nil, 1) and next(now().levels) == nil, "and none")

-- Nothing else.
for _, what in ipairs({ "settings", "loadouts", "nope", "", 7 }) do check(not set(what, nil, true), "not " .. tostring(what)) end
check(DataEdit.Section(nil) == nil and DataEdit.Do(nil, {}, nil, nil, lib) == false, "nor nothing")
-- A save as an old one may be: put right, not thrown away.
data = { career = { credits = "12", xp = -5, guns = { ak47 = true, [3] = true } }, other = { kept = 1 } }
check(set("credits", nil, 1) and data.career.guns.ak47 and data.other.kept == 1, "an old save, and what is not ours in it")

-- THE GATE: a developer, before anything at all is done.
local server = read("src/ServerScriptService/Glacier1/DataServer.server.luau")
check(server:find("Remote.OnServerEvent:Connect(function(dev, op, a, what, key, value)\n\tif not OnlyFor.IsDeveloper(dev) then return end", 1, true) ~= nil,
	"the server asks who it is first")
check(server:find("if not OnlyFor.IsDeveloper(d.by) then return end", 1, true) ~= nil, "and again on another server")
check(select(2, server:gsub("OnServerEvent", "")) == 1, "one way in")
check(not server:find("Config.Command", 1, true), "no console command")

print(("data edit: %d checks, %d bad"):format(checks, bad))
os.exit(bad == 0 and 0 or 1)
