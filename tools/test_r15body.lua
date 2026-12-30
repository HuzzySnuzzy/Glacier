-- tools/test_r15body.lua: R15 mode from end to end, outside Roblox, on stand-ins: the
-- server puts the R15 body on (Glacier1/Skins, the real one) and a screen poses it
-- (Player/R15Drive, the real one, with GlacierModules/R15Skin). Dressed, dressed again
-- while it builds, turned on and off in the middle of a game, an NPC with a face of its
-- own, a crawler, one that cannot be built; hands on the gun, the avatar's own
-- animations and when they give way. Run by tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_r15body.lua <repo root>

local root = arg[1] or "."
local bad, n = 0, 0
local function check(ok, what) n = n + 1 if not ok then bad = bad + 1 print("FAIL: " .. what) end end

arg = { [1] = root, [2] = "dump" }
local T = assert(loadfile(root .. "/tools/test_r15skin.lua"))(root, "dump")
local vec, rot, X = T.vec, T.rot, T.X
local Std = dofile(root .. "/plugin/R15ToR6.luau")
table.clone = table.clone or function(t) local o = {} for k, v in pairs(t) do o[k] = v end return o end
table.find = table.find or function(t, x) for i, v in ipairs(t) do if v == x then return i end end end
math.clamp = math.clamp or function(x, a, b) return math.max(a, math.min(b, x)) end
Enum = setmetatable({}, { __index = function(t, k)
	local e = setmetatable({}, { __index = function(_, v) return k .. "." .. v end })
	rawset(t, k, e)
	return e
end })

--=====================================================================
-- INSTANCES
--=====================================================================
local function signal()
	local s = { fns = {} }
	function s:Connect(f) table.insert(s.fns, f) return {} end
	function s:Fire(...) for _, f in ipairs(s.fns) do f(...) end end
	return s
end
local IS = {
	Part = { BasePart = 1 }, MeshPart = { BasePart = 1 }, Motor6D = { JointInstance = 1 }, Weld = { JointInstance = 1 }, Script = { LuaSourceContainer = 1 },
	LocalScript = { LuaSourceContainer = 1 }, Texture = { Decal = 1 }, AnimationConstraint = { Constraint = 1 }, RigidConstraint = { Constraint = 1 }, BallSocketConstraint = { Constraint = 1 },
}
local tagged = {}                  -- [instance] = { [tag] = true }
local sent = { added = {}, removed = {} }
local function told(what, tag)
	sent[what][tag] = sent[what][tag] or signal()
	return sent[what][tag]
end
local M, meta = {}, {}
workspace = nil
local function new(class, name, parent, props)
	local o = setmetatable({ p = { ClassName = class, Name = name or class, Transparency = 0 }, kids = {}, attrs = {} }, meta)
	for k, v in pairs(props or {}) do o.p[k] = v end
	if class == "Animator" then o.p.LoadAnimation = nil end
	if parent then o.Parent = parent end
	return o
end
meta.__index = function(o, k)
	if M[k] then return M[k] end
	return o.p[k]
end
local function each(o, f) f(o) for _, k in ipairs(o.kids) do each(k, f) end end
meta.__newindex = function(o, k, v)
	if k ~= "Parent" then o.p[k] = v return end
	assert(not (v and o.gone), "a destroyed " .. o.p.Name .. " put somewhere")
	local was = o:IsDescendantOf(workspace)
	if o.p.Parent then table.remove(o.p.Parent.kids, table.find(o.p.Parent.kids, o)) end
	o.p.Parent = v
	if v then table.insert(v.kids, o) end
	local is = o:IsDescendantOf(workspace)
	if was ~= is then each(o, function(d) for t in pairs(tagged[d] or {}) do told(is and "added" or "removed", t):Fire(d) end end) end
end
function M:IsA(c) return self.p.ClassName == c or (IS[self.p.ClassName] or {})[c] ~= nil end
function M:GetChildren() return { unpack(self.kids) } end
function M:GetDescendants() local t = {} for _, k in ipairs(self.kids) do each(k, function(d) t[#t + 1] = d end) end return t end
function M:FindFirstChild(name) for _, k in ipairs(self.kids) do if k.p.Name == name then return k end end end
function M:FindFirstChildOfClass(c) for _, k in ipairs(self.kids) do if k.p.ClassName == c then return k end end end
function M:FindFirstChildWhichIsA(c) for _, k in ipairs(self.kids) do if k:IsA(c) then return k end end end
function M:FindFirstAncestor(name) local a = self.p.Parent while a do if a.p.Name == name then return a end a = a.p.Parent end end
function M:IsDescendantOf(x) local a = self.p.Parent while a do if a == x then return true end a = a.p.Parent end return false end
function M:GetAttribute(k) return self.attrs[k] end
function M:SetAttribute(k, v) self.attrs[k] = v end
function M:Destroy() self.Parent = nil each(self, function(d) rawset(d, "gone", true) end) end
function M:PivotTo(cf) self.p.pivot = cf end
function M:Clone()
	local twin = {}
	local function copy(o)
		local c = new(o.p.ClassName, o.p.Name)
		twin[o] = c
		for k, v in pairs(o.p) do if k ~= "Parent" then c.p[k] = v end end
		for k, v in pairs(o.attrs) do c.attrs[k] = v end
		for t in pairs(tagged[o] or {}) do tagged[c] = tagged[c] or {} tagged[c][t] = true end
		for _, k in ipairs(o.kids) do local d = copy(k) table.insert(c.kids, d) d.p.Parent = c end
		return c
	end
	local out = copy(self)
	for _, c in pairs(twin) do for _, k in ipairs({ "Part0", "Part1", "PrimaryPart", "Attachment0", "Attachment1" }) do c.p[k] = twin[c.p[k]] or c.p[k] end end
	return out
end
typeof = function(x) return getmetatable(x) == meta and "Instance" or type(x) end
workspace = new("Folder", "Workspace")
Instance = { new = function(class) return new(class) end }

local tracks = {}
function M:LoadAnimation(anim)
	local t = { anim = anim.Name, IsPlaying = false, Looped = false, weight = 0, speed = 0, plays = 0 }
	function t:Play(_, w, s) t.IsPlaying, t.weight, t.speed, t.plays, t.TimePosition = true, w, s, t.plays + 1, 0 end
	function t:Stop() t.IsPlaying = false end
	function t:AdjustWeight(w) t.weight = w end
	function t:AdjustSpeed(s) t.speed = s end
	tracks[anim.Name] = t
	return t
end

--=====================================================================
-- THE GAME ROUND IT
--=====================================================================
local V, heard = { avi_r15 = true, avi_r15_npcs = true, avi_anims = false }, {}
local Config = { Values = V, OnChange = function(k, f) heard[k] = f end }
local function set(k, v) V[k] = v if heard[k] then heard[k](v) end end
local state, seen, scale, busy = {}, { on = true, far = 5 }, 1, false
local lookUp = 0
local away          -- (what ArmsClear says of your own arms: how far off your eyes)
local ArmsClear = { Off = function(can) return can and away or nil end }
local LookPose, own = { Nod = function() return lookUp end }, { isThirdPerson = true }
local mods = { Config = Config, R15Skin = T.M, GameClock = { Scale = function() return scale end },
	Stride = assert(loadfile(root .. "/src/ReplicatedStorage/GlacierModules/Stride.luau"))(),
	BodyDetail = assert(loadfile(root .. "/src/ReplicatedStorage/GlacierModules/BodyDetail.luau"))(),
	InView = { Look = function() end, Of = function() return seen.on, seen.far, seen.far end }, LookPose = LookPose, State = own, ArmsClear = ArmsClear,
	BodyPose = { StateOf = function(p) return state[p] end, Busy = function() return busy end } }
local outer = nil
task = { spawn = function(f, ...)
	outer = coroutine.create(f)
	assert(coroutine.resume(outer, ...))
	outer = nil
end }
-- (One that can be yielded through, as Roblox's: Lua 5.1's own can not.)
pcall = function(f, ...)
	local co = coroutine.create(f)
	local function step(ok, ...)
		if coroutine.status(co) == "suspended" then return step(coroutine.resume(co, coroutine.yield(...))) end
		return ok, ...
	end
	return step(coroutine.resume(co, ...))
end
local warned = {}
warn = function(m) table.insert(warned, m) end

-- An R15 body as Roblox builds one, from a description. (Yields: it is on the web.)
local builds, held, fails, constraints = 0, nil, false, false
local function description(shirt)
	local d = { Shirt = shirt, on = { { AssetId = 5, Order = 1 } } }
	function d:Clone() local c = {} for k, v in pairs(d) do c[k] = v end return c end
	function d:GetAccessories() return d.on end
	return d
end
local KINDS = setmetatable({}, { __index = function(t, k) t[k] = { Name = k } return t[k] end })
local function accessory(name, parent, head, kind, at, from)
	local a = new("Accessory", name, parent, { AccessoryType = KINDS[kind or "Hat"] })
	local h = new("Part", "Handle", a, { Size = vec(0.6, 1.8, 0.8), LocalTransparencyModifier = 0, Position = vec(0, 2, 1) })
	new("Weld", "AccessoryWeld", h, { Part0 = h, Part1 = head, C0 = from or CFrame.new(), C1 = at or CFrame.new() })
	return h
end
-- ...or as Roblox does it now: an attachment on each, and a constraint.
local function constrained(name, parent, limb, kind, at, from)
	local a = new("Accessory", name, parent, { AccessoryType = KINDS[kind] })
	local h = new("Part", "Handle", a, { Size = vec(0.6, 1.8, 3), LocalTransparencyModifier = 0, Position = vec(0, 2, 1) })
	local own, on = new("Attachment", kind .. "BackAttachment", h, { CFrame = from }), new("Attachment", kind .. "BackAttachment", limb, { CFrame = at })
	new("RigidConstraint", "AccessoryRigidConstraint", h, { Attachment0 = on, Attachment1 = own, Enabled = true })
	return h
end
local later = {}
task.delay = function(_, f) table.insert(later, f) end
local Players = {}
function Players:CreateHumanoidModelFromDescription(desc, rigType)
	builds = builds + 1
	check(rigType == "HumanoidRigType.R15", "asked for an R15 one")
	check(desc.HeightScale == 1 and desc.BodyTypeScale == 0, "of the size the engine's bodies are")
	if held then table.insert(held, outer) coroutine.yield() end
	if fails then error("HTTP 500") end
	local r15 = Std.StandardR15()
	local m = new("Model", "Ann")
	local parts = { HumanoidRootPart = new("Part", "HumanoidRootPart", m, { Size = vec(2, 2, 1), CanQuery = true }) }
	for _, name in ipairs(T.M.PARTS) do parts[name] = new("MeshPart", name, m, { Size = r15.sizes[name], Anchored = true, CanQuery = true, CanCollide = true, Color = "skin", Material = "Material.Plastic" }) end
	for _, j in ipairs(r15.joints) do
		if constraints then
			local a0, a1 = new("Attachment", "a", parts[j[2]], { CFrame = j[3] }), new("Attachment", "b", parts[j[1]], { CFrame = j[4] })
			new("AnimationConstraint", j[1], parts[j[1]], { Attachment0 = a0, Attachment1 = a1 })
		else
			new("Motor6D", j[1], parts[j[1]], { Part0 = parts[j[2]], Part1 = parts[j[1]], C0 = j[3], C1 = j[4], Transform = CFrame.new() })
		end
	end
	new("Decal", "face", parts.Head)
	new("Animator", nil, new("Humanoid", nil, m))
	new("Shirt", "Shirt", m, { ShirtTemplate = desc.Shirt })
	new("BodyColors", nil, m)
	new("Sound", "Running", parts.HumanoidRootPart)
	accessory("Hat", m, parts.Head)
	if desc.wears then desc.wears(m, parts, "UpperTorso", "LowerTorso") end
	local animate = new("LocalScript", "Animate", m)
	local idle = new("StringValue", "idle", animate)
	new("NumberValue", "Weight", new("Animation", "Look", idle, { AnimationId = "id://rare" }), { Value = 1 })
	new("NumberValue", "Weight", new("Animation", "Stand", idle, { AnimationId = "id://idle" }), { Value = 9 })
	for _, k in ipairs({ "walk", "run", "jump", "fall", "climb", "swim" }) do new("Animation", "A", new("StringValue", k, animate), { AnimationId = "id://" .. k }) end
	return m
end
local CollectionService = {
	AddTag = function(_, o, t)
		tagged[o] = tagged[o] or {}
		if tagged[o][t] then return end
		tagged[o][t] = true
		if o:IsDescendantOf(workspace) then told("added", t):Fire(o) end
	end,
	RemoveTag = function(_, o, t)
		if not (tagged[o] and tagged[o][t]) then return end
		tagged[o][t] = nil
		if o:IsDescendantOf(workspace) then told("removed", t):Fire(o) end
	end,
	HasTag = function(_, o, t) return tagged[o] ~= nil and tagged[o][t] == true end,
	GetTagged = function(_, tag) local t = {} for o, on in pairs(tagged) do if on[tag] and o:IsDescendantOf(workspace) then t[#t + 1] = o end end return t end,
	GetInstanceAddedSignal = function(_, t) return told("added", t) end, GetInstanceRemovedSignal = function(_, t) return told("removed", t) end,
}
local any
any = setmetatable({}, { __index = function(_, k) if k == "WaitForChild" then return function(_, name) return name == "GlacierModules" and any or name end end return k end })
local catalog, looked = {}, 0
local Market = { GetProductInfo = function(_, id)
	looked = looked + 1
	if not catalog[id] then error("HTTP 500") end
	return { Name = catalog[id] }
end }
local batches, batchDown = {}, false
local Avatars = { GetBatchItemDetailsAsync = function(_, ids)
	table.insert(batches, #ids)
	if batchDown then error("HTTP 429") end
	local out = {}
	for _, id in ipairs(ids) do if catalog[id] then table.insert(out, { Id = id, Name = catalog[id], ItemType = "Asset" }) end end
	return out
end }
game = { GetService = function(_, s) return s == "AvatarEditorService" and Avatars or s == "Players" and Players or s == "CollectionService" and CollectionService or s == "MarketplaceService" and Market or any end }
script = { Parent = any }
require = function(name) return assert(mods[name], name) end
mods.Tails = assert(loadfile(root .. "/src/ReplicatedStorage/GlacierModules/Tails.luau"))()
mods.Ears = assert(loadfile(root .. "/src/ReplicatedStorage/GlacierModules/Ears.luau"))()
mods.HandHeld = assert(loadfile(root .. "/src/ReplicatedStorage/GlacierModules/HandHeld.luau"))()
mods.WornMarks = assert(loadfile(root .. "/src/ServerScriptService/Glacier1/WornMarks.luau"))()
local Skins = assert(loadfile(root .. "/src/ServerScriptService/Glacier1/Skins.luau"))()
-- The ground under its feet, the real sums on ground of our own: ground.at(x, z) -> its
-- height, which way it faces, and the part it is; unseen(x, z): the height of a part laid
-- over it that is not to be seen.
local ground = { casts = 0 }
local floorPart = new("Part", "Ramp", nil, { Position = vec(0, 0, 0) })
local ghostPart = new("Part", "Unseen", nil, { Position = vec(0, 0, 0), Transparency = 1 })
RaycastParams = { new = function() return {} end }
function Players:GetPlayers() return {} end
function M:Raycast(from, way, params)
	ground.casts, ground.params = ground.casts + 1, params
	local best = nil
	for _, one in ipairs({ { ground.at, floorPart }, { ground.unseen, ghostPart } }) do
		if one[1] then
			local h, normal = one[1](from.X, from.Z)
			if h and h < from.Y and h >= from.Y + way.Y and not (best and best.Position.Y > h) then
				best = { Position = vec(from.X, h, from.Z), Normal = normal or vec(0, 1, 0), Instance = one[2] }
			end
		end
	end
	return best
end
mods.UpsideDown = assert(loadfile(root .. "/src/ReplicatedStorage/GlacierModules/UpsideDown.luau"))()
mods.Footing = assert(loadfile(root .. "/src/ReplicatedStorage/GlacierModules/Footing.luau"))()
mods.GroundUnder = assert(loadfile(root .. "/src/ReplicatedStorage/GlacierModules/GroundUnder.luau"))()
mods.FootGround = assert(loadfile(root .. "/src/ServerScriptService/Glacier1/Player/FootGround.luau"))()
mods.FootDrop = assert(loadfile(root .. "/src/ServerScriptService/Glacier1/FootDrop.luau"))()
local Drive = assert(loadfile(root .. "/src/ServerScriptService/Glacier1/Player/R15Drive.luau"))()
Drive.Start()

-- The engine's own body.
local function puppet(name)
	local r6 = Std.StandardR6()
	local raw = new("Part", name, workspace)
	local m = new("Model", "Puppet")
	local parts = { HumanoidRootPart = new("Part", "HumanoidRootPart", m, { CFrame = CFrame.new(), Position = vec(0, 3, 0), Size = vec(2, 2, 1) }) }
	m.PrimaryPart = parts.HumanoidRootPart
	for _, p in ipairs(T.M.R6_PARTS) do parts[p] = new("Part", p, m, { Size = r6.sizes[p], Color = "skin", Material = "Material.Plastic", LocalTransparencyModifier = 0 }) end
	for _, j in ipairs(r6.joints) do new("Motor6D", j[1], parts[j[2]], { Part0 = parts[j[2]], Part1 = parts[j[1]], C0 = j[3], C1 = j[4], Transform = CFrame.new() }) end
	new("Decal", "face", parts.Head)
	new("Humanoid", nil, m).p.GetAppliedDescription = function() return description("applied") end
	new("Shirt", "Shirt", m, { ShirtTemplate = "worn" })
	new("BodyColors", nil, m)
	local hat = accessory("Hat", m, parts.Head)
	local own = accessory("Helmet of the pack", m, parts.Head)
	new("Part", "Holster", new("Model", "Gear", m))
	m.Parent = raw
	return m, parts, hat, own
end
local function jointOf(model, part) for _, d in ipairs(model:GetDescendants()) do if d.ClassName == "Motor6D" and d.Part1 and d.Part1.Name == part and d.Part1.Parent == model then return d end end end
local function loudest() local m for _, d in ipairs(workspace:GetDescendants()) do if d.Name == T.M.NAME then m = d end end return m end

--=====================================================================
-- PUT ON
--=====================================================================
do
	local m, parts, hat, own = puppet("7RawBody")
	check(Skins.Wear(m, description("s1")) == true, "it is put on")
	local skin = T.M.Of(m)
	check(skin and skin.Parent == m and tagged[skin], "in the body, and known")
	check(parts.Torso.Transparency == 1 and parts.Head:FindFirstChild("face").Transparency == 1 and hat.Transparency == 1, "what it is over is out of sight")
	check(own.Transparency == 0 and m:FindFirstChild("Gear"):FindFirstChild("Holster").Transparency == 0, "but not its gear, nor a helmet the R15 one has not got")
	check(skin:FindFirstChild("Shirt").ShirtTemplate == "worn", "dressed as the body is")
	check(skin:FindFirstChild("Animate") == nil and skin:FindFirstChild("HumanoidRootPart"):FindFirstChild("Running") == nil, "no scripts, no sounds")
	check(skin:FindFirstChild(T.M.ANIMS):FindFirstChild("Idle").AnimationId == "id://idle", "the usual idle kept, not the rare one")
	check(skin:FindFirstChild(T.M.ANIMS):FindFirstChild("SwimIdle") ~= nil, "Roblox's own for one it came without")
	for _, name in ipairs(T.M.PARTS) do
		local p = skin:FindFirstChild(name)
		check(not p.Anchored and not p.CanQuery and not p.CanCollide and p.Massless, name .. " is only to be seen")
	end
	local weld = skin.PrimaryPart:FindFirstChild("SkinWeld")
	check(weld.Part0 == m.PrimaryPart and weld.Part1 == skin.PrimaryPart and skin.PrimaryPart.Transparency == 1, "root to root")

	-- The same again: a copy, no second build. Dressed otherwise: built, and the old one gone.
	local two = puppet("8RawBody")
	Skins.Wear(two, description("s1"))
	check(builds == 1 and T.M.Of(two) and T.M.Of(two) ~= skin, "two dressed the same are built once")
	Skins.Wear(m, description("s2"))
	local count = 0
	for _, k in ipairs(m:GetChildren()) do if k.Name == T.M.NAME then count = count + 1 end end
	check(builds == 2 and count == 1 and skin.gone, "dressed again: one, the new one")
	check(parts.Torso:GetAttribute("SkinHid") == 0, "and what the R6 one looked like is not forgotten")

	-- Dressed twice while the web is slow: the last word counts, whichever comes first.
	held = {}
	task.spawn(Skins.Wear, m, description("slow"))
	task.spawn(Skins.Wear, m, description("last"))
	local first, second = held[1], held[2]
	held = nil
	assert(coroutine.resume(second))
	local last = T.M.Of(m)
	assert(coroutine.resume(first))
	check(T.M.Of(m) == last and not last.gone, "a slow one does not replace a newer one")
	-- Dead before it came.
	held = {}
	task.spawn(Skins.Wear, two, description("late"))
	two:SetAttribute("Dead", true)
	local was = T.M.Of(two)
	first, held = held[1], nil
	assert(coroutine.resume(first))
	check(T.M.Of(two) == was, "nor is a dead one dressed")
	two.Parent:Destroy()

	-- OFF and ON in the middle of a game.
	set("avi_r15", false)
	check(T.M.Of(m) == nil and parts.Torso.Transparency == 0 and parts.Head:FindFirstChild("face").Transparency == 0 and hat.Transparency == 0, "off: the R6 body as it was")
	check(parts.Torso:GetAttribute("SkinHid") == nil, "with nothing left on it")
	set("avi_r15", true)
	check(T.M.Of(m) ~= nil and parts.Torso.Transparency == 1, "on again")
	-- One that cannot be built.
	set("avi_r15", false)
	fails = true
	V.avi_r15 = true
	check(Skins.Wear(m, description("s9")) == false and #warned == 1 and parts.Torso.Transparency == 0, "one that cannot be built stays R6, and says so")
	Skins.Wear(m, description("s10"))
	check(#warned == 1, "once")
	fails = false
	-- Roblox's newer joints.
	constraints = true
	check(Skins.Wear(m, description("s11")) == true, "one with the newer joints")
	check(T.M.Rig(m, T.M.Of(m)) ~= nil, "can be posed too")
	constraints = false
	m.Parent:Destroy()
end

--=====================================================================
-- NPCS
--=====================================================================
do
	local m, parts = puppet("NPC1")
	parts.Head:SetAttribute("OwnFace", true)
	parts.Torso.Material, parts.Torso.Color = "Material.Ice", "blue"
	m:SetAttribute("Legless", true)
	parts["Left Leg"].Transparency = 1
	check(Skins.Wear(m, nil, true), "an NPC, dressed as it is")
	local skin = T.M.Of(m)
	check(parts.Head.Transparency == 0 and skin:FindFirstChild("Head").Transparency == 1, "a face of its own is the one seen")
	check(skin:FindFirstChild("UpperTorso").Material == "Material.Ice" and skin:FindFirstChild("UpperTorso").Color == "blue", "ice is ice")
	check(skin:FindFirstChild("LeftFoot").Transparency == 1 and skin:FindFirstChild("LeftHand").Transparency == 0, "a crawler has no legs")
	Skins.HideLimbs(m, { "Right Leg", "Right Arm" })
	set("avi_r15_npcs", false)
	check(T.M.Of(m) == nil and parts["Left Leg"].Transparency == 1 and parts["Right Arm"].Transparency == 1 and parts["Left Arm"].Transparency == 0, "players only: R6 again, what it lost still lost")
	-- One copied with its skin on, spawned while NPCs are R6.
	set("avi_r15_npcs", true)
	local copy = m:Clone()
	local raw = new("Part", "NPC2", workspace)
	copy.Parent = raw
	check(T.M.Of(copy) and Skins.Worn(copy, true), "a copy has its own")
	V.avi_r15_npcs = false
	check(Skins.Worn(copy, true) == false and T.M.Of(copy) == nil and copy:FindFirstChild("Torso").Transparency == 0, "or loses it")
	V.avi_r15_npcs = true
	m.Parent:Destroy()
	raw:Destroy()
end

--=====================================================================
-- POSED, ON A SCREEN
--=====================================================================
do
	local m, parts = puppet("7RawBody")
	Skins.Wear(m, description("s1"))
	local skin = T.M.Of(m)
	for _, d in ipairs(skin:GetDescendants()) do if d:IsA("BasePart") then d.LocalTransparencyModifier = 0 end end
	local rootPart = m.PrimaryPart
	local at = vec(0, 3, 0)
	local go = vec(0, 0, 0)
	local function run(s) for _ = 1, math.ceil(s * 60) do at = at + go * (1 / 60) rootPart.Position = at LookPose.After(1 / 60) end end
	local function where(model, names)
		local cf = { HumanoidRootPart = CFrame.new() }
		for _, name in ipairs(names) do local j = jointOf(model, name) cf[name] = cf[j.Part0.Name] * j.C0 * j.Transform * j.C1:Inverse() end
		return cf
	end
	local function handOff()
		local six, own = where(m, T.M.R6_PARTS), where(skin, T.M.PARTS)
		return (six["Right Arm"] * vec(0, -0.85, 0) - own.RightHand.Position).Magnitude
	end
	-- Aiming a gun.
	local arm = jointOf(m, "Right Arm")
	arm.Transform = arm.C0.Rotation:Inverse() * (CFrame.new(vec(0, 0, 0.6)) * rot(X, 90)) * arm.C0.Rotation
	new("Model", "Holding", m)
	state[m] = "Idle"
	run(1.5)
	check(#warned == 1, "posed with nothing going wrong: " .. tostring(warned[2]))
	check(handOff() < 0.05, ("its hand is on the gun: %.3f off"):format(handOff()))
	check(next(tracks) == nil, "none of the avatar's animations with that setting off")

	-- Its own animations: legs only, with a gun.
	V.avi_anims = true
	run(1)
	check(tracks.Idle and tracks.Idle.IsPlaying and tracks.Idle.Looped, "its own idle")
	check(handOff() < 0.05, "and the hand still on the gun")
	go = vec(0, 0, -16)
	state[m] = "Sprint"
	run(1)
	check(tracks.Run.IsPlaying and not tracks.Idle.IsPlaying and math.abs(tracks.Run.speed - 1.25) < 0.05, "running at the speed it goes: " .. tracks.Run.speed)
	go = vec(0, 0, 6)
	state[m] = "Walk"
	run(1)
	check(tracks.Walk.IsPlaying and tracks.Walk.speed < 0, "backward, played backward")
	-- THE GUN'S ANIMATIONS OVER THE AVATAR'S: an avatar that runs leaning and twisting, and
	-- the hand is where the R6 one has the gun, whatever that does with it.
	local waistAt, worstHand, moved = jointOf(skin, "UpperTorso"), 0, 0
	for i = 1, 180 do
		waistAt.Transform = CFrame.Angles(-0.35, 0.3 * math.sin(i / 6), 0)
		-- (Held out; from half way on, a reload: down and across.)
		local raise = i < 90 and 90 or 90 - 35 * math.sin(i / 15)
		arm.Transform = arm.C0.Rotation:Inverse() * (CFrame.new(vec(0, 0, 0.6)) * rot(X, raise)) * arm.C0.Rotation
		run(1 / 60)
		if i > 60 then worstHand = math.max(worstHand, handOff()) end
		moved = math.max(moved, (waistAt.Transform.LookVector - vec(0, 0, -1)).Magnitude)
	end
	check(worstHand < 0.06, ("its hand on the gun through a run and a reload: %.3f off at worst"):format(worstHand))
	check(moved > 0.1, "and the chest goes with the avatar's run")
	arm.Transform = arm.C0.Rotation:Inverse() * (CFrame.new(vec(0, 0, 0.6)) * rot(X, 90)) * arm.C0.Rotation
	-- HOW FAST ITS LEGS GO: a pack whose run covers 19 studs a second, not Roblox's 12.8.
	-- It is measured off the feet of the first one seen running, and known from then on.
	state[m] = "Sprint"
	go = vec(0, 0, -22.7)
	local phase = 0
	local function runs(seconds, pace)
		for _ = 1, math.ceil(seconds * 60) do
			phase = phase + (tracks.Run.IsPlaying and tracks.Run.speed or 0) / 60
			for i, side in ipairs({ "Left", "Right" }) do
				local p = (phase / 0.7 + i / 2) % 1
				local half, y, z = pace * 0.35 * 0.7 / 2, 0, 0
				if p < 0.35 then z = -half + 2 * half * p / 0.35 else
					local q = (p - 0.35) / 0.65
					y, z = 1.2 * math.sin(q * math.pi), half - 2 * half * q * q * (3 - 2 * q)
				end
				jointOf(skin, side .. "Foot").Transform = CFrame.new(vec(0, y, z))
			end
			run(1 / 60)
		end
	end
	runs(0.3, 19)
	local wound = tracks.Run.speed
	check(math.abs(wound - (1.25 + (22.7 / 12.8 - 1.25) * 0.4)) < 0.03, ("not known yet: %.3f, eased, not 1.77"):format(wound))
	runs(6, 19)
	check(math.abs(tracks.Run.speed - 22.7 / 19) < 0.06, ("known: %.3f for %.3f, its feet on the ground as it goes over it"):format(tracks.Run.speed, 22.7 / 19))
	go = vec(0, 0, -11)
	runs(2, 19)
	check(tracks.Walk.IsPlaying ~= tracks.Run.IsPlaying, "slower: one of the two, not some of each")
	go = vec(0, 0, -22.7)
	runs(2, 19)
	V.avi_animspeed = 0.8
	runs(1, 19)
	check(math.abs(tracks.Run.speed - 0.8 * 22.7 / 19) < 0.06, "the setting slows them: " .. tracks.Run.speed)
	V.avi_animspeed = nil
	-- From one to the other at the same step.
	go = vec(0, 0, -6)
	runs(2, 19)
	check(not tracks.Run.IsPlaying, "a walk")
	tracks.Walk.Length, tracks.Walk.TimePosition, tracks.Run.Length = 1, 0.25, 0.8
	go = vec(0, 0, -16)
	runs(1, 19)
	check(tracks.Run.IsPlaying and math.abs((tracks.Run.TimePosition or -1) - 0.2) < 1e-6, "the run comes in at the same step")
	-- NOT STARTED AGAIN over nothing: a stair, a bump, a speed that shivers where the two meet.
	local began = tracks.Run.plays
	for _ = 1, 40 do
		state[m] = "Fall"
		run(0.05)
		state[m] = "Sprint"
		run(0.2)
	end
	check(tracks.Run.plays == began and tracks.Run.IsPlaying and (tracks.Fall == nil or tracks.Fall.plays == 0), "off the ground an instant at a time: it runs on, begun " .. (tracks.Run.plays - began) .. " times more")
	for _ = 1, 20 do
		state[m] = "Idle"
		run(0.05)
		state[m] = "Sprint"
		run(0.1)
	end
	check(tracks.Run.plays == began, "nor for a step short")
	state[m] = "Fall"
	run(0.5)
	check(tracks.Fall.IsPlaying and not tracks.Run.IsPlaying, "a real fall is one")
	tracks.Run.TimePosition = 0
	state[m] = "Sprint"
	run(0.1)
	check(tracks.Run.IsPlaying and math.abs(tracks.Run.TimePosition - 0.2) < 1e-6, "and it lands on the step it left on: " .. tostring(tracks.Run.TimePosition))
	local both = 0
	for i = 1, 240 do
		go = vec(0, 0, -(9.05 + 0.5 * math.sin(i * 0.9)))
		run(1 / 60)
		if tracks.Run.IsPlaying and tracks.Walk.IsPlaying then both = both + 1 end
	end
	check(both == 0, "never both at once")
	local flips = tracks.Run.plays + tracks.Walk.plays
	for i = 1, 240 do
		go = vec(0, 0, -(9.05 + 0.5 * math.sin(i * 0.9)))
		run(1 / 60)
	end
	check(tracks.Run.plays + tracks.Walk.plays - flips <= 1, "nor to and fro where they meet")
	-- A FRAME ROBLOX LEAVES OUT: the hips stay as they were, they do not wind round.
	state[m] = "Sprint"
	go = vec(-16, 0, 0)
	run(1)
	local hipsAt = jointOf(skin, "LowerTorso")
	hipsAt.Transform = CFrame.new()          -- (what the animation says)
	run(1 / 60)
	local turned = hipsAt.Transform.LookVector
	local worst = 0
	for _ = 1, 30 do                        -- (and nothing more from it)
		run(1 / 60)
		worst = math.max(worst, (hipsAt.Transform.LookVector - turned).Magnitude)
	end
	check(worst < 1e-3, "sideways, left out frames do not turn the hips further: " .. worst)
	for _, side in ipairs({ "Left", "Right" }) do jointOf(skin, side .. "Foot").Transform = CFrame.new() end
	-- Up a ladder, and swimming: not wound up either.
	state[m] = "Climb"
	go = vec(0, 18.2, 0)
	run(1)
	check(tracks.Climb == nil or tracks.Climb.speed < 2.4, "a ladder")
	go = vec(0, -18.2, 0)
	run(1)
	check(tracks.Climb == nil or tracks.Climb.speed < 0, "and down it")
	check(#warned == 1, "nothing went wrong: " .. tostring(warned[2]))
	-- THE HEAD OF AN IDLE that looks round, while the player looks up: seen on both, with
	-- something in the hands and without.
	go = vec(0, 0, 0)
	state[m] = "Idle"
	local neck, neck6 = jointOf(skin, "Head"), jointOf(m, "Head")
	local function heads()
		lookUp = 0.6
		neck6.Transform = neck6.C0.Rotation:Inverse() * CFrame.Angles(0.6, 0, 0) * neck6.C0.Rotation
		local least, most, pitch = 9, -9, 0
		for i = 1, 240 do
			for _, name in ipairs({ "LowerTorso", "UpperTorso" }) do jointOf(skin, name).Transform = CFrame.new() end
			neck.Transform = CFrame.Angles(0, 0.5 * math.sin(i / 20), 0)
			run(1 / 60)
			if i > 110 then
				local cf = where(skin, T.M.PARTS).Head
				local yaw = math.asin(-cf.LookVector.X)
				least, most, pitch = math.min(least, yaw), math.max(most, yaw), cf.UpVector.Z
			end
		end
		return most - least, pitch
	end
	local swept, up = heads()
	check(swept > 0.5 and swept < 0.7 and math.abs(up - math.sin(0.6)) < 0.06, ("a pick in hand: its head goes round %.2f, looking up %.2f"):format(swept, up))
	-- Empty handed: all of it its own.
	m:FindFirstChild("Holding"):Destroy()
	swept, up = heads()
	check(math.abs(swept - 1) < 0.03 and math.abs(up - math.sin(0.6)) < 0.02, ("empty handed all of it: %.2f, looking up %.2f"):format(swept, up))
	lookUp, neck6.Transform = 0, CFrame.new()
	local elbow = jointOf(skin, "LeftLowerArm")
	for _ = 1, 120 do elbow.Transform = CFrame.Angles(1.4, 0, 0) run(1 / 60) end
	check((elbow.Transform.LookVector - CFrame.Angles(1.4, 0, 0).LookVector).Magnitude < 1e-3, "empty handed the arms are its own too")
	-- Your own, from inside your own eyes: its arms too, as they are from where its head is,
	-- leaning well forward as it runs or not. The camera is where a head at rest would be.
	do
		local shoulder, waist = jointOf(skin, "LeftUpperArm"), jointOf(skin, "UpperTorso")
		local function posed(lean)
			elbow.Transform, shoulder.Transform = CFrame.Angles(1.4, 0, 0), CFrame.Angles(0.5, 0, 0)
			waist.Transform, neck.Transform = CFrame.Angles(-lean, 0, 0), CFrame.new()
			run(1 / 60)
			local at = where(skin, T.M.PARTS)
			return at.LeftHand, at.Head.Position, at.LeftUpperArm
		end
		local eye = vec(0, 1.5, 0)
		for _, lean in ipairs({ 0, 0.45 }) do
			own.isThirdPerson = true
			for _ = 1, 60 do posed(lean) end
			local hand, head = posed(lean)
			own.playerPuppet, own.isThirdPerson, own.eyeOnBody = m, false, eye
			local mine = posed(lean)
			check((elbow.Transform.LookVector - CFrame.Angles(1.4, 0, 0).LookVector).Magnitude < 1e-3, "in your own eyes the arms are the avatar's too, from the first frame")
			check(((mine.Position - eye) - (hand.Position - head)).Magnitude < 1e-3 and (mine.LookVector - hand.LookVector).Magnitude < 1e-3,
				("leaning %.2f: your hand is where your avatar sees its own"):format(lean))
			for _ = 1, 30 do mine = posed(lean) end
			check(((mine.Position - eye) - (hand.Position - head)).Magnitude < 1e-3, "and stays there: not moved on by itself")
			away = vec(0, -0.2, -0.6)
			local further = posed(lean)
			check((further.Position - mine.Position - away).Magnitude < 1e-3, "moved off your eyes when one is in them")
			away = nil
		end
		-- Not drawn, one at your eyes: still moved, or it would never be seen again.
		for _, d in ipairs(skin:GetDescendants()) do if d:IsA("BasePart") then d.LocalTransparencyModifier = 1 end end
		local a = posed(0)
		shoulder.Transform = CFrame.Angles(-0.5, 0, 0)
		run(1 / 60)
		check((where(skin, T.M.PARTS).LeftHand.Position - a.Position).Magnitude > 0.1, "hidden at your eyes, it moves on")
		for _, d in ipairs(skin:GetDescendants()) do if d:IsA("BasePart") then d.LocalTransparencyModifier = 0 end end
		waist.Transform, shoulder.Transform = CFrame.new(), CFrame.new()
	end
	own.isThirdPerson, own.eyeOnBody = true, nil
	for _ = 1, 120 do elbow.Transform = CFrame.Angles(1.4, 0, 0) run(1 / 60) end
	check((elbow.Transform.LookVector - CFrame.Angles(1.4, 0, 0).LookVector).Magnitude < 1e-3, "seen from outside, the avatar's")
	-- Hands busy (a pose of the engine's): the engine's again.
	busy = true
	for _ = 1, 120 do elbow.Transform = CFrame.Angles(1.4, 0, 0) run(1 / 60) end
	check((elbow.Transform.LookVector - CFrame.Angles(1.4, 0, 0).LookVector).Magnitude > 0.1, "not while they are busy")
	busy = false
	-- A jump plays once.
	state[m] = "Jump"
	run(0.2)
	check(tracks.Jump.plays == 1 and not tracks.Jump.Looped, "a jump")
	tracks.Jump.IsPlaying = false        -- (it ends)
	run(0.5)
	check(tracks.Jump.plays == 1, "once")
	state[m] = "Crouch"
	run(0.5)
	local playing = 0
	for _, t in pairs(tracks) do if t.IsPlaying then playing = playing + 1 end end
	check(playing == 0, "crouched is the engine's own")
	-- Not seen, not posed.
	arm.Transform = CFrame.new()
	run(1)
	local before = jointOf(skin, "RightHand").Transform
	arm.Transform = arm.C0.Rotation:Inverse() * rot(X, 90) * arm.C0.Rotation
	seen.on = false
	run(1)
	check(jointOf(skin, "RightHand").Transform == before, "off the screen it costs nothing")
	seen.on = true
	for _, d in ipairs(skin:GetDescendants()) do if d:IsA("BasePart") then d.LocalTransparencyModifier = 1 end end
	run(1)
	check(jointOf(skin, "RightHand").Transform == before, "nor hidden (your own eyes, or it lies there)")
	for _, d in ipairs(skin:GetDescendants()) do if d:IsA("BasePart") then d.LocalTransparencyModifier = 0 end end
	run(0.1)
	check(jointOf(skin, "RightHand").Transform ~= before, "and at once when it is seen again")
	-- A step is picked up.
	V.avi_anims = false
	state[m] = "Sprint"
	go = vec(0, 0, -16)
	run(1)
	local leg, top = jointOf(m, "Left Leg"), 0
	for i = 1, 60 do
		local a = 40 * math.sin(i / 60 * 4 * math.pi)
		leg.Transform = leg.C0.Rotation:Inverse() * rot(X, a) * leg.C0.Rotation
		run(1 / 60)
		local straight = where(m, T.M.R6_PARTS)["Left Leg"] * vec(0, -1, 0)
		top = math.max(top, (where(skin, T.M.PARTS).LeftFoot * vec(0, -0.15, 0)).Y - straight.Y)
	end
	check(top > 0.3 and top < 0.8, ("running, a foot comes up %.2f"):format(top))
	m.Parent:Destroy()
	LookPose.After(1 / 60)
	check(#warned == 1, "gone, and nothing said: " .. tostring(warned[2]))
end

--=====================================================================
-- TAILS (Glacier1/WornMarks and Player/WornSway, the real ones)
--=====================================================================
do
	V.avi_tail_sway = 1
	local clock = 100
	os.clock = function() return clock end
	local Sway = assert(loadfile(root .. "/src/ServerScriptService/Glacier1/Player/WornSway.luau"))()
	Sway.Start()
	local function mine(o) return tagged[o.Parent] ~= nil and tagged[o.Parent][mods.Tails.TAG] == true end
	-- What an avatar wears: a tail on the hip named only in the catalog, wings on the back,
	-- a tail on the back that says so, a ponytail.
	catalog = { [11] = "Fluffy Fox Tail", [12] = "Wings of Detail" }
	local function wear(m, parts, back, hip)
		local hum = m:FindFirstChildOfClass("Humanoid")
		local d = new("HumanoidDescription", nil, hum)
		local list = {
			fox = accessory("Accessory", m, parts[hip], "Waist", CFrame.new(vec(0, 0, 0.5)), CFrame.new(vec(0, 0.8, -0.3))),
			wings = accessory("MeshPartAccessory", m, parts[back], "Back"),
			cat = accessory("CatTail", m, parts[back], "Back", CFrame.new(vec(0, 0, 0.5)), CFrame.new(vec(0, 1.5, -0.3))),
			pony = accessory("Ponytail", m, parts.Head, "Hair"),
		}
		for id, h in pairs({ [11] = list.fox, [12] = list.wings }) do
			local one = new("AccessoryDescription", nil, d, { AssetId = id, AccessoryType = h.Parent.AccessoryType })
			one.p.GetAppliedInstance = function() if id == 11 then error("no matching applied instance") end return h.Parent end
		end
		return list
	end
	local m, parts = puppet("21RawBody")
	parts.Torso.CFrame = CFrame.new(vec(0, 3, 0))
	local six = wear(m, parts, "Torso", "Torso")
	mods.WornMarks.Mark(m)
	check(mine(six.fox) and mine(six.cat), "a tail by the catalog's name, and one by its own")
	check(not mine(six.wings) and not mine(six.pony), "wings are not, nor a ponytail")
	check(looked == 2, "the catalog asked once for each: " .. looked)
	for _, f in ipairs(later) do f() end
	check(looked == 2, "and not again")
	-- The R15 body: the same two, on each copy of it.
	local wears = description("tails")
	wears.wears = wear
	check(Skins.Wear(m, wears) == true, "dressed in R15")
	local skin = T.M.Of(m)
	local two, twoParts = puppet("22RawBody")
	twoParts.Torso.CFrame = CFrame.new(vec(9, 3, 0))
	Skins.Wear(two, wears)
	local function handles(model)
		local by = {}
		for _, a in ipairs(model:GetChildren()) do if a:IsA("Accessory") and mine(a:FindFirstChild("Handle")) then table.insert(by, a:FindFirstChild("Handle")) end end
		return by
	end
	check(#handles(skin) == 2 and #handles(T.M.Of(two)) == 2 and looked == 2, "both tails on it, and on a copy, nothing more asked")
	-- THEY SWAY: the R15 one's; not the R6 one's under it, which nobody sees.
	local z = 0
	local function run(seconds, speed)
		for _ = 1, math.ceil(seconds * 60) do
			clock, z = clock + 1 / 60, z - speed / 60
			for _, name in ipairs({ "UpperTorso", "LowerTorso" }) do skin:FindFirstChild(name).CFrame = CFrame.new(vec(0, name == "UpperTorso" and 3.2 or 2.2, z)) end
			parts.Torso.CFrame = CFrame.new(vec(0, 3, z))
			for _, s in ipairs({ T.M.Of(two) }) do for _, name in ipairs({ "UpperTorso", "LowerTorso" }) do s:FindFirstChild(name).CFrame = CFrame.new(vec(9, 3, 0)) end end
			Sway.Update(1 / 60)
		end
	end
	local function weldOf(h) return h:FindFirstChild("AccessoryWeld") end
	local fox
	for _, h in ipairs(handles(skin)) do if h.Parent.Name == "Accessory" then fox = h end end
	local rest = weldOf(fox).C1
	local function lean() local _, a = (rest:Inverse() * weldOf(fox).C1):ToAxisAngle() return math.deg(a) end
	seen.on = true
	run(2, 20)
	check(#warned == 1, "nothing wrong said: " .. tostring(warned[2]))
	check(lean() > 12 and lean() < 60, ("running, it trails: %.0f degrees"):format(lean()))
	check(weldOf(six.fox).C1.Position.Z == 0.5 and weldOf(six.fox).C1.UpVector.Y == 1, "the R6 one under it is left alone")
	run(3, 0)
	check(lean() < 14, "stopped, it hangs again")
	-- Off the screen, or in your own eyes, or turned off: as it was made.
	run(2, 20)
	seen.on = false
	run(0.1, 20)
	check(lean() < 1e-3, "off the screen: at rest")
	seen.on = true
	run(1, 20)
	fox.LocalTransparencyModifier = 1
	run(0.1, 20)
	check(lean() < 1e-3, "hidden: at rest")
	fox.LocalTransparencyModifier = 0
	run(1, 20)
	check(lean() > 10, "and again when it is seen")
	V.avi_tail_sway = 0
	run(0.1, 20)
	check(lean() < 1e-3, "turned off: at rest")
	V.avi_tail_sway = 2
	run(1, 20)
	local twice = lean()
	V.avi_tail_sway = 0.5
	run(1, 20)
	check(lean() < twice / 2, "as much as the player asks for")
	V.avi_tail_sway = 1
	-- The game stood still: so does it.
	scale = 0
	local before = weldOf(fox).C1
	run(0.5, 0)
	check(weldOf(fox).C1 == before, "paused, it stops where it is")
	scale = 1
	-- A piece of a pack's own, wherever it is worn, and one that is to keep still.
	local cape = accessory("Cape", m, parts.Torso, "Unknown", CFrame.new(vec(0, 0.8, 0.5)), CFrame.new(vec(0, 1, 0)))
	cape.Parent:SetAttribute("Sway", 0.5)
	six.pony.Parent:SetAttribute("Sway", 0)
	mods.WornMarks.Mark(m)
	check(mine(cape) and mine(six.pony), "a pack's own say")
	run(2, 20)
	check(weldOf(cape).C1.UpVector.Y < 0.999, "its cape sways")
	check(weldOf(six.pony).C1.UpVector.Y == 1, "and what is to keep still does")
	-- Undressed while it swings, dressed again, gone.
	fox.Parent:Destroy()
	run(0.2, 20)
	m.Parent:Destroy()
	two.Parent:Destroy()
	run(0.2, 20)
	check(#warned == 1, "gone, and nothing said: " .. tostring(warned[2]))

	-- HELD BY A CONSTRAINT (AccessoryRigidConstraint), nothing on it to turn: its own
	-- attachment behind it and turned round, as a real one's was.
	m, parts = puppet("23RawBody")
	catalog[13] = "Big Fluffy Tail"
	wears = description("constrained")
	wears.wears = function(on, limbs, back, hip)
		local h = constrained("Accessory (MeshPartAccessory)", on, limbs[hip], "Waist", CFrame.new(vec(0, -0.1, 0.5)), CFrame.new(vec(0, 0.627, 1.479)) * rot(vec(0, 1, 0), 180))
		new("AccessoryDescription", nil, new("HumanoidDescription", nil, on:FindFirstChildOfClass("Humanoid")), { AssetId = 13, AccessoryType = h.Parent.AccessoryType }).p.GetAppliedInstance = function() return h.Parent end
	end
	check(Skins.Wear(m, wears) == true, "dressed")
	skin = T.M.Of(m)
	local tail = handles(skin)[1]
	check(tail ~= nil and #handles(skin) == 1, "its tail is marked")
	-- (What holds it, Roblox puts on as it comes into the world.)
	local own, on = tail:FindFirstChild("WaistBackAttachment"), skin:FindFirstChild("LowerTorso"):FindFirstChild("WaistBackAttachment")
	check(T.M.HeldBy(tail) == skin:FindFirstChild("LowerTorso"), "held by neither yet: the limb is known by the attachment")
	run(0.2, 0)
	check(tail:FindFirstChild("SwayWeld") == nil, "nothing to swing by yet")
	local function hold() return new("RigidConstraint", "AccessoryRigidConstraint", tail, { Attachment0 = on, Attachment1 = own, Enabled = true }) end
	local held = hold()
	check(T.M.HeldBy(tail) == skin:FindFirstChild("LowerTorso"), "and by the constraint")
	run(1, 0)
	local weld = tail:FindFirstChild("SwayWeld")
	check(weld ~= nil and weld.Part0 == tail and weld.Part1 == skin:FindFirstChild("LowerTorso") and held.Enabled == false, "a weld in the constraint's place")
	rest = on.CFrame
	local function apart() local _, a = (rest:Inverse() * weld.C1):ToAxisAngle() return math.deg(a) end
	check((weld.C0.Position - own.CFrame.Position).Magnitude < 1e-6 and apart() < 14, "where the constraint had it")
	-- (It stands out behind already, so running swings it from side to side.)
	run(1, 20)
	local most, left, right = 0, 0, 0
	for _ = 1, 60 do
		run(1 / 60, 20)
		most = math.max(most, apart())
		local x = (weld.C1 * weld.C0:Inverse()).Position.X
		left, right = math.min(left, x), math.max(right, x)
	end
	check(most > 9 and most < 60 and left < -0.1 and right > 0.1, ("it sways too: %.0f degrees, %.2f to %.2f studs"):format(most, left, right))
	local where = skin:FindFirstChild("LowerTorso").CFrame * weld.C1 * weld.C0:Inverse()
	check(where.Position.Z > skin:FindFirstChild("LowerTorso").CFrame.Position.Z + 0.5, "behind the body")
	-- Another put on by Roblox, or the same one on again: not both.
	local more = hold()
	held.Enabled = true
	run(0.7, 20)
	check(more.Enabled == false and held.Enabled == false, "whatever is put on again is let go")
	local count = 0
	for _, w in ipairs(tail:GetChildren()) do if w:IsA("Weld") then count = count + 1 end end
	check(count == 1, "one weld")
	V.avi_tail_sway = 0
	run(0.1, 20)
	check(apart() < 1e-3, "turned off: where the constraint had it")
	V.avi_tail_sway = 1
	T.M.HideLimbs(skin, { "Torso" })
	check(tail.Transparency == 1, "gone from sight with its limb")
	m.Parent:Destroy()
	run(0.2, 20)
	check(#warned == 1, "gone, and nothing said: " .. tostring(warned[2]))
end

--=====================================================================
-- EARS, AND WHAT IS HELD IN THE HAND (WornMarks, WornSway and Player/HandsFull)
--=====================================================================
do
	IS.ParticleEmitter, IS.PointLight, IS.SpecialMesh = { Effect = 1 }, { Light = 1 }, {}
	NumberSequence = { new = function(v) return { v } end }
	function M:FindFirstAncestorWhichIsA(c) local a = self.p.Parent while a do if a:IsA(c) then return a end a = a.p.Parent end end
	mods.LocalHide = assert(loadfile(root .. "/src/ServerScriptService/Glacier1/Player/LocalHide.luau"))()
	V.avi_ear_move, V.avi_hide_handheld = 1, true
	local clock = 500
	os.clock = function() return clock end
	local function sway() local s = assert(loadfile(root .. "/src/ServerScriptService/Glacier1/Player/WornSway.luau"))() s.Start() return s end
	local Sway = sway()
	local Hands = assert(loadfile(root .. "/src/ServerScriptService/Glacier1/Player/HandsFull.luau"))()
	Hands.Start()
	local said = #warned
	local waited = 0
	task.wait = function() waited = waited + 1 end
	local function is(h, tag) return tagged[h.Parent] ~= nil and tagged[h.Parent][tag] == true end
	local EARS, HELD = mods.Ears.TAG, mods.HandHeld.TAG

	-- An avatar with ears named only in the catalog, a beanie with ears, a hat; in its right
	-- hand a sword, on its left a glove and what its shape would have for a thing in the hand
	-- and its name says is a gauntlet.
	catalog = { [21] = "White Fox Ears", [22] = "Cat Ears Beanie", [23] = "Top Hat", [24] = "Accessory of Doom", [25] = "Cosy Mittens", [26] = "Huge Iron Gauntlet" }
	local hand = CFrame.new(vec(0, -0.9, 0))
	local function wear(m, limbs, _, _, arms)
		arms = arms or { "RightUpperArm", "LeftUpperArm" }
		if arms[1] == "RightUpperArm" then hand = CFrame.new(vec(0, -1.22, 0)) else hand = CFrame.new(vec(0, -0.9, 0)) end
		local d = new("HumanoidDescription", nil, m:FindFirstChildOfClass("Humanoid"))
		local list = {
			ears = accessory("Accessory", m, limbs.Head, "Hat", CFrame.new(vec(0, 0.6, 0)), CFrame.new(vec(0, -0.4, 0))),
			beanie = accessory("MeshPartAccessory", m, limbs.Head, "Hat", CFrame.new(vec(0, 0.6, 0))),
			hat = accessory("Accessory", m, limbs.Head, "Hat"),
			sword = accessory("Accessory", m, limbs[arms[1]], "Shoulder", hand * CFrame.new(vec(0, 0, -1.6))),
			glove = accessory("Accessory", m, limbs[arms[2]], "Shoulder", hand),
			fist = accessory("Accessory", m, limbs[arms[2]], "Shoulder", hand * CFrame.new(vec(0, 0, -0.5))),
		}
		list.glove.Size, list.fist.Size, list.sword.Size = vec(1.1, 0.8, 1.1), vec(1.6, 1.4, 1.6), vec(0.4, 0.5, 4)
		new("Decal", "Shine", list.sword, { Transparency = 0.25 })
		new("ParticleEmitter", "Glow", list.sword, { Transparency = "its own" })
		new("PointLight", "Light", list.sword, { Enabled = true })
		for id, h in pairs({ [21] = list.ears, [22] = list.beanie, [23] = list.hat, [24] = list.sword, [25] = list.glove, [26] = list.fist }) do
			new("AccessoryDescription", nil, d, { AssetId = id, AccessoryType = h.Parent.AccessoryType }).p.GetAppliedInstance = function() return h.Parent end
		end
		return list
	end
	local ones = looked
	local m, parts = puppet("31RawBody")
	parts.Torso.CFrame, parts.Head.CFrame = CFrame.new(vec(0, 3, 0)), CFrame.new(vec(0, 4.5, 0))
	local six = wear(m, parts, nil, nil, { "Right Arm", "Left Arm" })
	batches = {}
	mods.WornMarks.Mark(m)
	check(is(six.ears, EARS) and is(six.beanie, EARS) and not is(six.hat, EARS), "ears by the catalog's name, and a beanie's; not a hat")
	check(six.ears.Parent:GetAttribute("EarsMuch") == 1 and six.beanie.Parent:GetAttribute("EarsMuch") < 0.5, "the beanie moves less")
	check(is(six.sword, HELD) and not is(six.glove, HELD) and not is(six.fist, HELD), "a sword in the hand; not a glove, nor what the catalog calls a gauntlet")
	check(looked - ones <= 6 and #batches <= 2, ("asked once each: %d alone, %d at once"):format(looked - ones, #batches))
	-- A roomful at once: together, or one by one with a breath between if that is refused.
	local function crowd(first, name)
		local body, limbs = puppet(name)
		local d = new("HumanoidDescription", nil, body:FindFirstChildOfClass("Humanoid"))
		for i = 1, 5 do
			catalog[first + i] = i == 3 and "Bunny Ears" or "Cap"
			local h = accessory("Accessory", body, limbs.Head, "Hat")
			new("AccessoryDescription", nil, d, { AssetId = first + i, AccessoryType = h.Parent.AccessoryType }).p.GetAppliedInstance = function() return h.Parent end
		end
		return body
	end
	local function eared(body) local c = 0 for _, a in ipairs(body:GetChildren()) do if a:IsA("Accessory") and is(a:FindFirstChild("Handle"), EARS) then c = c + 1 end end return c end
	-- (The first of them on the way while the rest are asked for, as it goes in Roblox.)
	local get, out = Market.GetProductInfo, nil
	Market.GetProductInfo = function(...) out = outer coroutine.yield() return get(...) end
	batches, ones = {}, looked
	local one = crowd(100, "32RawBody")
	mods.WornMarks.Mark(one)
	Market.GetProductInfo = get
	coroutine.resume(out)
	check(eared(one) == 1 and #batches == 1 and batches[1] == 4 and looked - ones == 1, ("four at once: %d, %s, %d"):format(eared(one), tostring(batches[1]), looked - ones))
	batchDown, waited = true, 0
	Market.GetProductInfo = function(...) out = outer coroutine.yield() return get(...) end
	local two = crowd(200, "33RawBody")
	mods.WornMarks.Mark(two)
	Market.GetProductInfo = get
	coroutine.resume(out)
	check(eared(two) == 1 and waited == 3, ("refused, one by one with a breath between: %d, %d"):format(eared(two), waited))
	batchDown = false
	-- Not answered now: asked again, and marked then; never answered: let be.
	later, catalog[301] = {}, nil
	local three = crowd(300, "34RawBody")
	catalog[303] = nil
	mods.WornMarks.Mark(three)
	check(eared(three) == 0, "not answered")
	catalog[303] = "Bunny Ears"
	local again = later later = {}
	for _, f in ipairs(again) do f() end
	check(eared(three) == 1, "asked again, a while on")
	for _, b in ipairs({ one, two, three }) do b.Parent:Destroy() end

	-- THE HANDS FULL, on the R6 body.
	local function pass(t) for _ = 1, math.floor(t * 60 + 0.5) do clock = clock + 1 / 60 Hands.Update() end end
	local function shown(h)
		return h.Transparency == 0 and h:FindFirstChild("Shine").Transparency == 0.25 and h:FindFirstChild("Glow").Transparency == "its own" and h:FindFirstChild("Light").Enabled == true
	end
	local function hidden(h)
		return h.Transparency == 1 and h:FindFirstChild("Shine").Transparency == 1 and h:FindFirstChild("Glow").Transparency ~= "its own" and h:FindFirstChild("Light").Enabled == false
	end
	pass(1)
	check(shown(six.sword), "nothing in hand: seen")
	local gun = new("Model", "Holding", m)
	pass(1 / 60)
	check(hidden(six.sword) and six.glove.Transparency == 0 and six.hat.Transparency == 0, "a gun in hand: gone at once, and nothing else is")
	mods.LocalHide.WithPart(six.sword:FindFirstChild("Glow"))
	check(hidden(six.sword), "and stays so when the body is shown to its own eyes")
	-- Another gun: not seen in between.
	gun:Destroy()
	pass(0.2)
	check(hidden(six.sword), "a swap does not show it")
	gun = new("Model", "Holding", m)
	pass(0.5)
	gun:Destroy()
	pass(0.5)
	check(shown(six.sword), "hands empty: back, all as it was")
	-- Shown again by the server, or more put on it, while it is away.
	gun = new("Model", "Holding", m)
	pass(0.1)
	six.sword.Transparency = 0.5
	pass(1 / 60)
	check(six.sword.Transparency == 1, "shown again by somebody: gone again")
	local gem = new("Part", "Gem", six.sword, { Transparency = 0 })
	pass(0.6)
	check(gem.Transparency == 1, "what is put on it later too")
	set("avi_hide_handheld", false)
	pass(1 / 60)
	check(six.sword.Transparency == 0.5 and gem.Transparency == 0, "turned off: seen, gun or not")
	set("avi_hide_handheld", true)
	pass(1 / 60)
	check(six.sword.Transparency == 1, "and on")
	-- It was none after all.
	mods.WornMarks.Mark(m)
	check(is(six.sword, HELD), "marked still")
	six.sword.Parent:SetAttribute("HandHeld", false)
	mods.WornMarks.Mark(m)
	check(not is(six.sword, HELD) and six.sword.Transparency == 0.5, "a pack says no: seen, and let be")
	six.sword.Parent:SetAttribute("HandHeld", nil)
	six.sword.Transparency, gem.Transparency = 0, 0
	mods.WornMarks.Mark(m)
	pass(1 / 60)
	check(is(six.sword, HELD) and six.sword.Transparency == 1, "and yes")

	-- AN R15 BODY OVER IT: its own sword goes; the one under it stays gone when the hands empty.
	local wears = description("armed")
	wears.wears = wear
	check(Skins.Wear(m, wears) == true, "dressed in R15")
	local skin = T.M.Of(m)
	local on = {}
	for _, a in ipairs(skin:GetChildren()) do if a:IsA("Accessory") then on[a:GetAttribute("CatalogId") or 0] = a:FindFirstChild("Handle") end end
	check(is(on[21], EARS) and is(on[22], EARS) and not is(on[23], EARS) and is(on[24], HELD) and not is(on[25], HELD) and not is(on[26], HELD), "the same ones on it")
	pass(1 / 60)
	check(hidden(on[24]) and on[26].Transparency == 0, "its sword away")
	gun:Destroy()
	pass(1)
	check(shown(on[24]), "hands empty: its sword back")
	check(six.sword.Transparency == 1, "the one under it not")
	gun = new("Model", "Holding", m)
	pass(0.1)
	check(hidden(on[24]), "and away again")

	-- THE EARS GO, at a run and by themselves; as much as is asked.
	local z = 0
	local function run(seconds, speed)
		local most = 0
		local weld = on[21]:FindFirstChild("AccessoryWeld")
		for _ = 1, math.ceil(seconds * 60) do
			clock, z = clock + 1 / 60, z - speed / 60
			skin:FindFirstChild("Head").CFrame, parts.Head.CFrame = CFrame.new(vec(0, 4.5, z)), CFrame.new(vec(0, 4.5, z))
			Sway.Update(1 / 60)
			local _, a = weld.C1:ToAxisAngle()
			most = math.max(most, math.deg(math.abs(a)))
		end
		return most
	end
	seen.on = true
	run(1, 0)
	check(run(2, 20) > 8, "they lie back at a run")
	local base = on[22]:FindFirstChild("AccessoryWeld").C1
	local _, little = base:ToAxisAngle()
	check(math.deg(math.abs(little)) < 9 and math.deg(math.abs(little)) > 0.5, ("a beanie a little: %.1f"):format(math.deg(math.abs(little))))
	run(1, 0)
	check(run(12, 0) > 3, "a flick, standing still")
	check(six.ears:FindFirstChild("AccessoryWeld").C1.UpVector.Y == 1, "the ones under an R15 body are left alone")
	V.avi_ear_move = 0
	run(0.1, 20)
	check(run(0.5, 20) < 1e-3, "turned off: still")
	V.avi_ear_move = 1
	-- A pack's own say, for ears of its own.
	local own = accessory("DragonEars", skin, skin:FindFirstChild("Head"), "Hat")
	own.Parent:SetAttribute("Sway", 0)
	mods.WornMarks.Mark(skin)
	check(is(own, EARS) and not is(own, mods.Tails.TAG), "ears, not a tail")
	run(1, 20)
	check(own:FindFirstChild("AccessoryWeld").C1.UpVector.Y == 1, "told to keep still, they do")
	m.Parent:Destroy()
	pass(0.1)
	run(0.1, 0)
	check(#warned == said, "nothing wrong said: " .. tostring(warned[said + 1]))
end

--=====================================================================
-- FEET ON THE GROUND THERE IS (avi_footik): FootGround and FootDrop on the engine's body
--=====================================================================
do
	local said, clock = #warned, 900
	os.clock = function() return clock end
	local FootGround, FootDrop = mods.FootGround, mods.FootDrop
	local m = puppet("31RawBody")
	Skins.Wear(m, description("s31"))
	local skin, base = T.M.Of(m), m.PrimaryPart
	for _, d in ipairs(skin:GetDescendants()) do if d:IsA("BasePart") then d.LocalTransparencyModifier = 0 end end
	local slope = math.tan(math.rad(30))
	local up = vec(0, math.cos(math.rad(30)), math.sin(math.rad(30)))
	local function ramp(_, z) return -z * slope, up end
	local floor, at, low, player = slope + 0.02, vec(0, 0, 0), 0, true
	seen.on, seen.far = true, 5
	V.avi_anims, V.avi_footik, state[m] = false, true, "Idle"
	-- As the engine goes about a frame: posed where it was drawn, then put where it is.
	local function run(s)
		for _ = 1, math.ceil(s * 60) do
			clock = clock + 1 / 60
			LookPose.After(1 / 60)
			if player then low = FootGround.Lower(m, floor, at, 1 / 60) end
			base.CFrame = CFrame.new(vec(at.X, (floor or 5) + 3 - low, at.Z))
			base.Position = base.CFrame.Position
		end
	end
	local function soles()
		local out, cf = {}, { HumanoidRootPart = base.CFrame }
		for _, name in ipairs(T.M.PARTS) do local j = jointOf(skin, name) cf[name] = cf[j.Part0.Name] * j.C0 * j.Transform * j.C1:Inverse() end
		for _, side in ipairs({ "Left", "Right" }) do
			local foot = cf[side .. "Foot"] * vec(0, -skin:FindFirstChild(side .. "Foot").Size.Y / 2, 0)
			out[side] = foot.Y - (ground.at and ground.at(foot.X, foot.Z) or 0)
		end
		return out
	end
	base.CFrame = CFrame.new(vec(0, floor + 3, 0)) base.Position = base.CFrame.Position
	ground.at = ramp
	run(1.5)
	local off = soles()
	check(low > 0.5 and low < 1.2, ("on a slope: seen %.2f lower than its box"):format(low))
	check(math.abs(off.Left) < 0.15 and math.abs(off.Right) < 0.15, ("and both feet on it (%.2f, %.2f off)"):format(off.Left, off.Right))
	check(ground.params.RespectCanCollide == true and ground.params.IgnoreWater == true, "asked of what can be stood on")

	-- What a round hits goes with it: the server's own reckoning, from the box alone.
	local where = CFrame.new(vec(0, floor + 3, 0))
	check(math.abs(FootDrop.Of(m, where, floor) - low) < 0.15, ("its hit boxes as low as it is seen (%.2f, seen %.2f)"):format(FootDrop.Of(m, where, floor), low))
	local before = ground.casts
	for _ = 1, 8 do FootDrop.Of(m, where, floor) end
	check(ground.casts == before, "every pellet of a shot: looked under once")
	check(FootDrop.Of(m, where, nil) == 0, "in the air, lying: where it is")
	check(FootDrop.STANDS.Walk and FootDrop.STANDS.CrouchIdle and not FootDrop.STANDS.Prone and not FootDrop.STANDS.Slide and not FootDrop.STANDS.Jump, "those it stands in")

	-- And the server's own code for it, taken out of WeaponServer and NPCServer: what the
	-- player's screen reports, kept, looked up at the time of the shot, and boxed.
	do
		local function read(path)
			local f = assert(io.open(root .. "/src/ServerScriptService/Glacier1/" .. path, "rb"))
			local s = f:read("*a"):gsub("\r", "")
			f:close()
			return s
		end
		local function cut(s, head)
			local from = assert(s:find("\n" .. head, 1, true), head)
			return s:sub(from, assert(s:find("\nend\n", from, true), head) + 4)
		end
		local weapon, npcs = read("WeaponServer.server.luau"), read("NPCServer.server.luau")
		local now, walks = 10, "Idle"
		local env = setmetatable({
			history = { P = {} }, poses = {}, HISTORY_SECONDS = 1, FootDrop = FootDrop, UpsideDown = mods.UpsideDown, Vector3 = Vector3,
			workspace = { GetServerTimeNow = function() return now end },
			puppetOf = function() return m end,
			boxesOfPuppet = function(_, cf) return cf.Position end,
			live = { [m] = {} }, animState = function() return walks end, rootHeight = function() return 3 end,
			API = { OnFeet = mods.Footing.STANDS },
		}, { __index = _G })
		env.Registry = { NPC = env.API }
		local code = cut(weapon, "local function record(") .. cut(weapon, "local function sampleAt(") .. cut(weapon, "local function boxesFor(")
			.. cut(weapon, "local function npcBoxes(") .. cut(npcs, "function API.FloorOf(") .. "\nreturn record, sampleAt, boxesFor, npcBoxes"
		local chunk = assert(loadstring(code))
		setfenv(chunk, env)
		local record, sampleAt, boxesFor, npcBoxes = chunk()
		-- Their box is 5 tall, its middle half a stud under their root: it stands on `floor`.
		local box, tall = vec(0, -0.5, 0), 5
		local function hit(grounded, anim, b)
			env.history.P = {}
			record("P", where, false, grounded, b == nil and box or b or nil, tall, anim)
			local cf, _, _, pose, was = sampleAt("P", now - 0.05)
			return where.Position.Y - boxesFor("P", cf, pose, was).Y
		end
		check(math.abs(hit(true, "Idle") - low) < 0.15 and math.abs(hit(true, "Walk") - low) < 0.15, ("a player's boxes go with what is seen (%.2f, seen %.2f)"):format(hit(true, "Idle"), low))
		check(hit(false, "Idle") == 0 and hit(true, "Slide") == 0 and hit(true, nil) == 0 and hit(true, "Idle", false) == 0, "jumping, sliding, nothing said, in nobody's way: where they are")
		-- Between two moments: the nearer one's.
		env.history.P = {}
		record("P", where, false, true, box, tall, "Idle")
		now = now + 0.1
		record("P", where, false, false, box, tall, "Jump")
		local _, _, g1, _, w1 = sampleAt("P", now - 0.09)
		local _, _, g2, _, w2 = sampleAt("P", now - 0.01)
		check(g1 == true and w1.anim == "Idle" and g2 == false and w2.anim == "Jump", "as they were at the time of the shot")
		check(math.abs(where.Position.Y - npcBoxes(m, where).Y - low) < 0.15, "an NPC's the same")
		walks = "Jump"
		check(npcBoxes(m, where).Y == where.Position.Y, "one in the air: where it is")
		env.live[m] = nil
		check(npcBoxes(m, where).Y == where.Position.Y, "one it does not know: where it is")
		env.Registry.NPC = nil
		check(npcBoxes(m, where).Y == where.Position.Y, "no NPCs at all: where it is")
	end

	-- Standing still, the ground is not asked after every frame.
	before = ground.casts
	run(1)
	check(ground.casts - before <= 24, ("a second still: %d looks"):format(ground.casts - before))

	-- An unseen ramp over stairs: it stands on what is seen.
	ground.unseen = function(_, z) return -z * slope + 0.4 end
	run(1.5)
	off = soles()
	check(math.abs(off.Left) < 0.15 and math.abs(off.Right) < 0.15, "an unseen part over it is looked through")
	ground.unseen = nil

	-- Far off: the body as low, the feet left alone. Off the screen, and back.
	seen.far = 200
	run(1)
	check(low > 0.5, "far off, still where its hit boxes are")
	seen.on = false
	run(1)
	check(low == 0, "off the screen: let go of")
	seen.on, seen.far = true, 5
	run(1.5)
	check(low > 0.5, "seen again: on the ground again")

	-- In the air, lying down, turned off, in a car: as if there were none of this.
	for _, pose in ipairs({ "Jump", "Prone", "Slide", "Swim" }) do
		state[m] = pose
		run(1)
		check(low == 0, pose .. ": where it is")
		state[m] = "Idle"
		run(1)
		check(low > 0.5, pose .. ", then on its feet again")
	end
	floor = nil
	run(1)
	check(low == 0, "no box to stand with: where it is")
	floor = slope + 0.02
	run(1)
	V.avi_footik = false
	run(1)
	check(low == 0 and FootDrop.Of(m, CFrame.new(vec(0.5, floor + 3, 0)), floor) == 0, "avi_footik 0: neither seen lower nor hit lower")
	V.avi_footik = true
	run(1)
	player = false
	run(0.5)
	check(T.M.Of(m) == skin and #warned == said, "nobody saying where it is (a car): let go of, nothing wrong said: " .. tostring(warned[said + 1]))
	player = true

	-- An R6 body has none: neither.
	local plain = puppet("32RawBody")
	check(FootGround.Lower(plain, floor, at, 1 / 60) == 0 and FootDrop.Of(plain, where, floor) == 0, "an R6 body is left as it was")

	-- Level ground: every joint the same with it and without.
	ground.at, floor = function() return 0 end, 0.02
	V.avi_footik = true
	run(3)
	local with = {}
	for _, name in ipairs(T.M.PARTS) do with[name] = jointOf(skin, name).Transform end
	check(low == 0, "level: not lowered")
	V.avi_footik = false
	run(1)
	local worst = 0
	for _, name in ipairs(T.M.PARTS) do
		local a, b = with[name], jointOf(skin, name).Transform
		worst = math.max(worst, (a.Position - b.Position).Magnitude, (a.UpVector - b.UpVector).Magnitude, (a.RightVector - b.RightVector).Magnitude)
	end
	check(worst < 1e-6, ("level: every joint as without it (%g)"):format(worst))
	V.avi_footik = true
	ground.at = nil
	run(0.5)
	check(low == 0 and #warned == said, "no ground found at all: as it was")
	m.Parent:Destroy()
	plain.Parent:Destroy()
end

print(("r15 body: %d checks, %d failed"):format(n, bad))
if bad > 0 then os.exit(1) end
