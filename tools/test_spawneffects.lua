-- tools/test_spawneffects.lua: a Roblox Plus player's spawn effect (roblox_spawneffects),
-- outside Roblox on stand-ins: the server's part (Glacier1/SpawnEffects, the real one)
-- and the player's (Player/SpawnGuard, the real one). Who gets one, what is hidden and what
-- is left, that it goes with the body and is gone after, a spawn with no ForceField, and
-- that it turns itself off if Roblox takes the engine's scripts. Run by
-- tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_spawneffects.lua <repo root>

local root = arg[1] or "."
local bad, n = 0, 0
local function check(ok, what) n = n + 1 if not ok then bad = bad + 1 print("FAIL: " .. what) end end
table.find = table.find or function(t, x) for i, v in ipairs(t) do if v == x then return i end end end
Enum = setmetatable({}, { __index = function(t, k)
	local e = setmetatable({}, { __index = function(_, v) return k .. "." .. v end })
	rawset(t, k, e)
	return e
end })

local function signal()
	local s = { fns = {} }
	function s:Connect(f)
		local c = { on = true }
		function c:Disconnect() c.on = false end
		table.insert(s.fns, { f, c })
		return c
	end
	function s:Fire(...) for _, e in ipairs({ unpack(s.fns) }) do if e[2].on then e[1](...) end end end
	function s:Live() local k = 0 for _, e in ipairs(s.fns) do if e[2].on then k = k + 1 end end return k end
	return s
end
local IS = {
	Part = { BasePart = 1 }, MeshPart = { BasePart = 1 }, SpawnLocation = { BasePart = 1 },
	Script = { LuaSourceContainer = 1 }, LocalScript = { LuaSourceContainer = 1 }, Texture = { Decal = 1 },
}
local M, meta = {}, {}
workspace = nil
local function each(o, f) f(o) for _, k in ipairs({ unpack(o.kids) }) do each(k, f) end end
local function new(class, name, parent, props)
	local o = setmetatable({ p = { ClassName = class, Name = name or class }, kids = {}, attrs = {}, sig = {} }, meta)
	for k, v in pairs(props or {}) do o.p[k] = v end
	if parent then o.Parent = parent end
	return o
end
meta.__index = function(o, k)
	if M[k] then return M[k] end
	if k == "DescendantAdded" or k == "AncestryChanged" or k == "CharacterAdded" or k == "CharacterRemoving" or k == "PlayerRemoving" then
		if not o.sig[k] then o.sig[k] = signal() end
		return o.sig[k]
	end
	return o.p[k]
end
meta.__newindex = function(o, k, v)
	if k ~= "Parent" then
		local was = o.p[k]
		o.p[k] = v
		if was ~= v and o.sig["$" .. k] then o.sig["$" .. k]:Fire() end
		return
	end
	assert(not (v and o.gone), "a destroyed " .. o.p.Name .. " put somewhere")
	if o.p.Parent then table.remove(o.p.Parent.kids, table.find(o.p.Parent.kids, o)) end
	o.p.Parent = v
	if v then table.insert(v.kids, o) end
	each(o, function(d) if d.sig.AncestryChanged then d.sig.AncestryChanged:Fire() end end)
	local a = v
	while a do
		if a.sig.DescendantAdded then each(o, function(d) a.sig.DescendantAdded:Fire(d) end) end
		a = a.p.Parent
	end
end
function M:IsA(c) return self.p.ClassName == c or (IS[self.p.ClassName] or {})[c] ~= nil end
function M:GetDescendants() local t = {} for _, k in ipairs(self.kids) do each(k, function(d) t[#t + 1] = d end) end return t end
function M:FindFirstChild(name) for _, k in ipairs(self.kids) do if k.p.Name == name then return k end end end
function M:FindFirstAncestorOfClass(c) local a = self.p.Parent while a do if a.p.ClassName == c then return a end a = a.p.Parent end end
function M:IsDescendantOf(x) local a = self.p.Parent while a do if a == x then return true end a = a.p.Parent end return false end
function M:GetAttribute(k) return self.attrs[k] end
function M:SetAttribute(k, v) self.attrs[k] = v end
function M:Destroy() if self.gone then return end self.Parent = nil each(self, function(d) rawset(d, "gone", true) end) end
function M:PivotTo(cf) self.p.pivot = cf end
function M:GetPropertyChangedSignal(k) k = "$" .. k if not self.sig[k] then self.sig[k] = signal() end return self.sig[k] end
Instance = { new = function(class) return new(class) end }
Vector3 = { new = function(x, y, z) return { x, y, z } end }
local cfm = {}
cfm.__mul = function(a, b) return setmetatable({ a[1] + b[1], a[2] + b[2], a[3] + b[3] }, cfm) end
CFrame = { new = function(x, y, z) return setmetatable({ x or 0, y or 0, z or 0 }, cfm) end }

--=====================================================================
-- A PLACE, AND WHAT ROBLOX DOES IN IT
--=====================================================================
workspace = new("Workspace")
workspace.CurrentCamera = new("Camera")
local Players = new("Players")
local StarterGui = new("StarterGui", nil, nil, { ResetPlayerGuiOnSpawn = true })
local GuiService = new("GuiService", nil, nil, { TouchControlsEnabled = true })
local V = { roblox_spawneffects = false }
local store = new("ReplicatedStorage")
local ConfigM = { Values = V }
local requires = {}
function M:WaitForChild(name) return self:FindFirstChild(name) end
local mods = new("Folder", "GlacierModules", store)
requires[new("ModuleScript", "Config", mods)] = ConfigM
game = { GetService = function(_, s)
	return ({ Players = Players, ReplicatedStorage = store, StarterGui = StarterGui, GuiService = GuiService })[s]
end }
require = function(m) return assert(requires[m], "required " .. tostring(m and m.Name)) end
local warned = {}
warn = function(x) table.insert(warned, x) end
local later, deferred = {}, {}
task = {
	delay = function(t, f) table.insert(later, { t, f }) end,
	defer = function(f) table.insert(deferred, f) end,
}
local function pass(seconds)
	for i = #later, 1, -1 do later[i][1] = later[i][1] - seconds end
	local due = {}
	for i = #later, 1, -1 do if later[i][1] <= 0 then table.insert(due, 1, table.remove(later, i)) end end
	for _, l in ipairs(due) do l[2]() end
end

local takes, atLoad, loads = false, nil, 0
local function player(name, plus)
	local p = new("Player", name, Players, { HasRobloxSubscription = plus })
	local gui = new("PlayerGui", "PlayerGui", p)
	new("LocalScript", "Player", gui)
	rawset(p, "LoadCharacterAsync", nil)
	return p
end
function M:LoadCharacterAsync()
	loads = loads + 1
	local spot = self.RespawnLocation
	local ch = new("Model", self.Name)
	new("Humanoid", "Humanoid", ch, { EvaluateStateMachine = true })
	local hrp = new("Part", "HumanoidRootPart", ch, { Transparency = 1, CanCollide = true })
	local head = new("Part", "Head", ch, { Transparency = 0, CanCollide = true })
	new("Decal", "face", head, { Transparency = 0 })
	new("MeshPart", "LeftHand", ch, { Transparency = 0, CanCollide = true })
	new("LocalScript", "Animate", ch)
	self.p.Character = ch
	if StarterGui.ResetPlayerGuiOnSpawn or takes then
		self:FindFirstChild("PlayerGui"):FindFirstChild("Player"):Destroy()
	end
	self.CharacterAdded:Fire(ch)
	if atLoad then atLoad() end
	-- what comes with the look of it, after CharacterAdded
	local hat = new("Accessory", "Hat", ch)
	new("Part", "Handle", hat, { Transparency = 0, CanCollide = true })
	local ring = new("Part", "Ring", ch, { Transparency = 0.2, CanCollide = true })
	ring:SetAttribute("RBX_spawnEffect", true)
	new("ParticleEmitter", "Sparks", ring, { Enabled = true })
	local plain = new("MeshPart", "Halo", ch, { Transparency = 0.3 })
	new("ParticleEmitter", "Glow", hrp, { Enabled = true })
	if not spot or spot.Duration ~= 0 then new("ForceField", "ForceField", ch) end
	ch.Parent = workspace
	return ch
end

local bodies = 0
local function body(at)
	bodies = bodies + 1
	local b = new("Part", bodies .. "RawBody", workspace)
	local pup = new("Model", "Puppet", b)
	new("Part", "HumanoidRootPart", pup, { CFrame = CFrame.new(at, 10, 0), Anchored = true })
	return b, pup:FindFirstChild("HumanoidRootPart")
end

local SE = assert(loadfile(root .. "/src/ServerScriptService/Glacier1/SpawnEffects.luau"))()
check(StarterGui.ResetPlayerGuiOnSpawn == false, "the PlayerGui is kept from the start, before any effect")

--=====================================================================
-- WHO
--=====================================================================
local plus, free = player("Plus", true), player("Free", false)
local b, r = body(5)
check(SE.Play(plus, b) == false and loads == 0, "off by itself: nothing is loaded")
V.roblox_spawneffects = true
check(SE.Play(free, b) == false and loads == 0, "nobody without Plus is given a character")
local old = player("Old", nil)
check(SE.Play(old, b) == false and loads == 0, "nor where Roblox does not say")
check(SE.Play(plus, nil) == false and loads == 0, "no body, no effect")

--=====================================================================
-- ONE, FROM END TO END
--=====================================================================
local seenEarly
atLoad = function()
	seenEarly = false
	for _, d in ipairs(plus.Character:GetDescendants()) do
		if d:IsA("BasePart") and d.Transparency ~= 1 then seenEarly = true end
	end
end
check(SE.Play(plus, b) == true and loads == 1, "a Plus player's plays")
check(seenEarly == false, "the character is hidden before it is in the world")
atLoad = nil
local ch = plus.Character
check(ch and ch.Name == SE.NAME, "the character is there")
check(ch:FindFirstChild("Head").Transparency == 1 and ch:FindFirstChild("LeftHand").Transparency == 1, "its limbs are not seen")
check(ch:FindFirstChild("Head"):FindFirstChild("face").Transparency == 1, "nor its face")
check(ch:FindFirstChild("Hat"):FindFirstChild("Handle").Transparency == 1, "nor its hat, which came later")
check(ch:FindFirstChild("Ring").Transparency == 0.2, "the effect's own part is left as it came")
check(ch:FindFirstChild("Ring"):FindFirstChild("Sparks").Enabled == true, "and its sparks")
check(ch:FindFirstChild("Halo").Transparency == 0.3, "a part that is no limb and has no mark is left too")
check(ch:FindFirstChild("HumanoidRootPart"):FindFirstChild("Glow").Enabled == true, "and sparks on a limb")
check(ch:FindFirstChild("ForceField") == nil, "no ForceField, which would stop the effect")
check(ch:FindFirstChild("Animate") == nil, "Roblox's walking script is out of it")
check(ch:FindFirstChild("Humanoid").EvaluateStateMachine == false, "its humanoid does nothing")
local touches = {}
for _, d in ipairs(ch:GetDescendants()) do
	if d:IsA("BasePart") and (d.CanCollide ~= false or d.CanQuery ~= false or d.CanTouch ~= false or d.Anchored ~= false) then
		table.insert(touches, d.Name)
	end
end
check(#touches == 1 and touches[1] == "Ring", "nothing of it can be touched, shot or stood on (" .. table.concat(touches, " ") .. ")")
check(ch:FindFirstChild("Ring").CanCollide == false and ch:FindFirstChild("Ring").CanQuery == false, "the effect's part neither")
local weld = ch:FindFirstChild("HumanoidRootPart"):FindFirstChild("SpawnEffectWeld")
check(weld and weld.Part0 == r and weld.Part1 == ch:FindFirstChild("HumanoidRootPart"), "it hangs on the body's root")
check(ch.pivot and ch.pivot[1] == 5 and ch.pivot[2] == 10, "where the body is")
check(plus.RespawnLocation == nil, "their spawn is as it was")
check(workspace:FindFirstChild("GlacierSpawnEffectSpot").Duration == 0, "on a spawn of its own")
check(SE.Play(plus, b) == false and loads == 1, "not two at once")
pass(SE.SECONDS - 1)
check(plus.Character == ch and not ch.gone, "still there just before its time")
pass(1)
check(ch.gone and plus.Character == nil, "gone after its time, and nobody has a character")
check(workspace:FindFirstChild("GlacierSpawnEffectSpot") == nil, "and its spawn with it")
check(plus:FindFirstChild("PlayerGui"):FindFirstChild("Player") ~= nil, "the engine's scripts are still there")
check(plus.CharacterAdded:Live() == 0, "nothing is left listening")

-- the body goes first
check(SE.Play(plus, b) == true, "again, as they come back")
ch = plus.Character
b:Destroy()
check(ch.gone and plus.Character == nil, "it goes with the body")
local b2 = body(9)
check(SE.Play(plus, b2) == true, "and the next body has its own")
local second = plus.Character
pass(SE.SECONDS)
check(second.gone, "gone after its time too")

-- the body goes while Roblox is still building
local b3 = body(12)
atLoad = function() b3:Destroy() end
check(SE.Play(plus, b3) == false, "dead before it came: no effect")
atLoad = nil
check(plus.Character == nil and workspace:FindFirstChild(SE.NAME) == nil, "and no character left standing")

-- Roblox says no
local good = M.LoadCharacterAsync
M.LoadCharacterAsync = function() error("Roblox is down") end
local b4 = body(1)
check(SE.Play(plus, b4) == false and #warned == 1, "a load that fails is said, and is no more than that")
check(workspace:FindFirstChild("GlacierSpawnEffectSpot") == nil, "and leaves nothing")
M.LoadCharacterAsync = good
check(SE.Play(plus, b4) == true, "the next one is tried")
pass(SE.SECONDS)

-- they leave in the middle of it
check(SE.Play(plus, b4) == true, "one more")
ch = plus.Character
Players.PlayerRemoving:Fire(plus)
plus.Parent = nil
pass(SE.SECONDS)
check(ch.gone, "somebody who left leaves no character")

--=====================================================================
-- THE PLAYER'S SIDE
--=====================================================================
local me = player("Me", true)
Players.LocalPlayer = me
local offs = 0
local scripts = new("PlayerScripts", "PlayerScripts", me)
requires[new("ModuleScript", "PlayerModule", scripts)] = { GetControls = function() return { Disable = function() offs = offs + 1 end } end }
local Guard = assert(loadfile(root .. "/src/ServerScriptService/Glacier1/Player/SpawnGuard.luau"))()
local cam = workspace.CurrentCamera
Guard.Start()
cam.CameraType = Enum.CameraType.Scriptable
local bme = body(3)
check(SE.Play(me, bme) == true, "mine plays")
for _, f in ipairs(deferred) do f() end
check(offs == 2, "Roblox's controls are off again, before and after its own answer")
check(GuiService.TouchControlsEnabled == false, "and its thumbstick")
cam.CameraType = Enum.CameraType.Custom
check(cam.CameraType == Enum.CameraType.Scriptable, "the camera stays the engine's")
local hrp = me.Character:FindFirstChild("HumanoidRootPart")
local step = new("Sound", "Running", nil, { Volume = 0.65 })
step.Parent = hrp
local boom = new("Sound", "Whoosh", nil, { Volume = 0.8 })
boom.Parent = hrp
check(step.Volume == 0 and boom.Volume == 0.8, "no footsteps from it; the effect's own sound is heard")
me.CharacterRemoving:Fire(me.Character)
pass(SE.SECONDS)
pass(1)
cam.CameraType = Enum.CameraType.Custom
check(cam.CameraType == Enum.CameraType.Custom, "not held once it has gone")

--=====================================================================
-- ROBLOX TAKES THE SCRIPTS ALL THE SAME
--=====================================================================
takes, warned = true, {}
local b5 = body(2)
check(SE.Play(me, b5) == true and SE.Broken() and #warned == 1, "the scripts went: said once")
pass(SE.SECONDS)
local before = loads
check(SE.Play(me, b5) == false and loads == before, "and never again on this server")

print(("spawn effects: %d checks, %d failed"):format(n, bad))
