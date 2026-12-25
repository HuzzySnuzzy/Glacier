-- ModuleScript: Zombies/Behaviors/Zombie
--
-- THE ZOMBIES MODE'S ZOMBIE: what one does, from its spawn to you. The
-- kinds zombie, zombie_runner and zombie_sprinter run it (their
-- `behavior = "Zombie"`, in the mode's defineKinds). The engine does the
-- body -- walking, routes, crowds, climbing, swings and bites, what every
-- screen sees -- and calls Think about every 0.15 s; this decides what to do
-- with it. Edit it here: it is the pack's own (docs/NPC.md, Behaviours).
--
-- A zombie's life:
--   approach   walk to its window (the barricade its spawn feeds), from
--              outside -- or rise out of the ground first (a dig spawn)
--   tear       at the window: pull the boards off one by one, swipe
--              through the gap at anyone right behind it
--   in         over the sill once every board is gone, one at a time
--   hunt       inside: the engine's own chase (it knows where you are)
-- and, now and then: growl; come back from a spawn if it is stuck, lost or
-- can't get to anyone.
--
-- ai.data is the mode's record of this zombie (m.zombies[model]): phase,
-- window, born, and `world`, the mode's side of things (Zombies/init's run):
--   world.Current()          still this match
--   world.Zombies()          every zombie's record, by model
--   world.Windows()          every window: { part, outside, inside, sill,
--                            out (unit, outward), up (boards up), nextTear,
--                            climbUntil }
--   world.TearBoard(w)       one board off
--   world.Victims()          who a swipe can hit: { who, pos } -- standing
--                            players, then the soldiers
--   world.PositionOf(who)
--   world.Damage(who, n, info)
--   world.Growl(at)          a growl, if the horde isn't already loud (false)
--   world.Sound(name, at)    one of the mode's SOUND keys (bite...)
--   world.Prey()             where every player and soldier is
--   world.SendBack(model)    gone, to come again from a spawn
--   world.StrandedGiveUp()   sv_zombies_stranded (seconds)
-- A zombie spawned by hand outside a match has no world: the engine's own
-- mind runs it, as any zed.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameClock = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("GameClock"))

local Zombie = {}

-- HUNTING, A HORDE: on the same route but all over it, wall to wall
-- (fill), so the faster ones come past the slower, shoulder to shoulder (a
-- light nudge apart, not the window queue's room), and fanning out round you
-- inside 14 studs (ai:Tune: NPC.md).
local HUNT_TUNE = { crowd = 0.25, push = 0.5, fill = 1, slotRange = 14 }

-- STUCK: hunting, no one in reach, and still within STUCK_RADIUS studs of
-- where it was STUCK_TIME seconds ago -- wedged, or jittering in a corner
-- (a wiggle back and forth never gets it out of the ring) -- back it goes.
local STUCK_TIME, STUCK_RADIUS = 6, 4

-- Where it is, flat, from a window's outside.
local function flatFrom(at, w)
	return Vector3.new(at.X - w.outside.X, 0, at.Z - w.outside.Z).Magnitude
end

local function goTo(ai, w, within)
	ai:Order(w.outside, { face = w.part.Position, within = within or 1.8 })
end

-- THE PULL (Player/BodyPose's Tear): its hands go in, and a board comes off
-- on the yank, a moment later. Any window it stands outside of, about once
-- a second per window.
local function pullBoards(ai, z, world, now, at)
	if ai:Stunned() then return end
	for _, w in pairs(world.Windows()) do
		-- (From outside only: one inside walking past can't reach through.)
		if w.up > 0 and now >= w.nextTear and flatFrom(at, w) < 4.5 and math.abs(at.Y - w.outside.Y) < 8
			and (at - w.part.Position):Dot(w.out) > 0.3 then
			ai:Beat("PoseActBeat")
			w.nextTear = now + 1 + math.random() * 0.5
			GameClock.Delay(0.3, function()
				if world.Current() and w.up > 0 then world.TearBoard(w) end
			end)
			return
		end
	end
end

-- A SWIPE THROUGH THE GAP, boards up or not, at whoever stands right behind
-- the window: rebuilding is not safe. (Not while stunned: a shock, or flung
-- by a blast.)
local function swipe(ai, z, world, now, w)
	if now < (z.swipeAt or 0) or ai:Stunned() then return end
	local centre = w.part.Position
	local function within(pos)
		if not pos then return false end
		local rel = pos - centre
		return Vector3.new(rel.X, 0, rel.Z).Magnitude <= 3.8 and math.abs(rel.Y) < 6
			and rel:Dot(w.out) < 0.5
	end
	local victim = nil
	for _, v in ipairs(world.Victims()) do
		if within(v.pos) then
			victim = v.who
			break
		end
	end
	if not victim then return end
	z.swipeAt = now + 1.4
	ai:Beat("PoseActSwipe")
	ai:Swing()
	local melee = (type(ai.def) == "table" and type(ai.def.melee) == "table" and ai.def.melee) or {}
	local dmg = tonumber(melee.damage) or 40
	local inward = -w.out
	GameClock.Delay(tonumber(melee.windup) or 0.35, function()
		if not (world.Current() and world.Zombies()[ai.model] and ai:Alive()) then return end
		local pos = world.PositionOf(victim)
		if within(pos) then
			world.Damage(victim, dmg, { hitPart = "Torso", attacker = ai.model, direction = inward, at = pos })
			world.Sound("bite", pos)
		end
	end)
end

-- TO THE BARRICADE, THROUGH IT, THEN AFTER YOU: it walks to its window,
-- waits there while the boards come off, climbs in over the sill once they
-- are all gone, and only then hunts. Boards put back before it climbs keep
-- it out there. False when it was sent back.
local function atTheWindow(ai, z, world, now, at)
	local w = z.window
	local flatOut = flatFrom(at, w)
	-- A HORDE QUEUES: zombies keep room between them (the engine's
	-- sv_npc_crowd), so the ones behind the first wait a few studs back;
	-- they count as at the window too.
	if z.phase == "approach" then
		local arrived = ai:Arrived() and true or false
		-- STUCK ON THE WAY (a corner, a fence post, a wall it hugs or paces
		-- along): not 3 studs from where it was in 4 s. Close to its window,
		-- helped up to the gap; further, a fresh route, and after two of
		-- those it comes back from a spawn.
		-- One waiting its turn behind another at the window is only
		-- queueing, and is left be.
		if not z.lastAt or (at - z.lastAt).Magnitude > 3 then
			z.lastAt, z.stillSince = at, now
		end
		if not arrived and flatOut >= 4.5 and z.stillSince and now - z.stillSince > 4 then
			z.stillSince = now
			local queued = false
			for other, oz in pairs(world.Zombies()) do
				if other ~= ai.model and oz.window == w and oz.phase == "tear" then
					queued = true
					break
				end
			end
			-- (Not for ever: after three of these it is helped up anyway.)
			if queued then
				z.queueWaits = (z.queueWaits or 0) + 1
				if z.queueWaits >= 3 then queued, z.queueWaits = false, 0 end
			end
			if not queued then
				z.unsticks = (z.unsticks or 0) + 1
				local gap = Vector3.new(w.outside.X, at.Y, w.outside.Z)
				if flatOut < 10 then
					ai:Vault(gap, at:Lerp(gap, 0.5), 0.6)
					-- (a vault ends its orders: standing at the window again)
					goTo(ai, w)
				elseif z.unsticks <= 2 then
					goTo(ai, w)
				else
					world.SendBack(ai.model)
					return false
				end
			end
		end
		if arrived or flatOut < 4.5 then
			z.phase, z.atWindow = "tear", now
			-- Clawing at the boards, on every screen (BodyPose's Tear).
			ai:SetAct("Tear")
		elseif now - (z.born or now) > 60 and flatOut > 9 then
			-- Never got there (cut off, stuck): it comes back fresh.
			world.SendBack(ai.model)
			return false
		end
	end
	if z.phase == "tear" and flatOut < 4.5 then swipe(ai, z, world, now, w) end
	if z.phase == "tear" then
		if flatOut > 8 then
			-- Pushed or wandered off: back to it.
			z.phase = "approach"
			z.stepping = nil
			if ai:Act() == "Tear" then ai:SetAct(nil) end
			goTo(ai, w)
		elseif w.up <= 0 then
			-- ONE AT A TIME over the sill: the next waits until the one
			-- climbing is through, then steps up to the gap.
			local free = now >= (w.climbUntil or 0)
			if flatOut < 2.6 and free then
				w.climbUntil = now + 1.9
				z.phase = "in"
				z.stepping = nil
				-- Over the sill (the engine poses the climb: BodyPose).
				ai:Vault(w.inside, w.sill, 1.6)
				z.climbDoneAt = now + 1.7
			elseif not z.stepping or now - z.stepping > (free and 1 or 3) then
				-- Clear now, but it's back in the queue: up to the gap first.
				z.stepping = now
				goTo(ai, w, 1.2)
			end
		end
	end
	if z.phase == "in" and now >= (z.climbDoneAt or 0) then
		-- Over and down (the climb, 1.6 s, is done by climbDoneAt): its own
		-- mind from here.
		z.phase = "hunt"
	end
	return true
end

-- STUCK OR LOST (every 2 s): one far from everyone for long, fallen out of
-- the world, wedged, or with no way to anyone goes and comes back from a
-- spawn. One hunting outside a window comes in the way the rest do.
local function checkIn(ai, z, world, now)
	local at = ai:Position()
	local lost = not at or at.Y < -60
	local nearest = math.huge
	if at then
		for _, pos in ipairs(world.Prey()) do nearest = math.min(nearest, (pos - at).Magnitude) end
	end
	if not lost and now - (z.born or now) > 45 then
		lost = nearest > 110
	end
	-- (Not one mid-climb, or rising: still out there for a moment.)
	local moving = ai:Moving()
	-- OUT THERE AND HUNTING (a climb that left it outside, or a route that
	-- brought it round to a window to watch you through it): it comes in the
	-- way the rest do, to the window it is standing outside of -- the
	-- boards, then over the sill. (Outside of: where it could walk to the
	-- spot in front of it. Close by with a wall between, it is in the next
	-- room, a yard round the corner from the window: it was sent through
	-- that wall, and paced along it for good.)
	if not lost and at and z.phase == "hunt" and not moving then
		for _, w in pairs(world.Windows()) do
			local off = at - w.outside
			local far = Vector3.new(off.X, 0, off.Z).Magnitude
			if far < 7 and math.abs(off.Y) < 6
				and (at - w.part.Position):Dot(w.out) > 0.5
				and (far < 2 or ai:CanWalk(Vector3.new(w.outside.X, at.Y, w.outside.Z))) then
				z.window, z.phase = w, "approach"
				z.lastAt, z.stillSince, z.unsticks, z.queueWaits, z.anchorAt = nil, nil, 0, 0, nil
				goTo(ai, w)
				break
			end
		end
	end
	-- STUCK (STUCK_TIME, STUCK_RADIUS): measured from where it was, not
	-- from one check to the next, so jittering never resets it. Not while
	-- someone is in reach, it is frozen (stunned: the mod menu's Freeze), or
	-- it is after no one (Zombie Blood).
	if not lost and at and z.phase == "hunt" and not moving then
		if nearest < 6 or ai:Stunned() or not ai:Target()
			or not z.anchorAt or (at - z.anchorAt).Magnitude > STUCK_RADIUS then
			z.anchorAt, z.anchorSince = at, now
		elseif now - (z.anchorSince or now) > STUCK_TIME then
			lost = true
		end
	end
	-- LOST: it can't get to anyone (the engine's stranded NPC, whether it
	-- stands about confused or walks from lookout to lookout watching them)
	-- for sv_zombies_stranded seconds -- back it goes.
	local giveUp = world.StrandedGiveUp()
	if not lost and giveUp > 0 and z.phase == "hunt" then
		local secs = ai:Stranded()
		if type(secs) == "number" and secs > giveUp then lost = true end
	end
	if lost then
		world.SendBack(ai.model)
		return false
	end
	return true
end

function Zombie.Think(ai, now)
	local z = ai.data
	local world = z.world
	if not (world and world.Current()) then return end   -- not the mode's: the engine's own mind
	local at = ai:Position()
	if not at then return end

	-- THE GROWLS: now and then, a few seconds apart; a horde murmurs rather
	-- than roars (world.Growl holds the rest back).
	if now >= (z.growlAt or 0) and world.Growl(at + Vector3.new(0, 4, 0)) then
		z.growlAt = now + 5 + math.random() * 6
	end

	-- (Not mid-climb over the sill: it would yank at the boards it is
	-- climbing past.)
	if z.phase ~= "in" then pullBoards(ai, z, world, now, at) end
	if z.window and z.phase ~= "hunt" then
		if not atTheWindow(ai, z, world, now, at) then return end
	end

	-- Packed tight once hunting; full room while queueing at a window.
	-- (After the window: on the very tick the climb ends.)
	local hunting = z.phase == "hunt"
	if z.tight ~= hunting then
		z.tight = hunting
		ai:Tune(hunting and HUNT_TUNE or nil)
	end
	if now >= (z.nextCheck or 0) then
		z.nextCheck = now + 1
		checkIn(ai, z, world, now)
	end
	-- Nothing returned: the engine goes on as ever -- its order (the
	-- window) or, hunting, its own chase.
end

return Zombie
