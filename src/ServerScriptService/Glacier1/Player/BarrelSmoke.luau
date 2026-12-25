-- ModuleScript: Player/BarrelSmoke
--
-- THE SMOKE OFF A HOT BARREL, as one thin strand (Player/BarrelHeat says when,
-- and how much; cl_barrel_smoke_trail). While it smokes, a point is let go at
-- the muzzle every EVERY seconds. Each rises on its own, and the strand is
-- drawn through them all -- so it climbs off the barrel, and where the gun
-- moved it is left hanging in the air.
--
--   ONE STRAND, not a string of beads: a beam to each point from the last,
--   curved to run on into the next with no corner (each point's attachment
--   faces along the strand), as wide and as thick at a join on one side as
--   on the other.
--   SOFT EDGES with no picture: a picture's ends would show at every join.
--   Each beam is a few plain ones, wide and faint to narrow, one over the
--   other (LOOKS), which add up to a strand that thins toward its sides.
--   Fewer for a gun far off.
--   IT CURLS: straight as it leaves the barrel, swaying more as it climbs.
--   What was let go one after the other is pushed much the same way, so it
--   bends as smoke does and does not zigzag.
--   IT THINS: wider and fainter with age, and drawn out where the gun was
--   swung.
--
-- On your screen only. The pieces are in Terrain, which never moves.

local GameClock = require(game:GetService("ReplicatedStorage"):WaitForChild("GlacierModules"):WaitForChild("GameClock"))

local Smoke = {}

local MARK = "GlacierFlash"   -- MuzzleFlash's mark for what the engine made under a muzzle
local NAME = "BarrelSmoke"

local POINTS = 14
local EVERY = 0.1             -- seconds between points let go
local LIFE = 1.3              -- seconds a point lasts, at its thickest (POINTS holds them all)
local LIFT = 3.2              -- studs/s^2 up
local DRAG = 1.8              -- share of speed lost per second
local SWAY = 0.42             -- studs/s sideways, once it has climbed a little
local CARRY, CARRY_MOST = 0.3, 2.6   -- how much of the wind it goes with, and studs/s at most
local WIDTH, SPREAD = 0.075, 3.6   -- studs across at the muzzle, and times wider it gets
local COLOUR = Color3.fromRGB(214, 214, 214)

-- The lines a strand is drawn with: `wide`, of its width; `upto`, how much of
-- its thickness they add up to with those before them.
local LOOKS = {
	{ within = 14, bends = 4, { wide = 1, upto = 0.1 }, { wide = 0.74, upto = 0.32 }, { wide = 0.5, upto = 0.66 }, { wide = 0.27, upto = 1 } },
	{ within = 45, bends = 3, { wide = 0.85, upto = 0.3 }, { wide = 0.42, upto = 0.9 } },
	{ within = 160, bends = 2, { wide = 0.55, upto = 0.7 } },
}
local LINES = 4

-- Every strand's pieces, for Sweep: anything of ours in Terrain that no strand
-- owns is taken away.
local owned = setmetatable({}, { __mode = "k" })

local function ours(inst)
	inst.Name = NAME
	inst:SetAttribute(MARK, true)
	owned[inst] = true
	return inst
end

local function strandOf(rec)
	if rec.strand then return rec.strand end
	local terrain = workspace.Terrain
	local s = { pts = {}, atts = {}, spans = {}, gen = 0, due = 0 }
	for i = 1, POINTS do
		s.atts[i] = ours(Instance.new("Attachment"))
		s.atts[i].Parent = terrain
	end
	for i = 1, POINTS - 1 do
		s.spans[i] = {}
		for j = 1, LINES do
			local b = ours(Instance.new("Beam"))
			b.Attachment0, b.Attachment1 = s.atts[i], s.atts[i + 1]
			b.FaceCamera = true
			b.LightEmission = 0
			b.LightInfluence = 1
			b.Color = ColorSequence.new(COLOUR)
			b.Enabled = false
			b.Parent = terrain
			s.spans[i][j] = b
		end
	end
	rec.strand = s
	return s
end

-- `wind`: the wind where it is, or nil. It bends over as it climbs clear of
-- the barrel.
local function rise(p, dt, now, wind)
	p.age = p.age + dt
	-- By when it was let go, not by chance: its neighbours go with it.
	local b = p.born
	local push = SWAY * math.min(p.age * 1.7, 1.3)
	local sway = Vector3.new(
		math.sin(now * 1.3 + b * 2.6) + 0.85 * math.sin(now * 2.7 - b * 5.4), 0,
		math.cos(now * 1.1 + b * 2.2) + 0.85 * math.cos(now * 2.3 - b * 4.9)) * push
	p.vel = (p.vel + Vector3.new(0, LIFT * dt, 0)) * math.max(1 - DRAG * dt, 0)
	if wind then
		local speed = wind.Magnitude * CARRY
		if speed > 0.05 then sway = sway + wind.Unit * (math.min(speed, CARRY_MOST) * math.min(p.age * 2, 1)) end
	end
	p.pos = p.pos + (p.vel + sway) * dt
end

-- How wide and how thick (0..1) the strand is at a point; `gap`, studs to the
-- further of its neighbours: drawn out, there is less of it to see.
local function bodyAt(p, gap)
	local f = p.pinned and 0 or math.clamp(p.age / p.life, 0, 1)
	local wide = WIDTH * (1 + SPREAD * f) * (1 + 0.2 * math.sin(p.born * 5.1))
	local thick = (0.08 + 0.42 * p.k) * (1 - f) ^ 1.15 * (1 + 0.22 * math.sin(p.born * 7.3 + 1))
	-- Clear air right at the muzzle, where it has not gathered yet.
	thick = thick * math.min(0.45 + p.age * 4, 1)
	return wide, math.clamp(thick * math.clamp(0.45 / math.max(gap, 1e-3), 0.15, 1), 0, 0.6)
end

local function lookFrom(muzzle, pts)
	local at = muzzle or (pts[1] and pts[1].pos)
	local cam = workspace.CurrentCamera
	local far = at and cam and (cam.CFrame.Position - at).Magnitude or 0
	for _, look in ipairs(LOOKS) do
		if far <= look.within then return look end
	end
	return nil
end

local function frameAt(pos, along)
	local x = along.Magnitude > 1e-3 and along.Unit or Vector3.new(0, 1, 0)
	local z = x:Cross(math.abs(x.Y) < 0.95 and Vector3.new(0, 1, 0) or Vector3.new(1, 0, 0)).Unit
	return CFrame.fromMatrix(pos, x, z:Cross(x), z)
end

local function draw(s, look)
	local pts = s.pts
	local wides, thicks = {}, {}
	for i, p in ipairs(pts) do
		if i > POINTS then break end
		-- Its neighbours in the same breath of smoke.
		local before = pts[i - 1] and pts[i - 1].gen == p.gen and pts[i - 1] or p
		local after = i < POINTS and pts[i + 1] and pts[i + 1].gen == p.gen and pts[i + 1] or p
		wides[i], thicks[i] = bodyAt(p, math.max((p.pos - before.pos).Magnitude, (after.pos - p.pos).Magnitude))
		s.atts[i].WorldCFrame = frameAt(p.pos, after.pos - before.pos)
	end
	for i, span in ipairs(s.spans) do
		local p0, p1 = pts[i], pts[i + 1]
		local on = look ~= nil and p0 ~= nil and p1 ~= nil and p0.gen == p1.gen
		local reach = on and (p1.pos - p0.pos).Magnitude / 3 or 0
		local had0, had1 = 0, 0
		for j, b in ipairs(span) do
			local line = on and look[j]
			if line then
				b.Width0, b.Width1 = wides[i] * line.wide, wides[i + 1] * line.wide
				b.CurveSize0, b.CurveSize1 = reach, reach
				if b.Segments ~= look.bends then b.Segments = look.bends end
				-- What this one must add to those under it.
				local sum0, sum1 = thicks[i] * line.upto, thicks[i + 1] * line.upto
				b.Transparency = NumberSequence.new((1 - sum0) / (1 - had0), (1 - sum1) / (1 - had1))
				had0, had1 = sum0, sum1
			end
			local show = line ~= nil and line ~= false
			if b.Enabled ~= show then b.Enabled = show end
		end
	end
end

-- One step of `rec`'s strand (rec.strand): `emit`, whether it is smoking now;
-- `k`, how much (0..1); `muzzle`, where in the world (nil: the gun has none to
-- come out of); `wind`, the wind there, or nil for still air. Returns whether
-- there is any left to draw.
function Smoke.Step(rec, dt, emit, k, muzzle, wind)
	local s = strandOf(rec)
	s.wind = wind or s.wind
	local pts = s.pts
	local now = GameClock.Now()
	local life = LIFE * (0.45 + 0.55 * k)
	local head = pts[1]
	if emit and muzzle then
		-- The newest point stays on the muzzle.
		if not (head and head.pinned) then
			s.gen = s.gen + 1
			s.due = 0
			head = { gen = s.gen, pinned = true, age = 0 }
			table.insert(pts, 1, head)
		end
		head.pos, head.k, head.life, head.born = muzzle, k, life, now
		s.due = s.due + dt
		while s.due >= EVERY do
			s.due = s.due - EVERY
			local born = now - s.due
			table.insert(pts, 2, { pos = muzzle, age = 0, life = life, k = k, gen = s.gen, born = born,
				vel = Vector3.new(math.sin(born * 1.7) * 0.12, 0.5 + 0.1 * math.sin(born * 2.3), math.cos(born * 2.1) * 0.12) })
			rise(pts[2], s.due, now, s.wind)
		end
	elseif head and head.pinned then
		-- Let go: the last of it floats off with the rest.
		head.pinned = false
		head.vel = Vector3.new(0, 0.4, 0)
	end
	for i = #pts, 1, -1 do
		local p = pts[i]
		if not p.pinned then
			rise(p, dt, now, s.wind)
			if p.age >= p.life then table.remove(pts, i) end
		end
	end
	draw(s, lookFrom(muzzle, pts))
	return #pts > 0
end

function Smoke.Drop(rec)
	local s = rec.strand
	if not s then return end
	for _, span in ipairs(s.spans) do
		for _, b in ipairs(span) do owned[b] = nil b:Destroy() end
	end
	for _, a in ipairs(s.atts) do owned[a] = nil a:Destroy() end
	rec.strand = nil
end

-- Pieces of ours that no strand owns (left by anything that went wrong): gone.
function Smoke.Sweep()
	for _, d in ipairs(workspace.Terrain:GetChildren()) do
		if d.Name == NAME and d:GetAttribute(MARK) == true and not owned[d] then d:Destroy() end
	end
end

return Smoke
