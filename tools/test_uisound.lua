-- tools/test_uisound.lua: SOUNDS THAT ARE NOWHERE (GlacierModules/UiSound): hits, medals, rank
-- ups, the clock, the menus. Outside Roblox:   lua5.1 tools/test_uisound.lua .
local ROOT = (arg and arg[1]) or "."
local function read(p) local f = assert(io.open(ROOT .. "/" .. p)) local s = f:read("*a") f:close() return s end
local bad, n = 0, 0
local function check(ok, what) n = n + 1 if not ok then bad = bad + 1 print("BAD " .. what) end end
local G = "src/ReplicatedStorage/GlacierModules/"

local clock, later, log, sounds = 100, {}, {}, {}
local real = os.clock
os.clock = function() return clock end
task = { delay = function(s, fn) table.insert(later, { clock + s, fn }) end }
local function frame(dt)
	clock = clock + (dt or 1 / 60)
	local due = later
	later = {}
	for _, d in ipairs(due) do if d[1] <= clock then d[2]() else table.insert(later, d) end end
end
Instance = { new = function(class)
	local o = { ClassName = class, Volume = 0.5, PlaybackSpeed = 1, playing = false }
	if class == "Sound" then table.insert(sounds, o) end
	function o:Play() self.playing = true table.insert(log, self.Name) end
	function o:Stop() self.playing = false end
	return o
end }
-- The engine's own keys, read off the module.
local SoundKeys = { Defs = {} }
local keys = read(G .. "SoundKeys.luau")
for name, body in keys:gmatch("\n\t([%w_]+)%s*=%s*(%b{}),") do
	local f = loadstring("return " .. body)
	if f and not SoundKeys.Defs[name] then SoundKeys.Defs[name] = f() end
end
local Config = { Values = { cl_soundsEnabled = true, volume = 1, snd_hitsound = true, snd_hitsound_volume = 1, snd_hud_volume = 1, snd_ui_volume = 1 } }
local modules = { SoundKeys = SoundKeys, Config = Config }
local folder = { WaitForChild = function(_, name) return name end }
game = { GetService = function(_, name) return name == "ReplicatedStorage" and { WaitForChild = function() return folder end } or { Name = name } end }
require = function(name) return assert(modules[name], name) end
math.randomseed(4)
local Ui = assert(loadstring(read(G .. "UiSound.luau"), "UiSound"))()
local function said() local s = table.concat(log, " ") log = {} return s end
local function going() local c = 0 for _, s in ipairs(sounds) do if s.playing then c = c + 1 end end return c end

-- ---- the ids that were given
for key, id in pairs({ hitmarker = "137166459647708", hitmarker_crit = "75881627871349", xp_gain = "116080744084010", medal = "1843650492",
	rankup_low = "9047014318", rankup_medium = "9046538585", rankup_high = "9046536508", clock_low = "107785733040651",
	ui_click = "111174530730534", ui_move = "116080744084010", ui_back = "88442833509532",
	ui_error = "91660275693179", ui_notify = "17208361335", ui_notify_low = "17208372272" }) do
	local d = SoundKeys.Defs[key]
	check(d and #d.ids == 1 and d.ids[1] == "rbxassetid://" .. id, key)
	check(d and Config.Values[d.by] ~= nil and (d.on == nil or Config.Values[d.on] ~= nil), key .. ": a setting for how loud")
	check(read(G .. "Config.luau"):find('Define("' .. d.by .. '"', 1, true), key .. ": that there is")
end
-- (Doubled by its slider, each is still under a Sound's most, 10.)
for key, d in pairs(SoundKeys.Defs) do if d.by then check(d.volume * 2 <= 10, key .. ": room for its slider") end end
check(SoundKeys.Defs.victory.ids[1] == "rbxassetid://9047024402" and SoundKeys.Defs.victory.ids[2] == "rbxassetid://9047024260", "victory's two")
local there = dofile((arg[1] or ".") .. "/tools/pack_there.lua")
check(not there("Multiplayer") or read("src/ServerStorage/Packs/Multiplayer/Sounds.luau"):find("120703690335120", 1, true), "the bomb")
check(not there("Zombies") or read("src/ServerStorage/Packs/Zombies/Sounds.luau"):find("88953322380025", 1, true), "the box")
check(not there("Zombies") or read("src/ServerStorage/Packs/Zombies/Gamemodes/Zombies/Crate.luau"):find('env.sound("zombies_box_gone"', 1, true), "as it goes")

-- ---- hits
check(Ui.Hit({ damage = 5 }) and said() == "hitmarker", "a hit")
check(not Ui.Hit({}) and said() == "", "a shotgun's pellets are one")
frame(0.04) check(Ui.Hit({ headshot = true }) and said() == "hitmarker_crit", "to the head")
check(not Ui.Hit({ healed = true }) and not Ui.Hit(nil), "healing is not one")
frame(1) Config.Values.snd_hitsound = false check(not Ui.Hit({}), "turned off") Config.Values.snd_hitsound = true
Config.Values.snd_hitsound_volume = 0.5 Config.Values.volume = 0.5
check(math.abs(Ui.Level("hitmarker") - SoundKeys.Defs.hitmarker.volume / 4) < 1e-9, "as loud as both say")
Config.Values.snd_hitsound_volume, Config.Values.volume = 1, 1
Config.Values.cl_soundsEnabled = false check(not Ui.Hit({}) and Ui.Level("medal") == 0, "no sound at all") Config.Values.cl_soundsEnabled = true
for _ = 1, 10 do frame(0.05) Ui.Hit({}) end
local mine = 0 for _, s in ipairs(sounds) do if s.Name == "hitmarker" then mine = mine + 1 end end
check(mine == 3, "three voices, used again: " .. mine) said()
check(not Ui.Play("nothing") and not Ui.Play(nil or "x"), "no such key")

-- ---- medals: every one of them is heard, however quickly they come
for _ = 1, 6 do check(Ui.Play("medal"), "each has its sound") frame(0.12) end
check(said() == "medal medal medal medal medal medal", "all six")
local ringing = 0 for _, s in ipairs(sounds) do if s.Name == "medal" and s.playing then ringing = ringing + 1 end end check(ringing == 2, "two of them ringing at most: " .. ringing)

-- ---- one of several
local last
for _ = 1, 12 do
	frame(6) Ui.Play("victory")
	local id for _, s in ipairs(sounds) do if s.playing and s.Name == "victory" then check(not id, "one at a time") id = s.SoundId end end
	check(id and id ~= last, "not the same twice") last = id
end
said()

-- ---- the menus: one thing heard for what one press does
Ui.Menu("move") Ui.Menu("click") Ui.Menu("move") check(said() == "", "at the end of the frame") frame() check(said() == "ui_click", "a click, not what moved with it")
Ui.Menu("move") frame() check(said() == "", "nor what slides under the pointer just after") frame(0.2)
Ui.Menu("move") frame() check(said() == "ui_move", "a move")
Ui.Menu("click") Ui.Menu("back") frame() check(said() == "ui_back", "going back is that")
frame(1) Ui.Menu("click") Ui.Menu("error") Ui.Menu("back") frame() check(said() == "ui_error", "refused is heard over the press")
frame(1) Ui.Menu("click") frame(0.15) said() Ui.Menu("error") frame() check(said() == "ui_error", "and when the no comes a moment later") frame(1)
check(Ui.Notify("tells") and said() == "ui_notify_low", "told something: the deeper one") frame(1)
Ui.Notify("asks") Ui.Notify("tells") check(said() == "ui_notify", "asked something, and told: only the asking is heard") frame(1)
Ui.Menu("sideways") frame() check(said() == "", "nothing else")
frame(1) for _ = 1, 4 do Ui.Menu("move") frame(0.02) end check(said() == "ui_move ui_move", "not a buzz")

-- ---- ranks: the bigger
frame(10) check(Ui.Rank("low") and said() == "rankup_low", "a rank")
frame(0.1) check(Ui.Rank("high") and said() == "rankup_high", "a bigger one goes over it")
local up = 0 for _, s in ipairs(sounds) do if s.playing and s.Name:find("rankup") then up = up + 1 end end check(up == 1, "alone")
check(not Ui.Rank("low") and not Ui.Rank("medium") and said() == "", "not the other way about")
frame(3) check(Ui.Rank("low"), "later") check(not Ui.Rank("huge"), "no such size") said()

-- ---- the clock: for as long as anybody wants it
for _, s in ipairs(sounds) do s.playing = false end
Ui.Loop("clock_low", true, "match") Ui.Loop("clock_low", true, "match") Ui.Loop("clock_low", true, "lobby") check(said() == "clock_low" and going() == 1, "it starts once")
Ui.Loop("clock_low", false, "match") check(going() == 1, "somebody still does")
Config.Values.snd_hud_volume = 0.5 Ui.Loop("clock_low", true, "lobby")
for _, s in ipairs(sounds) do if s.playing then check(s.Looped and math.abs(s.Volume - SoundKeys.Defs.clock_low.volume / 2) < 1e-9, "as loud as it is set, as it goes") end end
Ui.Loop("clock_low", false, "lobby") check(going() == 0, "it stops") Ui.Loop("clock_low", false, "lobby") Ui.Loop("clock_low", false)
Ui.Loop("clock_low", true, "match") check(going() == 1 and said() == "clock_low", "and again") Ui.Loop("clock_low", false, "match")
Config.Values.snd_hud_volume = 1

-- ---- a countdown: one tick as each second comes up, and only one
local function count(from, to, dt, who) local ticks, at = 0, {} local left = from
	while left > to do local new = Ui.Tick("clock_low", left, who or "match") local k = #said() > 0 if k then ticks = ticks + 1 table.insert(at, math.ceil(left)) check(new, "the number changes with it") end frame(dt or 1 / 60) left = left - (dt or 1 / 60) end
	return ticks, table.concat(at, " ") end
frame(5) said()
local c, at = count(12.5, -0.5) check(c == 10 and at == "10 9 8 7 6 5 4 3 2 1", "ten of them: " .. c .. " at " .. at)
Ui.Tick("clock_low", nil, "match") frame(1)
c, at = count(5, -0.2) check(at == "5 4 3 2 1", "one that starts at five, all of it: " .. at) Ui.Tick("clock_low", nil, "match") frame(1)
c, at = count(5, 3.4) Ui.Tick("clock_low", nil, "match") frame(0.6) local c2, at2 = count(2.5, -0.2) check(at .. "|" .. at2 == "5 4|2 1", "come upon mid-second, it waits for the next: " .. at .. "|" .. at2) Ui.Tick("clock_low", nil, "match") frame(1)
c, at = count(10, 0, 0.25) check(c == 10, "at four frames a second too: " .. c) Ui.Tick("clock_low", nil, "match") frame(1)
Ui.Tick("clock_low", 3, "match") check(going() == 1, "it is heard") for _, s in ipairs(sounds) do if s.playing then check(s.Looped == false and s.Name == "clock_low", "not round and round") end end
frame(0.2) check(going() == 1, "for a moment") frame(0.15) check(going() == 0, "and the rest of the recording is left off") said()
Ui.Tick("clock_low", 2.99, "match") check(said() == "", "the same second, no more") Ui.Tick("clock_low", nil, "match")

-- ---- every menu goes through it, and no key is asked for that is not there
local function uses(p, what) check(read(p):find(what, 1, true), p .. ": " .. what) end
uses(G .. "MenuScreen.luau", 'UiSound.Menu("move")') uses(G .. "MenuScreen.luau", 'UiSound.Menu("back")') uses(G .. "MenuScreen.luau", '"OwnSounds", true')
if there("Zombies") then uses("src/ServerStorage/Packs/Zombies/Systems/Zombies/Lobby.luau", '"OwnSounds", true') end
uses("src/ServerScriptService/Glacier1/Player/init.client.luau", "script.MenuSounds")
uses("src/ServerScriptService/Glacier1/Player/Bullets.luau", "UiSound.Hit(hit)")
local ours = {}                                   -- (packs bring keys of their own: their Sounds.luau)
local p = assert(io.popen("grep -rhoE '^[[:space:]]*[a-z_]+ *= *\\{' '" .. ROOT .. "/src/ServerStorage/Packs' --include=Sounds.luau 2>/dev/null")) for line in p:lines() do ours[line:match("([%l_]+)")] = true end p:close()
local p = assert(io.popen("grep -rhE '^[^-]*UiSound\\.(Play|Loop|Tick)\\(\"[a-z_]+\"' '" .. ROOT .. "/src'"))
for line in p:lines() do local key = line:match('UiSound%.%u%l+%("([%l_]+)"') check(key:sub(-1) == "_" or SoundKeys.Defs[key] or ours[key], "a key there is: " .. tostring(key)) end p:close()
os.clock = real
print(("uisound: %d checks, %d bad"):format(n, bad))
if bad > 0 then os.exit(1) end
