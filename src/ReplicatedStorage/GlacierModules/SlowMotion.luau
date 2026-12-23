-- ModuleScript: ReplicatedStorage.GlacierModules.SlowMotion
--
-- THE BIG MOMENTS, SLOWED: which there are, how slow each is and for how
-- long. TimeScaleServer plays them (Glacier.SlowMotion(kind)), and
-- Player/SlowMotionFX draws what goes with them. Nothing here but the numbers.
--
--   kill     the kill that ends a round: Search and Destroy's, Zombies'
--   big      a special round's last zombie, the Blast power-up
--   finish   a match that ends without a kill: on the clock, on points
--   blast    the bomb going off
--   down     nobody left standing: game over
--   final    the kill that wins it
--
-- scale        how slow, as a share of the time there is (host_timescale)
-- into, hold, out  REAL seconds: easing down to it, at it, and back
-- rank         one playing gives way only to one of a higher rank
-- look         0..1: how much the picture drains (cl_slowmo scales it)
-- push         degrees the view closes in
-- bars         black bars, above and below
-- boom         0..1: how loud the low hit under it is

local SlowMotion = {}

SlowMotion.KINDS = {
	kill   = { scale = 0.3,  into = 0.08, hold = 0.7, out = 0.5, rank = 1, look = 0.5, push = 3, bars = false, boom = 0.5 },
	big    = { scale = 0.25, into = 0.06, hold = 1.1, out = 0.7, rank = 2, look = 0.7, push = 4, bars = false, boom = 0.8 },
	finish = { scale = 0.35, into = 0.45, hold = 0.8, out = 0.8, rank = 2, look = 0.8, push = 4, bars = true,  boom = 0.6 },
	blast  = { scale = 0.2,  into = 0.05, hold = 1.3, out = 0.9, rank = 3, look = 0.7, push = 5, bars = true,  boom = 0 },
	down   = { scale = 0.25, into = 0.3,  hold = 1.8, out = 0.8, rank = 3, look = 1,   push = 6, bars = true,  boom = 1 },
	final  = { scale = 0.2,  into = 0.08, hold = 2,   out = 1,   rank = 4, look = 0.8, push = 7, bars = true,  boom = 1 },
	-- (Glacier.SetTimescale's, by a script of its own: the look alone.)
	effect = { scale = 0.25, into = 0.3,  hold = 1,   out = 0.5, rank = 0, look = 0.6, push = 3, bars = false, boom = 0 },
}

local LEAST, MOST = { scale = 0.05, into = 0, hold = 0, out = 0 }, { scale = 1, into = 3, hold = 10, out = 5 }

-- A kind, with some of its numbers changed (own); nil when there is no such.
function SlowMotion.Def(kind, own)
	local base = SlowMotion.KINDS[kind]
	if not base then return nil end
	local def = {}
	for k, v in pairs(base) do def[k] = v end
	for k, least in pairs(LEAST) do
		local v = type(own) == "table" and tonumber(own[k]) or nil
		if v and v == v then def[k] = math.max(least, math.min(v, MOST[k])) end
	end
	return def
end

-- Real seconds until it starts to come back, and until it is over.
function SlowMotion.Length(def)
	return def.into + def.hold, def.into + def.hold + def.out
end

local function ease(t) return t * t * (3 - 2 * t) end

-- The time scale `t` real seconds in: from what it was (`from`) down to the
-- kind's share of `base`, and back to `base`. Second: is it over?
function SlowMotion.At(def, t, from, base)
	local low = def.scale * base
	if t < def.into then return from + (low - from) * ease(t / def.into), false end
	t = t - def.into
	if t < def.hold then return low, false end
	t = t - def.hold
	if t < def.out then return low + (base - low) * ease(t / def.out), false end
	return base, true
end

-- How far down it is, 0..1, for what is drawn with it.
function SlowMotion.Depth(def, scale)
	return math.max(0, math.min((1 - (tonumber(scale) or 1)) / math.max(1 - def.scale, 0.05), 1))
end

return SlowMotion
