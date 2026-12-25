-- tools/test_modaim.lua: THE MOD MENU'S AIMBOT and who it will not aim at: the
-- real Glacier.Friendly and the real aimbot (Console/ModMenu/Effects), outside
-- Roblox. Run by tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_modaim.lua <repo root>

local root = arg[1] or "."
local bad, n = 0, 0
local function check(ok, what) n = n + 1 if not ok then bad = bad + 1 print("FAIL: " .. what) end end
local function read(p) local f = assert(io.open(root .. "/" .. p)) local s = f:read("*a") f:close() return s end
local function cut(src, from, to)
	local a = assert(src:find(from, 1, true), from)
	local b = assert(src:find(to, a, true), to)
	return (src:sub(a, b - 1):gsub("([%w_%.]+)%s*%-=%s*([^\n]-)( end\n)", "%1 = %1 - (%2)%3"))
end

local V = {}
Vector3 = { new = function(x, y, z) return setmetatable({ X = x, Y = y, Z = z }, V) end }
V.__index = function(v, k)
	if k == "Magnitude" then return math.sqrt(v.X ^ 2 + v.Y ^ 2 + v.Z ^ 2) end
	if k == "Unit" then return Vector3.new(v.X / v.Magnitude, v.Y / v.Magnitude, v.Z / v.Magnitude) end
	return V[k]
end
V.__sub = function(a, b) return Vector3.new(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
function V.Dot(a, b) return a.X * b.X + a.Y * b.Y + a.Z * b.Z end
Vector2 = { new = function(x, y) return { Magnitude = math.sqrt(x * x + y * y) } end }
math.clamp = function(v, a, b) return math.max(a, math.min(b, v)) end
typeof = function(x) return type(x) == "table" and x.class and "Instance" or type(x) end

local function inst(class, attrs, kids)
	local o = { class = class, attrs = attrs or {}, kids = kids or {}, Name = class }
	function o:IsA(c) return c == self.class or (c == "BasePart" and self.class == "Part") end
	function o:GetAttribute(k) return self.attrs[k] end
	function o:FindFirstChild(k) return self.kids[k] end
	function o:FindFirstChildWhichIsA() return nil end
	function o:IsDescendantOf() return true end
	return o
end

local cvars = { mp_coop = false, mp_friendlyfire = false }
local Glacier = {}
local env = setmetatable({ Glacier = Glacier, resolve = function(k) return k == "Config" and { Values = cvars } or nil end }, { __index = _G })
local function run(src, name) return setfenv(assert(loadstring(src, name)), env)() end
local facade = read("src/ReplicatedStorage/Glacier.luau")
run(cut(facade, "local function cfg()", "\n\n") .. "\n" .. cut(facade, "function Glacier.SideOf(", "-- MAY THIS PLAYER USE THAT"), "Friendly")

-- ---- the world: you at the origin, looking along -Z
local plr = inst("Player", { Aimbot = true })
plr.UserId, plr.Neutral, plr.Team = 1, false, { Name = "CT" }
local others, npcs, bodies = {}, {}, {}
env.plr = plr
env.Players = { GetPlayers = function() local l = { plr } for _, p in ipairs(others) do l[#l + 1] = p end return l end }
env.CollectionService = { GetTagged = function() return npcs end }
env.Workspace = { CurrentCamera = { CFrame = { Position = Vector3.new(0, 0, 0), LookVector = Vector3.new(0, 0, -1) } }, FindFirstChild = function(_, k) return bodies[k] end }
env.State = { currentWeaponStats = {}, cameraX = 0, cameraY = 0 }
env.Input = { IsDown = function() return true end }
env.Mods = { unfair = false, aimAt = "Head", adsOnly = true, visibleCheck = true, trickshot = false }
env.allowed = function() return true end
env.ownIgnore = function() return {} end
env.canSee = function() return true end
local step = run(cut(read("src/ServerScriptService/Glacier1/Console/ModMenu/Effects.luau"), "	local function aimTargets()", "	local function ownIgnore()")
	.. cut(read("src/ServerScriptService/Glacier1/Console/ModMenu/Effects.luau"), "	local autoFiring = false", "	RunService:BindToRenderStep(\"GlacierModMenuAim\"") .. "\nreturn aimbotStep", "aimbot")

local function puppet(x, z, attrs)
	local head = inst("Part") head.Position, head.Size = Vector3.new(x, 0, z), { Y = 1 }
	return inst("Model", attrs, { Head = head })
end
local function player(id, team, x, z)
	local p = inst("Player") p.UserId, p.Neutral, p.Team = id, team == nil, team and { Name = team } or nil
	bodies[id .. "RawBody"] = inst("Part", nil, { Puppet = puppet(x, z) })
	table.insert(others, p) return p
end
local function bot(team, x, z, peaceful) local m = puppet(x, z, { NPCTeam = team, NPCPeaceful = peaceful }) table.insert(npcs, m) return m end
-- Which way it turns you: the x of who it picked, as they all stand 100 away.
local function aims()
	env.State.cameraX, env.State.cameraY = 0, 0
	step()
	if env.State.cameraX == 0 then return nil end
	return math.floor(-math.tan(math.rad(env.State.cameraX)) * 100 + 0.5)
end
local function clear() others, npcs = {}, {} for k in pairs(bodies) do bodies[k] = nil end end

for _, unfair in ipairs({ false, true }) do
	env.Mods.unfair = unfair
	local how = unfair and "unfair: " or "aimbot: "
	clear() player(2, "CT", 3, -100) check(aims() == nil, how .. "not a teammate") player(3, "T", 20, -100) check(aims() == 20, how .. "the enemy past them")
	clear() bot("CT", 3, -100) check(aims() == nil, how .. "not a bot on your side") bot("T", -20, -100) check(aims() == -20, how .. "the enemy bot")
	cvars.mp_friendlyfire = true clear() player(2, "CT", 3, -100) bot("CT", 4, -100) check(aims() == nil, how .. "nor with friendly fire on") cvars.mp_friendlyfire = false
	plr.Team = { Name = "FFA" } clear() player(2, "FFA", 5, -100) check(aims() == 5, how .. "free for all: anyone") plr.Team = { Name = "CT" }
	clear() bot(nil, 6, -100) check(aims() == 6, how .. "a zombie") clear() bot(nil, 6, -100, true) check(aims() == nil, how .. "not one that is nobody's enemy")
	plr.Neutral, plr.Team = true, nil
	clear() player(2, nil, 5, -100) check(aims() == 5, how .. "no teams: anyone") cvars.mp_coop = true check(aims() == nil, how .. "co-op: not each other") bot(nil, 9, -100) check(aims() == 9, how .. "but what you fight") cvars.mp_coop = false
	plr.Neutral, plr.Team = false, { Name = "CT" }
end
check(Glacier.Friendly(nil, plr) == false and Glacier.Friendly(plr, nil) == false, "nobody is no friend")

-- ---- the menu's own bullets that find somebody
local server = read("src/ServerScriptService/Glacier1/ModMenuServer.server.luau")
env.typeof = function(x) return type(x) == "table" and getmetatable(x) == V and "Vector3" or typeof(x) end
local seek = run(cut(server, "local function enemiesNear(", "local function fireZone(") .. "\nreturn enemiesNear", "bullets")
local at = { [plr] = Vector3.new(0, 0, 0) }
env.positionOf = function(p) return at[p] end
V.__add = function(a, b) return Vector3.new(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end
clear()
local mate, foe = player(2, "CT", 0, 0), player(3, "T", 0, 0)
at[mate], at[foe] = Vector3.new(1, 0, 0), Vector3.new(8, 0, 0)
env.Registry = { NPC = { List = function() return { { model = bot("CT", 0, 0), pos = Vector3.new(2, 0, 0) }, { model = bot("T", 0, 0), pos = Vector3.new(6, 0, 0) } } end } }
local found = seek(Vector3.new(0, 0, 0), 60, plr)
check(#found == 2 and found[1].d == 6 and found[2].d == 8, "magic and lightning: enemies only, nearest first, " .. #found)

print(("modaim: %d checks, %d bad"):format(n, bad))
if bad > 0 then os.exit(1) end
