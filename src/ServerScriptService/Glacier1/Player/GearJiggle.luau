-- ModuleScript: GearJiggle
-- Parent: Player
--
-- GEAR ON BODIES, ALIVE: the guns slung on players' and NPCs' backs and
-- holstered on their hips, and what they wear (a shield), put there by the server
-- (BodyGearServer: each piece a model marked BodyGear, on a Weld named
-- BodyGearJoint). On this screen each one
--
--   SWINGS a little as the body moves: a spring, pushed by the body's
--   acceleration (turned into the space of the part it hangs from) -- it
--   lags when you set off, swings on when you stop, bounces as you land, and
--   each step knocks it. Turned in the body's space, round a
--   point a little above its middle (where a strap would hold it). The
--   joint's C0 is moved, from the one the server gave it (kept when first
--   seen) -- this screen's alone, never sent. Not its Transform: the body's
--   Animator writes every joint's Transform each frame, so a swing put
--   there was gone before it was drawn.
--   avi_gear_jiggle 0: still. A piece's GearJiggle scales it (0: never), and
--   avi_gear_jiggle_scale scales every piece's at once, read every frame (2
--   twice as much, 0.5 half).
--
--   RATTLES on the body's steps while it runs (avi_gear_sounds 0: quiet):
--   its GearSound -- a sound key or an asset id; the weapon's holsterSound,
--   "gear_rattle" unset -- quietly, at it.
--
-- Bodies further than RANGE from the camera are left still.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules = ReplicatedStorage:WaitForChild("GlacierModules")
local Config = require(Modules:WaitForChild("Config"))
local SoundKeys = require(Modules:WaitForChild("SoundKeys"))
local Sounds = require(script.Parent:WaitForChild("Sounds"))
local InView = require(script.Parent:WaitForChild("InView"))

local GearJiggle = {}

local SCAN_EVERY = 0.5
local RANGE = 140           -- studs from the camera
local STIFF = 170           -- the spring
local DAMP = 12             -- and how soon it settles
local PUSH = 0.0018         -- radians of swing per stud/s² of acceleration, before the spring
local BOB = 0.0008          -- studs of bob per stud/s² up or down
local MAX_SWING = 0.3       -- radians, at most
local MAX_BOB = 0.1         -- studs, at most
local SWAY = 0.035          -- radians it sways side to side with the stride, at a full run
local SWAY_PITCH = 0.015    -- and back and forth
local PIVOT_UP = 0.45       -- studs above the piece's middle it swings round
local STEP_LEN = 5          -- studs between steps at a run
local STEP_SPEED = 7        -- studs/s before steps rattle
local STEP_KICK = 0.6       -- a step's knock to the swing, at a full run

local pieces = {}           -- [model] = { joint, owner, x = Vector3, v = Vector3, jig, sound }
local movers = {}           -- [puppet] = { last, vel, accel, phase, step, stride, pace }
local scanAt = 0
local wasOn = true

local function bodyOf(plr)
	local body = Workspace:FindFirstChild(plr.UserId .. "RawBody")
	return body and body:FindFirstChild("Puppet")
end

-- One body's gear into `found`.
local function look(puppet, found)
	for _, child in ipairs(puppet:GetChildren()) do
		if child:IsA("Model") and child:GetAttribute("BodyGear") then
			local joint = child:FindFirstChild("BodyGearJoint", true)
			if joint and (joint:IsA("Weld") or joint:IsA("Motor6D")) and joint.Part0 then
				local p = pieces[child]
				if not p or p.joint ~= joint then
					-- Its C0 as the server made it: where it hangs still.
					p = { joint = joint, owner = puppet, x = Vector3.zero, v = Vector3.zero, base = joint.C0 }
				end
				p.jig = tonumber(child:GetAttribute("GearJiggle")) or 1
				p.sound = child:GetAttribute("GearSound")
				found[child] = p
			end
		end
	end
end

local function scan()
	local found = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		local puppet = bodyOf(plr)
		if puppet then look(puppet, found) end
	end
	-- NPCs' (workspace.NPCs.NPC<id>.Puppet): only those the server says wear something.
	local npcs = Workspace:FindFirstChild("NPCs")
	if npcs then
		for _, body in ipairs(npcs:GetChildren()) do
			local puppet = body:FindFirstChild("Puppet")
			if puppet and (tonumber(puppet:GetAttribute("BodyGearCount")) or 0) > 0 then look(puppet, found) end
		end
	end
	pieces = found
	for puppet in pairs(movers) do
		if not puppet.Parent then movers[puppet] = nil end
	end
end

-- A sound key for a GearSound: a key as it is, an asset id made one.
local function keyOf(sound)
	if type(sound) ~= "string" or sound == "" then return nil end
	if SoundKeys.Get(sound) then return sound end
	local digits = string.match(sound, "^%s*(%d+)%s*$") or string.match(sound, "rbxassetid://(%d+)")
	if not digits then return nil end
	local key = "gear_" .. digits
	if not SoundKeys.Get(key) then
		SoundKeys.Defs[key] = { ids = { "rbxassetid://" .. digits }, volume = 0.3, range = 35 }
	end
	return key
end

local function still(p)
	p.x, p.v = Vector3.zero, Vector3.zero
	if p.joint.Parent and p.base then p.joint.C0 = p.base end
end

-- The joint's C0 for a swing `x` (pitch, bob, roll), from where it hangs
-- still (`base`): turned in the body part's space round a point just above
-- the piece's middle, and bobbed.
local function swungC0(base, x)
	local pivot = base.Position + Vector3.new(0, PIVOT_UP, 0)
	local turn = CFrame.new(pivot) * CFrame.Angles(x.X, 0, x.Z) * CFrame.new(-pivot)
	return CFrame.new(0, x.Y, 0) * turn * base
end

-- How each body with gear moves (its root, so a leg's own swing isn't
-- counted twice), and whether a foot came down this frame: m.step is how
-- loud, or nil.
local function moveBodies(dt, camPos)
	local seen = {}
	for _, p in pairs(pieces) do seen[p.owner] = true end
	for puppet in pairs(seen) do
		local root = puppet.PrimaryPart
		local m = movers[puppet]
		if not m then
			m = { phase = 0 }
			movers[puppet] = m
		end
		m.step = nil
		if not root or (root.Position - camPos).Magnitude > RANGE then
			m.last, m.vel, m.accel = nil, nil, Vector3.zero
		else
			local pos = root.Position
			m.seen = InView.Of(pos)
			local raw = m.last and (pos - m.last) / dt or Vector3.zero
			local jumped = m.last and (pos - m.last).Magnitude > 20
			if jumped then raw = Vector3.zero end
			m.last = pos
			-- Smoothed: a body drawn from the network steps a little each frame.
			local vel = m.vel and (m.vel + (raw - m.vel) * (1 - math.exp(-18 * dt))) or raw
			local accel = (m.vel and not jumped) and (vel - m.vel) / dt or Vector3.zero
			if accel.Magnitude > 400 then accel = accel.Unit * 400 end
			m.vel, m.accel = vel, accel

			local speed = Vector3.new(vel.X, 0, vel.Z).Magnitude
			-- THE STRIDE: a sway left and right, a step each way, while it
			-- walks on the ground; how hard by its pace (eased, so it
			-- settles when it stops).
			local onGround = math.abs(vel.Y) <= 4
			local paceWant = onGround and math.clamp(speed / 20, 0, 1) or 0
			m.pace = (m.pace or 0) + (paceWant - (m.pace or 0)) * (1 - math.exp(-6 * dt))
			m.stride = ((m.stride or 0) + speed * dt / STEP_LEN * math.pi) % (2 * math.pi)
			if math.abs(vel.Y) > 4 or speed < STEP_SPEED then
				m.phase = 0
			else
				m.phase += speed * dt / STEP_LEN
				if m.phase >= 1 then
					m.phase -= math.floor(m.phase)
					m.step = math.clamp(speed / 20, 0.4, 1)
				end
			end
		end
	end
end

-- Where a worn piece hangs still: its joint's C0 as the server made it
-- (kept when first seen), or nil if it is not one this screen swings.
function GearJiggle.BaseOf(model)
	local p = model and pieces[model]
	return p and p.base or nil
end

function GearJiggle.Update(dt)
	local now = os.clock()
	if now >= scanAt then
		scanAt = now + SCAN_EVERY
		scan()
	end
	if dt <= 0 then return end
	dt = math.min(dt, 1 / 20)

	-- How much, for everything (avi_gear_jiggle_scale), live.
	local scale = math.max(tonumber(Config.avi_gear_jiggle_scale) or 1, 0)
	local on = Config.avi_gear_jiggle ~= false and scale > 0
	-- Room to swing further when it's turned up (never past ~70 degrees).
	local maxSwing = math.min(MAX_SWING * math.max(scale, 1), 1.2)
	local maxBob = math.min(MAX_BOB * math.max(scale, 1), 0.5)
	if not on and wasOn then
		for _, p in pairs(pieces) do still(p) end
	end
	wasOn = on

	local cam = Workspace.CurrentCamera
	local camPos = cam and cam.CFrame.Position or Vector3.zero
	InView.Look()
	moveBodies(dt, camPos)
	local rattle = Config.avi_gear_sounds ~= false

	for model, p in pairs(pieces) do
		local joint = p.joint
		local part = joint.Part0
		local m = movers[p.owner]
		if not (model.Parent and joint.Parent and part) then
			pieces[model] = nil
		elseif m and m.last and p.jig > 0 then
			-- (Off the screen it hangs still. It is heard all the same.)
			if on and not m.seen then
				if p.x ~= Vector3.zero then still(p) end
			elseif on then
				local a = part.CFrame:VectorToObjectSpace(m.accel or Vector3.zero)
				-- It lags: the bottom swings against where the body is going.
				local amount = p.jig * scale
				local push = Vector3.new(a.Z * PUSH, -a.Y * BOB, -a.X * PUSH) * STIFF * amount
				-- The stride's sway, as somewhere for the spring to go.
				local pace = m.pace or 0
				if pace > 0.01 then
					local s = m.stride or 0
					push += Vector3.new(math.sin(s * 2) * SWAY_PITCH, 0, math.sin(s) * SWAY) * pace * STIFF * amount
				end
				local x, v = p.x, p.v
				if m.step then
					-- A foot coming down knocks it.
					v += Vector3.new((math.random() - 0.5) * 2, -1, (math.random() - 0.5) * 2) * STEP_KICK * m.step * amount
				end
				v += (push - x * STIFF - v * DAMP) * dt
				x += v * dt
				x = Vector3.new(
					math.clamp(x.X, -maxSwing, maxSwing),
					math.clamp(x.Y, -maxBob, maxBob),
					math.clamp(x.Z, -maxSwing, maxSwing))
				p.x, p.v = x, v
				-- From where it hangs still (the server's C0).
				joint.C0 = swungC0(p.base, x)
			end
			if m.step and rattle and (part.Position - camPos).Magnitude < RANGE * 0.5 then
				local key = keyOf(p.sound)
				local at = joint.Part1 and joint.Part1.Position
				if key and at and math.random() < 0.8 then
					Sounds.PlayAt(key, at, 0.9 + math.random() * 0.25, m.step)
				end
			end
		elseif p.x ~= Vector3.zero then
			still(p)
		end
	end
end

-- gear_jiggle: every piece of gear this screen swings, on whose body, how
-- far it's swung now, and the settings -- to see whether it's found at all.
Config.Command("gear_jiggle", {
	args = {},
	help = "list the gear on bodies this screen swings, and how far each is swung now",
	run = function(ctx)
		local lines = { ("avi_gear_jiggle %s   avi_gear_jiggle_scale %s"):format(
			tostring(Config.avi_gear_jiggle), tostring(Config.avi_gear_jiggle_scale)) }
		local n = 0
		for model, p in pairs(pieces) do
			n += 1
			local m = movers[p.owner]
			table.insert(lines, ("  %s on %s (%s): swing %.1f / %.1f deg, bob %.2f, jiggle %s, moving %s"):format(
				model.Name, p.owner.Parent and p.owner.Parent.Name or "?", tostring(model:GetAttribute("BodyGear")),
				math.deg(p.x.X), math.deg(p.x.Z), p.x.Y, tostring(p.jig),
				m and m.vel and string.format("%.1f", Vector3.new(m.vel.X, 0, m.vel.Z).Magnitude) or "-"))
		end
		if n == 0 then table.insert(lines, "  none found (avi_holsters, or nobody carries anything)") end
		local reply = ctx and ctx.reply or print
		reply(table.concat(lines, "\n"))
		return true
	end,
})

return GearJiggle
