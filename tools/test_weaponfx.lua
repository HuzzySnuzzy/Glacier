-- tools/test_weaponfx.lua: the weapon effects (WeaponFX, ImpactEffects,
-- Player/ImpactFX, Player/MuzzleFlash), outside Roblox, on stand-ins strict
-- about what a ParticleEmitter will take: a property it has not got, or a
-- range the wrong way round, is an error in the game and a FAIL here. Run
-- through twice: with no picture uploaded, and with all of them. Run by
-- tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_weaponfx.lua <repo root>

local root = arg[1] or "."
local fails = 0
local function check(cond, what) if not cond then fails = fails + 1 print("FAIL: " .. what) end end

math.clamp = function(v, a, b) assert(a <= b, "clamp the wrong way round") return math.max(a, math.min(b, v)) end
table.clone = function(t) local c = {} for k, v in pairs(t) do c[k] = v end return c end
table.clear = function(t) for k in pairs(t) do t[k] = nil end end
unpack = unpack or table.unpack

-- VALUES ---------------------------------------------------------------------
local kinds = setmetatable({}, { __mode = "k" })
local function tag(kind, t) kinds[t] = kind return t end
function typeof(v) return kinds[v] or type(v) end
local function num(v, what) assert(type(v) == "number" and v == v, what .. ": not a number") return v end

local V3 = {}
local function vec(x, y, z) return tag("Vector3", setmetatable({ X = x, Y = y, Z = z }, V3)) end
V3.__index = function(v, k)
	local m = math.sqrt(v.X ^ 2 + v.Y ^ 2 + v.Z ^ 2)
	if k == "Magnitude" then return m end
	if k == "Unit" then return vec(v.X / m, v.Y / m, v.Z / m) end
end
V3.__add = function(a, b) return vec(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end
V3.__sub = function(a, b) return vec(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
V3.__unm = function(a) return vec(-a.X, -a.Y, -a.Z) end
V3.__mul = function(a, k) return vec(a.X * k, a.Y * k, a.Z * k) end
Vector3 = { new = function(x, y, z) return vec(num(x or 0, "x"), num(y or 0, "y"), num(z or 0, "z")) end,
	zero = vec(0, 0, 0), one = vec(1, 1, 1), yAxis = vec(0, 1, 0) }
Vector2 = { new = function(x, y) return tag("Vector2", { X = num(x, "x"), Y = num(y, "y") }) end }

local CF = {}
CF.__index = CF
CF.__mul = function(a) return a end
local function frame(p) return tag("CFrame", setmetatable({ Position = p or vec(0, 0, 0), LookVector = vec(0, 0, -1),
	RightVector = vec(1, 0, 0), UpVector = vec(0, 1, 0) }, CF)) end
CFrame = { new = function(p) return frame(typeof(p) == "Vector3" and p or nil) end, lookAt = function(p) return frame(p) end,
	Angles = function() return frame() end, identity = frame() }

local C3 = {}
C3.__index = C3
local function colour(r, g, b) return tag("Color3", setmetatable({ R = r, G = g, B = b }, C3)) end
function C3:Lerp(o, k) return colour(self.R + (o.R - self.R) * k, self.G + (o.G - self.G) * k, self.B + (o.B - self.B) * k) end
Color3 = { new = function(r, g, b) return colour(r or 0, g or 0, b or 0) end,
	fromRGB = function(r, g, b) return colour(r / 255, g / 255, b / 255) end }
ColorSequence = { new = function(a, b)
	assert(typeof(a) == "Color3" and (b == nil or typeof(b) == "Color3"), "ColorSequence wants colours")
	return tag("ColorSequence", { a, b or a })
end }
NumberRange = { new = function(a, b)
	num(a, "NumberRange") b = b == nil and a or num(b, "NumberRange")
	assert(a <= b, ("NumberRange %s to %s is the wrong way round"):format(a, b))
	return tag("NumberRange", { Min = a, Max = b })
end }
NumberSequenceKeypoint = { new = function(t, v, e)
	num(t, "time") num(v, "value")
	return { Time = t, Value = v, Envelope = num(e or 0, "envelope") }
end }
NumberSequence = { new = function(a, b)
	local keys = a
	if type(a) == "number" then keys = { NumberSequenceKeypoint.new(0, a), NumberSequenceKeypoint.new(1, b or a) } end
	assert(type(keys) == "table" and #keys >= 2, "NumberSequence wants numbers or keypoints")
	assert(keys[1].Time == 0 and keys[#keys].Time == 1, "NumberSequence runs 0 to 1")
	for i = 2, #keys do assert(keys[i].Time >= keys[i - 1].Time, "NumberSequence out of order") end
	return tag("NumberSequence", keys)
end }
local enums = {
	ParticleFlipbookLayout = { None = 1, Grid2x2 = 1, Grid4x4 = 1, Grid8x8 = 1 },
	ParticleFlipbookMode = { Loop = 1, OneShot = 1, PingPong = 1, Random = 1 },
	ParticleOrientation = { FacingCamera = 1, FacingCameraWorldUp = 1, VelocityParallel = 1, VelocityPerpendicular = 1 },
	NormalId = { Front = 1, Back = 1, Top = 1, Bottom = 1, Left = 1, Right = 1 },
	RaycastFilterType = { Exclude = 1, Include = 1 }, PartType = { Ball = 1, Block = 1 }, Material = { Neon = 1 },
}
Enum = {}
for name, items in pairs(enums) do
	Enum[name] = setmetatable({}, { __index = function(t, k)
		assert(items[k], ("Enum.%s has no %s"):format(name, tostring(k)))
		local e = tag("EnumItem", { Name = k, EnumType = name })
		rawset(t, k, e)
		return e
	end })
end

-- INSTANCES ------------------------------------------------------------------
local ANY = { Name = "string", Parent = "any" }
local CLASSES = {
	ParticleEmitter = { Acceleration = "Vector3", Brightness = "number", Color = "ColorSequence", Drag = "number",
		EmissionDirection = "NormalId", Enabled = "boolean", FlipbookBlendFrames = "boolean", FlipbookFramerate = "NumberRange",
		FlipbookLayout = "ParticleFlipbookLayout", FlipbookMode = "ParticleFlipbookMode", FlipbookStartRandom = "boolean",
		Lifetime = "NumberRange", LightEmission = "number", LightInfluence = "number", LockedToPart = "boolean",
		Orientation = "ParticleOrientation", Rate = "number", RotSpeed = "NumberRange", Rotation = "NumberRange",
		Size = "NumberSequence", Speed = "NumberRange", SpreadAngle = "Vector2", Squash = "NumberSequence", Texture = "string",
		Transparency = "NumberSequence", ZOffset = "number" },
	PointLight = { Range = "number", Brightness = "number", Color = "Color3", Shadows = "boolean", Enabled = "boolean" },
	Attachment = { Position = "Vector3", CFrame = "CFrame", WorldCFrame = "CFrame", WorldPosition = "Vector3" },
	Decal = { Texture = "string", Face = "NormalId" },
	Part = { Anchored = "boolean", CanCollide = "boolean", CanQuery = "boolean", CanTouch = "boolean", CastShadow = "boolean",
		Transparency = "number", Size = "Vector3", CFrame = "CFrame", Color = "Color3", Material = "any", Shape = "any",
		AudioCanCollide = "boolean" },
	Trail = { Attachment0 = "Instance", Attachment1 = "Instance", Lifetime = "number", Color = "ColorSequence",
		Transparency = "NumberSequence", LightEmission = "number", FaceCamera = "boolean" },
	Model = { PrimaryPart = "any" }, Folder = {},
}
local wrong = {}   -- what was set wrong, even inside a pcall
local START = { CFrame = frame(), Enabled = true, FlipbookLayout = false }
local made = {}
local M = {}
local I = {}
local function inst(class, name, parent)
	assert(CLASSES[class], "no class " .. tostring(class))
	local o = tag("Instance", setmetatable({}, I))
	rawset(o, "class", class) rawset(o, "p", { Name = name or class }) rawset(o, "kids", {}) rawset(o, "attrs", {}) rawset(o, "emitted", 0)
	for k in pairs(CLASSES[class]) do if START[k] ~= nil then o.p[k] = START[k] or nil end end
	table.insert(made, o)
	if parent then o.Parent = parent end
	return o
end
I.__index = function(o, k)
	if M[k] then return M[k] end
	local v = o.p[k]
	if v == nil and not (ANY[k] or CLASSES[o.class][k]) then
		for _, c in ipairs(o.kids) do if c.p.Name == k then return c end end
		error(tostring(k) .. " is not a member of " .. o.class, 2)
	end
	return v
end
I.__newindex = function(o, k, v)
	local want = ANY[k] or CLASSES[o.class][k]
	if not want then
		table.insert(wrong, tostring(k) .. " is not a member of " .. o.class)
		error(wrong[#wrong], 2)
	end
	if k == "Parent" then
		local old = o.p.Parent
		if old then for i, c in ipairs(old.kids) do if c == o then table.remove(old.kids, i) break end end end
		if v then table.insert(v.kids, o) end
	elseif want ~= "any" then
		local kind = typeof(v) == "EnumItem" and v.EnumType or typeof(v)
		if kind ~= want then
			table.insert(wrong, ("%s.%s wants a %s, not a %s"):format(o.class, k, want, kind))
			error(wrong[#wrong], 2)
		end
		if k == "Transparency" and kind == "NumberSequence" then
			for _, key in ipairs(v) do assert(key.Value >= 0 and key.Value <= 1, "transparency out of 0..1: " .. key.Value) end
		elseif k == "Size" and kind == "NumberSequence" then
			for _, key in ipairs(v) do assert(key.Value >= 0 and key.Envelope <= key.Value + 1e-9, "a size under nothing") end
		end
	end
	o.p[k] = v
end
local IS = { Part = { BasePart = true }, PointLight = { Light = true } }
function M:IsA(c) return self.class == c or (IS[self.class] and IS[self.class][c]) or false end
function M:GetChildren() local t = {} for i, k in ipairs(self.kids) do t[i] = k end return t end
function M:FindFirstChild(n, deep)
	for _, k in ipairs(self.kids) do
		if k.p.Name == n then return k end
		if deep then local d = k:FindFirstChild(n, true) if d then return d end end
	end
end
function M:FindFirstChildWhichIsA(c) for _, k in ipairs(self.kids) do if k:IsA(c) then return k end end end
function M:GetAttribute(k) return self.attrs[k] end
function M:SetAttribute(k, v) self.attrs[k] = v end
function M:IsDescendantOf(a) local n = self.Parent while n do if n == a then return true end n = n.Parent end return false end
function M:Destroy() self.Parent = nil end
function M:FindFirstChildOfClass(c) for _, k in ipairs(self.kids) do if k.class == c then return k end end end
function M:GetDescendants()
	local t = {}
	for _, k in ipairs(self.kids) do t[#t + 1] = k for _, d in ipairs(k:GetDescendants()) do t[#t + 1] = d end end
	return t
end
function M:Clone()
	local c = inst(self.class, self.p.Name)
	for k, v in pairs(self.p) do if k ~= "Parent" then c.p[k] = v end end
	return c
end
function M:Emit(n)
	assert(self.class == "ParticleEmitter", "Emit on a " .. self.class)
	assert(type(n) == "number" and n >= 1 and n % 1 == 0, "Emit wants a whole number, not " .. tostring(n))
	assert(self.p.Texture, self.p.Name .. " has no picture")
	assert(self.p.Lifetime and self.p.Size, self.p.Name .. " is not set up")
	rawset(self, "emitted", self.emitted + n)
end
Instance = { new = function(class) return inst(class) end }
RaycastParams = { new = function() return {} end }

-- Luau's a += b, written out.
local function converted(text)
	return (text:gsub("([%a_][%w_%.]*)%s*([%+%-%*/])=%s*([^\n]*)", function(lhs, op, rest)
		local body, tail = rest:match("^(.-)(%s+end%s*)$")
		if not body then body, tail = rest, "" end
		return lhs .. " = " .. lhs .. " " .. op .. " (" .. body .. ")" .. tail
	end))
end
local function read(path)
	local f = assert(io.open(root .. "/src/" .. path))
	local text = f:read("*a")
	f:close()
	return text
end
local SHARED, PLAYER = "ReplicatedStorage/GlacierModules/", "ServerScriptService/Glacier1/Player/"

-- PICTURES -------------------------------------------------------------------
-- A PNG's width and height, from its header.
local function sizeOf(name)
	local f = io.open(root .. "/assets/weaponfx/" .. name .. ".png", "rb")
	if not f then return nil end
	local head = f:read(24)
	f:close()
	local function word(i) local a, b, c, d = head:byte(i, i + 3) return ((a * 256 + b) * 256 + c) * 256 + d end
	return word(17), word(21)
end
local FX = assert(loadstring(converted(read(SHARED .. "WeaponFX.luau")), "WeaponFX"))()
local ids = assert(loadstring(read(SHARED .. "WeaponFXImages.luau"), "WeaponFXImages"))()
local painter = assert(io.open(root .. "/tools/make_weaponfx_textures.py")):read("*a")
local names = {}
for name, sheet in pairs(FX.SHEETS) do
	table.insert(names, name)
	check(ids[name] ~= nil, name .. " has a place in WeaponFXImages")
	check(painter:find("def " .. name .. "%(%)") ~= nil, name .. " is drawn by the painter")
	local w, h = sizeOf(name)
	check(w ~= nil, name .. ".png is in assets/weaponfx")
	if w then
		check(w == h, name .. ".png is square")
		if sheet.grid then check(w == 1024, name .. ".png is 1024, as a flipbook must be") end
	end
end
for name in pairs(ids) do check(FX.SHEETS[name] ~= nil, name .. " (WeaponFXImages) is a picture WeaponFX knows") end

-- STYLES ---------------------------------------------------------------------
for name, style in pairs(FX.STYLES) do
	for _, key in ipairs({ "size", "jet", "side", "sparks", "gas", "thick" }) do
		check(type(style[key]) == "number" and style[key] >= 0, name .. " has a " .. key)
	end
	check(style.thick <= 0.6, name .. "'s smoke can be seen through")
end
local function styled(stats, want) check(FX.StyleOf(stats) == want, ("%s, not %s"):format(want, FX.StyleOf(stats))) end
styled({ ammoType = "pistol", damage = 34 }, "pistol")
styled({ ammoType = "pistol", damage = 200 }, "heavy")
styled({ ammoType = "ar", damage = 36 }, "rifle")
styled({ ammoType = "SNIPER", damage = 110 }, "sniper")
styled({ ammoType = "ar", damage = 15, pellets = 8 }, "shotgun")
styled({ fireMode = "charge", ammoType = "tungstenrod", damage = 550 }, "energy")
styled({ damage = 100 }, "sniper")
styled({ damage = 30, magSize = 150 }, "lmg")
styled({ damage = 30, magSize = math.huge }, "rifle")
styled({ ammoType = "ar", muzzleFlash = { style = "Shotgun" } }, "shotgun")
styled(nil, "rifle")

-- ONE RUN, with the ids `list` ------------------------------------------------
local function run(list, label)
	made = {}
	FX.Use(list)
	local own = next(list) ~= nil
	local Config = {}
	local State = {}
	local clock = { delayed = {} }
	local world = inst("Folder", "Workspace")
	local fx = inst("Folder", "BulletFX", world)
	local hits = true
	rawset(world, "p", setmetatable({ CurrentCamera = { CFrame = { Position = vec(0, 0, 0) } } }, { __index = world.p }))
	workspace = world
	M.Raycast = function() return hits and {} or nil end
	local modules = {
		Config = Config, WeaponFX = FX, State = State, BarrelHeat = { Shot = function() end, Update = function() end }, BulletSounds = { Impact = function() end },
		GameClock = { Debris = function() end, Delay = function(_, fn) table.insert(clock.delayed, fn) end,
			Delta = function(dt) return dt end,
			Now = function() clock.now = (clock.now or 0) + 0.05 return clock.now end },
		SoundKeys = { Defs = {} }, Sounds = { PlayAt = function() end, Deafen = function() end }, SurfaceMark = {},
		Ragdoll = { Blast = function() end }, Content = {}, WeaponRegistry = {}, ModelAxis = {}, BulletPath = {},
		ProjectileMotor = { Of = function(c) return c.thrust and {} or nil end, LaunchSpeed = function(c) return c.speed or 50 end,
			Lit = function() return true end, Push = function(_, v) return v end },
	}
	modules.ImpactEffects = assert(loadstring(converted(read(SHARED .. "ImpactEffects.luau")), "ImpactEffects"))()
	local holder = setmetatable({ WaitForChild = function(_, name)
		if name == "ProjectileFX" then return { OnClientEvent = { Connect = function() end } } end
		return name
	end }, { __index = function(_, name) return name end })
	local storage = { WaitForChild = function() return holder end, FindFirstChild = function() return holder end }
	local env = setmetatable({
		game = { GetService = function(_, name)
			if name == "Workspace" then return world end
			if name == "RunService" then return { RenderStepped = { Connect = function(_, fn) clock.frame = fn end } } end
			return name == "ReplicatedStorage" and storage or { PreloadAsync = function() end, GetPlayers = function() return {} end }
		end },
		script = { Parent = holder },
		task = { spawn = function(fn) fn() end, delay = function(_, fn) fn() end, wait = function() end },
		require = function(name) return assert(modules[name], "no stand-in for " .. tostring(name)) end,
	}, { __index = _G })
	local function load(name)
		local fn = assert(loadstring(converted(read(PLAYER .. name .. ".luau")), name))
		setfenv(fn, env)
		return fn()
	end
	local Impact, Flash = load("ImpactFX"), load("MuzzleFlash")
	local Effects = modules.ImpactEffects
	local function emitters(where)
		local t = {}
		for _, o in ipairs(made) do
			if o.class == "ParticleEmitter" and (where == nil or (o.Parent and o.Parent.Name == where)) then table.insert(t, o) end
		end
		return t
	end
	local function total(where) local n = 0 for _, e in ipairs(emitters(where)) do n = n + e.emitted end return n end
	local function try(what, fn, ...)
		local ok, err = pcall(fn, ...)
		check(ok, label .. ": " .. what .. ": " .. tostring(err))
	end

	-- EVERY SURFACE, and what the data says about each.
	local byMaterial = { flesh = false }
	for material, surface in pairs(Effects.MATERIALS) do byMaterial[surface] = byMaterial[surface] or material end
	for surface, def in pairs(Effects.Surfaces) do
		for i, raw in ipairs(def.emit) do
			local tagged = ("%s emitter %d"):format(surface, i)
			check(type(raw.texture) == "string", tagged .. " has a stand-in picture")
			check(raw.sheet == nil or FX.SHEETS[raw.sheet] ~= nil, tagged .. " names a sheet there is")
			check(raw.painted == nil or raw.sheet ~= nil, tagged .. " has a sheet for its `painted`")
			for key in pairs(raw.painted or {}) do check(key ~= "sheet" and key ~= "texture" and key ~= "extra", tagged .. " painted: " .. key) end
			check(Effects.As(raw, false) == raw, tagged .. " is itself unpainted")
		end
		check(def.holeSheet == nil or FX.SHEETS[def.holeSheet] ~= nil, surface .. "'s hole is a sheet there is")
		check(def.holeSheet == nil or def.hole ~= false, surface .. " has a hole to paint")
		local body = surface == "flesh"
		try("a shot into " .. surface, Impact.Play, vec(0, 0, -20), vec(0, 0, 1), byMaterial[surface] or "?", { impact = {} }, body, fx)
		local got = 0
		for _, e in ipairs(emitters(surface)) do got = got + 1 check(e.emitted > 0 or e.Texture ~= nil, surface) end
		check(got >= #def.emit, ("%s: %s made %d of %d emitters"):format(label, surface, got, #def.emit))
	end

	-- A HOLE is the surface's own once there is a picture, wider than a plain
	-- one -- unless it would hang off an edge, or another texture was asked for.
	local function holeOf(material, stats)
		local before = #made
		Impact.Play(vec(0, 0, -20), vec(0, 0, 1), material, stats, false, fx)
		local part, decal
		for i = before + 1, #made do
			if made[i].class == "Decal" then decal = made[i] part = decal.Parent end
		end
		return decal and decal.Texture, part and part.Size.X
	end
	local image, wide = holeOf("Glass")
	check((image == "rbxassetid://" .. (list.hole_glass or "")) == own, label .. ": glass cracks once it is painted: " .. tostring(image))
	check(own == (wide > 0.5), label .. ": and widely: " .. tostring(wide))
	hits = false
	local _, narrow = holeOf("Glass")
	check(narrow <= 0.26, label .. ": a hole by an edge does not hang off it: " .. tostring(narrow))
	hits = true
	Config.cl_bulletHoleTexture = "rbxassetid://123"
	check(holeOf("Glass") == "rbxassetid://123", label .. ": a hole texture somebody chose is used")
	Config.cl_bulletHoleTexture = nil
	check(holeOf("Water") == nil, label .. ": no hole in water")
	check(holeOf("Concrete", { impact = { holeSize = 0 } }) == nil, label .. ": holeSize 0 leaves none")

	-- THE EXTRAS: off, or far off, leaves them out.
	local function haze() return total("metal") end
	local function shots(n) local was = haze() for _ = 1, n do Impact.Play(vec(0, 0, -20), vec(0, 0, 1), "Metal", nil, false, fx) end return haze() - was end
	local full = shots(40)
	Config.cl_weaponfx = false
	local bare = shots(40)
	check(bare < full, label .. ": extras off throws less")
	check(bare > 0, label .. ": but not nothing")
	Config.cl_weaponfx = nil
	Config.cl_impactParticles = 0
	check(shots(5) == 0, label .. ": none asked for, none thrown")
	Config.cl_impactParticles = nil

	-- AN UPGRADED GUN'S ROUND crackles in its colour; a plain one's does not.
	check(Impact.EnergyOf({}) == nil and Impact.EnergyOf(nil) == nil, "a plain gun's round has no crackle")
	local red = Impact.EnergyOf({ fxColor = { 255, 0, 0 } })
	check(red and red.R == 1 and red.G == 0, "an upgraded gun's is its colour")
	check(Impact.EnergyOf({ fireMode = "charge" }) ~= nil, "a charge gun's has one")
	try("an upgraded round", Impact.Play, vec(0, 0, -20), vec(0, 0, 1), "Metal", { fxColor = { 255, 0, 0 } }, false, fx)
	check(total("energy 255 0 0") > 0, label .. ": it was thrown, in red")
	for name in pairs(Effects.Sets) do
		try("the set " .. name, Impact.Throw, name, vec(0, 0, -20), vec(0, 0, 1), 1, Color3.fromRGB(10, 200, 30))
	end
	try("a throw at nothing", Impact.Throw, "no such set", vec(0, 0, 0), vec(0, 1, 0))
	local count = #made
	Impact.Throw("backblast", vec(0, 0, -900), vec(0, 0, 1), 1)
	check(#made == count and total("backblast") == 0, label .. ": far off, nothing")

	-- EVERY KIND OF FLASH.
	local puppet = inst("Model", "Puppet", world)
	local function gun(name)
		local g = inst("Model", name)
		local p = inst("Part", "Barrel", g)
		inst("Attachment", "MuzzleAttachment", p)
		g.PrimaryPart = p
		return g, p
	end
	for name in pairs(FX.STYLES) do
		local g, barrel = gun("Gun " .. name)
		g.Parent = world
		local stats = { range = 500, muzzleFlash = { style = name } }
		local cfg = Flash.Of(stats)
		for _ = 1, 12 do try("a flash of a " .. name, Flash.Flash, g, cfg) end
		local lit = barrel.MuzzleAttachment:FindFirstChild("FlashCore")
		check(lit and lit.emitted == 12 * (own and 1 or 2), label .. ": " .. name .. " flashed")
		check((barrel:FindFirstChild("FlashJet") ~= nil) == (cfg.jet > 0), label .. ": " .. name .. "'s jet")
		local kids = #barrel.kids
		Flash.Flash(g, Flash.Of(stats))
		check(#barrel.kids == kids, label .. ": " .. name .. " makes nothing more once made")
	end
	-- An upgraded gun arcs, in its colour, once there is a picture for it.
	local up, upBarrel = gun("Upgraded")
	up.Parent = world
	for _ = 1, 20 do Flash.Flash(up, Flash.Of({ range = 500, ammoType = "ar", fxColor = { 60, 120, 255 } })) end
	local arcs = upBarrel.MuzzleAttachment:FindFirstChild("FlashArcs")
	check((arcs ~= nil) == own, label .. ": an upgraded gun arcs")
	if arcs then
		check(arcs.FlipbookLayout == Enum.ParticleFlipbookLayout.Grid4x4 and arcs.emitted > 0, "as a flipbook")
		check(math.abs(arcs.Color[2].R - 60 / 255) < 1e-6, "in its colour")
	end
	-- Extras off: the plain flash alone.
	local plain, plainBarrel = gun("Plain")
	plain.Parent = world
	Config.cl_weaponfx = false
	Flash.Flash(plain, Flash.Of({ range = 500, ammoType = "shotgun" }))
	check(plainBarrel.MuzzleAttachment.FlashCore.emitted > 0, label .. ": extras off still flashes")
	check(plainBarrel.FlashJet.kids[1].emitted == 0 and plainBarrel.MuzzleAttachment.FlashSparks.emitted == 0, label .. ": without jet or sparks")
	Config.cl_weaponfx = nil
	-- A weapon's own picture, and none.
	local mine = Flash.Of({ range = 500, muzzleFlash = { texture = 77, jet = false, sparks = 0 } })
	check(mine.texture == "rbxassetid://77" and not mine.painted and mine.jet == 0 and mine.sparks == 0, "a weapon's own flash is used")
	check(Flash.Of({ range = 5 }) == nil and Flash.Of({ projectile = {} }) == nil and Flash.Of({ muzzleFlash = false }) == nil, "blades and rockets do not flash")

	-- CHARGING: it crackles while it charges, grows, and stops.
	local vm = inst("Model", "Viewmodel", world)
	local held, heldBarrel = gun("LocalWeapon")
	held.Parent = vm
	State.viewmodel = vm
	try("not charging", Flash.Update)
	State.charge = { weapon = "Railgun", stats = { name = "Railgun", fireMode = "charge", range = 500 } }
	State.chargeFraction = 0
	try("charging", Flash.Update)
	local crackle = heldBarrel.MuzzleAttachment:FindFirstChild("ChargeArcs")
	check(crackle and crackle.Rate > 0, label .. ": it crackles")
	local first = crackle and crackle.Rate or 0
	State.chargeFraction = 1
	try("charged", Flash.Update)
	check(crackle and crackle.Rate > first, label .. ": more, the fuller it is")
	check(heldBarrel.MuzzleAttachment.ChargeLight.Enabled == true, label .. ": and lights up")
	State.scoped, State.scopeHideViewmodel = true, true
	Flash.Update()
	check(crackle.Rate == 0, label .. ": not in the lens of a scope")
	State.scoped = false
	Flash.Update()
	State.charge, State.chargeFraction = nil, nil
	try("let go", Flash.Update)
	check(crackle.Rate == 0 and heldBarrel.MuzzleAttachment.ChargeLight.Enabled == false, label .. ": and stops")
	puppet:Destroy()

	-- BLASTS: every grade, on a floor and in the air; the ring only on something.
	modules.ImpactFX, Config.cl_explosion_scorch = Impact, false
	local Explosions = load("Explosions")
	for _, grade in ipairs({ "small", "medium", "large" }) do
		local before = #made
		try("a " .. grade .. " blast", Explosions.Play, { at = vec(0, 0, -30), grade = grade, radius = 20, normal = vec(0, 1, 0) })
		local ground, thrown = 0, 0
		for i = before + 1, #made do
			local o = made[i]
			if o.class == "ParticleEmitter" then
				thrown = thrown + 1
				check(o.emitted > 0, label .. ": all of a blast is thrown")
				if o.p.Orientation == Enum.ParticleOrientation.VelocityPerpendicular then ground = ground + 1 end
			end
		end
		check(ground == 1 and thrown >= 7, ("%s: a %s blast has its ring and the rest: %d, %d"):format(label, grade, ground, thrown))
	end
	local before = #made
	try("a blast in the air", Explosions.Play, { at = vec(0, 90, -30), grade = "large", radius = 20 })
	for i = before + 1, #made do
		check(made[i].p.Orientation ~= Enum.ParticleOrientation.VelocityPerpendicular, label .. ": no ring in mid-air")
	end

	-- A ROCKET: backblast as it goes, and its motor's flame and smoke.
	local Rockets = load("Projectiles")
	local was = total("backblast")
	try("a rocket", Rockets.Predict, { projectile = { speed = 200, thrust = 1 } }, vec(0, 0, -10), vec(0, 0, -1), 1)
	check(total("backblast") > was, label .. ": a rocket blows back")
	for _ = 1, 3 do try("its flight", clock.frame, 0.02) end
	local lit = {}
	for _, e in ipairs(emitters()) do if e.Name == "Flame" or e.Name == "Smoke" then lit[e.Name] = e end end
	check(lit.Flame and lit.Smoke and lit.Flame.Rate > 0, label .. ": its motor lights")
	was = total("backblast")
	try("a thrown knife", Rockets.Predict, { projectile = { speed = 90 } }, vec(0, 0, -10), vec(0, 0, -1), 2)
	check(total("backblast") == was, label .. ": a knife does not")
	for _, what in ipairs(wrong) do check(false, label .. ": " .. what) end
	wrong = {}
	for _, fn in ipairs(clock.delayed) do try("the light going out", fn) end
end

run({}, "nothing uploaded")
local all = {}
for i, name in ipairs(names) do all[name] = 1000 + i end
run(all, "all uploaded")
-- As they are now.
local real = {}
for name, id in pairs(ids) do real[name] = id end
FX.Use(real)
for name in pairs(FX.SHEETS) do
	local image, own = FX.Image(name)
	check(not own or image:match("^rbxassetid://%d+$"), name .. "'s id is a number")
end

print(("weaponfx: %d failures"):format(fails))
os.exit(fails == 0 and 0 or 1)
