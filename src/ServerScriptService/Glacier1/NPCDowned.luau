-- ModuleScript: Glacier1/NPCDowned
--
-- AN NPC DOWN IN A LAST STAND (Health: Downed on its body, from a lethal hit
-- with LastStand; Zombies' soldiers): on its back, propped up, legs out in
-- front, as a player's body is -- and, armed, still firing from there at what
-- it can see, until it is stood up (GetUp) or bleeds out.
--
--   THE BODY   its root tipped over backwards and lowered (Root), eased in as
--              it goes down and out as it gets up; the clients bend the limbs
--              over that (Player/BodyPose's Downed), or play a Downed
--              animation where there is one.
--   THE FIGHT  it goes nowhere, but looks all round itself, turns to what it
--              sees and shoots by the engine's own aim, pace and reloads
--              (NPCServer: shoot). No knife, no grenades: its hands are full.
--
-- NPCServer owns it all and calls in here. Plain Lua, so
-- tools/test_npc_downed.lua runs it.

local Downed = {}

-- As a player's own (Player/Visuals): how far back, and how high its middle
-- is off the floor.
Downed.TILT = 55
Downed.HEIGHT = 1.15
Downed.EYE = 2.2          -- its eyes over the floor: what it sees, and fires, from
local EASE = 10           -- how fast it goes over and gets up
local TURN = 270          -- degrees a second it turns, lying there

-- What NPCServer lends: { perceive, spot, targetAlive, turnToward, eyeOf,
-- shoot, flat, disabled }.
local C = nil
function Downed.Bind(ctx)
	C = ctx
	return Downed
end

-- Gone down, or up again.
function Downed.Set(npc, on)
	npc.downed = on and true or nil
	npc.target, npc.visible, npc.spotted = nil, false, nil
	npc.state = on and "downed" or "roam"
	npc.crouched = false
	-- (A body of another shape -- NPCRig -- has no back to lie on: as it is.)
	npc.upright = npc.model ~= nil and npc.model:GetAttribute("FreeBody") == true or nil
	if npc.model and not npc.upright and not npc.crawling then   -- (a crawler lies as it did)
		-- For a client whose Downed animation lays the body down itself
		-- (Visuals.RemoteLie).
		npc.model:SetAttribute("LieTilt", on and -Downed.TILT or nil)
		npc.model:SetAttribute("LieHeight", on and Downed.HEIGHT or nil)
	end
end

-- Every frame: how far down it is, 0..1 (npc.lie).
function Downed.Ease(npc, dt)
	local want = (npc.downed and not npc.upright) and 1 or 0
	local lie = npc.lie or 0
	if lie == want then return end
	lie = lie + (want - lie) * (1 - math.exp(-EASE * dt))
	if math.abs(want - lie) < 0.01 then lie = want end
	npc.lie = lie
end

-- Its root, `height` over its feet standing, facing `facing` (a turn).
function Downed.Root(npc, height, facing)
	local lie = npc.lie or 0
	return CFrame.new(npc.pos + Vector3.new(0, height + (Downed.HEIGHT - height) * lie, 0))
		* facing * CFrame.Angles(math.rad(Downed.TILT) * lie, 0, 0)
end

-- A frame of it lying there (its body is moved by NPCServer after).
function Downed.Step(npc, now, dt, think)
	npc.moveTo = nil
	local pitch = 0
	local able = npc.stats ~= nil and not C.disabled() and not (npc.stunUntil and now < npc.stunUntil)
	if able then
		if now >= (npc.nextThink or 0) then
			local since = math.min(now - (npc.lastThink or now), 0.5)
			npc.lastThink, npc.nextThink = now, now + think
			local seen, point = C.perceive(npc, now, since)
			if seen then
				C.spot(npc, now, seen, point)
			else
				npc.visible, npc.spotted = false, nil
				if npc.target and (not C.targetAlive(npc.target) or now - (npc.lastSeenAt or 0) > (npc.def.memory or 0)) then
					npc.target, npc.lastSeenPos = nil, nil
				end
			end
		end
		if npc.target and npc.lastSeenPos then
			C.turnToward(npc, npc.lastSeenPos, dt, TURN)
			local d = npc.lastSeenPos - C.eyeOf(npc)
			pitch = math.deg(math.atan2(d.Y, math.max(C.flat(d).Magnitude, 0.1)))
			if npc.visible and C.targetAlive(npc.target) and now >= (npc.nextFire or 0) then C.shoot(npc, now) end
		end
	end
	npc.pitch = (npc.pitch or 0) + (pitch - (npc.pitch or 0)) * math.min(dt * 10, 1)
end

return Downed
