-- tools/test_r15skin.lua: an R15 body laid over an R6 one, live (GlacierModules/
-- R15Skin, the real one), outside Roblox, on stand-ins: hands and feet where the
-- R6 ones are, elbows and knees bending the right way, nothing coming apart at a
-- joint, a slim body's arms at its own sides, the avatar's own animation where it
-- is asked for, and what it plays at each speed. Run by tools/check_place.py;
-- prints FAIL: lines.
--
--   lua5.1 tools/test_r15skin.lua <repo root>

local root = arg[1] or "."
local bad, n = 0, 0
local function check(ok, what) n = n + 1 if not ok then bad = bad + 1 print("FAIL: " .. what) end end

--=====================================================================
-- STAND-INS: Vector3, CFrame
--=====================================================================
local setmetatable, getmetatable = setmetatable, getmetatable
local V = {}
local function vec(x, y, z) return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0 }, V) end
Vector3 = { new = vec }
V.__index = function(v, k)
	if k == "Magnitude" then return math.sqrt(v.X ^ 2 + v.Y ^ 2 + v.Z ^ 2) end
	if k == "Unit" then return v / v.Magnitude end
	return V[k]
end
V.__add = function(a, b) return setmetatable({ X = a.X + b.X, Y = a.Y + b.Y, Z = a.Z + b.Z }, V) end
V.__sub = function(a, b) return setmetatable({ X = a.X - b.X, Y = a.Y - b.Y, Z = a.Z - b.Z }, V) end
V.__mul = function(a, k) return setmetatable({ X = a.X * k, Y = a.Y * k, Z = a.Z * k }, V) end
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
-- (Written out: nearly all the time these tests take is spent here.)
C.__mul = function(a, o)
	local p, r, u, b = a.Position, a.RightVector, a.UpVector, a.b
	local rx, ry, rz, ux, uy, uz, bx, by, bz = r.X, r.Y, r.Z, u.X, u.Y, u.Z, b.X, b.Y, b.Z
	local function turned(v, px, py, pz)
		local x, y, z = v.X, v.Y, v.Z
		return setmetatable({ X = px + (rx * x + ux * y + bx * z), Y = py + (ry * x + uy * y + by * z), Z = pz + (rz * x + uz * y + bz * z) }, V)
	end
	if getmetatable(o) == V then return turned(o, p.X, p.Y, p.Z) end
	return cf(turned(o.Position, p.X, p.Y, p.Z), turned(o.RightVector, 0, 0, 0), turned(o.UpVector, 0, 0, 0), turned(o.b, 0, 0, 0))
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

function CFrame.Angles(x, y, z)
	return CFrame.fromAxisAngle(X, x) * CFrame.fromAxisAngle(Y, y) * CFrame.fromAxisAngle(Z, z)
end
function C.VectorToObjectSpace(c, v) return c.Rotation:Inverse() * v end
Instance = { new = function() error("no instances here") end }

local M = dofile(root .. "/src/ReplicatedStorage/GlacierModules/R15Skin.luau")
local Std = dofile(root .. "/plugin/R15ToR6.luau")

--=====================================================================
-- THE TWO BODIES
--=====================================================================
local function jointsOf(body)
	local out = {}
	for _, j in ipairs(body.joints) do out[j[1]] = { from = j[2], C0 = j[3], C1 = j[4], Transform = CFrame.new() } end
	return out
end
local function bodies(change)
	local r15, r6 = Std.StandardR15(), Std.StandardR6()
	local a, b = jointsOf(r6), jointsOf(r15)
	if change then change(b, r15.sizes) end
	return M.RigOf(a, r6.sizes, b, r15.sizes), a, b, r6.sizes, r15.sizes
end
-- Where every part of a body is, from its joints.
local function where(joints, order)
	local at = { HumanoidRootPart = CFrame.new() }
	for _, name in ipairs(order) do
		local j = joints[name]
		at[name] = at[j.from] * j.C0 * j.Transform * j.C1:Inverse()
	end
	return at
end
local function angleOf(c) local _, a = c:ToAxisAngle() return math.deg(math.abs(a)) end
-- An R6 joint moved so that its part turns by `turn` about its joint and slides by `by`, in the torso's space.
local function set(joint, turn, by)
	joint.Transform = joint.C0.Rotation:Inverse() * ((by and CFrame.new(by) or CFrame.new()) * turn) * joint.C0.Rotation
end
local function tip(cf, size) return cf * vec(0, -size.Y / 2, 0) end
local function look(joints6, joints15) return where(joints6, M.R6_PARTS), where(joints15, M.PARTS) end

if (arg and arg[2] or select(2, ...)) == "dump" then return { M = M, bodies = bodies, set = set, rot = rot, look = look, vec = vec, X = X, Y = Y, Z = Z } end

-- (What each joint is let slide: a shoulder gives for a gun.)
local function whole(joints15, slack, what)
	for _, name in ipairs(M.PARTS) do
		local slid = joints15[name].Transform.Position.Magnitude
		local may = (name:find("UpperArm") and slack or 0.02)
		if name == "LowerTorso" then may = 9 end
		check(slid <= may, ("%s: %s comes away from its joint by %.3f"):format(what, name, slid))
	end
end

-- AT REST: as the R15 body stands, but for arms that hang a little bent.
do
	local rig, a, b, s6, s15 = bodies()
	M.Pose(rig, {})
	local at6, at = look(a, b)
	whole(b, 0.02, "at rest")
	check((at.LowerTorso.Position - vec(0, -0.8, 0)).Magnitude < 1e-3, "at rest its hips are where they belong")
	check((at.Head.Position - at6.Head.Position).Magnitude < 0.05, "at rest its head is where the R6 one is")
	for _, side in ipairs({ "Left", "Right" }) do
		check((tip(at[side .. "Foot"], s15[side .. "Foot"]) - tip(at6[side .. " Leg"], s6[side .. " Leg"])).Magnitude < 0.03, side .. " foot on the floor")
		local hand = tip(at[side .. "Hand"], s15[side .. "Hand"]) - tip(at6[side .. " Arm"], s6[side .. " Arm"])
		check(hand.Magnitude < 0.25, ("%s hand by its side, %.2f off"):format(side, hand.Magnitude))
		local elbow = at[side .. "LowerArm"] * vec(0, 0.259, 0)
		check(elbow.Z > 0.05 and elbow.Z < 0.3, ("%s elbow a little bent, behind (%.2f)"):format(side, elbow.Z))
	end
end

-- EVERY WAY AN ARM CAN POINT, holding a gun: the hand on it, turned as the R6 one is.
do
	local rig, a, b, s6, s15 = bodies()
	for pitch = -40, 140, 15 do
		for _, across in ipairs({ -50, -20, 0, 25, 60 }) do
			for _, back in ipairs({ 0, 0.3, 0.7 }) do
				local at0 = rot(X, pitch) * rot(Z, across)
				set(a["Right Arm"], at0, at0.UpVector * back)
				set(a["Left Arm"], at0, at0.UpVector * back)
				M.Pose(rig, { grip = 1 })
				local at6, at = look(a, b)
				for _, side in ipairs({ "Left", "Right" }) do
					local off = (tip(at[side .. "Hand"], s15[side .. "Hand"]) - tip(at6[side .. " Arm"], s6[side .. " Arm"])).Magnitude
					check(off < (side == "Right" and 0.03 or 0.3), ("%s hand off the gun by %.3f (pitch %d, across %d, back %.1f)"):format(side, off, pitch, across, back))
				end
				local turned = angleOf(at.RightHand.Rotation:Inverse() * at6["Right Arm"].Rotation)
				check(turned < 0.5, ("right hand turned %.1f from the gun"):format(turned))
				whole(b, 0.46, ("aiming %d %d %.1f"):format(pitch, across, back))
			end
		end
	end
end

-- AIMING STRAIGHT AHEAD, the arms drawn back into the shoulders: elbows hang down.
do
	local rig, a, b = bodies()
	for _, side in ipairs({ "Left", "Right" }) do set(a[side .. " Arm"], rot(X, 90), vec(0, 0, 0.7)) end
	M.Pose(rig, { grip = 1 })
	local _, at = look(a, b)
	for _, side in ipairs({ "Left", "Right" }) do
		local hand, chest = at[side .. "Hand"].Position, at[side .. "UpperArm"].Position
		local elbow = at[side .. "LowerArm"] * vec(0, 0.259, 0)
		check(elbow.Y < math.min(hand.Y, 0.6) - 0.3, ("%s elbow below the gun (%.2f under %.2f)"):format(side, elbow.Y, hand.Y))
		check(hand.Z < chest.Z, side .. " hand ahead of the shoulder")
	end
end

-- A CROUCH: the torso lower, the legs pushed up into it. Knees forward, feet flat on the floor.
do
	local rig, a, b, s6, s15 = bodies()
	a.Torso.Transform = a.Torso.C0.Rotation:Inverse() * CFrame.new(0, -1.1, 0) * a.Torso.C0.Rotation
	for _, side in ipairs({ "Left", "Right" }) do set(a[side .. " Leg"], rot(X, 8), vec(0, 1.1, 0)) end
	M.Pose(rig, {})
	local at6, at = look(a, b)
	whole(b, 0.02, "crouched")
	for _, side in ipairs({ "Left", "Right" }) do
		local knee = at[side .. "LowerLeg"] * vec(0, 0.379, 0)
		local foot, foot6 = tip(at[side .. "Foot"], s15[side .. "Foot"]), tip(at6[side .. " Leg"], s6[side .. " Leg"])
		check(knee.Z < foot.Z - 0.4 and knee.Z < at.LowerTorso.Position.Z - 0.4, ("%s knee forward (%.2f)"):format(side, knee.Z))
		check(math.abs(foot.Y - foot6.Y) < 0.05, side .. " foot on the floor, crouched")
		check(at[side .. "Foot"].UpVector.Y > 0.99, side .. " foot flat")
	end
end

-- MID-STEP: a foot picked up comes up, toes down, its knee bent.
do
	local rig, a, b, _, s15 = bodies()
	set(a["Left Leg"], rot(X, 20))
	M.Pose(rig, {})
	local _, low = look(a, b)
	M.Pose(rig, { lift = { Left = 0.4 } })
	local _, up = look(a, b)
	check(tip(up.LeftFoot, s15.LeftFoot).Y > tip(low.LeftFoot, s15.LeftFoot).Y + 0.25, "the lifted foot comes up")
	check((up.RightFoot.Position - low.RightFoot.Position).Magnitude < 1e-6, "the other stays")
	whole(b, 0.02, "mid-step")
end

-- LYING FLAT, TURNED ANY WAY: still whole, still on the R6 body.
do
	local rig, a, b, s6, s15 = bodies()
	for i = 1, 60 do
		math.randomseed(i)
		local function r(d) return (math.random() * 2 - 1) * d end
		a.Torso.Transform = a.Torso.C0.Rotation:Inverse() * CFrame.new(r(0.5), r(1), r(0.5)) * rot(X, r(100)) * rot(Y, r(180)) * rot(Z, r(40)) * a.Torso.C0.Rotation
		a.Head.Transform = CFrame.Angles(r(0.6), r(0.6), r(0.6))
		for _, side in ipairs({ "Left", "Right" }) do
			set(a[side .. " Arm"], rot(X, r(150)) * rot(Z, r(70)) * rot(Y, r(50)))
			set(a[side .. " Leg"], rot(X, r(90)) * rot(Z, r(30)))
		end
		M.Pose(rig, { grip = i % 2 })
		local at6, at = look(a, b)
		whole(b, 0.46, "pose " .. i)
		check(angleOf(at.Head.Rotation:Inverse() * at6.Head.Rotation) < 0.1, "head turned as the R6 one, pose " .. i)
		check((at.Head.Position - at6.Head.Position).Magnitude < 0.75, "head on the neck, pose " .. i)
		for _, side in ipairs({ "Left", "Right" }) do
			local off = (tip(at[side .. "Foot"], s15[side .. "Foot"]) - tip(at6[side .. " Leg"], s6[side .. " Leg"])).Magnitude
			check(off < 0.5, ("%s foot %.2f off, pose %d"):format(side, off, i))
		end
	end
end

-- ANOTHER BUILD: narrow shoulders, short arms, longer legs.
do
	local rig, a, b, s6, s15 = bodies(function(j, sizes)
		for _, s in ipairs({ { "Left", -1 }, { "Right", 1 } }) do
			j[s[1] .. "UpperArm"].C0 = CFrame.new(0.7 * s[2], 0.5, 0)
			j[s[1] .. "UpperArm"].C1 = CFrame.new(-0.3 * s[2], 0.35, 0)
			j[s[1] .. "LowerLeg"].C0 = CFrame.new(0, -0.6, 0)
		end
	end)
	M.Pose(rig, {})
	local at6, at = look(a, b)
	check(math.abs(at.RightHand.Position.X - 1.0) < 0.05, ("a slim body's hand by its own side (%.2f)"):format(at.RightHand.Position.X))
	check(math.abs(tip(at.RightFoot, s15.RightFoot).Y + 3) < 0.03, "longer legs still end on the floor")
	set(a["Right Arm"], rot(X, 90), vec(0, 0, 0.6))
	M.Pose(rig, { grip = 1 })
	at6, at = look(a, b)
	check((tip(at.RightHand, s15.RightHand) - tip(at6["Right Arm"], s6["Right Arm"])).Magnitude < 0.03, "and its hand is on the gun")
end

--=====================================================================
-- THE AVATAR'S OWN ANIMATION
--=====================================================================
do
	local rig, a, b = bodies()
	local function animate()
		for _, name in ipairs(M.PARTS) do b[name].Transform = CFrame.Angles(0.2, 0, 0) end
	end
	set(a["Right Arm"], rot(X, 90), vec(0, 0, 0.6))
	animate()
	M.Pose(rig, { own = { legs = 1, waist = 1, arms = 1 } })
	for _, name in ipairs(M.PARTS) do
		if name ~= "Head" and name ~= "LowerTorso" then
			check(angleOf(b[name].Transform:Inverse() * CFrame.Angles(0.2, 0, 0)) < 0.01, name .. " is the avatar's own")
		end
	end
	check(angleOf(where(b, M.PARTS).Head.Rotation) < 0.01, "but it looks where the player does")
	-- ITS HEAD TOO: as the avatar holds it, turned up or down with where the player looks.
	local function animateHead(x, y)
		for _, name in ipairs(M.PARTS) do b[name].Transform = CFrame.new() end
		b.UpperTorso.Transform = CFrame.Angles(0.1, 0, 0)
		b.Head.Transform = CFrame.Angles(x, y, 0)
	end
	for _, up in ipairs({ 0, 0.7, -0.9 }) do
		for _, turned in ipairs({ 0, 0.4, -0.3 }) do
			set(a.Head, CFrame.Angles(up, 0, 0) * rot(Y, 25))        -- (the look, over an R6 animation of the head)
			animateHead(0.15, turned)
			M.Pose(rig, { look = up, own = { legs = 1, waist = 1, arms = 1, head = 1 } })
			local got, want = where(b, M.PARTS).Head.Rotation, CFrame.Angles(up, 0, 0) * CFrame.Angles(0.25, turned, 0)
			check(angleOf(got:Inverse() * want) < 0.1, ("looking %.1f, its own head %.1f: %.2f off"):format(up, turned, angleOf(got:Inverse() * want)))
			-- (A frame Roblox leaves out: the same again.)
			M.Pose(rig, { look = up, own = { legs = 1, waist = 1, arms = 1, head = 1 } })
			check(angleOf(where(b, M.PARTS).Head.Rotation:Inverse() * want) < 0.1, "and a frame later")
			-- Something in the hands: the R6 head, and some of the avatar's on it.
			animateHead(0, turned)
			M.Pose(rig, { look = up, grip = 1, own = { legs = 1, waist = 0, arms = 0, head = 0, nod = 0.5 } })
			local six = where(a, M.R6_PARTS).Head.Rotation
			local off = angleOf(where(b, M.PARTS).Head.Rotation:Inverse() * six)
			local much = angleOf(CFrame.Angles(0.1, 0, 0) * CFrame.Angles(0, turned, 0)) / 2
			check(math.abs(off - much) < 0.6, ("half of it over the weapon's: %.1f of %.1f degrees"):format(off, much))
			animateHead(0, turned)
			M.Pose(rig, { look = up, own = { legs = 1, waist = 0, arms = 0 } })
			check(angleOf(where(b, M.PARTS).Head.Rotation:Inverse() * six) < 0.1, "none of it when it is not to be seen")
		end
	end
	set(a.Head, CFrame.new())
	-- A gun in hand: the legs its own, the arms the engine's.
	animate()
	M.Pose(rig, { grip = 1, own = { legs = 1, waist = 0, arms = 0 } })
	local at6, at = look(a, b)
	check(angleOf(b.LeftLowerLeg.Transform:Inverse() * CFrame.Angles(0.2, 0, 0)) < 0.01, "legs its own with a gun")
	check((at.RightHand.Position - at6["Right Arm"] * vec(0, -0.85, 0)).Magnitude < 0.05, "and the hand on the gun")
	check(angleOf(at.UpperTorso.Rotation) < 0.01, "the chest where it aims")
	-- Part way, and turned.
	animate()
	M.Pose(rig, { own = { legs = 0.5, waist = 0, arms = 0 } })
	local half = angleOf(b.LeftLowerLeg.Transform)
	check(half < 9, ("half way there is not all the way (%.1f)"):format(half))
	animate()
	M.Pose(rig, { grip = 1, own = { legs = 1, waist = 0, arms = 0 }, turn = 0.8 })
	at = where(b, M.PARTS)
	check(at.LowerTorso.LookVector.X < -0.6, "hips turned to the left")
	check(angleOf(at.UpperTorso.Rotation) < 0.01, "and the chest is not")
	whole(b, 0.46, "hips turned")
end

do
	local turn, way = M.Way(0, -10)
	check(math.abs(turn) < 1e-6 and way == 1, "straight ahead")
	turn, way = M.Way(0, 10)
	check(math.abs(turn) < 1e-6 and way == -1, "backward is backward")
	turn, way = M.Way(-10, 0)
	check(turn > 1 and way == 1, "to the left")
	turn, way = M.Way(10, 10)
	check(way == -1 and turn > 0.7 and turn < 0.8, "back and to the right")
	check(M.Way(0.1, 0.1) == 0, "standing")
end

print(("r15 skin: %d checks, %d failed"):format(n, bad))
if bad > 0 then os.exit(1) end
