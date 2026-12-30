-- tools/test_nametags.lua: names over heads (Player/NameTags, the real
-- module), outside Roblox: whose, when, how solid, and that they go again. Run
-- by tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_nametags.lua <repo root>

local root = arg[1] or "."
local bad, n = 0, 0
local function check(ok, what) n = n + 1 if not ok then bad = bad + 1 print("FAIL: " .. what) end end
local function read(p) local f = assert(io.open(root .. "/" .. p)) local s = f:read("*a") f:close() return s end
math.clamp = math.clamp or function(v, a, b) return math.max(a, math.min(b, v)) end

local V = {}
Vector3 = { new = function(x, y, z) return setmetatable({ X = x, Y = y, Z = z }, V) end }
V.__index = function(v, k)
	if k == "Magnitude" then return math.sqrt(v.X ^ 2 + v.Y ^ 2 + v.Z ^ 2) end
	if k == "Unit" then return v * (1 / v.Magnitude) end
	return V[k]
end
V.__add = function(a, b) return Vector3.new(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end
V.__sub = function(a, b) return Vector3.new(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
V.__mul = function(a, k) return Vector3.new(a.X * k, a.Y * k, a.Z * k) end
V.__div = function(a, k) return a * (1 / k) end
function V.Dot(a, b) return a.X * b.X + a.Y * b.Y + a.Z * b.Z end
UDim = { new = function(...) return { ... } end }
UDim2 = { new = UDim.new, fromOffset = UDim.new, fromScale = UDim.new }
Color3 = { fromRGB = function(r, g, b) return ("%d,%d,%d"):format(r, g, b) end }
Enum = setmetatable({}, { __index = function() return setmetatable({}, { __index = function(_, k) return k end }) end })
RaycastParams = { new = function() return {} end }

local guis = {}
local function inst(name, kids, props)
	local o = { Name = name, attrs = {}, kids = kids or {}, Parent = true }
	for k, v in pairs(props or {}) do o[k] = v end
	function o:FindFirstChild(k) return self.kids[k] end
	function o:WaitForChild(k) return self.kids[k] or self end
	function o:GetChildren() local l = {} for _, v in pairs(self.kids) do l[#l + 1] = v end return l end
	function o:GetAttribute(k) return self.attrs[k] end
	function o:Destroy() self.Parent = nil guis[self] = nil end
	return o
end
local last      -- (a name's label is kept on what it was made for)
Instance = { new = function(class)
	local o = inst(class)
	if class == "BillboardGui" then guis[o], last = true, o elseif class == "TextLabel" then last.label = o end
	return o
end }

-- The world: a wall is a slab across z, with a name's line blocked by it.
local walls, clock = {}, 10
local cam = { CFrame = { Position = Vector3.new(0, 5, 0), LookVector = Vector3.new(0, 0, -1) } }
local npcs, grenades = inst("NPCs"), inst("Grenades")
local bodies = { NPCs = npcs, Grenades = grenades }
workspace = { CurrentCamera = cam, FindFirstChild = function(_, k) return bodies[k] end, GetServerTimeNow = function() return clock end }
function workspace:Raycast(from, way)
	local best
	for _, w in ipairs(walls) do
		local t = (w.z - from.Z) / way.Z
		if t > 1e-6 and t <= 1 then
			local at = from + way * t
			if at.Y <= w.top and (not best or t < best.t) then best = { t = t, Position = at, Instance = { Transparency = w.see or 0 } } end
		end
	end
	return best
end
os.clock = function() return clock end

local players = {}
local me = inst("Me", {}, { UserId = 1, DisplayName = "Me", side = "CT" })
me.kids.PlayerGui = inst("PlayerGui")
local Players = { LocalPlayer = me, GetPlayers = function() local l = { me } for _, p in ipairs(players) do l[#l + 1] = p end return l end }
local cvars = { sv_names = "all", sv_names_near = 30, sv_names_range = 300, cl_names = true, cl_hud = true, mp_coop = false }
local State, Spectate, up = {}, {}, { classes = false, scene = false }
local function sideOf(x) return x.side end
local mods = {
	Config = { Values = cvars }, GrenadeDefs = nil, State = State, Spectate = Spectate,
	Cutscene = { Active = function() return up.scene end },
	UpsideDown = { OnItsHead = function(cf) return cf.over == true end },
	HudImages = { Look = { font = "Oswald" } },
	Emblems = {
		MarkOf = function(who) return who:GetAttribute("Rank") and { rank = who:GetAttribute("Rank"), tag = who:GetAttribute("ClanTag") } or nil end,
		Key = function(m) return m and m.rank .. "." .. (m.tag or "") or "" end,
		Name = function(name, m) return m and m.tag and ("[%s] %s"):format(m.tag, name) or name end,
		Make = function() return { ImageTransparency = 1 } end, Set = function(l, m) l.mark = m end,
	},
	FriendMark = { COLOUR = "green", Is = function(p) return p.friend == true end, Make = function() return { Visible = false } end },
	Glacier = { SameSide = function(a, b) return sideOf(a) ~= nil and sideOf(a) == sideOf(b) end, ClassesOpen = function() return up.classes end },
}
mods.GrenadeDefs = (function()
	local src = read("src/ReplicatedStorage/GlacierModules/GrenadeDefs.luau")
	local a, b = src:find("function GrenadeDefs.SmokeRadius(", 1, true), src:find("return GrenadeDefs%s*$")
	return assert(loadstring("local GrenadeDefs = {} local function num(v, d) return tonumber(v) or d end\n" .. src:sub(a, b - 1) .. "\nreturn GrenadeDefs"))()
end)()
local holder = { WaitForChild = function(_, k) return k end }
local RS = { WaitForChild = function(_, k) return k == "GlacierModules" and holder or k end }
game = { GetService = function(_, k) return k == "Players" and Players or RS end }
mods.Flip = { Eyes = function() return Vector3.new(0, State.eyeHeight or 0, 0) end }
script = { Parent = setmetatable({ WaitForChild = function(_, k) return k end }, { __index = function(_, k) return k end }) }
require = function(k) return assert(mods[k], "no stand-in for " .. tostring(k)) end
local Names = assert(loadstring(read("src/ServerScriptService/Glacier1/Player/NameTags.luau"), "@NameTags"))()

--=====================================================================
-- STAND-INS FOR PEOPLE
--=====================================================================
local ids = 1
local function puppetAt(x, z)
	local head, torso = inst("Head", {}, { Position = Vector3.new(x, 4.5, z) }), inst("Torso", {}, { Position = Vector3.new(x, 3, z) })
	return inst("Puppet", { Head = head, Torso = torso })
end
local function player(name, side, x, z)
	ids = ids + 1
	local p = inst(name, {}, { UserId = ids, DisplayName = name, side = side })
	p.puppet = puppetAt(x, z)
	p.body = inst(ids .. "RawBody", { Puppet = p.puppet })
	bodies[ids .. "RawBody"] = p.body
	table.insert(players, p)
	return p
end
local function move(p, x, z) p.puppet.kids.Head.Position, p.puppet.kids.Torso.Position = Vector3.new(x, 4.5, z), Vector3.new(x, 3, z) end
local function run(sec) for _ = 1, math.floor(sec * 60 + 0.5) do clock = clock + 1 / 60 Names.Update(1 / 60) end end
-- How solid the name on a body is (0 with none), and its label.
local function shown(p)
	for g in pairs(guis) do
		if g.Adornee == p.puppet.kids.Head and g.Enabled then return 1 - g.label.TextTransparency, g.label end
	end
	return 0
end
local function solid(p) return (shown(p)) end
local function label(p) return select(2, shown(p)) end

--=====================================================================
-- YOUR OWN SIDE
--=====================================================================
local mate = player("Kestrel", "CT", 5, -50)
mate.attrs.Rank, mate.attrs.ClanTag = 4, "ICE"
run(0.5)
check(solid(mate) == 1, "a friend in view: named, " .. solid(mate))
check(label(mate).Text == "[ICE] Kestrel" and label(mate).TextColor3 == "150,208,255", "clan tag and name, in blue: " .. tostring(label(mate).Text))
walls[1] = { z = -30, top = 40 }
run(0.5)
check(math.abs(solid(mate) - 0.4) < 1e-6, "behind a wall: fainter, " .. solid(mate))
walls = {}
move(mate, 5, -260)
run(0.5)
check(math.abs(solid(mate) - 0.5) < 1e-6, "far off: fainter, " .. solid(mate))
move(mate, 5, 50)
run(0.5)
check(solid(mate) == 0, "behind you: not")
move(mate, 5, -50)
mate.puppet.attrs.Downed = true
run(0.5)
check(label(mate).TextColor3 == "255,170,70", "down: in another colour")
mate.puppet.attrs.Downed = nil

--=====================================================================
-- THE ENEMY
--=====================================================================
local foe = player("Voss", "T", 20, -100)
run(0.5)
check(solid(foe) == 0, "an enemy across the map, in plain sight: not named")
move(foe, 0, -100)
run(0.4)
check(solid(foe) == 1 and label(foe).TextColor3 == "232,78,58", "under the crosshair: named, in red")
move(foe, 20, -100)
run(0.2)
check(solid(foe) == 1, "the crosshair just off them: still")
run(0.8)
check(solid(foe) == 0, "and then gone")
move(foe, 0, -100)
walls[1] = { z = -60, top = 40 }
run(0.5)
check(solid(foe) == 0, "aimed at through a wall: never")
walls[1] = { z = -60, top = 40, see = 0.7 }
run(0.5)
check(solid(foe) == 1, "through glass: yes")
walls[1] = { z = -60, top = 3.6 }
run(0.5)
check(solid(foe) == 1, "over cover, only the head showing: yes")
walls[1] = { z = -60, top = 40 }
run(0.15)
run(0.4)
check(solid(foe) == 0, "stepped behind the wall: gone, crosshair on them or not")
walls = {}
move(foe, 0, -400)
run(1)
check(solid(foe) == 0, "past sv_names_range: not even aimed at")
move(foe, 12, -20)
run(0.5)
check(solid(foe) == 1, "close, without aiming at them")
walls[1] = { z = -10, top = 40 }
run(0.6)
check(solid(foe) == 0, "close, on the other side of a wall: no")
walls = {}
-- Smoke.
grenades.kids.a = inst("Smoke", {}, { Position = Vector3.new(6, 4, -10) })
for k, v in pairs({ Smoke = true, SmokeRadius = 12, SmokeTime = 16, SmokeBloom = 1.4, SmokeStarted = clock - 3 }) do grenades.kids.a.attrs[k] = v end
run(0.6)
check(solid(foe) == 0, "smoke between: no")
clock = clock + 20
run(0.5)
check(solid(foe) == 1, "and when it has gone, yes")
foe.attrs.Invisible = true
run(0.6)
check(solid(foe) == 0, "made invisible: no")
foe.attrs.Invisible = nil
run(0.5)
foe.puppet.attrs.Dead = true
run(0.5)
check(solid(foe) == 0, "dead: no")
foe.puppet.attrs.Dead = nil

--=====================================================================
-- BOTS, MODES, MENUS
--=====================================================================
local bot = { puppet = puppetAt(-6, -20) }
bot.puppet.attrs.BotPlayer, bot.puppet.attrs.SpectateName, bot.puppet.side = true, "Halloran", "CT"
npcs.kids.bot = inst("Bot", { Puppet = bot.puppet })
local grunt = { puppet = puppetAt(-3, -15) }
npcs.kids.grunt = inst("Soldier", { Puppet = grunt.puppet })
run(0.5)
check(solid(bot) == 1 and label(bot).Text == "Halloran", "a bot playing as a player: named")
check(solid(grunt) == 0, "any other NPC: not")
Spectate.target = npcs.kids.bot
run(0.5)
check(solid(bot) == 0, "whoever you are spectating: not")
Spectate.target = nil
cvars.sv_names = "friends"
run(0.6)
check(solid(bot) == 1 and solid(mate) == 1 and solid(foe) == 0, "friends: your own side alone")
cvars.sv_names = "all"
me.side = nil
run(0.6)
check(solid(mate) == 0 and label(foe) and label(foe).TextColor3 == "232,78,58", "free for all: nobody is yours")
cvars.mp_coop = true
run(0.5)
check(solid(mate) == 1 and label(mate).TextColor3 == "150,208,255", "co-op: everybody is")
cvars.mp_coop, me.side = false, "CT"
-- On your friends list.
mate.friend, foe.friend = true, true
run(0.5)
check(label(mate).TextColor3 == "green" and label(foe).TextColor3 == "232,78,58", "a friend: green on your side, still red against you")
check(Names.Colour(true, true, true) == "255,170,70" and Names.Colour(true, false, false) == "150,208,255", "down before friend")
local line = Names.Line({}, 22)
Names.Fill(line, foe, "Foe", false, false)
check(line.friend.Visible == true and line.label.Text == "Foe", "and FRIEND beside either")
mate.friend, foe.friend = nil, nil
Names.Fill(line, foe, "Foe", false, false)
check(line.friend.Visible == false, "or not")
run(0.5)
local function count() local c = 0 for _ in pairs(guis) do c = c + 1 end return c end
check(count() == 3, "one label a body: " .. count())
for _, off in ipairs({
	{ "the menu open", State, "menuOpen", true }, { "classes open", up, "classes", true }, { "a cutscene", up, "scene", true },
	{ "the mod menu's own names", mods.Glacier, "EspNames", true }, { "cl_names 0", cvars, "cl_names", false }, { "the HUD hidden", cvars, "cl_hud", false }, { "sv_names off", cvars, "sv_names", "off" },
}) do
	local was = off[2][off[3]]
	off[2][off[3]] = off[4]
	run(0.05)
	check(count() == 0, off[1] .. ": none")
	off[2][off[3]] = was
	run(0.5)
	check(solid(mate) == 1, off[1] .. ", and back")
end
mate.body.Parent = nil
bodies[mate.UserId .. "RawBody"] = nil
run(0.3)
check(count() == 2, "a body gone takes its name with it")

--=====================================================================
-- OVER THE SHOULDER
--=====================================================================
move(foe, 0, -100)
cam.CFrame.Position = Vector3.new(6, 7, 8)
State.isThirdPerson, State.playerBody, State.eyeHeight = true, { Position = Vector3.new(0, 3, 0) }, 2
run(0.5)
check(solid(foe) == 1, "third person: where the shot will go, not the middle of the camera")

print(("name tags: %d checks, %d bad"):format(n, bad))
os.exit(bad == 0 and 0 or 1)
