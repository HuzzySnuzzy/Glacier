-- ModuleScript: ReplicatedStorage.GlacierModules.JumpPads
--
-- JUMP PADS: a part tagged JumpPad throws whoever steps on it along a curve
-- to where it lands -- a smooth arc you design, the same every time, for
-- players (Player/JumpPads, Player/Physics) and NPCs (NPCServer's API.Fly).
-- The server (JumpPadServer) runs each pad's timers; this module is what
-- both sides read the same way.
--
-- THE CURVE is a cubic Bezier from where you stand on the pad to the
-- pad's Landing attachment, bent by its Curve1 and Curve2 attachments (the
-- first pulls the start of the flight towards it, the second the end).
-- Without them it is a plain arc, Height studs over the higher end. Move
-- the attachments in Studio (or Dev Tools' Jump pad helper) and the debug
-- view draws the flight.
--
-- The pad's attributes:
--   Who        "Both" (default), "Players" or "NPCs": who it throws.
--   Time       seconds the flight takes (1.2).
--   Height     studs the plain arc rises over the higher end, with no
--              Curve attachments (a third of the distance, at least 8).
--   Charge     seconds someone must stand on it before it goes (0: at once,
--              the moment you step on). Like a water jet that builds up:
--              stand on it, it rumbles, then it throws.
--   ActiveFor  once charged, seconds it keeps throwing anyone who steps on
--              (0: only those on it when it went).
--   Cooldown   seconds it rests after it has thrown (0: never rests). An
--              at-once pad rests after each throw.
--   LaunchSound  a sound asset id for the throw (the jump_pad sound key).
--   Opens      a game mode's: what area this pad lands you in, when only
--              pads go there (Zombies: that zone comes alive once someone
--              has landed in it; several, by commas).
-- Children named JumpPadFX (a ParticleEmitter, Beam, light, Sound) are
-- switched on while it charges and while it is live.
--
-- NPCs PLAN ROUTES OVER IT (Glacier1/PadRoutes): somewhere only a pad
-- reaches is somewhere they can go -- over several, if that is the way.
-- They walk onto the pad, are thrown, and carry on from where they land.
-- One only walking across it is not thrown (Who "NPCs" throws every one).
--
-- The server publishes JumpPadState on the pad: "ready" (an at-once pad,
-- or a charge pad waiting for someone), "charging", "active", "resting";
-- with JumpPadUntil, the shared game time (GameClock.Shared) that state ends (charging, active,
-- resting).

local JumpPads = {}

JumpPads.TAG = "JumpPad"
JumpPads.FX = "JumpPadFX"

-- Someone this far over the top of the pad is on it (their feet).
JumpPads.ABOVE = 3.5
-- And this far beyond its edges.
JumpPads.EDGE = 0.75
-- Not thrown again by any pad for this long after landing.
JumpPads.AGAIN = 0.75

local function num(pad, name, default, lo)
	local v = tonumber(pad:GetAttribute(name))
	if v == nil then return default end
	return math.max(v, lo or 0)
end

local function attachment(pad, name)
	local a = pad:FindFirstChild(name)
	if a and a:IsA("Attachment") then return a end
	return nil
end

-- The top of the pad, in the middle: where a flight with no rider starts.
function JumpPads.Top(pad)
	return (pad.CFrame * CFrame.new(0, pad.Size.Y / 2, 0)).Position
end

-- Whether `kind` ("player" or "npc") may be thrown by it.
function JumpPads.Allows(pad, kind)
	local who = string.lower(tostring(pad:GetAttribute("Who") or "Both"))
	if who == "players" then return kind == "player" end
	if who == "npcs" then return kind == "npc" end
	return true
end

-- Whether feet at `feet` stand on it: over its top, within its edges.
function JumpPads.On(pad, feet)
	if not (pad:IsA("BasePart") and typeof(feet) == "Vector3") then return false end
	local p = pad.CFrame:PointToObjectSpace(feet)
	local half = pad.Size / 2
	return math.abs(p.X) <= half.X + JumpPads.EDGE
		and math.abs(p.Z) <= half.Z + JumpPads.EDGE
		and p.Y >= half.Y - 1 and p.Y <= half.Y + JumpPads.ABOVE
end

-- Its settings, read off it.
function JumpPads.Read(pad)
	return {
		time = num(pad, "Time", 1.2, 0.2),
		charge = num(pad, "Charge", 0),
		activeFor = num(pad, "ActiveFor", 0),
		cooldown = num(pad, "Cooldown", 0),
		height = tonumber(pad:GetAttribute("Height")),
		sound = pad:GetAttribute("LaunchSound"),
	}
end

-- A pad on a ceiling, its face down: for whoever walks up there (UpsideDown).
function JumpPads.Hangs(pad)
	return pad.CFrame.UpVector.Y < -0.5
end

-- THE FLIGHT from `from` (the rider's feet; the pad's top if nil): the four
-- points of its curve, or nil with no Landing.
function JumpPads.Curve(pad, from)
	local land = attachment(pad, "Landing")
	if not land then return nil end
	local p0 = typeof(from) == "Vector3" and from or JumpPads.Top(pad)
	local p3 = land.WorldPosition
	local c1, c2 = attachment(pad, "Curve1"), attachment(pad, "Curve2")
	if c1 and c2 then
		return p0, c1.WorldPosition, c2.WorldPosition, p3
	end
	-- A plain arc: straight up out of the pad, straight down onto the landing.
	local span = Vector3.new(p3.X - p0.X, 0, p3.Z - p0.Z).Magnitude
	local h = tonumber(pad:GetAttribute("Height")) or math.max(span / 3, 8)
	-- (Out of one on a ceiling: down into the room, and up onto it.)
	if JumpPads.Hangs(pad) then
		local low = math.min(p0.Y, p3.Y) - h
		local a = c1 and c1.WorldPosition or Vector3.new(p0.X, low, p0.Z):Lerp(p3, 0.15)
		local b = c2 and c2.WorldPosition or Vector3.new(p3.X, low, p3.Z):Lerp(p0, 0.15)
		return p0, Vector3.new(a.X, math.min(a.Y, low), a.Z), Vector3.new(b.X, math.min(b.Y, low), b.Z), p3
	end
	local top = math.max(p0.Y, p3.Y) + h
	local a = c1 and c1.WorldPosition or Vector3.new(p0.X, top, p0.Z):Lerp(p3, 0.15)
	local b = c2 and c2.WorldPosition or Vector3.new(p3.X, top, p3.Z):Lerp(p0, 0.15)
	return p0, Vector3.new(a.X, math.max(a.Y, top), a.Z), Vector3.new(b.X, math.max(b.Y, top), b.Z), p3
end

-- A point along it, t from 0 to 1.
function JumpPads.At(p0, p1, p2, p3, t)
	local u = 1 - t
	return p0 * (u * u * u) + p1 * (3 * u * u * t) + p2 * (3 * u * t * t) + p3 * (t * t * t)
end

-- Its velocity at t, over a flight of `time` seconds.
function JumpPads.Velocity(p0, p1, p2, p3, t, time)
	local u = 1 - t
	local d = (p1 - p0) * (3 * u * u) + (p2 - p1) * (6 * u * t) + (p3 - p2) * (3 * t * t)
	return d / math.max(time, 1e-3)
end

-- Whether it throws someone stepping on it now: an at-once pad that isn't
-- resting, or a charged pad that's live.
function JumpPads.Live(pad)
	local state = pad:GetAttribute("JumpPadState")
	local s = JumpPads.Read(pad)
	if s.charge <= 0 then return state ~= "resting" end
	return state == "active"
end

-- Every pad there is (in the workspace, a BasePart).
function JumpPads.All()
	local out = {}
	for _, pad in ipairs(game:GetService("CollectionService"):GetTagged(JumpPads.TAG)) do
		if pad:IsA("BasePart") and pad:IsDescendantOf(workspace) then table.insert(out, pad) end
	end
	return out
end

return JumpPads
