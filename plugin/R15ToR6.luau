-- ModuleScript: R15ToR6
--
-- AN R15 ANIMATION AS AN R6 ONE: the maths (the Anims tab, AnimTab, does the
-- loading, the drawing and the saving). An R15 body has fifteen parts and
-- bends at the waist, the elbows, the wrists, the knees and the ankles; an R6
-- body has a torso, a head and four straight limbs. For each moment of the
-- animation the R15 body is posed, and the R6 one is laid over it:
--
--   TORSO  from the hips to the neck, in the middle of the two, turned half as
--          the hips are and half as the chest is.
--   HEAD   turned as the R15 head is, on the R6 neck.
--   LIMBS  a straight arm or leg comes out exactly as it was. A bent one
--          points from its shoulder (hip) to where the hand (foot) is, and is
--          turned about that line as the forearm and hand (shin and foot) are.
--          Its top stays where the upper arm's (the thigh's) is: an R6 arm
--          hinges at its inner edge, and one turned past its elbow about that
--          would swing through the head.
--          A bent limb is shorter than a straight one: SLIDE pushes it back
--          into the body by the difference, up to opts.arms and opts.legs
--          studs, so that the hand or foot is where it was and not beyond it.
--          0: never. Legs do, a little, or a
--          crouch would go through the floor; arms do not, or their tops
--          would stick out over the shoulders.
--
--   OTHERS a gun's magazine or bolt, anything else it moves that is no part of
--          a body: as they were, on the R6 part in place of the one they hung
--          from (a hand's on the arm).
--
-- What cannot come through: the elbow and the knee themselves, fingers, faces.
--
--   local clip = R15ToR6.Read(animationClip)     what is in it (below), or nil, why
--   local set = R15ToR6.Set(r15, r6, opts)       the two bodies (nil: the standard ones)
--   R15ToR6.At(set, clip, time)                  { r15 = {[part] = CFrame}, r6 = {...}, pose = {[part] = CFrame} }
--   R15ToR6.Played(set, clip, pose)              the R6 body with that on it, less what is left out
--   local frames = R15ToR6.Frames(set, clip)     the keyframes of the R6 animation
--   R15ToR6.Build(frames, clip, name)            as a KeyframeSequence
--
-- A CLIP is { name, loop, priority, length, times, tracks, marks, others }:
-- `tracks` { [part] = { { t, cf, style, dir }, ... } }, or for a CurveAnimation
-- { [part] = function(t) -> CFrame }; `marks` its events and named keyframes;
-- `others` { [part] = the part it hangs from }, those that are no body's.
-- A BODY is { joints = { { part, parent, c0, c1 }, ... } parents first,
-- sizes = { [part] = Vector3 } }.
--
-- Plain Lua 5.1, and Roblox only through CFrame, Vector3 and the instances it
-- is given (tools/test_r15tor6.lua runs it outside Studio).

local R15ToR6 = {}

R15ToR6.FPS = 30              -- how often a source's keys are filled in between
R15ToR6.ARMS = 0              -- studs each slides at most, unless opts say
R15ToR6.LEGS = 0.5
R15ToR6.DEGREES = 0.75        -- a keyframe the ones beside it already give this
R15ToR6.STUDS = 0.02          -- closely is left out

local ROOT = "HumanoidRootPart"
local V3 = Vector3.new

--=====================================================================
-- THE TWO BODIES
--=====================================================================

local function at(x, y, z) return CFrame.new(x, y, z) end

-- Roblox's blocky R15 body: its joints are where its parts' rig attachments
-- are, unturned.
function R15ToR6.StandardR15()
	local joints = {
		{ "LowerTorso", ROOT, at(0, -1, 0), at(0, -0.2, 0) },
		{ "UpperTorso", "LowerTorso", at(0, 0.2, 0), at(0, -0.8, 0) },
		{ "Head", "UpperTorso", at(0, 0.8, 0), at(0, -0.5, 0) },
	}
	local sizes = { [ROOT] = V3(2, 2, 1), LowerTorso = V3(2, 0.4, 1), UpperTorso = V3(2, 1.6, 1), Head = V3(1.2, 1.2, 1.2) }
	for _, s in ipairs({ { "Left", -1 }, { "Right", 1 } }) do
		local side, x = s[1], s[2]
		table.insert(joints, { side .. "UpperArm", "UpperTorso", at(x, 0.563, 0), at(-0.5 * x, 0.394, 0) })
		table.insert(joints, { side .. "LowerArm", side .. "UpperArm", at(0, -0.334, 0), at(0, 0.259, 0) })
		table.insert(joints, { side .. "Hand", side .. "LowerArm", at(0, -0.501, 0), at(0, 0.125, 0) })
		table.insert(joints, { side .. "UpperLeg", "LowerTorso", at(0.5 * x, -0.2, 0), at(0, 0.421, 0) })
		table.insert(joints, { side .. "LowerLeg", side .. "UpperLeg", at(0, -0.401, 0), at(0, 0.379, 0) })
		table.insert(joints, { side .. "Foot", side .. "LowerLeg", at(0, -0.547, 0), at(0, 0.102, 0) })
		sizes[side .. "UpperArm"], sizes[side .. "LowerArm"], sizes[side .. "Hand"] = V3(1, 1.169, 1), V3(1, 1.052, 1), V3(1, 0.3, 1)
		sizes[side .. "UpperLeg"], sizes[side .. "LowerLeg"], sizes[side .. "Foot"] = V3(1, 1.217, 1), V3(1, 1.193, 1), V3(1, 0.3, 1)
	end
	return { joints = joints, sizes = sizes }
end

function R15ToR6.StandardR6()
	local up = CFrame.new(0, 0, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0)
	local right = CFrame.new(0, 0, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0)
	local left = CFrame.new(0, 0, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0)
	return {
		joints = {
			{ "Torso", ROOT, up, up },
			{ "Head", "Torso", at(0, 1, 0) * up, at(0, -0.5, 0) * up },
			{ "Left Arm", "Torso", at(-1, 0.5, 0) * left, at(0.5, 0.5, 0) * left },
			{ "Right Arm", "Torso", at(1, 0.5, 0) * right, at(-0.5, 0.5, 0) * right },
			{ "Left Leg", "Torso", at(-1, -1, 0) * left, at(-0.5, 1, 0) * left },
			{ "Right Leg", "Torso", at(1, -1, 0) * right, at(0.5, 1, 0) * right },
		},
		sizes = { [ROOT] = V3(2, 2, 1), Torso = V3(2, 2, 1), Head = V3(1.2, 1.2, 1.2),
			["Left Arm"] = V3(1, 2, 1), ["Right Arm"] = V3(1, 2, 1), ["Left Leg"] = V3(1, 2, 1), ["Right Leg"] = V3(1, 2, 1) },
	}
end

-- A model in the place as a body, its joints those of the standard one's names
-- (StandardR15() or StandardR6()); or nil, what it lacks.
function R15ToR6.BodyOf(model, like)
	local motors = {}
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("Motor6D") and d.Part0 and d.Part1 then motors[d.Part1.Name] = d end
	end
	local out = { joints = {}, sizes = {} }
	for _, j in ipairs(like.joints) do
		local part, motor = model:FindFirstChild(j[1]), motors[j[1]]
		if not (part and part:IsA("BasePart")) then return nil, "it has no " .. j[1] end
		if not motor or motor.Part0.Name ~= j[2] then return nil, ("no Motor6D joins its %s to its %s"):format(j[1], j[2]) end
		table.insert(out.joints, { j[1], j[2], motor.C0, motor.C1 })
		out.sizes[j[1]], out.sizes[j[2]] = part.Size, motor.Part0.Size
	end
	return out
end

-- A body posed: every part, from its root at nothing. `transform(part)` is its
-- joint's (nil: at rest).
local function posed(body, transform)
	local out = { [ROOT] = CFrame.new() }
	for _, j in ipairs(body.joints) do
		local t = transform and transform(j[1])
		local from = out[j[2]] * j[3]
		if t then from = from * t end
		out[j[1]] = from * j[4]:Inverse()
	end
	return out
end
R15ToR6.Posed = posed

--=====================================================================
-- THE SOURCE
--=====================================================================

local function bounce(a)
	if a < 1 / 2.75 then return 7.5625 * a * a end
	if a < 2 / 2.75 then a = a - 1.5 / 2.75 return 7.5625 * a * a + 0.75 end
	if a < 2.5 / 2.75 then a = a - 2.25 / 2.75 return 7.5625 * a * a + 0.9375 end
	a = a - 2.625 / 2.75
	return 7.5625 * a * a + 0.984375
end

-- Each as it gathers speed (In), as TweenService has them.
local function elastic(a, period)
	if a <= 0 or a >= 1 then return a end
	return -2 ^ (10 * (a - 1)) * math.sin((a - 1 - period / 4) * 2 * math.pi / period)
end
local GATHERING = {
	Cubic = function(a) return a * a * a end,
	CubicV2 = function(a) return a * a * a end,
	Bounce = function(a) return 1 - bounce(1 - a) end,
	Elastic = elastic,
}
local TURNED = { In = "Out", Out = "In" }

-- How far along from one key to the next at `a` of the time between, as Roblox
-- plays it: the old Cubic runs the other way about from its name, and Constant
-- jumps at once (In), half way (InOut) or at the next key (Out).
function R15ToR6.Ease(a, style, dir)
	if style == "Constant" then
		if dir == "In" then return 1 end
		return a >= (dir == "InOut" and 0.5 or 1) and 1 or 0
	end
	local f = GATHERING[style]
	if not f then return a end
	if style == "Cubic" then dir = TURNED[dir] or dir end
	if dir == "In" then return f(a, 0.3) end
	if dir == "Out" then return 1 - f(1 - a, 0.3) end
	if a < 0.5 then return f(2 * a, 0.45) / 2 end
	return 1 - f(2 - 2 * a, 0.45) / 2
end

local function nameOf(item) return type(item) == "string" and item or (item and item.Name) or nil end

local function markTo(marks, seen, t, name, value, keyframe)
	local key = ("%.4f %s %s"):format(t, name, tostring(keyframe))
	if seen[key] then return end
	seen[key] = true
	table.insert(marks, { t = t, name = name, value = value or "", keyframe = keyframe })
end

local function readKeyframes(kfs, hangs)
	local tracks, marks, times, seen, length = {}, {}, {}, {}, 0
	local function walk(pose, t)
		for _, child in ipairs(pose:GetChildren()) do
			if child:IsA("Pose") then
				if pose:IsA("Pose") then hangs[child.Name] = pose.Name end
				if child.Weight > 0 then
					tracks[child.Name] = tracks[child.Name] or {}
					table.insert(tracks[child.Name], { t = t, cf = child.CFrame, style = nameOf(child.EasingStyle), dir = nameOf(child.EasingDirection) })
				end
				walk(child, t)
			end
		end
	end
	for _, kf in ipairs(kfs:GetKeyframes()) do
		walk(kf, kf.Time)
		table.insert(times, kf.Time)
		length = math.max(length, kf.Time)
		for _, m in ipairs(kf:GetMarkers()) do markTo(marks, seen, kf.Time, m.Name, m.Value) end
		if kf.Name ~= "Keyframe" and kf.Name ~= "" then markTo(marks, seen, kf.Time, kf.Name, "", true) end
	end
	for _, track in pairs(tracks) do
		table.sort(track, function(a, b) return a.t < b.t end)
	end
	return tracks, marks, times, length
end

local function readCurves(clip, hangs)
	local tracks, marks, times, seen, length = {}, {}, {}, {}, 0
	local function key(t)
		table.insert(times, t)
		length = math.max(length, t)
	end
	local function keysOf(curve)
		if curve:IsA("RotationCurve") or curve:IsA("FloatCurve") then
			for _, k in ipairs(curve:GetKeys()) do key(k.Time) end
			return #curve:GetKeys() > 0
		end
		local any = false
		for _, c in ipairs(curve:GetChildren()) do
			if c:IsA("FloatCurve") and keysOf(c) then any = true end
		end
		return any
	end
	local function walk(folder)
		for _, child in ipairs(folder:GetChildren()) do
			if child:IsA("Folder") then
				if folder ~= clip then hangs[child.Name] = folder.Name end
				local place, turn = child:FindFirstChild("Position"), child:FindFirstChild("Rotation")
				if place and not (place:IsA("Vector3Curve") and keysOf(place)) then place = nil end
				if turn and not ((turn:IsA("EulerRotationCurve") or turn:IsA("RotationCurve")) and keysOf(turn)) then turn = nil end
				if place or turn then
					local quaternions = turn and turn:IsA("RotationCurve")
					tracks[child.Name] = function(t)
						local cf = CFrame.new()
						if place then
							local v = place:GetValueAtTime(t)
							cf = CFrame.new(v[1] or 0, v[2] or 0, v[3] or 0)
						end
						if turn then
							local r = quaternions and turn:GetValueAtTime(t) or not quaternions and turn:GetRotationAtTime(t)
							if r then cf = cf * r end
						end
						return cf
					end
				end
				walk(child)
			elseif child:IsA("MarkerCurve") then
				for _, m in ipairs(child:GetMarkers()) do
					markTo(marks, seen, m.Time, child.Name, m.Value)
					length = math.max(length, m.Time)
				end
			end
		end
	end
	walk(clip)
	return tracks, marks, times, length
end

-- What is in an AnimationClip. nil, why: when it is not an R15 one.
function R15ToR6.Read(source)
	local curves = source:IsA("CurveAnimation")
	if not curves and not source:IsA("KeyframeSequence") then return nil, "that is a " .. source.ClassName .. ", not an animation" end
	local read, hangs = curves and readCurves or readKeyframes, {}
	local tracks, marks, times, length = read(source, hangs)
	local parts, bodys = 0, { [ROOT] = true }
	for _, body in ipairs({ R15ToR6.StandardR15(), R15ToR6.StandardR6() }) do
		for _, j in ipairs(body.joints) do bodys[j[1]] = true end
	end
	for _, j in ipairs(R15ToR6.StandardR15().joints) do
		if tracks[j[1]] and j[1] ~= "Head" then parts = parts + 1 end
	end
	local others = {}
	for part in pairs(tracks) do
		-- (And whatever one hangs from, down to a body's.)
		while not bodys[part] and not others[part] do
			others[part] = hangs[part] or ROOT
			part = others[part]
		end
	end
	if parts == 0 then
		if tracks.Torso or tracks["Left Arm"] or tracks["Right Arm"] or tracks["Left Leg"] or tracks["Right Leg"] then
			return nil, "it is an R6 animation already"
		elseif not tracks.Head then
			return nil, "nothing in it moves an R15 body"
		end
	end
	table.sort(times)
	return { name = source.Name, loop = source.Loop, priority = source.Priority, length = length, times = times, tracks = tracks, marks = marks, others = others }
end

-- A part's joint at time t, or nil: nothing in the clip moves it.
function R15ToR6.Sample(clip, part, t)
	local track = clip.tracks[part]
	if not track then return nil end
	if type(track) == "function" then return track(t) end
	local n = #track
	if t <= track[1].t then return track[1].cf end
	if t >= track[n].t then return track[n].cf end
	local lo, hi = 1, n
	while hi - lo > 1 do
		local mid = math.floor((lo + hi) / 2)
		if track[mid].t <= t then lo = mid else hi = mid end
	end
	local a, b = track[lo], track[hi]
	if b.t <= a.t then return b.cf end
	return a.cf:Lerp(b.cf, R15ToR6.Ease((t - a.t) / (b.t - a.t), a.style, a.dir))
end

--=====================================================================
-- ONE BODY OVER THE OTHER
--=====================================================================

-- The least turn that takes one direction to another; right round, about `side`
-- (an elbow's and a knee's own axis).
local function turnTo(a, b, side)
	local dot = math.max(-1, math.min(1, a:Dot(b)))
	local axis = a:Cross(b)
	if axis.Magnitude < 1e-6 then
		if dot > 0 then return CFrame.new() end
		axis = side - a * side:Dot(a)
	end
	return CFrame.fromAxisAngle(axis.Unit, math.acos(dot))
end

-- How far a turn turns about `axis` (radians), whatever else it does.
local function twistAbout(turn, axis)
	local about, angle = turn:ToAxisAngle()
	local along, w = about:Dot(axis) * math.sin(angle / 2), math.cos(angle / 2)
	if math.abs(along) < 1e-9 and math.abs(w) < 1e-9 then return 0 end
	local t = 2 * math.atan2(along, w)
	if t > math.pi then t = t - 2 * math.pi elseif t < -math.pi then t = t + 2 * math.pi end
	return t
end

local function bottom(cf, size) return cf * V3(0, -size.Y / 2, 0) end

local LIMBS = {}
for _, side in ipairs({ "Left", "Right" }) do
	table.insert(LIMBS, { part = side .. " Arm", upper = side .. "UpperArm", lower = side .. "LowerArm", tip = side .. "Hand" })
	table.insert(LIMBS, { part = side .. " Leg", upper = side .. "UpperLeg", lower = side .. "LowerLeg", tip = side .. "Foot", leg = true })
end

-- Which R15 parts each R6 one is made from.
local MADE_FROM = { Torso = { "LowerTorso", "UpperTorso" }, Head = { "Head" } }
for _, l in ipairs(LIMBS) do MADE_FROM[l.part] = { l.upper, l.lower, l.tip } end

-- The R6 part in place of each R15 one.
local INSTEAD = {}
for part, from in pairs(MADE_FROM) do
	for _, p in ipairs(from) do INSTEAD[p] = part end
end

-- The parts asked for, by what they are called in opts.parts.
R15ToR6.GROUPS = { "Body", "Head", "Arms", "Legs" }
local GROUP_OF = { Torso = "Body", Head = "Head", ["Left Arm"] = "Arms", ["Right Arm"] = "Arms", ["Left Leg"] = "Legs", ["Right Leg"] = "Legs" }

local function jointOf(body, part)
	for _, j in ipairs(body.joints) do if j[1] == part then return j end end
end

-- The way a trunk stands: from the hips to the neck, its right side the
-- average of its two halves'.
local function trunk(hips, neck, lower, upper)
	local up = (neck - hips).Unit
	local right = lower.RightVector + upper.RightVector
	right = right - up * right:Dot(up)
	if right.Magnitude < 1e-3 then
		right = lower.RightVector - up * lower.RightVector:Dot(up)
		if right.Magnitude < 1e-3 then right = lower.LookVector:Cross(up) end
	end
	right = right.Unit
	return CFrame.fromMatrix((hips + neck) / 2, right, up, right:Cross(up))
end

-- opts: arms, legs (studs they slide at most), parts ({ Body = false, ... }:
-- left out).
function R15ToR6.Set(r15, r6, opts)
	r15, r6, opts = r15 or R15ToR6.StandardR15(), r6 or R15ToR6.StandardR6(), opts or {}
	local set = { r15 = r15, r6 = r6, parts = opts.parts or {} }
	local a, b = posed(r15), posed(r6)
	set.rest15, set.rest6 = a, b
	set.hipL, set.hipR = jointOf(r15, "LeftUpperLeg")[3].Position, jointOf(r15, "RightUpperLeg")[3].Position
	set.neck = jointOf(r15, "Head")[3].Position
	set.trunk = trunk(a.LowerTorso * ((set.hipL + set.hipR) / 2), a.UpperTorso * set.neck, a.LowerTorso, a.UpperTorso)
	set.limbs = {}
	for _, l in ipairs(LIMBS) do
		local j15, j6 = jointOf(r15, l.upper), jointOf(r6, l.part)
		local tip15 = bottom(a[l.tip], r15.sizes[l.tip])
		local size = r6.sizes[l.part]
		local tip6 = bottom(b[l.part], size)
		-- Down the middle of the limb, from level with its joint: `top15`, on
		-- the upper arm (thigh).
		local elbow = a[l.upper] * jointOf(r15, l.lower)[3].Position
		local axis = (tip15 - elbow).Unit
		local top15 = elbow + axis * (a[j15[2]] * j15[3].Position - elbow):Dot(axis)
		local limb = { l = l, joint = j6, axis = axis, tip15 = tip15, tip6 = tip6, rest = tip15 - top15 }
		limb.slide = l.leg and (opts.legs or R15ToR6.LEGS) or not l.leg and (opts.arms or R15ToR6.ARMS)
		limb.top15 = a[l.upper]:PointToObjectSpace(top15)
		limb.top = V3(0, l.leg and size.Y / 2 or j6[4].Position.Y, 0)
		limb.length = (tip6 - b[l.part] * limb.top).Magnitude
		-- Where its top is: a leg's, on the torso (it swings from the middle of
		-- it, as an R15 one does, not from its outer edge, where an R6 hip is);
		-- an arm's, from its joint, turned as the upper arm is.
		local top6 = b[l.part] * limb.top
		limb.hang6 = b.Torso:PointToObjectSpace(top6)
		limb.beside = top6 - (b.Torso * j6[3]).Position
		table.insert(set.limbs, limb)
		-- Studs of one body in the other's: by how long their legs are.
		if l.leg then set.scale = limb.length / limb.rest.Magnitude end
	end
	return set
end

local function smooth(x, lo, hi)
	local t = math.max(0, math.min(1, (x - lo) / (hi - lo)))
	return t * t * (3 - 2 * t)
end

-- Both bodies at time t of the clip, and the R6 one's joints.
function R15ToR6.At(set, clip, t)
	local r15 = posed(set.r15, function(part) return R15ToR6.Sample(clip, part, t) end)
	local rest15, rest6 = set.rest15, set.rest6
	-- How a part is turned from how it stands at rest.
	local turned = {}
	for part, cf in pairs(r15) do turned[part] = cf.Rotation * rest15[part].Rotation:Inverse() end
	local r6, pose = { [ROOT] = CFrame.new() }, {}
	local function put(joint, cf)
		r6[joint[1]] = cf
		pose[joint[1]] = (r6[joint[2]] * joint[3]):Inverse() * cf * joint[4]
	end

	local now = trunk(r15.LowerTorso * ((set.hipL + set.hipR) / 2), r15.UpperTorso * set.neck, r15.LowerTorso, r15.UpperTorso)
	local turn = now.Rotation * set.trunk.Rotation:Inverse()
	local middle = rest6.Torso.Position + (now.Position - set.trunk.Position) * set.scale
	put(jointOf(set.r6, "Torso"), CFrame.new(middle) * turn * rest6.Torso.Rotation)

	-- A part on its joint, turned as `rotation` says.
	local function hung(joint, rotation)
		local from = r6[joint[2]] * joint[3]
		return from * (from.Rotation:Inverse() * rotation * joint[4].Rotation) * joint[4]:Inverse()
	end
	local neck = jointOf(set.r6, "Head")
	put(neck, hung(neck, turned.Head * rest6.Head.Rotation))

	for _, limb in ipairs(set.limbs) do
		local l = limb.l
		local tip = bottom(r15[l.tip], set.r15.sizes[l.tip])
		local reach, full = tip - r15[l.upper] * limb.top15, limb.rest.Magnitude
		if l.leg then
			reach, full = limb.tip6 + (tip - limb.tip15) * set.scale - r6.Torso * limb.hang6, limb.length
		end
		-- Where it would point with nothing below it bent, and where it does.
		local straight = turned[l.upper] * limb.rest
		local far = reach.Magnitude / full
		local way = straight.Unit
		-- (With the hand all but on the shoulder, where it is from there says
		-- nothing: the upper arm does.)
		local trust = smooth(far, 0.02, 0.1)
		if trust > 0 then
			local mix = way * (1 - trust) + reach.Unit * trust
			if mix.Magnitude > 1e-3 then way = mix.Unit end
		end
		local twist = twistAbout(turned[l.upper]:Inverse() * turned[l.lower], limb.axis) + twistAbout(turned[l.lower]:Inverse() * turned[l.tip], limb.axis)
		local rotation = CFrame.fromAxisAngle(way, twist) * turnTo(straight.Unit, way, turned[l.upper].RightVector) * turned[l.upper] * rest6[l.part].Rotation
		local top = l.leg and r6.Torso * limb.hang6 or (r6.Torso * limb.joint[3]).Position + turned[l.upper] * limb.beside
		local cf = hung(limb.joint, rotation)
		put(limb.joint, cf + (top - cf * limb.top) - way * math.min(limb.slide, math.max(0, 1 - far) * limb.length))
	end
	for part in pairs(clip.others) do pose[part] = R15ToR6.Sample(clip, part, t) end
	return { r15 = r15, r6 = r6, pose = pose }
end

-- The parts the animation will move: those of the R6 body made from something
-- it moves, and asked for; and the others hanging from those asked for.
function R15ToR6.Moves(set, clip)
	local out = {}
	for part, from in pairs(MADE_FROM) do
		if set.parts[GROUP_OF[part]] ~= false then
			for _, p in ipairs(from) do if clip.tracks[p] then out[part] = true end end
		end
	end
	for part in pairs(clip.others) do
		local on = part
		while clip.others[on] do on = clip.others[on] end
		if clip.tracks[part] and set.parts[GROUP_OF[INSTEAD[on] or on]] ~= false then out[part] = true end
	end
	return out
end

-- The R6 body as it will be with that: what is not moved, at rest.
function R15ToR6.Played(set, clip, pose)
	local moves = R15ToR6.Moves(set, clip)
	return posed(set.r6, function(part) return moves[part] and pose[part] or nil end)
end

--=====================================================================
-- ITS KEYFRAMES
--=====================================================================

-- How far apart two poses of a joint are, against what is let go (over 1: too
-- far).
local function apart(a, b)
	local _, angle = (a:Inverse() * b):ToAxisAngle()
	angle = math.abs(angle)
	if angle > math.pi then angle = 2 * math.pi - angle end
	return math.max(math.deg(angle) / R15ToR6.DEGREES, (a.Position - b.Position).Magnitude / R15ToR6.STUDS)
end

-- { { t, pose = { [part] = CFrame }, marks = { ... } }, ... }, and how many
-- moments it was read at. Every key of the source and FPS a second between,
-- less those the rest already give.
function R15ToR6.Frames(set, clip)
	local moves = R15ToR6.Moves(set, clip)
	local want, times = {}, {}
	local function add(t)
		t = math.max(0, math.min(clip.length, t))
		local key = math.floor(t * 10000 + 0.5)
		if not want[key] then
			want[key] = true
			table.insert(times, t)
		end
	end
	add(0)
	add(clip.length)
	for _, t in ipairs(clip.times) do add(t) end
	for i = 1, math.floor(clip.length * R15ToR6.FPS) do add(i / R15ToR6.FPS) end
	for _, m in ipairs(clip.marks) do add(m.t) end
	-- (A Constant key jumps to the next one in no time at all.)
	for _, track in pairs(clip.tracks) do
		if type(track) == "table" then
			for i = 1, #track - 1 do
				local a, b = track[i], track[i + 1]
				if a.style == "Constant" then
					local jump = a.dir == "In" and a.t or a.dir == "InOut" and (a.t + b.t) / 2 or b.t
					add(jump - 0.002)
					add(jump)
				end
			end
		end
	end
	table.sort(times)
	local all, parts = {}, {}
	for part in pairs(moves) do table.insert(parts, part) end
	for i, t in ipairs(times) do
		local pose = R15ToR6.At(set, clip, t).pose
		local f = { t = t, pose = {}, marks = {} }
		for _, part in ipairs(parts) do f.pose[part] = pose[part] end
		all[i] = f
	end
	local keep = { [1] = true, [#all] = true }
	for _, m in ipairs(clip.marks) do
		for i, f in ipairs(all) do
			if math.abs(f.t - m.t) < 1e-4 then
				table.insert(f.marks, m)
				keep[i] = true
				break
			end
		end
	end
	local function thin(from, to)
		if to - from < 2 then return end
		local a, b, worst, where = all[from], all[to], 1, nil
		for i = from + 1, to - 1 do
			local f = all[i]
			local x = (f.t - a.t) / (b.t - a.t)
			for _, part in ipairs(parts) do
				local d = apart(a.pose[part]:Lerp(b.pose[part], x), f.pose[part])
				if d > worst then worst, where = d, i end
			end
		end
		if where then
			keep[where] = true
			thin(from, where)
			thin(where, to)
		end
	end
	local last = 1
	for i = 2, #all do
		if keep[i] then
			thin(last, i)
			last = i
		end
	end
	local out = {}
	for i, f in ipairs(all) do if keep[i] then table.insert(out, f) end end
	return out, #all
end

function R15ToR6.Build(frames, clip, name)
	local kfs = Instance.new("KeyframeSequence")
	kfs.Name, kfs.Loop, kfs.Priority = name or clip.name, clip.loop, clip.priority
	for _, f in ipairs(frames) do
		local kf = Instance.new("Keyframe")
		kf.Time = f.t
		for _, m in ipairs(f.marks) do
			if m.keyframe then
				kf.Name = m.name
			else
				local marker = Instance.new("KeyframeMarker")
				marker.Name, marker.Value = m.name, m.value
				kf:AddMarker(marker)
			end
		end
		-- (A pose of no weight is only there to hold what is under it.)
		local made = {}
		local function pose(part)
			if made[part] then return made[part] end
			local p, on = Instance.new("Pose"), clip.others[part]
			made[part] = p
			p.Name = part
			if f.pose[part] then p.CFrame, p.Weight = f.pose[part], 1 else p.Weight = 0 end
			if on then on = INSTEAD[on] or on elseif part ~= ROOT then on = part == "Torso" and ROOT or "Torso" end
			p.Parent = on and pose(on) or kf
			return p
		end
		pose("Torso")
		for part in pairs(f.pose) do pose(part) end
		kf.Parent = kfs
	end
	return kfs
end

return R15ToR6
