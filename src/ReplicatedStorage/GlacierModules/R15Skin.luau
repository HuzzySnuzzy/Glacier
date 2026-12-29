-- ModuleScript: R15Skin
-- Parent: ReplicatedStorage.GlacierModules
--
-- AN R15 BODY DRAWN OVER AN R6 ONE (avi_r15 1, docs/R15.md). Every body in the
-- engine is an R6 one: its animations, how it aims, what it holds and where a
-- round hits it. With R15 on, that body is still there, unseen, and the R15 one
-- (a model named R15Skin inside it, welded root to root) is laid over it every
-- frame: Glacier's R6 animations played live on an R15 body.
--
--   HIPS, CHEST  as the R6 torso is.          HEAD  turned as the R6 head is.
--   HANDS, FEET  where the R6 arm or leg ends, turned as it is. The elbow and the
--                knee between are worked out: an R6 arm slid back into the shoulder
--                to reach a gun is an R15 arm bent at the elbow, and an R6 crouch,
--                its legs pushed up into the body, is knees bent.
--
-- With `own` it is the player's own avatar animation instead, joint by joint, as
-- far as it is given (avi_anims).
--
--   R15Skin.Of(puppet)            the R15 body over it, or nil
--   R15Skin.Inside(inst)          whether it is part of one
--   R15Skin.HideLimbs(skin, names)  R6 names: those limbs gone from sight
--   R15Skin.HeldBy(handle)        the limb an accessory's Handle hangs on (either body's), or nil;
--                                 and where the Handle is, in that limb's space
--   R15Skin.Rig(puppet, skin)     the two, ready to pose; or nil, what is missing
--   R15Skin.Pose(rig, opts)       this frame's pose, written on the R15 joints
--   R15Skin.Feet(rig)             where its animation has its feet, before it is posed
--   R15Skin.Way(x, z)             how far the hips turn the way it goes, and 1 or -1
--
-- Who does what: the server puts them on (Skins), each screen poses the ones it
-- can see (Player/R15Drive). Plain Lua 5.1 (tools/test_r15skin.lua).

local R15Skin = {}

R15Skin.NAME = "R15Skin"
R15Skin.TAG = "GlacierR15Skin"
R15Skin.ANIMS = "AvatarAnims"      -- the folder of the player's own animations, in it
R15Skin.HID = "SkinHid"            -- on what it covers: how see-through that was

local ROOT = "HumanoidRootPart"
local V3 = Vector3.new

-- Which of its parts stand for each R6 one, from the body outward.
R15Skin.LIMBS = {
	Torso = { "LowerTorso", "UpperTorso" },
	Head = { "Head" },
	["Left Arm"] = { "LeftUpperArm", "LeftLowerArm", "LeftHand" },
	["Right Arm"] = { "RightUpperArm", "RightLowerArm", "RightHand" },
	["Left Leg"] = { "LeftUpperLeg", "LeftLowerLeg", "LeftFoot" },
	["Right Leg"] = { "RightUpperLeg", "RightLowerLeg", "RightFoot" },
}
-- ...the other way round...
R15Skin.R6OF = {}
for r6, list in pairs(R15Skin.LIMBS) do
	for _, name in ipairs(list) do R15Skin.R6OF[name] = r6 end
end
-- ...and the one that carries what hung on the R6 one (a gun, a holster, a vest),
-- or takes a round that struck it.
R15Skin.CARRIES = {
	Torso = "UpperTorso", Head = "Head",
	["Left Arm"] = "LeftHand", ["Right Arm"] = "RightHand",
	["Left Leg"] = "LeftUpperLeg", ["Right Leg"] = "RightUpperLeg",
}
R15Skin.STRUCK = {
	Torso = "UpperTorso", Head = "Head",
	["Left Arm"] = "LeftLowerArm", ["Right Arm"] = "RightLowerArm",
	["Left Leg"] = "LeftLowerLeg", ["Right Leg"] = "RightLowerLeg",
}

function R15Skin.Of(puppet)
	return puppet and puppet:FindFirstChild(R15Skin.NAME) or nil
end

function R15Skin.Inside(inst)
	return inst:FindFirstAncestor(R15Skin.NAME) ~= nil
end

-- The limb a worn piece's Handle hangs on, whichever way Roblox holds it there: a weld
-- (AccessoryWeld), or two attachments and a constraint (AccessoryRigidConstraint, its
-- newer one). With neither yet, as on a body not in the world: by the attachment both
-- have. Nil: on none.
function R15Skin.HeldBy(handle)
	for _, j in ipairs(handle:GetChildren()) do
		local a, b, at, bt
		if j:IsA("JointInstance") then
			a, b, at, bt = j.Part0, j.Part1, j.C0, j.C1
		elseif j:IsA("RigidConstraint") and j.Attachment0 and j.Attachment1 then
			a, b, at, bt = j.Attachment0.Parent, j.Attachment1.Parent, j.Attachment0.CFrame, j.Attachment1.CFrame
		end
		if a and b and a == handle then return b, bt * at:Inverse() end
		if a and b and b == handle then return a, at * bt:Inverse() end
	end
	local body = handle.Parent and handle.Parent.Parent
	for _, a in ipairs(body and handle:GetChildren() or {}) do
		if a:IsA("Attachment") then
			for _, limb in ipairs(body:GetChildren()) do
				local on = limb:IsA("BasePart") and limb:FindFirstChild(a.Name)
				if on and on:IsA("Attachment") then return limb, on.CFrame * a.CFrame:Inverse() end
			end
		end
	end
	return nil
end

-- The limb that something worn (a part of an accessory) hangs on. Nil: on none, or not worn.
function R15Skin.WornOn(part)
	local acc = part:FindFirstAncestorOfClass("Accessory")
	local handle = acc and acc:FindFirstChild("Handle")
	if not (handle and handle:IsA("BasePart")) then return nil end
	return (R15Skin.HeldBy(handle))
end

-- Those limbs (R6 names) of an R15 body gone from sight, with what is worn on them:
-- legs shot off, a head that is not to be seen.
function R15Skin.HideLimbs(skin, names)
	local gone = {}
	for _, r6 in ipairs(names) do
		for _, name in ipairs(R15Skin.LIMBS[r6] or {}) do
			local part = skin:FindFirstChild(name)
			if part then
				gone[part] = true
				part.Transparency = 1
				part:SetAttribute(R15Skin.HID, 1)
				for _, d in ipairs(part:GetChildren()) do
					if d:IsA("Decal") then d.Transparency = 1 end
				end
			end
		end
	end
	for _, acc in ipairs(skin:GetChildren()) do
		local handle = acc:IsA("Accessory") and acc:FindFirstChild("Handle")
		if handle and gone[R15Skin.HeldBy(handle) or false] then
			handle.Transparency = 1
			handle:SetAttribute(R15Skin.HID, 1)
		end
	end
end

--=====================================================================
-- THE TWO BODIES
--=====================================================================

local ORDER = {
	"LowerTorso", "UpperTorso", "Head",
	"LeftUpperArm", "LeftLowerArm", "LeftHand", "RightUpperArm", "RightLowerArm", "RightHand",
	"LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "RightUpperLeg", "RightLowerLeg", "RightFoot",
}
R15Skin.PARTS = ORDER
local R6_PARTS = { "Torso", "Head", "Left Arm", "Right Arm", "Left Leg", "Right Leg" }
R15Skin.R6_PARTS = R6_PARTS

local function placed(joint) return joint.C0 * joint.Transform * joint.C1:Inverse() end
local function atRest(joint) return joint.C0 * joint.C1:Inverse() end

-- A limb of the R15 body as three bones: how long each is, and where they are on
-- their parts.
local function bones(joints, sizes, upper, lower, last)
	local j1, j2, j3 = joints[upper], joints[lower], joints[last]
	local su, eu, el, wl, wh = j1.C1.Position, j2.C0.Position, j2.C1.Position, j3.C0.Position, j3.C1.Position
	return {
		upper = upper, lower = lower, last = last, j1 = j1, j2 = j2, j3 = j3,
		eu = eu, wl = wl, wh = wh,
		hip = su, knee = el, tread = V3(0, -sizes[last].Y / 2, 0),
		ox = eu.X - su.X,                    -- the bone is this far beside the joint it turns on
		a = math.max(math.abs(su.Y - eu.Y), 0.05),
		b = math.max(math.abs(el.Y - wl.Y), 0.05),
		half = sizes[last].Y / 2,
	}
end

-- `joints` of each: { [the part it moves] = its Motor6D } (anything with C0, C1 and
-- a Transform); `sizes`: { [part] = Vector3 }.
function R15Skin.RigOf(joints6, sizes6, joints15, sizes15)
	local rig = { j6 = joints6, j15 = joints15, limbs = {}, sole = {}, leg = 0, wrote = {}, mine = {} }
	local waist, neck = joints15.UpperTorso, joints15.Head
	rig.lower = atRest(joints15.LowerTorso)
	local chest = rig.lower * atRest(waist)
	rig.waist1, rig.neck1 = waist.C1.Position * -1, neck.C1.Position * -1

	-- Its feet on the R6 body's floor.
	local feet15, feet6 = 0, 0
	for _, side in ipairs({ "Left", "Right" }) do
		local leg = rig.lower * atRest(joints15[side .. "UpperLeg"]) * atRest(joints15[side .. "LowerLeg"]) * atRest(joints15[side .. "Foot"])
		feet15 = feet15 + (leg.Position.Y - sizes15[side .. "Foot"].Y / 2) / 2
		local leg6 = atRest(joints6.Torso) * atRest(joints6[side .. " Leg"])
		feet6 = feet6 + (leg6.Position.Y - sizes6[side .. " Leg"].Y / 2) / 2
	end
	rig.rise = math.max(-1, math.min(1, feet6 - feet15))

	for _, side in ipairs({ "Left", "Right" }) do
		for _, kind in ipairs({ "Arm", "Leg" }) do
			local r6 = side .. " " .. kind
			local g = bones(joints15, sizes15, side .. "Upper" .. kind, side .. "Lower" .. kind, side .. (kind == "Arm" and "Hand" or "Foot"))
			g.arm, g.side, g.r6 = kind == "Arm", side, joints6[r6]
			g.bottom = V3(0, -sizes6[r6].Y / 2, 0)
			-- Where the hand (foot) hangs, next to where the R6 one's does: arms
			-- closer in on a slim body, and not pulled out to an R6 one's width.
			local from = g.arm and chest or rig.lower
			local rest = from * atRest(g.j1) * atRest(g.j2) * atRest(g.j3) * V3(0, -g.half, 0)
			local rest6 = atRest(joints6.Torso) * atRest(g.r6) * g.bottom
			g.off = V3(rest.X - rest6.X, g.arm and rest.Y - rest6.Y or 0, rest.Z - rest6.Z)
			table.insert(rig.limbs, g)
			if not g.arm then rig.sole[side], rig.leg = g.half, rig.leg + (g.a + g.b + g.half) / 2 end
		end
	end
	return rig
end

function R15Skin.Rig(puppet, skin)
	local joints6, sizes6, joints15, sizes15 = {}, {}, {}, {}
	local root, torso = puppet:FindFirstChild(ROOT), puppet:FindFirstChild("Torso")
	for _, from in ipairs({ root or false, torso or false }) do
		for _, j in ipairs(from and from:GetChildren() or {}) do
			if j:IsA("Motor6D") and j.Part1 and j.Part1.Parent == puppet then joints6[j.Part1.Name] = j end
		end
	end
	for _, name in ipairs(R6_PARTS) do
		if not joints6[name] then return nil, "the R6 body has no joint to its " .. name end
		sizes6[name] = joints6[name].Part1.Size
	end
	for _, j in ipairs(skin:GetDescendants()) do
		if j:IsA("Motor6D") and j.Part1 and j.Part1.Parent == skin then joints15[j.Part1.Name] = j end
	end
	for _, name in ipairs(ORDER) do
		if not joints15[name] then return nil, "the R15 body has no joint to its " .. name end
		sizes15[name] = joints15[name].Part1.Size
	end
	local rig = R15Skin.RigOf(joints6, sizes6, joints15, sizes15)
	rig.puppet, rig.skin = puppet, skin
	return rig
end

-- Whether its joints are still the ones on the bodies (dressing one makes them anew).
function R15Skin.Sound(rig)
	for _, set in ipairs({ rig.j6, rig.j15 }) do
		for _, j in pairs(set) do
			if not (j.Parent and j.Part1 and j.Part1.Parent) then return false end
		end
	end
	return true
end

--=====================================================================
-- A LIMB
--=====================================================================

local REACH = 0.9999
local SLIDE = 0.45           -- studs a shoulder gives, for a hand on a gun it cannot quite reach

-- A limb from `parent` (the chest's or the hips' CFrame) to `last`, where its hand or
-- foot should be: the CFrames of its three parts. `pole` 1: bends backward (an
-- elbow); -1: forward (a knee). ease: how much shorter than it could be, so that a
-- hanging arm is never quite straight.
local function reach(g, parent, last, pole, slide, ease)
	local P = parent * g.j1.C0.Position
	local W = last * g.wh
	local X = last.RightVector
	local Y, S
	for _ = 1, 3 do
		S = P + X * g.ox
		local d = S - W
		if d.Magnitude < 1e-4 then d = last.UpVector end
		Y = d.Unit
		local x = X - Y * X:Dot(Y)
		if x.Magnitude < 1e-3 then x = parent.RightVector - Y * parent.RightVector:Dot(Y) end
		X = x.Unit
	end
	S = P + X * g.ox
	local far = (S - W).Magnitude
	local most = (g.a + g.b) * REACH
	if far > most and slide > 0 then
		local by = math.min(far - most, slide)
		S = S - Y * by
		far = far - by
	end
	far = math.max(math.min(far - ease * (g.a + g.b), most), math.abs(g.a - g.b) + 0.05)
	local Z = X:Cross(Y)
	local along = (g.a * g.a + far * far - g.b * g.b) / (2 * far)
	local out = math.sqrt(math.max(g.a * g.a - along * along, 0))
	local elbow = S - Y * along + Z * (out * pole)
	local wrist = S - Y * far

	local up1 = (S - elbow).Unit
	local r1 = CFrame.fromMatrix(V3(0, 0, 0), X, up1, X:Cross(up1))
	local up2 = (elbow - wrist).Unit
	local r2 = CFrame.fromMatrix(V3(0, 0, 0), X, up2, X:Cross(up2))
	local upper = CFrame.new(elbow - r1 * g.eu) * r1
	local lower = CFrame.new(wrist - r2 * g.wl) * r2
	local turn = last - last.Position
	return upper, lower, CFrame.new(wrist - turn * g.wh) * turn
end

local function turnOf(cf) return cf - cf.Position end

-- The least turn that brings one way round to another (both of length 1).
local function turnTo(a, b)
	local axis = a:Cross(b)
	local sin = axis.Magnitude
	if sin < 1e-6 then return CFrame.new() end
	return CFrame.fromAxisAngle(axis / sin, math.atan2(sin, a:Dot(b)))
end

-- A LEG AS ITS ANIMATION HAS IT, its foot put `lift` studs higher (along `up`) and turned
-- by `tilt`: hip where it is, the knee bent as much more or less as that takes, the same
-- way it was bent. With nothing to lift or tilt it is what it was. Also: how much lower
-- the hip would have to be for it to reach (less than 0: what it has to spare).
local STRAIGHT = 0.998
local function stood(g, upper, lower, last, up, lift, tilt)
	local hip, knee, ankle = upper * g.hip, lower * g.knee, last * g.wh
	local turn = turnOf(last)
	local foot = tilt and tilt * turn or turn
	local to = last * g.tread + up * lift + foot * (g.wh - g.tread)

	local thigh, shin, was, way = knee - hip, ankle - knee, ankle - hip, to - hip
	local a, b, long, far = thigh.Magnitude, shin.Magnitude, was.Magnitude, way.Magnitude
	if a < 0.05 or b < 0.05 or long < 0.05 or far < 0.05 then return upper, lower, last, 0 end
	local most = math.max(long, (a + b) * STRAIGHT)
	local down = way:Dot(up)
	local short = -down - math.sqrt(math.max(down * down - far * far + most * most, 0))
	was, way = was / long, way / far
	-- (Nor folded up further than it is in the animation, or to under half its length.)
	far = math.max(math.min(far, most), math.abs(a - b) + 0.05, math.min(long, (a + b) * 0.44))
	to = hip + way * far

	-- The knee: out to the side it was, and what it is bent further, forward.
	local bent = thigh - was * thigh:Dot(was)
	local along = (a * a + far * far - b * b) / (2 * far)
	local out = math.sqrt(math.max(a * a - along * along, 0))
	local swung = turnTo(was, way)
	local ahead = swung * upper.LookVector
	ahead = ahead - way * ahead:Dot(way)
	if ahead.Magnitude < 0.1 then
		ahead = swung * upper.UpVector
		ahead = ahead - way * ahead:Dot(way)
	end
	local side = swung * bent + ahead.Unit * math.max(out - bent.Magnitude, 0)
	side = side - way * side:Dot(way)
	side = side.Magnitude > 1e-4 and side.Unit or ahead.Unit
	local at = hip + way * along + side * out

	local r1 = turnTo(thigh / a, (at - hip).Unit) * turnOf(upper)
	local r2 = turnTo(shin / b, (to - at).Unit) * turnOf(lower)
	return CFrame.new(hip - r1 * g.hip) * r1, CFrame.new(at - r2 * g.knee) * r2, CFrame.new(to - foot * g.wh) * foot, short
end

--=====================================================================
-- THE POSE
--=====================================================================

local FLAT = 0.55           -- of the way a foot lies flat again, on a leg that swings
local ARM_EASE, LEG_EASE = 0.02, 0.002
local AWAY = 1.5            -- studs its arms are moved at most, to be where you see them from

-- WHAT THE AVATAR'S ANIMATION HAS THE JOINTS AT. Roblox leaves out a frame of one when it
-- is busy, or far off: what is on them then is what was put there HERE a frame ago, and
-- laying that over itself again turned the hips further each time. What the animation had
-- them at last, then.
local function animated(rig)
	local mine, wrote = rig.mine, rig.wrote
	for _, name in ipairs(ORDER) do
		local now = rig.j15[name].Transform
		if wrote[name] == nil or now ~= wrote[name] then
			mine[name] = now
		elseif mine[name] == nil then
			mine[name] = CFrame.new()
		end
	end
	return mine
end

-- opts, each may be left out:
--   grip     0..1: both hands exactly where the R6 ones are (they hold something)
--   lift     { Left = studs, Right = studs }: a foot picked up, mid-step
--   own      { legs =, waist =, arms =, head =, nod = } 0..1: how much of the avatar
--            animation that is on the joints now (its Animator has just written them)
--            shows. head: it holds its head as the avatar does; nod: the avatar's moves
--            of the head on top of what the R6 body does with it (aiming, reloading)
--   look     radians the player looks up (down: less than 0). The R6 head is turned that
--            far already; an avatar's own is turned with it, not left out for it
--   turn     radians the hips are turned, the way it is going (own legs only)
--   eyes     where the middle of its head should be (in its root's space): the camera's,
--            for your own body in first person. The avatar's own arms are moved as they are
--            to where its head sees them, its run leaning it forward or not
--   ground   ground that is not level under its feet (Player/FootGround): `up`, the world's
--            up in its root's space; `under(side, sole)`, told where the sole is (there
--            too): studs the foot goes up, a turn for it or nil, and how far it is planted;
--            `reach(side, planted, short)`, told how much lower the body would have to be
--            for the leg to get there. Whichever animation the legs are on, it is that
--            one, with the ground's difference laid on top
function R15Skin.Pose(rig, opts)
	opts = opts or {}
	local j6, j15 = rig.j6, rig.j15
	local own = opts.own
	local legs, waist, arms = own and own.legs or 0, own and own.waist or 0, own and own.arms or 0
	local heads, nod = own and own.head or 0, own and own.nod or 0
	local grip = opts.grip or 0

	-- What the avatar's animation has put on them, before any is written over.
	local mine = nil
	if legs > 0 or waist > 0 or arms > 0 or heads > 0 or nod > 0 then
		mine = animated(rig)
	elseif rig.mine and next(rig.mine) then
		rig.mine = {}
	end
	local wrote = rig.wrote
	-- A part's joint for it to be at `cf` (`w` of the avatar's own in it), and where that puts it.
	local function laid(name, from, cf, w)
		local j = j15[name]
		local t = (from * j.C0):Inverse() * cf * j.C1
		if w and w > 0 then t = w >= 1 and mine[name] or t:Lerp(mine[name], w) end
		return from * j.C0 * t * j.C1:Inverse(), t
	end
	local function put(name, from, cf, w)
		local at, t = laid(name, from, cf, w)
		local j = j15[name]
		j.Transform = t
		wrote[name] = j.Transform      -- (as it is kept, which is what it is compared with)
		return at
	end

	local torso = placed(j6.Torso)
	local rise = CFrame.new(0, rig.rise, 0)

	-- HIPS
	local hips = rise * torso * rig.lower
	local mineChest, mineHead, seen = nil, nil, nil
	if mine then
		local j = j15.LowerTorso
		local straight = rise * (j.C0 * mine.LowerTorso * j.C1:Inverse())
		local w, neck = j15.UpperTorso, j15.Head
		mineChest = straight * w.C0 * mine.UpperTorso * w.C1:Inverse()
		if heads > 0 or nod > 0 or opts.eyes then mineHead = turnOf(mineChest * neck.C0 * mine.Head * neck.C1:Inverse()) end
		mineChest = waist > 0 and turnOf(mineChest) or nil
		if legs > 0 then
			local turn = opts.turn or 0
			local turned = turn ~= 0 and CFrame.Angles(0, turn, 0) * straight or straight
			hips = legs >= 1 and turned or hips:Lerp(turned, legs)
		end
	end
	hips = put("LowerTorso", CFrame.new(), hips)

	-- CHEST, on them; HEAD, on it
	local facing = turnOf(torso)
	if mineChest then facing = waist >= 1 and mineChest or facing:Lerp(mineChest, waist) end
	local chest = put("UpperTorso", hips,
		CFrame.new(hips * j15.UpperTorso.C0.Position) * facing * CFrame.new(rig.waist1))
	local gaze = turnOf(torso * placed(j6.Head))
	if mine and opts.eyes and arms > 0 then
		-- (Its head as the animation has it: the look turns the camera, not where it is.)
		seen = (opts.eyes - (CFrame.new(chest * j15.Head.C0.Position) * mineHead * CFrame.new(rig.neck1)).Position) * arms
		if seen.Magnitude > AWAY then seen = seen.Unit * AWAY end
	end
	if mineHead then
		-- The R6 head is the look, and under it what its animation does. The avatar's own
		-- goes under the same look: it breathes, sways and looks about, up and down too.
		local up = CFrame.Angles(opts.look or 0, 0, 0)
		if nod > 0 then
			local straight = turnOf(torso) * up
			gaze = straight * CFrame.new():Lerp(mineHead, nod) * (straight:Inverse() * gaze)
		end
		if heads > 0 then gaze = heads >= 1 and up * mineHead or gaze:Lerp(up * mineHead, heads) end
	end
	put("Head", chest, CFrame.new(chest * j15.Head.C0.Position) * gaze * CFrame.new(rig.neck1))

	local turned = turnOf(torso)
	local standing = torso.UpVector.Y
	for _, g in ipairs(rig.limbs) do
		local limb = torso * placed(g.r6)
		local turn = turnOf(limb)
		local from = g.arm and chest or hips
		local w = g.arm and arms or legs
		local upper, lower, last
		if w >= 1 then
			upper, lower, last = from, from, from       -- (all its own: nothing to work out)
		elseif g.arm then
			local tip = limb * g.bottom + turned * (g.off * (1 - grip))
			last = CFrame.new(tip) * turn * CFrame.new(0, g.half, 0)
			upper, lower, last = reach(g, from, last, 1, SLIDE * grip, ARM_EASE * (1 - grip))
			-- A wrist follows its forearm half way, but for one with a gun in it.
			local loose = g.side == "Left" and 0.5 or 0.5 * (1 - grip)
			if loose > 0 then
				local wrist = last * g.wh
				local eased = turnOf(last):Lerp(turnOf(lower), loose)
				last = CFrame.new(wrist - eased * g.wh) * eased
			end
		else
			local tip = limb * g.bottom + turned * g.off
			local lift = opts.lift and opts.lift[g.side] or 0
			if lift > 0 then tip = tip + V3(0, lift, 0) end
			last = CFrame.new(tip) * turn * CFrame.new(0, g.half, 0)
			upper, lower, last = reach(g, from, last, -1, 0, LEG_EASE)
			-- A foot flat again under a leg that swings, while it stands.
			local swing = limb.UpVector.Y
			local flat = FLAT * math.max(0, math.min(1, (standing - 0.7) / 0.2)) * math.max(0, math.min(1, (swing - 0.5) / 0.3))
			if flat > 0 or lift > 0 then
				local ankle = last * g.wh
				local x = V3(turn.RightVector.X, 0, turn.RightVector.Z)
				local eased = turn
				if flat > 0 and x.Magnitude > 0.1 then
					x = x.Unit
					eased = turn:Lerp(CFrame.fromMatrix(V3(0, 0, 0), x, V3(0, 1, 0), x:Cross(V3(0, 1, 0))), flat)
				end
				if lift > 0 then eased = eased * CFrame.Angles(-math.min(lift * 0.9, 0.7), 0, 0) end
				last = CFrame.new(ankle - eased * g.wh) * eased
			end
		end
		local ground = not g.arm and opts.ground
		if ground then
			local u0 = laid(g.upper, from, upper, w)
			local l0 = laid(g.lower, u0, lower, w)
			local f0 = laid(g.last, l0, last, w)
			local lift, tilt, planted = ground.under(g.side, f0 * g.tread)
			local u1, l1, f1, short = stood(g, u0, l0, f0, ground.up, lift, tilt)
			ground.reach(g.side, planted, short)
			-- (Nothing to lift or tilt: not a hair different from what it was.)
			if lift ~= 0 or tilt then upper, lower, last, w = u1, l1, f1, 0 end
		end
		local u = put(g.upper, from, upper, w)
		if seen and g.arm then u = put(g.upper, from, CFrame.new(seen) * u) end
		local l = put(g.lower, u, lower, w)
		put(g.last, l, last, w)
	end
end

--=====================================================================
-- THE AVATAR'S OWN ANIMATIONS
--=====================================================================

-- Where its animation has its feet, before it is posed: how high and how far back each
-- sole is, in its root's space (left, then right). What Stride measures a step by.
function R15Skin.Feet(rig)
	local j, out = rig.j15, {}
	local mine = animated(rig)
	local function at(name) return j[name].C0 * mine[name] * j[name].C1:Inverse() end
	local hips = at("LowerTorso")
	for _, side in ipairs({ "Left", "Right" }) do
		local foot = hips * at(side .. "UpperLeg") * at(side .. "LowerLeg") * at(side .. "Foot")
		local sole = foot * V3(0, -rig.sole[side], 0)
		table.insert(out, sole.Y)
		table.insert(out, sole.Z)
	end
	return out[1], out[2], out[3], out[4]
end

-- An avatar's own animations (how fast: Stride) only run forward; here one also steps sideways and back with its eyes on
-- something else. `x`, `z`: how it moves in its own space (-z forward). The hips
-- turned that way (radians, left positive), and -1 where it is played backward.
local MOST = math.rad(60)
function R15Skin.Way(x, z)
	if x * x + z * z < 0.25 then return 0, 1 end
	local angle = math.atan2(-x, -z)
	local way = 1
	if math.abs(angle) > math.rad(100) then
		angle = angle - (angle > 0 and math.pi or -math.pi)
		way = -1
	end
	return math.max(-MOST, math.min(MOST, angle)), way
end

return R15Skin
