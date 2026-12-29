-- ModuleScript: ArmsClear
-- Parent: Player
--
-- YOUR ARMS OUT OF YOUR EYES (GlacierModules/NearView, which has the sums).
-- An animation that takes an arm past the camera -- a swing, an avatar's own run -- would
-- fill the screen with a sleeve. In first person:
--
--   * something swung (or nothing held): the viewmodel is moved away from the eye, as
--     far as vm_armclear, for as long as an arm is in the way (Place). Not a gun, which
--     has to stay where it is aimed from;
--   * with cl_nearview on, what is in the way even so goes see-through: only the arms, not
--     what they hold. (It is off unless you turn it on.)
--   * empty hands, your own body's arms (cl_firstPersonBody): moved off the same way where
--     they are the avatar's own (Off, for Player/R15Drive); and what still comes nearer
--     than avi_fadeoutdist fades until it is not drawn at all, whatever cl_nearview is
--     (Body, for Player/Character). What is worn on them, each piece by itself (Worn).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules  = ReplicatedStorage:WaitForChild("GlacierModules")
local Config   = require(Modules:WaitForChild("Config"))
local NearView = require(Modules:WaitForChild("NearView"))
local WallPush = require(Modules:WaitForChild("WallPush"))

local ArmsClear = {}

local ARMS = { "Left Arm", "Right Arm" }
local STEP = 0.05            -- see-through in steps of this: written only when it changes
local HOLD = 0.045           -- studs: moved off as far as it should be, give or take this, it stays put
local DOWN = 0.35            -- of the way it is moved off, this much of it down as well

local boxes = {}             -- (used again each frame)
local shoved, see = 0, 0     -- the viewmodel's: how far off, how see-through
local shownOn, shown = nil, 0
local body = 0               -- your own body's arms, in first person: how see-through
local away, moved = 0, nil   -- ...how far off they should be; how far they are (nil: they stay put)

local function box(i, cf, size)
	local b = boxes[i]
	if not b then
		b = {}
		boxes[i] = b
	end
	local x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = cf:GetComponents()
	b[1], b[2], b[3] = x, y, z
	b[4], b[5], b[6] = r00, r10, r20
	b[7], b[8], b[9] = r01, r11, r21
	b[10], b[11], b[12] = r02, r12, r22
	b[13], b[14], b[15] = size.X / 2, size.Y / 2, size.Z / 2
	return b
end

-- How far off to go: where it is, when that is near enough. (An arm's edge right on one of
-- the lines it is looked for along is now hit, now missed: it would tremble.)
local function settled(was, want)
	return want > 0 and math.abs(want - was) < HOLD and was or want
end

local function lens(cam)
	local tall = math.tan(math.rad(cam.FieldOfView) / 2)
	local port = cam.ViewportSize
	return tall * (port.Y > 0 and port.X / port.Y or 1.6), tall
end

-- Where the viewmodel goes, given where it would be; what is seen of its arms with it.
-- `aimed`: 0..1 down the sights.
function ArmsClear.Place(vm, cf, stats, aimed, dt)
	local cam = workspace.CurrentCamera
	if not cam then return cf end
	if aimed > 0.5 then
		shoved, see = NearView.Ease(shoved, 0, dt), NearView.Ease(see, 0, dt)
		return cf + cam.CFrame:VectorToWorldSpace(Vector3.new(0, -DOWN * shoved, -shoved))
	end
	-- As the camera would see them there, and from where it was not moved off to: moved by
	-- what it sees moved, it would go in and out for ever.
	local seen = cam.CFrame:ToObjectSpace(cf)
	local now = vm:GetPivot()
	local n = 0
	for _, name in ipairs(ARMS) do
		local arm = vm:FindFirstChild(name)
		if arm and arm:IsA("BasePart") and arm.Transparency < 1 then
			n = n + 1
			box(n, seen * now:ToObjectSpace(arm.CFrame), arm.Size)
		end
	end
	local tanX, tanY = lens(cam)
	local taken, near = NearView.Look(boxes, n, tanX, tanY)
	local most = math.clamp(tonumber(Config.vm_armclear) or 0, 0, 3)
	local want = 0
	if most > 0 and (stats == nil or WallPush.IsBlade(stats)) then want = NearView.Shove(taken) * most end
	shoved = NearView.Ease(shoved, settled(shoved, want), dt)
	if shoved > 0 then
		for i = 1, n do
			local b = boxes[i]
			b[2], b[3] = b[2] - DOWN * shoved, b[3] - shoved
		end
		taken, near = NearView.Look(boxes, n, tanX, tanY)
	end
	see = NearView.Ease(see, Config.cl_nearview == true and NearView.See(taken, near) or 0, dt)
	return cf + cam.CFrame:VectorToWorldSpace(Vector3.new(0, -DOWN * shoved, -shoved))
end

-- In steps, so that it is written only when it changes.
local function stepped(v) return math.floor(v / STEP + 0.5) * STEP end

-- How far off your own body starts to fade: in your eyes, and from outside.
local function fadesFrom(name) return math.clamp(tonumber(Config[name]) or 0, 0, 20) end

-- The arms as see-through as they should be. `left`: something else has them hidden (a
-- scope, a shield held in view) and puts them back itself.
function ArmsClear.Show(vm, left)
	if shownOn ~= vm or left then shownOn, shown = vm, 0 end
	if left then return end
	local want = stepped(see)
	if want == shown then return end
	shown = want
	for _, name in ipairs(ARMS) do
		local arm = vm:FindFirstChild(name)
		if arm and arm:IsA("BasePart") then
			arm.LocalTransparencyModifier = want
			for _, d in ipairs(arm:GetDescendants()) do
				if d:IsA("BasePart") or d:IsA("Decal") then d.LocalTransparencyModifier = want end
			end
		end
	end
end

-- How see-through your own body's arms are, in first person: `parts`, those shown. Gone
-- altogether once they are in the way: a ghost of a sleeve over the screen is no better.
-- `now`: at once (just come into your eyes from outside).
function ArmsClear.Body(parts, dt, now)
	local cam = workspace.CurrentCamera
	local want, off = 0, 0
	if cam and #parts > 0 then
		local eye = cam.CFrame
		for i, part in ipairs(parts) do box(i, eye:ToObjectSpace(part.CFrame), part.Size) end
		local tanX, tanY = lens(cam)
		if moved then
			-- By where they would be, as above.
			for i = 1, #parts do
				local b = boxes[i]
				b[2], b[3] = b[2] + DOWN * moved, b[3] + moved
			end
			off = NearView.Shove(NearView.Look(boxes, #parts, tanX, tanY)) * math.clamp(tonumber(Config.vm_armclear) or 0, 0, 3)
			for i = 1, #parts do
				local b = boxes[i]
				b[2], b[3] = b[2] - DOWN * moved, b[3] - moved
			end
		end
		local from = fadesFrom("avi_fadeoutdist")
		local taken, near = NearView.Look(boxes, #parts, tanX, tanY, from)
		want = NearView.See(taken, near, from) / NearView.MOST
	end
	away = now and off or NearView.Ease(away, settled(away, off), dt)
	body = now and want or NearView.Ease(body, want, dt)
	return stepped(body)
end

-- The same for one thing worn on them, by itself: a sword in the hand may be in your eyes
-- when the arm is not. `rec`: a table of its own, where how see-through it is is kept.
function ArmsClear.Worn(part, rec, dt, now)
	local cam = workspace.CurrentCamera
	local want = 0
	if cam then
		box(1, cam.CFrame:ToObjectSpace(part.CFrame), part.Size)
		local tanX, tanY = lens(cam)
		local from = fadesFrom("avi_fadeoutdist")
		local taken, near = NearView.Look(boxes, 1, tanX, tanY, from)
		want = NearView.See(taken, near, from) / NearView.MOST
	end
	rec.through = now and want or NearView.Ease(rec.through or 0, want, dt)
	return stepped(rec.through)
end

-- How far off your eyes your own body's arms go (a Vector3 in the world), nil: not at all.
-- `can`: they are being put where this says.
function ArmsClear.Off(can)
	local cam = workspace.CurrentCamera
	moved = can and away or nil
	if not (can and cam) or away <= 0 then return nil end
	return cam.CFrame:VectorToWorldSpace(Vector3.new(0, -DOWN * away, -away))
end

-- How see-through a part of you is by itself, the camera outside you.
function ArmsClear.Part(part, at)
	local p = part.CFrame:PointToObjectSpace(at)
	local h = part.Size * 0.5
	local x, y, z = math.max(math.abs(p.X) - h.X, 0), math.max(math.abs(p.Y) - h.Y, 0), math.max(math.abs(p.Z) - h.Z, 0)
	return stepped(NearView.Part(math.sqrt(x * x + y * y + z * z), fadesFrom("avi_fadeoutdist_third")))
end

return ArmsClear
