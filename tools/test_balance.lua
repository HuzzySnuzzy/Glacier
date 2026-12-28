-- tools/test_balance.lua: plugin/Balance -- every weapon's numbers as text
-- and back -- outside Roblox: written, read back unchanged, edited, and the
-- changes and mistakes found. Run by tools/check_place.py; prints FAIL:
-- lines.
--
--   lua5.1 tools/test_balance.lua <repo root>

local root = arg[1] or "."
local Balance = dofile(root .. "/plugin/Balance.luau")

local fails = 0
local function check(cond, what)
	if not cond then
		fails = fails + 1
		print("FAIL: " .. what)
	end
end

local ak = { damage = 36, fireRate = 600, isAuto = true, magSize = 30, reloadTime = 2.4,
	accuracy = { base = 0.0025, moving = 0.05 }, recoil = { scale = 1 }, slot = "primary" }
local knife = { damage = 40, magSize = math.huge, range = 6 }
local shotgun = { damage = 12, pellets = 8, fireRate = 70, magSize = 6, reloadTime = 3 }

local text = Balance.Format({
	{ id = "Glacier1 Base Pack/ak47", stats = ak },
	{ id = "Glacier1 Base Pack/Knife", stats = knife },
	{ id = "Zombies/shotgun", stats = shotgun },
})
check(text:find(Balance.HEADER, 1, true) == 1, "the text starts with the header")
check(text:find("Glacier1 Base Pack/ak47: damage=36 fireRate=600 isAuto=true magSize=30 reloadTime=2.4", 1, true) ~= nil,
	"ak47's line has its numbers in order")
check(text:find("accuracy.base=0.0025", 1, true) ~= nil, "a field one level down is written")
check(text:find("magSize=inf", 1, true) ~= nil, "math.huge is written as inf")
check(not text:find("slot=", 1, true), "a string field is not written")
check(text:find("# dps 360", 1, true) ~= nil, "the note works out damage a second")

-- Read back as written: nothing changes.
local entries, problems = Balance.ParseText(text)
check(#entries == 3, ("three weapon lines read back (got %d)"):format(#entries))
check(#problems == 0, ("no problems reading it back (got %d)"):format(#problems))
local byId = {}
for _, e in ipairs(entries) do byId[e.id] = e end
local stats = { ["Glacier1 Base Pack/ak47"] = ak, ["Glacier1 Base Pack/Knife"] = knife, ["Zombies/shotgun"] = shotgun }
for id, e in pairs(byId) do
	check(#Balance.Diff(stats[id], e.values) == 0, id .. " reads back with nothing to change")
end
check(byId["Glacier1 Base Pack/Knife"].values.magSize == math.huge, "inf reads back as math.huge")

-- Edited, inside a script's long comment, with a mistake or two.
local edited = "--[==[\n" .. text
	:gsub("damage=36", "damage=30")
	:gsub("reloadTime=2.4", "reloadTime=2")
	:gsub("Zombies/shotgun: damage=12", "Zombies/shotgun: damage=14 dmg=99 pellets=lots")
	.. "\nNope/missing: damage=1\n]==]\nreturn nil\n"
entries, problems = Balance.ParseText(edited)
byId = {}
for _, e in ipairs(entries) do byId[e.id] = e end
local diff = Balance.Diff(ak, byId["Glacier1 Base Pack/ak47"].values)
local changed = {}
for _, d in ipairs(diff) do changed[d.path] = d end
check(#diff == 2, ("ak47: two changes (got %d)"):format(#diff))
check(changed.damage and changed.damage.from == 36 and changed.damage.to == 30, "ak47: damage 36 > 30")
check(changed.reloadTime and changed.reloadTime.to == 2, "ak47: reloadTime 2.4 > 2")
local sg = Balance.Diff(shotgun, byId["Zombies/shotgun"].values)
check(#sg == 1 and sg[1].path == "damage" and sg[1].to == 14, "shotgun: only its damage changes")
local saw = { field = false, value = false }
for _, p in ipairs(problems) do
	if p.text:find("dmg is not a field", 1, true) then saw.field = true end
	if p.text:find("pellets=lots", 1, true) then saw.value = true end
end
check(saw.field, "an unknown field is reported")
check(saw.value, "a value that isn't a number is reported")
check(byId["Nope/missing"] ~= nil, "a line for a weapon that isn't there is still read (the tab reports it)")

-- Adding a field the weapon doesn't have yet.
local add = Balance.Diff(ak, { pellets = 2, isAuto = false })
check(#add == 2, "adding pellets and turning off isAuto are two changes")

-- Written as source.
check(Balance.Literal(math.huge) == "math.huge", "inf is written as math.huge in a module")
check(Balance.Literal(2.5) == "2.5" and Balance.Literal(30) == "30" and Balance.Literal(true) == "true",
	"numbers and booleans are written as Lua")

-- A MODE'S OWN SHEET (Zombies'): shown as the mode has it, kept as what differs.
local zak = Balance.Overlay(ak, { damage = 50, ["accuracy.base"] = 0.001 })
check(zak.damage == 50 and zak.accuracy and zak.accuracy.base == 0.001 and zak.fireRate == 600,
	"the mode's numbers go over the module's, the rest stay")
check(ak.damage == 36, "the module's own table is left alone")
local kept = Balance.ModeFields(ak, { damage = 50, maxReserve = 300 }, { damage = 36, fireRate = 700 })
check(kept and kept.damage == nil, "set back to the module's number: dropped from the mode")
check(kept and kept.fireRate == 700, "a new difference is kept")
check(kept and kept.maxReserve == 300, "what the line leaves out, the mode keeps")
check(Balance.ModeFields(ak, nil, { damage = 36 }) == nil, "all the module's: nothing kept")
local src = Balance.ModeSource("Zombies", { ["Base/ak47"] = { damage = 50, ["accuracy.base"] = 0.001, magSize = math.huge } })
check(src:find('["Base/ak47"]', 1, true) and src:find('["accuracy.base"] = 0.001', 1, true)
	and src:find("magSize = math.huge", 1, true) and src:find("damage = 50", 1, true), "written as a Lua table")
local okLoad, back = pcall(function() return (loadstring or load)(src)() end)
check(okLoad and type(back) == "table" and back["Base/ak47"].damage == 50
	and back["Base/ak47"]["accuracy.base"] == 0.001 and back["Base/ak47"].magSize == math.huge, "and it loads back")

--=====================================================================
-- EVERY STAT, NOT ONLY SOME
--=====================================================================

-- A shotgun loaded a round at a time: its reload is on the sheet, and the
-- note times it by its shells, never its reloadTime.
Balance.LimbDamage = dofile(root .. "/src/ReplicatedStorage/GlacierModules/LimbDamage.luau")
local trench = { damage = 15, pellets = 8, fireRate = 70, magSize = 7, reloadTime = 3, ammoType = "shotgun",
	reloadStyle = "shell", shellTime = 0.5, piercesHelmet = false }
local line = Balance.Format({ { id = "Base/trench", stats = trench } })
check(line:find("reloadStyle=shell", 1, true) and line:find("ammoType=shotgun", 1, true), "words are written")
check(math.abs(Balance.ReloadSeconds(trench) - 4.25) < 1e-6, "a shell reload: 0.4 + 7 x 0.5 + 0.35")
check(Balance.Note(trench):find("reload 4.3s a round at a time", 1, true) ~= nil, "the note says it loads a round at a time")
check(Balance.Note(trench):find("kept up 82", 1, true) ~= nil, "and keeps its damage up by that: " .. Balance.Note(trench))
check(Balance.Note({ damage = 20, fireRate = 60, ammoType = "smg" }):find("(2 head)", 1, true) ~= nil,
	"a headshot counts as the weapon's class has it: 3x for an smg")
check(#Balance.Diff(trench, Balance.ParseText(line)[1].values) == 0, "and it all reads back the same")
local _, bad = Balance.ParseText("Base/trench: reloadStyle=shells")
check(#bad == 1, "a word the field does not take is reported")
check(Balance.Literal("shell") == '"shell"', "a word is written quoted in a module")
check(Balance.ModeSource("Z", { ["B/t"] = { reloadStyle = "magazine" } }):find('reloadStyle = "magazine"', 1, true) ~= nil,
	"and in a mode's")

-- THE PRICE: the engine's where the module has none, and the game's own: a
-- mode's sheet leaves it out.
check(Balance.Priced("ak47", ak) == ak, "without the engine's list, as it is")
local Career = dofile(root .. "/src/ReplicatedStorage/GlacierModules/Career.luau")
Career.Use(dofile(root .. "/src/ReplicatedStorage/GlacierModules/CareerSettings.luau"))
Balance.Career = Career
local priced = Balance.Priced("ak47", ak)
check(priced.price == 1500 and ak.price == nil, "a gun with no price of its own: the engine's")
check(Balance.Priced("ak47", { price = 0 }).price == 0, "its own goes over it")
local sheet = Balance.Format({ { id = "Base/ak47", stats = priced } })
check(sheet:find("Base/ak47: price=1500 damage=", 1, true) ~= nil, "it is on the sheet, first")
check(#Balance.Diff(priced, Balance.ParseText(sheet)[1].values) == 0, "left as it was: no change")
local cheaper = Balance.Diff(priced, { price = 900 })
check(#cheaper == 1 and cheaper[1].path == "price" and cheaper[1].from == 1500 and cheaper[1].to == 900, "another is one")
check(Balance.Overlay(priced, { damage = 50, price = 3 }).price == nil, "not on a mode's sheet")
check(#Balance.Diff(priced, { price = 900 }, true) == 0 and Balance.ModeFields(priced, { price = 3 }, { price = 900 }) == nil, "nor a mode's to change")

-- Three deep, as a rocket's blast is.
local rpg = { damage = 30, fireRate = 60, magSize = 1, reloadTime = 3, projectile = { speed = 170, explode = { damage = 140 } } }
check(Balance.Read(rpg, "projectile.explode.damage") == 140, "a blast's damage is read")
check(Balance.Note(rpg):find("blast 140 on top", 1, true) ~= nil, "and in the note")
local louder = Balance.Overlay(rpg, { ["projectile.explode.damage"] = 900 })
check(louder.projectile.explode.damage == 900 and louder.projectile.speed == 170 and rpg.projectile.explode.damage == 140,
	"a mode's blast goes over the module's")
check(Balance.Note({ damage = 550, fireRate = 45, fireMode = "charge", charge = { time = 1.2 } }):find("dps 217", 1, true) ~= nil,
	"a charge is part of the time a shot takes")

-- The stats Dev Tools' Stats section and the weapon lab know are on the
-- sheet, but for looks, sounds and cheats.
local OFF = { slot = true, bottomless = true, holsterJiggle = true, barrelGlow = true, holsterSound = true,
	["loadedRound.part"] = true, ["loadedRound.marker"] = true, ["heat.perShot"] = true, ["heat.cool"] = true, ["heat.glowRate"] = true,
	["scope.overlay"] = true, ["scope.sensitivity"] = true, ["tracer.chance"] = true, ["ricochet.spread"] = true,
	["projectile.explode.onExpire"] = true }
local function read(path)
	local f = assert(io.open(root .. path)); local s = f:read("*a"); f:close(); return s
end
local seen = 0
local function listed(path, where)
	seen = seen + 1
	check(Balance.KIND[path] ~= nil or OFF[path] or path:find("^beam%."), where .. "'s " .. path .. " is not on the Balance sheet")
end
local stats_ = read("/plugin/WeaponsTab.luau"):match("local STAT_FIELDS = (%b{})")
for path in stats_:gmatch('\n\t{ "([%w%.]+)"') do listed(path, "the Stats section") end
for path in read("/src/ReplicatedStorage/GlacierModules/WeaponTuning.luau"):gmatch('\n\t{ path = "([%w%.]+)"') do listed(path, "the weapon lab") end
check(seen > 80, "the lists were found (" .. seen .. ")")

--=====================================================================
-- WHOSE NUMBERS: Zombies, Multiplayer, or the engine's -- never one mode's
--=====================================================================
local I = {}
I.__index = I
function I:IsA(c) return self.ClassName == c end
function I:GetChildren() return self.kids end
function I:FindFirstChild(name) for _, k in ipairs(self.kids) do if k.Name == name then return k end end end
local function node(class, name, kids, value) return setmetatable({ ClassName = class, Name = name, kids = kids or {}, value = value }, I) end
local function mode(name, own) return node("ModuleScript", name, own and { node("ModuleScript", "Balance", nil, own) } or {}) end
local function pack(name, main, modes)
	return node("Folder", name, { node("ModuleScript", "PackInfo", nil, { Gamemode = main }), node("Folder", "Gamemodes", modes) })
end
-- (The repo's own packs, as they are there; and Hardpoint with a sheet from before.)
local MODES = "/src/ServerStorage/Packs/%s/Gamemodes/%s/Balance.luau"
local function packIn(name, others)
	local here = dofile((arg[1] or ".") .. "/tools/pack_there.lua")(name)
	local main = here and dofile(root .. "/src/ServerStorage/Packs/" .. name .. "/PackInfo.luau").Gamemode or ({ Multiplayer = "TeamDeathmatch" })[name] or name
	local list = { mode(main, here and dofile(root .. MODES:format(name, main)) or { ["Base/ak47"] = { damage = 30, fireRate = 500 }, ["Base/Bayonet"] = { damage = 60 } }) }
	for _, m in ipairs(others) do table.insert(list, m) end
	return pack(name, main, list)
end
local MP = packIn("Multiplayer", { mode("Domination"), mode("FreeForAll"), mode("Hardpoint", { ["Base/ak47"] = { damage = 99 } }), mode("SearchAndDestroy") })
local roots = { node("Folder", "Base"), MP, packIn("Zombies", {}) }
local function mainOf(r) local i = r:FindFirstChild("PackInfo") return i and i.value.Gamemode end
local packs = Balance.Packs(roots, mainOf)
check(#packs == 2 and packs[1].name == "Zombies" and packs[2].name == "Multiplayer", "one set a pack: Zombies, Multiplayer")
check(packs[1].owner.Name == "Zombies" and packs[2].owner.Name == "TeamDeathmatch", "each in its pack's main mode")
check(#packs[1].unused == 0 and table.concat(packs[2].unused, ",") == "Hardpoint", "and a mode's own from before is told")
local mine = Balance.Packs({ pack("Mine", nil, { mode("B", {}), mode("A") }), pack("Yours", nil, { mode("B"), mode("A") }) }, mainOf)
check(mine[1].owner.Name == "A" and mine[2].owner.Name == "B", "a pack that names no main mode: the one with a Balance, else the first")

-- The section itself (WeaponsTab), its buttons pressed.
do
	local source = read("/plugin/WeaponsTab.luau")
	local from = assert(source:find('local BALANCE_SCRIPT = ', 1, true))
	local to = assert(source:find("\n%-%-=+\n%-%- SECTIONS\n", from))
	local pressed, said, written, made = {}, {}, {}, {}
	local function widget() return {} end
	local store = node("ServerStorage", "ServerStorage")
	local env = setmetatable({
		Balance = Balance, state = {}, packRoots = function() return roots end, loadStats = function(m) return m.value end,
		writeModule = function(m, _, _, text) written[m] = text return true, m end,
		CodeIndex = { SourceOf = function(s) return s.Source end },
		ReplicatedStorage = { FindFirstChild = function() return nil end }, WeaponSource = {}, History = {},
		UI = { Section = widget, Row = widget, Label = function(_, t) table.insert(said, t) end,
			Button = function(_, t, press, o) table.insert(pressed, t) pressed[t] = { press = press, on = o.kind == "go" } end },
		Instance = { new = function(c) local n_ = node(c, c) made[#made + 1] = n_ return n_ end },
		game = { GetService = function(_, name) if name == "ServerStorage" then return store end error("no " .. name) end },
	}, { __index = _G })
	local chunk = assert(loadstring(source:sub(from, to) .. "\nreturn balanceSection"))
	setfenv(chunk, env)
	local section = chunk()
	local function draw() pressed, said = {}, {} section({}, { rebuild = function() end }) end
	draw()
	check(table.concat(pressed, "|") == "Zombies|Multiplayer|Engine|Write and open|Check|Apply", "the buttons: " .. table.concat(pressed, "|"))
	check(pressed.Engine.on and not pressed.Multiplayer.on, "the engine's to begin with")
	pressed.Multiplayer.press()
	draw()
	check(pressed.Multiplayer.on and not pressed.Engine.on and table.concat(said, " "):find("Hardpoint", 1, true) ~= nil, "Multiplayer picked, and told of Hardpoint's")
	-- A sheet pasted over Multiplayer's: only its numbers change, in its one module.
	local sheet = node("ModuleScript", "GlacierWeaponBalance_Multiplayer")
	sheet.Source = "Base/ak47: damage=41 fireRate=600"
	table.insert(store.kids, sheet)
	local gun = node("ModuleScript", "ak47", nil, { damage = 36, fireRate = 600, magSize = 30 })
	gun.FindFirstAncestorWhichIsA = function() return nil end
	local folder = node("Folder", "Weapons", { gun })
	folder.GetDescendants = folder.GetChildren
	roots[1].kids = { folder }
	draw()
	pressed.Apply.press()
	local text = written[packs[2].owner:FindFirstChild("Balance")]
	check(text and text:find('["Base/ak47"] = { damage = 41 }', 1, true) ~= nil and written[gun] == nil, "Apply: in Multiplayer's module, the gun's own left alone")
	check(text and text:find("Multiplayer's own weapon numbers", 1, true) ~= nil and text:find("Bayonet", 1, true) ~= nil, "with what it had kept")
end

print(("balance: %d failure%s"):format(fails, fails == 1 and "" or "s"))
