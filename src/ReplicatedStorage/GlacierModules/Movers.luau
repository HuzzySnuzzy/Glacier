-- ModuleScript: ReplicatedStorage.GlacierModules.Movers
--
-- THINGS THAT MOVE ON A PATH: lifts, platforms, sliding doors, a turning
-- carousel. Tag a Part or a Model "Mover" (MapTags); it moves from where it
-- was placed (its HOME) by MoverOffset / MoverTurn and back.
--
--   MoverMode    "loop"   there and back for ever, MoverWait at each end
--                "toggle" sits at one end until used or told (a door, a lift
--                         on call): MoverAt is the end it is going to
--                "spin"   turns round its own up axis, MoverSpin deg/s
--   MoverOffset  Vector3, studs, in its own space: where the far end is
--   MoverTurn    Vector3, degrees, its own turn at the far end (a swinging
--                door: 0, 90, 0 -- about its pivot)
--   MoverTime    seconds from one end to the other (3)
--   MoverWait    loop: seconds held at each end (1)
--   MoverSpin    spin: degrees per second (30)
--   MoverEase    false: constant speed; otherwise it eases in and out
--
-- A ONE-SIDED LOCK (a door you can only open from inside until someone has):
--   MoverLocked      true: it does not open
--   MoverUnlockSide  "front" | "back": from this side the prompt says Unlock,
--                    and a press unlocks it -- from then on it opens from
--                    both sides. From the other side it says Locked, and a
--                    press is refused (MoverLockedText). Left out: locked from
--                    both sides, for a button or a script to unlock.
--   Front and back are the two sides of its doorway: across its thinnest
--   flat side (a door is thin through its face), as it stands at home --
--   front is a part's +X (Right) when it is thinnest in X, else its Front
--   face. Dev Tools' Lock button sets the side from where the camera is, so
--   there is nothing to work out.
--
-- WHERE IT IS is worked out from the SHARED game clock (GameClock.Shared), the
-- same on the server and every client, so every screen draws it in the same
-- place at the same moment and it moves smoothly however often the network
-- updates it. The server places it for itself (NPCs, bullets), each client
-- places it every frame before it moves you -- and whoever stands on it is
-- carried (Player/Physics). It slows with host_timescale.
--
-- State the server keeps on it (attributes): MoverHome (the CFrame it was
-- placed at), and for toggle: MoverAt (0 home, 1 the far end), MoverFrom and
-- MoverSince (when the current move began, on its own clock -- below).
--
-- HELD (no power: Power, PowerServer): MoverHeldAt is the shared time it
-- stopped, MoverHeldFor the seconds it has spent stopped before. Its own
-- clock is the shared clock less that, frozen while held -- so a held mover
-- stands still on every screen, and carries on from the same spot.

local CollectionService = game:GetService("CollectionService")

local GameClock = require(script.Parent:WaitForChild("GameClock"))

local Movers = {}

Movers.TAG = "Mover"

local function num(v, default)
	v = tonumber(v)
	if v == nil or v ~= v then return default end
	return v
end

local function vec(v, default)
	if typeof(v) == "Vector3" then return v end
	return default
end

local function smooth(p)
	return p * p * (3 - 2 * p)
end

-- Its own clock at shared time `now`: the shared clock less the time it has
-- been held, standing still while it is held.
function Movers.TimeOf(inst, now)
	local held = tonumber(inst:GetAttribute("MoverHeldAt"))
	local lost = tonumber(inst:GetAttribute("MoverHeldFor")) or 0
	return (held or now) - lost
end

-- How far along on its own clock `t`.
local function alphaAt(inst, now)
	local mode = inst:GetAttribute("MoverMode") or "loop"
	local time = math.max(num(inst:GetAttribute("MoverTime"), 3), 0.01)
	local ease = inst:GetAttribute("MoverEase") ~= false
	local p
	if mode == "toggle" then
		local to = num(inst:GetAttribute("MoverAt"), 0)
		local from = num(inst:GetAttribute("MoverFrom"), to)
		local since = num(inst:GetAttribute("MoverSince"), -math.huge)
		-- A move begun part of the way (turned back halfway) takes that part
		-- of the time.
		local dur = time * math.max(math.abs(to - from), 0.05)
		local f = math.clamp((now - since) / dur, 0, 1)
		if ease then f = smooth(f) end
		return from + (to - from) * f
	end
	local wait = math.max(num(inst:GetAttribute("MoverWait"), 1), 0)
	local period = 2 * (time + wait)
	local t = now % period
	if t < wait then
		p = 0
	elseif t < wait + time then
		p = (t - wait) / time
	elseif t < 2 * wait + time then
		p = 1
	else
		p = 1 - (t - 2 * wait - time) / time
	end
	if ease then p = smooth(p) end
	return p
end

-- How far along (0 home .. 1 far end) a loop or toggle mover is at shared
-- time `now`.
function Movers.Alpha(inst, now)
	return alphaAt(inst, Movers.TimeOf(inst, now))
end

-- Where it is at shared time `now` (its pivot's CFrame), or nil without a home.
function Movers.CFrameAt(inst, now)
	local home = inst:GetAttribute("MoverHome")
	if typeof(home) ~= "CFrame" then return nil end
	local mode = inst:GetAttribute("MoverMode") or "loop"
	local t = Movers.TimeOf(inst, now)
	if mode == "spin" then
		local rate = num(inst:GetAttribute("MoverSpin"), 30)
		return home * CFrame.Angles(0, math.rad((t * rate) % 360), 0)
	end
	local a = alphaAt(inst, t)
	local offset = vec(inst:GetAttribute("MoverOffset"), Vector3.new(0, 10, 0))
	local turn = vec(inst:GetAttribute("MoverTurn"), Vector3.zero) * a
	return home * CFrame.new(offset * a)
		* CFrame.Angles(math.rad(turn.X), math.rad(turn.Y), math.rad(turn.Z))
end

-- The tagged thing as it is placed: a Model by its pivot, a part by its CFrame.
function Movers.Place(inst, cf)
	if inst:IsA("Model") then
		if inst:GetPivot() ~= cf then inst:PivotTo(cf) end
	elseif inst:IsA("BasePart") then
		if inst.CFrame ~= cf then inst.CFrame = cf end
	end
end

function Movers.PivotOf(inst)
	if inst:IsA("Model") then return inst:GetPivot() end
	if inst:IsA("BasePart") then return inst.CFrame end
	return nil
end

-- Every mover in the world, placed where it is now. The server runs this on
-- Heartbeat (MoverServer); each client before it moves you each frame.
function Movers.StepAll()
	local now = GameClock.Shared()
	for _, inst in ipairs(CollectionService:GetTagged(Movers.TAG)) do
		if inst:IsDescendantOf(workspace) then
			local cf = Movers.CFrameAt(inst, now)
			if cf then Movers.Place(inst, cf) end
		end
	end
end

-- Across its doorway: its home and the way "front" points -- along its
-- thinnest horizontal axis (MoverAxis "X" or "Z", set when it is set up;
-- worked out from its size when not).
function Movers.FacingOf(inst)
	local home = inst:GetAttribute("MoverHome")
	if typeof(home) ~= "CFrame" then home = Movers.PivotOf(inst) end
	if not home then return nil, nil end
	local axis = inst:GetAttribute("MoverAxis")
	if axis ~= "X" and axis ~= "Z" then
		local size = Vector3.one
		if inst:IsA("BasePart") then
			size = inst.Size
		elseif inst:IsA("Model") then
			local _, s = inst:GetBoundingBox()
			size = s
		end
		axis = size.X < size.Z and "X" or "Z"
	end
	return home.Position, axis == "X" and home.RightVector or home.LookVector
end

-- Which side of a mover a point is on: "front" or "back" (FacingOf).
function Movers.SideOf(inst, point)
	local at, facing = Movers.FacingOf(inst)
	if not at or typeof(point) ~= "Vector3" then return "front" end
	return (point - at):Dot(facing) >= 0 and "front" or "back"
end

-- What a press from `point` does to it, as far as its lock goes: "open" (it
-- is not locked: use it as ever), "unlock" (this press unlocks it), or
-- "locked" (refused from here).
function Movers.LockFor(inst, point)
	if inst:GetAttribute("MoverLocked") ~= true then return "open" end
	local side = inst:GetAttribute("MoverUnlockSide")
	if side ~= "front" and side ~= "back" then return "locked" end
	return Movers.SideOf(inst, point) == side and "unlock" or "locked"
end

function Movers.LockedText(inst)
	local text = inst:GetAttribute("MoverLockedText")
	if type(text) == "string" and text ~= "" then return text end
	if inst:GetAttribute("MoverUnlockSide") == "front" or inst:GetAttribute("MoverUnlockSide") == "back" then
		return "Locked -- it opens from the other side"
	end
	return "Locked"
end

-- The mover a part belongs to (itself or an ancestor carrying the tag), or nil.
function Movers.Of(inst)
	local x = inst
	while x and x ~= workspace do
		if CollectionService:HasTag(x, Movers.TAG) then return x end
		x = x.Parent
	end
	return nil
end

return Movers
