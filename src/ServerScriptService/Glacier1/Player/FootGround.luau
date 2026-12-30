-- ModuleScript: FootGround
-- Parent: Player
--
-- FEET ON THE GROUND THERE IS (avi_footik, docs/R15.md): slopes, stairs, a rock under one
-- foot. The sums are GlacierModules/Footing's; here is what they need to know: what the
-- ground is under a body and under each of its feet, and who is standing on it.
--
--   FootGround.Lower(puppet, floor, at, dt)   studs to draw a body lower than where it was
--       going to be. Whoever puts a body somewhere asks, every frame (Visuals yours,
--       init.client everybody else's). `floor`: the height of the bottom of the box it
--       moves as, `at`: the middle of it; floor nil: it has none to stand on. `over`: it is
--       upside down (UpsideDown): floor is the box's top, what it stands on a ceiling, and
--       lower is its own lower
--   FootGround.Under(puppet, root, stands, distance, dt)   what R15Skin.Pose is told of
--       the ground (its `ground`), or nil: level, or nothing to do with this one
--   FootGround.Forget(puppet)
--
-- R15 bodies only: an R6 leg has no knee. Where a body is, and what it bumps into, stays as
-- it was; what a round hits goes where the body is seen (FootDrop, on the server).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules = ReplicatedStorage:WaitForChild("GlacierModules")
local Config  = require(Modules:WaitForChild("Config"))
local Footing = require(Modules:WaitForChild("Footing"))
local GroundUnder = require(Modules:WaitForChild("GroundUnder"))
local UpsideDown = require(Modules:WaitForChild("UpsideDown"))

local FootGround = {}

local NEAR = 70              -- studs from the camera: further off nobody sees where a foot is, only the body
local QUIET = 0.3            -- seconds not posed (off the screen): it lets go
local UNPLACED = 0.15        -- seconds nobody has asked how low to draw it: something else has it (a car)
local STILL, AGAIN = 0.02, 0.2   -- a place that has moved less than this is not looked at again for so long

local bodies = setmetatable({}, { __mode = "k" })   -- [puppet] = its record

--=====================================================================
-- THE GROUND
--=====================================================================

-- (One that stands still is not asked after every frame.)
local function looker(seen, rec)
	return function(x, y, z, down)
		local now = os.clock()
		if seen.at and now - seen.at < AGAIN and now >= seen.at and math.abs(x - seen.x) < STILL
			and math.abs(z - seen.z) < STILL and math.abs(y - seen.y) < STILL then
			return seen.h, seen.nx, seen.ny, seen.nz, seen.part, seen.high
		end
		seen.at, seen.x, seen.y, seen.z = now, x, y, z
		seen.h, seen.nx, seen.ny, seen.nz, seen.part, seen.high = GroundUnder.Look(x, y, z, down, rec.over)
		return seen.h, seen.nx, seen.ny, seen.nz, seen.part, seen.high
	end
end

--=====================================================================
-- A BODY
--=====================================================================

local function record(puppet)
	local rec = bodies[puppet]
	if not rec then
		rec = { foot = Footing.New(), stands = false, quiet = 0, unplaced = 0, over = false }
		rec.middle, rec.Left, rec.Right = looker({}, rec), looker({}, rec), looker({}, rec)
		bodies[puppet] = rec
	end
	return rec
end

function FootGround.Forget(puppet) bodies[puppet] = nil end

function FootGround.Lower(puppet, floor, at, dt, over)
	local rec = bodies[puppet]
	if not rec then return 0 end
	over = over == true
	if rec.over ~= over then
		rec.over, rec.foot = over, Footing.New()
		rec.ground = nil
	end
	-- (In its own world, up being up: UpsideDown.)
	if over then floor, at = floor and -floor, at and UpsideDown.Point(at) end
	rec.quiet, rec.unplaced = rec.quiet + dt, 0
	local stands = floor ~= nil and rec.stands and rec.quiet < QUIET
	return Footing.Body(rec.foot, floor or 0, at and at.X or 0, at and at.Z or 0, stands, dt, rec.middle)
end

function FootGround.Under(puppet, root, stands, distance, dt)
	stands = stands and Config.Values.avi_footik ~= false
	local rec = stands and record(puppet) or bodies[puppet]
	if not rec then return nil end
	rec.stands, rec.quiet, rec.unplaced = stands, 0, rec.unplaced + dt
	local f = rec.foot
	if rec.unplaced > UNPLACED then f.k = 0 end
	if not f.floor or f.k <= 0 then
		if not stands and f.k <= 0 then bodies[puppet] = nil end
		return nil
	end
	if distance >= NEAR then
		f.wants = 0
		return nil
	end
	if rec.over then root = UpsideDown.Frame(root) end
	rec.root, rec.dt = root, dt
	local ground = rec.ground
	if not ground then
		ground = {}
		rec.ground = ground
		function ground.under(side, sole)
			local on = rec.root * sole
			local up, nx, ny, nz, planted = Footing.Foot(f, side, on.X, on.Y, on.Z, rec.dt, rec[side])
			local tilt = nil
			if nx then
				-- (From the world's up to the ground's, as its root has them.)
				local axis = Vector3.new(nz, 0, -nx)
				tilt = CFrame.fromAxisAngle(rec.root:VectorToObjectSpace(axis.Unit), math.acos(math.clamp(ny, -1, 1)))
			end
			return up, tilt, planted
		end
		function ground.reach(_, planted, short) Footing.Reach(f, planted, short) end
	end
	ground.up = root:VectorToObjectSpace(Vector3.new(0, 1, 0))
	return ground
end

-- Once it is posed: how much lower it would have had to be.
function FootGround.Done(puppet)
	local rec = bodies[puppet]
	if rec then Footing.Rest(rec.foot) end
end

return FootGround
