-- ModuleScript: EyeHeight
-- Parent: Player
--
-- HOW HIGH YOUR EYE IS over the hull's centre, and what is really over your
-- head. The eye sits at the body's head (mv_camAtHead) -- but a body is moved
-- by more than your stance: a reload, a shot, an inspect or the weapon's own
-- hold (made for the arms in view, played on the whole body wherever arms-only
-- copies cannot be made: Visuals, armsOnly), a nod as you look up or down, the
-- dip of a stride. Followed as it was drawn, all of that pushed the view down,
-- and the shots with it, which start at the eye.
--
-- So only YOUR STANCE moves it:
--   standing    the rig's own height, from its joints at rest;
--   crouched    the height the head comes to rest at in the crouch, learnt
--               once from the body while nothing else is playing on it, and
--               kept -- a later look may raise it, never lower it;
--   in between  as far as the hull has ducked.
-- Until the first crouch has been learnt the eye follows the head down, and
-- holds still whenever something else has the body.
--
-- No services and nothing of the engine's: tools/test_eyeheight.lua runs it.

local EyeHeight = {}

local SETTLE = 0.3     -- seconds a crouch keeps still before it is learnt
local STILL = 0.12     -- studs it may move in them (breathing), for a body of scale 1
local LOOKS = 8        -- bodies a look for a ceiling may pass through

-- What is known of one body: a new one starts over.
function EyeHeight.New()
	return {}
end

local function forget(e)
	e.low, e.high, e.since = nil, nil, nil
end

-- The eye's height for this frame, studs over the hull's centre. i:
--   stand, duck   the fixed heights (cl_standingCamHeight, cl_crouchingCamHeight)
--   range         how far from those the head may take it (mv_camHeadRange)
--   rest          the eye's height standing, from the rig at rest (nil: stand)
--   head          the eye's height in the pose on the body now (nil: none)
--   fraction      0 standing .. 1 ducked
--   busy          the body is not in its plain crouch (Visuals, bodyBusy)
--   now, scale    seconds; the body's scale
function EyeHeight.Target(e, i)
	local range = math.max(i.range or 0, 0)
	local f = math.clamp(i.fraction or 0, 0, 1)
	local stand = i.stand
	if i.rest then stand = math.clamp(i.rest, stand - range, stand + range) end
	if f <= 0 then
		e.live = nil
		forget(e)
		return stand
	end

	local head = nil
	if i.head and not i.busy then
		local fixed = i.stand + (i.duck - i.stand) * f
		head = math.clamp(i.head, fixed - range, fixed + range)
		e.live = head
	end

	if head and f >= 0.999 then
		if not e.since then
			e.low, e.high, e.since = head, head, i.now
		else
			e.low, e.high = math.min(e.low, head), math.max(e.high, head)
			if e.high - e.low > STILL * (i.scale or 1) then
				forget(e)
			elseif i.now - e.since >= SETTLE then
				local found = (e.low + e.high) / 2
				e.crouch = math.max(e.crouch or found, found)
				forget(e)
			end
		end
	else
		forget(e)
	end

	return stand + ((e.crouch or e.live or i.duck) - stand) * f
end

-- WHAT IS THERE, bodies aside. look() casts and gives what it met (nil:
-- nothing); bodyOf(part) the body that part belongs to, or nil; pass(body)
-- leaves that body out of the casts from then on. A body is no ceiling and no
-- wall: your own, someone standing over you, a corpse.
function EyeHeight.Past(look, bodyOf, pass)
	for _ = 1, LOOKS do
		local hit = look()
		if not hit then return nil end
		local body = bodyOf(hit.Instance)
		if not body then return hit end
		pass(body)
	end
	return nil
end

return EyeHeight
