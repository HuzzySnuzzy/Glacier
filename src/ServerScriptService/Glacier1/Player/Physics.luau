-- ModuleScript: Physics
-- Fully kinematic movement. The body is ANCHORED; Roblox's solver never moves
-- it. We own position, velocity, gravity and collision entirely.
--
-- Collision geometry is boxes, including rotated clip brushes standing in for
-- wedges. Sweeps use Blockcast (exact for boxes); overlap tests use SAT so
-- rotated brushes resolve correctly.
--
-- Requires in State: velocity, coyoteTimer, jumpBufferTimer, groundNormal,
--                    duckLift, sgsGrace, wantsStand, forwardMoveAxis,
--                    surfaceFriction, brakingWindowElapsed, ladderTimeout,
--                    prevCrouchStance, duckFraction, isDucked, isProneStance,
--                    cameraRoll, noclip
-- Requires in Character.Spawn: body.Anchored = true, body.CanCollide = false

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local State   = require(script.Parent.State)
local Math    = require(script.Parent.MovementMath)
local Visuals = require(script.Parent.Visuals)
local Sounds  = require(script.Parent.Sounds)
local ViewBob = require(script.Parent.ViewBob)
local Flinch  = require(script.Parent.Flinch)
local ViewSway = require(script.Parent.ViewSway)
local HullCollision = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("HullCollision"))
local UpsideDown = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("UpsideDown"))
local TerrainHull = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("TerrainHull"))
local MoveShapes = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("MoveShapes"))
local Water = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Water"))
local Regions = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Regions"))
local PlayerMods = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("PlayerMods"))
local JumpPadRide = require(script.Parent:WaitForChild("JumpPadRide"))
local BodyBoxes = require(script.Parent:WaitForChild("BodyBoxes"))
local Flip = require(script.Parent:WaitForChild("Flip"))
local Conveyors = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Conveyors"))

-- GRAVITY WHERE YOU ARE (a region's World_Gravity: 0.16 the Moon, 0 none),
-- looked up a few times a second rather than every tick.
local gravityAt, gravityScale = -math.huge, 1
local function gravityScaleAt(point)
	local now = os.clock()
	if now - gravityAt > 0.1 then
		gravityAt = now
		-- The mod menu's Low Gravity / Moon (GravityScale on the player) on top.
		gravityScale = Regions.GravityAt(UpsideDown.World.Turn(point)) * PlayerMods.Scale(Players.LocalPlayer, "GravityScale", 0, 4)
		State.gravityScale = gravityScale
	end
	return gravityScale
end

local Physics = {}

-- EVERYTHING IN HERE IS IN YOUR OWN WORLD, up being up: positions, velocity, normals,
-- view angles. Upside down (UpsideDown), what it asks of the real one is asked through
-- World, turned over, and Commit puts you back out there. Ask workspace nothing yourself.
local World = UpsideDown.World
local turn = World.Turn

local JETPACK_RISE = 38      -- studs/s the mod menu's jetpack climbs at

local accumulator = 0
local arrivedBody = nil

local MAX_BUMPS = 4          -- planes resolved against per move
local SKIN = 0.02            -- gap kept between hull and geometry
local UPRIGHT_Y = 0.3        -- a face whose normal leans less than this is a wall
local WEDGED_SPEED = 20      -- studs/s: held between two steep faces only when slower than this
local DIVE_LONGEST = 2.5     -- seconds a dive may hold the controls
local JUMP_LEAST = 0.1   -- seconds a jump is one, whatever it meets
local BOUNCE_LOW, BOUNCE_HIGH = 0.34, 0.75   -- a bounce's face: 41 to 70 degrees steep (its normal's Y)
local BOUNCE_ON = 0.6        -- met within about 53 degrees of straight on: along it is a surf
local BOUNCE_RUN = 6         -- studs/s across the ground, at least: dropped onto it, you slide off
local BOUNCE_KEYS = 0.41     -- the strafe angle: the lesser key's share of the greater (a stick 22 to 68 degrees off)
local BOUNCE_LINE = 0.82     -- and going within 35 degrees of the way the two push
local GROUND_NORMAL_Y = 0.75 -- steeper than this is not walkable (~41 degrees)
local CARRY_MAX = 25        -- studs a floor may move under you in one tick and still carry you
-- The floor's speed is measured over the time since it LAST moved, not one
-- tick: a mover is placed once a rendered frame, and the steps in between
-- see it still -- measured a tick at a time, its speed came out several
-- times too high on one step and nothing on the next. Still for longer than
-- this, it is stopped.
local CARRY_STILL = 0.1
local carryClock, carryMovedAt = 0, 0
local SLIDE_UP = 0.6        -- seconds a slide (a Conveyor with Slide) takes to have you at its speed
local SLIDE_STEER = 7       -- studs/s you can lean across it
local SLIDE_GRIP = 26       -- studs/s^2 that takes
local DEPEN_EPS = 0.001      -- overlap below this is float noise
local ARRIVED = 3            -- studs from where the last tick left you: put there, not moved
local GROUND_WAIT = 12       -- seconds to wait for the terrain under a spawn to arrive
local EPS = 1e-4

-- LADDER

-- WHICH FACE you are climbing: a SIDE, never the top or the bottom. It was
-- whichever face you were furthest out from, and standing on (or dropping
-- onto) a ladder's top that was the top: a "ladder" facing up, climbed by
-- sliding across it, with no way to walk off. A slab of a ladder -- thin one
-- way, wide the other -- is climbed on its broad faces, whichever side you
-- are; a square post on whichever side is nearest. Its own up is whichever
-- of its axes is nearest the world's, so a ladder built lying on its side
-- and turned upright still works.
local function ladderNormalFor(part, playerPos)
	local cf, size = World.FrameOf(part), part.Size
	local lp = cf:PointToObjectSpace(playerPos)
	local axes = {
		{ Vector3.xAxis, size.X, lp.X },
		{ Vector3.yAxis, size.Y, lp.Y },
		{ Vector3.zAxis, size.Z, lp.Z },
	}
	local upI, best = 2, -1
	for i, a in ipairs(axes) do
		local y = math.abs(cf:VectorToWorldSpace(a[1]).Y)
		if y > best then upI, best = i, y end
	end
	local a, b
	for i, e in ipairs(axes) do
		if i ~= upI then
			if a then b = e else a = e end
		end
	end
	local pick
	if a[2] < b[2] * 0.75 then
		pick = a
	elseif b[2] < a[2] * 0.75 then
		pick = b
	else
		pick = (math.abs(a[3]) / a[2] >= math.abs(b[3]) / b[2]) and a or b
	end
	return cf:VectorToWorldSpace(pick[1] * (pick[3] >= 0 and 1 or -1))
end

-- The highest point of a ladder.
local function ladderTop(part)
	local cf, h = World.FrameOf(part), part.Size * 0.5
	return cf.Position.Y + math.abs(cf.RightVector.Y) * h.X
		+ math.abs(cf.UpVector.Y) * h.Y + math.abs(cf.LookVector.Y) * h.Z
end

-- A ladder within reach, its face, and its top. Not one whose top is level
-- with your feet or below them: you are standing on it, or on what it leads
-- up to, and it no longer holds you -- the top of a climb is where it lets
-- go (5b carries you over), and a ladder sticking up past a floor's edge no
-- longer grabs whoever walks by on that floor.
local function findLadder(pos, size, op)
	local reach = Config.mv_ladderGrabRange or 0.6
	local probe = size + Vector3.new(reach * 2, 0, reach * 2)
	local feet = pos.Y - size.Y * 0.5
	for _, part in ipairs(World.PartsIn(pos, probe, op)) do
		if CollectionService:HasTag(part, "Ladder") then
			local top = ladderTop(part)
			if top - feet > 0.05 then
				return part, ladderNormalFor(part, pos), top
			end
		end
	end
	return nil
end

--=====================================================================
-- HULL COLLISION  (ReplicatedStorage.GlacierModules.HullCollision)
--=====================================================================
-- SAT against each part's box, the engine's own geometry for wedges and
-- meshes, and the depenetration pass -- shared with NPCs (NPCServer), so a
-- wall that stops a player stops them too.
local IntersectOBB = HullCollision.IntersectOBB
local Overlap = HullCollision.Overlap


--=====================================================================
-- CASTING
--=====================================================================

-- Swept AABB: the GoldSrc hull, natively. Identity rotation means the hull
-- never turns with the camera, which is what makes CS collision deterministic.
local function Sweep(pos, size, displacement, params)
	if displacement.Magnitude < 1e-5 then return nil end
	return World.Boxcast(pos, size, displacement, params)
end

-- Everything the movement hull must never see. Your own body and puppet,
-- obviously -- and dropped weapons, which are PROPS: a rifle lying on the
-- floor is not level geometry, and letting one into these casts means it
-- blocks a step, counts as "occupied" against an uncrouch, and can wedge you
-- against a wall. Every other system may still hit them; this is the one that
-- decides where a player can stand.
--
-- Re-looked-up rather than cached once: workspace.WeaponDrops is created by
-- the server and may not exist when this module loads, and a map reload can
-- replace it.
local dropFolder

-- Effects are not ground: BulletFX holds tracers, holes and the shards a
-- broken prop throws (PropFX), which you walk through, not on.
local fxFolder = nil
local ragdollFolder = nil
-- LOOSE folders (attribute GlacierLoose: a pack's drops, as WeaponDrops)
-- are props too -- once shot, their things tumble about on boxes of their
-- own. Looked for again every second.
local looseFolders, looseAt = {}, -math.huge
-- NPCs and other players are not level geometry either: their bodies are
-- moving, animated limbs (and a Humanoid sets a head and torso solid on its
-- own), so a hull that met them could stand on a head, be jumped clean over,
-- or be shoved out of one into a wall. What is in your way is the box each
-- moves as, by a rule of its own (Player/BodyBoxes).
local npcFolder = nil
local function ignoreList(body, puppet)
	if os.clock() - looseAt > 1 then
		looseAt = os.clock()
		table.clear(looseFolders)
		for _, child in ipairs(workspace:GetChildren()) do
			if child:GetAttribute("GlacierLoose") == true then table.insert(looseFolders, child) end
		end
	end
	if not (dropFolder and dropFolder.Parent) then
		dropFolder = workspace:FindFirstChild("WeaponDrops")
	end
	if not (fxFolder and fxFolder.Parent) then
		fxFolder = workspace:FindFirstChild("BulletFX")
	end
	-- Ragdolls are this client's alone (Player/Ragdoll): walking into one the
	-- server cannot see would move you where nobody else agrees you are.
	if not (ragdollFolder and ragdollFolder.Parent) then
		ragdollFolder = workspace:FindFirstChild("Ragdolls")
	end
	if not (npcFolder and npcFolder.Parent) then
		npcFolder = workspace:FindFirstChild("NPCs")
	end
	local list = { body, puppet }
	-- Nothing under the camera is in the world: your arms, the knife's,
	-- what a scope or the menu shows. A rig there with a Humanoid gets its
	-- Torso and Head made solid again by Roblox -- sitting in your own head,
	-- it would shove you out of it, through walls (the knife did).
	local cam = workspace.CurrentCamera
	if cam then table.insert(list, cam) end
	if npcFolder then table.insert(list, npcFolder) end
	for _, hull in ipairs(BodyBoxes.Hulls()) do table.insert(list, hull) end
	if dropFolder then table.insert(list, dropFolder) end
	if fxFolder then table.insert(list, fxFolder) end
	if ragdollFolder then table.insert(list, ragdollFolder) end
	for _, f in ipairs(looseFolders) do
		if f ~= dropFolder and f.Parent then table.insert(list, f) end
	end
	return list
end

-- Roblox casts hit a part whether or not it COLLIDES. CanQuery is what gates
-- them by default, and CanCollide is ignored entirely -- so every decorative
-- non-collidable part in a map was a solid wall to the movement sweeps, while
-- IsOccupied below (which does check part.CanCollide) considered the same part
-- empty space. The two halves of the collision system disagreed: a
-- non-collidable part could block a step and stop a slide, but could never
-- push you out of itself.
--
-- RespectCanCollide settles it in favour of CanCollide, which is what a mapper
-- means by the property. Assigned through pcall because it is a relatively
-- recent addition and an unknown property assignment is an error, not a
-- no-op -- on a client old enough to lack it the behaviour is simply what it
-- was before.
-- Behind a cvar, because it changes what counts as solid. A map built against
-- the old behaviour can have surfaces that are non-colliding and were relied
-- on anyway, and when those vanish it reads as the movement code breaking
-- rather than as the map. One command settles which it is.
-- And asked as the movement: meshes and wedges in the map are not met
-- (ReplicatedStorage.GlacierModules.MoveShapes, mv_ignoreMeshes / mv_ignoreWedges).
local function respectCanCollide(params)
	MoveShapes.Apply(params)
	if Config.mv_respectCanCollide == false then return params end
	pcall(function() params.RespectCanCollide = true end)
	return params
end

local function MakeParams(body, puppet)
	local p = RaycastParams.new()
	p.FilterDescendantsInstances = ignoreList(body, puppet)
	p.FilterType = Enum.RaycastFilterType.Exclude
	-- Terrain water is swum in (Water), not stood on: casts would otherwise
	-- meet its surface as a floor.
	p.IgnoreWater = true
	return respectCanCollide(p)
end

local function MakeOverlapParams(body, puppet)
	local op = OverlapParams.new()
	op.FilterDescendantsInstances = ignoreList(body, puppet)
	op.FilterType = Enum.RaycastFilterType.Exclude
	op.MaxParts = 16
	return respectCanCollide(op)
end

-- The same query WITHOUT the CanCollide filter, for finding things you are
-- meant to pass through.
--
-- A ladder is a trigger volume, not a wall: you walk INTO the brush and climb
-- it, so it is CanCollide false in every map that has one. Sharing the
-- collision params meant switching those on to respect CanCollide silently
-- deleted every ladder in the game from the search -- the movement code was
-- correct and simply never saw them.
--
-- MaxParts is higher because this query is not looking for the nearest
-- blocker but for one tagged part among whatever decoration shares the space.
local function MakeTriggerParams(body, puppet)
	local op = OverlapParams.new()
	op.FilterDescendantsInstances = ignoreList(body, puppet)
	op.FilterType = Enum.RaycastFilterType.Exclude
	op.MaxParts = 32
	return op
end

-- (The terrain is asked after by itself: no box query has it -- TerrainHull.)
local function IsOccupied(pos, size, op, tolerance)
	return HullCollision.IsOccupied(pos, size, op, tolerance) or TerrainHull.In(pos, size, tolerance)
end

--=====================================================================
-- SURFACE FRICTION  (Source: m_surfaceFriction, PB: GetFrictionFromHit)
--=====================================================================

-- Source scales BOTH friction and ground acceleration by the surface's
-- friction value, which is why ice feels slippery to stop on AND slow to get
-- moving on. PB clamps to 1.0 so only surfaces BELOW the reference matter.
-- Roblox's Plastic sits at 0.3, so that's our stand-in for Source's 1.0.
local function SurfaceFrictionFor(part)
	if not part or not (Config.sv_surfacefriction ~= false) then return 1 end
	local props = part.CurrentPhysicalProperties
	if not props then return 1 end
	local ref = Config.mv_surfaceFrictionRef or 0.3
	if ref <= 0 then return 1 end
	return math.clamp(props.Friction / ref, Config.mv_minSurfaceFriction or 0.1, 1)
end

--=====================================================================
-- EDGE FRICTION  (Source PM_Friction)
--=====================================================================

-- Trace down from a point ahead of the feet. Nothing under it means we're
-- about to walk off a ledge, so friction is doubled. This is the entire
-- reason Source players can stop on a crate edge instead of sliding off.
local function EdgeFrictionMultiplier(pos, hullSize, vel, params, bodyScale, hasInput, ducked)
	local mult = Config.sv_edgefriction or 2
	if mult <= 1 then return 1 end

	-- PB gates it to braking only; GoldSrc applied it unconditionally.
	if hasInput and (Config.mv_edgeFrictionOnlyWhenBraking ~= false) then
		if not (ducked and (Config.mv_edgeFrictionAlwaysWhenCrouching ~= false)) then
			return 1
		end
	end

	local flat = Vector3.new(vel.X, 0, vel.Z)
	if flat.Magnitude < 0.1 then return 1 end

	local ahead = flat.Unit * ((Config.mv_edgeFrictionDist or 1.45) * bodyScale)
	local origin = pos + ahead - Vector3.new(0, hullSize.Y * 0.5, 0)
	local depth = (Config.mv_edgeFrictionHeight or 3.1) * bodyScale

	local hit = World.Raycast(origin, Vector3.new(0, -depth, 0), params)
	return hit and 1 or mult
end

local GatherCandidates = HullCollision.GatherCandidates

-- Out of the parts and out of the terrain, by turns, the terrain last: a rock
-- lying on it may push you into the ground, but never leaves you there.
local function Depenetrate(pos, size, op)
	local pushes = 0
	for _ = 1, 3 do
		local out, n = HullCollision.Depenetrate(pos, size, op)
		local more
		pos, more = TerrainHull.Out(out, size)
		pushes = pushes + (n or 0) + more
		if more == 0 then break end
	end
	return pos, pushes
end

--=====================================================================
-- MOVE AND SLIDE  (PM_FlyMove)
--=====================================================================

-- noUp: while grounded, never let a clip produce upward velocity. Clipping a
-- flat vector against a slope yields +Y, which launches us off ramps.
-- Step-up owns climbing.
-- Returns pos, vel, blocked, blockNormal, wallNormal. blockNormal is the first
-- surface that actually stopped progress; the caller needs it to tell a wall
-- from a ramp. wallNormal is the upright face met most squarely (or nil).
-- Rate-limited, because a wedge reports every tick and would bury the console.
local lastStopReport = 0

local function reportStop(reason, before, after, planeCount)
	if not Config.mv_debugStops then return end

	local flatBefore = Vector3.new(before.X, 0, before.Z).Magnitude
	local flatAfter  = Vector3.new(after.X, 0, after.Z).Magnitude
	if flatBefore < 20 or flatAfter > flatBefore * 0.5 then return end

	local now = os.clock()
	if now - lastStopReport < 1 then return end
	lastStopReport = now

	warn(("[mv] %s took %.0f -> %.0f studs/s (%d planes)")
		:format(reason, flatBefore, flatAfter, planeCount))
end

-- The face slid along last, and when: what is met right after it may be only
-- the edge of the next one (HullCollision.PastSeam).
local slidOn, slidAt = nil, -math.huge
local function PastSeam(hit, pos, size, displacement, params)
	if not slidOn or (State.gameTime or 0) - slidAt > 0.1 then return hit, pos end
	return HullCollision.PastSeam(hit, pos, size, displacement, slidOn, params)
end

local function MoveAndSlide(pos, vel, size, dt, params, noUp)
	local remaining = dt
	local planes = {}
	local blocked = false
	local blockNormal = nil
	local wallNormal, squarest = nil, -0.5
	local onRamp = false   -- stopped by a face you could walk up (noUp)
	local going = Vector3.new(vel.X, 0, vel.Z)
	going = going.Magnitude > 0.001 and going.Unit or Vector3.zero
	local overbounce = Config.mv_surfOverbounce or 1.0
	local boostFix = Config.mv_slopeBoostFix

	for bump = 1, MAX_BUMPS do
		if vel.Magnitude < 0.001 or remaining <= 0 then break end

		local displacement = vel * remaining
		local hit = Sweep(pos, size, displacement, params)
		if hit then hit, pos = PastSeam(hit, pos, size, displacement, params) end

		if not hit then
			pos = pos + displacement
			break
		end

		blocked = true
		if not blockNormal then blockNormal = hit.Normal end
		if math.abs(hit.Normal.Y) < UPRIGHT_Y and hit.Normal:Dot(going) < squarest then
			wallNormal, squarest = hit.Normal, hit.Normal:Dot(going)
		end

		-- THE GAP IS KEPT OFF THE FACE, as Quake's trace keeps it, not along
		-- the way you are going. Kept along the way, a wall met at a shallow
		-- angle was left a hair's breadth away -- 0.0007 studs at two degrees
		-- -- and sliding on from there, a wall panel standing 0.005 proud of
		-- the last, or a seam the cast catches on, was a face met head on:
		-- from a sprint to a dead stop against nothing you could see.
		local into = -hit.Normal:Dot(vel.Unit)
		local back = into > 0.01 and SKIN / into or SKIN
		local travel = math.max(hit.Distance - back, 0)
		pos = pos + vel.Unit * travel
		remaining = remaining - (travel / vel.Magnitude)

		-- AND GIVEN BACK where the want of it stops you. Going along one
		-- triangle of a mesh uses up the gap to the next, a degree or two
		-- round from it; with none left the way along that one is stopped at
		-- nothing too, and so on: no way at all, along a face you should be
		-- sliding on. Not at the first thing met: pressed to a wall or a ramp
		-- you are against it every tick, and surfing is that.
		local gap = hit.Distance * math.max(into, 0)
		if bump > 1 and travel < 0.001 and gap < SKIN * 0.5 then
			local off = hit.Normal * (SKIN - gap)
			local met = Sweep(pos, size, off, params)
			pos = pos + (met and off.Unit * (met.Distance * 0.5) or off)
		end

		if into < 0.35 then slidOn, slidAt = hit.Normal, State.gameTime or 0 end

		-- Walkable surface while grounded: step-up owns it. Clipping here
		-- bleeds speed into +Y, and where two walkable planes meet -- a ramp
		-- crest -- the seam projection would zero us out entirely.
		if noUp and hit.Normal.Y >= GROUND_NORMAL_Y then onRamp = true break end

		-- Skip planes we already know, or the cross product below runs on two
		-- copies of the same normal and freezes us.
		--
		-- THE LATER ONE COUNTS, of two as near as that. They need not be one
		-- face: the triangles of a mesh's wall, or of a ramp, are a degree or
		-- two apart, and going along the first is still going into the next.
		-- With the first kept, that next one was met again and again, with
		-- nothing to slide along it by: a wall scraped at a sprint, a ramp
		-- surfed, and you hung there at full speed, going nowhere.
		local duplicate = false
		for i, p in ipairs(planes) do
			if p:Dot(hit.Normal) > 0.999 then
				planes[i] = hit.Normal
				duplicate = true
				break
			end
		end
		if not duplicate then table.insert(planes, hit.Normal) end

		local speedBefore = vel.Magnitude

		-- Accept the first clip that doesn't drive us into a known plane.
		local resolved = false
		for i, n in ipairs(planes) do
			local candidate = Math.ClipVelocity(vel, n, overbounce)

			-- Source's HandleSlopeBoosting. Clipping against a downward-facing
			-- ramp can RAISE speed -- that is surf. Off by default because
			-- turning it on kills surf maps outright.
			if boostFix and candidate.Magnitude > speedBefore and speedBefore > 0.001 then
				candidate = candidate.Unit * speedBefore
			end

			local ok = true
			for j, n2 in ipairs(planes) do
				if j ~= i and candidate:Dot(n2) < -0.01 then ok = false break end
			end
			if ok then
				vel = candidate
				resolved = true
				break
			end
		end

		-- Nothing slid cleanly against a single plane.
		--
		-- The old answer was to jump straight to the crease of planes[1] and
		-- planes[2], and that is what turned a fast scrape along a wall into a
		-- dead stop. A wall built from more than one brush presents faces whose
		-- normals differ by a few degrees; both get recorded, and two
		-- near-parallel VERTICAL planes cross to a VERTICAL line. Projecting
		-- velocity onto it keeps the fall and throws away every bit of the
		-- horizontal speed -- which reads, correctly, as losing everything to a
		-- surface you barely touched.
		--
		-- Clip against each blocking plane in turn instead. The result sits
		-- inside all of their half-spaces, and for two faces of the same wall
		-- that is simply sliding along the wall: a 300 stud/s scrape across two
		-- planes ten degrees apart comes out at 301, not at 40.
		if not resolved then
			local candidate = vel
			for _, n in ipairs(planes) do
				if candidate:Dot(n) < 0 then
					candidate = Math.ClipVelocity(candidate, n, overbounce)
				end
			end

			local trapped = false
			for _, n in ipairs(planes) do
				if candidate:Dot(n) < -0.01 then trapped = true break end
			end

			if not trapped then
				reportStop("sequential clip", vel, candidate, #planes)
				vel = candidate
			else
				-- A real corner, where no direction satisfies every plane at
				-- once. Now the crease is right -- but from the two MOST
				-- OPPOSED planes, not whichever two arrived first, which need
				-- not be the pair doing the trapping.
				local dir, best = nil, 0
				for i = 1, #planes do
					for j = i + 1, #planes do
						local cross = planes[i]:Cross(planes[j])
						local mag = cross.Magnitude
						if mag > best then dir, best = cross / mag, mag end
					end
				end

				if dir and best > 0.001 then
					local creased = dir * vel:Dot(dir)
					reportStop("crease projection", vel, creased, #planes)
					vel = creased
				else
					-- Every pair is degenerate: there is no crease to be
					-- trapped in, so slide on the last plane rather than stop.
					local slid = Math.ClipVelocity(vel, planes[#planes], overbounce)
					reportStop("degenerate crease", vel, slid, #planes)
					vel = slid
				end
			end
		end

		if noUp and vel.Y > 0 then
			vel = Vector3.new(vel.X, 0, vel.Z)
		end
	end

	return pos, vel, blocked, blockNormal, wallNormal, onRamp
end

--=====================================================================
-- STEP UP  (PM_StepUp)
--=====================================================================

-- Run the move twice: once normally, once lifted by maxStep then dropped. Take
-- whichever got further horizontally. This is also how ramps are climbed --
-- velocity stays flat and the step machinery ascends, so horizontal speed is
-- never reduced by the slope angle.
--
-- AIRBORNE STEPPING. Source only steps in WalkMove, so a lip an inch high
-- stops a bhop dead and a seam between two surf brushes ends the run. Stepping
-- is allowed in the air here, under different rules, because a player in the
-- air has nothing to stand on and needs nothing to stand on -- see the two
-- branches below.
--
-- `grounded` is passed SEPARATELY from maxStep. It used to be inferred
-- (noUp = maxStep > 0), which quietly made the two the same thing: switching
-- air-stepping on that way would also switch noUp on, and noUp exists to
-- suppress exactly the +Y that clipping against a ramp produces. That is surf.
local faceMet = nil   -- the first face the last move met (its normal), or nil
local MoveWithStep
function MoveWithStep(pos, vel, size, dt, params, op, maxStep, grounded, slipped)
	local noUp = grounded
	local flatPos, flatVel, blocked, blockNormal, wall, onRamp = MoveAndSlide(pos, vel, size, dt, params, noUp)
	faceMet = blockNormal

	if not blocked or maxStep <= 0 then
		return flatPos, flatVel, wall
	end

	-- AIRBORNE: only step over near-VERTICAL faces.
	--
	-- Without this the feature eats surf. A ramp does not obstruct the lifted
	-- move, so the lifted move travels further, wins the comparison below, and
	-- is taken -- which means hopping OVER the ramp instead of clipping along
	-- it, and the clip is the entire mechanism that converts a fall into
	-- speed. The player sails past the ramp still falling at -40.
	--
	-- A lip and a ramp are told apart the only way they can be: by how steep
	-- the thing that stopped you is. Near-vertical is a face to get over,
	-- anything flatter is a surface to slide on.
	if not grounded and blockNormal then
		local limit = Config.mv_airStepMaxNormalY or 0.3
		if math.abs(blockNormal.Y) > limit then
			return flatPos, flatVel, wall
		end
	end

	local upHit = Sweep(pos, size, Vector3.new(0, maxStep, 0), params)
	local upDist = upHit and math.max(upHit.Distance - SKIN, 0) or maxStep
	-- Held down by the wall beside you: one that leans over you by a hair, and
	-- no gap left to it (a mesh's walls do; upright ones never come into it).
	-- Asked again from the gap you should have, or the floor's next rise there
	-- is a dead end.
	if upHit and upDist <= 0.01 and math.abs(upHit.Normal.Y) < UPRIGHT_Y then
		local off = upHit.Normal * SKIN
		if not Sweep(pos, size, off, params) then
			upHit = Sweep(pos + off, size, Vector3.new(0, maxStep, 0), params)
			upDist = upHit and math.max(upHit.Distance - SKIN, 0) or maxStep
			pos = pos + off
		end
	end

	-- UNDER A LIP. A wall built of layers is not one face: the next one up
	-- stands out over the last, by a stud's hundredth or by a trim's width,
	-- and going up a ramp or a stair beside it your head comes up under that.
	-- With no lift there is no step, and a ramp is climbed by nothing else:
	-- a dead stop, at a thing you would never notice walking past. So you go
	-- past it: aside by what it stands out, as round a corner (section below),
	-- and up. Not under what is really over you: no way aside, no change.
	local function noStep()
		if not (grounded and upHit and upHit.Normal.Y < -UPRIGHT_Y) or slipped then return flatPos, flatVel, wall end
		local went = Vector3.new(flatPos.X - pos.X, 0, flatPos.Z - pos.Z).Magnitude
		local due = Vector3.new(vel.X, 0, vel.Z).Magnitude * dt
		if due < 0.001 or went > due * 0.7 then return flatPos, flatVel, wall end
		local aside, need = HullCollision.FromUnder(pos, size, maxStep, upDist, wall or slidOn, vel,
			math.max(math.clamp(tonumber(Config.mv_cornerSlide) or 0.25, 0, 0.5) * 2, SKIN * 4), params)
		if not aside then return flatPos, flatVel, wall end
		if need > due then return pos + aside * due, vel, wall end   -- (the rest of it next tick)
		return MoveWithStep(pos + aside * need, vel, size, dt, params, op, maxStep, grounded, true)
	end
	if upDist <= 0.01 then return noStep() end

	local stepPos = pos + Vector3.new(0, upDist, 0)

	-- Never move across from a position we haven't confirmed is clear: sweeps
	-- originating inside geometry return nil and we'd pass straight through.
	if IsOccupied(stepPos, size, op) then return noStep() end

	local acrossPos, acrossVel = MoveAndSlide(stepPos, vel, size, dt, params, noUp)

	local downHit = Sweep(acrossPos, size, Vector3.new(0, -(upDist + 0.1), 0), params)

	if grounded then
		-- On the ground a step is only a step if it ends somewhere you can
		-- stand: landing on a 60-degree face is a slide, not a stair.
		local drop = downHit and math.max(downHit.Distance - SKIN, 0) or math.huge
		if not downHit or downHit.Normal.Y < GROUND_NORMAL_Y then
			-- OFF THE SIDE OF A RAMP is the other thing it can be: there is
			-- nothing to stand on past the edge, and the ramp stops the flat
			-- move dead, so on the last inch of it you hung in a full sprint.
			-- You walk off it, as off any edge: no higher than you were.
			if not onRamp or drop < upDist - SKIN then return noStep() end
			drop = upDist
		end
		acrossPos = acrossPos + Vector3.new(0, -drop, 0)
	else
		-- Airborne there is nothing to land on and nothing to require, so the
		-- walkable test is dropped -- requiring it is what would leave a surf
		-- ramp's seams (steep on both sides) still blocking.
		--
		-- The lift is handed back in full when the sweep finds nothing beneath,
		-- so clearing a lip never grants free height. The only thing kept is
		-- horizontal progress, which is the entire point.
		local drop = downHit and math.max(downHit.Distance - SKIN, 0) or upDist
		-- NOT UP A SLOPE TOO STEEP TO STAND ON. A face steeper than
		-- mv_airStepMaxNormalY passes the near-vertical test above, but if it
		-- leans back at all the lifted move finds room to go forward, and the
		-- drop lands straight back on that same face, a step higher -- every
		-- tick, so a player pressing into it rode all the way up. Landing on
		-- the very face that stopped you is climbing it, not clearing it: a
		-- lip's top, or the next surf ramp past a seam, is another face, and
		-- those still step.
		if downHit and blockNormal and downHit.Normal.Y < GROUND_NORMAL_Y
			and downHit.Normal:Dot(blockNormal) > 0.95 and upDist - drop > 0.05 then
			return flatPos, flatVel, wall
		end
		acrossPos = acrossPos + Vector3.new(0, -math.min(drop, upDist), 0)
	end

	-- The drop only checks the column beneath acrossPos, not what we straddle.
	if IsOccupied(acrossPos, size, op) then return noStep() end

	local flatGain = (Vector3.new(flatPos.X, 0, flatPos.Z) - Vector3.new(pos.X, 0, pos.Z)).Magnitude
	local stepGain = (Vector3.new(acrossPos.X, 0, acrossPos.Z) - Vector3.new(pos.X, 0, pos.Z)).Magnitude

	-- Only keep the lift if it actually bought horizontal distance. This is
	-- also the whole anti-climbing argument for air-stepping: pressed against
	-- a flat wall the lifted move is blocked by the same wall, gains nothing,
	-- and is discarded -- so a player cannot ratchet up a surface a step per
	-- tick. Geometry that yields distance for a small lift is, by definition,
	-- a ledge rather than a wall.
	if stepGain > flatGain then
		if grounded then
			State.stepUpCount = (State.stepUpCount or 0) + 1
			-- Stepping up is a position change, not an upward launch.
			return acrossPos, Vector3.new(acrossVel.X, math.min(acrossVel.Y, 0), acrossVel.Z)
		end

		State.airStepCount = (State.airStepCount or 0) + 1
		-- Vertical velocity is left alone in the air. Applying the grounded
		-- clamp would eat the rise out of a jump and flatten a surf climb.
		return acrossPos, acrossVel
	end

	return noStep()
end

--=====================================================================
-- ROUND A CORNER  (mv_cornerSlide)
--=====================================================================

-- The upright face `wall` stopped you; if you would clear it by going a
-- little to one side (HullCollision.WayRound), you go round it: that way, at
-- the speed you had, which you keep. A step or two and you are past.
local function RoundCorner(from, vel, pos, slid, wall, size, dt, params)
	local reach = math.clamp(tonumber(Config.mv_cornerSlide) or 0.25, 0, 1)
	local flat = Vector3.new(vel.X, 0, vel.Z)
	local speed = flat.Magnitude
	if reach <= 0 or speed < 0.5 then return pos, slid end
	-- Most of the speed kept: a slide, not a stop.
	if Vector3.new(slid.X, 0, slid.Z).Magnitude > speed * 0.7 then return pos, slid end
	local side = HullCollision.WayRound(pos, size, wall, flat, reach, params)
	if not side then return pos, slid end
	local went = Vector3.new(pos.X - from.X, 0, pos.Z - from.Z).Magnitude
	return pos + side * math.clamp(speed * dt - went, 0, reach), Vector3.new(vel.X, slid.Y, vel.Z)
end

--=====================================================================
-- TRICKS  (mv_tricks): speed out of a slope, height out of a fall
--=====================================================================

-- No faster over the ground than mv_trickMaxSpeed, by a trick: `flat` cut to
-- it, or to the `had` you brought, if that was more already.
local function trickCap(flat, had)
	local cap = tonumber(Config.mv_trickMaxSpeed) or 60
	if cap <= 0 then return flat end
	cap = math.max(cap, had)
	return flat.Magnitude > cap and flat.Unit * cap or flat
end

-- DOWNHILL HOPS. Landing on a slope going down it, the fall is part of the
-- way along it: what of it would be speed over the ground, along the way
-- you are going. Kept for the moment (section 3) and yours if you jump at
-- once (section 5): stay down and there is nothing.
local function downhillGain(flat, fall, normal)
	local lean = Vector3.new(normal.X, 0, normal.Z)
	if fall <= 0 or lean.Magnitude < 0.05 or flat.Magnitude < 5 then return 0 end
	local into = Vector3.new(flat.X, -fall, flat.Z):Dot(normal)
	return math.max((lean * -into):Dot(flat.Unit), 0)
end

-- THE STRAFE ANGLE: a forward or back key held with a side one (or a stick
-- pushed between the two), going the way they push. So a tap of the side key
-- as you land is not it: you ran up that way, or turned to it in the air.
local function strafing(way)
	local ahead, side = math.abs(State.forwardMoveAxis or 0), math.abs(State.sideMoveAxis or 0)
	if math.max(ahead, side) <= 0 or math.min(ahead, side) < BOUNCE_KEYS * math.max(ahead, side) then return false end
	local wish = State.wishDir or Vector3.zero
	return wish.Magnitude > 0.1 and wish.Unit:Dot(way) >= BOUNCE_LINE
end

-- BOUNCES, as in the older Call of Duty games: a fast fall onto a face too
-- steep to stand on, strafed into, is turned up along it with nothing lost.
-- The way you were going is kept, all of the speed is, and only which way it
-- points changes: the steeper the face the higher, the flatter the further.
-- IT IS A TRICK, NOT A FEATURE: nothing says it is there (no sound, no dip of
-- the view, no jump played), and run straight at the same face slides you off.
-- Returns the new velocity, or nil: not one.
local function bounceOff(vel, normal)
	if Config.mv_tricks == false or Config.mv_bounce == false or not normal then return nil end
	if normal.Y < BOUNCE_LOW or normal.Y >= BOUNCE_HIGH then return nil end
	if -vel.Y < (tonumber(Config.mv_bounceMinFall) or 28) then return nil end
	local flat = Vector3.new(vel.X, 0, vel.Z)
	local speed = flat.Magnitude
	if speed < BOUNCE_RUN or not strafing(flat.Unit) then return nil end
	local lean = Vector3.new(normal.X, 0, normal.Z)
	if -flat.Unit:Dot(lean.Unit) < BOUNCE_ON then return nil end
	local up = -flat:Dot(normal) / normal.Y
	local scale = vel.Magnitude / math.sqrt(speed * speed + up * up) * (tonumber(Config.mv_bounceScale) or 1)
	local out = trickCap(flat * scale, speed)
	return Vector3.new(out.X, up * scale, out.Z)
end

-- HOW FAST you may go that way: sv_backspeed of your speed straight back,
-- sv_sidespeed of it sideways, all of it forwards, and between them on a
-- diagonal.
local function PaceFor(wish)
	local back = math.clamp(tonumber(Config.sv_backspeed) or 1, 0.1, 1)
	local side = math.clamp(tonumber(Config.sv_sidespeed) or 1, 0.1, 1)
	if back == 1 and side == 1 then return 1 end
	local flat = Vector3.new(wish.X, 0, wish.Z)
	if flat.Magnitude < 0.1 then return 1 end
	local ahead = flat.Unit:Dot(CFrame.Angles(0, math.rad(State.goX or State.cameraX or 0), 0).LookVector)
	local along = ahead * (ahead < 0 and back or 1)
	return math.sqrt(along * along + math.max(1 - ahead * ahead, 0) * side * side)
end

--=====================================================================
-- STRAFE ASSIST
--=====================================================================

-- Air accel only gains while vel:Dot(wishDir) is under the cap, and holding
-- that requires continuous mouse rotation at an angle that narrows as you
-- speed up. This computes that angle; mv_strafeAssist controls how much of it
-- the player gets for free. 0 is authentic, 1 does it entirely for them.
local function AssistWishDir(wishDir, horizontalVel, targetSpeed, deltaTime, cap)
	local assist = Config.mv_strafeAssist or 0
	if assist <= 0 or wishDir.Magnitude < 0.1 then return wishDir end

	local speed = horizontalVel.Magnitude
	if speed < 0.5 then return wishDir end

	local velDir = horizontalVel.Unit
	local side = velDir:Cross(Vector3.yAxis)
	local sign = (wishDir:Dot(side) >= 0) and 1 or -1

	-- Aim just under the cap so the full accel step lands each tick rather
	-- than being clamped by addSpeed. Uses the EFFECTIVE cap, so an SGS
	-- boost widens the angle to match.
	local accelPerTick = Config.sv_airaccelerate * targetSpeed * deltaTime
	local targetProj = math.max(cap - accelPerTick, 0)
	local theta = math.acos(math.clamp(targetProj / speed, -1, 1))

	local ideal = (velDir * math.cos(theta)) + (side * sign * math.sin(theta))
	if ideal.Magnitude < 0.001 then return wishDir end

	return wishDir:Lerp(ideal.Unit, assist).Unit
end

--=====================================================================
-- HELD BETWEEN STEEP FACES
--=====================================================================

-- Down between two faces too steep to stand on -- a V of rocks, a slope and
-- a wall -- nothing under you counts as ground: no jump, no walking, only a
-- crawl of air control, for good. If the face under you cannot be slid down
-- because something stands in the way, what holds you is ground enough to
-- walk and jump from. (At speed it is a surf ramp's foot, and is left alone.)
local function wedgedOn(hit, pos, size, vel, params)
	if not hit or hit.Normal.Y >= GROUND_NORMAL_Y or hit.Normal.Y < 0.05 then return false end
	if Vector3.new(vel.X, 0, vel.Z).Magnitude > WEDGED_SPEED then return false end
	local n = hit.Normal
	local down = -Vector3.yAxis + n * n.Y
	if down.Magnitude < 0.01 then return false end
	down = down.Unit
	local stop = Sweep(pos, size, down * 0.3, params)
	return stop ~= nil and stop.Normal:Dot(down) < -0.1
		and -stop.Normal:Dot(down) * stop.Distance < SKIN * 4
end

--=====================================================================
-- CAMERA ROLL  (Source: sv_rollangle / sv_rollspeed, PB: GetCameraRoll)
--=====================================================================

-- Lateral velocity tilts the view. Published to State; Visuals applies it.
-- Uses the existing cl_rollangle / cl_rollspeed, which are already the
-- correct Source cvar names at the correct values.
local function UpdateCameraRoll(vel)
	local angle = Config.cl_rollangle or 0
	-- (Nor with the camera loose: it goes round you, not with you.)
	if angle <= 0 or State.faceX then State.cameraRoll = 0 return end

	local speed = Config.cl_rollspeed or 18.2
	local right = CFrame.Angles(0, math.rad(State.cameraX or 0), 0).RightVector
	local side = vel:Dot(right)
	local sign = side < 0 and -1 or 1
	side = math.abs(side)

	State.cameraRoll = ((side < speed) and (side * angle / speed) or angle) * sign
end

--=====================================================================
-- COMMIT
--=====================================================================

-- Shared by the normal path and the noclip early-out, so interpolation state
-- can never be left stale by whichever branch ran.
-- (Out in the world: turned over with you, if you are.)
local function Commit(body, pos, vel, deltaTime)
	State.velocity = vel

	local rotation = Config.avi_noturn
		and CFrame.identity
		or CFrame.Angles(0, math.rad(State.faceX or State.cameraX), 0)   -- (Player/FreeLook)

	local at, there = turn(pos), CFrame.new(pos) * rotation
	if World.over then there = UpsideDown.Frame(there) end
	body.CFrame = there
	body.AudioCanCollide = false
	State.pos = there

	State.prevBodyPos  = State.curBodyPos or at
	State.curBodyPos   = at

	Physics.leftAt = pos

	body.Transparency = Config.cl_showbody and 0 or 1

	UpdateCameraRoll(vel)
end

--=====================================================================
-- MAIN LOOP
--=====================================================================

-- Ground: flat enough to stand on, or a slide's face, which holds you
-- though it is steeper.
local function standsOn(hit)
	return hit.Normal.Y >= GROUND_NORMAL_Y or Conveyors.Holds(hit.Instance, hit.Normal)
end

function Physics.Update(deltaTime)
	local hz = Config.sv_PhysicsHz or 60
	local fixedDelta = 1 / hz

	-- Clamped so a frame spike doesn't cause a burst of steps that causes the
	-- next spike. At high tickrates this needs headroom: 240Hz at 60fps is
	-- 4 steps per frame with nothing spare.
	accumulator = math.min(accumulator + deltaTime, fixedDelta * (Config.sv_MaxCatchupSteps or 8))

	local steps = 0
	while accumulator >= fixedDelta do
		Physics.Step(fixedDelta)
		accumulator = accumulator - fixedDelta
		steps += 1
	end
	Physics.stepsThisFrame = steps

	-- What the render interpolates with. The leftover is the time that has NOT
	-- been simulated yet, so it is exactly how far past the last completed step
	-- the world stands right now -- and this is called from the top of the
	-- frame, before anything draws, which is what makes it current.
	--
	-- Set HERE and not in Commit. Commit runs per STEP, and at 240Hz on a 60Hz
	-- display that is four resets a frame, all of them discarding the remainder
	-- that makes the number mean anything.
	State.stepInterval = fixedDelta
	State.tickAlpha = math.clamp(accumulator / fixedDelta, 0, 1)
end

-- The other way up from now on (what State holds has been turned).
Flip.OnTurn(function()
	if Physics.leftAt then Physics.leftAt = UpsideDown.Point(Physics.leftAt) end
	Physics.turnedAt = Physics.leftAt
	Physics.landing = nil
	slidOn = nil
	carryMovedAt = carryClock
end)

local step
function Physics.Step(deltaTime)
	World.over = State.upsideDown == true
	step(deltaTime)
	World.over = false
end

step = function(deltaTime)
	Physics.stepCount = (Physics.stepCount or 0) + 1

	local body = State.playerBody
	local puppet = State.playerPuppet
	if not body or not puppet then return end

	-- FROZEN (a player attribute the server sets: the mod menu): held where
	-- you are, looking about but going nowhere.
	if Players.LocalPlayer:GetAttribute("Frozen") == true then
		State.velocity = Vector3.zero
		-- Standing still to the drawing too: it draws you between the last
		-- two places, and left apart those shook the view the whole time.
		State.prevBodyPos = State.curBodyPos
		-- And nothing pressed meanwhile is kept for the moment it ends (a
		-- jump asked for in the freeze before a round went off as it began).
		State.jumpBufferTimer = 0
		State.standJumpUntil = nil
		State.diveRequested, State.diveHeld = false, false
		State.isSprinting = false
		State.lunge = nil
		State.carryPart, State.carryCF, State.carryVel = nil, nil, Vector3.zero
		State.beltVel, State.slideVel = nil, nil
		return
	end

	-- A velocity that is not a number, or endless, stops dead here: from
	-- one bad push (a knockback, a divide by zero) it would carry into every
	-- position, sound and packet after it.
	local v0 = State.velocity
	if typeof(v0) == "Vector3" and not (v0.Magnitude < 1e5) then
		warn(("[Physics] velocity %s reset -- something pushed you by a non-finite amount"):format(tostring(v0)))
		State.velocity = Vector3.zero
	end

	-- A new body starts with no fall behind it. Killed in mid-air, the last
	-- one's fall speed would otherwise be judged on the new one's first
	-- touch of the ground: fall damage for spawning.
	if Physics.fallBody ~= body then
		Physics.fallBody = body
		State.beltVel, State.slideVel, State.sliding = nil, nil, false
		State.fallSpeed = 0
		State.landLockUntil = nil
	end

	local scaleValue = puppet:FindFirstChild("BodyScale")
	local bodyScale = (scaleValue and scaleValue:IsA("NumberValue")) and scaleValue.Value or 1
	local defaultSize = State.baseSize * bodyScale

	local params = MakeParams(body, puppet)
	local op = MakeOverlapParams(body, puppet)
	local triggerOp = MakeTriggerParams(body, puppet)

	State.velocity = State.velocity or Vector3.zero
	local vel = State.velocity
	local pos = turn(body.Position)

	-- PUT SOMEWHERE (a spawn, a teleport: not where the last tick left you), on
	-- terrain perhaps. Not here yet -- the server has the whole map, a client is
	-- still being sent it -- and you would fall through where it is going to be:
	-- held until it comes (the body's Footing: the ground the server put you over).
	-- And put down inside it, on top of it instead.
	if State.noclip or State.ufoFlying then
		Physics.landing = nil
	elseif arrivedBody ~= body or not Physics.leftAt or (pos - Physics.leftAt).Magnitude > ARRIVED then
		arrivedBody = body
		Physics.landing = { look = (State.gameTime or 0) + 0.5, till = (State.gameTime or 0) + GROUND_WAIT }
	end
	local landing = Physics.landing
	if landing then
		local now = State.gameTime or 0
		local footing = body:GetAttribute("Footing")
		local mine = not World.over and typeof(footing) == "Vector3" and footing.Y < pos.Y + 4
			and Vector3.new(footing.X - pos.X, 0, footing.Z - pos.Z).Magnitude < 4
		if mine and now < landing.till and not TerrainHull.At(footing) then
			State.velocity = Vector3.zero
			State.fallSpeed = 0
			Physics.leftAt = pos
			State.prevBodyPos = State.curBodyPos
			return
		end
		if not landing.dug or mine then
			landing.dug = true
			pos = TerrainHull.Unbury(pos, body.Size) or pos
		end
		if mine or now >= landing.look then Physics.landing = nil end
	end

	--------------------------------------------------------------
	-- 0a. JUMP PAD  (Player/JumpPadRide, GlacierModules/JumpPads)
	--------------------------------------------------------------
	-- On a live pad: thrown along its curve, feet on it, whatever the keys
	-- say, through nothing in the way (the map maker draws a clear arc).
	-- At the end, a little of the flight carried into the landing, and the
	-- landing never hurts.
	if State.padFlight and (State.noclip or State.ufoFlying) then State.padFlight = nil end
	JumpPadRide.Check(turn(pos - Vector3.new(0, body.Size.Y / 2, 0)), World.over)
	if State.padFlight then
		local feet, fly, done = JumpPadRide.Step()
		if feet then
			feet, fly = turn(feet), turn(fly)
			State.isGrounded = false
			State.isJumping = false
			State.onLadder = false
			State.coyoteTimer = 0
			State.fallSpeed = 0
			State.lunge = nil
			State.isDiving, State.diveHeld, State.diveRequested = false, false, false
			if done then
				State.padLanding = true
				fly = Vector3.new(fly.X * 0.35, math.max(fly.Y, -20) * 0.25, fly.Z * 0.35)
			end
			Commit(body, feet + Vector3.new(0, body.Size.Y / 2, 0), fly, deltaTime)
			return
		end
	end

	-- A KNIFE LUNGE (Player/Knife): carried at what you lunge at, for a
	-- moment, whatever the keys say.
	local lunge = State.lunge
	if lunge then
		if (State.gameTime or 0) >= (lunge.untilTime or 0) or State.noclip or State.ufoFlying then
			State.lunge = nil
		else
			vel = Vector3.new(lunge.vel.X, vel.Y, lunge.vel.Z)
		end
	end

	--------------------------------------------------------------
	-- 0. NOCLIP  (MOVETYPE_NOCLIP)
	--------------------------------------------------------------
	-- Bypasses every collision stage entirely, exactly as Source does. Vertical
	-- comes from jump/duck rather than view pitch, since wishDir is already
	-- flattened by the time it reaches us.
	-- UFO (the mod menu's: its key, the grenade's, held): the same, flying
	-- the way you look as well; let go and you drop from where you are.
	if State.noclip or State.ufoFlying then
		local speed = (Config.sv_noclipspeed or 45) * (State.isWalking and 0.25 or 1)
		local wish = State.wishDir or Vector3.zero
		local move = Vector3.new(wish.X, 0, wish.Z)
		if move.Magnitude > 1 then move = move.Unit end
		move = move + Vector3.new(0, (State.spaceHeld and 1 or 0) - (State.cIsHeld and 1 or 0), 0)
		local cam = workspace.CurrentCamera
		if State.ufoFlying and cam then move = move + turn(cam.CFrame.LookVector) end

		vel = move.Magnitude > 0.01 and move.Unit * speed or Vector3.zero
		pos = pos + vel * deltaTime

		State.isGrounded = false
		State.isJumping = false
		State.onLadder = false
		State.coyoteTimer = 0
		State.duckLift = 0

		-- Crouch here means "fly down", not a stance. The section that stands
		-- you back up (below) never runs in noclip, so a crouch that began
		-- here would be held -- the crouch animation and the low view --
		-- until noclip was turned off. No stance in noclip: standing height,
		-- and you come out of it standing.
		State.isCrouching = false
		State.isProne = false
		State.wantsStand = false
		State.landLockUntil = nil
		State.beltVel, State.slideVel, State.sliding = nil, nil, false
		State.prevCrouchStance = false
		State.isDiving, State.diveHeld, State.diveRequested = false, false, false
		if math.abs(body.Size.Y - defaultSize.Y) > EPS then
			body.Size = defaultSize
		end
		State.isInStanceTransition = false
		State.duckFraction = 0
		State.isDucked = false
		State.isProneStance = false

		Commit(body, pos, vel, deltaTime)
		return
	end

	--------------------------------------------------------------
	-- 0b. CARRIED  (what you stand on moved)
	--------------------------------------------------------------
	-- The floor you stood on last tick -- a lift, a platform, a door, a
	-- car's roof -- has moved since: you move with it, and turn with it
	-- (your view too, on a carousel). Whatever moves it: a Mover, a script,
	-- physics. Its motion is kept as State.carryVel and handed to you when
	-- you leave it (section 3), so a jump off a moving platform keeps going
	-- the way it was. A jump of more than CARRY_MAX in a tick is a teleport,
	-- not a ride, and is not followed.
	do
		carryClock += deltaTime
		local carry = State.carryPart
		if carry and carry.Parent and State.carryCF then
			local now = World.FrameOf(carry)
			if now ~= State.carryCF then
				local delta = now * State.carryCF:Inverse()
				local moved = (delta * CFrame.new(pos)).Position
				local shift = moved - pos
				if shift.Magnitude <= CARRY_MAX then
					pos = moved
					local span = math.clamp(carryClock - carryMovedAt, math.max(deltaTime, 1e-4), CARRY_STILL)
					State.carryVel = shift / span
					carryMovedAt = carryClock
					local _, yaw = delta:ToEulerAnglesYXZ()
					if math.abs(yaw) > 1e-6 and math.abs(yaw) < 0.5 then
						if State.goX then State.turned = (State.turned or 0) + math.deg(yaw) else State.cameraX = (State.cameraX or 0) + math.deg(yaw) end
					end
				else
					State.carryVel = Vector3.zero
				end
			elseif carryClock - carryMovedAt > CARRY_STILL then
				State.carryVel = Vector3.zero
			end
			State.carryCF = now
		else
			State.carryVel = Vector3.zero
		end
	end

	--------------------------------------------------------------
	-- 1. STANCE + HITBOX  (PM_Duck, timed transitions)
	--------------------------------------------------------------
	local hullSize = body.Size - Vector3.new(SKIN * 2, SKIN * 2, SKIN * 2)

	--------------------------------------------------------------
	-- 1a. WATER  (PM_CheckWater)
	--------------------------------------------------------------
	-- How deep, at the feet, the middle and the eyes (ReplicatedStorage.GlacierModules.Water).
	-- Waist-deep or more is SWIMMING (section 6): no gravity, no sprint, no
	-- ground jump. Hopping out at an edge (the water jump, section 6) is not:
	-- it rises and falls like any jump until it lands or runs out.
	local prevWater = State.waterLevel or 0
	local halfY = hullSize.Y / 2
	local eyeUp = tonumber(State.eyeHeight) or tonumber(State.currentCamHeight) or halfY * 0.75
	local waterLevel = Water.Level(
		turn(pos - Vector3.new(0, halfY - 0.1, 0)),
		turn(pos),
		turn(pos + Vector3.new(0, eyeUp, 0)))
	State.waterLevel = waterLevel
	if State.waterJumpUntil and ((State.gameTime or 0) >= State.waterJumpUntil
		or (State.isGrounded and waterLevel < Water.WAIST)) then
		State.waterJumpUntil, State.waterJumpPush = nil, nil
	end
	local swimming = waterLevel >= Water.WAIST and not State.waterJumpUntil
	-- A DIVE ENDS IN THE WATER: you swim from there. It ended on the ground
	-- alone, and until then nothing steers -- so dived into deep water you
	-- could not swim a stroke, ever again. (And one that has gone on longer
	-- than any dive does gives the controls back.) Nor is anyone prone in it.
	if State.isDiving and (swimming
		or (State.gameTime or 0) - (State.diveStartTime or 0) > DIVE_LONGEST) then
		State.isDiving = false
		State.isCrouching = State.cIsHeld == true
		State.wantsStand = false
	end
	if swimming then
		State.proneOnLanding = false
		if State.isProne and not State.isDowned then
			State.isProne = false
			State.wantsStand = false
		end
	end
	-- Into it from a height: a splash, as hard as the fall.
	if prevWater == Water.DRY and waterLevel >= Water.FEET and -vel.Y > 8 then
		Sounds.Push("splash", -vel.Y)
	end

	local standY = defaultSize.Y
	local duckY  = defaultSize.Y * (Config.mv_crouchHeightFrac or 0.6)
	local proneY = defaultSize.Y * (Config.mv_proneHeightFrac or 0.3)

	-- A HARD LANDING -- one that hurt (section 3) -- holds you in a crouch
	-- for a moment, longer the more it hurt, up to mv_fallCrouchTime: the
	-- impact is felt in the legs and the view, not only in the health bar.
	-- No standing and no jumping out of it. When it ends you go back to what
	-- you asked for: still holding crouch (or toggled into it before the
	-- fall) stays down, anything else stands as soon as there is room.
	-- DOWNED (the server's Downed attribute: a game mode's last stand): on
	-- your back at the prone hull, crawling; no standing up until it ends.
	local downed = Players.LocalPlayer:GetAttribute("Downed") == true
	if downed then
		State.isProne = true
		State.isCrouching = false
		State.wantsStand = false
		State.wantsSprint = false
		State.padDuckHeld = false
	elseif State.isDowned then
		State.wantsStand = true   -- back up, as soon as there is room
	end
	State.isDowned = downed

	-- ON A SLIDE (section 3b): flat on your front until it ends, whatever is
	-- pressed.
	if State.sliding and not downed then
		State.isProne = true
		State.isCrouching = false
		State.wantsStand = false
		State.wantsSprint = false
		State.padDuckHeld = false
		State.diveHeld, State.diveRequested = false, false
		State.landLockUntil = nil
	end

	-- THE DIVE'S HOLD (Input): crouch held mv_diveHoldTime while sprinting
	-- dives. Stopped sprinting first (let go of the stick, ran dry), it is
	-- the crouch it was going to be.
	local diveHold = tonumber(Config.mv_diveHoldTime) or 0.12
	local heldFor = (State.gameTime or 0) - (State.diveHeldAt or 0)
	if State.diveHeld then
		if not State.isSprinting or not State.isGrounded or downed then
			-- The press it was (Input's own, for hold or toggle crouch).
			State.diveHeld = false
			State.cIsHeld = true
			State.wantsStand = false
			if Config.mv_crouchHold then
				State.isCrouching = true
				State.isProne = false
			end
		elseif heldFor >= diveHold then
			State.diveHeld = false
			State.diveRequested = true
			-- Letting go after it neither stands you up nor toggles a
			-- crouch: you stay down where you land (Input).
			State.diveSwallow = true
		end
	end
	if State.padDuckHeld and State.padDuckDive and not State.padDuckProned then
		if not State.isSprinting or not State.isGrounded or downed then
			State.padDuckDive = false
		elseif (State.gameTime or 0) - (State.padDuckAt or 0) >= diveHold then
			State.padDuckDive = false
			State.padDuckProned = true   -- the release does nothing
			State.diveRequested = true
		end
	end

	-- A KEYBOARD'S STANCE KEY HELD THROUGH A JUMP is the crouch-jump, as a held crouch
	-- key always was (Input lets go of it: airDuck).
	if State.padDuckHeld and State.padDuckKey and not State.padDuckProned and State.isJumping and not State.isGrounded then
		State.padDuckHeld = false
		State.cIsHeld, State.airDuck, State.airDuckWas = true, true, State.isCrouching
		State.cPressTime = State.padDuckAt or 0
		State.isCrouching, State.isProne, State.wantsStand = true, false, false
	end

	-- A CONTROLLER'S CROUCH HELD (B / Circle), or a keyboard's stance key, goes prone; a
	-- tap crouches (Input).
	if State.padDuckHeld and not State.padDuckProned and Config.mv_canProne ~= false
		and (State.gameTime or 0) - (State.padDuckAt or 0) >= (tonumber(Config.mv_proneHoldTime) or 0.4) then
		State.padDuckProned = true
		State.isProne = true
		State.isCrouching = false
		State.wantsStand = false
	end

	-- PRONE NEEDS THE GROUND. The hull ducks at once in the air and its feet
	-- come up, not its head down: that is the crouch-jump. Prone did it too,
	-- by three and a half studs -- a jump with prone in it got onto ledges
	-- nearly twice as high as a jump does. Asked for in the air, it waits for
	-- the landing (section 3); asked for again before then, it is forgotten.
	if State.isGrounded or swimming or downed then
		State.wasProne = State.isProne
	elseif State.isProne and not State.wasProne then
		State.isProne = false
		State.isCrouching = State.cIsHeld == true
		State.proneOnLanding = not State.proneOnLanding
	end

	local landLocked = State.landLockUntil ~= nil and (State.gameTime or 0) < State.landLockUntil
	if landLocked then
		State.isCrouching = true
		State.isProne = false
		State.wantsStand = false
	elseif State.landLockUntil then
		State.landLockUntil = nil
		local stayDown = State.cIsHeld or ((not Config.mv_crouchHold or Config.mv_crouchStance ~= false) and State.landLockWasCrouching)
		if not stayDown then State.wantsStand = true end
	end

	-- Standing up is an intent, not an event: if there's no headroom on the
	-- tick the key is released we must keep trying, or the player is stuck
	-- crouched after walking clear.
	if State.wantsStand and (State.isCrouching or State.isProne) then
		local needed = (standY - body.Size.Y) + SKIN
		if needed <= 0 or Sweep(pos, hullSize, Vector3.new(0, needed, 0), params) == nil then
			State.isCrouching = false
			State.isProne = false
			State.wantsStand = false
		end
	end

	local currentY = body.Size.Y
	local targetSizeY = standY
	if State.isCrouching then
		targetSizeY = duckY
	elseif State.isProne then
		targetSizeY = proneY
		-- (Put down in the air: lying down waits for the ground, as above.)
		if not State.isGrounded and not swimming then targetSizeY = math.max(math.min(currentY, standY), proneY) end
	end

	-- Duck-lift fires on the tick the duck is REQUESTED, not on every tick the
	-- hull happens to be shrinking. With timed transitions the old test held
	-- true for 0.4s straight and left us permanently airborne.
	local crouchStance = State.isCrouching or State.isProne
	if Config.mv_groundStrafe and crouchStance and not State.prevCrouchStance and State.isGrounded then
		State.duckLift = math.ceil((Config.mv_duckLiftTime or 0.12) * (Config.sv_PhysicsHz or 100))
	end
	State.prevCrouchStance = crouchStance

	-- Source ducks over 0.4s on the ground but INSTANTLY in the air, which is
	-- what makes the crouch-jump snap the feet up. Uncrouching inverts it:
	-- fast on the ground, slow in the air, so you can't insta-extend to grab
	-- a ledge. Set all four times to 0 for the old instant behaviour.
	local newY = targetSizeY
	local delta = targetSizeY - currentY

	if math.abs(delta) > EPS then
		local shrinking = delta < 0
		local tTime
		if shrinking then
			tTime = State.isGrounded and (Config.mv_crouchTime or 0.4) or (Config.mv_crouchJumpTime or 0)
		else
			tTime = State.isGrounded and (Config.mv_uncrouchTime or 0.2) or (Config.mv_uncrouchJumpTime or 0.8)
		end

		if tTime > 0 then
			-- Rate is derived from the FULL crouch span, so a partial
			-- transition moves at the same speed as a complete one.
			local stepY = ((standY - duckY) / tTime) * deltaTime
			if math.abs(delta) > stepY then
				newY = currentY + (shrinking and -stepY or stepY)
			end
		end
	end

	local sizeDiffY = newY - currentY
	if math.abs(sizeDiffY) > EPS then
		local candidateSize = Vector3.new(defaultSize.X, newY, defaultSize.Z)
		local candidateHull = candidateSize - Vector3.new(SKIN * 2, SKIN * 2, SKIN * 2)

		-- Grounded: feet stay planted, head moves.
		-- Airborne: shrink keeps the top edge fixed (feet tuck up, the
		-- crouch-jump); grow is the exact inverse. Anything else nets free
		-- altitude on every crouch/uncrouch cycle.
		local candidatePos = State.isGrounded
			and (pos + Vector3.new(0, sizeDiffY / 2, 0))
			or  (pos - Vector3.new(0, sizeDiffY / 2, 0))

		-- Growth is re-tested every tick, not just at the start: the player can
		-- walk under a lip halfway through a 0.8s air-uncrouch. Blocked ticks
		-- freeze the transition instead of cancelling it.
		if sizeDiffY < 0 or not IsOccupied(candidatePos, candidateHull, op) then
			body.Size = candidateSize
			hullSize = candidateHull
			-- IN THE AIR THE HEAD STAYS WHERE IT IS and the feet move, so
			-- the hull's middle jumps -- a whole stud, on the tick a crouch
			-- is pressed. The eye, the drawn body and the place both are
			-- drawn from are all measured off that middle, and eased: the
			-- view and the body hopped up with it and sank back. They are
			-- moved with it here, so nothing seen moves at all.
			if not State.isGrounded then
				local hop = candidatePos.Y - pos.Y
				if State.curBodyPos then State.curBodyPos += turn(Vector3.new(0, hop, 0)) end
				if State.currentCamHeight then State.currentCamHeight -= hop end
				if State.puppetFootReach then State.puppetFootReach += sizeDiffY end
			end
			pos = candidatePos
		elseif State.isGrounded and targetSizeY == standY then
			-- NO ROOM AFTER ALL (you walked under something half way up): back
			-- down into the crouch until there is, rather than running on at
			-- full speed bent double under it.
			State.isCrouching = true
			State.isProne = false
			State.wantsStand = true
		end
	end

	State.isInStanceTransition = math.abs(body.Size.Y - targetSizeY) > EPS
	State.duckFraction = math.clamp((standY - body.Size.Y) / math.max(standY - duckY, EPS), 0, 1)
	State.isDucked = body.Size.Y <= duckY + 1e-3
	State.isProneStance = body.Size.Y <= proneY + 1e-3

	-- Speed follows the HULL, not the keypress: in Source you keep run speed
	-- until the duck actually completes. mv_instantCrouchSpeed restores the
	-- intent-driven behaviour.
	local instantSpeed = Config.mv_instantCrouchSpeed
	local proneForSpeed  = instantSpeed and State.isProne or State.isProneStance
	local duckedForSpeed = instantSpeed and State.isCrouching or State.isDucked

	-- SPRINT: only standing, only while not also walking (the walk key
	-- wins), and only while trying to move -- holding the key while standing
	-- still is not sprinting, so it does not lower the gun or stop it firing.
	-- A toggled sprint ends when you stop.
	local wish = State.wishDir or Vector3.zero
	local tryingToMove = Vector3.new(wish.X, 0, wish.Z).Magnitude > 0.1
	-- CROUCH SPRINTING (mv_crouchSprint): the sprint key works crouched too,
	-- at the crouch speed scaled by sprint over run. Off, crouching ends it.
	local crouchSprint = Config.mv_crouchSprint == true
	-- FIRING OR AIMING ENDS IT (sv_sprint_cancel): the key has to be pressed
	-- again. A trigger already down as the sprint starts counts too -- you
	-- do not sprint with it held.
	if Config.sv_sprint_cancel == true and State.wantsSprint and (State.triggerDown == true or State.trigger2Down == true) then
		local held = State.currentWeaponStats
		if held and held.slot ~= "melee" then State.wantsSprint = false end
	end
	if (Config.mv_sprintKeyToggle or State.sprintToggle) and State.wantsSprint
		and (not tryingToMove or State.isProne or (State.isCrouching and not crouchSprint)) then
		State.wantsSprint = false
	end
	local sprinting = State.wantsSprint == true and Config.sv_sprint ~= false
		and tryingToMove and not State.isWalking and not proneForSpeed and not swimming and not State.isDowned
		and (crouchSprint or not duckedForSpeed)
	-- SPRINT TIME (sv_sprint_time), as Call of Duty has it: so many seconds
	-- of it, then you are DRY -- back to a run, and the key has to be pressed
	-- again once sv_sprint_min seconds have come back. It refills from empty
	-- in sv_sprint_recharge. 0: sprint as long as you like.
	-- A perk can stretch it (the SprintTime modifier: Zombies' Fleet Foot).
	local sprintTime = (tonumber(Config.sv_sprint_time) or 0)
		* PlayerMods.Scale(Players.LocalPlayer, "SprintTime", 0.1, 10)
	if sprintTime > 0 then
		local left = math.clamp(State.sprintLeft or sprintTime, 0, sprintTime)
		if State.sprintDry and left >= math.min(tonumber(Config.sv_sprint_min) or 1, sprintTime) then
			State.sprintDry = false
		end
		if State.sprintDry then sprinting = false end
		if sprinting then
			left = math.max(0, left - deltaTime)
			if left <= 0 then
				State.sprintDry = true
				State.wantsSprint = false
				sprinting = false
			end
		else
			local recharge = math.max(tonumber(Config.sv_sprint_recharge) or 3, 0.1)
			left = math.min(sprintTime, left + deltaTime * sprintTime / recharge)
		end
		State.sprintLeft = left
	else
		State.sprintLeft, State.sprintDry = nil, false
	end
	-- The gun on its way back up (sv_sprint_outtime; Weapons).
	if State.isSprinting and not sprinting then
		State.sprintOutUntil = (State.gameTime or 0) + math.clamp(tonumber(Config.sv_sprint_outtime) or 0, 0, 1)
	end
	State.isSprinting = sprinting

	local targetSpeed = Config.sv_maxspeed
	if proneForSpeed then
		targetSpeed = Config.mv_proneSpeed
	elseif duckedForSpeed then
		targetSpeed = Config.sv_duckspeed
		if sprinting then
			local run = math.max(Config.sv_maxspeed or 22.7, 0.01)
			targetSpeed *= math.max(tonumber(Config.sv_sprintspeed) or 29.1, run) / run
		end
	elseif State.isWalking then
		targetSpeed = Config.sv_walkspeed
	elseif sprinting then
		targetSpeed = math.max(tonumber(Config.sv_sprintspeed) or 29.1, Config.sv_maxspeed)
	end
	if State.isDowned then targetSpeed = tonumber(Config.mv_downedSpeed) or 3.2 end

	-- Per-weapon speed. CS:GO gives every weapon its own MaxPlayerSpeed, and
	-- the held one sets the player's: knife 250 units, rifle 215, Negev 150.
	--
	-- Applied as a RATIO of sv_maxspeed rather than replacing targetSpeed
	-- outright, so crouch, walk-key and prone all scale with the weapon --
	-- CS:GO derives those from the weapon's max too, so crouch-walking with a
	-- Negev is slower than crouch-walking with a knife. Substituting the
	-- absolute would have made every stance identical the moment you ducked.
	--
	-- Empty hands read as no penalty, which is also what CS:GO does.
	State.weaponSpeedScale = 1
	if Config.mv_weaponSpeed ~= false then
		local stats = State.currentWeaponStats
		local weaponMax = stats and stats.maxPlayerSpeed
		local base = Config.sv_maxspeed
		if type(weaponMax) == "number" and weaponMax > 0 and base and base > 0 then
			State.weaponSpeedScale = weaponMax / base
			targetSpeed = targetSpeed * State.weaponSpeedScale
		end
	end

	-- A CONTROLLER'S STICK part of the way over moves you part of the way to
	-- full speed, the way Source scales forwardmove by a joystick's travel.
	-- Keys always read 1 (Input sets State.wishScale).
	local analog = tonumber(State.wishScale) or 1
	if analog < 1 then
		targetSpeed = targetSpeed * math.max(analog, 0)
	end

	-- Slower backwards and sideways (sv_backspeed, sv_sidespeed): between
	-- the two on a diagonal, by how far off straight ahead you are going.
	targetSpeed = targetSpeed * PaceFor(wish)
	-- Slower aimed (sv_ads_movespeed; Scope).
	targetSpeed = targetSpeed * (tonumber(State.aimMoveScale) or 1)

	-- TAGGING (Player/Flinch): a hit slows you a moment, easing back.
	targetSpeed = targetSpeed * Flinch.SpeedScale()

	-- A PACK'S SLOW (or quickening): the MoveScale attribute on the player,
	-- set by the server -- tired, sick, carrying too much. Absent is 1.
	local packScale = tonumber(Players.LocalPlayer:GetAttribute("MoveScale"))
	if packScale and packScale > 0 and packScale ~= 1 then
		targetSpeed = targetSpeed * math.clamp(packScale, 0.1, 3)
	end
	-- The mod menu's Super Speed (ModSpeed: x2, x5, x10).
	targetSpeed = targetSpeed * PlayerMods.Scale(Players.LocalPlayer, "ModSpeed", 0.1, 10)
	-- The game mode's pace for everyone (sv_movescale: Zombies 0.8).
	local paceScale = tonumber(Config.sv_movescale) or 1
	if paceScale > 0 and paceScale ~= 1 then
		targetSpeed = targetSpeed * math.clamp(paceScale, 0.1, 3)
	end

	--------------------------------------------------------------
	-- 2. DEPENETRATE
	--------------------------------------------------------------
	-- Published per tick, not accumulated: a nonzero value means the hull is
	-- inside geometry RIGHT NOW, which is the diagnostic you want.
	-- Ran twice, and the count came back nil both times because Depenetrate
	-- only ever returned a position. One pass, and the diagnostic works.
	local depenPushes
	pos, depenPushes = Depenetrate(pos, hullSize, op)
	State.depenCount = depenPushes
	local clearOf = pos   -- (outside the terrain: what 8b goes back to)

	--------------------------------------------------------------
	-- 3. GROUND DETECTION
	--------------------------------------------------------------
	local groundNormal = Vector3.yAxis
	local wasGrounded = State.isGrounded

	if State.isJumping and vel.Y <= 0 then
		State.isJumping = false
	end

	State.duckLift = math.max((State.duckLift or 0) - 1, 0)

	if not State.isJumping and State.duckLift <= 0 then
		-- Shrunk horizontally so the probe doesn't scrape flush walls and
		-- report them as ground.
		local probeSize = Vector3.new(hullSize.X * 0.95, hullSize.Y, hullSize.Z * 0.95)
		local groundHit = Sweep(pos, probeSize, Vector3.new(0, -(0.15 * bodyScale), 0), params)

		-- STILL ON THE EDGE: the narrower probe is off a step a twentieth
		-- before the hull is, and the hull is what section 8 steps down with.
		-- Between the two you were in the air, off every other stair on the
		-- way down: no friction, no jump, a landing on each. Whoever was on
		-- the ground stays on it while any of the hull is.
		-- (And asked of the hull too when something stopped the fall that is
		-- no ground: what you may be held between, below.)
		local wedged = false
		if not (groundHit and standsOn(groundHit)) and (wasGrounded or State.fallHeld) then
			local edge = Sweep(pos, hullSize, Vector3.new(0, -(0.15 * bodyScale), 0), params)
			if edge and wasGrounded and standsOn(edge) then
				groundHit = edge
			elseif wedgedOn(edge, pos, hullSize, vel, params) then
				groundHit, wedged = edge, true
			end
		end
		-- Terrain a sweep did not see (it touches some of it already, a bank at
		-- your side): by rays.
		if not groundHit and vel.Y <= 0 then
			groundHit = TerrainHull.Floor(pos, hullSize, 0.15 * bodyScale)
		end

		if groundHit and (wedged or standsOn(groundHit)) then
			State.isGrounded = true
			groundNormal = wedged and Vector3.yAxis or groundHit.Normal
			State.groundInstance = groundHit.Instance
			-- The cast's own: terrain's is the cell's (grass, sand), where
			-- Terrain.Material is nothing useful.
			State.groundMaterial = groundHit.Material or (groundHit.Instance and groundHit.Instance.Material) or nil
			-- Source keeps the last known value while airborne rather than
			-- resetting to 1, so a jump off ice still lands on ice.
			State.surfaceFriction = SurfaceFrictionFor(groundHit.Instance)
			-- A DIVE LANDS ON YOUR FRONT: prone, sliding on what is left of
			-- the run (ground friction takes it).
			if State.isDiving then
				State.isDiving = false
				if Config.mv_canProne ~= false then
					State.isProne = true
					State.isCrouching = false
					State.wantsStand = false
				end
			end
			-- Prone asked for in the air (section 1): now.
			if State.proneOnLanding then
				State.proneOnLanding = false
				if Config.mv_canProne ~= false and not State.isDowned then
					State.isProne = true
					State.isCrouching = false
					State.wantsStand = false
				end
			end
			State.wasProne = State.isProne
		else
			State.isGrounded = false
		end
	else
		State.isGrounded = false
	end

	State.groundNormal = groundNormal

	-- LANDING KEEPS YOUR PACE over the ground, whatever the slope. The probe
	-- above finds most floors just before the move touches them; a fast
	-- fall's move can get there first, and is clipped by the slope -- so one
	-- landing in a few threw you down a steep ramp half as fast again, or
	-- cost you on the way up one, by nothing but where the tick fell.
	-- (Section 7 kept what you had: State.landFlat.)
	if State.isGrounded and not wasGrounded then
		if State.landFlat then
			vel = Vector3.new(State.landFlat.X, vel.Y, State.landFlat.Z)
		end
		State.hopGain, State.hopAt = 0, State.gameTime or 0
		if Config.mv_tricks ~= false and not swimming and not State.isDiving and not State.onLadder then
			State.hopGain = downhillGain(Vector3.new(vel.X, 0, vel.Z),
				math.max(-vel.Y, State.fallSpeed or 0), groundNormal) * (tonumber(Config.mv_hopDownhill) or 0)
		end
	end

	-- WHAT CARRIES YOU next tick (0b): the floor you are on now. Leaving it,
	-- its motion becomes yours, on top of your own (which is measured
	-- against the floor while you are on it): a jump off a platform going
	-- forward carries on forward, off a rising lift goes higher, and a
	-- sprint the platform's way carries both -- times mv_carryScale (1.2: a
	-- little more than the floor gave, so it feels like a launch; 1: exactly
	-- it; 0: none).
	if State.isGrounded and State.groundInstance and State.groundInstance.Parent then
		if State.carryPart ~= State.groundInstance then
			State.carryPart = State.groundInstance
			State.carryCF = World.FrameOf(State.groundInstance)
			State.carryVel = Vector3.zero
			carryMovedAt = carryClock
		end
	elseif State.carryPart then
		local inherit = State.carryVel or Vector3.zero
		if inherit.Magnitude > 0.05 then
			vel += inherit * math.max(tonumber(Config.mv_carryScale) or 1.2, 0)
		end
		State.carryPart, State.carryCF = nil, nil
		State.carryVel = Vector3.zero
	end

	--------------------------------------------------------------
	-- 3b. CONVEYORS  (GlacierModules/Conveyors)
	--------------------------------------------------------------
	-- A BELT carries you while your own velocity stays yours, measured
	-- against it: standing on one you stand still, and every key does what
	-- it does on a floor (section 7 makes its part of the move). Stepping on
	-- or off, or from one to the next, the difference is yours to run off:
	-- no jerk either way. Jumping off takes it along, as off anything that
	-- moves (mv_carryScale) -- but never lower, off one running down.
	-- A SLIDE has you: prone, and along it at its pace (section 6). Off its
	-- end you go the way it was going -- up, off one that ends in a lip.
	local belt, slide = nil, nil
	if State.isGrounded and not swimming then
		local run, slips = Conveyors.Of(State.groundInstance, turn(groundNormal))
		run = run and turn(run)
		if slips and not State.isDowned then slide = run else belt = run end
	end
	if State.isGrounded then
		if belt or State.beltVel then
			local change = (State.beltVel or Vector3.zero) - (belt or Vector3.zero)
			vel = vel + Vector3.new(change.X, 0, change.Z)
		end
	elseif State.beltVel then
		local off = State.beltVel
		if State.isJumping then
			off = Vector3.new(off.X, math.max(off.Y, 0), off.Z) * math.max(tonumber(Config.mv_carryScale) or 1.2, 0)
		end
		vel = vel + off
	elseif State.slideVel then
		vel = vel + Vector3.new(0, State.slideVel.Y, 0)
	end
	State.beltVel, State.slideVel = belt, slide
	if slide then
		if not State.sliding then State.slideWasProne = State.isProne end
		State.sliding = true
	elseif State.sliding and (State.isGrounded or swimming or State.onLadder) then
		-- Down off it, on a floor: up again (held crouch: into the crouch).
		State.sliding = false
		if State.isProne and not State.isDowned and not State.slideWasProne then
			if State.cIsHeld then
				State.isProne, State.isCrouching = false, true
			else
				State.wantsStand = true
			end
		end
	end

	if State.isGrounded and not wasGrounded then
		-- HOW HARD THE LANDING WAS: the speed we were falling at BEFORE the
		-- move that met the ground (section 7, State.fallSpeed) -- Source's
		-- m_flFallVelocity. This tick's vel.Y is the wrong number: the ground
		-- is noticed here, a tick AFTER the move that hit it, and that move
		-- already clipped the fall to nothing. Reading vel.Y, nearly every
		-- landing came out at ~0 -- no fall damage, a weak thud -- and only the
		-- odd one where the probe found the floor before the move touched it
		-- counted at all.
		local impact = math.max(-math.min(vel.Y, 0), State.fallSpeed or 0)
		State.fallSpeed = 0
		-- Off a jump pad (State.padLanding): a landing that never hurts.
		if State.padLanding then
			impact = math.min(impact, 0)
			State.padLanding = nil
		end
		-- Stepping off the foot of a ladder (on it last tick: 5b has not run
		-- yet) is not a fall. Climbing down at climb speed, it was a thud --
		-- and while the ladder still held you it let go and took you back
		-- every tick, a thud each time.
		if State.onLadder then impact = 0 end

		Sounds.Push("land", -impact)
		ViewBob.Punch(-impact * 0.35, 0)
		ViewBob.Land(impact)
		ViewSway.Land(-impact)
		State.dbgJumpHeight = 0

		-- The impact only exists here: the client owns movement, and the
		-- server's copy of the body never moves. Reported rather than applied
		-- -- health is the server's, and the worst a lying client can do with
		-- this is hurt itself.
		State.lastLandSpeed = impact
		local safe = Config.sv_falldamage_safe or 52.7
		-- Waist-deep water takes the fall: no damage, no hard landing.
		if Config.sv_falldamage ~= false and impact > safe and waterLevel < Water.WAIST then
			local remote = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):FindFirstChild("FallDamage")
			if remote then remote:FireServer(impact) end

			-- What it will cost, on the server's own curve (FallDamageServer),
			-- sets how long the landing holds you down.
			local fatal = math.max(Config.sv_falldamage_fatal or 93.1, safe + 0.01)
			local damage = (impact - safe) * (100 / (fatal - safe)) * (Config.sv_falldamage_scale or 1)
			local maxHold = tonumber(Config.mv_fallCrouchTime) or 0.5
			if maxHold > 0 and damage > 0 then
				local full = math.max(tonumber(Config.mv_fallCrouchFullDamage) or 60, 1)
				local hold = math.clamp(damage / full, 0, 1) * maxHold
				if not State.landLockUntil then State.landLockWasCrouching = State.isCrouching end
				State.landLockUntil = math.max(State.landLockUntil or 0, (State.gameTime or 0) + hold)
			end
		end

		-- CS:GO charges stamina for the landing as well as the jump, which is
		-- what makes a chain of hops decay rather than just the second one.
		if Config.sv_stamina then
			local maxStamina = Config.sv_staminamax or 80
			State.stamina = math.min(maxStamina,
				(State.stamina or 0) + (Config.sv_staminalandcost or 0) * maxStamina)
		end
	end

	--------------------------------------------------------------
	-- 4. TIMERS
	--------------------------------------------------------------
	if State.isGrounded then
		State.coyoteTimer = Config.mv_coyoteTime or 0
		State.dbgAirtime = 0
		-- PB's braking window: friction is withheld until we've been on the
		-- ground long enough. This is what lets a frame-perfect bhop keep all
		-- of its speed instead of paying one tick of friction.
		State.brakingWindowElapsed = (State.brakingWindowElapsed or 0) + deltaTime
	else
		State.coyoteTimer = math.max((State.coyoteTimer or 0) - deltaTime, 0)
		State.dbgAirtime = (State.dbgAirtime or 0) + deltaTime
		State.brakingWindowElapsed = 0
	end
	State.jumpBufferTimer = math.max((State.jumpBufferTimer or 0) - deltaTime, 0)
	State.ladderTimeout = math.max((State.ladderTimeout or 0) - deltaTime, 0)

	-- CS:GO recovers stamina in ReduceTimers, which runs every tick whether
	-- you are on the ground or not.
	if (State.stamina or 0) > 0 then
		State.stamina = math.max(0,
			State.stamina - (Config.sv_staminarecoveryrate or 60) * deltaTime)
	end

	-- Grace window after a duck-lift ends, used to soften friction so the
	-- grounded ticks between scroll notches don't eat the whole gain.
	State.sgsGrace = math.max((State.sgsGrace or 0) - deltaTime, 0)
	if State.duckLift > 0 then
		State.sgsGrace = Config.mv_sgsGraceTime or 0
	end

	--------------------------------------------------------------
	-- 5. JUMP  (outside the grounded branch, so coyote can fire)
	--------------------------------------------------------------
	local jumpedThisFrame = false
	local canJump = not swimming and not State.sliding and (State.isGrounded or (State.coyoteTimer > 0 and not State.isJumping))
	local wantsJump = (Config.sv_autobunnyhopping and State.spaceHeld) or State.jumpBufferTimer > 0

	-- Holding crouch through the jump is the crouch-jump: stay ducked, tuck
	-- the feet, clear more. Toggle mode keeps whatever was toggled.
	local keepCrouched = State.cIsHeld or (not Config.mv_crouchHold and State.isCrouching)

	-- FROM PRONE OR A CROUCH, JUMP STANDS YOU ALL THE WAY UP FIRST, and
	-- jumps the moment the body is at full height, as console shooters have
	-- it (no room to stand, no jump). Only a body already down: crouch
	-- pressed WITH the jump, or in the air, still tucks the feet -- the
	-- crouch-jump. Downed, it does nothing at all.
	local down = State.isProne or (State.isGrounded and (State.duckFraction or 0) > 0.25)
	if canJump and wantsJump and (down or State.isDowned) then
		State.jumpBufferTimer = 0
		wantsJump = false
		if not State.isDowned then
			State.wantsStand = true
			State.padDuckProned = false
			State.standJumpUntil = (State.gameTime or 0) + 0.8
		end
	end
	-- Up now: the jump that waited for it.
	if State.standJumpUntil then
		if (State.gameTime or 0) > State.standJumpUntil or State.isDowned or not State.isGrounded then
			State.standJumpUntil = nil
			-- No room to stand, so no jump -- and the standing up it asked for
			-- goes with it. Kept, it stood you up the moment you crawled
			-- clear, crouch still held or not.
			if State.isProne or keepCrouched then State.wantsStand = false end
		elseif not State.isProne and not State.isCrouching and body.Size.Y >= standY - 0.05 then
			State.standJumpUntil = nil
			if canJump then wantsJump = true end
		end
	end

	if canJump and wantsJump and not State.isDiving and not landLocked then
		-- Only need headroom if we're actually going to stand up.
		local needed = (standY - body.Size.Y) + SKIN
		local blocked = (not keepCrouched)
			and (State.isProne or State.isCrouching)
			and needed > 0
			and Sweep(pos, hullSize, Vector3.new(0, needed, 0), params) ~= nil

		if not blocked then
			-- A DOWNHILL HOP (section 3): the landing's, if this is within
			-- mv_hopWindow of it. (Later in that is worth less by itself:
			-- the ground has been slowing you since.)
			local window = tonumber(Config.mv_hopWindow) or 0.08
			local late = (State.gameTime or 0) - (State.hopAt or 0)
			if (State.hopGain or 0) > 0 and State.isGrounded and late <= window then
				local flat = Vector3.new(vel.X, 0, vel.Z)
				if flat.Magnitude > 1 then
					local more = trickCap(flat + flat.Unit * State.hopGain, flat.Magnitude)
					vel = Vector3.new(more.X, vel.Y, more.Z)
				end
			end
			State.hopGain = 0

			-- CS:GO PreventBunnyJumping, which runs BEFORE the jump velocity
			-- is applied and so only ever touches horizontal speed. This is
			-- the whole reason hops do not compound in CS:GO.
			local hopCap = Config.mv_bunnyJumpCap or 0
			if hopCap > 0 then
				local maxScaled = hopCap * targetSpeed
				local flat = Vector3.new(vel.X, 0, vel.Z)
				if maxScaled > 0 and flat.Magnitude > maxScaled then
					local scaled = flat.Unit * maxScaled
					vel = Vector3.new(scaled.X, vel.Y, scaled.Z)
				end
			end

			-- Jump fatigue: each hop leaves less in the legs for the next.
			-- The mod menu's Super Jump (JumpScale); Unlimited Stamina skips the
			-- fatigue.
			local jumpSpeed = Config.sv_jump_impulse * PlayerMods.Scale(Players.LocalPlayer, "JumpScale", 0, 10)
			if Config.sv_stamina and not PlayerMods.On(Players.LocalPlayer, "NoStamina") then
				local maxStamina = Config.sv_staminamax or 80
				local stamina = math.clamp(State.stamina or 0, 0, maxStamina)
				if maxStamina > 0 then
					jumpSpeed = jumpSpeed * ((maxStamina - stamina) / maxStamina)
				end
				State.stamina = math.min(maxStamina,
					stamina + (Config.sv_staminajumpcost or 0) * maxStamina)
			end

			vel = Vector3.new(vel.X, jumpSpeed, vel.Z)

			if not keepCrouched then
				State.isCrouching = false
				State.isProne = false
			end
			State.isGrounded = false
			State.isJumping = true
			State.jumpStartTime = State.gameTime   -- the jump pose (Visuals) runs from here
			State.coyoteTimer = 0
			State.jumpBufferTimer = 0
			State.brakingWindowElapsed = 0
			jumpedThisFrame = true

			-- Source's PM_Jump speed cap, faithfully including the bug: the
			-- correction is applied along the VIEW vector rather than the
			-- movement vector, so facing backwards turns a reduction into a
			-- gain. Closed form per jump: speed * 2 - capSpeed.
			if Config.mv_abh then
				local ducked = State.isWalking or duckedForSpeed
				local boostPerc = ducked
					and (Config.mv_abhBoostPercDucked or 0.1)
					or (Config.mv_abhBoostPerc or 0.5)

				-- (The camera loose: the way you are turned is the way you go.)
				local forwardMove = (State.goX and (tryingToMove and 1 or 0) or State.forwardMoveAxis or 0) * targetSpeed
				local speedAddition = math.abs(forwardMove * boostPerc)
				local capSpeed = targetSpeed + (targetSpeed * boostPerc)
				local flatSpeed = Vector3.new(vel.X, 0, vel.Z).Magnitude

				if speedAddition + flatSpeed > capSpeed then
					speedAddition = speedAddition - ((speedAddition + flatSpeed) - capSpeed)
				end
				-- The AFH line: holding back flips the sign.
				if forwardMove < 0 then speedAddition = -speedAddition end

				local viewForward = CFrame.Angles(0, math.rad(State.goX or State.cameraX or 0), 0).LookVector
				vel = vel + viewForward * speedAddition
			end

			-- The first-person weapon's jump only. The BODY's take-off is
			-- Visuals' own (updateLocomotion plays it once per jump, and every
			-- other client plays it off the Jump state): played here as well,
			-- and replicated as a one-shot, it started twice -- and a weapon
			-- with a looped Jump pose swapped the whole body to it for a frame.
			Visuals.PlayAnim("Jump", 0.0, nil, false, true)
			Sounds.Push("jump")
			ViewSway.Jump()
		end
	end

	--------------------------------------------------------------
	-- 5a. THE DIVE
	--------------------------------------------------------------
	-- Off the ground, forward along the run (or where you face), at least
	-- mv_diveForceForward and a hop up; a low hull in the air, prone on the
	-- landing (section 3). No steering on the way (Input zeroes the wish).
	if State.diveRequested then
		State.diveRequested = false
		if Config.sv_dive ~= false and State.isGrounded and not jumpedThisFrame and not State.isDiving
			and not landLocked and not State.isDowned and not swimming and not State.onLadder then
			local flat = Vector3.new(vel.X, 0, vel.Z)
			local dir = flat.Magnitude > 1 and flat.Unit
				or CFrame.Angles(0, math.rad(State.faceX or State.cameraX or 0), 0).LookVector
			local speed = math.max(flat.Magnitude * (tonumber(Config.mv_diveSpeedScale) or 1.25),
				tonumber(Config.mv_diveForceForward) or 30)
			speed = math.min(speed, tonumber(Config.sv_maxvelocity) or 320)
			vel = dir * speed + Vector3.new(0, tonumber(Config.mv_diveForceUp) or 12, 0)
			State.isDiving = true
			State.diveStartTime = State.gameTime
			State.isGrounded = false
			State.isJumping = true   -- no ground probe until it comes back down
			State.isCrouching = true
			State.isProne = false
			State.wantsStand = false
			State.wantsSprint = false
			State.coyoteTimer = 0
			State.jumpBufferTimer = 0
			jumpedThisFrame = true
			Sounds.Push("jump")
			ViewSway.Jump()
		end
	end

	--------------------------------------------------------------
	-- 5b. LADDER
	--------------------------------------------------------------
	local wasOnLadder, lastNormal = State.onLadder, State.ladderNormal
	State.onLadder = false

	-- LADDER_MOUNT_TIMEOUT: without it, pushing off a ladder re-grabs it on
	-- the very next tick because we're still inside the grab volume.
	local ladderPart, ladderNormal, ladderTopY
	-- (Nor is one caught in the middle of a dive: nothing steers a dive, so
	-- nothing could climb it or let it go.)
	if State.ladderTimeout <= 0 and not State.isDiving then
		-- triggerOp, not op: see MakeTriggerParams. A ladder does not collide.
		ladderPart, ladderNormal, ladderTopY = findLadder(pos, hullSize, triggerOp)
	end

	-- OVER THE TOP: you climbed until your feet were level with the ladder's
	-- top, still pushing into it, and it let go (findLadder). Left there you
	-- rose off the top with nothing carrying you forward -- air control is a
	-- trickle -- dropped back beside the ledge, the ladder caught you, and
	-- round again. Carried over the edge instead (mv_ladderTopPush), as a
	-- ladder in most games does.
	if not ladderPart and wasOnLadder and lastNormal and vel.Y > 0 and State.ladderTop
		and pos.Y - hullSize.Y * 0.5 >= State.ladderTop - 0.25 then
		local wish = State.wishDir or Vector3.zero
		local over = Vector3.new(-lastNormal.X, 0, -lastNormal.Z)
		if wish.Magnitude > 0.1 and over.Magnitude > 0.01 and wish:Dot(over.Unit) > 0.3 then
			local push = tonumber(Config.mv_ladderTopPush) or 6
			vel = over.Unit * push + Vector3.new(0, vel.Y, 0)
		end
	end

	if ladderPart and not jumpedThisFrame then
		local wish = State.wishDir or Vector3.zero
		local pressing = wish.Magnitude > 0.1

		-- Detach by walking away from the face. Without this you'd be stuck
		-- to the ladder any time you brushed past it.
		-- (With the camera loose, away from it is DOWN, as Roblox has it: you
		-- let go at the foot, or by jumping.)
		local loose = State.goX ~= nil
		local movingAway = pressing and not loose and wish:Dot(ladderNormal) > 0.5

		-- Where the ladder would take you this tick (below). Worked out
		-- first, for the foot of the ladder: standing on the floor and not
		-- climbing UP, the floor wins and you walk -- off the bottom, or
		-- past it. The ladder held you there before, letting go each tick
		-- as the floor took you and catching you again on the next: you
		-- could not step off, and every tick was a landing.
		local climb = Vector3.zero
		if not movingAway and pressing and not wantsJump then
			-- Climb direction is the VIEW vector projected onto the ladder
			-- plane. Look up to ascend, look down to descend -- this is
			-- what makes CS ladders feel the way they do.
			local camCF = CFrame.Angles(0, math.rad(State.cameraX or 0), 0)
				* CFrame.Angles(math.rad(State.cameraY or 0), 0, 0)
			-- (The camera loose: as if you looked up it.)
			if loose then camCF = CFrame.lookAt(Vector3.zero, Vector3.new(-ladderNormal.X, 1.5, -ladderNormal.Z)) end
			local fwd = camCF.LookVector
			local right = camCF.RightVector

			local function onPlane(v)
				local p = v - ladderNormal * v:Dot(ladderNormal)
				return p.Magnitude > 0.01 and p.Unit or Vector3.zero
			end

			local fwdAxis   = (State.forwardMoveAxis or 0)
			if loose then
				local into = -wish:Dot(ladderNormal)
				fwdAxis = into > 0.3 and 1 or into < -0.3 and -1 or 0
			end
			local sideAxis  = wish:Dot(camCF.RightVector) >= 0 and 1 or -1
			local strafing  = math.abs(wish:Dot(camCF.RightVector)) > 0.3

			local dir = onPlane(fwd) * fwdAxis
			if strafing then
				dir = dir + onPlane(right) * sideAxis
			end

			if dir.Magnitude > 0.01 then
				climb = dir.Unit * (Config.mv_ladderClimbSpeed or 18.2)
				-- ACROSS the ladder at a fraction of the climb
				-- (mv_ladderSideScale): a ladder is a few studs wide, and
				-- at full speed a strafe -- or looking a little to one side
				-- as you climb -- carried you off its edge in a moment. Up
				-- and down keep the full speed.
				local side = tonumber(Config.mv_ladderSideScale) or 0.5
				climb = Vector3.new(climb.X * side, climb.Y, climb.Z * side)
			end
		end
		local onFloor = State.isGrounded and not wantsJump and climb.Y <= 0.01

		if not movingAway and not onFloor then
			State.onLadder = true
			State.ladderNormal = ladderNormal
			State.ladderTop = ladderTopY
			State.isGrounded = false
			State.isJumping = false

			if wantsJump then
				-- Kick off along the face normal, exactly as PM_Ladder does.
				vel = ladderNormal * (Config.mv_ladderPushOff or 24.5)
				State.onLadder = false
				State.jumpBufferTimer = 0
				State.ladderTimeout = Config.mv_ladderTimeout or 0.2
				State.jumpStartTime = State.gameTime
				Sounds.Push("jump")

			else
				-- The climb (above). No input: stick -- ladders in CS hold
				-- you in place.
				vel = climb
			end
		end
	end

	-- A ladder in the water is climbed, not swum (PlayerMove tries the
	-- ladder before the water, as here).
	if State.onLadder then swimming = false end

	--------------------------------------------------------------
	-- 6. ACCELERATION
	--------------------------------------------------------------
	local horizontalVel = Vector3.new(vel.X, 0, vel.Z)
	local verticalVel = vel.Y

	-- Source splits gravity across the move: StartGravity takes half BEFORE
	-- FlyMove, FinishGravity the other half after (PM_PlayerMove ->
	-- FullWalkMove). Not a rounding detail -- it is Euler versus the
	-- trapezoid rule, and it is what makes jump apex land on v^2/2g at ANY
	-- tickrate. Measured against the analytic 4.0946 studs for sv_jump_impulse
	-- 24.4 / sv_gravity 72.7:
	--
	--   all up front (what this was)   240Hz 4.0440   100Hz 3.9735   64Hz 3.9062
	--   split                          240Hz 4.0945   100Hz 4.0939   64Hz 4.0926
	--
	-- so the old scheme was not only short of the height Config documents, it
	-- was short by a different amount at every sv_PhysicsHz.
	--
	-- ONE DELIBERATE DEVIATION: Source assigns the jump velocity AFTER
	-- StartGravity, so a jump tick discards that first half. Reproducing that
	-- overshoots the apex by exactly as much as the old scheme undershot it
	-- (4.1456 at 240Hz). The jump here happens in section 5, above, so the
	-- half is applied to it and the apex comes out right. Fidelity to the
	-- number beats fidelity to the statement order.
	local pendingGravity = 0

	if State.onLadder then
		-- Ladder velocity was set outright in 5b: no gravity, no friction, no
		-- acceleration. PM_Ladder switches movetype to fly for exactly this.
		horizontalVel = Vector3.new(vel.X, 0, vel.Z)
		verticalVel = vel.Y

	elseif swimming then
		-- PM_WATERMOVE. You swim where you LOOK: forward is the view vector,
		-- pitch and all, so looking down and pressing W dives. Jump adds
		-- sv_swimup upward, Crouch the same downward; with no input at all you
		-- drift down at sv_watersink. Friction (sv_friction x sv_waterfriction)
		-- bites on every axis, and acceleration pushes against the WHOLE
		-- speed, as Source's does. No gravity, no sprint (section 1), no
		-- ground jump (section 5): at most sv_swimspeed of what you would walk at.
		local wish = State.wishDir or Vector3.zero
		local yawOnly = CFrame.Angles(0, math.rad(State.cameraX or 0), 0)
		local view = yawOnly * CFrame.Angles(math.rad(State.cameraY or 0), 0, 0)
		local f = wish:Dot(yawOnly.LookVector)
		local s = wish:Dot(yawOnly.RightVector)
		local swimSpeed = targetSpeed * (tonumber(Config.sv_swimspeed) or 0.8)
		local up = tonumber(Config.sv_swimup) or 9.1

		local wishVel = (view.LookVector * f + view.RightVector * s) * swimSpeed
		if State.spaceHeld then wishVel += Vector3.new(0, up, 0) end
		if State.cIsHeld then wishVel -= Vector3.new(0, up, 0) end
		if wishVel.Magnitude < 0.01 then
			wishVel = Vector3.new(0, -(tonumber(Config.sv_watersink) or 4.4), 0)
		end

		local v3 = Vector3.new(horizontalVel.X, verticalVel, horizontalVel.Z)

		-- THE WATER JUMP (CheckWaterJump): waist-deep with the eyes out,
		-- Jump held, pushing forward into a wall whose top you could stand on
		-- -- a pool's edge -- and you hop out onto it: straight up, hard enough
		-- to clear it (at least sv_waterjump), and gently onto it.
		local hopped = false
		if waterLevel == Water.WAIST and State.spaceHeld and f > 0.1 then
			local reach = hullSize.X * 0.5 + 1.2
			local wall = World.Raycast(pos, yawOnly.LookVector * reach, params)
			if wall and math.abs(wall.Normal.Y) < 0.3 then
				local into = Vector3.new(-wall.Normal.X, 0, -wall.Normal.Z)
				into = into.Magnitude > 0.01 and into.Unit or yawOnly.LookVector
				local over = wall.Position + into * (hullSize.X * 0.5 + 0.2)
				local top = World.Raycast(Vector3.new(over.X, pos.Y + halfY + 1, over.Z),
					Vector3.new(0, -(halfY * 2 + 1), 0), params)
				if top and top.Normal.Y >= GROUND_NORMAL_Y and top.Position.Y > pos.Y - halfY + 0.3 then
					local standAt = Vector3.new(over.X, top.Position.Y + halfY + SKIN * 2, over.Z)
					local rise = top.Position.Y - (pos.Y - halfY) + 0.4
					local launch = math.max(tonumber(Config.sv_waterjump) or 23.3,
						math.sqrt(2 * (Config.sv_gravity or 72.7) * gravityScaleAt(pos) * math.max(rise, 0)))
					if launch <= 2 * (tonumber(Config.sv_waterjump) or 23.3)
						and not IsOccupied(standAt, hullSize, op) then
						State.waterJumpPush = into * (tonumber(Config.sv_waterjump_push) or 4.5)
						State.waterJumpUntil = (State.gameTime or 0) + 1
						State.isJumping = true
						State.isGrounded = false
						State.jumpStartTime = State.gameTime
						v3 = State.waterJumpPush + Vector3.new(0, launch, 0)
						hopped = true
						jumpedThisFrame = true
						Sounds.Push("jump")
					end
				end
			end
		end

		if not hopped then
			local speed = v3.Magnitude
			local newSpeed = 0
			if speed > 0.01 then
				newSpeed = math.max(speed - deltaTime * speed * Config.sv_friction
					* (tonumber(Config.sv_waterfriction) or 1), 0)
				v3 = v3 * (newSpeed / speed)
			else
				v3 = Vector3.zero
			end
			local wishSpeed = math.min(wishVel.Magnitude, math.max(swimSpeed, up))
			if wishSpeed >= 0.01 then
				local add = wishSpeed - newSpeed
				if add > 0 then
					v3 = v3 + wishVel.Unit * math.min(Config.sv_accelerate * wishSpeed * deltaTime, add)
				end
			end
		end

		horizontalVel = Vector3.new(v3.X, 0, v3.Z)
		verticalVel = v3.Y
		State.dbgEdgeFriction = 1

	elseif slide and not jumpedThisFrame then
		-- DOWN A SLIDE: drawn to its pace the way it faces, whatever it is
		-- made of; the keys only lean you across it.
		State.dbgEdgeFriction = 1
		local flat = Vector3.new(slide.X, 0, slide.Z)
		local pace = flat.Magnitude
		local way = pace > 0.01 and flat / pace or Vector3.new(0, 0, -1)
		local side = Vector3.new(-way.Z, 0, way.X)
		local function toward(now, want, by)
			return now < want and math.min(now + by, want) or math.max(now - by, want)
		end
		local lean = (State.wishDir or Vector3.zero):Dot(side) * SLIDE_STEER
		horizontalVel = way * toward(horizontalVel:Dot(way), pace, math.max(pace / SLIDE_UP, 10) * deltaTime)
			+ side * toward(horizontalVel:Dot(side), lean, SLIDE_GRIP * deltaTime)
		verticalVel = 0

	elseif State.isGrounded and not jumpedThisFrame then
		local surface = State.surfaceFriction or 1
		local hasInput = (State.wishDir or Vector3.zero).Magnitude > 0.1

		-- Friction is withheld inside the braking window. PB skips braking
		-- entirely rather than scaling it, so a bhop lands and leaves clean.
		local brakingAllowed = (State.brakingWindowElapsed or 0) >= (Config.mv_brakingWindow or 0)

		local speed = horizontalVel.Magnitude
		if speed > 0.1 and brakingAllowed then
			local control = speed < Config.sv_stopspeed and Config.sv_stopspeed or speed
			local activeFriction = Config.sv_friction * surface

			-- Doubled friction on a ledge edge. Published so the HUD can show
			-- whether it actually fired -- this is the cvar most likely to
			-- make stopping feel sticky, and it's invisible otherwise.
			local edgeMult = EdgeFrictionMultiplier(
				pos, hullSize, horizontalVel, params, bodyScale, hasInput, duckedForSpeed
			)
			State.dbgEdgeFriction = edgeMult
			activeFriction = activeFriction * edgeMult


			-- GoldSrc bites harder on the first grounded tick after a fall.
			-- Suppressed during an SGS grace window: scroll-ducking "lands"
			-- constantly, and paying the spike each time swamps the gain.
			if not wasGrounded and State.sgsGrace <= 0 then
				activeFriction = activeFriction * (Config.mv_landFrictionMult or 1)
			end

			-- Soften friction between scroll notches so the airborne gain
			-- isn't immediately erased. 1 = authentic.
			if State.sgsGrace > 0 then
				activeFriction = activeFriction * (Config.mv_sgsFrictionMult or 1)
			end

			if State.isProneStance and speed > Config.mv_proneSpeed then
				activeFriction = activeFriction * 2
			end

			local drop = control * activeFriction * deltaTime
			horizontalVel = horizontalVel * (math.max(speed - drop, 0) / speed)
		elseif speed <= 0.1 and not hasInput then
			-- Too slow to matter: stopped. NOT while you are trying to move:
			-- on ice one tick's push is less than this, and thrown away 240
			-- times a second it left you standing there, stuck.
			horizontalVel = Vector3.zero
		end

		-- Source scales ground accel by surface friction too, not just the
		-- friction term. Skipping this is why ice normally feels wrong: you
		-- slide correctly but still accelerate like you're on concrete.
		-- THE PUSH IS SCALED BY RUN SPEED, not by the (lower) speed being
		-- aimed for, as CS:GO does it. Scaled by the target, a crouch walk
		-- pushed with 5 x 7.5 = 37.5 studs/s^2 against friction that, under
		-- sv_stopspeed, takes 9.1 x 4 = 36.4 away regardless -- a net gain of
		-- about one stud a second per second, so crouching crept up to speed
		-- over seconds. mv_csgoAccel 0 for the GoldSrc behaviour.
		local accelScale = targetSpeed
		if Config.mv_csgoAccel ~= false then
			accelScale = math.max(Config.sv_maxspeed or targetSpeed, targetSpeed)
		end
		horizontalVel = Math.QuakeGroundAccelerate(
			horizontalVel, State.wishDir, targetSpeed,
			Config.sv_accelerate * surface, deltaTime, accelScale
		)

		-- Velocity stays flat while grounded. Ramps are climbed by step-up and
		-- descended by ground-stick, as GoldSrc does it. Projecting onto the
		-- slope here would cost a cos(theta) factor and make walking up or
		-- down a ramp slower than strafing across it.
		verticalVel = 0

	else
		State.dbgEdgeFriction = 1
		if not State.isDiving then
			-- addSpeed = cap - proj, so the cap is what actually limits how
			-- much a tick can add. Raising it during lift frames boosts SGS
			-- without touching normal air-strafing or surf.
			local cap = Config.sv_air_max_wishspeed
			if State.duckLift > 0 then
				cap = cap * (Config.mv_sgsCapMult or 1)
			end

			local wish = AssistWishDir(State.wishDir, horizontalVel, targetSpeed, deltaTime, cap)

			-- Source scales air acceleration by m_surfaceFriction as well as
			-- ground acceleration, and deliberately keeps the last grounded
			-- value while airborne -- which is why a jump off ice air-strafes
			-- worse than one off concrete.
			horizontalVel = Math.QuakeAirAccelerate(
				horizontalVel, wish, targetSpeed,
				Config.sv_airaccelerate * (State.surfaceFriction or 1), deltaTime, cap
			)
		end
		-- Hopping out of the water (PM_WaterJump): carried onto the edge at
		-- a steady pace, whatever is pressed, until it lands or runs out.
		if State.waterJumpUntil and State.waterJumpPush then
			horizontalVel = State.waterJumpPush
		end

		-- First half now; FinishGravity below pays the rest after the move.
		pendingGravity = Config.sv_gravity * gravityScaleAt(pos) * deltaTime * 0.5
		verticalVel = verticalVel - pendingGravity
		verticalVel = math.max(verticalVel, -(Config.sv_maxfallspeed or 181))
		-- The mod menu's Jetpack: jump held, a push up stronger than gravity,
		-- to a climb of JETPACK_RISE.
		if State.spaceHeld and PlayerMods.On(Players.LocalPlayer, "Jetpack") then
			verticalVel = math.min(verticalVel + (Config.sv_gravity or 72.7) * 2.2 * deltaTime, JETPACK_RISE)
		end
	end

	-- Optional sanity clamp; 0 disables. ABH will exceed anything sensible.
	-- Skipped on ladders, where climb speed is set directly.
	local hCap = Config.mv_maxHorizontalSpeed or 0
	if hCap > 0 and not State.onLadder and horizontalVel.Magnitude > hCap then
		horizontalVel = horizontalVel.Unit * hCap
	end

	vel = Vector3.new(horizontalVel.X, verticalVel, horizontalVel.Z)

	-- PM_CheckVelocity also rejects NaN, and for a reason worth keeping: one
	-- NaN component propagates through every later frame and the player is
	-- stuck for good, with no error and nothing in the log to explain it.
	if vel ~= vel then
		vel = Vector3.zero
	end

	-- sv_maxvelocity: Source clamps each AXIS independently, not the magnitude.
	-- That's a different shape of clamp -- a diagonal can reach cap * sqrt(2).
	local axisCap = Config.sv_maxvelocity or 0
	if axisCap > 0 then
		vel = Vector3.new(
			math.clamp(vel.X, -axisCap, axisCap),
			math.clamp(vel.Y, -axisCap, axisCap),
			math.clamp(vel.Z, -axisCap, axisCap)
		)
	end

	--------------------------------------------------------------
	-- 7. MOVE
	--------------------------------------------------------------
	-- Swimming is never "grounded" for the move, even touching the bottom:
	-- grounded moves refuse to go up, and swimming up off the floor is the
	-- point. It still steps up a stair under water (WaterMove does).
	local grounded = State.isGrounded and not State.onLadder and not swimming
	local maxStep = 0

	if grounded then
		maxStep = Config.sv_stepsize * bodyScale
		if Config.mv_scaleStepWithSpeed then
			-- Step-up climbs at most maxStep per tick, so past a certain speed
			-- the rise per tick exceeds it and we stall against the ramp.
			-- Not GoldSrc: CS never went this fast.
			local flatSpeed = Vector3.new(vel.X, 0, vel.Z).Magnitude
			maxStep = math.max(maxStep, flatSpeed * deltaTime)
		end
	elseif swimming then
		maxStep = State.isGrounded and (Config.sv_stepsize * bodyScale) or 0
	elseif not State.onLadder and Config.mv_airStep ~= false then
		-- Deliberately NOT scaled with speed like the grounded case. There the
		-- scaling tracks how much a ramp rises under you in one tick; here the
		-- clearance needed is the height of the lip, which does not grow with
		-- how fast you hit it -- and a lift that grew with speed would be a
		-- gift to anyone trying to climb something.
		maxStep = (Config.mv_airStepHeight or 0) * bodyScale
	end

	-- The fall speed going INTO the move, which is the one a landing is
	-- judged by (section 3, next tick): the move itself clips it to zero
	-- when it meets the floor.
	-- A ladder is never a fall: climbing down it is not falling, and
	-- catching one breaks a fall (as in CS).
	if State.onLadder then
		State.fallSpeed = 0
	elseif not grounded then
		State.fallSpeed = math.max(-vel.Y, 0)
	end

	vel = turn(BodyBoxes.Clip(turn(pos), turn(vel), hullSize))   -- (the others are out in the world)
	State.landFlat = nil
	do
		local from, asked = pos, vel
		local wall
		pos, vel, wall = MoveWithStep(pos, vel, hullSize, deltaTime, params, op, maxStep, grounded)
		if wall and not State.onLadder then
			pos, vel = RoundCorner(from, asked, pos, vel, wall, hullSize, deltaTime, params)
		end
		-- Falling, and hardly fell: something under you that may not be
		-- ground (section 3, wedgedOn).
		State.fallHeld = not grounded and asked.Y < 0 and from.Y - pos.Y < -asked.Y * deltaTime * 0.25

		-- LANDED ON THE WAY UP. A jump into a slope you can stand on meets it
		-- while still rising, and is turned up along it -- so it went on
		-- rising, and rising there was no looking for ground (section 3): you
		-- slid up the slope like a surf ramp, no friction, no steps, no jump,
		-- and holding forward kept you at it at a crawl for good. Meeting it
		-- is landing on it. (A moment after the jump, so one up a slope that
		-- rises as fast as you do is not a jump every tick. And faster than
		-- anyone runs it is a trick worth having: mv_rampSlide.)
		if State.isJumping and vel.Y > 0 and faceMet and faceMet.Y >= GROUND_NORMAL_Y
			and not grounded and not swimming and not State.onLadder
			and (State.gameTime or 0) - (State.jumpStartTime or 0) >= JUMP_LEAST then
			local slides = tonumber(Config.mv_rampSlide) or 0
			if slides <= 0 or asked.Magnitude < slides then
				State.isJumping = false
				if not wall then State.landFlat = Vector3.new(asked.X, 0, asked.Z) end
			end
		end

		if faceMet and asked.Y < 0 and not grounded and not swimming and not State.onLadder then
			if faceMet.Y >= GROUND_NORMAL_Y then
				-- Down on a floor, and nothing else in the way: section 3.
				if not wall then State.landFlat = Vector3.new(asked.X, 0, asked.Z) end
			elseif not State.isDiving then
				local up = bounceOff(asked, faceMet)
				if up then
					vel = up
					pendingGravity = 0
					State.fallSpeed = 0   -- nothing of that fall is left to land with
					State.fallHeld = false
					State.isJumping = true
					State.jumpStartTime = State.gameTime
				end
			end
		end
	end
	-- What the belt under you does (3b): moved like your own, so it takes
	-- you up steps and slopes and never into a wall.
	if belt then
		pos = MoveWithStep(pos, Vector3.new(belt.X, 0, belt.Z), hullSize, deltaTime, params, op,
			Config.sv_stepsize * bodyScale, true)
	end
	pos, vel = BodyBoxes.Block(turn(pos), turn(vel), hullSize, deltaTime,
		function(from, by) return Sweep(turn(from), hullSize, turn(by), params) end)
	pos, vel = turn(pos), turn(vel)

	-- FinishGravity: the second half, after the move, where Source puts it.
	-- Skipped entirely when the tick was grounded or on a ladder, since
	-- pendingGravity is only ever set by the airborne branch.
	if pendingGravity > 0 then
		vel = Vector3.new(vel.X,
			math.max(vel.Y - pendingGravity, -(Config.sv_maxfallspeed or 181)),
			vel.Z)
	end

	-- Belt and braces with noUp: walking never launches upward, and
	-- ground-stick below needs vel.Y <= 0 to run. Swimming on the bottom is
	-- the other way round: it may rise, and never pushes into the floor.
	if swimming then
		if State.isGrounded and vel.Y < 0 then vel = Vector3.new(vel.X, 0, vel.Z) end
	elseif State.isGrounded and not jumpedThisFrame then
		vel = Vector3.new(vel.X, math.min(vel.Y, 0), vel.Z)
	end

	--------------------------------------------------------------
	-- 8. GROUND STICK
	--------------------------------------------------------------
	-- Keeps us glued to descending slopes so friction keeps applying and we
	-- don't shed ground contact every tick on the way down. Source steps DOWN
	-- a fraction of max step height -- below that fraction you enter air move
	-- and let gravity do it, which is what makes small ledges feel like drops.
	if State.isGrounded and not jumpedThisFrame and not State.isJumping and not swimming
		and not State.isDiving and State.duckLift <= 0 and vel.Y <= 0.01 and not State.onLadder then

		local maxDrop = Config.sv_stepsize * bodyScale * (Config.mv_stepDownFraction or 1)
		local stick = Sweep(pos, hullSize, Vector3.new(0, -maxDrop, 0), params)
		if stick and standsOn(stick) then
			local drop = math.max(stick.Distance - SKIN, 0)
			if drop > 0.01 then
				local dropped = pos - Vector3.new(0, drop, 0)
				if not IsOccupied(dropped, hullSize, op) then
					pos = dropped
					vel = Vector3.new(vel.X, 0, vel.Z)
					State.surfaceFriction = SurfaceFrictionFor(stick.Instance)
				end
			end
		end
	end

	--------------------------------------------------------------
	-- 8b. NEVER THROUGH THE TERRAIN, NOR A WALL
	--------------------------------------------------------------
	-- Whatever the sweeps made of it, the middle of you does not go through a
	-- face: back to where this tick began, with what was going into it gone.
	-- (A box swept from inside a part does not meet that part, anywhere. In a
	-- room built of blocks that is one wall; in one that is a single mesh, a
	-- hair in the floor and there are no walls. So this asks by a ray, from
	-- your middle: it starts outside. A wall you were let through on purpose --
	-- noclip, an unstick -- is not asked about: those end before here.)
	do
		local through = TerrainHull.Crossed(clearOf, pos)
		if not through and (pos - clearOf).Magnitude > 1e-3 then
			through = World.Raycast(clearOf, pos - clearOf, params)
		end
		if through then
			pos = clearOf
			local into = vel:Dot(through.Normal)
			if into < 0 then vel = vel - through.Normal * into end
		end
	end

	--------------------------------------------------------------
	-- 9. COMMIT
	--------------------------------------------------------------
	-- (Upside down it is the sky you fall into: UpsideDown.LOST. The server sees to it there;
	-- this is for when it does not.)
	local bottom = -500
	if World.over then
		if State.isGrounded or not Physics.turnedAt then Physics.turnedAt = pos end
		bottom = Physics.turnedAt.Y - UpsideDown.LOST - 200
	end
	if pos.Y < bottom then
		local remote = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):FindFirstChild("FallDamage")
		if remote then remote:FireServer(80) end
		vel = Vector3.zero
	end

	if not State.isGrounded then
		State.dbgJumpHeight = math.max(State.dbgJumpHeight or 0, pos.Y)
	end

	Commit(body, pos, vel, deltaTime)
end

--=====================================================================
-- COMMANDS
--=====================================================================

-- Ducking briefly unglues you from the floor, and those airborne frames run
-- air-accel instead of friction. That is scroll-ground-strafe, and it is a
-- movement style rather than a fact about the engine -- a server running
-- straight CS:GO movement does not want it, a surf or bhop server does.
--
-- The switch is mv_groundStrafe, which has always existed and gates the lift
-- at its source: with it off no duck ever grants an airborne tick, so the
-- raised air cap and the softened friction never come into play either. What
-- this adds is a name you can remember and a reply saying which way it went.
Config.Command("crouchairtime", {
	args = { "string?" },
	help = "toggle the airborne window a crouch grants (scroll ground strafe)",
	run = function(ctx, arg)
		local now = Config.mv_groundStrafe ~= false
		local want

		if arg == nil or arg == "" then
			want = not now
		else
			local lower = string.lower(arg)
			want = (lower == "1" or lower == "on" or lower == "true" or lower == "yes")
			if not want and not (lower == "0" or lower == "off"
				or lower == "false" or lower == "no") then
				return false, "expected on/off, 1/0, or no argument to toggle"
			end
		end

		local ok, why = Config.Set("mv_groundStrafe", want)
		if not ok then return false, why end

		-- Cleared rather than left to expire. Switching the feature off with a
		-- lift already in flight would otherwise leave the player airborne for
		-- the rest of its window with nothing left able to end it.
		if not want then
			State.duckLift = 0
			State.sgsGrace = 0
		end

		ctx.reply(("crouch air time %s  (mv_groundStrafe %s)")
			:format(want and "ON" or "OFF", tostring(want)))
		return true
	end,
})

return Physics