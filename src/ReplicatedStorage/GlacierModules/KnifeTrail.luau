-- ModuleScript: KnifeTrail
-- Parent: ReplicatedStorage
--
-- THE TRAIL A KNIFE LEAVES through a swing: a streak between two points on
-- the blade -- the TIP and a point back along it (the BASE) -- seen while
-- it cuts (Player/Knife in first person, MeleeServer on the swinger's body).
--
-- The points are two Attachments in the knife's model, named TrailTip and
-- TrailBase, on any of its parts (put them on the part that is the blade).
-- A knife without them has them found for it: the end of its longest side
-- furthest from the hand is the tip, and the base is a third of the way
-- back from there. Dev Tools' Weapons tab (Knife trail) makes the two from
-- that guess, on the weapon's own model, for you to move.
--
-- Plain Lua, so the plugin can use it too.

local KnifeTrail = {}

KnifeTrail.TIP = "TrailTip"
KnifeTrail.BASE = "TrailBase"

local function parts(model)
	local out = {}
	if model:IsA("BasePart") then table.insert(out, model) end
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then table.insert(out, d) end
	end
	return out
end

-- The named two, wherever they are in the model, or nil.
function KnifeTrail.Find(model)
	local tip, base = nil, nil
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("Attachment") then
			if d.Name == KnifeTrail.TIP and not tip then tip = d end
			if d.Name == KnifeTrail.BASE and not base then base = d end
		end
	end
	return tip, base
end

-- THE GUESS: where the tip and base are, in the world, and the part to hang
-- them on (the biggest that shows: the blade, on a knife made of a held box
-- and a blade). `hand`: where it is held, in the world.
function KnifeTrail.Guess(model, hand)
	local cf, size
	if model:IsA("Model") then
		cf, size = model:GetBoundingBox()
	elseif model:IsA("BasePart") then
		cf, size = model.CFrame, model.Size
	else
		return nil
	end
	-- Its longest side, and the end of it furthest from the hand.
	local axis, length = cf.RightVector, size.X
	if size.Y > length then axis, length = cf.UpVector, size.Y end
	if size.Z > length then axis, length = cf.LookVector, size.Z end
	local a = cf.Position + axis * (length / 2)
	local b = cf.Position - axis * (length / 2)
	local from = typeof(hand) == "Vector3" and hand or cf.Position
	local tip = ((a - from).Magnitude >= (b - from).Magnitude) and a or b
	local back = (cf.Position - tip).Unit
	local base = tip + back * (length / 3)
	local best, bestVolume = nil, -1
	for _, p in ipairs(parts(model)) do
		local volume = p.Size.X * p.Size.Y * p.Size.Z
		if p.Transparency < 0.95 and volume > bestVolume then best, bestVolume = p, volume end
	end
	if not best then
		for _, p in ipairs(parts(model)) do
			local volume = p.Size.X * p.Size.Y * p.Size.Z
			if volume > bestVolume then best, bestVolume = p, volume end
		end
	end
	return tip, base, best
end

-- The two attachments: the model's own, else made from the guess (named as
-- above) on its blade. Returns tip, base -- or nil.
function KnifeTrail.Points(model, hand)
	local tip, base = KnifeTrail.Find(model)
	if tip and base then return tip, base end
	local tipAt, baseAt, part = KnifeTrail.Guess(model, hand)
	if not part then return nil end
	if not tip then
		tip = Instance.new("Attachment")
		tip.Name = KnifeTrail.TIP
		tip.Parent = part
		tip.WorldPosition = tipAt
	end
	if not base then
		base = Instance.new("Attachment")
		base.Name = KnifeTrail.BASE
		base.Parent = part
		base.WorldPosition = baseAt
	end
	return tip, base
end

-- How much of the blade, back from its tip, the streak is (studs): the tip
-- only, a thin line drawn where the point went.
KnifeTrail.WIDTH = 0.09

-- THE STREAK, off to begin with: a pale line off the TIP of the blade that
-- fades fast -- not the whole blade. Its other edge is a point a little way
-- back from the tip towards the base (made here, TrailTipEnd).
function KnifeTrail.Make(model, hand)
	local tip, base = KnifeTrail.Points(model, hand)
	if not (tip and base) then return nil end
	local inner = tip.Parent:FindFirstChild("TrailTipEnd")
	if not (inner and inner:IsA("Attachment")) then
		inner = Instance.new("Attachment")
		inner.Name = "TrailTipEnd"
		inner.Parent = tip.Parent
	end
	local back = base.WorldPosition - tip.WorldPosition
	local width = math.min(KnifeTrail.WIDTH, back.Magnitude)
	inner.WorldPosition = tip.WorldPosition + (back.Magnitude > 1e-4 and back.Unit or Vector3.new(0, -1, 0)) * width
	local trail = Instance.new("Trail")
	trail.Name = "KnifeTrail"
	trail.Attachment0 = tip
	trail.Attachment1 = inner
	trail.Lifetime = 0.16
	trail.MinLength = 0
	trail.FaceCamera = false
	trail.LightEmission = 0.4
	trail.LightInfluence = 0.3
	trail.Color = ColorSequence.new(Color3.fromRGB(235, 240, 245))
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.Enabled = false
	trail.Parent = tip.Parent
	return trail
end

return KnifeTrail
