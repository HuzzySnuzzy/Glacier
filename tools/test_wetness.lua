-- tools/test_wetness.lua: bodies and guns wet in the rain and frozen in the
-- cold, and in water (Player/Wetness),
-- outside Roblox, on stand-ins for the few things of it that it uses. Run by
-- tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_wetness.lua <repo root>

local root = arg[1] or "."
local fails = 0
local function check(cond, what) if not cond then fails = fails + 1 print("FAIL: " .. what) end end

-- STAND-INS ------------------------------------------------------------------
math.clamp = function(v, a, b) return math.max(a, math.min(b, v)) end
local V = {}
V.__index = function(v, k) if k == "Magnitude" then return math.sqrt(v.X ^ 2 + v.Y ^ 2 + v.Z ^ 2) end return V[k] end
local function vec(x, y, z) return setmetatable({ X = x, Y = y, Z = z }, V) end
V.__sub = function(a, b) return vec(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
V.__mul = function(a, k) return vec(a.X * k, a.Y * k, a.Z * k) end
function V.Lerp(a, b, k) return vec(a.X + (b.X - a.X) * k, a.Y + (b.Y - a.Y) * k, a.Z + (b.Z - a.Z) * k) end
V.__eq = function(a, b) return a.X == b.X and a.Y == b.Y and a.Z == b.Z end
Vector3 = { new = vec, zero = vec(0, 0, 0) }
Vector2 = { zero = {}, new = function(x, y) return { X = x, Y = y } end }
local C = {}
C.__index = C
C.__eq = function(a, b) return a.R == b.R and a.G == b.G and a.B == b.B end
CFrame = { new = function() return CFrame.any end, Angles = function() return CFrame.any end }
CFrame.any = setmetatable({ RightVector = vec(1, 0, 0), UpVector = vec(0, 1, 0), LookVector = vec(0, 0, -1) }, { __mul = function() return CFrame.any end })
Color3 = { new = function(r, g, b) return setmetatable({ R = r, G = g, B = b }, C) end }
Color3.fromRGB = function(r, g, b) return Color3.new(r / 255, g / 255, b / 255) end
function C.Lerp(a, b, k) return Color3.new(a.R + (b.R - a.R) * k, a.G + (b.G - a.G) * k, a.B + (b.B - a.B) * k) end
ColorSequence = { new = function(...) return { ... } end }
NumberSequenceKeypoint = ColorSequence
local function byte(c) local function q(v) return math.floor(v * 255 + 0.5) / 255 end return Color3.new(q(c.R), q(c.G), q(c.B)) end
NumberRange = { new = function(...) return { ... } end }
NumberSequence = NumberRange
function typeof(v)
	local m = getmetatable(v)
	return m == V and "Vector3" or m == C and "Color3" or type(v)
end
Enum = setmetatable({}, { __index = function(t, k)
	local e = setmetatable({ GetEnumItems = function() return { 1, 2, 3, 4, 5, 6 } end }, { __index = function(_, n) return k .. n end })
	rawset(t, k, e)
	return e
end })

local PROPS = {
	Part = { Transparency = 0, LocalTransparencyModifier = 0, Reflectance = 0, Color = Color3.new(1, 1, 1), Size = vec(1, 1, 1), Position = vec(0, 5, 0), CFrame = CFrame.any },
	Shirt = { Color3 = Color3.new(1, 1, 1) }, Pants = { Color3 = Color3.new(1, 1, 1) },
	SpecialMesh = { TextureId = "", VertexColor = vec(1, 1, 1), MeshType = "MeshTypeFileMesh", Scale = vec(1, 1, 1), Offset = vec(0, 0, 0) },
	Weld = {},
	SurfaceAppearance = { Color = Color3.new(1, 1, 1) },
	Texture = { Transparency = 0, LocalTransparencyModifier = 0 },
	ParticleEmitter = { Rate = 20 },
	Model = {}, Folder = {},
}
local IS = { Part = "BasePart", Texture = "Decal" }
local I = {}
writes = 0
local function make(class, name, parent, props)
	local o = setmetatable({}, I)
	rawset(o, "p", { ClassName = class, Name = name or class })
	rawset(o, "kids", {})
	rawset(o, "attrs", {})
	for k, v in pairs(PROPS[class]) do o.p[k] = v end
	for k, v in pairs(props or {}) do o[k] = v end
	if parent then o.Parent = parent end
	return o
end
local M = {}
function M:IsA(c) return self.p.ClassName == c or IS[self.p.ClassName] == c end
function M:GetChildren() local t = {} for i, k in ipairs(self.kids) do t[i] = k end return t end
function M:GetDescendants()
	local t = {}
	for _, k in ipairs(self.kids) do t[#t + 1] = k for _, d in ipairs(k:GetDescendants()) do t[#t + 1] = d end end
	return t
end
function M:FindFirstChild(n) for _, k in ipairs(self.kids) do if k.Name == n then return k end end end
function M:FindFirstChildWhichIsA(c) for _, k in ipairs(self.kids) do if k:IsA(c) then return k end end end
function M:GetAttribute(k) return self.attrs[k] end
function M:SetAttribute(k, v) self.attrs[k] = v end
function M:IsDescendantOf(a) local n = self.Parent while n do if n == a then return true end n = n.Parent end return false end
function M:Destroy() self.Parent = nil end
function M:Clone()       -- (without what is not Archivable, as Roblox does)
	local c = make(self.p.ClassName, self.p.Name)
	for k, v in pairs(self.p) do if k ~= "Parent" then c.p[k] = v end end
	for k, v in pairs(self.attrs) do c.attrs[k] = v end
	for _, k in ipairs(self.kids) do if k.p.Archivable ~= false then k:Clone().Parent = c end end
	return c
end
I.__index = function(o, k)
	if M[k] then return M[k] end
	local v = o.p[k]
	if v == nil and k ~= "Parent" and k ~= "PrimaryPart" then error(k .. " is not a member of " .. o.p.ClassName) end
	return v
end
I.__newindex = function(o, k, v)
	if o.p.ClassName == "Texture" and o.p.Parent then writes = writes + 1 end   -- (one on a body: each has it built again)
	if k == "Parent" then
		local old = o.p.Parent
		if old then for i, c in ipairs(old.kids) do if c == o then table.remove(old.kids, i) break end end end
		if v then table.insert(v.kids, o) end
	elseif k == "Color" and o.p.ClassName == "Part" then
		v = byte(v)   -- a part keeps its colour in bytes
	end
	o.p[k] = v
end
Instance = { new = function(class) return make(class) end }

local world, npcs, corpses = make("Folder", "Workspace"), make("Folder", "NPCs"), make("Folder", "Corpses")
npcs.Parent, corpses.Parent = world, world
for _, f in ipairs({ npcs, corpses }) do rawset(f.p, "Parent", world) end
rawset(world, "p", setmetatable({ CurrentCamera = { CFrame = { Position = vec(0, 5, 0) } } }, { __index = world.p }))

local clock, rain, dry, cold, heat = 0, 0, false, 0, 0
os.clock = function() return clock end
local Config, State = { cl_weather_wet = 1, cl_weather_bodies = true }, {}
-- [body] = its ragdoll's record, [ragdoll] = its body (Player/Ragdoll).
local fallen, stoodFor = {}, {}
buffer = { copy = function(to, _, from) to[1], to[2] = from[1], from[2] end }
local ids = { beads = "rbxassetid://5", splash = "rbxassetid://6", drip = "rbxassetid://4", frost = "rbxassetid://55" }
local stubs = {
	Config = Config, State = State,
	Gunsmith = { IsGlass = function(p) return p.Transparency > 0.05 or p.Name == "Lens" end },
	Rain = { Image = function(k) return ids[k] end, Amount = function() return rain end, Over = function() return dry and 0 or rain end,
		Open = function() return not dry end },
	BarrelHeat = { Of = function() return heat end },
	Ragdoll = { Folder = function() return corpses end, Of = function(o) return fallen[o] end, Original = function(c) return stoodFor[c] end },
}
-- How warm it is where a body is (Regions), by its X.
local places = nil
stubs.Temperature = assert(loadfile(root .. "/src/ReplicatedStorage/GlacierModules/Temperature.luau"))()
stubs.Regions = { TemperatureAt = function(at) return places and places(at) or 21 end, AnyCold = function() return places ~= nil end }
-- Water: one pool, up to `pool`, its bottom at `bed`; none while nil.
local pool, bed = nil, -100
stubs.Water = { WAIST = 2, Any = function() return pool ~= nil end,
	Contains = function(at) return pool ~= nil and at.Y <= pool and at.Y >= bed end,
	Surface = function(at) return pool ~= nil and at.Y <= pool and at.Y >= bed and pool or nil end }
-- Live pictures: none at first (a game that doesn't allow them), then below
-- with them: a picture is a number of drops, 0 to 40, and of steps of frost.
local live, made, drawn = false, 0, 0
stubs.LivePictures = {
	Load = function(id, _, done) done(live and id or nil) end,
	Breather = function() end,
	Fade = function(pixels) return pixels end,
	Gathering = function(_, _, steps) return { steps = steps, clear = 1 } end,
	Growing = function(_, _, steps, seeds) return { steps = steps, clear = 2, seeds = seeds } end,
	Empty = function(_, _, was) local p = was or {} p.at, p.out = {}, { 0, 0 } return p end,
	New = function(size) if size > 100 then made = made + 1 end return {} end,
	Drop = function(image) image.gone = true end,
	Put = function(t, image) assert(not image.gone, "a picture let go was put on again") t.ColorMapContent = image return true end,
	Lay = function(coats, p, k, step)
		if not coats[k] then return false end
		local was = p.at[k] or 0
		p.at[k], p.out[k] = step, step
		return was ~= step
	end,
	Write = function(image, _, out) image.drops, image.frost = out[1], out[2] drawn = drawn + 1 end,
}
stubs.LivePictures.Draw = stubs.LivePictures.Write
local function finder() return setmetatable({ WaitForChild = function(_, n) return n end }, { __index = function(_, k) return k end }) end
game = { GetService = function(_, n)
	if n == "Workspace" then return world end
	if n == "Players" then return { GetPlayers = function() return {} end } end
	return { WaitForChild = finder }
end }
script = { Parent = finder() }
require = function(n) return assert(stubs[n], "no stand-in for " .. tostring(n)) end

stubs.LocalHide = { AWAY = "PutAway" }
stubs.R15Skin = assert(loadfile(root .. "/src/ReplicatedStorage/GlacierModules/R15Skin.luau"))()
local Wet = assert(loadfile(root .. "/src/ServerScriptService/Glacier1/Player/Wetness.luau"))()
local function run(s) for _ = 1, math.ceil(s / 0.1) do clock = clock + 0.1 Wet.Update(0.1, cold) end end

-- A BODY WITH A GUN ------------------------------------------------------------
local function body(at)
	local hull = make("Part", "NPC1", npcs)
	local p = make("Model", "Puppet", hull)
	local head = make("Part", "Head", p, { Position = at, Color = Color3.new(0.8, 0.6, 0.5) })
	make("SpecialMesh", "Mesh", head, { MeshType = "MeshTypeHead", Scale = vec(1.25, 1.25, 1.25) })
	make("Part", "Torso", p, { Color = Color3.new(0.31, 0.42, 0.17), Reflectance = 0.05 })
	make("Part", "Left Arm", p)
	make("Shirt", "Shirt", p, { Color3 = Color3.new(1, 0.9, 0.8) })
	make("SpecialMesh", "Hair", make("Part", "Handle", p), { TextureId = "rbxassetid://1" })
	local gun = make("Model", "Holding", p)
	make("Part", "Receiver", gun, { Color = Color3.new(0.2, 0.2, 0.2), Size = vec(0.3, 0.4, 3) })
	make("SurfaceAppearance", "Skin", make("Part", "Barrel", gun))
	make("Part", "Lens", gun)
	return p, hull, head
end
-- Everything about it, as one string, to compare.
local function look(m)
	local t = {}
	for _, d in ipairs(m:GetDescendants()) do
		local line = { d.Name, d.ClassName }
		for _, k in ipairs({ "Color", "Color3", "VertexColor", "Reflectance" }) do
			local v = d.p[k]
			if v ~= nil and typeof(v) ~= "table" then line[#line + 1] = type(v) == "number" and ("%.4f"):format(v) or ("%.4f %.4f %.4f"):format(v.R or v.X, v.G or v.Y, v.B or v.Z) end
		end
		for k in pairs(d.attrs) do line[#line + 1] = "@" .. k end
		t[#t + 1] = table.concat(line, "|")
	end
	table.sort(t)
	return table.concat(t, "\n")
end
local function count(m, name) local n = 0 for _, d in ipairs(m:GetDescendants()) do if d.Name == name then n = n + 1 end end return n end

local p, hull, head = body(vec(3, 5, 0))
local before = look(p)
run(2)
check(look(p) == before, "no rain changes nothing")

rain = 1.6
run(10)
local torso, gun = p:FindFirstChild("Torso"), p:FindFirstChild("Holding")
local recv = gun:FindFirstChild("Receiver")
check(torso.Color.G < 0.36 and torso.Reflectance > 0.12, "a body out in the rain is darker and shinier")
check(p:FindFirstChild("Shirt").Color3.R < 0.7, "its clothes darker still")
check(recv.Color.R == 51 / 255 and recv.Reflectance > 0.18, "its gun shines and keeps its colour")
check(gun:FindFirstChild("Lens").Reflectance == 0 and count(gun:FindFirstChild("Lens"), "GlacierWet") == 0, "a lens is left alone")
check(count(p, "GlacierWet") > 0 and count(p, "GlacierWetSpray") == 2 and torso:FindFirstChild("GlacierWetDrip").Rate > 1, "beads, spray and drips")
local soaked = look(p)
-- A round head: its picture shows on its front alone, so all of it is on a
-- shell round the head, outside the body.
local shell = world:FindFirstChild("GlacierWet")
local function pictures(m) local n = {} for _, d in ipairs(m:GetDescendants()) do if d:IsA("Texture") then n[#n + 1] = d end end return n end
check(count(head, "GlacierWet") == 0, "no beads on the head's own mesh")
check(shell and #shell:GetChildren() == 5 and #pictures(shell) == 9, "beads all round a round head and on top")
check(count(shell, "GlacierWetSpray") == 1, "rain bursts on the head you see, not its box")
for _, part in ipairs(shell:GetChildren()) do
	check(part.Transparency == 1 and part.CanCollide == false and part.CanQuery == false and part.Size.X < 0.8 and part.Size.Z < 1.23, "the shell is not there but for its beads")
	check(part:FindFirstChild("Weld").Part0 == head, "and goes where the head goes")
end
head.LocalTransparencyModifier = 1
run(0.1)
check(pictures(shell)[1].LocalTransparencyModifier == 1, "hidden with its head, at once")
run(0.3)
check(shell:GetDescendants() and (function() for _, d in ipairs(shell:GetDescendants()) do if d.Name == "GlacierWetSpray" then return d.Rate == 0 end end end)(), "nor anything bursting on it")
head.LocalTransparencyModifier = 0
run(20)
check(look(p) == soaked, "soaked is as wet as it gets: nothing builds up")

-- With an R15 body over one (roblox_r15): that one is wet, what is under it is left be.
do
	local m, over = body(vec(9, 5, 0))
	for _, d in ipairs(m:GetChildren()) do
		if d:IsA("BasePart") then d.Transparency = 1 d:SetAttribute("SkinHid", 0) end
	end
	local skin = make("Model", "R15Skin", m)
	local chest = make("Part", "UpperTorso", skin, { Color = Color3.new(0.31, 0.42, 0.17), Reflectance = 0.05 })
	make("Part", "LeftLowerLeg", skin)
	make("Part", "Head", skin, { Position = vec(9, 5, 0), Color = Color3.new(0.8, 0.6, 0.5) })
	make("Shirt", "Shirt", skin, { Color3 = Color3.new(1, 0.9, 0.8) })
	run(10)
	check(chest.Color.G < 0.36 and chest.Reflectance > 0.12 and skin:FindFirstChild("Shirt").Color3.R < 0.7, "an R15 body over one gets wet")
	check(count(skin, "GlacierWet") > 0 and chest:FindFirstChild("GlacierWetDrip").Rate > 1, "beads and drips on it")
	-- (What it wears in its hand: put away while it holds something, so not then.)
	PROPS.Accessory = {}
	local function wear(name, size)
		local acc = make("Accessory", name, skin, {})
		return make("Part", "Handle", acc, { Position = vec(9, 5, 0), Size = size or vec(1, 1, 1) }), acc
	end
	local cup = wear("Cup")
	cup.Transparency = 1
	cup:SetAttribute("PutAway", true)
	local hat = wear("Hat")
	run(3)
	check(count(cup, "GlacierWet") == 0 and count(hat, "GlacierWet") == 6, "a hat gets wet, not what is worn in the hand while that holds a gun")
	local gun = m:FindFirstChild("Holding")
	gun.Parent = nil
	cup.Transparency = 0
	cup:SetAttribute("PutAway", nil)
	run(6)
	check(count(cup, "GlacierWet") == 6, "with its hands empty that too")
	-- EVERY LIMB of it, however much bigger the hair, the pack and the rest it wears are.
	for _, name in ipairs(stubs.R15Skin.PARTS) do
		if not skin:FindFirstChild(name) then make("Part", name, skin, { Size = name:find("Hand") and vec(1, 0.3, 1) or vec(1, 1.1, 1) }) end
	end
	local big = {}
	for i = 1, 12 do big[i] = wear("Pack" .. i, vec(3, 3, 3 + i / 10)) end
	run(8)
	for _, name in ipairs(stubs.R15Skin.PARTS) do
		check(name == "Head" or count(skin:FindFirstChild(name), "GlacierWet") == 6, "beads on its " .. name)
	end
	local worn = 0
	for i = 1, 12 do worn = worn + (count(big[i], "GlacierWet") > 0 and 1 or 0) end
	check(worn >= 4 and worn < 12 and count(big[12], "GlacierWet") == 6, "and on the biggest of what it wears: " .. worn)
	-- (Put away: none new put on it.)
	local bag = wear("Bag", vec(4, 4, 4))
	bag:SetAttribute("PutAway", true)
	run(5)
	check(count(bag, "GlacierWet") == 0, "nothing put on what is out of sight")
	gun.Parent = m
	for _, name in ipairs({ "Torso", "Left Arm", "Head" }) do check(count(m:FindFirstChild(name), "GlacierWet") == 0, "none on the hidden " .. name) end
	check(m:FindFirstChild("Torso").Reflectance == 0.05, "which is left as it was")
	over:Destroy()
	run(1)
end

-- A corpse is a copy of it, wet: it dries to the look of the living, dry.
local corpse = p:Clone()
corpse.Name = "Puppet_Ragdoll"
corpse.Parent = corpses
-- Something recolours the torso while it is wet: that is its dry colour now.
torso.Color = Color3.new(0, 0, 1)
run(4)
check(torso.Color.B < 0.9 and torso.Color.B > 0.7, "recoloured while wet: wet in its new colour")

dry = true
run(4)
check(torso:FindFirstChild("GlacierWetSpray").Rate == 0 and torso:FindFirstChild("GlacierWetDrip").Rate > 0, "under a roof it drips and nothing bursts on it")
run(45)
check(torso.Color == Color3.new(0, 0, 1), "and dries to that colour")
torso.Color = Color3.new(0.31, 0.42, 0.17)
check(look(p) == before, "dry again under a roof, exactly as it was")
check(look(corpse) == before, "a corpse of a wet body dries to its dry look")
check(#shell:GetChildren() == 0, "no shells left on the dry")

-- Out of sight: nothing left running on it. The rain over: dry.
dry = false
run(10)
head.Position = vec(500, 5, 0)
run(1)
check(count(p, "GlacierWetSpray") + count(p, "GlacierWetDrip") + count(p, "GlacierWet") == 0, "nothing runs on one too far to see")
rain = 0
run(1)
check(look(p) == before, "and it is dry once the rain is over")

-- Switched off.
head.Position, rain = vec(3, 5, 0), 1.6
run(10)
check(look(p) ~= before, "wet again")
Config.cl_weather_wet = 0
run(0.5)
check(look(p) == before and look(corpse) == before and #shell:GetChildren() == 0, "cl_weather_wet 0 puts everything back")
Config.cl_weather_wet = 1
run(10)
check(#shell:GetChildren() == 10, "both heads again")
hull:Destroy()
run(0.1)
check(#shell:GetChildren() == 5, "a body gone takes its shell with it")

-- Your arms: beads that hide with the gun they are on.
Config.cl_weather_wet = 1
local vm = make("Model", "Viewmodel", world)
make("Part", "Right Arm", vm)
local mine = make("Part", "Handle", make("Model", "LocalWeapon", vm), { LocalTransparencyModifier = 1 })
State.viewmodel = vm
run(10)
local bead, spray = mine:FindFirstChild("GlacierWet"), mine:FindFirstChild("GlacierWetSpray")
check(bead and bead.LocalTransparencyModifier == 1, "beads hidden with a hidden gun")
check(not spray or spray.Rate == 0, "nothing bursts on a hidden gun")
mine.LocalTransparencyModifier = 0
run(0.5)
check(mine:FindFirstChild("GlacierWetSpray").Rate > 5, "and does once it is shown")

-- PUT ON ONCE, TAKEN OFF ONCE -------------------------------------------------
-- (Setting anything on a Texture has the gun it is on built again.)
local function restart()
	State.viewmodel = nil
	for _, f in ipairs({ npcs, corpses }) do for _, m in ipairs(f:GetChildren()) do m:Destroy() end end
	vm:Destroy()
	run(0.3)
	rain, dry = 0, false
	run(1)
	Wet = assert(loadfile(root .. "/src/ServerScriptService/Glacier1/Player/Wetness.luau"))()
end
-- Every change of anything set seldom, over `s` seconds: how many of the steps
-- set a Texture, and how many the gun's sheen.
local function watch(gunPart, s)
	local set, sheens, was = 0, 0, gunPart.Reflectance
	for _ = 1, math.ceil(s / 0.1) do
		local before = writes
		run(0.1)
		if writes > before then set = set + 1 end
		if gunPart.Reflectance ~= was then sheens, was = sheens + 1, gunPart.Reflectance end
	end
	return set, sheens
end
for _, mode in ipairs({ "plain", "live" }) do
	restart()
	live = mode == "live"
	local q = body(vec(3, 5, 0))
	local part = q:FindFirstChild("Holding"):FindFirstChild("Receiver")
	local others = {}
	for i = 1, 11 do others[i] = body(vec(4 + i, 5, 0)) end
	rain, made = 1, 0
	run(1)
	check((count(part, "GlacierWet") == 6) == live, mode .. ": beads at once only where they can gather")
	local set, sheens = watch(part, 12)
	check(count(part, "GlacierWet") == 6, mode .. ": beads on a wet gun")
	check(set == 0, mode .. ": nothing is set on a bead while it soaks (" .. set .. " steps did)")
	check(sheens >= 3 and sheens <= 6, mode .. ": its sheen comes in a few steps (" .. sheens .. ")")
	check(math.abs(part.Reflectance - 0.2) < 0.001, mode .. ": and all the way")
	local beaded = 0
	for _, o in ipairs(others) do
		if count(o, "GlacierWet") > 0 then beaded = beaded + 1 end
		check(math.abs(o:FindFirstChild("Holding"):FindFirstChild("Receiver").Reflectance - 0.2) < 0.001, mode .. ": everyone's sheen comes")
	end
	check(beaded == 4, mode .. ": beads on the five nearest only")
	if live then
		local bead = part:FindFirstChild("GlacierWet")
		check(made == 5, "a live picture for each body (" .. made .. ")")
		check(bead.ColorMapContent.drops == 40, "all its drops there")
		drawn = 0
		run(5)
		check(drawn == 0, "and it is not drawn again once they are")
		-- Another gun in its hands, wet as the rest of it at once.
		part.Parent.Parent = nil
		local new = make("Part", "Receiver", make("Model", "Holding", q), { Size = vec(0.3, 0.4, 3) })
		run(0.3)
		check(count(new, "GlacierWet") == 6 and new:FindFirstChild("GlacierWet").ColorMapContent == bead.ColorMapContent, "a gun just drawn has the same beads")
		part = new
	end
	dry = true
	set = watch(part, 20)
	check(set == 0 and count(part, "GlacierWet") == 6, mode .. ": nor while it dries")
	run(15)
	check(count(q, "GlacierWet") == 0 and part.Reflectance == 0, mode .. ": and off when it has")
	-- The next to come out in the rain has a new one: Roblox may show one that has
	-- been taken off blank for good.
	for _, m in ipairs(npcs:GetChildren()) do m:Destroy() end
	run(0.3)
	dry = false
	body(vec(3, 5, 0))
	run(10)
	if live then check(made == 6, "a new picture, not one taken off (" .. made .. ")") end
end

-- FROZEN ------------------------------------------------------------------------
local function near(a, b, by) return math.abs(a - b) <= (by or 0.01) end
local function fresh(isLive)
	cold, heat, dry, rain = 0, 0, false, 0
	restart()
	live, made = isLive, 0
	local q = body(vec(3, 5, 0))
	return q, q:FindFirstChild("Holding"):FindFirstChild("Receiver"), q:FindFirstChild("Torso")
end
for _, mode in ipairs({ "plain", "live" }) do
	local q, part, chest = fresh(mode == "live")
	local was = look(q)
	run(1)
	cold = 1
	run(20)
	check(chest.Color.B > 0.5 and chest.Color.R > 0.5 and chest.Color.B - chest.Color.R > -0.05, mode .. ": a body in the cold goes pale and blue")
	check(near(part.Color.R, 0.2) and part.Reflectance > 0.05 and part.Reflectance < 0.1, mode .. ": its gun keeps its colour, glazed")
	check(q:FindFirstChild("Handle"):FindFirstChild("Hair").VertexColor.Z > 1.2, mode .. ": its hair white")
	check(count(part, "GlacierWet") == 6, mode .. ": frost on the gun")
	check(chest:FindFirstChild("GlacierWetMist").Rate > 2, mode .. ": cold air off it")
	check(not chest:FindFirstChild("GlacierWetSpray") or chest:FindFirstChild("GlacierWetSpray").Rate == 0, mode .. ": no rain on it")
	local pic = part:FindFirstChild("GlacierWet")
	if mode == "live" then
		check(pic.ColorMapContent.frost == 40 and pic.ColorMapContent.drops == 0, "all its frost there, and no drops")
	else
		check(pic.Texture == ids.frost, "the uploaded frost, where there is no live one")
	end
	local frozen = look(q)
	run(10)
	check(look(q) == frozen, mode .. ": frozen is as frozen as it gets")
	-- Killed: the corpse is as frozen, and thaws as the living do.
	local dead = q:Clone()
	dead.Name, dead.Parent = "Puppet_Ragdoll", corpses
	run(0.5)
	check(near(dead:FindFirstChild("Torso").Color.B, chest.Color.B), mode .. ": a corpse stays frozen")
	cold = 0
	run(5)
	check(chest:FindFirstChild("GlacierWetDrip").Rate > 0, mode .. ": it drips as it melts")
	run(3)
	run(3)
	check(chest.Color.G < 0.42 and chest.Color.B < 0.17, mode .. ": and is wet after")
	run(40)
	check(look(q) == was and look(dead) == was, mode .. ": then dry, exactly as it was")
end

-- Put on once: from the first drop, through the freeze, to dry again.
do
	local q, part = fresh(true)
	rain = 1
	run(12)
	local pic = part:FindFirstChild("GlacierWet")
	check(pic.ColorMapContent.drops == 40 and pic.ColorMapContent.frost == 0, "beads first")
	rain, cold = 0, 1
	local set, sheens = watch(part, 6)
	check(set == 0 and pic.ColorMapContent.frost > 10 and pic.ColorMapContent.frost < 30, "frost grows over the beads, in the same picture (" .. set .. " steps set a Texture)")
	set = set + watch(part, 14)
	check(set == 0 and part:FindFirstChild("GlacierWet") == pic and pic.ColorMapContent.frost == 40 and made == 1, "nothing on the gun is set for it")
	-- Fired hot, it draws back; cooled, it comes again.
	heat = 1
	run(12)
	check(pic.ColorMapContent.frost > 5 and pic.ColorMapContent.frost < 15, "firing melts it off the gun (" .. pic.ColorMapContent.frost .. ")")
	heat = 0
	run(15)
	check(pic.ColorMapContent.frost == 40, "and it comes back")
	dry = true
	run(15)
	check(near(pic.ColorMapContent.frost, 22, 1), "under a roof, about half (" .. pic.ColorMapContent.frost .. ")")
	Config.cl_weather_frost = 0
	run(0.5)
	check(pic.ColorMapContent.frost == 0 or not pic.Parent, "cl_weather_frost 0: none")
	Config.cl_weather_frost, dry = nil, false
	local seldom
	Config.cl_weather_wet = 0
	run(0.5)
	seldom = select(2, watch(part, 20))
	check(seldom <= 8, "frost alone comes in a few steps too (" .. seldom .. ")")
	Config.cl_weather_wet = 1
end

-- A COLD PLACE, with no weather at all; and a hot one.
do
	local q, part = fresh(true)
	rain, cold, heat, dry = 0, 0, 0, true
	places = function() return 21 end
	run(20)
	check(not part:FindFirstChild("GlacierWet"), "nothing freezes where it is comfortable")
	places = function() return -20 end
	run(20)
	local pic = part:FindFirstChild("GlacierWet")
	check(pic and pic.ColorMapContent.frost == 40, "a freezer freezes all the way, under its roof")
	places = function() return 0 end
	run(20)
	check(pic.ColorMapContent.frost > 5 and pic.ColorMapContent.frost < 25, "0 degrees, part of the way (" .. pic.ColorMapContent.frost .. ")")
	-- Out of it, into the warm, and into the heat: that much sooner dry.
	local function dryIn(t)
		places = function() return -20 end
		run(20)
		places = function() return t end
		local n = 0
		while part:FindFirstChild("GlacierWet") and n < 200 do run(1) n = n + 1 end
		return n
	end
	local warm, hot = dryIn(21), dryIn(55)
	check(warm < 60 and hot < warm / 2, ("thawed and dry in %d s, %d in the heat"):format(warm, hot))
	cold = 1
	run(20)
	check(not part:FindFirstChild("GlacierWet"), "the ice round's frost stays out of a hot room")
	places, cold, dry = nil, 0, false
	run(60)
end

-- DEAD: what the body had goes to its ragdoll, the picture it wears too, and the
-- hidden body it leaves is not looked at again.
do
	local q, part = fresh(true)
	cold = 1
	run(20)
	local pic = part:FindFirstChild("GlacierWet").ColorMapContent
	check(made == 1 and pic.frost == 40, "one picture, all frost")
	local c = q:Clone()
	check(count(c:FindFirstChild("Holding"):FindFirstChild("Receiver"), "GlacierWet") == 0, "a copy comes without the beads")
	c.Name, c.Parent = "Puppet_Ragdoll", corpses
	fallen[q], stoodFor[c] = {}, q
	local reads, get = 0, I.__index
	local mine = {}
	for _, d in ipairs(q:GetDescendants()) do mine[d] = true end
	run(0.3)
	I.__index = function(o, k) if mine[o] then reads = reads + 1 end return get(o, k) end
	local set = watch(part, 2)
	I.__index = get
	-- (watch reads the part itself, two or three things a step.)
	check(set == 0 and reads < 150, "the hidden body is left alone (" .. reads .. ")")
	local on = c:FindFirstChild("Holding"):FindFirstChild("Receiver")
	check(count(on, "GlacierWet") == 6 and on:FindFirstChild("GlacierWet").ColorMapContent == pic and made == 1, "its ragdoll wears the picture it had")
	check(near(c:FindFirstChild("Torso").Color.B, q:FindFirstChild("Torso").Color.B), "and is as frozen")
	q.Parent.Parent = nil
	run(1)
	check(not pic.gone and count(on, "GlacierWet") == 6, "still, once the hidden one is gone")
	c.Parent = nil
	run(1)
	check(pic.gone, "let go with the ragdoll")
	fallen, stoodFor = {}, {}
end

-- A CROWD is seen to a few a frame, each as often as before.
do
	fresh(true)
	for i = 1, 11 do body(vec(3 + i, 5, 0)) end
	cold = 1
	local busiest, get, seen = 0, I.__index, {}
	I.__index = function(o, k)
		if k == "Reflectance" or k == "Color" then
			local top = o
			while top and top.p.Name ~= "Puppet" do top = top.p.Parent end
			if top then seen[top] = true end
		end
		return get(o, k)
	end
	local all = {}
	for _ = 1, 60 * 6 do
		clock = clock + 1 / 60
		seen = {}
		Wet.Update(1 / 60, cold)
		local n = 0
		for top in pairs(seen) do n, all[top] = n + 1, true end
		busiest = math.max(busiest, n)
	end
	I.__index = get
	local n = 0
	for _ in pairs(all) do n = n + 1 end
	check(n == 12 and busiest <= 2, ("twelve bodies, %d seen to, %d in one frame at most"):format(n, busiest))
	local least, most = 1, 0
	for top in pairs(all) do
		local b = top:FindFirstChild("Torso").Color.B
		least, most = math.min(least, b), math.max(most, b)
	end
	check(least > 0.25 and most - least < 0.03, ("all as frozen as each other (%.2f to %.2f)"):format(least, most))
end

-- IN WATER ------------------------------------------------------------------------
-- A whole body standing with its feet at 0: legs to 2, torso to 4, head to 5.
local function stander(isLive)
	local q, part, chest = fresh(isLive)
	q:FindFirstChild("Head").Position = vec(3, 4.5, 0)
	chest.Position, chest.Size = vec(3, 3, 0), vec(2, 2, 1)
	q:FindFirstChild("Left Arm").Position, q:FindFirstChild("Left Arm").Size = vec(2, 3, 0), vec(1, 2, 1)
	q:FindFirstChild("Handle").Position = vec(3, 5, 0)
	local legs = {}
	for i, name in ipairs({ "Left Leg", "Right Leg" }) do
		legs[i] = make("Part", name, q, { Position = vec(2.5 + i / 2, 1, 0), Size = vec(1, 2, 1), Color = Color3.new(0.31, 0.42, 0.17) })
	end
	make("Pants", "Pants", q, { Color3 = Color3.new(1, 0.9, 0.8) })
	for _, d in ipairs(q:FindFirstChild("Holding"):GetDescendants()) do if d:IsA("Part") then d.Position = vec(3, 3.5, -2) end end
	pool, places = nil, nil
	return q, part, chest, legs
end
local function rate(part, what) local e = part:FindFirstChild("GlacierWet" .. what) return e and e.Rate or 0 end
for _, mode in ipairs({ "plain", "live" }) do
	local q, part, chest, legs = stander(mode == "live")
	local was = look(q)
	pool = -1
	run(2)
	check(look(q) == was, mode .. ": water it is not in changes nothing")
	-- Wading to the knee and over.
	pool = 1.4
	run(1)
	check(legs[1].Color.G < 0.36 and legs[1].Reflectance > 0.08, mode .. ": wading, its legs are wet at once")
	check(q:FindFirstChild("Pants").Color3.R < 0.72, mode .. ": its trousers too")
	check(count(legs[1], "GlacierWet") == 6 and count(legs[2], "GlacierWet") == 6, mode .. ": beads on them")
	check(near(chest.Color.G, 0.42, 0.003) and chest.Reflectance == 0.05 and q:FindFirstChild("Shirt").Color3.R == 1, mode .. ": and the rest of it is dry")
	check(count(chest, "GlacierWet") + count(part, "GlacierWet") + #pictures(world:FindFirstChild("GlacierWet") or q:FindFirstChild("Handle")) == 0, mode .. ": without a bead")
	check(rate(legs[1], "Drip") == 0, mode .. ": nothing drips under water")
	-- Its belt only just touched: that is not in the water.
	pool = 2.3
	run(1)
	check(near(chest.Color.G, 0.42, 0.003) and count(chest, "GlacierWet") == 0, mode .. ": a part the water only touches stays dry")
	-- Under altogether.
	pool = 8
	run(1)
	check(chest.Color.G < 0.36 and part.Reflectance > 0.18, mode .. ": under, all of it is wet, its gun too")
	check(count(chest, "GlacierWet") == 6 and count(part, "GlacierWet") == 6, mode .. ": beads all over")
	check(near(part.Color.R, 0.2), mode .. ": the gun keeps its colour")
	local soaked = look(q)
	run(20)
	check(look(q) == soaked, mode .. ": and stays so in it")
	-- Out: it streams off, then drips, then is dry.
	pool = nil
	run(0.3)
	local pours = rate(chest, "Drip")
	check(pours > 12 and rate(legs[1], "Drip") > 9, mode .. ": out, it streams off (" .. pours .. ")")
	check(count(part, "GlacierWet") == 6, mode .. ": the beads stay on")
	run(8)
	check(rate(chest, "Drip") > 0 and rate(chest, "Drip") < pours / 3, mode .. ": then only drips (" .. rate(chest, "Drip") .. ")")
	if mode == "live" then
		local drops = part:FindFirstChild("GlacierWet").ColorMapContent.drops
		check(drops > 20 and drops < 36, "the beads go one by one (" .. drops .. ")")
	end
	-- Killed on the way: the corpse is as wet, and dries too.
	local dead = q:Clone()
	dead.Name, dead.Parent = "Puppet_Ragdoll", corpses
	run(0.5)
	check(near(dead:FindFirstChild("Torso").Color.G, chest.Color.G, 0.02), mode .. ": a corpse is as wet as it was")
	run(35)
	check(look(q) == was, mode .. ": dry again, exactly as it was")
	check(look(dead) == was, mode .. ": so is the corpse")
end
-- Waist-deep for long after a dive: what is out of the water dries.
do
	local q, part, chest, legs = stander(true)
	pool = 8
	run(1)
	pool = 1.4
	run(45)
	check(count(legs[1], "GlacierWet") == 6 and count(chest, "GlacierWet") == 0 and near(chest.Color.G, 0.42, 0.003), "out to the knees, the rest dries and the legs don't")
	-- And rain on it: the rest beads once it is wet as well.
	rain = 1
	run(12)
	check(count(chest, "GlacierWet") == 6 and chest.Color.G < 0.36, "then rain wets the rest")
	rain, pool = 0, nil
end
-- Put on once and off once, as in the rain.
do
	local q, part = stander(true)
	pool = 8
	run(1)
	pool = nil
	local set, sheens = watch(part, 20)
	check(set == 0, "nothing is set on a bead while it dries (" .. set .. " steps did)")
	check(sheens >= 2 and sheens <= 5, "its sheen goes in a few steps (" .. sheens .. ")")
end
-- Your own arms go by how deep you are, not where the camera holds them.
do
	restart()
	live = true
	local arms = make("Model", "Viewmodel", world)
	local arm = make("Part", "Right Arm", arms, { Position = vec(0, 5, 0) })
	local gun = make("Part", "Receiver", make("Model", "LocalWeapon", arms), { Size = vec(0.3, 0.4, 3), Position = vec(0, 5, 0) })
	State.viewmodel, State.waterLevel, pool = arms, 1, 1.4
	run(1)
	check(count(arm, "GlacierWet") == 0, "wading, your hands are dry")
	State.waterLevel = 2
	run(0.5)
	check(count(arm, "GlacierWet") == 6 and count(gun, "GlacierWet") == 6, "swimming, beads on your arms and gun")
	State.waterLevel, pool = 0, nil
	run(0.3)
	check(rate(gun, "Drip") > 10, "out, your gun streams (" .. rate(gun, "Drip") .. ")")
	run(40)
	check(count(arm, "GlacierWet") == 0 and gun.Reflectance == 0, "and dries")
	-- Switched off: none of it.
	Config.cl_weather_wet, State.waterLevel, pool = 0, 3, 8
	run(1)
	check(count(arm, "GlacierWet") == 0, "cl_weather_wet 0: dry in the water too")
	Config.cl_weather_wet, State.waterLevel, pool, State.viewmodel = 1, 0, nil, nil
	arms:Destroy()
end
-- In the cold it freezes on.
do
	local q, part = stander(true)
	pool = 8
	run(1)
	pool, cold = nil, 1
	run(20)
	local pic = part:FindFirstChild("GlacierWet")
	check(pic and pic.ColorMapContent.frost == 40 and pic.ColorMapContent.drops < 10, "out of the water into the cold, it freezes over")
	cold = 0
end

-- HOW HIGH THE WATER COMES (GlacierModules/Water, itself) --------------------------
do
	local names = { Water = {} }
	local function box(at, size)
		local b = { Position = at, Size = size, Parent = world, IsA = function(_, c) return c == "BasePart" end, IsDescendantOf = function() return true end }
		b.CFrame = { Position = at, RightVector = vec(1, 0, 0), UpVector = vec(0, 1, 0), LookVector = vec(0, 0, -1),
			PointToObjectSpace = function(_, p) return p - at end }
		names.Water[#names.Water + 1] = b
	end
	box(vec(0, 5, 0), vec(20, 10, 20))
	box(vec(0, 11, 0), vec(20, 2, 20))      -- another on top of it
	local signal = { Connect = function() end }
	local wasGame, wasRequire, wasWorkspace = game, require, workspace
	workspace = { FindFirstChildOfClass = function() return nil end }
	game = { GetService = function(_, n)
		if n == "CollectionService" then
			return { GetTagged = function(_, t) return names[t] end, GetInstanceAddedSignal = function() return signal end, GetInstanceRemovedSignal = function() return signal end }
		end
		return { WaitForChild = finder }
	end }
	require = function() return { Values = {} } end
	local W = assert(loadfile(root .. "/src/ReplicatedStorage/GlacierModules/Water.luau"))()
	check(W.Surface(vec(0, 1, 0)) == 12, "the top of a pool, through both its parts (" .. tostring(W.Surface(vec(0, 1, 0))) .. ")")
	check(W.Surface(vec(0, 13, 0)) == nil and W.Surface(vec(30, 1, 0)) == nil, "none where it is dry")
	check(W.Any(), "a map with a pool has water")
	names.Water = {}
	W = assert(loadfile(root .. "/src/ReplicatedStorage/GlacierModules/Water.luau"))()
	check(not W.Any(), "one with neither has none")
	game, require, workspace = wasGame, wasRequire, wasWorkspace
end

-- How frozen you are, for the edges of your view.
do
	local q = fresh(true)
	State.playerPuppet = q
	check(Wet.MyFrost() == 0, "not frozen at first")
	cold = 1
	run(7)
	local half = Wet.MyFrost()
	run(20)
	check(half > 0.3 and half < 0.7 and Wet.MyFrost() == 1, "then more and more")
	cold = 0
	run(60)
	check(Wet.MyFrost() == 0, "and not again")
	State.playerPuppet = nil
end

-- No picture for frost yet (RainImages.frost 0): the rest of it still shows.
do
	local q, part, chest = fresh(true)
	ids.frost, cold = nil, 1
	run(20)
	check(chest.Color.B > 0.5 and count(part, "GlacierWet") == 0, "no picture: pale all the same")
end

-- ONLY YOU (cl_weather_bodies off, as it is unless switched on) ----------------
do
	ids.frost = "rbxassetid://55"
	local q, _, chest = fresh(true)
	local plain = look(q)
	cold, rain, dry = 0, 1.6, false
	run(12)
	check(look(q) ~= plain and count(q, "GlacierWet") > 0, "everyone's, with cl_weather_bodies")
	Config.cl_weather_bodies = false
	run(0.5)
	check(look(q) == plain, "off: everyone else dry at once")
	local arms = make("Model", "Viewmodel", world)
	local arm = make("Part", "Right Arm", arms)
	local mine = make("Part", "Handle", make("Model", "LocalWeapon", arms))
	State.viewmodel, State.isThirdPerson, State.playerPuppet = arms, false, nil
	local me = body(vec(3, 5, 0))
	local bare = look(me)
	State.playerPuppet = me
	run(12)
	check(count(mine, "GlacierWet") > 0 and mine.Reflectance > 0.15, "your gun is wet")
	check(look(q) == plain and look(me) == bare, "nobody's body is, nor your own that you do not see")
	cold = 1
	run(20)
	check(Wet.MyFrost() == 1, "your view freezes by your arms")
	check(look(q) == plain, "nobody else freezes")
	-- Third person: your body, as wet and as frozen as your arms were.
	cold, rain, State.isThirdPerson = 0, 0, true
	run(0.4)
	check(look(me) ~= bare and Wet.MyFrost() > 0.8, "in third person your body has it")
	check(count(arms, "GlacierWet") == 0, "and the arms nothing on them")
	State.isThirdPerson = false
	run(0.4)
	check(look(me) == bare and mine.Reflectance > 0.05 and Wet.MyFrost() > 0.8, "and back")
	-- Killed in third person: what is left of you dries, though nobody else's is wet.
	State.isThirdPerson, rain = true, 1.6
	run(12)
	local left = me:Clone()
	left.Name, left.Parent = "Puppet_Ragdoll", corpses
	stoodFor[left], fallen[me] = me, { limp = false }
	State.viewmodel, State.playerPuppet = nil, nil
	run(1)
	check(look(left) ~= bare, "your corpse lies there wet")
	rain = 0
	run(60)
	check(look(left) == bare and look(q) == plain, "and dries")
	-- One out of the water: your arms, then your body.
	fallen[me], stoodFor[left] = nil, nil
	left:Destroy()
	State.viewmodel, State.playerPuppet, State.isThirdPerson, State.waterLevel = arms, me, false, 2
	pool = 100
	run(2)
	check(mine.Reflectance > 0.15 and look(q) == plain, "out of water it is your arms alone")
	pool, State.waterLevel, State.isThirdPerson = -50, 0, true
	run(1)
	check(look(me) ~= bare, "and your body, once you see that")
	run(60)
	check(look(me) == bare, "which dries")
	pool, State.waterLevel, State.isThirdPerson, State.viewmodel, State.playerPuppet = nil, 0, false, nil, nil
	Config.cl_weather_bodies = true
end

-- Its crystals grow from where the picture has them start.
do
	local function seeds(path, from, to)
		local f = assert(io.open(root .. "/" .. path)) local t = f:read("*a") f:close()
		local a = assert(t:find(from, 1, true), path) local list = {}
		for x, y in t:sub(a, (t:find(to, a, true))):gmatch("[%({]%s*(0%.%d+), (0%.%d+)%s*[%)}]") do
			list[#list + 1] = tonumber(x) .. "," .. tonumber(y)
		end
		return #list, table.concat(list, " ")
	end
	local n, a = seeds("tools/make_frost_textures.py", "SEEDS = [", "]")
	local m, b = seeds("src/ServerScriptService/Glacier1/Player/Wetness.luau", "local SEEDS = {", "\n\n")
	check(n == 10 and m == 10 and a == b, "SEEDS are the same in Wetness and make_frost_textures.py (" .. n .. ", " .. m .. ")")
end

print(fails == 0 and "wetness: ok" or (fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
