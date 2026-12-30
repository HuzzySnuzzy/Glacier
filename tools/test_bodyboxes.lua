-- tools/test_bodyboxes.lua: other bodies in your way (Player/BodyBoxes and
-- GlacierModules/BodyBox, the real ones), outside Roblox: a player and an NPC
-- are their collision boxes, wherever the body drawn in them has its arms; you
-- slide along one, slip round its corner, are let off its top and never out
-- the far side; and an NPC stops at a player's box. Run by
-- tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_bodyboxes.lua <repo root>

local root = arg[1] or "."
local bad, n = 0, 0
local function check(ok, what) n = n + 1 if not ok then bad = bad + 1 print("FAIL: " .. what) end end
local function near(a, b, e) return math.abs(a - b) <= (e or 0.01) end

local vm = {}
local function vec(x, y, z) return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0, kind = "Vector3" }, vm) end
vm.__index = function(v, k) if k == "Magnitude" then return math.sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z) end end
vm.__add = function(a, b) return vec(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end
vm.__sub = function(a, b) return vec(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
vm.__mul = function(a, b) return vec(a.X * b, a.Y * b, a.Z * b) end
vm.__eq = function(a, b) return a.X == b.X and a.Y == b.Y and a.Z == b.Z end
Vector3 = { new = vec, zero = vec() }
CFrame = { new = function(p) return { Position = p, kind = "CFrame" } end }
Color3 = { fromRGB = function() return {} end }
Enum = { Material = {} }
typeof = function(v) return type(v) == "table" and v.kind or type(v) end

local function inst(class, name)
	local o = { Name = name, class = class, kids = {}, attrs = {} }
	function o:IsA(c) return c == self.class or c == "BasePart" and self.class == "Part" end
	function o:FindFirstChild(k) for _, c in ipairs(self.kids) do if c.Name == k then return c end end end
	function o:GetChildren() return self.kids end
	function o:GetAttribute(k) return self.attrs[k] end
	function o:Destroy() self.Parent = nil end
	return o
end
local function put(o, into) table.insert(into.kids, o) o.Parent = into return o end
local added, removed
workspace = inst("Workspace")
workspace.ChildAdded = { Connect = function(_, f) added = f end }
workspace.ChildRemoved = { Connect = function(_, f) removed = f end }
workspace.CurrentCamera = inst("Camera")
Instance = { new = function(c) return inst(c) end }

local Config = { mv_cornerSlide = 0.25, mv_npcBlockAbove = 3 }
local State = { baseSize = vec(2, 5, 2) }
local function read(p) local f = assert(io.open(root .. "/" .. p)) local s = f:read("*a") f:close() return s end
local me = { UserId = 7 }
local BodyBox = assert(loadstring(read("src/ReplicatedStorage/GlacierModules/BodyBox.luau"), "@BodyBox"))()
local mods = { Config = Config, BodyBox = BodyBox, State = State }
local headUp = true              -- the root sent: on its feet, or on its head
local folder = { WaitForChild = function(_, k) return k end }
game = { GetService = function(_, k) return k == "Players" and { LocalPlayer = me } or { WaitForChild = function() return folder end } end }
script = { Parent = { State = "State" } }
require = function(k) return assert(mods[k], k) end

-- Somebody, with a body standing at a place.
local function player(id, at)
	local hull, puppet = inst("Part", id .. "RawBody"), inst("Model", "Puppet")
	hull.Size, hull.CFrame = vec(2, 5, 2), CFrame.new(vec(900, 0, 900))
	hull.CanCollide, hull.CanQuery = true, true
	put(puppet, hull) put(hull, workspace)
	if added then added(hull) end
	return { UserId = id, Parent = true, hull = hull, puppet = puppet, at = at }
end
local early = player(3, vec())
local own = inst("Part", "7RawBody")
own.Size = vec(2, 5, 2)
put(own, workspace)
local Boxes = assert(loadstring(read("src/ServerScriptService/Glacier1/Player/BodyBoxes.luau"), "@BodyBoxes"))()

local SIZE = vec(1.96, 4.96, 1.96)
local wall                       -- z of a wall nothing gets past, going up in z
local function sweep(from, by)
	if wall and by.Z > 0 and from.Z + by.Z > wall then return { Distance = math.max(wall - from.Z, 0) } end
end
-- A run at `vel` for t seconds: where you end up.
local function run(pos, vel, t, each)
	local dt = 1 / 64
	Boxes.Block(vec(500, 2.5, 500), vec(), SIZE, dt, sweep)   -- (from elsewhere: no side of anybody kept)
	for i = 1, math.floor(t / dt + 0.5) do
		if each then each(i) end
		local v = Boxes.Clip(pos, vel, SIZE)
		pos = pos + v * dt
		pos = (Boxes.Block(pos, v, SIZE, dt, sweep))
	end
	return pos
end
local function clearOf(pos, at, w) return math.max(math.abs(pos.X - at.X), math.abs(pos.Z - at.Z)) >= (w or 1.98) - 0.02 end

--=====================================================================
-- THE HULLS
--=====================================================================
check(#Boxes.Hulls() == 1 and Boxes.Hulls()[1] == early.hull, "whoever was there first is known, and not your own")
check(early.hull.CanCollide == false and early.hull.CanQuery == false and early.hull.LocalTransparencyModifier == 1, "their hull met by nothing else, and not seen")
local mate = player(9, vec(0, 2.5, 0))
check(#Boxes.Hulls() == 2, "and whoever comes later")
table.remove(workspace.kids) removed(mate.hull)
check(#Boxes.Hulls() == 1, "gone: let go of")
put(mate.hull, workspace) added(mate.hull)

--=====================================================================
-- ANOTHER PLAYER
--=====================================================================
local function stand(p, at, tall)
	-- (Drawn with the root half a stud up and off to the side: a lean.)
	return Boxes.Place(p, p.puppet, setmetatable({ UpVector = vec(0, headUp and 1 or -1, 0) },
		{ __index = CFrame.new(at + vec(0.4, 0.5, 0)) }), vec(-0.4, -0.5, 0), tall or 5)
end
check(run(vec(0, 2.5, -6), vec(0, 0, 16), 1).Z > 5, "nothing heard of where they stand: not in the way")
stand(mate, mate.at)
check(mate.hull.CFrame.Position == mate.at and mate.hull.Size == vec(2, 5, 2), "their RawBody is put where they stand, whatever the body drawn does")
check(select(2, stand(mate, mate.at)) == mate.at.Y - 2.5, "their feet at the bottom of it")
headUp = false
check(select(2, stand(mate, mate.at)) == mate.at.Y + 2.5, "at the top of it, upside down")
headUp = true
check(near(run(vec(0, 2.5, -6), vec(0, 0, 16), 1).Z, -1.98, 0.16), "straight at them: stopped at their box")
check(near(run(vec(1.2, 2.5, -6), vec(0, 0, 16), 1).Z, -1.98, 0.16), "and well off the middle: a box, not a pole")
for _, speed in ipairs({ 2, 4, 16, 34 }) do
	local by = run(vec(1.85, 2.5, -4), vec(0, 0, speed), 10 / speed)
	check(by.Z > 5 and by.X >= 1.96, "a corner of you caught, at " .. speed .. ": round it, " .. by.X .. " " .. by.Z)
end
check(run(vec(2.1, 2.5, -6), vec(0, 0, 16), 1).Z > 9.9, "past them, clear: not touched at all")
local slid = run(vec(-1, 2.5, -4), vec(6, 0, 12), 1.2)
check(slid.X > 1.9 and slid.Z > 0, "at a slant: along the box, and past")
stand(mate, vec(0, 1.5, 0), 3)
check(run(vec(0, 5.6, -6), vec(0, 0, 16), 1).Z > 9.9, "crouched: jumped over")
check(near(run(vec(0, 4, -6), vec(0, 0, 16), 1).Z, -1.98, 0.16), "but not low")
stand(mate, vec(0, 60, 0), 500)
check(mate.hull.Size.Y == 5, "how tall they are is not theirs to make up")
Boxes.Place(mate, mate.puppet, CFrame.new(vec()), vec(0, 40, 0), 5)
check(run(vec(0, 2.5, -6), vec(0, 0, 16), 1).Z > 5, "nor a box far from them")
stand(mate, mate.at)
-- On top of one: off the side, not at once and not into a wall.
local top = run(vec(0.3, 4, 0.1), vec(), 1 / 64)
check(top.X > 0.3 and top.X < 0.8, "landed on: eased off, " .. top.X)
check(clearOf(run(vec(0.3, 4, 0.1), vec(), 0.3), mate.at), "until you are clear")
wall = 0.5
check(run(vec(0.1, 2.5, 0.3), vec(), 1).Z <= 0.5, "not through a wall")
wall = nil
local same = run(vec(0, 2.5, 0), vec(), 0.5)
check(clearOf(same, mate.at) and same.X < 0, "two in one place: one goes this way")
me.UserId = 11
check(run(vec(0, 2.5, 0), vec(), 0.5).X > 0, "the other that")
me.UserId = 7
for _, k in ipairs({ "Dead", "Downed" }) do
	mate.puppet.attrs[k] = true
	check(run(vec(0, 2.5, -6), vec(0, 0, 16), 1).Z > 5, k .. ": not in the way")
	mate.puppet.attrs[k] = nil
end
State.isDowned = true
check(run(vec(0, 2.5, 1), vec(), 1).Z == 1, "down yourself: whoever picks you up does not push you off")
State.isDowned = nil
Config.mv_playerBlock = false
check(run(vec(0, 2.5, -6), vec(0, 0, 16), 1).Z > 5, "mv_playerBlock 0: through them")
Config.mv_playerBlock = nil
Boxes.Place(mate, mate.puppet, CFrame.new(vec()), nil, nil)
check(run(vec(0, 2.5, -6), vec(0, 0, 16), 1).Z > 5, "nothing sent (noclip, a car): not in the way")

--=====================================================================
-- YOURS, SENT
--=====================================================================
check(Boxes.Mine() == nil, "no body: nothing to send")
State.playerBody, State.puppetBox = own, vec(0, -0.5, 0)
local off, tall = Boxes.Mine()
check(off == State.puppetBox and tall == 5, "from the root to the middle, and how tall")
for _, k in ipairs({ "dead", "noclip", "ufoFlying", "inVehicle" }) do
	State[k] = true
	check(Boxes.Mine() == nil, k .. ": in nobody's way")
	State[k] = nil
end

--=====================================================================
-- AN NPC
--=====================================================================
local npcs = put(inst("Folder", "NPCs"), workspace)
local zed, puppet = inst("Part", "NPC1"), inst("Model", "Puppet")
zed.Size, zed.Position = vec(2, 5, 2), vec(0, 2.5, 1.5)
put(puppet, zed) put(zed, npcs)
puppet.PrimaryPart = { Position = vec(0, 3, 0) }
check(near(run(vec(0, 2.5, -6), vec(0, 0, 16), 1).Z, -1.98, 0.16), "its box stands where it is drawn, not where the server has it by now")
check(near(run(vec(1.2, 2.5, -6), vec(0, 0, 16), 1).Z, -1.98, 0.16), "and is a box")
check(run(vec(0, 8.2, -6), vec(0, 0, 16), 1).Z < -1.8, "not hopped over")
puppet.attrs.BotPlayer = true
check(run(vec(0, 7.6, -6), vec(0, 0, 16), 1).Z > 5, "but a bot playing as a player is just its box")
puppet.attrs.BotPlayer = nil
-- It walks into you, against a wall.
wall = 2.2
local pos = vec(0, 2.5, 2.1)
puppet.PrimaryPart.Position = vec(0, 3, -2)
pos = run(pos, vec(), 1.5, function(i) puppet.PrimaryPart.Position = vec(0, 3, -2 + math.min(i * 0.05, 3)) end)
check(pos.Z <= 2.2 and pos.Z > 1.9, "pinned against a wall: you stay on your side of it, " .. pos.Z)
wall = nil
puppet.attrs.Dead = true
check(run(vec(0, 2.5, -6), vec(0, 0, 16), 1).Z > 5, "dead: no longer in the way")
puppet.attrs.Dead = nil

--=====================================================================
-- THE NPC'S OWN SIDE  (NPCServer: BodyBox.Keep)
--=====================================================================
local function walk(x, z, tx, tz, steps)
	for _ = 1, steps do
		local dx, dz = tx - x, tz - z
		local d = math.max(math.sqrt(dx * dx + dz * dz), 1e-6)
		local mx, mz = BodyBox.Keep(x, z, dx / d * 0.25, dz / d * 0.25, 2.15, 2.15, 0.1, 0.25)
		x, z = x + mx, z + mz
	end
	return x, z
end
local x, z = walk(-8, 0.5, 0, 0, 200)
check(near(x, -2.15) and math.abs(z) < 0.3, "an NPC walks up to a player's box and no further")
x, z = walk(-8, -7.9, 0, 0, 200)
check(math.max(math.abs(x), math.abs(z)) >= 2.149 and math.sqrt(x * x + z * z) < 2.5, "from a corner: along it to the near side, " .. x .. " " .. z)
x, z = walk(-1, 0.2, 0, 0, 40)
check(near(x, -2.15), "in one already: backs out")
local mx, mz = BodyBox.Keep(-2.15, 0, 0, 0.3, 2.15, 2.15, 0.1, 0.25)
check(mx == 0 and mz == 0.3, "along the side: not held")
-- A corridor six studs wide with the player in the middle of it: room for one
-- to squeeze by at the wall, not to walk through them.
for _, step in ipairs({ 0.1, 0.3, 0.7 }) do
	local px, pz = 1.98, -6
	for _ = 1, 200 do
		local ex, ez = BodyBox.Keep(px, pz, 0, step, 2.15, 2.15, 0.2, 0.25)
		px, pz = math.min(px + ex, 1.98), pz + ez
	end
	check(pz > 6, "by the wall, " .. step .. " a step: past them, " .. pz)
	px, pz = 1.7, -6
	for _ = 1, 200 do
		local ex, ez = BodyBox.Keep(px, pz, 0, step, 2.15, 2.15, 0.2, 0.25)
		px, pz = math.min(px + ex, 1.98), pz + ez
	end
	check(near(pz, -2.15), "nearer the middle: stopped, " .. pz)
end

--=====================================================================
-- SEEN
--=====================================================================
Config.cl_showbody = true
stand(mate, mate.at)
Boxes.Draw()
Config.cl_showbody = false
Boxes.Draw()

print(("body boxes: %d checks, %d bad"):format(n, bad))
