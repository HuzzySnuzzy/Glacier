-- tools/test_teleporter.lua: the Zombies teleporter with players and
-- soldiers (Gamemodes/Zombies/Teleporter), what a soldier decides about a
-- trip (SoldierSense.Trip), and a gun handed back when its owner is sent
-- away from the Upgrader -- outside Roblox, on stand-ins for the few things
-- of it they use. Run by tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_teleporter.lua <repo root>

local root = arg[1] or "."
local Z = root .. "/src/ServerStorage/Packs/Zombies/Gamemodes/Zombies/"
local fails = 0
local function check(cond, what) if not cond then fails = fails + 1 print("FAIL: " .. what) end end

-- STAND-INS ------------------------------------------------------------------
local V = {}
V.__index = function(v, k) if k == "Magnitude" then return math.sqrt(v.X ^ 2 + v.Y ^ 2 + v.Z ^ 2) end return V[k] end
local function vec(x, y, z) return setmetatable({ X = x, Y = y, Z = z }, V) end
V.__add = function(a, b) return vec(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end
V.__sub = function(a, b) return vec(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
Vector3 = { new = vec, zero = vec(0, 0, 0) }
local CF = {}
CF.__index = CF
local function cframe(p) return setmetatable({ Position = p }, CF) end
CF.__add = function(c, v) return cframe(c.Position + v) end
CFrame = { new = cframe, lookAt = function(p) return cframe(p) end }
Color3 = { fromRGB = function() return {} end }
Enum = setmetatable({}, { __index = function() return setmetatable({}, { __index = function() return "x" end }) end })
UDim2 = { fromOffset = function() end, fromScale = function() end }
warn = print
local I = {}
I.__index = I
function I:IsA(c) return self.Class == c or (c == "BasePart" and self.Class == "Part") end
function I:GetAttribute(k) return self.attrs[k] end
function I:SetAttribute(k, v) self.attrs[k] = v end
function I:FindFirstChild(n) return self.kids[n] end
function I:IsDescendantOf() return false end
function I:Destroy() end
Instance = { new = function(c) return setmetatable({ Class = c, attrs = {}, kids = {} }, I) end }
function typeof(v)
	local mt = getmetatable(v)
	return mt == V and "Vector3" or mt == CF and "CFrame" or mt == I and "Instance" or type(v)
end
local function thing(class, name, pos, attrs)
	local o = Instance.new(class)
	o.Name, o.DisplayName = name, name
	o.Position, o.Parent, o.Size, o.attrs = pos, true, vec(8, 0.5, 8), attrs or {}
	if pos then o.CFrame = cframe(pos) end
	return o
end

local clock, queue = 0, {}
task = { delay = function(s, fn) queue[#queue + 1] = { at = clock + s, fn = fn } end }
local function run(seconds, step)
	local stop = clock + seconds
	while clock < stop - 1e-9 do
		clock = clock + 0.05
		local due = {}
		for i = #queue, 1, -1 do
			if queue[i].at <= clock + 1e-9 then table.insert(due, 1, table.remove(queue, i)) end
		end
		table.sort(due, function(a, b) return a.at < b.at end)
		for _, d in ipairs(due) do d.fn() end
		if step then step(clock) end
	end
end

-- Luau's `x += 1` and the like, for Lua 5.1.
local function load51(path, ...)
	local f = assert(io.open(path))
	local src = f:read("*a")
	f:close()
	src = src:gsub("\n(%s*)([%w_%.]+) ([%+%-])= ([^\n]+)", "\n%1%2 = %2 %3 (%4)")
	return assert(loadstring(src, "@" .. path))(...)
end

-- A MAP: the pad, its mainframe, a room with two spots -----------------------
local pad = thing("Part", "Pad", vec(0, 0.25, 0), { Teleporter = "T", Cost = 0, Warmup = 3, Duration = 20, Cooldown = 30, LinkTime = 30 })
local main = thing("Part", "Main", vec(0, 3, -150), { Teleporter = "T" })
local d1 = thing("Part", "Dest1", vec(300, 0.25, 0), { Teleporter = "T" })
local d2 = thing("Part", "Dest2", vec(310, 0.25, 0), { Teleporter = "T" })
local tags = { ZombieTeleporter = { pad }, ZombieMainframe = { main }, ZombieTeleportDest = { d1, d2 }, ZombieTeleportCamera = {} }

local you, bob = thing("Player", "you"), thing("Player", "bob")
local s1, s2, s3 = thing("Model", "s1"), thing("Model", "s2"), thing("Model", "s3")
local zed = thing("Model", "zed")
local at, spared, events, left, power, denied = {}, {}, {}, {}, true, {}
local everyone = { players = {}, soldiers = {} }
local G = {
	PuppetOf = function(p) p.body = p.body or thing("Model", p.Name .. "'s") return p.body end,
	Move = function(p, cf) at[p] = cf.Position end,
	TeleportNPC = function(m, pos) at[m] = pos + vec(0, 2.5, 0) end,
	SpareNPC = function(_, who, on) spared[who] = on or nil end,
	Kill = function(m) m.attrs.Dead = true end,
}
local env = {
	G = G, tagged = function(_, t) return tags[t] or {} end, useable = function() end, sound = function() end,
	deny = function(p, why) denied[p] = why end, spend = function() return true end,
	event = function(p, what) events[p] = events[p] or {} events[p][what] = (events[p][what] or 0) + 1 end,
	eventAll = function() end, note = function() end, now = function() return clock end,
	power = function() return power end, hasPower = function() return true end,
	players = function() return everyone.players end, positionOf = function(p) return at[p] end,
	soldiers = function()
		local out = {}
		for _, m in ipairs(everyone.soldiers) do out[#out + 1] = { model = m, pos = at[m] } end
		return out
	end,
	spawnFor = function() return cframe(vec(50, 3, 50)) end,
	leaving = function(p) left[p] = (left[p] or 0) + 1 end,
	dropPowerup = function() end, delay = task.delay,
	zombies = function() return { zed } end, zombieAt = function() return at[zed] end,
}
local Teleporter = load51(Z .. "Teleporter.luau")
local tp = Teleporter.new({}, env)
local p = tp.pads[1]
local function place(t) for who, pos in pairs(t) do at[who] = pos end end
local function step(now) tp:Step(now) end
local function there(who) return at[who].X > 250 end

-- A SOLDIER ALONE DOES THE WHOLE TRIP ----------------------------------------
everyone.players, everyone.soldiers = { you }, { s1, s2, s3 }
place({ [you] = vec(80, 3, 0), [s1] = vec(1, 3, 0), [s2] = vec(2, 3, 2), [s3] = vec(60, 3, 0), [zed] = vec(40, 0, 0) })
check(not tp:Go(p, s1), "not linked: it doesn't go")
check(tp:StartLink(p, s1) and not tp:StartLink(p, s2), "a soldier starts the link, once")
run(5, step)
check(tp:Link(p, main, s1) and p.linkedBy == s1, "and makes it at the mainframe")
check(tp:Go(p, s1), "then off it goes")
run(1, step)
check(tp:Warming(p) and math.abs(tp:Warming(p) - 2) < 0.11, "two of its three seconds left")
check(s1.attrs.Sheltered and s2.attrs.Sheltered and not s3.attrs.Sheltered, "sheltered on the pad, not off it")
check(spared[s1] and not spared[you], "the zombies go for who is off the pad")
run(2.5, step)
check(there(s1) and there(s2) and not there(s3) and not there(you), "who was on the pad is there")
check(tp:Away(s1) == p and tp:Away(s2) == p and not tp:Away(s3) and not tp:Away(you), "and it knows who is away")
check((at[s1] - at[s2]).Magnitude > 2, "not one inside the other")
check(not s1.attrs.Sheltered and not p.linked and not tp:Set(p), "the shelter over, the link spent")
check(not events[s1], "no cutscene for a soldier")
run(23, step)
check(at[s1].X == 50 and at[s2].X == 50 and not tp:Away(s1), "back at the spawn when the time is up")
check(s1.attrs.Sheltered, "sheltered a moment to find its feet")
run(4, step)
check(not s1.attrs.Sheltered and not next(tp.inside), "then no more")

-- TOGETHER: four on two spots, and what a player leaves in the machine --------
run(40, step)
everyone.players = { you, bob }
place({ [you] = vec(0, 3, 0), [bob] = vec(1, 3, 1), [s1] = vec(2, 3, 0), [s2] = vec(-2, 3, 0), [s3] = vec(3, 3, 3) })
check(tp:OnUsed(you, pad) and p.linkUntil, "a player links it as before")
tp:OnUsed(you, main)
check(p.linked and p.linkedBy == you, "the link is theirs")
tp:OnUsed(you, pad)
run(1, step)
check(not spared[you], "everyone on the pad: the zombies come for it")
place({ [zed] = vec(5, 0, 5) })
run(0.2, step)
check(zed.attrs.Dead, "and burn up on it")
run(2.5, step)
local close = math.huge
for _, a in ipairs({ you, bob, s1, s2, s3 }) do
	check(there(a), a.Name .. " is there")
	for _, b in ipairs({ you, bob, s1, s2, s3 }) do
		if a ~= b then close = math.min(close, (at[a] - at[b]).Magnitude) end
	end
end
check(close > 2, "five on two spots, none inside another")
check(events[you].cutscene == 1, "the scene for a player")
run(23, step)
check(left[you] == 1 and left[bob] == 1 and not left[s1], "a player's gun in the machine is seen to as they leave")
check(events[you].cutscene == 2 and at[you].X == 50, "and they are back")

-- THE POWER OFF; A NEW GAME MID-TRIP -----------------------------------------
run(40, step)
power = false
check(not tp:StartLink(p, s1), "no power, no link")
power = true
place({ [s1] = vec(0, 3, 0) })
tp:StartLink(p, s1) tp:Link(p, main, s1) tp:Go(p, s1)
run(4, step)
check(tp:Away(s1) == p, "away again")
tp:Reset()
check(not tp:Away(s1) and not p.busy and not p.linked and not p.goesAt, "a new game: the trip is off")
at[s1] = vec(9, 3, 9)
run(30, step)
check(at[s1].X == 9, "and nobody is moved by the old one")
tp:StartLink(p, s1)
run(31, step)
check(not p.linkUntil and not p.linked, "a link not made in time lapses")

-- WHAT A SOLDIER DECIDES -----------------------------------------------------
local Sense = dofile(Z .. "SoldierSense.luau")
local function trip(over, drop)
	local f = { power = true, pad = true, mainframe = true, walk = 2, pays = true, age = 0 }
	for k, v in pairs(over or {}) do f[k] = v end
	if drop then f[drop] = nil end
	return Sense.Trip(f)
end
check(trip() == "go", "nothing in the way: goes and links it")
check(trip({ power = false }) == "power", "the power first")
check(trip({ pad = false }) == "pad" and trip({ mainframe = false }) == "mainframe", "a door in the way")
check(trip(nil, "pad") == "wait" and trip(nil, "mainframe") == "wait", "the way there being worked out")
check(trip({ pays = false }) == "save", "short of the price: saves")
check(trip({ busy = true, warming = 2.5 }) == "ride", "about to go, in reach: gets on")
check(trip({ busy = true, warming = 1 }) == "later", "about to go, too far: another time")
check(trip({ busy = true, warming = 2.5, pays = false }) == "later", "no points for it: not along for the ride")
check(trip({ busy = true }) == "later" and trip({ resting = true }) == "later" and trip({ linking = true }) == "later", "in use, resting, being linked")
check(trip({ linked = true, theirs = true, age = 10 }) == "later", "your link is yours")
check(trip({ linked = true, theirs = true, age = 100 }) == "go", "unless you leave it")
check(trip({ linked = true, mainframe = false }) == "go", "linked: no need of the mainframe")

-- A GUN IN THE MACHINE AS ITS OWNER IS SENT BACK -----------------------------
do
	workspace = { GetServerTimeNow = function() return clock end }
	local mods = { WaitForChild = function(s) return s end }
	game = { GetService = function() return mods end }
	local realRequire = require
	require = function() return { Defs = {}, StateOf = function() return nil end,
		Shared = function() return clock end, Delay = task.delay } end   -- (GameClock)
	local Upgrader = load51(Z .. "Upgrader.luau")
	local machine = thing("Part", "Upgrader", vec(300, 2, -10), { Power = false })
	local slots, got, points = { [1] = { class = "glock" } }, {}, 9000
	local stats = { glock = { name = "Glock", slot = "secondary", damage = 30 }, hellock = { name = "Hellock", slot = "secondary", upgraded = true } }
	local uenv = setmetatable({
		tagged = function() return { machine } end,
		G = {
			ActiveSlot = function() return 1 end, GetSlot = function(_, i) return slots[i] end,
			ClearSlot = function(_, i) slots[i] = nil end, PushInventory = function() end,
		},
		ItemRegistry = { Stats = function(c) return stats[c] end, Class = function(c) return stats[c] and c or nil end },
		isGun = function() return true end, spend = function(_, n) points = points - n return true end,
		giveGun = function(_, class, o) got[#got + 1] = { class = class, slot = o.slot, camo = o.camo } return true end,
		upgradeCamo = function() return "Obsidian_Red" end,
	}, { __index = env })
	local up = Upgrader.new({}, uenv, { weapons = { glock = { to = "hellock" } } })
	up:OnUsed(you, machine)
	check(points == 4000 and not slots[1] and up.machines[1].busy, "in goes the gun")
	run(2)
	up:HandBack(bob)
	check(#got == 0, "someone else leaving is nothing to it")
	up:HandBack(you)
	check(#got == 1 and got[1].class == "hellock" and got[1].slot == 1, "sent back halfway: the upgraded gun is in their hands, in its slot")
	run(60)
	check(#got == 1 and not up.machines[1].busy and up.machines[1].state == "", "once, and the machine is free")
	slots[1] = { class = "glock" }
	up:OnUsed(you, machine)
	run(8)
	check(up.machines[1].state == "ready", "done, waiting to be taken")
	up:HandBack(you)
	check(#got == 2 and up.machines[1].state == "", "sent back before taking it: theirs too")
	require = realRequire
end

print(fails == 0 and "teleporter: ok" or (fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
