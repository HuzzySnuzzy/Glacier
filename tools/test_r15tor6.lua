-- tools/test_r15tor6.lua: an R15 animation as an R6 one (plugin/R15ToR6, the
-- real one), outside Roblox, on stand-ins: a body at rest stays at rest, a
-- straight limb comes out exactly as it was, a bent one's hand and foot are
-- where they were, turns about a limb come through, easing as Roblox plays it,
-- keyframes left out that change nothing, and events, names, loop and priority
-- kept. Run by tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_r15tor6.lua <repo root>

local root = arg[1] or "."
local bad, n = 0, 0
local function check(ok, what) n = n + 1 if not ok then bad = bad + 1 print("FAIL: " .. what) end end

--=====================================================================
-- STAND-INS: Vector3, CFrame, Instances
--=====================================================================
local V = {}
local function vec(x, y, z) return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0 }, V) end
Vector3 = { new = vec }
V.__index = function(v, k)
	if k == "Magnitude" then return math.sqrt(v.X ^ 2 + v.Y ^ 2 + v.Z ^ 2) end
	if k == "Unit" then return v / v.Magnitude end
	return V[k]
end
V.__add = function(a, b) return vec(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end
V.__sub = function(a, b) return vec(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
V.__mul = function(a, k) return vec(a.X * k, a.Y * k, a.Z * k) end
V.__div = function(a, k) return a * (1 / k) end
V.__tostring = function(v) return ("(%.3f, %.3f, %.3f)"):format(v.X, v.Y, v.Z) end
function V.Dot(a, b) return a.X * b.X + a.Y * b.Y + a.Z * b.Z end
function V.Cross(a, b) return vec(a.Y * b.Z - a.Z * b.Y, a.Z * b.X - a.X * b.Z, a.X * b.Y - a.Y * b.X) end
local X, Y, Z, O = vec(1, 0, 0), vec(0, 1, 0), vec(0, 0, 1), vec()

local C = {}
local function cf(p, r, u, b) return setmetatable({ Position = p, RightVector = r, UpVector = u, b = b }, C) end
C.__index = function(c, k)
	if k == "LookVector" then return c.b * -1 end
	if k == "Rotation" then return cf(O, c.RightVector, c.UpVector, c.b) end
	return C[k]
end
local function turn(c, v) return c.RightVector * v.X + c.UpVector * v.Y + c.b * v.Z end
C.__mul = function(a, o)
	if getmetatable(o) == V then return a.Position + turn(a, o) end
	return cf(a.Position + turn(a, o.Position), turn(a, o.RightVector), turn(a, o.UpVector), turn(a, o.b))
end
C.__add = function(a, v) return cf(a.Position + v, a.RightVector, a.UpVector, a.b) end
C.__sub = function(a, v) return a + v * -1 end
function C.Inverse(c)
	local r, u, b, p = c.RightVector, c.UpVector, c.b, c.Position
	return cf(vec(-r:Dot(p), -u:Dot(p), -b:Dot(p)), vec(r.X, u.X, b.X), vec(r.Y, u.Y, b.Y), vec(r.Z, u.Z, b.Z))
end
function C.PointToObjectSpace(c, p) return c:Inverse() * p end
CFrame = {}
function CFrame.new(x, y, z, a, b, c, d, e, f, g, h, i)
	if type(x) == "table" then return cf(x, X, Y, Z) end
	if a then return cf(vec(x, y, z), vec(a, d, g), vec(b, e, h), vec(c, f, i)) end
	return cf(vec(x, y, z), X, Y, Z)
end
function CFrame.fromMatrix(p, r, u, b) return cf(p, r, u, b or r:Cross(u)) end
function CFrame.fromAxisAngle(k, a)
	local c, s = math.cos(a), math.sin(a)
	local function about(v) return v * c + k:Cross(v) * s + k * (k:Dot(v) * (1 - c)) end
	return cf(O, about(X), about(Y), about(Z))
end
function C.ToAxisAngle(c)
	local r, u, b = c.RightVector, c.UpVector, c.b
	local a = math.acos(math.max(-1, math.min(1, (r.X + u.Y + b.Z - 1) / 2)))
	if a < 1e-7 then return X, 0 end
	local k = vec(u.Z - b.Y, b.X - r.Z, r.Y - u.X)
	if k.Magnitude > 1e-5 then return k.Unit, a end
	-- (Half a turn.)
	local x, y, z = math.sqrt(math.max(0, (r.X + 1) / 2)), math.sqrt(math.max(0, (u.Y + 1) / 2)), math.sqrt(math.max(0, (b.Z + 1) / 2))
	if x > 0.1 then return vec(x, r.Y / (2 * x), r.Z / (2 * x)).Unit, a end
	if y > 0.1 then return vec(0, y, u.Z / (2 * y)).Unit, a end
	return vec(0, 0, z), a
end
function C.Lerp(a, b, t)
	local axis, angle = (a.Rotation:Inverse() * b.Rotation):ToAxisAngle()
	local r = a.Rotation * CFrame.fromAxisAngle(axis, angle * t)
	return r + (a.Position + (b.Position - a.Position) * t)
end
local function rot(axis, deg) return CFrame.fromAxisAngle(axis, math.rad(deg)) end

local I = {}
I.__index = function(o, k)
	if I[k] then return I[k] end
	if k == "Parent" then return rawget(o, "up") end
end
I.__newindex = function(o, k, v)
	if k == "Parent" then
		rawset(o, "up", v)
		if v then table.insert(v.kids, o) end
	else
		rawset(o, k, v)
	end
end
local BASE = { Part = "BasePart", MeshPart = "BasePart", KeyframeSequence = "AnimationClip", CurveAnimation = "AnimationClip" }
local function make(class, props, parent)
	local o = setmetatable({ ClassName = class, Name = class, kids = {} }, I)
	if class == "Pose" then o.Weight, o.CFrame = 1, CFrame.new() end
	for k, v in pairs(props or {}) do rawset(o, k, v) end
	if parent then o.Parent = parent end
	return o
end
Instance = { new = function(class) return make(class) end }
function I.IsA(o, c) return o.ClassName == c or BASE[o.ClassName] == c end
function I.GetChildren(o) return o.kids end
function I.FindFirstChild(o, name) for _, k in ipairs(o.kids) do if k.Name == name then return k end end end
function I.GetDescendants(o)
	local out = {}
	for _, k in ipairs(o.kids) do
		table.insert(out, k)
		for _, d in ipairs(k:GetDescendants()) do table.insert(out, d) end
	end
	return out
end
function I.GetKeyframes(o) return o.kids end
function I.GetMarkers(o) return o.markers or {} end
function I.AddMarker(o, m) rawset(o, "markers", o.markers or {}) table.insert(o.markers, m) end

local M = dofile(root .. "/plugin/R15ToR6.luau")

--=====================================================================
-- AT REST, AND STRAIGHT LIMBS
--=====================================================================
local ARMS, LEGS = { "Left Arm", "Right Arm" }, { "Left Leg", "Right Leg" }
local ALL = { "Torso", "Head", "Left Arm", "Right Arm", "Left Leg", "Right Leg" }

-- A clip of one moment: every part named, posed; or keys.
local function clip(poses, more)
	local tracks = {}
	for part, p in pairs(poses) do tracks[part] = p[1] and p[1].t and p or { { t = 0, cf = p, style = "Linear", dir = "In" } } end
	local c = { name = "test", loop = false, priority = "Action", length = 0, times = { 0 }, tracks = tracks, marks = {}, others = {} }
	for k, v in pairs(more or {}) do c[k] = v end
	return c
end
local function angleOf(c) local _, a = c:ToAxisAngle() return math.deg(math.abs(a)) end
local function same(a, b, deg, studs) return angleOf(a:Inverse() * b) <= (deg or 0.01) and (a.Position - b.Position).Magnitude <= (studs or 1e-4) end
local function all15(cf0)
	local p = {}
	for _, j in ipairs(M.StandardR15().joints) do p[j[1]] = cf0 end
	return p
end

local set = M.Set()
local none = CFrame.new()
check(math.abs(set.scale - 1) < 1e-3, "the two bodies' legs are as long (" .. set.scale .. ")")
do
	local a, b = M.Posed(M.StandardR15()), M.Posed(M.StandardR6())
	check((a["LeftFoot"] * vec(0, -0.15, 0) - vec(-0.5, -3, 0)).Magnitude < 0.01, "an R15 body stands with its feet 3 studs under its middle")
	check((a["RightHand"] * vec(0, -0.15, 0) - vec(1.5, -1, 0)).Magnitude < 0.01, "and its hands at its sides")
	check((b["Left Leg"] * vec(0, -1, 0) - vec(-0.5, -3, 0)).Magnitude < 1e-6, "and so does an R6 one")
	check((b["Right Arm"] * vec(0, -1, 0) - vec(1.5, -1, 0)).Magnitude < 1e-6, "its hands in the same place")
	check((b.Head.Position - vec(0, 1.5, 0)).Magnitude < 1e-6, "its head on its neck")
	local at = M.At(set, clip(all15(none)), 0)
	for _, part in ipairs(ALL) do check(same(at.pose[part], none), "at rest, so is its " .. part) end
end

-- What an R6 part does in the world, from how it stands: that is what must be
-- the same as the R15 part's.
local function turned6(at, part) return at.r6[part].Rotation * set.rest6[part].Rotation:Inverse() end
local function turned15(at, part) return at.r15[part].Rotation * set.rest15[part].Rotation:Inverse() end

for _, t in ipairs({ { X, 40 }, { X, 90 }, { Z, 75 }, { Z, -30 }, { Y, 60 }, { vec(1, 2, -1).Unit, 110 }, { X, 180 } }) do
	for _, slide in ipairs({ 0, 0.5 }) do
		local s = M.Set(nil, nil, { arms = slide, legs = slide })
		local c = rot(t[1], t[2])
		local at = M.At(s, clip({ LeftUpperArm = c, RightUpperArm = c, LeftUpperLeg = c, RightUpperLeg = c }), 0)
		local ok = true
		for _, p in ipairs({ { "Left Arm", "LeftUpperArm" }, { "Right Arm", "RightUpperArm" }, { "Left Leg", "LeftUpperLeg" }, { "Right Leg", "RightUpperLeg" } }) do
			if angleOf(turned6(at, p[1]):Inverse() * turned15(at, p[2])) > 0.05 then ok = false end
		end
		check(ok, ("straight limbs turned %d degrees come out exactly (slide %.1f)"):format(t[2], slide))
		check(at.pose["Left Arm"].Position.Magnitude < 1e-3 and at.pose["Right Arm"].Position.Magnitude < 1e-3, "and straight arms stay on their joints")
	end
end

-- The torso, the head and the whole body.
do
	local c = rot(Y, 50)
	local at = M.At(set, clip({ LowerTorso = CFrame.new(0.5, 1, -2) * c }), 0)
	check(same(at.r6.Torso, CFrame.new(at.r6.Torso.Position) * c, 0.05), "the whole body turned: the torso turns with it")
	check((at.r6.Torso.Position - vec(0.5, 1, -2)).Magnitude < 0.02, "and goes where it went " .. tostring(at.r6.Torso.Position))
	check(angleOf(turned6(at, "Head"):Inverse() * c) < 0.05 and angleOf(turned6(at, "Left Leg"):Inverse() * c) < 0.05, "and all of it with it")
	-- Bent forward at the waist: the torso leans about half, the head as far as it did.
	at = M.At(set, clip({ UpperTorso = rot(X, -40) }), 0)
	local lean = angleOf(at.r6.Torso.Rotation)
	check(lean > 25 and lean < 40, ("a bow at the waist leans the torso (%.0f degrees)"):format(lean))
	check(angleOf(turned6(at, "Head"):Inverse() * rot(X, -40)) < 0.05, "and the head keeps the way it faced")
	check(at.r6["Left Leg"].Position.Z > -0.3 and (at.r6["Left Leg"] * vec(0, -1, 0) - vec(-0.5, -3, 0)).Magnitude < 0.45, "the feet stay under it")
	-- Twisted at the waist: half each.
	at = M.At(set, clip({ UpperTorso = rot(Y, 60) }), 0)
	check(math.abs(angleOf(at.r6.Torso.Rotation) - 30) < 1, "a twist at the waist: half of it")
	-- Head alone.
	at = M.At(set, clip({ Head = rot(Y, 45) }), 0)
	check(same(at.pose.Torso, none) and angleOf(turned6(at, "Head"):Inverse() * rot(Y, 45)) < 0.05, "a turned head turns only the head")
	-- Right way round: a body leaning to its left does so in both.
	at = M.At(set, clip({ LowerTorso = rot(Z, 30) }), 0)
	check(at.r6.Head.Position.X < -0.5 and at.r15.Head.Position.X < -0.5, "leaning left is left")
end

--=====================================================================
-- BENT LIMBS
--=====================================================================
local function tip6(at, part) return at.r6[part] * vec(0, -1, 0) end
local function tip15(at, part) return at.r15[part] * vec(0, -0.15, 0) end
do
	local full = M.Set(nil, nil, { arms = 5, legs = 5 })
	local off = M.Set(nil, nil, { arms = 0, legs = 0 })
	-- A sprinter's knee: thigh up, shin back.
	local knee = clip({ LeftUpperLeg = rot(X, 70), LeftLowerLeg = rot(X, -80) })
	local at = M.At(full, knee, 0)
	check((tip6(at, "Left Leg") - tip15(at, "LeftFoot")).Magnitude < 0.02, "a bent knee, slid: the foot is where it was " .. tostring(tip6(at, "Left Leg") - tip15(at, "LeftFoot")))
	at = M.At(off, knee, 0)
	check(at.pose["Left Leg"].Position.Magnitude < 1e-4, "not slid, the leg stays on its joint")
	local hip = at.r6.Torso * vec(-0.5, -1, 0)
	check((tip6(at, "Left Leg") - hip).Unit:Dot((tip15(at, "LeftFoot") - hip).Unit) > 0.999, "and still points at where the foot was")
	local some = M.At(M.Set(), knee, 0)
	check(some.pose["Left Leg"].Position.Magnitude < 0.52, "slid no further than it may")
	some = M.At(M.Set(), clip({ LeftLowerArm = rot(X, 90), LeftUpperLeg = rot(X, 60), LeftLowerLeg = rot(X, -90) }), 0)
	check(some.pose["Left Arm"].Position.Magnitude < 1e-4 and some.pose["Left Leg"].Position.Magnitude > 0.3, "unless told, legs slide and arms do not")
	-- Crouched: the hips come down, the feet stay planted.
	local crouch = clip({ LowerTorso = CFrame.new(0, -0.45, 0), LeftUpperLeg = rot(X, 40), RightUpperLeg = rot(X, 40), LeftLowerLeg = rot(X, -80), RightLowerLeg = rot(X, -80), LeftFoot = rot(X, 40), RightFoot = rot(X, 40) })
	at = M.At(full, crouch, 0)
	check((tip6(at, "Left Leg") - tip15(at, "LeftFoot")).Magnitude < 0.02 and (tip6(at, "Right Leg") - tip15(at, "RightFoot")).Magnitude < 0.02, "crouched, both feet are where they were")
	check(math.abs(at.r6.Torso.Position.Y + 0.45) < 0.01, "and the body as low")
	-- An elbow at a right angle, hand out in front.
	local elbow = clip({ RightLowerArm = rot(X, 90) })
	at = M.At(off, elbow, 0)
	local arm = (tip6(at, "Right Arm") - at.r6["Right Arm"] * vec(0, 0.5, 0)).Unit
	check(math.abs(arm.X) < 0.01 and arm.Z < -0.6 and arm.Y < -0.4, "a bent elbow points the arm at the hand, straight ahead " .. tostring(arm))
	check(at.pose["Right Arm"].Position.Magnitude < 1e-4, "on its joint")
	at = M.At(full, elbow, 0)
	check((tip6(at, "Right Arm") - tip15(at, "RightHand")).Magnitude < 0.35, "slid, the hand is about where it was " .. tostring(tip6(at, "Right Arm") - tip15(at, "RightHand")))
	-- Waving: the upper arm out to the side, the forearm up. The arm goes up
	-- and out, its top where the upper arm's is, clear of the head.
	at = M.At(M.Set(), clip({ RightUpperArm = rot(Z, 100), RightLowerArm = rot(Z, 95) }), 0)
	local middle, tip = at.r6["Right Arm"].Position, tip6(at, "Right Arm")
	check(middle.X > 1.05 and tip.X > 1.2 and tip.Y > 1.8, "a waving arm is beside the head, not in it " .. tostring(middle) .. tostring(tip))
	check((tip - tip15(at, "RightHand")).Magnitude < 0.75, "its hand near where it was " .. tostring(tip - tip15(at, "RightHand")))
	-- A hand up beside the head, elbow out in front: the arm goes up to it.
	at = M.At(M.Set(), clip({ RightUpperArm = rot(X, 90), RightLowerArm = rot(X, 140) }), 0)
	arm = (tip6(at, "Right Arm") - at.r6["Right Arm"] * vec(0, 0.5, 0)).Unit
	check(arm.Y > 0.9, "a hand beside the head: the arm is up " .. tostring(arm))
	-- A body whose hand can come right to its shoulder: nothing breaks there.
	local even = M.StandardR15()
	for _, j in ipairs(even.joints) do
		if j[1] == "RightHand" then j[3], j[4] = CFrame.new(0, -0.319, 0), CFrame.new(0, 0, 0) end
	end
	at = M.At(M.Set(even), clip({ RightLowerArm = rot(X, 180) }), 0)
	arm = at.r6["Right Arm"].Position
	check(arm.X == arm.X and (arm - vec(1.5, 0, 0)).Magnitude < 0.7, "a hand on its own shoulder " .. tostring(arm))
	-- Turned about its own length below the elbow, bent or not: it comes through.
	at = M.At(off, clip({ RightLowerArm = rot(Y, 35), RightHand = rot(Y, 25) }), 0)
	check(angleOf(turned6(at, "Right Arm"):Inverse() * rot(Y, 60)) < 0.1, "a turned wrist turns the arm")
	check((at.r6["Right Arm"].Position - vec(1.5, 0, 0)).Magnitude < 1e-3, "about its own middle: it goes nowhere " .. tostring(at.r6["Right Arm"].Position))
	-- A mirrored pose is mirrored.
	local r = M.At(M.Set(), clip({ RightUpperArm = rot(X, 30) * rot(Z, 40), RightLowerArm = rot(X, 60), RightUpperLeg = rot(X, 50) * rot(Z, 10), RightLowerLeg = rot(X, -60) }), 0)
	local l = M.At(M.Set(), clip({ LeftUpperArm = rot(X, 30) * rot(Z, -40), LeftLowerArm = rot(X, 60), LeftUpperLeg = rot(X, 50) * rot(Z, -10), LeftLowerLeg = rot(X, -60) }), 0)
	for _, limb in ipairs({ "Arm", "Leg" }) do
		local a, b = r.r6["Right " .. limb], l.r6["Left " .. limb]
		local mirrored = vec(-b.Position.X, b.Position.Y, b.Position.Z)
		local up = vec(-b.UpVector.X, b.UpVector.Y, b.UpVector.Z)
		check((a.Position - mirrored).Magnitude < 1e-3 and (a.UpVector - up).Magnitude < 1e-3, "left is right's mirror: " .. limb)
	end
	-- Nothing jumps as a limb folds and unfolds.
	local jump, last = 0, nil
	for i = 0, 180 do
		local now = M.At(M.Set(), clip({ RightUpperArm = rot(X, 20), RightLowerArm = rot(X, i), RightUpperLeg = rot(X, 30), RightLowerLeg = rot(X, -i) }), 0).r6
		if last then
			for _, p in ipairs({ "Right Arm", "Right Leg" }) do jump = math.max(jump, angleOf(last[p]:Inverse() * now[p])) end
		end
		last = now
	end
	check(jump < 4, ("folding a limb never makes it jump (%.1f degrees at most for one)"):format(jump))
end

--=====================================================================
-- EASING, AS ROBLOX PLAYS IT
--=====================================================================
for _, e in ipairs({ { "Linear", "In", 0.25 }, { "CubicV2", "In", 0.015625 }, { "Cubic", "In", 0.578125 }, { "CubicV2", "Out", 0.578125 }, { "Bounce", "Out", 0.47265625 },
	{ "Elastic", "InOut", 0.011969447 }, { "Constant", "In", 1 }, { "Constant", "Out", 0 }, { "Constant", "InOut", 0 } }) do
	check(math.abs(M.Ease(0.25, e[1], e[2]) - e[3]) < 1e-6, ("%s %s a quarter of the way: %.6f"):format(e[1], e[2], M.Ease(0.25, e[1], e[2])))
end
for _, style in ipairs({ "Linear", "Cubic", "CubicV2", "Bounce", "Elastic" }) do
	for _, dir in ipairs({ "In", "Out", "InOut" }) do
		check(math.abs(M.Ease(0, style, dir)) < 1e-6 and math.abs(M.Ease(1, style, dir) - 1) < 1e-6, style .. " " .. dir .. " starts at one key and ends at the next")
		check(math.abs(M.Ease(0.4999, style, dir) - M.Ease(0.5001, style, dir)) < 0.02, style .. " " .. dir .. " has no step in its middle")
	end
end

--=====================================================================
-- READING ONE, AND WRITING THE OTHER
--=====================================================================
-- { { t, name, { part = { cf, style, dir, weight } }, { marker = value } }, ... }
local function sequence(name, keys, loop, hangs)
	local kfs = make("KeyframeSequence", { Name = name, Loop = loop, Priority = "Movement" })
	local parentOf = {}
	for _, j in ipairs(M.StandardR15().joints) do parentOf[j[1]] = j[2] end
	for _, j in ipairs(M.StandardR6().joints) do parentOf[j[1]] = parentOf[j[1]] or j[2] end
	for part, on in pairs(hangs or {}) do parentOf[part] = on end
	for _, k in ipairs(keys) do
		local kf = make("Keyframe", { Time = k[1], Name = k[2] or "Keyframe" }, kfs)
		local made = {}
		local function pose(part)
			if made[part] then return made[part] end
			local up = parentOf[part]
			made[part] = make("Pose", { Name = part, Weight = 0 }, up and pose(up) or kf)
			return made[part]
		end
		for part, p in pairs(k[3]) do
			local o = pose(part)
			o.CFrame, o.EasingStyle, o.EasingDirection, o.Weight = p[1], { Name = p[2] or "Linear" }, { Name = p[3] or "In" }, p[4] or 1
		end
		for m, v in pairs(k[4] or {}) do kf:AddMarker(make("KeyframeMarker", { Name = m, Value = v })) end
	end
	return kfs
end

do
	local kfs = sequence("Wave", {
		{ 0, nil, { RightUpperArm = { none } } },
		{ 1, "Top", { RightUpperArm = { rot(X, 90) } }, { Whoosh = "1" } },
		{ 2, "End", { RightUpperArm = { none } } },
	}, true)
	local c, why = M.Read(kfs)
	check(c and not why, "an R15 animation is read: " .. tostring(why))
	check(c.length == 2 and c.loop == true and c.priority == "Movement", "how long, looped, its priority")
	check(#c.marks == 3, "its event and its named keyframes")
	local moves = M.Moves(set, c)
	check(moves["Right Arm"] and not moves["Left Arm"] and not moves.Torso and not moves.Head, "only what it moves will move")
	local frames, read = M.Frames(set, c)
	check(#frames == 3, ("a straight swing up and down takes three keyframes (%d of %d)"):format(#frames, read))
	check(read >= 60, "read thirty times a second")
	local out = M.Build(frames, c, "Wave_R6")
	check(out.ClassName == "KeyframeSequence" and out.Name == "Wave_R6" and out.Loop == true and out.Priority == "Movement", "as a KeyframeSequence, looped as it was")
	local kf = out.kids[2]
	check(kf.Time == 1 and kf.Name == "Top", "a named keyframe keeps its name")
	check(#kf:GetMarkers() == 1 and kf.markers[1].Name == "Whoosh" and kf.markers[1].Value == "1", "and its event")
	check(out.kids[3].Name == "End", "End stays End")
	local rootPose = kf.kids[1]
	check(rootPose.Name == "HumanoidRootPart" and rootPose.Weight == 0, "poses hang from the root, which is not moved")
	local torso = rootPose.kids[1]
	check(torso.Name == "Torso" and torso.Weight == 0 and #torso.kids == 1, "nor the torso")
	check(torso.kids[1].Name == "Right Arm" and torso.kids[1].Weight == 1, "and the arm is")
	-- Played on an R6 body, the arm is where the R15 one was.
	local body = M.Posed(M.StandardR6(), function(part) return part == "Right Arm" and torso.kids[1].CFrame or nil end)
	check((body["Right Arm"] * vec(0, -1, 0) - vec(1.5, 0.5, -1.5)).Magnitude < 0.01, "played on an R6 body it points straight ahead " .. tostring(body["Right Arm"] * vec(0, -1, 0)))
	check(M.Read(out) == nil and select(2, M.Read(out)) == "it is an R6 animation already", "an R6 one is not converted again")
	check(select(2, M.Read(make("Sound"))) == "that is a Sound, not an animation", "nor something else")
	check(select(2, M.Read(sequence("x", { { 0, nil, { Blade = { none } } } }))) == "nothing in it moves an R15 body", "nor one for another body")
	check(M.Read(sequence("nod", { { 0, nil, { Head = { rot(X, 10) } } } })) ~= nil, "a nod alone will do")
	-- A gun's own parts: as they were, on the arm in place of the hand.
	local reload = sequence("Reload", { { 0, nil, { LeftUpperArm = { none }, Magazine = { none }, Shell = { rot(X, 5) } } },
		{ 1, nil, { LeftUpperArm = { rot(X, 60) }, Magazine = { CFrame.new(0, -1, 0) * rot(Z, 20) }, Shell = { rot(X, 5) } } } }, false,
		{ Handle = "RightHand", Magazine = "Handle", Shell = "Magazine" })
	local gun = M.Read(reload)
	check(gun.others.Magazine == "Handle" and gun.others.Handle == "RightHand" and gun.others.RightHand == nil, "a gun's parts are known from the body's")
	local shot = M.Build((M.Frames(set, gun)), gun)
	local arm = shot.kids[#shot.kids].kids[1].kids[1]:FindFirstChild("Right Arm")
	check(arm and arm.Weight == 0, "the arm that holds it is there, and not moved")
	local handle = arm:FindFirstChild("Handle")
	local magazine = handle and handle:FindFirstChild("Magazine")
	check(handle.Weight == 0 and magazine and magazine.Weight == 1 and same(magazine.CFrame, CFrame.new(0, -1, 0) * rot(Z, 20)), "its magazine comes out as it did")
	check(magazine:FindFirstChild("Shell") ~= nil, "with what is in it")
	check(shot.kids[1].kids[1].kids[1]:FindFirstChild("Left Arm").Weight == 1, "and the hand that takes it is moved")
	moves = M.Moves(M.Set(nil, nil, { parts = { Arms = false } }), gun)
	check(next(moves) == nil, "the arms left out, what they hold is too")
	-- Parts left out.
	local two = M.Read(sequence("two", { { 0, nil, { RightUpperArm = { rot(X, 10) }, LeftUpperLeg = { rot(X, 10) }, UpperTorso = { rot(X, 5) }, Head = { none } } } }))
	moves = M.Moves(M.Set(nil, nil, { parts = { Legs = false, Head = false } }), two)
	check(moves["Right Arm"] and moves.Torso and not moves["Left Leg"] and not moves.Head, "the legs and the head left out")
	check(#M.Frames(set, two) == 1, "a single pose is a single keyframe")
end

-- Easing: the keyframes give what the source did, between its keys too.
do
	local kfs = sequence("Ease", {
		{ 0, nil, { LeftUpperArm = { none, "CubicV2", "Out" }, LeftUpperLeg = { none, "Constant", "Out" } } },
		{ 1, nil, { LeftUpperArm = { rot(Z, -120), "Elastic", "Out" }, LeftUpperLeg = { rot(X, 60), "Constant", "In" } } },
		{ 2, nil, { LeftUpperArm = { rot(X, 80) }, LeftUpperLeg = { none } } },
	})
	local c = M.Read(kfs)
	local frames, read = M.Frames(set, c)
	check(#frames > 6 and #frames < read, ("more keyframes where it curves (%d of %d)"):format(#frames, read))
	local worst, where = 0, 0
	for i = 0, 400 do
		local t = i / 200
		local a, b
		for k = 1, #frames - 1 do if frames[k].t <= t and frames[k + 1].t >= t then a, b = frames[k], frames[k + 1] end end
		local got = a.pose["Left Arm"]:Lerp(b.pose["Left Arm"], (t - a.t) / (b.t - a.t))
		local e = angleOf(got:Inverse() * M.At(set, c, t).pose["Left Arm"])
		if e > worst then worst, where = e, t end
	end
	check(worst < 5, ("it moves as it did, eased (%.2f degrees off at worst, at %.2f s)"):format(worst, where))
	local function leg(t)
		local a, b
		for k = 1, #frames - 1 do if frames[k].t <= t and frames[k + 1].t > t then a, b = frames[k], frames[k + 1] end end
		return angleOf(a.pose["Left Leg"]:Lerp(b.pose["Left Leg"], (t - a.t) / (b.t - a.t)))
	end
	check(leg(0.5) < 0.1 and leg(0.99) < 0.1, "a Constant key holds")
	check(leg(1.01) < 0.1, "and one that jumps at once does")
end

-- A CurveAnimation: folders of curves.
do
	local function key(t) return { Time = t } end
	local function float(name, keys, parent) return make("FloatCurve", { Name = name, GetKeys = function() return keys end }, parent) end
	local ca = make("CurveAnimation", { Name = "Curved", Loop = false, Priority = "Action" })
	local rootF = make("Folder", { Name = "HumanoidRootPart" }, ca)
	local lower = make("Folder", { Name = "LowerTorso" }, rootF)
	local place = make("Vector3Curve", { Name = "Position", GetValueAtTime = function(_, t) return { nil, -t, nil } end }, lower)
	float("Y", { key(0), key(0.5) }, place)
	local upper = make("Folder", { Name = "UpperTorso" }, lower)
	local turnC = make("EulerRotationCurve", { Name = "Rotation", GetRotationAtTime = function(_, t) return rot(Y, 100 * t) end }, upper)
	float("Y", { key(0), key(0.5) }, turnC)
	local empty = make("Folder", { Name = "Head" }, upper)
	make("RotationCurve", { Name = "Rotation", GetKeys = function() return {} end }, empty)
	make("MarkerCurve", { Name = "Step", GetMarkers = function() return { { Time = 0.25, Value = "left" } } end }, ca)
	local c, why = M.Read(ca)
	check(c, "a CurveAnimation is read: " .. tostring(why))
	check(c.length == 0.5 and c.tracks.LowerTorso and c.tracks.UpperTorso and not c.tracks.Head, "its curves, not its empty ones")
	check(#c.marks == 1 and c.marks[1].name == "Step" and c.marks[1].value == "left" and c.marks[1].t == 0.25, "its events")
	local at = M.At(set, c, 0.5)
	check(math.abs(at.r6.Torso.Position.Y + 0.5) < 0.01 and math.abs(angleOf(at.r6.Torso.Rotation) - 25) < 0.5, "and it moves as they say")
	local frames = M.Frames(set, c)
	local marked
	for _, f in ipairs(frames) do if f.marks[1] then marked = f end end
	check(marked and marked.t == 0.25, "with a keyframe where the event is")
end

--=====================================================================
-- BODIES FROM THE PLACE
--=====================================================================
do
	local function model(like, how)
		local m, parts = make("Model", { Name = "Rig" }), {}
		local at = M.Posed(like)
		for part, size in pairs(like.sizes) do parts[part] = make("Part", { Name = part, Size = size, CFrame = at[part] }, m) end
		for _, j in ipairs(like.joints) do
			if how == "motors" then
				make("Motor6D", { Name = "J", Part0 = parts[j[2]], Part1 = parts[j[1]], C0 = j[3], C1 = j[4] }, parts[j[1]])
			end
		end
		return m
	end
	local b, why = M.BodyOf(model(M.StandardR6(), "motors"), M.StandardR6())
	check(b and #b.joints == 6 and same(b.joints[3][3], M.StandardR6().joints[3][3]), "an R6 rig in the place: its own joints " .. tostring(why))
	b, why = M.BodyOf(model(M.StandardR15(), "motors"), M.StandardR15())
	check(b and #b.joints == 15, "an R15 one: " .. tostring(why))
	b, why = M.BodyOf(model(M.StandardR6()), M.StandardR6())
	check(b == nil and why == "no Motor6D joins its Torso to its HumanoidRootPart", "one with nothing to join it says so: " .. tostring(why))
	b, why = M.BodyOf(model(M.StandardR6(), "motors"), M.StandardR15())
	check(b == nil and why == "it has no LowerTorso", "and an R6 one is not an R15 one: " .. tostring(why))
	-- A smaller body: moved as far for its size.
	local small = M.StandardR15()
	for _, j in ipairs(small.joints) do j[3], j[4] = CFrame.new(j[3].Position * 0.5), CFrame.new(j[4].Position * 0.5) end
	for k, v in pairs(small.sizes) do small.sizes[k] = v * 0.5 end
	local s = M.Set(small)
	local at = M.At(s, clip({ LowerTorso = CFrame.new(0, -0.5, 0) }), 0)
	check(math.abs(at.r6.Torso.Position.Y + 1) < 0.01, "a small body's half stud is a big one's stud " .. tostring(at.r6.Torso.Position))
end

print(("r15tor6: %d checks, %d bad"):format(n, bad))
