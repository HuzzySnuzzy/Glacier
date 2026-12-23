-- tools/test_npc_downed.lua: an NPC down in a last stand (Glacier1/NPCDowned)
-- lies down, and fights from there. Outside Roblox. Run by
-- tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_npc_downed.lua <repo root>

local root = arg[1] or "."
local fails = 0
local function check(cond, what) if not cond then fails = fails + 1 print("FAIL: " .. what) end end
local function read(path) local f = assert(io.open(root .. "/" .. path)) local s = f:read("*a") f:close() return s end
local function near(a, b, by) return math.abs(a - b) <= (by or 1e-3) end

-- STAND-INS ------------------------------------------------------------------
local V = {}
V.__index = function(v, k)
	if k == "Magnitude" then return math.sqrt(v.X ^ 2 + v.Y ^ 2 + v.Z ^ 2) end
	return V[k]
end
local function vec(x, y, z) return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0 }, V) end
V.__add = function(a, b) return vec(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end
V.__sub = function(a, b) return vec(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
Vector3 = { new = vec }
-- A frame: where, and the turns put on it in order.
local F = {}
F.__index = F
F.__mul = function(a, b) return setmetatable({ at = a.at, tilt = a.tilt + b.tilt }, F) end
CFrame = {
	new = function(v) return setmetatable({ at = v, tilt = 0 }, F) end,
	Angles = function(x) return setmetatable({ at = vec(), tilt = x }, F) end,
}

local Downed = dofile(root .. "/src/ServerScriptService/Glacier1/NPCDowned.luau")

local sees, shots, turns, off, dead = nil, 0, 0, false, false
Downed.Bind({
	perceive = function() if sees then return sees.who, sees.at, 1 end end,
	spot = function(npc, now, who, at)
		if npc.spotted ~= who then npc.nextFire = now + 0.3 end
		npc.spotted, npc.target, npc.visible, npc.lastSeenPos, npc.lastSeenAt = who, who, true, at, now
	end,
	targetAlive = function() return not dead end,
	turnToward = function() turns = turns + 1 end,
	eyeOf = function(npc) return npc.pos + vec(0, Downed.EYE, 0) end,
	flat = function(v) return vec(v.X, 0, v.Z) end,
	shoot = function(npc, now) shots = shots + 1 npc.nextFire = now + 0.1 end,
	disabled = function() return off end,
})

local function body(attrs)
	local m = { attrs = attrs or {} }
	function m:GetAttribute(k) return self.attrs[k] end
	function m:SetAttribute(k, v) self.attrs[k] = v end
	return m
end
local clock = 100
local function make(over)
	local npc = { pos = vec(0, 5, 0), model = body(), stats = {}, def = { memory = 1 }, state = "attack", target = "old", moveTo = vec(9, 0, 0) }
	for k, v in pairs(over or {}) do npc[k] = v end
	return npc
end
local function run(npc, seconds)
	for _ = 1, math.floor(seconds * 60 + 0.5) do
		clock = clock + 1 / 60
		Downed.Ease(npc, 1 / 60)
		if npc.downed then Downed.Step(npc, clock, 1 / 60, 0.15) end
	end
end

-- IT LIES DOWN ----------------------------------------------------------------
do
	local npc = make()
	check((npc.lie or 0) == 0, "standing, it lies not at all")
	Downed.Set(npc, true)
	check(npc.downed and npc.state == "downed" and npc.target == nil, "down: its fight forgotten")
	check(npc.model.attrs.LieTilt == -Downed.TILT and npc.model.attrs.LieHeight == Downed.HEIGHT, "the clients are told how it lies")
	run(npc, 0.05)
	check(npc.lie > 0.1 and npc.lie < 0.9, "it goes over, not all at once: " .. tostring(npc.lie))
	run(npc, 1)
	check(npc.lie == 1, "all the way down in a second")
	check(npc.moveTo == nil, "it goes nowhere")
	local at = Downed.Root(npc, 3, CFrame.Angles(0))
	check(near(at.at.Y, 5 + Downed.HEIGHT) and near(math.deg(at.tilt), Downed.TILT), "on its back, by the floor")
	Downed.Set(npc, false)
	check(npc.downed == nil and npc.state == "roam", "up again")
	check(npc.model.attrs.LieTilt == nil and npc.model.attrs.LieHeight == nil, "and the clients know")
	run(npc, 1)
	check(npc.lie == 0, "standing again in a second")
	at = Downed.Root(npc, 3, CFrame.Angles(0))
	check(near(at.at.Y, 8) and near(at.tilt, 0), "its root where it stands")
end
do   -- a body of another shape
	local npc = make({ model = body({ FreeBody = true }) })
	Downed.Set(npc, true)
	run(npc, 1)
	check((npc.lie or 0) == 0 and npc.model.attrs.LieTilt == nil, "a body of another shape is not tipped over")
end

-- IT FIGHTS -------------------------------------------------------------------
do
	local npc = make()
	Downed.Set(npc, true)
	sees, shots, turns = nil, 0, 0
	run(npc, 1)
	check(shots == 0, "nothing to see: it doesn't fire")
	sees = { who = "zombie", at = vec(10, 5 + Downed.EYE + 10, 0) }
	run(npc, 0.2)
	check(shots == 0, "newly seen: not before it has reacted")
	run(npc, 1)
	check(shots >= 5, "it fires from the floor: " .. shots)
	check(turns > 0, "turned to it")
	check(near(npc.pitch, 45, 1), "aimed up at it: " .. tostring(npc.pitch))
	check(npc.state == "downed", "still down")
	sees = nil
	run(npc, 0.3)
	local had = shots
	run(npc, 0.5)
	check(shots == had and npc.target == "zombie", "out of sight: it holds its fire, and remembers")
	run(npc, 1)
	check(npc.target == nil, "then forgets")
	check(near(npc.pitch, 0, 1), "its gun level again")
end
for what, over in pairs({
	["unarmed"] = { stats = false },
	["stunned"] = { stunUntil = math.huge },
	["ai_disable"] = {},
	["what it sees is dead"] = {},
}) do
	local npc = make(over)
	if npc.stats == false then npc.stats = nil end
	Downed.Set(npc, true)
	sees, shots = { who = "zombie", at = vec(10, 7, 0) }, 0
	off, dead = what == "ai_disable", what == "what it sees is dead"
	run(npc, 1)
	check(shots == 0, what .. ": it doesn't fire")
	off, dead = false, false
end

-- THE SAME WAY DOWN AS A PLAYER'S BODY, and drawn there ------------------------
local visuals = read("src/ServerScriptService/Glacier1/Player/Visuals.luau")
check(visuals:find("math.rad(" .. Downed.TILT .. ")", 1, true), "tipped as far back as a player's (Visuals)")
check(visuals:find(Downed.HEIGHT .. " * bodyScale", 1, true) or visuals:find(Downed.HEIGHT .. "*bodyScale", 1, true), "as high off the floor as a player's (Visuals)")
local client = read("src/ServerScriptService/Glacier1/Player/init.client.luau")
check(client:find('packet.ANIM == "Downed"', 1, true), "the client doesn't stand a downed body back on its feet")
local server = read("src/ServerScriptService/Glacier1/NPCServer.server.luau")
for _, call in ipairs({ "Set(npc, down)", "Ease(npc, dt)", "Step(npc, now, dt", "Root(npc, rootHeight(npc)", "EYE" }) do
	check(server:find("API.Downed." .. call, 1, true), "NPCServer calls Downed." .. call)
end

print(fails == 0 and "npc downed: ok" or fails .. " failed")
os.exit(fails == 0 and 0 or 1)
