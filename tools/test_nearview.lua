-- tools/test_nearview.lua: arms and body parts right at the camera (GlacierModules/NearView
-- and Player/ArmsClear, the real ones), outside Roblox: a viewmodel's arm swung past the
-- eye is moved off and seen through, one where arms belong is left alone, a gun is never
-- moved, and it all comes back. Run by tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_nearview.lua <repo root> [show]

local root = arg[1] or "."
local show = arg[2] == "show"
local bad, n = 0, 0
local function check(ok, what) n = n + 1 if not ok then bad = bad + 1 print("FAIL: " .. what) end end
arg = { [1] = root, [2] = "dump" }
local T = assert(loadfile(root .. "/tools/test_r15skin.lua"))(root, "dump")
local vec, rot, X, Y, Z = T.vec, T.rot, T.X, T.Y, T.Z
local MODULES = root .. "/src/ReplicatedStorage/GlacierModules/"
local M = assert(loadfile(MODULES .. "NearView.luau"))()

-- What the stand-in CFrame lacks.
local C = getmetatable(CFrame.new())
local own = C.__index
local more = {
	GetComponents = function(c)
		local p, r, u, b = c.Position, c.RightVector, c.UpVector, c.LookVector * -1
		return p.X, p.Y, p.Z, r.X, u.X, b.X, r.Y, u.Y, b.Y, r.Z, u.Z, b.Z
	end,
	ToObjectSpace = function(c, o) return c:Inverse() * o end,
	VectorToWorldSpace = function(c, v) return c.Rotation * v end,
}
C.__index = function(c, k) return more[k] or own(c, k) end
Vector3.new = Vector3.new or vec
math.clamp = math.clamp or function(x, a, b) return math.max(a, math.min(b, x)) end

--=====================================================================
-- THE SUMS
--=====================================================================
local tall = math.tan(math.rad(35))
local wide = tall * 16 / 9
local function box(x, y, z, hx, hy, hz) return { x, y, z, 1, 0, 0, 0, 1, 0, 0, 0, 1, hx, hy, hz } end
local function look(...) local b = { ... } return M.Look(b, #b, wide, tall) end
local taken, near = look(box(0, 0, -1, 2, 2, 0.5))
check(taken > 0.98 and math.abs(near - 0.5) < 0.03, ("a wall at half a stud: %.2f, %.2f"):format(taken, near))
taken, near = look(box(0, 0, 1, 2, 2, 0.5))
check(taken == 0 and near == math.huge, "behind the eye is nothing")
taken = look(box(0, 0, -4, 2, 2, 0.5))
check(taken == 0, "nor is what is far off")
taken = look(box(0, -1.4, -0.6, 0.5, 0.5, 0.5))
check(taken == 0, "nor what is under the screen")
taken, near = look(box(0, 0, 0, 1, 1, 1))
check(taken == 1 and near == 0, "the eye inside it")
check(look(box(-3, 0, -1, 2, 2, 0.5)) < look(box(-2, 0, -1, 2, 2, 0.5)), "more of it, more taken")
check(select(1, look()) == 0, "nothing at all")
-- As it goes past, no jump; and the two together are no more than the screen.
local was
for x = -4, 4, 0.02 do
	local now = look(box(x, 0, -0.8, 0.5, 2, 0.3), box(x, 0, -0.9, 0.5, 2, 0.3))
	check(now >= 0 and now <= 1 and (not was or math.abs(now - was) < 0.2), "smooth across the screen")
	was = now
end
check(M.See(0, math.huge) == 0 and M.See(0.1, 0.6) == 0, "an arm where it belongs is solid")
check(M.See(1, 0.5) == M.MOST and M.See(0.02, 0.05) == M.MOST, "one that fills the screen, or touches the eye, is not")
check(M.Shove(0.05) == 0 and M.Shove(0.9) == 1, "moved only when it takes some")
check(M.Part(1.5, 4) == 1 and M.Part(4.1, 4) == 0 and M.Part(2.8, 4) > 0.3 and M.Part(2.8, 4) < 0.7, "from outside: gone right at it, whole four studs away")
for _, from in ipairs({ 0.4, 1, 2.5 }) do
	check(M.See(0, from + 0.01, from) == 0 and M.See(0, from * 0.39, from) == M.MOST, "fades from the distance it is told, gone at two fifths")
	local last = M.MOST
	for d = 0, from + 0.2, 0.05 do local s = M.See(0, d, from) check(s <= last + 1e-9, "never the other way") last = s end
end
check(M.See(0, 0, 0) == 0 and M.Part(0, 0) == 0 and M.See(1, 0, 0) == M.MOST, "0: not by how near, only by how much it takes")
taken, near = M.Look({ box(0, 0, -3, 0.5, 0.5, 0.5) }, 1, wide, tall, 3)
check(taken == 0 and math.abs(near - 2.5) < 0.1, ("looked for as far off as it is asked: %.2f"):format(near))
-- The same at any frame rate.
for _, to in ipairs({ 0, 1 }) do
	local a, b = 1 - to, 1 - to
	for _ = 1, 6 do a = M.Ease(a, to, 1 / 30) end
	for _ = 1, 48 do b = M.Ease(b, to, 1 / 240) end
	check(math.abs(a - b) < 0.01, "eased the same at 30 and 240")
end

--=====================================================================
-- THE VIEWMODEL, SWUNG
--=====================================================================
local V = { avi_nearview = true, vm_armclear = 0.8, avi_fadeoutdist = 1, avi_fadeoutdist_third = 4 }
local mods = { Config = V, NearView = M, WallPush = assert(loadfile(MODULES .. "WallPush.luau"))() }
local cam = { FieldOfView = 70, ViewportSize = { X = 1600, Y = 900 }, CFrame = CFrame.new(vec(10, 5, -3)) * rot(Y, 40) * rot(X, -10) }
workspace = { CurrentCamera = cam }
local modules = { WaitForChild = function(_, k) return k end }
game = { GetService = function() return { WaitForChild = function() return modules end } end }
local A = setfenv(assert(loadfile(root .. "/src/ServerScriptService/Glacier1/Player/ArmsClear.luau")),
	setmetatable({ require = function(k) return assert(mods[k], k) end }, { __index = _G }))()

local function part(name)
	return { Name = name, Size = vec(1, 2, 1), CFrame = CFrame.new(), Transparency = 0, LocalTransparencyModifier = 0,
		IsA = function(_, c) return c == "BasePart" end, GetDescendants = function(p) return p.kids or {} end }
end
local camo = { LocalTransparencyModifier = 0, IsA = function(_, c) return c == "Decal" end }
local vm = { pivot = CFrame.new(), arms = { ["Left Arm"] = part("Left Arm"), ["Right Arm"] = part("Right Arm") } }
vm.arms["Right Arm"].kids = { camo }
function vm:FindFirstChild(k) return self.arms[k] end
function vm:GetPivot() return self.pivot end
-- Its arms turned about the shoulders, hung on where it stands.
local function pose(right, left, across)
	for side, turn in pairs({ [1] = right, [-1] = left }) do
		local arm = vm.arms[side == 1 and "Right Arm" or "Left Arm"]
		arm.CFrame = vm.pivot * CFrame.new(vec(side, 0.5, 0)) * rot(Y, side == 1 and across or 0) * rot(X, turn) * CFrame.new(vec(side * 0.5, -0.5, 0))
	end
end
local HELD = CFrame.new(vec(-0.8, -1.5, 0.25))       -- where the settings put it
local function frame(stats, right, left, across, dt, aimed)
	pose(right, left, across or 0)
	local want = cam.CFrame * HELD
	local got = A.Place(vm, want, stats, aimed or 0, dt or 1 / 60)
	vm.pivot = got
	pose(right, left, across or 0)
	A.Show(vm, false)
	return -cam.CFrame:VectorToObjectSpace(got.Position - want.Position).Z, vm.arms["Right Arm"].LocalTransparencyModifier
end
local function takes()
	local list = {}
	for _, arm in pairs(vm.arms) do
		local x, y, z, a, b, c, d, e, f, g, h, i = cam.CFrame:ToObjectSpace(arm.CFrame):GetComponents()
		table.insert(list, { x, y, z, a, d, g, b, e, h, c, f, i, 0.5, 1, 0.5 })
	end
	return M.Look(list, 2, wide, tall)
end
local pick, gun = { slot = "melee", range = 7 }, { slot = "primary", range = 500 }

-- Arms where they belong, held out low in front: left where they are.
for _ = 1, 60 do frame(pick, 70, 60) end
local off, see = frame(pick, 70, 60)
if show then print("held", off, see, takes()) end
check(off < 0.12 and see == 0, ("held in front: %.2f off, %.2f through"):format(off, see))
-- Swung up past the eye: every angle of it, held there.
local worst = 0
for up = 80, 200, 5 do
	for across = 0, 40, 10 do
		for _ = 1, 40 do frame(pick, up, 40, across) end
		off, see = frame(pick, up, 40, across)
		local now, close = takes()
		local seen = now * (1 - see)
		if show and across % 20 == 0 then print(up, across, ("off %.2f through %.2f takes %.2f near %.2f seen %.2f"):format(off, see, now, close, seen)) end
		worst = math.max(worst, seen)
		check(off <= 0.81, "never further than the setting")
		check(close > 0.12 or see > 0.8, ("%d/%d: at the eye it is see-through"):format(up, across))
	end
end
check(worst < 0.36, ("at most this much of the view is a sleeve: %.2f"):format(worst))
-- Quickly enough for a real swing (a quarter of a second up and over).
for _ = 1, 60 do frame(pick, 70, 60) end
local most = 0
for i = 0, 15 do
	local _, through = frame(pick, 70 + 110 * i / 15, 60, 25)
	most = math.max(most, takes() * (1 - through))
end
check(most < 0.45, ("and during a swing: %.2f"):format(most))
check(camo.LocalTransparencyModifier == vm.arms["Right Arm"].LocalTransparencyModifier, "a sleeve's pictures go with it")
for _ = 1, 120 do frame(pick, 70, 60) end
off, see = frame(pick, 70, 60)
check(off < 0.12 and see == 0 and camo.LocalTransparencyModifier == 0, "and all of it comes back")
-- It settles: no going in and out.
for _ = 1, 60 do frame(pick, 130, 60, 20) end
local a = frame(pick, 130, 60, 20)
local b = frame(pick, 130, 60, 20)
check(math.abs(a - b) < 1e-3, "it stays where it is put")
-- A gun is never moved, only its arms seen through; not at all while aimed.
for _ = 1, 120 do frame(gun, 130, 60, 20) end
off, see = frame(gun, 130, 60, 20)
check(math.abs(off) < 1e-3, "a gun stays where it is aimed from")
if show then print("gun", off, see, takes()) end
for _ = 1, 120 do frame(gun, 130, 60, 20, nil, 1) end
off, see = frame(gun, 130, 60, 20, nil, 1)
check(math.abs(off) < 1e-6 and see == 0, "down the sights nothing is done")
-- Off by the setting: moved away all the same, but nothing seen through.
V.avi_nearview = false
for _ = 1, 120 do frame(pick, 130, 60, 20) end
off, see = frame(pick, 130, 60, 20)
check(math.abs(off - a) < 1e-3 and see == 0, "with see-through off the swing still keeps out of your eyes, solid")
V.avi_nearview, V.vm_armclear = true, 0
for _ = 1, 60 do off = frame(pick, 130, 60, 20) end
check(math.abs(off) < 1e-6, "not moved at 0")
V.vm_armclear = 0.8
-- Hidden by something else (a scope, a shield): not touched; and right again after.
for _ = 1, 60 do frame(pick, 130, 60, 20) end
vm.arms["Right Arm"].LocalTransparencyModifier = 1
A.Show(vm, true)
check(vm.arms["Right Arm"].LocalTransparencyModifier == 1, "a scope's hiding is left alone")
vm.arms["Right Arm"].LocalTransparencyModifier = 0
A.Show(vm, false)
check(vm.arms["Right Arm"].LocalTransparencyModifier > 0 or vm.arms["Right Arm"].LocalTransparencyModifier == see, "and it is taken up again")

--=====================================================================
-- YOUR OWN BODY'S
--=====================================================================
local mine = part("LeftUpperArm")
mine.CFrame = cam.CFrame * CFrame.new(vec(-1.2, -1.4, 0.2))
check(A.Body({ mine }, 1) == 0, "an arm at your side is solid")
mine.CFrame = cam.CFrame * CFrame.new(vec(-0.2, 0, -0.8))
check(A.Body({ mine }, 1) > 0.7, "one across your eyes is not")
check(A.Body({}, 5) == 0, "none shown")
-- From how far off is a setting; one of its own for the camera outside you.
mine.CFrame = cam.CFrame * CFrame.new(vec(-0.75, -1.1, -1.35))
check(A.Body({ mine }, 5) == 0, "one as near as a run brings it is solid")
V.avi_fadeoutdist = 2
check(A.Body({ mine }, 5) > 0.5, "further off by the setting")
V.avi_fadeoutdist = 1
check(A.Body({}, 5) == 0, "")
mine.CFrame = cam.CFrame * CFrame.new(vec(-0.95, -0.9, -1))
local some = A.Body({ mine }, 5)
V.avi_fadeoutdist = 0.4
local before = A.Body({ mine }, 5)
V.avi_fadeoutdist = 1
check(some > 0.2 and before < 0.05, ("sooner than it was: %.2f, was %.2f"):format(some, before))
A.Body({}, 5)
check(A.Part(mine, cam.CFrame.Position + vec(0, 0, 0)) == 1, "")
check(A.Part(mine, cam.CFrame.Position) == 1 and A.Part(mine, cam.CFrame.Position + vec(0, 9, 0)) == 0, "from outside, by how near it is")

--=====================================================================
-- THE WHOLE BODY, IN PLAYER/CHARACTER (the real one)
--=====================================================================
do
	local function signal() return { Connect = function() return { Disconnect = function() end } end } end
	local all = {}
	local function thing(class, name, parent, at, size)
		local o = { ClassName = class, Name = name, Parent = parent, attrs = {}, CFrame = at and CFrame.new(at), Size = size, Transparency = 0, LocalTransparencyModifier = 0 }
		o.Position = at
		function o:IsA(c) return c == class or (c == "BasePart" and class == "Part") end
		function o:GetAttribute(k) return self.attrs[k] end
		function o:FindFirstAncestorOfClass(c) local a = self.Parent while a do if a.ClassName == c then return a end a = a.Parent end end
		function o:FindFirstChild(k) for _, d in ipairs(all) do if d.Parent == self and d.Name == k then return d end end end
		function o:GetDescendants() return all end
		function o:GetChildren() local out = {} for _, d in ipairs(all) do if d.Parent == self then table.insert(out, d) end end return out end
		o.DescendantAdded, o.DescendantRemoving = signal(), signal()
		if parent then table.insert(all, o) end
		return o
	end
	table.clear = table.clear or function(t) for k in pairs(t) do t[k] = nil end end
	local eye = cam.CFrame.Position
	local puppet = thing("Model", "Puppet")
	local base = thing("Part", "HumanoidRootPart", puppet, eye + vec(0, -1.5, 0), vec(2, 2, 1))
	puppet.PrimaryPart = base
	local head = thing("Part", "Head", puppet, eye, vec(1, 1, 1))
	local face = thing("Decal", "face", head)
	local chest = thing("Part", "UpperTorso", puppet, eye + vec(0, -1.5, 0), vec(2, 1.6, 1))
	local arm = thing("Part", "RightLowerArm", puppet, eye + vec(1.5, -2, 0), vec(1, 1, 1))
	local sleeve = thing("Decal", "Camo", arm)
	local hat = thing("Accessory", "Hat", puppet)
	local brim = thing("Part", "Handle", hat, eye + vec(0, 0.8, 0), vec(1.4, 0.4, 1.4))
	-- A sword in the hand, a bracelet, a boot: each welded to its limb, as Roblox does.
	local leg = thing("Part", "RightFoot", puppet, eye + vec(0.5, -4.5, 0), vec(1, 0.4, 1))
	local function wear(name, limb, at, size)
		local acc = thing("Accessory", name, puppet)
		local handle = thing("Part", "Handle", acc, at, size)
		local weld = thing("Weld", "AccessoryWeld", handle)
		weld.Part0, weld.Part1, weld.C0, weld.C1 = handle, limb, CFrame.new(), CFrame.new()
		local isa = weld.IsA
		weld.IsA = function(w, c) return c == "JointInstance" or isa(w, c) end
		return handle
	end
	local sword, band, boot = wear("Sword", arm, eye + vec(1.5, -2.4, 1), vec(0.2, 0.2, 3)), wear("Bracelet", arm, eye + vec(1.5, -2.2, 0), vec(1.1, 0.2, 1.1)), wear("Boot", leg, eye + vec(0.5, -4.5, 0), vec(1, 1, 1))
	local gem = thing("Decal", "Gem", sword)
	local State = { playerPuppet = puppet, isThirdPerson = false, selfFade = 0 }
	local config = { avi_firstperson = 3, cl_showViewmodelMode = 0, avi_nearview = true, avi_fadeoutdist_third = 4 }
	local here = { State = State, LocalHide = { IsEffect = function() return false end, WithPart = function() end },
		Knife = { HidesArms = function() return false end }, CardHand = { Out = function() return false end }, ArmsClear = A, Config = config, Inventory = {}, R15Skin = T.M }
	local services = { WaitForChild = function(_, k) return { WaitForChild = function(_, j) return j end } end }
	local env = setmetatable({
		require = function(k) return assert(here[k], k) end, script = { Parent = setmetatable({}, { __index = function(_, k) return k end }) },
		game = { GetService = function() return services end, ReplicatedStorage = services, Players = { LocalPlayer = { UserId = 7 } } },
	}, { __index = _G })
	V.avi_nearview = true
	local Character = setfenv(assert(loadfile(root .. "/src/ServerScriptService/Glacier1/Player/Character.luau")), env)()
	local clock = 0
	env.os = { clock = function() clock = clock + 1 / 60 return clock end }
	local function run(k) for _ = 1, k or 60 do Character.UpdateVisibility() end end
	local function of(p) return p.LocalTransparencyModifier end
	run()
	check(of(head) == 1 and of(face) == 1 and of(chest) == 1 and of(brim) == 1, "first person: no head, body or hat")
	check(of(arm) == 0 and of(sleeve) == 0, "empty hands: your arms, solid at your side")
	check(of(sword) == 0 and of(gem) == 0 and of(band) == 0, "with the sword in your hand and the bracelet on your wrist")
	check(of(boot) == 1, "the boots with the legs, which are not asked for")
	config.avi_firstperson = 2
	run()
	check(of(boot) == 0 and of(leg) == 0 and of(brim) == 1, "with those")
	config.avi_firstperson = 3
	run()
	-- The sword swings up before your eyes: it goes, the arm stays; and back.
	local rest = sword.CFrame
	sword.CFrame = cam.CFrame * CFrame.new(vec(0.1, 0, -1.6))
	run()
	check(of(sword) == 1 and of(gem) == 1 and of(arm) == 0 and of(band) == 0, ("only what is in your eyes: sword %.2f arm %.2f"):format(of(sword), of(arm)))
	sword.CFrame = rest
	run(120)
	check(of(sword) == 0 and of(gem) == 0, "the sword again")
	arm.CFrame = cam.CFrame * CFrame.new(vec(0, 0, -0.9))
	run()
	check(of(arm) == 1 and of(sleeve) == 1, ("across your eyes: not drawn, %.2f"):format(of(arm)))
	check(of(band) == 1 and of(sword) == 1, "nor what is on it")
	V.avi_nearview, config.avi_nearview = false, false
	run()
	check(of(arm) == 1, "with the setting off too: it is nobody's idea of a view")
	V.avi_nearview, config.avi_nearview = true, true
	arm.CFrame = CFrame.new(eye + vec(1.5, -2, 0))
	run()
	check(of(arm) == 0 and of(sleeve) == 0, "and back")
	-- Out over the shoulder, four studs back: only what is at the camera.
	State.isThirdPerson, State.selfFade = true, 0.5
	local was = cam.CFrame
	cam.CFrame = CFrame.new(eye + vec(1.5, 0, 4))
	run()
	check(of(head) == 0.5 and of(face) == 0.5 and of(chest) == 0.5 and of(arm) == 0.5 and of(brim) == 0.5, "over the shoulder: as see-through as it was, all of it")
	arm.CFrame = CFrame.new(eye + vec(1.5, 0, 3))
	run()
	check(of(arm) == 1 and of(sleeve) == 1 and of(chest) == 0.5, "an arm swung back at the camera goes by itself")
	config.avi_nearview = false
	run()
	check(of(arm) == 0.5 and of(sleeve) == 0.5, "not with it off")
	config.avi_nearview = true
	run()
	cam.CFrame = CFrame.new(eye + vec(1.5, 0, 20))
	State.selfFade = 0
	run()
	check(of(arm) == 0 and of(head) == 0 and of(sleeve) == 0 and of(face) == 0, "far out: all of you, solid")
	-- Straight from right at the camera into your eyes: no head left behind.
	cam.CFrame = CFrame.new(eye + vec(0, 0, 2))
	run()
	State.isThirdPerson = false
	cam.CFrame = was
	run()
	check(of(head) == 1 and of(face) == 1 and of(chest) == 1 and of(brim) == 1 and of(arm) == 0, "back in your eyes: no head, body or hat")
	-- Into your eyes with an arm across them already: never seen, not one frame of it.
	State.isThirdPerson = true
	run()
	arm.CFrame = cam.CFrame * CFrame.new(vec(0, 0, -0.9))
	State.isThirdPerson = false
	run(1)
	check(of(arm) == 1 and of(sleeve) == 1, ("an arm across your eyes as you come back into them: %.2f"):format(of(arm)))
	arm.CFrame = CFrame.new(eye + vec(1.5, -2, 0))
	run()
	-- Something in your hands: its own arms (the viewmodel's), not these.
	State.currentWeaponStats = pick
	run()
	check(of(arm) == 1 and of(sleeve) == 1, "nor your arms, holding something")
	check(of(sword) == 1 and of(band) == 1 and of(gem) == 1, "nor what is on them")
	State.currentWeaponStats = nil
	run()
	check(of(sword) == 0 and of(band) == 0, "empty again: there they are")
	check(A.Off(true) == nil, "arms at your sides are left where they are")
	-- The avatar's own arms (Player/R15Drive puts them where Off says): moved off, and seen.
	local at = cam.CFrame * CFrame.new(vec(0.3, -0.75, -0.95))
	local far, seen, last = 0, 0, nil
	for i = 1, 240 do
		local by = A.Off(true)
		arm.CFrame = by and CFrame.new(by) * at or at
		run(1)
		far = by and by.Magnitude or 0
		if i > 180 then last = last or far seen = math.max(seen, math.abs(far - last)) end
	end
	check(far > 0.05 and seen < 0.001, ("one in your way is moved off, %.2f, and stays there (%.3f)"):format(far, seen))
	arm.CFrame = CFrame.new(eye + vec(1.5, -2, 0))
	for _ = 1, 120 do A.Off(true) run(1) end
	check(A.Off(true) == nil, "and comes back")
end

print(("near view: %d checks, %d failed"):format(n, bad))
