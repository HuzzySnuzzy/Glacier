-- ModuleScript: HolsterDraw
-- Parent: Player
--
-- A GUN CHANGED IN A BODY'S HANDS, SHOWN AS IT IS DONE -- yours in third
-- person, everyone else's, an NPC's -- on this screen:
--
--   STOW: the right hand carries the gun it had to where that gun is
--   carried (GlacierModules/BodyGear: the back, a thigh, the left hip) and
--   seats it there: up beside the shoulder and behind for the back, down
--   along the thigh for a pistol, across the belly for the left hip.
--   DRAW: the hand goes to the new gun where it is carried, takes it by the
--   nearest place to take it (a pistol by its grip, a slung rifle by
--   whichever end is nearest the shoulder), and brings it up in front of
--   the chest, turning it into the grip on the way. The animations take the
--   arm back from there (the weapon's Equip, as ever).
--   The left arm lets go and hangs while the right one works, and comes
--   back as the gun does.
--   A quiet rattle as a gun is seated and as one is taken.
--
-- Done by hand, with no animation asset: the shoulders are turned over the
-- animations (LookPose.Hold), the hand led along a curve and the rigid arm
-- pointed at it. Each gun rides on a joint from the arm while it moves and
-- on one from the body part it is carried on while it is there, so it is
-- never a frame behind either. The server's change is already done -- the
-- new gun in the hand, the old one on the body (BodyGearServer); this only
-- shows the way there, and always ends where the server has things.
--
-- Not while the body is lying down, downed, in an act, climbing, swimming,
-- sitting, dead, of any shape (no R6 arms), or further than RANGE from the
-- camera. cl_holster_anims 0: never.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules = ReplicatedStorage:WaitForChild("GlacierModules")
local Config = require(Modules:WaitForChild("Config"))
local ItemRegistry = require(Modules:WaitForChild("ItemRegistry"))
local BodyGear = require(Modules:WaitForChild("BodyGear"))
local LookPose = require(script.Parent:WaitForChild("LookPose"))
local BodyPose = require(script.Parent:WaitForChild("BodyPose"))
local GearJiggle = require(script.Parent:WaitForChild("GearJiggle"))
local Sounds = require(script.Parent:WaitForChild("Sounds"))

local HolsterDraw = {}

local SCAN_EVERY = 0.5
local RANGE = 160          -- studs from the camera
local RAMP = 0.08          -- seconds the arm takes to come off its animation
local GRAB = 0.38          -- of the draw: the hand has the new gun
local FREE = 0.75          -- of the draw: the gun is in the grip
local LET_GO = 0.72        -- of the draw: the animations start taking the arms back
local LEFT_SHARE = 0.85    -- how far the left arm drops

-- How long each half takes, by where the gun is carried: { stow, draw }.
local TIMES = {
	hip_right = { 0.26, 0.34 },
	hip_left = { 0.26, 0.34 },
	back = { 0.36, 0.46 },
	back2 = { 0.38, 0.48 },
	back_shield = { 0.38, 0.46 },
	none = { 0.2, 0.28 },          -- nowhere on the body: from a pocket
}

-- Where the hand passes on the way, in the torso's space (x right, y up,
-- z back): up beside and behind the right shoulder for the back, out by the
-- thigh for a pistol, across the belly for the left hip.
local VIA = {
	back = Vector3.new(1.45, 0.85, 0.55),
	back2 = Vector3.new(1.35, 1.0, 0.6),
	back_shield = Vector3.new(1.4, 1.0, 0.65),
	hip_right = Vector3.new(1.65, -0.55, -0.35),
	hip_left = Vector3.new(0.25, -0.55, -1.05),
	none = Vector3.new(1.5, -0.8, -0.6),
}
local POCKET = Vector3.new(1.3, -1.15, -0.3)   -- a gun carried nowhere comes from here
local READY = Vector3.new(0.6, -0.1, -1.3)      -- drawn to here, in front of the chest
local LEFT_DOWN = CFrame.Angles(math.rad(-10), 0, math.rad(-4))   -- the left arm hanging, a little forward

local watched = setmetatable({}, { __mode = "k" })   -- [puppet] = { class, hung = { [class] = hang } }
local swaps = {}                                     -- [puppet] = swap
local scanAt = 0

--=====================================================================
-- MATHS
--=====================================================================

local function smooth(x)
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

local function curve(a, via, b, u)
	local v = 1 - u
	return a * (v * v) + via * (2 * v * u) + b * (u * u)
end

-- The least turn taking direction `a` to `b` (both unit).
local function fromTo(a, b)
	local d = math.clamp(a:Dot(b), -1, 1)
	if d > 0.99999 then return CFrame.identity end
	local axis = a:Cross(b)
	if axis.Magnitude < 1e-6 then
		axis = math.abs(a.X) < 0.9 and a:Cross(Vector3.xAxis) or a:Cross(Vector3.yAxis)
	end
	return CFrame.fromAxisAngle(axis.Unit, math.acos(d))
end

--=====================================================================
-- WHERE THINGS ARE
--=====================================================================

local function classOf(puppet)
	local holding = puppet:FindFirstChild("Holding")
	local class = holding and holding:GetAttribute("WeaponClass")
	if type(class) ~= "string" or class == "" then return nil, nil end
	-- The registry's own spelling (a player's held gun carries the name it
	-- was asked for by; the copies on the body, the class's).
	return ItemRegistry.Class(class) or class, holding
end

local function handleOf(model)
	return model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
end

-- A gear copy on the body and its joint.
local function gearOf(puppet, class)
	for _, child in ipairs(puppet:GetChildren()) do
		if child:IsA("Model") and child:GetAttribute("BodyGear") and child:GetAttribute("WeaponClass") == class then
			local joint = child:FindFirstChild("BodyGearJoint", true)
			if joint and joint:IsA("JointInstance") and joint.Part0 and joint.Part1 then return child, joint end
		end
	end
	return nil, nil
end

-- Where `class` hangs on this body: { part, c0, frame, spot, gear, joint }.
-- Its copy as the server put it, else as last seen, else its spot.
local function hangOf(rec, puppet, class)
	local gear, joint = gearOf(puppet, class)
	if gear then
		local hang = { part = joint.Part0, c0 = GearJiggle.BaseOf(gear) or joint.C0, frame = joint.C1,
			spot = gear:GetAttribute("BodyGear"), gear = gear, joint = joint }
		rec.hung[class] = { part = hang.part, c0 = hang.c0, frame = hang.frame, spot = hang.spot }
		return hang
	end
	local seen = rec.hung[class]
	if seen and seen.part.Parent == puppet then return seen end
	local spot, offset = BodyGear.SpotFor(class)
	local point = spot and BodyGear.Point(spot)
	local part = point and puppet:FindFirstChild(point.part)
	if not (part and part:IsA("BasePart")) then return nil end
	return { part = part, c0 = BodyGear.C0(spot, offset), spot = spot }
end

-- Places to take a gun by, in its handle's space: where the hand grips it,
-- its middle, and both ends along its length.
local function holdsOf(model, handle, grip)
	local out = { { at = grip.Position, grip = true } }
	local ok, box, size = pcall(function() return model:GetBoundingBox() end)
	if ok and typeof(box) == "CFrame" then
		local local_ = handle.CFrame:ToObjectSpace(box)
		table.insert(out, { at = local_.Position })
		local axis, len = local_.XVector, size.X
		if size.Y > len then axis, len = local_.YVector, size.Y end
		if size.Z > len then axis, len = local_.ZVector, size.Z end
		table.insert(out, { at = local_.Position + axis * len * 0.4 })
		table.insert(out, { at = local_.Position - axis * len * 0.4 })
	end
	return out
end

-- The one nearest the shoulder, in the torso's space; the grip a little
-- preferred.
local function nearest(holds, handleTorso, pivot)
	local best, bestD = nil, math.huge
	for _, h in ipairs(holds) do
		local p = handleTorso * h.at
		local d = (p - pivot).Magnitude * (h.grip and 0.8 or 1)
		if d < bestD then best, bestD = p, d end
	end
	return best
end

--=====================================================================
-- A SWAP
--=====================================================================

local function weld(name, part0, part1, c0, c1)
	local w = Instance.new("Weld")
	w.Name = name
	w.Part0 = part0
	w.Part1 = part1
	w.C0 = c0
	w.C1 = c1 or CFrame.identity
	w.Parent = part1
	return w
end

local function rattle(at)
	if Config.cl_gear_sounds == false or typeof(at) ~= "Vector3" then return end
	pcall(Sounds.PlayAt, BodyGear.DEFAULT_SOUND, at, 1 + (math.random() - 0.5) * 0.15, 0.9)
end

-- Everything back where the server has it.
local function finish(puppet)
	local s = swaps[puppet]
	if not s then return end
	swaps[puppet] = nil
	local old, new = s.old, s.new
	if old then
		if old.carry then old.carry:Destroy() end
		if old.joint and old.joint.Parent then old.joint.Enabled = true end
	end
	if new then
		if new.held then new.held:Destroy() end
		if new.grip and new.grip.Parent then
			new.grip.C0 = new.c0
			new.grip.Enabled = true
		end
	end
end

local function begin(puppet, fromClass, toClass, holding)
	finish(puppet)
	if Config.cl_holster_anims == false then return end
	if puppet:GetAttribute("FreeBody") == true or puppet:GetAttribute("Dead") == true then return end
	if BodyPose.Busy(puppet) then return end
	local state = BodyPose.StateOf(puppet)
	if state == "Climb" or state == "Swim" or state == "Sit" or state == "Dead" then return end
	local torso = puppet:FindFirstChild("Torso")
	local arm = puppet:FindFirstChild("Right Arm")
	local shoulder = torso and torso:FindFirstChild("Right Shoulder")
	if not (torso and arm and shoulder and shoulder:IsA("Motor6D") and shoulder.Part1 == arm) then return end
	local cam = Workspace.CurrentCamera
	if cam and (torso.Position - cam.CFrame.Position).Magnitude > RANGE then return end

	local rec = watched[puppet]
	local att = arm:FindFirstChild("RightGripAttachment")
	local s = {
		puppet = puppet, rec = rec, torso = torso, arm = arm, shoulder = shoulder,
		grip = (att and att:IsA("Attachment")) and att.CFrame or (CFrame.new(0, -1, 0) * CFrame.Angles(-math.pi / 2, 0, 0)),
		pa = shoulder.C1.Position,
		t = 0, stow = 0, draw = 0.2,
	}
	local lshoulder = torso:FindFirstChild("Left Shoulder")
	if lshoulder and lshoulder:IsA("Motor6D") and lshoulder.Part1 then s.lshoulder = lshoulder end
	-- The arm as it is now, in the torso's space: where the hand starts.
	local now = torso.CFrame:ToObjectSpace(arm.CFrame)
	s.rot = now.Rotation
	s.start = now * s.grip.Position
	local reach = s.rot * (s.grip.Position - s.pa)
	if reach.Magnitude < 1e-3 then return end
	s.dir = reach.Unit

	-- The gun put away: carried to where it goes on the body.
	if fromClass and BodyGear.SpotFor(fromClass) then
		local hang = hangOf(rec, puppet, fromClass)
		if hang then
			s.old = { class = fromClass, spot = hang.spot or "none" }
			s.stow = (TIMES[s.old.spot] or TIMES.none)[1]
		end
	end
	-- The gun drawn: from where it was carried, or a pocket.
	if toClass and holding then
		local handle = handleOf(holding)
		local grip = arm:FindFirstChild("WeaponGrip")
		if handle and grip and grip:IsA("JointInstance") and grip.Part1 == handle then
			local new = { class = toClass, holding = holding, handle = handle, grip = grip, c0 = grip.C0, c1 = grip.C1 }
			new.holds = holdsOf(holding, handle, new.c1)
			local hang = BodyGear.SpotFor(toClass) and hangOf(rec, puppet, toClass) or nil
			if hang then
				new.part = hang.part
				new.spotC0 = hang.c0
				new.frame = hang.frame or BodyGear.WeaponFrame(holding, handle,
					ItemRegistry.GripFor(toClass, handle, CFrame.identity, "gear"))
				new.spot = hang.spot or "none"
				-- On the body until the hand gets there.
				grip.Enabled = false
				new.held = weld("HolsterDrawHeld", new.part, handle, new.spotC0, new.frame)
			else
				new.spot = "none"
			end
			s.new = new
			s.draw = (TIMES[new.spot] or TIMES.none)[2]
		end
	end
	if not s.old and not s.new then return end
	swaps[puppet] = s
end

-- The right arm pointed at `target` (torso space), turned the least from
-- how it last pointed (so it never flips). Returns its frame in the torso.
local function pointArm(s, target)
	local pivot = s.shoulder.C0.Position
	local to = target - pivot
	if to.Magnitude > 1e-3 then
		to = to.Unit
		s.rot = fromTo(s.dir, to) * s.rot
		s.dir = to
	end
	return CFrame.new(pivot) * s.rot * CFrame.new(-s.pa)
end

-- The left arm hanging relaxed, as a Transform for its joint.
local function leftDown(joint)
	local base = LookPose.BaseC0(joint) or joint.C0
	local rest = base * joint.C1:Inverse()
	local pivot = base.Position
	local relaxed = CFrame.new(pivot) * LEFT_DOWN * CFrame.new(-pivot) * rest
	return joint.C0:Inverse() * relaxed * joint.C1
end

local function step(s, dt)
	local puppet = s.puppet
	if not (puppet.Parent and s.torso.Parent and s.arm.Parent and s.shoulder.Parent)
		or puppet:GetAttribute("Dead") == true or BodyPose.Busy(puppet) then
		finish(puppet)
		return
	end
	s.t += dt
	local t = s.t
	local total = s.stow + s.draw
	local torsoCF = s.torso.CFrame
	local pivot = s.shoulder.C0.Position
	local target, w = s.start, 1
	local leftW = LEFT_SHARE * smooth(t / math.max(total * 0.2, 0.05))

	local old, new = s.old, s.new
	if t < s.stow then
		-- STOW: the hand to the old gun's place on the body, carrying it.
		local u = t / s.stow
		local hang = hangOf(s.rec, puppet, old.class)
		local holster = hang and (torsoCF:ToObjectSpace(hang.part.CFrame * hang.c0 * (hang.frame or CFrame.identity):Inverse()))
		-- Its copy on the body (the server's, a moment after the swap):
		-- taken into the hand.
		if not old.carry and hang and hang.gear and hang.joint then
			local handle = hang.joint.Part1
			old.c1 = ItemRegistry.GripFor(old.class, handle, s.grip, "puppet")
			old.holds = holdsOf(hang.gear, handle, old.c1)
			old.joint = hang.joint
			old.joint.Enabled = false
			old.carry = weld("HolsterDrawCarry", s.arm, handle, s.grip * old.c1:Inverse())
		end
		local release = holster and (old.holds and nearest(old.holds, holster, pivot) or holster.Position) or s.start
		old.release = release
		target = curve(s.start, VIA[old.spot] or VIA.none, release, smooth(u / 0.7))
		local A = pointArm(s, target)
		if old.carry and holster then
			-- In the hand, then seated over the last part of the way.
			local seat = smooth((u - 0.45) / 0.55)
			local inHand = A * s.grip * old.c1:Inverse()
			old.carry.C0 = A:Inverse() * inHand:Lerp(holster, seat)
		end
		s.A = A
	else
		-- Seated: back on the body's own joint.
		if old and old.carry then
			old.carry:Destroy()
			old.carry = nil
			if old.joint and old.joint.Parent then
				old.joint.Enabled = true
				rattle(old.joint.Part1 and old.joint.Part1.Position)
			end
		end
		local v = s.draw > 0 and math.clamp((t - s.stow) / s.draw, 0, 1) or 1
		local from = (old and old.release) or s.start
		if new then
			local spot = new.spot
			local via = VIA[spot] or VIA.none
			if v < GRAB then
				-- To the new gun where it is carried.
				local grabAt = POCKET
				if new.held then
					local holster = torsoCF:ToObjectSpace(new.part.CFrame * new.spotC0 * new.frame:Inverse())
					grabAt = nearest(new.holds, holster, pivot)
				end
				new.grabAt = grabAt
				target = curve(from, via, grabAt, smooth(v / GRAB))
				s.A = pointArm(s, target)
			else
				-- Taken: up to the front, into the grip.
				target = curve(new.grabAt or POCKET, via, READY, smooth((v - GRAB) / (1 - GRAB - 0.15)))
				local A = pointArm(s, target)
				if new.held then
					new.from = torsoCF:ToObjectSpace(new.part.CFrame * new.spotC0 * new.frame:Inverse())
					new.held:Destroy()
					new.held = nil
					if new.grip.Parent then new.grip.Enabled = true end
					rattle(new.handle.Position)
				end
				if new.from and new.grip.Parent then
					local out = 1 - smooth((v - GRAB) / (FREE - GRAB))
					local inHand = A * new.c0 * new.c1:Inverse()
					new.grip.C0 = (out > 0.001) and (A:Inverse() * inHand:Lerp(new.from, out) * new.c1) or new.c0
				end
				s.A = A
			end
			w = 1 - smooth((v - LET_GO) / (1 - LET_GO))
			leftW = math.min(leftW, LEFT_SHARE * (1 - smooth((v - 0.6) / 0.4)))
		else
			-- Nothing to draw: the arm back to its animation.
			s.A = pointArm(s, from)
			w = 1 - smooth(v)
			leftW = math.min(leftW, LEFT_SHARE * (1 - smooth(v)))
		end
	end

	w *= smooth(t / RAMP)
	if s.A and w > 0.001 then
		local T = s.shoulder.C0:Inverse() * s.A * s.shoulder.C1
		LookPose.Hold(s.shoulder, T, w)
	end
	if s.lshoulder and s.lshoulder.Parent and leftW > 0.001 then
		LookPose.Hold(s.lshoulder, leftDown(s.lshoulder), leftW)
	end
	if t >= total then finish(puppet) end
end

--=====================================================================
-- WATCHING BODIES
--=====================================================================

-- The new gun's grip joint is here (the server makes it after the gun).
local function gripReady(puppet, holding)
	local arm = puppet:FindFirstChild("Right Arm")
	local grip = arm and arm:FindFirstChild("WeaponGrip")
	return grip ~= nil and grip:IsA("JointInstance") and grip.Part1 ~= nil and grip.Part1:IsDescendantOf(holding)
end

local function changed(puppet, tries)
	local rec = watched[puppet]
	if not rec or not puppet.Parent then return end
	local class, holding = classOf(puppet)
	if class == rec.class then return end
	tries = tries or 0
	if class and not gripReady(puppet, holding) and tries < 6 then
		task.delay(1 / 60, changed, puppet, tries + 1)
		return
	end
	local from = rec.class
	rec.class = class
	local ok, err = pcall(begin, puppet, from, class, holding)
	if not ok then
		warn("[HolsterDraw] " .. tostring(err))
		finish(puppet)
	end
end

local function watch(puppet)
	if watched[puppet] then return end
	local rec = { class = (classOf(puppet)), hung = {} }
	watched[puppet] = rec
	local function onChild(child)
		if child.Name == "Holding" then task.defer(changed, puppet) end
	end
	puppet.ChildAdded:Connect(onChild)
	puppet.ChildRemoved:Connect(onChild)
end

local function remember(puppet)
	local rec = watched[puppet]
	if not rec then return end
	for _, child in ipairs(puppet:GetChildren()) do
		local class = child:IsA("Model") and child:GetAttribute("BodyGear") and child:GetAttribute("WeaponClass")
		if type(class) == "string" then hangOf(rec, puppet, class) end
	end
end

local function scan()
	for _, plr in ipairs(Players:GetPlayers()) do
		local body = Workspace:FindFirstChild(plr.UserId .. "RawBody")
		local puppet = body and body:FindFirstChild("Puppet")
		if puppet then
			watch(puppet)
			remember(puppet)
		end
	end
	local npcs = Workspace:FindFirstChild("NPCs")
	if npcs then
		for _, body in ipairs(npcs:GetChildren()) do
			local puppet = body:FindFirstChild("Puppet")
			if puppet and puppet:GetAttribute("FreeBody") ~= true then
				watch(puppet)
				if (tonumber(puppet:GetAttribute("BodyGearCount")) or 0) > 0 then remember(puppet) end
			end
		end
	end
end

function HolsterDraw.Update(dt)
	scanAt -= dt
	if scanAt <= 0 then
		scanAt = SCAN_EVERY
		scan()
	end
	for puppet, s in pairs(swaps) do
		local ok, err = pcall(step, s, dt)
		if not ok then
			warn("[HolsterDraw] " .. tostring(err))
			finish(puppet)
		end
	end
end

return HolsterDraw
